import AppKit

/// The mouse pointer.
@MainActor public protocol Pointer: AnyObject {
  /// Its place on the screen, from the bottom left.
  var at: NSPoint { get }
  /// Whether the app can move it: the app is in front, and no button is down.
  var free: Bool { get }
  func move(to point: NSPoint)
}
public final class Mouse: Pointer {
  public init() {}
  public var at: NSPoint { NSEvent.mouseLocation }
  public var free: Bool { NSApp.isActive && NSEvent.pressedMouseButtons == 0 }
  public func move(to point: NSPoint) {
    // This call counts from the top left of the first screen.
    CGWarpMouseCursorPosition(CGPoint(x: point.x, y: NSScreen.screens[0].frame.maxY - point.y))
    // Without this, macOS holds the pointer still for a moment.
    CGAssociateMouseAndMouseCursorPosition(1)
  }
}

/// Moves the pointer to the result of a click, as Acme does (`moveto`, `savemouse`, `restoremouse` and `movetodel` in its source), so that the next click
/// needs no way. It moves only if the person has not moved it since the click, and has pressed no key.
@MainActor final class Hand {
  var pointer: Pointer = Mouse()
  /// The place of the last click. A key, or a move of the pointer by this class, ends it.
  private var click: NSPoint?
  /// The command of the last click, and the id of its tag, if it was in a tag.
  private(set) var command: (id: String, name: String)?
  /// The windows that have appeared since the last click, and the last one to which the pointer went, with the place from which it came.
  var new: Set<String> = []
  private var opened: (id: String, from: NSPoint)?
  /// A window that goes to another column. The pointer goes along.
  var carried: String?

  func clicked() { click = pointer.at; command = nil; new = []; carried = nil }
  func pressed(_ name: String, in id: String) { command = (id, name) }
  func typed() { click = nil }
  /// Moves the pointer to `point` of the screen, if it is still at the click. `opens` is the id of the window that the click has opened.
  func follow(to point: NSPoint, opens: String? = nil) {
    guard let click, pointer.free, hypot(click.x - pointer.at.x, click.y - pointer.at.y) < 4 else { return }
    if let opens { opened = (opens, click) }
    pointer.move(to: point); self.click = nil
  }
  /// Returns the pointer to the place from which it came into the window `id`. Returns false if that was not the last place it came to.
  func returns(from id: String) -> Bool { guard let its = opened, its.id == id else { return false }; opened = nil; follow(to: its.from); return true }
  /// The person moved a window or a column by its handle, so the last place can be another part of the page.
  func dragged() { opened = nil; clicked() }
}
