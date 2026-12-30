import SwiftUI

struct AboutPane: View {
    @State private var pose = BrandPose()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Button(action: blink) {
                BrandMark(pose, squareColor: Theme.ember).frame(width: 128, height: 128).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Karecik")
            Text(verbatim: "Karecik").font(.system(size: 30, weight: .bold)).padding(.top, 20)
            Text("Version \(AppInfo.version)").foregroundStyle(.secondary).padding(.top, 2)
            Text("“Little frame” in Turkish. A free, open source screenshot app that keeps to itself.")
                .multilineTextAlignment(.center).frame(width: 320).padding(.top, Theme.s4)
            HStack(spacing: Theme.s2) {
                Link(destination: AppInfo.repository) { Text("Source on GitHub").underline() }
                Text(verbatim: "·").foregroundStyle(.tertiary)
                Link(destination: AppInfo.repository.appending(path: "blob/main/LICENSE")) { Text("GNU GPL v3").underline() }
            }
            .foregroundStyle(.primary)
            .padding(.top, 20)
            Button("Welcome Tour") { OnboardingController.show() }.padding(.top, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onContinuousHover(coordinateSpace: .local) { phase in
            guard !reduceMotion else { return }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.7)) {
                if case .active(let p) = phase {
                    pose.lean = CGVector(dx: tanh((p.x - 280) / 200), dy: tanh((p.y - 200) / 200))
                } else { pose.lean = .zero }
            }
        }
        .task {
            // Says hello once: the little square runs its lap and the shutter blinks.
            guard !reduceMotion, !CommandLine.arguments.contains("--snapshot") else { return }
            pose.slide = 0
            try? await Task.sleep(for: .seconds(0.35))
            withAnimation(.spring(response: 0.6, dampingFraction: 0.72)) { pose.slide = 1 }
            try? await Task.sleep(for: .seconds(0.75))
            blink()
        }
    }

    private func blink() {
        guard !reduceMotion else { return }
        withAnimation(.easeIn(duration: 0.09)) { pose.blink = 1 } completion: {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { pose.blink = 0 }
        }
    }
}
