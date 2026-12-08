import Foundation

struct LimitRow: Codable, Identifiable {
    let id: String
    let title: String
    let used: Double
    let resetsAt: Double?
    let window: Double

    var remaining: Int { Int((100 - min(max(used, 0), 100)).rounded()) }
    var reset: Date? { resetsAt.map { Date(timeIntervalSince1970: $0) } }
    var shortTitle: String { id == "five_hour" ? "5 saat" : "Hafta" }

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

    static let empty = Snapshot(rows: [])

    static var sample: Snapshot {
        let now = Date().timeIntervalSince1970
        return Snapshot(
            rows: [
                LimitRow(id: "five_hour", title: "Claude 5 saatlik", used: 82, resetsAt: now + 1.5 * 3600, window: 5 * 3600),
                LimitRow(id: "seven_day", title: "Claude haftalık", used: 48, resetsAt: now + 4 * 86400, window: 7 * 86400),
            ],
            measuredAt: now - 120, todayTokens: 1_200_000_000, isSample: true)
    }

    /// Mac'te LimitJar uygulamasının yazdığı özet okunur.
    /// iPhone ve iPad'de henüz veri bağlantısı yok: açıkça "ÖRNEK" gösterilir.
    static func load() -> Snapshot {
        #if os(macOS)
        // Korumalı alanda NSHomeDirectory() kendi kutusunu verir; gerçek ev klasörü gerekir.
        guard let entry = getpwuid(getuid()), let home = entry.pointee.pw_dir else { return .empty }
        let url = URL(fileURLWithPath: String(cString: home)).appendingPathComponent(".claude/limitjar/snapshot.json")
        guard let data = try? Data(contentsOf: url), let value = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            return .empty
        }
        return value
        #else
        return .sample
        #endif
    }
}

enum Format {
    static let locale = Locale(identifier: "tr_TR")

    static func tokens(_ n: Double) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.maximumFractionDigits = n >= 1e6 ? 1 : 0
        let (value, unit): (Double, String) =
            n >= 1e9 ? (n / 1e9, " Mr") : n >= 1e6 ? (n / 1e6, " Mn") : n >= 1e3 ? (n / 1e3, " bin") : (n, "")
        return (f.string(from: NSNumber(value: value)) ?? "0") + unit
    }

    /// Bugünse "18:10", değilse "Cmt 13:00".
    static func when(_ date: Date, now: Date) -> String {
        var style = Date.FormatStyle.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
        if !Calendar.current.isDate(date, inSameDayAs: now) { style = style.weekday(.abbreviated) }
        return date.formatted(style.locale(locale))
    }
}
