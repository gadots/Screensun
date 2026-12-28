import Foundation

/// A light scene. The ids must match the scene ids in web/index.html.
struct SceneInfo: Hashable {
    let id: String
    /// The English name, which is also the key of its translation (#19).
    let name: String
    /// The name in the Mac's language, for menus and windows.
    var displayName: String { L10n.name(name) }
}

/// A place on Earth the light follows.
struct Place: Codable, Equatable {
    /// The English name for a listed city (the key of its translation), or the name macOS gave a location.
    var name: String
    var latitude: Double
    var longitude: Double
    var timeZone: String
    /// The name in the Mac's language, for menus, windows and the web page (#19).
    var displayName: String { L10n.name(name) }

    /// Region and country of a city found by search ("Santa Fe, Argentina"), to tell apart cities with the
    /// same name (#16). Nil for the listed cities and the Mac's location.
    var region: String? = nil

    /// The name in the Mac's language with its region, for menus and lists.
    var label: String { region.map { "\(displayName), \($0)" } ?? displayName }
}

enum Catalog {
    static let scenes: [SceneInfo] = [
        SceneInfo(id: "limonero", name: "Lemon Tree"),
        SceneInfo(id: "arco", name: "Arch"),
        SceneInfo(id: "persiana", name: "Blinds"),
        SceneInfo(id: "follaje", name: "Leaves"),
        SceneInfo(id: "agua", name: "Water"),
        SceneInfo(id: "lluvia", name: "Rain"),
        SceneInfo(id: "prisma", name: "Prism"),
    ]
    static let defaultSceneID = "arco"

    /// Same city list as the web page, for choosing a place by hand.
    static let places: [Place] = [
        Place(name: "Buenos Aires", latitude: -34.60, longitude: -58.38, timeZone: "America/Argentina/Buenos_Aires"),
        Place(name: "Montevideo", latitude: -34.90, longitude: -56.16, timeZone: "America/Montevideo"),
        Place(name: "Santiago", latitude: -33.45, longitude: -70.67, timeZone: "America/Santiago"),
        Place(name: "Lima", latitude: -12.05, longitude: -77.04, timeZone: "America/Lima"),
        Place(name: "Bogotá", latitude: 4.71, longitude: -74.07, timeZone: "America/Bogota"),
        Place(name: "Mexico City", latitude: 19.43, longitude: -99.13, timeZone: "America/Mexico_City"),
        Place(name: "Madrid", latitude: 40.42, longitude: -3.70, timeZone: "Europe/Madrid"),
        Place(name: "Barcelona", latitude: 41.39, longitude: 2.17, timeZone: "Europe/Madrid"),
        Place(name: "London", latitude: 51.51, longitude: -0.13, timeZone: "Europe/London"),
        Place(name: "New York", latitude: 40.71, longitude: -74.01, timeZone: "America/New_York"),
        Place(name: "Tokyo", latitude: 35.68, longitude: 139.69, timeZone: "Asia/Tokyo"),
        Place(name: "Sydney", latitude: -33.87, longitude: 151.21, timeZone: "Australia/Sydney"),
    ]

    /// The listed city for a time zone: the same zone, or else one with the same UTC offset right now,
    /// or else the first city. Used when the real location isn't known (#12).
    static func place(forTimeZone zone: TimeZone, at date: Date = Date()) -> Place {
        let offset = zone.secondsFromGMT(for: date)
        return places.first { $0.timeZone == zone.identifier }
            ?? places.first { TimeZone(identifier: $0.timeZone)?.secondsFromGMT(for: date) == offset }
            ?? places[0]
    }

    /// The listed city at the same spot, so a city saved by an older version (with its Spanish name,
    /// before #19) still matches the list. Anything else comes back as it is.
    static func listed(_ place: Place) -> Place {
        places.first { abs($0.latitude - place.latitude) < 0.005 && abs($0.longitude - place.longitude) < 0.005 } ?? place
    }

    static func scene(id: String) -> SceneInfo {
        scenes.first { $0.id == id } ?? scenes.first { $0.id == defaultSceneID }!
    }
}

extension Place {
    /// Two searches for the same city can give slightly different coordinates.
    func isSameCity(as other: Place) -> Bool {
        name == other.name && region == other.region
            && abs(latitude - other.latitude) < 0.05 && abs(longitude - other.longitude) < 0.05
    }
}
