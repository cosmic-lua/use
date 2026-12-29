import AppKit
import AVFoundation
import Host
import Speech

/// Where the sound of a person comes from.
@MainActor public protocol Sound: AnyObject {
  /// Waits until the sound can start, such as for the person's permission.
  func ready() async throws
  /// Gives each piece of sound to `take`, on any thread, until `stop`. Calls `lost` if the sound ends before that.
  func start(_ take: @escaping @Sendable (AVAudioPCMBuffer) -> Void, lost: @escaping @MainActor () -> Void) throws
  func stop()
}

/// The microphone of this computer.
public final class Microphone: Sound {
  private var engine: AVAudioEngine?, watch: NSObjectProtocol?
  public init() {}
  public func ready() async throws { if !(await AVCaptureDevice.requestAccess(for: .audio)) { throw Fault("allow the microphone for this app in System Settings, Privacy & Security") } }
  public func start(_ take: @escaping @Sendable (AVAudioPCMBuffer) -> Void, lost: @escaping @MainActor () -> Void) throws {
    let engine = AVAudioEngine(), format = engine.inputNode.outputFormat(forBus: 0)
    guard format.channelCount > 0, format.sampleRate > 0 else { throw Fault("this computer has no microphone") }
    engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { sound, _ in take(sound) }
    // The engine stops itself when the person connects or removes a microphone. Go on with the one that is there now.
    watch = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
      MainActor.assumeIsolated { guard let self, self.engine === engine else { return }; self.stop(); do { try self.start(take, lost: lost) } catch { lost() } }
    }
    self.engine = engine
    do { try engine.start() } catch { stop(); throw error }
  }
  public func stop() { if let watch { NotificationCenter.default.removeObserver(watch) }; watch = nil; engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil }
}

/// What recognizes words in sound.
@MainActor public protocol Ears: AnyObject {
  /// Prepares the recognition. Returns what the person must know if it cannot start.
  func ready() async throws -> String?
  func hear() async throws -> Hearing
}
/// One speech. `take` gets the pieces of sound, on any thread, and `finish` says that no more come. `words` gives a text again and again as it gets better,
/// until it is `final`. Then the next text begins. It ends after the last words.
public struct Hearing {
  let take: @Sendable (AVAudioPCMBuffer) -> Void, finish: () -> Void, words: AsyncThrowingStream<(String, final: Bool), Error>
  public init(take: @escaping @Sendable (AVAudioPCMBuffer) -> Void, finish: @escaping () -> Void, words: AsyncThrowingStream<(String, final: Bool), Error>) { self.take = take; self.finish = finish; self.words = words }
}

/// The speech recognition of macOS. A virtual Mac has none.
@available(macOS 26, *) public final class Recognizer: Ears {
  public nonisolated static var isAvailable: Bool { SpeechTranscriber.isAvailable }
  private var transcriber: SpeechTranscriber?, format: AVAudioFormat?
  static func transcriber() async -> SpeechTranscriber? {
    guard isAvailable, let locale = await SpeechTranscriber.supportedLocale(equivalentTo: .current) else { return nil }
    return SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
  }
  public func ready() async throws -> String? {
    transcriber = await Self.transcriber()
    guard let transcriber else { return "this computer has no speech recognition for \(Locale.current.identifier)" }
    // The model is part of macOS, but not of each Mac. The person decides about the download. Without a request, nothing is missing.
    if try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) != nil { return "[Load the model for speech](!Load_speech)" }
    format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
    return format == nil ? "the speech model takes no sound" : nil
  }
  public func hear() async throws -> Hearing {
    guard let transcriber, let format else { throw Fault("the recognition is not ready") }
    let analyzer = SpeechAnalyzer(modules: [transcriber]), (inputs, input) = AsyncStream<AnalyzerInput>.makeStream(), turn = Turn(to: format)
    let words = AsyncThrowingStream<(String, final: Bool), Error> { out in
      // The results end when the analyzer has read all sound, or when it fails.
      let reads = Task {
        do { if let last = try await analyzer.analyzeSequence(inputs) { try await analyzer.finalizeAndFinish(through: last) } else { await analyzer.cancelAndFinishNow() } }
        catch { await analyzer.cancelAndFinishNow(); throw error }
      }
      let gives = Task {
        do {
          for try await result in transcriber.results { out.yield((String(result.text.characters), final: result.isFinal)) }
          try await reads.value; out.finish()
        } catch { out.finish(throwing: error) }
      }
      out.onTermination = { _ in reads.cancel(); gives.cancel() }
    }
    return Hearing(take: { if let sound = turn.convert($0) { input.yield(AnalyzerInput(buffer: sound)) } }, finish: { input.finish() }, words: words)
  }
}

/// Writes down what a person says. The window program puts the words in the place of typed ones. macOS recognizes them, and the sound does not leave the
/// computer. This is the native form of static/talk.js.
@MainActor final class Talk {
  private let tell: (WindowView, String) -> Void
  /// Where the sound comes from. The tests have their own.
  var sound: Sound = Microphone()
  /// What recognizes the words, in place of macOS.
  var ears: Ears?
  private static var own: Ears? { if #available(macOS 26, *) { Recognizer() } else { nil } }
  /// The window that listens, and the work that recognizes the words.
  private(set) weak var one: WindowView?
  private var work: Task<Void, Never>?, finish: () -> Void = {}, words = "", count = 0, stopping = false, loading = false
  /// Whether the program of the windows knows that the person speaks.
  private var told = false
  /// An action that waits for the last words.
  private var then: (() -> Void)?
  /// The last state of the sound, the time of its first piece, and the loudest one.
  private var said: String?, began: Date?, loudest = 0.0
  /// The longest time for the last words, in seconds.
  private static let last = 10.0
  /// If the sound never gets louder than `silent` in the first seconds, the window says that the microphone gives no sound.
  private static let silent = 0.002, patience = 3.0

  init(tell: @escaping (WindowView, String) -> Void) { self.tell = tell }
  var live: Bool { work != nil }
  private func says(_ one: WindowView, _ text: String) { tell(one, "talks \(text)") }
  /// Says how the speech goes: `loud`, `silent` or `writing`. The program has the words for it.
  private func hearing(_ one: WindowView, _ state: String) { tell(one, "hears \(state)") }
  /// Whether spoken words are still to come in the window `one`, or an action that waits for them.
  func hears(_ one: WindowView?) -> Bool { one != nil && self.one === one && (live || then != nil) }

  /// Starts to listen for a window, or stops.
  func press(_ one: WindowView) {
    if live { return stop() }
    guard let ears = ears ?? Self.own else { return says(one, "speech recognition needs macOS 26") }
    count += 1; let mine = count
    self.one = one; words = ""; stopping = false; told = false; then = nil; said = nil; began = nil; loudest = 0
    work = Task { [weak self] in
      var why = ""
      do { why = try await self?.listen(one, mine, ears) ?? "" } catch { why = "speech recognition failed: \(error.localizedDescription)" }
      self?.ends(mine, why)
    }
  }
  /// Stops after the last words have arrived. Once these words are in the window, `then` runs, in place of an earlier one.
  func stop(_ then: (() -> Void)? = nil) {
    if let then, hears(one) { self.then = then }
    guard live, !stopping, let one else { return }
    stopping = true; one.wave.clear(); let mine = count
    hearing(one, "writing"); sound.stop(); finish()
    after(Self.last) { [weak self] in self?.ends(mine, "the last words did not arrive in time") }
  }
  /// The last words are in the window.
  func done() { let then = then; self.then = nil; then?() }
  /// Takes no more words, because the text has changed. An action that waits for them runs with this text.
  func hush() { let then = then; quit(); then?() }
  /// Stops at once, and discards the words that are still to come. If the window is still there, `there` is true, and its program is told.
  func quit(there: Bool = true) {
    then = nil; if live { count += 1; clear() }
    if there, let one { tell(one, "quiet") }
    one = nil
  }
  private func clear() { sound.stop(); finish(); work?.cancel(); work = nil; finish = {}; one?.wave.clear(); one?.unspoken() }
  /// Shows how loud a piece of sound is.
  private func level(_ loud: Double, _ mine: Int) {
    guard mine == count, live, !stopping, let one else { return }
    // 0 is the noise of a quiet room, and a loud voice is almost 1.
    one.wave.add([max(0, 1 + log10(max(loud, 1e-6)) / 2.5)]); if began == nil { began = Date() }; loudest = max(loudest, loud)
    let now = loudest < Self.silent && -began!.timeIntervalSinceNow > Self.patience ? "silent" : "loud"
    if now != said { said = now; hearing(one, now) }
  }
  private func after(_ seconds: Double, _ then: @escaping @MainActor () -> Void) { Task { try? await Task.sleep(for: .seconds(seconds)); then() } }
  private func ends(_ mine: Int, _ why: String) {
    guard mine == count, live else { return }
    // Words that are not complete are not sent.
    if !why.isEmpty { then = nil }
    let one = one; clear()
    guard let one else { return }
    if told { hears(one, last: true); if !why.isEmpty { says(one, why) }; return }
    // The sound never started, so no words come, and the program answers nothing.
    self.one = nil
    if why.isEmpty { tell(one, "quiet"); done() } else { says(one, why) }
  }
  private func hears(_ one: WindowView, last: Bool = false) { tell(one, "heard \(json(["text": words].merging(last ? ["last": true] : [:]) { $1 } as [String: Any]))") }

  /// Recognizes the sound until it ends. Returns what the person must know, if anything.
  private func listen(_ one: WindowView, _ mine: Int, _ ears: Ears) async throws -> String {
    if let why = try await ears.ready() { return why }
    try await sound.ready()
    // The person can have stopped meanwhile, such as while macOS asked about the microphone.
    guard mine == count, !stopping else { return "" }
    let hearing = try await ears.hear()
    guard mine == count, !stopping else { hearing.finish(); return "" }
    finish = hearing.finish
    try sound.start { [weak self] piece in
      let loud = Self.loudness(piece); Task { @MainActor in self?.level(loud, mine) }
      hearing.take(piece)
    } lost: { [weak self] in if mine == self?.count { self?.stop() } }
    told = true; tell(one, "talk \(json(one.hears()))")
    var final = ""
    for try await (text, ends) in hearing.words {
      guard mine == count else { return "" }
      words = (final + text).trimmingCharacters(in: .whitespacesAndNewlines)
      if ends { final += text }
      hears(one)
    }
    return ""
  }
  /// Returns the loudness of a piece of sound: the root of the mean of the squares, from 0 to 1.
  nonisolated private static func loudness(_ sound: AVAudioPCMBuffer) -> Double {
    guard sound.frameLength > 0 else { return 0 }; let count = Int(sound.frameLength), step = sound.stride
    if let all = sound.floatChannelData?[0] { var sum = 0.0; for n in 0..<count { let one = Double(all[n * step]); sum += one * one }; return (sum / Double(count)).squareRoot() }
    if let all = sound.int16ChannelData?[0] { var sum = 0.0; for n in 0..<count { let one = Double(all[n * step]) / 32768; sum += one * one }; return (sum / Double(count)).squareRoot() }
    return 0
  }
  /// Loads the model that macOS needs for the language of the person.
  func load(_ one: WindowView) {
    guard !loading, #available(macOS 26, *) else { return }
    loading = true
    Task {
      defer { loading = false }
      do {
        guard let transcriber = await Recognizer.transcriber() else { return says(one, "this computer has no speech recognition for \(Locale.current.identifier)") }
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
          let watch = request.progress.observe(\.fractionCompleted) { progress, _ in let part = Int(progress.fractionCompleted * 100); Task { @MainActor in if self.loading { self.says(one, "loading \(part)%") } } }
          defer { watch.invalidate() }
          try await request.downloadAndInstall()
        }
        says(one, "ready: press Talk and speak")
      } catch { says(one, "the speech model did not load: \(error.localizedDescription). [Load again](!Load_speech)") }
    }
  }
}

/// Converts pieces of sound to the format of the model.
private final class Turn: @unchecked Sendable {
  private let format: AVAudioFormat; private var converter: AVAudioConverter?
  init(to format: AVAudioFormat) { self.format = format }
  func convert(_ sound: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
    if converter?.inputFormat != sound.format { converter = AVAudioConverter(from: sound.format, to: format); converter?.primeMethod = .none }
    guard let converter, let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(sound.frameLength) * format.sampleRate / sound.format.sampleRate) + 64) else { return nil }
    var given = false
    converter.convert(to: out, error: nil) { _, status in
      if given { status.pointee = .noDataNow; return nil }
      given = true; status.pointee = .haveData; return sound
    }
    return out.frameLength > 0 ? out : nil
  }
}

extension WindowView {
  /// Returns the place for words that the person says, as they would type them: at the last cursor in the text, at the end of a text that belongs only to the
  /// person, or in the tag.
  func hears() -> [String: Any] {
    ended = nil; let end = body.content.length
    if inText && !rendered {
      if window?.firstResponder !== body { window?.makeFirstResponder(body) }
      // The words replace the selection.
      let at = body.selectedRange(); hold(NSRange(location: at.location, length: 0)); return ["body": true, "start": at.location, "end": NSMaxRange(at)]
    }
    if state.free && asking == nil && held == nil { if window?.firstResponder !== view { window?.makeFirstResponder(view) }; return ["body": true, "start": end, "end": end] }
    // The words are a comment on the selection.
    if let held, !held.jumped, asking == nil { asking = (tag_.line, false); tag_.enters("") }
    // The keyboard goes with the words, so that Enter runs them.
    if !tag_.isFocused { tag_.focus() }
    defer { tag_.fresh = true }
    return ["fresh": tag_.fresh || asking != nil, "asking": asking != nil]
  }
  /// Marks the words that came so far, and moves the cursor behind them, so that the person can continue by hand.
  func spoken(_ inBody: Bool, _ from: Int, _ to: Int) {
    guard from <= to, to <= (inBody ? body.content : tag_.content).length else { return }
    let part = NSRange(location: from, length: to - from)
    if !inBody {
      tag_.spoken = part; if ended != to, tag_.isFocused { tag_.setSelectedRange(NSRange(location: to, length: 0)) }
      ended = to; return
    }
    let its = rendered ? sheet.letters.shows(part) : part; view.spoken = its
    if ended == to { return }
    ended = to; if window?.firstResponder === body { quietly { body.setSelectedRange(NSRange(location: to, length: 0)) } }
    if let its { view.sight(NSRange(location: NSMaxRange(its), length: 0)) }
  }
  func unspoken() { body.spoken = nil; sheet.spoken = nil; tag_.spoken = nil }
  /// Moves the cursor behind the last words.
  func said(_ inBody: Bool, _ at: Int) {
    if inBody { if window?.firstResponder === body, at <= body.content.length { body.setSelectedRange(NSRange(location: at, length: 0)) } } else {
      tag_.fresh = true
      // By now the person can work in another window.
      if active { tag_.focus() }
    }
  }
}
extension Page {
  /// Listens for a window or for the active one, or stops.
  func speak(_ one: WindowView?) {
    guard let one = one ?? current ?? first else { return }
    one.choose(); talk.press(one)
  }
  /// Takes the sound of a person from `sound` in place of the microphone.
  /// `ears`, if given, recognize the words in place of macOS.
  public func hear(_ sound: Sound, _ ears: Ears? = nil) { talk.sound = sound; talk.ears = ears }
}

/// The sound as a row of dots above the words of the tag of a window, which moves to the left. A dot is the loudest of `each` levels. The wave disappears when no more levels arrive.
final class Wave: Plain {
  /// The number of levels in a dot, the points from one dot to the next, and the width of the smallest and of the largest dot.
  private static let each = 4, wide = 10.0, least = 2.0, most = 6.0
  static let high = 8.0
  private var dots: [Double] = [], added = 0, rest: Timer?
  var ink = NSColor.linkColor
  /// Adds levels between 0 and 1.
  func add(_ more: [Double]) {
    for level in more { if added % Self.each > 0, let last = dots.popLast() { dots.append(max(last, level)) } else { dots.append(level) }; added += 1 }
    dots = Array(dots.suffix(max(Int(bounds.width / Self.wide) + 1, 1))); isHidden = false; needsDisplay = true
    rest?.invalidate(); rest = .scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in self?.clear() }
  }
  func clear() { rest?.invalidate(); dots = []; added = 0; isHidden = true }
  /// The number of dots in sight.
  var count: Int { dots.count }
  override func draw(_ dirty: NSRect) {
    ink.setFill()
    for (n, level) in dots.enumerated() { let size = Self.least + max(0, min(level, 1)) * (Self.most - Self.least); NSBezierPath(ovalIn: NSRect(x: bounds.width - (Double(dots.count - n) - 0.5) * Self.wide - size / 2, y: (bounds.height - size) / 2, width: size, height: size)).fill() }
  }
}
