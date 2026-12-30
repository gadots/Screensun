import AppKit
import SwiftUI

/// The What's new window (#49). After Screensun is updated, it shows once what changed since the version the
/// user had, and **What's New in Screensun…** in the menu opens it again. The notes are bundled in
/// `whats-new.json`, a few lines per version in English and Spanish, so the window needs no network.
///
/// A fresh install shows nothing (the welcome explains the app) and only remembers its version. An update from
/// 1.1.0 or earlier, which never remembered a version, counts as coming from before every note.
final class WhatsNewController: NSObject, NSWindowDelegate {
    /// mac/ci/whatsnew.swift finds the window by this size.
    static let size = NSSize(width: 480, height: 360)
    static let releaseNotes = URL(string: "https://github.com/gadots/Screensun/releases")!
    /// Versions shown at once after a long jump; the rest are on the release page.
    private static let maxVersions = 3
    private static let shownKey = "whatsNewShownVersion"

    struct Entry: Decodable, Identifiable {
        let version: String
        let en: [String]
        let es: [String]
        var id: String { version }
        var lines: [String] { L10n.language == "es" ? es : en }
    }

    /// Every version with notes, newest first.
    static let entries: [Entry] = {
        struct File: Decodable { let versions: [Entry] }
        guard let url = Bundle.main.url(forResource: "whats-new", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            StatusLog.note("whats new: whats-new.json is missing or broken")
            return []
        }
        return file.versions.sorted { Updater.isNewer($0.version, than: $1.version) }
    }()

    private let defaults = UserDefaults.standard
    private var window: NSWindow?

    /// This app's version. `-debugWhatsNewVersion X` stands in for it in the automated tests, whose builds
    /// are 1.0.0 outside a release.
    private var currentVersion: String {
        defaults.string(forKey: "debugWhatsNewVersion") ?? Updater.currentVersion
    }

    /// At launch: the notes of every version since the last one this Mac saw, once. `firstLaunch` is true when
    /// the welcome hasn't been seen yet.
    func showIfUpdated(firstLaunch: Bool) {
        let current = currentVersion
        var last = defaults.string(forKey: Self.shownKey)
        // `-debugWhatsNewFrom X` pretends the last version seen was X ("none": nothing remembered), for the tests.
        if let fake = defaults.string(forKey: "debugWhatsNewFrom") { last = fake == "none" ? nil : fake }
        defaults.set(current, forKey: Self.shownKey)

        if last == nil && firstLaunch {
            StatusLog.note("whats new: first launch of \(current), nothing to show")
            return
        }
        let since = last ?? "0"
        let news = Self.entries.filter {
            Updater.isNewer($0.version, than: since) && !Updater.isNewer($0.version, than: current)
        }
        guard !news.isEmpty else {
            StatusLog.note("whats new: nothing new in \(current) since \(last ?? "an older version")")
            return
        }
        show(Array(news.prefix(Self.maxVersions)))
    }

    /// The menu's "What's New in Screensun…": the notes of this version, or of the newest one before it.
    func showCurrent() {
        let current = currentVersion
        let entry = Self.entries.first { !Updater.isNewer($0.version, than: current) } ?? Self.entries.first
        guard let entry else {
            NSWorkspace.shared.open(Self.releaseNotes)
            return
        }
        show([entry])
    }

    private func show(_ news: [Entry]) {
        window?.close()
        let view = WhatsNewView(entries: news,
                                close: { [weak self] in self?.window?.close() },
                                openNotes: { NSWorkspace.shared.open(Self.releaseNotes) })
        let window = KeyClosingWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                                      styleMask: [.titled, .closable, .fullSizeContentView],
                                      backing: .buffered, defer: false)
        window.title = L10n.text("What’s New in Screensun")
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.setContentSize(Self.size)
        window.center()
        window.delegate = self
        self.window = window
        let lines = news.reduce(0) { $0 + $1.lines.count }
        StatusLog.note("whats new shown: \(news.map(\.version).joined(separator: ", ")) (\(lines) lines, \(L10n.language)): \(news.first?.lines.first ?? "")")
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}

private struct WhatsNewView: View {
    let entries: [WhatsNewController.Entry]
    let close: () -> Void
    let openNotes: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.text("What’s New in Screensun"))
                        .font(.title2.weight(.semibold))
                    if let newest = entries.first {
                        Text(L10n.text("Version \(newest.version)"))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(entries) { entry in
                        VStack(alignment: .leading, spacing: 8) {
                            // After a jump of several versions, each one gets its own heading.
                            if entries.count > 1 {
                                Text(L10n.text("Version \(entry.version)")).font(.headline)
                            }
                            ForEach(entry.lines, id: \.self) { line in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(verbatim: "•").foregroundStyle(.secondary)
                                    Text(verbatim: line).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button(L10n.text("Release Notes"), action: openNotes)
                Spacer()
                Button(L10n.text("Done"), action: close)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 34)
        .padding(.bottom, 22)
        .frame(width: WhatsNewController.size.width, height: WhatsNewController.size.height)
    }
}
