let
// @import-assertions

    facts = {
        Fact("1 + 1 equals 2",        2,        1 + 1),
        Fact("'abc' uppercased",      "ABC",    Text.Upper("abc"))
    }
in
    #"Facts.Summarize"(facts)