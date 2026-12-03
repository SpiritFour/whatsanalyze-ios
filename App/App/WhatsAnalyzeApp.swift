import SwiftUI

@main
struct WhatsAnalyzeApp: App {
    @State private var library = ChatLibrary()
    @State private var store = Store()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Telemetry.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .environment(store)
                // A .zip / .txt handed over through "Open in" or from Files.
                .onOpenURL { url in
                    Task { await library.importFile(url) }
                }
                .task { await store.start() }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Chats the share extension saved while the app was in the background.
            if phase == .active {
                Task { await library.importInbox() }
                // A subscription may have renewed, ended or been refunded
                // while the app was away (an ending sends no transaction).
                Task { await store.refresh() }
            }
        }
    }
}
