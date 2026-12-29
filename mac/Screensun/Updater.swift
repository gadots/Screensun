import AppKit
import Sparkle

/// Automatic updates with Sparkle (#9). See docs/updates.md.
///
/// Releases are signed with an EdDSA key; the app checks the latest release's appcast once a week and
/// installs an update only if its signature matches the public key in Info.plist (SUPublicEDKey). That
/// works without an Apple Developer ID: Sparkle accepts an update whose code signature changed as long as
/// the EdDSA key is the same. Settings live in the app's container, which an update doesn't touch.
///
/// A build without the key (a local build, or a test build made without the key) has updates turned off.
final class Updater: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    static let shared = Updater()

    private var controller: SPUStandardUpdaterController?

    /// A version found by a scheduled check that the user hasn't looked at yet. The menu offers it.
    private(set) var pendingVersion: String?

    var isAvailable: Bool { controller != nil }

    private static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] as? String ?? "?") (\(info["CFBundleVersion"] as? String ?? "?"))"
    }

    func start() {
        // The version and the scene, so the tests can see an update kept the user's settings.
        StatusLog.note("version \(Updater.version), scene \(Settings.shared.sceneID)")
        let key = (Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        guard !key.isEmpty else {
            StatusLog.note("updates off: this build has no update key")
            return
        }
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
        do {
            try controller.updater.startUpdater()
        } catch {
            StatusLog.note("updates off: \(error.localizedDescription)")
            return
        }
        self.controller = controller
        StatusLog.note("updates on: \(controller.updater.feedURL?.absoluteString ?? "no feed")")
        if UserDefaults.standard.bool(forKey: "debugCheckForUpdates") {
            // `-debugCheckForUpdates YES` checks right away in the background, for the automated tests.
            controller.updater.checkForUpdatesInBackground()
        }
    }

    /// The menu's "Check for Updates…": Sparkle's own window shows what it finds.
    func checkForUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }

    // MARK: SPUUpdaterDelegate (lines for status.log)

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        StatusLog.note("update found: \(item.displayVersionString) (\(item.versionString))")
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        StatusLog.note("no update found")
    }

    func updater(_ updater: SPUUpdater, didDownloadUpdate item: SUAppcastItem) {
        StatusLog.note("update downloaded: \(item.versionString)")
    }

    func updater(_ updater: SPUUpdater, failedToDownloadUpdate item: SUAppcastItem, error: Error) {
        StatusLog.note("update download failed: \(error.localizedDescription)")
    }

    func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
        StatusLog.note("installing update \(item.versionString)")
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem, immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        StatusLog.note("update \(item.versionString) ready, installs on quit")
        return false
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        StatusLog.note("update stopped: \(error.localizedDescription)")
    }

    // MARK: SPUStandardUserDriverDelegate
    // Screensun lives in the menu bar, so a check that finds something while the user is busy doesn't
    // pop a window in front of them: the menu offers the update instead (Sparkle's "gentle reminders").

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        // Right after launch (or login) Sparkle's window is welcome; later, the menu says it.
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate {
            pendingVersion = update.displayVersionString
            StatusLog.note("update \(update.versionString) offered in the menu")
        }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        pendingVersion = nil
    }

    func standardUserDriverWillFinishUpdateSession() {
        pendingVersion = nil
    }
}
