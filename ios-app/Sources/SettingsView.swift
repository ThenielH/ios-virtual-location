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
    @State private var copiedConfig = false
    @State private var showLaunchReminders = true
    @State private var didAppear = false
    @State private var resetCopyTask: Task<Void, Never>?

    private enum ActiveSettingsSheet: String, Identifiable {
        case onboarding
        case disclaimers

        var id: String { rawValue }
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
            .onAppear {
                didAppear = false
                showLaunchReminders = !store.hideStartupDisclaimers
                didAppear = true
            }
            .onChange(of: store.hideStartupDisclaimers) { _, hidden in
                showLaunchReminders = !hidden
            }
            .onDisappear {
                resetCopyTask?.cancel()
            }
        }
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
                    Text(
                        store.isReadyToLock
                            ? "Pairing file installed. Connect to standard Wi-Fi and keep PinLock ON in WireGuard."
                            : "Import PinLock.rppairing below, then turn PinLock ON in WireGuard."
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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
                showPairingImporter = true
            } label: {
                Label(
                    store.isReadyToLock ? "Replace Pairing File (.rppairing)" : "Import Pairing File (.rppairing)",
                    systemImage: "doc.badge.plus"
                )
            }

            if let url = store.exportWgConfigURL() {
                ShareLink(item: url) {
                    Label("Send Config to WireGuard", systemImage: "square.and.arrow.up")
                }
            }

            Button {
                resetCopyTask?.cancel()
                store.copyWgConfig()
                copiedConfig = true
                resetCopyTask = Task {
                    try? await Task.sleep(for: .seconds(2))
                    guard !Task.isCancelled else { return }
                    copiedConfig = false
                }
            } label: {
                Label(
                    copiedConfig ? "Copied WireGuard Config" : "Copy WireGuard Config",
                    systemImage: copiedConfig ? "checkmark.circle.fill" : "doc.on.doc"
                )
                .foregroundStyle(copiedConfig ? .green : .accentColor)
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
                store.forceResetGPS()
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
            Text("Set Location to 'Always' and keep the PinLock switch ON in the WireGuard app so your pin does not drop when you lock your screen.")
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
                    Text(store.status.ddi_message)
                        .font(.caption)
                        .foregroundStyle(store.status.ddi_status == "error" ? .red : .secondary)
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
            Text("Caches Apple's ~70 MB Developer Disk Image on your iPhone so PinLock doesn't re-download it from GitHub. This does not enable connecting during SOS, Airplane Mode, or cellular-only — standard Wi-Fi is still required to activate WireGuard, connect Remote Pairing, and verify with Apple once after a reboot.")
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

            DisclosureGroup("Why does PinLock need Wi-Fi (and fail on SOS, cellular, or school Wi-Fi)?") {
                Text("Official WireGuard refuses to activate from OFF when there is no internet (SOS / Airplane Mode), and Apple's iOS 26/27 Remote Pairing service is built for local Wi-Fi rather than cellular data alone. School or corporate Wi-Fi often uses 10.x.x.x subnets or blocks local routing — try switching Tunnel Subnet to 198.18.0.1 in Settings → Advanced & Diagnostics (and re-send the WireGuard config), or connect to standard Wi-Fi / another phone's Personal Hotspot. To hold a pin through a dead zone, lock while on Wi-Fi first and keep WireGuard ON.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, PinLockDesign.Spacing.xxSmall)
            }

            DisclosureGroup("When does my pinned location reset?") {
                Text("Only when you tap Reset, swipe PinLock closed in the App Switcher, turn WireGuard off, or restart your phone. You can unplug USB, switch apps, and lock your screen normally.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, PinLockDesign.Spacing.xxSmall)
            }

            DisclosureGroup("How do I refresh after 7 days?") {
                Text("Apps signed with a free Apple ID expire every 7 days (paid Apple Developer accounts last 1 year). Plug your iPhone into your PC and re-import PinLock.ipa using your sideloader (e.g. iLoader). Your pairing file, WireGuard tunnel, and saved places remain intact.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, PinLockDesign.Spacing.xxSmall)
            }

            DisclosureGroup("How do I completely turn off PinLock?") {
                Text("1. Open PinLock and tap Reset (wait for Real GPS to appear).\n2. Swipe PinLock closed in the iOS App Switcher.\n3. Open the WireGuard app and switch PinLock OFF.\n\nPinLock performs a clean GPS reset without injecting old cached coordinates. If you are indoors with weak GPS/Wi-Fi and Apple Maps or Find My takes a moment to re-lock below 100 m accuracy, tap Refresh, step near a window, or toggle Airplane Mode ON for 5 seconds then OFF. If needed, turn WireGuard back ON and tap Force Reset GPS to Real Location above.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, PinLockDesign.Spacing.xxSmall)
            }

            DisclosureGroup("How do I uninstall PinLock from iPhone & Computer?") {
                Text("On iPhone: First reset your location in PinLock while WireGuard is ON. Next, open WireGuard and swipe left to delete the PinLock tunnel (and delete WireGuard if you no longer use it). Then delete the PinLock app from your Home Screen (this also removes its pairing file and cached Developer Disk Image), remove the developer profile for the Apple ID you used to sign PinLock in Settings → General → VPN & Device Management, and optionally turn Developer Mode OFF in Settings → Privacy & Security.\n\nOn Windows: Delete PinLock.ipa, PinLock-Setup.exe, and any backup PinLock.rppairing file, then optionally sign out of and uninstall your sideloader (e.g. iLoader) and Apple Devices.\n\nOn macOS: Move PinLock.ipa, PinLock-Setup-macOS.dmg, PinLock-Setup.app (in Applications), and ~/Downloads/PinLock.rppairing to Trash, then optionally sign out of and remove your sideloader.")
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
            Text("On-device pairing, port configuration, WireGuard server controls, and troubleshooting logs.")
        }
    }
}
