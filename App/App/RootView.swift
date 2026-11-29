import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            switch model.phase {
            case .empty:
                HomeView()
            case .loading:
                ProgressView("Reading your chat…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded(let loaded):
                ChatHomeView(loaded: loaded)
            case .failed(let message):
                ContentUnavailableView {
                    Label("Couldn't read this chat", systemImage: "exclamationmark.bubble")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try another file") { model.reset() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}
