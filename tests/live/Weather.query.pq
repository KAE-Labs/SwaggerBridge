// credential: Anonymous https://api.weather.gov/openapi.json
let
// @import-assertions
    nav = SwaggerBridgeGeneric.Contents("https://api.weather.gov/openapi.json", null, 1),
    stations = nav{[Name = "obs_stations"]}[Data],

    facts = {
        Fact("Lists endpoints", true, Table.RowCount(nav) > 20),
        Fact("Stations load",   true, Table.RowCount(stations()) > 0)
    }
in
    #"Facts.Summarize"(facts)
