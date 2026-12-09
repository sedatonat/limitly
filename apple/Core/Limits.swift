import Foundation

// Abonelik limit doluluğu. Uygulama hiçbir oturum anahtarı okumaz ve internete
// bağlanmaz. Claude Code, durum satırı betiğine limit bilgisini resmî olarak
// verir; betik onu ~/.claude/limitjar/limits.json dosyasına yazar.

struct LimitWindow: Equatable {
    let key: String          // five_hour | seven_day
    let percent: Double      // kullanılan, 0...100
    let resetsAt: Date?
    var provider = "Claude"

    var remaining: Int { 100 - Int(percent.rounded()) }
    var length: Double { key == "five_hour" ? 5 * hourSeconds : 7 * daySeconds }
    var title: String { key == "five_hour" ? L("\(provider) 5 saatlik", "\(provider) 5-hour") : L("\(provider) haftalık", "\(provider) weekly") }
    var balance: String { key == "five_hour" ? L("5 saatlik bakiye", "5-hour balance") : L("Haftalık bakiye", "Weekly balance") }
    var usage: String { key == "five_hour" ? L("5 saatlik kullanım", "5-hour usage") : L("Haftalık kullanım", "Weekly usage") }
}

struct Limits: Equatable {
    var windows: [LimitWindow] = []
    var at: Date?          // verinin yazıldığı an
    var calledAt: Date?    // Claude Code betiği en son ne zaman çalıştırdı

    /// En sıkışık pencere: en çok dolmuş olan (eşitse 5 saatlik). Haftalık %95 iken 5 saatlik %20
    /// diye üst bar sakin görünmesin.
    var main: LimitWindow? {
        windows.min { a, b in a.percent != b.percent ? a.percent > b.percent : a.key == "five_hour" && b.key != "five_hour" }
    }

    static func parse(_ data: Data, now: Date = Date()) -> [LimitWindow] {
        guard let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        return ["five_hour", "seven_day"].compactMap { key in
            guard let w = body[key] as? [String: Any], let used = w["used_percentage"] as? NSNumber,
                  CFGetTypeID(used) != CFBooleanGetTypeID() else { return nil }
            let resets = (w["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
            if let resets, resets < now { return nil } // süresi geçmiş pencere gösterilmez
            return LimitWindow(key: key, percent: min(max(used.doubleValue, 0), 100), resetsAt: resets)
        }
    }

    static func read(folder: URL, now: Date = Date()) -> Limits {
        let file = folder.appendingPathComponent("limits.json")
        let mtime = { (url: URL) in try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate }
        let windows = (try? Data(contentsOf: file)).map { parse($0, now: now) } ?? []
        return Limits(windows: windows, at: mtime(file), calledAt: mtime(folder.appendingPathComponent("last-call")))
    }
}

extension Limits {
    /// Codex limitleri: Codex her yanıtta kayda yazar (5 saat = 300 dk, hafta = 10080 dk).
    init(codex rate: RateSnapshot?, now: Date = Date()) {
        self.init()
        guard let rate else { return }
        at = Date(timeIntervalSince1970: rate.time)
        calledAt = at
        windows = rate.windows.compactMap { w in
            let key = w.minutes == 300 ? "five_hour" : w.minutes == 10080 ? "seven_day" : nil
            guard let key else { return nil }
            let resets = w.resetsAt.map { Date(timeIntervalSince1970: $0) }
            if let resets, resets < now { return nil } // süresi geçmiş pencere gösterilmez
            return LimitWindow(key: key, percent: min(max(w.used, 0), 100), resetsAt: resets, provider: "Codex")
        }
        .sorted { $0.key < $1.key }
    }
}

/// "Bu hızla limit yeter mi?" Pencerenin başından ölçüm anına kadarki ortalama hız ileriye uzatılır.
struct Pace: Equatable {
    enum State { case done, unknown, enough, short }
    var state: State
    var timeLeft: Double?      // 0...1
    var early: Double = 0      // saniye: limit yenilenmeden ne kadar önce biter
    var cut = 0                // yetmesi için harcamayı yüzde kaç azaltmalı

    init(state: State, timeLeft: Double?, early: Double = 0, cut: Int = 0) {
        self.state = state; self.timeLeft = timeLeft; self.early = early; self.cut = cut
    }

    init(window w: LimitWindow, at: Date?, now: Date = Date()) {
        let length = w.length
        let timeLeft = w.resetsAt.map { min(1, max(0, $0.timeIntervalSince(now) / length)) }
        if w.percent >= 100 { self.init(state: .done, timeLeft: timeLeft); return }
        guard let resets = w.resetsAt?.timeIntervalSince1970, let at = at?.timeIntervalSince1970 else {
            self.init(state: .unknown, timeLeft: timeLeft); return
        }
        if w.percent <= 0 { self.init(state: .enough, timeLeft: timeLeft); return }
        let elapsed = length - (resets - at)
        // Pencerenin ilk onda birinde ortalama hız yanıltır.
        if elapsed < length / 10 { self.init(state: .unknown, timeLeft: timeLeft); return }
        let rate = w.percent / elapsed
        let early = resets - (at + (100 - w.percent) / rate)
        if early <= 0 { self.init(state: .enough, timeLeft: timeLeft); return }
        let needed = (100 - w.percent) / (resets - at)
        let cut = min(95, max(5, Int(((1 - needed / rate) * 20).rounded()) * 5))
        self.init(state: .short, timeLeft: timeLeft, early: early, cut: cut)
    }

    /// "1 gün" · "3 saat" · "20 dakika"
    static func span(_ seconds: Double) -> String {
        let hours = seconds / hourSeconds
        if hours >= 22 { let d = max(1, Int((hours / 24).rounded())); return L("\(d) gün", d == 1 ? "1 day" : "\(d) days") }
        if hours >= 1 { let h = Int(hours.rounded()); return L("\(h) saat", h == 1 ? "1 hour" : "\(h) hours") }
        let m = max(1, Int((seconds / 60).rounded()))
        return L("\(m) dakika", m == 1 ? "1 minute" : "\(m) minutes")
    }
}
