import SwiftUI

struct CapturePane: View {
    @State private var settings = AppSettings.shared

    var body: some View {
        Form {
            Section("While you select") {
                SettingToggle("Freeze the screen", detail: "Menus and videos hold still until you finish.", isOn: $settings.freezeScreen)
                SettingToggle("Show the magnifier", isOn: $settings.showLoupe)
            }
            Section("In the picture") {
                SettingToggle("Include the pointer", isOn: $settings.includeCursor)
                SettingToggle("Hide desktop icons", isOn: $settings.hideDesktopIcons)
            }
            Section("Behind a captured window") {
                HStack(spacing: Theme.s3) {
                    ForEach(AppSettings.WindowBackground.allCases, id: \.self) { kind in
                        WindowBackgroundCard(kind: kind, selected: settings.windowBackground == kind) {
                            withAnimation(Theme.snap) { settings.windowBackground = kind }
                        }
                    }
                }
                .padding(.vertical, Theme.s1)
            }
            Section("Timing and size") {
                Picker("Delayed capture waits", selection: $settings.delaySeconds) {
                    ForEach([1, 2, 3, 5, 10], id: \.self) { Text($0 == 1 ? "1 second" : "\($0) seconds").tag($0) }
                }
                Picker("Scrolling capture stops at", selection: $settings.maxScrollHeight) {
                    ForEach([5000, 10000, 20000, 40000], id: \.self) { Text("\($0.formatted()) pixels").tag($0) }
                }
            }
        }
    }
}

/// A little picture of the result.
private struct WindowBackgroundCard: View {
    var kind: AppSettings.WindowBackground
    var selected: Bool
    var choose: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 6) {
                ZStack {
                    background
                    miniWindow.shadow(color: .black.opacity(kind == .transparent ? 0 : 0.32), radius: 6, y: 4)
                }
                .frame(height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.primary.opacity(0.1)))
                .padding(3)
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.ember, lineWidth: selected ? 2 : 0))
                Text(kind.title).font(.callout).fontWeight(selected ? .semibold : .regular)
                    .foregroundStyle(selected ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var background: some View {
        switch kind {
        case .transparent, .transparentShadow: Checkerboard()
        case .wallpaper:
            LinearGradient(colors: [Color(red: 0.56, green: 0.81, blue: 0.88), Color(red: 1, green: 0.85, blue: 0.7)], startPoint: .top, endPoint: .bottom)
        case .solid: Color(white: scheme == .dark ? 0.42 : 0.72)
        }
    }

    private var miniWindow: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(scheme == .dark ? Color(white: 0.2) : .white)
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.primary.opacity(0.14), lineWidth: 0.5))
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 2.5) { ForEach(0..<3, id: \.self) { _ in Circle().fill(.primary.opacity(0.22)).frame(width: 4, height: 4) } }
                    Capsule().fill(.primary.opacity(0.16)).frame(width: 30, height: 3).padding(.top, 3)
                    Capsule().fill(.primary.opacity(0.1)).frame(width: 40, height: 3)
                }
                .padding(6)
            }
            .frame(width: 66, height: 42)
    }
}

/// Stands for transparency.
private struct Checkerboard: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Canvas { ctx, size in
            let cell: CGFloat = 8
            for row in 0...Int(size.height / cell) {
                for column in 0...Int(size.width / cell) where (row + column).isMultiple(of: 2) {
                    ctx.fill(Path(CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell)), with: .color(.primary.opacity(0.07)))
                }
            }
        }
        .background(scheme == .dark ? Color(white: 0.24) : .white)
    }
}
