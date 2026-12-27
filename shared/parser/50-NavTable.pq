// NavTable — builds the nav table from a list of endpoint descriptors.
// Surface API:
//   NavTable.Build(descriptors, diagnostics, options) -> table
//   NavTable.ToNavigationTable(table, ...)            -> table   (the Microsoft helper, verbatim)
//
// Each descriptor has fields: Name, Method, Path, Parameters, ResponseType,
// Pagination, Deprecated, Description, OperationId, Invoke, and optionally
// IsTable and Table. Table is only read when it's opened: reading it calls the API.
//
// Gap B: each row's Data carries meta [Pagination, OperationId] so downstream
// code can read pagination metadata without re-inspecting the descriptor list.

// Endpoint names can't contain spaces, so this can't clash with one.
shared NavTable.TablesFolder = "Ready-to-load tables";

shared NavTable.Build = (descriptors as list, diagnostics as record, options as record) as table =>
    let
        // Rows for endpoints — attach pagination metadata on each Data value
        rows = List.Transform(descriptors, (d) =>
            [
                Name      = d[Name],
                Data      = d[Invoke] meta [
                                Pagination  = Record.FieldOrDefault(d, "Pagination",  null),
                                OperationId = Record.FieldOrDefault(d, "OperationId", null)
                            ],
                ItemKind  = "Function",
                ItemName  = "Function",
                IsLeaf    = true
            ]),

        // Endpoints that need no input also appear as tables. The functions keep their names and
        // place, because saved reports refer to them.
        tables = List.Transform(
            List.Select(descriptors, each Record.FieldOrDefault(_, "IsTable", false)),
            each [ Name = [Name], Data = [Table], ItemKind = "Table", ItemName = "Table", IsLeaf = true ]),
        folder = if List.IsEmpty(tables) then {} else { [
            Name     = NavTable.TablesFolder,
            Data     = NavTable.ToNavigationTable(Table.FromRecords(tables), {"Name"}, "Name", "Data", "ItemKind", "ItemName", "IsLeaf"),
            ItemKind = "Folder",
            ItemName = "Folder",
            IsLeaf   = false
        ] },

        // Optionally inject the diagnostics sentinel row at the top
        rowsWithDiag =
            if not options[SuppressDiagnosticsRow] and Diagnostics.HasWarnings(diagnostics) then
                { [
                    Name      = "!_Diagnostics",
                    Data      = Diagnostics.ToSentinelTable(diagnostics),
                    ItemKind  = "Table",
                    ItemName  = "Diagnostics",
                    IsLeaf    = true
                ] } & folder & rows
            else
                folder & rows,

        asTable = Table.FromRecords(rowsWithDiag),
        nav = NavTable.ToNavigationTable(asTable, {"Name"}, "Name", "Data", "ItemKind", "ItemName", "IsLeaf")
    in
        nav;

// Table.ToNavigationTable from https://github.com/microsoft/DataConnectors
// Copyright (c) Microsoft Corporation. MIT License; see THIRD-PARTY-NOTICES.md.
shared NavTable.ToNavigationTable = (
    table as table,
    keyColumns as list,
    nameColumn as text,
    dataColumn as text,
    itemKindColumn as text,
    itemNameColumn as text,
    isLeafColumn as text
) as table =>
    let
        tableType = Value.Type(table),
        newTableType = Type.AddTableKey(tableType, keyColumns, true) meta [
            NavigationTable.NameColumn  = nameColumn,
            NavigationTable.DataColumn  = dataColumn,
            NavigationTable.ItemKindColumn = itemKindColumn,
            Preview.DelayColumn = itemNameColumn,
            NavigationTable.IsLeafColumn = isLeafColumn
        ],
        navigationTable = Value.ReplaceType(table, newTableType)
    in
        navigationTable;
