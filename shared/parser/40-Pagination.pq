// Pagination — works out how an endpoint pages, then walks the pages.
//
// Surface API:
//   Pagination.Detect(endpoint, spec)         -> [Mode, Confidence, Config]   from the OpenAPI document
//   Pagination.ConfigFor(mode, endpoint)      -> [Mode, Confidence, Config]   for a mode the user picked
//   Pagination.MakePager(mode, config, fetch) -> (previous) => table | null
//   Pagination.PositionParams(config)         -> list of parameter names the pager controls
//
// fetch is (query as record, url as nullable text) => [Body, Headers]. url is null for the
// endpoint itself, or the next-page URL the API supplied.
//
// Modes: page, offset, cursor, link (only follow links the API supplies), none (one request).
// In every mode except none, a next link in the response wins over counting: it is the API
// stating where the next page is.

shared Pagination.Modes = { "page", "offset", "cursor", "link", "none" };

shared Pagination.PageParamPairs   = { {"page", "per_page"}, {"page", "page_size"}, {"page", "pageSize"}, {"page", "limit"}, {"page", "size"} };
shared Pagination.OffsetParamPairs = { {"offset", "limit"}, {"skip", "take"}, {"skip", "limit"}, {"offset", "rows"} };
shared Pagination.CursorParamNames = { "cursor", "after", "pageToken", "page_token", "next_token", "nextToken", "starting_after" };
shared Pagination.CursorRespFields = { "next_cursor", "nextCursor", "next_page_token", "nextPageToken", "next_token", "nextToken", "has_more", "next" };
shared Pagination.DefaultPageSize  = 50;
shared Pagination.MaxPageSize      = 100;

// Fields that commonly wrap the rows, and the objects that commonly wrap the paging details.
Pagination._RowFields     = { "data", "items", "results", "records", "value", "values", "entries", "features" };
// Objects that hold the rows one level further down, as in { "message": { "items": [...] } }.
shared Pagination.WrapperFields = { "data", "message", "result", "results", "response", "payload", "body" };
Pagination._CountFields   = { "total_count", "totalCount", "total", "count" };
Pagination._DetailObjects = { "meta", "metadata", "paging", "pagination", "response_metadata", "page_info", "pageInfo", "cursors" };
Pagination._NextFields    = { "@odata.nextLink", "nextLink", "next_page_url", "next_url", "next" };

shared Pagination.Detect = (endpoint as record, spec as record) as record =>
    let
        schema = endpoint[ResponseSchema],
        isListSchema = (p) => p is record and Record.FieldOrDefault(p, "type", null) = "array",
        declared = Record.FieldOrDefault(schema, "properties", []),
        properties = if declared is record then
                         Pagination._Unwrap(declared, isListSchema, each if _ is record then Record.FieldOrDefault(_, "properties", null) else null)
                     else [],
        fieldNames = Record.FieldNames(properties),
        isListField = (n) => isListSchema(Record.Field(properties, n)),
        returnsRows = Record.FieldOrDefault(schema, "type", null) = "array"
                   or Pagination._RowField(fieldNames, isListField) <> null,

        page   = Pagination.ConfigFor("page", endpoint),
        offset = Pagination.ConfigFor("offset", endpoint),
        cursor = Pagination.ConfigFor("cursor", endpoint),
        hasLinkExt = Record.HasFields(spec, {"x-link-pagination"}) or Record.HasFields(endpoint, {"x-link-pagination"}),
        cursorField = List.First(List.Select(Pagination.CursorRespFields, each List.Contains(fieldNames, _)), null)
    in
        if hasLinkExt then [ Mode = "link", Confidence = "high", Config = [] ]
        else if page[Mode] = "page" and returnsRows then page
        else if offset[Mode] = "offset" and returnsRows then offset
        else if cursor[Mode] = "cursor" and cursorField <> null then
            cursor & [ Config = cursor[Config] & [ CursorField = cursorField ] ]
        // Checked before the medium-confidence cursor, which would otherwise hide the conflict.
        else if page[Mode] = "page" and cursor[Mode] = "cursor" then
            [ Mode = "ambiguous", Confidence = "low", Config = [ Seen = { "page-pair", "cursor-param" } ] ]
        else if cursor[Mode] = "cursor" then cursor & [ Confidence = "medium" ]
        else if List.Contains(fieldNames, "next") then [ Mode = "link", Confidence = "medium", Config = [] ]
        else [ Mode = "none", Confidence = "high", Config = [] ];

// The connector's paging choice applies to every endpoint, and most APIs have some that don't
// page. An endpoint without the parameters a mode needs gets a single request.
shared Pagination.ConfigFor = (mode as text, endpoint as record) as record =>
    let
        parameters = endpoint[Parameters],
        names = List.Transform(parameters, each [Name]),
        has = (pair) => List.Contains(names, pair{0}) and List.Contains(names, pair{1}),
        pair = List.First(List.Select(if mode = "page" then Pagination.PageParamPairs else Pagination.OffsetParamPairs, has), null),
        cursorParam = List.First(List.Select(Pagination.CursorParamNames, each List.Contains(names, _)), null),
        param = (n) => List.First(List.Select(parameters, each [Name] = n)),
        maximum = Record.FieldOrDefault(param(pair{1}), "Maximum", null),
        size = if maximum is number then List.Min({ maximum, Pagination.MaxPageSize }) else Pagination.DefaultPageSize,
        zeroBased = Record.FieldOrDefault(param(pair{0}), "Default", null) = 0,
        result = (config) => [ Mode = mode, Confidence = "high", Config = config ]
    in
        if mode = "page" and pair <> null then
            result([ Param = pair{0}, SizeParam = pair{1}, PageSize = size, Start = if zeroBased then 0 else 1 ])
        else if mode = "offset" and pair <> null then
            result([ OffsetParam = pair{0}, LimitParam = pair{1}, PageSize = size ])
        else if mode = "cursor" and cursorParam <> null then
            result([ CursorParam = cursorParam, CursorField = null ])
        else if mode = "link" then result([])
        else [ Mode = "none", Confidence = "high", Config = [] ];

shared Pagination.PositionParams = (config as record) as list =>
    List.RemoveNulls(List.Transform({ "Param", "OffsetParam", "CursorParam" }, each Record.FieldOrDefault(config, _, null)));

shared Pagination.MakePager = (mode as text, config as record, fetch as function) as function =>
    if mode = "ambiguous" then
        (previous) => error [
            Reason = "SwaggerBridge.PaginationAmbiguous",
            Message = "This endpoint accepts both page and cursor parameters. Choose a Pagination mode when connecting.",
            Detail = config
        ]
    else if not List.Contains(Pagination.Modes, mode) then
        error "Pagination.MakePager: unknown mode " & mode
    else (previous) =>
        let
            isFirst = previous = null,
            state = if isFirst then [ Query = Pagination._FirstQuery(mode, config), Url = null, Seen = 0, PageRows = null, Rows = null ]
                    else Value.Metadata(previous)[Next],
            attempt = try fetch(state[Query], state[Url]),
            // Counting past the last page is a 404 on some APIs. That is the end, not a failure.
            pastEnd = attempt[HasError] and not isFirst and state[Url] = null
                  and (try attempt[Error][Detail][Status] otherwise null) = 404,
            response = if attempt[HasError] then error attempt[Error] else attempt[Value],
            page = if response[Body] is record then
                       response & [ Body = Pagination._Unwrap(response[Body], each _ is list, each _) ]
                   else response,
            rows = Pagination._Rows(page[Body]),
            // An API that ignores the paging parameters returns the same page forever.
            repeated = not isFirst and rows = state[Rows],
            next = Pagination._Next(mode, config, page, rows, state)
        in
            if state = null or pastEnd or repeated then null
            else Pagination._ToTable(rows) meta [ Next = next ];

Pagination._FirstQuery = (mode as text, config as record) as record =>
    if mode = "page" then Record.FromList({ config[Start]? ?? 1, config[PageSize] }, { config[Param], config[SizeParam] })
    else if mode = "offset" then Record.FromList({ 0, config[PageSize] }, { config[OffsetParam], config[LimitParam] })
    else [];

// Where the next page is, or null when this is the last one.
Pagination._Next = (mode as text, config as record, page as record, rows as list, state as record) as nullable record =>
    let
        count = List.Count(rows),
        seen = state[Seen] + count,
        body = page[Body],
        go = (query, url) => [ Query = query, Url = url, Seen = seen, PageRows = state[PageRows] ?? count, Rows = rows ],
        link = Pagination._LinkHeader(page[Headers]),
        bodyNext = Pagination._BodyNext(body),
        // The API may cap the page size below what was asked for, so a page only counts as
        // short compared with the first page, not with the requested size.
        isShort = count = 0 or (state[PageRows] <> null and count < state[PageRows]),
        position = if mode = "page" then config[Param] else config[OffsetParam],
        advance = if mode = "page" then Record.Field(state[Query], position) + 1 else seen,
        cursor = Pagination._Cursor(config, body, rows)
    in
        if mode = "none" then null
        else if link[Next] <> null then go([], link[Next])
        else if link[IsPaged] then null
        else if bodyNext[Url] <> null then go([], bodyNext[Url])
        else if bodyNext[IsLast] then null
        else if mode = "page" or mode = "offset" then
            if isShort then null else go(Record.TransformFields(state[Query], { position, each advance }), null)
        else if mode = "cursor" and cursor <> null then go(Record.FromList({ cursor }, { config[CursorParam] }), null)
        else null;

Pagination._Cursor = (config as record, body as any, rows as list) as any =>
    let
        named = config[CursorField],
        found = Pagination._Find(body, if named = null then Pagination.CursorRespFields else { named }),
        last = List.Last(rows)
    in
        // Stripe style: has_more says whether to continue, and the last id is the cursor.
        if found = true then (if last is record then Record.FieldOrDefault(last, "id", null) else null)
        else if found = false or found = "" then null
        else if found is text or found is number then found
        else null;

// First non-null value among the named fields, at the top level or inside a paging object.
Pagination._Find = (body as any, names as list) as any =>
    let
        pick = (r) => List.First(List.RemoveNulls(List.Transform(names, each Record.FieldOrDefault(r, _, null))), null),
        nested = List.Select(List.Transform(Pagination._DetailObjects, each Record.FieldOrDefault(body, _, null)), each _ is record)
    in
        if not (body is record) then null
        else pick(body) ?? List.First(List.RemoveNulls(List.Transform(nested, pick)), null);

// [Url, IsLast]: a next-page URL in the body, or an explicit null saying there isn't one.
Pagination._BodyNext = (body as any) as record =>
    let
        containers = if body is record then
                         List.Select({ body } & List.Transform({ "links", "_links" } & Pagination._DetailObjects,
                             each Record.FieldOrDefault(body, _, null)), each _ is record)
                     else {},
        values = List.Combine(List.Transform(containers, (c) =>
                     List.Transform(List.Select(Pagination._NextFields, each Record.HasFields(c, {_})), each Record.Field(c, _)))),
        toUrl = (v) => let t = if v is record then Record.FieldOrDefault(v, "href", null) else v in
                    if t is text and (Text.StartsWith(t, "http") or Text.StartsWith(t, "/") or Text.StartsWith(t, "?")) then t else null,
        url = List.First(List.RemoveNulls(List.Transform(values, toUrl)), null)
    in
        [ Url = url, IsLast = not List.IsEmpty(values) and List.IsEmpty(List.RemoveNulls(values)) ];

// RFC 8288 Link header -> [Next = url or null, IsPaged = whether it describes pages at all].
Pagination._LinkHeader = (headers as record) as record =>
    let
        name = List.First(List.Select(Record.FieldNames(headers), each Text.Lower(_) = "link"), null),
        header = if name = null then "" else Text.From(Record.Field(headers, name)),
        // Split on "<" rather than ",": a URL may contain commas.
        entries = List.Transform(List.Skip(Text.Split(header, "<"), 1), each
            [ Url = Text.BeforeDelimiter(_, ">"), Rel = Text.Remove(Text.Lower(Text.AfterDelimiter(_, ">")), { """", " " }) ]),
        withRel = (rel) => List.Select(entries, each Text.Contains([Rel], "rel=" & rel)),
        next = List.First(withRel("next"), null)
    in
        [ Next = if next = null then null else next[Url],
          IsPaged = List.AnyTrue(List.Transform({ "next", "prev", "first", "last" }, each not List.IsEmpty(withRel(_)))) ];

shared Pagination._Rows = (body as any) as list =>
    let
        field = Pagination._RowField(Record.FieldNames(body), each Record.Field(body, _) is list)
    in
        if body = null then {}
        else if body is list then body
        else if body is record and field <> null then Record.Field(body, field)
        else { body };

// Merges a wrapper object that holds the rows into the object around it, so that rows and paging
// details are found at either level. Works on a response body and on a schema's properties:
// isList says whether a field is a list, open returns an object field's own fields.
Pagination._Unwrap = (fields as record, isList as function, open as function) as record =>
    let
        holdsRows = (r) => Pagination._RowField(Record.FieldNames(r), each isList(Record.Field(r, _))) <> null,
        wrapper = List.First(List.Select(Pagination.WrapperFields, (n) =>
            let inner = open(Record.FieldOrDefault(fields, n, null)) in inner is record and holdsRows(inner)), null)
    in
        // An object with an id is itself the row.
        if Record.HasFields(fields, {"id"}) or holdsRows(fields) or wrapper = null then fields
        else Record.RemoveFields(fields, {wrapper}) & open(Record.Field(fields, wrapper));

// The field that holds the rows, or null if the object is itself the row. An object with an id
// is a record that happens to contain a list (an order with items), so it is kept whole.
Pagination._RowField = (names as list, isList as function) as nullable text =>
    let
        lists = List.Select(names, isList),
        known = List.First(List.Select(Pagination._RowFields, each List.Contains(lists, _)), null)
    in
        if List.Contains(names, "id") then null
        else if known <> null then known
        else if List.Count(lists) = 1 and List.ContainsAny(names, Pagination._CountFields) then lists{0}
        else null;

// Table.FromRecords drops columns the first record doesn't have, so the columns are the union.
shared Pagination._ToTable = (rows as list) as table =>
    let
        records = List.Transform(rows, each if _ is record then _ else [ Value = _ ]),
        columns = List.Distinct(List.Combine(List.Transform(records, Record.FieldNames)))
    in
        if List.IsEmpty(records) then #table({}, {}) else Table.FromRecords(records, columns, MissingField.UseNull);
