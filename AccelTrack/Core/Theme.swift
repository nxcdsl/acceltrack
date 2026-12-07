import SwiftUI

enum Theme {
    static let bg = Color(hex: 0x0A0A0C)
    static let card = Color(hex: 0x141418)
    static let cardSoft = Color(hex: 0x1B1B21)
    static let orange = Color(hex: 0xFF6A2B)
    static let orangeSoft = Color(hex: 0xFF8A52)
    static let blue = Color(hex: 0x4C93FF)
    static let green = Color(hex: 0x2BCB7F)
    static let red = Color(hex: 0xFF3B4E)
    static let text = Color(hex: 0xF4F4F6)
    static let dim = Color(hex: 0x8E8E99)
    static let faint = Color(hex: 0x2A2A32)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: 1.0
        )
    }
}
