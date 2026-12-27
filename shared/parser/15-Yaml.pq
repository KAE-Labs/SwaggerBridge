// Yaml — reads the YAML that OpenAPI documents are written in. Power Query has no YAML function.
//
// Surface API:
//   Yaml.Document(content as binary) -> record, list or value, like Json.Document
//
// Covers block and flow collections, plain, quoted, literal (|) and folded (>) text, comments,
// anchors, aliases and merge keys (<<). Values follow the YAML 1.2 core schema, so "no" and
// "2026-01-31" are text. Keys are always text, so a 200 response is "200" as it is in JSON.
// Not covered: "? " keys, quoted text that wraps inside [ ] or { }, and more than one document
// (only the first is read). Anything it can't read is an error with a line number.
//
// How it works: the lines are split once into buffered lists (Raw, Text, Indent, Next), and each
// function takes a line number and returns [V = value, I = the line after it].

shared Yaml.Document = (content as binary) as any =>
    let
        text = Text.Replace(Text.Replace(Text.FromBinary(content, TextEncoding.Utf8), "#(cr,lf)", "#(lf)"), "#(cr)", "#(lf)"),
        noBom = if Text.StartsWith(text, "#(FEFF)") then Text.Middle(text, 1) else text,
        all = List.Buffer(Text.Split(noBom, "#(lf)")),
        isMark = (line, mark) => line = mark or Text.StartsWith(line, mark & " "),
        // The document can follow directives (%YAML 1.2) and "---", and can end at "---" or "...".
        first = Yaml._Find(all, each Text.Trim(_) <> "" and not Text.StartsWith(_, "#") and not Text.StartsWith(_, "%")),
        start = if first >= 0 and isMark(all{first}, "---") then first + 1 else List.Max({ first, 0 }),
        rest = List.Buffer(List.Skip(all, start)),
        end = Yaml._Find(rest, each isMark(_, "---") or isMark(_, "...")),
        raw = List.Buffer(if end < 0 then rest else List.FirstN(rest, end)),
        lines = List.Buffer(List.Transform(raw, Text.Trim)),
        count = List.Count(raw),
        // Next{i} is the first line from i on that isn't blank or a comment.
        next = List.Buffer(List.Reverse(List.Generate(
            () => [ I = count, N = count ],
            each [I] >= 0,
            each let i = [I] - 1 in [ I = i, N = if i < 0 or lines{i} = "" or Text.StartsWith(lines{i}, "#") then [N] else i ],
            each [N]))),
        doc = [
            Raw = raw,
            Text = lines,
            Indent = List.Buffer(List.Transform(raw, each Text.Length(_) - Text.Length(Text.TrimStart(_, " ")))),
            Next = next,
            Count = count,
            Offset = start
        ],
        i = next{0},
        result = Yaml._Node(doc, i, doc[Indent]{i}, lines{i}, -1),
        after = next{result[I]}
    in
        if i = count then null
        else if after < count then Yaml._Error(doc, after, "the indentation doesn't match the lines above")
        else result[V];

// Position of the first item that matches, or -1. list should be buffered.
Yaml._Find = (list as list, matches as function) as number =>
    List.First(List.Select(List.Positions(list), (p) => matches(list{p})), -1);

Yaml._Error = (doc as record, i as number, message as text) =>
    error Error.Record("SwaggerBridge.SpecInvalidYaml", "The YAML document can't be read at line " & Text.From(i + doc[Offset] + 1) & ": " & message & ".");

// A value that starts on line i at column col, where text is what's on the line from there.
// parent is the indentation of the collection it belongs to; its own lines are indented further.
Yaml._Node = (doc as record, i as number, col as number, text as text, parent as number) as record =>
    if Yaml._IsItem(text) then Yaml._Sequence(doc, i, col, text)
    else if Text.StartsWith(text, "? ") then Yaml._Error(doc, i, "keys that start with ? aren't supported")
    else if Yaml._Key(text) <> null then Yaml._Mapping(doc, i, col, text)
    else if Text.StartsWith(text, "&") or Text.StartsWith(text, "!") then Yaml._Tagged(doc, i, col, text, parent, false)
    else Yaml._Scalar(doc, i, text, parent);

Yaml._IsItem = (text as text) as logical => text = "-" or Text.StartsWith(text, "- ");

// What follows "key:" or "- ", which can also be on the lines below.
Yaml._Value = (doc as record, i as number, col as number, text as text, parent as number, isMapping as logical) as record =>
    let
        below = doc[Next]{i + 1},
        isBelow = below < doc[Count] and doc[Indent]{below} > parent,
        // The items of a list can be level with their key.
        isLevel = isMapping and below < doc[Count] and doc[Indent]{below} = parent and Yaml._IsItem(doc[Text]{below})
    in
        if text = "" or Text.StartsWith(text, "#") then
            if isBelow or isLevel then Yaml._Node(doc, below, doc[Indent]{below}, doc[Text]{below}, parent)
            else [ V = null, I = i + 1 ]
        else if Text.StartsWith(text, "&") or Text.StartsWith(text, "!") then Yaml._Tagged(doc, i, col, text, parent, isMapping)
        else if isMapping then Yaml._Scalar(doc, i, text, parent)
        else Yaml._Node(doc, i, col, text, parent);

// Skips an anchor (&name) or a tag (!!str). Aliases find their anchor again when they need it.
Yaml._Tagged = (doc as record, i as number, col as number, text as text, parent as number, isMapping as logical) as record =>
    let
        tag = Text.BeforeDelimiter(text & " ", " "),
        rest = Text.TrimStart(Text.Middle(text, Text.Length(tag))),
        result = Yaml._Value(doc, i, col + Text.Length(text) - Text.Length(rest), rest, parent, isMapping)
    in
        if tag = "!!str" and result[V] <> null and not (result[V] is text) then [ V = rest, I = result[I] ] else result;

Yaml._Sequence = (doc as record, i as number, col as number, text as text) as record =>
    let
        item = (line, t) =>
            let rest = Text.TrimStart(Text.Middle(t, 1)) in
                Yaml._Value(doc, line, col + Text.Length(t) - Text.Length(rest), rest, col, false),
        items = List.Buffer(List.Generate(
            () => item(i, text),
            each _ <> null,
            each let n = doc[Next]{[I]} in
                if n < doc[Count] and doc[Indent]{n} = col and Yaml._IsItem(doc[Text]{n}) then item(n, doc[Text]{n}) else null))
    in
        [ V = List.Buffer(List.Transform(items, each [V])), I = List.Last(items)[I] ];

Yaml._Mapping = (doc as record, i as number, col as number, text as text) as record =>
    let
        entry = (line, t) =>
            let key = Yaml._Key(t) in
                if key = null then Yaml._Error(doc, line, "expected ""name: value""")
                else Yaml._Value(doc, line, col + Text.Length(t) - Text.Length(key[Rest]), key[Rest], col, true) & [ K = key[Name] ],
        entries = List.Buffer(List.Generate(
            () => entry(i, text),
            each _ <> null,
            each let n = doc[Next]{[I]} in
                if n < doc[Count] and doc[Indent]{n} = col and not Yaml._IsItem(doc[Text]{n}) then entry(n, doc[Text]{n}) else null)),
        names = List.Transform(entries, each [K]),
        repeated = List.First(List.Difference(names, List.Distinct(names)), null)
    in
        if repeated <> null then Yaml._Error(doc, i, "the name """ & repeated & """ is used twice in the same place")
        else [ V = Yaml._Merge(Record.FromList(List.Transform(entries, each [V]), names)), I = List.Last(entries)[I] ];

// "<<" copies in the fields of another mapping, or of a list of them where the first wins.
Yaml._Merge = (fields as record) as record =>
    if not Record.HasFields(fields, {"<<"}) then fields
    else
        let from = fields[#"<<"] in
            Record.Combine(if from is list then List.Reverse(from) else { from }) & Record.RemoveFields(fields, {"<<"});

// Splits "name: value" into [Name, Rest], or null if the text isn't an entry.
Yaml._Key = (text as text) as nullable record =>
    let
        quote = Text.Start(text, 1),
        isQuoted = quote = """" or quote = "'",
        quoted = Yaml._Quoted(Text.Middle(text, 1), quote),
        afterQuote = Text.TrimStart(quoted[Rest]),
        at = Text.PositionOf(text, ": "),
        end = if at >= 0 then at else if Text.EndsWith(text, ":") then Text.Length(text) - 1 else -1,
        name = Text.TrimEnd(Text.Start(text, end))
    in
        if isQuoted then
            if quoted = null or not (afterQuote = ":" or Text.StartsWith(afterQuote, ": ")) then null
            else [ Name = Yaml._Unquote(quoted[Inner], quote), Rest = Text.TrimStart(Text.Middle(afterQuote, 1)) ]
        else if end < 0 or List.Contains({ "[", "{", "#", "|", ">" }, quote) or Text.Contains(name, " #") then null
        else [ Name = name, Rest = Text.TrimStart(Text.Middle(text, end + 1)) ];

Yaml._Scalar = (doc as record, i as number, text as text, parent as number) as record =>
    let
        start = Text.Start(text, 1)
    in
        if start = "|" or start = ">" then Yaml._Block(doc, i, text, parent)
        else if start = """" or start = "'" then Yaml._QuotedLines(doc, i, text, start)
        else if start = "[" or start = "{" then Yaml._Flow(doc, i, text)
        else if start = "*" then [ V = Yaml._Alias(doc, i, Text.BeforeDelimiter(Text.Middle(text, 1) & " ", " ")), I = i + 1 ]
        else Yaml._Plain(doc, i, text, parent);

// The lines from i on that are blank or indented further than parent.
Yaml._Indented = (doc as record, i as number, parent as number, optional stopAtComment as nullable logical) as list =>
    let
        lines = List.Buffer(List.Generate(() => i,
            each _ < doc[Count] and (doc[Text]{_} = "" or (doc[Indent]{_} > parent and not (stopAtComment = true and Text.StartsWith(doc[Text]{_}, "#")))),
            each _ + 1)),
        // Blank lines at the end aren't part of the value.
        last = List.Last(List.Select(lines, each doc[Text]{_} <> ""), i - 1)
    in
        List.FirstN(lines, last - i + 1);

Yaml._Plain = (doc as record, i as number, text as text, parent as number) as record =>
    let
        comment = Text.PositionOf(text, " #"),
        first = if comment >= 0 then Text.TrimEnd(Text.Start(text, comment)) else text,
        // Most values fit on one line, so look before collecting more.
        more = if comment >= 0 or i + 1 >= doc[Count] or (doc[Text]{i + 1} <> "" and doc[Indent]{i + 1} <= parent) then {}
               else Yaml._Indented(doc, i + 1, parent, true),
        wrapped = List.Transform(more, each Text.TrimEnd(Text.BeforeDelimiter(doc[Text]{_} & " #", " #"))),
        entry = List.First(List.Select(more, each Yaml._Key(doc[Text]{_}) <> null), null)
    in
        if List.IsEmpty(more) then [ V = Yaml._Typed(first), I = i + 1 ]
        else if entry <> null then Yaml._Error(doc, entry, "a name and value can't be inside the text that starts on line " & Text.From(i + doc[Offset] + 1))
        else [ V = Yaml._Fold({ first } & wrapped), I = List.Last(more) + 1 ];

// YAML 1.2 core schema.
Yaml._Typed = (text as text) as any =>
    let
        isNumeric = Text.PositionOfAny(Text.Start(text, 1), {"0".."9", "-", "+", "."}) = 0
                and Text.Remove(text, {"0".."9", "-", "+", ".", "e", "E"}) = "" and Text.PositionOfAny(text, {"0".."9"}) >= 0,
        number = try Number.FromText(text, "en-US") otherwise text
    in
        if isNumeric then number
        else if List.Contains({ "null", "Null", "NULL", "~" }, text) then null
        else if List.Contains({ "true", "True", "TRUE" }, text) then true
        else if List.Contains({ "false", "False", "FALSE" }, text) then false
        else text;

// Joins wrapped lines: a line break becomes a space, and blank lines become line breaks.
// Lines that start with a space (code, in a folded block) keep their breaks. In double quotes, a
// backslash at the end of a line removes the break.
Yaml._Fold = (lines as list, optional inDoubleQuotes as nullable logical) as text =>
    let
        numbered = List.Buffer(List.Select(List.Zip({ lines, List.Positions(lines) }), each _{0} <> "" or _{1} = 0)),
        join = (n) =>
            let
                line = numbered{n}{0},
                gap = numbered{n}{1} - numbered{n - 1}{1} - 1,
                isJoined = (m) => inDoubleQuotes = true and m < List.Count(numbered) and Text.EndsWith(numbered{m}{0}, "\"),
                shown = if isJoined(n) and n < List.Count(numbered) - 1 then Text.RemoveRange(line, Text.Length(line) - 1) else line,
                keeps = Text.StartsWith(line, " ") or Text.StartsWith(numbered{n - 1}{0}, " ")
            in
                if n = 0 then shown
                else (if isJoined(n - 1) then "" else if keeps then Text.Repeat("#(lf)", gap + 1) else if gap = 0 then " " else Text.Repeat("#(lf)", gap)) & shown
    in
        Text.Combine(List.Transform(List.Positions(numbered), join));

Yaml._Block = (doc as record, i as number, text as text, parent as number) as record =>
    let
        header = Text.BeforeDelimiter(text & " ", " "),
        lines = Yaml._Indented(doc, i + 1, parent),
        given = Text.Select(header, {"1".."9"}),
        indent = if given <> "" then List.Max({ parent, 0 }) + Number.FromText(given)
                 else doc[Indent]{List.First(List.Select(lines, each doc[Text]{_} <> ""))},
        content = List.Transform(lines, each if doc[Text]{_} = "" then "" else Text.Middle(doc[Raw]{_}, indent)),
        body = if Text.StartsWith(header, "|") then Text.Combine(content, "#(lf)") else Yaml._Fold(content)
    in
        if List.IsEmpty(lines) then [ V = "", I = i + 1 ]
        else [ V = if Text.Contains(header, "-") then body else body & "#(lf)", I = List.Last(lines) + 1 ];

// Splits text after an opening quote into [Inner, Rest], or null if the quote isn't closed.
// Escaped quotes and backslashes are swapped for private characters, which _Unquote puts back.
Yaml._Quoted = (text as text, quote as text) as nullable record =>
    let
        hidden = Yaml._Hide(text, quote),
        at = Text.PositionOf(hidden, quote)
    in
        if at < 0 then null else [ Inner = Text.Start(hidden, at), Rest = Text.Replace(Text.Replace(Text.Middle(hidden, at + 1), "#(E000)", if quote = "'" then "''" else "\"""), "#(E001)", "\\") ];

Yaml._Hide = (text as text, quote as text) as text =>
    if quote = "'" then Text.Replace(text, "''", "#(E000)")
    else if Text.Contains(text, "\") then Text.Replace(Text.Replace(text, "\\", "#(E001)"), "\""", "#(E000)")
    else text;

// text is what's between the quotes, as _Quoted returns it.
Yaml._Unquote = (text as text, quote as text) as text =>
    let
        // The escapes that JSON doesn't have.
        escapes = { {"\ ", " "}, {"\x", "\u00"}, {"\0", "\u0000"}, {"\a", "\u0007"}, {"\v", "\u000b"}, {"\e", "\u001b"}, {"\N", "\u0085"}, {"\_", "\u00a0"}, {"\L", "\u2028"}, {"\P", "\u2029"}, {"#(tab)", "\t"}, {"#(lf)", "\n"} },
        json = List.Accumulate(escapes, text, (t, e) => Text.Replace(t, e{0}, e{1})),
        // \U and eight digits, for characters such as emoji.
        long = Text.Split(json, "\U"),
        character = (t) => Character.FromNumber(BinaryFormat.UnsignedInteger32(Binary.FromText(Text.Start(t, 8), BinaryEncoding.Hex))) & Text.Middle(t, 8),
        short = Text.Combine({ long{0} } & List.Transform(List.Skip(long, 1), character)),
        restored = Text.Replace(Text.Replace(short, "#(E000)", "\"""), "#(E001)", "\\")
    in
        if quote = "'" then Text.Replace(text, "#(E000)", "'")
        else if Text.PositionOfAny(text, {"\", "#(E000)", "#(E001)"}) < 0 then text
        else Json.Document("""" & restored & """");

Yaml._QuotedLines = (doc as record, i as number, text as text, quote as text) as record =>
    let
        single = Yaml._Quoted(Text.Middle(text, 1), quote),
        // Not closed on this line, so take lines until one closes it.
        middle = List.Buffer(List.Generate(() => i + 1,
            each _ < doc[Count] and not Text.Contains(Yaml._Hide(doc[Text]{_}, quote), quote),
            each _ + 1)),
        last = i + 1 + List.Count(middle),
        closing = Yaml._Quoted(doc[Text]{last}, quote),
        blanks = List.Count(middle) - 1 - List.Last(List.Select(List.Positions(middle), each doc[Text]{middle{_}} <> ""), -1),
        wrapped = Yaml._Fold({ Yaml._Hide(Text.Middle(text, 1), quote) } & List.Transform(middle, each Yaml._Hide(doc[Text]{_}, quote)) & { closing[Inner] }, quote = """"),
        end = if single <> null then single & [ I = i ]
              else if last >= doc[Count] then Yaml._Error(doc, i, "the quote isn't closed")
              // A break just before the closing quote is a space, or line breaks after blank lines.
              else [ Inner = if closing[Inner] <> "" then wrapped else wrapped & (if blanks = 0 then " " else Text.Repeat("#(lf)", blanks)), Rest = closing[Rest], I = last ],
        rest = Text.Trim(end[Rest]),
        value = try Yaml._Unquote(end[Inner], quote)
    in
        if rest <> "" and not Text.StartsWith(rest, "#") then Yaml._Error(doc, end[I], "unexpected text after the closing quote")
        else if value[HasError] then Yaml._Error(doc, i, "the quoted text has an escape that isn't valid")
        else [ V = value[Value], I = end[I] + 1 ];

// Re-reads the value at the last anchor with this name before line i.
Yaml._Alias = (doc as record, i as number, name as text) as any =>
    let
        anchor = "&" & name,
        find = (line) => Text.PositionOf(" " & line & " ", " " & anchor & " "),
        at = List.Last(List.Select({0..i - 1}, each Text.Contains(doc[Text]{_}, anchor) and find(doc[Text]{_}) >= 0), null),
        text = doc[Text]{at},
        before = Text.TrimEnd(Text.Start(text, find(text))),
        rest = Text.TrimStart(Text.Middle(text, find(text) + Text.Length(anchor))),
        // "- key: &name" belongs to key, which is indented further than the line.
        nested = Text.Length(before) - Text.Length(Text.TrimStart(before, {"-", " "})),
        parent = doc[Indent]{at} + (if before = "" then -1 else if Text.EndsWith(before, ":") then nested else 0)
    in
        if at = null then Yaml._Error(doc, i, "there's no &" & name & " for *" & name)
        else Yaml._Value(doc, at, doc[Indent]{at} + Text.Length(text) - Text.Length(rest), rest, parent, Text.EndsWith(before, ":"))[V];

// [a, b] and { a: 1 }, which can span lines.
Yaml._Flow = (doc as record, i as number, text as text) as record =>
    let
        depth = (tokens) => List.Count(List.Select(tokens, each [T] = "[" or [T] = "{")) - List.Count(List.Select(tokens, each [T] = "]" or [T] = "}")),
        read = (line, t, before) => let tokens = List.Buffer(Yaml._Tokens(doc, line, t)) in [ Tokens = tokens, Depth = before + depth(tokens), Line = line ],
        lines = List.Buffer(List.Generate(
            () => read(i, text, 0),
            each _ <> null,
            each if [Depth] <= 0 then null
                 else if [Line] + 1 >= doc[Count] then Yaml._Error(doc, i, "the bracket isn't closed")
                 else read([Line] + 1, doc[Text]{[Line] + 1}, [Depth]))),
        tokens = List.Buffer(List.Combine(List.Transform(lines, each [Tokens]))),
        end = List.Last(lines)[Line],
        bad = Yaml._Error(doc, i, "the [ ] or { } value isn't valid"),
        at = (k) => if k < List.Count(tokens) then tokens{k}[T] else bad,

        node = (k) =>
            if at(k) = "[" then @series(k + 1, "]")
            else if at(k) = "{" then @series(k + 1, "}")
            else if at(k) = "text" then [ V = tokens{k}[V], K = k + 1 ]
            else if at(k) = "," or at(k) = "}" or at(k) = "]" then [ V = null, K = k ]
            else bad,
        // One item of a list, or one name and value of a mapping.
        element = (k, close) =>
            if close = "]" then node(k)
            else if at(k) <> "text" then bad
            else if at(k + 1) = ":" then node(k + 2) & [ N = tokens{k}[N] ]
            else [ N = tokens{k}[N], V = null, K = k + 1 ],
        series = (k, close) =>
            let
                items = List.Buffer(List.Generate(
                    () => if at(k) = close then null else @element(k, close),
                    each _ <> null,
                    each if at([K]) = close or (at([K]) = "," and at([K] + 1) = close) then null
                         else if at([K]) = "," then @element([K] + 1, close) else bad)),
                last = if List.IsEmpty(items) then k else List.Last(items)[K],
                values = List.Transform(items, each [V])
            in
                [ V = if close = "]" then List.Buffer(values) else Yaml._Merge(Record.FromList(values, List.Transform(items, each [N]))),
                  K = (if at(last) = "," then last + 1 else last) + 1 ],
        result = node(0)
    in
        if result[K] < List.Count(tokens) then bad else [ V = result[V], I = end + 1 ];

// The tokens on one line: [T] is a bracket, "," or ":", or "text" with its value V and its name N.
Yaml._Tokens = (doc as record, i as number, line as text) as list =>
    let
        token = (rest as text) =>
            let
                text = Text.TrimStart(rest),
                c = Text.Start(text, 1),
                quoted = Yaml._Quoted(Text.Middle(text, 1), c),
                value = Yaml._Unquote(quoted[Inner], c),
                ends = List.Select({ Text.PositionOfAny(text, {",", "[", "]", "{", "}"}), Text.PositionOf(text, ": "), Text.PositionOf(text, " #"),
                                     if Text.EndsWith(text, ":") then Text.Length(text) - 1 else -1 }, each _ >= 0),
                plain = Text.TrimEnd(Text.Start(text, List.Min(ends, Text.Length(text))))
            in
                if text = "" or c = "#" then null
                else if List.Contains({ "[", "]", "{", "}", ",", ":" }, c) then [ T = c, Rest = Text.Middle(text, 1) ]
                else if c = """" or c = "'" then
                    if quoted = null then Yaml._Error(doc, i, "quoted text inside [ ] or { } has to close on the same line")
                    else [ T = "text", V = value, N = value, Rest = quoted[Rest] ]
                else if c = "*" then [ T = "text", V = Yaml._Alias(doc, i, Text.Middle(plain, 1)), N = plain, Rest = Text.Middle(text, Text.Length(plain)) ]
                else [ T = "text", V = Yaml._Typed(plain), N = plain, Rest = Text.Middle(text, Text.Length(plain)) ]
    in
        List.Generate(() => token(line), each _ <> null, each token([Rest]));
