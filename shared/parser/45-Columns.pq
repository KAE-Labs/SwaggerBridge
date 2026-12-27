// Columns — data types for the rows an endpoint returns.
//
// Surface API:
//   Columns.Declared(schema, doc, specUrl) -> record of column name = kind, or null for no type
//   Columns.Apply(rows, declared)          -> the rows with typed columns
//   Columns.Plan(sample, declared)         -> the columns and types to use, from some of the rows
//   Columns.Conform(rows, plan)            -> the rows with exactly those columns
//
// Kinds: text, integer, number, logical, date, datetime.
//
// The document is a hint, not a promise. A column only gets its declared type when every value in
// it fits; otherwise it's left as it was, so a wrong document can't cause errors or lose data.

shared Columns.Declared = (schema as record, doc as record, specUrl as nullable text) as record =>
    let
        root = Columns._Simplify(schema, doc, specUrl),
        // Finds the rows the same way Pagination does in a response.
        isList = (s) => s is record and Columns._TypeName(s) = "array",
        open = (s) =>
            let p = Columns._Properties(s) in
                Record.FromList(List.Transform(Record.FieldValues(p), each Columns._Simplify(_, doc, specUrl)), Record.FieldNames(p)),
        fields = Pagination._Unwrap(open(root), isList, each if _ is record then open(_) else null),
        rowField = Pagination._RowField(Record.FieldNames(fields), each isList(Record.Field(fields, _))),
        list = if isList(root) then root else if rowField <> null then Record.Field(fields, rowField) else null,
        listDoc = Record.FieldOrDefault(Value.Metadata(list), "Doc", doc),
        row = if list = null then null else Columns._Simplify(Record.FieldOrDefault(list, "items", []), listDoc, specUrl),
        all = if row = null then fields else Columns._Properties(row),
        // writeOnly fields, such as passwords, are never returned.
        properties = Record.SelectFields(all, List.Select(Record.FieldNames(all), each Record.FieldOrDefault(Record.Field(all, _), "writeOnly", false) <> true)),
        kind = (node) => Columns._Kind(Columns._Simplify(node, doc, specUrl))
    in
        // A list of plain values becomes a single Value column.
        if row <> null and Columns._Kind(row) <> null then [ Value = Columns._Kind(row) ]
        else Record.FromList(List.Transform(Record.FieldValues(properties), kind), Record.FieldNames(properties));

// Decides each column's type from all of the rows.
shared Columns.Apply = (rows as table, declared as record) as table =>
    let
        buffered = Table.Buffer(rows)
    in
        Columns.Conform(buffered, Columns.Plan(buffered, declared));

// Decides the columns from a sample, for Columns.Conform to apply to any number of rows.
// Returns a list of [Name, Type, Convert]; Convert is null for a column without a type.
// A sample without rows still gets the declared columns, so a report's later steps keep working
// on a day with no data.
shared Columns.Plan = (sample as table, declared as record, optional addDeclared as nullable logical) as list =>
    let
        found = Table.ColumnNames(sample),
        expected = Record.FieldNames(declared),
        // If none of the declared columns are there, the document describes something else.
        useDeclared = List.IsEmpty(found) or (addDeclared = true and List.ContainsAny(found, expected)),
        names = if useDeclared then List.Union({ found, expected }) else found,
        conversion = (n) =>
            let
                kind = Record.FieldOrDefault(declared, n, null),
                values = if List.Contains(found, n) then List.RemoveNulls(Table.Column(sample, n)) else {},
                fits = (c) => List.MatchesAll(values, (v) => not (try c[Convert](v))[HasError])
            in
                if kind = null then null else List.First(List.Select(Columns._Conversions(kind), fits), null)
    in
        List.Transform(names, each [ Name = _ ] & (conversion(_) ?? [ Type = null, Convert = null ]));

shared Columns.Conform = (rows as table, plan as list) as table =>
    let
        shaped = Table.SelectColumns(rows, List.Transform(plan, each [Name]), MissingField.UseNull),
        typed = List.Select(plan, each [Convert] <> null)
    in
        Table.TransformColumns(shaped, List.Transform(typed, (c) =>
            { c[Name], each if _ = null then null else c[Convert](_), c[Type] }));

// Follows references, merges allOf, and drops the null alternative that 3.1 documents use for
// optional values (anyOf: [string, null]). Doc is kept as metadata, for the references inside.
shared Columns._Simplify = (node as any, doc as record, specUrl as nullable text, optional depth as nullable number) as record =>
    let
        level = depth ?? 0,
        found = RefResolver.Deref(node, Record.FieldOrDefault(Value.Metadata(node), "Doc", doc), specUrl),
        value = if found[Value] is record then found[Value] else [],
        choices = Record.FieldOrDefault(value, "anyOf", null) ?? Record.FieldOrDefault(value, "oneOf", null) ?? {},
        notNull = List.Select(choices, each not (_ is record and Record.FieldOrDefault(_, "type", null) = "null")),
        simplify = (n) => @Columns._Simplify(n, found[Doc], specUrl, level + 1),
        parts = List.Transform(Record.FieldOrDefault(value, "allOf", {}), simplify),
        merged = Record.Combine(parts) & value,
        properties = Record.Combine(List.Transform(parts & { value }, Columns._Properties)),
        withDoc = List.Transform(Record.FieldValues(properties), each _ meta ([ Doc = found[Doc] ] & Value.Metadata(_)))
    in
        if level > 10 then []
        else if not Record.HasFields(value, {"type"}) and List.Count(notNull) = 1 then simplify(notNull{0})
        else (merged & [ properties = Record.FromList(withDoc, Record.FieldNames(properties)) ]) meta [ Doc = found[Doc] ];

Columns._Properties = (schema as record) as record =>
    let p = Record.FieldOrDefault(schema, "properties", null) in if p is record then p else [];

// OpenAPI 3.1 allows a list of types, e.g. ["string", "null"].
Columns._TypeName = (schema as record) as nullable text =>
    let
        t = Record.FieldOrDefault(schema, "type", null),
        names = List.RemoveItems(if t is list then t else { t }, { "null", null })
    in
        if List.Count(names) = 1 then names{0} else null;

Columns._Kind = (schema as record) as nullable text =>
    let
        t = Columns._TypeName(schema),
        format = Record.FieldOrDefault(schema, "format", null)
    in
        if t = "string" then (if format = "date-time" then "datetime" else if format = "date" then "date" else "text")
        else if t = "integer" or t = "number" then t
        else if t = "boolean" then "logical"
        else null;

// The conversions to try for a kind, best first. Each fails on a value it would have to change.
Columns._Conversions = (kind as text) as list =>
    let
        only = (isOk, convert) => (v) => if isOk(v) then convert(v) else error Error.Record("DataFormat.Error", "Not the type the OpenAPI document says", v),
        digits = (v) => Text.Select(v, {"0".."9"}),
        // FromText would also accept forms like 01/02/2026, which could be January or February.
        isDate = (v) => v is text and Text.Length(v) >= 10 and Text.Length(digits(Text.Start(v, 10))) = 8 and Text.At(v, 4) = "-" and Text.At(v, 7) = "-",
        hasOffset = (v) => Text.EndsWith(Text.Upper(v), "Z") or Text.PositionOfAny(Text.Middle(v, 16), {"+", "-"}) >= 0,
        number = [ Type = type nullable number, Convert = only(each _ is number, Number.From) ]
    in
        if kind = "text" then { [ Type = type nullable text, Convert = only(each _ is text, Text.From) ] }
        else if kind = "logical" then { [ Type = type nullable logical, Convert = only(each _ is logical, Logical.From) ] }
        else if kind = "number" then { number }
        // Some documents say integer for values with decimals. Rounding them would lose data.
        else if kind = "integer" then
            { [ Type = type nullable Int64.Type, Convert = only(each _ is number and Number.Mod(_, 1) = 0 and Number.Abs(_) < 9000000000000000000, Int64.From) ], number }
        else if kind = "date" then
            { [ Type = type nullable date, Convert = only(each isDate(_) and Text.Length(_) = 10, each Date.FromText(_, "en-US")) ] }
        // Without an offset, DateTimeZone.FromText would assume this computer's time zone.
        else
            { [ Type = type nullable datetimezone, Convert = only(each isDate(_) and hasOffset(_), each DateTimeZone.FromText(_, "en-US")) ],
              [ Type = type nullable datetime, Convert = only(each isDate(_) and not hasOffset(_), each DateTime.FromText(_, "en-US")) ] };
