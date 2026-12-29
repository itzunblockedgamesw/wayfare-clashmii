import Foundation
import Observation
import WayfareCore

/// Manual movement controller using the same geodesic coordinate model as route playback.
/// It is intended for controlled testing of the device's location simulation.
@MainActor
@Observable
final class JoystickController {
    private(set) var isRunning = false
    private(set) var position: Coordinate?
    private(set) var heading: Double = 0
    private(set) var speedKmh: Double = 0
    var maximumSpeedKmh: Double = 25
    @ObservationIgnored private var inputX = 0.0
    @ObservationIgnored private var inputY = 0.0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored var onPosition: ((Coordinate) -> Void)?

    func start(at coordinate: Coordinate) {
        guard coordinate.isValid else { return }
        stop()
        position = coordinate
        isRunning = true
        task = Task { [weak self] in
            let clock = ContinuousClock()
            var previous = clock.now
            while !Task.isCancelled {
                try? await clock.sleep(for: .milliseconds(250))
                guard let self, !Task.isCancelled, let current = self.position else { return }
                let now = clock.now
                let components = (now - previous).components
                let dt = min(0.5, max(0, Double(components.seconds) + Double(components.attoseconds) / 1e18))
                previous = now
                let magnitude = min(1, hypot(self.inputX, self.inputY))
                let target = self.maximumSpeedKmh * magnitude
                let change = max(1.0, self.maximumSpeedKmh * 0.18) * dt
                if self.speedKmh < target { self.speedKmh = min(target, self.speedKmh + change) }
                else { self.speedKmh = max(target, self.speedKmh - change) }
                if magnitude > 0.05 {
                    self.heading = Geodesy.normalizeDegrees(atan2(self.inputX, -self.inputY) * 180 / .pi)
                }
                if self.speedKmh > 0.05 {
                    let next = Geodesy.destination(from: current, bearing: self.heading, distance: self.speedKmh / 3.6 * dt)
                    self.position = next
                    self.onPosition?(next)
                }
            }
        }
    }

    func setInput(x: Double, y: Double) {
        inputX = min(1, max(-1, x))
        inputY = min(1, max(-1, y))
    }

    func stop() {
        task?.cancel()
        task = nil
        inputX = 0
        inputY = 0
        speedKmh = 0
        isRunning = false
    }
}
