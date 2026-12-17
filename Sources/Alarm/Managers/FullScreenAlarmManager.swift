import AppKit
import SwiftUI

final class FullScreenAlarmWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    
    // Esc must not close the alarm without completing the challenge.
    override func cancelOperation(_ sender: Any?) {}
}

/// Covers every display while an alarm rings: controls on the main one, a notice on the others.
@MainActor
final class FullScreenAlarmManager {
    private var primary: FullScreenAlarmWindow?
    private var companions: [FullScreenAlarmWindow] = []
    private var alarm: AlarmItem?
    private var focusTimer: Timer?
    private var screenObserver: (any NSObjectProtocol)?
    
    func show(_ alarm: AlarmItem) {
        dismiss()
        self.alarm = alarm
        
        // An open alert or file panel would otherwise swallow every click on the alarm.
        if NSApp.modalWindow != nil { NSApp.abortModal() }
        
        primary = makeWindow(title: alarm.title, content: FullScreenAlarmView(alarm: alarm))
        layOut()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.layOut() }
        }
        
        NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableHideApplication]
        takeFocus()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.takeFocus() }
        }
        RunLoop.main.add(timer, forMode: .common)
        focusTimer = timer
    }
    
    func dismiss() {
        guard alarm != nil else { return }
        alarm = nil
        focusTimer?.invalidate()
        focusTimer = nil
        screenObserver.map(NotificationCenter.default.removeObserver)
        screenObserver = nil
        NSApp.presentationOptions = []
        for window in companions + [primary].compactMap({ $0 }) {
            window.orderOut(nil)
            window.contentView = nil
        }
        primary = nil
        companions = []
    }
    
    /// Fits the windows to the current displays. The primary window is reused, so plugging in a
    /// monitor doesn't reset a half-solved challenge.
    private func layOut() {
        guard let alarm, let primary, let mainScreen = NSScreen.main ?? NSScreen.screens.first else { return }
        primary.setFrame(mainScreen.frame, display: true)
        primary.orderFrontRegardless()
        
        companions.forEach { $0.orderOut(nil) }
        companions = NSScreen.screens.filter { $0 != mainScreen }.map { screen in
            let window = makeWindow(title: alarm.title, content: FullScreenSecondaryView(alarm: alarm))
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            return window
        }
        primary.makeKey()
    }
    
    private func takeFocus() {
        if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
        if let primary, !primary.isKeyWindow { primary.makeKeyAndOrderFront(nil) }
    }
    
    private func makeWindow(title: String, content: some View) -> FullScreenAlarmWindow {
        let window = FullScreenAlarmWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(Int(CGShieldingWindowLevel()))
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.backgroundColor = .black
        window.hasShadow = false
        window.title = "Alarm: \(title)"
        window.contentView = NSHostingView(rootView: content)
        return window
    }
}
