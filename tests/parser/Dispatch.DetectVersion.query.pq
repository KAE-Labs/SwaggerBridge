let
// @import-assertions

    v2  = Text.ToBinary("{""swagger"":""2.0"",""paths"":{}}"),
    v30 = Text.ToBinary("{""openapi"":""3.0.3"",""paths"":{}}"),
    v31 = Text.ToBinary("{""openapi"":""3.1.0"",""paths"":{}}"),
    bad = Text.ToBinary("{""openapi"":""4.0""}"),

    facts = {
        Fact("Detect 2.0",  "2.0", SwaggerBridge.DetectVersion(v2)),
        Fact("Detect 3.0",  "3.0", SwaggerBridge.DetectVersion(v30)),
        Fact("Detect 3.1",  "3.1", SwaggerBridge.DetectVersion(v31)),
        Fact("Unsupported version throws",
             true,
             (try SwaggerBridge.DetectVersion(bad))[HasError])
    }
in
    #"Facts.Summarize"(facts)
