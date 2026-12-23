import Foundation

/// Settings shared between the app and the YouTube extension through the App Group.
/// Group ID must match Config/*-shared.entitlements.
enum RinseSettings {
    static let appGroup = "group.com.nikolaikushner.rinse"
    static let store = UserDefaults(suiteName: appGroup) ?? .standard

    /// Keep YouTube playing when Safari goes to the background or the screen locks. Off by default.
    static let backgroundPlaybackKey = "youtube.backgroundPlayback"

    static var backgroundPlayback: Bool { store.bool(forKey: backgroundPlaybackKey) }

    /// When the YouTube extension last ran on a YouTube page. iOS gives the app no way to ask
    /// whether a web extension is on and allowed on youtube.com, so the extension says so
    /// itself: its native handler sets this each time a YouTube page asks for the settings.
    /// Only the time is stored, never the page.
    static let youtubeLastSeenKey = "youtube.lastSeen"

    static var youtubeLastSeen: Date? {
        get {
            let t = store.double(forKey: youtubeLastSeenKey)
            return t > 0 ? Date(timeIntervalSince1970: t) : nil
        }
        set { store.set(newValue?.timeIntervalSince1970 ?? 0, forKey: youtubeLastSeenKey) }
    }
}
