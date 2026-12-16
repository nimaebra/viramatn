import AppKit
import ServiceManagement
import SwiftUI
import ViraMatnCore

public struct SettingsView: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: SettingsUIState
    @Namespace private var sidebarNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(viewModel: SessionViewModel) {
        self.viewModel = viewModel
        self.uiState = viewModel.settingsUI
    }

    private var lang: AppLanguage {
        viewModel.settings.appLanguage
    }

    public var body: some View {
        ZStack {
            GlassWindowBackground(material: .windowBackground)

            HStack(spacing: 0) {
                sidebar
                Divider().opacity(0.35)
                detailPane
            }
        }
        .frame(minWidth: 700, idealWidth: 740, minHeight: 540, idealHeight: 580)
        .environment(\.layoutDirection, lang.layoutDirection)
        .onAppear {
            viewModel.refreshAccessibilityStatus()
            uiState.launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                ViraMark(size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L10n.appName(lang))
                        .font(ViraFont.ui(size: 14.5, weight: .bold))
                    Text("v\(UpdateChecker.currentAppVersion())")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.top, 26)
            .padding(.horizontal, 14)

            VStack(spacing: 4) {
                ForEach(SettingsUIState.SettingsTab.allCases) { tab in
                    let isSelected = uiState.selectedTab == tab
                    Button {
                        withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                            uiState.selectedTab = tab
                        }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: tabIcon(tab))
                                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? ViraColors.brandPrimary : Color.secondary)
                                .frame(width: 18)
                            Text(tabTitle(tab))
                                .font(ViraFont.ui(size: 13, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(ViraColors.activeThumb)
                                    .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .strokeBorder(ViraColors.brandPrimary.opacity(0.28), lineWidth: 0.8)
                                    )
                                    .matchedGeometryEffect(id: "settingsSidebarThumb", in: sidebarNS)
                            }
                        }
                        .viraHoverSurface(cornerRadius: 9, hoverFill: isSelected ? Color.clear : Color.primary.opacity(0.05))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            HStack(spacing: 6) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 11))
                    .foregroundStyle(ViraColors.brandPrimary)
                Text(lang == .persian ? "بدون تله‌متری • کلیدها در Keychain" : "Zero telemetry • Keychain")
                    .font(ViraFont.ui(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 16)
        }
        .frame(width: 192)
        .background(VisualEffectBackground(material: .sidebar, blendingMode: .behindWindow))
    }

    // MARK: - Detail Pane

    private var detailPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(tabTitle(uiState.selectedTab))
                        .font(ViraFont.ui(size: 18, weight: .bold))
                    Spacer()
                }
                .padding(.top, 10)

                Group {
                    switch uiState.selectedTab {
                    case .general:
                        GeneralSettingsTab(viewModel: viewModel, uiState: uiState)
                    case .aiProvider:
                        AIProviderSettingsTab(viewModel: viewModel, uiState: uiState)
                    case .normalizer:
                        NormalizerSettingsTab(viewModel: viewModel, uiState: uiState)
                    case .presets:
                        PresetsSettingsTab(viewModel: viewModel, uiState: uiState)
                    }
                }
                .id(uiState.selectedTab)
                .transition(.opacity.combined(with: .offset(y: 4)))
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
        }
        .animation(reduceMotion ? nil : ViraMotion.snappySpring, value: uiState.selectedTab)
    }

    private func tabTitle(_ tab: SettingsUIState.SettingsTab) -> String {
        switch (tab, lang) {
        case (.general, .persian): "عمومی"
        case (.general, .english): "General"
        case (.aiProvider, .persian): "هوش مصنوعی"
        case (.aiProvider, .english): "AI Provider"
        case (.normalizer, .persian): "نگارش فارسی"
        case (.normalizer, .english): "Normalizer"
        case (.presets, .persian): "قالب‌ها"
        case (.presets, .english): "Presets"
        }
    }

    private func tabIcon(_ tab: SettingsUIState.SettingsTab) -> String {
        switch tab {
        case .general: "slider.horizontal.3"
        case .aiProvider: "cpu"
        case .normalizer: "textformat"
        case .presets: "doc.text.magnifyingglass"
        }
    }
}

// MARK: - 1. General Tab

private struct GeneralSettingsTab: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: SettingsUIState
    @Namespace private var langNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    var body: some View {
        VStack(spacing: 14) {
            SettingsCard {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(lang == .persian ? "میان‌بر سراسری" : "Global Hotkey")
                            .font(ViraFont.ui(size: 13.5, weight: .semibold))
                        Text(lang == .persian ? "برای باز کردن پنجرهٔ شناور در هر برنامه" : "Trigger floating editor in any macOS app")
                            .font(ViraFont.ui(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        toggleRecording()
                    } label: {
                        HStack(spacing: 6) {
                            if uiState.isRecordingHotkey {
                                Circle()
                                    .fill(ViraColors.brandPrimary)
                                    .frame(width: 7, height: 7)
                                    .symbolEffect(.pulse, isActive: !reduceMotion)
                            }
                            Text(
                                uiState.isRecordingHotkey
                                    ? (lang == .persian ? "کلیدها را بزنید..." : "Press shortcut...")
                                    : viewModel.settings.hotkey.displayString
                            )
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(uiState.isRecordingHotkey ? ViraColors.brandPrimary.opacity(0.14) : ViraColors.controlTrack)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(
                                    uiState.isRecordingHotkey ? ViraColors.brandPrimary : ViraColors.hairlineBorder,
                                    lineWidth: uiState.isRecordingHotkey ? 1.4 : 0.9
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 8) {
                    Text(lang == .persian ? "پیشنهاد سریع:" : "Presets:")
                        .font(ViraFont.ui(size: 11.5))
                        .foregroundStyle(.secondary)
                    Button("⌥⇧Space") {
                        applyHotkey(.optionShiftSpace)
                    }
                    .buttonStyle(ViraSecondaryButtonStyle())
                    .controlSize(.small)

                    Button("⌘⇧E") {
                        applyHotkey(.commandShiftE)
                    }
                    .buttonStyle(ViraSecondaryButtonStyle())
                    .controlSize(.small)
                }
            }

            SettingsCard {
                Text(lang == .persian ? "دستیار شناور هوشمند (سبک Grammarly)" : "Smart Floating Assistant (Grammarly-Style)")
                    .font(ViraFont.ui(size: 13.5, weight: .semibold))

                Toggle(isOn: Binding(
                    get: { viewModel.settings.showFloatingBadgeWhileTyping },
                    set: { viewModel.settings.showFloatingBadgeWhileTyping = $0 }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang == .persian ? "نمایش نشانگر شناور کنار کادر متن فارسی" : "Show floating badge next to Persian text fields")
                            .font(ViraFont.ui(size: 13, weight: .medium))
                        Text(lang == .persian ? "با نگه داشتن نشانگر موس روی آیکون، پنجره بدون گرفتن فوکوس باز می‌شود؛ با کلیک، پنجره فعال می‌شود" : "Hover the badge to peek without stealing focus; click it to open and interact")
                            .font(ViraFont.ui(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .tint(ViraColors.brandPrimary)

                Divider().opacity(0.3)

                Toggle(isOn: Binding(
                    get: { viewModel.settings.autoOpenOnPersianSelection },
                    set: { viewModel.settings.autoOpenOnPersianSelection = $0 }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang == .persian ? "باز شدن خودکار هنگام انتخاب متن فارسی در کادرهای قابل ویرایش" : "Auto-open when Persian text is selected in an editable field")
                            .font(ViraFont.ui(size: 13, weight: .medium))
                        Text(lang == .persian ? "انتخاب شما حفظ می‌شود و می‌توانید متن را کپی کنید؛ برای کار با پنجره روی آن کلیک کنید یا میان‌بر را بزنید. متن‌های غیرقابل ویرایش وب‌سایت‌ها نادیده گرفته می‌شوند." : "Your selection stays active so you can still copy it; click the panel or press the hotkey to interact. Read-only text on websites is ignored.")
                            .font(ViraFont.ui(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .tint(ViraColors.brandPrimary)
            }

            SettingsCard {
                HStack(spacing: 12) {
                    Image(systemName: viewModel.accessibilityGranted ? "checkmark.shield.fill" : "hand.raised.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(viewModel.accessibilityGranted ? ViraColors.successEmerald : ViraColors.warningAmber)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang == .persian ? "دسترسی Accessibility" : "Accessibility Permission")
                            .font(ViraFont.ui(size: 13.5, weight: .semibold))
                        Text(
                            viewModel.accessibilityGranted
                                ? (lang == .persian ? "فعال است — دریافت و جایگزینی خودکار متن آماده است" : "Granted — automatic capture and replace enabled")
                                : (lang == .persian ? "برای کپی و جایگزینی خودکار متن لازم است" : "Required for automatic capture and replace")
                        )
                        .font(ViraFont.ui(size: 11.5))
                        .foregroundStyle(viewModel.accessibilityGranted ? ViraColors.successEmerald : ViraColors.warningAmber)
                    }

                    Spacer()

                    if !viewModel.accessibilityGranted {
                        HStack(spacing: 6) {
                            Button(lang == .persian ? "بررسی مجدد" : "Recheck") {
                                viewModel.refreshAccessibilityStatus()
                            }
                            .buttonStyle(ViraSecondaryButtonStyle(quiet: true))

                            Button(lang == .persian ? "باز کردن تنظیمات" : "Open Settings") {
                                viewModel.onRequestAccessibility?()
                                viewModel.onOpenAccessibilitySettings?()
                            }
                            .buttonStyle(ViraSecondaryButtonStyle())
                        }
                    }
                }

                if !viewModel.accessibilityGranted {
                    Text(
                        lang == .persian
                            ? "نکته: اگر ViraMatn در لیست Accessibility روشن است ولی هنوز این پیام را می‌بینید، پس از ساخت نسخهٔ جدید، آن را انتخاب کرده با دکمهٔ «−» حذف کنید و دوباره اضافه نمایید."
                            : "Tip: If ViraMatn is already ON after a rebuild, select it in Accessibility, click '−' to remove the stale entry, and re-add ViraMatn.app."
                    )
                    .font(ViraFont.ui(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Divider().opacity(0.35)

                Toggle(isOn: Binding(
                    get: { viewModel.settings.showInDock },
                    set: { newValue in
                        viewModel.settings.showInDock = newValue
                        viewModel.onUpdateDockVisibility?(newValue)
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.showInDockTitle(lang))
                            .font(ViraFont.ui(size: 13, weight: .medium))
                        Text(L10n.showInDockSubtitle(lang))
                            .font(ViraFont.ui(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .tint(ViraColors.brandPrimary)

                Divider().opacity(0.35)

                Toggle(isOn: $uiState.launchAtLogin) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang == .persian ? "اجرا هنگام روشن شدن مک" : "Launch at Login")
                            .font(ViraFont.ui(size: 13, weight: .medium))
                        Text(lang == .persian ? "شروع خودکار ویرامتن در نوار منو" : "Start ViraMatn automatically in menu bar")
                            .font(ViraFont.ui(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .tint(ViraColors.brandPrimary)
                .onChange(of: uiState.launchAtLogin) { _, enabled in
                    do {
                        if enabled {
                            try SMAppService.mainApp.register()
                        } else {
                            try SMAppService.mainApp.unregister()
                        }
                        uiState.launchError = nil
                    } catch {
                        uiState.launchError = error.localizedDescription
                        uiState.launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }

                if let launchError = uiState.launchError {
                    Text(launchError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            SettingsCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang == .persian ? "زبان رابط کاربری" : "Interface Language")
                            .font(ViraFont.ui(size: 13.5, weight: .semibold))
                        Text(lang == .persian ? "چیدمان راست‌به‌چپ یا چپ‌به‌راست" : "RTL Persian or LTR English interface")
                            .font(ViraFont.ui(size: 11.5))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    HStack(spacing: 2) {
                        ForEach(AppLanguage.allCases) { language in
                            let selected = viewModel.settings.appLanguage == language
                            Button {
                                withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                                    viewModel.settings.appLanguage = language
                                }
                            } label: {
                                Text(language.displayName)
                                    .font(ViraFont.ui(size: 12, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background {
                                        if selected {
                                            Capsule()
                                                .fill(ViraColors.activeThumb)
                                                .shadow(color: Color.black.opacity(0.08), radius: 2, x: 0, y: 1)
                                                .matchedGeometryEffect(id: "settingsLangThumb", in: langNS)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(Capsule().fill(ViraColors.controlTrack))
                    .overlay(Capsule().strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.75))
                }
            }

            SettingsCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang == .persian ? "به‌روزرسانی برنامه" : "Software Updates")
                            .font(ViraFont.ui(size: 13.5, weight: .semibold))
                        Text(
                            lang == .persian
                                ? "نسخهٔ فعلی: \(UpdateChecker.currentAppVersion())"
                                : "Current version: \(UpdateChecker.currentAppVersion())"
                        )
                        .font(ViraFont.ui(size: 11.5))
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        Task {
                            _ = await viewModel.checkForUpdates(manual: true)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if case .checking = viewModel.updateStatus {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                            }
                            Text(lang == .persian ? "بررسی اکنون" : "Check Now")
                                .font(ViraFont.ui(size: 12, weight: .semibold))
                        }
                    }
                    .buttonStyle(ViraSecondaryButtonStyle())
                    .disabled(viewModel.updateStatus == .checking)
                }

                Toggle(isOn: Binding(
                    get: { viewModel.settings.automaticallyCheckForUpdates },
                    set: { viewModel.settings.automaticallyCheckForUpdates = $0 }
                )) {
                    Text(L10n.autoCheckUpdatesTitle(lang))
                        .font(ViraFont.ui(size: 13, weight: .medium))
                }
                .toggleStyle(.switch)
                .tint(ViraColors.brandPrimary)

                updateStatusView
            }
        }
        .onAppear {
            viewModel.refreshAccessibilityStatus()
            uiState.accessibilityPollTask?.cancel()
            uiState.accessibilityPollTask = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    viewModel.refreshAccessibilityStatus()
                }
            }
        }
        .onDisappear {
            stopRecording()
            uiState.accessibilityPollTask?.cancel()
            uiState.accessibilityPollTask = nil
        }
    }

    private func applyHotkey(_ binding: HotkeyBinding) {
        stopRecording()
        viewModel.settings.hotkey = binding
        viewModel.onUpdateHotkey?(binding)
    }

    private func toggleRecording() {
        if uiState.isRecordingHotkey {
            stopRecording()
            return
        }
        uiState.isRecordingHotkey = true
        uiState.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                Task { @MainActor in stopRecording() }
                return nil
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            var carbonModifiers: UInt32 = 0
            if flags.contains(.command) { carbonModifiers |= 256 }
            if flags.contains(.shift) { carbonModifiers |= 512 }
            if flags.contains(.option) { carbonModifiers |= 2048 }
            if flags.contains(.control) { carbonModifiers |= 4096 }

            let hasPrimaryModifier = (carbonModifiers & (256 | 2048 | 4096)) != 0
            if hasPrimaryModifier {
                let binding = HotkeyBinding(keyCode: UInt32(event.keyCode), modifiers: carbonModifiers)
                Task { @MainActor in applyHotkey(binding) }
                return nil
            }
            return nil
        }
    }

    private func stopRecording() {
        uiState.isRecordingHotkey = false
        if let monitor = uiState.keyMonitor {
            NSEvent.removeMonitor(monitor)
            uiState.keyMonitor = nil
        }
    }

    @ViewBuilder
    private var updateStatusView: some View {
        switch viewModel.updateStatus {
        case .idle:
            EmptyView()
        case .checking:
            Text(lang == .persian ? "در حال بررسی GitHub Releases..." : "Checking GitHub Releases...")
                .font(ViraFont.ui(size: 11.5))
                .foregroundStyle(.secondary)
        case .upToDate(let current):
            Label(
                lang == .persian ? "به‌روز هستید (\(current))" : "You're up to date (\(current))",
                systemImage: "checkmark.circle.fill"
            )
            .font(ViraFont.ui(size: 11.5, weight: .medium))
            .foregroundStyle(ViraColors.successEmerald)
        case .noReleasesPublished:
            Text(
                lang == .persian
                    ? "هنوز نسخه‌ای در GitHub Releases منتشر نشده است."
                    : "No GitHub Releases published yet."
            )
            .font(ViraFont.ui(size: 11.5))
            .foregroundStyle(.secondary)
        case .updateAvailable(let info):
            HStack(spacing: 8) {
                Label(
                    lang == .persian
                        ? "نسخهٔ \(info.tagName) آمادهٔ دانلود است"
                        : "Version \(info.tagName) is available",
                    systemImage: "sparkles"
                )
                .font(ViraFont.ui(size: 11.5, weight: .semibold))
                .foregroundStyle(ViraColors.brandPrimary)
                Spacer()
                Button(L10n.downloadUpdateAction(lang)) {
                    NSWorkspace.shared.open(info.preferredOpenURL)
                }
                .buttonStyle(ViraPrimaryButtonStyle())
                .controlSize(.small)
            }
        case .error(let msg):
            Text(msg)
                .font(ViraFont.ui(size: 11))
                .foregroundStyle(ViraColors.warningAmber)
        }
    }
}

// MARK: - 2. AI Provider Tab

private struct AIProviderSettingsTab: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: SettingsUIState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lang: AppLanguage { viewModel.settings.appLanguage }
    private var provider: LLMProviderKind { viewModel.settings.selectedProvider }

    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        VStack(spacing: 14) {
            // 2x3 Provider Card Grid
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(LLMProviderKind.allCases) { kind in
                    let isSelected = provider == kind
                    let hasKey = !kind.requiresAPIKey || viewModel.keychain.hasAPIKey(for: kind)
                    Button {
                        withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                            viewModel.settings.selectedProvider = kind
                            loadProviderFields()
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Image(systemName: providerIcon(kind))
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(isSelected ? ViraColors.brandPrimary : Color.secondary)
                                Spacer()
                                if kind == .ollama {
                                    Text(lang == .persian ? "آفلاین" : "Local")
                                        .font(ViraFont.ui(size: 9.5, weight: .semibold))
                                        .foregroundStyle(ViraColors.brandPrimary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(Capsule().fill(ViraColors.brandPrimary.opacity(0.12)))
                                } else if hasKey {
                                    Circle()
                                        .fill(ViraColors.successEmerald)
                                        .frame(width: 6.5, height: 6.5)
                                }
                            }
                            Text(kind.localizedName(for: lang))
                                .font(ViraFont.ui(size: 12, weight: isSelected ? .bold : .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(providerSubtitle(kind))
                                .font(ViraFont.ui(size: 10.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(isSelected ? ViraColors.brandPrimary.opacity(0.10) : ViraColors.cardSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(
                                    isSelected ? ViraColors.brandPrimary.opacity(0.65) : ViraColors.hairlineBorder,
                                    lineWidth: isSelected ? 1.3 : 0.85
                                )
                        )
                        .viraHoverSurface(cornerRadius: 11, hoverFill: isSelected ? Color.clear : Color.primary.opacity(0.04))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Keychain API Key Vault
            if provider != .ollama {
                SettingsCard {
                    HStack {
                        Label(
                            lang == .persian ? "کلید API (ذخیرهٔ امن در Keychain مک)" : "API Key (macOS Keychain)",
                            systemImage: uiState.hasSavedKey ? "lock.shield.fill" : "key.fill"
                        )
                        .font(ViraFont.ui(size: 13, weight: .semibold))
                        .foregroundStyle(uiState.hasSavedKey ? ViraColors.successEmerald : Color.primary)

                        Spacer()

                        if let url = provider.apiKeyHelpURL {
                            Link(
                                lang == .persian ? "دریافت کلید رایگان ↗" : "Get free key ↗",
                                destination: url
                            )
                            .font(ViraFont.ui(size: 11.5, weight: .medium))
                        }
                    }

                    VStack(spacing: 10) {
                        ViraSecureField(
                            uiState.hasSavedKey
                                ? (lang == .persian ? "کلید در Keychain ذخیره شده (برای تغییر وارد کنید)" : "Saved in Keychain (enter to replace)")
                                : (lang == .persian ? "کلید API را وارد کنید یا بچسبانید (⌘V / ⌃V)..." : "Paste API key (⌘V / ⌃V)..."),
                            text: $uiState.apiKeyInput,
                            isRevealed: $uiState.revealAPIKey,
                            showsPasteButton: false,
                            onCommit: {
                                if !uiState.apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    saveAPIKey()
                                }
                            }
                        )

                        HStack(spacing: 8) {
                            Button(lang == .persian ? "ذخیره" : "Save") {
                                saveAPIKey()
                            }
                            .buttonStyle(ViraPrimaryButtonStyle())
                            .disabled(uiState.apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Button {
                                if let clip = NSPasteboard.general.string(forType: .string)?
                                    .trimmingCharacters(in: .whitespacesAndNewlines),
                                   !clip.isEmpty {
                                    uiState.apiKeyInput = clip
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "doc.on.clipboard")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(L10n.pasteAction(lang))
                                        .font(ViraFont.ui(size: 12, weight: .medium))
                                }
                            }
                            .buttonStyle(ViraSecondaryButtonStyle())

                            Spacer()

                            if uiState.hasSavedKey {
                                Button(lang == .persian ? "حذف" : "Clear") {
                                    deleteAPIKey()
                                }
                                .buttonStyle(ViraSecondaryButtonStyle())
                            }
                        }
                    }
                }
            }

            // Endpoint + Model + Test
            SettingsCard {
                if provider.supportsCustomBaseURL {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(lang == .persian ? "نشانی پایه (Base URL)" : "Base URL")
                            .font(ViraFont.ui(size: 12, weight: .semibold))
                        ViraTextField(
                            "https://...",
                            text: Binding(
                                get: {
                                    provider == .ollama
                                        ? viewModel.settings.ollamaBaseURL
                                        : viewModel.settings.customBaseURL
                                },
                                set: { newValue in
                                    if provider == .ollama {
                                        viewModel.settings.ollamaBaseURL = newValue
                                    } else {
                                        viewModel.settings.customBaseURL = newValue
                                    }
                                }
                            ),
                            leadingIcon: "link",
                            isMonospace: true,
                            showsPasteButton: true
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text(lang == .persian ? "مدل انتخابی" : "Model")
                            .font(ViraFont.ui(size: 12.5, weight: .semibold))
                        Spacer()
                        if provider == .ollama {
                            Button(lang == .persian ? "بروزرسانی مدل‌ها" : "Refresh Models") {
                                refreshOllamaModels()
                            }
                            .buttonStyle(ViraSecondaryButtonStyle())
                            .controlSize(.small)
                        }
                    }

                    let modelOptions = availableModels()
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(modelOptions, id: \.self) { model in
                                let selected = viewModel.settings.model(for: provider) == model
                                Button {
                                    viewModel.settings.setModel(model, for: provider)
                                    uiState.customModelInput = model
                                } label: {
                                    HStack(spacing: 4) {
                                        if selected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 9, weight: .bold))
                                        }
                                        Text(model)
                                            .font(ViraFont.mono(size: 11))
                                    }
                                    .foregroundStyle(selected ? ViraColors.brandPrimary : Color.secondary)
                                    .padding(.horizontal, 9.5)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(selected ? ViraColors.brandPrimary.opacity(0.14) : ViraColors.controlTrack))
                                    .overlay(Capsule().strokeBorder(selected ? ViraColors.brandPrimary.opacity(0.45) : ViraColors.hairlineBorder, lineWidth: 0.75))
                                    .viraHoverSurface(cornerRadius: 12, hoverFill: selected ? Color.clear : Color.primary.opacity(0.05))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    ViraTextField(
                        lang == .persian ? "شناسهٔ مدل" : "Model identifier",
                        text: $uiState.customModelInput,
                        leadingIcon: "cpu",
                        isMonospace: true,
                        showsPasteButton: true
                    )
                    .onChange(of: uiState.customModelInput) { _, newValue in
                        viewModel.settings.setModel(newValue, for: provider)
                    }
                }

                Divider().opacity(0.35)

                HStack {
                    Button {
                        runConnectionTest()
                    } label: {
                        HStack(spacing: 6) {
                            if uiState.isTesting {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "bolt.horizontal.circle")
                            }
                            Text(lang == .persian ? "تست اتصال" : "Test Connection")
                                .font(ViraFont.ui(size: 12, weight: .semibold))
                        }
                    }
                    .buttonStyle(ViraSecondaryButtonStyle())
                    .disabled(uiState.isTesting)

                    Spacer()

                    if let status = uiState.testStatusMessage {
                        Text(status)
                            .font(ViraFont.ui(size: 11.5, weight: .medium))
                            .foregroundStyle(uiState.testSucceeded == true ? ViraColors.successEmerald : Color.red)
                            .lineLimit(2)
                    }
                }
            }

            // Fallback Models Chain
            fallbackModelsCard

            // Token Usage & API Guardrails
            guardrailsAndUsageCard
        }
        .onAppear {
            loadProviderFields()
        }
    }

    private var fallbackModelsCard: some View {
        let timeoutOptions: [Double] = [5, 8, 12, 20, 0]
        return SettingsCard {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Label(L10n.fallbackSectionTitle(lang), systemImage: "arrow.triangle.branch")
                        .font(ViraFont.ui(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(L10n.fallbackSectionSubtitle(lang))
                        .font(ViraFont.ui(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 4) {
                    Text(L10n.firstTokenTimeoutTitle(lang))
                        .font(ViraFont.ui(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    ViraDropdownSelect(
                        options: timeoutOptions,
                        selection: Binding(
                            get: {
                                timeoutOptions.contains(viewModel.settings.firstTokenTimeoutSeconds)
                                    ? viewModel.settings.firstTokenTimeoutSeconds
                                    : 8.0
                            },
                            set: { viewModel.settings.firstTokenTimeoutSeconds = $0 }
                        ),
                        leadingIcon: "timer",
                        style: .capsuleCompact
                    ) { sec in
                        if sec <= 0 {
                            return lang == .persian ? "خاموش" : "Off"
                        }
                        return lang == .persian
                            ? "\(L10n.formatNumber(Int(sec), for: lang)) ثانیه"
                            : "\(Int(sec))s"
                    }
                    .frame(minWidth: 94)
                }
            }

            if viewModel.settings.fallbackModels.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Text(
                        lang == .persian
                            ? "هنوز مدل پشتیبانی اضافه نشده است. می‌توانید مدل‌های رایگان دیگری (مثلاً Groq، OpenRouter یا Ollama محلی) اضافه کنید."
                            : "No fallback models added yet. Add backup free-tier providers (e.g., Groq, OpenRouter, or local Ollama)."
                    )
                    .font(ViraFont.ui(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(ViraColors.controlTrack))
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(viewModel.settings.fallbackModels.enumerated()), id: \.element.id) { index, entry in
                        fallbackRow(entry: entry, index: index)
                    }
                }
            }

            HStack {
                Button {
                    addFallbackModel()
                } label: {
                    Label(L10n.addFallbackAction(lang), systemImage: "plus.circle.fill")
                        .font(ViraFont.ui(size: 12, weight: .semibold))
                }
                .buttonStyle(ViraSecondaryButtonStyle())

                Spacer()

                if let msg = uiState.fallbackTestMessage {
                    Text(msg)
                        .font(ViraFont.ui(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private func fallbackRow(entry: FallbackModelEntry, index: Int) -> some View {
        let isReady = viewModel.settings.isProviderConfigured(entry.provider, keychain: viewModel.keychain)
        let presets = fallbackModelChoices(for: entry.provider)

        return VStack(spacing: 7) {
            HStack(spacing: 8) {
                Text("#\(L10n.formatNumber(index + 1, for: lang))")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(ViraColors.brandPrimary)
                    .frame(width: 24)

                ViraDropdownSelect(
                    options: LLMProviderKind.allCases,
                    selection: Binding(
                        get: { entry.provider },
                        set: { newProvider in
                            updateFallback(id: entry.id) { item in
                                item.provider = newProvider
                                item.model = newProvider.defaultModel
                            }
                        }
                    ),
                    badgeDotColor: { kind in
                        if kind == .ollama { return ViraColors.brandPrimary }
                        return viewModel.settings.isProviderConfigured(kind, keychain: viewModel.keychain)
                            ? ViraColors.successEmerald
                            : ViraColors.warningAmber
                    }
                ) { kind in
                    kind.localizedName(for: lang)
                }
                .frame(width: 175)

                ViraTextField(
                    lang == .persian ? "شناسهٔ مدل" : "Model ID",
                    text: Binding(
                        get: { entry.model },
                        set: { newModel in
                            updateFallback(id: entry.id) { $0.model = newModel }
                        }
                    ),
                    isMonospace: true,
                    showsClearButton: false
                )

                FallbackModelPresetsButton(
                    presets: presets,
                    lang: lang
                ) { modelName in
                    updateFallback(id: entry.id) { $0.model = modelName }
                }

                Toggle("", isOn: Binding(
                    get: { entry.isEnabled },
                    set: { enabled in
                        updateFallback(id: entry.id) { $0.isEnabled = enabled }
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(ViraColors.brandPrimary)

                HStack(spacing: 3) {
                    Button {
                        moveFallback(at: index, direction: -1)
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .buttonStyle(ViraIconButtonStyle(size: 22))
                    .disabled(index == 0)

                    Button {
                        moveFallback(at: index, direction: 1)
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .buttonStyle(ViraIconButtonStyle(size: 22))
                    .disabled(index >= viewModel.settings.fallbackModels.count - 1)

                    Button {
                        removeFallback(id: entry.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.red.opacity(0.85))
                    }
                    .buttonStyle(ViraIconButtonStyle(size: 22))
                }
            }

            if !isReady {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(ViraColors.warningAmber)
                    Text(
                        lang == .persian
                            ? "برای \(entry.provider.localizedName(for: lang)) کلید API ذخیره نشده؛ این ردیف هنگام اجرا رد می‌شود."
                            : "No API key saved for \(entry.provider.localizedName(for: lang)); skipped until configured."
                    )
                    .font(ViraFont.ui(size: 10.5))
                    .foregroundStyle(ViraColors.warningAmber)
                    Spacer()
                }
                .padding(.leading, 32)
            }
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ViraColors.controlTrack))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.75))
    }

    private var guardrailsAndUsageCard: some View {
        let snapshot = viewModel.usageTracker.snapshot
        let budget = viewModel.settings.dailyTokenBudget
        let utilization = viewModel.usageTracker.budgetUtilization(budget: budget)
        let budgetOptions: [Int] = [0, 25_000, 50_000, 100_000, 250_000, 500_000]
        let maxCharsOptions: [Int] = [2_000, 4_000, 8_000, 12_000]
        let rpmOptions: [Int] = [6, 12, 20, 30]

        return SettingsCard {
            HStack {
                Label(L10n.guardrailsSectionTitle(lang), systemImage: "shield.lefthalf.filled")
                    .font(ViraFont.ui(size: 13.5, weight: .semibold))
                Spacer()
                Button(lang == .persian ? "صفر کردن آمار امروز" : "Reset Today") {
                    viewModel.usageTracker.resetToday()
                }
                .buttonStyle(ViraSecondaryButtonStyle(quiet: true))
                .controlSize(.small)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(
                        lang == .persian
                            ? "مصرف ابری امروز: \(L10n.formatNumber(snapshot.cloudTotalTokens, for: lang)) توکن"
                            : "Today's Cloud Usage: \(snapshot.cloudTotalTokens) tokens"
                    )
                    .font(ViraFont.ui(size: 12, weight: .semibold))
                    Spacer()
                    if budget > 0 {
                        Text(
                            lang == .persian
                                ? "سقف: \(L10n.formatNumber(budget, for: lang))"
                                : "Cap: \(budget)"
                        )
                        .font(ViraFont.ui(size: 11))
                        .foregroundStyle(.secondary)
                    } else {
                        Text(lang == .persian ? "نامحدود" : "Unlimited")
                            .font(ViraFont.ui(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }

                if budget > 0 {
                    ViraUsageBar(progress: utilization)
                }

                HStack(spacing: 12) {
                    Text(
                        lang == .persian
                            ? "درخواست ابری: \(L10n.formatNumber(snapshot.cloudRequestCount, for: lang))"
                            : "Cloud reqs: \(snapshot.cloudRequestCount)"
                    )
                    Text(
                        lang == .persian
                            ? "ذخیرهٔ کش: \(L10n.formatNumber(snapshot.cacheHits, for: lang))"
                            : "Cache hits: \(snapshot.cacheHits)"
                    )
                    Text(
                        lang == .persian
                            ? "محلی (Ollama): \(L10n.formatNumber(snapshot.localRequestCount, for: lang))"
                            : "Local: \(snapshot.localRequestCount)"
                    )
                    if snapshot.fallbackCount > 0 {
                        Text(
                            lang == .persian
                                ? "پشتیبان: \(L10n.formatNumber(snapshot.fallbackCount, for: lang))"
                                : "Fallbacks: \(snapshot.fallbackCount)"
                        )
                    }
                }
                .font(ViraFont.ui(size: 10.5))
                .foregroundStyle(.secondary)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(ViraColors.controlTrack))

            Toggle(isOn: Binding(
                get: { viewModel.settings.manualAIOnly },
                set: { viewModel.settings.manualAIOnly = $0 }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.manualAIOnlyTitle(lang))
                        .font(ViraFont.ui(size: 13, weight: .medium))
                    Text(L10n.manualAIOnlySubtitle(lang))
                        .font(ViraFont.ui(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .tint(ViraColors.brandPrimary)

            Divider().opacity(0.3)

            HStack {
                Text(lang == .persian ? "سقف توکن روزانه (هشدار نرم)" : "Daily Cloud Token Budget")
                    .font(ViraFont.ui(size: 12.5, weight: .medium))
                Spacer()
                ViraDropdownSelect(
                    options: budgetOptions,
                    selection: Binding(
                        get: { budgetOptions.contains(viewModel.settings.dailyTokenBudget) ? viewModel.settings.dailyTokenBudget : 100_000 },
                        set: { viewModel.settings.dailyTokenBudget = $0 }
                    )
                ) { cap in
                    if cap <= 0 {
                        return lang == .persian ? "بدون محدودیت" : "Unlimited"
                    }
                    let k = cap / 1000
                    return lang == .persian ? "\(L10n.formatNumber(k, for: lang)) هزار توکن" : "\(k)K tokens"
                }
                .frame(width: 165)
            }

            HStack {
                Text(lang == .persian ? "حداکثر طول متن ورودی" : "Max Input Length")
                    .font(ViraFont.ui(size: 12.5, weight: .medium))
                Spacer()
                ViraDropdownSelect(
                    options: maxCharsOptions,
                    selection: Binding(
                        get: { maxCharsOptions.contains(viewModel.settings.maxInputCharacters) ? viewModel.settings.maxInputCharacters : 4_000 },
                        set: { viewModel.settings.maxInputCharacters = $0 }
                    )
                ) { chars in
                    lang == .persian
                        ? "\(L10n.formatNumber(chars, for: lang)) کاراکتر"
                        : "\(chars) chars"
                }
                .frame(width: 165)
            }

            HStack {
                Text(lang == .persian ? "حداکثر درخواست در دقیقه" : "Max Requests / Minute")
                    .font(ViraFont.ui(size: 12.5, weight: .medium))
                Spacer()
                ViraDropdownSelect(
                    options: rpmOptions,
                    selection: Binding(
                        get: { rpmOptions.contains(viewModel.settings.maxRequestsPerMinute) ? viewModel.settings.maxRequestsPerMinute : 12 },
                        set: { viewModel.settings.maxRequestsPerMinute = $0 }
                    )
                ) { rpm in
                    lang == .persian
                        ? "\(L10n.formatNumber(rpm, for: lang)) درخواست/دقیقه"
                        : "\(rpm) req/min"
                }
                .frame(width: 165)
            }
        }
    }

    private func fallbackModelChoices(for kind: LLMProviderKind) -> [String] {
        if kind == .ollama && !uiState.ollamaModels.isEmpty {
            return uiState.ollamaModels
        }
        return kind.recommendedModels
    }

    private func addFallbackModel() {
        let existingProviders = Set([provider] + viewModel.settings.fallbackModels.map(\.provider))
        let nextProvider = LLMProviderKind.allCases.first {
            !existingProviders.contains($0) && viewModel.settings.isProviderConfigured($0, keychain: viewModel.keychain)
        } ?? LLMProviderKind.allCases.first { !existingProviders.contains($0) } ?? .openRouter

        var list = viewModel.settings.fallbackModels
        list.append(FallbackModelEntry(provider: nextProvider, model: nextProvider.defaultModel, isEnabled: true))
        viewModel.settings.fallbackModels = list
    }

    private func updateFallback(id: UUID, mutate: (inout FallbackModelEntry) -> Void) {
        var list = viewModel.settings.fallbackModels
        guard let idx = list.firstIndex(where: { $0.id == id }) else { return }
        mutate(&list[idx])
        viewModel.settings.fallbackModels = list
    }

    private func moveFallback(at index: Int, direction: Int) {
        let target = index + direction
        var list = viewModel.settings.fallbackModels
        guard list.indices.contains(index), list.indices.contains(target) else { return }
        list.swapAt(index, target)
        viewModel.settings.fallbackModels = list
    }

    private func removeFallback(id: UUID) {
        var list = viewModel.settings.fallbackModels
        list.removeAll { $0.id == id }
        viewModel.settings.fallbackModels = list
    }

    private func providerIcon(_ kind: LLMProviderKind) -> String {
        switch kind {
        case .gemini: "sparkles"
        case .groq: "bolt.fill"
        case .openRouter: "arrow.triangle.branch"
        case .deepSeek: "brain"
        case .ollama: "desktopcomputer"
        case .custom: "server.rack"
        }
    }

    private func providerSubtitle(_ kind: LLMProviderKind) -> String {
        switch (kind, lang) {
        case (.gemini, .persian): "رایگان • سریع"
        case (.groq, .persian): "پاسخ‌دهی آنی"
        case (.openRouter, .persian): "مدل‌های :free"
        case (.deepSeek, .persian): "کیفیت و صرفه"
        case (.ollama, .persian): "۱۰۰٪ روی مک شما"
        case (.custom, .persian): "OpenAI-Compatible"
        case (.gemini, .english): "Free tier • Fast"
        case (.groq, .english): "Ultra-fast inference"
        case (.openRouter, .english): "Includes :free models"
        case (.deepSeek, .english): "Cost-effective"
        case (.ollama, .english): "100% local offline"
        case (.custom, .english): "Custom Base URL"
        }
    }

    private func availableModels() -> [String] {
        if provider == .ollama && !uiState.ollamaModels.isEmpty {
            return uiState.ollamaModels
        }
        return provider.recommendedModels
    }

    private func loadProviderFields() {
        uiState.apiKeyInput = ""
        uiState.hasSavedKey = viewModel.keychain.hasAPIKey(for: provider)
        uiState.customModelInput = viewModel.settings.model(for: provider)
        uiState.testStatusMessage = nil
        uiState.testSucceeded = nil
        if provider == .ollama {
            refreshOllamaModels()
        }
    }

    private func saveAPIKey() {
        do {
            try viewModel.keychain.saveAPIKey(uiState.apiKeyInput, for: provider)
            uiState.apiKeyInput = ""
            uiState.hasSavedKey = viewModel.keychain.hasAPIKey(for: provider)
            uiState.testSucceeded = true
            uiState.testStatusMessage = lang == .persian ? "کلید با موفقیت در Keychain ذخیره شد." : "API key saved to Keychain."
        } catch {
            uiState.testSucceeded = false
            uiState.testStatusMessage = error.localizedDescription
        }
    }

    private func deleteAPIKey() {
        do {
            try viewModel.keychain.deleteAPIKey(for: provider)
            uiState.hasSavedKey = false
            uiState.testSucceeded = nil
            uiState.testStatusMessage = lang == .persian ? "کلید حذف شد." : "API key removed."
        } catch {
            uiState.testSucceeded = false
            uiState.testStatusMessage = error.localizedDescription
        }
    }

    private func refreshOllamaModels() {
        let base = viewModel.settings.baseURL(for: .ollama)
        Task {
            do {
                let models = try await viewModel.llmProvider.fetchOllamaModels(baseURL: base)
                uiState.ollamaModels = models
                if let first = models.first, !models.contains(viewModel.settings.model(for: .ollama)) {
                    viewModel.settings.setModel(first, for: .ollama)
                    uiState.customModelInput = first
                }
            } catch {
                uiState.ollamaModels = []
            }
        }
    }

    private func runConnectionTest() {
        uiState.isTesting = true
        uiState.testStatusMessage = nil
        let config = viewModel.settings.currentLLMConfiguration()
        let key = viewModel.keychain.loadAPIKey(for: config.provider)

        Task {
            do {
                let reply = try await viewModel.llmProvider.testConnection(config: config, apiKey: key)
                uiState.isTesting = false
                uiState.testSucceeded = true
                uiState.testStatusMessage = lang == .persian ? "اتصال برقرار است (\(reply))" : "Connected (\(reply))"
            } catch let error as LLMError {
                uiState.isTesting = false
                uiState.testSucceeded = false
                uiState.testStatusMessage = error.localizedMessage(for: lang)
            } catch {
                uiState.isTesting = false
                uiState.testSucceeded = false
                uiState.testStatusMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - 3. Normalizer Tab

private struct NormalizerSettingsTab: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: SettingsUIState

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    var body: some View {
        let livePreview = viewModel.normalizer.normalize(
            uiState.samplePreviewInput,
            options: viewModel.settings.normalizerOptions
        )

        VStack(spacing: 14) {
            SettingsCard {
                Toggle(isOn: Binding(
                    get: { viewModel.settings.normalizerOptions.fixHalfSpace },
                    set: { viewModel.settings.normalizerOptions.fixHalfSpace = $0 }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang == .persian ? "اصلاح نیم‌فاصله (ZWNJ)" : "Fix Half-Space (ZWNJ)")
                            .font(ViraFont.ui(size: 13, weight: .semibold))
                        Text(lang == .persian ? "می‌روم، کتاب‌ها، برنامه‌نویس، ساده‌ترین" : "Prefixes, suffixes, and Persian compounds")
                            .font(ViraFont.ui(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .tint(ViraColors.brandPrimary)

                Divider().opacity(0.3)

                Toggle(isOn: Binding(
                    get: { viewModel.settings.normalizerOptions.normalizeCharacters },
                    set: { viewModel.settings.normalizerOptions.normalizeCharacters = $0 }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang == .persian ? "تبدیل حروف عربی به فارسی" : "Normalize Arabic Characters")
                            .font(ViraFont.ui(size: 13, weight: .semibold))
                        Text(lang == .persian ? "تبدیل ي/ى به ی، ك به ک و حذف کاراکترهای مزاحم" : "Converts ي/ى → ی, ك → ک, strips stray characters")
                            .font(ViraFont.ui(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .tint(ViraColors.brandPrimary)

                Divider().opacity(0.3)

                Toggle(isOn: Binding(
                    get: { viewModel.settings.normalizerOptions.fixPunctuation },
                    set: { viewModel.settings.normalizerOptions.fixPunctuation = $0 }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang == .persian ? "اصلاح علائم نگارشی فارسی" : "Fix Persian Punctuation")
                            .font(ViraFont.ui(size: 13, weight: .semibold))
                        Text(lang == .persian ? "تبدیل «،»، «؛»، «؟»، ««» و تنظیم فاصله‌ها" : "Converts commas, semicolons, question marks & spacing")
                            .font(ViraFont.ui(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.switch)
                .tint(ViraColors.brandPrimary)

                Divider().opacity(0.3)

                HStack {
                    Text(lang == .persian ? "تبدیل هوشمند ارقام (با حفظ URL و کد)" : "Smart Digit Conversion")
                        .font(ViraFont.ui(size: 13, weight: .semibold))
                    Spacer()
                    ViraDropdownSelect(
                        options: DigitConversionMode.allCases,
                        selection: Binding(
                            get: { viewModel.settings.normalizerOptions.digitConversion },
                            set: { viewModel.settings.normalizerOptions.digitConversion = $0 }
                        )
                    ) { mode in
                        L10n.digitModeTitle(mode, lang: lang)
                    }
                    .frame(width: 225)
                }
            }

            // Live Interactive Preview
            SettingsCard {
                HStack {
                    Label(
                        lang == .persian ? "پیش‌نمایش زندهٔ نرمال‌ساز" : "Live Normalizer Preview",
                        systemImage: "eye"
                    )
                    .font(ViraFont.ui(size: 12.5, weight: .semibold))
                    .foregroundStyle(ViraColors.brandPrimary)

                    Spacer()

                    Text(L10n.normalizerBadge(stats: livePreview.stats, lang: lang))
                        .font(ViraFont.ui(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }

                ViraTextField(
                    lang == .persian ? "متن آزمایشی را بنویسید یا بچسبانید..." : "Type or paste sample text...",
                    text: $uiState.samplePreviewInput,
                    leadingIcon: "text.cursor",
                    showsPasteButton: true
                )

                Text(livePreview.normalizedText)
                    .font(ViraFont.ui(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(ViraColors.canvasSurface)
                    )
                    .textSelection(.enabled)
            }

            SettingsCard {
                Text(lang == .persian ? "پیش‌فرض‌های ویرایش هوشمند" : "Default AI Style")
                    .font(ViraFont.ui(size: 13, weight: .semibold))

                HStack {
                    Text(lang == .persian ? "لحن پیش‌فرض" : "Default Tone")
                        .font(ViraFont.ui(size: 12.5, weight: .medium))
                    Spacer()
                    ViraDropdownSelect(
                        options: ToneMode.allCases,
                        selection: Binding(
                            get: { viewModel.settings.defaultTone },
                            set: { viewModel.settings.defaultTone = $0 }
                        )
                    ) { tone in
                        L10n.toneTitle(tone, lang: lang)
                    }
                    .frame(width: 205)
                }

                HStack {
                    Text(lang == .persian ? "ضمیر و سطح خطاب" : "Default Pronoun")
                        .font(ViraFont.ui(size: 12.5, weight: .medium))
                    Spacer()
                    ViraDropdownSelect(
                        options: PronounLevel.allCases,
                        selection: Binding(
                            get: { viewModel.settings.defaultPronoun },
                            set: { viewModel.settings.defaultPronoun = $0 }
                        )
                    ) { pronoun in
                        L10n.pronounTitle(pronoun, lang: lang)
                    }
                    .frame(width: 205)
                }

                HStack {
                    Text(lang == .persian ? "میزان تعارف" : "Default Ta'arof")
                        .font(ViraFont.ui(size: 12.5, weight: .medium))
                    Spacer()
                    ViraDropdownSelect(
                        options: TaarofLevel.allCases,
                        selection: Binding(
                            get: { viewModel.settings.defaultTaarof },
                            set: { viewModel.settings.defaultTaarof = $0 }
                        )
                    ) { taarof in
                        L10n.taarofTitle(taarof, lang: lang)
                    }
                    .frame(width: 205)
                }
            }
        }
    }
}

// MARK: - 4. Presets Tab

private struct PresetsSettingsTab: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: SettingsUIState
    @Namespace private var sectionNS
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var lang: AppLanguage { viewModel.settings.appLanguage }

    private var currentSectionEntries: [PresetEntry] {
        viewModel.presetCatalog.entries(for: uiState.selectedPresetSection)
    }

    private var activeEntry: PresetEntry? {
        if let id = uiState.selectedPresetEntryID,
           let match = currentSectionEntries.first(where: { $0.id == id }) {
            return match
        }
        return currentSectionEntries.first
    }

    var body: some View {
        let isBaseCustomized = viewModel.presetManager.isBasePromptCustomized(in: viewModel.presetCatalog)
        let baseDirty = uiState.basePromptDraft.trimmingCharacters(in: .whitespacesAndNewlines) != viewModel.presetCatalog.baseSystemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(spacing: 14) {
            // Top Override Status & File Controls
            SettingsCard {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 7) {
                            Text(lang == .persian ? "دستورها و قالب‌های هوش مصنوعی (presets.json)" : "AI Prompts & Presets (presets.json)")
                                .font(ViraFont.ui(size: 13.5, weight: .semibold))
                            if viewModel.isUsingUserPresetOverride {
                                customizedBadge
                            }
                        }
                        Text(
                            viewModel.isUsingUserPresetOverride
                                ? (lang == .persian ? "تغییرات شما در presets.json شخصی ذخیره شده‌اند" : "Using your customized overrides in presets.json")
                                : (lang == .persian ? "در حال استفاده از قالب‌های پیش‌فرض داخلی" : "Using bundled default prompts")
                        )
                        .font(ViraFont.ui(size: 11.5))
                        .foregroundStyle(viewModel.isUsingUserPresetOverride ? ViraColors.brandPrimary : Color.secondary)

                        if viewModel.isUserPresetOverrideOutdated {
                            Text(
                                lang == .persian
                                    ? "فایل سفارشی شما قدیمی‌تر از قالب‌های داخلی برنامه است. برای دریافت دستورهای بهبودیافته، «بازنشانی همه» را بزنید."
                                    : "Your custom presets file is older than the built-in presets. Use “Reset All” to get the improved prompts."
                            )
                            .font(ViraFont.ui(size: 11))
                            .foregroundStyle(ViraColors.warningAmber)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer()
                }

                HStack(spacing: 8) {
                    Button {
                        revealPresetsInFinder()
                    } label: {
                        Label(
                            lang == .persian ? "باز کردن در Finder" : "Reveal in Finder",
                            systemImage: "folder"
                        )
                        .font(ViraFont.ui(size: 12, weight: .medium))
                    }
                    .buttonStyle(ViraSecondaryButtonStyle())

                    Button {
                        viewModel.reloadPresets()
                        syncAllDrafts()
                        uiState.presetsStatusNote = lang == .persian ? "قالب‌ها بارگذاری شدند." : "Presets reloaded."
                    } label: {
                        Label(
                            lang == .persian ? "بارگذاری مجدد" : "Reload",
                            systemImage: "arrow.clockwise"
                        )
                        .font(ViraFont.ui(size: 12, weight: .medium))
                    }
                    .buttonStyle(ViraSecondaryButtonStyle())

                    if viewModel.isUsingUserPresetOverride {
                        Button(lang == .persian ? "بازنشانی همه به پیش‌فرض" : "Reset All") {
                            resetAllPresets()
                        }
                        .buttonStyle(ViraSecondaryButtonStyle())
                    }
                }

                if let statusNote = uiState.presetsStatusNote {
                    Text(statusNote)
                        .font(.caption)
                        .foregroundStyle(ViraColors.brandPrimary)
                }
            }

            // Base System Prompt Card
            SettingsCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 7) {
                            Label(
                                lang == .persian ? "دستور پایهٔ سیستم (Base Prompt)" : "Base System Prompt",
                                systemImage: "terminal"
                            )
                            .font(ViraFont.ui(size: 13.5, weight: .semibold))
                            if isBaseCustomized {
                                customizedBadge
                            }
                        }
                        Text(
                            lang == .persian
                                ? "نقش اصلی هوش مصنوعی و قوانین کلی ویرایش فارسی در تمام حالت‌ها"
                                : "Core system instructions sent with every AI refinement request"
                        )
                        .font(ViraFont.ui(size: 11))
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                promptEditorBox(text: $uiState.basePromptDraft, minHeight: 88)

                HStack(spacing: 8) {
                    Button(lang == .persian ? "ذخیرهٔ دستور پایه" : "Save Base Prompt") {
                        saveBasePrompt()
                    }
                    .buttonStyle(ViraPrimaryButtonStyle())
                    .disabled(!baseDirty || uiState.basePromptDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if isBaseCustomized || baseDirty {
                        Button(lang == .persian ? "بازگشت به پیش‌فرض" : "Reset to Default") {
                            resetBasePrompt()
                        }
                        .buttonStyle(ViraSecondaryButtonStyle())
                    }
                    Spacer()
                }
            }

            // Inline Preset Entry Editor Card
            SettingsCard {
                HStack {
                    Text(lang == .persian ? "ویرایشگر دستور لحن‌ها و گزینه‌ها" : "Inline Preset Instruction Editor")
                        .font(ViraFont.ui(size: 13.5, weight: .semibold))
                    Spacer()
                }

                // Section segmented pills
                HStack(spacing: 3) {
                    ForEach(PresetSection.allCases) { section in
                        let selected = uiState.selectedPresetSection == section
                        Button {
                            withAnimation(reduceMotion ? nil : ViraMotion.snappySpring) {
                                uiState.selectedPresetSection = section
                                selectDefaultEntryForCurrentSection()
                            }
                        } label: {
                            Text(sectionTitle(section))
                                .font(ViraFont.ui(size: 11.5, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? Color.primary : Color.secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background {
                                    if selected {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(ViraColors.activeThumb)
                                            .shadow(color: Color.black.opacity(0.08), radius: 2, x: 0, y: 1)
                                            .matchedGeometryEffect(id: "presetSectionThumb", in: sectionNS)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(3)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ViraColors.controlTrack))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.75))

                // Entry selector pills / list
                VStack(spacing: 6) {
                    ForEach(currentSectionEntries) { entry in
                        let isSelected = activeEntry?.id == entry.id
                        let isCustomized = viewModel.presetManager.isEntryCustomized(
                            section: uiState.selectedPresetSection,
                            entryID: entry.id,
                            in: viewModel.presetCatalog
                        )
                        Button {
                            uiState.selectedPresetEntryID = entry.id
                            uiState.entryInstructionDraft = entry.instruction
                        } label: {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(entry.title(for: lang))
                                            .font(ViraFont.ui(size: 12.5, weight: isSelected ? .bold : .semibold))
                                            .foregroundStyle(isSelected ? ViraColors.brandPrimary : Color.primary)
                                        if isCustomized {
                                            customizedBadge
                                        }
                                    }
                                    Text(entry.description(for: lang))
                                        .font(ViraFont.ui(size: 11))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "chevron.forward")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(isSelected ? ViraColors.brandPrimary : Color.secondary.opacity(0.6))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(isSelected ? ViraColors.brandPrimary.opacity(0.10) : ViraColors.controlTrack)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? ViraColors.brandPrimary.opacity(0.45) : ViraColors.hairlineBorder,
                                        lineWidth: isSelected ? 1.1 : 0.75
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if let entry = activeEntry {
                    let isEntryCustomized = viewModel.presetManager.isEntryCustomized(
                        section: uiState.selectedPresetSection,
                        entryID: entry.id,
                        in: viewModel.presetCatalog
                    )
                    let entryDirty = uiState.entryInstructionDraft.trimmingCharacters(in: .whitespacesAndNewlines) != entry.instruction.trimmingCharacters(in: .whitespacesAndNewlines)

                    Divider().opacity(0.3)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(
                                lang == .persian
                                    ? "دستور پرامپت برای «\(entry.title(for: lang))»:"
                                    : "Prompt instruction for “\(entry.title(for: lang))”:"
                            )
                            .font(ViraFont.ui(size: 12, weight: .semibold))
                            Spacer()
                        }

                        promptEditorBox(text: $uiState.entryInstructionDraft, minHeight: 78)

                        HStack(spacing: 8) {
                            Button(lang == .persian ? "ذخیرهٔ دستور" : "Save Instruction") {
                                saveEntryInstruction(entry: entry)
                            }
                            .buttonStyle(ViraPrimaryButtonStyle())
                            .disabled(!entryDirty || uiState.entryInstructionDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            if isEntryCustomized || entryDirty {
                                Button(lang == .persian ? "بازگشت به پیش‌فرض" : "Reset to Default") {
                                    resetEntryInstruction(entry: entry)
                                }
                                .buttonStyle(ViraSecondaryButtonStyle())
                            }
                            Spacer()
                        }
                    }
                }
            }
        }
        .onAppear {
            syncAllDrafts()
        }
    }

    private var customizedBadge: some View {
        Text(lang == .persian ? "سفارشی" : "Customized")
            .font(ViraFont.ui(size: 9.5, weight: .semibold))
            .foregroundStyle(ViraColors.brandPrimary)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(ViraColors.brandPrimary.opacity(0.14)))
            .overlay(Capsule().strokeBorder(ViraColors.brandPrimary.opacity(0.28), lineWidth: 0.7))
    }

    private func promptEditorBox(text: Binding<String>, minHeight: CGFloat) -> some View {
        RTLDiffTextView(
            content: .editable(text, placeholder: ""),
            fontSize: 12.5
        )
        .frame(minHeight: minHeight, maxHeight: minHeight + 48)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(ViraColors.canvasSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.9)
        )
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func sectionTitle(_ section: PresetSection) -> String {
        switch (section, lang) {
        case (.tones, .persian): "لحن‌ها"
        case (.tones, .english): "Tones"
        case (.pronouns, .persian): "سطح خطاب"
        case (.pronouns, .english): "Pronouns"
        case (.taarof, .persian): "تعارف"
        case (.taarof, .english): "Ta'arof"
        case (.modifiers, .persian): "دستورهای سریع"
        case (.modifiers, .english): "Modifiers"
        }
    }

    private func syncAllDrafts() {
        uiState.basePromptDraft = viewModel.presetCatalog.baseSystemPrompt
        if let entry = activeEntry {
            uiState.selectedPresetEntryID = entry.id
            uiState.entryInstructionDraft = entry.instruction
        } else {
            selectDefaultEntryForCurrentSection()
        }
    }

    private func selectDefaultEntryForCurrentSection() {
        let first = viewModel.presetCatalog.entries(for: uiState.selectedPresetSection).first
        uiState.selectedPresetEntryID = first?.id
        uiState.entryInstructionDraft = first?.instruction ?? ""
    }

    private func saveBasePrompt() {
        do {
            try viewModel.saveBaseSystemPrompt(uiState.basePromptDraft)
            syncAllDrafts()
            uiState.presetsStatusNote = lang == .persian ? "دستور پایه ذخیره شد." : "Base prompt saved."
        } catch {
            uiState.presetsStatusNote = error.localizedDescription
        }
    }

    private func resetBasePrompt() {
        do {
            try viewModel.resetBaseSystemPrompt()
            syncAllDrafts()
            uiState.presetsStatusNote = lang == .persian ? "دستور پایه به پیش‌فرض برگشت." : "Base prompt restored to default."
        } catch {
            uiState.presetsStatusNote = error.localizedDescription
        }
    }

    private func saveEntryInstruction(entry: PresetEntry) {
        do {
            try viewModel.savePresetInstruction(
                uiState.entryInstructionDraft,
                section: uiState.selectedPresetSection,
                entryID: entry.id
            )
            syncAllDrafts()
            uiState.presetsStatusNote = lang == .persian ? "دستور ذخیره شد." : "Instruction saved."
        } catch {
            uiState.presetsStatusNote = error.localizedDescription
        }
    }

    private func resetEntryInstruction(entry: PresetEntry) {
        do {
            try viewModel.resetPresetEntry(section: uiState.selectedPresetSection, entryID: entry.id)
            syncAllDrafts()
            uiState.presetsStatusNote = lang == .persian ? "دستور به پیش‌فرض برگشت." : "Instruction restored to default."
        } catch {
            uiState.presetsStatusNote = error.localizedDescription
        }
    }

    private func revealPresetsInFinder() {
        do {
            let url = try viewModel.presetManager.ensureUserOverrideFile()
            viewModel.reloadPresets()
            syncAllDrafts()
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            uiState.presetsStatusNote = error.localizedDescription
        }
    }

    private func resetAllPresets() {
        do {
            try viewModel.presetManager.resetUserOverride()
            viewModel.reloadPresets()
            syncAllDrafts()
            uiState.presetsStatusNote = lang == .persian ? "تمام قالب‌ها به پیش‌فرض برنامه بازگردانده شدند." : "Restored all bundled defaults."
        } catch {
            uiState.presetsStatusNote = error.localizedDescription
        }
    }
}

private struct FallbackModelPresetsButton: View {
    let presets: [String]
    let lang: AppLanguage
    let onSelect: (String) -> Void

    @StateObject private var openState = ViraBoolState()

    var body: some View {
        let isOpen = openState.value
        return Button {
            openState.value.toggle()
        } label: {
            Image(systemName: "list.bullet")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isOpen ? ViraColors.brandPrimary : .secondary)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isOpen ? ViraColors.activeThumb : ViraColors.controlTrack)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(
                            isOpen ? ViraColors.brandPrimary.opacity(0.7) : ViraColors.hairlineBorder,
                            lineWidth: 0.75
                        )
                )
        }
        .buttonStyle(.plain)
        .help(lang == .persian ? "انتخاب مدل پیشنهادی" : "Pick recommended model")
        .popover(isPresented: $openState.value, arrowEdge: .bottom) {
            VStack(spacing: 3) {
                ForEach(presets, id: \.self) { modelName in
                    ViraActionPopoverRow(
                        title: modelName,
                        systemImage: "cpu",
                        isMonospace: true
                    ) {
                        openState.value = false
                        onSelect(modelName)
                    }
                }
            }
            .padding(6)
            .frame(minWidth: 210)
            .environment(\.layoutDirection, lang.layoutDirection)
        }
    }
}
