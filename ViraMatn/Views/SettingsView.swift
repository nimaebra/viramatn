import AppKit
import ServiceManagement
import SwiftUI
import ViraMatnCore

public struct SettingsView: View {
    @Bindable var viewModel: SessionViewModel
    @Bindable var uiState: SettingsUIState
    @Namespace private var sidebarNS
    @StateObject private var movesDown = ViraBoolState()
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
                .ignoresSafeArea()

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

            VStack(alignment: .leading, spacing: 4) {
                ForEach(SettingsUIState.SettingsTab.basic) { tabButton($0) }

                Text(lang == .persian ? "پیشرفته" : "Advanced")
                    .font(ViraFont.ui(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.top, 12)

                ForEach(SettingsUIState.SettingsTab.advanced) { tabButton($0) }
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
        .background(VisualEffectBackground(material: .sidebar, blendingMode: .behindWindow).ignoresSafeArea())
    }

    private func tabButton(_ tab: SettingsUIState.SettingsTab) -> some View {
        let isSelected = uiState.selectedTab == tab
        return Button {
            let all = SettingsUIState.SettingsTab.allCases
            movesDown.value = (all.firstIndex(of: tab) ?? 0) > (all.firstIndex(of: uiState.selectedTab) ?? 0)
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
                    RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                        .fill(ViraColors.activeThumb)
                        .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                        .overlay(
                            RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                                .strokeBorder(ViraColors.brandBorder, lineWidth: 0.8)
                        )
                        .matchedGeometryEffect(id: "settingsSidebarThumb", in: sidebarNS)
                }
            }
            .viraHoverSurface(cornerRadius: ViraDesignRadii.button, hoverFill: isSelected ? Color.clear : ViraColors.surfaceHover)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
                    case .essentials:
                        EssentialsSettingsTab(viewModel: viewModel, uiState: uiState)
                    case .general:
                        GeneralSettingsTab(viewModel: viewModel, uiState: uiState)
                    case .normalizer:
                        NormalizerSettingsTab(viewModel: viewModel, uiState: uiState)
                    case .usage:
                        UsageSettingsTab(viewModel: viewModel, uiState: uiState)
                    case .presets:
                        PresetsSettingsTab(viewModel: viewModel, uiState: uiState)
                    }
                }
                .id(uiState.selectedTab)
                // New pages come from the side of the list they are on.
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .offset(y: movesDown.value ? 14 : -14)),
                    removal: .opacity
                ))
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
        }
        .animation(reduceMotion ? nil : ViraMotion.snappySpring, value: uiState.selectedTab)
    }

    private func tabTitle(_ tab: SettingsUIState.SettingsTab) -> String {
        switch (tab, lang) {
        case (.essentials, .persian): "اصلی"
        case (.essentials, .english): "Essentials"
        case (.general, .persian): "برنامه"
        case (.general, .english): "App"
        case (.normalizer, .persian): "اصلاحات آفلاین"
        case (.normalizer, .english): "Offline fixes"
        case (.usage, .persian): "مصرف و پشتیبان"
        case (.usage, .english): "Usage and backup"
        case (.presets, .persian): "دستورهای مدل"
        case (.presets, .english): "Model prompts"
        }
    }

    private func tabIcon(_ tab: SettingsUIState.SettingsTab) -> String {
        switch tab {
        case .essentials: "sparkles"
        case .general: "slider.horizontal.3"
        case .normalizer: "textformat"
        case .usage: "gauge.with.dots.needle.33percent"
        case .presets: "doc.text.magnifyingglass"
        }
    }
}

/// A switch with a title and an optional explanation.
struct SettingsToggle: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(ViraFont.ui(size: 13, weight: .medium))
                if let subtitle {
                    Text(subtitle)
                        .font(ViraFont.ui(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .tint(ViraColors.brandPrimary)
    }
}

/// A title on one side and its control on the other.
struct SettingsRow<Control: View>: View {
    let title: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(ViraFont.ui(size: 13, weight: .medium))
            Spacer(minLength: 8)
            control
                .frame(width: 290)
        }
    }
}
