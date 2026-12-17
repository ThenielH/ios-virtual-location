import CoreLocation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct OnboardingView: View {
    @Environment(PinLockStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var showPairingImporter = false
    @State private var sharePayload: VpnSharePayload?

    private var alwaysLocationGranted: Bool {
        store.locationAuthStatus == .authorizedAlways
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PinLockDesign.Spacing.large) {
                    headerBanner
                    stepOneCard
                    stepTwoCard
                    stepThreeCard
                }
                .padding(PinLockDesign.Spacing.medium)
            }
            .safeAreaInset(edge: .bottom) {
                bottomContinueBar
            }
            .navigationTitle("Quick Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip") {
                        store.markOnboardingSeen()
                        dismiss()
                    }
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
            .pinLockSharePresenter(payload: $sharePayload) { completedPayload, completed in
                if completed {
                    store.markVpnConfigSent(for: completedPayload.choice)
                }
            }
        }
    }

    private var headerBanner: some View {
        VStack(alignment: .leading, spacing: PinLockDesign.Spacing.xSmall) {
            Label("Pin Your Location Anywhere", systemImage: "lock.shield.fill")
                .font(.title2.bold())
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Text("Set up these 3 items once to pin your iPhone's GPS wirelessly — works offline (SOS / Airplane Mode) and on cellular with Clash Mi.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PinLockDesign.Spacing.medium)
        .background(.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: PinLockDesign.Radius.card))
    }

    private var stepOneCard: some View {
        OnboardingStepCard(
            number: 1,
            title: "Add Pairing File",
            subtitle: "Import the PinLock.rppairing file sent from your PC.",
            isComplete: store.isReadyToLock,
            statusLabel: store.isReadyToLock ? "Paired" : "Required"
        ) {
            Button {
                showPairingImporter = true
            } label: {
                Label(
                    store.isReadyToLock ? "Replace Pairing File" : "Choose PinLock.rppairing",
                    systemImage: "doc.badge.plus"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.isReadyToLock ? .green : .blue)
            .frame(minHeight: PinLockDesign.Layout.minTouchTarget)
        }
    }

    private var stepTwoCard: some View {
        let isClashMi = store.vpnAppChoice == .clashMi
        let isSent = store.hasSentCurrentVpnConfig
        let vpnChoiceBinding = Binding<VpnAppChoice>(
            get: { store.vpnAppChoice },
            set: { store.selectVpnApp($0) }
        )

        return OnboardingStepCard(
            number: 2,
            title: "Turn On Loopback VPN",
            subtitle: isClashMi
                ? "Recommended: Clash Mi runs a native on-device loopback TUN that activates even offline (SOS / Airplane Mode) and on cellular. Import PinLock-ClashMi.yaml with No Overwrite and switch it ON."
                : "WireGuard fallback: requires standard Wi-Fi and refuses to turn ON during SOS. Switch to Clash Mi below for offline & cellular support.",
            isComplete: isSent,
            statusLabel: isSent ? "Sent" : (isClashMi ? "Offline Ready" : "Wi-Fi Only")
        ) {
            VStack(alignment: .leading, spacing: PinLockDesign.Spacing.xSmall) {
                Picker("VPN App", selection: vpnChoiceBinding) {
                    Text("Clash Mi").tag(VpnAppChoice.clashMi)
                    Text("WireGuard").tag(VpnAppChoice.wireguard)
                }
                .pickerStyle(.segmented)

                if isSent {
                    Label(
                        "Config sent — make sure PinLock is ON in \(store.vpnAppChoice.shortName)",
                        systemImage: "checkmark.circle.fill"
                    )
                    .font(.subheadline.bold())
                    .foregroundStyle(.green)
                    .fixedSize(horizontal: false, vertical: true)

                    Button {
                        if isClashMi {
                            launchClashMiImport()
                        } else {
                            presentConfigShareSheet()
                        }
                    } label: {
                        Label(
                            isClashMi ? "Import into Clash Mi Again" : "Send Config Again",
                            systemImage: isClashMi ? "arrow.up.forward.app.fill" : "square.and.arrow.up"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.green)
                    .frame(minHeight: PinLockDesign.Layout.minTouchTarget)

                    if isClashMi {
                        Button {
                            presentConfigShareSheet()
                        } label: {
                            Label("Save .yaml to Files", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.secondary)
                        .frame(minHeight: PinLockDesign.Layout.minTouchTarget)
                    }
                } else {
                    Button {
                        if isClashMi {
                            launchClashMiImport()
                        } else {
                            presentConfigShareSheet()
                        }
                    } label: {
                        Label(
                            isClashMi ? "Import Directly into Clash Mi" : "Send Config to WireGuard",
                            systemImage: isClashMi ? "arrow.up.forward.app.fill" : "square.and.arrow.up"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(minHeight: PinLockDesign.Layout.minTouchTarget)

                    if isClashMi {
                        Button {
                            presentConfigShareSheet()
                        } label: {
                            Label("Save .yaml to Files Instead", systemImage: "square.and.arrow.up")
                                .font(.subheadline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(.secondary)
                        .frame(minHeight: PinLockDesign.Layout.minTouchTarget)
                    }

                    Button {
                        store.markVpnConfigSent(for: store.vpnAppChoice)
                    } label: {
                        Text("I Already Imported It in \(store.vpnAppChoice.shortName)")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.secondary)
                    .frame(minHeight: PinLockDesign.Layout.minTouchTarget)
                }

                if isClashMi {
                    Text("Tap Import Directly into Clash Mi to open Clash Mi automatically (or Save .yaml to Files → Clash Mi → Profiles → + → Import). Pick No Overwrite and switch PinLock ON.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func launchClashMiImport() {
        store.selectionHaptic += 1
        Task {
            let opened = await store.importIntoClashMiDirectly()
            if !opened {
                store.showToast("Save YAML to Files", subtitle: "Then import via Clash Mi → Profiles → +", icon: "folder.badge.plus", style: .info)
                presentConfigShareSheet()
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

    private var stepThreeCard: some View {
        OnboardingStepCard(
            number: 3,
            title: "Allow 'Always' Location",
            subtitle: "Stops iOS from dropping your pin when you lock the screen or switch apps.",
            isComplete: alwaysLocationGranted,
            statusLabel: alwaysLocationGranted ? "Always On" : "Recommended"
        ) {
            if alwaysLocationGranted {
                Label("Background permission enabled", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(.green)
            } else if store.locationAuthStatus == .notDetermined {
                Button("Allow Location Access", systemImage: "location.fill") {
                    store.selectionHaptic += 1
                    store.keepAlive.requestLocationPermission()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity, minHeight: PinLockDesign.Layout.minTouchTarget)
            } else {
                Button("Open Settings → Set to Always", systemImage: "gear") {
                    store.selectionHaptic += 1
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity, minHeight: PinLockDesign.Layout.minTouchTarget)
            }
        }
    }

    private var bottomContinueBar: some View {
        VStack(spacing: PinLockDesign.Spacing.xSmall) {
            Button {
                store.markOnboardingSeen()
                store.selectionHaptic += 1
                dismiss()
            } label: {
                Text(store.isReadyToLock ? "Start Using PinLock" : "Done for Now")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .tint(store.isReadyToLock ? .green : .blue)
        }
        .padding(PinLockDesign.Spacing.medium)
        .background(.regularMaterial)
    }
}

private struct OnboardingStepCard<Actions: View>: View {
    let number: Int
    let title: String
    let subtitle: String
    let isComplete: Bool?
    let statusLabel: String
    @ViewBuilder let actions: Actions

    private var badgeColor: Color {
        switch isComplete {
        case .some(true): return .green
        case .some(false): return .orange
        case .none: return .blue
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PinLockDesign.Spacing.small) {
            HStack(spacing: PinLockDesign.Spacing.small) {
                Text("\(number)")
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(badgeColor, in: Circle())

                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: PinLockDesign.Spacing.xSmall)

                Text(statusLabel)
                    .font(.caption.bold())
                    .foregroundStyle(badgeColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(badgeColor.opacity(0.14), in: Capsule())
                    .fixedSize()
            }

            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            actions
        }
        .padding(PinLockDesign.Spacing.medium)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: PinLockDesign.Radius.control))
    }
}
