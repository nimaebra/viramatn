// Films the real ViraMatn app working in TextEdit, driven by the steps in a JSON file.
// It needs access to those two apps only, not to the whole Mac.
// Only TextEdit, the demo copy of ViraMatn and this helper's own backdrop are captured.
import AppKit
import AVFoundation
import ScreenCaptureKit

struct Plan: Decodable {
    var app: String, document: String, movie: String, log: String
    var steps: [Step]
}

struct Step: Decodable {
    var `do`: String
    var x: Double?, y: Double?, seconds: Double?, name: String?, app: String?, press: Bool?
}

let region = CGSize(width: 960, height: 600)

@MainActor final class Log {
    static let shared = Log()
    var path = "/tmp/viramatn-recorder.log"
    var start = Date()
    func write(_ text: String) {
        let line = String(format: "%.3f ", Date().timeIntervalSince(start)) + text + "\n"
        let url = URL(fileURLWithPath: path)
        if let file = try? FileHandle(forWritingTo: url) {
            file.seekToEndOfFile(); file.write(Data(line.utf8)); try? file.close()
        } else { try? Data(line.utf8).write(to: url) }
    }
}

final class Movie: NSObject, SCStreamOutput, @unchecked Sendable {
    private let writer: AVAssetWriter, input: AVAssetWriterInput
    private var started = false
    private(set) var firstFrame: Date?

    init(path: String, width: Int, height: Int) throws {
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.proRes422HQ, AVVideoWidthKey: width, AVVideoHeightKey: height
        ])
        input.expectsMediaDataInRealTime = true
        writer.add(input)
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, CMSampleBufferGetImageBuffer(buffer) != nil else { return }
        if !started {
            started = true
            firstFrame = Date()
            writer.startWriting()
            writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(buffer))
        }
        if input.isReadyForMoreMediaData { input.append(buffer) }
    }

    func finish() async { guard started else { return }; input.markAsFinished(); await writer.finishWriting() }
}

// MARK: Mouse, keys and finding controls

/// Moves the way a hand does: quick in the middle, slow at both ends.
@MainActor func glide(to end: CGPoint, seconds: Double) async {
    let start = CGEvent(source: nil)?.location ?? end
    await animate(seconds) { e in CGWarpMouseCursorPosition(CGPoint(x: start.x + (end.x - start.x) * e, y: start.y + (end.y - start.y) * e)) }
}

@MainActor func animate(_ seconds: Double, _ change: (Double) -> Void) async {
    let began = Date()
    while true {
        let t = min(1, Date().timeIntervalSince(began) / max(seconds, 0.01))
        change(t * t * t * (t * (6 * t - 15) + 10))
        if t >= 1 { return }
        try? await Task.sleep(for: .milliseconds(8))
    }
}

func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
    var value: AnyObject?
    return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
}

func label(_ element: AXUIElement) -> String {
    ["AXTitle", "AXDescription", "AXValue"].compactMap { attribute(element, $0) as? String }.filter { !$0.isEmpty }.joined(separator: " | ")
}

func frame(_ element: AXUIElement) -> CGRect? {
    guard let position = attribute(element, "AXPosition"), let size = attribute(element, "AXSize") else { return nil }
    var point = CGPoint.zero, extent = CGSize.zero
    AXValueGetValue(position as! AXValue, .cgPoint, &point)
    AXValueGetValue(size as! AXValue, .cgSize, &extent)
    return CGRect(origin: point, size: extent)
}

func walk(_ element: AXUIElement, depth: Int = 0, _ visit: (AXUIElement, Int) -> Bool) -> AXUIElement? {
    if visit(element, depth) { return element }
    guard depth < 14 else { return nil }
    for child in attribute(element, "AXChildren") as? [AXUIElement] ?? [] where attribute(child, "AXRole") as? String != "AXMenuBar" {
        if let found = walk(child, depth: depth + 1, visit) { return found }
    }
    return nil
}

@MainActor final class Director: NSObject, NSApplicationDelegate {
    let plan: Plan
    var origin = CGPoint.zero
    var backdrop: NSWindow?
    var vira: NSRunningApplication?
    var textEdit: NSRunningApplication?
    init(plan: Plan) { self.plan = plan }

    func applicationDidFinishLaunching(_ notification: Notification) { Task { await run(); NSApp.terminate(nil) } }

    func run() async {
        let log = Log.shared
        let targets = ["com.apple.TextEdit", "com.viramatn.demo"]
        var options: [String: Any] = ["AXTrustedCheckOptionPrompt": true]
        if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "kAXTrustedCheckOptionTargetBundleIdentifier"),
           let key = symbol.assumingMemoryBound(to: CFString?.self).pointee as String? { options[key] = targets }
        let accessibility = AXIsProcessTrusted() || AXIsProcessTrustedWithOptions(options as CFDictionary)
        let screen = CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
        log.write("permissions accessibility=\(accessibility) screen=\(screen)")
        guard accessibility, screen else { return }
        guard NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextEdit").isEmpty else {
            return log.write("stopped: TextEdit is already open, and its documents must not be touched")
        }
        do { try await film() } catch { log.write("failed: \(error)") }
        vira?.terminate()
        textEdit?.terminate()
        log.write("end")
    }

    func film() async throws {
        let log = Log.shared
        guard let display = NSScreen.screens.first(where: { $0.backingScaleFactor > 1 }) ?? NSScreen.main else { return }
        let top = NSScreen.screens[0].frame.maxY
        let bounds = CGRect(x: display.frame.minX, y: top - display.frame.maxY, width: display.frame.width, height: display.frame.height)
        origin = CGPoint(x: (bounds.midX - region.width / 2).rounded(), y: (bounds.midY - region.height / 2).rounded())
        showBackdrop(on: display)

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = ["-ApplePersistenceIgnoreState", "YES", "-NSRequiresAquaSystemAppearance", "YES"]
        textEdit = try await NSWorkspace.shared.open(
            [URL(fileURLWithPath: plan.document)],
            withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: configuration)

        let demo = NSWorkspace.OpenConfiguration()
        demo.arguments = ["-NSRequiresAquaSystemAppearance", "YES"]
        demo.activates = false
        let app = try await NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: plan.app), configuration: demo)
        vira = app
        try await Task.sleep(for: .seconds(2))

        if let pid = textEdit?.processIdentifier,
           let window = (attribute(AXUIElementCreateApplication(pid), "AXWindows") as? [AXUIElement])?.first {
            var point = CGPoint(x: origin.x + 150, y: origin.y + 64), size = CGSize(width: 660, height: 250)
            AXUIElementSetAttributeValue(window, "AXPosition" as CFString, AXValueCreate(.cgPoint, &point)!)
            AXUIElementSetAttributeValue(window, "AXSize" as CFString, AXValueCreate(.cgSize, &size)!)
        }
        textEdit?.activate()
        try await Task.sleep(for: .seconds(1))

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        let allowed = [ProcessInfo.processInfo.processIdentifier, app.processIdentifier, textEdit?.processIdentifier ?? 0]
        let applications = content.applications.filter { allowed.contains($0.processID) }
        let id = display.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        guard let target = content.displays.first(where: { $0.displayID == id }) else { return log.write("no display") }
        log.write("capturing \(applications.map(\.applicationName)) scale \(display.backingScaleFactor)")
        let settings = SCStreamConfiguration()
        settings.sourceRect = CGRect(x: origin.x - bounds.minX, y: origin.y - bounds.minY, width: region.width, height: region.height)
        settings.width = Int(region.width * 2)
        settings.height = Int(region.height * 2)
        settings.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        settings.pixelFormat = kCVPixelFormatType_32BGRA
        settings.showsCursor = true
        settings.queueDepth = 8
        let movie = try Movie(path: plan.movie, width: settings.width, height: settings.height)
        let stream = SCStream(filter: SCContentFilter(display: target, including: applications, exceptingWindows: []), configuration: settings, delegate: nil)
        try stream.addStreamOutput(movie, type: .screen, sampleHandlerQueue: DispatchQueue(label: "movie"))
        try await stream.startCapture()
        try await Task.sleep(for: .milliseconds(400))
        log.start = movie.firstFrame ?? Date()
        log.write("first frame")
        for step in plan.steps { await perform(step) }
        try await stream.stopCapture()
        await movie.finish()
    }

    func perform(_ step: Step) async {
        let seconds = step.seconds ?? 0.5
        let point = CGPoint(x: origin.x + (step.x ?? 0), y: origin.y + (step.y ?? 0))
        Log.shared.write("step \(step.do) \(step.name ?? "")")
        switch step.do {
        case "wait": try? await Task.sleep(for: .seconds(seconds))
        case "move": await glide(to: point, seconds: seconds)
        case "select":
            // Selects the whole text from its first letter to its last, with the pointer leading the way.
            guard let area = walk(root("TextEdit"), { element, _ in attribute(element, "AXRole") as? String == "AXTextArea" }),
                  let length = (attribute(area, "AXValue") as? String)?.utf16.count, length > 0 else { return Log.shared.write("no text area") }
            if let first = bounds(of: area, at: 0) { await glide(to: CGPoint(x: first.maxX, y: first.midY), seconds: 0.6) }
            var last = CGEvent(source: nil)?.location ?? .zero
            await animate(seconds) { e in
                let end = max(1, Int((Double(length) * e).rounded()))
                var range = CFRange(location: 0, length: end)
                AXUIElementSetAttributeValue(area, "AXSelectedTextRange" as CFString, AXValueCreate(.cfRange, &range)!)
                if let box = bounds(of: area, at: end - 1) {
                    last = CGPoint(x: last.x + (box.minX - last.x) * 0.35, y: last.y + (box.midY - last.y) * 0.35)
                    CGWarpMouseCursorPosition(last)
                }
            }
        case "find":
            for _ in 0..<40 {
                if let element = find(step.name ?? "", app: step.app), let box = frame(element) {
                    Log.shared.write("found \(step.name ?? "") \(NSStringFromRect(box.offsetBy(dx: -origin.x, dy: -origin.y)))")
                    await glide(to: CGPoint(x: box.midX, y: box.midY), seconds: seconds)
                    if step.press == true {
                        try? await Task.sleep(for: .milliseconds(120))
                        let result = AXUIElementPerformAction(element, "AXPress" as CFString)
                        Log.shared.write("press \(step.name ?? "") \(result.rawValue)")
                    }
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
            Log.shared.write("missing \(step.name ?? "")")
        case "windows":
            for window in CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [] {
                guard window["kCGWindowOwnerPID"] as? Int32 == vira?.processIdentifier, let box = window["kCGWindowBounds"] as? [String: Double] else { continue }
                Log.shared.write("window x \((box["X"] ?? 0) - origin.x) y \((box["Y"] ?? 0) - origin.y) w \(box["Width"] ?? 0) h \(box["Height"] ?? 0) alpha \(window["kCGWindowAlpha"] ?? "")")
            }
        case "dump":
            _ = walk(root(step.app)) { element, depth in
                let box = frame(element).map { NSStringFromRect($0.offsetBy(dx: -origin.x, dy: -origin.y)) } ?? ""
                Log.shared.write(String(repeating: "  ", count: depth) + "\(attribute(element, "AXRole") as? String ?? "") \(label(element).prefix(300)) \(box)")
                return false
            }
        default: Log.shared.write("unknown step")
        }
    }

    func root(_ app: String?) -> AXUIElement {
        AXUIElementCreateApplication(app == "TextEdit" ? textEdit?.processIdentifier ?? 0 : vira?.processIdentifier ?? 0)
    }

    func find(_ name: String, app: String?) -> AXUIElement? {
        walk(root(app)) { element, _ in
            guard let role = attribute(element, "AXRole") as? String, role == "AXButton" || role == "AXMenuButton" || role == "AXPopUpButton" else { return false }
            return label(element).contains(name) && (frame(element)?.width ?? 0) > 4
        }
    }

    func bounds(of area: AXUIElement, at index: Int) -> CGRect? {
        var range = CFRange(location: index, length: 1), value: AnyObject?, box = CGRect.zero
        guard AXUIElementCopyParameterizedAttributeValue(area, "AXBoundsForRange" as CFString, AXValueCreate(.cfRange, &range)!, &value) == .success,
              let value, AXValueGetValue(value as! AXValue, .cgRect, &box) else { return nil }
        return box
    }

    func showBackdrop(on screen: NSScreen) {
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        let view = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        let gradient = CAGradientLayer()
        gradient.frame = view.bounds
        gradient.colors = [NSColor(srgbRed: 0.86, green: 0.95, blue: 0.93, alpha: 1).cgColor, NSColor(srgbRed: 0.90, green: 0.92, blue: 0.98, alpha: 1).cgColor]
        gradient.startPoint = CGPoint(x: 0, y: 1)
        gradient.endPoint = CGPoint(x: 1, y: 0)
        view.layer = gradient
        view.wantsLayer = true
        window.contentView = view
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        backdrop = window
    }
}

MainActor.assumeIsolated {
    let path = CommandLine.arguments.last ?? ""
    guard let data = FileManager.default.contents(atPath: path), let plan = try? JSONDecoder().decode(Plan.self, from: data) else {
        print("usage: Recorder plan.json"); exit(1)
    }
    Log.shared.path = plan.log
    try? FileManager.default.removeItem(atPath: plan.log)
    let director = Director(plan: plan)
    NSApplication.shared.delegate = director
    NSApp.setActivationPolicy(.accessory)
    withExtendedLifetime(director) { NSApp.run() }
}
