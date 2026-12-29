import AppKit

/// Tells the user when a newer Screensun is out (#9). See docs/updates.md.
///
/// Once a week it asks GitHub for the latest release. When that release is newer than this app and already
/// has its zip, Screensun says so once (a small window that doesn't block anything) and keeps an item at the
/// top of the menu. Both open the release page, where the user downloads the zip and replaces the app; the
/// settings stay, because they live in the app's container. **Check for Updates…** checks right away.
///
/// Nothing is installed by itself: that would need an update signing key (Sparkle), which Gad chose not to
/// set up for now (2026-12-29).
final class Updater: NSObject {
    static let shared = Updater()

    static let latestAPI = URL(string: "https://api.github.com/repos/gadots/Screensun/releases/latest")!
    static let releasesPage = URL(string: "https://github.com/gadots/Screensun/releases/latest")!

    private static let checkInterval: TimeInterval = 7 * 24 * 3600
    private enum Key {
        static let lastCheck = "lastUpdateCheck"
        static let announced = "announcedUpdateVersion"
    }

    struct Release: Equatable {
        var version: String
        var page: URL
    }

    /// A newer version that's out, offered at the top of the menu.
    private(set) var available: Release?

    private var timer: Timer?
    private var notice: NSAlert?
    private let defaults = UserDefaults.standard

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    func start() {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        // The version and the scene, so the tests can see which build runs and that it kept the user's settings.
        StatusLog.note("version \(Updater.currentVersion) (\(build)), scene \(Settings.shared.sceneID)")
        if defaults.bool(forKey: "debugCheckForUpdates") {
            // `-debugCheckForUpdates YES` checks at launch, for the automated tests.
            check(manual: false)
        } else if defaults.object(forKey: Key.lastCheck) == nil {
            // A fresh install is the newest version already: start counting the week from today.
            defaults.set(Date(), forKey: Key.lastCheck)
        } else {
            checkIfDue()
        }
        // The Mac may stay on for weeks: look again every few hours whether a week has passed.
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in self?.checkIfDue() }
    }

    /// The menu's "Check for Updates…": always answers, even when there's nothing new.
    func checkNow() {
        check(manual: true)
    }

    /// The menu's "Screensun X is available…".
    func openReleasePage() {
        NSWorkspace.shared.open(available?.page ?? Updater.releasesPage)
    }

    private func checkIfDue() {
        let last = defaults.object(forKey: Key.lastCheck) as? Date ?? .distantPast
        if Date().timeIntervalSince(last) >= Updater.checkInterval { check(manual: false) }
    }

    private func check(manual: Bool) {
        fetchLatest { [weak self] result in
            DispatchQueue.main.async { self?.handle(result, manual: manual) }
        }
    }

    private func handle(_ result: Result<Release?, Error>, manual: Bool) {
        switch result {
        case .success(let latest):
            defaults.set(Date(), forKey: Key.lastCheck)
            if let latest, Updater.isNewer(latest.version, than: Updater.currentVersion) {
                available = latest
                StatusLog.note("update available: \(latest.version)")
                if manual || defaults.string(forKey: Key.announced) != latest.version {
                    defaults.set(latest.version, forKey: Key.announced)
                    announce(latest)
                }
            } else {
                available = nil
                StatusLog.note("up to date: \(Updater.currentVersion), latest \(latest?.version ?? "without a zip yet")")
                if manual {
                    showNotice(L10n.text("Screensun is up to date"),
                               L10n.text("You have version \(Updater.currentVersion), the newest one."), download: nil)
                }
            }
        case .failure(let error):
            StatusLog.note("update check failed: \(error.localizedDescription)")
            if manual {
                showNotice(L10n.text("Couldn’t check for updates"),
                           L10n.text("Check your internet connection and try again."), download: nil)
            }
        }
    }

    private func announce(_ release: Release) {
        showNotice(L10n.text("Screensun \(release.version) is available"),
                   L10n.text("Download it from its page and replace the app in Applications. Your scene, city and other settings stay as they are."),
                   download: release.page)
    }

    /// A small window that doesn't block the app (or quitting it), unlike a modal alert.
    private func showNotice(_ title: String, _ text: String, download: URL?) {
        notice?.window.close()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        if download != nil {
            let open = alert.addButton(withTitle: L10n.text("Open Download Page"))
            open.target = self
            open.action = #selector(downloadPressed)
            let later = alert.addButton(withTitle: L10n.text("Later"))
            later.target = self
            later.action = #selector(closeNotice)
        } else {
            let ok = alert.addButton(withTitle: L10n.text("OK"))
            ok.target = self
            ok.action = #selector(closeNotice)
        }
        alert.layout()
        notice = alert
        NSApp.activate(ignoringOtherApps: true)
        alert.window.center()
        alert.window.makeKeyAndOrderFront(nil)
        StatusLog.note("notice shown: \(title)")
    }

    @objc private func downloadPressed() {
        closeNotice()
        openReleasePage()
    }

    @objc private func closeNotice() {
        notice?.window.close()
        notice = nil
    }

    // MARK: GitHub

    /// The latest published release, or nil when it has no zip yet (the zip is attached after the Mac tests).
    private func fetchLatest(_ done: @escaping (Result<Release?, Error>) -> Void) {
        // With -debugStatusLog, a latest-release.json file next to status.log stands in for GitHub (tests).
        if let fake = StatusLog.debugValue("latest-release.json") {
            done(Result { try Updater.parse(Data(fake.utf8)) })
            return
        }
        var request = URLRequest(url: Updater.latestAPI, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Screensun/\(Updater.currentVersion)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error { return done(.failure(error)) }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200, let data else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                return done(.failure(NSError(domain: "Screensun", code: code,
                                             userInfo: [NSLocalizedDescriptionKey: "GitHub answered \(code)"])))
            }
            done(Result { try Updater.parse(data) })
        }.resume()
    }

    static func parse(_ data: Data) throws -> Release? {
        struct Asset: Decodable { let name: String }
        struct Latest: Decodable {
            let tag_name: String
            let html_url: URL
            let draft: Bool?
            let prerelease: Bool?
            let assets: [Asset]
        }
        let latest = try JSONDecoder().decode(Latest.self, from: data)
        guard latest.draft != true, latest.prerelease != true,
              latest.assets.contains(where: { $0.name == "Screensun.zip" }) else { return nil }
        let version = latest.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        return Release(version: version, page: latest.html_url)
    }

    /// "1.10.0" is newer than "1.9.2"; missing parts count as 0; anything after a "-" is ignored.
    static func isNewer(_ version: String, than current: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            (s.split(separator: "-").first.map(String.init) ?? s).split(separator: ".").map { Int($0) ?? 0 }
        }
        let a = parts(version), b = parts(current)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
