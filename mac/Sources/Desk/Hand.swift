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
  /// The place of the last click, and the same if the click asked the program for something and the pointer has not gone to the answer.
  private var place = NSPoint.zero, click: NSPoint?
  /// The command of that click, and the id of its tag, if it was a command.
  private(set) var command: (id: String, name: String)?
  /// The windows that have appeared since the last click, and the last one to which the pointer went, with the place from which it came.
  var new: Set<String> = []
  private var opened: (id: String, from: NSPoint)?
  /// A window that goes to another column. The pointer goes along.
  var carried: String?
  /// A window or a column that gets another size after a click on its box. The pointer stays on the box.
  var sized: String?
  /// Whether the pointer has moved since the last click, and whether it had before that click. macOS can count such a click as the second one.
  private var moved = false
  private(set) var came = false

  func clicked() { place = pointer.at; click = nil; command = nil; new = []; carried = nil; sized = nil; came = moved; moved = false }
  func isFirst(_ event: NSEvent) -> Bool { event.clickCount == 1 || came }
  /// The last click asks the program for something.
  func asks(_ command: (id: String, name: String)? = nil) { click = place; self.command = command }
  func typed() { click = nil }
  /// Whether the pointer is still at the click, and can go to its answer.
  var goes: Bool { click.map { pointer.free && hypot($0.x - pointer.at.x, $0.y - pointer.at.y) < 4 } == true }
  /// Moves the pointer to `point` of the screen, if it is still at the click. `opens` is the id of the window that the click has opened.
  func follow(to point: NSPoint, opens: String? = nil) {
    guard let click, goes else { return }
    if let opens { opened = (opens, click) }
    pointer.move(to: point); self.click = nil; moved = true
  }
  /// Returns the pointer to the place from which it came into the window `id`. Returns false if that was not the last place it came to.
  func returns(from id: String) -> Bool { let its = opened; opened = nil; if let its, its.id == id { follow(to: its.from); return true }; return false }
  /// The parts of the page have moved, so the last place can be another part now.
  func forget() { opened = nil }
}
