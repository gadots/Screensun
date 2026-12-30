import AppKit
import IOKit.ps

/// Decides whether the wallpaper should draw, and how often, to keep battery use low.
final class PowerMonitor {
    struct State: Equatable {
        var shouldRender: Bool
        var fps: Int
    }

    var onChange: ((State) -> Void)?
    private(set) var state = State(shouldRender: true, fps: 30)
    /// Why it draws at this rate: "power adapter", "battery", "low power mode" or "hot".
    private(set) var reason = "power adapter"

    private var displaysAsleep = false
    private var sessionInactive = false
    private var timer: Timer?

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.displaysAsleep = true; self?.evaluate()
        }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.displaysAsleep = false; self?.evaluate()
        }
        ws.addObserver(forName: NSWorkspace.sessionDidResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.sessionInactive = true; self?.evaluate()
        }
        ws.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.sessionInactive = false; self?.evaluate()
        }
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            self?.evaluate()
        }
        NotificationCenter.default.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.evaluate()
        }
        // The power source has no simple notification in Swift; checking once a minute is plenty.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.evaluate() }
        evaluate(force: true)
    }

    private var isOnBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return (type as String) == kIOPSBatteryPowerValue
    }

    /// A hot Mac (#11). `-debugThermalState serious` fakes it, for the automated tests.
    private var isHot: Bool {
        if let fake = UserDefaults.standard.string(forKey: "debugThermalState") {
            return fake == "serious" || fake == "critical"
        }
        let thermal = ProcessInfo.processInfo.thermalState
        return thermal == .serious || thermal == .critical
    }

    private func evaluate(force: Bool = false) {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let hot = isHot
        // The light changes slowly; the leaves are the only fast motion.
        let fps = (lowPower || hot) ? Self.lowestFPS : (isOnBattery ? 15 : 30)
        let next = State(shouldRender: !displaysAsleep && !sessionInactive, fps: fps)
        let reason = hot ? "hot" : (lowPower ? "low power mode" : (isOnBattery ? "battery" : "power adapter"))
        self.reason = reason
        if force || next != state {
            state = next
            StatusLog.note("\(next.shouldRender ? "drawing" : "not drawing") at \(fps) fps (\(reason))")
            onChange?(next)
        }
    }

    static let lowestFPS = 8
}
