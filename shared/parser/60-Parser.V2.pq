// Parser.V2 — Swagger 2.0 specs.
// Strategy: delegate to Power Query's built-in OpenApi.Document, then post-process for pagination + diagnostics.
// Lineage: samples/OpenApiSample/OpenApiSample.pq.
//
// Why OpenApi.Document for v2:
//   - It already implements the full v2 walk: paths, parameters, response schemas, nav-table construction.
//   - We pass ManualCredentials = true so the connector controls auth via Headers (spec §10.1).

shared Parser.V2.Parse = (spec as binary, options as record) as table =>
    let
        // OpenApi.Document returns a nav table directly.
        documentOptions = [
            ManualCredentials  = true,
            Headers            = options[Headers],
            Query              = options[Query],
            IncludeMoreColumns = if Record.HasFields(options, {"IncludeMoreColumns"}) then options[IncludeMoreColumns] else false,
            IncludeExtensions  = if Record.HasFields(options, {"IncludeExtensions"}) then options[IncludeExtensions]  else false
        ],
        rawNav = OpenApi.Document(spec, documentOptions),

        // Diagnostics start empty for V2 (OpenApi.Document does its own thing internally).
        diags0 = Diagnostics.New(),

        // Post-process: wrap each row's Data function to apply pagination + MaxPages.
        // For v1, we accept OpenApi.Document's behavior verbatim and only override when PaginationMode != "auto".
        // The auto-pagination path defers to OpenApi.Document's built-in heuristic.
        wrapped =
            if options[PaginationMode] = "auto" and options[MaxPages] = null then
                rawNav
            else
                Parser.V2._WrapRowsWithPagination(rawNav, options),

        // Inject diagnostics row if needed (V2 rarely produces warnings, but the pipeline supports it).
        navOut =
            if not options[SuppressDiagnosticsRow] and Diagnostics.HasWarnings(diags0) then
                Parser.V2._PrependDiagnosticsRow(wrapped, diags0)
            else
                wrapped
    in
        navOut;

shared Parser.V2._WrapRowsWithPagination = (nav as table, options as record) as table =>
    // Placeholder for v1: return as-is; future enhancement is to wrap each [Data] function
    // with Pagination.MakePager(options[PaginationMode], ...). The wrapping must preserve
    // the function's type so the nav-table preview still works.
    nav;

shared Parser.V2._PrependDiagnosticsRow = (nav as table, diags as record) as table =>
    let
        diagRow = #table(
            type table [Name = text, Data = any, ItemKind = text, ItemName = text, IsLeaf = logical],
            { { "!_Diagnostics", Diagnostics.ToSentinelTable(diags), "Table", "Diagnostics", true } }
        ),
        combined = Table.Combine({ diagRow, nav })
    in
        combined;
