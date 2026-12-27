// credential: Anonymous https://petstore3.swagger.io/api/v3/openapi.json
let
// @import-assertions
    nav = SwaggerBridgeGeneric.Contents("https://petstore3.swagger.io/api/v3/openapi.json"),
    pets = nav{[Name = "findPetsByStatus"]}[Data]("available"),

    facts = {
        Fact("Lists 8 GET endpoints and the tables folder", 9, Table.RowCount(nav)),
        Fact("findPetsByStatus has rows",   true, Table.RowCount(pets) > 0),
        Fact("Rows are pets",               true, List.Contains(Table.ColumnNames(pets), "photoUrls"))
    }
in
    #"Facts.Summarize"(facts)
