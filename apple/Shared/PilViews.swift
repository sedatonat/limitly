import SwiftUI
import WidgetKit

// Her limit bir pil satırı. Çubuk KALAN limiti,
// ince çizgi KALAN süreyi gösterir. Çubuk çizginin gerisindeyse hızlısın.

enum Palette {
    static func color(_ light: UInt, _ dark: UInt) -> Color {
        #if os(macOS)
        return Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
        #else
        return Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
        #endif
    }

    static let background = color(0xFFFFFF, 0x1B2029)
    static let ink = color(0x17202A, 0xF2F4F8)
    static let soft = color(0x55606D, 0xAEB7C4)
    static let track = color(0xE3E8EF, 0x3A4250)
    static let blue = color(0x1F6FB2, 0x6CB4EE)
    static let amber = color(0xA86200, 0xF0B048)
    static let red = color(0xA3123A, 0xFF7A90)

    static func level(_ remaining: Int) -> Color {
        switch Alert(remaining: remaining) {
        case .bad: red
        case .warn: amber
        case .none: blue
        }
    }
}

struct PilBar: View {
    let row: LimitRow
    let now: Date
    var used = false
    var fill: Color? = nil
    var track: Color = Palette.track
    var mark: Color = Palette.ink

    var body: some View {
        GeometryReader { geo in
            let expired = row.expired(at: now)
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                if !expired {
                    Capsule()
                        .fill(fill ?? Palette.level(row.remaining))
                        .frame(width: geo.size.width * CGFloat(row.shown(used)) / 100)
                        .widgetAccentable()
                    // İnce çizgi: kalan gösteriliyorsa kalan süre, kullanılan gösteriliyorsa geçen süre.
                    if let left = row.timeLeft(at: now) {
                        let time = used ? 1 - left : left
                        Rectangle().fill(mark)
                            .frame(width: 2, height: geo.size.height + 6)
                            .offset(x: (geo.size.width - 2) * time)
                    }
                }
            }
        }
        .frame(height: 8)
        .accessibilityElement()
        .accessibilityLabel(row.title)
        .accessibilityValue(row.expired(at: now) ? L("veri bekleniyor", "waiting for data") : status(row, used))
    }
}

/// "yüzde 56 kullanıldı" / "yüzde 44 kaldı" (ekran okuyucu için).
private func status(_ row: LimitRow, _ used: Bool) -> String {
    used ? L("yüzde \(row.shown(true)) kullanıldı", "\(row.shown(true)) percent used") : L("yüzde \(row.remaining) kaldı", "\(row.remaining) percent left")
}

/// Kilit ekranı kısa yazısı: "Hafta %56 kullanıldı" / "Hafta %44 kaldı".
func shortStatus(_ row: LimitRow, _ used: Bool) -> String {
    used ? L("\(row.shortTitle) %\(row.shown(true)) kullanıldı", "\(row.shortTitle) \(row.shown(true))% used")
         : L("\(row.shortTitle) %\(row.remaining) kaldı", "\(row.shortTitle) \(row.remaining)% left")
}

private func percent(_ row: LimitRow, _ now: Date, _ used: Bool) -> String {
    row.expired(at: now) ? "—" : pct(row.shown(used))
}

private func measured(_ snapshot: Snapshot, _ now: Date) -> String {
    if snapshot.isSample == true { return L("ÖRNEK veri", "SAMPLE data") }
    guard let at = snapshot.measuredAt else { return "" }
    return L("\(Format.when(Date(timeIntervalSince1970: at), now: now)) ölçüldü", "measured \(Format.when(Date(timeIntervalSince1970: at), now: now))")
}

struct NoData: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "Limitly").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.ink)
            Text(L("Limit verisi yok. Mac'te Limitly'yi aç ve kurulumu tamamla.", "No limit data. Open Limitly on your Mac and finish setup."))
                .font(.system(size: 12)).foregroundStyle(Palette.soft)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SmallPil: View {
    let snapshot: Snapshot
    let now: Date

    var body: some View {
        if snapshot.rows.isEmpty {
            NoData()
        } else {
            // Küçük widget'a en çok iki satır sığar: Claude ve Codex varsa her birinin en sıkışığı.
            let rows = snapshot.rows.count <= 2 ? snapshot.rows
                : [false, true].compactMap { codex in snapshot.rows.filter { $0.isCodex == codex && !$0.expired(at: now) }.min { $0.remaining < $1.remaining } }
            VStack(alignment: .leading, spacing: 12) {
                ForEach(rows) { row in
                    VStack(spacing: 5) {
                        HStack {
                            Text(row.shortTitle).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.ink)
                            Spacer()
                            Text(percent(row, now, snapshot.used)).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.ink)
                        }
                        PilBar(row: row, now: now, used: snapshot.used)
                        if rows.count == 1, let reset = row.reset {
                            Text(row.expired(at: now) ? L("yenilendi, veri bekleniyor", "reset, waiting for data") : L("\(Format.when(reset, now: now)) yenilenir", "resets \(Format.when(reset, now: now))"))
                                .font(.system(size: 12)).foregroundStyle(Palette.soft)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
                        }
                    }
                }
                Spacer(minLength: 0)
                if let today = snapshot.todayTokens, rows.count == 1 {
                    Text(L("Bugün ", "Today ") + Format.tokens(today)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.ink)
                }
                Text(measured(snapshot, now)).font(.system(size: 11)).foregroundStyle(Palette.soft)
            }
        }
    }
}

struct MediumPil: View {
    let snapshot: Snapshot
    let now: Date

    var body: some View {
        if snapshot.rows.isEmpty {
            NoData()
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(verbatim: "Limitly").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.ink)
                    Spacer()
                    Text(snapshot.used ? L("kullanılan", "used") : L("kalan", "left")).font(.system(size: 12)).foregroundStyle(Palette.soft)
                }
                ForEach(snapshot.rows) { row in
                    VStack(spacing: 5) {
                        HStack {
                            Text(row.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.ink)
                            Spacer()
                            Text(detail(row)).font(.system(size: 12)).foregroundStyle(Palette.soft)
                        }
                        PilBar(row: row, now: now, used: snapshot.used)
                    }
                }
                Spacer(minLength: 0)
                HStack {
                    if let today = snapshot.todayTokens {
                        Text(L("Bugün \(Format.tokens(today)) token", "Today \(Format.tokens(today)) tokens"))
                    }
                    Spacer()
                    Text(measured(snapshot, now))
                }
                .font(.system(size: 11)).foregroundStyle(Palette.soft)
            }
        }
    }

    private func detail(_ row: LimitRow) -> String {
        if row.expired(at: now) { return L("veri bekleniyor", "waiting for data") }
        guard let reset = row.reset else { return percent(row, now, snapshot.used) }
        return "\(percent(row, now, snapshot.used)) · \(Format.when(reset, now: now))"
    }
}

/// Kilit ekranı: en sıkışık limit.
func tightest(_ snapshot: Snapshot, _ now: Date) -> LimitRow? {
    snapshot.rows.filter { !$0.expired(at: now) }.min { $0.remaining < $1.remaining }
}

struct RectanglePil: View {
    let snapshot: Snapshot
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if snapshot.rows.isEmpty {
                Text(L("Limitly: veri yok", "Limitly: no data")).font(.system(size: 12))
            }
            ForEach(snapshot.rows) { row in
                PilBar(row: row, now: now, used: snapshot.used, fill: .primary, track: .primary.opacity(0.25), mark: .primary)
            }
            if let row = tightest(snapshot, now) {
                Text(shortStatus(row, snapshot.used) + (snapshot.isSample == true ? L(" · ÖRNEK", " · SAMPLE") : ""))
                    .font(.system(size: 12, weight: .semibold))
            }
        }
    }
}

struct CirclePil: View {
    let snapshot: Snapshot
    let now: Date

    var body: some View {
        let row = tightest(snapshot, now)
        VStack(spacing: 0) {
            Text(row.map { pct($0.shown(snapshot.used)) } ?? "—").font(.system(size: 17, weight: .bold))
            Text(row?.shortTitle ?? L("veri", "data")).font(.system(size: 10))
        }
    }
}
