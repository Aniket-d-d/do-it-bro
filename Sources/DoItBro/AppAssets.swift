import AppKit

/// Loads the bull logo from the app bundle (or the SPM resource bundle
/// during `swift run` development). Falls back to nil — views show a
/// bull emoji if the logo is missing.
enum AppAssets {
    static var menuBarImage: NSImage? {
        bullNSImage(size: NSSize(width: 18, height: 18))
    }

    static func bullNSImage(size: NSSize) -> NSImage? {
        guard let url = bullURL, let image = NSImage(contentsOf: url) else { return nil }
        image.size = size
        image.isTemplate = false
        return image
    }

    static var bullURL: URL? {
        Bundle.main.url(forResource: "bull", withExtension: "png")
            ?? Bundle.module.url(forResource: "bull", withExtension: "png")
    }
}
