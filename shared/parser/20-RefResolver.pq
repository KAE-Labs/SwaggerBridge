// RefResolver — eager $ref resolution with cycle detection.
// Internal refs only in Task 4.1; external HTTPS + relative added in Task 4.4.
// Surface API:
//   RefResolver.ResolveAll(spec) -> [Resolved, Diagnostics]
//   RefResolver.ResolveInternal(spec, pointer) -> any | error    (low-level)
//
// Cycle policy: when the same pointer is encountered twice on the resolution stack,
// substitute [#"type" = "record"] (an open-shape placeholder) and stop.
// Why: Power Query's nav-table column expansion needs the return type upfront;
// a cycle in a schema can't expand infinitely, so we shape-erase it.
//
// Implementation note: _Walk carries a `stack` (list of canonical JSON Pointer
// strings currently on the walk path) and a `curPtr` (text — the canonical path
// of the current node, seeded as "#" from ResolveAll).  When descending into a
// record field the child's path is appended to the stack; when chasing a $ref the
// $ref target's ptr is appended.  Cycle detection fires when a $ref ptr is already
// anywhere in the stack.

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

shared RefResolver.ResolveAll = (spec as record) as record =>
    let
        result = RefResolver._Walk(spec, spec, {}, Diagnostics.New(), "#")
    in
        [ Resolved = result[Value], Diagnostics = result[Diagnostics] ];

// _Walk(node, root, stack, diags, curPtr)
//   node   — current value being walked
//   root   — the whole spec document (for ResolveInternal lookups)
//   stack  — list of canonical JSON Pointer strings on the current walk path;
//            grows as we descend fields and chase $refs
//   diags  — accumulated diagnostics bag
//   curPtr — text; canonical JSON Pointer of this node (e.g. "#/components/schemas/Pet")
shared RefResolver._Walk = (node as any, root as record, stack as list, diags as record, curPtr as text) as record =>
    if node is record then
        if Record.HasFields(node, {"$ref"}) then
            let
                ptr = Record.Field(node, "$ref"),
                stackWithCur = stack & { curPtr }
            in
                if List.Contains(stackWithCur, ptr) then
                    [ Value = [ #"type" = "record" ], Diagnostics = diags ]
                else
                    let
                        target = try RefResolver.ResolveInternal(root, ptr),
                        diags2 =
                            if target[HasError] then
                                Diagnostics.Add(diags, "warning", null, "endpoint.ref-broken",
                                    "$ref didn't resolve: " & ptr, [Ref = ptr])
                            else
                                diags,
                        substituted =
                            if target[HasError] then [ #"type" = "any" ]
                            else target[Value],
                        recursed = RefResolver._Walk(substituted, root, stackWithCur & { ptr }, diags2, ptr)
                    in
                        recursed
        else
            let
                names = Record.FieldNames(node),
                folded = List.Accumulate(
                    names,
                    [ Acc = node, Diags = diags ],
                    (state, n) =>
                        let
                            childPtr = curPtr & "/" & n,
                            childResult = RefResolver._Walk(Record.Field(state[Acc], n), root, stack & { childPtr }, state[Diags], childPtr),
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
                        childResult = RefResolver._Walk(node{i}, root, stack & { childPtr }, state[Diags], childPtr)
                    in
                        [ Items = state[Items] & { childResult[Value] }, Diags = childResult[Diagnostics] ]
            )
        in
            [ Value = folded[Items], Diagnostics = folded[Diags] ]
    else
        [ Value = node, Diagnostics = diags ];