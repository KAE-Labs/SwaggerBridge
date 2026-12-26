// credential: Anonymous https://techdocs.gbif.org/openapi/occurrence.json
let
// @import-assertions
    // OpenAPI 3.1, with an endpoint that takes about 150 parameters.
    nav = SwaggerBridgeGeneric.Contents("https://techdocs.gbif.org/openapi/occurrence.json", null, 2),
    occurrences = nav{[Name = "searchOccurrence"]}[Data](),

    facts = {
        Fact("Lists endpoints",       true, Table.RowCount(nav) > 40),
        Fact("Two pages, no repeats", 100, List.Count(List.Distinct(occurrences[key])))
    }
in
    #"Facts.Summarize"(facts)
