let
// @import-assertions

    // FastAPI's own output, shortened. It writes an optional value as anyOf: [string, null], with
    // the enum and maximum inside and the default outside. The flag parameter was added by hand.
    spec = Json.Document("{""openapi"":""3.1.0"",""info"":{""title"":""t"",""version"":""1""},""servers"":[{""url"":""https://example.com""}],""paths"":{""/items"":{""get"":{""summary"":""Items"",""operationId"":""listItems"",""parameters"":[{""name"":""category"",""in"":""query"",""required"":true,""schema"":{""type"":""string""}},{""name"":""q"",""in"":""query"",""required"":false,""schema"":{""anyOf"":[{""type"":""string""},{""type"":""null""}]}},{""name"":""min_price"",""in"":""query"",""required"":false,""schema"":{""anyOf"":[{""type"":""number""},{""type"":""null""}]}},{""name"":""in_stock"",""in"":""query"",""required"":false,""schema"":{""anyOf"":[{""type"":""boolean""},{""type"":""null""}]}},{""name"":""since"",""in"":""query"",""required"":false,""schema"":{""anyOf"":[{""type"":""string"",""format"":""date""},{""type"":""null""}]}},{""name"":""sort"",""in"":""query"",""required"":false,""schema"":{""anyOf"":[{""$ref"":""#/components/schemas/Sort""},{""type"":""null""}]}},{""name"":""order"",""in"":""query"",""required"":false,""schema"":{""anyOf"":[{""enum"":[""asc"",""desc""],""type"":""string""},{""type"":""null""}],""default"":""asc""}},{""name"":""ranked"",""in"":""query"",""required"":false,""schema"":{""$ref"":""#/components/schemas/Sort"",""default"":""name""}},{""name"":""tag"",""in"":""query"",""required"":false,""schema"":{""anyOf"":[{""type"":""array"",""items"":{""type"":""string""}},{""type"":""null""}]}},{""name"":""ref"",""in"":""query"",""required"":false,""schema"":{""anyOf"":[{""type"":""integer""},{""type"":""string""},{""type"":""null""}]}},{""name"":""skip"",""in"":""query"",""required"":false,""schema"":{""type"":""integer"",""default"":0}},{""name"":""limit"",""in"":""query"",""required"":false,""schema"":{""anyOf"":[{""type"":""integer"",""maximum"":20,""minimum"":1},{""type"":""null""}],""default"":10}},{""name"":""x-team"",""in"":""header"",""required"":false,""schema"":{""anyOf"":[{""type"":""string""},{""type"":""null""}]}},{""name"":""flag"",""in"":""query"",""schema"":{""type"":[""integer"",""string""]}}],""responses"":{""200"":{""description"":""Successful Response"",""content"":{""application/json"":{""schema"":{""type"":""array"",""items"":{""$ref"":""#/components/schemas/Item""}}}}}}}}},""components"":{""schemas"":{""Sort"":{""type"":""string"",""enum"":[""name"",""price""]},""Item"":{""properties"":{""id"":{""type"":""integer""},""name"":{""type"":""string""},""price"":{""anyOf"":[{""type"":""number""},{""type"":""null""}]},""added"":{""anyOf"":[{""type"":""string"",""format"":""date-time""},{""type"":""null""}]}},""type"":""object"",""required"":[""id"",""name""]}}}}"),

    enumerated = Parser.Enumerate(spec, Diagnostics.New())[Descriptors],
    parameter = (n) => List.First(List.Select(enumerated{0}[Parameters], each [Name] = n)),
    endpoint = Parser.AttachInvoke(enumerated, spec, [
        BaseUrl = "https://example.com",
        // Sends the query back as the only row.
        Web = (url, query, headers) => [ Body = { [ sent = Text.FromBinary(Json.FromValue(query)), team = Record.FieldOrDefault(headers, "x-team", null) ] }, Headers = [] ],
        PaginationMode = "auto", MaxPages = 1, PaginationOverrides = []
    ]){0},
    arguments = Type.FunctionParameters(Value.Type(endpoint[Invoke])),
    accepts = (n, t) => Type.Is(t, Record.Field(arguments, n)) and Type.Is(Record.Field(arguments, n), type nullable t),
    isAny = (n) => Type.Is(type any, Record.Field(arguments, n)),
    dropdown = (n) => Record.FieldOrDefault(Value.Metadata(Record.Field(arguments, n)), "Documentation.AllowedValues", null),
    sample = (n) => Record.FieldOrDefault(Value.Metadata(Record.Field(arguments, n)), "Documentation.SampleValues", null),

    // Arguments are the required one, then the document's order without skip and limit.
    sent = Json.Document(endpoint[Invoke]("books", "abc", 1.5, true, #date(2026, 12, 27), "price", "desc", null, { "a", "b" }, "x1", null, "blue"){0}[sent]),
    team = endpoint[Invoke]("books", "abc", null, null, null, null, null, null, null, null, null, "blue"){0}[team],

    facts = {
        Fact("optional text",                   true, accepts("q", type text)),
        Fact("optional number",                 true, accepts("min_price", type number)),
        Fact("optional true/false",             true, accepts("in_stock", type logical)),
        Fact("optional date",                   true, accepts("since", type date)),
        Fact("optional header",                 true, accepts("x-team", type text)),
        Fact("optional list takes any",         true, isAny("tag")),
        Fact("integer or text takes any",       true, isAny("ref")),
        Fact("a list of types takes any",       true, isAny("flag")),
        Fact("optional enum is a dropdown",     { "name", "price" }, dropdown("sort")),
        Fact("optional literal is a dropdown",  { "asc", "desc" }, dropdown("order")),
        Fact("enum with a default",             { "name", "price" }, dropdown("ranked")),
        Fact("default beside anyOf",            { "asc" }, sample("order")),
        Fact("default beside $ref",             { "name" }, sample("ranked")),
        Fact("skip and limit page",             "offset", endpoint[Pagination][Mode]),
        Fact("maximum inside anyOf",            20, parameter("limit")[Maximum]),
        Fact("page size stays within it",       20, endpoint[Pagination][Config][PageSize]),
        Fact("values are sent",                 { "books", "abc", "1.5", "true", "2026-12-27", "price", "desc", { "a", "b" }, "x1" },
            List.Transform({ "category", "q", "min_price", "in_stock", "since", "sort", "order", "tag", "ref" }, each Record.Field(sent, _))),
        Fact("header is sent",                  "blue", team)
    }
in
    #"Facts.Summarize"(facts)
