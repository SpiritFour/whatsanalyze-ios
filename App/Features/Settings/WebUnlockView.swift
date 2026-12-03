import SwiftUI

/// "Already Pro on the web?": a whatsanalyze.com subscriber unlocks the app
/// with a code sent to their email (`WebPro`). No account, no password.
/// Opened from Settings and the paywall (`AlreadyProOnWebLink`).
struct WebUnlockView: View {
    @Environment(WebPro.self) private var webPro
    @Environment(\.dismiss) private var dismiss

    private enum Step { case email, code }

    @State private var step = Step.email
    @State private var email = ""
    @State private var code = ""
    @State private var working = false
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        Form {
            switch step {
            case .email:
                Section {
                    TextField(text: $email, prompt: Text(verbatim: "name@example.com")) {
                        Text("Email", tableName: "CloudAI")
                    }
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.send)
                    .focused($focused)
                    .onSubmit { Task { await sendCode() } }
                    .accessibilityIdentifier("web-unlock-email")
                } header: {
                    Text("Subscribed on whatsanalyze.com?", tableName: "CloudAI")
                } footer: {
                    Text("Enter the email you subscribed with. If it has Pro, we send it a 6-digit code. Your email is used only for that: no account is made.", tableName: "CloudAI")
                }
                Section {
                    Button {
                        Task { await sendCode() }
                    } label: {
                        progressLabel(Text("Send code", tableName: "CloudAI"))
                    }
                    .disabled(working || !looksLikeEmail)
                    .accessibilityIdentifier("web-unlock-send")
                }
            case .code:
                Section {
                    TextField(text: $code, prompt: Text(verbatim: "123456")) {
                        Text("Code", tableName: "CloudAI")
                    }
                    .textContentType(.oneTimeCode)
                    .keyboardType(.numberPad)
                    .font(.title2.monospacedDigit())
                    .focused($focused)
                    .onChange(of: code) { _, typed in
                        if typed.filter(\.isNumber).count == 6 { Task { await verify() } }
                    }
                    .accessibilityIdentifier("web-unlock-code")
                } header: {
                    Text("Code from the email", tableName: "CloudAI")
                } footer: {
                    Text("If \(email) has WhatsAnalyze Pro, a code is on its way. It works for 15 minutes. Nothing there? Check the spam folder.", tableName: "CloudAI")
                }
                Section {
                    Button {
                        Task { await verify() }
                    } label: {
                        progressLabel(Text("Unlock", tableName: "CloudAI"))
                    }
                    .disabled(working || code.filter(\.isNumber).count != 6)
                    .accessibilityIdentifier("web-unlock-verify")
                    Button {
                        Task { await sendCode() }
                    } label: {
                        Text("Send a new code", tableName: "CloudAI")
                    }
                    .disabled(working)
                    Button {
                        step = .email
                        code = ""
                        problem = nil
                    } label: {
                        Text("Use another email", tableName: "CloudAI")
                    }
                    .disabled(working)
                }
            }

            if let problem {
                Section {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("web-unlock-problem")
                }
            }

            Section {
                Text("This unlocks Pro from the website on this iPhone. Pro bought in the app doesn't unlock the website.", tableName: "CloudAI")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(Text("Already Pro on the web?", tableName: "CloudAI"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    dismiss()
                } label: {
                    Text("Cancel", tableName: "CloudAI")
                }
            }
        }
        .onAppear { focused = true }
    }

    private var looksLikeEmail: Bool {
        let trimmed = email.trimmingCharacters(in: .whitespaces)
        return trimmed.contains("@") && trimmed.contains(".") && !trimmed.contains(" ")
    }

    private func progressLabel(_ title: Text) -> some View {
        HStack {
            title
            if working {
                Spacer()
                ProgressView()
            }
        }
    }

    private func sendCode() async {
        guard looksLikeEmail, !working else { return }
        working = true
        problem = nil
        defer { working = false }
        do {
            try await webPro.requestCode(email: email, language: WebEmbed.locale)
            code = ""
            step = .code
            focused = true
        } catch {
            problem = Self.explain(error)
        }
    }

    private func verify() async {
        let digits = code.filter(\.isNumber)
        guard digits.count == 6, !working else { return }
        working = true
        problem = nil
        defer { working = false }
        do {
            try await webPro.verify(email: email, code: digits)
            dismiss()
        } catch {
            problem = Self.explain(error)
        }
    }

    private static func explain(_ error: Error) -> String {
        switch (error as? CloudFunctions.Failure)?.code {
        case "invalid_code":
            String(localized: "That code doesn't match or has expired. Check the latest email, or send a new code.", table: "CloudAI")
        case "not_subscribed":
            String(localized: "This email's subscription isn't active any more.", table: "CloudAI")
        case "too_many_requests":
            String(localized: "Too many tries. Please wait a while, then try again.", table: "CloudAI")
        case "invalid_email":
            String(localized: "That doesn't look like an email address.", table: "CloudAI")
        case "offline":
            String(localized: "You're offline. Connect to the internet and try again.", table: "CloudAI")
        default:
            String(localized: "Something went wrong. Please try again in a minute.", table: "CloudAI")
        }
    }
}

/// Pro from the website in Settings' Pro section: who it is for and a way to
/// stop using it here, or the way in.
struct WebProSettingsRows: View {
    @Environment(WebPro.self) private var webPro
    @State private var unlocking = false
    @State private var confirmingSignOut = false

    var body: some View {
        Group {
            if webPro.isActive, let email = webPro.email {
                LabeledContent {
                    Text(verbatim: email)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } label: {
                    Label {
                        Text("Pro from whatsanalyze.com", tableName: "CloudAI")
                    } icon: {
                        Image(systemName: "globe")
                    }
                }
                Button(role: .destructive) {
                    confirmingSignOut = true
                } label: {
                    Text("Stop using it on this iPhone", tableName: "CloudAI")
                }
                .confirmationDialog(
                    Text("Stop using your website Pro on this iPhone?", tableName: "CloudAI"),
                    isPresented: $confirmingSignOut,
                    titleVisibility: .visible
                ) {
                    Button(role: .destructive) {
                        webPro.signOut()
                    } label: {
                        Text("Stop using it here", tableName: "CloudAI")
                    }
                } message: {
                    Text("Your subscription on the website stays as it is. You can unlock this iPhone again with a new code.", tableName: "CloudAI")
                }
            } else {
                Button {
                    unlocking = true
                } label: {
                    Label {
                        Text("Already Pro on the web?", tableName: "CloudAI")
                    } icon: {
                        Image(systemName: "globe")
                    }
                }
                .accessibilityIdentifier("web-unlock-open")
            }
        }
        .sheet(isPresented: $unlocking) {
            NavigationStack { WebUnlockView() }
        }
    }
}
