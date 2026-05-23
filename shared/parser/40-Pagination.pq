// Pagination — detection ladder + factory.
// Surface API:
//   Pagination.Detect(endpoint, spec)              -> [Mode, Confidence, Config]
//   Pagination.MakePager(mode, config, fetch)      -> function suitable for Table.GenerateByPage
//   Pagination.Modes                               -> list of supported mode strings
//
// Detection signal hierarchy (high -> medium -> low) per spec §6.1.

shared Pagination.Modes = { "page", "offset", "cursor", "link", "none" };

shared Pagination.PageParamPairs   = { {"page", "per_page"}, {"page", "page_size"}, {"page", "limit"} };
shared Pagination.OffsetParamPairs = { {"offset", "limit"}, {"skip", "take"} };
shared Pagination.CursorParamNames = { "cursor", "after", "before", "pageToken", "next_token", "starting_after" };
shared Pagination.CursorRespFields = { "next_cursor", "next_page_token", "has_more", "next" };

shared Pagination.Detect = (endpoint as record, spec as record) as record =>
    let
        paramNames = List.Transform(endpoint[Parameters], each [Name]),
        respIsArray = Record.FieldOrDefault(endpoint[ResponseSchema], "type", null) = "array",

        // High-confidence: page param pair + array response
        pagePair = List.First(
            List.Select(Pagination.PageParamPairs,
                each List.Contains(paramNames, _{0}) and List.Contains(paramNames, _{1})),
            null),

        // High-confidence: offset param pair + array response
        offsetPair = List.First(
            List.Select(Pagination.OffsetParamPairs,
                each List.Contains(paramNames, _{0}) and List.Contains(paramNames, _{1})),
            null),

        // Cursor: cursor-shaped param + matching response field
        cursorParam = List.First(List.Select(Pagination.CursorParamNames, each List.Contains(paramNames, _)), null),
        responseFieldNames =
            if Record.FieldOrDefault(endpoint[ResponseSchema], "properties", null) <> null then
                Record.FieldNames(endpoint[ResponseSchema][properties])
            else
                {},
        cursorRespField = List.First(
            List.Select(Pagination.CursorRespFields, each List.Contains(responseFieldNames, _)),
            null),

        // Link header (declared via vendor extension)
        hasLinkExt = Record.HasFields(spec, {"x-link-pagination"})
                  or Record.HasFields(endpoint, {"x-link-pagination"}),

        result =
            if hasLinkExt then
                [ Mode = "link", Confidence = "high", Config = [] ]
            else if pagePair <> null and respIsArray then
                [ Mode = "page", Confidence = "high",
                  Config = [ Param = pagePair{0}, SizeParam = pagePair{1}, PageSize = 50 ] ]
            else if offsetPair <> null and respIsArray then
                [ Mode = "offset", Confidence = "high",
                  Config = [ OffsetParam = offsetPair{0}, LimitParam = offsetPair{1}, PageSize = 50 ] ]
            else if cursorParam <> null and cursorRespField <> null then
                [ Mode = "cursor", Confidence = "high",
                  Config = [ CursorParam = cursorParam, CursorField = cursorRespField ] ]
            // Conflict: both page and cursor signals — check before medium-cursor so this
            // isn't masked by the medium-cursor branch (which would fire on any cursor param).
            else if pagePair <> null and cursorParam <> null then
                [ Mode = "ambiguous", Confidence = "low",
                  Config = [ Seen = { "page-pair", "cursor-param" } ] ]
            // Medium: cursor param without matching response field (and no page-pair conflict)
            else if cursorParam <> null and cursorRespField = null then
                [ Mode = "cursor", Confidence = "medium",
                  Config = [ CursorParam = cursorParam, CursorField = "next" ] ]
            // Medium: response has 'next' but no matching request param
            else if List.Contains(responseFieldNames, "next") and cursorParam = null then
                [ Mode = "cursor", Confidence = "medium",
                  Config = [ CursorParam = "cursor", CursorField = "next" ] ]
            else
                [ Mode = "none", Confidence = "high", Config = [] ]
    in
        result;

// Factory: returns a getNextPage(previous) suitable for Table.GenerateByPage.
// 'fetch' is a function: (urlOverrides as record) -> [Body, Headers] where Body is the parsed JSON record.
shared Pagination.MakePager = (mode as text, config as record, fetch as function) as function =>
    if mode = "none" then
        (previous) => if previous = null then Pagination._OneShot(fetch) else null
    else if mode = "page" then
        Pagination._PagerForPage(config, fetch)
    else if mode = "offset" then
        Pagination._PagerForOffset(config, fetch)
    else if mode = "cursor" then
        Pagination._PagerForCursor(config, fetch)
    else if mode = "link" then
        Pagination._PagerForLink(config, fetch)
    else if mode = "ambiguous" then
        (previous) => error [
            Reason = "SwaggerBridge.PaginationAmbiguous",
            Message = "Pagination is ambiguous for this endpoint. Override via PaginationOverrides.",
            Detail = config
        ]
    else
        error "Pagination.MakePager: unknown mode " & mode;

shared Pagination._OneShot = (fetch as function) =>
    let
        page = fetch([]),
        body = page[Body],
        rows = if body is record and Record.HasFields(body, {"data"}) then body[data]
               else if body is list then body
               else { body }
    in
        Table.FromRecords(rows) meta [NextLink = null];

shared Pagination._PagerForPage = (config as record, fetch as function) =>
    (previous) =>
        let
            pageNumber = if previous = null then 1 else Value.Metadata(previous)[NextPage]?,
            stop = pageNumber = null,
            result = if stop then null else
                let
                    overrides = Record.AddField(Record.AddField([], config[Param], pageNumber), config[SizeParam], config[PageSize]),
                    page = fetch(overrides),
                    body = page[Body],
                    rows = if body is list then body
                           else if body is record and Record.HasFields(body, {"data"}) then body[data]
                           else if body is record and Record.HasFields(body, {"items"}) then body[items]
                           else { body },
                    hasMore = List.Count(rows) >= config[PageSize],
                    next = if hasMore then pageNumber + 1 else null
                in
                    Table.FromRecords(rows) meta [NextPage = next]
        in
            result;

shared Pagination._PagerForOffset = (config as record, fetch as function) =>
    (previous) =>
        let
            offset = if previous = null then 0 else Value.Metadata(previous)[NextOffset]?,
            stop = offset = null,
            result = if stop then null else
                let
                    overrides = Record.AddField(Record.AddField([], config[OffsetParam], offset), config[LimitParam], config[PageSize]),
                    page = fetch(overrides),
                    body = page[Body],
                    rows = if body is list then body
                           else if body is record and Record.HasFields(body, {"data"}) then body[data]
                           else { body },
                    hasMore = List.Count(rows) >= config[PageSize],
                    next = if hasMore then offset + config[PageSize] else null
                in
                    Table.FromRecords(rows) meta [NextOffset = next]
        in
            result;

shared Pagination._PagerForCursor = (config as record, fetch as function) =>
    (previous) =>
        let
            cursor = if previous = null then null else Value.Metadata(previous)[NextCursor]?,
            firstPage = previous = null,
            stop = (not firstPage) and (cursor = null),
            result = if stop then null else
                let
                    overrides = if cursor <> null then Record.AddField([], config[CursorParam], cursor) else [],
                    page = fetch(overrides),
                    body = page[Body],
                    rows = if body is record and Record.HasFields(body, {"data"}) then body[data]
                           else if body is list then body
                           else { body },
                    next = if body is record then Record.FieldOrDefault(body, config[CursorField], null) else null
                in
                    Table.FromRecords(rows) meta [NextCursor = next]
        in
            result;

shared Pagination._PagerForLink = (config as record, fetch as function) =>
    (previous) =>
        let
            nextUrl = if previous = null then "" else Value.Metadata(previous)[NextUrl]?,
            firstPage = previous = null,
            stop = (not firstPage) and (nextUrl = null),
            result = if stop then null else
                let
                    page = fetch([]),         // first request uses base URL; subsequent uses NextUrl via fetch context
                    body = page[Body],
                    headers = page[Headers],
                    rows = if body is list then body else { body },
                    linkHeader = Record.FieldOrDefault(headers, "Link", ""),
                    next = Pagination._ParseLinkHeaderNext(linkHeader)
                in
                    Table.FromRecords(rows) meta [NextUrl = next]
        in
            result;

shared Pagination._ParseLinkHeaderNext = (linkHeader as text) as nullable text =>
    // Parses RFC 5988 Link header. Returns the URL of rel="next" if present.
    let
        entries = Text.Split(linkHeader, ","),
        next = List.First(List.Select(entries, each Text.Contains(_, "rel=""next""")), null)
    in
        if next = null then null
        else
            let
                trimmed = Text.Trim(next),
                lt = Text.PositionOf(trimmed, "<"),
                gt = Text.PositionOf(trimmed, ">")
            in
                if lt = -1 or gt = -1 then null
                else Text.Range(trimmed, lt + 1, gt - lt - 1);
