import Testing
@testable import ViraMatnCore

@Suite("InsertionPolicy Tests")
struct InsertionPolicyTests {
    @Test("Prefers clipboard paste for browsers, Electron apps, and rich editors")
    func prefersClipboardPasteForWebAndRichEditors() {
        let clipboardBundleIDs = [
            "com.google.Chrome",
            "com.google.Chrome.canary",
            "com.apple.Safari",
            "com.apple.SafariTechnologyPreview",
            "org.mozilla.firefox",
            "org.mozilla.firefoxdeveloperedition",
            "company.thebrowser.Browser",
            "com.brave.Browser",
            "com.microsoft.edgemac",
            "com.tinyspeck.slackmacgap",
            "com.microsoft.VSCode",
            "com.microsoft.VSCodeInsiders",
            "com.todesktop.230313mzl4w4u92",
            "com.electron.foo",
            "ru.keepcoder.Telegram",
            "org.telegram.desktop",
            "net.whatsapp.WhatsApp",
            "desktop.WhatsApp",
            "com.apple.Notes",
            "com.apple.mail",
            "com.apple.MobileSMS",
            "notion.id",
            "md.obsidian",
            "com.openai.chat",
            "com.anthropic.claudefordesktop"
        ]

        for bundleID in clipboardBundleIDs {
            #expect(
                InsertionPolicy.shouldPreferClipboardPaste(bundleIdentifier: bundleID),
                "Expected clipboard paste preference for \(bundleID)"
            )
            #expect(
                InsertionPolicy.shouldPreferClipboardPaste(bundleIdentifier: bundleID.uppercased()),
                "Expected case-insensitive clipboard paste preference for \(bundleID)"
            )
        }
    }

    @Test("Allows direct Accessibility writes for standard native apps and nil bundle IDs")
    func allowsDirectAXForNativeApps() {
        #expect(!InsertionPolicy.shouldPreferClipboardPaste(bundleIdentifier: "com.apple.TextEdit"))
        #expect(!InsertionPolicy.shouldPreferClipboardPaste(bundleIdentifier: "com.apple.iWork.Pages"))
        #expect(!InsertionPolicy.shouldPreferClipboardPaste(bundleIdentifier: nil))
        #expect(!InsertionPolicy.shouldPreferClipboardPaste(bundleIdentifier: ""))
    }

    @Test("Whole-field verification requires exact read-back match")
    func verifiesWholeFieldWrite() {
        #expect(InsertionPolicy.didWholeFieldWriteSucceed(expected: "سلام دنیا", readBack: "سلام دنیا"))
        #expect(!InsertionPolicy.didWholeFieldWriteSucceed(expected: "سلام دنیا", readBack: "سلام"))
        #expect(!InsertionPolicy.didWholeFieldWriteSucceed(expected: "سلام دنیا", readBack: nil))
    }

    @Test("Selection verification catches silent Accessibility no-ops")
    func verifiesSelectionWrite() {
        #expect(
            InsertionPolicy.didSelectionWriteSucceed(
                beforeValue: "سلام قدیمی دنیا",
                beforeSelected: "قدیمی",
                replacement: "جدید",
                afterValue: "سلام جدید دنیا"
            )
        )
        #expect(
            InsertionPolicy.didSelectionWriteSucceed(
                beforeValue: "سلام جدید دنیا",
                beforeSelected: "جدید",
                replacement: "جدید",
                afterValue: "سلام جدید دنیا"
            )
        )
        #expect(
            !InsertionPolicy.didSelectionWriteSucceed(
                beforeValue: "سلام قدیمی دنیا",
                beforeSelected: "قدیمی",
                replacement: "جدید",
                afterValue: "سلام قدیمی دنیا"
            )
        )
        #expect(
            !InsertionPolicy.didSelectionWriteSucceed(
                beforeValue: nil,
                beforeSelected: "قدیمی",
                replacement: "جدید",
                afterValue: "سلام جدید دنیا"
            )
        )
        #expect(
            !InsertionPolicy.didSelectionWriteSucceed(
                beforeValue: "سلام قدیمی دنیا",
                beforeSelected: "قدیمی",
                replacement: "جدید",
                afterValue: nil
            )
        )
    }
}
