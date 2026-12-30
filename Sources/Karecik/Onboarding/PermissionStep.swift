import SwiftUI

struct PermissionStep: View {
    var model: OnboardingModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Let Karecik see your screen")
                .font(.system(size: 26, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text("macOS calls this Screen Recording. Karecik looks only when you start a capture, and pictures stay on this Mac unless you send them somewhere.")
                .font(.system(size: 14)).lineSpacing(3).foregroundStyle(.secondary)
                .padding(.top, Theme.s3)
            action.frame(height: 88, alignment: .topLeading).padding(.top, Theme.s6)
        }
        .fixedSize(horizontal: false, vertical: true)
        .task { await model.pollPermission() }
    }

    @ViewBuilder private var action: some View {
        if model.granted {
            Label { Text("Allowed. You are all set.") } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
                .font(.system(size: 14, weight: .semibold))
                .frame(height: 34)
                .transition(.scale(scale: 0.8, anchor: .leading).combined(with: .opacity))
        } else {
            VStack(alignment: .leading, spacing: Theme.s4) {
                Button("Open System Settings") {
                    // Asking first puts Karecik into the list, so there is a switch to turn on.
                    Permissions.requestScreenRecording()
                    Permissions.openSettings(.screenRecording)
                }
                .buttonStyle(.pill())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Already on? macOS may want a fresh start.").foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Reopen Karecik") { Permissions.relaunch() }
                        .buttonStyle(.plain).fontWeight(.semibold).underline()
                }
                .font(.system(size: 12))
            }
        }
    }
}

/// A drawn System Settings list whose switch gets turned on, again and again until it really is.
struct SwitchScene: View {
    var granted: Bool
    var frozen: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    private let loop = 4.4

    var body: some View {
        Playhead(frozen: frozen ?? (reduceMotion ? 3 : nil)) { time in
            let t = time.truncatingRemainder(dividingBy: loop)
            let on = granted ? 1 : Motion.smooth(Motion.ramp(t, 1.65, 1.85)) * (1 - Motion.smooth(Motion.ramp(t, 4.1, 4.3)))
            let approach = Motion.smooth(Motion.ramp(t, 0.5, 1.45))
            let leave = Motion.smooth(Motion.ramp(t, 2.3, 3.1))
            card(on: on)
                .overlay(alignment: .topLeading) {
                    if !granted {
                        PointerMark(pressed: t > 1.55 && t < 1.75)
                            .offset(x: 200 + 65 * approach + 26 * leave, y: 236 - 120 * approach + 96 * leave)
                            .opacity(Motion.ramp(t, 0.3, 0.6) * (1 - Motion.ramp(t, 2.8, 3.1)))
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if granted {
                        Image(systemName: "checkmark").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 44, height: 44).background(.green, in: Circle())
                            .overlay(Circle().strokeBorder(cardColor, lineWidth: 4))
                            .offset(x: 16, y: -16)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }

    private var cardColor: Color { scheme == .dark ? Color(white: 0.16) : .white }

    private func card(on: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Screen Recording").font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, Theme.s4).frame(height: 48)
            Divider()
            placeholder(width: 92, on: true)
            Divider().padding(.leading, 52)
            HStack(spacing: Theme.s3) {
                BrandTile(size: 24)
                Text(verbatim: "Karecik").font(.system(size: 13, weight: .medium))
                Spacer()
                DrawnSwitch(on: on, color: Theme.ember)
            }
            .padding(.horizontal, Theme.s4).frame(height: 52)
            .background(Theme.ember.opacity(0.1))
            Divider().padding(.leading, 52)
            placeholder(width: 64, on: false)
        }
        .frame(width: 296)
        .background(cardColor)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 24, y: 12)
    }

    private func placeholder(width: CGFloat, on: Bool) -> some View {
        HStack(spacing: Theme.s3) {
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.primary.opacity(0.12)).frame(width: 24, height: 24)
            Capsule().fill(.primary.opacity(0.12)).frame(width: width, height: 8)
            Spacer()
            DrawnSwitch(on: on ? 1 : 0, color: .primary.opacity(0.28))
        }
        .padding(.horizontal, Theme.s4).frame(height: 52)
    }
}

private struct DrawnSwitch: View {
    var on: Double
    var color: Color
    var body: some View {
        Capsule().fill(.primary.opacity(0.14))
            .overlay(Capsule().fill(color).opacity(on))
            .frame(width: 34, height: 20)
            .overlay(alignment: .leading) {
                Circle().fill(.white).shadow(color: .black.opacity(0.2), radius: 1, y: 0.5)
                    .frame(width: 16, height: 16).offset(x: 2 + 14 * on)
            }
    }
}
