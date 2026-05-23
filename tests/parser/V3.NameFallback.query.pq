let
// @import-assertions

    spec = [
        openapi = "3.0.3",
        paths = [
            #"/users" = [ get = [ responses = [#"200" = []] ] ],
            #"/users/{id}/posts" = [ get = [ responses = [#"200" = []] ] ],
            #"/orgs/{org}/repos/{repo}/issues" = [ get = [ responses = [#"200" = []] ] ]
        ]
    ],

    result = Parser.V3.Enumerate(spec, Diagnostics.New()),
    names = List.Transform(result[Descriptors], each [Name]),
    diagCodes = List.Transform(result[Diagnostics][Entries], each [Code]),

    facts = {
        Fact("/users     -> getUsers",
             true, List.Contains(names, "getUsers")),
        Fact("/users/{id}/posts -> getUsersByIdPosts",
             true, List.Contains(names, "getUsersByIdPosts")),
        Fact("/orgs/{org}/repos/{repo}/issues -> getOrgsByOrgReposByRepoIssues",
             true, List.Contains(names, "getOrgsByOrgReposByRepoIssues")),
        Fact("3 endpoint.no-operation-id diagnostics",
             3, List.Count(List.Select(diagCodes, each _ = "endpoint.no-operation-id")))
    }
in
    #"Facts.Summarize"(facts)
