import Foundation

/// A light scene. The ids must match the scene ids in web/index.html.
struct SceneInfo: Hashable {
    let id: String
    let name: String
}

/// A place on Earth the light follows.
struct Place: Codable, Equatable {
    var name: String
    var latitude: Double
    var longitude: Double
    var timeZone: String
    /// Region and country of a city found by search ("Santa Fe, Argentina"), to tell apart cities with the
    /// same name (#16). Nil for the listed cities and the Mac's location.
    var region: String? = nil

    /// The name with its region, for menus and lists.
    var label: String { region.map { "\(name), \($0)" } ?? name }
}

enum Catalog {
    static let scenes: [SceneInfo] = [
        SceneInfo(id: "limonero", name: "Limonero"),
        SceneInfo(id: "arco", name: "Arco"),
        SceneInfo(id: "persiana", name: "Persiana"),
        SceneInfo(id: "follaje", name: "Follaje"),
        SceneInfo(id: "agua", name: "Agua"),
        SceneInfo(id: "lluvia", name: "Lluvia"),
        SceneInfo(id: "prisma", name: "Prisma"),
    ]
    static let defaultSceneID = "arco"

    /// Same city list as the web page, for choosing a place by hand.
    static let places: [Place] = [
        Place(name: "Buenos Aires", latitude: -34.60, longitude: -58.38, timeZone: "America/Argentina/Buenos_Aires"),
        Place(name: "Montevideo", latitude: -34.90, longitude: -56.16, timeZone: "America/Montevideo"),
        Place(name: "Santiago", latitude: -33.45, longitude: -70.67, timeZone: "America/Santiago"),
        Place(name: "Lima", latitude: -12.05, longitude: -77.04, timeZone: "America/Lima"),
        Place(name: "Bogotá", latitude: 4.71, longitude: -74.07, timeZone: "America/Bogota"),
        Place(name: "Ciudad de México", latitude: 19.43, longitude: -99.13, timeZone: "America/Mexico_City"),
        Place(name: "Madrid", latitude: 40.42, longitude: -3.70, timeZone: "Europe/Madrid"),
        Place(name: "Barcelona", latitude: 41.39, longitude: 2.17, timeZone: "Europe/Madrid"),
        Place(name: "Londres", latitude: 51.51, longitude: -0.13, timeZone: "Europe/London"),
        Place(name: "Nueva York", latitude: 40.71, longitude: -74.01, timeZone: "America/New_York"),
        Place(name: "Tokio", latitude: 35.68, longitude: 139.69, timeZone: "Asia/Tokyo"),
        Place(name: "Sídney", latitude: -33.87, longitude: 151.21, timeZone: "Australia/Sydney"),
    ]

    /// The listed city for a time zone: the same zone, or else one with the same UTC offset right now,
    /// or else the first city. Used when the real location isn't known (#12).
    static func place(forTimeZone zone: TimeZone, at date: Date = Date()) -> Place {
        let offset = zone.secondsFromGMT(for: date)
        return places.first { $0.timeZone == zone.identifier }
            ?? places.first { TimeZone(identifier: $0.timeZone)?.secondsFromGMT(for: date) == offset }
            ?? places[0]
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
