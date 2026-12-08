import AppKit
import SwiftUI

/// Panel renkleri (gündüz / gece). Gece/gündüz seçimi uygulamanın görünümünü değiştirir.
enum Ink {
    static let bg = Palette.color(0xFFFFFF, 0x1B1D22)
    static let ink = Palette.color(0x17202A, 0xF2F4F8)
    static let soft = Palette.color(0x5D6875, 0xA5AEBB)
    static let track = Palette.color(0xE3E8EF, 0x353A45)
    static let card = Palette.color(0xF2F4F8, 0x262A32)
    static let accent = Palette.color(0x1F6FB2, 0x6CB4EE)
    static let past = Palette.color(0xA9C6E0, 0x3A5874)
    static let time = Palette.color(0x55606D, 0x8A94A3)
    static let warn = Palette.color(0xA86200, 0xF0B048)
    static let bad = Palette.color(0xA3123A, 0xFF7A90)
    static let models = [accent, Palette.color(0x8A5CD6, 0xA98BEA), Palette.color(0xC77700, 0xF0B048),
                         Palette.color(0x1E7F4F, 0x5CC48C), Palette.color(0x8A94A3, 0x8A94A3)]
}

private let periods: [(key: String, title: String)] = [("today", "Bugün"), ("last5h", "Son 5 saat"), ("week", "7 gün"), ("month", "30 gün")]

struct PanelView: View {
    @EnvironmentObject private var store: Store
    @State private var period = "today"
    @State private var settingsOpen: Bool
    @State private var contentHeight: CGFloat = 600
    @State private var copied = false
    /// Resim olarak kaydederken kaydırma alanı olmadan çizilir.
    private let still: Bool

    init(still: Bool = false, settingsOpen: Bool = false) {
        self.still = still
        _settingsOpen = State(initialValue: settingsOpen)
    }

    private var maxHeight: CGFloat { (NSScreen.main?.visibleFrame.height ?? 800) - 40 }

    var body: some View {
        if still {
            styled(content.padding(16)).frame(width: 340)
        } else {
            styled(ScrollView {
                content
                    .padding(16)
                    .background(GeometryReader { Color.clear.preference(key: HeightKey.self, value: $0.size.height) })
            }
            .scrollIndicators(.never)
            .frame(width: 340, height: min(contentHeight, maxHeight)))
            .onPreferenceChange(HeightKey.self) { contentHeight = $0 }
            .onAppear { store.refresh() }
        }
    }

    private func styled<V: View>(_ view: V) -> some View {
        view
            .background(Ink.bg)
            .foregroundStyle(Ink.ink)
            .font(.system(size: 13))
            .monospacedDigit()
    }

    @ViewBuilder private var content: some View {
        if !store.onboarded { Welcome() } else { main }
    }

    @ViewBuilder private var main: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            Segment(options: [(Store.Provider.claude, "Claude", "Claude aboneliği (Claude Code)"),
                              (.codex, "Codex", "ChatGPT aboneliği (Codex)")],
                    selection: $store.tab, wide: true)
            if store.tab == .claude && store.fableChats > 0 { fableNote }
            if store.tab == .codex { codexLimitSection } else { limitSection }
            Divider().overlay(Ink.track).padding(.vertical, 2)
            usageSection
            if settingsOpen { settings }
            footer
        }
    }

    // MARK: Başlık

    private var header: some View {
        HStack {
            Text("LimitJar").font(.system(size: 15, weight: .bold))
            Spacer()
            Segment(options: [(Store.Theme.system, "Oto", "Bilgisayarın ayarını izle"),
                              (.light, "☀︎", "Gündüz modu"), (.dark, "☾", "Gece modu")],
                    selection: $store.theme)
        }
    }

    /// Fable limiti hızlı tüketir: hangi durumda olduğunu açıkça söyle.
    private var fableNote: some View {
        HStack(spacing: 8) {
            Text("Fable").font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Color(nsColor: RingIcon.violet), in: RoundedRectangle(cornerRadius: 5))
            Text(store.fableChats == 1 ? "Bir sohbet şu an Fable ile çalışıyor." : "\(store.fableChats) sohbet şu an Fable ile çalışıyor.")
                .foregroundStyle(Ink.soft)
        }
        .help("Son 10 dakikada Fable'ın yanıt verdiği Claude Code sohbetleri")
    }

    // MARK: Limit

    @ViewBuilder private var limitSection: some View {
        if store.folder == nil || !store.folderLooksRight {
            Note {
                Text(store.folder == nil
                     ? "LimitJar'ın Claude Code kayıtlarını okuyabilmesi için .claude klasörünü bir kez seçmen gerekiyor. Uygulama yalnız token kayıtlarını ve limit dosyasını okur."
                     : "Seçilen klasörde Claude Code kayıtları yok. Ev klasöründeki .claude klasörünü seç.")
                Button("Klasörü seç") { store.chooseFolder() }.buttonStyle(Pill())
            }
        } else if let main = store.limits.main {
            limit(main, store.limits)
        } else {
            Note {
                Text(store.limits.calledAt == nil
                     ? "Limit verisi yok. Claude Code'un limit bilgisini LimitJar'a vermesi için bir kez kurulum yap:"
                     : "Claude Code bağlandı ama henüz limit bilgisi göndermedi. Terminalde claude'a bir mesaj gönder.")
                if store.limits.calledAt == nil {
                    Text("1. Komutu kopyala ve Terminal'e yapıştır.\n2. Terminalde claude'u aç ve bir mesaj gönder.")
                        .foregroundStyle(Ink.soft)
                    Button(copied ? "Kopyalandı" : "Kurulum komutunu kopyala") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(Setup.command, forType: .string)
                        copied = true
                    }
                    .buttonStyle(Pill())
                }
            }
        }
    }

    @ViewBuilder private var codexLimitSection: some View {
        if store.codexFolder == nil || !store.codexFolderLooksRight {
            Note {
                Text(store.codexFolder == nil
                     ? "Codex kullanıyorsan .codex klasörünü bir kez seç. LimitJar oradan yalnız token sayılarını ve limit bilgisini okur."
                     : "Seçilen klasörde Codex kayıtları yok. Ev klasöründeki .codex klasörünü seç.")
                Button("Codex klasörünü seç") { store.chooseFolder(.codex) }.buttonStyle(Pill())
            }
        } else if let main = store.codexLimits.main {
            limit(main, store.codexLimits)
        } else {
            Note {
                Text("Güncel Codex limit bilgisi yok. Codex limitini her yanıtla birlikte kaydeder: Codex'te bir mesaj gönderince burada görünür.")
            }
        }
    }

    @ViewBuilder private func limit(_ main: LimitWindow, _ limits: Limits) -> some View {
        let pace = Pace(window: main, at: limits.at, now: store.now)
        let alert = Alert(remaining: main.remaining)
        let level = alert == .bad ? Ink.bad : alert == .warn || pace.state == .short ? Ink.warn : Ink.accent

        Text("%\(main.remaining)")
            .font(.system(size: 88, weight: .heavy)).tracking(-3)
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Yüzde \(main.remaining) bakiye")
        HStack {
            Text(main.balance).bold()
            Spacer()
            if let reset = main.resetsAt { Text(shortLeft(reset.timeIntervalSince(store.now))).bold().help("Yenilenmeye kalan süre") }
        }
        if let answer = answer(pace) {
            answer
                .font(.system(size: 18))
                .lineSpacing(2)
                .padding(.vertical, 11).padding(.horizontal, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Ink.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .leading) {
                    UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12)
                        .fill(pace.state == .short ? Ink.warn : pace.state == .done ? Ink.bad : Ink.accent)
                        .frame(width: 6)
                }
        }
        labelled("Kalan limit", "%\(main.remaining)")
        ThickBar(fraction: Double(main.remaining) / 100, color: level)
        if let time = pace.timeLeft {
            labelled("Kalan süre", "%\(Int((time * 100).rounded()))")
            ThickBar(fraction: time, color: Ink.time)
        }
        if pace.state == .short {
            Text("Yetmesi için \(main.key == "seven_day" ? "günlük harcamayı" : "harcamayı") yaklaşık %\(pace.cut) azalt.")
                .foregroundStyle(Ink.soft)
        }
        ForEach(limits.windows.filter { $0 != main }, id: \.key) { w in
            labelled(w.balance, "%\(w.remaining)")
        }
    }

    private func answer(_ pace: Pace) -> Text? {
        switch pace.state {
        case .short: Text("Bu hızla limit, yenilenmeden yaklaşık ") + Text("\(Pace.span(pace.early)) önce").bold() + Text(" biter.")
        case .enough: Text("Bu hızla limit, yenilenene kadar ") + Text("yeter").bold() + Text(".")
        case .done: Text("Limit ") + Text("doldu").bold() + Text(". Yenilenmesini bekle.")
        case .unknown: nil
        }
    }

    // MARK: Kullanım

    @ViewBuilder private var usageSection: some View {
        let current = store.tabSummary?.periods[period]
        HStack {
            Menu {
                ForEach(periods, id: \.key) { p in Button(p.title) { period = p.key } }
            } label: {
                Text(periods.first { $0.key == period }!.title).foregroundStyle(Ink.soft)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            Spacer()
            if let u = current?.usage {
                Text("\(Format.tokens(Double(u.total))) token").bold()
                    .help(["Girdi \(Format.tokens(Double(u.input)))", "Çıktı \(Format.tokens(Double(u.output)))",
                           "Önbelleğe yazma \(Format.tokens(Double(u.write)))", "Önbellekten okuma \(Format.tokens(Double(u.read)))",
                           "\(u.requests.formatted(.number.locale(Format.locale))) istek"].joined(separator: "\n"))
            }
        }
        if let current {
            ModelRows(period: current)
            if let days = store.tabSummary?.days { WeekChart(days: days) }
        } else if (store.tab == .codex ? store.codexFolder : store.folder) != nil {
            Text(store.scanError ?? "Kayıtlar okunuyor…\(store.progress.map { " %\(Int($0 * 100))" } ?? "")")
                .foregroundStyle(Ink.soft)
        }
    }

    // MARK: Ayarlar ve alt satır

    private var settings: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Bilgisayar açılınca başlat", isOn: Binding(get: { store.startsAtLogin }, set: { store.setStartsAtLogin($0) }))
                .toggleStyle(.switch).controlSize(.small)
            Button("Claude klasörünü değiştir") { store.chooseFolder() }.buttonStyle(Pill())
            Button(store.codexFolder == nil ? "Codex klasörünü seç" : "Codex klasörünü değiştir") { store.chooseFolder(.codex) }
                .buttonStyle(Pill())
            Button("LimitJar'dan çık") { NSApp.terminate(nil) }.buttonStyle(Pill())
        }
        .padding(.top, 10)
        .overlay(alignment: .top) { Rectangle().fill(Ink.track).frame(height: 1) }
        .padding(.top, 10)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(status).foregroundStyle(Ink.soft)
            Spacer()
            Button("↻ Yenile") { store.refresh() }.buttonStyle(.plain).foregroundStyle(Ink.soft)
            Button("⚙︎") { settingsOpen.toggle() }.buttonStyle(.plain).foregroundStyle(Ink.soft)
                .accessibilityLabel("Ayarlar")
        }
        .font(.system(size: 11))
        .padding(.top, 10)
    }

    private var status: String {
        guard let updated = store.updatedAt else { return "" }
        var text = "Güncellendi \(updated.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Format.locale)))"
        if let at = store.tabLimits.at {
            let minutes = Int(store.now.timeIntervalSince(at) / 60)
            text += " · limit " + (minutes < 1 ? "az önce" : minutes < 60 ? "\(minutes) dk önce" : Format.when(at, now: store.now))
        }
        return text
    }

    private func labelled(_ left: String, _ right: String) -> some View {
        HStack { Text(left).foregroundStyle(Ink.soft); Spacer(); Text(right).bold() }
    }

    /// "4g 6sa" · "2sa 15dk"
    private func shortLeft(_ seconds: Double) -> String {
        let minutes = max(0, Int((seconds / 60).rounded()))
        let d = minutes / 1440, h = minutes % 1440 / 60
        return d > 0 ? "\(d)g \(h)sa" : h > 0 ? "\(h)sa \(minutes % 60)dk" : "\(minutes)dk"
    }
}

// MARK: Karşılama

/// İlk açılış: üç adım tek yerde, biten adımın yanında ✓.
struct Welcome: View {
    @EnvironmentObject private var store: Store
    @State private var codexSkipped = false
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("LimitJar").font(.system(size: 15, weight: .bold))
                Spacer()
                Segment(options: [(Store.Theme.system, "Oto", "Bilgisayarın ayarını izle"),
                                  (.light, "☀︎", "Gündüz modu"), (.dark, "☾", "Gece modu")],
                        selection: $store.theme)
            }
            Text("Hoş geldin!").font(.system(size: 22, weight: .heavy))
            Text("Claude ve Codex limitini üst barda görmek için üç kısa adım var. Hepsini bir kez yapman yeterli.")
                .foregroundStyle(Ink.soft)
                .fixedSize(horizontal: false, vertical: true)

            step(1, "Claude klasörünü seç", done: store.folderLooksRight,
                 detail: "Açılan pencerede .claude hazır seçili gelir; \"Bu klasörü kullan\"a bas. Token kullanımın hemen görünür.") {
                Button(store.folder == nil ? "Klasörü seç" : "Başka klasör seç") { store.chooseFolder() }.buttonStyle(Pill())
            }
            step(2, "Codex klasörünü seç", done: store.codexFolderLooksRight, skipped: codexSkipped && !store.codexFolderLooksRight,
                 detail: "Codex (ChatGPT) kullanıyorsan .codex klasörünü seç. Codex limiti ayrıca kurulum istemez.") {
                HStack(spacing: 6) {
                    Button(store.codexFolder == nil ? "Klasörü seç" : "Başka klasör seç") { store.chooseFolder(.codex) }.buttonStyle(Pill())
                    if store.codexFolder == nil {
                        Button("Kullanmıyorum") { codexSkipped = true }.buttonStyle(Pill())
                    }
                }
            }
            step(3, "Claude limitini bağla", done: store.claudeLimitReady,
                 detail: "Limit yüzdesini Claude Code verir. Komutu kopyala, Terminal'e yapıştırıp Enter'a bas, sonra Claude Code'a bir mesaj gönder.") {
                Button(copied ? "Kopyalandı — Terminal'e yapıştır" : "Kurulum komutunu kopyala") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(Setup.command, forType: .string)
                    copied = true
                }
                .buttonStyle(Pill())
                .disabled(!store.folderLooksRight)
            }

            Button {
                store.onboarded = true
            } label: {
                Text(allDone ? "Başla" : "Şimdilik geç, sonra yaparım")
                    .fontWeight(.semibold)
                    .foregroundStyle(allDone ? Ink.bg : Ink.ink)
                    .frame(maxWidth: .infinity)
                    .padding(8)
                    .background(allDone ? Ink.accent : Ink.card, in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        // Adımlar başka yerde (Terminal, Claude Code) tamamlanıyor: birkaç saniyede bir yokla.
        .task {
            while !Task.isCancelled {
                store.refreshLimits()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private var allDone: Bool {
        store.folderLooksRight && store.claudeLimitReady && (store.codexFolderLooksRight || codexSkipped)
    }

    private func step<Action: View>(_ n: Int, _ title: String, done: Bool, skipped: Bool = false, detail: String,
                                    @ViewBuilder action: () -> Action) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle().fill(done ? Ink.accent : Ink.card)
                Text(done ? "✓" : skipped ? "–" : "\(n)")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(done ? Ink.bg : Ink.soft)
            }
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).bold().foregroundStyle(skipped ? Ink.soft : Ink.ink)
                if !done && !skipped {
                    Text(detail).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                    action()
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(n). adım: \(title)\(done ? ", tamamlandı" : skipped ? ", atlandı" : "")")
    }
}

// MARK: Parçalar

private struct HeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Satırın arkası modelin payı kadar dolar (en az 3 nokta: küçük pay da görünsün).
struct ModelRows: View {
    let period: Period

    var body: some View {
        let list = rows
        if list.isEmpty {
            Text("Bu dönemde kullanım yok.").foregroundStyle(Ink.soft)
        }
        ForEach(Array(list.enumerated()), id: \.offset) { i, row in
            let share = period.usage.total > 0 ? Double(row.total) / Double(period.usage.total) : 0
            HStack {
                Text(row.name)
                Spacer()
                Text("\(percent(share * 100)) · \(Format.tokens(Double(row.total)))").bold()
            }
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(alignment: .leading) {
                GeometryReader { geo in
                    Ink.models[min(i, 4)].opacity(0.45).frame(width: max(3, geo.size.width * share))
                }
            }
            .background(Ink.track)
            .clipShape(RoundedRectangle(cornerRadius: 7))
        }
    }

    private var rows: [(name: String, total: Int)] {
        var list = period.models.prefix(4).map { (ModelRows.name($0.model), $0.usage.total) }
        let rest = period.models.dropFirst(4).reduce(0) { $0 + $1.usage.total }
        if period.models.count > 4 { list.append(("Diğer", rest)) }
        return list
    }

    private func percent(_ n: Double) -> String {
        if n > 0 && n < 0.1 { return "<%0,1" }
        return "%" + n.formatted(.number.precision(.fractionLength(0...(n < 10 ? 1 : 0))).locale(Format.locale))
    }

    /// "claude-sonnet-5-5-20261001" → "Sonnet 5.5" · "gpt-5.6-sol" → "GPT-5.6 Sol"
    static func name(_ id: String) -> String {
        if id.hasPrefix("gpt-") {
            let parts = id.dropFirst(4).split(separator: "-")
            guard let version = parts.first else { return "GPT" }
            return (["GPT-\(version)"] + parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }).joined(separator: " ")
        }
        var s = id.replacingOccurrences(of: "^claude-", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "-\\d{8}$", with: "", options: .regularExpression)
        let parts = s.split(separator: "-")
        guard parts.count == 3, let family = parts.first, parts[1].allSatisfy(\.isNumber), parts[2].allSatisfy(\.isNumber) else { return s }
        return "\(family.prefix(1).uppercased())\(family.dropFirst()) \(parts[1]).\(parts[2])"
    }
}

struct WeekChart: View {
    let days: [Day]

    var body: some View {
        let top = max(1, days.map(\.total).max() ?? 1)
        HStack(alignment: .bottom, spacing: 9) {
            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                VStack(spacing: 5) {
                    GeometryReader { geo in
                        VStack {
                            Spacer(minLength: 0)
                            UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5)
                                .fill(i == days.count - 1 ? Ink.accent : Ink.past)
                                .frame(height: max(1.5, geo.size.height * Double(day.total) / Double(top)))
                        }
                    }
                    Text(day.start.formatted(.dateTime.weekday(.abbreviated).locale(Format.locale)))
                        .font(.system(size: 11)).foregroundStyle(Ink.soft)
                }
                .help("\(day.start.formatted(.dateTime.day().month(.wide).locale(Format.locale))): \(Format.tokens(Double(day.total))) token")
            }
        }
        .frame(height: 112)
        .padding(.top, 10)
    }
}

struct ThickBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Ink.track)
                Capsule().fill(color).frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: 12)
    }
}

struct Note<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 12))
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct Pill: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .padding(6)
            .background(Ink.card.opacity(configuration.isPressed ? 0.6 : 1), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Ink.track))
            .contentShape(Rectangle())
    }
}

struct Segment<Value: Hashable>: View {
    let options: [(Value, String, String)]
    @Binding var selection: Value
    var wide = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title, help in
                let on = value == selection
                Button { selection = value } label: {
                    Text(title)
                        .fontWeight(on ? .semibold : .regular)
                        .foregroundStyle(on ? Ink.bg : Ink.soft)
                        .frame(minWidth: 30, maxWidth: wide ? .infinity : nil)
                        .padding(.horizontal, 8).padding(.vertical, wide ? 4 : 2)
                        .background(on ? Ink.ink : .clear, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(help)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// Durum satırı kurulumu: kullanıcı kopyalayıp Terminal'e yapıştırır.
/// Uygulama başka bir programın ayar dosyasını kendisi değiştirmez.
enum Setup {
    static var command: String {
        let script = Bundle.main.url(forResource: "statusline", withExtension: "sh").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        return """
        mkdir -p ~/.claude/limitjar && cat > ~/.claude/limitjar/statusline.sh <<'LIMITJAR'
        \(script.trimmingCharacters(in: .whitespacesAndNewlines))
        LIMITJAR
        f=~/.claude/settings.json; [ -f "$f" ] || echo '{}' > "$f"; cp "$f" "$f.limitjar-yedek" && /usr/bin/plutil -insert statusLine -json '{"type":"command","command":"/bin/sh \\"$HOME/.claude/limitjar/statusline.sh\\""}' "$f" && /usr/bin/plutil -convert json -r "$f" && echo "LimitJar kuruldu. Şimdi terminalde claude'a bir mesaj gönder." || echo "settings.json içinde zaten bir statusLine var; değiştirilmedi."

        """
    }
}
