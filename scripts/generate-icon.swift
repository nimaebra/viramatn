#!/usr/bin/env swift
import AppKit
import Foundation

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let rootDir = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let resourcesDir = rootDir.appendingPathComponent("ViraMatn/App/Resources", isDirectory: true)
let iconsetDir = resourcesDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
let icnsURL = resourcesDir.appendingPathComponent("AppIcon.icns", isDirectory: false)

let fm = FileManager.default
try? fm.createDirectory(at: resourcesDir, withIntermediateDirectories: true)
try? fm.removeItem(at: iconsetDir)
try fm.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> NSBitmapImageRep {
    let size = CGFloat(pixelSize)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    rep.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx

    let fullRect = NSRect(x: 0, y: 0, width: size, height: size)
    NSColor.clear.setFill()
    fullRect.fill()

    // macOS Big Sur+ squircle proportions (approx 82% canvas with 22.37% corner radius)
    let inset = size * 0.088
    let tileRect = fullRect.insetBy(dx: inset, dy: inset)
    let cornerRadius = tileRect.width * 0.225
    let tilePath = NSBezierPath(roundedRect: tileRect, xRadius: cornerRadius, yRadius: cornerRadius)

    // Drop shadow
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowOffset = NSSize(width: 0, height: -size * 0.022)
    shadow.shadowBlurRadius = size * 0.045
    ctx.saveGraphicsState()
    shadow.set()
    NSColor(calibratedRed: 0.059, green: 0.463, blue: 0.431, alpha: 1.0).setFill()
    tilePath.fill()
    ctx.restoreGraphicsState()

    // Gradient fill (#14B8A6 -> #0D9488 -> #0F766E)
    ctx.saveGraphicsState()
    tilePath.addClip()
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.114, green: 0.784, blue: 0.706, alpha: 1.0),
        NSColor(calibratedRed: 0.051, green: 0.580, blue: 0.533, alpha: 1.0),
        NSColor(calibratedRed: 0.047, green: 0.396, blue: 0.369, alpha: 1.0)
    ])!
    gradient.draw(in: tileRect, angle: -55)

    // Subtle radial top highlight
    let highlightGrad = NSGradient(
        starting: NSColor.white.withAlphaComponent(0.24),
        ending: NSColor.white.withAlphaComponent(0.0)
    )!
    let highlightCenter = NSPoint(x: tileRect.midX - tileRect.width * 0.15, y: tileRect.maxY - tileRect.height * 0.15)
    highlightGrad.draw(fromCenter: highlightCenter, radius: 0, toCenter: highlightCenter, radius: tileRect.width * 0.75, options: [])
    ctx.restoreGraphicsState()

    // Crisp inner rim highlight
    let borderPath = NSBezierPath(roundedRect: tileRect.insetBy(dx: max(0.5, size * 0.004), dy: max(0.5, size * 0.004)), xRadius: cornerRadius, yRadius: cornerRadius)
    borderPath.lineWidth = max(1.0, size * 0.012)
    NSColor.white.withAlphaComponent(0.28).setStroke()
    borderPath.stroke()

    // Center SF Symbol: text.badge.checkmark
    if let baseSymbol = NSImage(systemSymbolName: "text.badge.checkmark", accessibilityDescription: nil) {
        let config = NSImage.SymbolConfiguration(pointSize: tileRect.width * 0.46, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        let configured = baseSymbol.withSymbolConfiguration(config) ?? baseSymbol
        let symSize = configured.size
        let maxDim = tileRect.width * 0.58
        let scale = min(maxDim / max(symSize.width, 1), maxDim / max(symSize.height, 1))
        let drawSize = NSSize(width: symSize.width * scale, height: symSize.height * scale)
        let drawRect = NSRect(
            x: tileRect.midX - drawSize.width / 2,
            y: tileRect.midY - drawSize.height / 2,
            width: drawSize.width,
            height: drawSize.height
        )
        configured.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

// Build an Apple ICNS container directly from the rendered PNGs (icp4..ic10)
// so icon generation never depends on iconutil/sips temporary directory access.
let icnsEntries: [(type: String, pixelSize: Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024),
    ("ic11", 32),
    ("ic12", 64),
    ("ic13", 256),
    ("ic14", 512)
]

var renderedPNGs: [Int: Data] = [:]
for px in [16, 32, 64, 128, 256, 512, 1024] {
    let rep = renderIcon(pixelSize: px)
    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to encode \(px)px PNG\n", stderr)
        exit(1)
    }
    renderedPNGs[px] = pngData
}

func bigEndianUInt32(_ value: UInt32) -> Data {
    var be = value.bigEndian
    return Data(bytes: &be, count: 4)
}

var body = Data()
for entry in icnsEntries {
    guard let png = renderedPNGs[entry.pixelSize],
          let typeData = entry.type.data(using: .ascii),
          typeData.count == 4 else {
        continue
    }
    let chunkLength = UInt32(8 + png.count)
    body.append(typeData)
    body.append(bigEndianUInt32(chunkLength))
    body.append(png)
}

var icnsData = Data("icns".utf8)
icnsData.append(bigEndianUInt32(UInt32(8 + body.count)))
icnsData.append(body)

try icnsData.write(to: icnsURL, options: .atomic)
try? fm.removeItem(at: iconsetDir)
print("Generated \(icnsURL.path) (\(icnsData.count) bytes)")
