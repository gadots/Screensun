import CoreLocation
import Foundation

/// Whether macOS lets Screensun read the Mac's location.
enum LocationAccess: String {
    case notAsked, allowed, denied
}

/// Finds the Mac's approximate location a few times a day. City-level accuracy is enough for the sun.
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    var onUpdate: ((Place) -> Void)?
    var onAccessChange: ((LocationAccess) -> Void)?

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var timer: Timer?
    private(set) var isRunning = false
    private(set) var access: LocationAccess = .notAsked

    /// `-debugLocationAccess denied|allowed` fakes the permission for the automated tests (#12).
    /// A `location-access` file next to status.log changes it while the app runs.
    private let fakeAccess = UserDefaults.standard.string(forKey: "debugLocationAccess")

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    /// macOS has not asked the user about location yet.
    var needsPermission: Bool { currentAccess() == .notAsked }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    func stop() {
        isRunning = false
        timer?.invalidate()
        timer = nil
    }

    /// Look at the permission again (it can change in System Settings while the app runs),
    /// and ask for the location when it is allowed.
    func refresh() {
        let now = currentAccess()
        if now != access {
            access = now
            onAccessChange?(now)
        }
        guard isRunning else { return }
        switch now {
        case .notAsked:
            guard fakeAccess == nil else { return }
            NSLog("Screensun: asking for location permission")
            manager.requestWhenInUseAuthorization()
        case .denied:
            // Keep running: granting it later in System Settings calls back here, no restart needed.
            break
        case .allowed:
            if fakeAccess != nil {
                onUpdate?(Place(name: "Córdoba", latitude: -31.42, longitude: -64.18, timeZone: "America/Argentina/Cordoba"))
            } else {
                manager.requestLocation()
            }
        }
    }

    private func currentAccess() -> LocationAccess {
        if let fakeAccess {
            return LocationAccess(rawValue: StatusLog.debugValue("location-access") ?? fakeAccess) ?? .denied
        }
        switch manager.authorizationStatus {
        case .notDetermined: return .notAsked
        case .denied, .restricted: return .denied
        default: return .allowed
        }
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        refresh()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let lat = (location.coordinate.latitude * 100).rounded() / 100   // keep it coarse
        let lon = (location.coordinate.longitude * 100).rounded() / 100
        let fallback = Place(name: L10n.text("My Location"), latitude: lat, longitude: lon, timeZone: TimeZone.current.identifier)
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
