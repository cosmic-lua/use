import AppKit
import ImageIO

/// The picture of a file, still or moving.
@MainActor final class Picture {
  let size: NSSize
  private var image: NSImage
  /// The bytes of a moving picture, whether it moves, and the number of its frames that nobody has drawn.
  private let film: Data?
  private var moves = false, unseen = 0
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
    film = CGImageSourceCreateWithData(data as CFData, nil).map(CGImageSourceGetCount) ?? 0 > 1 ? data : nil
  }

  func draw(in frame: NSRect) {
    unseen = 0; image.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    if let film, !moves { moves = true; run(film) }
  }
  /// Shows the frames at their times, until nobody has drawn the last ones, as after a scroll. The next drawing starts it again.
  private func run(_ film: Data) {
    CGAnimateImageDataWithBlock(film as CFData, nil) { [weak self] _, frame, stop in
      MainActor.assumeIsolated {
        guard let self, self.unseen < 20 else { self?.moves = false; stop.pointee = true; return }
        self.unseen += 1; self.frames += 1; self.image = NSImage(cgImage: frame, size: self.size); self.next(self)
      }
    }
  }
}
