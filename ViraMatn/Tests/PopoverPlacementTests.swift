import CoreGraphics
import Foundation
import Testing
@testable import ViraMatnCore

@Suite("Card placement")
struct PopoverPlacementTests {
    private struct Fixture: Decodable {
        struct Case: Decodable {
            let name: String
            let anchor: [CGFloat]
            let viewport: [CGFloat]
            let width: CGFloat
            let maxHeight: CGFloat
            let height: CGFloat
            let rtl: Bool
            let side: String
            let left: CGFloat
            let top: CGFloat
            let cap: CGFloat
        }
        let cases: [Case]
    }

    @Test("Matches the shared golden cases")
    func matchesGolden() throws {
        for item in try loadGolden(Fixture.self, "placement.json").cases {
            // Golden cases measure from the top, as browsers do; AppKit measures from the bottom.
            let screen = CGRect(x: 0, y: 0, width: item.viewport[0], height: item.viewport[1])
            let anchor = CGRect(
                x: item.anchor[0],
                y: screen.height - item.anchor[3],
                width: item.anchor[2] - item.anchor[0],
                height: item.anchor[3] - item.anchor[1]
            )
            let placement = CardPlacement.choose(
                anchor: anchor,
                visibleFrame: screen,
                width: item.width,
                maxHeight: item.maxHeight,
                rightAligned: item.rtl
            )
            let frame = placement.frame(height: item.height)
            #expect(placement.side.rawValue == item.side, Comment(rawValue: item.name))
            #expect(placement.maxHeight == item.cap, Comment(rawValue: item.name))
            #expect(frame.minX == item.left, Comment(rawValue: item.name))
            #expect(screen.height - frame.maxY == item.top, Comment(rawValue: item.name))
        }
    }

    @Test("The edge next to the text stays put as the card grows")
    func anchoredEdgeIsStable() {
        let screen = CGRect(x: 1440, y: -200, width: 1920, height: 1080) // A second display.
        func grow(_ anchor: CGRect) -> (CGRect, CGRect) {
            let placement = CardPlacement.choose(
                anchor: anchor, visibleFrame: screen, width: 440, maxHeight: 420, rightAligned: true
            )
            return (placement.frame(height: 160), placement.frame(height: 420))
        }
        let below = grow(CGRect(x: 2000, y: 600, width: 200, height: 20))
        #expect(below.0.maxY == below.1.maxY)
        let above = grow(CGRect(x: 2000, y: -150, width: 200, height: 20))
        #expect(above.0.minY == above.1.minY)
        #expect(screen.contains(below.1) && screen.contains(above.1))
    }
}
