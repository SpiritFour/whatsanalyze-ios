import AVFoundation
import SwiftUI
import UIKit

/// The export guide's pictures: one silent looping screen recording of the
/// whole export, and one screenshot per step, cut from a recording made on a
/// real iPhone with a dummy chat (never a real person's chat).
///
/// - Video: `App/Resources/ExportGuide/export-guide.mp4`, H.264, no audio
///   track, a few seconds long, cropped to the phone's screen.
/// - Screenshots: `export-step-1` … `export-step-4` in `Assets.xcassets`
///   (folder `ExportGuide`), each cropped to the part of the screen its step
///   is about, about 1000 px wide at 3×; `export-step-5` is WhatsAnalyze's
///   "saved" confirmation, for the closing card.
///
/// The files come from Adrian's recording (3 Dec 2026) of the dummy group
/// "John & Jane", with the profile photo and the share sheet's contact
/// suggestions blurred; `scripts/export-guide-media.sh` cut the stills.
///
/// While a file is missing, a Debug build shows a marked placeholder in its
/// place and a Release build (TestFlight, the App Store) leaves the spot out,
/// so the guide reads as before.
enum ExportGuideMedia {
    static var video: URL? { Bundle.main.url(forResource: "export-guide", withExtension: "mp4") }

    static func screenshot(step: Int) -> UIImage? { UIImage(named: "export-step-\(step)") }

    /// The recording's size on screen: the loop's own shape (660 × 1434, an
    /// iPhone screen), 440 points tall, so the steps still show under it.
    static let videoSize = CGSize(width: 440 * 660 / 1434, height: 440)
    /// Width over height of a step's placeholder; real screenshots keep their own.
    static let screenshotPlaceholderAspect: CGFloat = 3 / 2

    #if DEBUG
    static let showsPlaceholders = true
    #else
    static let showsPlaceholders = false
    #endif

    /// What each placeholder stands for, for whoever cuts the real files.
    static func placeholderNote(step: Int) -> String {
        switch step {
        case 1: "Chats list, the dummy chat about to be opened"
        case 2: "The chat, its name at the top highlighted"
        case 3: "The Export chat sheet, Without media highlighted"
        case 4: "Share sheet, WhatsAnalyze in the row of apps"
        default: "WhatsAnalyze's “saved” confirmation"
        }
    }
}

/// The whole export as a silent loop in a phone-shaped frame. It plays on its
/// own unless the user turned off Auto-Play Video Previews; a tap pauses or
/// plays it.
struct ExportVideo: View {
    @State private var playing = UIAccessibility.isVideoAutoplayEnabled
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if let url = ExportGuideMedia.video {
            LoopingVideo(url: url, isPlaying: playing && scenePhase == .active)
                .frame(width: ExportGuideMedia.videoSize.width, height: ExportGuideMedia.videoSize.height)
                .clipShape(.rect(cornerRadius: 28))
                .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(Theme.borderInvert, lineWidth: 1))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.footnote)
                        .padding(8)
                        .background(.ultraThinMaterial, in: .circle)
                        .padding(10)
                }
                .contentShape(.rect)
                .onTapGesture { playing.toggle() }
                .frame(maxWidth: .infinity)
                .accessibilityElement()
                .accessibilityLabel("Video: exporting a chat from WhatsApp to WhatsAnalyze")
                .accessibilityAddTraits(.startsMediaSession)
                .accessibilityAction(named: playing ? Text("Pause") : Text("Play")) { playing.toggle() }
        } else if ExportGuideMedia.showsPlaceholders {
            MediaPlaceholder(
                title: "Screen recording of the whole export",
                note: "Silent loop, a few seconds, dummy chat"
            )
            .frame(width: ExportGuideMedia.videoSize.width, height: ExportGuideMedia.videoSize.height)
            .frame(maxWidth: .infinity)
        }
    }
}

/// A step's screenshot under its text, or its placeholder.
struct StepScreenshot: View {
    let step: Int
    let title: LocalizedStringKey

    var body: some View {
        if let image = ExportGuideMedia.screenshot(step: step) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .clipShape(.rect(cornerRadius: Theme.radiusMedium))
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusMedium).strokeBorder(Theme.borderInvert, lineWidth: 1))
                .accessibilityLabel(Text("Screenshot: \(Text(title))"))
        } else if ExportGuideMedia.showsPlaceholders {
            MediaPlaceholder(title: "Screenshot of step \(step)", note: ExportGuideMedia.placeholderNote(step: step))
                .aspectRatio(ExportGuideMedia.screenshotPlaceholderAspect, contentMode: .fit)
        }
    }
}

/// A dashed, clearly labelled box where a picture from a real iPhone goes.
/// Debug builds only; its text is for the team, so it is not translated.
private struct MediaPlaceholder: View {
    let title: String
    let note: String

    var body: some View {
        VStack(spacing: 8) {
            Text(verbatim: "PLACEHOLDER")
                .font(.caption.monospaced().bold())
                .kerning(1)
                .foregroundStyle(.orange)
            Image(systemName: "iphone.gen3")
                .font(.title)
                .foregroundStyle(Theme.inkInvertFaint)
            Text(verbatim: title)
                .font(.footnote.weight(.semibold))
            Text(verbatim: note)
                .font(.caption)
                .foregroundStyle(Theme.inkInvertMuted)
        }
        .multilineTextAlignment(.center)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surfaceDarkRaised, in: .rect(cornerRadius: Theme.radiusMedium))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusMedium)
                .strokeBorder(.orange.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
        )
        .accessibilityHidden(true)
    }
}

/// A muted video that loops forever (`AVPlayerLooper`), without controls. The
/// file has no audio track, so it never interrupts the user's music.
private struct LoopingVideo: UIViewRepresentable {
    let url: URL
    let isPlaying: Bool

    final class Coordinator {
        var looper: AVPlayerLooper?
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PlayerView {
        let player = AVQueuePlayer()
        player.isMuted = true
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        context.coordinator.looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        let view = PlayerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        if isPlaying { view.playerLayer.player?.play() } else { view.playerLayer.player?.pause() }
    }

    static func dismantleUIView(_ view: PlayerView, coordinator: Coordinator) {
        view.playerLayer.player?.pause()
        coordinator.looper?.disableLooping()
    }
}
