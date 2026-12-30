import AppKit
import CoreLocation
import MapKit
import SwiftUI

/// "Search City…" (#16): find any city with Apple Maps and follow its sun.
/// Only the text typed goes to Apple; the Mac's location is never sent.
final class CitySearchWindowController: NSObject, NSWindowDelegate {
    static let size = NSSize(width: 440, height: 380)

    private let choose: (Place) -> Void
    private var window: NSWindow?
    private var model: CitySearchModel?

    /// - Parameter choose: called with the city the user picked, already resolved to coordinates and time zone.
    init(choose: @escaping (Place) -> Void) {
        self.choose = choose
    }

    func show() {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        let model = CitySearchModel { [weak self] place in
            self?.choose(place)
            self?.window?.close()
        }
        let window = KeyClosingWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                                      styleMask: [.titled, .closable],
                                      backing: .buffered, defer: false)
        window.title = L10n.text("Search City")
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: CitySearchView(model: model))
        window.setContentSize(Self.size)
        window.center()
        window.delegate = self
        self.window = window
        self.model = model
        StatusLog.note("city search shown")
        // `-debugCitySearchQuery Rosario` types a city and picks the first result, for the automated tests.
        if let query = UserDefaults.standard.string(forKey: "debugCitySearchQuery") {
            model.picksFirstResult = true
            model.query = query
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        model?.cancel()
        window?.contentView = nil
        window = nil
        model = nil
    }
}

// MARK: - Model

final class CitySearchModel: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    struct Suggestion: Identifiable, Hashable {
        let id: Int
        let title: String
        let subtitle: String
    }

    @Published var query = "" { didSet { queryChanged() } }
    @Published private(set) var suggestions: [Suggestion] = []
    @Published private(set) var message: String?
    @Published private(set) var isResolving = false
    /// Pick the first result as soon as it comes (automated tests only).
    var picksFirstResult = false

    private let completer = MKLocalSearchCompleter()
    private var completions: [MKLocalSearchCompletion] = []
    private var search: MKLocalSearch?
    private let picked: (Place) -> Void

    init(picked: @escaping (Place) -> Void) {
        self.picked = picked
        super.init()
        completer.delegate = self
        // Cities come back as addresses; leave out shops, museums and the like.
        completer.resultTypes = .address
        if #available(macOS 15.0, *) {
            completer.addressFilter = MKAddressFilter(including: [.locality])
        }
    }

    func cancel() {
        completer.cancel()
        search?.cancel()
    }

    private func queryChanged() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        message = nil
        if text.count < 2 {
            completer.cancel()
            completions = []
            suggestions = []
            return
        }
        completer.queryFragment = text
    }

    // MARK: MKLocalSearchCompleterDelegate

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        completions = Array(completer.results.prefix(12))
        suggestions = completions.enumerated().map { Suggestion(id: $0.offset, title: $0.element.title, subtitle: $0.element.subtitle) }
        message = suggestions.isEmpty ? L10n.text("I couldn’t find a city with that name.") : nil
        if picksFirstResult, !suggestions.isEmpty {
            picksFirstResult = false
            pickFirst()
        }
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        suggestions = []
        if (error as? MKError)?.code == .placemarkNotFound {
            message = L10n.text("I couldn’t find a city with that name.")
        } else {
            message = L10n.text("I couldn’t search. Check your internet connection.")
            StatusLog.note("city search failed: \(error.localizedDescription)")
        }
    }

    // MARK: Choosing

    /// Return in the search field picks the first suggestion.
    func pickFirst() {
        if let first = suggestions.first { pick(first) }
    }

    func pick(_ suggestion: Suggestion) {
        guard completions.indices.contains(suggestion.id), !isResolving else { return }
        isResolving = true
        message = nil
        let search = MKLocalSearch(request: MKLocalSearch.Request(completion: completions[suggestion.id]))
        self.search = search
        search.start { [weak self] response, error in
            guard let self else { return }
            guard let item = response?.mapItems.first else {
                self.isResolving = false
                self.message = L10n.text("I couldn’t open that city. Try another one.")
                StatusLog.note("city search: no result (\(error?.localizedDescription ?? "empty"))")
                return
            }
            self.place(for: item, suggestion: suggestion) { place in
                self.isResolving = false
                guard let place else {
                    self.message = L10n.text("I couldn’t find that city’s time zone. Try another one.")
                    return
                }
                StatusLog.note("city chosen \(place.label) (\(place.timeZone))", mentionsPlace: true)
                self.picked(place)
            }
        }
    }

    /// The city's name, region, coordinates and time zone. The time zone comes from Apple Maps,
    /// or else from looking the coordinates up once more.
    private func place(for item: MKMapItem, suggestion: Suggestion, completion: @escaping (Place?) -> Void) {
        let mark = item.placemark
        let coordinate = mark.coordinate
        let name = mark.locality ?? item.name ?? suggestion.title
        let region = Self.region(of: mark, fallback: suggestion.subtitle)
        func make(_ zone: TimeZone?) -> Place? {
            guard let zone, CLLocationCoordinate2DIsValid(coordinate) else { return nil }
            return Place(name: name, latitude: Self.rounded(coordinate.latitude), longitude: Self.rounded(coordinate.longitude),
                         timeZone: zone.identifier, region: region)
        }
        if let zone = item.timeZone ?? mark.timeZone {
            completion(make(zone))
            return
        }
        CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)) { marks, _ in
            completion(make(marks?.first?.timeZone))
        }
    }

    /// "Santa Fe, Argentina": the province or state, when it isn't the city itself, and the country.
    static func region(of mark: MKPlacemark, fallback: String) -> String? {
        var parts: [String] = []
        if let area = mark.administrativeArea, area != mark.locality { parts.append(area) }
        if let country = mark.country { parts.append(country) }
        if parts.isEmpty { return fallback.isEmpty ? nil : fallback }
        return parts.joined(separator: ", ")
    }

    /// Two decimals, about 1 km, like the Mac's own location (the light doesn't need more).
    static func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
}

// MARK: - View

private struct CitySearchView: View {
    @ObservedObject var model: CitySearchModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(L10n.text("City"), text: $model.query, prompt: Text(L10n.text("Type a city, for example Rosario")))
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { model.pickFirst() }
                .accessibilityLabel(L10n.text("Search City"))

            List(model.suggestions) { suggestion in
                Button { model.pick(suggestion) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(suggestion.title)
                        if !suggestion.subtitle.isEmpty {
                            Text(suggestion.subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.isResolving)
            }
            .listStyle(.inset)

            HStack {
                if model.isResolving {
                    ProgressView().controlSize(.small)
                    Text(L10n.text("Looking up the city…"))
                } else if let message = model.message {
                    Text(message)
                } else {
                    Text(L10n.text("The search uses Apple Maps. Your location isn’t sent."))
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: CitySearchWindowController.size.width, height: CitySearchWindowController.size.height)
        .onAppear { focused = true }
    }
}
