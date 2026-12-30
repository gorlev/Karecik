import AppKit
import Carbon.HIToolbox
@testable import Karecik
import Testing

@MainActor struct ShellTests {
    @Test func markMatchesTheLogo() {
        let parts = BrandGeometry.paths(BrandPose(), in: CGRect(x: 0, y: 0, width: 240, height: 240))
        #expect(near(parts.square.boundingBoxOfPath, CGRect(x: 101, y: 101, width: 80, height: 80)))
        #expect(near(parts.brackets.boundingBoxOfPath, CGRect(x: 20, y: 20, width: 200, height: 200)))
        let start = BrandGeometry.paths(BrandPose(slide: 0), in: CGRect(x: 0, y: 0, width: 240, height: 240))
        #expect(near(start.square.boundingBoxOfPath, CGRect(x: 59, y: 59, width: 80, height: 80)))
    }

    private func near(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 0.1 && abs(a.minY - b.minY) < 0.1 && abs(a.maxX - b.maxX) < 0.1 && abs(a.maxY - b.maxY) < 0.1
    }

    @Test func shortcutsReadLikeTheSystem() {
        let combo = KeyCombo(keyCode: kVK_F5, modifiers: [.shift, .command, .option])
        #expect(combo.label == "⌥⇧⌘F5")
        #expect(combo.carbonModifiers == UInt32(cmdKey | shiftKey | optionKey))
    }

    @Test func shortcutsNeedAModifierThatDoesNotType() {
        #expect(!KeyCombo(keyCode: kVK_ANSI_A, modifiers: .shift).isUsable)
        #expect(KeyCombo(keyCode: kVK_ANSI_A, modifiers: .control).isUsable)
        #expect(KeyCombo(keyCode: kVK_F6, modifiers: []).isUsable)
    }

    @Test func elapsedTime() {
        #expect(ScreenRecorder.clock(7) == "0:07")
        #expect(ScreenRecorder.clock(760) == "12:40")
        #expect(ScreenRecorder.clock(3723) == "1:02:03")
    }
}
