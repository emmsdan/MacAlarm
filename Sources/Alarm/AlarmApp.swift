import SwiftUI

@main
struct AlarmApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    
    var body: some Scene {
        Window("MacAlarm Now", id: AppRouter.mainWindowID) {
            MainView()
        }
        .defaultSize(width: 860, height: 640)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Alarm…") {
                    AppRouter.shared.showMainWindow()
                    AppRouter.shared.newAlarm()
                }
                .keyboardShortcut("n")
            }
        }
    }
}
