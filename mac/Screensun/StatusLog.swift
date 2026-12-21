import Foundation

/// Writes a line to the system log, and with `-debugStatusLog YES` also to
/// Application Support/Screensun/status.log, which the automated tests read
/// (`log show` doesn't return the app's lines on every macOS version).
enum StatusLog {
    private static let folder: URL? = {
        guard UserDefaults.standard.bool(forKey: "debugStatusLog"),
              let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("Screensun", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    private static let file = folder?.appendingPathComponent("status.log")

    /// The first line of a file next to status.log, so the tests can change a faked value while the app runs.
    static func debugValue(_ name: String) -> String? {
        guard let url = folder?.appendingPathComponent(name),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init)?.trimmingCharacters(in: .whitespaces)
        return line?.isEmpty == false ? line : nil
    }

    static func note(_ message: String) {
        NSLog("Screensun: %@", message)
        guard let file, let data = "\(Date().timeIntervalSince1970) \(message)\n".data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: file) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: file)
        }
    }
}
