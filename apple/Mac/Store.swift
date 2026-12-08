import AppKit
import ServiceManagement
import SwiftUI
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
    @Published var onboarded: Bool { didSet { defaults.set(onboarded, forKey: "onboarded") } }
    /// Panelde hangi araç gösteriliyor.
    @Published var tab: Provider { didSet { defaults.set(tab.rawValue, forKey: "tab") } }
    /// Yüzde kullanılan limit mi (Claude'un kendi sayfasındaki gibi), kalan limit mi gösterilsin.
    /// "Açılışta başlamıyor" uyarısını kullanıcı kapattı mı?
    @Published var loginWarningHidden: Bool { didSet { defaults.set(loginWarningHidden, forKey: "loginWarningHidden") } }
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

    static let scanEvery: TimeInterval = 30
    /// Yeni kullanıcının göreceği ekranları denemek için açılış seçenekleri.
    static let fresh = CommandLine.arguments.contains("-fresh")
    static let noLimits = CommandLine.arguments.contains("-no-limits")

    init() {
        theme = Theme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .system
        tab = Provider(rawValue: defaults.string(forKey: "tab") ?? "") ?? .claude
        showUsed = defaults.object(forKey: "showUsed") as? Bool ?? true
        loginWarningHidden = defaults.bool(forKey: "loginWarningHidden")
        // Önceki sürümden klasör seçmiş kullanıcı kurulumu görmüş sayılır.
        onboarded = !Store.fresh && (UserDefaults.standard.bool(forKey: "onboarded") || UserDefaults.standard.data(forKey: "folder") != nil)
        // Açılışta NSApp henüz hazır değil: görünüm bir sonraki turda uygulanır.
        DispatchQueue.main.async { [weak self] in self?.applyTheme() }
        // -fresh: ilk kurulumdaki gibi açılır (kayıtlı klasör izinleri kullanılmaz, silinmez).
        if !Store.fresh {
            if let url = restoreFolder(key: "folder") { use(url) }
            if let url = restoreFolder(key: "codexFolder") { useCodex(url) }
        }
        refresh()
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
        scan()
        scanCodex()
        writeSnapshot()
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
            let summary = scanner.summary()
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

    /// Üst barda Claude bakiyesi: "Claude %52" (limit verisi varsa).
    var claudeText: String? { remaining.map { "Claude \(pct(shown($0)))" } }

    /// Codex limiti (Codex klasörü seçildiyse ve güncel limit bilgisi varsa).
    var codexRemaining: Int? { codexLimits.main?.remaining }

    /// Üst barda Codex bakiyesi: "Codex %79". Güncel limit yoksa üst barda hiç görünmez.
    var codexText: String? { codexRemaining.map { "Codex \(pct(shown($0)))" } }

    /// Bugün Claude ve Codex'te harcanan toplam token (widget için).
    var todayTokens: Int? {
        let parts = [summary, codexSummary].compactMap { $0?.periods["today"]?.usage.total }
        return parts.isEmpty ? nil : parts.reduce(0, +)
    }
}
