import AppKit
import ImageIO

/// The picture of a file, still or moving.
@MainActor final class Picture {
  let size: NSSize
  private var image: NSImage
  /// The bytes of a moving picture, whether it moves, and the number of its frames that nobody has drawn.
  private let film: Data?
  private var moves = false, unseen = 0
  /// How often it plays, or 0 for ever. A file without a number plays once, as in a browser.
  private let plays: Int
  /// The number of frames so far.
  private(set) var frames = 0
  private let next: (Picture) -> Void

  /// Reads a picture in a format that macOS knows. It calls `next` when it needs to be drawn again, because it moves.
  init?(_ data: Data, next: @escaping (Picture) -> Void) {
    guard let image = NSImage(data: data) else { return nil }
    if let one = image.representations.first as? NSBitmapImageRep, one.size.width > 0 {
      // One point for each pixel, as in a browser. The file of a screenshot says that it has two pixels, or three, for each point.
      let part = Double(one.pixelsWide) / one.size.width, whole = part.rounded(), dense = whole == 2 || whole == 3 ? abs(part - whole) < 0.02 : false
      image.size = NSSize(width: Double(one.pixelsWide) / (dense ? whole : 1), height: Double(one.pixelsHigh) / (dense ? whole : 1))
    }
    self.image = image; size = image.size; self.next = next
    let source = CGImageSourceCreateWithData(data as CFData, nil)
    film = source.map(CGImageSourceGetCount) ?? 0 > 1 ? data : nil
    // The part for the format has the number: GIF, PNG or WebP.
    let parts = source.flatMap { CGImageSourceCopyProperties($0, nil) as? [String: Any] }?.values.compactMap { $0 as? [String: Any] } ?? []
    plays = parts.compactMap { $0["LoopCount"] as? Int }.first ?? 1
  }

  func draw(in frame: NSRect) {
    unseen = 0; image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    if let film, !moves { moves = true; run(film) }
  }
  /// Shows the frames at their times, until nobody has drawn the last ones, as after a scroll. The next drawing starts it again.
  private func run(_ film: Data) {
    guard let source = CGImageSourceCreateWithData(film as CFData, nil) else { return }
    var left = plays * CGImageSourceGetCount(source)
    // macOS plays it for ever if it does not get the number.
    CGAnimateImageDataWithBlock(film as CFData, plays > 0 ? [kCGImageAnimationLoopCount: plays] as CFDictionary : nil) { [weak self] index, frame, stop in
      MainActor.assumeIsolated {
        guard let self else { stop.pointee = true; return }
        left -= 1; let rests = self.unseen >= 20
        // The frames of macOS are empty after its last call, so the one that stays comes from the file.
        let its = rests || left == 0 ? CGImageSourceCreateImageAtIndex(source, index, nil) ?? frame : frame
        self.image = NSImage(cgImage: its, size: self.size)
        if rests { self.moves = false; stop.pointee = true; return }
        self.unseen += 1; self.frames += 1; self.next(self)
      }
    }
  }
}
