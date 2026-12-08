import AppIntents

/// "Widget'ı Düzenle" ekranındaki seçenek.
enum Look: String, AppEnum {
    case auto, light, dark

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Appearance"
    static var caseDisplayRepresentations: [Look: DisplayRepresentation] = [
        .auto: "Automatic", .light: "Light", .dark: "Dark",
    ]
}

struct LookIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Appearance"

    @Parameter(title: "Appearance", default: .auto)
    var look: Look
}
