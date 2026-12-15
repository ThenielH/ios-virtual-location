import SwiftUI

struct StatusPillView: View {
    @Environment(PinLockStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let action: () -> Void

    private var indicatorColor: Color {
        switch store.status.state {
        case "locked":
            return .green
        case "reconnecting", "starting_vpn", "connecting", "mounting_ddi", "pairing", "resetting":
            return .orange
        case "error":
            return .red
        default:
            return .secondary
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        Button(action: action) {
            HStack(spacing: PinLockDesign.Spacing.xSmall) {
                statusIndicator

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: PinLockDesign.Spacing.xxSmall) {
                        Text(store.friendlyStatusTitle)
                            .font(.subheadline.bold())
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        if store.isLocked && !store.isOnline {
                            let isClashMi = store.vpnAppChoice == .clashMi
                            Text(isClashMi ? "OFFLINE" : "NO SIGNAL")
                                .font(.caption2.bold())
                                .foregroundStyle(isClashMi ? .green : .orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background((isClashMi ? Color.green : Color.orange).opacity(0.16), in: Capsule())
                                .fixedSize()
                        }
                    }

                    Text(store.friendlyStatusSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, PinLockDesign.Spacing.medium)
            .padding(.vertical, 10)
            .frame(minHeight: PinLockDesign.Layout.minTouchTarget, alignment: .leading)
            .contentShape(shape)
            .pinLockGlassSurface(cornerRadius: 18, interactive: true, shieldTaps: false)
        }
        .buttonStyle(PinLockPressButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(store.friendlyStatusTitle), \(store.friendlyStatusSubtitle)")
        .accessibilityHint("Opens PinLock setup and status")
    }

    @ViewBuilder
    private var statusIndicator: some View {
        if store.isBusy {
            ProgressView()
                .controlSize(.small)
                .tint(indicatorColor)
        } else if store.isLocked && !reduceMotion {
            PhaseAnimator([false, true]) { isExpanded in
                ZStack {
                    Circle()
                        .fill(indicatorColor.opacity(isExpanded ? 0.18 : 0.38))
                        .frame(width: 18, height: 18)
                        .scaleEffect(isExpanded ? 1.25 : 0.9)
                    Circle()
                        .fill(indicatorColor)
                        .frame(width: 10, height: 10)
                }
            } animation: { _ in
                .easeInOut(duration: 1.2)
            }
        } else {
            Circle()
                .fill(indicatorColor)
                .frame(width: 10, height: 10)
        }
    }
}
