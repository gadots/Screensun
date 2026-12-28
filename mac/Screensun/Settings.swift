import Foundation

/// User choices, stored in UserDefaults. Posts `Settings.didChange` after every change.
final class Settings {
    static let shared = Settings()
    static let didChange = Notification.Name("ScreensunSettingsDidChange")

    private let defaults = UserDefaults.standard

    private init() {
        defaults.register(defaults: [
            Key.scene: Catalog.defaultSceneID,
            Key.automaticLocation: true,
            Key.paused: false,
            // Off until the user opts in: it replaces their desktop picture (#5).
            Key.lockScreen: false,
            Key.hasSeenWelcome: false,
        ])
    }

    private enum Key {
        static let scene = "scene"
        static let automaticLocation = "automaticLocation"
        static let manualPlace = "manualPlace"
        static let lastKnownPlace = "lastKnownPlace"
        static let paused = "paused"
        static let lockScreen = "lockScreen"
        static let originalWallpapers = "originalWallpapers"
        static let hasSeenWelcome = "hasSeenWelcome"
        static let recentPlaces = "recentPlaces"
    }

    var sceneID: String {
        get { defaults.string(forKey: Key.scene) ?? Catalog.defaultSceneID }
        set { defaults.set(newValue, forKey: Key.scene); changed() }
    }

    /// Follow the Mac's location instead of a city chosen by hand.
    var usesAutomaticLocation: Bool {
        get { defaults.bool(forKey: Key.automaticLocation) }
        set { defaults.set(newValue, forKey: Key.automaticLocation); changed() }
    }

    var manualPlace: Place? {
        get { decode(Place.self, Key.manualPlace).map(Catalog.listed) }
        set { encode(newValue, Key.manualPlace); changed() }
    }

    /// The last location reported by Core Location.
    var lastKnownPlace: Place? {
        get { decode(Place.self, Key.lastKnownPlace) }
        set { encode(newValue, Key.lastKnownPlace); changed() }
    }

    var isPaused: Bool {
        get { defaults.bool(forKey: Key.paused) }
        set { defaults.set(newValue, forKey: Key.paused); changed() }
    }

    /// Keep a still of the scene as the system wallpaper, which macOS also shows on the lock screen.
    var updatesLockScreen: Bool {
        get { defaults.bool(forKey: Key.lockScreen) }
        set { defaults.set(newValue, forKey: Key.lockScreen); changed() }
    }

    /// The wallpaper each display had before Screensun replaced it, keyed by display id.
    var originalWallpapers: [String: String] {
        get { defaults.dictionary(forKey: Key.originalWallpapers) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: Key.originalWallpapers) }
    }

    /// Cities found by search and chosen, newest first (#16).
    var recentPlaces: [Place] {
        get { decode([Place].self, Key.recentPlaces) ?? [] }
        set { encode(Array(newValue.prefix(Settings.maxRecentPlaces)), Key.recentPlaces); changed() }
    }
    static let maxRecentPlaces = 5

    /// Put a city at the top of the recent ones. The listed cities are always in the menu, so they're left out.
    func remember(_ place: Place) {
        guard !Catalog.places.contains(place) else { return }
        recentPlaces = [place] + recentPlaces.filter { !$0.isSameCity(as: place) }
    }

    /// The welcome window was shown and closed once (#7).
    var hasSeenWelcome: Bool {
        get { defaults.bool(forKey: Key.hasSeenWelcome) }
        set { defaults.set(newValue, forKey: Key.hasSeenWelcome) }
    }

    /// Not saved: whether macOS lets Screensun read the location right now (#12).
    var locationAccess: LocationAccess = .notAsked {
        didSet { if locationAccess != oldValue { changed() } }
    }

    enum PlaceSource { case location, chosen, timeZone }

    /// The place the light follows and where it came from. A location macOS no longer
    /// lets us read is not used: the city chosen before, or the time zone's city, is.
    var currentPlace: (place: Place, source: PlaceSource) {
        if usesAutomaticLocation, locationAccess != .denied, let known = lastKnownPlace { return (known, .location) }
        if let manualPlace { return (manualPlace, .chosen) }
        return (Catalog.place(forTimeZone: Settings.timeZone), .timeZone)
    }

    var effectivePlace: Place { currentPlace.place }

    /// The Mac's time zone. `-debugTimeZone America/Argentina/Cordoba` fakes it, for the automated tests (#12).
    static var timeZone: TimeZone {
        UserDefaults.standard.string(forKey: "debugTimeZone").flatMap { TimeZone(identifier: $0) } ?? .current
    }

    /// Automatic location is on but macOS doesn't allow it.
    var locationNeedsPermission: Bool { usesAutomaticLocation && locationAccess == .denied }

    private func changed() {
        NotificationCenter.default.post(name: Settings.didChange, object: self)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func encode<T: Encodable>(_ value: T?, _ key: String) {
        if let value, let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}
