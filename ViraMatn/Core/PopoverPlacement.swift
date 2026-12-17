import CoreGraphics
import Foundation

public enum PopoverPlacement {
    /// Combines the hovered floating badge rect (for stable horizontal alignment at `badgeRect.minX`)
    /// with vertical clearance above a normal-sized text input box (`height <= 220pt`) so the popover
    /// opens cleanly above the text input instead of overlapping typed lines.
    public static func effectiveAnchor(badgeRect: CGRect, textBoxRect: CGRect?) -> CGRect {
        var topY = badgeRect.maxY + 20
        if let textBoxRect, !textBoxRect.isEmpty, textBoxRect.height <= 220 {
            topY = max(badgeRect.maxY + 12, textBoxRect.maxY)
        }
        return CGRect(
            x: badgeRect.minX,
            y: badgeRect.minY,
            width: badgeRect.width,
            height: max(badgeRect.height, topY - badgeRect.minY)
        )
    }

    /// Computes an AppKit screen-space frame for the floating popover anchored directly above `anchorRect`,
    /// aligned to `box.minX`, falling back below, beside, then least-overlap edge docking.
    public static func computeFrame(
        panelSize: CGSize,
        anchorRect: CGRect,
        visibleFrame: CGRect,
        margin: CGFloat = 14,
        gap: CGFloat = 20
    ) -> CGRect {
        let intersected = anchorRect.intersection(visibleFrame)
        let box = (intersected.isNull || intersected.isEmpty) ? anchorRect : intersected

        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - panelSize.width - margin)
        let alignedX = min(max(box.minX, minX), maxX)

        let minY = visibleFrame.minY + margin
        let maxY = max(minY, visibleFrame.maxY - panelSize.height - margin)

        // 1. Prefer directly above the text box (AppKit: higher Y = further up on screen)
        let aboveY = box.maxY + gap
        if aboveY <= maxY {
            return CGRect(origin: CGPoint(x: alignedX, y: aboveY), size: panelSize)
        }

        // 2. Fall back directly below the text box
        let belowY = box.minY - panelSize.height - gap
        if belowY >= minY {
            return CGRect(origin: CGPoint(x: alignedX, y: belowY), size: panelSize)
        }

        // 3. Fall back beside a tall text box (whichever side fits with more horizontal room)
        let leftSpace = box.minX - visibleFrame.minX - margin - gap
        let rightSpace = visibleFrame.maxX - margin - box.maxX - gap
        let fitsLeft = leftSpace >= panelSize.width
        let fitsRight = rightSpace >= panelSize.width
        if fitsLeft || fitsRight {
            let sideX: CGFloat
            if fitsLeft && fitsRight {
                sideX = rightSpace >= leftSpace ? (box.maxX + gap) : (box.minX - panelSize.width - gap)
            } else if fitsRight {
                sideX = box.maxX + gap
            } else {
                sideX = box.minX - panelSize.width - gap
            }
            let sideY = min(max(box.maxY - panelSize.height, minY), maxY)
            return CGRect(
                origin: CGPoint(x: min(max(sideX, minX), maxX), y: sideY),
                size: panelSize
            )
        }

        // 4. Least-overlap fallback for huge/full-screen text boxes (keeps bottom typing cursor clear)
        let spaceAbove = visibleFrame.maxY - box.maxY
        let spaceBelow = box.minY - visibleFrame.minY
        let fallbackY = spaceAbove >= spaceBelow ? maxY : minY
        return CGRect(origin: CGPoint(x: alignedX, y: fallbackY), size: panelSize)
    }
}
