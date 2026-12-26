// credential: Key http://localhost:8099/key/
// credential: UsernamePassword http://localhost:8099/basic/
let
// @import-assertions
    whoami = (spec, optional location) => SwaggerBridgeGeneric.Contents("http://localhost:8099/" & spec, null, null, location){[Name = "whoami"]}[Data](),

    facts = {
        Fact("API key in a header",       true, whoami("key/header.json"){0}[ok]),
        Fact("API key in the query",      true, whoami("key/query.json"){0}[ok]),
        Fact("Bearer token from the document", true, whoami("key/bearer.json"){0}[ok]),
        Fact("Bearer chosen by the user", true, whoami("key/bearer.json", "Bearer"){0}[ok]),
        Fact("Basic",                     true, whoami("basic/basic.json"){0}[ok])
    }
in
    #"Facts.Summarize"(facts)
