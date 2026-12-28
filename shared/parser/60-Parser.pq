// Parser — turns an OpenAPI document into a navigation table of callable endpoints.
// Handles Swagger 2.0 and OpenAPI 3.0 / 3.1. The two differ only in where a parameter's type,
// a response's schema and the server URL are written, so one walker covers both.
//
// Surface API:
//   Parser.Parse(spec as binary, options as record)    -> navigation table
//   Parser.Enumerate(spec, diags, optional specUrl)    -> [Descriptors, Diagnostics]
//   Parser.AttachInvoke(descriptors, spec, context)    -> descriptors with Invoke and Pagination
//   Parser.BaseUrl(spec, optional specUrl)             -> text

shared Parser.Parse = (specBinary as binary, options as record) as table =>
    let
        spec = SwaggerBridge.ReadSpec(specBinary),
        specUrl = Record.FieldOrDefault(options, "SpecUrl", null),
        baseUrl = options[BaseUrlOverride] ?? Parser.BaseUrl(spec, specUrl),
        enumerated = Parser.Enumerate(spec, Diagnostics.New(), specUrl),
        descriptors = List.Select(enumerated[Descriptors], each options[IncludeDeprecated] or not [Deprecated]),
        callable = Parser.AttachInvoke(descriptors, spec, [
            Web = Record.FieldOrDefault(options, "Web", SwaggerBridge.MakeTransport(baseUrl, options[Headers], options[Query])),
            BaseUrl = baseUrl,
            PaginationMode = options[PaginationMode],
            MaxPages = options[MaxPages],
            PaginationOverrides = options[PaginationOverrides]
        ]),
        diagnostics = List.Accumulate(callable, enumerated[Diagnostics], (bag, d) =>
            if d[Pagination][Mode] = "ambiguous" then
                Diagnostics.Add(bag, "warning", d[Name], "pagination.ambiguous",
                    "Accepts both page and cursor parameters. Choose a Pagination mode when connecting.", null)
            else bag)
    in
        NavTable.Build(callable, diagnostics, options);

// Server URL, resolved against the document's own URL when it is relative or missing.
shared Parser.BaseUrl = (spec as record, optional specUrl as nullable text) as text =>
    let
        isV2 = Record.HasFields(spec, {"swagger"}),
        // 2.0
        schemes = Record.FieldOrDefault(spec, "schemes", {}),
        specScheme = if specUrl = null then "https" else Text.BeforeDelimiter(specUrl, "://"),
        scheme = if List.Contains(schemes, "https") then "https" else if List.IsEmpty(schemes) then specScheme else schemes{0},
        host = Record.FieldOrDefault(spec, "host", null),
        basePath = Record.FieldOrDefault(spec, "basePath", "/"),
        v2 = if host = null then basePath else scheme & "://" & host & basePath,
        // 3.x
        server = List.First(Record.FieldOrDefault(spec, "servers", {}), [ url = "/" ]),
        variables = Record.FieldOrDefault(server, "variables", []),
        v3 = List.Accumulate(Record.FieldNames(variables), server[url], (u, n) =>
            Text.Replace(u, "{" & n & "}", Text.From(Record.FieldOrDefault(Record.Field(variables, n), "default", "")))),
        url = if isV2 then v2 else v3,
        isAbsolute = Text.StartsWith(url, "http://") or Text.StartsWith(url, "https://")
    in
        if isAbsolute then url
        else if specUrl = null then error Error.Record("SwaggerBridge.NoBaseUrl", "The document doesn't say where the API is. Enter an API base URL.")
        else Uri.Combine(specUrl, url);

shared Parser.Enumerate = (spec as record, diags as record, optional specUrl as nullable text) as record =>
    let
        paths = Record.FieldOrDefault(spec, "paths", []),
        items = List.Transform(Record.FieldNames(paths), (p) =>
            [ Path = p, Item = RefResolver.Deref(Record.Field(paths, p), spec, specUrl)[Value] ]),
        writes = List.Sum(List.Transform(items, each List.Count(List.Intersect({ Record.FieldNames([Item]), {"post", "put", "patch", "delete"} })))) ?? 0,
        diagsStart = if writes = 0 then diags else
            Diagnostics.Add(diags, "info", null, "endpoint.unknown-method", Text.From(writes) & " non-GET operations ignored", null),
        gets = List.Select(items, each Record.HasFields([Item], {"get"})),

        walked = List.Accumulate(gets, [ Acc = {}, Diags = diagsStart, SeenNames = {} ], (state, g) =>
            let
                op = g[Item][get],
                name = Parser._ChooseName(op, "get", g[Path], state[SeenNames]),
                parameters = Parser._Parameters(op, g[Item], spec, specUrl),
                response = Parser._ResponseSchema(op, spec, specUrl),
                note = (bag, code, message) => Diagnostics.Add(bag, "info", name[Name], code, message, null),
                diagsName = if name[Collided] then note(state[Diags], "endpoint.name-collision", "name collided; numeric suffix appended")
                            else if name[FromPath] then note(state[Diags], "endpoint.no-operation-id", "path-derived name used (no operationId)")
                            else state[Diags],
                diagsRefs = List.Accumulate(parameters[Broken] & response[Broken], diagsName, (bag, ref) =>
                    Diagnostics.Add(bag, "warning", name[Name], "endpoint.ref-broken", "$ref didn't resolve: " & ref, [ Ref = ref ]))
            in
                [
                    Acc = state[Acc] & {[
                        Name           = name[Name],
                        Method         = "GET",
                        Path           = g[Path],
                        Parameters     = parameters[Parameters],
                        ResponseSchema = response[Schema],
                        Columns        = Columns.Declared(response[Node], response[Doc], specUrl),
                        Deprecated     = Record.FieldOrDefault(op, "deprecated", false),
                        Description    = Record.FieldOrDefault(op, "summary", null) ?? Record.FieldOrDefault(op, "description", ""),
                        OperationId    = Record.FieldOrDefault(op, "operationId", null)
                    ]},
                    Diags = diagsRefs,
                    SeenNames = state[SeenNames] & { name[Name] }
                ])
    in
        [ Descriptors = walked[Acc], Diagnostics = walked[Diags] ];

Parser._ChooseName = (op as record, method as text, path as text, seenNames as list) as record =>
    let
        opId = Record.FieldOrDefault(op, "operationId", null),
        base = Parser._Sanitize(opId ?? Parser._NameFromPath(method, path)),
        collided = List.Contains(seenNames, base),
        suffixed = List.First(List.Select(
            List.Transform({2..List.Count(seenNames) + 2}, each base & Text.From(_)), each not List.Contains(seenNames, _)))
    in
        [ Name = if collided then suffixed else base, FromPath = opId = null, Collided = collided ];

// /users/{id}/posts -> getUsersByIdPosts
Parser._NameFromPath = (method as text, path as text) as text =>
    let
        upperFirst = (s) => Text.Upper(Text.Start(s, 1)) & Text.Middle(s, 1),
        segments = List.Select(Text.Split(path, "/"), each _ <> ""),
        words = List.Transform(segments, each
            if Text.StartsWith(_, "{") then "By" & upperFirst(Text.BetweenDelimiters(_, "{", "}")) else upperFirst(_))
    in
        Text.Lower(method) & Text.Combine(words);

Parser._Sanitize = (s as text) as text =>
    let allowed = {"A".."Z", "a".."z", "0".."9", "_"} in
        Text.Combine(List.Transform(Text.ToList(s), each if List.Contains(allowed, _) then _ else "_"));

// Path-level parameters apply to every operation under the path; the operation can redefine them.
Parser._Parameters = (op as record, item as record, spec as record, specUrl as nullable text) as record =>
    let
        resolve = (list) => List.Transform(list, each RefResolver.Deref(_, spec, specUrl)),
        own = resolve(Record.FieldOrDefault(op, "parameters", {})),
        shared_ = resolve(Record.FieldOrDefault(item, "parameters", {})),
        key = (r) => Record.FieldOrDefault(r[Value], "in", "") & ":" & Record.FieldOrDefault(r[Value], "name", ""),
        ownKeys = List.Transform(own, key),
        all = List.Select(shared_, each not List.Contains(ownKeys, key(_))) & own,
        // OpenAPI says to ignore these header parameters; the connector sets them itself.
        reserved = { "accept", "content-type", "authorization" },
        usable = List.Select(all, each [Broken] = null
            and List.Contains({ "path", "query", "header" }, Record.FieldOrDefault([Value], "in", null))
            and not ([Value][in] = "header" and List.Contains(reserved, Text.Lower([Value][name]))))
    in
        [ Parameters = List.Transform(usable, each Parser._Parameter([Value], [Doc], specUrl)),
          Broken = List.RemoveNulls(List.Transform(all, each [Broken])) ];

Parser._Parameter = (p as record, doc as record, specUrl as nullable text) as record =>
    let
        // 3.x puts the type under schema; 2.0 writes it on the parameter itself.
        written = Record.FieldOrDefault(p, "schema", p),
        schema = Columns._Simplify(written, doc, specUrl),
        // A default can sit beside a $ref or anyOf, while the enum and maximum are inside it.
        find = (name) => Record.FieldOrDefault(written, name, null)
            ?? Record.FieldOrDefault(RefResolver.Deref(written, doc, specUrl)[Value], name, null)
            ?? Record.FieldOrDefault(schema, name, null),
        // Arrays repeat the parameter (a=1&a=2) by default in 3.x, and are comma-separated in 2.0.
        explode = if Record.HasFields(p, {"schema"}) then Record.FieldOrDefault(p, "explode", true)
                  else Record.FieldOrDefault(p, "collectionFormat", "csv") = "multi"
    in
        [
            Name        = p[name],
            In          = p[in],
            Required    = Record.FieldOrDefault(p, "required", false) or p[in] = "path",
            Type        = Parser._ParameterType(schema, doc, specUrl),
            Default     = find("default"),
            Maximum     = find("maximum"),
            Enum        = find("enum"),
            Explode     = explode,
            Description = Record.FieldOrDefault(p, "description", null) ?? ""
        ];

// A parameter that allows more than one type accepts any value, which is sent as typed.
Parser._ParameterType = (schema as record, doc as record, specUrl as nullable text) as type =>
    let
        choices = Record.FieldOrDefault(schema, "anyOf", null) ?? Record.FieldOrDefault(schema, "oneOf", null) ?? {},
        kinds = List.Distinct(List.Transform(choices, each Columns._Kind(Columns._Simplify(_, Record.FieldOrDefault(Value.Metadata(schema), "Doc", doc), specUrl)))),
        types = Record.FieldOrDefault(schema, "type", null)
    in
        if types = null and kinds = { "text" } then type text
        else if types = null or (types is list and Columns._TypeName(schema) = null) then type any
        else TypeMapping.Map(schema, Diagnostics.New())[Type];

// The success response's schema, resolved far enough to see whether it is a list or an object
// wrapping one: one level down, and two for the fields that commonly hold the rows.
Parser._ResponseSchema = (op as record, spec as record, specUrl as nullable text) as record =>
    let
        responses = Record.FieldOrDefault(op, "responses", []),
        code = List.First(List.Select({ "200", "201", "2XX", "default" }, each Record.HasFields(responses, {_})), null),
        response = RefResolver.Deref(if code = null then [] else Record.Field(responses, code), spec, specUrl),
        content = Record.FieldOrDefault(response[Value], "content", []),
        jsonType = List.First(List.Select(Record.FieldNames(content), each Text.Contains(_, "json")), null),
        node = if jsonType <> null then Record.FieldOrDefault(Record.Field(content, jsonType), "schema", [])
               else Record.FieldOrDefault(response[Value], "schema", []),
        schema = RefResolver.Deref(node, response[Doc], specUrl),
        // Returns the schema with its properties resolved.
        expand = (s as record, inner as logical) as record =>
            let
                value = if s[Value] is record then s[Value] else [],
                // allOf is how most documents add paging fields to a shared envelope.
                parts = { value } & List.Transform(Record.FieldOrDefault(value, "allOf", {}), each RefResolver.Deref(_, s[Doc], specUrl)[Value]),
                properties = Record.Combine(List.Transform(parts, each Record.FieldOrDefault(_, "properties", []))),
                names = Record.FieldNames(properties),
                resolve = (n) =>
                    let p = RefResolver.Deref(Record.Field(properties, n), s[Doc], specUrl) in
                        if not inner and p[Value] is record and List.Contains(Pagination.WrapperFields, n) then @expand(p, true) else p[Value]
            in
                value & (if List.IsEmpty(names) then [] else [ properties = Record.FromList(List.Transform(names, resolve), names) ])
    in
        [ Schema = expand(schema, false),
          Node = node,
          Doc = response[Doc],
          Broken = List.RemoveNulls({ response[Broken], schema[Broken] }) ];

// Adds Invoke (the function the user calls), Table and Pagination to each descriptor.
// Table is the same rows without the function call, for endpoints that need no argument (IsTable).
// context: [Web, BaseUrl, PaginationMode, MaxPages, PaginationOverrides]
//   Web is (url, query, headers) => [Body, Headers]; see SwaggerBridge.MakeTransport.
//   PaginationOverrides maps an endpoint name to its [Mode, Config].
shared Parser.AttachInvoke = (descriptors as list, spec as record, context as record) as list =>
    List.Transform(descriptors, (d) =>
        let
            chosen = Record.FieldOrDefault(context[PaginationOverrides], d[Name], null)
                  ?? (if context[PaginationMode] = "auto" then Pagination.Detect(d, spec)
                      else Pagination.ConfigFor(context[PaginationMode], d)),
            // Nothing in the document about paging isn't proof there is none, so in auto mode
            // follow a next link if the API sends one.
            mode = if chosen[Mode] = "none" and context[PaginationMode] = "auto" then "link" else chosen[Mode],
            controlled = Pagination.PositionParams(chosen[Config]),
            parameters = List.Select(d[Parameters], each not List.Contains(controlled, [Name])),
            // Web.Contents only accepts text in a query, and the pager counts in numbers.
            asText = (r) => Record.FromList(List.Transform(Record.FieldValues(r), Parser._ToText), Record.FieldNames(r)),
            pager = (values as record) as function =>
                let
                    request = Parser._Request(d[Path], parameters, values),
                    fetch = (query as record, url as nullable text) =>
                        if url = null then context[Web](request[Path], asText(query) & request[Query], request[Headers])
                        else context[Web](Parser._NextUrl(url, request[Path], context[BaseUrl]), [], request[Headers])
                in
                    Pagination.MakePager(mode, chosen[Config], fetch),
            declared = Record.FieldOrDefault(d, "Columns", []),
            run = (values as record) as table => Columns.Apply(Parser._Pages(pager(values), context[MaxPages]), declared),
            needsInput = List.MatchesAny(parameters, each [Required]) or mode = "ambiguous"
        in
            d & [
                Invoke = Parser._EndpointFunction(d, parameters, run),
                IsTable = not needsInput,
                Table = Parser._Table(pager([]), context[MaxPages], declared),
                Pagination = chosen
            ]);

// Previews only ask for the first rows, so only the pages that hold them are requested. Power Query
// asks for the columns before that, so they come from the document and the first page.
Parser._Table = (pager as function, maxPages as nullable number, declared as record) as table =>
    let
        first = pager(null),
        plan = Columns.Plan(first ?? #table({}, {}), declared, true),
        // The first page is reused rather than requested again.
        pages = (previous) => if previous = null then first else pager(previous),
        rows = (limit) => Columns.Conform(Parser._Pages(pages, maxPages, limit), plan),
        view = (limit as nullable number) => Table.View(null, [
            GetType = () => Value.Type(Columns.Conform(#table({}, {}), plan)),
            GetRows = () => rows(limit),
            OnTake = (count as number) => @view(if limit = null then count else List.Min({ limit, count }))
        ])
    in
        view(null);

// Next links can be absolute, "?page=2" (relative to the endpoint) or "/v1/pets?page=2" (to the host).
Parser._NextUrl = (url as text, path as text, baseUrl as text) as text =>
    if Text.StartsWith(url, "?") then path & url
    else if Text.StartsWith(url, "/") then Uri.Combine(baseUrl, url)
    else url;

// Builds a function with one named, typed argument per parameter, so Power Query shows a form.
Parser._EndpointFunction = (d as record, parameters as list, run as function) as function =>
    let
        // Required first: M doesn't allow a required argument after an optional one.
        ordered = List.Select(parameters, each [Required]) & List.Select(parameters, each not [Required]),
        requiredCount = List.Count(List.Select(parameters, each [Required])),
        // The same name can be used in the path and the query.
        names = List.Accumulate(ordered, {}, (acc, p) => acc & { if List.Contains(acc, p[Name]) then p[Name] & "_" & p[In] else p[Name] }),
        types = List.Transform(ordered, each Parser._ArgumentType(_)),
        functionType = Type.ForFunction([ ReturnType = type table, Parameters = Record.FromList(types, names) ], requiredCount) meta [
            Documentation.Name = d[Name],
            Documentation.LongDescription = d[Description]
        ],
        call = (args as list) =>
            let
                padded = args & List.Repeat({ null }, List.Count(names) - List.Count(args)),
                missing = List.Select(List.Positions(ordered), each ordered{_}[Required] and (padded{_} = null or padded{_} = ""))
            in
                if not List.IsEmpty(missing) then
                    error Error.Record("Expression.Error", d[Name] & " needs a value for: " & Text.Combine(List.Transform(missing, each names{_}), ", "))
                else run(Record.FromList(padded, List.Transform(ordered, Parser._Key)))
    in
        Value.ReplaceType(Function.From(functionType, call), functionType);

Parser._Key = (p as record) as text => p[In] & ":" & p[Name];

Parser._ArgumentType = (p as record) as type =>
    let
        // Arrays accept a list, or text that is sent as typed.
        base = if Type.Is(p[Type], type {any}) or Type.Is(p[Type], type binary) then type any else p[Type],
        optionalType = if p[Required] then base else type nullable base,
        docs = [ Documentation.FieldCaption = p[Name], Documentation.FieldDescription = p[Description] ]
             & (if p[Enum]? is list and Type.Is(p[Type], type nullable text) then [ Documentation.AllowedValues = List.RemoveNulls(p[Enum]) ] else [])
             & (if p[Default]? <> null and not (p[Default] is list) and not (p[Default] is record) then [ Documentation.SampleValues = { Text.From(p[Default]) } ] else [])
    in
        optionalType meta docs;

Parser._Request = (path as text, parameters as list, values as record) as record =>
    let
        // Power BI Desktop passes "" for a text box left blank in the form.
        given = List.Select(parameters, each not List.Contains({ null, "" }, Record.FieldOrDefault(values, Parser._Key(_), null))),
        value = (p) => Record.Field(values, Parser._Key(p)),
        joined = (p) => let v = value(p) in if v is list then Text.Combine(List.Transform(v, Parser._ToText), ",") else Parser._ToText(v),
        inPlace = (place) => List.Select(given, each [In] = place),
        toRecord = (ps, f) => Record.FromList(List.Transform(ps, f), List.Transform(ps, each [Name]))
    in
        [
            Path = List.Accumulate(inPlace("path"), path, (acc, p) => Text.Replace(acc, "{" & p[Name] & "}", Uri.EscapeDataString(joined(p)))),
            Query = toRecord(inPlace("query"), each
                if value(_) is list and ([Explode]? ?? true) then List.Transform(value(_), Parser._ToText) else joined(_)),
            Headers = toRecord(inPlace("header"), joined)
        ];

// Culture-independent: Text.From would send 1,5 or 31/12/2026 on some machines.
Parser._ToText = (v as any) as text =>
    if v is date then Date.ToText(v, "yyyy-MM-dd", "en-US")
    else if v is datetimezone then DateTimeZone.ToText(v, "yyyy-MM-ddTHH:mm:sszzz", "en-US")
    else if v is datetime then DateTime.ToText(v, "yyyy-MM-ddTHH:mm:ss", "en-US")
    else if v is time then Time.ToText(v, "HH:mm:ss", "en-US")
    else Text.From(v, "en-US");

Parser._Pages = (pager as function, maxPages as nullable number, optional maxRows as nullable number) as table =>
    let
        next = (page) => Value.Metadata(page)[Next],
        isEnough = (page) => maxRows <> null and next(page)[Seen] >= maxRows,
        // The count is checked first so that the page after the cap is never requested.
        pages = List.Generate(
            () => [ Page = pager(null), Count = 1 ],
            each (maxPages = null or [Count] <= maxPages) and [Page] <> null,
            each [ Page = if next(_[Page]) = null or isEnough(_[Page]) then null else pager(_[Page]), Count = _[Count] + 1 ],
            each [Page]),
        combined = Table.Combine(pages)
    in
        if maxRows = null then combined else Table.FirstN(combined, maxRows);
