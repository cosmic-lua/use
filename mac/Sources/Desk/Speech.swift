import AVFoundation
import Host
import Speech

/// Where the sound of a person comes from.
@MainActor public protocol Sound: AnyObject {
  /// Waits until the sound can start, such as for the person's permission.
  func ready() async throws
  /// Gives each piece of sound to `take`, on any thread, until `stop`.
  func start(_ take: @escaping @Sendable (AVAudioPCMBuffer) -> Void) throws
  func stop()
}

/// Something that stops speech recognition, in words for the person.
struct Fault: LocalizedError { let errorDescription: String?; init(_ why: String) { errorDescription = why } }

/// The microphone of this computer.
public final class Microphone: Sound {
  private var engine: AVAudioEngine?
  public init() {}
  public func ready() async throws { if !(await AVCaptureDevice.requestAccess(for: .audio)) { throw Fault("allow the microphone for this app in System Settings, Privacy & Security") } }
  public func start(_ take: @escaping @Sendable (AVAudioPCMBuffer) -> Void) throws {
    let engine = AVAudioEngine(), format = engine.inputNode.outputFormat(forBus: 0)
    guard format.channelCount > 0, format.sampleRate > 0 else { throw Fault("this computer has no microphone") }
    engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { sound, _ in take(sound) }
    try engine.start(); self.engine = engine
  }
  public func stop() { engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil }
}

/// Writes down what a person says. The window program puts the words in the place of typed ones. macOS recognizes them, and the sound does not leave the
/// computer. This is the native form of static/talk.js.
@MainActor final class Talk {
  private let tell: (WindowView, String) -> Void
  /// Where the sound comes from. The tests have their own.
  var sound: Sound = Microphone()
  /// The window that listens, and the work that recognizes the words.
  private(set) weak var one: WindowView?
  private var work: Task<Void, Never>?, finish: () -> Void = {}, words = "", count = 0, stopping = false, loading = false
  /// The longest speech, and the longest time for its last words, in seconds.
  private static let most = 150.0, last = 10.0

  init(tell: @escaping (WindowView, String) -> Void) { self.tell = tell }
  var live: Bool { work != nil }
  private func says(_ one: WindowView, _ text: String) { tell(one, "talks \(text)") }

  /// Starts to listen for a window, or stops.
  func press(_ one: WindowView) {
    if live { return stop() }
    guard #available(macOS 26, *) else { return says(one, "speech recognition needs macOS 26") }
    count += 1; let mine = count
    self.one = one; words = ""; stopping = false
    work = Task { [weak self] in
      var why = ""
      do { why = try await self?.listen(one, mine) ?? "" } catch { why = "speech recognition failed: \(error.localizedDescription)" }
      self?.ends(mine, why)
    }
  }
  /// Stops after the last words have arrived.
  func stop() {
    guard live, !stopping, let one else { return }
    stopping = true; let mine = count
    says(one, "writing"); sound.stop(); finish()
    after(Self.last) { [weak self] in self?.ends(mine, "the last words did not arrive in time") }
  }
  /// Stops at once, and discards the words that are still to come.
  func quit() { guard live else { return }; count += 1; clear() }
  private func clear() { sound.stop(); finish(); work?.cancel(); work = nil; finish = {}; one = nil }
  private func after(_ seconds: Double, _ then: @escaping @MainActor () -> Void) { Task { try? await Task.sleep(for: .seconds(seconds)); then() } }
  private func ends(_ mine: Int, _ why: String) {
    guard mine == count, live else { return }
    let one = one; clear()
    if let one { hears(one, last: true); if !why.isEmpty { says(one, why) } }
  }
  private func hears(_ one: WindowView, last: Bool = false) { tell(one, "heard \(json(["text": words].merging(last ? ["last": true] : [:]) { $1 } as [String: Any]))") }

  @available(macOS 26, *) private static func transcriber() async -> SpeechTranscriber? {
    guard SpeechTranscriber.isAvailable, let locale = await SpeechTranscriber.supportedLocale(equivalentTo: .current) else { return nil }
    return SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
  }
  /// Recognizes the sound until it ends. Returns what the person must know, if anything.
  @available(macOS 26, *) private func listen(_ one: WindowView, _ mine: Int) async throws -> String {
    guard let transcriber = await Self.transcriber() else { return "this computer has no speech recognition for \(Locale.current.identifier)" }
    // The model is part of macOS, but not of each Mac. The person decides about the download. Without a request, nothing is missing.
    if try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) != nil { return "[Load the model for speech](!Load_speech)" }
    let analyzer = SpeechAnalyzer(modules: [transcriber]), (inputs, input) = AsyncStream<AnalyzerInput>.makeStream()
    guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { return "the speech model takes no sound" }
    try await sound.ready()
    // The person can have stopped meanwhile, such as while macOS asked about the microphone.
    guard mine == count, !stopping else { return "" }
    finish = { input.finish() }
    let turn = Turn(to: format)
    try sound.start { if let sound = turn.convert($0) { input.yield(AnalyzerInput(buffer: sound)) } }
    tell(one, "talk \(json(one.hears()))")
    after(Self.most) { [weak self] in if self?.count == mine { self?.stop() } }
    // The results end when the analyzer has read all sound, or when it fails.
    let reads = Task {
      do { if let last = try await analyzer.analyzeSequence(inputs) { try await analyzer.finalizeAndFinish(through: last) } else { await analyzer.cancelAndFinishNow() } }
      catch { await analyzer.cancelAndFinishNow(); throw error }
    }
    defer { reads.cancel() }
    var final = ""
    for try await result in transcriber.results {
      guard mine == count else { return "" }
      let text = String(result.text.characters)
      words = (final + text).trimmingCharacters(in: .whitespacesAndNewlines)
      if result.isFinal { final += text }
      hears(one)
    }
    try await reads.value
    return ""
  }
  /// Loads the model that macOS needs for the language of the person.
  func load(_ one: WindowView) {
    guard !loading, #available(macOS 26, *) else { return }
    loading = true
    Task {
      defer { loading = false }
      do {
        guard let transcriber = await Self.transcriber() else { return says(one, "this computer has no speech recognition for \(Locale.current.identifier)") }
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
  /// Returns the place for words that the person says, as they would type them: at the cursor in the text, at the end of a text that belongs only to the
  /// person, or in the tag.
  func hears() -> [String: Any] {
    let inside = window?.firstResponder === body && !rendered, end = body.content.length
    if inside { let at = body.selectedRange(); return ["body": true, "start": at.location, "end": NSMaxRange(at)] }
    if state.free && asking == nil && held == nil { return ["body": true, "start": end, "end": end] }
    // The words are a comment on the selection.
    if let held, !held.jumped, asking == nil { asking = (tag_.line, false); tag_.enters("") }
    defer { tag_.fresh = true }
    return ["fresh": tag_.fresh || asking != nil, "asking": asking != nil]
  }
  /// Moves the cursor behind the last words.
  func said(_ inBody: Bool, _ at: Int) {
    if inBody { if window?.firstResponder === body, at <= body.content.length { body.setSelectedRange(NSRange(location: at, length: 0)) } } else { tag_.fresh = true; tag_.focus() }
  }
}
extension Page {
  /// Listens for a window or for the active one, or stops.
  func speak(_ one: WindowView?) {
    guard let one = one ?? current ?? strip.seen.flatMap({ strip.columns[$0].windows }).first.flatMap({ windows[$0.id] }) else { return }
    one.choose(); talk.press(one)
  }
  /// Takes the sound of a person from `sound` in place of the microphone.
  public func hear(_ sound: Sound) { talk.sound = sound }
}
