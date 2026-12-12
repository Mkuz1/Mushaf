import SwiftUI

/// Mushaf for Apple Vision Pro: the tablet and Apple TV interface (side menu, title bar, framed pages, player,
/// verse panel) in a window, used by looking and pinching. Shares the Apple TV app's views (../MushafTV/Sources)
/// and the Mac app's data, audio and text code.
@main
struct MushafVisionApp: App {
    @State private var model = TVModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .task { await model.bootstrap() }
                // The window keeps the app's own dark surface rather than visionOS's glass.
                .background(TV.surface)
        }
        // The Apple TV layout's own size: a large reading window, resizable from its corner.
        .defaultSize(width: 1920, height: 1080)
        .windowResizability(.contentMinSize)
    }
}
