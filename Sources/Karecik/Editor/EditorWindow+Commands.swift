import AppKit
import KarecikKit

/// Menu commands. They arrive through the responder chain; typing in a text field wins over them.
extension EditorWindowController {
    @objc func copy(_ sender: Any?) {
        if model.marquee != nil { model.copyMarquee() }
        else if !model.selection.isEmpty { model.copySelection() }
        else { copyPicture() }
    }
    @objc func cut(_ sender: Any?) { model.copySelection(); model.deleteSelection() }
    @objc func paste(_ sender: Any?) { model.paste() }
    @objc override func selectAll(_ sender: Any?) { model.selectAll() }
    @objc func delete(_ sender: Any?) { if model.marquee != nil { model.eraseMarquee() } else { model.deleteSelection() } }
    @objc func duplicateObjects(_ sender: Any?) { model.duplicateSelection() }
    @objc func bringToFront(_ sender: Any?) { model.reorder(.front) }
    @objc func bringForward(_ sender: Any?) { model.reorder(.forward) }
    @objc func sendBackward(_ sender: Any?) { model.reorder(.backward) }
    @objc func sendToBack(_ sender: Any?) { model.reorder(.back) }

    @objc func cropPicture(_ sender: Any?) { model.cropToMarquee() }
    @objc func resetCrop(_ sender: Any?) { model.resetCrop() }
    @objc func trimBorders(_ sender: Any?) { model.trimBorders() }
    @objc func cutOutRows(_ sender: Any?) { model.cutOut(rows: true) }
    @objc func cutOutColumns(_ sender: Any?) { model.cutOut(rows: false) }
    @objc func rotateRight(_ sender: Any?) { model.rotate() }
    @objc func rotateLeft(_ sender: Any?) { model.rotate(clockwise: false) }
    @objc func flipHorizontal(_ sender: Any?) { model.flip(horizontal: true) }
    @objc func flipVertical(_ sender: Any?) { model.flip(horizontal: false) }
    @objc func copyPictureText(_ sender: Any?) { model.copyText() }
    @objc func hideSensitiveInfo(_ sender: Any?) { model.hideSensitive() }

    @objc func chooseTool(_ sender: NSMenuItem) {
        if let tool = (sender.representedObject as? String).flatMap(Tool.init(rawValue:)) { model.choose(tool) }
    }

    @objc func zoomIn(_ sender: Any?) { model.canvas?.zoomStep(up: true) }
    @objc func zoomOut(_ sender: Any?) { model.canvas?.zoomStep(up: false) }
    @objc func zoomToFit(_ sender: Any?) { model.canvas?.fit() }
    @objc func zoomActual(_ sender: Any?) { model.canvas?.zoom(toFactor: 1) }
    @objc func zoomDouble(_ sender: Any?) { model.canvas?.zoom(toFactor: 2) }
    @objc func toggleOnTop(_ sender: Any?) {
        guard let window else { return }
        window.level = window.level == .floating ? .normal : .floating
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        let objects = !model.selection.isEmpty, area = model.marquee != nil
        switch item.action {
        case #selector(chooseTool): item.state = item.representedObject as? String == model.tool.rawValue ? .on : .off
        case #selector(toggleOnTop): item.state = window?.level == .floating ? .on : .off
        case #selector(cut), #selector(duplicateObjects), #selector(bringToFront), #selector(bringForward), #selector(sendBackward), #selector(sendToBack): return objects
        case #selector(delete): return objects || area
        case #selector(cropPicture), #selector(cutOutRows), #selector(cutOutColumns): return area && !model.busy
        case #selector(resetCrop): return model.shot.crop != nil
        case #selector(uploadPicture): item.isHidden = AppSettings.shared.uploadKind == .off; return !model.busy
        case #selector(saveComparison): return model.selected.contains { $0.kind == .image }
        case #selector(trimBorders), #selector(rotateRight), #selector(rotateLeft), #selector(flipHorizontal), #selector(flipVertical),
             #selector(copyPictureText), #selector(hideSensitiveInfo), #selector(resizePicture),
             #selector(addCaptureBelow), #selector(addCaptureAbove), #selector(addCaptureLeft), #selector(addCaptureRight): return !model.busy
        default: break
        }
        return true
    }
}
