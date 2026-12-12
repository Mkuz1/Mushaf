import SwiftUI

/// The Siri Remote's commands and focus sections exist on the Apple TV only. These are no-ops on Apple Vision Pro
/// (MushafVision), which shares these sources and is used by looking and pinching.
extension View {
    @ViewBuilder
    func tvFocusSection() -> some View {
        #if os(tvOS)
        focusSection()
        #else
        self
        #endif
    }

    @ViewBuilder
    func tvPlayPause(_ action: @escaping () -> Void) -> some View {
        #if os(tvOS)
        onPlayPauseCommand(perform: action)
        #else
        self
        #endif
    }

    @ViewBuilder
    func tvExit(_ action: (() -> Void)?) -> some View {
        #if os(tvOS)
        onExitCommand(perform: action)
        #else
        self
        #endif
    }
}

enum Device {
    #if os(visionOS)
    static let isVision = true
    #else
    static let isVision = false
    #endif
}
