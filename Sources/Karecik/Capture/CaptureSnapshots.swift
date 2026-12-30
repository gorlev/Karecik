import AppKit
import KarecikKit
import SwiftUI

extension CaptureService {
    static var captureSnapshots: [Snapshot] {
        let size = SampleDesktop.size
        let editor = OverlayState.Hover(rect: SampleDesktop.codeWindow, appName: "Atelier", title: "Button.swift", pid: 0,
                                        icon: NSWorkspace.shared.icon(for: .swiftSource))
        func readout(_ state: OverlayState, named: Bool = false) -> OverlayState {
            var state = state
            guard let pixel = state.cursor, let color = SampleDesktop.picture.flatMap({ PixelPicture(image: $0).color(at: pixel) }) else { return state }
            state.readout = .init(color: color, text: ColorText.string(color, .hex), name: named ? LocalizedName.color(ColorNames.name(for: color)) : nil)
            return state
        }
        func selection(_ rect: CGRect, cursor: CGPoint, anchor: CGPoint, loupe: OverlayState.LoupeSize, hints: Bool = false) -> OverlayState {
            readout(OverlayState(cursor: CGPoint(x: cursor.x * 2, y: cursor.y * 2), selection: rect, anchor: anchor,
                                 sizeText: OverlaySession.sizeText(rect.size, scale: 1), loupe: loupe, showsHints: hints))
        }
        let card = SampleDesktop.card
        return [
            overlay("capture-selection", selection(card, cursor: CGPoint(x: card.maxX - 0.5, y: card.maxY - 0.5), anchor: card.origin, loupe: .normal)),
            overlay("capture-selection-up", selection(card, cursor: card.origin, anchor: CGPoint(x: card.maxX, y: card.maxY), loupe: .normal, hints: true)),
            overlay("capture-zoom", selection(card, cursor: CGPoint(x: card.maxX - 0.5, y: card.maxY - 0.5), anchor: card.origin, loupe: .zoomed)),
            overlay("capture-hover", readout(OverlayState(cursor: CGPoint(x: 300, y: 1100), hover: editor, loupe: .normal, showsHints: true))),
            overlay("capture-window", OverlayState(mode: .window, cursor: CGPoint(x: 700, y: 500), hover: editor, showsHints: true)),
            overlay("capture-prompt", readout(OverlayState(mode: .area(prompt: String(localized: "Choose an area to record")),
                                                           cursor: CGPoint(x: 2000, y: 1240), loupe: .normal))),
            overlay("capture-color", readout(OverlayState(mode: .color, cursor: CGPoint(x: 1590, y: 560), loupe: .picker, showsHints: true,
                                                          collected: [RGBA(hex: 0xFF4F1F), RGBA(hex: 0x1787FF), RGBA(hex: 0xF4F5F7)]), named: true)),
            overlay("capture-color-corner", readout(OverlayState(mode: .color, cursor: CGPoint(x: 2399, y: 1519), loupe: .pickerZoomed), named: true)),
            Snapshot("capture-countdown", size: size) { CountdownScene() },
            Snapshot("capture-window-backgrounds", size: CGSize(width: 1200, height: 420)) { WindowBackgroundSheet() },
        ]
    }

    private static func overlay(_ name: String, _ state: OverlayState) -> Snapshot {
        Snapshot(name, size: SampleDesktop.size, view: {
            let view = OverlayView(geometry: DisplayGeometry(frame: CGRect(origin: .zero, size: SampleDesktop.size), scale: 2))
            if let picture = SampleDesktop.picture { view.freeze(picture) }
            view.render(state)
            return view
        })
    }
}

private struct CountdownScene: View {
    var body: some View {
        let area = SampleDesktop.card, outline = area.insetBy(dx: -4, dy: -4)
        let ring = Placement.beside(area, size: Countdown.ringSize, bounds: CGRect(origin: .zero, size: SampleDesktop.size))
        ZStack(alignment: .topLeading) {
            SampleDesktop()
            AreaOutline().frame(width: outline.width, height: outline.height).offset(x: outline.minX, y: outline.minY)
            CountdownRing(seconds: 3, start: Date(timeIntervalSince1970: 0), now: Date(timeIntervalSince1970: 1.2)) {}
                .frame(width: ring.width, height: ring.height).offset(x: ring.minX, y: ring.minY)
        }
    }
}

/// A made-up desktop to show the overlay on.
struct SampleDesktop: View {
    static let size = CGSize(width: 1200, height: 760)
    static let codeWindow = CGRect(x: 90, y: 90, width: 560, height: 480)
    static let card = CGRect(x: 736, y: 214, width: 300, height: 190)
    static let picture: CGImage? = {
        let renderer = ImageRenderer(content: SampleDesktop().environment(\.colorScheme, .light))
        renderer.scale = 2
        return renderer.cgImage
    }()

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.98, green: 0.83, blue: 0.7), Color(red: 0.86, green: 0.5, blue: 0.47), Color(red: 0.27, green: 0.26, blue: 0.45)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white.opacity(0.18)).frame(width: 520).offset(x: 760, y: -160)
            Rectangle().fill(.white.opacity(0.35)).frame(height: 26)
            HStack(spacing: 18) { Image(systemName: "circle.hexagongrid.fill"); Text("Atelier").bold(); Text("File"); Text("Edit"); Text("View") }
                .font(.system(size: 13)).foregroundStyle(.black.opacity(0.8)).frame(height: 26).padding(.leading, 18)
            window(code, dark: true).frame(width: Self.codeWindow.width, height: Self.codeWindow.height)
                .offset(x: Self.codeWindow.minX, y: Self.codeWindow.minY)
            window(page, dark: false).frame(width: 440, height: 520).offset(x: 690, y: 130)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
    }

    private func window(_ content: some View, dark: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach([0xFF5F57, 0xFEBC2E, 0x28C840] as [UInt32], id: \.self) { Circle().fill(RGBA(hex: $0).color).frame(width: 12, height: 12) }
            }
            .padding(14)
            content.padding(.horizontal, 22)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(dark ? RGBA(hex: 0x1D1F27).color : .white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
    }

    private var code: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(Self.source.enumerated()), id: \.offset) { i, line in
                HStack(spacing: 14) {
                    Text("\(i + 1)").foregroundStyle(.white.opacity(0.25)).frame(width: 18, alignment: .trailing)
                    Text(line).foregroundStyle(line.contains("func") || line.contains("struct") ? RGBA(hex: 0xFF9A76).color : RGBA(hex: 0xD5D9E3).color)
                }
            }
        }
        .font(.system(size: 13, design: .monospaced))
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Components").font(.system(size: 24, weight: .bold)).foregroundStyle(.black.opacity(0.85))
            VStack(alignment: .leading, spacing: 12) {
                RoundedRectangle(cornerRadius: 10).fill(LinearGradient(colors: [RGBA(hex: 0xFFB36B).color, RGBA(hex: 0xFF4F1F).color], startPoint: .top, endPoint: .bottom))
                    .frame(height: 92)
                Text("Morning light").font(.system(size: 15, weight: .semibold)).foregroundStyle(.black.opacity(0.85))
                Text("Twelve frames from the harbor").font(.system(size: 12)).foregroundStyle(.black.opacity(0.5))
            }
            .padding(14).frame(width: 300, height: 190, alignment: .topLeading)
            .background(RGBA(hex: 0xF4F5F7).color, in: RoundedRectangle(cornerRadius: 16))
            .padding(.leading, 24)
            ForEach([260.0, 340, 300], id: \.self) { Capsule().fill(.black.opacity(0.08)).frame(width: $0, height: 10) }
        }
    }

    private static let source = ["import SwiftUI", "", "struct PrimaryButton: View {", "    let title: String", "    let action: () -> Void", "",
                                 "    var body: some View {", "        Button(title, action: action)", "            .font(.headline)", "            .padding(.vertical, 10)",
                                 "            .padding(.horizontal, 18)", "            .background(.tint, in: Capsule())", "    }", "}"]
}

/// The window backgrounds side by side on a checkerboard.
private struct WindowBackgroundSheet: View {
    var body: some View {
        HStack(spacing: 12) {
            ForEach(Array(Self.pictures.enumerated()), id: \.offset) { _, picture in
                Image(decorative: picture, scale: 1).resizable().scaledToFit()
            }
        }
        .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.96))
    }

    private static let pictures: [CGImage] = {
        guard let desktop = SampleDesktop.picture, let window = sampleWindow else { return [] }
        return [WindowComposer.Background.shadow, .none, .picture(desktop), .solid(RGBA(hex: 0xECEEF1))]
            .map { WindowComposer.compose(window, scale: 2, background: $0).image }
    }()

    private static let sampleWindow: CGImage? = {
        let content = VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) { ForEach(0..<3, id: \.self) { _ in Circle().fill(.black.opacity(0.15)).frame(width: 12, height: 12) } }
            Text("Harbor notes").font(.system(size: 20, weight: .bold)).foregroundStyle(.black.opacity(0.85))
            ForEach([200.0, 240, 160], id: \.self) { Capsule().fill(.black.opacity(0.1)).frame(width: $0, height: 9) }
        }
        .padding(16).frame(width: 340, height: 240, alignment: .topLeading)
        .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        return renderer.cgImage
    }()
}
