import ServiceManagement
import SwiftUI
import TelekinCore

struct GeneralPage: View {
    @ObservedObject var store: Store

    var body: some View {
        Form {
            Toggle("Open at Login", isOn: Binding(
                get: { store.state.openAtLogin },
                set: { setOpenAtLogin($0) }
            ))
            .toggleStyle(.switch)
            LabeledContent("Accessibility") {
                if store.state.permissionGranted {
                    Label("Granted", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    HStack {
                        Text("Not Granted").foregroundStyle(.secondary)
                        Button("Grant Access…") { Permission.openSystemSettings() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("General")
        .navigationSubtitle("Telekin")
    }

    /// Registers or removes the login item, then records what macOS reports.
    private func setOpenAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            log("open at login: \(error.localizedDescription)")
        }
        store.send(.setOpenAtLogin(SMAppService.mainApp.status == .enabled))
    }
}
