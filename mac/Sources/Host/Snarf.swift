import Foundation
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
public typealias Board = NSPasteboard
#else
import UIKit
public typealias Board = UIPasteboard
#endif

/// The clipboard, for the files /dev/snarf and /mnt/snarf of the machine (static/home/lib/snarf.tl). They name each form by its type of the web, and the system
/// has names of its own.
public enum Snarf {
  /// Answers the message `snarf` of static/home/lib/host.tl, in JSON.
  public static func answer(_ it: Message, _ board: Board = .general) -> String {
    var its: [String: Any] = ["n": it.n ?? 0]
    if it.how == "copy" {
      if !copy((it.forms?.all ?? [:]).compactMapValues { Data(base64Encoded: $0) }, board) { its["error"] = "the system did not take this copy" }
      return json(its)
    }
    let types = types(board); its["types"] = types
    if it.how == "read" {
      var forms: [String: String] = [:], size = 0
      for type in types where it.name == nil || it.name == type {
        guard let data = data(type, board) else { continue }
        size += data.count
        if size > most { its["error"] = "the clipboard has too much for one read. The most is 44 MiB"; break }
        forms[type] = data.base64EncodedString()
      }
      // The person can refuse the clipboard to an app.
      if forms.isEmpty, its["error"] == nil, let type = it.name.map({ types.contains($0) ? $0 : nil }) ?? types.first { its["error"] = "the system did not give this app \(type) of the clipboard" }
      its["forms"] = forms
    }
    return json(its)
  }

  /// The most bytes in one answer. The machine reads it as one line, of at most 64 MiB in base64.
  private static let most = 44 << 20
  /// Returns what the clipboard has now for the history of static/home/lib/snarf.tl, in JSON, or nil if it has no text or is marked as
  /// secret. `how` is `copy` or `paste`.
  public static func kept(_ how: String, _ board: Board = .general) -> String? {
    if names(board).contains(secret) { return nil }
    var forms: [String: String] = [:], size = 0
    for type in ["text/plain", "text/html"] where types(board).contains(type) {
      guard let data = data(type, board) else { continue }
      size += data.count
      if size <= most { forms[type] = data.base64EncodedString() }
    }
    return forms.isEmpty ? nil : json(["how": how, "forms": forms])
  }

  private static let text = "public.utf8-plain-text", html = "public.html", png = "public.png", rtf = "public.rtf"
  /// The mark of password managers and browsers on a password (nspasteboard.org).
  private static let secret = "org.nspasteboard.ConcealedType"
  /// The kinds of image that some programs copy without a PNG.
  private static let images = ["public.tiff", "public.jpeg", "public.heic"]
  /// Tells a program that reads the HTML that it is in UTF-8. Without this, some take it for Latin-1.
  private static let head = Data("<meta charset='utf-8'>".utf8)

  /// Returns the names of the system for the forms in the clipboard.
  private static func names(_ board: Board) -> [String] {
    #if os(macOS)
    (board.types ?? []).map(\.rawValue)
    #else
    board.types
    #endif
  }
  private static func bytes(_ name: String, _ board: Board) -> Data? {
    #if os(macOS)
    board.data(forType: .init(name))
    #else
    board.data(forPasteboardType: name)
    #endif
  }
  /// Returns the type of the web for a name of the system, or nil if it has none.
  private static func type(_ name: String) -> String? {
    if name == text { return "text/plain" }
    // The other names of a plain text have another encoding.
    guard let type = UTType(name)?.preferredMIMEType, type != "text/plain", type.wholeMatch(of: /[\w.+-]+\/[\w.+-]+/) != nil else { return nil }
    return type
  }

  private static func types(_ board: Board) -> [String] {
    let names = names(board); var out: [String] = []
    for one in names.compactMap({ type($0) }) where !out.contains(one) { out.append(one) }
    if !out.contains("text/html"), names.contains(rtf) { out.append("text/html") }
    if !out.contains("image/png"), names.contains(where: images.contains) { out.append("image/png") }
    return out
  }
  private static func data(_ type: String, _ board: Board) -> Data? {
    let names = names(board)
    if let name = names.first(where: { self.type($0) == type }) {
      guard let data = bytes(name, board) else { return nil }
      return type == "text/html" && data.starts(with: head) ? data.dropFirst(head.count) : data
    }
    if type == "text/html" {
      guard let rich = bytes(rtf, board), let text = try? NSAttributedString(data: rich, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) else { return nil }
      return try? text.data(from: NSRange(location: 0, length: text.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.html, .characterEncoding: String.Encoding.utf8.rawValue])
    }
    return names.first(where: images.contains).flatMap { bytes($0, board) }.flatMap { image($0) }
  }
  /// Returns an image as PNG.
  private static func image(_ data: Data) -> Data? {
    #if os(macOS)
    NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:])
    #else
    UIImage(data: data)?.pngData()
    #endif
  }

  private static func copy(_ forms: [String: Data], _ board: Board) -> Bool {
    var its: [String: Data] = [:]
    for (type, data) in forms {
      switch type {
      case "text/plain": its[text] = data
      case "text/html": its[html] = data.range(of: Data("charset".utf8), in: 0..<min(data.count, 1024)) == nil ? head + data : data
      default: if let name = UTType(mimeType: type)?.identifier { its[name] = data }
      }
    }
    // Most programs paste a PNG, and not each other kind of image.
    if its[png] == nil, let other = forms.first(where: { $0.key.hasPrefix("image/") }), let data = image(other.value) { its[png] = data }
    #if os(macOS)
    // Some programs paste the first form that they know, so the plain text is the last.
    let item = NSPasteboardItem(); board.clearContents()
    return its.sorted { $1.key == text && $0.key != text }.allSatisfy { item.setData($1, forType: .init($0)) } && board.writeObjects([item])
    #else
    board.setItems([its]); return true
    #endif
  }
}
