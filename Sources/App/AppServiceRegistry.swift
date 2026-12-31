import MeowRecording
import AppKit
import MeowClipboard
import MeowCapture
import WhiteboardFeature
import MeowLauncher

@MainActor
final class AppServiceRegistry {
    let settingsStore = SettingsStore()
    let dockService = DockService()
    let dockIconService = DockIconService()
    let statusItemService = StatusItemService()
    let discoveryService = AppDiscoveryService()
    let launchHistoryStore = LaunchHistoryStore()
    let autoLaunchService = AutoLaunchService()
    lazy var keystrokeVisualizerService = KeystrokeVisualizerService()
    lazy var whiteboardFeatureController = WhiteboardFeatureController()
    lazy var healthReminderService = HealthReminderService()
    lazy var keepAwakeService = KeepAwakeService()
    let clipboardStore = ClipboardStore()
    lazy var captureOverlayController = CaptureOverlayController()
    lazy var scrollingCaptureHUDController = ScrollingCaptureHUDController()
    lazy var recordingStore = RecordingStore()
    lazy var recordingNotificationService = RecordingNotificationService()
    lazy var cameraOverlayController = CameraOverlayController(
        shapeTooltip: { shape in
            switch shape {
            case .rectangle: return L10n.recordingCameraShapeRectangle
            case .rounded: return L10n.recordingCameraShapeRounded
            case .circle: return L10n.recordingCameraShapeCircle
            }
        },
        makeFailure: { failure in
            switch failure {
            case .permissionDenied: return RecordingError.cameraDenied
            case .unavailable: return RecordingError.cameraUnavailable
            case .invalidConfiguration: return RecordingError.invalidConfiguration
            }
        }
    )
    lazy var screenMagnifierController = ScreenMagnifierController()
    lazy var uploadSuccessHUDController = UploadSuccessHUDController()
    lazy var pinnedImageController = PinnedImageController()
    lazy var imageRecognitionService = ImageRecognitionService()
    lazy var preferencesNavigation = PreferencesNavigationState()
    lazy var translationService = TranslationService()
    lazy var textServiceProvider = TextServiceProvider()

    lazy var screenCaptureService = ScreenCaptureService()
    lazy var recordingContentPickerController = RecordingContentPickerController()
    lazy var webDAVSyncService = WebDAVSyncService()
}
