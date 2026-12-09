import Foundation

// Bildirim kuralları: hangi limit için ne zaman haber verilir. Saf mantık; bildirimi
// gönderen Mac uygulamasıdır. Her uyarı bir limit döneminde (yenilenmeye kadar) bir kez gelir.

struct NotifySettings: Equatable {
    var on = true
    var at65 = true
    var at85 = true
    var pace = true
    var reset = false
}

struct NotifyEvent: Equatable {
    let id: String
    let title: String
    let body: String
}

/// Hangi uyarıların verildiğini hatırlar (UserDefaults'a JSON olarak yazılır).
struct NotifyState: Codable, Equatable {
    /// "Claude.seven_day.1797000000" → en son haber verilen doluluk eşiği (65 | 85).
    var levels: [String: Int] = [:]
    /// "Bu hızla yetmeyecek" uyarısı verilmiş dönemler.
    var paced: Set<String> = []
    /// "Claude.seven_day" → bilinen son yenilenme anı (geçince "yenilendi" denir).
    var resets: [String: Double] = [:]
}

enum Notify {
    static let thresholds = [85, 65]

    static func check(_ windows: [LimitWindow], at: Date?, now: Date, settings: NotifySettings, state: inout NotifyState) -> [NotifyEvent] {
        var events: [NotifyEvent] = []

        // 1) Yenilenme anı geçen pencereler. Mac uzun süre kapalı kaldıysa eski haber verilmez.
        for (key, reset) in state.resets where reset <= now.timeIntervalSince1970 {
            state.resets[key] = nil
            let parts = key.split(separator: ".").map(String.init)
            guard settings.on, settings.reset, parts.count == 2, now.timeIntervalSince1970 - reset < 6 * hourSeconds else { continue }
            let title = LimitWindow(key: parts[1], percent: 0, resetsAt: nil, provider: parts[0]).title
            events.append(NotifyEvent(id: "reset.\(key).\(Int(reset))",
                                      title: L("\(title) limitin yenilendi", "\(title) limit has reset"),
                                      body: L("Yeniden tam limitle çalışabilirsin.", "You have your full limit again.")))
        }

        for w in windows {
            guard let reset = w.resetsAt, reset > now else { continue }
            let period = "\(w.provider).\(w.key).\(Int(reset.timeIntervalSince1970))"
            state.resets["\(w.provider).\(w.key)"] = reset.timeIntervalSince1970
            let left = Pace.span(reset.timeIntervalSince(now))

            // 2) Doluluk eşikleri: aynı dönemde bir eşik bir kez; %90'a birden çıkınca yalnız %85.
            let level = thresholds.first { w.percent >= Double($0) } ?? 0
            let previous = state.levels[period] ?? 0
            if level > previous {
                state.levels[period] = level
                let enabled = thresholds.filter { $0 <= level && $0 > previous && ($0 == 85 ? settings.at85 : settings.at65) }
                if settings.on, let t = enabled.first {
                    events.append(NotifyEvent(id: "level.\(period).\(t)",
                                              title: L("\(w.title) limitin %\(t) doldu", "\(w.title) limit is \(t)% used"),
                                              body: L("Yenilenmesine \(left) var.", "Resets in \(left).")))
                }
            }

            // 3) Bu hızla yetmeyecek: yalnız taze veriyle (1 saatten yeni).
            guard let at, now.timeIntervalSince(at) < hourSeconds, !state.paced.contains(period) else { continue }
            let pace = Pace(window: w, at: at, now: now)
            if pace.state == .short {
                state.paced.insert(period)
                if settings.on && settings.pace {
                    events.append(NotifyEvent(id: "pace.\(period)",
                                              title: L("Bu hızla \(w.title.lowercased(with: Lang.locale)) limit yetmeyecek", "At this pace your \(w.title) limit won't last"),
                                              body: L("Yenilenmeden yaklaşık \(Pace.span(pace.early)) önce biter. Harcamayı yaklaşık %\(pace.cut) azalt.",
                                                      "It runs out about \(Pace.span(pace.early)) before it resets. Cut use by about \(pace.cut)%.")))
                }
            }
        }

        // Biten dönemlerin kayıtlarını at.
        let old = now.timeIntervalSince1970 - daySeconds
        let ended = { (period: String) in (Double(period.split(separator: ".").last ?? "") ?? 0) < old }
        state.levels = state.levels.filter { !ended($0.key) }
        state.paced = state.paced.filter { !ended($0) }
        return events
    }
}
