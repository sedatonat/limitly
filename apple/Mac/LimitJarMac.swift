import AppKit
import SwiftUI

@main
struct LimitJarMac: App {
    @StateObject private var store: Store

    init() {
        let store = Store()
        _store = StateObject(wrappedValue: store)
        PanelRender.runIfAsked(store)
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(store)
        } label: {
            // Uyarı varsa halka ve yüzde renkli bir hapın içinde; yoksa sistem renginde.
            let alert = Alert(remaining: store.remaining)
            // Bir sohbet şu an Fable ile çalışıyorsa en solda mor "Fable" hapı.
            if store.fableChats > 0 { Image(nsImage: RingIcon.fable(chats: store.fableChats)) }
            if alert == .none {
                Image(nsImage: RingIcon.image(remaining: store.remaining))
                if !store.menuTitle.isEmpty { Text(store.menuTitle).monospacedDigit() }
            } else {
                Image(nsImage: RingIcon.pill(remaining: store.remaining ?? 0, text: store.percentText, alert: alert))
                if let tokens = store.tokenText { Text(tokens).monospacedDigit() }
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
            // Üst bar uyarısı örnekleri (bakiye %30 sarı, %10 kırmızı; normal %52).
            for (name, image) in [("ustbar-normal", RingIcon.image(remaining: 52)),
                                  ("ustbar-sari", RingIcon.pill(remaining: 30, text: "%30", alert: .warn)),
                                  ("ustbar-kirmizi", RingIcon.pill(remaining: 10, text: "%10", alert: .bad)),
                                  ("ustbar-fable", RingIcon.fable(chats: 1))] {
                let size = NSSize(width: image.size.width * 3, height: image.size.height * 3)
                let big = NSImage(size: size, flipped: false) { rect in image.draw(in: rect); return true }
                if let tiff = big.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                    try? png.write(to: folder.appendingPathComponent("\(name).png"))
                }
            }
            NSApp.terminate(nil)
        }
    }
}

/// Üst bar simgesi: logodaki kapaklı halka. Dolu kısım kalan limit kadar.
/// Şablon görüntü: rengini sistem verir (açık/koyu üst bar).
enum RingIcon {
    static func image(remaining: Int?) -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: true) { _ in
            draw(remaining: remaining, at: .zero, color: .black)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = remaining.map { "LimitJar, yüzde \($0) bakiye" } ?? "LimitJar"
        return image
    }

    /// Uyarı: sarı ya da kırmızı hap; içinde halka ve (gösteriliyorsa) bakiye yüzdesi.
    /// Hap kendi zeminini taşıdığı için açık ve koyu menü çubuğunda okunur.
    static func pill(remaining: Int, text: String?, alert: Alert) -> NSImage {
        let fill = alert == .bad ? NSColor(srgbRed: 0.90, green: 0.20, blue: 0.24, alpha: 1)
                                 : NSColor(srgbRed: 0.98, green: 0.72, blue: 0.16, alpha: 1)
        let ink = alert == .bad ? NSColor.white : NSColor.black
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let label = text.map { NSAttributedString(string: $0, attributes: [.font: font, .foregroundColor: ink]) }
        let textWidth = label.map { ceil($0.size().width) } ?? 0
        let size = NSSize(width: 5 + 16 + (label == nil ? 5 : 4 + textWidth + 6), height: 18)

        let image = NSImage(size: size, flipped: true) { _ in
            fill.setFill()
            NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 5, yRadius: 5).fill()
            draw(remaining: remaining, at: NSPoint(x: 5, y: 1), color: ink)
            label?.draw(at: NSPoint(x: 5 + 16 + 4, y: (size.height - (label?.size().height ?? 0)) / 2))
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "LimitJar uyarısı: yüzde \(remaining) bakiye"
        return image
    }

    static let violet = NSColor(srgbRed: 0.61, green: 0.36, blue: 0.96, alpha: 1)

    /// Fable uyarısı: mor zeminde beyaz "Fable".
    static func fable(chats: Int) -> NSImage {
        let font = NSFont.systemFont(ofSize: 12.5, weight: .bold)
        let label = NSAttributedString(string: "Fable", attributes: [.font: font, .foregroundColor: NSColor.white])
        let size = NSSize(width: ceil(label.size().width) + 12, height: 18)
        let image = NSImage(size: size, flipped: true) { _ in
            violet.setFill()
            NSBezierPath(roundedRect: NSRect(origin: .zero, size: size), xRadius: 5, yRadius: 5).fill()
            label.draw(at: NSPoint(x: 6, y: (size.height - label.size().height) / 2))
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = chats == 1 ? "Bir sohbet Fable ile çalışıyor" : "\(chats) sohbet Fable ile çalışıyor"
        return image
    }

    /// Logodaki kapaklı halka (16×16). Dolu kısım kalan limit kadar.
    private static func draw(remaining: Int?, at origin: NSPoint, color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: origin.x + 4.5, y: origin.y + 0.5, width: 7, height: 1.5), xRadius: 0.5, yRadius: 0.5).fill()
        let center = NSPoint(x: origin.x + 8, y: origin.y + 9.25)
        let ring = { (from: CGFloat, to: CGFloat) -> NSBezierPath in
            // Saat 12'den başlayıp saat yönünde (çevrilmiş koordinatta açılar ters).
            let path = NSBezierPath()
            path.appendArc(withCenter: center, radius: 5.25, startAngle: -90 + from * 360, endAngle: -90 + to * 360, clockwise: false)
            path.lineWidth = 2.5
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
