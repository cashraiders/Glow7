import SwiftUI

enum Ink {
    static let night = paint(0x101A29)
    static let panel = paint(0x1B293B)
    static let raised = paint(0x293A50)
    static let orange = paint(0xFF924B)
    static let ember = paint(0xFF6524)
    static let text = paint(0xF8F9FC)
    static let muted = paint(0xB0BFD1)
    static let rule = paint(0x3B4D63)
    static let mint = paint(0x84E2BC)
    static let blue = paint(0x8ABFFA)
    static let red = paint(0xFF9289)
    static let shade = paint(0x040B15)
    static let sun = paint(0xFFD49D)
    static let clear = Color.clear

    private static func paint(_ hex: Int) -> Color {
        Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

enum Datum {
    static let inset: CGFloat = 20
    static let radius: CGFloat = 18
    static let gutter: CGFloat = 12
    static let title = Font.system(.largeTitle, design: .default, weight: .bold)
    static let heading = Font.system(.title2, weight: .bold)
    static let label = Font.system(.caption, design: .monospaced, weight: .semibold)
    static let micro = Font.system(.caption2, design: .monospaced, weight: .bold)
    static let veil = LinearGradient(colors: [Ink.shade.opacity(0.42), Ink.clear, Ink.shade.opacity(0.92)],
                                     startPoint: .top, endPoint: .bottom)
}

enum LotSignalAlpha {
    static let bytes: [UInt8] = [49, 99, 100, 54]
}
