import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    static func adaptive(lightHex: UInt32, lightAlpha: Double = 1.0, darkHex: UInt32, darkAlpha: Double = 1.0) -> Color {
        Color(UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let hex = isDark ? darkHex : lightHex
            let alpha = isDark ? darkAlpha : lightAlpha
            let r = CGFloat((hex >> 16) & 0xFF) / 255.0
            let g = CGFloat((hex >> 8) & 0xFF) / 255.0
            let b = CGFloat(hex & 0xFF) / 255.0
            return UIColor(red: r, green: g, blue: b, alpha: CGFloat(alpha))
        })
    }
}

enum KeylexTheme {
    // MARK: - Surfaces
    static let canvas = Color.adaptive(lightHex: 0xEEF2F7, darkHex: 0x000000)
    static let canvasSecondary = Color.adaptive(lightHex: 0xF6F8FB, darkHex: 0x0A0A0C)
    static let surface = Color.adaptive(lightHex: 0xFFFFFF, darkHex: 0x141416)
    static let surfaceElevated = Color.adaptive(lightHex: 0xF8FAFC, darkHex: 0x1C1C1F)
    static let border = Color.adaptive(lightHex: 0xE2E8F0, darkHex: 0x26262B)
    static let borderStrong = Color.adaptive(lightHex: 0xCBD5E1, darkHex: 0x35353C)

    // MARK: - Typography
    static let textPrimary = Color.adaptive(lightHex: 0x111827, darkHex: 0xFFFFFF)
    static let textSecondary = Color.adaptive(lightHex: 0x64748B, darkHex: 0x9CA3AF)
    static let textWeak = Color.adaptive(lightHex: 0x94A3B8, darkHex: 0x6B7280)

    // MARK: - Single Primary Accent (Blue)
    static let accent = Color.adaptive(lightHex: 0x2563EB, darkHex: 0x3B82F6)
    static let accentSoft = Color.adaptive(lightHex: 0x2563EB, lightAlpha: 0.10, darkHex: 0x3B82F6, darkAlpha: 0.16)
    static let accentBorder = Color.adaptive(lightHex: 0x2563EB, lightAlpha: 0.28, darkHex: 0x3B82F6, darkAlpha: 0.40)

    // MARK: - Semantic Status Colors (Status / Swipe Feedback Only)
    static let success = Color.adaptive(lightHex: 0x16A34A, darkHex: 0x22C55E)
    static let successSoft = Color.adaptive(lightHex: 0x16A34A, lightAlpha: 0.10, darkHex: 0x22C55E, darkAlpha: 0.16)
    static let danger = Color.adaptive(lightHex: 0xDC2626, darkHex: 0xEF4444)
    static let dangerSoft = Color.adaptive(lightHex: 0xDC2626, lightAlpha: 0.10, darkHex: 0xEF4444, darkAlpha: 0.16)
    static let warning = Color.adaptive(lightHex: 0xD97706, darkHex: 0xF59E0B)
    static let warningSoft = Color.adaptive(lightHex: 0xD97706, lightAlpha: 0.10, darkHex: 0xF59E0B, darkAlpha: 0.16)

    // MARK: - Neutral Pill Background
    static let neutralSoft = Color.adaptive(lightHex: 0xE2E8F0, lightAlpha: 0.65, darkHex: 0x26262B, darkAlpha: 0.90)

    // MARK: - Geometry
    static let radiusCard: CGFloat = 24
    static let radiusPanel: CGFloat = 16
    static let radiusControl: CGFloat = 12
    static let radiusPill: CGFloat = 999

    static let pagePadding: CGFloat = 16
    static let cardPadding: CGFloat = 20
    static let sectionSpacing: CGFloat = 14
}
