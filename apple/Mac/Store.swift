import AppKit
import ServiceManagement
import SwiftUI
import UserNotifications
import WidgetKit

/// Uygulamanın tüm durumu: klasör izni, tarama, limitler, ayarlar.
@MainActor
final class Store: ObservableObject {
    enum Theme: String, CaseIterable { case system, light, dark }
    enum Provider: String, CaseIterable { case claude, codex }

    @Published private(set) var folder: URL?
    @Published private(set) var summary: Summary?
    @Published private(set) var progress: Double?
    @Published private(set) var scanError: String?
    @Published private(set) var limits = Limits()
    @Published private(set) var updatedAt: Date?
    @Published private(set) var now = Date()
    @Published var theme: Theme { didSet { defaults.set(theme.rawValue, forKey: "theme"); applyTheme() } }
    @Published private(set) var startsAtLogin = SMAppService.mainApp.status == .enabled
    /// İlk açılış kurulumu bitti mi? Bitmediyse panel karşılama ekranını gösterir.
    @Published var onboarded: Bool { didSet { defaults.set(onboarded, forKey: "onboarded"); if onboarded { askNotificationPermission() } } }
    /// Panelde hangi araç gösteriliyor.
    @Published var tab: Provider { didSet { defaults.set(tab.rawValue, forKey: "tab") } }
    /// Yüzde kullanılan limit mi (Claude'un kendi sayfasındaki gibi), kalan limit mi gösterilsin.
    /// "Açılışta başlamıyor" uyarısını kullanıcı kapattı mı?
    @Published var loginWarningHidden: Bool { didSet { defaults.set(loginWarningHidden, forKey: "loginWarningHidden") } }
    /// "Arka plan güncellemesi kapalı" uyarısını kullanıcı kapattı mı?
    @Published var refreshWarningHidden: Bool { didSet { defaults.set(refreshWarningHidden, forKey: "refreshWarningHidden") } }
    /// Bildirim ayarları (Ayarlar'daki anahtarlar).
    @Published var notify: NotifySettings { didSet { saveNotify(); if notify.on && !oldValue.on { askNotificationPermission() } } }
    /// macOS bildirim izni kapalıysa panel uyarır.
    @Published private(set) var notificationsDenied = false
    /// Panel zemini buzlu cam mı, düz mü.
    @Published var glass: Bool { didSet { defaults.set(glass, forKey: "glass"); Ink.glass = glass } }
    /// Arka plan güncelleme aralığı, dakika (15, 30 ya da 60). Betik bunu limitjar klasöründen okur.
    @Published var refreshMinutes: Int { didSet { defaults.set(refreshMinutes, forKey: "refreshMinutes"); writeRefreshInterval() } }
    /// Fable'ın haftalık limiti: yalnız Fable'a sorulunca gelir, bu yüzden isteğe bağlı.
    @Published var fableLimitOn: Bool { didSet { defaults.set(fableLimitOn, forKey: "fableLimit"); writeRefreshInterval(); checkRefreshScript(); readFableLimit() } }
    @Published private(set) var fableLimit: FableLimit?
    struct FableLimit: Equatable { let used: Int, resets: Date, at: Date }
    /// Kurulu arka plan betiği eski: ayarları okumuyor.
    @Published private(set) var refreshOutdated = false
    @Published var showUsed: Bool { didSet { defaults.set(showUsed, forKey: "showUsed"); writeSnapshot() } }
    // Codex (ChatGPT aboneliği): kullanıcı ~/.codex klasörünü ayrıca seçer.
    @Published private(set) var codexFolder: URL?
    @Published private(set) var codexSummary: Summary?
    @Published private(set) var codexLimits = Limits()

    private let defaults = UserDefaults.standard
    private let queue = DispatchQueue(label: "limitjar.scan", qos: .utility)
    private var scanner: Scanner?
    private var scanning = false
    private var codexScanner: Scanner?
    private var codexScanning = false
    private var lastSave = Date.distantPast
    private var lastCodexSave = Date.distantPast
    private var lastSnapshot = Data()
    private var timer: Timer?
    /// Haftalık limitin geçmişi (anahtar: "claude" | "codex").
    @Published private(set) var history: [String: [LimitPoint]] = [:]
    private var notifyState: NotifyState

    static let scanEvery: TimeInterval = 60
    /// Yeni kullanıcının göreceği ekranları denemek için açılış seçenekleri.
    static let fresh = CommandLine.arguments.contains("-fresh")
    static let noLimits = CommandLine.arguments.contains("-no-limits")
    /// Görsel çizme açılışları: bildirim gönderilmez, izin istenmez.
    static let rendering = CommandLine.arguments.contains { $0.hasPrefix("-render-") }

    init() {
        theme = Theme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .system
        tab = Provider(rawValue: defaults.string(forKey: "tab") ?? "") ?? .claude
        showUsed = defaults.object(forKey: "showUsed") as? Bool ?? true
        loginWarningHidden = defaults.bool(forKey: "loginWarningHidden")
        refreshWarningHidden = defaults.bool(forKey: "refreshWarningHidden")
        fableLimitOn = defaults.bool(forKey: "fableLimit")
        let minutes = defaults.integer(forKey: "refreshMinutes")
        refreshMinutes = [15, 30, 60].contains(minutes) ? minutes : 30
        let glass = defaults.object(forKey: "glass") as? Bool ?? true
        self.glass = glass
        Ink.glass = glass
        let n = defaults.dictionary(forKey: "notify") as? [String: Bool] ?? [:]
        notify = NotifySettings(on: n["on"] ?? true, at65: n["at65"] ?? true, at85: n["at85"] ?? true,
                                pace: n["pace"] ?? true, reset: n["reset"] ?? false)
        notifyState = (defaults.data(forKey: "notifyState")).flatMap { try? JSONDecoder().decode(NotifyState.self, from: $0) } ?? NotifyState()
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
        // Önceki sürümden klasör seçmiş kullanıcı kurulumu görmüş sayılır.
        onboarded = !Store.fresh && (UserDefaults.standard.bool(forKey: "onboarded") || UserDefaults.standard.data(forKey: "folder") != nil)
        // Açılışta NSApp henüz hazır değil: görünüm bir sonraki turda uygulanır.
        DispatchQueue.main.async { [weak self] in self?.applyTheme() }
        // -fresh: ilk kurulumdaki gibi açılır (kayıtlı klasör izinleri kullanılmaz, silinmez).
        if !Store.fresh {
            if let url = restoreFolder(key: "folder") { use(url) }
            if let url = restoreFolder(key: "codexFolder") { useCodex(url) }
        }
        for name in ["claude", "codex"] {
            history[name] = (defaults.array(forKey: "history." + name) ?? []).compactMap { LimitPoint(plist: $0) }
        }
        refresh()
        if onboarded { askNotificationPermission() }
        timer = Timer.scheduledTimer(withTimeInterval: Store.scanEvery, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    // MARK: Klasör izni (App Store kapalı kutusu: kullanıcı ~/.claude klasörünü bir kez seçer)

    private func restoreFolder(key: String) -> URL? {
        guard let data = defaults.data(forKey: key) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource() else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope) { defaults.set(fresh, forKey: key) }
        return url
    }

    func chooseFolder(_ provider: Provider = .claude) {
        let codex = provider == .codex
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.showsHiddenFiles = true
        panel.directoryURL = SharedPlace.realHome.appendingPathComponent(codex ? ".codex" : ".claude", isDirectory: true)
        panel.message = codex
            ? L("Codex klasörünü (.codex) seç. Limitly yalnız token sayılarını ve limit bilgisini okur.", "Choose your Codex folder (.codex). Limitly only reads token counts and limit usage.")
            : L("Claude Code klasörünü (.claude) seç. Limitly yalnız token kayıtlarını ve limit dosyasını okur.", "Choose your Claude Code folder (.claude). Limitly only reads token records and the limit file.")
        panel.prompt = L("Bu klasörü kullan", "Use This Folder")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, var url = panel.url else { return }
        if ["projects", "sessions", "archived_sessions"].contains(url.lastPathComponent) { url.deleteLastPathComponent() }
        var stale = false
        guard let data = try? url.bookmarkData(options: .withSecurityScope),
              let scoped = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, bookmarkDataIsStale: &stale),
              scoped.startAccessingSecurityScopedResource() else { return }
        if codex {
            codexFolder?.stopAccessingSecurityScopedResource()
            defaults.set(data, forKey: "codexFolder")
            useCodex(scoped)
        } else {
            folder?.stopAccessingSecurityScopedResource()
            defaults.set(data, forKey: "folder")
            use(scoped)
        }
        refresh()
    }

    /// Seçilen klasörde Codex kayıtları var mı?
    var codexFolderLooksRight: Bool {
        guard let codexFolder else { return false }
        return ["sessions", "archived_sessions"].contains {
            FileManager.default.fileExists(atPath: codexFolder.appendingPathComponent($0).path)
        }
    }

    /// Seçilen klasörde Claude Code kayıtları var mı?
    var folderLooksRight: Bool {
        guard let folder else { return false }
        return FileManager.default.fileExists(atPath: folder.appendingPathComponent("projects").path)
    }

    private func use(_ url: URL) {
        folder = url
        let cache = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LimitJar/usage-cache.json")
        let roots = [url.appendingPathComponent("projects")]
        queue.async { [weak self] in
            let scanner = Scanner(roots: roots, cacheFile: cache)
            Task { @MainActor in self?.scanner = scanner; self?.scan() }
        }
    }

    private func useCodex(_ url: URL) {
        codexFolder = url
        let cache = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LimitJar/codex-cache.json")
        let roots = ["sessions", "archived_sessions"].map { url.appendingPathComponent($0) }
        queue.async { [weak self] in
            let scanner = Scanner(roots: roots, format: .codex, cacheFile: cache)
            Task { @MainActor in self?.codexScanner = scanner; self?.scanCodex() }
        }
    }

    // MARK: Yenileme

    func refresh() {
        now = Date()
        // Kullanıcı Sistem Ayarları'ndan değiştirmiş olabilir.
        startsAtLogin = SMAppService.mainApp.status == .enabled
        // -no-limits: Claude limit kurulumu yapılmamış gibi göster.
        if let folder, !Store.noLimits { limits = Limits.read(folder: folder.appendingPathComponent("limitjar")) }
        writeRefreshInterval()
        checkRefreshScript()
        readFableLimit()
        checkNotifications()
        scan()
        scanCodex()
        remember(limits, as: "claude")
        remember(codexLimits, as: "codex")
        writeSnapshot()
    }

    private func remember(_ limits: Limits, as name: String) {
        guard !Store.rendering, let at = limits.at, let week = limits.windows.first(where: { $0.key == "seven_day" }) else { return }
        let old = history[name] ?? []
        let new = History.add(old, window: week, at: at)
        guard new != old else { return }
        history[name] = new
        defaults.set(new.map(\.plist), forKey: "history." + name)
    }

    private func scanCodex() {
        guard let scanner = codexScanner, !codexScanning else { return }
        codexScanning = true
        let shouldSave = Date().timeIntervalSince(lastCodexSave) > 60
        queue.async { [weak self] in
            scanner.scan()
            if shouldSave { try? scanner.save() }
            let summary = scanner.summary()
            let rate = scanner.state.rate
            Task { @MainActor in
                guard let self else { return }
                self.codexScanning = false
                self.codexSummary = summary
                self.codexLimits = Limits(codex: rate)
                self.checkNotifications()
                self.updatedAt = Date()
                if shouldSave { self.lastCodexSave = Date() }
                self.writeSnapshot()
            }
        }
    }

    private func scan() {
        guard let scanner, !scanning else { return }
        scanning = true
        let shouldSave = Date().timeIntervalSince(lastSave) > 60
        // Haftalık limitin başladığı an (sıfırlanma - 7 gün); bilinmiyorsa "Limit haftası" seçeneği çıkmaz.
        let weekStart = limits.windows.first { $0.key == "seven_day" }?.resetsAt?.addingTimeInterval(-7 * 86400)
        queue.async { [weak self] in
            var lastReport = Date.distantPast
            scanner.scan { ratio in
                guard Date().timeIntervalSince(lastReport) > 0.3 else { return }
                lastReport = Date()
                Task { @MainActor in self?.progress = ratio }
            }
            var problem: String?
            if shouldSave {
                do { try scanner.save() } catch { problem = L("Önbellek yazılamadı: ", "Could not write cache: ") + error.localizedDescription }
            }
            let error = problem
            let summary = scanner.summary(weekStart: weekStart)
            Task { @MainActor in
                guard let self else { return }
                self.scanning = false
                self.progress = nil
                self.summary = summary
                self.scanError = error
                self.updatedAt = Date()
                if shouldSave { self.lastSave = Date() }
                self.writeSnapshot()
            }
        }
    }

    /// Widget'ın okuduğu küçük özet: yalnız yüzdeler, zamanlar ve bugünkü token toplamı.
    private func writeSnapshot() {
        let rows = (limits.windows + codexLimits.windows).map {
            LimitRow(id: $0.provider == "Claude" ? $0.key : "codex-\($0.key)", title: $0.title, used: $0.percent,
                     resetsAt: $0.resetsAt?.timeIntervalSince1970, window: $0.length)
        }
        let snapshot = Snapshot(rows: rows, measuredAt: (limits.at ?? codexLimits.at).map { $0.timeIntervalSince1970.rounded() },
                                todayTokens: todayTokens.map(Double.init), showUsed: showUsed)
        guard let data = try? JSONEncoder().encode(snapshot), data != lastSnapshot else { return }
        var wrote = false
        for url in SharedPlace.snapshotFiles {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
                wrote = true
            } catch {
                continue // izin yoksa öteki yere yazılır
            }
        }
        if wrote {
            lastSnapshot = data
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: Ayarlar

    private func applyTheme() {
        NSApp?.appearance = switch theme {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    // MARK: Bildirimler

    /// Limit %65/%85'e gelince, bu hızla yetmeyecekse ve (istenirse) yenilenince haber verir.
    private func checkNotifications() {
        guard onboarded, !Store.fresh, !Store.rendering else { return }
        var events = Notify.check(limits.windows, at: limits.at, now: now, settings: notify, state: &notifyState)
        events += Notify.check(codexLimits.windows, at: codexLimits.at, now: now, settings: notify, state: &notifyState)
        if let fableLimit {
            let window = LimitWindow(key: "seven_day", percent: Double(fableLimit.used), resetsAt: fableLimit.resets, provider: "Fable")
            events += Notify.check([window], at: fableLimit.at, now: now, settings: notify, state: &notifyState)
        }
        if let data = try? JSONEncoder().encode(notifyState) { defaults.set(data, forKey: "notifyState") }
        guard !events.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            Task { @MainActor in self.notificationsDenied = settings.authorizationStatus == .denied }
            guard allowed else { return }
            for event in events {
                let content = UNMutableNotificationContent()
                content.title = event.title
                content.body = event.body
                content.sound = .default
                center.add(UNNotificationRequest(identifier: event.id, content: content, trigger: nil))
            }
        }
    }

    /// İzni ilk açılışta, kurulum bitince ve bildirim anahtarı açılınca ister.
    func askNotificationPermission() {
        // Görsel çizerken izin penceresi açılmasın.
        guard notify.on, !Store.rendering else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                Task { @MainActor in self.notificationsDenied = settings.authorizationStatus == .denied }
            }
        }
    }

    /// Sistem Ayarları > Bildirimler > Limitly.
    func openNotificationSettings() {
        let id = Bundle.main.bundleIdentifier ?? ""
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notification-Settings-Extension?id=\(id)") { NSWorkspace.shared.open(url) }
    }

    private func saveNotify() {
        defaults.set(["on": notify.on, "at65": notify.at65, "at85": notify.at85, "pace": notify.pace, "reset": notify.reset], forKey: "notify")
    }

    func setStartsAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            scanError = L("Açılışta başlatma ayarlanamadı: ", "Could not set launch at login: ") + error.localizedDescription
        }
        startsAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Üst bar

    var remaining: Int? { limits.main?.remaining }

    /// Ekranda gösterilecek yüzde: kullanılan ya da kalan.
    func shown(_ remaining: Int) -> Int { showUsed ? 100 - remaining : remaining }

    /// Son 10 dakikada Fable'ın yanıt verdiği sohbet sayısı.
    var fableChats: Int { summary?.fableChats ?? 0 }

    /// Yalnız mağaza görselleri için: Fable uyarısını göster.
    func showFableForRender(_ chats: Int) { summary?.fableChats = chats }

    /// Claude Code durum satırı kurulumu çalıştı mı? (betik en az bir kez çağrıldı)
    var claudeLimitReady: Bool { limits.calledAt != nil || limits.main != nil }

    /// Kurulum ekranındayken limit dosyasını sık yokla (adım tamamlanınca ✓ hemen görünsün).
    func refreshLimits() {
        now = Date()
        if let folder, !Store.noLimits { limits = Limits.read(folder: folder.appendingPathComponent("limitjar")) }
    }

    /// Seçili sekmenin verisi (panel için).
    var tabLimits: Limits { tab == .codex ? codexLimits : limits }
    var tabSummary: Summary? { tab == .codex ? codexSummary : summary }

    /// Üst barda Claude bakiyesi: "Claude %52"; limit eskiyse "Claude ~%52".
    var claudeText: String? { remaining.map { "Claude " + (limitStale ? "~" : "") + pct(shown($0)) } }

    /// Arka plan güncellemesi kurulu mu? (refresh.sh seçili .claude klasöründe duruyor mu)
    var refreshInstalled: Bool {
        guard let folder else { return false }
        return FileManager.default.fileExists(atPath: folder.appendingPathComponent("limitjar/refresh.sh").path)
    }

    /// Limit eşikten (saat) eskiyse kaç saatlik olduğu; güncelse nil.
    private func ageHours(_ limits: Limits, over threshold: Double = 1) -> Int? {
        guard limits.main != nil, let at = limits.at else { return nil }
        let hours = now.timeIntervalSince(at) / 3600
        return hours >= threshold ? Int(hours) : nil
    }
    /// Saatlik güncellemede rakam 1 saati biraz geçebilir: eşik 2 saat.
    var limitAgeHours: Int? { ageHours(limits, over: refreshMinutes == 60 ? 2 : 1) }

    /// Seçilen aralığı arka plan betiğinin okuduğu dosyaya yazar ve kurulu betiğin güncelliğine bakar.
    @Published private(set) var refreshing = false

    /// "Yenile": arka plan betiği kuruluysa ona hemen sordurur (refresh-now dosyası), değilse yalnız dosyaları yeniden okur.
    func refreshNow() {
        refresh()
        guard let folder, refreshInstalled, !refreshOutdated, !refreshing, !Store.rendering else { return }
        let dir = folder.appendingPathComponent("limitjar")
        guard (try? "1".write(to: dir.appendingPathComponent("refresh-now"), atomically: false, encoding: .utf8)) != nil else { return }
        refreshing = true
        let before = limits.at
        Task { @MainActor in
            // En fazla 90 sn: yeni limit dosyası gelince biter.
            for _ in 0..<45 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                refresh()
                if limits.at != before { break }
            }
            refreshing = false
        }
    }

    private func writeRefreshInterval() {
        guard let folder, !Store.rendering else { return }
        let dir = folder.appendingPathComponent("limitjar")
        let file = dir.appendingPathComponent("refresh-interval")
        let value = "\(refreshMinutes)"
        guard FileManager.default.fileExists(atPath: dir.path) else { return }
        if (try? String(contentsOf: file, encoding: .utf8)) != value {
            try? value.write(to: file, atomically: true, encoding: .utf8)
        }
        let flag = dir.appendingPathComponent("fable-on")
        if fableLimitOn != FileManager.default.fileExists(atPath: flag.path) {
            if fableLimitOn { try? "".write(to: flag, atomically: true, encoding: .utf8) }
            else { try? FileManager.default.removeItem(at: flag) }
        }
    }

    private func readFableLimit() {
        var found: FableLimit?
        if fableLimitOn, !Store.noLimits, let folder {
            let file = folder.appendingPathComponent("limitjar/fable.json")
            if let data = try? Data(contentsOf: file),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let used = json["used_percentage"] as? Int, let resets = json["resets_at"] as? Double,
               let at = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
               Date(timeIntervalSince1970: resets) > Date() {
                found = FableLimit(used: min(max(used, 0), 100), resets: Date(timeIntervalSince1970: resets), at: at)
            }
        }
        if found != fableLimit { fableLimit = found }
    }

    private func checkRefreshScript() {
        guard let folder, let script = try? String(contentsOf: folder.appendingPathComponent("limitjar/refresh.sh"), encoding: .utf8) else {
            refreshOutdated = false
            return
        }
        refreshOutdated = !script.contains("refresh-interval") || !script.contains("refresh-now") || (fableLimitOn && !script.contains("fable-on"))
    }
    /// Codex limiti yalnız Codex'te bir yanıt gelince yazılır.
    var codexAgeHours: Int? { ageHours(codexLimits) }
    var limitStale: Bool { limitAgeHours != nil }

    /// Codex limiti (Codex klasörü seçildiyse ve güncel limit bilgisi varsa).
    var codexRemaining: Int? { codexLimits.main?.remaining }

    /// Üst barda Codex bakiyesi: "Codex %79". Güncel limit yoksa üst barda hiç görünmez.
    var codexText: String? { codexRemaining.map { "Codex " + (codexAgeHours != nil ? "~" : "") + pct(shown($0)) } }

    /// Bugün Claude ve Codex'te harcanan toplam token (widget için).
    var todayTokens: Int? {
        let parts = [summary, codexSummary].compactMap { $0?.periods["today"]?.usage.total }
        return parts.isEmpty ? nil : parts.reduce(0, +)
    }
}

/// Limitly menü çubuğunda açıkken de bildirim afişi görünsün.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
