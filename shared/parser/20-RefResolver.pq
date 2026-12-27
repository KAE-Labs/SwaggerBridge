// RefResolver — follows $ref pointers on demand.
//
// Surface API:
//   RefResolver.ResolveInternal(doc, pointer) -> any | error
//   RefResolver.Deref(node, doc, specUrl)     -> [Value, Doc, Broken]
//
// Only the node itself is resolved, never its children. Large specs (GitHub, Stripe) reference
// themselves so heavily that expanding everything up front doesn't finish, and recursive schemas
// can't be expanded at all. Callers resolve each node as they reach it.
//
// Doc is the document the value was found in: later refs inside it are relative to that document.
// Broken is null, or the ref that couldn't be resolved.

shared RefResolver.MaxDepth = 20;

shared RefResolver.ResolveInternal = (doc as record, pointer as text) as any =>
    let
        // JSON Pointer inside a URI fragment: percent-decode, then ~1 is "/" and ~0 is "~".
        unescape = (s) => Text.Replace(Text.Replace(RefResolver._PercentDecode(s), "~1", "/"), "~0", "~"),
        segments = List.Transform(List.Skip(Text.Split(pointer, "/"), 1), unescape)
    in
        if not Text.StartsWith(pointer, "#/") then error "RefResolver: not an internal ref: " & pointer
        else List.Accumulate(segments, doc, (node, s) =>
            if node is record and Record.HasFields(node, {s}) then Record.Field(node, s)
            else if node is list then node{Number.FromText(s)}
            else error "RefResolver: pointer not found: " & pointer);

RefResolver._PercentDecode = (s as text) as text =>
    if Text.Contains(s, "%") then Uri.Parts("http://x/?v=" & Text.Replace(s, "+", "%2B"))[Query][v] else s;

shared RefResolver.Deref = (node as any, doc as record, specUrl as nullable text, optional depth as nullable number) as record =>
    let
        level = if depth = null then 0 else depth,
        ref = if node is record then Record.FieldOrDefault(node, "$ref", null) else null,
        broken = [ Value = [], Doc = doc, Broken = ref ],
        file = Text.BeforeDelimiter(ref, "#"),
        fragment = "#" & Text.AfterDelimiter(ref, "#"),
        isAbsolute = Text.StartsWith(file, "http://") or Text.StartsWith(file, "https://"),
        url = if isAbsolute then file else Uri.Combine(specUrl, file),
        // No credentials: a ref can point at any host.
        target = try
            let
                targetDoc = if file = "" then doc else SwaggerBridge.ReadDocument(Binary.Buffer(Web.Contents(url, [ ManualCredentials = true ]))),
                value = if fragment = "#" then targetDoc else RefResolver.ResolveInternal(targetDoc, fragment)
            in
                if value is record then [ Value = value, Doc = targetDoc ] else error "RefResolver: ref target isn't an object"
    in
        if not (ref is text) then [ Value = node, Doc = doc, Broken = null ]
        else if level >= RefResolver.MaxDepth or target[HasError] then broken
        else @RefResolver.Deref(target[Value][Value], target[Value][Doc], if file = "" then specUrl else url, level + 1);
