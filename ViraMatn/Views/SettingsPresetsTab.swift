import AppKit
import SwiftUI
import ViraMatnCore

struct PresetsSettingsTab: View {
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
                                        RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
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
                .background(RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous).fill(ViraColors.controlTrack))
                .overlay(RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous).strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.75))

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
                                RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                                    .fill(isSelected ? ViraColors.brandTint : ViraColors.controlTrack)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: ViraDesignRadii.button, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? ViraColors.brandBorder : ViraColors.hairlineBorder,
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
        ViraStatusPill(lang == .persian ? "سفارشی" : "Customized", tone: .brand)
    }

    private func promptEditorBox(text: Binding<String>, minHeight: CGFloat) -> some View {
        RTLDiffTextView(
            content: .editable(text, placeholder: ""),
            fontSize: 12.5
        )
        .frame(minHeight: minHeight, maxHeight: minHeight + 48)
        .background(
            RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous)
                .fill(ViraColors.canvasSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous)
                .strokeBorder(ViraColors.hairlineBorder, lineWidth: 0.9)
        )
        .clipShape(RoundedRectangle(cornerRadius: ViraDesignRadii.input, style: .continuous))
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
