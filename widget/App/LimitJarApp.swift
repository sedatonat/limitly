import SwiftUI
import WidgetKit

@main
struct LimitJarApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        #if os(macOS)
        .windowResizability(.contentSize)
        #endif
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var phase
    @State private var snapshot = Snapshot.load()
    @State private var now = Date()
    private let timer = Timer.publish(every: 10,on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("LimitJar").font(.largeTitle.bold())
                card(width: 364) { MediumPil(snapshot: snapshot, now: now) }
                card(width: 170) { SmallPil(snapshot: snapshot, now: now) }
                Text(help).font(.callout).foregroundStyle(Palette.soft).frame(maxWidth: 364, alignment: .leading)
            }
            .padding(20)
        }
        .frame(minWidth: 404, minHeight: 560)
        .onReceive(timer) { _ in refresh() }
        .onChange(of: phase) { _, new in if new == .active { refresh() } }
    }

    private var help: String {
        #if os(macOS)
        "Widget eklemek için masaüstüne sağ tıkla, \"Widget'ları Düzenle\"yi seç ve LimitJar'ı ara."
        #else
        "Bu cihaza henüz Mac'ten veri gelmiyor; gördüklerin örnektir. Widget eklemek için ana ekrana basılı tut, Düzenle'ye dokun ve LimitJar'ı ara."
        #endif
    }

    private func card<Content: View>(width: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(15)
            .frame(width: width, height: 170)
            .background(Palette.background, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }

    private func refresh() {
        now = Date()
        snapshot = Snapshot.load()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
