import Foundation

public enum InsertionPolicy: Sendable {
    private static let clipboardPreferredBundleIDs: Set<String> = [
        "com.apple.safari",
        "com.apple.safaritechnologypreview",
        "com.apple.mail",
        "com.apple.notes",
        "com.apple.mobilesms",
        "com.tinyspeck.slackmacgap",
        "com.hnc.discord",
        "notion.id",
        "md.obsidian",
        "com.linear",
        "com.figma.desktop",
        "ru.keepcoder.telegram",
        "org.telegram.desktop",
        "net.whatsapp.whatsapp",
        "desktop.whatsapp",
        "com.microsoft.word",
        "com.microsoft.outlook",
        "com.microsoft.teams",
        "com.microsoft.teams2",
        "com.openai.chat",
        "com.anthropic.claudefordesktop",
        "dev.zed.zed",
        "com.exafunction.windsurf",
        "com.kagi.kagimacos",
        "com.sigmaos.sigmaos.macos",
        "com.vivaldi.vivaldi"
    ]

    private static let clipboardPreferredBundlePrefixes: [String] = [
        "com.google.chrome",
        "company.thebrowser.",
        "com.brave.browser",
        "com.microsoft.edgemac",
        "org.mozilla.firefox",
        "app.zen-browser.",
        "com.operasoftware.",
        "com.microsoft.vscode",
        "com.todesktop.",
        "com.electron."
    ]

    public static let webElementAttributes: [String] = [
        "AXDOMIdentifier",
        "AXDOMClassList",
        "AXEditableAncestor",
        "AXHighestEditableAncestor"
    ]

    public static func shouldPreferClipboardPaste(bundleIdentifier: String?) -> Bool {
        guard let raw = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return false
        }
        let lowercased = raw.lowercased()
        if clipboardPreferredBundleIDs.contains(lowercased) {
            return true
        }
        return clipboardPreferredBundlePrefixes.contains { lowercased.hasPrefix($0) }
    }

    public static func didWholeFieldWriteSucceed(expected: String, readBack: String?) -> Bool {
        readBack == expected
    }

    public static func didSelectionWriteSucceed(
        beforeValue: String?,
        beforeSelected: String?,
        replacement: String,
        afterValue: String?
    ) -> Bool {
        if beforeSelected == replacement {
            return true
        }
        guard let beforeValue, let afterValue else {
            return false
        }
        return afterValue != beforeValue && afterValue.contains(replacement)
    }
}
