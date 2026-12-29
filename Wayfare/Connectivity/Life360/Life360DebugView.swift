import SwiftUI

struct Life360DebugView: View {
    @State private var watchdog = Life360Watchdog.shared
    @State private var tokenInput = ""

    var body: some View {
        @Bindable var wd = watchdog

        Form {
            Section("Auth") {
                SecureField("LIFE360_AUTH_TOKEN cookie", text: $tokenInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save token") {
                    try? KeychainTokenStore.save(tokenInput.trimmingCharacters(in: .whitespacesAndNewlines))
                }
                Button("Clear token", role: .destructive) {
                    KeychainTokenStore.delete()
                    tokenInput = ""
                }
            }

            Section("Watchdog") {
                Toggle("Running", isOn: Binding(
                    get: { wd.isRunning },
                    set: { $0 ? wd.start() : wd.stop() }
                ))
                Stepper(
                    "Interval: \(Int(wd.pollInterval))s",
                    value: Binding(
                        get: { wd.pollInterval },
                        set: { wd.pollInterval = $0 }
                    ),
                    in: 15...300, step: 5
                )
                Button("Poll now") { Task { await wd.pollOnce() } }
                if let err = wd.lastError {
                    Text("Error: \(err)").foregroundStyle(.red)
                }
            }

            Section("Backend view") {
                if let me = wd.members.first(where: { $0.lat != nil }) {
                    Row("Name", me.displayName)
                    Row("Lat", String(format: "%.6f", me.lat ?? 0))
                    Row("Lon", String(format: "%.6f", me.lon ?? 0))
                    Row("Speed (backend)", me.speedMph.map { String(format: "%.1f mph", $0) } ?? "—")
                    Row("isDriving", me.isDriving ? "true" : "false")
                    Row("userActivity", me.activity)
                    Row("movingStatus", me.movingStatus)
                    Row("Accuracy", me.location?.accuracy ?? "—")
                    Row("Battery", me.location?.battery ?? "—")
                    Row("Timestamp", me.location?.timestamp ?? "—")
                } else {
                    Text("No member with a location yet").foregroundStyle(.secondary)
                }
                if let d = wd.deltaMeters {
                    Row("Delta vs last poll", String(format: "%.1f m", d))
                }
                if let v = wd.impliedSpeedMph {
                    Row("Implied speed", String(format: "%.1f mph", v))
                }
                if let t = wd.lastPoll {
                    Row("Last poll", t.formatted(date: .omitted, time: .standard))
                }
            }
        }
        .navigationTitle("Life360 Backend")
        .onAppear { tokenInput = KeychainTokenStore.load() ?? "" }
    }
}

private struct Row: View {
    let label: String
    let value: String
    init(_ label: String, _ value: String) { self.label = label; self.value = value }
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
    }
}
