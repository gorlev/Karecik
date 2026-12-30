import CoreGraphics
import Foundation
import Testing
@testable import Karecik

@Test func pinResizeKeepsThePointUnderTheCursor() {
    let frame = CGRect(x: 100, y: 100, width: 200, height: 100)
    let point = CGPoint(x: 150, y: 175)
    let bigger = PinGeometry.resized(frame, by: 2, around: point, natural: CGSize(width: 200, height: 100))
    #expect(bigger == CGRect(x: 50, y: 25, width: 400, height: 200))
    let tiny = PinGeometry.resized(frame, by: 0.001, around: point, natural: CGSize(width: 200, height: 100))
    #expect(tiny.height == 40)
    #expect(PinGeometry.fade(1, by: -5) == 0.2)
}

@Test func pinStartsAtPointSizeWhereItWasCaptured() {
    let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
    let placed = PinGeometry.initialFrame(image: CGSize(width: 400, height: 200), scale: 2,
                                          at: CGRect(x: 10, y: 20, width: 200, height: 100), screen: screen)
    #expect(placed == CGRect(x: 10, y: 20, width: 200, height: 100))
    #expect(PinGeometry.initialFrame(image: CGSize(width: 4000, height: 2000), scale: 1, at: nil, screen: screen).width == 900)
}

@Test func shutterSoundIsAShortQuietWave() {
    let wave = Sounds.shutterWave()
    #expect(wave.prefix(4) == Data("RIFF".utf8))
    #expect(wave.count < 20_000)
}
