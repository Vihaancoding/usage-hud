import Foundation

public struct Diagnostics: Sendable, Equatable {
    public var claudePath: String?
    public var searched: [String]
    public var statuslineInstalled: Bool?
    public var feedAge: TimeInterval?

    public static let settingsURL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: ".claude/settings.json")

    public static func collect(settingsURL: URL = settingsURL, feedURL: URL = StatuslineFeed.defaultURL,
                               now: Date = Date()) -> Diagnostics {
        let mtime = (try? FileManager.default.attributesOfItem(atPath: feedURL.path))?[.modificationDate] as? Date
        return Diagnostics(claudePath: UsageCLI.locate()?.path, searched: UsageCLI.candidates(),
                           statuslineInstalled: (try? Data(contentsOf: settingsURL)).flatMap(statuslineInstalled),
                           feedAge: mtime.map { now.timeIntervalSince($0) })
    }

    public static func statuslineInstalled(settings: Data) -> Bool? {
        guard let obj = (try? JSONSerialization.jsonObject(with: settings)) as? [String: Any] else { return nil }
        let cmd = (obj["statusLine"] as? [String: Any])?["command"] as? String ?? ""
        return cmd.contains("hud_tee.py")
    }
}
