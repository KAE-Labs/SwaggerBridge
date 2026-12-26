let
// @import-assertions
    at = "https://h.example/docs/openapi.json",
    v3 = (server) => Parser.BaseUrl([ openapi = "3.0.0", servers = { server } ], at),

    facts = {
        Fact("Absolute server is kept",       "https://api.example/v1", v3([ url = "https://api.example/v1" ])),
        Fact("Root-relative server",          "https://h.example/api/v3", v3([ url = "/api/v3" ])),
        Fact("Server variables use defaults", "https://eu.example/v2",
             v3([ url = "https://{region}.example/{ver}", variables = [ region = [ default = "eu" ], ver = [ default = "v2" ] ] ])),
        Fact("No servers means the document's host", "https://h.example/", Parser.BaseUrl([ openapi = "3.0.0" ], at)),
        Fact("2.0 prefers https",             "https://api.example/v2",
             Parser.BaseUrl([ swagger = "2.0", host = "api.example", basePath = "/v2", schemes = { "http", "https" } ], at)),
        Fact("2.0 without a host",            "https://h.example/v2", Parser.BaseUrl([ swagger = "2.0", basePath = "/v2" ], at))
    }
in
    #"Facts.Summarize"(facts)
