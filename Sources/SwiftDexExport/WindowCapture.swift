import AppKit

/// Images of one of the app's own windows, as it is on screen this instant —
/// animation, video and shaders all.
///
/// SwiftUI draws through Metal, past where AppKit's `cacheDisplay` or a
/// layer's `render(in:)` can see, and an `ImageRenderer` draws a view afresh
/// at rest. Only the window server holds the frame actually shown, and asking
/// it for the image of one of the app's own windows needs no permission to
/// record the screen.
///
/// The call that does it, `CGWindowListCreateImage`, is deprecated in favour
/// of ScreenCaptureKit — which does want that permission — and Swift no longer
/// offers it, so it is looked up by name. A later macOS may take it away; the
/// exporter then says so rather than crashing.
///
/// Nothing here touches the window itself, only its number, so it can be
/// called off the main actor while the window goes on animating.
enum WindowCapture {
    private typealias CreateImage = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

    private static let createImage: CreateImage? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else {
            return nil
        }
        return unsafeBitCast(symbol, to: CreateImage.self)
    }()

    /// Whether this macOS still offers a way to capture a window.
    static var isAvailable: Bool {
        createImage != nil
    }

    /// The part of the window numbered `windowNumber` in `rect`, given in the
    /// window's own points measured from its top-left corner, for a window
    /// `windowWidth` points wide.
    static func image(ofWindow windowNumber: Int, width windowWidth: CGFloat, in rect: CGRect) -> CGImage? {
        // Just this window, without its shadow.
        let includingWindow: UInt32 = 1 << 3
        let boundsIgnoreFraming: UInt32 = 1 << 0
        guard
            let createImage,
            let image = createImage(.null, includingWindow, UInt32(windowNumber), boundsIgnoreFraming)?
                .takeRetainedValue()
        else {
            return nil
        }

        let scale = CGFloat(image.width) / windowWidth
        let pixels = CGRect(
            x: rect.minX * scale,
            y: rect.minY * scale,
            width: rect.width * scale,
            height: rect.height * scale
        ).integral
        return image.cropping(to: pixels)
    }
}
