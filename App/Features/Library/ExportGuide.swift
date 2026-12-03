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
            Text("Add a chat in four steps")
                .font(.title2.bold())
            ExportVideo()
                .padding(.vertical, 8)
            GuideStep(number: 1, title: "Open the chat in WhatsApp",
                      text: "Any one-to-one chat or group.")
            GuideStep(number: 2, title: "Tap the chat's name at the top",
                      text: "This opens the contact or group info. In a group, switch to Settings.")
            GuideStep(number: 3, title: "Tap Export chat, then Without media",
                      text: "It's near the end of the info. With all media puts photos, videos and voice messages in your PDF; without is faster, and the analysis works either way.")
            GuideStep(number: 4, title: "Pick WhatsAnalyze",
                      text: "Not in the row of apps? Swipe to the end, tap More and switch WhatsAnalyze on.")
            // What the share sheet shows once it's done (image 5).
            GuideStep(number: nil, image: 5, title: "Saved: come back to WhatsAnalyze",
                      text: "The chat is waiting in your library: its analysis, a PDF and your Wrapped.")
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
            // Same promise as Settings' privacy line (#5): the cloud AI is the
            // one thing that sends anything, and only when asked.
            Text("Your chats stay on this iPhone. Statistics, PDFs and Wrapped are made on the device; only if you ask the cloud AI are anonymized excerpts sent.")
                .font(.footnote)
                .foregroundStyle(Theme.inkInvertMuted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surfaceDarkRaised, in: .rect(cornerRadius: Theme.radiusLarge))
    }
}

/// One card of `LandingSteps.vue`: a numbered teal dot, a bold title, the
/// text, and under them the step's screenshot. Without a number it is the
/// closing card, with a check mark.
private struct GuideStep: View {
    let number: Int?
    /// Which `export-step-N` screenshot it shows; the step's number by default.
    var image: Int?
    let title: LocalizedStringKey
    let text: LocalizedStringKey

    init(number: Int?, image: Int? = nil, title: LocalizedStringKey, text: LocalizedStringKey) {
        self.number = number
        self.image = image
        self.title = title
        self.text = text
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                Group {
                    if let number {
                        Text("\(number)")
                    } else {
                        Image(systemName: "checkmark")
                    }
                }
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
            if let step = image ?? number {
                StepScreenshot(step: step, title: title)
            }
        }
        .padding(18)
        .background(Theme.surfaceDarkRaised, in: .rect(cornerRadius: Theme.radiusXL))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusXL).strokeBorder(Theme.borderInvert))
    }
}
