#if targetEnvironment(simulator)
import Host
import UIKit

/// Tests of the text views that a test from outside cannot make. With the argument `trial`, the app runs them in place of its windows and shows the faults
/// (ios/Test/Test.swift).
final class Trial: UIViewController {
  static let asked = CommandLine.arguments.contains("trial")
  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    let says = UILabel(frame: view.bounds); says.numberOfLines = 0; says.accessibilityIdentifier = "trial"; says.text = changes() ?? "no faults"
    view.backgroundColor = .systemBackground; view.addSubview(says)
  }
  private let look = Look(Style(), dark: false), size = CGRect(x: 0, y: 0, width: 390, height: 600)
  /// After random changes, a rendered text looks as if it was drawn anew.
  private func changes() -> String? {
    let one = Sheet(look: look); one.frame = size; one.layoutIfNeeded()
    return Changes.fault(1...3, steps: 200, take: { one.draw($0, []) }, turn: one.turn, has: { one.looks }, wants: { [look, size] all, open in
      let new = Sheet(look: look); new.frame = size; new.layoutIfNeeded(); open.forEach(new.turn); new.draw(all, []); return new.looks
    })
  }
}

extension Sheet {
  /// How the text looks: its words with their attributes, its lines, its fields and the places of its letters in the source.
  fileprivate var looks: [String] {
    layoutIfNeeded(); let manager = layoutManager, all = NSRange(location: 0, length: content.length), letters = letters; manager.ensureLayout(for: textContainer); var out: [String] = []
    textStorage.enumerateAttributes(in: all) { its, range, _ in
      let says = { (value: Any) in (value as? [Frame])?.map { "\($0.kind) \($0.left) \($0.top) \($0.foot) \($0.stacked)" }.joined(separator: "; ") ?? plain(value) }
      out.append("\(range.location) \"\(content.substring(with: range))\" \(its.map { "\($0.key.rawValue): \(says($0.value))" }.sorted().joined(separator: ", "))")
    }
    manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: textContainer)) { box, used, _, glyphs, _ in out.append("line at \(glyphs.location): \(plain(box)), \(plain(used))") }
    return out + subviews.compactMap { $0 as? UITextField }.sorted { $0.frame.minY < $1.frame.minY }.map { "field \($0.text ?? "") \(plain($0.frame))" } + ["places \(stride(from: 0, to: all.length, by: 3).map(letters.from))"]
  }
}
#endif
