// credential: Anonymous http://localhost:8099/specs/
let
// @import-assertions
    nav = SwaggerBridgeGeneric.Contents("http://localhost:8099/specs/main.json"),
    rows = nav{[Name = "listTyped"]}[Data](),
    schema = (t) => let s = Table.Schema(t) in Record.FromList(s[TypeName], s[Name]),
    types = schema(rows),
    noRows = nav{[Name = "listNoRows"]}[Data](),

    facts = {
        Fact("integer",                       "Int64.Type", types[id]),
        Fact("number behind a $ref",          "Number.Type", types[price]),
        Fact("text from allOf",               "Text.Type", types[name]),
        Fact("boolean",                       "Logical.Type", types[active]),
        Fact("date",                          #date(2026, 1, 31), rows{0}[day]),
        Fact("date column",                   "Date.Type", types[day]),
        Fact("date-time with offsets",        #datetimezone(2026, 1, 31, 10, 0, 0.123, 2, 0), rows{1}[at]),
        Fact("Z means UTC",                   #datetimezone(2026, 1, 31, 10, 0, 0, 0, 0), rows{0}[at]),
        Fact("date-time without an offset isn't given one", #datetime(2026, 1, 31, 10, 0, 0), rows{0}[local]),
        Fact("anyOf with null",               "Text.Type", types[note]),
        Fact("a column of nulls",             "Int64.Type", types[never]),
        Fact("integer with decimals keeps them", {1.5, 2}, rows[wrongInt]),
        Fact("integer with decimals is a number", "Number.Type", types[wrongInt]),
        Fact("mixed values are left alone",   {"n/a", 3}, rows[wrongNumber]),
        Fact("mixed column has no type",      "Any.Type", types[wrongNumber]),
        Fact("ambiguous dates are left alone", {"01/02/2026", "2026-02-01"}, rows[wrongDate]),
        Fact("nested values are left alone",  [x = 1], rows{0}[nested]),
        Fact("undeclared columns are kept",   {1, "x"}, rows[undeclared]),
        Fact("list of plain values",          "Text.Type", schema(nav{[Name = "listTags"]}[Data]())[Value]),
        Fact("no rows still has columns",     "Date.Type", schema(noRows)[day]),
        Fact("no rows is empty",              0, Table.RowCount(noRows))
    }
in
    #"Facts.Summarize"(facts)
