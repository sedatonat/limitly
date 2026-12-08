import AppKit
import ServiceManagement
import SwiftUI
import WidgetKit

/// Uygulamanın tüm durumu: klasör izni, tarama, limitler, ayarlar.
@MainActor
final class Store: ObservableObject {
    enum Show: String, CaseIterable { case percent, tokens, both }
    enum Theme: String, CaseIterable { case system, light, dark }

    @Published private(set) var folder: URL?
    @Published private(set) var summary: Summary?
    @Published private(set) var progress: Double?
    @Published private(set) var scanError: String?
    @Published private(set) var limits = Limits()
    @Published private(set) var updatedAt: Date?
    @Published private(set) var now = Date()
    @Published var show: Show { didSet { defaults.set(show.rawValue, forKey: "show") } }
    @Published var theme: Theme { didSet { defaults.set(theme.rawValue, forKey: "theme"); applyTheme() } }
    @Published private(set) var startsAtLogin = SMAppService.mainApp.status == .enabled

    private let defaults = UserDefaults.standard
    private let queue = DispatchQueue(label: "limitjar.scan", qos: .utility)
    private var scanner: Scanner?
    private var scanning = false
    private var lastSave = Date.distantPast
    private var lastSnapshot = Data()
    private var timer: Timer?

    static let scanEvery: TimeInterval = 30

    init() {
        show = Show(rawValue: defaults.string(forKey: "show") ?? "") ?? .both
        theme = Theme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .system
        // Açılışta NSApp henüz hazır değil: görünüm bir sonraki turda uygulanır.
        DispatchQueue.main.async { [weak self] in self?.applyTheme() }
        restoreFolder()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: Store.scanEvery, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    // MARK: Klasör izni (App Store kapalı kutusu: kullanıcı ~/.claude klasörünü bir kez seçer)

    private func restoreFolder() {
        guard let data = defaults.data(forKey: "folder") else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource() else { return }
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope) { defaults.set(fresh, forKey: "folder") }
        use(url)
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.showsHiddenFiles = true
        panel.directoryURL = SharedPlace.claudeFolder
        panel.message = "Claude Code klasörünü (.claude) seç. LimitJar yalnız token kayıtlarını ve limit dosyasını okur."
        panel.prompt = "Bu klasörü kullan"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, var url = panel.url else { return }
        if url.lastPathComponent == "projects" { url.deleteLastPathComponent() }
        var stale = false
        guard let data = try? url.bookmarkData(options: .withSecurityScope),
              let scoped = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, bookmarkDataIsStale: &stale),
              scoped.startAccessingSecurityScopedResource() else { return }
        folder?.stopAccessingSecurityScopedResource()
        defaults.set(data, forKey: "folder")
        use(scoped)
        refresh()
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

    // MARK: Yenileme

    func refresh() {
        now = Date()
        if let folder { limits = Limits.read(folder: folder.appendingPathComponent("limitjar")) }
        scan()
        writeSnapshot()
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
                do { try scanner.save() } catch { problem = "Önbellek yazılamadı: \(error.localizedDescription)" }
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
        let rows = limits.windows.map {
            LimitRow(id: $0.key, title: $0.title, used: $0.percent, resetsAt: $0.resetsAt?.timeIntervalSince1970, window: $0.length)
        }
        let snapshot = Snapshot(rows: rows, measuredAt: limits.at.map { $0.timeIntervalSince1970.rounded() },
                                todayTokens: summary?.periods["today"].map { Double($0.usage.total) })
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
            scanError = "Açılışta başlatma ayarlanamadı: \(error.localizedDescription)"
        }
        startsAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: Üst bar

    var remaining: Int? { limits.main?.remaining }

    /// Son 10 dakikada Fable'ın yanıt verdiği sohbet sayısı.
    var fableChats: Int { summary?.fableChats ?? 0 }

    /// Üst barda bakiye yüzdesi (seçiliyse).
    var percentText: String? {
        guard show != .tokens, let remaining else { return nil }
        return "%\(remaining)"
    }

    /// Üst barda bugünkü token (seçiliyse ya da limit verisi yoksa).
    var tokenText: String? {
        guard show != .percent || remaining == nil else { return nil }
        return summary?.periods["today"].map { Format.tokens(Double($0.usage.total)) } ?? "…"
    }

    var menuTitle: String { [percentText, tokenText].compactMap { $0 }.joined(separator: " · ") }
}
