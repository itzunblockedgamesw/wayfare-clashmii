import Foundation
import Observation

@MainActor
@Observable
final class Life360Watchdog {
    static let shared = Life360Watchdog()

    private(set) var circles: [Life360Circle] = []
    private(set) var members: [Life360Member] = []
    private(set) var lastError: String?
    private(set) var lastPoll: Date?
    private(set) var isRunning = false
    private(set) var deltaMeters: Double?
    private(set) var impliedSpeedMph: Double?
    private(set) var intervalSeconds: TimeInterval = 30

    var circleID: String?
    var pollInterval: TimeInterval = 30 {
        didSet { intervalSeconds = max(15, pollInterval) }
    }

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var lastPosition: (Double, Double)?
    @ObservationIgnored private var lastPositionTime: Date?

    private init() {}

    func start() {
        stop()
        isRunning = true
        task = Task { [weak self] in
            while let self, !Task.isCancelled {
                await self.pollOnce()
                try? await Task.sleep(for: .seconds(self.intervalSeconds))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        isRunning = false
    }

    func pollOnce() async {
        guard let token = KeychainTokenStore.load(), !token.isEmpty else {
            lastError = "No token configured"
            return
        }
        let client = Life360Client(token: token)
        do {
            if circles.isEmpty {
                circles = try await client.circles()
            }
            let cid = circleID ?? circles.first?.id
            guard let cid else { lastError = "No circle"; return }
            let newMembers = try await client.members(circleID: cid)
            let now = Date()

            if let me = newMembers.first(where: { $0.lat != nil && $0.lon != nil }),
               let lat = me.lat, let lon = me.lon {
                if let prev = lastPosition, let prevTime = lastPositionTime {
                    let d = haversine(prev, (lat, lon))
                    let dt = now.timeIntervalSince(prevTime)
                    deltaMeters = d
                    if dt > 0 { impliedSpeedMph = d / dt * 2.23694 }
                }
                lastPosition = (lat, lon)
                lastPositionTime = now
            }

            members = newMembers
            lastPoll = now
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func haversine(_ a: (Double, Double), _ b: (Double, Double)) -> Double {
        let R = 6371000.0
        let p1 = a.0 * .pi / 180, p2 = b.0 * .pi / 180
        let dp = (b.0 - a.0) * .pi / 180
        let dl = (b.1 - a.1) * .pi / 180
        let x = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * R * asin(sqrt(x))
    }
}
