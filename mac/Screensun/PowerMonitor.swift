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
        // The power source has no simple notification in Swift; checking once a minute is plenty.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.evaluate() }
        evaluate(force: true)
    }

    private var isOnBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return (type as String) == kIOPSBatteryPowerValue
    }

    private func evaluate(force: Bool = false) {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        // The light changes slowly; the leaves are the only fast motion.
        let fps = lowPower ? 8 : (isOnBattery ? 15 : 30)
        let next = State(shouldRender: !displaysAsleep && !sessionInactive, fps: fps)
        if force || next != state {
            state = next
            onChange?(next)
        }
    }
}
