import ChatKit
import Foundation

/// The container the app and its share extension both reach. The group id
/// comes from Info.plist (`AppGroupIdentifier`, "group.<bundle id>"), so a
/// different bundle id needs no code change.
enum AppGroup {
    static var identifier: String? {
        Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String
    }

    /// Falls back to the app's own Application Support when the group is not
    /// available (e.g. a build signed without the App Group capability).
    static var containerURL: URL {
        if let identifier, let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return url
        }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    static var inbox: ChatInbox {
        ChatInbox(directory: containerURL.appendingPathComponent("Inbox", isDirectory: true))
    }

    static var library: ChatLibraryStore {
        ChatLibraryStore(directory: containerURL.appendingPathComponent("Library", isDirectory: true))
    }
}
