import SwiftUI

@main
struct WhatsAnalyzeApp: App {
    @State private var model = AppModel()
    @State private var store = Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(store)
                // WhatsApp's "Export chat" → "WhatsAnalyze" in the share sheet,
                // or a .zip / .txt opened from Files.
                .onOpenURL { url in
                    Task { await model.importChat(from: url) }
                }
                .task { await store.start() }
        }
    }
}
