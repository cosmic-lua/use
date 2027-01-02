import AppKit
import Host

/// The actions of a person and what they see, for the tests.
extension Page {
  /// The window whose name is `name`.
  func named(_ name: String) -> WindowView? { windows.values.first { $0.name == name } }
  public func text(_ name: String) -> String? { named(name)?.text }
  /// Forgets the key of the disk, as an app that starts.
  public func forgets() { session.forgets() }
  /// What a window asks for above its text: the words of the field for a key, or those of the button that deletes one.
  public func asked(_ name: String) -> String? { let one = named(name)?.secret; return (one as? NSButton)?.title ?? (one as? NSTextField)?.placeholderString }
  /// The person types a key there and presses Enter, or presses the button.
  public func gives(_ key: String? = nil, in name: String) { guard let one = named(name)?.secret else { return }; if let key { one.stringValue = key }; one.sendAction(one.action, to: one.target) }
  /// The rows of the tag of a window, or of the page, and whether its background holds them all.
  public func rows(_ name: String?) -> (count: Int, whole: Bool) {
    guard let name else { let high = tag_.textHeight; return (Int((high / look.tall).rounded()), bar.frame.height >= high + 12) }
    guard let one = named(name) else { return (0, false) }
    let high = one.tag_.textHeight
    return (Int((high / look.tall).rounded()), one.bar.frame.height >= high + 12)
  }
  /// Selects a part of a rendered text, from the start of `from` to the end of `to`. Returns the areas of the selection, and what a copy has.
  public func picks(_ from: String, _ to: String, in name: String) -> (areas: [NSRect], copy: String) {
    guard let sheet = named(name)?.sheet else { return ([], "") }
    layoutSubtreeIfNeeded(); let one = sheet.content.range(of: from), two = sheet.content.range(of: to), range = NSUnionRange(one, two); guard one.length > 0, two.length > 0 else { return ([], "") }
    window?.makeFirstResponder(sheet); sheet.setSelectedRange(range); return (sheet.selected(range), sheet.copied(range))
  }
  /// The boxes of each piece of code in the paragraphs of a rendered text, by its words.
  public func codes(_ name: String) -> [(words: String, boxes: [NSRect])] {
    guard let sheet = named(name)?.sheet, let text = sheet.textStorage else { return [] }
    var out: [(String, [NSRect])] = []
    text.enumerateAttribute(Sheet.face, in: NSRange(location: 0, length: text.length)) { face, range, _ in
      if let face = face as? Paper.Face, face.code, !face.button { out.append((sheet.content.substring(with: range), sheet.pieces(range, 4))) }
    }
    return out
  }
  public func tag(_ name: String) -> String? { named(name)?.tag_.text }
  /// The lines of a window in sight that have a height, and the signs of its sections while the mouse is over it.
  public func lines(_ name: String) -> [String] {
    guard let view = named(name)?.view else { return [] }; var out: [String] = []; let manager = view.layoutManager!; manager.ensureLayout(for: view.textContainer!)
    manager.enumerateLineFragments(forGlyphRange: NSRange(location: 0, length: manager.numberOfGlyphs)) { box, _, _, glyphs, _ in if box.height > 0 { out.append(view.content.substring(with: manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)).trimmingCharacters(in: .newlines)) } }
    return out
  }
  public func signs(_ name: String, over: Bool = true) -> [String] { guard let view = named(name)?.view else { return [] }; view.over = over; view.needsLayout = true; layoutSubtreeIfNeeded(); return view.buttons.map { $0.said.trimmingCharacters(in: .whitespaces) } }
  /// Clicks on the sign `n` of a section, from 0.
  public func folds(_ n: Int, in name: String) { _ = signs(name); if let all = named(name)?.view.buttons, n < all.count { all[n].does(nil) } }
  /// The comments on a window: the sign of each, and its texts if it is open.
  public func remarks(_ name: String) -> [String] { layoutSubtreeIfNeeded(); return named(name)?.groups.visible.map { ([$0.sign.said] + ($0.superview == nil ? [] : $0.said)).joined(separator: "; ") } ?? [] }
  /// The id of the first comment.
  public func comment(_ name: String) -> String? { layoutSubtreeIfNeeded(); return named(name)?.groups.visible.first?.id }
  /// The space between the line of `above` and the first group, and between the group and the line of `below`.
  public func room(_ above: String, _ below: String, in name: String) -> [Double] {
    layoutSubtreeIfNeeded(); guard let one = named(name), let group = one.groups.visible.first(where: { $0.superview != nil }), let top = place(above, in: name), let foot = place(below, in: name) else { return [] }
    return [Double(group.frame.minY - top.maxY), Double(foot.minY - group.frame.maxY)]
  }
  /// Types an answer to the comment `n`, or presses `Answer`, `Close` or its sign.
  public func answer(_ words: String, to n: Int = 0, in name: String) { layoutSubtreeIfNeeded(); if let all = named(name)?.groups.visible, n < all.count { window?.makeFirstResponder(all[n].answer); all[n].answer.insertText(words, replacementRange: NSRange(location: NSNotFound, length: 0)) } }
  public func remark(_ what: String, _ n: Int = 0, in name: String) { layoutSubtreeIfNeeded(); if let all = named(name)?.groups.visible, n < all.count { all[n].press(what) } }
  /// Types a message to the program of a window, as a person who has clicked on its rendered text. `message` is what the field has.
  public func say(_ words: String, in name: String) { layoutSubtreeIfNeeded(); if let one = named(name) { one.begins(words) } }
  public func message(_ name: String) -> String? { named(name).flatMap { $0.writer.isHidden ? nil : $0.writer.field.string } }
  /// The words in the field that has the cursor.
  public var answering: String? { (window?.firstResponder as? Answer)?.string }
  /// Whether a command in the tag of a window has something to do.
  public func offers(_ command: String, in name: String) -> Bool? { named(name).map { one in one.tag_.words.contains { one.tag_.content.substring(with: $0) == command } } }
  public var names: [String] { strip.columns.map { $0.windows.map { windows[$0.id]?.name ?? "" }.joined(separator: " ") } }
  /// What each number of a column says, and how many frames stand around numbers.
  public var says_numbers: (words: [String], frames: Int) { (numbers.all.map(\.about), numbers.frames.count) }
  public var numbersInView: [Int] { strip.seen.map { $0 + 1 } }
  public func selection(_ name: String) -> String? { named(name)?.held?.text }
  public var active_: String? { current?.name }
  /// The number of the column whose tag has the cursor at its end, and whether the pointer is there too.
  public func ends(_ pointer: Still) -> (column: Int, pointed: Bool)? {
    guard let n = strip.columns.firstIndex(where: { columns[$0.id]?.tag_.isFocused == true }), let tag = columns[strip.columns[n].id]?.tag_, tag.selectedRange().location == tag.content.length else { return nil }
    return (n + 1, tag.convert(tag.bounds, to: nil).contains(window!.convertPoint(fromScreen: pointer.at)))
  }
  /// Types `words` at the cursor.
  public func types(_ words: String) { (window?.firstResponder as? NSTextView)?.insertText(words, replacementRange: NSRange(location: NSNotFound, length: 0)) }
  /// Moves the cursor from the tag of a window to its text.
  public func leaves(_ name: String) { if let one = named(name) { window?.makeFirstResponder(one.view) } }
  /// Returns the place of the first letter of a text in its window, and the lowest point of the tag.
  public func starts(_ name: String) -> (letter: Double, tag: Double)? { layoutSubtreeIfNeeded(); return named(name).flatMap { one in one.view.boxes(NSRange(location: 0, length: 1)).first.map { (Double(one.convert($0, from: one.view).minY), Double(one.bar.frame.maxY)) } } }
  public func scrolled(_ name: String) -> Double? { named(name)?.top }
  public func scroll(_ name: String, to top: Double) { named(name)?.top = top }
  public func height(_ name: String) -> Double? { (named(name)?.frame.height).map { Double($0) } }
  /// The color of the letters of `words` in the text of a window, as the name of its kind.
  public func kind(_ words: String, in name: String) -> String? { guard let one = named(name) else { return nil }; let at = one.body.content.range(of: words); return at.location == NSNotFound ? nil : one.body.colors.color(at: at.location).kind }
  public func marked(_ name: String) -> [String] { guard let one = named(name) else { return [] }; return one.view.marks.map { one.view.content.substring(with: $0) } }
  public func found(_ name: String) -> Int { named(name)?.view.finds.count ?? 0 }
  /// What a window shows: the source, or the rendered text.
  public func shown(_ name: String) -> String? { (named(name)?.view.content).map { String($0) } }
  /// The words of the status of the page, and those of its tag.
  public var says: String { status.pieces.map(\.text).joined() }
  public var says_: String { tag_.text }
  /// Whether the tag of a window is below its text.
  public func below(_ name: String) -> Bool? { layoutSubtreeIfNeeded(); return named(name).map { $0.convert($0.tag_.bounds, from: $0.tag_).minY >= $0.scroll.frame.maxY } }
  /// Returns the box of the first `words` in a text.
  public func place(_ words: String, in name: String) -> NSRect? { layoutSubtreeIfNeeded(); return named(name).flatMap { $0.view.boxes($0.view.content.range(of: words)).first } }
  public func status(_ name: String) -> String { named(name)?.status.pieces.map(\.text).joined() ?? "" }
  /// Puts another pointer in the place of the mouse, or the mouse if there is none.
  public func points(_ pointer: Pointer?) { hand.pointer = pointer ?? Mouse() }
  private func puts(_ point: NSPoint) { (hand.pointer as? Still)?.at = window!.convertPoint(toScreen: point) }
  /// The words under the pointer of the tests: the name of the window, and the text from the letter there.
  public func pointed(_ pointer: Still) -> String {
    let point = window!.convertPoint(fromScreen: pointer.at)
    for (id, one) in windows where !one.isHidden && one.convert(one.bounds, to: nil).contains(point) {
      let name = one.name.isEmpty ? id : one.name
      if one.handle.convert(one.handle.bounds, to: nil).contains(point) { return "\(name) handle" }
      for (text, box) in [(one.tag_, one.tag_.bounds), (one.view, one.seen)] as [(Text, NSRect)] where text.convert(box, to: nil).contains(point) {
        let at = text.convert(point, from: nil); guard let n = (0..<text.content.length).first(where: { text.boxes(NSRange(location: $0, length: 1)).contains { $0.contains(at) } }) else { return "\(name) \(text === one.tag_ ? "tag" : "text")" }
        return "\(name) \(text === one.tag_ ? "tag" : "text") \(text.content.substring(from: n).prefix(12))"
      }
      return name
    }
    return "nothing"
  }
  /// Drops files on a window. The clipboard of a virtual Mac can hold no files: then the window gets them without it.
  public func drop(_ files: [URL], on name: String) {
    let board = NSPasteboard.withUniqueName(); defer { board.releaseGlobally() }
    board.writeObjects(files as [NSURL])
    if board.types?.isEmpty != false { print("     the clipboard of this Mac holds no files: the window gets them without it"); bring(files, beside: named(name)) } else { _ = bring(board, beside: named(name)) }
  }
  private func gaps(_ name: String) -> [(at: Int, gap: Gap)] {
    guard let view = named(name)?.sheet else { return [] }; var all: [(Int, Gap)] = []
    view.textStorage!.enumerateAttribute(.attachment, in: NSRange(location: 0, length: view.content.length)) { one, range, _ in if let gap = (one as? NSTextAttachment)?.attachmentCell as? Gap, gap.picture != nil { all.append((range.location, gap)) } }
    return all
  }
  /// The size of each picture in a rendered text, and the number of its frames so far.
  public func pictures(_ name: String) -> [(size: NSSize, frames: Int)] { gaps(name).map { ($0.gap.size, $0.gap.picture!.frames) } }
  /// Draws the page, and returns the color in the middle of the picture `n` of a text, or nil if it is out of sight.
  public func middle(_ n: Int, in name: String) -> [Double]? {
    guard let view = named(name)?.sheet, case let all = gaps(name), n < all.count, let box = view.boxes(NSRange(location: all[n].at, length: 1)).first, let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
    cacheDisplay(in: bounds, to: rep); let point = NSPoint(x: box.midX, y: box.midY), at = convert(point, from: view), scale = Double(rep.pixelsWide) / bounds.width
    guard view.visibleRect.contains(point), let color = rep.colorAt(x: Int(at.x * scale), y: Int(at.y * scale)) else { return nil }
    return [color.redComponent, color.greenComponent, color.blueComponent].map { Double($0) }
  }
  /// Shows the first place of `words` in the source, as the program does.
  public func show(_ words: String, in name: String) { if let one = named(name) { let at = (one.text as NSString).range(of: words); one.show(at.location, NSMaxRange(at)) } }
  /// The numbers of the open folds of a rendered text.
  public func opened(_ name: String) -> [Int] { named(name)?.sheet.shape.open.sorted() ?? [] }
  /// The part of the source that is selected.
  public func held(_ name: String) -> [Int]? { named(name)?.held.map { [$0.start, $0.end] } }
  public func select(_ words: String, in name: String) { if let one = named(name) { window?.makeFirstResponder(one.view); one.view.setSelectedRange(one.view.content.range(of: words)) } }
  /// Changes a field of a form, or presses it if `words` is nil. `n` counts the fields with this name.
  public func fill(_ field: String, in name: String, _ words: String?, n: Int = 0) {
    guard let all = named(name)?.sheet.fields.filter({ $0.input.name == field }), n < all.count else { return }
    if let words { all[n].type(words) } else { all[n].click() }
  }
  public func fields(_ name: String) -> [String] { named(name)?.sheet.fields.map { "\($0.input.name) \($0.input.kind == .text ? $0.input.value : String($0.input.on))" } ?? [] }

  /// The signs of the steps in a rendered text, and the space between a step and the next one.
  public func steps(_ name: String) -> (signs: String, space: Double) {
    layoutSubtreeIfNeeded(); let all = (named(name)?.sheet.fields ?? []).compactMap { $0.view as? Tick }
    return (all.map(\.sign).joined(), all.count < 2 ? 0 : Double(all[1].frame.minY - all[0].frame.maxY))
  }
  /// Clicks the sign of the step `n`.
  public func ticks(_ n: Int, in name: String) { let all = named(name)?.sheet.fields.filter { $0.view is Tick } ?? []; if n < all.count { all[n].click() } }
  /// The number of rows in the tag of a window, whether the state of its program has less room than it wants, and whether it ends in the window.
  public func state(_ name: String) -> (rows: Int, short: Bool, inside: Bool)? {
    layoutSubtreeIfNeeded(); return named(name).map { (Int((($0.barHeight - 13) / look.tall).rounded()), $0.says.frame.width < $0.says.wide, $0.says.frame.maxX <= $0.bounds.width + 0.5) }
  }

  /// The state on the handle of a window, and the words at the right of its tag.
  public func sign(_ name: String) -> (state: String?, words: String)? { named(name).map { ($0.handle.state, $0.status.pieces.map(\.text).joined()) } }
  /// Records the scrollbar of a window from now on.
  public func watch(_ name: String, style: NSScroller.Style) -> Watch? { named(name).map { $0.scroll.scrollerStyle = style; return Watch($0) } }

  /// Puts the cursor in the tag of a window, after its bar, or in the tag of the page.
  public func line(_ name: String?, _ words: String) {
    let tag = name.flatMap(named)?.tag_ ?? tag_
    tag.focus(); tag.insertText(words, replacementRange: NSRange(location: NSNotFound, length: 0))
  }
  /// Deletes the line of a tag.
  public func clear(_ name: String?) { (name.flatMap(named)?.tag_ ?? tag_).enters("") }
  /// Types a word before the bar in the tag of a window.
  public func adds(_ word: String, in name: String) {
    guard let tag = named(name)?.tag_ else { return }
    tag.focus(); tag.insertText(word + " ", replacementRange: NSRange(location: tag.content.range(of: "|").location, length: 0))
  }
  /// Runs a line in the tag of a window, in place of the words that are there.
  public func ask(_ name: String, _ words: String) { if let tag = named(name)?.tag_ { tag.enters(""); line(name, words); enter() } }
  /// The list below `Go` or `Do`, the chosen line, and the letters in sight of the tag of the page.
  public func listed() -> (lines: [String], chosen: Int, line: String)? { layoutSubtreeIfNeeded(); return list.superview == nil ? nil : (list.said.lines, list.said.chosen, tag_.content.substring(from: tag_.hides)) }
  /// The line of the tag of the page, and the name of the active window.
  public var line_: String { tag_.line }
  public var at: String { current?.name ?? "" }
  public func take(_ n: Int) { list.take(n) }
  /// Presses an arrow key without a modifier, or Tab.
  public func arrow(_ how: Selector) { (window?.firstResponder as? NSTextView)?.doCommand(by: how) }
  /// Whether the text of a window has the keyboard.
  public func types(in name: String) -> Bool { named(name).map { window?.firstResponder === $0.view } == true }
  /// The font of the first letter of `words` in the text of a window.
  public func font(_ words: String, in name: String) -> String? {
    guard let view = named(name)?.view else { return nil }; let at = view.content.range(of: words).location
    return at == NSNotFound ? nil : (view.textStorage!.attribute(.font, at: at, effectiveRange: nil) as? NSFont)?.fontName
  }
  /// Whether the tags of all columns in view are in sight, each directly above the first window.
  public var topped: Bool {
    strip.seen.allSatisfy { n in
      let column = strip.columns[n], tag = columns[column.id]!, first = column.windows.first { $0.seen }.map { windows[$0.id]! }
      return !tag.isHidden && !tag.tag_.isHidden && tag.frame.height >= look.tall && !tag.tag_.text.isEmpty && (first == nil || abs(convert(first!.bounds, from: first!).minY - convert(tag.bounds, from: tag).maxY - tag.above.high) < 1.5)
    }
  }
  /// The color of the page `off` points left of the first letter of `words` in the text of a window, from 0 to 1 for each part.
  public func behind(_ words: String, in name: String, off: Double = 1) -> [Double] {
    guard let view = named(name)?.view, case let at = view.content.range(of: words), at.location != NSNotFound else { return [] }
    view.sight(at); layoutSubtreeIfNeeded()
    guard let box = view.boxes(NSRange(location: at.location, length: 1)).first, let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return [] }
    cacheDisplay(in: bounds, to: rep); let point = convert(NSPoint(x: box.minX - off, y: box.midY), from: view), scale = Double(rep.pixelsWide) / bounds.width
    guard let color = rep.colorAt(x: Int(point.x * scale), y: Int((isFlipped ? point.y : bounds.height - point.y) * scale)) else { return [] }
    return [color.redComponent, color.greenComponent, color.blueComponent].map { Double($0) }
  }
  /// The points between the letters of `words` in the text of a window and the line below them, and the height of that line. No letter may go below the others.
  public func line(under words: String, in name: String) -> [Double] {
    guard let view = named(name)?.view, case let at = view.content.range(of: words), at.location != NSNotFound else { return [] }
    view.sight(at); layoutSubtreeIfNeeded()
    guard let first = view.boxes(at).first, let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return [] }
    cacheDisplay(in: bounds, to: rep); let box = convert(first, from: view), scale = CGFloat(rep.pixelsWide) / bounds.width, top = isFlipped ? box.minY : bounds.height - box.maxY
    let left = Int(box.minX * scale), right = Int(box.maxX * scale), start = Int(top * scale), high = Int(box.height * scale), paper = rep.colorAt(x: left, y: start)
    let rows: [Bool] = (start..<start + high).map { (y: Int) -> Bool in (left..<right).contains { (x: Int) -> Bool in rep.colorAt(x: x, y: y) != paper } }
    guard let last = rows.lastIndex(of: true), let above = rows[..<last].lastIndex(of: false), let letters = rows[..<above].lastIndex(of: true) else { return [] }
    return [Double(above - letters) / Double(scale), Double(last - above) / Double(scale)]
  }
  /// Puts the cursor in the text of a window.
  public func put(cursor at: Int, in name: String) { if let one = named(name) { window?.makeFirstResponder(one.body); one.body.setSelectedRange(NSRange(location: at, length: 0)) } }
  public func enter() { (window?.firstResponder as? NSTextView)?.doCommand(by: #selector(NSResponder.insertNewline(_:))) }
  /// Puts `text` in the clipboard, as plain text or as `rich` text alone, and pastes it at the end of a window, as the menu does.
  public func pastes(_ text: String, rich: Bool = false, in name: String) {
    guard let one = named(name) else { return }
    let board = NSPasteboard.general; board.clearContents()
    if rich { board.setData(NSAttributedString(string: text).rtf(from: NSRange(location: 0, length: text.utf16.count)), forType: .rtf) } else { board.setString(text, forType: .string) }
    window?.makeFirstResponder(one.view); if !one.rendered { one.body.setSelectedRange(NSRange(location: one.body.content.length, length: 0)) }
    window?.firstResponder?.tryToPerform(#selector(NSText.paste(_:)), with: nil)
  }
  public func tab() { (window?.firstResponder as? NSTextView)?.doCommand(by: #selector(NSResponder.insertTab(_:))) }
  /// Types at the end of the text of a window. With `composes`, an input method has not ended the word.
  public func end(_ name: String, _ text: String, composes: Bool = false) {
    guard let body = named(name)?.body else { return }
    window?.makeFirstResponder(body)
    if body.hasMarkedText() { body.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0)); return }
    body.setSelectedRange(NSRange(location: body.content.length, length: 0))
    if composes { body.setMarkedText(text, selectedRange: NSRange(location: text.utf16.count, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0)) } else { body.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0)) }
  }
  /// The letters of a text after the cursor.
  public func rest(_ name: String) -> String? { named(name).map { $0.body.content.substring(from: NSMaxRange($0.body.selectedRange())) } }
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
    let codes: [String: (String, UInt16)] = ["enter": ("\r", 36), "escape": ("\u{1b}", 53), "arrowup": ("\u{f700}", 126), "arrowdown": ("\u{f701}", 125), "a": ("a", 0), "z": ("z", 6), "f": ("f", 3), "g": ("g", 5), "k": ("k", 40), "p": ("p", 35), "space": (" ", 49), "1": ("1", 18), "2": ("2", 19), "3": ("3", 20), ",": (",", 43), ".": (".", 47)]
    let (sign, code) = codes[parts.last!]!, event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: parts.dropLast().reduce(into: []) { $0.insert(flags[$1]!) }, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window!.windowNumber, context: nil, characters: sign, charactersIgnoringModifiers: sign, isARepeat: false, keyCode: code)!
    if !shortcut(event) { NSLog("no shortcut for %@", name) }
  }
  /// Scrolls by `y` points over a window, in some steps, as a trackpad does. Returns whether the page took all of them.
  public func swipe(_ y: Int32, over name: String, held: Bool = true) -> Bool {
    guard let one = named(name) else { return false }
    puts(one.convert(NSPoint(x: one.bounds.midX, y: one.bounds.midY), to: nil))
    return (0..<4).map { n in
      let its = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: y / 4, wheel2: 0, wheel3: 0)!
      its.setIntegerValueField(.scrollWheelEventScrollPhase, value: n == 0 ? 1 : 2); its.flags = held ? .maskCommand : []
      return swiped(NSEvent(cgEvent: its)!)
    }.allSatisfy { $0 }
  }
  private func mouse(_ kind: NSEvent.EventType, _ at: NSPoint, _ flags: NSEvent.ModifierFlags = [], clicks: Int = 1) -> NSEvent {
    NSEvent.mouseEvent(with: kind, location: at, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window!.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
  }
  /// Clicks on the first letter of `words` in the text of a window, or in the same line at its right end.
  public func click(_ words: String, in name: String, times: Int = 1, flags: NSEvent.ModifierFlags = [], beside: Bool = false) {
    guard let one = named(name) else { return }
    let view = one.view, at = view.content.range(of: words); if at.location == NSNotFound { return }
    view.sight(at); layoutSubtreeIfNeeded()
    guard let box = view.boxes(NSRange(location: at.location, length: 1)).first else { return }
    click(view, at: view.convert(NSPoint(x: beside ? view.bounds.maxX - 4 : box.midX, y: box.midY), to: nil), times: times, flags: flags)
  }
  /// The words of a tag that are in sight, and whether the bar stands right after those before it.
  public func seen(_ name: String?) -> (words: String, close: Bool) {
    layoutSubtreeIfNeeded(); let tag = name.flatMap(named)?.tag_ ?? tag_, words = tag.seen, before = String(words.prefix { $0 != "|" }), wide = NSAttributedString(string: before, attributes: tag.attributes).size().width
    return (words, tag.boxes(tag.content.range(of: "|")).first.map { abs($0.minX - tag.textContainerOrigin.x - wide) < 2 } == true)
  }
  /// Moves the mouse to the name in a tag, or away from the tag.
  public func nears(_ name: String, _ on: Bool) {
    guard let tag = named(name)?.tag_, let box = tag.boxes(NSRange(location: 0, length: 1)).first else { return }
    let event = mouse(.mouseMoved, tag.convert(NSPoint(x: box.midX, y: box.midY), to: nil)); if on { return tag.mouseMoved(with: event) }
    tag.mouseExited(with: NSEvent.enterExitEvent(with: .mouseExited, location: event.locationInWindow, modifierFlags: [], timestamp: event.timestamp, windowNumber: event.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!)
  }
  /// The height that the tag of a window leaves free, and the top of its column.
  public func stays(_ name: String) -> [Double] { layoutSubtreeIfNeeded(); return named(name).map { [Double($0.restHeight), Double($0.convert($0.bounds, to: self).minY)] } ?? [] }
  /// The place of the cursor in the tag of a window, if it is there.
  public func cursor(_ name: String) -> Int? { named(name).flatMap { $0.tag_.isFocused ? $0.tag_.selectedRange().location : nil } }
  /// Clicks on `word` in a tag, as macOS does: the view gets the keyboard first, if it accepts that. The commands are open, or the tag `rests`.
  public func clicks(_ word: String, in name: String?, rests: Bool = false) {
    let tag = name.flatMap(named)?.tag_ ?? tag_; if !rests { tag.opens(true) }; defer { if !rests { tag.opens(false) } }
    layoutSubtreeIfNeeded(); guard let box = tag.boxes(tag.content.range(of: word)).first else { return }
    let point = tag.convert(NSPoint(x: box.midX, y: box.midY), to: nil); puts(point); clicked()
    NSApp.postEvent(mouse(.leftMouseDown, point), atStart: false)
    guard let down = NSApp.nextEvent(matching: .leftMouseDown, until: nil, inMode: .eventTracking, dequeue: true) else { return }
    if tag.acceptsFirstResponder { window?.makeFirstResponder(tag) }
    NSApp.postEvent(mouse(.leftMouseUp, point), atStart: false); tag.mouseDown(with: down)
  }
  /// Clicks on the text of a window at the place of the pointer.
  public func click(at pointer: Still, in name: String, flags: NSEvent.ModifierFlags) { if let view = named(name)?.view { click(view, at: window!.convertPoint(fromScreen: pointer.at), times: 1, flags: flags) } }
  private func click(_ view: NSView, at point: NSPoint, times: Int, flags: NSEvent.ModifierFlags) {
    puts(point); clicked()
    for n in 1...times {
      // The text view waits for the button to go up, so that event must be there before.
      NSApp.postEvent(mouse(.leftMouseUp, point, flags, clicks: n), atStart: false); view.mouseDown(with: mouse(.leftMouseDown, point, flags, clicks: n))
      if let up = NSApp.nextEvent(matching: .leftMouseUp, until: nil, inMode: .eventTracking, dequeue: true) { view.mouseUp(with: up) }
    }
  }
  /// Presses the button on `view` at `from`, does `during`, and lets the button go at `to` after `lasts` seconds.
  private func hold(_ view: NSView, from: NSPoint, to: NSPoint, lasts: Double = 0.5, during: @escaping () -> Void) {
    puts(from); clicked()
    let half = NSPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2)
    var all: [(Double, () -> Void)] = [(0.1, during), (lasts, { self.puts(to); NSApp.postEvent(self.mouse(.leftMouseUp, to), atStart: false) })]
    if from != to { all += [(0.05, half), (0.4, to)].map { time, at in (time, { NSApp.postEvent(self.mouse(.leftMouseDragged, at), atStart: false) }) } }
    for (time, does) in all { RunLoop.main.add(Timer(timeInterval: time, repeats: false) { _ in does() }, forMode: .common) }
    view.mouseDown(with: mouse(.leftMouseDown, from))
    // A drag that ended early leaves its last events.
    RunLoop.main.run(until: Date(timeIntervalSinceNow: lasts + 0.1))
    while NSApp.nextEvent(matching: [.leftMouseUp, .leftMouseDragged], until: nil, inMode: .eventTracking, dequeue: true) != nil {}
  }
  /// Selects `words` by a drag, and presses `keys` one after the other before the button goes up.
  public func chord(_ keys: [NSEvent.ModifierFlags], on words: String, in name: String) {
    guard let view = named(name)?.view else { return }
    let at = view.content.range(of: words); if at.location == NSNotFound { return }
    view.sight(at); layoutSubtreeIfNeeded(); guard let box = view.boxes(at).first else { return }
    let from = view.convert(NSPoint(x: box.minX + 1, y: box.midY), to: nil), to = view.convert(NSPoint(x: box.maxX - 1, y: box.midY), to: nil), was = buttons
    var down: NSEvent.ModifierFlags = [], pressed = true; buttons = ({ down }, { pressed })
    for (n, key) in keys.enumerated() { RunLoop.main.add(Timer(timeInterval: 0.55 + 0.1 * Double(n), repeats: false) { _ in self.puts(to); down = key }, forMode: .common) }
    hold(view, from: from, to: to, lasts: 0.9) {}
    pressed = false; RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1)); buttons = was
  }
  /// Clicks on the box of a window.
  public func box(_ name: String, during: @escaping () -> Void = {}) {
    guard let handle = named(name)?.handle else { return }
    let at = handle.convert(NSPoint(x: handle.bounds.midX, y: handle.bounds.midY), to: nil); hold(handle, from: at, to: at, during: during)
  }
  /// Drags the box of a window to the middle of another one.
  public func drag(_ name: String, onto other: String, during: @escaping () -> Void = {}) {
    guard let one = named(name), let other = named(other) else { return }
    let middle = { (view: NSView) in view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil) }
    hold(one.handle, from: middle(one.handle), to: middle(other), during: during)
  }
  /// Presses the button on a word in the tag of a window.
  public func hold(_ word: String, in name: String, during: @escaping () -> Void = {}) {
    guard let tag = named(name)?.tag_ else { return }; tag.opens(true); defer { tag.opens(false) }; layoutSubtreeIfNeeded()
    guard let box = tag.boxes(tag.content.range(of: word)).first else { return }
    let at = tag.convert(NSPoint(x: box.midX, y: box.midY), to: nil); hold(tag, from: at, to: at, during: during)
  }
  /// Goes to a window, which the program brings into view.
  public func views(_ name: String) { if let one = named(name) { write("\(one.id)/ctl", "focus") } }
  /// The windows of the column with the number `n` (from 0) in view, and the letters above and below them.
  public func lettered(_ n: Int) -> (above: [String], seen: [String], below: [String]) {
    layoutSubtreeIfNeeded(); guard strip.columns.indices.contains(n), let view = columns[strip.columns[n].id] else { return ([], [], []) }
    return (view.above.all.map(\.letter), strip.columns[n].windows.compactMap { windows[$0.id] }.filter { !$0.isHidden }.map(\.name), view.below.all.map(\.letter))
  }
  /// Presses a letter below the windows of a column.
  public func press(letter: String, of n: Int) { let bar = columns[strip.columns[n].id]!.below; if let n = bar.all.firstIndex(where: { $0.letter == letter }) { bar.pressed(n + 1) } }
  /// Whether the windows in view and the letters fill a column without a gap.
  public func filled(_ n: Int) -> Bool {
    let view = columns[strip.columns[n].id]!, all = strip.columns[n].windows.compactMap { windows[$0.id] }.filter { !$0.isHidden }.map { convert($0.bounds, from: $0) }
    return !all.isEmpty && zip(all, all.dropFirst()).allSatisfy { abs($0.maxY - $1.minY) < 1.5 } && abs(all.last!.maxY - (bounds.height - view.below.high)) < 1.5
  }
  /// Presses the number of a column.
  public func go(_ n: Int) { go(column: n) }
  /// Lets things move as on a screen, and says how far the columns are from their places.
  public var motion: Bool { get { Glide.tried } set { Glide.tried = newValue } }
  public var away: Double { slide }
  /// The left edges of the windows that show, by name.
  public var lefts: [String: Double] { layoutSubtreeIfNeeded(); return Dictionary(windows.values.filter { !$0.isHidden }.map { ($0.name, Double($0.frame.minX)) }, uniquingKeysWith: { a, _ in a }) }
  public var tops: [String: Double] { layoutSubtreeIfNeeded(); return Dictionary(windows.values.filter { !$0.isHidden }.map { ($0.name, Double($0.frame.minY)) }, uniquingKeysWith: { a, _ in a }) }
  /// Whether a window lies above all others.
  public func above(_ name: String) -> Bool { area.subviews.last === named(name) }
  /// Scrolls sideways by `x` points with Cmd, and lifts the fingers.
  public func swipes(_ x: Int32, over name: String) {
    guard let one = named(name) else { return }; puts(one.convert(NSPoint(x: one.bounds.midX, y: one.bounds.midY), to: nil))
    for n in 0..<5 {
      let its = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: n == 4 ? 0 : x / 4, wheel3: 0)!
      its.setIntegerValueField(.scrollWheelEventScrollPhase, value: n == 0 ? 1 : n == 4 ? 4 : 2); its.flags = .maskCommand; _ = swiped(NSEvent(cgEvent: its)!)
    }
  }
  /// Whether the map is open, and its zoom has ended.
  public var mapped: Bool { map?.part == 1 }
  public var maps: Bool { map != nil }
  /// Clicks in the map on a window or on the bar of the column with a number, or drags it to the lower part of a window or to the right half of a column.
  public func pick(_ name: String, to other: String? = nil, during: @escaping () -> Void = {}) {
    guard let map else { return }
    func box(_ name: String) -> NSRect? {
      if let n = Int(name), map.plan.columns.indices.contains(n - 1) { let box = map.plan.columns[n - 1].box; return NSRect(x: box.minX, y: box.minY - 18, width: box.width, height: 14) }
      return map.plan.windows.first { $0.name == name }?.box
    }
    guard let one = box(name) else { return }
    let to = other.flatMap(box).map { NSPoint(x: $0.minX + $0.width * 0.7, y: $0.minY + $0.height * 0.8) } ?? NSPoint(x: one.midX, y: one.midY)
    hold(map, from: map.convert(NSPoint(x: one.midX, y: one.midY), to: nil), to: map.convert(to, to: nil), during: during)
  }
  /// Drags in the map, and returns the time in ms from the end of the drag to the layout of the program.
  public func drops(_ name: String, to other: String) -> Double {
    var from: TimeInterval?, took = 0.0
    map?.waits = { waits in let now = ProcessInfo.processInfo.systemUptime; if waits { from = now } else if let from, took == 0 { took = (now - from) * 1000 } }
    defer { map?.waits = nil }
    pick(name, to: other); let end = Date(timeIntervalSinceNow: 5)
    while took == 0 && Date() < end { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.001)) }
    return took
  }
  /// Presses Escape in the map.
  public func leave() { if let map { map.keyDown(with: key("\u{1b}", 53)) } }
  /// Presses Escape while the button of the mouse is down.
  /// Moves the mouse onto a word of a text, without a press.
  public func hovers(_ words: String, in name: String) {
    guard let view = named(name)?.view, case let at = view.content.range(of: words), at.location != NSNotFound else { return }
    view.sight(at); layoutSubtreeIfNeeded(); guard let box = view.boxes(NSRange(location: at.location, length: 1)).first else { return }
    view.mouseMoved(with: mouse(.mouseMoved, view.convert(NSPoint(x: box.midX, y: box.midY), to: nil)))
  }
  /// The words of the box with a full time, and whether it is inside its window.
  public var fullTime: (words: String, inside: Bool)? { full.said }
  public func escapes() { NSApp.postEvent(key("\u{1b}", 53), atStart: false) }
  private func key(_ sign: String, _ code: UInt16) -> NSEvent { NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window!.windowNumber, context: nil, characters: sign, charactersIgnoringModifiers: sign, isARepeat: false, keyCode: code)! }
  /// Drags the line above a window by `by` points down.
  public func divide(above name: String, by: Double, during: () -> Void = {}) {
    guard let one = named(name), let line = edges.first(where: { !$0.across && abs($0.frame.midY - convert(one.frame.origin, from: one.superview).y) < 4 && $0.frame.minX <= one.frame.maxX && $0.frame.maxX >= one.frame.minX }) else { return }
    let from = line.convert(NSPoint(x: line.bounds.midX, y: line.bounds.midY), to: nil), half = NSPoint(x: from.x, y: from.y - by / 2), to = NSPoint(x: from.x, y: from.y - by)
    line.mouseDown(with: mouse(.leftMouseDown, from)); line.mouseDragged(with: mouse(.leftMouseDragged, half)); layoutSubtreeIfNeeded()
    during()
    line.mouseDragged(with: mouse(.leftMouseDragged, to)); layoutSubtreeIfNeeded(); line.mouseUp(with: mouse(.leftMouseUp, to))
  }
  /// Changes the tag of a window as the program does.
  public func retag(_ name: String, _ change: (String) -> String) { if let tag = named(name)?.tag_ { tag.put(change(tag.text)) } }
  /// Whether the text of a window draws `words` in the color that the style calls `color`.
  public func draws(_ words: String, in name: String, as color: String) -> Bool {
    guard let one = named(name), let want = look.style.color(color, dark: look.dark) else { return false }
    let view = one.view, at = view.content.range(of: words).location; if at == NSNotFound { return false }
    let has = view.layoutManager(view.layoutManager!, shouldUseTemporaryAttributes: view.textStorage!.attributes(at: at, effectiveRange: nil), forDrawingToScreen: true, atCharacterIndex: at, effectiveRange: nil)?[.foregroundColor] as? NSColor
    return has == NSColor(srgbRed: want[0], green: want[1], blue: want[2], alpha: want[3])
  }
  /// Moves a window to a point of the page, from 0 to 1 in both directions, as a drag of its box does.
  public func move(_ name: String, x: Double, y: Double) {
    guard let one = named(name) else { return }
    layoutSubtreeIfNeeded(); asks(one.id, dropping(one.id, at: NSPoint(x: bounds.width * x, y: bounds.height * y)))
  }
  /// The marks on a window: what each is, its words in the source, and how far its corners are from them: at the left, the top, the right and the bottom.
  public func marks(_ name: String) -> [String] {
    guard let one = named(name) else { return [] }
    return one.ink.marks.map { mark in
      let words = (one.text as NSString).substring(with: mark.on.range), placed = one.ink.all.first { $0.id == mark.id }
      guard mark.kind == .box, let placed, let box = one.box(mark.on.range) else { return "\(mark.kind) \(words)\(placed == nil ? " hidden" : "")\(mark.lines.map { " \($0)" } ?? "")" }
      return "box \(words) \([box.minX - placed.points[0].x, box.minY - placed.points[0].y, placed.points[1].x - box.maxX, placed.points[1].y - box.maxY].map { Int($0.rounded()) })\(mark.pale == true ? " pale" : "")"
    }
  }
  public func tool(_ name: String) -> String? { named(name)?.ink.tool?.rawValue }
  /// The id of the first mark.
  public func first(_ name: String) -> String? { named(name)?.ink.marks.first?.id }
  /// The selected mark, and whether the marks have the keyboard.
  public func chosen(_ name: String) -> String? { named(name)?.ink.chosen }
  public func inks(_ name: String) -> Bool { named(name).map { window?.firstResponder === $0.ink } == true }
  /// Drags the tool on a window: from `off` points outside of the top left of the words `from` in the source to as many outside of the bottom right of `to`. The
  /// drag goes through what lies there, as that of a person does.
  public func stroke(_ name: String, from: String, to: String, off: NSPoint = NSPoint(x: 6, y: 4), during: @escaping () -> Void = {}) {
    guard let one = named(name), let a = one.box((one.text as NSString).range(of: from)), let b = one.box((one.text as NSString).range(of: to)) else { return }
    drag(one, NSPoint(x: a.minX - off.x, y: a.minY - off.y), NSPoint(x: b.maxX + off.x, y: b.maxY + off.y), during)
  }
  /// Drags the first mark on a window at its left edge, so that it comes to the same place at the words `to` as it has at `from`. Without them, clicks on it.
  public func grab(_ name: String, from: String? = nil, to: String? = nil) {
    guard let one = named(name), let mark = one.ink.all.first(where: { $0.id != nil }) else { return }
    let place = { (words: String) in one.box((one.text as NSString).range(of: words))?.origin ?? .zero }, a = from.map(place) ?? .zero, b = to.map(place) ?? .zero
    let at = NSPoint(x: mark.points[0].x, y: (mark.points[0].y + (mark.points.last?.y ?? 0)) / 2); drag(one, at, NSPoint(x: at.x + b.x - a.x, y: at.y + b.y - a.y))
  }
  private func drag(_ one: WindowView, _ from: NSPoint, _ to: NSPoint, _ during: @escaping () -> Void = {}) {
    let from = one.view.convert(from, to: nil), to = one.view.convert(to, to: nil)
    guard let view = window!.contentView!.superview!.hitTest(window!.contentView!.superview!.convert(from, from: nil)) else { return }
    hold(view, from: from, to: to, during: during)
  }
  /// Clicks above the words of a window with the tool, types a text there and ends it with Enter.
  public func label(_ name: String, at words: String, _ text: String) {
    guard let one = named(name), let box = one.box((one.text as NSString).range(of: words)) else { return }
    drag(one, NSPoint(x: box.maxX + 20, y: box.midY), NSPoint(x: box.maxX + 20, y: box.midY)); one.ink.field?.stringValue = text; one.ink.keep()
  }
  /// Presses a key with the keyboard at the marks or anywhere else.
  public func key(_ code: UInt16) {
    if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window!.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code) { window?.firstResponder?.keyDown(with: event) }
  }
  /// A picture of a window, or of the page without a name, as a program gets it: its size in pixels, and whether the left side of the first mark has the color of
  /// the pen there.
  public func taken(_ name: String?) -> (size: [Int], marked: Bool)? {
    let one = name.flatMap(named); if name != nil && one == nil { return nil }
    guard let data = try? shot(of: one?.id), let rep = NSBitmapImageRep(data: data) else { return nil }
    var marked = false
    if let one, let mark = one.ink.all.first(where: { $0.id != nil }), let pen = look.pen.usingColorSpace(.sRGB) {
      let at = one.convert(NSPoint(x: mark.points[0].x, y: (mark.points[0].y + (mark.points.last?.y ?? 0)) / 2), from: one.view)
      marked = (-3...3).contains { by in rep.colorAt(x: Int(at.x) + by, y: Int(at.y))?.usingColorSpace(.sRGB).map { abs($0.redComponent - pen.redComponent) + abs($0.greenComponent - pen.greenComponent) + abs($0.blueComponent - pen.blueComponent) < 0.3 } == true }
    }
    return ([rep.pixelsWide, rep.pixelsHigh], marked)
  }
  /// The size of a window in points, rounded, and the height that one alone in its column would have.
  public func size(_ name: String) -> [Int]? { named(name).map { [Int($0.bounds.width.rounded()), Int($0.bounds.height.rounded())] } }
  public func room(_ name: String) -> Int? { named(name).flatMap { strip.column(of: $0.id) }.flatMap { columns[strip.columns[$0].id] }.map { Int($0.free.rounded()) } }
  public func follows(_ name: String) -> Bool? { named(name)?.follows }
  public var size: [Int] { [Int(bounds.width.rounded()), Int(bounds.height.rounded())] }
  /// Whether a window is in view.
  public func sees(_ name: String) -> Bool { named(name).map(visible) == true }
  /// Writes a picture of the page.
  public func picture(_ file: URL) {
    layoutSubtreeIfNeeded()
    guard let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return }
    cacheDisplay(in: bounds, to: rep); try? rep.representation(using: .png, properties: [:])?.write(to: file)
  }
}

/// A pointer for the tests, which leaves the mouse alone.
public final class Still: Pointer {
  public nonisolated(unsafe) var at = NSPoint.zero, free = true, moves = 0
  public nonisolated init() {}
  public func move(to point: NSPoint) { at = point; moves += 1 }
}

/// What the scrollbar of a window shows after each change of its text and each scroll.
public final class Watch: NSObject {
  public struct One: Equatable, CustomStringConvertible {
    /// The place of the knob from 0 to 1, its part of the bar, the height of the text, and whether the bar is in sight.
    public let place: Double, part: Double, high: Double, seen: Bool
    public var description: String { String(format: "%.4f %.4f %.1f %@", place, part, high, seen ? "seen" : "hidden") }
  }
  public private(set) var all: [One] = []
  private let one: WindowView
  init(_ one: WindowView) {
    self.one = one; super.init(); one.view.postsFrameChangedNotifications = true
    NotificationCenter.default.addObserver(self, selector: #selector(look), name: NSView.frameDidChangeNotification, object: one.view)
    NotificationCenter.default.addObserver(self, selector: #selector(look), name: NSView.boundsDidChangeNotification, object: one.scroll.contentView)
  }
  public func again() { all = []; look() }
  @objc public func look() {
    // Nothing is drawn in the middle of a change.
    guard !one.scroll.quiet, let bar = one.scroll.verticalScroller else { return }
    let now = One(place: bar.doubleValue, part: Double(bar.knobProportion), high: Double(one.view.frame.height), seen: bar.alphaValue > 0)
    if all.last != now { all.append(now) }
  }
}

extension Page {
  /// Changes a rendered text at random, `steps` times for each of `seeds`, and returns the first difference from one that is drawn anew, or nil.
  public static func changes(_ seeds: ClosedRange<Int>, steps: Int) -> String? {
    let look = Look(Style(), dark: false), size = NSRect(x: 0, y: 0, width: 600, height: 600), one = Sheet(look: look); one.frame = size
    return Changes.fault(seeds, steps: steps, take: { one.draw($0, []) }, turn: one.turn, has: { one.looks }, wants: { all, open in
      let new = Sheet(look: look); new.frame = size; open.forEach(new.turn); new.draw(all, []); return new.looks
    })
  }
}

extension Sheet {
  /// How the text looks: its words with their attributes, its lines, its fields and the places of its letters in the source.
  fileprivate var looks: [String] {
    layoutSubtreeIfNeeded(); let manager = layoutManager!, all = NSRange(location: 0, length: content.length), letters = letters; manager.ensureLayout(for: textContainer!); var out: [String] = []
    textStorage!.enumerateAttributes(in: all) { its, range, _ in
      out.append("\(range.location) \"\(content.substring(with: range))\" \(its.map { "\($0.key.rawValue): \(plain($0.value))" }.sorted().joined(separator: ", "))")
    }
    manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: textContainer!)) { box, used, _, glyphs, _ in out.append("line at \(glyphs.location): \(plain(box)), \(plain(used))") }
    return out + fields.map { "field \($0.input) \(plain($0.view.frame))" } + ["places \(stride(from: 0, to: all.length, by: 3).map(letters.from))"]
  }
}
