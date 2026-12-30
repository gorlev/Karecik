import SwiftUI

/// The tour. One ember frame stays on screen the whole time: it fills the window for the
/// welcome, becomes the picture area of the next steps, and ends as the app's little tile.
struct OnboardingView: View {
    @Bindable var model: OnboardingModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var stage: CGRect {
        switch model.step {
        case .welcome: CGRect(origin: .zero, size: OnboardingController.size)
        case .permission: CGRect(x: 360, y: 16, width: 384, height: 416)
        case .tryIt: CGRect(x: 16, y: 104, width: 728, height: 328)
        case .keys: CGRect(x: 356, y: 32, width: 48, height: 48)
        }
    }
    private var stageRadius: CGFloat {
        switch model.step {
        case .welcome: 0
        case .permission, .tryIt: 16
        case .keys: 48 * 0.235
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(nsColor: .windowBackgroundColor)
            RoundedRectangle(cornerRadius: stageRadius, style: .continuous)
                .fill(Theme.ember)
                .overlay { stageContent }
                .clipShape(RoundedRectangle(cornerRadius: stageRadius, style: .continuous))
                .frame(width: stage.width, height: stage.height)
                .offset(x: stage.minX, y: stage.minY)
                .animation(reduceMotion ? .easeInOut(duration: 0.25) : Theme.gentle, value: model.step)
            page
            if model.step != .welcome { footer.transition(.opacity) }
        }
        .frame(width: OnboardingController.size.width, height: OnboardingController.size.height)
        .background { shortcutButtons }
    }

    @ViewBuilder private var stageContent: some View {
        switch model.step {
        case .welcome: WelcomeStep(frozen: model.frozen) { model.advance() }.transition(.opacity)
        case .permission: SwitchScene(granted: model.granted, frozen: model.frozen).transition(.opacity)
        case .tryIt: TryScene(model: model).transition(.opacity)
        case .keys: BrandMark().foregroundStyle(.white).padding(7).transition(.opacity)
        }
    }

    @ViewBuilder private var page: some View {
        switch model.step {
        case .welcome: EmptyView()
        case .permission:
            PermissionStep(model: model)
                .frame(width: 280, height: 416, alignment: .leading).offset(x: 40, y: 16).transition(slideIn)
        case .tryIt:
            StepHeading(title: "Go on, take one", detail: model.didPractise
                ? "Nice catch. Real ones can be marked up, pinned, and shared." : "Drag over anything in the picture and let go.")
                .frame(width: OnboardingController.size.width).offset(y: 32).transition(slideIn)
        case .keys:
            KeysStep(keys: model.keys, frozen: model.frozen != nil)
                .frame(width: OnboardingController.size.width).offset(y: 96).transition(slideIn)
        }
    }

    private var slideIn: AnyTransition {
        reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(y: 16)), removal: .opacity)
    }

    private var footer: some View {
        HStack(spacing: Theme.s2) {
            if !model.isAlone { StepIndicator(count: model.steps.count, index: model.steps.firstIndex(of: model.step) ?? 0) }
            Spacer()
            if model.isAlone, !model.granted {
                Button("Not now") { model.close() }.buttonStyle(.pill(.quiet))
            } else {
                if model.canGoBack { Button("Back") { model.back() }.buttonStyle(.pill(.quiet)) }
                Button(primaryTitle) { model.advance() }
                    .buttonStyle(.pill(model.step == .permission && !model.granted ? .quiet : .primary))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.leading, 40).padding(.trailing, 24)
        .frame(width: OnboardingController.size.width, height: 88)
        .offset(y: 432)
    }

    private var primaryTitle: LocalizedStringKey {
        if model.isAlone { return "Done" }
        return model.isLast ? "Start using Karecik" : "Continue"
    }

    /// The window has no close button, so Escape closes it. Command-W works through the Window menu.
    private var shortcutButtons: some View {
        Button("Close") { model.close() }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
    }
}

struct StepHeading: View {
    var title: LocalizedStringKey
    var detail: LocalizedStringKey?
    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 26, weight: .bold)).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).font(.system(size: 14)).foregroundStyle(.secondary) }
        }
    }
}

/// Small squares, with the brand's brackets around the current one.
private struct StepIndicator: View {
    var count: Int
    var index: Int
    private let pitch: CGFloat = 24

    var body: some View {
        ZStack(alignment: .leading) {
            HStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(i == index ? AnyShapeStyle(Theme.ember) : AnyShapeStyle(.quaternary))
                        .frame(width: 7, height: 7)
                        .frame(width: pitch, height: pitch)
                }
            }
            CornerBrackets(arm: 5, radius: 4)
                .stroke(.secondary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(width: 17, height: 17)
                .frame(width: pitch, height: pitch)
                .offset(x: CGFloat(index) * pitch)
        }
        .padding(.leading, -(pitch - 17) / 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(index + 1) of \(count)")
    }
}

/// Four rounded corners of a rectangle.
struct CornerBrackets: Shape {
    var arm: CGFloat
    var radius: CGFloat
    nonisolated func path(in r: CGRect) -> Path {
        let arm = min(arm, r.width / 2.4, r.height / 2.4), radius = min(radius, arm)
        return Path { p in
            for (x, y, sx, sy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1, 1), (r.maxX, r.maxY, -1, -1), (r.minX, r.maxY, 1, -1)] {
                p.move(to: CGPoint(x: x, y: y + sy * arm))
                p.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: CGPoint(x: x + sx * arm, y: y), radius: radius)
                p.addLine(to: CGPoint(x: x + sx * arm, y: y))
            }
        }
    }
}
