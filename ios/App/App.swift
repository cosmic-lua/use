import SwiftUI

/// The app for the iPhone and the iPad. For now it is one screen, which shows the icon and which build this is.
@main
struct CosmicApp: App {
  var body: some Scene {
    WindowGroup { FirstScreen() }
  }
}

struct FirstScreen: View {
  private func info(_ key: String) -> String {
    Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "?"
  }

  var body: some View {
    ZStack {
      Color.black.ignoresSafeArea()
      VStack(spacing: 24) {
        Image("Icon").resizable().frame(width: 200, height: 200).accessibilityHidden(true)
        Text("cosmic").font(.largeTitle.monospaced())
        Text("\(info("CFBundleShortVersionString")), build \(info("CFBundleVersion"))")
          .font(.footnote.monospaced())
          .foregroundStyle(.secondary)
      }
    }
    .preferredColorScheme(.dark)
  }
}
