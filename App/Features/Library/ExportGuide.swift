import SwiftUI

/// How to get a chat from WhatsApp into the app, styled like the web's
/// landing hero (`components/landing/LandingHero.vue` + `LandingSteps.vue`):
/// dark surface, teal eyebrow, big bold headline with an accent line, step
/// cards with numbered teal dots. It is the whole start page before the first
/// chat, and the help sheet afterwards.
///
/// A silent looping screen recording of the whole export sits at the top of
/// the steps, and each step shows the part of the screen it is about. Both
/// come from a real iPhone (WhatsApp isn't in the simulator); see
/// `ExportGuideMedia` for the files and what to do while they are missing.
struct ExportGuide: View {
    var onChooseFile: () -> Void
    var onSample: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                hero
                steps
                actions
                privacy
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 40)
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.surfaceDark.ignoresSafeArea())
        .foregroundStyle(Theme.inkInvert)
        .environment(\.colorScheme, .dark)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("WhatsApp Chat Analyzer")
                .textCase(.uppercase)
                .font(.subheadline.weight(.semibold))
                .kerning(0.6)
                .foregroundStyle(Theme.accentLight)
            Text("Your chats,\n\(Text("finally in numbers.").foregroundStyle(Theme.accentLight))")
                .font(.system(size: 40, weight: .bold))
                .kerning(-0.8)
                .lineSpacing(2)
            Text("Statistics, a PDF of the whole conversation and your Wrapped story — straight from a WhatsApp export.")
                .font(.title3)
                .foregroundStyle(Theme.inkInvertMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add a chat in four taps")
                .font(.title2.bold())
            ExportVideo()
                .padding(.vertical, 8)
            GuideStep(number: 1, title: "Open the chat in WhatsApp",
                      text: "Any one-to-one chat or group.")
            GuideStep(number: 2, title: "Tap the chat's name at the top",
                      text: "This opens the contact or group info.")
            GuideStep(number: 3, title: "Scroll down, tap Export Chat",
                      text: "Attach Media puts photos, videos and voice messages in your PDF. Without Media is faster; the analysis works either way.")
            GuideStep(number: 4, title: "Pick WhatsAnalyze",
                      text: "Not in the row of apps? Swipe to the end, tap More and switch WhatsAnalyze on.")
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button(action: onChooseFile) {
                Label("Choose an exported file", systemImage: "folder")
            }
            .buttonStyle(AccentPillButtonStyle())

            Button(action: onSample) {
                Label("Try it with a sample chat", systemImage: "text.bubble")
            }
            .buttonStyle(OutlinePillButtonStyle())

            Text("Already saved an export to Files? Choose the .zip or .txt file.")
                .font(.footnote)
                .foregroundStyle(Theme.inkInvertFaint)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    private var privacy: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.title3)
                .foregroundStyle(Theme.accentLight)
            Text("Your chats never leave this iPhone. Everything is analysed on the device — nothing is uploaded.")
                .font(.footnote)
                .foregroundStyle(Theme.inkInvertMuted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surfaceDarkRaised, in: .rect(cornerRadius: Theme.radiusLarge))
    }
}

/// One card of `LandingSteps.vue`: a numbered teal dot, a bold title, the
/// text, and under them the step's screenshot.
private struct GuideStep: View {
    let number: Int
    let title: LocalizedStringKey
    let text: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                Text("\(number)")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(Theme.accent, in: .circle)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(Theme.inkInvertMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            StepScreenshot(step: number, title: title)
        }
        .padding(18)
        .background(Theme.surfaceDarkRaised, in: .rect(cornerRadius: Theme.radiusXL))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusXL).strokeBorder(Theme.borderInvert))
    }
}
