// WebContents — RelativePath-shaped wrapper. Spec §10.1.2:
// "Every parser-generated endpoint function routes through this wrapper.
//  Critical for refresh in the gateway."
//
// Surface API:
//   SwaggerBridge.WebContents(baseUrl, relativePath, options) -> [Body, Headers]
//
// `options` carries Headers (record), Query (record), Body (binary or null).
// Always passes RelativePath + Query to Web.Contents so the gateway can rewrite the base URL.

shared SwaggerBridge.WebContents = (baseUrl as text, relativePath as text, optional options as nullable record) as record =>
    let
        o = if options = null then [] else options,
        headers = Record.FieldOrDefault(o, "Headers", []),
        query   = Record.FieldOrDefault(o, "Query", []),
        webOptions = [
            RelativePath = relativePath,
            Query        = query,
            Headers      = headers,
            ManualStatusHandling = { 400, 401, 403, 404, 429, 500, 502, 503, 504 }
        ],
        response = Web.Contents(baseUrl, webOptions),
        responseMeta = Value.Metadata(response),
        status = Record.FieldOrDefault(responseMeta, "Response.Status", 200),
        body = if status >= 200 and status < 300 then Json.Document(response) else null,
        responseHeaders = Record.FieldOrDefault(responseMeta, "Headers", [])
    in
        [ Body = body, Headers = responseHeaders, Status = status ];
