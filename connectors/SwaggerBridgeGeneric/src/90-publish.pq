[DataSource.Kind = "SwaggerBridgeGeneric", Publish = "SwaggerBridgeGeneric.Publish"]
shared SwaggerBridgeGeneric.Contents = () =>
    #table({"Name", "Version"}, {{ "SwaggerBridge", SwaggerBridgeGeneric.Version }});

SwaggerBridgeGeneric = [
    Authentication = [
        Anonymous = []
    ],
    Label = Extension.LoadString("DataSourceLabel")
];

SwaggerBridgeGeneric.Publish = [
    Beta = true,
    Category = "Other",
    ButtonText = { Extension.LoadString("ButtonTitle"), Extension.LoadString("ButtonHelp") },
    LearnMoreUrl = "https://github.com/kaylaehman/swaggerbridge"
];