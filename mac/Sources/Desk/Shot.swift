import AppKit
import Host

/// Pictures of the page and of a window, for the files /dev/screen, /dev/window and `window` of each window (static/home/lib/pictures.tl). This is the native
/// form of static/screen.js.
extension Page {
  /// Answers the message `screen`.
  func answers(_ it: Message) {
    var its: [String: Any] = ["n": it.n ?? 0]
    do { its["data"] = try shot(of: it.id).base64EncodedString() } catch { its["error"] = error.localizedDescription }
    write("page/screen", json(its))
  }
  /// Returns a picture of the window `id`, or of the page without an id, as PNG. A window that is not in view gets the height of its column.
  func shot(of id: String?) throws -> Data {
    if id != nil { lands() }; layoutSubtreeIfNeeded()
    guard let id else { return try shot(self) }
    guard let one = windows[id], let n = strip.column(of: id), let column = columns[strip.columns[n].id] else { throw Fault("this window is not on the page: a window opens with its first output") }
    if map != nil || visible(one) { return try shot(one) }
    if !strip.seen.contains(n) { column.place.size = NSSize(width: strip.width(of: n).rounded() - 1, height: area.frame.height) }
    return try one.posed(NSSize(width: column.place.width, height: column.free)) { try shot(one) }
  }
  /// Draws `view` with one pixel for each point, without its scrollbars.
  private func shot(_ view: NSView) throws -> Data {
    let size = view.bounds.size, wide = Int(size.width.rounded()), high = Int(size.height.rounded())
    guard wide > 0, high > 0 else { throw Fault("the page has no size now") }
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB) else { throw Fault("the Mac cannot make a picture of this size") }
    rep.size = size
    let bars = windows.values.compactMap { one in one.scroll.verticalScroller.map { ($0, $0.alphaValue) } }
    bars.forEach { $0.0.alphaValue = 0 }; defer { bars.forEach { $0.0.alphaValue = $0.1 } }
    view.cacheDisplay(in: view.bounds, to: rep)
    guard let data = rep.representation(using: .png, properties: [:]) else { throw Fault("the Mac cannot make a picture of this size") }
    return data
  }
}
