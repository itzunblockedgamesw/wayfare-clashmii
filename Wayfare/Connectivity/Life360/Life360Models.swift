import Foundation

struct Life360Circle: Codable, Identifiable, Hashable {
    let id: String
    let name: String
}

struct Life360CirclesResponse: Codable {
    let circles: [Life360Circle]
}

struct Life360MemberLocation: Codable, Hashable {
    let latitude: String?
    let longitude: String?
    let accuracy: String?
    let speed: String?
    let battery: String?
    let charge: String?
    let timestamp: String?
    let isDriving: String?
    let inTransit: String?
    let moveType: String?
    let userActivity: String?
}

struct Life360Movement: Codable, Hashable {
    let movingStatus: String?
    let distance: String?
}

struct Life360Member: Codable, Identifiable, Hashable {
    let id: String
    let firstName: String?
    let lastName: String?
    let location: Life360MemberLocation?
    let movement: Life360Movement?

    var displayName: String {
        [firstName, lastName].compactMap { $0 }.joined(separator: " ")
    }
    var lat: Double? { location?.latitude.flatMap(Double.init) }
    var lon: Double? { location?.longitude.flatMap(Double.init) }
    /// Life360's raw speed field is reported in units of mph * 2.25.
    var speedMph: Double? { location?.speed.flatMap(Double.init).map { $0 / 2.25 } }
    var isDriving: Bool { location?.isDriving == "true" }
    var activity: String { location?.userActivity ?? "unknown" }
    var movingStatus: String { movement?.movingStatus ?? "unknown" }
}

struct Life360MembersResponse: Codable {
    let members: [Life360Member]
}
