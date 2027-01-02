import AppKit
import ApplicationServices

/// Which apps ViraMatn may read and write in.
///
/// Since macOS 27.3 people can allow chosen apps instead of the whole Mac. `AXIsProcessTrusted`
/// stays false in that case, so each app has to be asked about by its bundle identifier.
enum TextAccess {
    /// Looked up at run time, because older SDKs do not have it and older systems do not offer it.
    private static let targetOption: String? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "kAXTrustedCheckOptionTargetBundleIdentifier") else { return nil }
        return symbol.assumingMemoryBound(to: CFString?.self).pointee as String?
    }()

    static var isAllowedEverywhere: Bool { AXIsProcessTrusted() }

    /// Never asks the person, so it is safe to call while polling.
    static func isAllowed(in app: NSRunningApplication?) -> Bool {
        if isAllowedEverywhere { return true }
        guard let targetOption, let identifier = app?.bundleIdentifier else { return false }
        return AXIsProcessTrustedWithOptions([targetOption: identifier] as CFDictionary)
    }

    /// True when there is at least one open app ViraMatn can work in.
    @MainActor static var isAllowedSomewhere: Bool {
        isAllowedEverywhere || (targetOption != nil && NSWorkspace.shared.runningApplications.contains {
            $0.activationPolicy == .regular && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && isAllowed(in: $0)
        })
    }

    /// Tells macOS that ViraMatn is wanted in this app. macOS 27.3 shows no question for it, but then
    /// lists ViraMatn under "Recently Requested", where it is easy to add.
    static func request(for app: NSRunningApplication?) {
        guard let targetOption, let identifier = app?.bundleIdentifier, !isAllowed(in: app) else { return }
        _ = AXIsProcessTrustedWithOptions([targetOption: identifier, "AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// Access to chosen apps does not cover key presses for the whole Mac, only for those apps.
    static func post(_ event: CGEvent, to app: NSRunningApplication?) {
        if isAllowedEverywhere {
            event.post(tap: .cghidEventTap)
        } else if let app {
            event.postToPid(app.processIdentifier)
        }
    }
}
