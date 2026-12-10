import MeowRecording
import MeowAI
import AppKit
import MeowClipboard
import SwiftUI

enum PreferenceSection: String, CaseIterable, Identifiable {
    case general
    case clipboard
    case whiteboard
    case screenshot
    case recording
    case history
    case authenticator
    case systemMonitor
    case keyboard
    case speech
    case health
    case ai
    case fileHosting
    case about

    var id: String {
        rawValue
    }

    var localizedTitle: String {
        switch self {
        case .general: return L10n.prefsSectionGeneral
        case .clipboard: return L10n.prefsSectionClipboard
        case .whiteboard: return L10n.prefsSectionWhiteboard
        case .screenshot: return L10n.prefsSectionScreenshot
        case .recording: return L10n.prefsSectionRecording
        case .history: return L10n.prefsSectionHistory
        case .authenticator: return L10n.prefsSectionAuthenticator
        case .systemMonitor: return L10n.prefsSectionSystemMonitor
        case .keyboard: return L10n.prefsSectionKeyboard
        case .speech: return L10n.prefsSectionSpeech
        case .health: return L10n.prefsSectionHealth
        case .ai: return L10n.prefsSectionAI
        case .fileHosting: return L10n.prefsSectionFileHosting
        case .about: return L10n.prefsSectionAbout
        }
    }

    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .clipboard: return "clipboard"
        case .whiteboard: return "scribble.variable"
        case .screenshot: return "camera.viewfinder"
        case .recording: return "record.circle"
        case .history: return "clock.arrow.circlepath"
        case .authenticator: return AuthenticatorVisuals.symbol
        case .systemMonitor: return "gauge.with.dots.needle.67percent"
        case .keyboard: return "keyboard"
        case .speech: return "waveform"
        case .health: return "figure.mind.and.body"
        case .ai: return "sparkles"
        case .fileHosting: return "externaldrive.badge.icloud"
        case .about: return "info.circle"
        }
    }
}

private enum PreferenceSidebarGroup: Int, CaseIterable, Identifiable {
    case core
    case media
    case intelligence
    case utilities
    case system

    var id: Int { rawValue }

    func sections(includesVoice: Bool) -> [PreferenceSection] {
        switch self {
        case .core:
            return [.general, .clipboard]
        case .media:
            return [.screenshot, .recording, .fileHosting]
        case .intelligence:
            return includesVoice ? [.ai, .speech] : [.ai]
        case .utilities:
            return [.whiteboard, .authenticator, .systemMonitor, .health]
        case .system:
            return [.about]
        }
    }
}

private enum GeneralPreferencePage: String, CaseIterable, Identifiable {
    case basics
    case dock
    case appearance
    case shortcuts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .basics: return L10n.prefsGeneralPageBasics
        case .dock: return L10n.prefsGeneralPageDock
        case .appearance: return L10n.prefsGeneralPageAppearance
        case .shortcuts: return L10n.prefsGeneralPageShortcuts
        }
    }
}

private enum RecordingPreferencePage: String, CaseIterable, Identifiable {
    case recording
    case keystrokes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recording: return L10n.prefsSectionRecording
        case .keystrokes: return L10n.prefsSectionKeyboard
        }
    }
}

@MainActor
final class PreferencesNavigationState: ObservableObject {
    @Published var selectedSection: PreferenceSection = .general
    @Published var preferKeystrokeTab = false
}

struct RecordingHistoryContext {
    let store: RecordingStore
    let onDelete: (RecordingArtifact) -> Void
    let onTrim: (RecordingArtifact) -> Void
}

struct PreferencesView: View {
    @ObservedObject var viewModel: LauncherViewModel
    @ObservedObject var clipboardStore: ClipboardStore
    @ObservedObject var navigation: PreferencesNavigationState
    let getAIChatHistoryStore: @MainActor () -> AIChatHistoryStore
    let getKeystrokeVisualizerService: @MainActor () -> KeystrokeVisualizerService
    let getAuthenticatorService: @MainActor () -> AuthenticatorService
    let getHealthReminderService: @MainActor () -> HealthReminderService
    let getKeepAwakeService: @MainActor () -> KeepAwakeService
    #if MEOW_VOICE
    let getSpeechModelStore: @MainActor () -> SpeechModelStore
    let getSpeechHistoryStore: @MainActor () -> SpeechHistoryStore
    let getSpeechRecognitionService: @MainActor () -> SpeechRecognitionService
    #endif
    let getFileUploadService: @MainActor () -> FileUploadService
    let onOpenMediaHistory: (MediaHistoryTab) -> Void
    @ObservedObject private var lang = LanguageManager.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedGeneralPage = GeneralPreferencePage.basics
    @State private var selectedRecordingPage = RecordingPreferencePage.recording

    private var palette: ThemePalette {
        MeowTheme.palette(theme: viewModel.settings.theme, scheme: colorScheme)
    }

    var body: some View {
        let _ = lang.refreshToken
        HStack(spacing: 0) {
            sidebar
                .frame(width: 204)

            Divider()

            detailPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 800, minHeight: 520)
        .onAppear {
            if navigation.preferKeystrokeTab {
                selectedRecordingPage = .keystrokes
                navigation.preferKeystrokeTab = false
            }
        }
        .onChange(of: navigation.preferKeystrokeTab) { _, shouldSwitch in
            if shouldSwitch {
                selectedRecordingPage = .keystrokes
                navigation.preferKeystrokeTab = false
            }
        }
        .alert(
            L10n.prefsSettingsSaveErrorTitle,
            isPresented: Binding(
                get: { viewModel.settingsPersistenceError != nil },
                set: { isPresented in
                    if !isPresented {
                        viewModel.settingsPersistenceError = nil
                    }
                }
            )
        ) {
            Button(L10n.actionOK) {
                viewModel.settingsPersistenceError = nil
            }
        } message: {
            Text(viewModel.settingsPersistenceError ?? L10n.prefsSettingsSaveErrorMessage)
        }
    }

    private var sidebar: some View {
        ZStack {
            NativeVisualEffectView(
                material: .sidebar,
                blendingMode: .behindWindow,
                state: .followsWindowActiveState
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(PreferenceSidebarGroup.allCases) { group in
                            let sections = group.sections(includesVoice: BuildEdition.includesVoiceFeatures)
                            if !sections.isEmpty {
                                VStack(alignment: .leading, spacing: 2) {
                                    ForEach(sections) { section in
                                        sidebarRow(for: section)
                                    }
                                }

                                if group != .system {
                                    Divider()
                                        .padding(.horizontal, 8)
                                        .opacity(0.5)
                                }
                            }
                        }
                    }
                    .padding(.top, 10)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 12)
                }
                .mask(
                    VStack(spacing: 0) {
                        LinearGradient(
                            colors: [.clear, .black],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 12)
                        Color.black
                    }
                )

                Divider()
                    .opacity(0.6)

                Button {
                    onOpenMediaHistory(.screenshots)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(palette.preferencesAccent)
                            .frame(width: 18)
                        Text(L10n.prefsSectionHistory)
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.forward.square")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 8)
                .padding(.vertical, 8)
            }
        }
    }

    private func sidebarRow(for section: PreferenceSection) -> some View {
        let isSelected = navigation.selectedSection == section
        return Button {
            withAnimation(.snappy(duration: 0.18)) {
                navigation.selectedSection = section
            }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: section.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.preferencesAccent : Color.secondary)
                    .frame(width: 18)
                Text(section.localizedTitle)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.82))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                isSelected
                    ? palette.preferencesPanelBackground
                    : Color.clear,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isSelected ? palette.preferencesPanelStroke : Color.clear, lineWidth: 0.75)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var detailPane: some View {
        ZStack {
            NativeVisualEffectView(
                material: .underWindowBackground,
                blendingMode: .behindWindow,
                state: .followsWindowActiveState
            )
            .ignoresSafeArea()

            LinearGradient(
                colors: palette.glassTintGradient,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: navigation.selectedSection.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.preferencesAccent)
                    Text(navigation.selectedSection.localizedTitle)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)

                Divider()
                    .opacity(0.6)

                ScrollView {
                    VStack(spacing: 12) {
                        activeSectionView
                    }
                    .padding(18)
                }
            }
        }
    }

    @ViewBuilder
    private var activeSectionView: some View {
        switch navigation.selectedSection {
        case .general:
            generalPreferencesSection
        case .clipboard:
            ClipboardPreferencesView(
                settings: Binding(
                    get: { viewModel.settings },
                    set: { viewModel.settings = $0 }
                ),
                store: clipboardStore,
                theme: viewModel.settings.theme
            )
        case .whiteboard:
            WhiteboardPreferencesView(
                theme: viewModel.settings.theme,
                hotkeyRegistrationError: viewModel.whiteboardHotkeyRegistrationError,
                settings: Binding(
                    get: { viewModel.settings.whiteboard },
                    set: { viewModel.settings.whiteboard = $0 }
                )
            )
        case .authenticator:
            AuthenticatorPreferencesView(
                theme: viewModel.settings.theme,
                service: getAuthenticatorService(),
                enabled: animatedBinding(for: \.authenticatorEnabled),
                iCloudSyncEnabled: Binding(
                    get: { viewModel.settings.authenticatorICloudSyncEnabled },
                    set: { viewModel.settings.authenticatorICloudSyncEnabled = $0 }
                )
            )
        case .systemMonitor:
            SystemMonitorPreferencesView(
                theme: viewModel.settings.theme,
                settings: Binding(
                    get: { viewModel.settings.systemMonitor },
                    set: { viewModel.settings.systemMonitor = $0 }
                )
            )
        case .screenshot:
            VStack(spacing: 12) {
                ScreenshotPreferencesView(
                    theme: viewModel.settings.theme,
                    settings: Binding(
                        get: { viewModel.settings.screenshot },
                        set: { viewModel.settings.screenshot = $0 }
                    )
                )
                openHistoryFooterButton(tab: .screenshots)
            }
        case .recording, .keyboard:
            recordingPreferencesSection
        case .history:
            openHistoryFooterButton(tab: .screenshots)
        case .speech:
            #if MEOW_VOICE
            PreferenceSpeechSection(
                theme: viewModel.settings.theme,
                settings: Binding(
                    get: { viewModel.settings.speech },
                    set: { viewModel.settings.speech = $0 }
                ),
                modelStore: getSpeechModelStore(),
                historyStore: getSpeechHistoryStore(),
                recognitionService: getSpeechRecognitionService()
            )
            #else
            EmptyView()
            #endif
        case .health:
            PreferenceHealthReminderSection(
                theme: viewModel.settings.theme,
                service: getHealthReminderService(),
                settings: Binding(
                    get: { viewModel.settings.healthReminder },
                    set: { viewModel.settings.healthReminder = $0 }
                )
            )
        case .fileHosting:
            FileHostingPreferencesView(
                settings: Binding(
                    get: { viewModel.settings.fileHosting },
                    set: { viewModel.settings.fileHosting = $0 }
                ),
                service: getFileUploadService(),
                theme: viewModel.settings.theme
            )
        case .ai:
            PreferenceAISettingsSection(
                theme: viewModel.settings.theme,
                settings: Binding(
                    get: { viewModel.settings.ai },
                    set: { viewModel.settings.ai = $0 }
                ),
                historyStore: getAIChatHistoryStore()
            )
        case .about:
            PreferenceAboutSectionView(theme: viewModel.settings.theme)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
        }
    }

    private func openHistoryFooterButton(tab: MediaHistoryTab) -> some View {
        HStack {
            Spacer()
            Button {
                onOpenMediaHistory(tab)
            } label: {
                Label(L10n.prefsSectionHistory, systemImage: "clock.arrow.circlepath")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private var recordingPreferencesSection: some View {
        VStack(spacing: 12) {
            Picker("", selection: $selectedRecordingPage) {
                ForEach(RecordingPreferencePage.allCases) { page in
                    Text(page.title).tag(page)
                }
            }
            .pickerStyle(.segmented)

            switch selectedRecordingPage {
            case .recording:
                RecordingPreferencesView(
                    theme: viewModel.settings.theme,
                    settings: Binding(
                        get: { viewModel.settings.recording },
                        set: { viewModel.settings.recording = $0 }
                    )
                )
                openHistoryFooterButton(tab: .recordings)
            case .keystrokes:
                PreferenceKeystrokeVisualizerSection(
                    theme: viewModel.settings.theme,
                    visualizerService: getKeystrokeVisualizerService(),
                    enabled: animatedBinding(for: \.keystrokeVisualizerEnabled),
                    showModifierOnly: animatedBinding(for: \.keystrokeVisualizerShowModifierOnly),
                    style: Binding(
                        get: { viewModel.settings.keystrokeVisualizerStyle },
                        set: { viewModel.settings.keystrokeVisualizerStyle = $0 }
                    ),
                    overlayPosition: Binding(
                        get: { viewModel.settings.keystrokeVisualizerOverlayPosition },
                        set: { viewModel.settings.keystrokeVisualizerOverlayPosition = $0 }
                    ),
                    displayDuration: Binding(
                        get: { viewModel.settings.keystrokeVisualizerDisplayDuration },
                        set: { viewModel.settings.keystrokeVisualizerDisplayDuration = $0 }
                    ),
                    customDisplayDuration: Binding(
                        get: { viewModel.settings.keystrokeVisualizerCustomDisplayDuration },
                        set: { viewModel.settings.keystrokeVisualizerCustomDisplayDuration = $0 }
                    ),
                    opacity: Binding(
                        get: { viewModel.settings.keystrokeVisualizerOpacity },
                        set: { viewModel.settings.keystrokeVisualizerOpacity = $0 }
                    ),
                    historyCount: Binding(
                        get: { viewModel.settings.keystrokeVisualizerHistoryCount },
                        set: { viewModel.settings.keystrokeVisualizerHistoryCount = $0 }
                    ),
                    displayMode: Binding(
                        get: { viewModel.settings.keystrokeVisualizerDisplayMode },
                        set: { viewModel.settings.keystrokeVisualizerDisplayMode = $0 }
                    ),
                    overlayPoint: Binding(
                        get: { viewModel.settings.keystrokeVisualizerOverlayPoint },
                        set: { viewModel.settings.keystrokeVisualizerOverlayPoint = $0 }
                    )
                )
            }
        }
        .animation(.snappy(duration: 0.2), value: selectedRecordingPage)
    }

    private var generalPreferencesSection: some View {
        VStack(spacing: 12) {
            Picker("", selection: $selectedGeneralPage) {
                ForEach(GeneralPreferencePage.allCases) { page in
                    Text(page.title).tag(page)
                }
            }
            .pickerStyle(.segmented)

            switch selectedGeneralPage {
            case .basics:
                generalBasicsPage
            case .dock:
                generalDockPage
            case .appearance:
                generalAppearancePage
            case .shortcuts:
                generalShortcutsPage
            }
        }
        .animation(.snappy(duration: 0.2), value: selectedGeneralPage)
    }

    private var generalBasicsPage: some View {
        VStack(alignment: .leading, spacing: 10) {
            preferenceGroupTitle(L10n.prefsGeneralGroupApp)

            PreferenceToggleRow(
                title: L10n.prefsAutoLaunchTitle,
                subtitle: L10n.prefsAutoLaunchSubtitle,
                symbol: "power.circle",
                theme: viewModel.settings.theme,
                isOn: animatedBinding(for: \.autoLaunch)
            )

            PreferenceLanguageRow(
                theme: viewModel.settings.theme,
                language: Binding(
                    get: { viewModel.settings.language },
                    set: { viewModel.settings.language = $0 }
                )
            )

            preferenceGroupTitle(L10n.prefsGeneralGroupKeepAwake)
                .padding(.top, 6)

            KeepAwakePreferencesView(
                theme: viewModel.settings.theme,
                recordingEnabled: viewModel.settings.recording.enabled,
                settings: Binding(
                    get: { viewModel.settings.keepAwake },
                    set: { viewModel.settings.keepAwake = $0 }
                ),
                service: getKeepAwakeService()
            )
        }
    }

    private func preferenceGroupTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }

    private var generalDockPage: some View {
        VStack(spacing: 10) {
            PreferenceDockIconPreview(
                theme: viewModel.settings.theme,
                style: viewModel.settings.dockIconStyle
            )

            PreferenceDockIconStyleRow(
                theme: viewModel.settings.theme,
                style: Binding(
                    get: { viewModel.settings.dockIconStyle },
                    set: { viewModel.settings.dockIconStyle = $0 }
                )
            )

            PreferenceToggleRow(
                title: L10n.prefsDockTitle,
                subtitle: L10n.prefsDockSubtitle,
                symbol: "dock.rectangle",
                theme: viewModel.settings.theme,
                isOn: animatedBinding(for: \.showDockIcon)
            )

            PreferenceToggleRow(
                title: L10n.prefsMenuBarTitle,
                subtitle: L10n.prefsMenuBarSubtitle,
                symbol: "menubar.rectangle",
                theme: viewModel.settings.theme,
                isOn: animatedBinding(for: \.showStatusItem)
            )

            PreferenceDateIconRow(
                theme: viewModel.settings.theme,
                style: Binding(
                    get: { viewModel.settings.dateIconStyle },
                    set: { viewModel.settings.dateIconStyle = $0 }
                )
            )
        }
    }

    private var generalAppearancePage: some View {
        VStack(spacing: 10) {
            PreferenceThemeRow(
                theme: Binding(
                    get: { viewModel.settings.theme },
                    set: { viewModel.settings.theme = $0 }
                )
            )
        }
    }

    private var generalShortcutsPage: some View {
        VStack(spacing: 10) {
            PreferenceHotkeyRecorderRow(
                title: L10n.prefsHotkeyTitle,
                subtitle: L10n.prefsHotkeySubtitle,
                symbol: "keyboard",
                theme: viewModel.settings.theme,
                keyCode: viewModel.settings.hotkeyKeyCode,
                modifiers: viewModel.settings.hotkeyModifiers
            ) { keyCode, modifiers in
                viewModel.updateLauncherHotkey(keyCode: keyCode, modifiers: modifiers)
            }

            PreferenceHotkeyRecorderRow(
                title: L10n.prefsFinderHotkeyTitle,
                subtitle: L10n.prefsFinderHotkeySubtitle,
                symbol: "folder",
                theme: viewModel.settings.theme,
                keyCode: viewModel.settings.finderHotkeyKeyCode,
                modifiers: viewModel.settings.finderHotkeyModifiers
            ) { keyCode, modifiers in
                viewModel.updateFinderHotkey(keyCode: keyCode, modifiers: modifiers)
            }

            if let finderHotkeyRegistrationError = viewModel.finderHotkeyRegistrationError {
                Label(finderHotkeyRegistrationError, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
            }

            PreferenceHotkeyRecorderRow(
                title: L10n.prefsTranslateHotkeyTitle,
                subtitle: L10n.prefsTranslateHotkeySubtitle,
                symbol: "translate",
                theme: viewModel.settings.theme,
                keyCode: viewModel.settings.translateHotkeyKeyCode,
                modifiers: viewModel.settings.translateHotkeyModifiers
            ) { keyCode, modifiers in
                viewModel.updateTranslateHotkey(keyCode: keyCode, modifiers: modifiers)
            }

            PreferenceHotkeyRecorderRow(
                title: L10n.prefsTextActionsHotkeyTitle,
                subtitle: L10n.prefsTextActionsHotkeySubtitle,
                symbol: TextActionsVisuals.symbol,
                theme: viewModel.settings.theme,
                keyCode: viewModel.settings.textActionsHotkeyKeyCode,
                modifiers: viewModel.settings.textActionsHotkeyModifiers
            ) { keyCode, modifiers in
                viewModel.updateTextActionsHotkey(keyCode: keyCode, modifiers: modifiers)
            }
        }
    }

    private func animatedBinding(for keyPath: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: {
                viewModel.settings[keyPath: keyPath]
            },
            set: { newValue in
                withAnimation(.snappy(duration: 0.22, extraBounce: 0.08)) {
                    viewModel.settings[keyPath: keyPath] = newValue
                }
            }
        )
    }
}

private struct PreferenceAboutSectionView: View {
    let theme: AppTheme

    @Environment(\.colorScheme) private var colorScheme

    private var appName: String {
        if let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, !name.isEmpty {
            return name
        }
        #if MEOW_VOICE
        return "Miao"
        #else
        return "Meow"
        #endif
    }

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
    }

    private var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-"
    }

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Group {
                    if let icon = NSImage(named: NSImage.applicationIconName) {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                    } else {
                        Image(systemName: "pawprint.fill")
                            .resizable()
                            .scaledToFit()
                            .padding(14)
                            .foregroundStyle(palette.preferencesAccent)
                            .background(palette.iconChipBackground, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                .frame(width: 68, height: 68)
                .accessibilityHidden(true)

                Text(appName)
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                Text(version == "-"
                     ? L10n.prefsAboutDevelopment
                     : "\(L10n.prefsAboutVersion) \(version) · \(L10n.prefsAboutBuild) \(build)")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)

            Divider()

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 16))
                    .foregroundStyle(palette.preferencesAccent)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.prefsAboutPrivacy)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                    Text(L10n.prefsAboutPrivacySubtitle)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            HStack {
                Text(L10n.prefsAboutRepo)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                Spacer()
                Button(L10n.prefsAboutOpenRepo) {
                    if let url = URL(string: "https://github.com/magalab/meow") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .frame(maxWidth: 540)
        .padding(24)
        .background(palette.surfaceBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(palette.surfaceStroke, lineWidth: 1)
        )
    }
}
