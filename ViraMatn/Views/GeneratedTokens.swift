// AUTO-GENERATED from shared/design-tokens.json by scripts/sync-shared.mjs
// Do not edit manually; run `node scripts/sync-shared.mjs` after changing shared/design-tokens.json.

import AppKit
import SwiftUI

public enum ViraDesignTokens {
    public static let brandPrimaryNS = NSColor(name: "ViraBrandPrimary") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.176, green: 0.831, blue: 0.749, alpha: 1.0)
            : NSColor(calibratedRed: 0.051, green: 0.58, blue: 0.533, alpha: 1.0)
    }

    public static let brandPrimary = Color(nsColor: brandPrimaryNS)

    public static let brandDeepNS = NSColor(name: "ViraBrandDeep") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.078, green: 0.722, blue: 0.651, alpha: 1.0)
            : NSColor(calibratedRed: 0.059, green: 0.463, blue: 0.431, alpha: 1.0)
    }

    public static let brandDeep = Color(nsColor: brandDeepNS)

    public static let brandIndigoNS = NSColor(name: "ViraBrandIndigo") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.506, green: 0.549, blue: 0.973, alpha: 1.0)
            : NSColor(calibratedRed: 0.31, green: 0.275, blue: 0.898, alpha: 1.0)
    }

    public static let brandIndigo = Color(nsColor: brandIndigoNS)

    public static let canvasSurfaceNS = NSColor(name: "ViraCanvasSurface") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.black.withAlphaComponent(0.24)
            : NSColor.white.withAlphaComponent(0.68)
    }

    public static let canvasSurface = Color(nsColor: canvasSurfaceNS)

    public static let controlTrackNS = NSColor(name: "ViraControlTrack") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.06)
            : NSColor.black.withAlphaComponent(0.045)
    }

    public static let controlTrack = Color(nsColor: controlTrackNS)

    public static let cardSurfaceNS = NSColor(name: "ViraCardSurface") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.055)
            : NSColor.white.withAlphaComponent(0.6)
    }

    public static let cardSurface = Color(nsColor: cardSurfaceNS)

    public static let activeThumbNS = NSColor(name: "ViraActiveThumb") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.14)
            : NSColor.white.withAlphaComponent(0.95)
    }

    public static let activeThumb = Color(nsColor: activeThumbNS)

    public static let hairlineBorderNS = NSColor(name: "ViraHairlineBorder") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.11)
            : NSColor.black.withAlphaComponent(0.08)
    }

    public static let hairlineBorder = Color(nsColor: hairlineBorderNS)

    public static let inputBackgroundNS = NSColor(name: "ViraInputBackground") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.black.withAlphaComponent(0.28)
            : NSColor.white.withAlphaComponent(0.86)
    }

    public static let inputBackground = Color(nsColor: inputBackgroundNS)

    public static let inputHoverBorderNS = NSColor(name: "ViraInputHoverBorder") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.22)
            : NSColor.black.withAlphaComponent(0.18)
    }

    public static let inputHoverBorder = Color(nsColor: inputHoverBorderNS)

    public static let inputFocusRingNS = NSColor(name: "ViraInputFocusRing") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.176, green: 0.831, blue: 0.749, alpha: 0.25)
            : NSColor(calibratedRed: 0.051, green: 0.58, blue: 0.533, alpha: 0.18)
    }

    public static let inputFocusRing = Color(nsColor: inputFocusRingNS)

    public static let topHighlightNS = NSColor(name: "ViraTopHighlight") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.16)
            : NSColor.white.withAlphaComponent(0.85)
    }

    public static let topHighlight = Color(nsColor: topHighlightNS)

    public static let diffDeleteBackgroundNS = NSColor(name: "ViraDiffDeleteBackground") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.systemRed.withAlphaComponent(0.24)
            : NSColor.systemRed.withAlphaComponent(0.12)
    }

    public static let diffDeleteBackground = Color(nsColor: diffDeleteBackgroundNS)

    public static let diffDeleteForegroundNS = NSColor(name: "ViraDiffDeleteForeground") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 1.0, green: 0.6, blue: 0.6, alpha: 1.0)
            : NSColor(calibratedRed: 0.72, green: 0.12, blue: 0.16, alpha: 1.0)
    }

    public static let diffDeleteForeground = Color(nsColor: diffDeleteForegroundNS)

    public static let diffInsertBackgroundNS = NSColor(name: "ViraDiffInsertBackground") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.06, green: 0.72, blue: 0.5, alpha: 0.24)
            : NSColor(calibratedRed: 0.05, green: 0.58, blue: 0.45, alpha: 0.14)
    }

    public static let diffInsertBackground = Color(nsColor: diffInsertBackgroundNS)

    public static let diffInsertForegroundNS = NSColor(name: "ViraDiffInsertForeground") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.45, green: 0.94, blue: 0.76, alpha: 1.0)
            : NSColor(calibratedRed: 0.04, green: 0.44, blue: 0.34, alpha: 1.0)
    }

    public static let diffInsertForeground = Color(nsColor: diffInsertForegroundNS)

    public static let successEmeraldNS = NSColor(name: "ViraSuccessEmerald") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.2, green: 0.83, blue: 0.6, alpha: 1.0)
            : NSColor(calibratedRed: 0.02, green: 0.59, blue: 0.41, alpha: 1.0)
    }

    public static let successEmerald = Color(nsColor: successEmeraldNS)

    public static let warningAmberNS = NSColor(name: "ViraWarningAmber") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.98, green: 0.75, blue: 0.14, alpha: 1.0)
            : NSColor(calibratedRed: 0.85, green: 0.47, blue: 0.02, alpha: 1.0)
    }

    public static let warningAmber = Color(nsColor: warningAmberNS)

    public static let webBackdropNS = NSColor(name: "ViraWebBackdrop") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.09, green: 0.11, blue: 0.14, alpha: 0.88)
            : NSColor(calibratedRed: 0.97, green: 0.98, blue: 0.99, alpha: 0.88)
    }

    public static let webBackdrop = Color(nsColor: webBackdropNS)

    public static let webTextPrimaryNS = NSColor(name: "ViraWebTextPrimary") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.96, green: 0.97, blue: 0.98, alpha: 0.95)
            : NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.12, alpha: 0.96)
    }

    public static let webTextPrimary = Color(nsColor: webTextPrimaryNS)

    public static let webTextSecondaryNS = NSColor(name: "ViraWebTextSecondary") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.7, green: 0.75, blue: 0.82, alpha: 0.82)
            : NSColor(calibratedRed: 0.28, green: 0.33, blue: 0.4, alpha: 0.82)
    }

    public static let webTextSecondary = Color(nsColor: webTextSecondaryNS)

}

public enum ViraDesignRadii {
    public static let window: CGFloat = 16.0
    public static let dock: CGFloat = 11.0
    public static let card: CGFloat = 12.0
    public static let button: CGFloat = 8.0
    public static let keycap: CGFloat = 4.5
    public static let pill: CGFloat = 9999.0
}
