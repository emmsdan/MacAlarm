import ServiceManagement
import SwiftUI

struct SettingsPage: View {
    @ObservedObject private var store = AlarmStore.shared
    @ObservedObject private var sync = RedisSyncService.shared
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var email = ""
    
    var body: some View {
        Form {
            Section("Reliability") {
                Toggle(isOn: Binding(get: { store.keepsMacAwake }, set: { store.keepsMacAwake = $0 })) {
                    Text("Keep the Mac awake for upcoming alarms")
                    Text("Prevents idle sleep in the 12 hours before an alarm; the display still turns off. Closing the lid puts the Mac to sleep anyway.")
                }
                Toggle(isOn: Binding(get: { opensAtLogin }, set: setOpensAtLogin)) {
                    Text("Open at login")
                    Text(loginError ?? "Alarms only ring while MacAlarm Now is running.")
                }
            }
            
            Section {
                TextField("Email", text: $email, prompt: Text("name@example.com"))
                    .autocorrectionDisabled()
                    .onSubmit(saveEmail)
                LabeledContent {
                    if sync.settings.isEnabled {
                        Button("Turn Off") { setSync(email: sync.settings.email, enabled: false) }
                    }
                    Button(sync.settings.isEnabled ? "Update" : "Turn On", action: saveEmail)
                        .disabled(!isValid || (sync.settings.isEnabled && trimmedEmail == sync.settings.email))
                } label: {
                    Text(statusTitle)
                    if let statusDetail { Text(statusDetail) }
                }
            } header: {
                Text("Sync between devices")
            } footer: {
                Text("Use the same email on each device. The email only names your list on the sync server and isn’t verified, so use a server you trust.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
        .onAppear {
            email = sync.settings.email
            opensAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
    
    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespaces) }
    private var isValid: Bool { trimmedEmail.wholeMatch(of: /[^@\s]+@[^@\s]+\.[^@\s]+/) != nil }
    
    private var statusTitle: String {
        switch sync.status {
        case .off: return "Off"
        case .connecting: return "Connecting…"
        case .synced(let date): return "Synced at \(date.formatted(date: .omitted, time: .shortened))"
        case .failed: return "Can’t sync, will keep trying"
        }
    }
    
    private var statusDetail: String? {
        guard case .failed(let reason) = sync.status else { return nil }
        return "\(sync.serverDescription): \(reason)"
    }
    
    private func saveEmail() {
        if isValid { setSync(email: trimmedEmail, enabled: true) }
    }
    
    private func setSync(email: String, enabled: Bool) {
        var settings = sync.settings
        settings.email = email
        settings.isEnabled = enabled
        sync.updateSettings(settings)
    }
    
    private func setOpensAtLogin(_ enabled: Bool) {
        do {
            try enabled ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            loginError = nil
        } catch {
            loginError = "Couldn’t change this: \(error.localizedDescription)"
        }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
