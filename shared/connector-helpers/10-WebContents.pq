// WebContents — the only place the connectors call the API.
//
// Surface API:
//   SwaggerBridge.WebContents(baseUrl, relativePath, options) -> [Body, Headers, Status]
//   SwaggerBridge.MakeTransport(baseUrl, headers, query)      -> (url, query, headers) => [Body, Headers, Status]
//   SwaggerBridge.FetchSpec(url, headers)                     -> binary (buffered JSON; YAML is converted)
//
// ManualCredentials is always on: the Auth module builds the credential headers and query
// itself, and the engine rejects an Authorization header unless it is told to stand back.

shared SwaggerBridge.WebContents = (baseUrl as text, relativePath as text, optional options as nullable record) as record =>
    let
        o = if options = null then [] else options,
        response = Web.Contents(baseUrl, [
            RelativePath = Text.TrimStart(relativePath, "/"),
            Query        = Record.FieldOrDefault(o, "Query", []),
            Headers      = [ Accept = "application/json" ] & Record.FieldOrDefault(o, "Headers", []),
            ManualCredentials = true,
            // 429 and 5xx are left to the engine, which retries them.
            ManualStatusHandling = { 400, 401, 403, 404, 405, 406, 409, 410, 422 }
        ]),
        buffered = Binary.Buffer(response),
        responseMeta = Value.Metadata(response),
        status = Record.FieldOrDefault(responseMeta, "Response.Status", 200),
        json = try Json.Document(buffered),
        body =
            if Binary.Length(buffered) = 0 then null
            else if json[HasError] then
                error Error.Record("DataFormat.Error", "The API didn't return JSON for " & relativePath & ".", [ Status = status ])
            else json[Value]
    in
        if status = 401 then error Extension.CredentialError(Credential.AccessDenied, "The API rejected the credentials (401) for " & relativePath & ".")
        else if status = 403 then error Extension.CredentialError(Credential.AccessForbidden, "The API refused access (403) to " & relativePath & ".")
        else if status >= 400 then
            error Error.Record(
                "DataSource.Error",
                "The API returned HTTP " & Text.From(status) & " for " & relativePath & SwaggerBridge._ErrorText(json),
                [ Status = status ])
        else [ Body = body, Headers = Record.FieldOrDefault(responseMeta, "Headers", []), Status = status ];

SwaggerBridge._ErrorText = (json as record) as text =>
    let
        body = if json[HasError] then null else json[Value],
        texts = if body is record then
                    List.Select(
                        List.Transform({ "message", "detail", "title", "error" }, each Record.FieldOrDefault(body, _, null)),
                        each _ is text)
                else {}
    in
        if List.IsEmpty(texts) then "." else ": " & texts{0};

// `url` is a path relative to baseUrl, or an absolute "next page" URL supplied by the API.
// Absolute URLs must stay on the API's own origin, so credentials can't be sent elsewhere.
shared SwaggerBridge.MakeTransport = (baseUrl as text, headers as record, query as record) as function =>
    (url as text, requestQuery as record, requestHeaders as record) =>
        let
            isAbsolute = Text.StartsWith(url, "http://") or Text.StartsWith(url, "https://"),
            origin = (u) => let p = Uri.Parts(u) in p[Scheme] & "://" & p[Host] & ":" & Text.From(p[Port]),
            afterHost = Text.AfterDelimiter(Text.AfterDelimiter(url, "://"), "/"),
            root = Text.BeforeDelimiter(baseUrl, "://") & "://" & Text.BeforeDelimiter(Text.AfterDelimiter(baseUrl, "://"), "/"),
            options = [ Headers = headers & requestHeaders, Query = requestQuery & query ]
        in
            if not isAbsolute then SwaggerBridge.WebContents(baseUrl, url, options)
            else if origin(url) <> origin(baseUrl) then
                error Error.Record("DataSource.Error",
                    "The API's next-page link points to a different host (" & Uri.Parts(url)[Host] & "), so it wasn't followed.")
            else SwaggerBridge.WebContents(root, afterHost, options);

// The document is fetched without credentials first: most are public, and they often live on a
// different host than the API. Credentials are only offered if that host asks for them.
shared SwaggerBridge.FetchSpec = (url as text, headers as record) as binary =>
    let
        get = (h) => Web.Contents(url, [ Headers = h, ManualCredentials = true, ManualStatusHandling = { 401, 403, 404 } ]),
        status = (r) => Record.FieldOrDefault(Value.Metadata(r), "Response.Status", 200),
        first = get([]),
        response = if (status(first) = 401 or status(first) = 403) and headers <> [] then get(headers) else first,
        final = status(response)
    in
        if final = 401 or final = 403 then
            error Extension.CredentialError(Credential.AccessDenied, "The OpenAPI document needs credentials (HTTP " & Text.From(final) & ").")
        else if final = 404 then
            error Error.Record("DataSource.NotFound", "No OpenAPI document was found at " & url & ".")
        else
            let content = Binary.Buffer(response) in
                // Converted once here, because the document is read several times.
                if (try Json.Document(content))[HasError] then Binary.Buffer(Json.FromValue(SwaggerBridge.ReadSpec(content))) else content;
