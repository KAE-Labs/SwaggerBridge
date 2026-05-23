// Diagnostics — warning accumulation and emission.
// Used by every parser module. No external dependencies.
// Surface API:
//   Diagnostics.New() -> [Entries = {}, KnownCodes = {...}]
//   Diagnostics.Add(bag, severity, endpoint, code, message, details) -> bag'
//   Diagnostics.Merge(a, b) -> bag'
//   Diagnostics.HasWarnings(bag) -> logical
//   Diagnostics.ToSentinelTable(bag) -> table
//   Diagnostics.Emit(bag, value) -> value         (calls Diagnostics.Trace; returns value)
//   Diagnostics.KnownCodes -> list                (closed set; see docs/diagnostic-codes.md)

shared Diagnostics.KnownCodes = {
    "spec.version-unsupported",
    "endpoint.ref-broken",
    "endpoint.no-operation-id",
    "endpoint.name-collision",
    "endpoint.unknown-method",
    "endpoint.skipped",
    "type.fallback-any",
    "type.oneof-collapsed",
    "pagination.medium-confidence",
    "pagination.ambiguous",
    "pagination.invocation-failed",
    "ref.external-fetch-failed"
};

shared Diagnostics.New = () as record => [ Entries = {} ];

shared Diagnostics.Add = (
    bag as record,
    severity as text,
    endpoint as nullable text,
    code as text,
    message as text,
    details as nullable record
) as record =>
    let
        _ = if List.Contains({"info", "warning"}, severity) then null else error "Diagnostics.Add: severity must be 'info' or 'warning'",
        __ = if List.Contains(Diagnostics.KnownCodes, code) then null else error ("Diagnostics.Add: unknown code '" & code & "'. Register it in Diagnostics.KnownCodes first."),
        entry = [
            Severity = severity,
            Endpoint = endpoint,
            Code     = code,
            Message  = message,
            Details  = details
        ]
    in
        [ Entries = bag[Entries] & { entry } ];

shared Diagnostics.Merge = (a as record, b as record) as record =>
    [ Entries = a[Entries] & b[Entries] ];

shared Diagnostics.HasWarnings = (bag as record) as logical =>
    List.AnyTrue(List.Transform(bag[Entries], each [Severity] = "warning"));

shared Diagnostics.ToSentinelTable = (bag as record) as table =>
    Table.FromRecords(
        bag[Entries],
        type table [Severity = text, Endpoint = nullable text, Code = text, Message = text, Details = nullable record]
    );

shared Diagnostics.Emit = (bag as record, value as any) as any =>
    let
        traceEach = (entry) =>
            Diagnostics.Trace(
                if entry[Severity] = "warning" then TraceLevel.Warning else TraceLevel.Information,
                "SwaggerBridge [" & entry[Code] & "] " & (if entry[Endpoint] <> null then entry[Endpoint] & ": " else "") & entry[Message],
                () => 0,
                true
            ),
        _emitted = List.Transform(bag[Entries], traceEach)
    in
        value;