import AppKit
import SwiftUI
import UserNotifications

@main
struct LimitJarMac: App {
    @StateObject private var store: Store

    init() {
        let store = Store()
        _store = StateObject(wrappedValue: store)
        PanelRender.runIfAsked(store)
        TestNotification.runIfAsked()
    }

    private func menuParts(alert: Alert, codexAlert: Alert) -> [NSImage] {
        var parts: [NSImage] = []
        if store.fableChats > 0 { parts.append(RingIcon.fable(chats: store.fableChats)) }
        if alert != .none {
            parts.append(RingIcon.pill(remaining: store.remaining ?? 0, used: store.showUsed, text: store.claudeText, alert: alert))
        } else if store.limitStale, let text = store.claudeText {
            parts.append(RingIcon.faded(remaining: store.remaining ?? 0, used: store.showUsed, text: text))
        } else {
            parts.append(RingIcon.image(remaining: store.remaining, used: store.showUsed))
            if let text = store.claudeText { parts.append(RingIcon.label(text)) }
        }
        if let codex = store.codexText {
            parts.append(codexAlert == .none ? RingIcon.label(codex) : RingIcon.tag(codex, alert: codexAlert))
        }
        return parts
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(store)
        } label: {
            // Uyarı varsa halka ve yüzde renkli bir hapın içinde; yoksa sistem renginde.
            let alert = Alert(remaining: store.remaining)
            let codexAlert = Alert(remaining: store.codexRemaining)
            // MenuBarExtra etiketi yalnız İLK resmi gösterir: birden çok renkli parça varsa (Fable hapı,
            // Codex uyarısı) hepsi tek resimde birleştirilir, yoksa sonrakiler kaybolur.
            if store.onboarded && (store.fableChats > 0 || codexAlert != .none) {
                Image(nsImage: RingIcon.row(menuParts(alert: alert, codexAlert: codexAlert)))
            } else {
                // Limit 1 saatten eskiyse halka ve yazı soluk, rakamın önünde "~".
                if alert == .none, store.limitStale, let text = store.claudeText {
                    Image(nsImage: RingIcon.faded(remaining: store.remaining ?? 0, used: store.showUsed, text: text))
                } else if alert == .none {
                    Image(nsImage: RingIcon.image(remaining: store.remaining, used: store.showUsed))
                } else {
                    Image(nsImage: RingIcon.pill(remaining: store.remaining ?? 0, used: store.showUsed, text: store.claudeText, alert: alert))
                }
                // Claude ve Codex ayrı ayrı; token üst barda gösterilmez (panelde var).
                let text = [alert == .none && !store.limitStale ? store.claudeText : nil, store.codexText]
                    .compactMap { $0 }.joined(separator: " · ")
                // Kurulum bitmeden üst barda davet: yeni kullanıcı nereye tıklayacağını bilsin.
                if !store.onboarded {
                    Text(L("Limitly'yi kur", "Set up Limitly"))
                } else if !text.isEmpty {
                    Text(text).monospacedDigit()
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}

/// Paneli resim olarak kaydeder (ekran görüntüsü yerine):
///   open -a LimitJar --args -render-panel
/// Resimler uygulamanın kutusundaki Caches/LimitJar-panel klasörüne yazılır.
@MainActor
enum PanelRender {
    static func runIfAsked(_ store: Store) {
        guard CommandLine.arguments.contains("-render-panel") else { return }
        Task { @MainActor in
            // İlk tarama bitsin.
            for _ in 0..<120 where store.summary == nil && store.folder != nil { try? await Task.sleep(for: .milliseconds(500)) }
            let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("LimitJar-panel")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (name, scheme, appearance, settings) in [("gece", ColorScheme.dark, NSAppearance.Name.darkAqua, false),
                                                       ("gunduz", .light, .aqua, false), ("ayarlar", .dark, .darkAqua, true)] {
                NSApp.appearance = NSAppearance(named: appearance)
                let view = PanelView(still: true, settingsOpen: settings).environmentObject(store).environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
                    if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                       let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                        try? png.write(to: folder.appendingPathComponent("\(name).png"))
                    }
                }
            }
            // Üst bar uyarısı örnekleri (kalan %30 sarı, %10 kırmızı; normal %44 kalan).
            let u = store.showUsed
            for (name, image) in [("ustbar-normal", RingIcon.image(remaining: 44, used: u)),
                                  ("ustbar-sari", RingIcon.pill(remaining: 30, used: u, text: "Claude \(pct(store.shown(30)))", alert: .warn)),
                                  ("ustbar-kirmizi", RingIcon.pill(remaining: 10, used: u, text: "Claude \(pct(store.shown(10)))", alert: .bad)),
                                  ("ustbar-fable", RingIcon.fable(chats: 1))] {
                let size = NSSize(width: image.size.width * 3, height: image.size.height * 3)
                let big = NSImage(size: size, flipped: false) { rect in image.draw(in: rect); return true }
                if let tiff = big.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                    try? png.write(to: folder.appendingPathComponent("\(name).png"))
                }
            }
            // Mağaza görselleri: gerçek AppKit kontrolleriyle, 3x, seçili Claude klasörüne.
            if let claude = store.folder {
                let out = claude.appendingPathComponent("limitjar/render/\(Lang.turkish ? "tr" : "en")", isDirectory: true)
                try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
                // Mağaza görsellerinde hep Claude sekmesi; kullanıcının seçtiği sekme sonra geri konur.
                let savedTab = store.tab, savedTheme = store.theme
                store.tab = .claude
                store.theme = .system  // görsellerde tema düğmesi hep "Oto"
                // Mağaza görselleri düz zeminle; cam önizlemesi ayrıca (saydam PNG) çizilir.
                Ink.glass = false
                defer { store.tab = savedTab; store.theme = savedTheme; Ink.glass = store.glass }
                for (name, appearance, settings, fable) in [("magaza-gece", NSAppearance.Name.darkAqua, false, false),
                                                           ("magaza-gunduz", .aqua, false, false),
                                                           ("magaza-fable", .darkAqua, false, true),
                                                           ("magaza-ayarlar", .darkAqua, true, false),
                                                           ("cam-gece", .darkAqua, false, false), ("cam-gunduz", .aqua, false, false)] {
                    store.showFableForRender(fable ? 1 : 0)
                    Ink.glass = name.hasPrefix("cam") && store.glass
                    NSApp.appearance = NSAppearance(named: appearance)
                    let host = NSHostingView(rootView: PanelView(still: true, popupOnly: settings).environmentObject(store))
                    host.appearance = NSAppearance(named: appearance)
                    let fit = host.fittingSize
                    host.frame = NSRect(origin: .zero, size: fit)
                    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
                    window.contentView = host
                    window.appearance = NSAppearance(named: appearance)
                    host.layoutSubtreeIfNeeded()
                    try? await Task.sleep(for: .milliseconds(600))
                    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(fit.width * 3), pixelsHigh: Int(fit.height * 3),
                                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                    rep.size = fit
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: out.appendingPathComponent("\(name).png"))
                }
                let u = store.showUsed
                for (name, image) in [("ustbar-normal", RingIcon.image(remaining: 44, used: u)),
                                      ("ustbar-sari", RingIcon.pill(remaining: 30, used: u, text: "Claude \(pct(store.shown(30)))", alert: .warn)),
                                      ("ustbar-kirmizi", RingIcon.pill(remaining: 10, used: u, text: "Claude \(pct(store.shown(10)))", alert: .bad)),
                                      ("ustbar-codex-sari", RingIcon.tag("Codex \(pct(store.shown(30)))", alert: .warn)),
                                      ("ustbar-codex-kirmizi", RingIcon.tag("Codex \(pct(store.shown(10)))", alert: .bad)),
                                      ("ustbar-fable", RingIcon.fable(chats: 1)),
                                      ("ustbar-eski", RingIcon.faded(remaining: 41, used: u, text: "Claude ~\(pct(store.shown(41)))"))] {
                    let size = NSSize(width: image.size.width * 6, height: image.size.height * 6)
                    let big = NSImage(size: size, flipped: false) { rect in image.draw(in: rect); return true }
                    if let tiff = big.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                        try? png.write(to: out.appendingPathComponent("\(name).png"))
                    }
                }
            }
            NSApp.terminate(nil)
        }
    }
}

/// Üst bar halkasının ölçüsü: üst bar yüksekliğince, kenar boşluğu yok, kalın.
enum Logo {
    static let size: CGFloat = 22
    static let width: CGFloat = 4.5
    static let radius: CGFloat = (size - width) / 2
}

/// Üst bar simgesi: logodaki halka. Dolu kısım kullanılan (ya da kalan) limit kadar.
/// Şablon görüntü: rengini sistem verir (açık/koyu üst bar).
enum RingIcon {
    /// used: halkanın dolu kısmı kullanılan limit; değilse kalan limit.
    static func image(remaining: Int?, used: Bool = false) -> NSImage {
        let image = NSImage(size: NSSize(width: Logo.size, height: Logo.size), flipped: true) { _ in
            draw(fill: remaining.map { used ? 100 - $0 : $0 }, at: .zero, color: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = remaining.map { used ? L("Limitly, Claude limitinin yüzde \(100 - $0) kullanıldı", "Limitly, \(100 - $0) percent of Claude limit used")
                                                              : L("Limitly, Claude limitinin yüzde \($0) kaldı", "Limitly, \($0) percent of Claude limit left") } ?? "Limitly"
        return image
    }

    /// Uyarı: sarı ya da kırmızı hap; içinde halka ve (gösteriliyorsa) bakiye yüzdesi.
    /// Hap kendi zeminini taşıdığı için açık ve koyu menü çubuğunda okunur.
    /// Halkasız uyarı hapı (Codex için): "Codex %30".
    static func tag(_ text: String, alert: Alert) -> NSImage {
        let fill = alert == .bad ? NSColor(srgbRed: 0.90, green: 0.20, blue: 0.24, alpha: 1)
                                 : NSColor(srgbRed: 0.98, green: 0.72, blue: 0.16, alpha: 1)
        let ink = alert == .bad ? NSColor.white : NSColor.black
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let label = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: ink])
        let size = NSSize(width: ceil(label.size().width) + 12, height: 20)
        let image = NSImage(size: size, flipped: true) { _ in
            fill.setFill()
            NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 5, yRadius: 5).fill()
            label.draw(at: NSPoint(x: 6, y: (size.height - label.size().height) / 2))
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = L("Limitly uyarısı: ", "Limitly alert: ") + text
        return image
    }

    static func pill(remaining: Int, used: Bool = false, text: String?, alert: Alert) -> NSImage {
        let fill = alert == .bad ? NSColor(srgbRed: 0.90, green: 0.20, blue: 0.24, alpha: 1)
                                 : NSColor(srgbRed: 0.98, green: 0.72, blue: 0.16, alpha: 1)
        let ink = alert == .bad ? NSColor.white : NSColor.black
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let label = text.map { NSAttributedString(string: $0, attributes: [.font: font, .foregroundColor: ink]) }
        let textWidth = label.map { ceil($0.size().width) } ?? 0
        let size = NSSize(width: 4 + 18 + (label == nil ? 4 : 4 + textWidth + 6), height: 20)

        let image = NSImage(size: size, flipped: true) { _ in
            fill.setFill()
            NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 5, yRadius: 5).fill()
            draw(fill: used ? 100 - remaining : remaining, at: NSPoint(x: 4, y: 1), color: ink, size: 18, radius: 7.2, width: 3.6)
            label?.draw(at: NSPoint(x: 4 + 18 + 4, y: (size.height - (label?.size().height ?? 0)) / 2))
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = used ? L("Limitly uyarısı: Claude limitinin yüzde \(100 - remaining) kullanıldı", "Limitly alert: \(100 - remaining) percent of Claude limit used")
                                              : L("Limitly uyarısı: Claude limitinin yüzde \(remaining) kaldı", "Limitly alert: \(remaining) percent of Claude limit left")
        return image
    }

    /// Eski limit: soluk halka ve soluk "Claude ~%58" tek şablon görüntüde (rengini sistem verir).
    static func faded(remaining: Int, used: Bool, text: String) -> NSImage {
        let alpha: CGFloat = 0.42
        let label = NSAttributedString(string: text, attributes: [.font: NSFont.menuBarFont(ofSize: 0),
                                                                  .foregroundColor: NSColor.black.withAlphaComponent(alpha)])
        let size = NSSize(width: Logo.size + 4 + ceil(label.size().width), height: Logo.size)
        let image = NSImage(size: size, flipped: true) { _ in
            draw(fill: used ? 100 - remaining : remaining, at: .zero, color: NSColor.black.withAlphaComponent(alpha))
            label.draw(at: NSPoint(x: Logo.size + 4, y: (size.height - label.size().height) / 2))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = L("Limitly: Claude limiti eski, ", "Limitly: Claude limit out of date, ") + text
        return image
    }

    /// Menü çubuğu yazısı, tek renkli (şablon) resim olarak.
    static func label(_ text: String) -> NSImage {
        let label = NSAttributedString(string: text, attributes: [.font: NSFont.menuBarFont(ofSize: 0), .foregroundColor: NSColor.black])
        let size = NSSize(width: ceil(label.size().width), height: 20)
        let image = NSImage(size: size, flipped: true) { _ in
            label.draw(at: NSPoint(x: 0, y: (size.height - label.size().height) / 2))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = text
        return image
    }

    /// Parçaları yan yana tek resme çizer. Şablon (tek renkli) parçalar menü çubuğunun yazı rengine boyanır.
    static func row(_ parts: [NSImage], gap: CGFloat = 6) -> NSImage {
        let size = NSSize(width: parts.reduce(0) { $0 + $1.size.width } + gap * CGFloat(max(parts.count - 1, 0)), height: 20)
        let image = NSImage(size: size, flipped: false) { _ in
            var x: CGFloat = 0
            for part in parts {
                let rect = NSRect(x: x, y: (size.height - part.size.height) / 2, width: part.size.width, height: part.size.height)
                if part.isTemplate {
                    NSImage(size: part.size, flipped: false) { bounds in
                        part.draw(in: bounds)
                        NSColor.labelColor.set()
                        bounds.fill(using: .sourceAtop)
                        return true
                    }.draw(in: rect)
                } else {
                    part.draw(in: rect)
                }
                x += part.size.width + gap
            }
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = parts.compactMap(\.accessibilityDescription).joined(separator: ", ")
        return image
    }

    static let violet = NSColor(srgbRed: 0.61, green: 0.36, blue: 0.96, alpha: 1)

    /// Fable uyarısı: mor zeminde beyaz "Fable".
    static func fable(chats: Int) -> NSImage {
        let font = NSFont.systemFont(ofSize: 12.5, weight: .bold)
        let label = NSAttributedString(string: "Fable", attributes: [.font: font, .foregroundColor: NSColor.white])
        let size = NSSize(width: ceil(label.size().width) + 12, height: 20)
        let image = NSImage(size: size, flipped: true) { _ in
            violet.setFill()
            NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 5, yRadius: 5).fill()
            label.draw(at: NSPoint(x: 6, y: (size.height - label.size().height) / 2))
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = chats == 1 ? L("Bir sohbet Fable ile çalışıyor", "A chat is running on Fable") : L("\(chats) sohbet Fable ile çalışıyor", "\(chats) chats are running on Fable")
        return image
    }

    /// Logodaki halka (Logo.size kare). Dolu kısım verilen yüzde kadar.
    static func draw(fill remaining: Int?, at origin: NSPoint, color: NSColor, dashed: Bool = false,
                     size: CGFloat = Logo.size, radius: CGFloat = Logo.radius, width: CGFloat = Logo.width) {
        let center = NSPoint(x: origin.x + size / 2, y: origin.y + size / 2)
        let ring = { (from: CGFloat, to: CGFloat) -> NSBezierPath in
            // Saat 12'den başlayıp saat yönünde (çevrilmiş koordinatta açılar ters).
            let path = NSBezierPath()
            path.appendArc(withCenter: center, radius: radius, startAngle: -90 + from * 360, endAngle: -90 + to * 360, clockwise: false)
            path.lineWidth = width
            if dashed { path.setLineDash([2.2, 1.8], count: 2, phase: 0) }
            return path
        }
        color.withAlphaComponent(0.28).setStroke()
        ring(0, 1).stroke()
        if let remaining, remaining > 0 {
            color.setStroke()
            ring(0, CGFloat(min(remaining, 100)) / 100).stroke()
        }
    }
}




/// Bildirimin gerçekten ekrana düştüğünü denemek için: gerçek kurallarla örnek bir "%65" uyarısı.
///   open -n Limitly.app --args -test-notification
@MainActor
enum TestNotification {
    static func runIfAsked() {
        guard CommandLine.arguments.contains("-test-notification") else { return }
        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            var state = NotifyState()
            let window = LimitWindow(key: "seven_day", percent: 66, resetsAt: Date().addingTimeInterval(3 * 86400))
            let events = Notify.check([window], at: Date(), now: Date(),
                                      settings: NotifySettings(on: true, at65: true, at85: true, pace: false, reset: false), state: &state)
            for event in events {
                let content = UNMutableNotificationContent()
                content.title = event.title
                content.body = event.body
                content.sound = .default
                try? await center.add(UNNotificationRequest(identifier: "test-" + event.id, content: content, trigger: nil))
            }
            print("allowed=\(allowed) events=\(events.count)")
            fflush(stdout)
            try? await Task.sleep(for: .seconds(3))
            NSApp.terminate(nil)
        }
    }
}
