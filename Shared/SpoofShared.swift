import ActivityKit
import Foundation

struct SpoofAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var working: Bool
        var place: String
        var updated: Date
        var trip: String?
        var arrival: Date?
    }
}

struct SpoofSnapshot: Codable {
    var simulating: Bool
    var working: Bool
    var place: String
    var updated: Date
    var trip: String?
    var arrival: Date?
}

enum SpoofStore {
    private static let base = "group.dev.nethrice.wayfare"

    /// Sideload signers rename App Groups, so read the granted name from the provisioning profile.
    static var groupID: String {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8)),
              start.lowerBound < end.upperBound,
              let plist = try? PropertyListSerialization.propertyList(
                  from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String]
        else { return base }
        return groups.first { $0.contains("wayfare") } ?? base
    }

    static var folder: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) }

    static func save(_ snapshot: SpoofSnapshot) {
        guard folder != nil, let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults(suiteName: groupID)?.set(data, forKey: "snapshot")
    }

    static func load() -> SpoofSnapshot? {
        guard folder != nil, let data = UserDefaults(suiteName: groupID)?.data(forKey: "snapshot") else { return nil }
        return try? JSONDecoder().decode(SpoofSnapshot.self, from: data)
    }
}
