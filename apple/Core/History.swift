import Foundation

// Haftalık limitin gün gün nasıl dolduğu. Claude Code geçmiş vermez; uygulama açıkken
// gördüğü rakamları kendisi biriktirir (saatte bir nokta, en çok 8 gün).

struct LimitPoint: Equatable {
    let at: Double       // ölçüm anı
    let used: Double     // kullanılan, 0...100
    let resets: Double   // ait olduğu haftanın yenilenme anı

    var plist: [Double] { [at, used, resets] }
    init(at: Double, used: Double, resets: Double) { self.at = at; self.used = used; self.resets = resets }
    init?(plist: Any) {
        guard let list = plist as? [Any] else { return nil }
        let n = list.compactMap { ($0 as? Double) ?? Double("\($0)") }
        guard n.count == 3 else { return nil }
        self.init(at: n[0], used: n[1], resets: n[2])
    }
}

enum History {
    static func add(_ points: [LimitPoint], window: LimitWindow, at: Date) -> [LimitPoint] {
        guard window.key == "seven_day", let reset = window.resetsAt else { return points }
        let new = LimitPoint(at: at.timeIntervalSince1970, used: window.percent, resets: reset.timeIntervalSince1970)
        var out = points
        if let last = out.last {
            guard new.at > last.at else { return points }
            // Aynı saat içindeki ölçümlerden yalnız sonuncusu tutulur.
            if Int(last.at / hourSeconds) == Int(new.at / hourSeconds), week(last, reset) { out.removeLast() }
        }
        out.append(new)
        return out.filter { $0.at > new.at - 8 * daySeconds }
    }

    /// Yenilenme anı birkaç saniye oynayabilir; aynı hafta sayılır.
    static func week(_ point: LimitPoint, _ reset: Date) -> Bool { abs(point.resets - reset.timeIntervalSince1970) < hourSeconds }
}
