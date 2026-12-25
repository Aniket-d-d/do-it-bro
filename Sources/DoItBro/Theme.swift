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

/// Fixed dark palette — the app always looks dark, independent of system theme.
enum Palette {
    static let bg      = Color(hex: 0x131417)
    static let card    = Color(hex: 0x1D1F26)
    static let stroke  = Color(hex: 0x2A2D36)
    static let chip    = Color(hex: 0x262933)
    static let accent  = Color(hex: 0xF2A33C)   // bull amber
    static let onAccent = Color(hex: 0x1A1206)
    static let textDim = Color(hex: 0x8A8F9C)
    static let faint   = Color(hex: 0x6B7180)
    static let ghost   = Color(hex: 0x4A4E58)
    static let green   = Color(hex: 0x34C77B)
    static let blue    = Color(hex: 0x5B9DF8)
    static let pending = Color(hex: 0xFFB020)
    static let danger  = Color(hex: 0xE5484D)
}
