import SwiftUI

struct MainView: View {
    @ObservedObject private var store = AlarmStore.shared
    @ObservedObject private var router = AppRouter.shared
    @Environment(\.openWindow) private var openWindow
    
    var body: some View {
        NavigationSplitView {
            List(AppRouter.Page.allCases, selection: page) { page in
                Label(page.rawValue, systemImage: page.icon)
                    .badge(badge(for: page))
                    .tag(page)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
        } detail: {
            Group {
                switch router.page {
                case .alarms: AlarmsPage()
                case .timers: TimersPage()
                case .settings: SettingsPage()
                }
            }
            .navigationTitle(router.page.rawValue)
            .toolbar {
                Button("New Alarm", systemImage: "plus") { router.newAlarm() }
                    .help("New Alarm (⌘N)")
            }
        }
        .frame(minWidth: 700, minHeight: 480)
        .tint(.brand)
        .sheet(item: $router.editor) { editor in
            AlarmEditView(alarm: editor.alarm)
        }
        .confirmationDialog(
            "Delete “\(router.alarmToDelete?.title ?? "")”?",
            isPresented: Binding(get: { router.alarmToDelete != nil }, set: { if !$0 { router.alarmToDelete = nil } }),
            presenting: router.alarmToDelete
        ) { alarm in
            Button("Delete", role: .destructive) {
                withAnimation { store.deleteAlarm(id: alarm.id) }
            }
        }
        .onAppear { router.openWindow = openWindow }
    }
    
    private var page: Binding<AppRouter.Page?> {
        Binding(get: { router.page }, set: { if let page = $0 { router.page = page } })
    }
    
    private func badge(for page: AppRouter.Page) -> Int {
        switch page {
        case .alarms: return store.alarms.count { !$0.isTimer && $0.isEnabled }
        case .timers: return store.alarms.count { $0.isTimer }
        case .settings: return 0
        }
    }
}
