import AppKit
import ServiceManagement
import SwiftUI
import ViraMatnCore

struct GeneralSettingsTab: View {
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
                        Text(lang == .persian ? "کارت ویرامتن را در هر برنامه‌ای باز می‌کند" : "Opens the ViraMatn card in any app")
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
                            RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                                .fill(uiState.isRecordingHotkey ? ViraColors.brandTint : ViraColors.controlTrack)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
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
                        Button(lang == .persian ? "دادن مجوز" : "Allow") {
                            viewModel.onRequestAccessibility?()
                            viewModel.onOpenAccessibilitySettings?()
                        }
                        .buttonStyle(ViraSecondaryButtonStyle())
                        .fixedSize()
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

                SettingsToggle(
                    title: L10n.showInDockTitle(lang),
                    subtitle: L10n.showInDockSubtitle(lang),
                    isOn: Binding(
                        get: { viewModel.settings.showInDock },
                        set: { newValue in
                            viewModel.settings.showInDock = newValue
                            viewModel.onUpdateDockVisibility?(newValue)
                        }
                    )
                )

                Divider().opacity(0.35)

                SettingsToggle(
                    title: lang == .persian ? "اجرا هنگام روشن شدن مک" : "Launch at Login",
                    subtitle: lang == .persian ? "شروع خودکار ویرامتن در نوار منو" : "Start ViraMatn automatically in menu bar",
                    isOn: $uiState.launchAtLogin
                )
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

                SettingsToggle(
                    title: L10n.autoCheckUpdatesTitle(lang),
                    isOn: Binding(
                        get: { viewModel.settings.automaticallyCheckForUpdates },
                        set: { viewModel.settings.automaticallyCheckForUpdates = $0 }
                    )
                )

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
