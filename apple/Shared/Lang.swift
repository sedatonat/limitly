import Foundation

/// Uygulama iki dilli: Mac'in dili Türkçe ise Türkçe, değilse İngilizce.
enum Lang {
    static let turkish = (Bundle.main.preferredLocalizations.first ?? Locale.preferredLanguages.first ?? "en").hasPrefix("tr")
    static let locale = Locale(identifier: turkish ? "tr_TR" : "en_US")
}

/// Aynı yazının Türkçesi ve İngilizcesi.
func L(_ tr: String, _ en: String) -> String { Lang.turkish ? tr : en }

/// Yüzde: Türkçede "%52", İngilizcede "52%".
func pct(_ n: Int) -> String { Lang.turkish ? "%\(n)" : "\(n)%" }
