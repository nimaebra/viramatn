import CoreGraphics
import Foundation

/// Where the card goes for as long as it is open.
///
/// The side depends on the tallest the card may become, not on its current height, so it never
/// jumps while an answer is streaming in. Mirrors `chooseCardPlacement` in
/// `packages/core/src/placement.ts`; both run `shared/golden-tests/placement.json`.
public struct CardPlacement: Sendable, Equatable {
    public enum Side: String, Sendable {
        case below, above, beside, dockTop, dockBottom
    }

    public static let margin: CGFloat = 12
    public static let gap: CGFloat = 8
    /// Below this height the card is too cramped to use, so another side is tried.
    public static let minHeight: CGFloat = 220

    public let side: Side
    public let x: CGFloat
    public let maxHeight: CGFloat
    private let width: CGFloat
    private let anchor: CGRect
    private let bounds: CGRect

    /// All rects use AppKit screen coordinates, where a larger `y` is higher on screen.
    public static func choose(
        anchor: CGRect,
        visibleFrame: CGRect,
        width: CGFloat,
        maxHeight requestedMaxHeight: CGFloat,
        rightAligned: Bool
    ) -> CardPlacement {
        let bounds = visibleFrame.insetBy(dx: margin, dy: margin)
        let minX = clamp(anchor.minX, bounds.minX, bounds.maxX)
        let maxX = clamp(anchor.maxX, bounds.minX, bounds.maxX)
        let minY = clamp(anchor.minY, bounds.minY, bounds.maxY)
        let maxY = clamp(anchor.maxY, bounds.minY, bounds.maxY)
        let maxHeight = min(requestedMaxHeight, bounds.height)
        let alignedX = clamp(rightAligned ? maxX - width : minX, bounds.minX, bounds.maxX - width)

        func placement(_ side: Side, x: CGFloat? = nil, maxHeight cap: CGFloat? = nil) -> CardPlacement {
            CardPlacement(
                side: side,
                x: x ?? alignedX,
                maxHeight: cap ?? maxHeight,
                width: width,
                anchor: anchor,
                bounds: bounds
            )
        }

        let roomBelow = minY - gap - bounds.minY
        let roomAbove = bounds.maxY - maxY - gap
        if roomBelow >= maxHeight { return placement(.below) }
        if roomAbove >= maxHeight { return placement(.above) }
        if max(roomBelow, roomAbove) >= minHeight {
            return roomBelow >= roomAbove
                ? placement(.below, maxHeight: roomBelow)
                : placement(.above, maxHeight: roomAbove)
        }

        let roomLeft = minX - gap - bounds.minX
        let roomRight = bounds.maxX - maxX - gap
        if max(roomLeft, roomRight) >= width {
            return placement(.beside, x: roomRight >= roomLeft ? maxX + gap : minX - gap - width)
        }
        return placement(roomAbove > roomBelow ? .dockTop : .dockBottom)
    }

    /// The card's frame at its current height. The edge next to the text stays put as it grows.
    public func frame(height: CGFloat) -> CGRect {
        let y: CGFloat = switch side {
        case .below: anchor.minY - Self.gap - height
        case .above: anchor.maxY + Self.gap
        case .beside: anchor.maxY - height
        case .dockTop: bounds.maxY - height
        case .dockBottom: bounds.minY
        }
        return CGRect(
            x: x,
            y: Self.clampTop(y, height: height, in: bounds),
            width: width,
            height: height
        )
    }

    /// Keeps the card inside the bounds; when it cannot fit, its top edge wins.
    private static func clampTop(_ y: CGFloat, height: CGFloat, in bounds: CGRect) -> CGFloat {
        min(max(y, bounds.minY), bounds.maxY - height)
    }

    private static func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        max(low, min(max(low, high), value))
    }
}
