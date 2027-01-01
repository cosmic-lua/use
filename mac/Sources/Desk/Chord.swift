import AppKit

/// Keys in place of the other buttons of a mouse, as in Plan 9: while the button that selects is down, Option cuts the selection and Cmd pastes over it.
/// AppKit gives no key to a view while it follows a drag, so this asks for the keys.
@MainActor final class Chord {
  private weak var text: Text?
  private weak var page: Page?
  private var timer: Timer?, were: NSEvent.ModifierFlags
  /// Whether AppKit still follows the drag. It then ends before the text changes, because AppKit knows the start of the drag only as a position.
  private var loops: Bool
  private var waits: NSEvent.ModifierFlags?
  init(_ text: Text, _ page: Page?, loops: Bool = true) {
    self.text = text; self.page = page; self.loops = loops; were = page?.buttons.keys() ?? []
    let timer = Timer(timeInterval: 0.02, repeats: true) { [weak self] timer in MainActor.assumeIsolated { if let self { self.looks() } else { timer.invalidate() } } }
    RunLoop.main.add(timer, forMode: .common); self.timer = timer
  }
  func stop() { timer?.invalidate() }
  private func looks() {
    guard let text, let page, page.buttons.button() else { return stop() }
    let keys = page.buttons.keys(), new = keys.subtracting(were).intersection([.option, .command]); were = keys
    guard !new.isEmpty, waits == nil else { return }
    let key: NSEvent.ModifierFlags = new.contains(.option) ? .option : .command
    if !loops { text.does(key); return }
    waits = key
    if let window = text.window, let up = NSEvent.mouseEvent(with: .leftMouseUp, location: window.convertPoint(fromScreen: page.hand.pointer.at), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0) { window.postEvent(up, atStart: true) }
  }
  /// AppKit follows the drag no longer. Returns whether a key ended it.
  func ended() -> Bool {
    loops = false; guard let key = waits else { stop(); return false }
    waits = nil; text?.does(key); return true
  }
}
