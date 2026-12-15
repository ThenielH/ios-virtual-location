import SwiftUI

struct AdvancedSettingsView: View {
    @Environment(PinLockStore.self) private var store

    @State private var deviceIPInput = "10.7.0.1"
    @State private var subnetPreset = "10.7.0.1"
    @State private var rpPortInput = "49152"
    @State private var useInternalWG = true
    @State private var copiedLogs = false
    @State private var didAppear = false
    @State private var resetLogsTask: Task<Void, Never>?
    @FocusState private var focusedField: Field?

    private enum Field {
        case port
        case ip
    }

    var body: some View {
        Form {
            pairingToolsSection
            tunnelSection
            logsSection
        }
        .navigationTitle("Advanced & Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            didAppear = false
            deviceIPInput = store.status.device_ip
            subnetPreset = store.status.device_ip == "198.18.0.1" ? "198.18.0.1" : "10.7.0.1"
            rpPortInput = String(store.status.rp_port)
            useInternalWG = store.status.use_internal_wg
            store.isViewingDiagnostics = true
            store.refreshLogsNow()
            didAppear = true
        }
        .onDisappear {
            store.isViewingDiagnostics = false
            resetLogsTask?.cancel()
        }
        .onChange(of: store.status.rp_port) { _, newPort in
            rpPortInput = String(newPort)
        }
        .onChange(of: store.status.device_ip) { _, newIP in
            deviceIPInput = newIP
            subnetPreset = newIP == "198.18.0.1" ? "198.18.0.1" : "10.7.0.1"
        }
    }

    private var pairingToolsSection: some View {
        Section {
            Button {
                store.pairOnDevice()
            } label: {
                HStack {
                    Label(
                        store.status.state == "pairing"
                            ? "Pairing (check iOS prompt)…"
                            : "Pair Directly On-Device",
                        systemImage: "link.badge.plus"
                    )
                    if store.status.state == "pairing" {
                        Spacer()
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
            .disabled(store.status.state == "pairing")

            HStack {
                Text("Remote Pairing Port")
                Spacer()
                TextField("49152", text: $rpPortInput)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
                    .focused($focusedField, equals: .port)

                Button("Save") {
                    focusedField = nil
                    if let port = UInt16(rpPortInput.trimmingCharacters(in: .whitespaces)), port > 0 {
                        store.setRpPort(port)
                    } else {
                        store.errorHaptic += 1
                        store.showToast("Invalid Port", subtitle: "Enter a port between 1 and 65535", icon: "xmark.circle.fill", style: .error)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Local Service Discovery")
                        .font(.subheadline)
                    Text(store.bonjourStatusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if store.isScanningBonjour {
                    ProgressView()
                        .controlSize(.small)
                        .padding(.trailing, 4)
                }
                Button("Rescan") {
                    store.rescanBonjour()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        } header: {
            Text("Pairing & Ports")
        } footer: {
            Text("Most users only need to import PinLock.rppairing in Settings. Port 49152 works automatically on iOS 26/27.")
        }
    }

    private var tunnelSection: some View {
        Section {
            Picker("Loopback VPN Mode", selection: $useInternalWG) {
                Text("Built-in WireGuard (App Store)").tag(true)
                Text("External Loopback VPN").tag(false)
            }
            .onChange(of: useInternalWG) { _, newValue in
                guard didAppear, newValue != store.status.use_internal_wg else { return }
                let targetIP: String
                if newValue {
                    targetIP = deviceIPInput == "198.18.0.1" ? "198.18.0.1" : "10.7.0.1"
                    subnetPreset = targetIP
                    deviceIPInput = targetIP
                } else {
                    targetIP = deviceIPInput
                }
                store.setTunnelConfig(deviceIP: targetIP, useInternalWG: newValue)
            }

            if useInternalWG {
                Picker("Tunnel Subnet", selection: $subnetPreset) {
                    Text("Standard (10.7.0.1)").tag("10.7.0.1")
                    Text("School / Enterprise Safe (198.18.0.1)").tag("198.18.0.1")
                }
                .onChange(of: subnetPreset) { _, newPreset in
                    guard didAppear, newPreset != store.status.device_ip else { return }
                    deviceIPInput = newPreset
                    store.setTunnelConfig(deviceIP: newPreset, useInternalWG: true)
                }

                Text("After changing subnet, delete the old PinLock tunnel in WireGuard, then tap Settings → Send Config to WireGuard.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                LabeledContent("Local Loopback Server") {
                    Text(store.status.wg_running ? "Listening (:\(store.status.wg_port))" : "Stopped")
                        .foregroundStyle(store.status.wg_running ? .green : .secondary)
                        .font(.subheadline.bold())
                }

                Button {
                    store.toggleWgListener(!store.status.wg_running)
                } label: {
                    Label(
                        store.status.wg_running ? "Stop Local Server" : "Start Local Server",
                        systemImage: store.status.wg_running ? "stop.circle" : "play.circle"
                    )
                }
            } else {
                HStack {
                    Text("Device Tunnel IP")
                    Spacer()
                    TextField("10.7.0.1", text: $deviceIPInput)
                        .keyboardType(.numbersAndPunctuation)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 130)
                        .focused($focusedField, equals: .ip)
                }
                Button("Save Tunnel IP") {
                    focusedField = nil
                    store.setTunnelConfig(deviceIP: deviceIPInput, useInternalWG: false)
                }
            }
        } header: {
            Text("Tunnel Engine")
        } footer: {
            Text("Use 198.18.0.1 if school or corporate Wi-Fi already uses 10.x.x.x addresses or blocks 10.7.0.1.")
        }
    }

    private var logsSection: some View {
        Section {
            if store.logs.isEmpty {
                Text("No diagnostic logs recorded yet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PinLockDesign.Spacing.xxSmall) {
                        ForEach(Array(store.logs.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 220)
            }

            Button {
                resetLogsTask?.cancel()
                store.copyDiagnosticLogs()
                copiedLogs = true
                resetLogsTask = Task {
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled else { return }
                    copiedLogs = false
                }
            } label: {
                Label(
                    copiedLogs ? "Copied Logs" : "Copy Diagnostic Logs",
                    systemImage: copiedLogs ? "checkmark.circle.fill" : "doc.on.doc"
                )
                .foregroundStyle(copiedLogs ? .green : .accentColor)
            }
        } header: {
            Text("Diagnostic Logs")
        }
    }
}
