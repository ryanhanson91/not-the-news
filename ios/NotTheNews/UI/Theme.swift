import SwiftUI
import UIKit

/// The newsprint palette from the web edition, in light and dark.
enum Theme {
    static let bg = dyn(0xFAF8F3, 0x141311)
    static let bg2 = dyn(0xF2EFE7, 0x1D1C19)
    static let card = dyn(0xFFFEFB, 0x1A1917)
    static let ink = dyn(0x171614, 0xEBE7DD)
    static let mute = dyn(0x45433D, 0xBAB6AB)
    static let dim = dyn(0x6B6860, 0x928E84)
    static let line = dyn(0xE0DCCF, 0x33312C)
    static let band = Color(hex: 0xF2D35E)
    static let onBand = Color(hex: 0x171614)
    static let accent = dyn(0x2342D6, 0xA3B4FF)
    static let ok = dyn(0x0A7350, 0x7FD8B4)
    static let hot = dyn(0xC62F1F, 0xFF8A7D)
    static let gold = dyn(0x86670B, 0xE9C95A)
    static let dem = Color(hex: 0x338CED)
    static let rep = Color(hex: 0xEB6263)
    static let ind = Color(hex: 0x9A8AA6)
    static let bi = Color(hex: 0x00A888)

    static func party(_ p: String) -> Color { p == "D" ? dem : p == "R" ? rep : ind }

    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
extension Color {
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }
}

/// Type: a serif for headlines (New York), the system sans for everything else.
extension Font {
    static func head(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font { .system(size: size, weight: w, design: .serif) }
    static func kicker(_ size: CGFloat = 12) -> Font { .system(size: size, weight: .heavy) }
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}
extension View {
    func card() -> some View { modifier(CardStyle()) }
    func screen() -> some View { background(Theme.bg.ignoresSafeArea()) }
}
