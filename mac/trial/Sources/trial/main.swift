// A trial: can NSTextView show colors, marks and a selection by position in the source, in a text of 1 MiB? It compares TextKit 1 and 2.
import AppKit

NSApplication.shared.setActivationPolicy(.prohibited)
let KINDS: [NSColor] = [.systemRed, .systemGreen, .systemBlue, .systemPurple]
let font = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)

func ms(_ body: () -> Void) -> Double { let t = ContinuousClock.now; body(); let d = ContinuousClock.now - t; return Double(d.components.seconds) * 1e3 + Double(d.components.attoseconds) / 1e15 }
func say(_ kit: String, _ what: String, _ value: Any) { if let n = value as? Double { print("\(kit)\t\(what)\t\(String(format: "%.2f", n)) ms") } else { print("\(kit)\t\(what)\t\(value)") } }

/// Sorted ranges with a color.
struct Colors {
  var from: [Int] = [], to: [Int] = [], kind: [Int] = []
  /// The first range that ends after `at`.
  func first(after at: Int) -> Int { var low = 0, high = to.count; while low < high { let mid = (low + high) / 2; if to[mid] <= at { low = mid + 1 } else { high = mid } }; return low }
  mutating func edited(at: Int, was: Int, now: Int) {
    let delta = now - was
    for n in first(after: at)..<max(first(after: at), from.count) { if from[n] >= at + was { from[n] += delta }; if to[n] >= at + was { to[n] += delta } }
  }
}

func made(_ size: Int) -> (String, Colors) {
  var text = "", colors = Colors(), at = 0, n = 0
  while at < size {
    let line = "local name\(n) = \"é 😀 words\" -- a comment that is long enough to wrap in a window of this width, number \(n)\n"
    let units = line as NSString
    for (k, word) in ["local", "\"é 😀 words\"", "-- a comment", "number"].enumerated() { let r = units.range(of: word); colors.from.append(at + r.location); colors.to.append(at + NSMaxRange(r)); colors.kind.append(k) }
    text += line; at += units.length; n += 1
  }
  return (text, colors)
}

final class Lazy1: NSObject, NSLayoutManagerDelegate {
  var colors = Colors(), calls = 0
  func layoutManager(_ manager: NSLayoutManager, shouldUseTemporaryAttributes attrs: [NSAttributedString.Key: Any], forDrawingToScreen: Bool, atCharacterIndex at: Int, effectiveRange out: NSRangePointer?) -> [NSAttributedString.Key: Any]? {
    calls += 1
    let n = colors.first(after: at), asked = out?.pointee ?? NSRange(location: at, length: 1)
    guard n < colors.from.count else { return attrs }
    if colors.from[n] <= at { out?.pointee = NSIntersectionRange(asked, NSRange(location: colors.from[n], length: colors.to[n] - colors.from[n])); return attrs.merging([.foregroundColor: KINDS[colors.kind[n]]]) { $1 } }
    let end = min(NSMaxRange(asked), colors.from[n]); out?.pointee = NSRange(location: at, length: max(end - at, 1)); return attrs
  }
}

func window(_ view: NSTextView) -> (NSWindow, NSScrollView) {
  let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 700, height: 800), styleMask: [.titled], backing: .buffered, defer: false)
  let scroll = NSScrollView(frame: window.contentView!.bounds); scroll.hasVerticalScroller = true; scroll.documentView = view; window.contentView!.addSubview(scroll)
  view.minSize = .zero; view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude); view.isVerticallyResizable = true; view.autoresizingMask = .width; view.frame = scroll.contentView.bounds
  view.isRichText = false; view.allowsUndo = false; view.font = font; view.textContainerInset = NSSize(width: 12, height: 14)
  return (window, scroll)
}
@discardableResult func picture(_ view: NSView, _ name: String?) -> NSBitmapImageRep {
  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!; view.cacheDisplay(in: view.bounds, to: rep)
  if let name { try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: name)) }
  return rep
}
/// Runs what the run loop has waiting, such as layout in the background.
func settle(_ seconds: Double = 0.05) { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) }

let out = CommandLine.arguments.dropFirst().first ?? "."
for (kit, size) in [("TK1", 1 << 20), ("TK1-contiguous", 1 << 20), ("TK2", 1 << 20)] {
  let (text, colors) = made(size), units = (text as NSString).length, mid = units / 2
  let view = kit == "TK2" ? NSTextView(usingTextLayoutManager: true) : NSTextView(usingTextLayoutManager: false)
  let (window, scroll) = window(view), lazy = Lazy1(); lazy.colors = colors
  _ = window
  say(kit, "units / colored ranges", "\(units) / \(colors.from.count)")
  if kit != "TK2" { view.layoutManager!.allowsNonContiguousLayout = kit == "TK1"; view.layoutManager!.delegate = lazy }
  else {
    let content = view.textContentStorage!
    view.textLayoutManager!.renderingAttributesValidator = { manager, fragment in
      let start = content.offset(from: content.documentRange.location, to: fragment.rangeInElement.location), end = content.offset(from: content.documentRange.location, to: fragment.rangeInElement.endLocation)
      var n = lazy.colors.first(after: start); lazy.calls += 1
      while n < lazy.colors.from.count, lazy.colors.from[n] < end {
        let a = content.location(content.documentRange.location, offsetBy: max(lazy.colors.from[n], start))!, b = content.location(content.documentRange.location, offsetBy: min(lazy.colors.to[n], end))!
        manager.addRenderingAttribute(.foregroundColor, value: KINDS[lazy.colors.kind[n]], for: NSTextRange(location: a, end: b)!); n += 1
      }
    }
  }
  say(kit, "set the text", ms { view.string = text })
  say(kit, "first draw at the start", ms { picture(scroll, "\(out)/\(kit)-start.png") }); say(kit, "color calls", lazy.calls)
  say(kit, "height before / after 2 s", { let a = view.frame.height; settle(2); return "\(a) / \(view.frame.height)" }())
  say(kit, "show the middle", ms { view.scrollRangeToVisible(NSRange(location: mid, length: 20)); view.setSelectedRange(NSRange(location: mid, length: 60)) })
  say(kit, "draw the middle", ms { picture(scroll, "\(out)/\(kit)-middle.png") })
  let screen = view.firstRect(forCharacterRange: NSRange(location: mid, length: 1), actualRange: nil), local = view.convert(window.convertPoint(fromScreen: NSPoint(x: screen.midX, y: screen.midY)), from: nil)
  say(kit, "position of the middle, and the position at its rectangle", "\(mid) / \(view.characterIndexForInsertion(at: NSPoint(x: local.x - 1, y: local.y))) visible \(scroll.documentVisibleRect.contains(local))")
  let types = (0..<50).map { n in ms { view.setSelectedRange(NSRange(location: mid + n, length: 0)); lazy.colors.edited(at: mid + n, was: 0, now: 1); view.insertText("x", replacementRange: view.selectedRange()); picture(scroll, nil) } }.sorted()
  say(kit, "type a letter and draw, median", types[25]); say(kit, "type a letter and draw, slowest", types[49])
  picture(scroll, "\(out)/\(kit)-typed.png")
  let scrolls = (0..<100).map { n in ms { scroll.contentView.scroll(to: NSPoint(x: 0, y: Double(n) * 400)); picture(scroll, nil) } }.sorted()
  say(kit, "scroll and draw, median", scrolls[50]); say(kit, "scroll and draw, slowest", scrolls[99])
  say(kit, "show the end", ms { view.scrollRangeToVisible(NSRange(location: (view.string as NSString).length, length: 0)); picture(scroll, "\(out)/\(kit)-end.png") })
  let whole = scroll.documentVisibleRect; settle(0.3); say(kit, "after the end: scroll / height, then 0.3 s later", "\(whole.maxY) / \(view.frame.height), \(scroll.documentVisibleRect.maxY) / \(view.frame.height)")
  say(kit, "append a line at the end and draw, 100 times", ms { for n in 0..<100 { view.textStorage!.replaceCharacters(in: NSRange(location: view.textStorage!.length, length: 0), with: "more \(n)\n"); view.scrollRangeToVisible(NSRange(location: view.textStorage!.length, length: 0)); picture(scroll, nil) } })
  let bytes = NSRange(location: 0, length: 0); view.setSelectedRange(bytes)
  if kit != "TK2" {
    let manager = view.layoutManager!
    say(kit, "all colors as stored temporary attributes", ms { for n in 0..<colors.from.count { manager.addTemporaryAttribute(.foregroundColor, value: KINDS[colors.kind[n]], forCharacterRange: NSRange(location: colors.from[n], length: colors.to[n] - colors.from[n])) } })
    say(kit, "lay out all", ms { manager.ensureLayout(for: view.textContainer!) })
  } else { say(kit, "lay out all", ms { view.textLayoutManager!.ensureLayout(for: view.textLayoutManager!.documentRange) }); say(kit, "still TextKit 2", view.textLayoutManager != nil) }
}
