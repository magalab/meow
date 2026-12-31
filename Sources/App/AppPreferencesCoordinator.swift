import MeowRecording
import MeowAI
import AppKit
import MeowClipboard
import SwiftUI

@MainActor
final class AppPreferencesCoordinator {
    struct Dependencies {
        let viewModel: LauncherViewModel
        let clipboardStore: ClipboardStore
        let navigation: PreferencesNavigationState
        let getAIChatHistoryStore: @MainActor () -> AIChatHistoryStore
        let getKeystrokeVisualizerService: @MainActor () -> KeystrokeVisualizerService
        let getAuthenticatorService: @MainActor () -> AuthenticatorService
        let getHealthReminderService: @MainActor () -> HealthReminderService
        let getKeepAwakeService: @MainActor () -> KeepAwakeService
        let getFileUploadService: @MainActor () -> FileUploadService
        let getWebDAVSyncService: @MainActor () -> WebDAVSyncService
        let getRecordingStore: @MainActor () -> RecordingStore
        let makeCaptureHistoryView: @MainActor (AppTheme) -> CaptureHistoryView
        let showRecordingTrimmer: @MainActor (URL) -> Void
        let hideLauncher: @MainActor () -> Void
        #if MEOW_VOICE
        let getSpeechModelStore: @MainActor () -> SpeechModelStore
        let getSpeechHistoryStore: @MainActor () -> SpeechHistoryStore
        let getSpeechRecognitionService: @MainActor () -> SpeechRecognitionService
        #endif
    }

    private let windowCoordinator: AppWindowCoordinator
    private let dependencies: Dependencies

    init(windowCoordinator: AppWindowCoordinator, dependencies: Dependencies) {
        self.windowCoordinator = windowCoordinator
        self.dependencies = dependencies
    }

    func show(section: PreferenceSection? = nil, animated: Bool = true) {
        dependencies.hideLauncher()
        if section == .history {
            showMediaHistory()
            return
        }
        if let section {
            dependencies.navigation.selectedSection = section == .keyboard ? .recording : section
            if section == .keyboard {
                dependencies.navigation.preferKeystrokeTab = true
            }
        }

        windowCoordinator.showPreferences(
            title: L10n.windowPrefsTitle,
            animated: animated,
            makeContent: { [weak self] in
                guard let self else { return NSViewController() }
                let content = makePreferencesView()
                return NSHostingController(
                    rootView: LocalizedRootView { content }
                )
            }
        )
    }

    func showMediaHistory(initialTab: MediaHistoryTab = .screenshots) {
        dependencies.hideLauncher()
        let recordingHistoryContext = RecordingHistoryContext(
            store: dependencies.getRecordingStore(),
            onDelete: { [weak self] artifact in
                self?.dependencies.getRecordingStore().delete(artifact)
            },
            onTrim: { [weak self] artifact in
                self?.dependencies.showRecordingTrimmer(artifact.fileURL)
            }
        )
        let view = MediaHistoryView(
            theme: dependencies.viewModel.settings.theme,
            initialTab: initialTab,
            makeCaptureHistoryView: dependencies.makeCaptureHistoryView,
            recordingHistoryContext: recordingHistoryContext
        )
        windowCoordinator.showMediaHistory(
            contentViewController: NSHostingController(
                rootView: LocalizedRootView { view }
            ),
            title: L10n.prefsSectionHistory
        )
    }

    private func makePreferencesView() -> PreferencesView {
        #if MEOW_VOICE
        return PreferencesView(
            viewModel: dependencies.viewModel,
            clipboardStore: dependencies.clipboardStore,
            navigation: dependencies.navigation,
            getAIChatHistoryStore: dependencies.getAIChatHistoryStore,
            getKeystrokeVisualizerService: dependencies.getKeystrokeVisualizerService,
            getAuthenticatorService: dependencies.getAuthenticatorService,
            getHealthReminderService: dependencies.getHealthReminderService,
            getKeepAwakeService: dependencies.getKeepAwakeService,
            getSpeechModelStore: dependencies.getSpeechModelStore,
            getSpeechHistoryStore: dependencies.getSpeechHistoryStore,
            getSpeechRecognitionService: dependencies.getSpeechRecognitionService,
            getFileUploadService: dependencies.getFileUploadService,
            getWebDAVSyncService: dependencies.getWebDAVSyncService,
            onOpenMediaHistory: { [weak self] tab in
                self?.showMediaHistory(initialTab: tab)
            }
        )
        #else
        return PreferencesView(
            viewModel: dependencies.viewModel,
            clipboardStore: dependencies.clipboardStore,
            navigation: dependencies.navigation,
            getAIChatHistoryStore: dependencies.getAIChatHistoryStore,
            getKeystrokeVisualizerService: dependencies.getKeystrokeVisualizerService,
            getAuthenticatorService: dependencies.getAuthenticatorService,
            getHealthReminderService: dependencies.getHealthReminderService,
            getKeepAwakeService: dependencies.getKeepAwakeService,
            getFileUploadService: dependencies.getFileUploadService,
            getWebDAVSyncService: dependencies.getWebDAVSyncService,
            onOpenMediaHistory: { [weak self] tab in
                self?.showMediaHistory(initialTab: tab)
            }
        )
        #endif
    }
}
