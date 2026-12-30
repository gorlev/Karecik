import CoreGraphics
import Foundation
import Testing
@testable import KarecikKit

private func close(_ a: CGPoint, _ b: CGPoint, _ e: CGFloat = 0.6) -> Bool { abs(a.x - b.x) < e && abs(a.y - b.y) < e }

@Suite struct ViewportTests {
    let content = CGRect(x: 0, y: 0, width: 2000, height: 1000)
    var view: KarecikKit.Viewport {
        var v = KarecikKit.Viewport()
        v.size = CGSize(width: 1000, height: 800)
        v.insets = .init(top: 40, bottom: 100)
        return v
    }

    @Test func fitShowsEverythingInTheFreeArea() {
        let v = view.fitted(content, limit: 1)
        #expect(v.zoom == 0.5)
        let r = v.toView(content)
        #expect(v.area.insetBy(dx: -0.5, dy: -0.5).contains(r))
        #expect(abs(r.midY - v.area.midY) <= 0.5)
    }
    @Test func fitRespectsTheLimit() {
        #expect(view.fitted(CGRect(x: 0, y: 0, width: 10, height: 10), limit: 0.5).zoom == 0.5)
    }
    @Test func zoomKeepsThePointUnderTheCursor() {
        let v = view.fitted(content, limit: 1), anchor = CGPoint(x: 210, y: 333)
        let before = v.toImage(anchor), after = v.zoomed(to: 4, at: anchor).toImage(anchor)
        #expect(close(before, after))
    }
    @Test func roundTrip() {
        let v = view.fitted(content, limit: 1).zoomed(to: 1.7, at: .zero), p = CGPoint(x: 123, y: 456)
        #expect(close(v.toImage(v.toView(p)), p, 0.001))
    }
    @Test func smallContentStaysCentered() {
        let v = view.fitted(content, limit: 1).panned(by: CGVector(dx: 300, dy: 300)).clamped(to: content)
        #expect(v.center == CGPoint(x: 1000, y: 500))
    }
    @Test func largeContentStopsAtItsEdge() {
        let v = view.fitted(content, limit: 1).zoomed(to: 2, at: .zero).panned(by: CGVector(dx: 1e6, dy: 0)).clamped(to: content, slack: 20)
        #expect(abs(v.toView(content).minX - 20) <= 0.5)
    }
    @Test func interpolationEndsMatch() {
        let a = view.fitted(content, limit: 1), b = a.zoomed(to: 3, at: CGPoint(x: 100, y: 100))
        #expect(close(KarecikKit.Viewport.interpolate(a, b, 0).center, a.center))
        #expect(KarecikKit.Viewport.interpolate(a, b, 1) == b)
        let anchor = CGPoint(x: 100, y: 100)
        #expect(close(KarecikKit.Viewport.interpolate(a, b, 0.4).toImage(anchor), a.toImage(anchor), 1.5))
    }
    @Test func steps() {
        #expect(KarecikKit.Viewport.step(from: 1, up: true) == 1.5)
        #expect(KarecikKit.Viewport.step(from: 1, up: false) == 0.75)
        #expect(KarecikKit.Viewport.step(from: 0.8, up: true) == 1)
    }
}

@Suite struct HistoryTests {
    @Test func undoAndRedo() {
        var h = History<Int>()
        h.record(1, name: "a"); h.record(2, name: "b")
        #expect(h.undoName == "b")
        #expect(h.undo(from: 3) == 2)
        #expect(h.redoName == "b")
        #expect(h.undo(from: 2) == 1)
        #expect(h.undo(from: 1) == nil)
        #expect(h.redo(from: 1) == 2)
        #expect(h.redo(from: 2) == 3)
    }
    @Test func quickRepeatsMerge() {
        var h = History<Int>(); let t = Date()
        h.record(1, name: "nudge", key: "n", at: t)
        h.record(2, name: "nudge", key: "n", at: t + 0.3)
        h.record(3, name: "nudge", key: "n", at: t + 0.6)
        #expect(h.undo(from: 4) == 1)
        #expect(h.undoName == nil)
    }
    @Test func pausesAndOtherKeysDoNotMerge() {
        var h = History<Int>(); let t = Date()
        h.record(1, name: "n", key: "n", at: t)
        h.record(2, name: "n", key: "n", at: t + 5)
        h.record(3, name: "m", key: "m", at: t + 5.1)
        #expect(h.undo(from: 4) == 3)
        #expect(h.undo(from: 3) == 2)
        #expect(h.undo(from: 2) == 1)
    }
    @Test func newChangeDropsRedoAndLimitHolds() {
        var h = History<Int>(limit: 2)
        for i in 1...3 { h.record(i, name: "x") }
        #expect(h.undo(from: 4) == 3)
        h.record(3, name: "y")
        #expect(h.redoName == nil)
        #expect(h.undo(from: 5) == 3)
        #expect(h.undo(from: 3) == 2)
        #expect(h.undo(from: 2) == nil)
    }
}

@Suite struct SnappingTests {
    let target = CGRect(x: 100, y: 100, width: 100, height: 50)
    @Test func snapsTheNearestEdge() {
        let r = Snapping.snap(CGRect(x: 103, y: 300, width: 40, height: 10), to: [target], threshold: 5)
        #expect(r.offset == CGVector(dx: -3, dy: 0))
        #expect(r.guides.contains { $0.vertical && $0.position == 100 && $0.from == 100 && $0.to == 310 })
    }
    @Test func snapsMiddles() {
        let r = Snapping.snap(CGRect(x: 131, y: 300, width: 40, height: 10), to: [target], threshold: 2)
        #expect(r.offset.dx == -1)
    }
    @Test func farAwayDoesNothing() {
        let r = Snapping.snap(CGRect(x: 400, y: 400, width: 9, height: 9), to: [target], threshold: 5)
        #expect(r == Snapping.Result())
    }
    @Test func pointsSnapOnBothAxes() {
        #expect(Snapping.snap(CGPoint(x: 198, y: 152), to: [target], threshold: 4).offset == CGVector(dx: 2, dy: -2))
    }
}

@Suite struct MarqueeTests {
    let bounds = CGRect(x: 0, y: 0, width: 100, height: 80)
    @Test func drags() {
        #expect(Marquee.rect(from: CGPoint(x: 50, y: 50), to: CGPoint(x: 40, y: 20)) == CGRect(x: 40, y: 20, width: 10, height: 30))
        #expect(Marquee.rect(from: CGPoint(x: 50, y: 50), to: CGPoint(x: 40, y: 20), square: true) == CGRect(x: 20, y: 20, width: 30, height: 30))
        #expect(Marquee.rect(from: CGPoint(x: 50, y: 50), to: CGPoint(x: 60, y: 55), centered: true) == CGRect(x: 40, y: 45, width: 20, height: 10))
    }
    @Test func pixelsClip() {
        #expect(Marquee.pixels(CGRect(x: -5, y: 1.4, width: 20.2, height: 10), in: bounds) == CGRect(x: 0, y: 1, width: 15, height: 10))
        #expect(Marquee.pixels(CGRect(x: 5, y: 5, width: 0.2, height: 9), in: bounds) == nil)
    }
    @Test func movesStayInside() {
        #expect(Marquee.moved(CGRect(x: 90, y: 0, width: 10, height: 10), by: CGVector(dx: 5, dy: -5), in: bounds) == CGRect(x: 90, y: 0, width: 10, height: 10))
        #expect(Marquee.resized(CGRect(x: 90, y: 0, width: 10, height: 10), by: CGVector(dx: 5, dy: -50), in: bounds) == CGRect(x: 90, y: 0, width: 10, height: 1))
    }
    @Test func growsAndShrinks() {
        #expect(Marquee.grown(CGRect(x: 10, y: 10, width: 10, height: 10), by: 2, in: bounds) == CGRect(x: 8, y: 8, width: 14, height: 14))
        #expect(Marquee.grown(CGRect(x: 10, y: 10, width: 3, height: 3), by: -10, in: bounds) == CGRect(x: 11, y: 11, width: 1, height: 1))
    }
    @Test func handleCrossesOver() {
        #expect(Marquee.dragged(CGRect(x: 10, y: 10, width: 10, height: 10), handle: .left, to: CGPoint(x: 30, y: 0)) == CGRect(x: 20, y: 10, width: 10, height: 10))
    }
}
