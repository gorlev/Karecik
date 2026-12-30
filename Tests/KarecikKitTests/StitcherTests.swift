import CoreGraphics
import Testing
@testable import KarecikKit

struct StitcherTests {
    private let steps = [37, 120, 5, 210, 64, 1, 180, 99, 250, 3, 140]

    private func offsets(_ steps: [Int], from start: Int = 0) -> [Int] {
        steps.reduce(into: [start]) { $0.append($0.last! + $1) }
    }

    @Test func varyingStepsRebuildThePageExactly() throws {
        let view = Viewport(page: Page.article(height: 1700))
        let stitcher = Stitcher()
        let positions = offsets(steps)
        #expect(stitcher.add(view.frame(at: 0)).outcome == .first)
        for (step, position) in zip(steps, positions.dropFirst()) {
            #expect(stitcher.add(view.frame(at: position)).outcome == .moved(step))
        }
        let result = try #require(stitcher.image())
        #expect(firstDifference(result, view.expected(from: 0, to: positions.last!)) == nil)
    }

    @Test func stickyBarsAppearOnce() throws {
        let view = Viewport(page: Page.article(height: 1500), header: 52, footer: 40)
        let stitcher = Stitcher()
        let positions = offsets([80, 150, 40, 200, 130, 160])
        for position in positions { stitcher.add(view.frame(at: position)) }
        let result = try #require(stitcher.image())
        #expect(firstDifference(result, view.expected(from: 0, to: positions.last!)) == nil)
    }

    @Test func scrollBarAndSidebarDoNotConfuseMatching() {
        let view = Viewport(page: Page.article(height: 1600), header: 30, scrollBar: true, sidebar: 130)
        let stitcher = Stitcher(options: .init(scrollBarWidth: 16))
        stitcher.add(view.frame(at: 0))
        let positions = offsets([60, 140, 90, 200, 15])
        for (a, b) in zip(positions, positions.dropFirst()) {
            #expect(stitcher.add(view.frame(at: b)).outcome == .moved(b - a))
        }
        #expect(stitcher.height == 400 + positions.last!)
    }

    @Test func animatedRegionIsTolerated() throws {
        let view = Viewport(page: Page.article(height: 1500))
        let stitcher = Stitcher()
        let positions = offsets([90, 120, 70, 160, 100])
        for (i, position) in positions.enumerated() {
            let step = stitcher.add(view.frame(at: position) { c in
                fill(c, CGRect(x: 430, y: 120, width: 130, height: 90), CGFloat(i % 5) / 5)
                fill(c, CGRect(x: 440 + i * 17, y: 130, width: 20, height: 50), 0)
            })
            if i > 0 { #expect(step.outcome == .moved(position - positions[i - 1])) }
        }
        #expect(stitcher.height == 400 + positions.last!)
    }

    @Test func animationAloneIsStill() {
        let view = Viewport(page: Page.article(height: 900))
        let stitcher = Stitcher()
        for i in 0..<6 {
            let step = stitcher.add(view.frame(at: 100) { c in
                fill(c, CGRect(x: 60, y: 150, width: 200, height: 110), CGFloat(i % 4) / 4)
                fill(c, CGRect(x: 80 + i * 20, y: 160 + i * 7, width: 30, height: 30), 0)
            })
            #expect(step.outcome == (i == 0 ? .first : .still))
        }
        #expect(!stitcher.hasMoved)
        #expect(stitcher.height == 400)
    }

    @Test func renderingNoiseIsTolerated() throws {
        let view = Viewport(page: Page.article(height: 1500), header: 40, noise: 7)
        let stitcher = Stitcher()
        let positions = offsets([33, 170, 90, 210, 120])
        for (i, position) in positions.enumerated() {
            let step = stitcher.add(view.frame(at: position))
            if i > 0 { #expect(step.outcome == .moved(position - positions[i - 1])) }
        }
        let result = try #require(stitcher.image())
        #expect(firstDifference(result, view.expected(from: 0, to: positions.last!), tolerance: 8) == nil)
    }

    /// Text drawn at another subpixel position has different edge pixels but the same place.
    @Test func subpixelTextIsTolerated() {
        func line(_ c: CGContext, _ i: Int, shift: CGFloat, top: CGFloat) {
            var random = SeededRandom(UInt64(i))
            Page.text(c, Page.sentence(4 + i % 5, &random), x: 24 + shift, y: CGFloat(i * 21) - top)
        }
        func frame(_ top: Int, shift: CGFloat) -> CGImage {
            stitchPicture(600, 400) { c in
                fill(c, CGRect(x: 0, y: 0, width: 600, height: 400), 1)
                for i in 0..<60 { line(c, i, shift: shift, top: CGFloat(top)) }
            }
        }
        let stitcher = Stitcher()
        stitcher.add(frame(0, shift: 0))
        #expect(stitcher.add(frame(130, shift: 0.4)).outcome == .moved(130))
        #expect(stitcher.add(frame(301, shift: 0.7)).outcome == .moved(171))
        #expect(stitcher.add(frame(390, shift: 0.1)).outcome == .moved(89))
    }

    @Test func tableRowsKeepTheRightCount() throws {
        let view = Viewport(page: Page.table(height: 1800), header: 30)
        let stitcher = Stitcher()
        let positions = offsets([100, 130, 96, 48, 200, 111])
        for (i, position) in positions.enumerated() {
            let step = stitcher.add(view.frame(at: position))
            if i > 0 { #expect(step.outcome == .moved(position - positions[i - 1])) }
        }
        #expect(firstDifference(try #require(stitcher.image()), view.expected(from: 0, to: positions.last!)) == nil)
    }

    @Test func identicalRowsFollowTheRhythm() {
        let page = stitchPicture(600, 2000) { c in
            fill(c, CGRect(x: 0, y: 0, width: 600, height: 2000), 1)
            Page.text(c, "Heading that anchors the first step", x: 20, y: 150, size: 24)
            for y in stride(from: 200, to: 2000, by: 25) { Page.text(c, "the same row again and again", x: 20, y: CGFloat(y)) }
        }
        let view = Viewport(page: page)
        let stitcher = Stitcher()
        for i in 0...8 { stitcher.add(view.frame(at: i * 110)) }
        #expect(stitcher.height == 400 + 880)
    }

    @Test func blankStretchKeepsGoing() {
        let page = stitchPicture(600, 1800) { c in
            fill(c, CGRect(x: 0, y: 0, width: 600, height: 1800), 1)
            for y in stride(from: 10, to: 330, by: 21) { Page.text(c, "row \(y * y) before the gap", x: 20, y: CGFloat(y)) }
            for y in stride(from: 900, to: 1800, by: 21) { Page.text(c, "row \(y * y) after the gap", x: 20, y: CGFloat(y)) }
        }
        let view = Viewport(page: page)
        let stitcher = Stitcher()
        // Between 330 and 500 only the disappearing text shows that anything moved.
        for position in [0, 120, 240, 360] { stitcher.add(view.frame(at: position)) }
        #expect(stitcher.height == 760)
        // Entirely blank frames say nothing; new text at the bottom moves on without a seam.
        #expect(stitcher.add(view.frame(at: 480)).outcome == .still)
        guard case .moved = stitcher.add(view.frame(at: 560)).outcome else { Issue.record("text after the gap was not joined"); return }
        #expect(stitcher.add(view.frame(at: 680)).outcome == .moved(120))
    }

    @Test func endOfContentIsStill() {
        let view = Viewport(page: Page.article(height: 700), footer: 20)
        let stitcher = Stitcher()
        stitcher.add(view.frame(at: 0))
        stitcher.add(view.frame(at: 200))
        #expect(stitcher.add(view.frame(at: view.end)).outcome == .moved(view.end - 200))
        #expect(stitcher.add(view.frame(at: view.end)).outcome == .still)
        #expect(stitcher.height == 720)
    }

    @Test func scrollingUpBuildsUpward() throws {
        let view = Viewport(page: Page.article(height: 1600), header: 44, footer: 30)
        let stitcher = Stitcher()
        for position in [1000, 900, 720, 700, 480, 300] { stitcher.add(view.frame(at: position)) }
        #expect(firstDifference(try #require(stitcher.image()), view.expected(from: 300, to: 1000)) == nil)
    }

    @Test func wanderingBothWaysStaysExact() throws {
        let view = Viewport(page: Page.article(height: 1700), header: 44)
        let stitcher = Stitcher()
        for position in [600, 700, 850, 760, 600, 450, 300, 420, 640, 860, 1000] { stitcher.add(view.frame(at: position)) }
        #expect(firstDifference(try #require(stitcher.image()), view.expected(from: 300, to: 1000)) == nil)
    }

    @Test func tooFarAJumpIsDroppedAndRecovers() throws {
        let view = Viewport(page: Page.article(height: 3000))
        let stitcher = Stitcher()
        stitcher.add(view.frame(at: 0))
        stitcher.add(view.frame(at: 150))
        for position in [900, 1400, 2300, 620] { #expect(stitcher.add(view.frame(at: position)).outcome == .dropped) }
        #expect(stitcher.add(view.frame(at: 320)).outcome == .moved(170))
        #expect(firstDifference(try #require(stitcher.image()), view.expected(from: 0, to: 320)) == nil)
    }

    @Test func stopsAtTheHeightLimit() throws {
        let view = Viewport(page: Page.article(height: 2000))
        let stitcher = Stitcher(options: .init(maxHeight: 900))
        var outcome = Stitcher.Outcome.first
        for position in stride(from: 0, through: 800, by: 160) { outcome = stitcher.add(view.frame(at: position)).outcome }
        #expect(outcome == .full)
        let image = try #require(stitcher.image())
        #expect(image.height == 900)
        #expect(firstDifference(image, view.page.cropping(to: CGRect(x: 0, y: 0, width: 600, height: 900))!) == nil)
    }

    @Test func elasticOverscrollLeavesNoBlankTail() throws {
        let view = Viewport(page: Page.article(height: 800))
        let stitcher = Stitcher()
        for position in [0, 180, 330, 400, 460, 430, 400] { stitcher.add(view.frame(at: position)) }
        #expect(stitcher.height == 800)
        #expect(firstDifference(try #require(stitcher.image()), view.page) == nil)
    }

    @Test func otherSizesAreDropped() {
        let view = Viewport(page: Page.article(height: 900))
        let stitcher = Stitcher()
        stitcher.add(view.frame(at: 0))
        #expect(stitcher.add(Page.article(width: 500, height: 400)).outcome == .dropped)
        #expect(stitcher.height == 400)
    }

    @Test func previewShowsTheGrowingEnd() throws {
        let view = Viewport(page: Page.article(height: 1500))
        let stitcher = Stitcher()
        for position in [0, 150, 300, 450] { stitcher.add(view.frame(at: position)) }
        let small = try #require(stitcher.preview(width: 60, maxHeight: 500))
        #expect(small.width == 60 && small.height == 85)
        #expect(try #require(stitcher.preview(width: 60, maxHeight: 40)).height == 40)
    }

    /// Random pairs of frames: never a wrong offset, and hardly any drops within easy reach.
    @Test func randomJumpsAreRightOrDropped() {
        var random = SeededRandom(3)
        var dropped = 0
        for seed in 0..<4 {
            let page = seed == 2 ? Page.table(height: 3400, rowHeight: 21) : Page.article(height: 3400, seed: UInt64(seed))
            let view = Viewport(page: page, header: seed % 2 * 40, footer: seed * 12, scrollBar: true)
            for _ in 0..<14 {
                let start = Int.random(in: 1000...1900, using: &random)
                let distance = Int.random(in: 1...900, using: &random) * (Bool.random(using: &random) ? 1 : -1)
                let stitcher = Stitcher(options: .init(scrollBarWidth: 16))
                stitcher.add(view.frame(at: start))
                switch stitcher.add(view.frame(at: start + distance)).outcome {
                case .moved(let offset): #expect(offset == distance)
                default: if abs(distance) < 240 { dropped += 1 }
                }
            }
        }
        #expect(dropped <= 1)
    }
}
