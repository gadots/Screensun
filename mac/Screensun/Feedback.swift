import AppKit
import SwiftUI

/// "Send Feedback…" (#50): a short note for whoever makes Screensun. It becomes a new issue on GitHub,
/// filled in, that the user reads, can change and submits there. Screensun sends nothing itself: the text
/// only goes to the browser, and reaches GitHub only if the user submits it.
final class FeedbackWindowController: NSObject, NSWindowDelegate {
    static let size = NSSize(width: 520, height: 600)

    private let settings: Settings
    private let facts: () -> FeedbackDiagnostics.Facts
    private var window: NSWindow?
    private var model: FeedbackModel?

    /// - Parameter facts: what the app is doing right now (renderer, frame rate, power), read when the window opens.
    init(settings: Settings, facts: @escaping () -> FeedbackDiagnostics.Facts) {
        self.settings = settings
        self.facts = facts
    }

    func show() {
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }
        let diagnostics = FeedbackDiagnostics.text(settings: settings, facts: facts(), log: StatusLog.recentLines)
        let model = FeedbackModel(diagnostics: diagnostics)
        let window = KeyClosingWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                                      styleMask: [.titled, .closable],
                                      backing: .buffered, defer: false)
        window.title = L10n.text("Send Feedback")
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: FeedbackView(model: model))
        window.setContentSize(Self.size)
        window.center()
        window.delegate = self
        self.window = window
        self.model = model
        StatusLog.note("feedback shown")
        // `-debugFeedbackText "…"` types a note, and with `-debugStatusLog YES` the issue's text and link are
        // written next to status.log, for the automated tests. Nothing is opened.
        if let text = UserDefaults.standard.string(forKey: "debugFeedbackText") {
            model.text = text
        }
        StatusLog.writeDebugFile("feedback.txt", model.issue.body)
        StatusLog.writeDebugFile("feedback-url.txt", model.issue.url.absoluteString)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
        model = nil
    }
}

// MARK: - Model

final class FeedbackModel: ObservableObject {
    enum Kind: String, CaseIterable, Identifiable {
        case problem, idea, praise
        var id: String { rawValue }

        var label: String {
            switch self {
            case .problem: return L10n.text("Something’s wrong")
            case .idea: return L10n.text("An idea")
            case .praise: return L10n.text("I like it")
            }
        }

        var question: String {
            switch self {
            case .problem: return L10n.text("What happened, and what did you expect?")
            case .idea: return L10n.text("What would you like Screensun to do?")
            case .praise: return L10n.text("What do you like about it?")
            }
        }

        /// For the issue on GitHub, which is in English.
        var issueName: String {
            switch self {
            case .problem: return "Problem"
            case .idea: return "Idea"
            case .praise: return "Praise"
            }
        }
    }

    /// Diagnostics go with a problem; for an idea or praise the user can still add them.
    @Published var kind: Kind = .problem { didSet { if kind != oldValue { attachDiagnostics = kind == .problem } } }
    @Published var text = ""
    @Published var attachDiagnostics = true
    @Published private(set) var message: String?

    let diagnostics: String

    init(diagnostics: String) {
        self.diagnostics = diagnostics
    }

    var issue: FeedbackIssue {
        FeedbackIssue(kind: kind.issueName, text: text, diagnostics: attachDiagnostics ? diagnostics : nil,
                      version: Updater.currentVersion)
    }

    var canSend: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Opens the filled-in issue in the browser. The user submits it there.
    func openOnGitHub() {
        let issue = self.issue
        if issue.isShortened {
            copy(issue.fullBody)
            message = L10n.text("Your text is too long for the link, so the whole of it is on the clipboard. Paste it into the issue.")
        } else {
            message = L10n.text("The issue is open in your browser. Read it and submit it there.")
        }
        StatusLog.note("feedback opened on GitHub (\(kind.rawValue), diagnostics \(attachDiagnostics ? "on" : "off"))")
        NSWorkspace.shared.open(issue.url)
    }

    func copyText() {
        copy(issue.fullBody)
        message = L10n.text("Copied. You can paste it into a new issue at github.com/gadots/Screensun/issues.")
    }

    private func copy(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
}

/// The new issue on GitHub, as a link that fills in its title and text.
struct FeedbackIssue {
    static let newIssue = "https://github.com/gadots/Screensun/issues/new"
    /// Browsers and GitHub take links of about 8,000 characters.
    static let maxLength = 7_500

    let title: String
    let fullBody: String
    let body: String
    let url: URL
    /// The text didn't fit in the link and was cut.
    let isShortened: Bool

    init(kind: String, text: String, diagnostics: String?, version: String) {
        let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstLine = note.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let summary = firstLine.count > 60 ? String(firstLine.prefix(59)) + "…" : firstLine
        let title = "Screensun \(version): \(kind)" + (summary.isEmpty ? "" : ": \(summary)")
        self.title = title

        func makeBody(_ note: String, _ diagnostics: String?) -> String {
            var body = "**\(kind)**\n\n\(note)\n"
            if let diagnostics {
                body += "\n### Diagnostics\n\n```\n\(diagnostics)\n```\n"
            }
            return body + "\n_Written in Screensun’s Send Feedback window._\n"
        }
        let fullBody = makeBody(note, diagnostics)
        self.fullBody = fullBody

        // If the link is too long, drop the oldest log lines first, then cut the note.
        var lines = diagnostics.map { $0.components(separatedBy: "\n") }
        var cutNote = note
        var current = fullBody
        var link = Self.link(title: title, body: current)
        while link.absoluteString.count > Self.maxLength {
            if var all = lines, let start = all.firstIndex(of: FeedbackDiagnostics.logHeading),
               start + 1 < all.count {
                all.remove(at: start + 1)
                lines = all
                current = makeBody(cutNote, all.joined(separator: "\n"))
            } else if cutNote.count > 200 {
                cutNote = String(cutNote.prefix(cutNote.count * 3 / 4)) + "…\n\n(The rest is on the clipboard.)"
                current = makeBody(cutNote, lines?.joined(separator: "\n"))
            } else {
                break
            }
            link = Self.link(title: title, body: current)
        }
        self.body = current
        url = link
        isShortened = cutNote != note
    }

    private static func link(title: String, body: String) -> URL {
        var parts = URLComponents(string: newIssue)!
        parts.queryItems = [URLQueryItem(name: "title", value: title), URLQueryItem(name: "body", value: body)]
        // URLComponents leaves "+" as it is, which GitHub would read as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url!
    }
}

// MARK: - Diagnostics

/// What goes with a report, in English for whoever reads it. Never the place's name, its coordinates,
/// its time zone or the user's name: they are left out, and the log lines are checked for them too (#50).
enum FeedbackDiagnostics {
    struct Facts {
        var drawsSimpleScene: Bool
        var fps: Int
        var drawing: Bool
        var power: String
    }

    static let logHeading = "Last log lines:"

    static func text(settings: Settings, facts: Facts, log: [String]) -> String {
        let info = Bundle.main.infoDictionary ?? [:]
        let build = info["CFBundleVersion"] as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osBuild = sysctl("kern.osversion").map { " (\($0))" } ?? ""
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        let model = sysctl("hw.model") ?? "?"
        let chip = sysctl("machdep.cpu.brand_string") ?? "?"

        let place: String
        switch settings.currentPlace.source {
        case .location: place = "automatic (the Mac's location)"
        case .chosen: place = settings.usesAutomaticLocation ? "automatic, not allowed; using a chosen city" : "chosen by hand"
        case .timeZone: place = settings.locationNeedsPermission ? "automatic, not allowed; from the time zone" : "from the time zone"
        }

        var lines = [
            "Screensun \(Updater.currentVersion) (build \(build))",
            "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion)\(osBuild)",
            "Mac: \(model), \(chip), \(arch)",
            "Displays: \(NSScreen.screens.count)",
            "Language: \(L10n.language)",
            "Scene: \(settings.sceneID)",
            "Place: \(place)",
            "Renderer: \(facts.drawsSimpleScene ? "simple scene (no WebGL)" : "WebGL")",
            "Drawing: \(facts.drawing ? "yes, at \(facts.fps) fps" : "no")",
            "Power: \(facts.power)",
            "Paused: \(settings.isPaused ? "yes" : "no")",
            "Lock screen: \(settings.updatesLockScreen ? "on" : "off")",
        ]
        lines.append(logHeading)
        lines += log.map { "  " + $0 }
        let secrets = secrets(settings: settings)
        return lines.map { redact($0, secrets: secrets) }.joined(separator: "\n")
    }

    /// Words that must never be in a report: every place the app knows, its time zone, and the user's names.
    static func secrets(settings: Settings) -> [String] {
        var places = [settings.currentPlace.place] + settings.recentPlaces
        if let manual = settings.manualPlace { places.append(manual) }
        if let known = settings.lastKnownPlace { places.append(known) }
        var words: [String] = []
        for place in places {
            words += [place.name, place.displayName, place.label, place.region ?? "", place.timeZone]
        }
        for zone in Set(places.map(\.timeZone) + [TimeZone.current.identifier, Settings.timeZone.identifier]) {
            words.append(zone)
            if let city = zone.split(separator: "/").last.map(String.init) {
                words += [city, city.replacingOccurrences(of: "_", with: " ")]
            }
        }
        words += [NSFullUserName(), NSUserName(), NSHomeDirectory(), "/Users/" + NSUserName()]
        // "UTC" or "GMT" as the time zone isn't a place.
        let harmless: Set<String> = ["UTC", "GMT", "Etc"]
        let unique = Set(words.map { $0.trimmingCharacters(in: .whitespaces) })
            .filter { $0.count >= 3 && !harmless.contains($0) }
        return unique.sorted { $0.count > $1.count }
    }

    /// Hides the words above, and anything that looks like coordinates.
    static func redact(_ line: String, secrets: [String]) -> String {
        var out = line
        for word in secrets {
            out = out.replacingOccurrences(of: word, with: "[hidden]", options: [.caseInsensitive, .diacriticInsensitive])
        }
        // A decimal with three or more places ("-34.603"), or a pair like "-34.6, -58.4".
        for pattern in [#"-?\d{1,3}\.\d{1,}\s*,\s*-?\d{1,3}\.\d{1,}"#, #"-?\d{1,3}\.\d{3,}"#] {
            out = out.replacingOccurrences(of: pattern, with: "[hidden]", options: .regularExpression)
        }
        return out
    }

    private static func sysctl(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var value = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        let text = String(cString: value).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }
}

// MARK: - View

private struct FeedbackView: View {
    @ObservedObject var model: FeedbackModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker(L10n.text("Kind of feedback"), selection: $model.kind) {
                ForEach(FeedbackModel.Kind.allCases) { kind in Text(kind.label).tag(kind) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text(model.kind.question).font(.headline)
            TextEditor(text: $model.text)
                .font(.body)
                .frame(minHeight: 150)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                .accessibilityLabel(model.kind.question)

            Toggle(L10n.text("Attach diagnostics"), isOn: $model.attachDiagnostics)
            DisclosureGroup(L10n.text("See what’s attached")) {
                ScrollView {
                    Text(model.diagnostics)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 140)
            }
            .disabled(!model.attachDiagnostics)

            Text(L10n.text("This opens a new issue on GitHub with your text, where you can read and change it before you submit it. Screensun sends nothing by itself. Issues on GitHub are public, and you need a free GitHub account to submit one."))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let message = model.message {
                Text(message).font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button(L10n.text("Copy Text")) { model.copyText() }
                    .disabled(!model.canSend)
                Button(L10n.text("Open on GitHub")) { model.openOnGitHub() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.canSend)
            }
        }
        .padding(20)
    }
}
