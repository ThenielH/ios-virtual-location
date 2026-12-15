import SwiftUI

struct PinLockDisclaimer: Identifiable, Sendable {
    let id: String
    let icon: String
    let tint: Color
    let title: String
    let shortSummary: String
    let detailedDescription: String

    static let all: [PinLockDisclaimer] = [
        PinLockDisclaimer(
            id: "keep_alive",
            icon: "bolt.shield.fill",
            tint: .orange,
            title: "Keep PinLock & Loopback VPN Alive",
            shortSummary: "Swiping PinLock closed, turning Clash Mi (or WireGuard) off, rebooting, or letting a free 7-day certificate expire reverts your phone to real GPS.",
            detailedDescription: "PinLock holds your virtual location through an active on-device loopback tunnel (Clash Mi or WireGuard). Your pin immediately drops back to real GPS if you swipe PinLock away in the App Switcher, switch Clash Mi / WireGuard OFF (or turn on another VPN), restart your iPhone, or let a free Apple ID 7-day signing certificate expire. Set Location permission to Always if you want locks to hold while the screen is off or in other apps."
        ),
        PinLockDisclaimer(
            id: "vpn_choice_and_offline",
            icon: "bolt.horizontal.circle.fill",
            tint: .indigo,
            title: "Clash Mi (Offline) vs. WireGuard (Wi-Fi)",
            shortSummary: "Clash Mi (recommended) activates offline in SOS/Airplane Mode and works on cellular once mounted after a reboot. WireGuard refuses to start during SOS and often fails on cellular.",
            detailedDescription: "Clash Mi uses a native on-device Mihomo TUN loopback (loopback-address), so it handles 10.7.0.1 / 198.19.0.1 reflection directly inside Clash Mi without any remote server or in-app UDP listener. Two key notes for Clash Mi: (1) choose No Overwrite when importing PinLock-ClashMi.yaml so Clash Mi keeps the loopback rules, and (2) after a full iPhone restart, brief internet is still needed once so iOS can verify and mount Apple's Developer Disk Image — after that single boot mount, Clash Mi works offline in SOS, Airplane Mode, subways, and on cellular. Official WireGuard refuses to switch ON with no internet and often drops on cellular or restricted Wi-Fi."
        ),
        PinLockDisclaimer(
            id: "no_jump_protection",
            icon: "airplane.departure",
            tint: .red,
            title: "No Instant \"Jump\" Protection",
            shortSummary: "Pinning far away and tapping Reset moves you back instantly — jumping thousands of miles in 1 second can look unnatural to apps tracking travel history.",
            detailedDescription: "PinLock does not simulate realistic travel speed, routes, or cooldown timers. If you lock a pin across cities or countries and then move the pin or tap Reset, your reported GPS jumps instantaneously, which can look unnatural or flag suspicious-activity checks in apps that log travel history."
        ),
        PinLockDisclaimer(
            id: "gps_only",
            icon: "globe",
            tint: .blue,
            title: "GPS Only — Not an IP / Streaming VPN",
            shortSummary: "Changes your GPS coordinates, not your IP address — streaming apps like Netflix won't change regions, and turning on another VPN disconnects PinLock.",
            detailedDescription: "PinLock's loopback profile only intercepts local Apple pairing traffic inside your iPhone (10.7.0.1/32 or 198.19.0.1/32 — Clash Mi routes everything else DIRECT, and WireGuard loops only that /32 to 127.0.0.1). All normal internet traffic continues using your real Wi-Fi or cellular IP address, so IP-based region checks (such as Netflix catalogs) do not change. Also, iOS allows only one active VPN at a time, so starting another VPN disconnects PinLock."
        ),
        PinLockDisclaimer(
            id: "motion_sensors",
            icon: "figure.walk.motion",
            tint: .purple,
            title: "Stationary Pin (Motion Sensors Unchanged)",
            shortSummary: "Holds a fixed GPS point — pedometer and motion sensors aren't spoofed, so apps like Life360 won't show fake walking or driving movement.",
            detailedDescription: "PinLock overrides system-wide CoreLocation GPS coordinates for all apps, including location-sharing apps, but hardware motion sensors (accelerometer, gyroscope, pedometer), battery/charging state, and nearby Wi-Fi network names are not spoofed."
        ),
        PinLockDisclaimer(
            id: "indoor_reset",
            icon: "location.magnifyingglass",
            tint: .teal,
            title: "Wait for \"Real GPS\" on Reset",
            shortSummary: "Wait until PinLock says Real GPS before turning Clash Mi/WireGuard off. If Maps or Find My lags indoors, enable Wi-Fi or toggle Airplane Mode for 5s.",
            detailedDescription: "PinLock performs a clean GPS reset without injecting old cached coordinates. Always wait for the top status pill to show Real GPS before closing PinLock or switching Clash Mi / WireGuard off. Deep indoors without satellite reception, iOS can briefly fall back to coarse cell-tower accuracy (>100 m), which makes Find My wait until a <=100 m Wi-Fi or GPS fix arrives — tap Refresh, turn Wi-Fi on, step near a window, or toggle Airplane Mode ON for 5 seconds then OFF."
        ),
        PinLockDisclaimer(
            id: "parental_mdm",
            icon: "lock.slash.fill",
            tint: .secondary,
            title: "Parental Locks & Managed Devices",
            shortSummary: "Screen Time or MDM locks blocking app installs, VPNs, Developer Mode, or Location Services will prevent PinLock from installing or running.",
            detailedDescription: "iOS Screen Time (Content & Privacy Restrictions, Downtime, or App Limits) and supervised/MDM profiles override user apps at the system level. Devices with locked app installations, VPN configuration blocks, disabled Developer Mode, or frozen Location Services changes cannot install or maintain PinLock."
        ),
    ]
}

struct DisclaimersSheetView: View {
    @Environment(PinLockStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: PinLockDesign.Spacing.small) {
                    Text("Quick reminders before you pin your location:")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, PinLockDesign.Spacing.xxSmall)

                    ForEach(PinLockDisclaimer.all) { item in
                        disclaimerCard(item)
                    }
                }
                .padding(PinLockDesign.Spacing.medium)
            }
            .safeAreaInset(edge: .bottom) {
                bottomActionsBar
            }
            .navigationTitle("Good to Know")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        store.selectionHaptic += 1
                        store.dismissDisclaimersForThisLaunch()
                        dismiss()
                    }
                }
            }
            .onDisappear {
                if !store.hasDismissedDisclaimersThisLaunch {
                    store.dismissDisclaimersForThisLaunch()
                }
            }
        }
    }

    private func disclaimerCard(_ item: PinLockDisclaimer) -> some View {
        HStack(alignment: .top, spacing: PinLockDesign.Spacing.small) {
            Image(systemName: item.icon)
                .font(.subheadline.bold())
                .foregroundStyle(item.tint)
                .frame(width: 30, height: 30)
                .background(item.tint.opacity(0.14), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(item.shortSummary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PinLockDesign.Spacing.small)
        .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: PinLockDesign.Radius.control)
        )
    }

    private var bottomActionsBar: some View {
        VStack(spacing: PinLockDesign.Spacing.xSmall) {
            HStack(spacing: PinLockDesign.Spacing.xSmall) {
                Button {
                    store.selectionHaptic += 1
                    store.dismissDisclaimersPermanently()
                    dismiss()
                } label: {
                    Text("Don't Show Again")
                        .font(.subheadline.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)

                Button {
                    store.selectionHaptic += 1
                    store.dismissDisclaimersForThisLaunch()
                    dismiss()
                } label: {
                    Text("Got It")
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.borderedProminent)
            }

            Text("Full details & reminders are always available in Settings.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, PinLockDesign.Spacing.medium)
        .padding(.vertical, PinLockDesign.Spacing.small)
        .background(.regularMaterial)
    }
}
