import AVKit
import ChatKit
import SwiftUI

/// A video of the chat: the on-device model picks the moments and writes a
/// caption for each, the app draws them as frames and exports an MP4. Nothing
/// leaves the device.
struct ChatVideoView: View {
    let loaded: ChatLibrary.LoadedChat

    private enum Phase {
        case planning
        case rendering(done: Int, total: Int)
        /// `captioned`: the on-device model chose the moments and wrote captions.
        case ready(URL, captioned: Bool)
        case failed(String)
    }

    @State private var phase: Phase = .planning

    var body: some View {
        Group {
            switch phase {
            case .planning:
                progress("Choosing the moments", value: nil)
            case .rendering(let done, let total):
                progress("Rendering scene \(done + 1) of \(total)", value: Double(done) / Double(max(total, 1)))
            case .ready(let url, let captioned):
                ready(url, captioned: captioned)
            case .failed(let reason):
                ContentUnavailableView("Couldn't make the video", systemImage: "film", description: Text(reason))
            }
        }
        .navigationTitle("Chat video")
        .navigationBarTitleDisplayMode(.inline)
        .background(Theme.surfaceLight)
        .task { await make() }
        .screen("video")
    }

    private func progress(_ text: LocalizedStringKey, value: Double?) -> some View {
        VStack(spacing: 16) {
            if let value {
                ProgressView(value: value)
            } else {
                ProgressView()
            }
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Theme.inkMuted)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func ready(_ url: URL, captioned: Bool) -> some View {
        VStack(spacing: 16) {
            VideoPlayer(player: AVPlayer(url: url))
                .aspectRatio(9 / 16, contentMode: .fit)
                .clipShape(.rect(cornerRadius: Theme.radiusLarge))
            Text(captioned
                 ? "The moments and captions were chosen on this iPhone."
                 : "Apple Intelligence is not available, so the messages are spread evenly, without captions.")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
                .multilineTextAlignment(.center)
            ShareLink(item: url) {
                Label("Share video", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(AccentPillButtonStyle())
        }
        .padding(20)
    }

    private func make() async {
        let text = loaded.text
        let title = loaded.saved.title
        let chat = await Task.detached { Chat.parse(text, title: title) }.value
        let candidates = VideoScenes.candidates(in: chat)
        let (scenes, captioned) = await ChatVideoPlanner.scenes(for: chat, candidates: candidates)
        guard !scenes.isEmpty else {
            phase = .failed("There are no messages to make a video from.")
            return
        }
        let frames = scenes.map { scene in
            let lower = max(0, scene.index - 4)
            return ChatVideoScene(
                title: chat.title,
                caption: scene.caption,
                messages: chat.messages[lower ... scene.index].filter { $0.author != Chat.systemAuthor },
                showsAuthors: chat.participants.count > 1
            )
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(title) video.mp4".replacingOccurrences(of: "/", with: "-"))
        phase = .rendering(done: 0, total: frames.count)
        do {
            try await ChatVideoExporter.export(frames, to: url) { done in
                phase = .rendering(done: done, total: frames.count)
            }
            phase = .ready(url, captioned: captioned)
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}

/// Who the video is about, and the moments with their captions: the on-device
/// model when Apple Intelligence can run it, otherwise the messages spread evenly.
@MainActor
enum ChatVideoPlanner {
    static func scenes(for chat: Chat, candidates: [Int]) async -> (scenes: [VideoScene], captioned: Bool) {
        if OnDeviceModel.availability == .available, !candidates.isEmpty {
            let prompt = VideoScenes.prompt(for: chat, candidates: candidates)
            let turn = OnDeviceModel.Turn(fromAssistant: false, content: prompt.user)
            if let answer = try? await OnDeviceModel.respond(system: prompt.system, turns: [turn], maxTokens: 400, temperature: 0.7) {
                let scenes = VideoScenes.parse(answer, chat: chat, candidates: candidates)
                if !scenes.isEmpty { return (scenes, true) }
            }
        }
        return (VideoScenes.evenlySpaced(in: chat, candidates: candidates), false)
    }
}
