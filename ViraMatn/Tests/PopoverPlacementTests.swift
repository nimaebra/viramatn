import CoreGraphics
import Testing
@testable import ViraMatnCore

@Suite("PopoverPlacement Tests")
struct PopoverPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let compactPanelSize = CGSize(width: 600, height: 380)
    private let expandedPanelSize = CGSize(width: 640, height: 525)

    @Test("Opens directly above badge anchor aligned to badge leading edge")
    func prefersAboveBadgeAnchor() {
        let badge = CGRect(x: 240, y: 180, width: 78, height: 40)
        let frame = PopoverPlacement.computeFrame(
            panelSize: compactPanelSize,
            anchorRect: badge,
            visibleFrame: screen,
            margin: 14,
            gap: 20
        )

        #expect(frame.minY == badge.maxY + 20)
        #expect(frame.minX == badge.minX)
        #expect(!frame.intersects(badge))
    }

    @Test("Clamps horizontally inside screen margin when badge is near right edge")
    func clampsInsideRightMargin() {
        let badge = CGRect(x: 1320, y: 180, width: 78, height: 40)
        let frame = PopoverPlacement.computeFrame(
            panelSize: compactPanelSize,
            anchorRect: badge,
            visibleFrame: screen,
            margin: 14,
            gap: 20
        )

        #expect(frame.minY == badge.maxY + 20)
        #expect(frame.maxX == screen.maxX - 14)
        #expect(!frame.intersects(badge))
    }

    @Test("Falls back directly below anchor when there is no room above")
    func fallsBackBelowNearTop() {
        let anchor = CGRect(x: 300, y: 650, width: 78, height: 40)
        let frame = PopoverPlacement.computeFrame(
            panelSize: expandedPanelSize,
            anchorRect: anchor,
            visibleFrame: screen,
            margin: 14,
            gap: 20
        )

        #expect(frame.maxY == anchor.minY - 20)
        #expect(frame.minX == anchor.minX)
        #expect(!frame.intersects(anchor))
    }

    @Test("Places beside tall anchor when neither above nor below fits")
    func placesBesideTallAnchor() {
        let tallAnchor = CGRect(x: 750, y: 150, width: 640, height: 600)
        let frame = PopoverPlacement.computeFrame(
            panelSize: compactPanelSize,
            anchorRect: tallAnchor,
            visibleFrame: screen,
            margin: 14,
            gap: 20
        )

        #expect(frame.maxX == tallAnchor.minX - 20)
        #expect(!frame.intersects(tallAnchor))
        #expect(frame.minX >= screen.minX + 14)
    }

    @Test("Uses least-overlap fallback for full-screen anchors")
    func leastOverlapForHugeAnchor() {
        let textBox = CGRect(x: 40, y: 20, width: 1360, height: 700)
        let frame = PopoverPlacement.computeFrame(
            panelSize: expandedPanelSize,
            anchorRect: textBox,
            visibleFrame: screen,
            margin: 14,
            gap: 20
        )

        #expect(frame.maxY == screen.maxY - 14)
        #expect(frame.minX == textBox.minX)
    }

    @Test("Effective anchor clears multi-line chat box while staying pinned horizontally to badge")
    func effectiveAnchorClearsChatInputBox() {
        let textBox = CGRect(x: 180, y: 80, width: 820, height: 110)
        let badge = CGRect(x: 186, y: 84, width: 78, height: 40)
        let effective = PopoverPlacement.effectiveAnchor(badgeRect: badge, textBoxRect: textBox)
        let frame = PopoverPlacement.computeFrame(
            panelSize: compactPanelSize,
            anchorRect: effective,
            visibleFrame: screen,
            margin: 14,
            gap: 20
        )

        #expect(frame.minX == badge.minX)
        #expect(frame.minY == textBox.maxY + 20)
        #expect(!frame.intersects(textBox))
    }

    @Test("Effective anchor keeps generous gap above badge for tall full-screen editors")
    func effectiveAnchorHandlesTallEditor() {
        let textBox = CGRect(x: 120, y: 80, width: 1000, height: 700)
        let badge = CGRect(x: 126, y: 84, width: 78, height: 40)
        let effective = PopoverPlacement.effectiveAnchor(badgeRect: badge, textBoxRect: textBox)
        let frame = PopoverPlacement.computeFrame(
            panelSize: compactPanelSize,
            anchorRect: effective,
            visibleFrame: screen,
            margin: 14,
            gap: 20
        )

        #expect(frame.minX == badge.minX)
        #expect(frame.minY == badge.maxY + 40)
        #expect(!frame.intersects(badge))
    }
}
