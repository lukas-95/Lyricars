import CoreLocation

/// Lets the Live Activity keep updating while another app is open.
///
/// iOS can refuse Live Activity updates from an app that runs in the background only because it
/// plays audio. Using location during a session gives the app a second reason to run.
/// Every position is ignored: none is read, saved or sent.
final class BackgroundLocationKeeper: NSObject, CLLocationManagerDelegate {
    /// Called on the main thread with `true` when the user has refused location access.
    var onRefusalChange: ((Bool) -> Void)?

    private let manager = CLLocationManager()
    private var isWanted = false

    override init() {
        super.init()
        manager.delegate = self
        // The position does not matter. This is not set rougher because iOS may then suspend the app.
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.pausesLocationUpdatesAutomatically = false
    }

    /// Call while the app is open: iOS does not let it begin from the background.
    func start() {
        isWanted = true
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            apply(manager.authorizationStatus)
        }
    }

    func stop() {
        isWanted = false
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard isWanted else { return }
        apply(manager.authorizationStatus)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {}

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    private func apply(_ status: CLAuthorizationStatus) {
        switch status {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.allowsBackgroundLocationUpdates = true
            manager.showsBackgroundLocationIndicator = true
            manager.startUpdatingLocation()
            onRefusalChange?(false)
        case .denied, .restricted:
            onRefusalChange?(true)
        case .notDetermined:
            break
        @unknown default:
            break
        }
    }
}
