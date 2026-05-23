// Tier 2: hits petstore3.swagger.io directly. No auth required.
// Pre-req: dist/SwaggerBridgeGeneric.mez built; pqtest credentials set to Anonymous for the Swagger URL.

let
    assertions = Expression.Evaluate(Text.FromBinary(File.Contents("tests/parser/_assertions.pq")), #shared),
    Fact = assertions[Fact],
    Summarize = Record.Field(assertions, "Facts.Summarize"),

    nav = SwaggerBridgeGeneric.Contents(
        "https://petstore3.swagger.io/api/v3/openapi.json",
        "Auto",   // paginationMode
        2,        // maxPages
        null
    ),

    names = Table.Column(nav, "Name"),

    findAvailable = nav{[Name = "findPetsByStatus"]}[Data]("available"),

    facts = {
        Fact("Nav has at least 10 endpoints",      true, Table.RowCount(nav) >= 10),
        Fact("findPetsByStatus present",           true, List.Contains(names, "findPetsByStatus")),
        Fact("findPetsByStatus returns a table",   true, findAvailable is table),
        Fact("findPetsByStatus has rows",          true, Table.RowCount(findAvailable) > 0)
    }
in
    Summarize(facts)
