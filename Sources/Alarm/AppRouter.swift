import AppKit
import SwiftUI

/// Where the main window is and what it has open, so the menu bar can send the user there.
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()
    static let mainWindowID = "main"
    
    enum Page: String, CaseIterable, Identifiable {
        case alarms = "Alarms"
        case timers = "Timers"
        case settings = "Settings"
        
        var id: String { rawValue }
        
        var icon: String {
            switch self {
            case .alarms: return "alarm"
            case .timers: return "timer"
            case .settings: return "gearshape"
            }
        }
    }
    
    struct Editor: Identifiable {
        let id = UUID()
        /// `nil` creates a new alarm.
        let alarm: AlarmItem?
    }
    
    @Published var page: Page = .alarms
    @Published var editor: Editor?
    @Published var alarmToDelete: AlarmItem?
    
    /// Set by the main window; reopens it after it was closed.
    var openWindow: OpenWindowAction?
    
    func showMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        openWindow?(id: Self.mainWindowID)
    }
    
    func newAlarm() {
        page = .alarms
        editor = Editor(alarm: nil)
    }
    
    func edit(_ alarm: AlarmItem) {
        page = .alarms
        editor = Editor(alarm: alarm)
    }
}
