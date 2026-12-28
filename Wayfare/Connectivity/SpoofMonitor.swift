import ActivityKit
import CoreLocation
import Foundation
@preconcurrency import MapKit
import UIKit
@preconcurrency import UserNotifications
import WidgetKit

/// Alerts, Live Activity and widget data for the running simulation. Adds no in-app UI.
@MainActor
final class SpoofMonitor {
    static let shared = SpoofMonitor()

    private let presenter = NotificationPresenter()
    private var lostPending = false
    private var lastDeadman = Date.distantPast
    private var lastPublish = Date.distantPast
    private var lastWorking: Bool?
    private var mismatchSince: Date?
    private var latitude = 0.0
    private var longitude = 0.0

    private init() {
        UNUserNotificationCenter.current().delegate = presenter
    }

    /// A coordinate was accepted by the location service.
    func sent(latitude: Double, longitude: Double) {
        if lastWorking == nil {
            Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
        }
        self.latitude = latitude
        self.longitude = longitude
        if mismatchSince == nil {
            cancel("lost")
            lostPending = false
        }
        // Fires if iOS suspends or ends the app, because nothing pushes it back.
        if -lastDeadman.timeIntervalSinceNow > 10 {
            lastDeadman = Date()
            notify("stalled", "Spoofing has stopped updating. Open wayfare.", after: 60)
        }
        publish(working: mismatchSince == nil)
    }

    /// The connection or a send failed while simulating. A quick reconnect cancels the alert.
    func failed() {
        if !lostPending {
            lostPending = true
            notify("lost", "Spoofing isn’t working: the connection was lost. Open wayfare.", after: 10)
        }
        publish(working: false)
    }

    /// What iOS reports while simulating. Far from the sent point for 15 s means it isn't applied.
    func reported(latitude lat: Double, longitude lon: Double, accuracy: Double) {
        guard lastWorking != nil, accuracy >= 0 else { return }
        let meters = CLLocation(latitude: lat, longitude: lon)
            .distance(from: CLLocation(latitude: latitude, longitude: longitude))
        guard meters > max(1000, accuracy * 3) else {
            mismatchSince = nil
            return
        }
        guard let since = mismatchSince else {
            mismatchSince = Date()
            return
        }
        if -since.timeIntervalSinceNow > 15, !lostPending {
            lostPending = true
            notify("lost", "Spoofing isn’t working: iOS is reporting a different location.", after: nil)
            publish(working: false)
        }
    }

    func stopped() {
        cancel("lost")
        cancel("stalled")
        lostPending = false
        lastDeadman = .distantPast
        lastWorking = nil
        mismatchSince = nil
        SpoofStore.save(SpoofSnapshot(simulating: false, working: false, place: "", updated: Date()))
        WidgetCenter.shared.reloadAllTimelines()
        Task { await Self.endActivities() }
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

    private func publish(working: Bool) {
        let changed = working != lastWorking
        lastWorking = working
        guard changed || -lastPublish.timeIntervalSinceNow > 30 else { return }
        lastPublish = Date()
        let place = String(format: "%.4f, %.4f", latitude, longitude)
        let state = SpoofAttributes.ContentState(working: working, place: place, updated: Date())
        SpoofStore.save(SpoofSnapshot(simulating: true, working: working, place: place, updated: Date()))
        WidgetCenter.shared.reloadAllTimelines()
        Task { await Self.updateActivity(state) }
        let (lat, lon) = (latitude, longitude)
        Task { await Self.drawMap(latitude: lat, longitude: lon) }
    }

    private nonisolated static func updateActivity(_ state: SpoofAttributes.ContentState) async {
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(120))
        if let activity = Activity<SpoofAttributes>.activities.first(where: { $0.activityState == .active || $0.activityState == .stale }) {
            await activity.update(content)
        } else {
            // iOS only allows starting one while the app is on screen.
            _ = try? Activity.request(attributes: SpoofAttributes(), content: content)
        }
    }

    private nonisolated static func endActivities() async {
        for activity in Activity<SpoofAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private nonisolated static func drawMap(latitude: Double, longitude: Double) async {
        guard let url = SpoofStore.mapURL else { return }
        let center = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: center, latitudinalMeters: 900, longitudinalMeters: 900)
        options.size = CGSize(width: 360, height: 360)
        guard let result = try? await MKMapSnapshotter(options: options).start() else { return }
        let image = UIGraphicsImageRenderer(size: options.size).image { _ in
            result.image.draw(at: .zero)
            let p = result.point(for: center)
            UIColor.systemBlue.setFill()
            UIBezierPath(ovalIn: CGRect(x: p.x - 8, y: p.y - 8, width: 16, height: 16)).fill()
        }
        try? image.jpegData(compressionQuality: 0.8)?.write(to: url, options: [.atomic, .noFileProtection])
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Shows the alerts even while wayfare is on screen.
private final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound])
    }
}
