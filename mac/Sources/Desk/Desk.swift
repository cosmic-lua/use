import AppKit
import Host

/// The window of the app with its page. It begins with the environment `name`.
public final class Desk: NSObject, NSWindowDelegate {
  public let window: NSWindow, page: Page
  private var watch: Any?

  public init(_ name: String = "", of folders: Folders, seal: Seal, pass: Seal, fonts: URL?, size: NSSize = NSSize(width: 1280, height: 860), environment: @escaping (_ name: String) -> Environment) {
    // The letters are as thin as those of the page, which asks for `antialiased`. macOS reads this before it draws the first letter.
    CFPreferencesSetAppValue("AppleFontSmoothing" as CFString, 0 as CFNumber, kCFPreferencesCurrentApplication)
    if let fonts { Look.fonts(in: fonts) }
    page = Page(name, of: folders, seal: seal, pass: pass, environment: environment)
    window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
    super.init()
    window.title = "cosmic"; window.titlebarAppearsTransparent = true; window.isReleasedWhenClosed = false; window.tabbingMode = .disallowed
    window.minSize = NSSize(width: 360, height: 240); window.contentView = page; window.delegate = self; window.center()
    watch = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel, .leftMouseDown, .leftMouseUp]) { [weak self] event in
      guard let self, event.window === self.window else { return event }
      self.page.speed.hears(event)
      if event.type == .leftMouseUp { return event }
      if event.type == .leftMouseDown { self.page.clicked(); return event }
      return (event.type == .keyDown ? self.page.shortcut(event) : self.page.swiped(event)) ? nil : event
    }
  }
  public func windowDidMove(_: Notification) { page.hand.forget() }
  deinit { if let watch { NSEvent.removeMonitor(watch) } }
}
