import AppKit
import ApplicationServices
import SwiftUI
import ViraMatnCore
import ViraMatnUI

@main
@MainActor
final class ViraMatnApplicationDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum ReplaceTarget {
        case none
        case selection(AXUIElement?, NSRunningApplication?)
        case wholeField(AXUIElement, NSRunningApplication?)
    }

    private var statusItem: NSStatusItem?
    private var hotkeyManager: HotkeyManager?
    private var panelController: FloatingPanelController?
    private var badgeController: FloatingBadgeController?
    private var textMonitor: TextContextMonitor?
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var editKeyMonitor: Any?
    private var replaceTarget: ReplaceTarget = .none {
        didSet {
            if case .none = replaceTarget {
                viewModel.hasReplaceTarget = false
            } else {
                viewModel.hasReplaceTarget = true
            }
        }
    }
    private var isReplacingInPlace = false
    private var capturingDraft = false

    private let settings = AppSettings()
    private let keychain = KeychainStore()
    private let normalizer = PersianNormalizer()
    private let presetManager = PresetManager()
    private let pasteboardService = PasteboardCaptureService()
    private lazy var viewModel = SessionViewModel(
        settings: settings,
        keychain: keychain,
        normalizer: normalizer,
        presetManager: presetManager
    )

    static func main() {
        let app = NSApplication.shared
        let delegate = ViraMatnApplicationDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        applyDockVisibility(settings.showInDock)
        installApplicationIconIfNeeded()
        setupMainMenu()
        installEditShortcutFallbackMonitor()
        ViraFontRegistry.registerBundledFontsIfNeeded()

        wireCallbacks()
        panelController = FloatingPanelController(viewModel: viewModel)
        badgeController = FloatingBadgeController()
        textMonitor = TextContextMonitor(
            settings: settings,
            isPopoverOpen: { [weak self] in
                (self?.panelController?.isVisible ?? false) || self?.capturingDraft == true
            }
        )

        wireAutomaticAssistant()
        setupStatusItem()
        setupHotkey()
        textMonitor?.start()

        if !settings.hasCompletedOnboarding {
            showOnboardingWindow()
        } else {
            openMainPopoverFromDock()
        }

        if settings.automaticallyCheckForUpdates {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(4))
                guard let self else { return }
                _ = await self.viewModel.checkForUpdates(manual: false)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let onboardingWindow, onboardingWindow.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            onboardingWindow.makeKeyAndOrderFront(nil)
            return true
        }
        openMainPopoverFromDock()
        return true
    }

    private func openMainPopoverFromDock() {
        badgeController?.hide()
        if let controller = panelController, controller.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            controller.focus()
            return
        }
        replaceTarget = .none
        viewModel.refreshAccessibilityStatus()
        viewModel.startSession(capturedText: nil)
        NSApp.activate(ignoringOtherApps: true)
        panelController?.showCentered()
    }

    // MARK: - Setup

    private func wireCallbacks() {
        viewModel.refreshAccessibilityStatus()

        viewModel.onReplaceInPlace = { [weak self] text in
            guard let self, !self.isReplacingInPlace else { return }
            self.isReplacingInPlace = true
            defer { self.isReplacingInPlace = false }

            let target = self.replaceTarget
            self.panelController?.hide(notifyObserver: false, animated: false)
            self.textMonitor?.pauseBriefly(milliseconds: 1200)
            let outcome: PasteboardCaptureService.ReplaceOutcome
            switch target {
            case .wholeField(let element, let app):
                outcome = await self.pasteboardService.replaceWholeField(element: element, in: app, with: text)
            case .selection(let element, let app):
                outcome = await self.pasteboardService.replaceSelection(element: element, in: app, with: text)
            case .none:
                self.pasteboardService.copyToClipboard(text)
                outcome = .copied
            }
            if outcome == .copied {
                self.viewModel.notice = L10n.copiedInsteadNotice(self.settings.appLanguage)
                self.panelController?.reopen()
            } else if let anchor = self.panelController?.lastAnchor {
                self.badgeController?.showDone(near: anchor, language: self.settings.appLanguage)
            }
            self.textMonitor?.pauseBriefly(milliseconds: 900)
        }

        viewModel.onCopyToClipboard = { [weak self] text in
            self?.pasteboardService.copyToClipboard(text)
        }

        viewModel.onClosePanel = { [weak self] in
            self?.panelController?.hide()
        }

        viewModel.onOpenSettings = { [weak self] in
            self?.badgeController?.hide()
            self?.panelController?.hide(notifyObserver: false)
            self?.showSettingsWindow()
        }

        viewModel.onOpenOnboarding = { [weak self] in
            self?.badgeController?.hide()
            self?.panelController?.hide(notifyObserver: false)
            self?.showOnboardingWindow()
        }

        viewModel.onCheckAccessibility = { [weak self] in
            self?.pasteboardService.isAccessibilityGranted() ?? false
        }

        viewModel.onRequestAccessibility = { [weak self] in
            self?.pasteboardService.requestAccessibilityPermission()
        }

        viewModel.onOpenAccessibilitySettings = { [weak self] in
            self?.pasteboardService.openAccessibilitySettings()
        }

        viewModel.onUpdateHotkey = { [weak self] binding in
            self?.hotkeyManager?.update(binding: binding)
        }

        viewModel.onUpdateDockVisibility = { [weak self] showInDock in
            self?.applyDockVisibility(showInDock)
        }

    }

    private func applyDockVisibility(_ showInDock: Bool) {
        NSApp.setActivationPolicy(showInDock ? .regular : .accessory)
        if showInDock {
            installApplicationIconIfNeeded()
        }
    }

    private func installApplicationIconIfNeeded() {
        if let icnsURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: icnsURL) {
            NSApp.applicationIconImage = icon
            return
        }
        NSApp.applicationIconImage = renderFallbackDockIcon()
    }

    private func renderFallbackDockIcon() -> NSImage {
        let size: CGFloat = 512
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        let fullRect = NSRect(x: 0, y: 0, width: size, height: size)
        let tileRect = fullRect.insetBy(dx: size * 0.088, dy: size * 0.088)
        let path = NSBezierPath(roundedRect: tileRect, xRadius: tileRect.width * 0.225, yRadius: tileRect.width * 0.225)
        let grad = NSGradient(colors: [
            NSColor(calibratedRed: 0.114, green: 0.784, blue: 0.706, alpha: 1.0),
            NSColor(calibratedRed: 0.051, green: 0.580, blue: 0.533, alpha: 1.0),
            NSColor(calibratedRed: 0.047, green: 0.396, blue: 0.369, alpha: 1.0)
        ])
        grad?.draw(in: path, angle: -55)
        NSColor.white.withAlphaComponent(0.28).setStroke()
        path.lineWidth = 5
        path.stroke()

        if let sym = NSImage(systemSymbolName: "text.badge.checkmark", accessibilityDescription: "ViraMatn") {
            let cfg = NSImage.SymbolConfiguration(pointSize: tileRect.width * 0.46, weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
            let configured = sym.withSymbolConfiguration(cfg) ?? sym
            let maxDim = tileRect.width * 0.58
            let scale = min(maxDim / max(configured.size.width, 1), maxDim / max(configured.size.height, 1))
            let drawSize = NSSize(width: configured.size.width * scale, height: configured.size.height * scale)
            let drawRect = NSRect(
                x: tileRect.midX - drawSize.width / 2,
                y: tileRect.midY - drawSize.height / 2,
                width: drawSize.width,
                height: drawSize.height
            )
            configured.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        }
        image.unlockFocus()
        return image
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let lang = settings.appLanguage

        // App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(
            title: L10n.menuSettings(lang),
            action: #selector(handleOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        appMenu.addItem(settingsItem)

        let onboardingItem = NSMenuItem(
            title: L10n.menuOnboarding(lang),
            action: #selector(handleOpenOnboarding),
            keyEquivalent: ""
        )
        onboardingItem.target = self
        appMenu.addItem(onboardingItem)

        let checkUpdatesAppItem = NSMenuItem(
            title: L10n.menuCheckForUpdates(lang),
            action: #selector(handleCheckForUpdates),
            keyEquivalent: ""
        )
        checkUpdatesAppItem.target = self
        appMenu.addItem(checkUpdatesAppItem)

        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: lang == .persian ? "پنهان کردن ویرامتن" : "Hide ViraMatn", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = NSMenuItem(title: lang == .persian ? "پنهان کردن بقیه" : "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)
        appMenu.addItem(withTitle: lang == .persian ? "نمایش همه" : "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: L10n.menuQuit(lang),
            action: #selector(handleQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // Edit Menu (enables standard ⌘C / ⌘V / ⌘X / ⌘A / ⌘Z in all SwiftUI & AppKit fields)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: lang == .persian ? "ویرایش" : "Edit")
        editMenu.addItem(withTitle: lang == .persian ? "واگرد" : "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: lang == .persian ? "ازنو" : "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: lang == .persian ? "برش" : "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: lang == .persian ? "کپی" : "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: lang == .persian ? "چسباندن" : "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: lang == .persian ? "انتخاب همه" : "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Window Menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: lang == .persian ? "پنجره" : "Window")
        windowMenu.addItem(withTitle: lang == .persian ? "کوچک کردن" : "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: lang == .persian ? "بستن" : "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func installEditShortcutFallbackMonitor() {
        if let editKeyMonitor {
            NSEvent.removeMonitor(editKeyMonitor)
            self.editKeyMonitor = nil
        }

        editKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            // Never intercept keys while the user is recording a new global hotkey
            if self.viewModel.settingsUI.isRecordingHotkey {
                return event
            }
            guard let keyWindow = NSApp.keyWindow,
                  keyWindow.firstResponder is NSText else {
                return event
            }

            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            // Support Control+V paste in text inputs for users accustomed to Windows/Linux shortcuts
            if flags == .control && event.keyCode == 9 {
                NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil)
                return nil
            }

            // Physical keyCodes ensure Cmd+V/C/X/A/Z work even when the active keyboard layout is Persian
            if flags == .command {
                switch event.keyCode {
                case 9: // V
                    NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil)
                    return nil
                case 8: // C
                    // With nothing selected in the card, ⌘C copies the whole result instead.
                    if keyWindow is NSPanel, (keyWindow.firstResponder as? NSTextView)?.selectedRange().length == 0 {
                        return event
                    }
                    NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil)
                    return nil
                case 7: // X
                    NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil)
                    return nil
                case 0: // A
                    NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
                    return nil
                case 6: // Z
                    NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
                    return nil
                default:
                    break
                }
            } else if flags == [.command, .shift] && event.keyCode == 6 {
                NSApp.sendAction(Selector(("redo:")), to: nil, from: nil)
                return nil
            }

            return event
        }
    }

    private func wireAutomaticAssistant() {
        panelController?.onDidHide = { [weak self] in
            self?.textMonitor?.suppressCurrentSelection()
        }

        badgeController?.onActivate = { [weak self] badgeAnchor in
            guard let self else { return }
            self.badgeController?.hide()
            if let selection = self.textMonitor?.latestSelectionContext {
                self.openSelection(selection, allowAI: true, presentation: .focused)
            } else if let field = self.textMonitor?.latestTypingContext {
                // A tall field leaves no room around it, so the card opens next to the button.
                let anchor = field.anchorRect.height > 240 ? badgeAnchor : field.anchorRect
                Task { await self.openDraft(field, anchor: anchor) }
            }
        }

        textMonitor?.onPersianTypingFieldUpdated = { [weak self] context in
            self?.updateBadge(for: context, placement: .field)
        }

        textMonitor?.onPersianSelectionChanged = { [weak self] context in
            guard let self else { return }
            if let context, self.settings.selectionBehavior == .openCard {
                guard !(self.panelController?.isVisible ?? false) else { return }
                self.badgeController?.hide()
                self.openSelection(context, allowAI: false, presentation: .passive)
            } else {
                self.updateBadge(for: context, placement: .selection)
            }
        }
    }

    private func updateBadge(for context: ActiveTextContext?, placement: FloatingBadgeController.Placement) {
        guard let context, !(panelController?.isVisible ?? false) else {
            badgeController?.hide()
            return
        }
        let result = normalizer.normalize(context.text, options: settings.normalizerOptions)
        badgeController?.show(
            anchoredTo: context.anchorRect,
            placement: placement,
            fixCount: result.stats.totalFixes,
            language: settings.appLanguage
        )
    }

    private func openSelection(_ context: ActiveTextContext, allowAI: Bool, presentation: PanelPresentation) {
        replaceTarget = .selection(context.focusedElement, context.sourceApp)
        viewModel.startSession(capturedText: AccessibilityText.editorText(for: context), allowAI: allowAI)
        panelController?.show(near: context.anchorRect, presentation: presentation)
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let symbol = NSImage(
                systemSymbolName: "text.badge.checkmark",
                accessibilityDescription: "ViraMatn"
            ) ?? NSImage(systemSymbolName: "character.textbox", accessibilityDescription: "ViraMatn")
            symbol?.isTemplate = true
            button.image = symbol
            button.toolTip = "ویرامتن • ViraMatn"
        }

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.statusItem = item
        rebuildMenu(menu)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu(menu)
    }

    private func rebuildMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        let lang = settings.appLanguage

        if case .updateAvailable(let info) = viewModel.updateStatus {
            let updateTitle = lang == .persian
                ? "✨ نسخهٔ جدید (\(info.tagName)) آماده است"
                : "✨ Update Available (\(info.tagName))"
            let updateItem = NSMenuItem(
                title: updateTitle,
                action: #selector(handleOpenAvailableUpdate),
                keyEquivalent: ""
            )
            updateItem.target = self
            menu.addItem(updateItem)
            menu.addItem(.separator())
        }

        if !pasteboardService.isAccessibilityGranted() {
            let axTitle = lang == .persian
                ? "⚠️ ویرامتن هنوز مجوز ندارد — کلیک برای تنظیم"
                : "⚠️ Permission Needed — Click to Fix"
            let axItem = NSMenuItem(
                title: axTitle,
                action: #selector(handleOpenSettings),
                keyEquivalent: ""
            )
            axItem.target = self
            menu.addItem(axItem)
            menu.addItem(.separator())
        }

        let openItem = NSMenuItem(
            title: "\(L10n.menuOpenPopover(lang))  (\(settings.hotkey.displayString))",
            action: #selector(handleMenuOpenPopover),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(openItem)

        let normClipboardItem = NSMenuItem(
            title: L10n.menuNormalizeClipboard(lang),
            action: #selector(handleNormalizeClipboard),
            keyEquivalent: ""
        )
        normClipboardItem.target = self
        menu.addItem(normClipboardItem)

        let lastResultItem = NSMenuItem(
            title: L10n.menuCopyLastResult(lang),
            action: #selector(handleCopyLastResult),
            keyEquivalent: ""
        )
        lastResultItem.target = self
        lastResultItem.isEnabled = !(viewModel.lastResultText?.isEmpty ?? true)
        menu.addItem(lastResultItem)

        let recentEditsItem = NSMenuItem(title: L10n.menuRecentEdits(lang), action: nil, keyEquivalent: "")
        recentEditsItem.submenu = buildRecentEditsSubmenu(lang: lang)
        menu.addItem(recentEditsItem)

        menu.addItem(.separator())

        let onboardingItem = NSMenuItem(
            title: L10n.menuOnboarding(lang),
            action: #selector(handleOpenOnboarding),
            keyEquivalent: ""
        )
        onboardingItem.target = self
        menu.addItem(onboardingItem)

        let settingsItem = NSMenuItem(
            title: L10n.menuSettings(lang),
            action: #selector(handleOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let checkUpdatesItem = NSMenuItem(
            title: L10n.menuCheckForUpdates(lang),
            action: #selector(handleCheckForUpdates),
            keyEquivalent: ""
        )
        checkUpdatesItem.target = self
        menu.addItem(checkUpdatesItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: L10n.menuQuit(lang),
            action: #selector(handleQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func setupHotkey() {
        hotkeyManager = HotkeyManager(binding: settings.hotkey) { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                await self.triggerPopoverFromHotkey()
            }
        }
    }

    // MARK: - Actions

    private func openDraft(_ context: ActiveTextContext, anchor: NSRect) async {
        guard !capturingDraft else { return }
        capturingDraft = true
        defer { capturingDraft = false }
        let text: String
        if TextCapturePolicy.prefersEditorOrder(bundleIdentifier: context.sourceApp.bundleIdentifier) {
            guard let draft = await pasteboardService.captureDraft(context) else { return }
            text = draft
        } else {
            text = AccessibilityText.editorText(for: context)
        }
        replaceTarget = .wholeField(context.focusedElement, context.sourceApp)
        viewModel.startSession(capturedText: text)
        panelController?.show(near: anchor)
    }

    private func triggerPopoverFromHotkey() async {
        guard !capturingDraft else { return }
        if let controller = panelController, controller.isVisible {
            if controller.isKeyWindow {
                controller.hide()
            } else {
                controller.focus()
            }
            return
        }
        badgeController?.hide()
        viewModel.refreshAccessibilityStatus()
        let capture = await pasteboardService.captureSelectedText()
        if let text = capture.text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            replaceTarget = .selection(capture.focusedElement, capture.sourceApp)
            viewModel.startSession(capturedText: text)
            panelController?.show(near: capture.anchorRect, presentation: .focused)
        } else if let typingCtx = textMonitor?.latestTypingContext {
            await openDraft(typingCtx, anchor: typingCtx.anchorRect)
        } else {
            replaceTarget = .selection(capture.focusedElement, capture.sourceApp)
            viewModel.startSession(capturedText: nil)
            if let app = capture.sourceApp, app != .current, !TextAccess.isAllowed(in: app) {
                viewModel.appWithoutAccess = app.localizedName ?? app.bundleIdentifier
            }
            panelController?.show(near: capture.anchorRect, presentation: .focused)
        }
    }

    @objc private func handleMenuOpenPopover() {
        badgeController?.hide()
        replaceTarget = .none
        viewModel.refreshAccessibilityStatus()
        viewModel.startSession(capturedText: nil)
        panelController?.show(near: nil)
    }

    @objc private func handleNormalizeClipboard() {
        _ = pasteboardService.normalizeClipboard(using: normalizer, options: settings.normalizerOptions)
    }

    private func buildRecentEditsSubmenu(lang: AppLanguage) -> NSMenu {
        let submenu = NSMenu(title: L10n.menuRecentEdits(lang))
        let items = viewModel.editHistory.items
        guard !items.isEmpty else {
            let emptyItem = NSMenuItem(title: L10n.menuNoRecentEdits(lang), action: nil, keyEquivalent: "")
            emptyItem.isEnabled = false
            submenu.addItem(emptyItem)
            return submenu
        }

        for entry in items {
            let title = entry.previewTitle()
            let copyItem = NSMenuItem(
                title: title,
                action: #selector(handleCopyHistoryItem(_:)),
                keyEquivalent: ""
            )
            copyItem.target = self
            copyItem.representedObject = entry.id.uuidString
            submenu.addItem(copyItem)

            let openItem = NSMenuItem(
                title: L10n.menuOpenInViraMatnPrefix(lang) + title,
                action: #selector(handleOpenHistoryItem(_:)),
                keyEquivalent: ""
            )
            openItem.target = self
            openItem.representedObject = entry.id.uuidString
            openItem.isAlternate = true
            openItem.keyEquivalentModifierMask = [.option]
            submenu.addItem(openItem)
        }

        submenu.addItem(.separator())

        let hintItem = NSMenuItem(title: L10n.menuHistoryHint(lang), action: nil, keyEquivalent: "")
        hintItem.isEnabled = false
        submenu.addItem(hintItem)

        let clearItem = NSMenuItem(
            title: L10n.menuClearHistory(lang),
            action: #selector(handleClearHistory),
            keyEquivalent: ""
        )
        clearItem.target = self
        submenu.addItem(clearItem)

        return submenu
    }

    @objc private func handleCopyHistoryItem(_ sender: NSMenuItem) {
        guard let idString = sender.representedObject as? String,
              let id = UUID(uuidString: idString),
              let item = viewModel.editHistory.item(withID: id) else {
            return
        }
        pasteboardService.copyToClipboard(item.revisedText)
    }

    @objc private func handleOpenHistoryItem(_ sender: NSMenuItem) {
        guard let idString = sender.representedObject as? String,
              let id = UUID(uuidString: idString),
              let item = viewModel.editHistory.item(withID: id) else {
            return
        }
        badgeController?.hide()
        replaceTarget = .none
        viewModel.openHistoryItem(item)
        panelController?.show(near: nil)
    }

    @objc private func handleClearHistory() {
        viewModel.editHistory.clear()
    }

    @objc private func handleCopyLastResult() {
        if let last = viewModel.lastResultText, !last.isEmpty {
            pasteboardService.copyToClipboard(last)
        }
    }

    @objc private func handleOpenSettings() {
        showSettingsWindow()
    }

    @objc private func handleOpenOnboarding() {
        showOnboardingWindow()
    }

    @objc private func handleOpenAvailableUpdate() {
        if case .updateAvailable(let info) = viewModel.updateStatus {
            NSWorkspace.shared.open(info.preferredOpenURL)
        }
    }

    @objc private func handleCheckForUpdates() {
        Task { [weak self] in
            guard let self else { return }
            let status = await self.viewModel.checkForUpdates(manual: true)
            self.presentUpdateAlert(for: status)
        }
    }

    private func presentUpdateAlert(for status: UpdateCheckStatus) {
        let lang = settings.appLanguage
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()

        switch status {
        case .updateAvailable(let info):
            alert.alertStyle = .informational
            alert.messageText = L10n.updateAvailableTitle(lang)
            let notesPreview = info.releaseNotes.isEmpty
                ? ""
                : "\n\n" + String(info.releaseNotes.prefix(500))
            alert.informativeText = lang == .persian
                ? "نسخهٔ \(info.tagName) منتشر شده است (نسخهٔ فعلی: \(UpdateChecker.currentAppVersion())).\(notesPreview)"
                : "Version \(info.tagName) is available (current: \(UpdateChecker.currentAppVersion())).\(notesPreview)"
            alert.addButton(withTitle: L10n.downloadUpdateAction(lang))
            alert.addButton(withTitle: lang == .persian ? "بعداً" : "Later")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(info.preferredOpenURL)
            }

        case .upToDate(let current):
            alert.alertStyle = .informational
            alert.messageText = L10n.upToDateTitle(lang)
            alert.informativeText = lang == .persian
                ? "شما از آخرین نسخه (\(current)) استفاده می‌کنید."
                : "ViraMatn \(current) is currently the newest version available."
            alert.addButton(withTitle: lang == .persian ? "تأیید" : "OK")
            alert.runModal()

        case .noReleasesPublished:
            alert.alertStyle = .informational
            alert.messageText = L10n.noReleasesPublishedTitle(lang)
            alert.informativeText = lang == .persian
                ? "هنوز نسخهٔ رسمی در GitHub Releases این مخزن منتشر نشده است (نسخهٔ فعلی: \(UpdateChecker.currentAppVersion()))."
                : "No official GitHub Releases have been published for this repository yet (current: \(UpdateChecker.currentAppVersion()))."
            alert.addButton(withTitle: lang == .persian ? "تأیید" : "OK")
            alert.runModal()

        case .error(let message):
            alert.alertStyle = .warning
            alert.messageText = lang == .persian ? "خطا در بررسی به‌روزرسانی" : "Update Check Failed"
            alert.informativeText = message
            alert.addButton(withTitle: lang == .persian ? "تأیید" : "OK")
            alert.runModal()

        case .idle, .checking:
            break
        }
    }

    @objc private func handleQuit() {
        textMonitor?.stop()
        NSApp.terminate(nil)
    }

    // MARK: - Auxiliary Windows

    private func showSettingsWindow() {
        if let settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            settingsWindow.makeKeyAndOrderFront(nil)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 740, height: 580),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 700, height: 540)
        window.title = L10n.openSettings(settings.appLanguage) + " — " + L10n.appName(settings.appLanguage)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.center()
        window.contentView = NSHostingView(rootView: SettingsView(viewModel: viewModel))
        self.settingsWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func showOnboardingWindow() {
        if let onboardingWindow {
            NSApp.activate(ignoringOtherApps: true)
            onboardingWindow.makeKeyAndOrderFront(nil)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 490),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = L10n.appName(settings.appLanguage)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.center()
        window.contentView = NSHostingView(
            rootView: OnboardingView(viewModel: viewModel) { [weak window] in
                window?.close()
            }
        )
        self.onboardingWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
