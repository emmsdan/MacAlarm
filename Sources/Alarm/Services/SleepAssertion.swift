import Foundation
import IOKit.pwr_mgt

/// Holds a power assertion that keeps the Mac, or its display, awake.
@MainActor
final class SleepAssertion {
    enum Kind {
        /// The Mac stays on; the display may still turn off.
        case system
        /// The display stays on too.
        case display
    }
    
    private let type: CFString
    private var id: IOPMAssertionID?
    
    init(_ kind: Kind) {
        switch kind {
        case .system: type = kIOPMAssertionTypePreventUserIdleSystemSleep as CFString
        case .display: type = kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString
        }
    }
    
    func hold(reason: String) {
        guard id == nil else { return }
        var newID: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(type, IOPMAssertionLevel(kIOPMAssertionLevelOn), reason as CFString, &newID)
        if result == kIOReturnSuccess { id = newID }
    }
    
    func release() {
        guard let id else { return }
        IOPMAssertionRelease(id)
        self.id = nil
    }
    
    /// Turns the display on if it is off, as a key press would.
    static func wakeDisplay() {
        var id: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("Alarm ringing" as CFString, kIOPMUserActiveLocal, &id)
    }
}
