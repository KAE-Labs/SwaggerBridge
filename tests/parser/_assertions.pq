// Test harness — Fact / Facts / Facts.Summarize / ValueToText
// Ported from https://github.com/microsoft/DataConnectors (samples/UnitTesting).
// Copyright (c) Microsoft Corporation. MIT License; see THIRD-PARTY-NOTICES.md.
// Usage: test.ps1 inlines these bindings into each *.query.pq before passing to pqtest.
//
// --- BEGIN ASSERTIONS ---
Fact = (_subject as text, _expected, _actual) as record =>
    [
        expected = try _expected,
        safeExpected = if expected[HasError] then "Expected : " & @ValueToText(expected[Error]) else expected[Value],
        actual = try _actual,
        safeActual = if actual[HasError] then "Actual : " & @ValueToText(actual[Error]) else actual[Value],
        attempt = try safeExpected = safeActual,
        result = if attempt[HasError] or not attempt[Value] then "Failure" else "Success",
        resultOp = if result = "Success" then " = " else " <> ",
        addendumEvalAttempt = if attempt[HasError] then @ValueToText(attempt[Error]) else "",
        addendumEvalExpected = try @ValueToText(safeExpected) otherwise "...",
        addendumEvalActual = try @ValueToText(safeActual) otherwise "...",
        fact = [
            Result  = result & " " & addendumEvalAttempt,
            Notes   = _subject,
            Details = " (" & addendumEvalExpected & resultOp & addendumEvalActual & ")"
        ]
    ][fact],

Facts = (_subject as text, _predicates as list) =>
    List.Transform(_predicates, each Fact(_subject, _{0}, _{1})),

#"Facts.Summarize" = (_rawFacts as list) as table =>
    [
        // Arguments are evaluated before Fact runs, so a throwing call surfaces here.
        _facts = List.Transform(List.Positions(_rawFacts), (i) =>
            let f = try _rawFacts{i} in
                if f[HasError] then [ Result = "Failure", Notes = "Fact number " & Text.From(i + 1), Details = f[Error][Message] ] else f[Value]),
        Fact.CountSuccesses = (count, i) =>
            [
                result = try i[Result],
                sum = if result[HasError] or not Text.StartsWith(result[Value], "Success") then count else count + 1
            ][sum],
        passed = List.Accumulate(_facts, 0, Fact.CountSuccesses),
        total  = List.Count(_facts),
        format = if passed = total then "All #{0} Passed" else "#{0} Passed  #{1} Failed",
        result = if passed = total then "Success" else "Failure",
        rate   = Number.IntegerDivide(100 * passed, total),
        header = [
            Result  = result,
            Notes   = Text.Format(format, { passed, total - passed }),
            Details = Text.Format("#{0}% success rate", { rate })
        ],
        report = Table.FromRecords(List.Combine({ { header }, _facts }))
    ][report],

ValueToText = (value, optional depth) =>
    try Expression.Constant(value) otherwise "<unserializable>",
// --- END ASSERTIONS ---