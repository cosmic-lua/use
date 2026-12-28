import AppKit
import Host

/// The actions of a person and what they see, for the tests.
extension Page {
  /// The window whose name is `name`.
  func named(_ name: String) -> WindowView? { windows.values.first { $0.name == name } }
  public func text(_ name: String) -> String? { named(name)?.text }
  public func tag(_ name: String) -> String? { named(name)?.tag_.text }
  public var names: [String] { strip.columns.map { $0.windows.map { windows[$0.id]?.name ?? "" }.joined(separator: " ") } }
  public var numbersInView: [Int] { strip.seen.map { $0 + 1 } }
  public func selection(_ name: String) -> String? { named(name)?.held?.text }
  public var active_: String? { current?.name }
  public func scrolled(_ name: String) -> Double? { named(name)?.top }
  public func scroll(_ name: String, to top: Double) { named(name)?.top = top }
  public func height(_ name: String) -> Double? { (named(name)?.frame.height).map { Double($0) } }
  /// The color of the letters of `words` in the text of a window, as the name of its kind.
  public func kind(_ words: String, in name: String) -> String? { guard let one = named(name) else { return nil }; let at = one.body.content.range(of: words); return at.location == NSNotFound ? nil : one.body.colors.color(at: at.location).kind }
  public func marked(_ name: String) -> [String] { guard let one = named(name) else { return [] }; return one.body.marks.map { one.body.content.substring(with: $0) } }
  public func found(_ name: String) -> Int { named(name)?.body.finds.count ?? 0 }

  /// Puts the cursor in the tag of a window, after its bar, or in the tag of the page.
  public func line(_ name: String?, _ words: String) {
    let tag = name.flatMap(named)?.tag_ ?? tag_
    tag.focus(); tag.insertText(words, replacementRange: NSRange(location: NSNotFound, length: 0))
  }
  public func enter() { (window?.firstResponder as? NSTextView)?.doCommand(by: #selector(NSResponder.insertNewline(_:))) }
  public func escape() { (window?.firstResponder as? NSTextView)?.doCommand(by: #selector(NSResponder.cancelOperation(_:))) }
  /// Types into the text of a window at the position after `words`, or at its start.
  public func type(_ letters: String, in name: String, after words: String = "") {
    guard let one = named(name) else { return }
    window?.makeFirstResponder(one.body); let at = one.body.content.range(of: words); one.body.setSelectedRange(NSRange(location: words.isEmpty ? 0 : NSMaxRange(at), length: 0))
    for letter in letters { one.body.insertText(String(letter), replacementRange: NSRange(location: NSNotFound, length: 0)) }
  }
  /// Puts `text` at the cursor of a window, as a paste does.
  public func insert(_ text: String, in name: String) { named(name)?.body.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0)) }
  public func press(_ command: String, in name: String?) { (name.flatMap(named)?.tag_ ?? tag_).press(command) }
  /// Presses the keys of a shortcut, such as `cmd+f`.
  public func keys(_ name: String) {
    let parts = name.split(separator: "+").map(String.init), flags: [String: NSEvent.ModifierFlags] = ["cmd": .command, "ctrl": .control, "alt": .option, "shift": .shift]
    let codes: [String: (String, UInt16)] = ["enter": ("\r", 36), "arrowup": ("\u{f700}", 126), "arrowdown": ("\u{f701}", 125), "a": ("a", 0), "z": ("z", 6), "f": ("f", 3), "g": ("g", 5), "1": ("1", 18), "2": ("2", 19), "3": ("3", 20), ",": (",", 43), ".": (".", 47)]
    let (sign, code) = codes[parts.last!]!, event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: parts.dropLast().reduce(into: []) { $0.insert(flags[$1]!) }, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window!.windowNumber, context: nil, characters: sign, charactersIgnoringModifiers: sign, isARepeat: false, keyCode: code)!
    if !shortcut(event) { NSLog("no shortcut for %@", name) }
  }
  /// Clicks on `words` in the text of a window.
  public func click(_ words: String, in name: String, times: Int = 1, flags: NSEvent.ModifierFlags = []) {
    guard let one = named(name), let window else { return }
    let at = one.body.content.range(of: words); one.body.sight(at); layoutSubtreeIfNeeded()
    guard let box = one.body.boxes(NSRange(location: at.location, length: 1)).first else { return }
    let point = one.body.convert(NSPoint(x: box.midX, y: box.midY), to: nil)
    let event = { (kind: NSEvent.EventType, n: Int) in NSEvent.mouseEvent(with: kind, location: point, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: n, pressure: 1)! }
    for n in 1...times {
      // The text view waits for the button to go up, so that event must be there before.
      NSApp.postEvent(event(.leftMouseUp, n), atStart: false); one.body.mouseDown(with: event(.leftMouseDown, n))
      if let up = NSApp.nextEvent(matching: .leftMouseUp, until: nil, inMode: .eventTracking, dequeue: true) { one.body.mouseUp(with: up) }
    }
  }
  /// Moves a window to a point of the page, from 0 to 1 in both directions, as a drag of its box does.
  public func move(_ name: String, x: Double, y: Double) {
    guard let one = named(name) else { return }
    measured(); drop(one.id, at: NSPoint(x: bounds.width * x, y: bounds.height * y), from: strip); needsLayout = true; layoutSubtreeIfNeeded(); keep()
  }
  /// Writes a picture of the page.
  public func picture(_ file: URL) {
    layoutSubtreeIfNeeded()
    guard let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return }
    cacheDisplay(in: bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: file)
  }
}
