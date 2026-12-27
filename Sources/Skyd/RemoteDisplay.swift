import Foundation
import IOKit.pwr_mgt
import OSLog

// Owned by the serial control queue. Local starts and status checks never wake the screen.
struct RemoteDisplay {
    var power: DisplayPower = SystemDisplayPower()

    func run(_ command: Command?, remote: Bool, operation: () -> Report) -> Report {
        let start = remote && command == .on
        if start { power.wake() }
        let report = operation()
        if report.sample.phase.voice != true || (start && !report.ok) {
            power.stop()
        } else if start {
            power.keepAwake()
        }
        return report
    }
}

protocol DisplayPower: AnyObject {
    func wake()
    func keepAwake()
    func stop()
}

private final class SystemDisplayPower: DisplayPower {
    private static let logger = Logger(subsystem: "com.github.azu.skyd", category: "RemoteDisplay")
    private static let reason = "Skyd remote voice" as CFString
    private var activity: IOPMAssertionID = 0
    private var hold: IOPMAssertionID = 0

    func wake() {
        let result = IOPMAssertionDeclareUserActivity(Self.reason, kIOPMUserActiveLocal, &activity)
        if result != kIOReturnSuccess {
            Self.logger.error("Display wake failed: \(result, privacy: .public)")
        }
    }

    func keepAwake() {
        guard hold == 0 else { return }
        let result = IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn), Self.reason, &hold)
        if result != kIOReturnSuccess {
            Self.logger.error("Display sleep prevention failed: \(result, privacy: .public)")
        }
    }

    func stop() {
        if hold != 0 {
            let result = IOPMAssertionRelease(hold)
            if result != kIOReturnSuccess {
                Self.logger.error("Display assertion release failed: \(result, privacy: .public)")
            }
            hold = 0
        }
        if activity != 0 {
            // User activity may have already expired according to the system idle timer.
            IOPMAssertionRelease(activity)
            activity = 0
        }
    }

    deinit { stop() }
}
