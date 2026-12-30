import AppKit
import WebKit

/// Renders the light scene by loading the bundled web/index.html in "embed" mode
/// (no controls) and drives it through the page's `window.screensun` bridge.
final class SceneWebView: WKWebView, WKNavigationDelegate, WKScriptMessageHandler {
    enum Mode: String {
        case wallpaper, saver, preview
    }

    enum Renderer: String {
        /// The full scene.
        case webgl
        /// The still 2D scene the page draws when WebGL is missing or was lost (#29).
        case flat
    }

    /// How the page draws, as it last told us; `reason` says why it fell back.
    private(set) var renderer: Renderer = .webgl
    var onRendererChange: ((Renderer, String) -> Void)?

    /// What a preview shows, sent by the page each time the shown minute changes (#14).
    struct TimeReport {
        /// Minutes after local midnight.
        var minutes: Double
        var sunrise: Double?
        var sunset: Double?
        /// The page is playing the whole day.
        var isPlaying: Bool
    }
    /// Only `.preview` pages report their time.
    var onTimeChange: ((TimeReport) -> Void)?

    private var isLoaded = false
    private var pendingScripts: [String] = []

    /// - Parameter bundle: the bundle that contains the `web` folder. The screen saver must pass its own bundle.
    init(frame: NSRect, mode: Mode, sceneID: String, place: Place?, fps: Int, bundle: Bundle) {
        let config = WKWebViewConfiguration()
        config.suppressesIncrementalRendering = true
        config.mediaTypesRequiringUserActionForPlayback = .all
        let messages = WeakMessageHandler()
        config.userContentController.add(messages, name: "screensun")
        super.init(frame: frame, configuration: config)
        messages.target = self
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
            URLQueryItem(name: "lang", value: L10n.language),   // the page's own text follows the app (#19)
        ]
        // `-debugNoWebGL YES` makes the page draw its simple scene, for the automated tests.
        if UserDefaults.standard.bool(forKey: "debugNoWebGL") {
            query.append(URLQueryItem(name: "nowebgl", value: "1"))
        }
        if let place {
            query += [
                URLQueryItem(name: "lat", value: String(place.latitude)),
                URLQueryItem(name: "lon", value: String(place.longitude)),
                URLQueryItem(name: "tz", value: place.timeZone),
                URLQueryItem(name: "name", value: place.displayName),
            ]
        }
        components.queryItems = query
        if let url = components.url {
            loadFileURL(url, allowingReadAccessTo: index.deletingLastPathComponent())
        }
        // `-debugTime 720` pins the scene to a time of day (minutes after midnight), for the automated tests.
        if UserDefaults.standard.object(forKey: "debugTime") != nil {
            setTime(UserDefaults.standard.double(forKey: "debugTime"))
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Stops the page and takes the view off screen, so WebKit can end its web process. The view is done after this.
    func close() {
        stopLoading()
        navigationDelegate = nil
        onRendererChange = nil
        onTimeChange = nil
        pendingScripts.removeAll()
        isLoaded = false
        configuration.userContentController.removeScriptMessageHandler(forName: "screensun")
        removeFromSuperview()
    }

    // The scene is decoration: never take clicks or keyboard focus.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override var acceptsFirstResponder: Bool { false }

    // MARK: Bridge

    func setScene(_ id: String) { call("setScene", id) }
    func setPlace(_ place: Place) { call("setPlace", place.latitude, place.longitude, place.timeZone, place.displayName) }
    func setPaused(_ paused: Bool) { call("setPaused", paused) }
    func setFPS(_ fps: Int) { call("setFps", fps) }
    /// Minutes after local midnight, or nil to follow the clock.
    func setTime(_ minutes: Double?) {
        if let minutes { call("setTime", minutes) } else { call("setTime", NSNull()) }
    }
    /// Play the whole day in 20 seconds from the time shown, or stop where it is.
    func playDay(_ on: Bool) { call("playDay", on) }

    /// One frame of the scene as JPEG data, drawn by the page itself (a WebGL canvas can come out
    /// empty in a WKWebView snapshot). Falls back to a WebKit snapshot if the page cannot answer.
    /// - Parameters:
    ///   - width: the display's width in points.
    ///   - scale: the display's backing scale (2 on Retina), so the still has the display's own pixels (#18).
    func captureJPEG(width: CGFloat, scale: CGFloat, completion: @escaping (Data?) -> Void) {
        guard isLoaded else { completion(nil); return }
        let s = scale.isFinite && scale >= 1 ? scale : 1
        evaluateJavaScript("window.screensun ? window.screensun.capture(\(s)) : null") { [weak self] result, _ in
            if let url = result as? String, let comma = url.firstIndex(of: ","),
               let data = Data(base64Encoded: String(url[url.index(after: comma)...])), !data.isEmpty {
                completion(data)
                return
            }
            guard let self else { completion(nil); return }
            let config = WKSnapshotConfiguration()
            config.snapshotWidth = NSNumber(value: Double(width))
            self.takeSnapshot(with: config) { image, error in
                if let error { NSLog("Screensun: snapshot failed: \(error.localizedDescription)") }
                completion(image.flatMap { Self.jpegData($0, pixelWidth: width * s) })
            }
        }
    }

    /// The snapshot drawn into a bitmap with the display's own pixel width, so the fallback is as sharp
    /// as the page's own capture (an NSImage's size is in points, which is half the pixels on Retina).
    private static func jpegData(_ image: NSImage, pixelWidth: CGFloat) -> Data? {
        guard image.size.width > 0, image.size.height > 0 else { return nil }
        let w = max(1, Int(pixelWidth.rounded()))
        let h = max(1, Int((pixelWidth * image.size.height / image.size.width).rounded()))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: image.size))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.92])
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

    // MARK: Messages from the page

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        if let minutes = (body["time"] as? NSNumber)?.doubleValue {
            onTimeChange?(TimeReport(minutes: minutes,
                                     sunrise: (body["rise"] as? NSNumber)?.doubleValue,
                                     sunset: (body["set"] as? NSNumber)?.doubleValue,
                                     isPlaying: body["mode"] as? String == "play"))
            return
        }
        guard let name = body["renderer"] as? String, let renderer = Renderer(rawValue: name) else { return }
        self.renderer = renderer
        onRendererChange?(renderer, body["reason"] as? String ?? "")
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

/// WKUserContentController keeps its handlers alive, so it holds the view only weakly.
private final class WeakMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
