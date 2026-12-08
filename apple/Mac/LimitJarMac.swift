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
            Image(nsImage: RingIcon.image(remaining: store.remaining))
            if !store.menuTitle.isEmpty { Text(store.menuTitle).monospacedDigit() }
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
            NSApp.terminate(nil)
        }
    }
}

/// Üst bar simgesi: logodaki kapaklı halka. Dolu kısım kalan limit kadar.
/// Şablon görüntü: rengini sistem verir (açık/koyu üst bar).
enum RingIcon {
    static func image(remaining: Int?) -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: true) { _ in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 4.5, y: 0.5, width: 7, height: 1.5), xRadius: 0.5, yRadius: 0.5).fill()
            let center = NSPoint(x: 8, y: 9.25)
            let ring = { (from: CGFloat, to: CGFloat) -> NSBezierPath in
                // Saat 12'den başlayıp saat yönünde (çevrilmiş koordinatta açılar ters).
                let path = NSBezierPath()
                path.appendArc(withCenter: center, radius: 5.25, startAngle: -90 + from * 360, endAngle: -90 + to * 360, clockwise: false)
                path.lineWidth = 2.5
                return path
            }
            NSColor.black.withAlphaComponent(0.28).setStroke()
            ring(0, 1).stroke()
            if let remaining, remaining > 0 {
                NSColor.black.setStroke()
                ring(0, CGFloat(min(remaining, 100)) / 100).stroke()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = remaining.map { "LimitJar, yüzde \($0) bakiye" } ?? "LimitJar"
        return image
    }
}
