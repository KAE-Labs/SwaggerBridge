// credential: Anonymous https://petstore3.swagger.io/api/v3/openapi.json
// credential: Anonymous https://petstore3.swagger.io/api/v3/openapi.yaml
let
// @import-assertions
    // The same document in both formats.
    connect = (format) => SwaggerBridgeGeneric.Contents("https://petstore3.swagger.io/api/v3/openapi." & format),
    nav = connect("yaml"),
    pets = nav{[Name = "findPetsByStatus"]}[Data]("available"),

    facts = {
        Fact("Same endpoints as the JSON", connect("json")[Name], nav[Name]),
        Fact("Rows load",                  true, Table.RowCount(pets) > 0),
        Fact("id is a whole number",       "Int64.Type", Table.Schema(pets){[Name = "id"]}[TypeName])
    }
in
    #"Facts.Summarize"(facts)
