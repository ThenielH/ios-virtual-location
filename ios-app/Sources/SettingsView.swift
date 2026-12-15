import CoreLocation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(PinLockStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var showPairingImporter = false
    @State private var activeSettingsSheet: ActiveSettingsSheet?
    @State private var sharePayload: VpnSharePayload?
    @State private var pendingConfirmation: SettingsConfirmation?
    @State private var showLaunchReminders = true
    @State private var didAppear = false

    private enum ActiveSettingsSheet: String, Identifiable {
        case onboarding
        case disclaimers

        var id: String { rawValue }
    }

    private enum SettingsConfirmation: Identifiable {
        case replacePairingFile
        case switchVpnApp(VpnAppChoice)
        case forceResetGPS

        var id: String {
            switch self {
            case .replacePairingFile: return "replace_pairing"
            case .switchVpnApp(let choice): return "switch_vpn_\(choice.rawValue)"
            case .forceResetGPS: return "force_reset_gps"
            }
        }

        var title: String {
            switch self {
            case .replacePairingFile:
                return "Replace Working Pairing File?"
            case .switchVpnApp(let choice):
                return "Switch Loopback VPN to \(choice.shortName)?"
            case .forceResetGPS:
                return "Force Reset to Real GPS?"
            }
        }

        var message: String {
            switch self {
            case .replacePairingFile:
                return "Caution: Replacing a working pairing file with the wrong file will stop PinLock from connecting until you re-import a valid PinLock.rppairing from PinLock-Setup."
            case .switchVpnApp(let choice):
                return "Caution: Switching VPN apps stops locking until you turn OFF the old VPN tunnel, send the new config to \(choice.shortName), and switch PinLock ON there."
            case .forceResetGPS:
                return "Immediately clears your active virtual pin and returns your iPhone to its real GPS location."
            }
        }
    }

    private var isConfirmationPresented: Binding<Bool> {
        Binding(
            get: { pendingConfirmation != nil },
            set: { if !$0 { pendingConfirmation = nil } }
        )
    }

    private var alwaysLocationGranted: Bool {
        store.locationAuthStatus == .authorizedAlways
    }

    var body: some View {
        NavigationStack {
            Form {
                readinessSummarySection
                connectionSetupSection
                developerImageCacheSection
                disclaimersSection
                helpFaqSection
                advancedSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showPairingImporter,
                allowedContentTypes: [.data, .propertyList, .item],
                allowsMultipleSelection: false
            ) { result in
                if case let .success(urls) = result, let first = urls.first {
                    store.importPairingFile(from: first)
                }
            }
            .sheet(item: $activeSettingsSheet) { sheet in
                switch sheet {
                case .onboarding:
                    OnboardingView()
                case .disclaimers:
                    DisclaimersSheetView()
                }
            }
            .pinLockSharePresenter(payload: $sharePayload) { completedPayload, completed in
                if completed {
                    store.markVpnConfigSent(for: completedPayload.choice)
                }
            }
            .alert(pendingConfirmation?.title ?? "", isPresented: isConfirmationPresented, presenting: pendingConfirmation) { confirmation in
                switch confirmation {
                case .replacePairingFile:
                    Button("Choose New File", role: .destructive) {
                        showPairingImporter = true
                    }
                    Button("Cancel", role: .cancel) {}
                case .switchVpnApp(let choice):
                    Button("Switch to \(choice.shortName)") {
                        store.selectVpnApp(choice)
                    }
                    Button("Cancel", role: .cancel) {}
                case .forceResetGPS:
                    Button("Reset GPS Now", role: .destructive) {
                        store.forceResetGPS()
                    }
                    Button("Cancel", role: .cancel) {}
                }
            } message: { confirmation in
                Text(confirmation.message)
            }
            .onAppear {
                didAppear = false
                showLaunchReminders = !store.hideStartupDisclaimers
                didAppear = true
            }
            .onChange(of: store.hideStartupDisclaimers) { _, hidden in
                showLaunchReminders = !hidden
            }
        }
    }

    private func presentConfigShareSheet() {
        let choice = store.vpnAppChoice
        let url = choice == .clashMi ? store.exportClashMiConfigURL() : store.exportWgConfigURL()
        guard let url else {
            store.errorHaptic += 1
            store.showToast("Could Not Create Config", subtitle: "Try restarting PinLock", icon: "xmark.circle.fill", style: .error)
            return
        }
        store.selectionHaptic += 1
        sharePayload = VpnSharePayload(url: url, choice: choice)
    }

    private var readinessSummarySection: some View {
        Section {
            HStack(spacing: PinLockDesign.Spacing.small) {
                Image(systemName: store.isReadyToLock ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(store.isReadyToLock ? .green : .orange)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(store.isReadyToLock ? "Ready to Lock" : "Setup Almost Done")
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(
                        store.isReadyToLock
                            ? "Pairing file installed. Keep PinLock ON in \(store.vpnAppChoice.shortName) when locking."
                            : "Import PinLock.rppairing below, then turn PinLock ON in \(store.vpnAppChoice.shortName)."
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, PinLockDesign.Spacing.xxSmall)
        }
    }

    private var connectionSetupSection: some View {
        Section {
            LabeledContent("Device Pairing") {
                HStack(spacing: PinLockDesign.Spacing.xSmall) {
                    Image(systemName: store.isReadyToLock ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(store.isReadyToLock ? .green : .orange)
                    Text(store.isReadyToLock ? "Ready" : "Missing")
                        .foregroundStyle(store.isReadyToLock ? .green : .orange)
                }
                .font(.subheadline.bold())
            }

            Button {
                if store.isReadyToLock {
                    pendingConfirmation = .replacePairingFile
                } else {
                    showPairingImporter = true
                }
            } label: {
                Label(
                    store.isReadyToLock ? "Replace Pairing File (.rppairing)" : "Import Pairing File (.rppairing)",
                    systemImage: "doc.badge.plus"
                )
            }

            let vpnChoiceBinding = Binding<VpnAppChoice>(
                get: { store.vpnAppChoice },
                set: { newChoice in
                    guard newChoice != store.vpnAppChoice else { return }
                    if store.isReadyToLock || store.hasSentCurrentVpnConfig || store.isLockActive {
                        pendingConfirmation = .switchVpnApp(newChoice)
                    } else {
                        store.selectVpnApp(newChoice)
                    }
                }
            )
            Picker("Loopback VPN App", selection: vpnChoiceBinding) {
                ForEach(VpnAppChoice.allCases) { choice in
                    Text(choice.displayName).tag(choice)
                }
            }

            Button {
                presentConfigShareSheet()
            } label: {
                Label(
                    store.vpnAppChoice == .clashMi ? "Send Config to Clash Mi" : "Send Config to WireGuard",
                    systemImage: "square.and.arrow.up"
                )
            }

            if store.vpnAppChoice == .clashMi {
                Text("Recommended: Activates offline (SOS / Airplane Mode) and on cellular once the Developer Image is mounted after a reboot. In Clash Mi, import with No Overwrite and switch the tunnel ON.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Caution: WireGuard refuses to activate during SOS/no-service and often fails on cellular. Switching VPN apps requires turning OFF the previous tunnel and re-importing the new config.")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            LabeledContent("Background Location") {
                Text(backgroundPermissionLabel)
                    .font(.subheadline.bold())
                    .foregroundStyle(alwaysLocationGranted ? .green : .orange)
            }

            if !alwaysLocationGranted {
                Button {
                    store.selectionHaptic += 1
                    if store.locationAuthStatus == .notDetermined {
                        store.keepAlive.requestLocationPermission()
                    } else if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Label(
                        store.locationAuthStatus == .notDetermined
                            ? "Allow Background Location"
                            : "Open iOS Settings → Set to Always",
                        systemImage: "location.fill"
                    )
                }
            }

            Button(role: .destructive) {
                if store.isLockActive {
                    pendingConfirmation = .forceResetGPS
                } else {
                    store.forceResetGPS()
                }
            } label: {
                HStack {
                    Label(
                        store.status.state == "resetting"
                            ? "Resetting to Real GPS…"
                            : "Force Reset GPS to Real Location",
                        systemImage: "location.slash"
                    )
                    if store.status.state == "resetting" {
                        Spacer()
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
            .disabled(store.status.state == "resetting")
        } header: {
            Text("Connection Essentials")
        } footer: {
            Text("Set Location to 'Always' and keep the PinLock profile ON in \(store.vpnAppChoice.shortName) so your pin does not drop when you lock your screen.")
        }
    }

    private var backgroundPermissionLabel: String {
        switch store.locationAuthStatus {
        case .authorizedAlways:
            return "Always"
        case .authorizedWhenInUse:
            return "When In Use"
        case .denied, .restricted:
            return "Blocked"
        default:
            return "Not Set"
        }
    }

    private var developerImageCacheSection: some View {
        Section {
            HStack(spacing: PinLockDesign.Spacing.small) {
                if store.status.ddi_status == "downloading" {
                    ProgressView()
                } else {
                    Image(systemName: store.status.has_cached_ddi ? "checkmark.circle.fill" : "icloud.and.arrow.down")
                        .foregroundStyle(store.status.has_cached_ddi ? .green : .orange)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(store.status.has_cached_ddi ? "Developer Image Cached" : "Cache Developer Image (~70 MB)")
                        .font(.subheadline.bold())
                        .fixedSize(horizontal: false, vertical: true)
                    Text(store.status.ddi_message)
                        .font(.caption)
                        .foregroundStyle(store.status.ddi_status == "error" ? .red : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !store.status.has_cached_ddi {
                Button {
                    store.downloadDdi()
                } label: {
                    HStack {
                        Label(
                            store.status.ddi_status == "downloading"
                                ? "Downloading Developer Image…"
                                : "Download Developer Image (~70 MB)",
                            systemImage: "arrow.down.circle.fill"
                        )
                        if store.status.ddi_status == "downloading" {
                            Spacer()
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                }
                .disabled(store.status.ddi_status == "downloading")
            }
        } header: {
            Text("Developer Disk Image Cache")
        } footer: {
            Text("Caches Apple's ~70 MB Developer Disk Image on your iPhone so PinLock doesn't re-download it from GitHub. With Clash Mi, once mounted after a reboot (which needs brief internet once to verify with Apple), PinLock works offline in SOS, Airplane Mode, subways, and on cellular. (WireGuard still requires standard Wi-Fi.)")
        }
    }

    private var disclaimersSection: some View {
        Section {
            ForEach(PinLockDisclaimer.all) { item in
                DisclosureGroup {
                    Text(item.detailedDescription)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, PinLockDesign.Spacing.xxSmall)
                } label: {
                    Label(item.title, systemImage: item.icon)
                        .foregroundStyle(.primary)
                }
            }

            Toggle("Show Reminders on Launch", isOn: $showLaunchReminders)
                .onChange(of: showLaunchReminders) { _, newValue in
                    guard didAppear, newValue != !store.hideStartupDisclaimers else { return }
                    store.setShowDisclaimersOnLaunch(newValue)
                }

            Button {
                store.selectionHaptic += 1
                activeSettingsSheet = .disclaimers
            } label: {
                Label("Preview Launch Pop-Up", systemImage: "rectangle.stack.badge.person.crop")
            }
        } header: {
            Text("Important Disclaimers & Reminders")
        } footer: {
            Text("Detailed limitations and tips. Launch reminders return after a full app restart unless turned off above.")
        }
    }

    private var helpFaqSection: some View {
        Section {
            Button {
                store.selectionHaptic += 1
                activeSettingsSheet = .onboarding
            } label: {
                Label("Open 3-Step Setup Guide", systemImage: "book.pages")
            }

            DisclosureGroup("Why is Clash Mi recommended & how does offline mode work?") {
                Text("Clash Mi (free on the App Store) uses a native Mihomo loopback TUN (loopback-address), so unlike WireGuard it does NOT block activation when there is no internet and doesn't fail on WireGuard's local UDP listener over cellular.\n\nHow offline mode actually works: (1) Import PinLock-ClashMi.yaml into Clash Mi with No Overwrite and switch it ON. (2) After a full iPhone reboot, brief internet (Wi-Fi or cellular) is needed once so iOS can verify/mount Apple's Developer Disk Image (pre-caching the 70 MB image above saves re-downloading it). (3) After that single boot mount, Clash Mi works offline in SOS, Airplane Mode, subways, and on cellular. On restricted 10.x.x.x school/corporate Wi-Fi, try switching Tunnel Subnet to 198.19.0.1 in Settings → Advanced & Diagnostics and re-exporting.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, PinLockDesign.Spacing.xxSmall)
            }

            DisclosureGroup("When does my pinned location reset?") {
                Text("Only when you tap Reset, swipe PinLock closed in the App Switcher, turn Clash Mi (or WireGuard) off, or restart your phone. You can unplug USB, switch apps, and lock your screen normally.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, PinLockDesign.Spacing.xxSmall)
            }

            DisclosureGroup("How do I refresh after 7 days?") {
                Text("Apps signed with a free Apple ID expire every 7 days (paid Apple Developer accounts last 1 year). Plug your iPhone into your PC and re-import PinLock.ipa using your sideloader (e.g. iLoader). Your pairing file, Clash Mi / WireGuard config, and saved places remain intact.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, PinLockDesign.Spacing.xxSmall)
            }

            DisclosureGroup("How do I completely turn off PinLock?") {
                Text("1. Open PinLock and tap Reset (wait for Real GPS to appear).\n2. Swipe PinLock closed in the iOS App Switcher.\n3. Open Clash Mi (or WireGuard) and switch PinLock OFF.\n\nPinLock performs a clean GPS reset without injecting old cached coordinates. If you are indoors with weak GPS/Wi-Fi and Apple Maps or Find My takes a moment to re-lock below 100 m accuracy, tap Refresh, step near a window, or toggle Airplane Mode ON for 5 seconds then OFF. If needed, turn Clash Mi (or WireGuard) back ON and tap Force Reset GPS to Real Location above.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, PinLockDesign.Spacing.xxSmall)
            }

            DisclosureGroup("How do I uninstall PinLock from iPhone & Computer?") {
                Text("On iPhone: First reset your location in PinLock while Clash Mi (or WireGuard) is ON. Next, open Clash Mi and delete the PinLock profile (or swipe left on PinLock in WireGuard to delete the tunnel, and delete the VPN app if unused). Then delete the PinLock app from your Home Screen (this also removes its pairing file and cached Developer Disk Image), remove the developer profile for the Apple ID you used to sign PinLock in Settings → General → VPN & Device Management, and optionally turn Developer Mode OFF in Settings → Privacy & Security.\n\nOn Windows: Delete PinLock.ipa, PinLock-Setup.exe, and any backup PinLock.rppairing file, then optionally sign out of and uninstall your sideloader (e.g. iLoader) and Apple Devices.\n\nOn macOS: Move PinLock.ipa, PinLock-Setup-macOS.dmg, PinLock-Setup.app (in Applications), and ~/Downloads/PinLock.rppairing to Trash, then optionally sign out of and remove your sideloader.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, PinLockDesign.Spacing.xxSmall)
            }
        } header: {
            Text("Help & FAQ")
        }
    }

    private var advancedSection: some View {
        Section {
            NavigationLink {
                AdvancedSettingsView()
            } label: {
                Label("Advanced & Diagnostics", systemImage: "wrench.and.screwdriver")
            }
        } footer: {
            Text("On-device pairing, port configuration, tunnel subnet settings, and troubleshooting logs.")
        }
    }
}
