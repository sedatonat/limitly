import AppIntents

/// "Widget'ı Düzenle" ekranındaki seçenek.
enum Look: String, AppEnum {
    case auto, light, dark

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Görünüm"
    static var caseDisplayRepresentations: [Look: DisplayRepresentation] = [
        .auto: "Otomatik", .light: "Açık", .dark: "Koyu",
    ]
}

struct LookIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Görünüm"

    @Parameter(title: "Görünüm", default: .auto)
    var look: Look
}
