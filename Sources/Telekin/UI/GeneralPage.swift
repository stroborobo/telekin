import SwiftUI
import TelekinCore

struct GeneralPage: View {
    @ObservedObject var store: Store

    var body: some View {
        Form {
            Toggle("Open at Login", isOn: Binding(
                get: { store.state.openAtLogin },
                set: { store.send(.openAtLoginWanted($0)) }
            ))
            .toggleStyle(.switch)
            LabeledContent("Accessibility") {
                if store.state.permissionGranted {
                    Label("Granted", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    HStack {
                        Text("Not Granted").foregroundStyle(.secondary)
                        Button("Grant Access…") { store.send(.grantAccessRequested) }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("General")
        .navigationSubtitle("Telekin")
    }
}
