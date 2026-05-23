let
// @import-assertions

    diags0 = Diagnostics.New(),

    map = (schema) => TypeMapping.Map(schema, diags0)[Type],

    facts = {
        Fact("string -> text",          type text,    map([ #"type" = "string" ])),
        Fact("integer -> Int64.Type",   Int64.Type,   map([ #"type" = "integer" ])),
        Fact("number -> number",        type number,  map([ #"type" = "number" ])),
        Fact("boolean -> logical",      type logical, map([ #"type" = "boolean" ])),
        Fact("date-time -> datetimezone", type datetimezone, map([ #"type" = "string", format = "date-time" ])),
        Fact("date -> date",            type date,    map([ #"type" = "string", format = "date" ])),
        Fact("unknown type -> any",     type any,     map([ #"type" = "fictitious" ])),
        Fact("no type field -> any",    type any,     map([ description = "no type" ]))
    }
in
    #"Facts.Summarize"(facts)
