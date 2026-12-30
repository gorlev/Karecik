import AppKit
import Carbon.HIToolbox
import KarecikKit

extension OverlaySession: OverlayInput {
    /// A press that travels less than this is a click.
    private static let clickSlop: CGFloat = 3
    private static let slowFactor: CGFloat = 0.2

    func cancel() { finish(nil) }

    // MARK: Mouse

    func mouseMoved(_ event: NSEvent) {
        // Entering a display's panel. These events carry no deltas, and asking for them raises.
        if event.type == .mouseEntered {
            if !isSlow { cursor = NSEvent.mouseLocation; cursorMoved() }
            return
        }
        // Moving the cursor from code can echo as an event without movement, rounded to whole points.
        if event.deltaX == 0, event.deltaY == 0 { return }
        if isSlow {
            // Deltas keep coming when the hidden system cursor is stuck at a display's edge.
            cursor.x += event.deltaX * Self.slowFactor
            cursor.y -= event.deltaY * Self.slowFactor
            keepCursorOnDisplays()
        } else { cursor = NSEvent.mouseLocation }
        cursorMoved()
    }

    func mouseDown(_ event: NSEvent) {
        takeKeys()
        guard let surface = activeSurface else { return }
        pressed = (surface, pixel(on: surface), cursor)
    }

    func mouseUp(_ event: NSEvent) {
        guard let pressed else { return }
        if let drag {
            finish(.area(pressed.surface.display.area(pressed.surface.display.geometry.points(drag.rect))))
        } else {
            self.pressed = nil
            choose(on: pressed.surface, keepsGoing: event.modifierFlags.contains(.shift))
        }
    }

    private func cursorMoved() {
        if let pressed, drag == nil, mode != .color, mode != .window,
           hypot(cursor.x - pressed.point.x, cursor.y - pressed.point.y) >= Self.clickSlop {
            drag = SelectionDrag(anchor: pressed.pixel, limit: pressed.surface.display.geometry.pixelSize)
            applyModifiers(NSEvent.modifierFlags)
        }
        if let pressed { drag?.cursor = pixel(on: pressed.surface) }
        update()
    }

    /// Click or Return.
    private func choose(on surface: Surface, keepsGoing: Bool) {
        if mode == .color {
            guard let color = surface.view.picture?.color(at: pixel(on: surface)) else { return }
            collected.append(color)
            if keepsGoing { update() } else { finish(.colors(collected)) }
            return
        }
        guard let window = hoveredWindow else { return }
        let area = surface.display.area(surface.display.geometry.local(window.frame))
        guard !area.rect.isEmpty else { return }
        if case .area = mode { finish(.area(area)) } else { finish(.window(window, area)) }
    }

    // MARK: Keys

    func modifiersChanged(_ event: NSEvent) {
        let slow = mode != .window && event.modifierFlags.contains(.command)
        // Bring the system cursor back to where the crosshair is.
        if isSlow, !slow {
            warp()
            // Key-up events do not arrive while Command is down. Keys still held repeat and turn these on again.
            isZoomed = false
            drag?.endMove()
        }
        isSlow = slow
        applyModifiers(event.modifierFlags)
        update()
    }

    private func applyModifiers(_ flags: NSEvent.ModifierFlags) {
        drag?.isSquare = flags.contains(.shift)
        drag?.isCentered = flags.contains(.option)
    }

    func keyDown(_ event: NSEvent) {
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        switch Int(event.keyCode) {
        case kVK_Escape: cancel()
        case kVK_Return, kVK_ANSI_KeypadEnter: confirm(keepsGoing: event.modifierFlags.contains(.shift))
        case kVK_Tab: copyColor()
        case kVK_Space: if drag?.isMoving == false { drag?.beginMove() }
        case kVK_LeftArrow: nudge(-step, 0)
        case kVK_RightArrow: nudge(step, 0)
        case kVK_UpArrow: nudge(0, -step)
        case kVK_DownArrow: nudge(0, step)
        default: letter(event, step: step)
        }
    }

    private func letter(_ event: NSEvent, step: CGFloat) {
        let command = event.modifierFlags.contains(.command)
        switch Self.letter(of: event) {
        case "a" where command, "f": takeFullScreen()
        case "w": nudge(0, -step)
        case "a": nudge(-step, 0)
        case "s": nudge(0, step)
        case "d": nudge(step, 0)
        case "z": if !isZoomed { isZoomed = true; update() }
        case "l" where !event.isARepeat: settings.showLoupe.toggle(); update()
        case "c" where !event.isARepeat: cycleFormat()
        case "?" where !event.isARepeat: showsHints.toggle(); update()
        default: break
        }
    }

    func keyUp(_ event: NSEvent) {
        if Int(event.keyCode) == kVK_Space, drag?.isMoving == true { drag?.endMove(); update() }
        if isZoomed, Self.letter(of: event) == "z" { isZoomed = false; update() }
    }

    /// The typed letter, or the one on a US keyboard when the layout has no Latin letters.
    private static func letter(of event: NSEvent) -> String {
        let typed = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if event.characters == "?" { return "?" }
        if typed.unicodeScalars.allSatisfy(\.isASCII), !typed.isEmpty { return typed }
        let keys = [kVK_ANSI_W: "w", kVK_ANSI_A: "a", kVK_ANSI_S: "s", kVK_ANSI_D: "d", kVK_ANSI_F: "f",
                    kVK_ANSI_Z: "z", kVK_ANSI_L: "l", kVK_ANSI_C: "c"]
        return keys[Int(event.keyCode)] ?? typed
    }

    private func confirm(keepsGoing: Bool) {
        guard let surface = activeSurface else { return }
        if let drag { finish(.area(surface.display.area(surface.display.geometry.points(drag.rect)))) }
        else { choose(on: surface, keepsGoing: keepsGoing) }
    }

    private func takeFullScreen() {
        guard mode != .color, let surface = activeSurface else { return }
        finish(.area(surface.display.fullArea))
    }

    private func copyColor() {
        guard let surface = activeSurface, let color = surface.view.picture?.color(at: pixel(on: surface)) else { return }
        ColorText.copy(ColorText.string(color, settings.colorFormat))
        copiedUntil = Date().addingTimeInterval(0.9)
        update()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            self?.update()
        }
    }

    private func cycleFormat() {
        let all = AppSettings.ColorFormat.allCases
        let next = (all.firstIndex(of: settings.colorFormat) ?? 0) + 1
        settings.colorFormat = all[next % all.count]
        update()
    }

    // MARK: Moving the cursor

    private func nudge(_ dx: CGFloat, _ dy: CGFloat) {
        guard let surface = activeSurface else { return }
        let geometry = surface.display.geometry, p = pixel(on: surface)
        cursor = geometry.center(ofPixel: geometry.clampPixel(CGPoint(x: p.x + dx, y: p.y + dy)))
        warp()
        cursorMoved()
    }

    private func warp() {
        CGWarpMouseCursorPosition(DisplayGeometry.flip(cursor, primaryHeight: Display.primaryHeight))
        // Ends the short pause in mouse movement that follows a warp.
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    private func keepCursorOnDisplays() {
        guard !surfaces.contains(where: { $0.display.geometry.contains(cursor) }) else { return }
        let nearest = surfaces.map { surface -> CGPoint in
            let geometry = surface.display.geometry
            return geometry.center(ofPixel: geometry.pixel(at: cursor))
        }.min { hypot($0.x - cursor.x, $0.y - cursor.y) < hypot($1.x - cursor.x, $1.y - cursor.y) }
        if let nearest { cursor = nearest }
    }
}
