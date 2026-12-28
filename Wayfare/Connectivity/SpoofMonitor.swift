import ActivityKit
import CoreLocation
import Foundation
@preconcurrency import MapKit
import UIKit
@preconcurrency import UserNotifications
import WayfareCore
import WidgetKit

struct SpoofTrip {
    var title: String
    var arrival: Date?
    var route: [Coordinate]
}

/// Alerts, Live Activity and widget data for the running simulation.
@MainActor
final class SpoofMonitor {
    static let shared = SpoofMonitor()

    /// Set by the app; returns nil when no trip is running.
    var trip: (@MainActor () -> SpoofTrip?)?

    private let presenter = NotificationPresenter()
    private var lostPending = false
    private var mismatch = false
    private var mismatchSince: Date?
    private var lastJump = Date.distantPast
    private var lastDeadman = Date.distantPast
    private var lastPush = Date.distantPast
    private var lastReload = Date.distantPast
    private var lastRefresh = Date.distantPast
    private var lastWorking: Bool?
    private var lastTrip: String?
    private var target: CLLocation?
    private var drawn: CLLocation?
    private var address = ""

    private init() {
        UNUserNotificationCenter.current().delegate = presenter
    }

    /// A coordinate was accepted by the location service.
    func sent(latitude: Double, longitude: Double) {
        if lastWorking == nil {
            Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
        }
        let here = CLLocation(latitude: latitude, longitude: longitude)
        if target.map({ here.distance(from: $0) > 500 }) ?? true {
            lastJump = Date()
            mismatch = false
            mismatchSince = nil
        }
        target = here
        if !mismatch {
            cancel("lost")
            lostPending = false
        }
        if -lastDeadman.timeIntervalSinceNow > 10 {
            lastDeadman = Date()
            notify("stalled", "Spoofing has stopped updating. Open wayfare.", after: 60)
        }
        publish(working: !mismatch)
    }

    /// The connection or a send failed. A quick reconnect cancels the alert.
    func failed() {
        if !lostPending {
            lostPending = true
            notify("lost", "Spoofing isn’t working: the connection was lost. Open wayfare.", after: 10)
        }
        publish(working: false)
    }

    /// Only two far-off readings at least 15 s apart count as a failure.
    func reported(latitude: Double, longitude: Double, accuracy: Double) {
        guard let target, accuracy >= 0, -lastJump.timeIntervalSinceNow > 10 else { return }
        let meters = CLLocation(latitude: latitude, longitude: longitude).distance(from: target)
        guard meters > max(1000, accuracy * 3) else {
            mismatch = false
            mismatchSince = nil
            return
        }
        guard let since = mismatchSince else {
            mismatchSince = Date()
            return
        }
        if -since.timeIntervalSinceNow >= 15, !mismatch {
            mismatch = true
            lostPending = true
            notify("lost", "Spoofing isn’t working: iOS is reporting a different location.", after: nil)
            publish(working: false)
        }
    }

    func stopped() {
        cancel("lost")
        cancel("stalled")
        lostPending = false
        mismatch = false
        mismatchSince = nil
        lastDeadman = .distantPast
        lastRefresh = .distantPast
        lastWorking = nil
        lastTrip = nil
        target = nil
        drawn = nil
        address = ""
        SpoofStore.save(SpoofSnapshot(simulating: false, working: false, place: "", updated: Date()))
        WidgetCenter.shared.reloadAllTimelines()
        Task { await Self.endActivities() }
    }

    private func publish(working: Bool) {
        let info = trip?()
        let tripChanged = info?.title != lastTrip
        let changed = working != lastWorking || tripChanged
        lastWorking = working
        lastTrip = info?.title
        guard let here = target else { return }
        let moved = drawn.map { here.distance(from: $0) } ?? .greatestFiniteMagnitude
        let waited = -lastRefresh.timeIntervalSinceNow > 20

        if tripChanged || moved > 1000 || (waited && (moved > 50 || address.isEmpty)) {
            if moved > 1000 { address = "" }
            drawn = here
            lastRefresh = Date()
            push(reload: true)
            Task { await refresh(here, route: info?.route ?? []) }
        } else if changed || -lastPush.timeIntervalSinceNow > 30 {
            push(reload: changed)
        }
    }

    private func refresh(_ here: CLLocation, route: [Coordinate]) async {
        let c = here.coordinate
        let found = await Geocoding.describe(Coordinate(latitude: c.latitude, longitude: c.longitude))
        guard drawn === here else { return }
        if let text = found.address { address = text }
        await Self.drawMaps(latitude: c.latitude, longitude: c.longitude, route: route)
        guard drawn === here else { return }
        push(reload: true)
    }

    private func push(reload: Bool) {
        guard let working = lastWorking else { return }
        lastPush = Date()
        let info = trip?()
        let place = address.isEmpty ? "Finding address…" : address
        SpoofStore.save(SpoofSnapshot(simulating: true, working: working, place: place, updated: Date(),
                                      trip: info?.title, arrival: info?.arrival))
        if reload || -lastReload.timeIntervalSinceNow > 120 {
            lastReload = Date()
            WidgetCenter.shared.reloadAllTimelines()
        }
        let state = SpoofAttributes.ContentState(working: working, place: place, updated: Date(),
                                                 trip: info?.title, arrival: info?.arrival)
        Task { await Self.updateActivity(state) }
    }

    private func notify(_ id: String, _ body: String, after: TimeInterval?) {
        let content = UNMutableNotificationContent()
        content.title = "wayfare"
        content.body = body
        content.sound = .default
        let trigger = after.map { UNTimeIntervalNotificationTrigger(timeInterval: $0, repeats: false) }
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: id, content: content, trigger: trigger), withCompletionHandler: nil)
    }

    private func cancel(_ id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    private nonisolated static func updateActivity(_ state: SpoofAttributes.ContentState) async {
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(120))
        if let activity = Activity<SpoofAttributes>.activities.first(where: { $0.activityState == .active || $0.activityState == .stale }) {
            await activity.update(content)
        } else {
            _ = try? Activity.request(attributes: SpoofAttributes(), content: content)
        }
    }

    private nonisolated static func endActivities() async {
        for activity in Activity<SpoofAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private nonisolated static func drawMaps(latitude: Double, longitude: Double, route: [Coordinate]) async {
        guard let folder = SpoofStore.folder else { return }
        let center = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let span: Double = route.isEmpty ? 600 : 1500
        for (name, size) in [("map.jpg", CGSize(width: 360, height: 360)), ("activity.jpg", CGSize(width: 340, height: 80))] {
            let options = MKMapSnapshotter.Options()
            options.region = MKCoordinateRegion(center: center, latitudinalMeters: span, longitudinalMeters: span)
            options.size = size
            guard let result = try? await MKMapSnapshotter(options: options).start() else { continue }
            let image = UIGraphicsImageRenderer(size: size).image { _ in
                result.image.draw(at: .zero)
                if route.count > 1 {
                    let line = UIBezierPath()
                    for (index, stop) in route.enumerated() {
                        let point = result.point(for: CLLocationCoordinate2D(latitude: stop.latitude, longitude: stop.longitude))
                        if index == 0 { line.move(to: point) } else { line.addLine(to: point) }
                    }
                    line.lineWidth = 6
                    line.lineCapStyle = .round
                    line.lineJoinStyle = .round
                    UIColor.systemBlue.setStroke()
                    line.stroke()
                }
                let p = result.point(for: center)
                let dot = UIBezierPath(ovalIn: CGRect(x: p.x - 8, y: p.y - 8, width: 16, height: 16))
                UIColor.systemBlue.setFill()
                dot.fill()
                UIColor.white.setStroke()
                dot.lineWidth = 3
                dot.stroke()
            }
            try? image.jpegData(compressionQuality: 0.8)?.write(
                to: folder.appendingPathComponent(name), options: [.atomic, .noFileProtection])
        }
    }
}

/// Shows the alerts even while wayfare is on screen.
private final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }
}
