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

extension View {
    /// The settings, recitation and help screens: full screen on the Apple TV (Back closes them); on Apple Vision
    /// Pro a window sheet, with a close button (there is no Back button to press).
    @ViewBuilder
    func modalScreen<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: @escaping () -> Void,
                                                        @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        #if os(tvOS)
        fullScreenCover(item: item, onDismiss: onDismiss, content: content)
        #else
        sheet(item: item, onDismiss: onDismiss, content: content)
        #endif
    }

    /// A close button in the navigation bar, on Apple Vision Pro only.
    @ViewBuilder
    func visionCloseButton(_ close: @escaping () -> Void) -> some View {
        #if os(tvOS)
        self
        #else
        toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: close) { Label(t("Close"), systemImage: "xmark") }
                    .labelStyle(.iconOnly)
                    .accessibilityLabel(t("Close"))
            }
        }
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
