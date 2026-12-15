import CoreLocation
import Foundation

/// Finds the Mac's approximate location a few times a day. City-level accuracy is enough for the sun.
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    var onUpdate: ((Place) -> Void)?
    var onDenied: (() -> Void)?

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var timer: Timer?
    private(set) var isRunning = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    /// macOS has not asked the user about location yet.
    var needsPermission: Bool { manager.authorizationStatus == .notDetermined }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        handle(manager.authorizationStatus)
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            self?.requestIfAllowed()
        }
    }

    func stop() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    private func requestIfAllowed() {
        handle(manager.authorizationStatus)
    }

    private func handle(_ status: CLAuthorizationStatus) {
        guard isRunning else { return }
        switch status {
        case .notDetermined:
            NSLog("Screensun: asking for location permission")
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            onDenied?()
        default:
            manager.requestLocation()
        }
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        handle(manager.authorizationStatus)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let lat = (location.coordinate.latitude * 100).rounded() / 100   // keep it coarse
        let lon = (location.coordinate.longitude * 100).rounded() / 100
        let fallback = Place(name: "Mi ubicación", latitude: lat, longitude: lon, timeZone: TimeZone.current.identifier)
        geocoder.reverseGeocodeLocation(location) { [weak self] marks, _ in
            var place = fallback
            if let mark = marks?.first {
                place.name = mark.locality ?? mark.administrativeArea ?? fallback.name
                if let zone = mark.timeZone { place.timeZone = zone.identifier }
            }
            DispatchQueue.main.async { self?.onUpdate?(place) }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        NSLog("Screensun: location failed: \(error.localizedDescription)")
    }
}
