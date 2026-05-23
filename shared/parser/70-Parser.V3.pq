// Parser.V3 — OpenAPI 3.0 / 3.1 custom walker.
// Spec §4.5 defines the descriptor shape. Built incrementally across Tasks 9.1-9.6.
// Surface API:
//   Parser.V3.Parse(spec as binary, options as record) -> table       (added in Task 9.5)
//   Parser.V3.Enumerate(spec, diags)                   -> [Descriptors, Diagnostics]   (Task 9.1)
//   Parser.V3.AttachInvoke(descriptors, spec, context) -> list                         (Task 9.4)

shared Parser.V3.Enumerate = (spec as record, diags as record) as record =>
    let
        paths = Record.FieldOrDefault(spec, "paths", []),
        pathNames = if paths = [] then {} else Record.FieldNames(paths),
        // Walk each path; for each, walk each method (GET only in v1).
        result = List.Accumulate(
            pathNames,
            [ Acc = {}, Diags = diags, SeenNames = {} ],
            (state, pathName) =>
                let
                    pathObj = Record.Field(paths, pathName),
                    methodNames = if pathObj is record then Record.FieldNames(pathObj) else {},
                    methodsResult = List.Accumulate(
                        methodNames,
                        [ Acc = state[Acc], Diags = state[Diags], SeenNames = state[SeenNames] ],
                        (m, methodName) =>
                            let
                                lower = Text.Lower(methodName)
                            in
                                if lower = "get" then
                                    let
                                        op = Record.Field(pathObj, methodName),
                                        nameAttempt = Parser.V3._ChooseName(op, methodName, pathName, m[SeenNames]),
                                        diagsAfterName =
                                            if nameAttempt[Collided] then
                                                Diagnostics.Add(m[Diags], "info", nameAttempt[Name], "endpoint.name-collision",
                                                    "name collided; numeric suffix appended", null)
                                            else if nameAttempt[FromPath] then
                                                Diagnostics.Add(m[Diags], "info", nameAttempt[Name], "endpoint.no-operation-id",
                                                    "path-derived name used (no operationId)", null)
                                            else
                                                m[Diags],
                                        desc = [
                                            Name        = nameAttempt[Name],
                                            Method      = "GET",
                                            Path        = pathName,
                                            Parameters  = Parser.V3._NormalizeParameters(Record.FieldOrDefault(op, "parameters", {})),
                                            ResponseSchema = Parser.V3._ExtractResponseSchema(op),
                                            Deprecated  = Record.FieldOrDefault(op, "deprecated", false),
                                            Description = Record.FieldOrDefault(op, "summary",
                                                          Record.FieldOrDefault(op, "description", "")),
                                            OperationId = Record.FieldOrDefault(op, "operationId", null)
                                        ]
                                    in
                                        [ Acc = m[Acc] & { desc },
                                          Diags = diagsAfterName,
                                          SeenNames = m[SeenNames] & { nameAttempt[Name] } ]
                                else if List.Contains({"post","put","patch","delete","head","options","trace"}, lower) then
                                    [ Acc = m[Acc],
                                      Diags = Diagnostics.Add(m[Diags], "warning", null, "endpoint.unknown-method",
                                          "Non-GET method ignored: " & Text.Upper(lower) & " " & pathName, null),
                                      SeenNames = m[SeenNames] ]
                                else
                                    // Field is not an HTTP method (e.g., "parameters", "summary") — skip silently.
                                    m
                    )
                in
                    methodsResult
        )
    in
        [ Descriptors = result[Acc], Diagnostics = result[Diags] ];

shared Parser.V3._ChooseName = (op as record, method as text, path as text, seenNames as list) as record =>
    let
        opId = Record.FieldOrDefault(op, "operationId", null),
        fromPath = opId = null,
        baseName = if not fromPath then opId else Parser.V3._NameFromPath(method, path),
        sanitized = Parser.V3._Sanitize(baseName),
        collided = List.Contains(seenNames, sanitized),
        finalName = if collided then Parser.V3._AppendSuffix(sanitized, seenNames) else sanitized
    in
        [ Name = finalName, FromPath = fromPath, Collided = collided ];

shared Parser.V3._NameFromPath = (method as text, path as text) as text =>
    let
        // /users/{id}/posts -> getUsersByIdPosts
        segments = List.Select(Text.Split(path, "/"), each _ <> ""),
        camelized = List.Transform(segments, (s) =>
            if Text.StartsWith(s, "{") and Text.EndsWith(s, "}") then
                "By" & Parser.V3._UpperFirst(Text.Range(s, 1, Text.Length(s) - 2))
            else
                Parser.V3._UpperFirst(s)),
        joined = Text.Combine(camelized, "")
    in
        Text.Lower(method) & joined;

shared Parser.V3._UpperFirst = (s as text) as text =>
    if Text.Length(s) = 0 then s
    else Text.Upper(Text.Start(s, 1)) & Text.Range(s, 1);

shared Parser.V3._Sanitize = (s as text) as text =>
    // Replace any character outside [A-Za-z0-9_] with _
    let
        chars = Text.ToList(s),
        cleaned = List.Transform(chars, (c) =>
            let code = Character.ToNumber(c) in
                if (code >= 48 and code <= 57)       // 0-9
                or (code >= 65 and code <= 90)       // A-Z
                or (code >= 97 and code <= 122)      // a-z
                or code = 95                          // _
                then c else "_")
    in
        Text.Combine(cleaned, "");

shared Parser.V3._AppendSuffix = (base as text, seen as list) as text =>
    let
        candidates = List.Generate(() => 2, each true, each _ + 1, each base & Text.From(_)),
        first = List.First(List.Select(candidates, each not List.Contains(seen, _)), base & "X")
    in
        first;

shared Parser.V3._NormalizeParameters = (paramList as list) as list =>
    List.Transform(paramList, (p) =>
        [
            Name        = Record.FieldOrDefault(p, "name", ""),
            In          = Record.FieldOrDefault(p, "in", "query"),
            Required    = Record.FieldOrDefault(p, "required", false),
            Type        = TypeMapping.Map(Record.FieldOrDefault(p, "schema", []), Diagnostics.New())[Type],
            Default     = Record.FieldOrDefault(Record.FieldOrDefault(p, "schema", []), "default", null),
            Description = Record.FieldOrDefault(p, "description", "")
        ]);

shared Parser.V3._ExtractResponseSchema = (op as record) as record =>
    // v1: we keep the OpenAPI schema record on the descriptor and rely on Power BI's
    // nav-table column expansion. TypeMapping.MapResponseType is wired for future use
    // but not invoked here — typed responses are deferred until certification work in v2.
    let
        responses = Record.FieldOrDefault(op, "responses", []),
        ok = if Record.HasFields(responses, {"200"}) then Record.Field(responses, "200")
             else if Record.HasFields(responses, {"default"}) then Record.Field(responses, "default")
             else [],
        content = Record.FieldOrDefault(ok, "content", []),
        appJson = if content is record and Record.HasFields(content, {"application/json"}) then
                      Record.Field(content, "application/json")
                  else [],
        schema = Record.FieldOrDefault(appJson, "schema", [])
    in
        if schema is record then schema else [];

// Attach an Invoke closure to each descriptor.
// `context` provides BaseUrl, Web (transport function), PaginationMode, MaxPages, PaginationOverrides.
// Web has signature: (url as text, overrides as record) -> [Body, Headers]
// PaginationOverrides (Gap A): record keyed by endpoint Name. If a key exists,
// its value [Mode, Config] overrides the auto-detected pagination for that endpoint.
shared Parser.V3.AttachInvoke = (descriptors as list, spec as record, context as record) as list =>
    List.Transform(descriptors, (d) =>
        let
            detection = Pagination.Detect(d, spec),
            overrideForEp = Record.FieldOrDefault(context[PaginationOverrides], d[Name], null),
            mode = if overrideForEp <> null then overrideForEp[Mode]
                   else if context[PaginationMode] = "auto" then detection[Mode]
                   else context[PaginationMode],
            configResolved = if overrideForEp <> null then overrideForEp[Config] else detection[Config],
            fetch = (overrides as record) =>
                let
                    url = Parser.V3._BuildUrl(context[BaseUrl], d[Path], overrides, d[Parameters])
                in
                    context[Web](url, overrides),
            pager = Pagination.MakePager(mode, configResolved, fetch),
            invoke = () => Parser.V3._GeneratePages(pager, context[MaxPages]),
            withInvoke = Record.AddField(d, "Invoke", invoke),
            withPagination = Record.AddField(withInvoke, "Pagination",
                [Mode = mode, Confidence = detection[Confidence], Config = configResolved])
        in
            withPagination);

shared Parser.V3._BuildUrl = (baseUrl as text, path as text, overrides as record, parameters as list) as text =>
    let
        // Substitute path params from overrides (if present)
        substituted = List.Accumulate(
            parameters,
            path,
            (acc, p) =>
                if p[In] = "path" and Record.HasFields(overrides, {p[Name]}) then
                    Text.Replace(acc, "{" & p[Name] & "}", Text.From(Record.Field(overrides, p[Name])))
                else acc),
        // Build query string from query-param overrides
        queryParams = List.Select(Record.FieldNames(overrides),
            each List.AnyTrue(List.Transform(parameters, (p) => p[In] = "query" and p[Name] = _))),
        queryRecord = Record.SelectFields(overrides, queryParams),
        queryString = if Record.FieldCount(queryRecord) = 0 then "" else "?" & Uri.BuildQueryString(queryRecord),
        // Use Uri.Combine when baseUrl is absolute; otherwise concatenate (handles tests / relative bases).
        isAbsolute = Text.StartsWith(baseUrl, "http://") or Text.StartsWith(baseUrl, "https://"),
        combined = if isAbsolute then
                       Uri.Combine(baseUrl, substituted)
                   else
                       // Trim a trailing slash on base then ensure path starts with "/"
                       let
                           baseTrim = if Text.EndsWith(baseUrl, "/") then Text.Start(baseUrl, Text.Length(baseUrl) - 1) else baseUrl,
                           pathFixed = if Text.StartsWith(substituted, "/") then substituted else "/" & substituted
                       in
                           baseTrim & pathFixed
    in
        combined & queryString;

shared Parser.V3._GeneratePages = (pager as function, maxPages as nullable number) as table =>
    let
        pages = List.Generate(
            () => [ Page = pager(null), Count = 1 ],
            (state) => state[Page] <> null and (maxPages = null or state[Count] <= maxPages),
            (state) => [ Page = pager(state[Page]), Count = state[Count] + 1 ]),
        actualPages = List.Transform(pages, each _[Page]),
        nonNullPages = List.Select(actualPages, each _ <> null),
        combined = if List.IsEmpty(nonNullPages) then #table({}, {}) else Table.Combine(nonNullPages)
    in
        combined;

// Parser.V3.Parse — top-level orchestration.
// Wires ResolveAll -> Enumerate -> AttachInvoke -> NavTable.Build.
shared Parser.V3.Parse = (specBinary as binary, options as record) as table =>
    let
        spec = Json.Document(specBinary),
        resolveContext = [ BaseUrl = Record.FieldOrDefault(options, "BaseUrlOverride", null), Cache = [] ],
        resolved = RefResolver.ResolveAll(spec, resolveContext),
        baseUrl = if Record.FieldOrDefault(options, "BaseUrlOverride", null) <> null then
                      options[BaseUrlOverride]
                  else if Record.HasFields(resolved[Resolved], {"servers"}) and List.Count(resolved[Resolved][servers]) > 0 then
                      resolved[Resolved][servers]{0}[url]
                  else
                      "/",
        enumerated = Parser.V3.Enumerate(resolved[Resolved], resolved[Diagnostics]),

        // Filter deprecated endpoints if requested
        descriptorsFiltered = if Record.FieldOrDefault(options, "IncludeDeprecated", false) then
                                  enumerated[Descriptors]
                              else
                                  List.Select(enumerated[Descriptors], each not _[Deprecated]),

        webFn = if Record.HasFields(options, {"Web"}) then options[Web]
                else (url, overrides) => [ Body = Json.Document(Web.Contents(url)), Headers = [] ],

        attachContext = [
            BaseUrl = baseUrl,
            Web = webFn,
            PaginationMode = options[PaginationMode],
            MaxPages = options[MaxPages],
            PaginationOverrides = Record.FieldOrDefault(options, "PaginationOverrides", [])
        ],

        withInvoke = Parser.V3.AttachInvoke(descriptorsFiltered, resolved[Resolved], attachContext),

        nav = NavTable.Build(withInvoke, enumerated[Diagnostics], options)
    in
        nav;
