import CoreGraphics
import Foundation
import QuartzCore
import Testing
@testable import KarecikKit

@Suite struct RenderTests {
    let page = picture(400, 300)

    @Test func plainShotIsReturnedUntouched() {
        #expect(ShotRenderer.export(Shot(base: page, scale: 2)) === page)
        var s = Shot(base: picture(100, 80) { $0.box(red, 10, 20, 30, 10) }, scale: 1)
        s.crop = CGRect(x: 10, y: 20, width: 30, height: 10)
        let out = rendered(s)
        #expect(out.width == 30 && out.height == 10)
        #expect(close(out.color(x: 0, y: 0), red) && close(out.color(x: 29, y: 9), red))
    }

    @Test func baseKeepsOrientationAndColorSpace() {
        let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
        let base = picture(100, 100, space: p3) { $0.box(red, 0, 0, 100, 20) }
        let s = shot(base, object(.line, .zero, [CGPoint(x: 5, y: 60), CGPoint(x: 40, y: 60)]))
        let image = ShotRenderer.export(s)!, out = PixelBuffer(image)!
        #expect(image.colorSpace?.name == p3.name)
        #expect(close(out.color(x: 50, y: 5), red) && close(out.color(x: 50, y: 95), white))
        #expect(close(out.color(x: 20, y: 60), RGBA.palette[0]))
    }

    @Test func downscaleDividesByScale() {
        let s = shot(page, scale: 2, object(.rectangle, CGRect(x: 100, y: 100, width: 100, height: 100)) { $0.style.fill = .solid })
        let out = rendered(s, downscale: true)
        #expect(out.width == 200 && out.height == 150)
        #expect(close(out.color(x: 75, y: 75), RGBA.palette[0]) && close(out.color(x: 40, y: 40), white))
    }

    @Test(arguments: Style.Arrow.allCases) func arrowsReachBothEnds(_ style: Style.Arrow) {
        let a = object(.arrow, .zero, [CGPoint(x: 50, y: 150), CGPoint(x: 350, y: 150)]) { $0.style.arrow = style; $0.style.lineWidth = 10 }
        let out = rendered(shot(page, a))
        #expect(!close(out.color(x: 344, y: 150), white) && close(out.color(x: 354, y: 150), white))
        #expect(!close(out.color(x: 54, y: 150), white) && close(out.color(x: 42, y: 150), white))
        // The head is wider than the shaft.
        #expect(Measure.edges(from: CGPoint(x: 325, y: 120), in: out)!.down < 30)
        #expect(close(out.color(x: 200, y: 165), white))
    }

    @Test func taperedArrowGrowsTowardTheHead() {
        let a = object(.arrow, .zero, [CGPoint(x: 50, y: 150), CGPoint(x: 350, y: 150)]) { $0.style.lineWidth = 20 }
        let out = rendered(shot(page, a))
        func thickness(_ x: Int) -> Int { (0..<300).filter { !close(out.color(x: x, y: $0), white, 0.3) }.count }
        #expect(thickness(70) < thickness(150) && thickness(150) < thickness(250) && thickness(275) > thickness(250) * 2 - 14)
    }

    @Test func bendMovesTheMiddle() {
        let a = object(.arrow, .zero, [CGPoint(x: 50, y: 150), CGPoint(x: 350, y: 150)]) { $0.bend = 60; $0.style.lineWidth = 10 }
        let out = rendered(shot(page, a))
        #expect(close(out.color(x: 200, y: 210), RGBA.palette[0]) && close(out.color(x: 200, y: 150), white))
    }

    @Test func shapesFillAsAsked() {
        let r = CGRect(x: 50, y: 50, width: 100, height: 100)
        func middle(_ fill: Style.Fill, _ kind: Annotation.Kind = .rectangle) -> RGBA {
            rendered(shot(page, object(kind, r) { $0.style.fill = fill; $0.style.color = blue })).color(x: 100, y: 100)
        }
        #expect(close(middle(.none), white) && close(middle(.solid), blue) && close(middle(.solid, .oval), blue))
        #expect(close(middle(.translucent), RGBA(0.8, 0.8, 1)))
        let faded = rendered(shot(page, object(.rectangle, r) { $0.style.fill = .solid; $0.style.color = blue; $0.style.opacity = 0.5; $0.style.shadow = true }))
        // Border and fill overlap, and there is a shadow, but the color stays even.
        #expect(close(faded.color(x: 100, y: 100), RGBA(0.5, 0.5, 1)) && close(faded.color(x: 51, y: 100), RGBA(0.5, 0.5, 1)))
    }

    @Test func rotationTurnsShapes() {
        let a = object(.rectangle, CGRect(x: 100, y: 140, width: 200, height: 20)) { $0.style.fill = .solid; $0.rotation = .pi / 2 }
        let out = rendered(shot(page, a))
        #expect(!close(out.color(x: 200, y: 60), white) && close(out.color(x: 120, y: 150), white))
    }

    @Test func sketchIsStableAndSeeded() {
        func image(_ seed: UInt64) -> Data {
            let a = object(.oval, CGRect(x: 80, y: 60, width: 200, height: 160)) { $0.style.sketch = true; $0.style.seed = seed }
            return ShotRenderer.export(shot(page, a))!.dataProvider!.data! as Data
        }
        #expect(image(3) == image(3) && image(3) != image(4))
    }

    @Test func highlighterKeepsTextDark() {
        let base = picture(200, 100) { $0.box(black, 90, 30, 20, 40) }
        let stroke = object(.highlighter, .zero, [CGPoint(x: 20, y: 50), CGPoint(x: 180, y: 50)]) { $0.style.lineWidth = 30; $0.style.color = RGBA.palette[2] }
        let out = rendered(shot(base, stroke))
        #expect(close(out.color(x: 100, y: 50), black))
        #expect(out.color(x: 50, y: 50).b < 0.7 && out.color(x: 50, y: 50).r > 0.95)
        let dark = rendered(shot(picture(200, 100, black), stroke))
        #expect(dark.color(x: 50, y: 50).r > 0.3)
    }

    @Test func textIsUprightAndPlated() {
        // "L" has its bar at the bottom, to the right of the stem.
        let a = object(.text, CGRect(x: 100, y: 50, width: 0, height: 0)) { $0.text = "L"; $0.style.textLook = .plain; $0.style.fontSize = 100; $0.style.color = black }
        let out = rendered(shot(page, a))
        let ink = (0..<300).flatMap { y in (0..<400).filter { out.color(x: $0, y: y).r < 0.3 }.map { (x: $0, y: y) } }
        let bottom = ink.map(\.y).max()!, top = ink.map(\.y).min()!
        func width(_ y: Int) -> Int { ink.filter { $0.y == y }.count }
        #expect(width(bottom - 4) > width(top + 4) * 2)
        #expect(ink.map(\.x).min()! >= 100 && top > 50)

        let plate = object(.text, CGRect(x: 100, y: 50, width: 0, height: 0)) { $0.text = "Hi"; $0.style.color = RGBA.palette[2] }
        let frame = TextLayout.frame(plate), plated = rendered(shot(page, plate))
        #expect(close(plated.color(x: Int(frame.minX) + 3, y: Int(frame.midY)), RGBA.palette[2]))
        #expect(TextLayout.textColor(plate.style) == .ink)
        #expect(TextLayout.textSize(object(.text)).height > 30)
    }

    @Test func calloutPointsAtItsTip() {
        let a = object(.text, CGRect(x: 100, y: 50, width: 0, height: 0)) { $0.text = "Look here"; $0.style.textLook = .callout; $0.points = [CGPoint(x: 150, y: 200)] }
        let out = rendered(shot(page, a))
        #expect(!close(out.color(x: 150, y: 190), white) && close(out.color(x: 150, y: 210), white))
    }

    @Test func countersWriteNumbersLettersAndRomans() {
        func label(_ n: Int, _ c: Style.Counter) -> String { LabelDrawing.label(object(.counter) { $0.number = n; $0.style.counter = c }) }
        #expect([1, 26, 27, 703].map { label($0, .letters) } == ["A", "Z", "AA", "AAA"])
        #expect([4, 9, 14, 1994].map { label($0, .roman) } == ["IV", "IX", "XIV", "MCMXCIV"])
        #expect(label(12, .numbers) == "12" && label(0, .roman) == "0")
        let a = object(.counter, CGRect(x: 100, y: 100, width: 0, height: 0)) { $0.points = [CGPoint(x: 100, y: 200)] }
        let out = rendered(shot(page, a))
        #expect(close(out.color(x: 82, y: 100), RGBA.palette[0]) && !close(out.color(x: 100, y: 185), white))
    }

    @Test func spotlightsShareOneDimLayer() {
        let s = shot(page, object(.spotlight, CGRect(x: 20, y: 20, width: 100, height: 100)) { $0.style.dim = 0.5 },
                     object(.spotlight, CGRect(x: 80, y: 20, width: 200, height: 100)) { $0.style.dim = 0.5 })
        let out = rendered(s)
        #expect(close(out.color(x: 60, y: 60), white) && close(out.color(x: 100, y: 60), white) && close(out.color(x: 200, y: 60), white))
        #expect(abs(out.color(x: 200, y: 200).r - 0.51) < 0.03)
    }

    @Test func spotlightLeavesClearPixelsClear() {
        let base = picture(100, 100, nil, opaque: false) { $0.box(white, 0, 0, 100, 50) }
        let out = rendered(shot(base, object(.spotlight, CGRect(x: 0, y: 0, width: 20, height: 20)) { $0.style.dim = 0.5 }))
        #expect(out.color(x: 60, y: 90).a == 0 && abs(out.color(x: 60, y: 20).r - 0.51) < 0.03)
    }

    @Test func magnifierEnlargesItsSource() {
        let base = picture(400, 300) { $0.box(blue, 45, 45, 10, 10) }
        let a = object(.magnifier, CGRect(x: 200, y: 100, width: 120, height: 120), [CGPoint(x: 50, y: 50)]) { $0.style.magnification = 4 }
        let out = rendered(shot(base, a))
        #expect(close(out.color(x: 260, y: 160), blue) && close(out.color(x: 277, y: 160), blue) && close(out.color(x: 285, y: 160), white))
    }

    @Test func overlayIsUprightWithOpacity() {
        var s = Shot(base: page, scale: 1)
        let id = UUID()
        s.assets[id] = picture(10, 10, blue) { $0.box(red, 0, 0, 10, 5) }
        s.annotations = [object(.image, CGRect(x: 100, y: 100, width: 100, height: 100)) { $0.assetID = id; $0.style.opacity = 0.5 }]
        let out = rendered(s)
        #expect(close(out.color(x: 150, y: 110), RGBA(1, 0.5, 0.5)) && close(out.color(x: 150, y: 190), RGBA(0.5, 0.5, 1)))
    }

    @Test func rulerLabels() {
        let a = object(.ruler, .zero, [CGPoint(x: 10, y: 10), CGPoint(x: 135, y: 10)])
        #expect(RulerDrawing.label(a, scale: 2) == "62.5 pt" && RulerDrawing.label(a, scale: 1) == "125 pt")
        var pixels = a
        pixels.text = "px"
        #expect(RulerDrawing.label(pixels, scale: 2) == "125 px")
    }

    @Test func guideCrossesTheFrame() {
        let out = rendered(shot(page, object(.guide, CGRect(x: 0, y: 0, width: 1, height: 0), [CGPoint(x: 5, y: 150)]) { $0.style.lineWidth = 2 }))
        #expect(out.width == 400 && !close(out.color(x: 399, y: 150), white) && !close(out.color(x: 0, y: 150), white))
    }

    @Test func canvasGrowsOnlyWhereNothingWasCropped() {
        let out = object(.arrow, .zero, [CGPoint(x: 300, y: 100), CGPoint(x: 460, y: 100)])
        var s = shot(page, out)
        #expect(ShotRenderer.contentBounds(s).maxX > 460 && ShotRenderer.contentBounds(s).minX == 0)
        #expect(ShotRenderer.export(s)!.width > 460)
        s.crop = CGRect(x: 0, y: 0, width: 350, height: 300)
        #expect(ShotRenderer.contentBounds(s) == s.crop)
        s.crop = CGRect(x: 100, y: 50, width: 300, height: 200)
        #expect(ShotRenderer.contentBounds(s).maxX > 460 && ShotRenderer.contentBounds(s).minX == 100)
        s.annotations = [object(.redact, CGRect(x: 380, y: 0, width: 200, height: 20))]
        s.crop = nil
        #expect(ShotRenderer.contentBounds(s) == s.baseRect)
    }

    @Test func skippingLeavesOneOut() {
        let a = object(.rectangle, CGRect(x: 50, y: 50, width: 100, height: 100)) { $0.style.fill = .solid }
        let image = picture(400, 300) { ShotRenderer.drawAnnotations(shot(page, a), in: $0, skipping: a.id) }
        #expect(close(PixelBuffer(image)!.color(x: 100, y: 100), white))
    }

    /// Retina views measure CGContext shadows in points, bitmaps in pixels.
    @Test @MainActor func canvasMatchesExportOnRetina() {
        final class Canvas: NSObject, CALayerDelegate {
            var shot: Shot!
            func draw(_ layer: CALayer, in ctx: CGContext) {
                ctx.translateBy(x: 0, y: layer.bounds.height)
                ctx.scaleBy(x: 1, y: -1)
                ShotRenderer.drawScene(shot, in: ctx)
            }
        }
        let canvas = Canvas()
        canvas.shot = shot(page, object(.rectangle, CGRect(x: 100, y: 100, width: 100, height: 60)) { $0.style.lineWidth = 20; $0.style.shadow = true })
        let layer = CALayer()
        layer.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
        layer.contentsScale = 2
        layer.delegate = canvas
        layer.display()
        let bitmap = CGContext(data: nil, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 0, space: Drawing.sRGB,
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        bitmap.scaleBy(x: 2, y: 2)
        layer.render(in: bitmap)
        let onScreen = PixelBuffer(bitmap.makeImage()!)!, exported = rendered(canvas.shot)
        for y in stride(from: 60, to: 220, by: 7) {
            for x in stride(from: 61, to: 240, by: 9) {
                #expect(close(onScreen.color(x: x * 2, y: y * 2), exported.color(x: x, y: y), 0.12), "\(x) \(y)")
            }
        }
    }
}

@Suite struct BackdropTests {
    let base = picture(200, 100, blue)

    @Test func layoutPadsAndKeepsAspect() {
        var b = Backdrop()
        b.padding = 0.1
        let plain = ShotRenderer.backdropLayout(b, content: CGSize(width: 200, height: 100), scale: 2)
        #expect(plain.outer == CGSize(width: 240, height: 140) && plain.content == CGRect(x: 20, y: 20, width: 200, height: 100))
        for aspect in Backdrop.Aspect.allCases {
            guard let ratio = aspect.ratio else { continue }
            b.aspect = aspect
            let l = ShotRenderer.backdropLayout(b, content: CGSize(width: 200, height: 100), scale: 2)
            #expect(abs(l.outer.width / l.outer.height - ratio) < 0.02)
            #expect(l.content.minX >= 20 && l.content.minY >= 20 && l.outer.width >= 240 && l.outer.height >= 140)
        }
    }

    @Test func cardIsRoundedOverItsFill() {
        var s = Shot(base: base, scale: 1), b = Backdrop()
        b.fill = .solid(red); b.padding = 0.2; b.cornerRadius = 20; b.shadow = 0
        s.backdrop = b
        let out = rendered(s)
        #expect(out.width == 280 && out.height == 180)
        #expect(close(out.color(x: 2, y: 2), red) && close(out.color(x: 41, y: 41), red) && close(out.color(x: 140, y: 90), blue))
        s.backdrop!.shadow = 1
        let shaded = rendered(s)
        #expect(shaded.color(x: 140, y: 146).r < 0.85 && shaded.color(x: 140, y: 146).r < shaded.color(x: 140, y: 34).r)
        s.backdrop!.fill = .transparent; s.backdrop!.shadow = 0
        #expect(rendered(s).color(x: 5, y: 5).a == 0)
    }

    @Test func fillsCoverEverything() {
        var s = Shot(base: base, scale: 1)
        let id = UUID()
        s.assets[id] = picture(10, 30, green)
        for (fill, expected) in [(Backdrop.Fill.image(id), green), (.gradient("fog"), RGBA(hex: 0xF4F5F7)), (.gradient("gone"), GradientPreset.all[0].colors[0]), (.blurredSelf, RGBA(0, 0, 0.92))] {
            var b = Backdrop()
            b.fill = fill; b.padding = 0.2; b.shadow = 0
            s.backdrop = b
            #expect(close(rendered(s).color(x: 1, y: 1), expected, 0.08), "\(fill)")
        }
    }

    @Test func annotationsMayLeaveTheCard() {
        var s = shot(base, object(.arrow, .zero, [CGPoint(x: 100, y: 50), CGPoint(x: 260, y: 50)]))
        s.backdrop = Backdrop()
        s.backdrop!.fill = .solid(white)
        let out = rendered(s), origin = ShotRenderer.sceneOrigin(s)
        #expect(out.width == Int(ShotRenderer.sceneSize(s).width))
        #expect(close(out.color(x: Int(origin.x) + 250, y: Int(origin.y) + 50), RGBA.palette[0]))
    }
}
