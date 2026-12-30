import AppKit
import Carbon.HIToolbox
@testable import Karecik
import Testing

@MainActor struct ShellTests {
    @Test func markMatchesTheLogo() {
        let parts = BrandGeometry.paths(BrandPose(), in: CGRect(x: 0, y: 0, width: 240, height: 240))
        #expect(parts.square.boundingBoxOfPath == CGRect(x: 101, y: 101, width: 80, height: 80))
        let frame = parts.brackets.boundingBoxOfPath
        #expect(abs(frame.minX - 20) < 0.1 && abs(frame.maxX - 220) < 0.1 && abs(frame.minY - 20) < 0.1 && abs(frame.maxY - 220) < 0.1)
        let start = BrandGeometry.paths(BrandPose(slide: 0), in: CGRect(x: 0, y: 0, width: 240, height: 240))
        #expect(start.square.boundingBoxOfPath.origin == CGPoint(x: 59, y: 59))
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
        #expect(StatusItem.elapsed(7) == "0:07")
        #expect(StatusItem.elapsed(760) == "12:40")
        #expect(StatusItem.elapsed(3723) == "1:02:03")
    }
}
