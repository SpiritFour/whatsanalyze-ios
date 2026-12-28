import ChatKit
import SwiftUI

/// "Which one is you?", as the website asks after an upload: the chat, the
/// PDF, the AI and Wrapped then show the reader's messages as theirs.
struct WhoAreYouView: View {
    let chat: SavedChat

    @Environment(ChatLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(chat.participants, id: \.self) { name in
                        Button {
                            library.updateMemory(chat.id) { $0.me = name }
                            dismiss()
                        } label: {
                            HStack(spacing: 14) {
                                ChatAvatar(title: name, isGroup: false, size: 36)
                                Text(name)
                                    .font(.headline)
                                    .foregroundStyle(Theme.ink)
                                Spacer(minLength: 0)
                                if ChatMemory(json: library.memory(chat.id)).me == name {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                }
                            }
                        }
                        .listRowBackground(Theme.surfaceWhite)
                    }
                } header: {
                    Text("So your messages show as yours: in the chat, the PDF, the AI and Wrapped. Only on this device.", tableName: "Hub")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkMuted)
                        .textCase(nil)
                        .padding(.bottom, 8)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surfaceLight.ignoresSafeArea())
            .navigationTitle(Text("Which one is you?", tableName: "Hub"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Skip", tableName: "Hub") }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .environment(\.colorScheme, .light)
    }
}

/// "What we know so far": what the AI readings found about a chat. It goes
/// along with later cloud readings, so it can be corrected or removed here.
struct KnownFactsView: View {
    let chat: SavedChat

    @Environment(ChatLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var facts: [ChatMemory.Fact] = []
    @State private var editing: ChatMemory.Fact?
    @State private var text = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(facts) { fact in
                        Button(fact.text) {
                            text = fact.text
                            editing = fact
                        }
                        .foregroundStyle(Theme.ink)
                        .listRowBackground(Theme.surfaceWhite)
                        .swipeActions {
                            Button(role: .destructive) {
                                change { $0.removeFact(fact.id) }
                            } label: {
                                Text("Remove", tableName: "Hub")
                            }
                        }
                    }
                } header: {
                    Text("Used by every cloud answer and reading for this chat, anonymized like the chat. You can correct or remove it.", tableName: "Hub")
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkMuted)
                        .textCase(nil)
                        .padding(.bottom, 8)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surfaceLight.ignoresSafeArea())
            .overlay {
                if facts.isEmpty {
                    ContentUnavailableView {
                        Label { Text("What we know so far", tableName: "Hub") } icon: { Image(systemName: "sparkles") }
                    } description: {
                        Text("Nothing yet. What an AI reading finds about this chat shows up here.", tableName: "Hub")
                    }
                }
            }
            .navigationTitle(Text("What we know so far", tableName: "Hub"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .alert(
                Text("Correct this finding", tableName: "Hub"),
                isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }),
                presenting: editing
            ) { fact in
                TextField("", text: $text, axis: .vertical)
                Button("Save") { change { $0.editFact(fact.id, to: text) } }
                Button(role: .destructive) { change { $0.removeFact(fact.id) } } label: { Text("Remove", tableName: "Hub") }
                Button("Cancel", role: .cancel) {}
            }
        }
        .environment(\.colorScheme, .light)
        .task { load() }
    }

    private func load() { facts = ChatMemory(json: library.memory(chat.id)).facts }

    private func change(_ change: (inout ChatMemory) -> Void) {
        library.updateMemory(chat.id, change)
        load()
    }
}
