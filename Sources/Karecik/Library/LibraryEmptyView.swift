import SwiftUI

/// The first visit: three little frames fanning out, and how to fill them.
struct LibraryEmptyView: View {
    var shortcut: String
    var capture: () -> Void
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: Theme.s3) {
            ZStack {
                frame.rotationEffect(.degrees(open ? -11 : 0)).offset(x: open ? -52 : 0, y: open ? 10 : 0)
                frame.rotationEffect(.degrees(open ? 11 : 0)).offset(x: open ? 52 : 0, y: open ? 10 : 0)
                frame.overlay { Corners().stroke(Theme.ember, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)).padding(14) }
            }
            .frame(height: 128)
            .accessibilityHidden(true)
            .padding(.bottom, Theme.s3)
            Text("Your little frames will collect here").font(.system(size: 18, weight: .semibold))
            Text("Every capture stays on this Mac, searchable by the words inside it.")
                .foregroundStyle(.secondary)
            Button(action: capture) {
                HStack(spacing: Theme.s2) {
                    Text("Capture an area")
                    Text(shortcut).opacity(0.7)
                }
                .padding(.horizontal, Theme.s2)
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
            .padding(.top, Theme.s2)
        }
        .multilineTextAlignment(.center)
        .padding(Theme.s8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            if reduceMotion { open = true } else { withAnimation(Theme.gentle.delay(0.1)) { open = true } }
        }
    }

    private var frame: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(scheme == .dark ? Color(white: 0.26) : .white)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.primary.opacity(0.1)))
            .shadow(color: .black.opacity(0.09), radius: 9, y: 4)
            .frame(width: 132, height: 100)
    }

    /// The four corner marks of a selection.
    private struct Corners: Shape {
        func path(in r: CGRect) -> Path {
            var path = Path()
            let arm: CGFloat = 16
            for (x, dx) in [(r.minX, arm), (r.maxX, -arm)] {
                for (y, dy) in [(r.minY, arm), (r.maxY, -arm)] {
                    path.move(to: CGPoint(x: x, y: y + dy))
                    path.addLine(to: CGPoint(x: x, y: y))
                    path.addLine(to: CGPoint(x: x + dx, y: y))
                }
            }
            return path
        }
    }
}
