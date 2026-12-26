// TypeMapping — OpenAPI schema -> M type.
// Surface API:
//   TypeMapping.Map(schema, diags)            -> [Type, Diagnostics]
//   TypeMapping.MapResponseType(schema, diags) -> [Type, Diagnostics]
//                                                 (table-shaped for array responses; record for single objects)
//
// Fallback policy: any unrecognised schema -> type any + 'type.fallback-any' diagnostic.

shared TypeMapping.Map = (schema as any, diags as record) as record =>
    if schema is record then
        let
            rawType = Record.FieldOrDefault(schema, "type", null),
            // OpenAPI 3.1 allows a list of types, e.g. ["string", "null"].
            t      = if rawType is list then List.First(List.RemoveItems(rawType, {"null"}), null) else rawType,
            format = Record.FieldOrDefault(schema, "format", null)
        in
            if t = "string" then
                if format = "date-time" then [ Type = type datetimezone, Diagnostics = diags ]
                else if format = "date" then [ Type = type date,         Diagnostics = diags ]
                else if format = "time" then [ Type = type time,         Diagnostics = diags ]
                else if format = "byte" or format = "binary" then [ Type = type binary, Diagnostics = diags ]
                else if format = "uuid" then [ Type = type text,         Diagnostics = diags ]
                else                          [ Type = type text,         Diagnostics = diags ]
            else if t = "integer" then [ Type = Int64.Type,  Diagnostics = diags ]
            else if t = "number"  then [ Type = type number, Diagnostics = diags ]
            else if t = "boolean" then [ Type = type logical, Diagnostics = diags ]
            else if t = "array"   then
                let
                    items = Record.FieldOrDefault(schema, "items", null),
                    inner = if items <> null then TypeMapping.Map(items, diags) else [ Type = type any, Diagnostics = diags ],
                    listType = type {any}
                in
                    [ Type = listType, Diagnostics = inner[Diagnostics] ]
            else if t = "object" then
                let
                    props = Record.FieldOrDefault(schema, "properties", null)
                in
                    if props = null then [ Type = type record, Diagnostics = diags ]
                    else TypeMapping._RecordTypeFromProperties(props, diags)
            else if Record.HasFields(schema, {"oneOf"}) or Record.HasFields(schema, {"anyOf"}) then
                [ Type = type record,
                  Diagnostics = Diagnostics.Add(diags, "info", null, "type.oneof-collapsed",
                      "oneOf/anyOf collapsed to record", null) ]
            else
                [ Type = type any,
                  Diagnostics = Diagnostics.Add(diags, "info", null, "type.fallback-any",
                      "Unmapped schema; falling back to any", [Schema = schema]) ]
    else
        [ Type = type any,
          Diagnostics = Diagnostics.Add(diags, "info", null, "type.fallback-any",
              "Non-record schema; falling back to any", null) ];

shared TypeMapping._RecordTypeFromProperties = (props as record, diags as record) as record =>
    // For v1 we return type record (open-shape) and rely on nav-table expansion.
    // A future enhancement could synthesize a typed record via Type.ForRecord.
    [ Type = type record, Diagnostics = diags ];

shared TypeMapping.MapResponseType = (schema as any, diags as record) as record =>
    if schema is record and Record.FieldOrDefault(schema, "type", null) = "array" then
        // Array responses become tables in the nav table.
        [ Type = type table, Diagnostics = diags ]
    else
        TypeMapping.Map(schema, diags);
