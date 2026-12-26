// credential: Anonymous https://api.crossref.org/swagger-docs
let
// @import-assertions
    // Swagger 2.0, with the rows two levels down (message > items).
    nav = SwaggerBridgeGeneric.Contents("https://api.crossref.org/swagger-docs", null, 2),
    journals = nav{[Name = "getJournals"]}[Data](),

    facts = {
        Fact("Two pages, no repeats", 100, Table.RowCount(Table.Distinct(Table.SelectColumns(journals, { "title", "ISSN" })))),
        Fact("Rows are journals",     true, List.Contains(Table.ColumnNames(journals), "publisher"))
    }
in
    #"Facts.Summarize"(facts)
