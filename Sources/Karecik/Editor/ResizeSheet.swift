import SwiftUI

/// New size of the picture in pixels, with the shape kept unless unlocked.
struct ResizeSheet: View {
    let original: CGSize
    let scale: CGFloat
    /// nil when canceled.
    let done: (CGSize?) -> Void
    @State private var width: Int
    @State private var height: Int
    @State private var locked = true
    @FocusState private var focused: Bool

    init(original: CGSize, scale: CGFloat, done: @escaping (CGSize?) -> Void) {
        self.original = original; self.scale = scale; self.done = done
        _width = State(initialValue: Int(original.width))
        _height = State(initialValue: Int(original.height))
    }

    private var valid: Bool { (1...20000).contains(width) && (1...20000).contains(height) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.s4) {
            Text("Resize").font(.headline)
            HStack(spacing: Theme.s2) {
                field("Width", $width).focused($focused)
                    .onChange(of: width) { if locked, focused { height = max(1, Int((Double(width) * original.height / original.width).rounded())) } }
                Button { locked.toggle(); if locked { height = max(1, Int((Double(width) * original.height / original.width).rounded())) } } label: {
                    Image(systemName: locked ? "lock.fill" : "lock.open").foregroundStyle(locked ? AnyShapeStyle(Theme.ember) : AnyShapeStyle(.secondary)).frame(width: 24, height: 24)
                }
                .buttonStyle(.plain).padding(.top, 18).help(Text("Keep proportions")).accessibilityLabel(Text("Keep proportions"))
                field("Height", $height)
                    .onChange(of: height) { if locked, !focused { width = max(1, Int((Double(height) * original.width / original.height).rounded())) } }
                Text("px").foregroundStyle(.secondary).padding(.top, 18)
            }
            HStack(spacing: Theme.s2) {
                ForEach([25, 50, 75, 200], id: \.self) { percent in
                    Button("\(percent)%") {
                        width = max(1, Int((original.width * Double(percent) / 100).rounded()))
                        height = max(1, Int((original.height * Double(percent) / 100).rounded()))
                    }
                    .controlSize(.small)
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { done(nil) }.keyboardShortcut(.cancelAction)
                Button("Resize") { done(CGSize(width: width, height: height)) }.keyboardShortcut(.defaultAction).disabled(!valid)
            }
        }
        .padding(20)
        .frame(width: 300)
        .tint(Theme.ember)
        .onAppear { focused = true }
    }

    private func field(_ title: LocalizedStringKey, _ value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(title, value: value, format: .number.grouping(.never)).labelsHidden().textFieldStyle(.roundedBorder).monospacedDigit().frame(width: 84)
        }
    }
}
