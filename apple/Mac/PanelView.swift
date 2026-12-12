import AppKit
import SwiftUI

/// Panel renkleri (gündüz / gece). Gece/gündüz seçimi uygulamanın görünümünü değiştirir.
enum Ink {
    static let bg = Palette.color(0xFFFFFF, 0x1B1D22)
    static let ink = Palette.color(0x17202A, 0xF2F4F8)
    static let soft = Palette.color(0x5D6875, 0xA5AEBB)
    /// Cam görünümde panel zemini saydam (arkasını macOS'un buzlu camı gösterir); kartlar ve
    /// çubuk zeminleri de yarı saydam olur. Store ayarı yazar.
    static var glass = false
    static var track: Color { glass ? Color.primary.opacity(0.14) : Palette.color(0xE3E8EF, 0x353A45) }
    static var card: Color { glass ? Color.primary.opacity(0.08) : Palette.color(0xF2F4F8, 0x262A32) }
    static let accent = Palette.color(0x1F6FB2, 0x6CB4EE)
    static let past = Palette.color(0xA9C6E0, 0x3A5874)
    static let time = Palette.color(0x55606D, 0x8A94A3)
    static let warn = Palette.color(0xA86200, 0xF0B048)
    static let bad = Palette.color(0xA3123A, 0xFF7A90)
    static let models = [accent, Palette.color(0x8A5CD6, 0xA98BEA), Palette.color(0xC77700, 0xF0B048),
                         Palette.color(0x1E7F4F, 0x5CC48C), Palette.color(0x8A94A3, 0x8A94A3)]
}

private let periods: [(key: String, title: String)] = [("reset", L("Limit haftası", "Limit week")), ("today", L("Bugün", "Today")), ("last5h", L("Son 5 saat", "Last 5 hours")), ("week", L("7 gün", "7 days")), ("month", L("30 gün", "30 days"))]

struct PanelView: View {
    @EnvironmentObject private var store: Store
    @State private var chosenPeriod = "reset"
    @State private var settingsOpen: Bool
    @State private var contentHeight: CGFloat = 600
    /// Son kopyalanan komut; düğme birkaç saniye "Kopyalandı" der.
    @State private var copied: String?
    /// Resim olarak kaydederken kaydırma alanı olmadan çizilir.
    private let still: Bool
    /// Resim çizerken yalnız ayarlar penceresinin içi.
    private let popupOnly: Bool
    @State private var popupHeight: CGFloat = 540

    init(still: Bool = false, settingsOpen: Bool = false, popupOnly: Bool = false) {
        self.still = still
        self.popupOnly = popupOnly
        _settingsOpen = State(initialValue: settingsOpen)
    }

    private var maxHeight: CGFloat { (NSScreen.main?.visibleFrame.height ?? 800) - 40 }

    var body: some View {
        if popupOnly {
            styled(settings.padding(12)).frame(width: 300)
        } else if still {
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
            .background(Ink.glass && store.glass ? Color.clear : Ink.bg)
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
            Segment(options: [(Store.Provider.claude, "Claude", L("Claude aboneliği (Claude Code)", "Claude subscription (Claude Code)")),
                              (.codex, "Codex", L("ChatGPT aboneliği (Codex)", "ChatGPT subscription (Codex)"))],
                    selection: $store.tab, wide: true)
            if !store.startsAtLogin && !store.loginWarningHidden && !still { loginNote }
            if store.tab == .claude && store.limits.main != nil {
                if let hours = store.limitAgeHours { staleCard(hours: hours) }
                else if !store.refreshInstalled && !store.refreshWarningHidden { staleCard(hours: nil) }
            }
            if store.tab == .codex, let hours = store.codexAgeHours { codexStaleCard(hours: hours) }
            if store.tab == .claude && store.fableChats > 0 { fableNote }
            if store.tab == .codex { codexLimitSection } else { limitSection }
            Divider().overlay(Ink.track).padding(.vertical, 2)
            usageSection
            footer
        }
    }

    // MARK: Başlık

    private var header: some View {
        HStack {
            Text(verbatim: "Limitly").font(.system(size: 15, weight: .bold))
            Spacer()
        }
    }

    /// Fable limiti hızlı tüketir: hangi durumda olduğunu açıkça söyle.
    private var fableNote: some View {
        HStack(spacing: 8) {
            Text("Fable").font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Color(nsColor: RingIcon.violet), in: RoundedRectangle(cornerRadius: 5))
            Text(store.fableChats == 1 ? L("Bir sohbet şu an Fable ile çalışıyor.", "A chat is running on Fable right now.") : L("\(store.fableChats) sohbet şu an Fable ile çalışıyor.", "\(store.fableChats) chats are running on Fable right now."))
                .foregroundStyle(Ink.soft)
        }
        .help(L("Son 10 dakikada Fable'ın yanıt verdiği Claude Code sohbetleri", "Claude Code chats that Fable answered in the last 10 minutes"))
    }

    /// Açılışta başlatma kapalıyken: Mac yeniden başlayınca Limitly açılmaz.
    private var loginNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("⏻").font(.system(size: 15, weight: .bold)).foregroundStyle(Ink.warn)
            VStack(alignment: .leading, spacing: 8) {
                Text(L("Mac açılınca Limitly başlamayacak", "Limitly won't open when your Mac starts")).bold()
                Text(L("Açılışta başlatma kapalı. Mac yeniden başlarsa limitini göremezsin.", "Open at login is off. After a restart you won't see your limits."))
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Button(L("Açılışta başlat", "Open at Login")) { store.setStartsAtLogin(true) }.buttonStyle(Pill())
                    Button(L("Bir daha gösterme", "Don't Show Again")) { store.loginWarningHidden = true }.buttonStyle(Pill())
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Ink.warn, lineWidth: 1.5))
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Codex limiti eski: Codex limitini yalnız kendi yanıtlarıyla yazar, düzeltecek komut yok.
    private func codexStaleCard(hours: Int) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "clock.badge.exclamationmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Ink.warn)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(hours < 48 ? L("Codex limiti \(hours) saattir güncellenmedi", "Codex limit not updated for \(hours) hours")
                                : L("Codex limiti \(hours / 24) gündür güncellenmedi", "Codex limit not updated for \(hours / 24) days")).bold()
                Text(L("Codex limitini yalnız her yanıtla birlikte kaydeder. Codex'te bir mesaj gönderince güncellenir.", "Codex records its limits only with each reply. Send a message in Codex to update it."))
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Ink.warn, lineWidth: 1.5))
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    /// Limit 1 saatten eski (hours) ya da arka plan güncellemesi kapalı (nil).
    private func staleCard(hours: Int?) -> some View {
        let age = hours.map { $0 < 48 ? L("\($0) saattir", "for \($0) hours") : L("\($0 / 24) gündür", "for \($0 / 24) days") }
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: hours == nil ? "arrow.triangle.2.circlepath" : "clock.badge.exclamationmark")
                .font(.system(size: 15, weight: .bold)).foregroundStyle(Ink.warn)
            VStack(alignment: .leading, spacing: 8) {
                Text(age.map { L("Claude limiti \($0) güncellenmedi", "Claude limit not updated \($0)") }
                     ?? L("Claude limiti kendiliğinden güncellenmiyor", "Your Claude limit isn't refreshing on its own")).bold()
                Text(hours == nil
                     ? L("Arka plan güncellemesi kapalı. Rakam yalnız Terminal'de Claude Code kullanınca değişir.", "Background refresh is off. The number only changes when you use Claude Code in Terminal.")
                     : L("Gösterilen rakam eski olabilir. Arka plan güncellemesi çalışmıyor olabilir.", "The number shown may be out of date. Background refresh may not be running."))
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                Text(L("Düzeltmek için: aşağıdaki düğmeye bas, Terminal'i aç, yapıştır (⌘V) ve Enter'a bas.", "To fix it: click the button below, open Terminal, paste (⌘V) and press Return."))
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Button(copied == Setup.command ? L("Kopyalandı, Terminal'e yapıştır", "Copied, paste into Terminal")
                                  : hours == nil ? L("Açma komutunu kopyala", "Copy Turn-On Command") : L("Onarma komutunu kopyala", "Copy Fix Command")) {
                        copy(Setup.command)
                    }
                    .buttonStyle(Pill())
                    if hours == nil {
                        Button(L("Gösterme", "Dismiss")) { store.refreshWarningHidden = true }.buttonStyle(Pill())
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Ink.warn, lineWidth: 1.5))
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Limit

    @ViewBuilder private var limitSection: some View {
        if store.folder == nil || !store.folderLooksRight {
            Note {
                Text(store.folder == nil
                     ? L("Limitly'nin Claude Code kayıtlarını okuyabilmesi için .claude klasörünü bir kez seçmen gerekiyor. Uygulama yalnız token kayıtlarını ve limit dosyasını okur.", "To read your Claude Code logs, choose your .claude folder once. The app only reads token records and the limit file.")
                     : L("Seçilen klasörde Claude Code kayıtları yok. Ev klasöründeki .claude klasörünü seç.", "The selected folder has no Claude Code logs. Choose the .claude folder in your home folder."))
                Button(L("Klasörü seç", "Choose Folder")) { store.chooseFolder() }.buttonStyle(Pill())
            }
        } else if let main = store.limits.main {
            limit(main, store.limits)
            if let fable = store.fableLimit { fableRow(fable) }
            weekHistory(store.limits, "claude")
        } else {
            Note {
                Text(store.limits.calledAt == nil
                     ? L("Limit verisi yok. Claude Code'un limit bilgisini Limitly'ye vermesi için bir kez kurulum yap:", "No limit data yet. Set up once so Claude Code can share its limits with Limitly:")
                     : L("Claude Code bağlandı, limit bilgisi birkaç dakika içinde gelir. Gelmezse kurulum komutunu yeniden çalıştır.", "Claude Code is connected; limit data arrives within a few minutes. If it doesn't, run the setup command again."))
                if store.limits.calledAt == nil {
                    Text(L("Komutu kopyala, Terminal'e yapıştırıp Enter'a bas. Limit birkaç saniye içinde gelir ve sonra kendiliğinden güncellenir.", "Copy the command, paste it into Terminal and press Return. Your limit arrives within seconds, then refreshes on its own."))
                        .foregroundStyle(Ink.soft)
                    Button(copied == Setup.command ? L("Kopyalandı, Terminal'e yapıştır", "Copied, paste into Terminal") : L("Kurulum komutunu kopyala", "Copy Setup Command")) {
                        copy(Setup.command)
                    }
                    .buttonStyle(Pill())
                }
            }
        }
    }

    /// Fable'ın kendi haftalık payı (3 saatte bir güncellenir).
    private func fableRow(_ fable: Store.FableLimit) -> some View {
        let shown = store.showUsed ? fable.used : 100 - fable.used
        let minutes = max(Int(store.now.timeIntervalSince(fable.at) / 60), 0)
        let age = minutes < 1 ? L("az önce", "just now") : minutes < 60 ? L("\(minutes) dk önce", "\(minutes) min ago") : L("\(minutes / 60) sa önce", "\(minutes / 60) h ago")
        let title = store.showUsed ? L("Fable haftalık kullanım", "Fable weekly used") : L("Fable haftalık kalan", "Fable weekly left")
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.system(size: 11)).foregroundStyle(Ink.soft)
                Text("· " + age).font(.system(size: 11)).foregroundStyle(Ink.soft)
                Spacer()
                Text(pct(shown)).font(.system(size: 11, weight: .bold))
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(Ink.track)
                    Capsule().fill(Color(nsColor: RingIcon.violet)).frame(width: max(geometry.size.width * CGFloat(shown) / 100, 4))
                }
            }
            .frame(height: 8)
        }
        .padding(.top, 4)
        .help(L("Fable'ın kendi haftalık limiti. 3 saatte bir güncellenir.", "Fable's own weekly limit. Refreshed every 3 hours."))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(pct(shown)), \(age)")
    }

    /// Bu haftanın seyri: dolu çizgi kullanım, kesik çizgi haftaya eşit yayılmış harcama.
    @ViewBuilder private func weekHistory(_ limits: Limits, _ name: String) -> some View {
        if let week = limits.windows.first(where: { $0.key == "seven_day" }), let reset = week.resetsAt {
            let start = reset.addingTimeInterval(-week.length)
            let points = (store.history[name] ?? []).filter { History.week($0, reset) && $0.at >= start.timeIntervalSince1970 }
            let used = store.showUsed
            let title = L("Bu haftanın seyri", "This week so far")
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 11)).foregroundStyle(Ink.soft)
                GeometryReader { geometry in
                    let size = geometry.size
                    let place = { (at: Double, percent: Double) in
                        CGPoint(x: size.width * min(max((at - start.timeIntervalSince1970) / week.length, 0), 1),
                                y: size.height * (1 - (used ? percent : 100 - percent) / 100))
                    }
                    Path { path in
                        path.move(to: place(start.timeIntervalSince1970, 0))
                        path.addLine(to: place(reset.timeIntervalSince1970, 100))
                    }
                    .stroke(Ink.soft.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    Path { path in
                        path.addLines(points.map { place($0.at, $0.used) })
                    }
                    .stroke(Ink.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    if let last = points.last {
                        Circle().fill(Ink.accent).frame(width: 7, height: 7).position(place(last.at, last.used))
                    }
                }
                .frame(height: 52)
                .padding(.vertical, 4)
                .background(Ink.card, in: RoundedRectangle(cornerRadius: 8))
                HStack {
                    Text(start.formatted(.dateTime.weekday(.abbreviated).locale(Lang.locale)))
                    Spacer()
                    if points.count < 2 { Text(L("Çizgi birkaç saat içinde oluşur", "The line builds up over a few hours")) }
                    Spacer()
                    Text(reset.formatted(.dateTime.weekday(.abbreviated).locale(Lang.locale)))
                }
                .font(.system(size: 10)).foregroundStyle(Ink.soft)
            }
            .padding(.top, 4)
            .help(L("Kesik çizgi: limit haftaya eşit yayılsaydı", "Dashed line: if the limit were spread evenly over the week"))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title): \(pct(store.shown(week.remaining)))")
        }
    }

    @ViewBuilder private var codexLimitSection: some View {
        if store.codexFolder == nil || !store.codexFolderLooksRight {
            Note {
                Text(store.codexFolder == nil
                     ? L("Codex kullanıyorsan .codex klasörünü bir kez seç. Limitly oradan yalnız token sayılarını ve limit bilgisini okur.", "If you use Codex, choose your .codex folder once. Limitly only reads token counts and limit usage from it.")
                     : L("Seçilen klasörde Codex kayıtları yok. Ev klasöründeki .codex klasörünü seç.", "The selected folder has no Codex logs. Choose the .codex folder in your home folder."))
                Button(L("Codex klasörünü seç", "Choose Codex Folder")) { store.chooseFolder(.codex) }.buttonStyle(Pill())
            }
        } else if let main = store.codexLimits.main {
            limit(main, store.codexLimits)
            weekHistory(store.codexLimits, "codex")
        } else {
            Note {
                Text(L("Güncel Codex limit bilgisi yok. Codex limitini her yanıtla birlikte kaydeder: Codex'te bir mesaj gönderince burada görünür.", "No current Codex limit data. Codex records its limits with every reply: send a message in Codex and it shows up here."))
            }
        }
    }

    @ViewBuilder private func limit(_ main: LimitWindow, _ limits: Limits) -> some View {
        let pace = Pace(window: main, at: limits.at, now: store.now)
        let alert = Alert(remaining: main.remaining)
        let level = alert == .bad ? Ink.bad : alert == .warn || pace.state == .short ? Ink.warn : Ink.accent

        let used = store.showUsed
        Text(pct(store.shown(main.remaining)))
            .font(.system(size: 88, weight: .heavy)).tracking(-3)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(used ? L("Yüzde \(100 - main.remaining) kullanıldı", "\(100 - main.remaining) percent used") : L("Yüzde \(main.remaining) bakiye", "\(main.remaining) percent left"))
        HStack {
            Text(used ? main.usage : main.balance).bold()
            Spacer()
            if let reset = main.resetsAt { Text(shortLeft(reset.timeIntervalSince(store.now))).bold().help(L("Yenilenmeye kalan süre", "Time until reset")) }
        }
        if let answer = answer(pace) {
            answer
                .font(.system(size: 18))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 11).padding(.horizontal, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Ink.card, in: RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .leading) {
                    UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12)
                        .fill(pace.state == .short ? Ink.warn : pace.state == .done ? Ink.bad : Ink.accent)
                        .frame(width: 6)
                }
        }
        labelled(used ? L("Kullanılan limit", "Limit used") : L("Kalan limit", "Limit left"), pct(store.shown(main.remaining)))
        ThickBar(fraction: Double(store.shown(main.remaining)) / 100, color: level)
        if let left = pace.timeLeft {
            // Kullanılan gösteriliyorsa karşılaştırma için geçen süre.
            let time = used ? 1 - left : left
            labelled(used ? L("Geçen süre", "Time elapsed") : L("Kalan süre", "Time left"), pct(Int((time * 100).rounded())))
            ThickBar(fraction: time, color: Ink.time)
        }
        if pace.state == .short {
            Text(main.key == "seven_day" ? L("Yetmesi için günlük harcamayı yaklaşık %\(pace.cut) azalt.", "To make it last, cut daily use by about \(pace.cut)%.") : L("Yetmesi için harcamayı yaklaşık %\(pace.cut) azalt.", "To make it last, cut use by about \(pace.cut)%."))
                .foregroundStyle(Ink.soft)
        }
        ForEach(limits.windows.filter { $0 != main }, id: \.key) { w in
            labelled(used ? w.usage : w.balance, pct(store.shown(w.remaining)))
        }
    }

    private func answer(_ pace: Pace) -> Text? {
        switch pace.state {
        case .short: Text(L("Bu hızla limit, yenilenmeden yaklaşık ", "At this pace the limit runs out about ")) + Text(L("\(Pace.span(pace.early)) önce", "\(Pace.span(pace.early)) early")).bold() + Text(L(" biter.", "."))
        case .enough: Text(L("Bu hızla limit, yenilenene kadar ", "At this pace the limit ")) + Text(L("yeter", "lasts")).bold() + Text(L(".", " until it resets."))
        case .done: Text(L("Limit ", "Limit ")) + Text(L("doldu", "reached")).bold() + Text(L(". Yenilenmesini bekle.", ". Wait for it to reset."))
        case .unknown: nil
        }
    }

    // MARK: Kullanım

    @ViewBuilder private var usageSection: some View {
        // "Limit haftası" yalnız sıfırlanma saati biliniyorsa vardır; yoksa "Bugün".
        let available = periods.filter { store.tabSummary?.periods[$0.key] != nil }
        let period = available.contains { $0.key == chosenPeriod } ? chosenPeriod : "today"
        let current = store.tabSummary?.periods[period]
        HStack {
            Menu {
                ForEach(available.isEmpty ? periods.filter { $0.key != "reset" } : available, id: \.key) { p in Button(p.title) { chosenPeriod = p.key } }
            } label: {
                Text(periods.first { $0.key == period }!.title).foregroundStyle(Ink.soft)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            Spacer()
            if let u = current?.usage {
                Text(L("\(Format.tokens(Double(u.total))) token", "\(Format.tokens(Double(u.total))) tokens")).bold()
                    .help([L("Girdi ", "Input ") + Format.tokens(Double(u.input)), L("Çıktı ", "Output ") + Format.tokens(Double(u.output)),
                           L("Önbelleğe yazma ", "Cache write ") + Format.tokens(Double(u.write)), L("Önbellekten okuma ", "Cache read ") + Format.tokens(Double(u.read)),
                           u.requests.formatted(.number.locale(Format.locale)) + L(" istek", " requests")].joined(separator: "\n"))
            }
        }
        if let current {
            ModelRows(period: current)
            if let days = store.tabSummary?.days { WeekChart(days: days) }
        } else if (store.tab == .codex ? store.codexFolder : store.folder) != nil {
            Text(store.scanError ?? L("Kayıtlar okunuyor…", "Reading logs…") + (store.progress.map { " " + pct(Int($0 * 100)) } ?? ""))
                .foregroundStyle(Ink.soft)
        }
    }

    // MARK: Ayarlar ve alt satır

    /// Panelin yanında açılan pencere; ekrana sığmazsa kendi içinde kayar.
    private var settingsPopup: some View {
        styled(ScrollView {
            settings
                .padding(12)
                .background(GeometryReader { Color.clear.preference(key: HeightKey.self, value: $0.size.height) })
        }
        .frame(width: 300, height: min(popupHeight, maxHeight)))
        .onPreferenceChange(HeightKey.self) { popupHeight = $0 }
    }

    /// Sistem Ayarları gibi gruplu listeler.
    private var settings: some View {
        VStack(spacing: 10) {
            list(L("Genel", "General")) { generalRows }
            list(L("Bildirimler", "Notifications")) { notificationRows }
            list(L("Güncelleme sıklığı", "Refresh interval"), badge: nextRefresh) { intervalRow }
            if store.notify.on && store.notificationsDenied {
                list {
                    actionRow(L("Bildirim izni kapalı: Sistem Ayarları'nı aç", "Notifications are off: open System Settings"), color: Ink.warn) { store.openNotificationSettings() }
                }
            }
            list(L("Klasörler ve uygulama", "Folders and app")) { actionRows }
        }
    }

    /// Sonraki arka plan güncellemesine kalan süre (yaklaşık: son rakamın saati + seçilen aralık).
    /// Betik kurulu değilse, eskiyse ya da süre çok geçtiyse gösterilmez.
    private var nextRefresh: String? {
        guard store.refreshInstalled, !store.refreshOutdated, let at = store.limits.at else { return nil }
        let left = at.addingTimeInterval(Double(store.refreshMinutes) * 60).timeIntervalSince(store.now) / 60
        if left < -15 { return nil }
        if left <= 0 { return L("birazdan", "shortly") }
        let minutes = Int(left.rounded(.up))
        return L("\(minutes) dk sonra", "in \(minutes) min")
    }

    private func list<V: View>(_ title: String? = nil, badge: String? = nil, @ViewBuilder _ rows: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                HStack {
                    Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.soft)
                        .accessibilityAddTraits(.isHeader)
                    if let badge {
                        Spacer()
                        Button { store.refreshNow() } label: {
                            Label(store.refreshing ? L("yenileniyor…", "refreshing…") : badge, systemImage: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.accent)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Ink.accent.opacity(0.18), in: Capsule())
                        }
                        .buttonStyle(.plain).disabled(store.refreshing)
                        .help(L("Sonraki güncelleme (yaklaşık). Tıklarsan hemen yenilenir.", "Next refresh (approximate). Click to refresh now."))
                        .accessibilityLabel(L("Sonraki güncelleme: ", "Next refresh: ") + badge)
                    }
                }
                .padding(.top, 9).padding(.bottom, 1)
            }
            rows()
        }
            .padding(.horizontal, 12)
            .background(Ink.card, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Ink.track, lineWidth: 1))
    }

    private func switchRow(_ title: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: value) { Text(title).frame(maxWidth: .infinity, alignment: .leading) }
            .toggleStyle(.switch).controlSize(.mini).padding(.vertical, 7)
    }

    private func actionRow(_ title: String, color: Color = Ink.ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(color).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(Ink.soft)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var generalRows: some View {
        HStack {
            Text(L("Görünüm", "Appearance"))
            Spacer()
            Segment(options: [(Store.Theme.system, L("Oto", "Auto"), L("Bilgisayarın ayarını izle", "Follow system setting")),
                              (.light, "☀︎", L("Gündüz modu", "Light mode")), (.dark, "☾", L("Gece modu", "Dark mode"))],
                    selection: $store.theme)
        }
        .padding(.vertical, 5)
        Divider()
        switchRow(L("Kullanılanı göster", "Show used"), $store.showUsed)
            .help(L("Kapalıysa kalan limit gösterilir", "When off, the limit left is shown"))
        Divider()
        switchRow(L("Cam görünüm", "Glass look"), $store.glass)
            .help(L("Panel zemini macOS menüleri gibi buzlu cam olur. Sistem Ayarları'nda \"Saydamlığı azalt\" açıksa düz görünür.", "The panel background becomes frosted glass like macOS menus. With Reduce Transparency on, it stays solid."))
        Divider()
        switchRow(L("Açılışta başlat", "Open at login"), Binding(get: { store.startsAtLogin }, set: { store.setStartsAtLogin($0) }))
    }

    @ViewBuilder private var notificationRows: some View {
        switchRow(L("Bildirim gönder", "Send notifications"), $store.notify.on)
        if store.notify.on {
            Divider()
            switchRow(L("%65 dolunca", "At 65% used"), $store.notify.at65)
            Divider()
            switchRow(L("%85 dolunca", "At 85% used"), $store.notify.at85)
            Divider()
            switchRow(L("Bu hızla yetmeyecekse", "If it won't last"), $store.notify.pace)
            Divider()
            switchRow(L("Limit yenilenince", "When it resets"), $store.notify.reset)
        }
    }

    /// Claude'dan yeni rakamın ne sıklıkla isteneceği.
    @ViewBuilder private var intervalRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Segment(options: [(15, L("15 dk", "15 min"), L("15 dakikada bir", "Every 15 minutes")),
                              (30, L("30 dk", "30 min"), L("30 dakikada bir", "Every 30 minutes")),
                              (60, L("1 saat", "1 hour"), L("Saatte bir", "Every hour"))],
                    selection: $store.refreshMinutes, wide: true)
            Divider()
            switchRow(L("Fable limitini de göster", "Also show the Fable limit"), $store.fableLimitOn)
            Text(L("Her güncelleme limitinden çok az token harcar. Fable limiti için 3 saatte bir Fable'a sorulur; bu biraz daha fazla harcar.", "Each refresh uses a very small amount of your limit. The Fable limit asks Fable every 3 hours, which uses a bit more."))
                .font(.system(size: 11)).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        if store.refreshOutdated {
            Divider()
            actionRow(copied == Setup.command ? L("Kopyalandı, Terminal'e yapıştır", "Copied, paste into Terminal")
                                              : L("Bu ayar için kurulum komutunu bir kez çalıştır", "Run the setup command once to enable this"), color: Ink.warn) { copy(Setup.command) }
        }
    }

    @ViewBuilder private var actionRows: some View {
        let pasted = L("Kopyalandı, Terminal'e yapıştır", "Copied, paste into Terminal")
        actionRow(L("Claude klasörünü değiştir", "Change Claude Folder")) { store.chooseFolder() }
        Divider()
        actionRow(store.codexFolder == nil ? L("Codex klasörünü seç", "Choose Codex Folder") : L("Codex klasörünü değiştir", "Change Codex Folder")) { store.chooseFolder(.codex) }
        Divider()
        actionRow(copied == Setup.removeCommand ? pasted : L("Arka plan güncellemesini kaldır", "Remove Background Refresh")) { copy(Setup.removeCommand) }
            .help(L("Kaldırma komutunu kopyalar; Terminal'e yapıştırıp Enter'a bas.", "Copies the removal command; paste it into Terminal and press Return."))
        Divider()
        actionRow(copied == Setup.uninstallCommand ? pasted : L("Claude Code'dan tamamen kaldır", "Remove Fully from Claude Code")) { copy(Setup.uninstallCommand) }
            .help(L("Arka plan güncellemesini, durum satırını ve limitjar klasörünü kaldıran komutu kopyalar. Eski durum satırın varsa geri konur.", "Copies a command that removes background refresh, the status line and the limitjar folder. Your previous status line, if any, is restored."))
        Divider()
        actionRow(L("Limitly'den çık", "Quit Limitly")) { NSApp.terminate(nil) }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(status).foregroundStyle(Ink.soft).lineLimit(1)
                .help(L("Son güncelleme ve limit bilgisinin yaşı", "Last update and age of the limit data"))
            Spacer(minLength: 4)
            Button(store.refreshing ? L("↻ Yenileniyor…", "↻ Refreshing…") : L("↻ Yenile", "↻ Refresh")) { store.refreshNow() }
                .buttonStyle(.plain).foregroundStyle(Ink.soft).disabled(store.refreshing)
                .help(L("Claude'a hemen sorup limiti tazeler (birkaç saniye sürer).", "Asks Claude right now and updates the limit (takes a few seconds)."))
            settingsButton
        }
        .font(.system(size: 11))
        .padding(.top, 10)
        // Panelin sağında açılır; sağda yer yoksa macOS kendiliğinden sola alır.
        .popover(isPresented: $settingsOpen, arrowEdge: .trailing) { settingsPopup }
    }

    /// "⚙︎ Ayarlar ›": ok, pencerenin yanda açılacağını gösterir.
    private var settingsButton: some View {
        Button { settingsOpen.toggle() } label: {
            HStack(spacing: 4) {
                Image(systemName: "gearshape")
                Text(L("Ayarlar", "Settings")).fontWeight(.semibold)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Ink.accent)
        .accessibilityLabel(L("Ayarlar", "Settings"))
        .accessibilityValue(settingsOpen ? L("açık", "expanded") : L("kapalı", "collapsed"))
    }

    private var status: String {
        guard let updated = store.updatedAt else { return "" }
        var text = "\(updated.formatted(.dateTime.hour(.defaultDigits(amPM: .abbreviated)).minute(.twoDigits).locale(Format.locale)))"
        if let at = store.tabLimits.at {
            let minutes = Int(store.now.timeIntervalSince(at) / 60)
            text += " · limit " + (minutes < 1 ? L("az önce", "just now") : minutes < 60 ? L("\(minutes) dk önce", "\(minutes) min ago") : Format.when(at, now: store.now))
        }
        return text
    }

    /// Komutu panoya koyar; düğme 3 saniye "Kopyalandı" der.
    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { if copied == text { copied = nil } }
    }

    private func labelled(_ left: String, _ right: String) -> some View {
        HStack { Text(left).foregroundStyle(Ink.soft); Spacer(); Text(right).bold() }
    }

    /// "4g 6sa" · "2sa 15dk"
    private func shortLeft(_ seconds: Double) -> String {
        let minutes = max(0, Int((seconds / 60).rounded()))
        let d = minutes / 1440, h = minutes % 1440 / 60
        return d > 0 ? L("\(d)g \(h)sa", "\(d)d \(h)h") : h > 0 ? L("\(h)sa \(minutes % 60)dk", "\(h)h \(minutes % 60)m") : L("\(minutes)dk", "\(minutes)m")
    }
}

// MARK: Karşılama

/// İlk açılış: üç adım tek yerde, biten adımın yanında ✓.
struct Welcome: View {
    @EnvironmentObject private var store: Store
    @State private var codexSkipped = false
    @State private var copied = false
    /// Önceden işaretli: kullanıcı görür ve "Başla"ya basınca onaylamış olur.
    @State private var openAtLogin = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(verbatim: "Limitly").font(.system(size: 15, weight: .bold))
                Spacer()
                Segment(options: [(Store.Theme.system, L("Oto", "Auto"), L("Bilgisayarın ayarını izle", "Follow system setting")),
                                  (.light, "☀︎", L("Gündüz modu", "Light mode")), (.dark, "☾", L("Gece modu", "Dark mode"))],
                        selection: $store.theme)
            }
            Text(L("Hoş geldin!", "Welcome!")).font(.system(size: 22, weight: .heavy))
            Text(L("Claude ve Codex limitini üst barda görmek için üç kısa adım var. Hepsini bir kez yapman yeterli.", "Three quick steps to see your Claude and Codex limits in the menu bar. You only do them once."))
                .foregroundStyle(Ink.soft)
                .fixedSize(horizontal: false, vertical: true)

            step(1, L("Claude klasörünü seç", "Choose your Claude folder"), done: store.folderLooksRight,
                 detail: L("Açılan pencerede .claude hazır seçili gelir; \"Bu klasörü kullan\"a bas. Token kullanımın hemen görünür.", "The window opens with .claude selected; click \"Use This Folder\". Your token usage shows up right away.")) {
                Button(store.folder == nil ? L("Klasörü seç", "Choose Folder") : L("Başka klasör seç", "Choose Another Folder")) { store.chooseFolder() }.buttonStyle(Pill())
            }
            step(2, L("Codex klasörünü seç", "Choose your Codex folder"), done: store.codexFolderLooksRight, skipped: codexSkipped && !store.codexFolderLooksRight,
                 detail: L("Codex (ChatGPT) kullanıyorsan .codex klasörünü seç. Codex limiti ayrıca kurulum istemez.", "If you use Codex (ChatGPT), choose your .codex folder. The Codex limit needs no extra setup.")) {
                HStack(spacing: 6) {
                    Button(store.codexFolder == nil ? L("Klasörü seç", "Choose Folder") : L("Başka klasör seç", "Choose Another Folder")) { store.chooseFolder(.codex) }.buttonStyle(Pill())
                    if store.codexFolder == nil {
                        Button(L("Kullanmıyorum", "I Don't Use It")) { codexSkipped = true }.buttonStyle(Pill())
                    }
                }
            }
            step(3, L("Claude limitini bağla", "Connect your Claude limit"), done: store.claudeLimitReady,
                 detail: L("Limit yüzdesini Claude Code verir. Komutu kopyala, Terminal'e yapıştırıp Enter'a bas. Limit sonra kendiliğinden güncellenir.", "Claude Code provides the limit percentage. Copy the command, paste it into Terminal and press Return. Your limit then refreshes on its own.")) {
                Button(copied ? L("Kopyalandı — Terminal'e yapıştır", "Copied — paste into Terminal") : L("Kurulum komutunu kopyala", "Copy Setup Command")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(Setup.command, forType: .string)
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { copied = false }
                }
                .buttonStyle(Pill())
                .disabled(!store.folderLooksRight)
            }

            Toggle(isOn: $openAtLogin) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Mac açılınca Limitly'yi başlat", "Open Limitly when your Mac starts")).bold()
                    Text(L("Limitin her zaman üst barda olsun. Sonra Ayarlar'dan değiştirebilirsin.", "Keep your limit in the menu bar. You can change this later in Settings."))
                        .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.switch)
            .padding(.top, 4)

            Button {
                if openAtLogin && !store.startsAtLogin { store.setStartsAtLogin(true) }
                store.onboarded = true
            } label: {
                Text(allDone ? L("Başla", "Get Started") : L("Şimdilik geç, sonra yaparım", "Skip for now"))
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
        .accessibilityLabel(L("\(n). adım: ", "Step \(n): ") + title + (done ? L(", tamamlandı", ", done") : skipped ? L(", atlandı", ", skipped") : ""))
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
            Text(L("Bu dönemde kullanım yok.", "No usage in this period.")).foregroundStyle(Ink.soft)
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
        if period.models.count > 4 { list.append((L("Diğer", "Other"), rest)) }
        return list
    }

    private func percent(_ n: Double) -> String {
        if n > 0 && n < 0.1 { return L("<%0,1", "<0.1%") }
        let s = n.formatted(.number.precision(.fractionLength(0...(n < 10 ? 1 : 0))).locale(Format.locale))
        return Lang.turkish ? "%" + s : s + "%"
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
                .help("\(day.start.formatted(.dateTime.day().month(.wide).locale(Format.locale))): \(Format.tokens(Double(day.total))) " + L("token", "tokens"))
                // Ekran okuyucu her günü tek öğe olarak okur: "8 Aralık: 9,7 Mn token".
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.start.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Format.locale))): \(Format.tokens(Double(day.total))) " + L("token", "tokens"))
            }
        }
        .frame(height: 112)
        .padding(.top, 10)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Son 7 günün token kullanımı", "Token use over the last 7 days"))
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
                // "☀︎" gibi simgeler yerine anlamı okunsun.
                .accessibilityLabel(help)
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
    static let agent = "com.sedatonat.limitly.refresh"

    private static func resource(_ name: String) -> String {
        Bundle.main.url(forResource: name, withExtension: "sh").flatMap { try? String(contentsOf: $0, encoding: .utf8) }?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    /// 1) Durum satırı betiği, 2) limiti seçilen aralıkta tazeleyen arka plan betiği (LaunchAgent).
    static var command: String {
        """
        mkdir -p ~/.claude/limitjar ~/Library/LaunchAgents && cat > ~/.claude/limitjar/statusline.sh <<'LIMITJAR'
        \(resource("statusline").replacingOccurrences(of: "\nlang=tr\n", with: "\nlang=\(Lang.turkish ? "tr" : "en")\n"))
        LIMITJAR
        cat > ~/.claude/limitjar/refresh.sh <<'LIMITJAR'
        \(resource("refresh"))
        LIMITJAR
        f=~/.claude/settings.json; [ -f "$f" ] || echo '{}' > "$f"; [ -f "$f.limitjar-yedek" ] || cp "$f" "$f.limitjar-yedek"
        old=$(/usr/bin/plutil -extract statusLine.command raw -o - "$f" 2>/dev/null)
        case "$old" in ""|*limitjar/statusline.sh*) ;; *) printf '%s' "$old" > ~/.claude/limitjar/previous-statusline; echo "\(L("Mevcut durum satırın korunuyor; limit sonuna eklenecek.", "Keeping your existing status line; limits are added at its end."))";; esac
        /usr/bin/plutil -remove statusLine "$f" 2>/dev/null; /usr/bin/plutil -insert statusLine -json '{"type":"command","command":"/bin/sh \\"$HOME/.claude/limitjar/statusline.sh\\""}' "$f" && /usr/bin/plutil -convert json -r "$f"
        p=~/Library/LaunchAgents/\(agent).plist; cat > "$p" <<LIMITJAR
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>Label</key><string>\(agent)</string>
        <key>ProgramArguments</key><array><string>/bin/sh</string><string>$HOME/.claude/limitjar/refresh.sh</string></array>
        <key>StartInterval</key><integer>900</integer>
        <key>WatchPaths</key><array><string>$HOME/.claude/limitjar/refresh-now</string></array>
        <key>RunAtLoad</key><true/>
        <key>ProcessType</key><string>Background</string>
        </dict></plist>
        LIMITJAR
        launchctl bootout gui/$(id -u)/\(agent) 2>/dev/null; launchctl bootstrap gui/$(id -u) "$p" && echo "\(L("Limitly kuruldu. Claude limiti artık kendiliğinden güncellenir.", "Limitly is set up. Your Claude limit now refreshes on its own."))"

        """
    }

    /// Arka plan güncellemesini kaldırır.
    static var removeCommand: String {
        "launchctl bootout gui/$(id -u)/\(agent) 2>/dev/null; rm -f ~/Library/LaunchAgents/\(agent).plist ~/.claude/limitjar/refresh.sh && echo \"\(L("Arka plan güncellemesi kaldırıldı.", "Background refresh removed."))\""
    }

    /// Limitly'nin Claude Code'a eklediği her şeyi kaldırır: arka plan güncellemesi, durum satırı
    /// (kullanıcının eski durum satırı varsa geri konur) ve ~/.claude/limitjar klasörü.
    static var uninstallCommand: String {
        """
        launchctl bootout gui/$(id -u)/\(agent) 2>/dev/null; rm -f ~/Library/LaunchAgents/\(agent).plist
        f=~/.claude/settings.json; d=~/.claude/limitjar
        if [ -f "$f" ] && /usr/bin/plutil -extract statusLine.command raw -o - "$f" 2>/dev/null | grep -q limitjar/statusline.sh; then
          if [ -s "$d/previous-statusline" ]; then /usr/bin/plutil -replace statusLine.command -string "$(cat "$d/previous-statusline")" "$f"; else /usr/bin/plutil -remove statusLine "$f"; fi
          /usr/bin/plutil -convert json -r "$f"
        fi
        rm -rf "$d" && echo "\(L("Limitly, Claude Code'dan tamamen kaldırıldı.", "Limitly has been fully removed from Claude Code."))"

        """
    }
}
