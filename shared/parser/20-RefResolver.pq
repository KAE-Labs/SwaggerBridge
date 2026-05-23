// RefResolver — eager $ref resolution with cycle detection.
// Internal refs only in Task 4.1; external HTTPS + relative added in Task 4.4.
// Surface API:
//   RefResolver.ResolveAll(spec) -> [Resolved, Diagnostics]
//   RefResolver.ResolveAll(spec, context) -> [Resolved, Diagnostics]   // optional context for external refs
//   RefResolver.ResolveInternal(spec, pointer) -> any | error    (low-level)
//
// Cycle policy: when the same pointer is encountered twice on the resolution stack,
// substitute [#"type" = "record"] (an open-shape placeholder) and stop.
// Why: Power Query's nav-table column expansion needs the return type upfront;
// a cycle in a schema can't expand infinitely, so we shape-erase it.
//
// Context record shape: [ BaseUrl = nullable text, Cache = record ]
//   BaseUrl — base URL used to resolve relative $refs (null disables relative resolution)
//   Cache   — record keyed by absolute URL; pre-populated values skip Web.Contents fetch
//
// Implementation note: _Walk carries a `stack` (list of canonical JSON Pointer
// strings currently on the walk path), a `ctx` record, and a `curPtr` (text).
// When descending into a record field the child's path is appended to the stack;
// when chasing a $ref the target ptr is appended.  Cycle detection fires when a
// $ref ptr is already anywhere in the stack (including the curPtr of the $ref node).

shared RefResolver.ResolveInternal = (spec as record, pointer as text) as any =>
    let
        _ = if Text.StartsWith(pointer, "#/") then null else error "RefResolver: only internal refs (#/...) supported here; got " & pointer,
        segments = List.Skip(Text.Split(pointer, "/"), 1),
        walk = (node, segs) =>
            if List.IsEmpty(segs) then node
            else if node is record and Record.HasFields(node, {segs{0}}) then @walk(Record.Field(node, segs{0}), List.Skip(segs, 1))
            else error "RefResolver: pointer not found: " & pointer
    in
        walk(spec, segments);

shared RefResolver.ResolveAll = (spec as record, optional context as nullable record) as record =>
    let
        ctx0 = if context <> null then context else [ BaseUrl = null, Cache = [] ],
        result = RefResolver._Walk(spec, spec, {}, Diagnostics.New(), ctx0, "#")
    in
        [ Resolved = result[Value], Diagnostics = result[Diagnostics] ];

// _Walk(node, root, stack, diags, ctx, curPtr)
//   node   — current value being walked
//   root   — the whole spec document (for ResolveInternal lookups)
//   stack  — list of canonical JSON Pointer strings on the current walk path
//   diags  — accumulated diagnostics bag
//   ctx    — context record: [ BaseUrl = nullable text, Cache = record ]
//   curPtr — text; canonical JSON Pointer of this node (starts as "#", grows as we descend)
shared RefResolver._Walk = (node as any, root as record, stack as list, diags as record, ctx as record, curPtr as text) as record =>
    if node is record then
        if Record.HasFields(node, {"$ref"}) then
            let
                ptr = Record.Field(node, "$ref"),
                stackWithCur = stack & { curPtr },
                kind = RefResolver._Classify(ptr, ctx[BaseUrl])
            in
                if List.Contains(stackWithCur, ptr) then
                    [ Value = [ #"type" = "record" ], Diagnostics = diags ]
                else if kind = "internal" then
                    RefResolver._ResolveInternalAndRecurse(ptr, root, stackWithCur, diags, ctx)
                else if kind = "external-https" or kind = "external-relative" then
                    RefResolver._ResolveExternalAndRecurse(ptr, kind, stackWithCur, diags, ctx)
                else if kind = "file" then
                    [ Value = [ #"type" = "any" ],
                      Diagnostics = Diagnostics.Add(diags, "warning", null, "ref.external-fetch-failed",
                          "file:// refs are not supported", [Ref = ptr]) ]
                else
                    [ Value = [ #"type" = "any" ],
                      Diagnostics = Diagnostics.Add(diags, "warning", null, "endpoint.ref-broken",
                          "unrecognized ref form: " & ptr, [Ref = ptr]) ]
        else
            let
                names = Record.FieldNames(node),
                folded = List.Accumulate(
                    names,
                    [ Acc = node, Diags = diags ],
                    (state, n) =>
                        let
                            childPtr = curPtr & "/" & n,
                            childResult = RefResolver._Walk(Record.Field(state[Acc], n), root, stack & { childPtr }, state[Diags], ctx, childPtr),
                            updated = Record.TransformFields(state[Acc], { n, each childResult[Value] })
                        in
                            [ Acc = updated, Diags = childResult[Diagnostics] ]
                )
            in
                [ Value = folded[Acc], Diagnostics = folded[Diags] ]
    else if node is list then
        let
            folded = List.Accumulate(
                List.Positions(node),
                [ Items = {}, Diags = diags ],
                (state, i) =>
                    let
                        childPtr = curPtr & "/" & Text.From(i),
                        childResult = RefResolver._Walk(node{i}, root, stack & { childPtr }, state[Diags], ctx, childPtr)
                    in
                        [ Items = state[Items] & { childResult[Value] }, Diags = childResult[Diagnostics] ]
            )
        in
            [ Value = folded[Items], Diagnostics = folded[Diags] ]
    else
        [ Value = node, Diagnostics = diags ];

shared RefResolver._Classify = (ptr as text, baseUrl as nullable text) as text =>
    if Text.StartsWith(ptr, "#/") then "internal"
    else if Text.StartsWith(ptr, "https://") then "external-https"
    else if Text.StartsWith(ptr, "http://") then "external-https"
    else if Text.StartsWith(ptr, "file://") then "file"
    else if baseUrl <> null then "external-relative"
    else "unknown";

shared RefResolver._ResolveInternalAndRecurse = (ptr as text, root as record, stack as list, diags as record, ctx as record) as record =>
    let
        target = try RefResolver.ResolveInternal(root, ptr),
        diags2 = if target[HasError] then
                     Diagnostics.Add(diags, "warning", null, "endpoint.ref-broken",
                         "$ref didn't resolve: " & ptr, [Ref = ptr])
                 else diags,
        substituted = if target[HasError] then [ #"type" = "any" ] else target[Value]
    in
        RefResolver._Walk(substituted, root, stack & { ptr }, diags2, ctx, ptr);

shared RefResolver._ResolveExternalAndRecurse = (ptr as text, kind as text, stack as list, diags as record, ctx as record) as record =>
    let
        urlAndFragment = Text.Split(ptr, "#"),
        rawUrl = urlAndFragment{0},
        fragment = if List.Count(urlAndFragment) > 1 then "#" & urlAndFragment{1} else "#",
        absoluteUrl = if kind = "external-https" then rawUrl else Uri.Combine(ctx[BaseUrl], rawUrl),
        cached = Record.FieldOrDefault(ctx[Cache], absoluteUrl, null),
        fetch = if cached <> null then [ HasError = false, Value = cached ]
                else try Json.Document(Web.Contents(absoluteUrl))
    in
        if fetch[HasError] then
            [ Value = [ #"type" = "any" ],
              Diagnostics = Diagnostics.Add(diags, "warning", null, "ref.external-fetch-failed",
                  "External ref fetch failed: " & absoluteUrl, [Ref = ptr, Url = absoluteUrl]) ]
        else
            let
                externalDoc = fetch[Value],
                target = if fragment = "#" then externalDoc
                         else try RefResolver.ResolveInternal(externalDoc, fragment)[Value] otherwise [ #"type" = "any" ]
            in
                RefResolver._Walk(target, externalDoc, stack & { ptr }, diags, ctx, ptr);