import ChatKit
import StoreKit
import SwiftUI

/// Pro and purchases, help, and about the app.
struct SettingsView: View {
    /// Shows the export guide (the library presents it).
    var onShowGuide: () -> Void

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @State private var managingSubscription = false
    @State private var showingPaywall = false
    @State private var restoring = false
    @State private var restoreMessage: String?
    @State private var shareUsage = Telemetry.isEnabled
    #if DEBUG
    @AppStorage(AIModelChoice.storageKey) private var aiModel = AIModelChoice.onDevice.rawValue
    #endif

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if store.access.isPro {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text("WhatsAnalyze Pro").font(.headline)
                                    ProChip()
                                }
                                Text("Active: every PDF, every design, unlimited Wrapped.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "crown.fill").foregroundStyle(.brand)
                        }
                        if let subscription = store.subscription {
                            LabeledContent("Plan", value: store.planName(for: subscription.productID))
                            if let end = subscription.expirationDate {
                                LabeledContent(subscription.willAutoRenew == false ? LocalizedStringKey("Ends") : LocalizedStringKey("Renews")) {
                                    Text(end, format: .dateTime.day().month().year())
                                }
                            }
                        }
                        if store.subscription != nil {
                            Button("Manage subscription", systemImage: "creditcard") { managingSubscription = true }
                        }
                    } else {
                        Button {
                            showingPaywall = true
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Get WhatsAnalyze Pro").font(.headline)
                                    Text("Every PDF, every design, unlimited Wrapped.")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "crown.fill").foregroundStyle(.brand)
                            }
                        }
                        LabeledContent("Free Wrapped stories left") {
                            Text("\(store.access.freeWrappedLeft) of \(Feature.freeWrappedChats)")
                        }
                    }
                    Button {
                        Task { await restore() }
                    } label: {
                        HStack {
                            Label("Restore purchases", systemImage: "arrow.clockwise")
                            if restoring {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(restoring)
                    WebProSettingsRows()
                } header: {
                    Text("Pro")
                } footer: {
                    if !store.access.unlockedChats.isEmpty {
                        Text("\(store.access.unlockedChats.count) chat(s) unlocked by a one-time purchase.")
                    }
                }

                Section("Help") {
                    Button("How to add a chat from WhatsApp", systemImage: "questionmark.circle", action: onShowGuide)
                }

                #if DEBUG
                // Debug builds only: release builds always read on the device.
                Section {
                    Picker("AI reading model", selection: $aiModel) {
                        ForEach(AIModelChoice.allCases) { choice in
                            Text(choice.title).tag(choice.rawValue)
                        }
                    }
                } header: {
                    Text(verbatim: "Developer")
                } footer: {
                    Text(verbatim: "Private Cloud Compute sends the excerpts to Apple's servers and needs Apple to grant the app access.")
                }
                #endif

                Section {
                    Label {
                        Text("Your chats stay on this iPhone. Only if you choose the cloud AI are anonymized excerpts sent, to write the reading: we don't store them, and the AI provider doesn't train on them. No account.", tableName: "CloudAI")
                    } icon: {
                        Image(systemName: "lock.shield")
                    }
                    .foregroundStyle(.secondary)
                    Toggle(isOn: $shareUsage) {
                        Text("Share anonymous usage")
                        Text("Which screens and features are used, never what a chat says.")
                    }
                    .onChange(of: shareUsage) { _, on in Telemetry.isEnabled = on }
                    Link(destination: URL(string: "https://whatsanalyze.com")!) {
                        Label("whatsanalyze.com", systemImage: "globe")
                    }
                    Link(destination: URL(string: "https://whatsanalyze.com/impressum")!) {
                        Label("Imprint", systemImage: "building.2")
                    }
                    Button("Rate WhatsAnalyze", systemImage: "star") { requestReview() }
                } header: {
                    Text("About")
                } footer: {
                    Text("Version \(Self.version)")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .manageSubscriptionsSheet(isPresented: $managingSubscription)
            .sheet(isPresented: $showingPaywall) {
                NavigationStack { PaywallView(source: "settings") }
            }
            // Cancelled or changed in the subscriptions sheet.
            .onChange(of: managingSubscription) { _, open in
                if !open { Task { await store.refreshEntitlements() } }
            }
            .alert("Restore purchases", isPresented: Binding(get: { restoreMessage != nil }, set: { if !$0 { restoreMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(restoreMessage ?? "")
            }
        }
        .screen("settings")
    }

    private func restore() async {
        restoring = true
        defer { restoring = false }
        do {
            try await AppStore.sync()
            await store.refreshEntitlements()
            restoreMessage = store.access.isPro || !store.access.unlockedChats.isEmpty
                ? String(localized: "Your purchases are restored.")
                : String(localized: "No purchases were found for this Apple Account.")
        } catch {
            restoreMessage = error.localizedDescription
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
