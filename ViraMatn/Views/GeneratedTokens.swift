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

    public static let brandSolidNS = NSColor(name: "ViraBrandSolid") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.059, green: 0.463, blue: 0.431, alpha: 1.0)
            : NSColor(calibratedRed: 0.059, green: 0.463, blue: 0.431, alpha: 1.0)
    }

    public static let brandSolid = Color(nsColor: brandSolidNS)

    public static let brandSolidHoverNS = NSColor(name: "ViraBrandSolidHover") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.067, green: 0.369, blue: 0.349, alpha: 1.0)
            : NSColor(calibratedRed: 0.067, green: 0.369, blue: 0.349, alpha: 1.0)
    }

    public static let brandSolidHover = Color(nsColor: brandSolidHoverNS)

    public static let brandTextNS = NSColor(name: "ViraBrandText") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.176, green: 0.831, blue: 0.749, alpha: 1.0)
            : NSColor(calibratedRed: 0.059, green: 0.463, blue: 0.431, alpha: 1.0)
    }

    public static let brandText = Color(nsColor: brandTextNS)

    public static let surfaceSolidNS = NSColor(name: "ViraSurfaceSolid") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.106, green: 0.129, blue: 0.161, alpha: 1.0)
            : NSColor(calibratedRed: 0.988, green: 0.992, blue: 0.992, alpha: 1.0)
    }

    public static let surfaceSolid = Color(nsColor: surfaceSolidNS)

    public static let brandIndigoNS = NSColor(name: "ViraBrandIndigo") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.506, green: 0.549, blue: 0.973, alpha: 1.0)
            : NSColor(calibratedRed: 0.31, green: 0.275, blue: 0.898, alpha: 1.0)
    }

    public static let brandIndigo = Color(nsColor: brandIndigoNS)

    public static let brandTintNS = NSColor(name: "ViraBrandTint") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.176, green: 0.831, blue: 0.749, alpha: 0.15)
            : NSColor(calibratedRed: 0.051, green: 0.58, blue: 0.533, alpha: 0.12)
    }

    public static let brandTint = Color(nsColor: brandTintNS)

    public static let brandBorderNS = NSColor(name: "ViraBrandBorder") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.176, green: 0.831, blue: 0.749, alpha: 0.4)
            : NSColor(calibratedRed: 0.051, green: 0.58, blue: 0.533, alpha: 0.36)
    }

    public static let brandBorder = Color(nsColor: brandBorderNS)

    public static let canvasSurfaceNS = NSColor(name: "ViraCanvasSurface") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.055, green: 0.071, blue: 0.094, alpha: 0.46)
            : NSColor.white.withAlphaComponent(0.78)
    }

    public static let canvasSurface = Color(nsColor: canvasSurfaceNS)

    public static let controlTrackNS = NSColor(name: "ViraControlTrack") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.065)
            : NSColor(calibratedRed: 0.059, green: 0.09, blue: 0.165, alpha: 0.05)
    }

    public static let controlTrack = Color(nsColor: controlTrackNS)

    public static let cardSurfaceNS = NSColor(name: "ViraCardSurface") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.065)
            : NSColor.white.withAlphaComponent(0.68)
    }

    public static let cardSurface = Color(nsColor: cardSurfaceNS)

    public static let activeThumbNS = NSColor(name: "ViraActiveThumb") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.16)
            : NSColor.white.withAlphaComponent(0.98)
    }

    public static let activeThumb = Color(nsColor: activeThumbNS)

    public static let surfaceHoverNS = NSColor(name: "ViraSurfaceHover") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.09)
            : NSColor(calibratedRed: 0.059, green: 0.09, blue: 0.165, alpha: 0.06)
    }

    public static let surfaceHover = Color(nsColor: surfaceHoverNS)

    public static let hairlineBorderNS = NSColor(name: "ViraHairlineBorder") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.12)
            : NSColor(calibratedRed: 0.059, green: 0.09, blue: 0.165, alpha: 0.09)
    }

    public static let hairlineBorder = Color(nsColor: hairlineBorderNS)

    public static let inputBackgroundNS = NSColor(name: "ViraInputBackground") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.black.withAlphaComponent(0.3)
            : NSColor.white.withAlphaComponent(0.9)
    }

    public static let inputBackground = Color(nsColor: inputBackgroundNS)

    public static let inputHoverBorderNS = NSColor(name: "ViraInputHoverBorder") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.24)
            : NSColor(calibratedRed: 0.059, green: 0.09, blue: 0.165, alpha: 0.18)
    }

    public static let inputHoverBorder = Color(nsColor: inputHoverBorderNS)

    public static let inputFocusRingNS = NSColor(name: "ViraInputFocusRing") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.176, green: 0.831, blue: 0.749, alpha: 0.26)
            : NSColor(calibratedRed: 0.051, green: 0.58, blue: 0.533, alpha: 0.2)
    }

    public static let inputFocusRing = Color(nsColor: inputFocusRingNS)

    public static let topHighlightNS = NSColor(name: "ViraTopHighlight") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor.white.withAlphaComponent(0.16)
            : NSColor.white.withAlphaComponent(0.88)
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

    public static let successBackgroundNS = NSColor(name: "ViraSuccessBackground") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.2, green: 0.83, blue: 0.6, alpha: 0.16)
            : NSColor(calibratedRed: 0.02, green: 0.59, blue: 0.41, alpha: 0.13)
    }

    public static let successBackground = Color(nsColor: successBackgroundNS)

    public static let warningAmberNS = NSColor(name: "ViraWarningAmber") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.98, green: 0.75, blue: 0.14, alpha: 1.0)
            : NSColor(calibratedRed: 0.85, green: 0.47, blue: 0.02, alpha: 1.0)
    }

    public static let warningAmber = Color(nsColor: warningAmberNS)

    public static let warningBackgroundNS = NSColor(name: "ViraWarningBackground") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.98, green: 0.75, blue: 0.14, alpha: 0.14)
            : NSColor(calibratedRed: 0.85, green: 0.47, blue: 0.02, alpha: 0.11)
    }

    public static let warningBackground = Color(nsColor: warningBackgroundNS)

    public static let errorForegroundNS = NSColor(name: "ViraErrorForeground") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 1.0, green: 0.54, blue: 0.54, alpha: 1.0)
            : NSColor(calibratedRed: 0.72, green: 0.12, blue: 0.16, alpha: 1.0)
    }

    public static let errorForeground = Color(nsColor: errorForegroundNS)

    public static let errorBackgroundNS = NSColor(name: "ViraErrorBackground") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 1.0, green: 0.27, blue: 0.23, alpha: 0.18)
            : NSColor(calibratedRed: 0.86, green: 0.15, blue: 0.15, alpha: 0.11)
    }

    public static let errorBackground = Color(nsColor: errorBackgroundNS)

    public static let webBackdropNS = NSColor(name: "ViraWebBackdrop") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.067, green: 0.086, blue: 0.114, alpha: 0.92)
            : NSColor(calibratedRed: 0.973, green: 0.98, blue: 0.988, alpha: 0.92)
    }

    public static let webBackdrop = Color(nsColor: webBackdropNS)

    public static let webTextPrimaryNS = NSColor(name: "ViraWebTextPrimary") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.96, green: 0.97, blue: 0.98, alpha: 0.96)
            : NSColor(calibratedRed: 0.059, green: 0.09, blue: 0.165, alpha: 0.96)
    }

    public static let webTextPrimary = Color(nsColor: webTextPrimaryNS)

    public static let webTextSecondaryNS = NSColor(name: "ViraWebTextSecondary") { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark
            ? NSColor(calibratedRed: 0.7, green: 0.75, blue: 0.82, alpha: 0.84)
            : NSColor(calibratedRed: 0.28, green: 0.33, blue: 0.41, alpha: 0.86)
    }

    public static let webTextSecondary = Color(nsColor: webTextSecondaryNS)

}

public enum ViraDesignRadii {
    public static let window: CGFloat = 16.0
    public static let panel: CGFloat = 14.0
    public static let card: CGFloat = 12.0
    public static let dock: CGFloat = 11.0
    public static let input: CGFloat = 10.0
    public static let button: CGFloat = 8.0
    public static let row: CGFloat = 7.0
    public static let keycap: CGFloat = 4.5
    public static let pill: CGFloat = 9999.0
}

public enum ViraDesignSpacing {
    public static let xxs: CGFloat = 2.0
    public static let xs: CGFloat = 4.0
    public static let sm: CGFloat = 8.0
    public static let md: CGFloat = 12.0
    public static let lg: CGFloat = 16.0
    public static let xl: CGFloat = 24.0
}

public enum ViraDesignMotion {
    public static let fadeMs: Double = 140.0
    public static let tactileResponse: Double = 0.18
    public static let tactileDamping: Double = 0.85
    public static let snappyResponse: Double = 0.28
    public static let snappyDamping: Double = 0.88
    public static let smoothResponse: Double = 0.36
    public static let smoothDamping: Double = 1.0
    public static let exitResponse: Double = 0.2
    public static let exitDamping: Double = 1.0
    public static let revealTotalMs: Double = 450.0
    public static let revealFadeMs: Double = 200.0
}
