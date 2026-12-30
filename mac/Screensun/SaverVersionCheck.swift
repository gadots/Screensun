import AppKit

/// Offers to update the installed screen saver when it's older than the one inside this app (#13).
///
/// "Install Screen Saver…" copies the `.saver` once, into ~/Library/Screen Savers. Replacing the app later
/// leaves that copy on the old version, so at launch Screensun compares the two build numbers and, if they
/// differ, asks once per app version. **Update Screen Saver** opens the bundled `.saver`, and System Settings
/// asks to replace the old one. The app is sandboxed, so it only reads those folders
/// (`temporary-exception` entitlements in project.yml) and never writes there itself.
final class SaverVersionCheck: NSObject {
    private let install: () -> Void
    private var notice: NSAlert?
    private let defaults = UserDefaults.standard
    private static let offeredKey = "saverUpdateOfferedFor"

    init(install: @escaping () -> Void) {
        self.install = install
    }

    /// The real home folder: in the sandbox NSHomeDirectory() is the app's container.
    private static var realHome: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }

    /// Where System Settings puts the screen saver: for this user, or for every user of the Mac.
    static var installedLocations: [URL] {
        [realHome.appendingPathComponent("Library/Screen Savers/Screensun.saver"),
         URL(fileURLWithPath: "/Library/Screen Savers/Screensun.saver")]
    }

    struct Version: Equatable {
        var short: String
        var build: String
        var text: String { "\(short) (\(build))" }

        init?(bundleAt url: URL) {
            guard let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist")) else { return nil }
            short = info["CFBundleShortVersionString"] as? String ?? "?"
            build = info["CFBundleVersion"] as? String ?? "?"
        }
    }

    func start() {
        guard let bundled = Bundle.main.url(forResource: "Screensun", withExtension: "saver"),
              let bundledVersion = Version(bundleAt: bundled) else {
            StatusLog.note("screen saver check: no screen saver in the app")
            return
        }
        // The first copy found is the one System Settings uses (the user's own one wins).
        guard let installed = Self.installedLocations.lazy.compactMap({ url in Version(bundleAt: url) }).first else {
            StatusLog.note("screen saver not installed")
            return
        }
        guard installed != bundledVersion else {
            StatusLog.note("screen saver up to date: \(installed.text)")
            return
        }
        StatusLog.note("screen saver out of date: installed \(installed.text), app has \(bundledVersion.text)")
        // Ask once for each version of the app; the menu's Install Screen Saver… is always there.
        guard defaults.string(forKey: Self.offeredKey) != bundledVersion.text else { return }
        defaults.set(bundledVersion.text, forKey: Self.offeredKey)
        // After the other launch windows (welcome, new version notice) have had their turn.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            self?.offer(installed: installed, bundled: bundledVersion)
        }
    }

    /// A small window that doesn't block the app, like the new version notice.
    private func offer(installed: Version, bundled: Version) {
        let alert = NSAlert()
        alert.messageText = L10n.text("Update the screen saver?")
        alert.informativeText = L10n.text("The installed Screensun screen saver is version \(installed.short), and this app has \(bundled.short). System Settings will ask to replace it.")
        let update = alert.addButton(withTitle: L10n.text("Update Screen Saver"))
        update.target = self
        update.action = #selector(updatePressed)
        let later = alert.addButton(withTitle: L10n.text("Later"))
        later.target = self
        later.action = #selector(closeNotice)
        alert.layout()
        notice = alert
        NSApp.activate(ignoringOtherApps: true)
        alert.window.center()
        alert.window.makeKeyAndOrderFront(nil)
        StatusLog.note("notice shown: \(alert.messageText)")
    }

    @objc private func updatePressed() {
        closeNotice()
        install()
    }

    @objc private func closeNotice() {
        notice?.window.close()
        notice = nil
    }
}
