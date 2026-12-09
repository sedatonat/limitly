import Foundation

struct LimitRow: Codable, Identifiable {
    let id: String
    let title: String
    let used: Double
    let resetsAt: Double?
    let window: Double

    var remaining: Int { Int((100 - min(max(used, 0), 100)).rounded()) }
    var reset: Date? { resetsAt.map { Date(timeIntervalSince1970: $0) } }
    /// Gösterilecek yüzde: kullanılan (used = true) ya da kalan.
    func shown(_ used: Bool) -> Int { used ? 100 - remaining : remaining }
    var isCodex: Bool { id.hasPrefix("codex-") }
    /// "5 saat" / "Hafta"; Codex satırlarında başında "Codex".
    var shortTitle: String {
        let window = id.hasSuffix("five_hour") ? L("5 saat", "5 hours") : L("Hafta", "Week")
        return isCodex ? "Codex " + window.lowercased(with: Format.locale) : window
    }

    /// Sıfırlanma geçtiyse eldeki yüzde artık geçerli değildir.
    func expired(at now: Date) -> Bool { reset.map { $0 <= now } ?? false }

    /// Pencerenin kalan süresi, 0...1. Çubuktaki ince çizgi.
    func timeLeft(at now: Date) -> Double? {
        guard let reset, window > 0 else { return nil }
        return min(max(reset.timeIntervalSince(now) / window, 0), 1)
    }
}

struct Snapshot: Codable {
    var rows: [LimitRow]
    var measuredAt: Double?
    var todayTokens: Double?
    var isSample: Bool? = nil
    /// Mac'teki "kullanılanı göster" ayarı (eski özetlerde yok: kalan gösterilir).
    var showUsed: Bool? = nil

    var used: Bool { showUsed ?? false }

    static let empty = Snapshot(rows: [])

    static var sample: Snapshot {
        let now = Date().timeIntervalSince1970
        return Snapshot(
            rows: [
                LimitRow(id: "five_hour", title: L("Claude 5 saatlik", "Claude 5-hour"), used: 82, resetsAt: now + 1.5 * 3600, window: 5 * 3600),
                LimitRow(id: "seven_day", title: L("Claude haftalık", "Claude weekly"), used: 48, resetsAt: now + 4 * 86400, window: 7 * 86400),
            ],
            measuredAt: now - 120, todayTokens: 1_200_000_000, isSample: true, showUsed: true)
    }

    /// Mac'te Limitly uygulamasının yazdığı özet okunur (en yenisi).
    /// iPhone ve iPad'de henüz veri bağlantısı yok: açıkça "ÖRNEK" gösterilir.
    static func load() -> Snapshot {
        #if os(macOS)
        let found = SharedPlace.snapshotFiles.compactMap { url -> (Date, Snapshot)? in
            guard let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(Snapshot.self, from: data) else { return nil }
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return (date, value)
        }
        return found.max { $0.0 < $1.0 }?.1 ?? .empty
        #else
        return .sample
        #endif
    }
}

/// Uygulama ile widget'ın paylaştığı özet dosyası.
/// Ortak alan (App Group) kullanılır. Mac'te ekip kimliğiyle başlayan grup adı
/// geliştirici hesabında kayıt gerektirmez; iPhone'da "group." adı kayıt ister.
enum SharedPlace {
    #if os(macOS)
    static let group = "AM5TRWBH6U.com.sedatonat.limitjar"
    #else
    static let group = "group.com.sedatonat.limitjar"
    #endif

    /// Korumalı alanda NSHomeDirectory() kendi kutusunu verir; gerçek ev klasörü gerekir.
    static var realHome: URL {
        guard let entry = getpwuid(getuid()), let home = entry.pointee.pw_dir else { return URL(fileURLWithPath: NSHomeDirectory()) }
        return URL(fileURLWithPath: String(cString: home))
    }

    static var claudeFolder: URL { realHome.appendingPathComponent(".claude", isDirectory: true) }

    static var snapshotFiles: [URL] {
        var urls: [URL] = []
        if let box = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
            urls.append(box.appendingPathComponent("snapshot.json"))
        }
        urls.append(claudeFolder.appendingPathComponent("limitjar/snapshot.json"))
        return urls
    }
}

enum Format {
    static var locale: Locale { Lang.locale }

    static func tokens(_ n: Double) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.maximumFractionDigits = n >= 1e6 ? 1 : 0
        let (value, unit): (Double, String) =
            n >= 1e9 ? (n / 1e9, L(" Mr", "B")) : n >= 1e6 ? (n / 1e6, L(" Mn", "M")) : n >= 1e3 ? (n / 1e3, L(" bin", "K")) : (n, "")
        return (f.string(from: NSNumber(value: value)) ?? "0") + unit
    }

    /// Bugünse "18:10", değilse "Cmt 13:00".
    static func when(_ date: Date, now: Date) -> String {
        var style = Date.FormatStyle.dateTime.hour(.defaultDigits(amPM: .abbreviated)).minute(.twoDigits)
        if !Calendar.current.isDate(date, inSameDayAs: now) { style = style.weekday(.abbreviated) }
        return date.formatted(style.locale(locale))
    }
}
