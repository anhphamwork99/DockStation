import Foundation
import UserNotifications

/// Delivers native macOS notifications for service lifecycle events
///
/// Notification types:
/// - New port detected (service started)
/// - Service gone (crash or manual stop from outside app)
/// - Port conflict (same port, different PID)
///
/// Setup: Call `requestPermission()` on app launch.
/// The initial scan is silenced by ServiceListViewModel (hasCompletedInitialScan flag).
class NotificationService: NSObject, UNUserNotificationCenterDelegate {

    static let shared = NotificationService()

    private override init() {
        super.init()
    }

    // MARK: - Setup

    /// Request notification permission on app launch
    func requestPermission() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { granted, error in
            if granted {
                print("[NotificationService] Permission granted")
            } else if let error = error {
                print("[NotificationService] Permission error: \(error)")
            }
        }
    }

    // MARK: - Notify Methods

    /// New service started listening on a port
    func notifyNewPort(service: ServiceInfo) {
        let content = UNMutableNotificationContent()
        content.title = "New Service Detected"
        content.body = "\(service.friendlyName) started on :\(service.port)"
        content.sound = .default
        content.userInfo = ["port": service.port]

        deliver(content, identifier: "new-port-\(service.port)-\(UUID().uuidString.prefix(8))")
    }

    /// Service disappeared from scan (crashed or stopped externally)
    func notifyServiceGone(service: ServiceInfo) {
        let content = UNMutableNotificationContent()
        content.title = "Service Stopped"
        content.body = "\(service.friendlyName) on :\(service.port) is no longer running"
        content.sound = .default
        content.userInfo = ["port": service.port]

        deliver(content, identifier: "gone-\(service.port)-\(UUID().uuidString.prefix(8))")
    }

    /// Port conflict: same port taken by different process
    func notifyPortConflict(port: Int, oldPID: Int32, newPID: Int32) {
        let content = UNMutableNotificationContent()
        content.title = "Port Conflict"
        content.body = "Port :\(port) changed from PID \(oldPID) to PID \(newPID)"
        content.sound = .default
        content.userInfo = ["port": port]

        deliver(content, identifier: "conflict-\(port)-\(UUID().uuidString.prefix(8))")
    }

    /// One-time notice: app is running in background mode (BG-04)
    func sendBackgroundModeNotice() {
        let content = UNMutableNotificationContent()
        content.title = "DockStation is running"
        content.body = "Find DockStation in your menu bar. It runs in the background without a Dock icon."
        content.sound = .default

        deliver(content, identifier: "background-mode-notice")
    }

    // MARK: - Delegate

    /// Handle notification tap → open service in browser
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if let port = response.notification.request.content.userInfo["port"] as? Int {
            await MainActor.run {
                ProcessController.openInBrowser(port: port)
            }
        }
    }

    /// Show notifications even when app is in foreground
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        return [.banner, .sound]
    }

    // MARK: - Private

    private func deliver(_ content: UNMutableNotificationContent, identifier: String) {
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.1, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("[NotificationService] Delivery error: \(error)")
            }
        }
    }
}
