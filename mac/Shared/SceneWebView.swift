import AppKit
import WebKit

/// Renders the light scene by loading the bundled web/index.html in "embed" mode
/// (no controls) and drives it through the page's `window.screensun` bridge.
final class SceneWebView: WKWebView, WKNavigationDelegate {
    enum Mode: String {
        case wallpaper, saver, preview
    }

    private var isLoaded = false
    private var pendingScripts: [String] = []

    /// - Parameter bundle: the bundle that contains the `web` folder. The screen saver must pass its own bundle.
    init(frame: NSRect, mode: Mode, sceneID: String, place: Place?, fps: Int, bundle: Bundle) {
        let config = WKWebViewConfiguration()
        config.suppressesIncrementalRendering = true
        config.mediaTypesRequiringUserActionForPlayback = .all
        super.init(frame: frame, configuration: config)
        navigationDelegate = self
        allowsMagnification = false
        allowsBackForwardNavigationGestures = false
        // Dark until the page draws, so there is no white flash.
        underPageBackgroundColor = .black

        guard let index = bundle.url(forResource: "index", withExtension: "html", subdirectory: "web"),
              var components = URLComponents(url: index, resolvingAgainstBaseURL: false) else {
            NSLog("Screensun: web/index.html is missing from the bundle")
            return
        }
        var query = [
            URLQueryItem(name: "mode", value: mode.rawValue),
            URLQueryItem(name: "scene", value: sceneID),
            URLQueryItem(name: "fps", value: String(fps)),
        ]
        if let place {
            query += [
                URLQueryItem(name: "lat", value: String(place.latitude)),
                URLQueryItem(name: "lon", value: String(place.longitude)),
                URLQueryItem(name: "tz", value: place.timeZone),
                URLQueryItem(name: "name", value: place.name),
            ]
        }
        components.queryItems = query
        if let url = components.url {
            loadFileURL(url, allowingReadAccessTo: index.deletingLastPathComponent())
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // The scene is decoration: never take clicks or keyboard focus.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var acceptsFirstResponder: Bool { false }

    // MARK: Bridge

    func setScene(_ id: String) { call("setScene", id) }
    func setPlace(_ place: Place) { call("setPlace", place.latitude, place.longitude, place.timeZone, place.name) }
    func setPaused(_ paused: Bool) { call("setPaused", paused) }
    func setFPS(_ fps: Int) { call("setFps", fps) }
    /// Minutes after local midnight, or nil to follow the clock.
    func setTime(_ minutes: Double?) {
        if let minutes { call("setTime", minutes) } else { call("setTime", NSNull()) }
    }

    private func call(_ function: String, _ args: Any...) {
        guard let data = try? JSONSerialization.data(withJSONObject: args, options: [.fragmentsAllowed]),
              let json = String(data: data, encoding: .utf8) else { return }
        let script = "window.screensun && window.screensun.\(function).apply(null, \(json));"
        if isLoaded {
            evaluateJavaScript(script, completionHandler: nil)
        } else {
            pendingScripts.append(script)
        }
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoaded = true
        let scripts = pendingScripts
        pendingScripts.removeAll()
        for script in scripts { evaluateJavaScript(script, completionHandler: nil) }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // WebKit can drop the page under memory pressure; bring it back.
        isLoaded = false
        reload()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        // Only the bundled page may load.
        decisionHandler(navigationAction.request.url?.isFileURL == true ? .allow : .cancel)
    }
}
