import SwiftUI

enum RecordSnapshots {
    static var all: [Snapshot] {
        [
            bar("bar", format: .mp4),
            bar("bar-gif", format: .gif),
            bar("bar-denied", format: .mp4, denied: true),
            panel("countdown", 200, 180, radius: 64) { CountdownView(number: 3) },
            panel("pill", 300, 90) { RecordingPill(recorder: ScreenRecorder(elapsed: 83)) },
            panel("pill-paused", 300, 90) { RecordingPill(recorder: ScreenRecorder(elapsed: 3725, isPaused: true)) },
            panel("pill-saving", 300, 90) { RecordingPill(recorder: ScreenRecorder(elapsed: 83, isSaving: true)) },
            Snapshot("record-frame", size: CGSize(width: 360, height: 220)) { FrameSample() },
            panel("card", 340, 310) { ResultCard(model: card()) },
            panel("card-trim", 520, 420) { ResultCard(model: card(isTrimming: true)) },
        ]
    }

    private static func panel(_ name: String, _ width: CGFloat, _ height: CGFloat, radius: CGFloat = 16, @ViewBuilder _ content: @escaping () -> some View) -> Snapshot {
        Snapshot("record-\(name)", size: CGSize(width: width, height: height)) { PanelStage(cornerRadius: radius) { content().fixedSize() } }
    }

    /// Settings of their own, so drawing a snapshot never changes the user's.
    private static func bar(_ name: String, format: AppSettings.RecordFormat, denied: Bool = false) -> Snapshot {
        let store = MemoryDefaults()
        let options = RecordOptions(settings: AppSettings(store: store), store: store)
        options.format = format
        options.systemAudio = true
        options.microphone = !denied
        return panel(name, 640, denied ? 130 : 90) {
            RecordBar(options: options, size: CGSize(width: 1280, height: 800), isWholeDisplay: false, microphoneDenied: denied)
        }
    }

    private static func card(isTrimming: Bool = false) -> ResultCardModel {
        let file = URL(fileURLWithPath: "/tmp/Karecik 2026-05-14 at 10.42.07.mp4")
        let model = ResultCardModel(file: file, movie: file)
        model.poster = scene(0.4)
        model.details = "0:18  ·  4.2 MB  ·  1600 × 1000"
        model.canTrim = true
        if isTrimming {
            let trim = TrimModel(movie: file, duration: 18.4, poster: model.poster)
            trim.frames = (0..<TrimModel.frameCount).compactMap { scene(Double($0) / 8) }
            trim.start = 2.6
            trim.end = 14.8
            trim.position = 6.1
            model.trim = trim
        }
        return model
    }

    /// A small app window over hills, with a sun that moves through the recording.
    private static func scene(_ time: Double) -> CGImage? {
        let view = ZStack {
            Color(red: 0.99, green: 0.86, blue: 0.72)
            Circle().fill(Theme.ember.opacity(0.85)).frame(width: 90).offset(x: -150 + 300 * time, y: -60 - 40 * sin(time * .pi))
            Ellipse().fill(Color(red: 0.24, green: 0.45, blue: 0.48)).frame(width: 520, height: 180).offset(x: -90, y: 130)
            Ellipse().fill(Color(red: 0.13, green: 0.29, blue: 0.36)).frame(width: 460, height: 170).offset(x: 150, y: 150)
        }
        .frame(width: 400, height: 250)
        .clipped()
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return renderer.cgImage
    }
}

/// Defaults that are never written to disk.
private nonisolated final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func set(_ value: Bool, forKey key: String) { values[key] = value }
    override func set(_ value: Int, forKey key: String) { values[key] = value }
    override func object(forKey key: String) -> Any? { values[key] }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
}

private struct FrameSample: View {
    var body: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)
            VStack(alignment: .leading, spacing: Theme.s2) {
                ForEach([150, 210, 180, 90], id: \.self) { Capsule().fill(.primary.opacity(0.2)).frame(width: $0, height: 8) }
            }
            .frame(width: 280, height: 140)
            .background(Color(nsColor: .textBackgroundColor))
            RingSample().frame(width: 44, height: 44).offset(x: 80, y: 30)
            RingSample(isRight: true).frame(width: 44, height: 44).offset(x: -90, y: 34)
            AreaFrameLine().frame(width: 286, height: 146)
        }
    }
}

private struct RingSample: NSViewRepresentable {
    var isRight = false
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let ring = ClickRings.makeRing(isRight: isRight)
        ring.opacity = 1
        ring.anchorPoint = .zero
        view.wantsLayer = true
        view.layer?.addSublayer(ring)
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}
