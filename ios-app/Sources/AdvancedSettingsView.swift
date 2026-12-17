import SwiftUI

struct AdvancedSettingsView: View {
    @Environment(PinLockStore.self) private var store

    @State private var deviceIPInput = "10.7.0.1"
    @State private var rpPortInput = "49152"
    @State private var copiedLogs = false
    @State private var portInputError: String?
    @State private var ipInputError: String?
    @State private var pendingConfirmation: AdvancedConfirmation?
    @State private var resetLogsTask: Task<Void, Never>?
    @FocusState private var focusedField: Field?

    private enum Field {
        case port
        case ip
    }

    private enum AdvancedConfirmation: Identifiable {
        case pairOnDevice
        case savePort(UInt16)
        case switchVpnMode(Bool)
        case switchSubnet(String)
        case saveCustomIP(String)
        case stopLocalServer

        var id: String {
            switch self {
            case .pairOnDevice: return "pair_on_device"
            case .savePort(let port): return "save_port_\(port)"
            case .switchVpnMode(let wg): return "switch_vpn_\(wg)"
            case .switchSubnet(let ip): return "switch_subnet_\(ip)"
            case .saveCustomIP(let ip): return "save_ip_\(ip)"
            case .stopLocalServer: return "stop_local_server"
            }
        }

        var title: String {
            switch self {
            case .pairOnDevice:
                return "Try On-Device Pairing?"
            case .savePort(let port):
                return "Change Pairing Port to \(port)?"
            case .switchVpnMode(let useWg):
                return useWg ? "Switch to WireGuard Mode?" : "Switch to Clash Mi Mode?"
            case .switchSubnet(let ip):
                return "Change Tunnel Subnet to \(ip)?"
            case .saveCustomIP(let ip):
                return "Use Custom Tunnel IP \(ip)?"
            case .stopLocalServer:
                return "Stop Local Loopback Server?"
            }
        }

        var confirmTitle: String {
            switch self {
            case .pairOnDevice: return "Try On-Device Pairing"
            case .savePort: return "Change Port"
            case .switchVpnMode: return "Switch Mode"
            case .switchSubnet: return "Change Subnet"
            case .saveCustomIP: return "Save Custom IP"
            case .stopLocalServer: return "Stop Server"
            }
        }

        var isDestructive: Bool {
            switch self {
            case .stopLocalServer, .savePort, .saveCustomIP:
                return true
            case .pairOnDevice, .switchVpnMode, .switchSubnet:
                return false
            }
        }

        var message: String {
            switch self {
            case .pairOnDevice:
                return "Caution: Experimental. iOS 26/27 rarely shows an on-device pairing prompt over loopback and will time out after 12 seconds. Use 1-click USB PinLock-Setup on your computer for reliable pairing."
            case .savePort:
                return "Caution: Changing from port 49152 can prevent PinLock from reaching iOS Remote Pairing and break location locking until you change it back to 49152."
            case .switchVpnMode(let useWg):
                let nextName = useWg ? "WireGuard" : "Clash Mi"
                return "Caution: Changing loopback mode stops locking until you turn OFF the old VPN tunnel, send the new config to \(nextName), and enable PinLock there."
            case .switchSubnet:
                return "Caution: Changing subnets breaks your current VPN profile until you re-send the config and restart the tunnel. Only switch to 198.19.0.1 if 10.7.0.1 conflicts with school or work Wi-Fi."
            case .saveCustomIP:
                return "Caution: Entering a conflicting or invalid IP (including 198.18.x.x or your Wi-Fi network range) will break all PinLock connections. You must also re-send PinLock-ClashMi.yaml to Clash Mi."
            case .stopLocalServer:
                return "Caution: Stopping the local loopback server breaks WireGuard connections and drops active locks until you start the server again."
            }
        }
    }

    private var isConfirmationPresented: Binding<Bool> {
        Binding(
            get: { pendingConfirmation != nil },
            set: { if !$0 { pendingConfirmation = nil } }
        )
    }

    private func presetForIP(_ ip: String, internalWg: Bool) -> String {
        if ip == "10.7.0.1" || ip == "198.19.0.1" {
            return ip
        }
        return internalWg ? "10.7.0.1" : "custom"
    }

    private func tunnelIPValidationError(_ value: String) -> String? {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else {
            return "Invalid IPv4 address. Enter a valid IP like 10.7.0.1 or 198.19.0.1."
        }
        var octets: [UInt8] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy(\.isNumber), let num = UInt8(part) else {
                return "Invalid IPv4 address. Enter a valid IP like 10.7.0.1 or 198.19.0.1."
            }
            octets.append(num)
        }
        if octets == [0, 0, 0, 0] || octets[0] == 127 || octets[0] >= 224 || octets[3] == 0 || octets[3] == 255 {
            return "Reserved or broadcast IP (\(value)) cannot be used. Use 10.7.0.1 or 198.19.0.1."
        }
        if octets[0] == 198 && octets[1] == 18 {
            return "198.18.x.x conflicts with Clash Mi's Fake-IP range. Use 198.19.0.1 instead."
        }
        return nil
    }

    private func applyVpnModeChange(useInternalWG: Bool) {
        ipInputError = nil
        let targetIP: String
        if useInternalWG {
            targetIP = store.status.device_ip == "198.19.0.1" ? "198.19.0.1" : "10.7.0.1"
        } else {
            targetIP = store.status.device_ip
        }
        deviceIPInput = targetIP
        store.setTunnelConfig(deviceIP: targetIP, useInternalWG: useInternalWG)
    }

    var body: some View {
        Form {
            cautionBannerSection
            pairingToolsSection
            tunnelSection
            logsSection
        }
        .navigationTitle("Advanced & Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            deviceIPInput = store.status.device_ip
            rpPortInput = String(store.status.rp_port)
            portInputError = nil
            ipInputError = nil
            store.isViewingDiagnostics = true
            store.refreshLogsNow()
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
        }
        .alert(pendingConfirmation?.title ?? "", isPresented: isConfirmationPresented, presenting: pendingConfirmation) { confirmation in
            switch confirmation {
            case .pairOnDevice:
                Button(confirmation.confirmTitle) {
                    store.pairOnDevice()
                }
                Button("Cancel", role: .cancel) {}
            case .savePort(let port):
                Button(confirmation.confirmTitle, role: .destructive) {
                    portInputError = nil
                    store.setRpPort(port)
                }
                Button("Cancel", role: .cancel) {}
            case .switchVpnMode(let useWg):
                Button(confirmation.confirmTitle) {
                    applyVpnModeChange(useInternalWG: useWg)
                }
                Button("Cancel", role: .cancel) {}
            case .switchSubnet(let ip):
                Button(confirmation.confirmTitle) {
                    ipInputError = nil
                    deviceIPInput = ip
                    store.setTunnelConfig(deviceIP: ip, useInternalWG: store.status.use_internal_wg)
                }
                Button("Cancel", role: .cancel) {}
            case .saveCustomIP(let ip):
                Button(confirmation.confirmTitle, role: .destructive) {
                    ipInputError = nil
                    deviceIPInput = ip
                    store.setTunnelConfig(deviceIP: ip, useInternalWG: false)
                }
                Button("Cancel", role: .cancel) {}
            case .stopLocalServer:
                Button(confirmation.confirmTitle, role: .destructive) {
                    store.toggleWgListener(false)
                }
                Button("Cancel", role: .cancel) {}
            }
        } message: { confirmation in
            Text(confirmation.message)
        }
    }

    private var cautionBannerSection: some View {
        Section {
            HStack(alignment: .top, spacing: PinLockDesign.Spacing.small) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title3)
                    .foregroundStyle(.orange)
                    .padding(.top, 2)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Change With Caution")
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Defaults (Port 49152, Subnet 10.7.0.1, Clash Mi) work for nearly everyone. Changing values here to mismatched numbers can break location locking until restored.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, PinLockDesign.Spacing.xxSmall)
        }
    }

    private var pairingToolsSection: some View {
        Section {
            Button {
                pendingConfirmation = .pairOnDevice
            } label: {
                HStack {
                    Label(
                        store.status.state == "pairing"
                            ? "Pairing (waiting up to 12s)…"
                            : "Pair Directly On-Device (Experimental)",
                        systemImage: "link.badge.plus"
                    )
                    if store.status.state == "pairing" {
                        Spacer()
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
            .disabled(store.status.state == "pairing" || store.isLockActive)

            if store.isLockActive {
                Text("Reset your active location lock before running on-device pairing.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if store.status.state == "pairing" {
                HStack(spacing: PinLockDesign.Spacing.xSmall) {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.status.message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if let feedback = store.lastPairingFeedback {
                HStack(alignment: .top, spacing: PinLockDesign.Spacing.xSmall) {
                    Image(systemName: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(feedback.isError ? .red : .green)
                    Text(feedback.message)
                        .font(.caption)
                        .foregroundStyle(feedback.isError ? .red : .green)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text("Caution: On-device pairing rarely shows a prompt on iOS 26/27 and automatically times out after 12s. Use 1-click USB PinLock-Setup on your computer instead.")
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)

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
                    let trimmed = rpPortInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard let port = UInt16(trimmed), port > 0 else {
                        portInputError = "Invalid port. Enter a number between 1 and 65535 (default is 49152)."
                        store.errorHaptic += 1
                        return
                    }
                    portInputError = nil
                    if port == store.status.rp_port {
                        store.selectionHaptic += 1
                    } else {
                        pendingConfirmation = .savePort(port)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if let portInputError {
                Text(portInputError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if store.status.rp_port != 49152 {
                Button("Reset Port to Default (49152)") {
                    focusedField = nil
                    portInputError = nil
                    rpPortInput = "49152"
                    store.setRpPort(49152)
                }
                .foregroundStyle(.orange)
            }

            Text("Caution: Leave at 49152 unless Local Service Discovery detects another port. The wrong port prevents PinLock from connecting.")
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Local Service Discovery")
                        .font(.subheadline)
                    Text(store.bonjourStatusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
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
        let modeBinding = Binding<Bool>(
            get: { store.status.use_internal_wg },
            set: { newValue in
                guard newValue != store.status.use_internal_wg else { return }
                pendingConfirmation = .switchVpnMode(newValue)
            }
        )

        let currentPreset = presetForIP(store.status.device_ip, internalWg: store.status.use_internal_wg)
        let subnetBinding = Binding<String>(
            get: { currentPreset },
            set: { newPreset in
                guard newPreset != "custom", newPreset != store.status.device_ip else { return }
                pendingConfirmation = .switchSubnet(newPreset)
            }
        )

        return Section {
            Picker("Loopback VPN Mode", selection: modeBinding) {
                Text("Clash Mi / External Loopback").tag(false)
                Text("WireGuard (Built-in Server)").tag(true)
            }

            Picker("Tunnel Subnet", selection: subnetBinding) {
                Text("Standard (10.7.0.1)").tag("10.7.0.1")
                Text("School / Enterprise Safe (198.19.0.1)").tag("198.19.0.1")
                if !store.status.use_internal_wg && currentPreset == "custom" {
                    Text("Custom (\(store.status.device_ip))").tag("custom")
                }
            }

            Text(
                store.status.use_internal_wg
                    ? "Caution: After changing mode or subnet, turn OFF old tunnels, delete the old PinLock tunnel in WireGuard, and re-send Config to WireGuard."
                    : "Caution: After changing mode or subnet, re-send PinLock-ClashMi.yaml to Clash Mi (import with No Overwrite) and restart the tunnel."
            )
            .font(.caption)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)

            if store.status.use_internal_wg {
                LabeledContent("Local Loopback Server") {
                    Text(store.status.wg_running ? "Listening (:\(store.status.wg_port))" : "Stopped")
                        .foregroundStyle(store.status.wg_running ? .green : .secondary)
                        .font(.subheadline.bold())
                }

                Button(role: store.status.wg_running ? .destructive : nil) {
                    if store.status.wg_running {
                        pendingConfirmation = .stopLocalServer
                    } else {
                        store.toggleWgListener(true)
                    }
                } label: {
                    Label(
                        store.status.wg_running ? "Stop Local Server" : "Start Local Server",
                        systemImage: store.status.wg_running ? "stop.circle" : "play.circle"
                    )
                }

                Text("Caution: Leave the local loopback server running whenever using WireGuard mode.")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack {
                    Text("Custom Tunnel IP")
                    Spacer()
                    TextField("10.7.0.1", text: $deviceIPInput)
                        .keyboardType(.numbersAndPunctuation)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 130)
                        .focused($focusedField, equals: .ip)
                }

                Button("Save Custom Tunnel IP") {
                    focusedField = nil
                    let trimmed = deviceIPInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let err = tunnelIPValidationError(trimmed) {
                        ipInputError = err
                        store.errorHaptic += 1
                        return
                    }
                    ipInputError = nil
                    if trimmed == store.status.device_ip {
                        store.selectionHaptic += 1
                    } else {
                        pendingConfirmation = .saveCustomIP(trimmed)
                    }
                }

                if let ipInputError {
                    Text(ipInputError)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if store.status.device_ip != "10.7.0.1" {
                    Button("Reset Tunnel IP to Default (10.7.0.1)") {
                        focusedField = nil
                        ipInputError = nil
                        deviceIPInput = "10.7.0.1"
                        store.setTunnelConfig(deviceIP: "10.7.0.1", useInternalWG: false)
                    }
                    .foregroundStyle(.orange)
                }

                Text("Caution: Only change from 10.7.0.1 / 198.19.0.1 if advised. Avoid 198.18.x.x (Clash Mi Fake-IP) or your Wi-Fi network range.")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("Tunnel Engine")
        } footer: {
            Text("198.19.0.1 avoids 10.x.x.x school/corporate Wi-Fi conflicts and Clash Mi's 198.18.0.0/16 Fake-IP range.")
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
