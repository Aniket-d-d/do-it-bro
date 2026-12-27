import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}

/// Fixed dark palette — shades of BLACK, ORANGE and BLUE only.
/// Matches Rough/ui-mockup.html v0.4 (the locked design).
/// The app always looks dark, independent of system theme.
enum Palette {
    // black shades
    static let deep    = Color(hex: 0x08090B)   // deepest black (bottom bar)
    static let bg      = Color(hex: 0x101216)   // popover base
    static let card    = Color(hex: 0x16181D)   // task cards / fields
    static let stroke  = Color(hex: 0x1E2127)   // card borders
    static let chip    = Color(hex: 0x262933)
    static let edge    = Color(hex: 0x2A2E36)   // generic borders
    static let hover   = Color(hex: 0x3A3F49)   // checkbox outline / hover border

    // orange shades (bull accent — action)
    static let accent     = Color(hex: 0xF97316)  // orange-500
    static let accentSoft = Color(hex: 0xFB923C)  // orange-400
    static let accentPale = Color(hex: 0xFDBA74)  // orange-300
    static let accentDeep = Color(hex: 0x4A2410)  // orange-900

    // blue shades (calendar / selection — planning)
    static let blue      = Color(hex: 0x3B82F6)   // blue-500
    static let blueSoft  = Color(hex: 0x60A5FA)   // blue-400
    static let blueDeep  = Color(hex: 0x14263F)   // blue-900

    // text
    static let text    = Color(hex: 0xE8EAEE)
    static let textDim = Color(hex: 0x9AA1AD)
    static let faint   = Color(hex: 0x5B6270)
    static let ghost   = Color(hex: 0x4A4E58)
    static let onAccent = Color(hex: 0x08090B)
}

/// The mockup-v0.4 "depth" look: deep black base + a soft orange glow at the
/// bottom and a blue glow at the top-right. Shared by the main popover and
/// full-screen overlays so the atmosphere stays identical everywhere.
struct DepthBackground: View {
    var body: some View {
        ZStack {
            Rectangle().fill(Palette.bg)
            RadialGradient(colors: [Palette.accent.opacity(0.07), .clear],
                           center: UnitPoint(x: 0.35, y: 1.02), startRadius: 10, endRadius: 320)
            RadialGradient(colors: [Palette.blue.opacity(0.06), .clear],
                           center: UnitPoint(x: 1.02, y: -0.04), startRadius: 10, endRadius: 300)
        }
        .ignoresSafeArea()
    }
}
