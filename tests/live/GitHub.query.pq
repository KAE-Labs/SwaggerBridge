// credential: Anonymous https://raw.githubusercontent.com/github/rest-api-description/main/descriptions/api.github.com/api.github.com.json
let
// @import-assertions
    // A 12 MB document with about 600 GET endpoints: also a check that size isn't a problem.
    nav = SwaggerBridgeGeneric.Contents("https://raw.githubusercontent.com/github/rest-api-description/main/descriptions/api.github.com/api.github.com.json", null, 2),
    issues = nav{[Name = "issues_list_for_repo"]}[Data]("microsoft", "vscode"),

    facts = {
        Fact("Lists hundreds of endpoints", true, Table.RowCount(nav) > 400),
        Fact("Two pages, no repeats",       100, List.Count(List.Distinct(issues[id])))
    }
in
    #"Facts.Summarize"(facts)
