import MeowRecording
import MeowClipboard
import AppKit
import Foundation
import MeowAI
import MeowLauncher

enum WhiteboardCommand {
    case show
    case toggleEditing
    case importLatestScreenshot
}

@MainActor
final class LauncherViewModel: ObservableObject {
    private let maxSearchResults = 80

    @Published var query: String = "" {
        didSet {
            guard !isResettingForHide else { return }
            refreshResults()
        }
    }

    @Published private(set) var results: [SearchItem] = []
    @Published private(set) var isSearchingClipboard = false
    @Published private(set) var finderHotkeyRegistrationError: String?
    @Published private(set) var whiteboardHotkeyRegistrationError: String?
    @Published private(set) var quickTerminalHotkeyRegistrationError: String?
    @Published private(set) var scratchpadHotkeyRegistrationError: String?
    @Published var settingsPersistenceError: String?
    @Published private(set) var keepAwakeState: KeepAwakeState = .idle
    @Published var settings: AppSettings {
        didSet {
            switch settingsStore.save(settings) {
            case .saved:
                settingsPersistenceError = nil
            case .savedWithoutAPIKey:
                settingsPersistenceError = L10n.prefsSettingsAPIKeySaveErrorMessage
            case .failed:
                settingsPersistenceError = L10n.prefsSettingsSaveErrorMessage
            }
            onSettingsChanged?(settings)
        }
    }

    var onOpenPreferences: (() -> Void)?
    var onSettingsChanged: ((AppSettings) -> Void)?
    var onPasteClipboard: ((ClipboardEntry) -> Void)?
    var onCopyText: ((String) -> Void)?
    var onLaunchApplication: ((AppEntry) -> Void)?
    var onOpenAIChat: ((AIChatInitialInput?) -> Void)?
    var onOpenAuthenticator: (() -> Void)?
    var onHealthCommand: ((HealthReminderCommand) -> Void)?
    var onScreenshotCommand: ((ScreenshotCommand) -> Void)?
    var onRecordingCommand: ((RecordingCommand) -> Void)?
    var onWhiteboardCommand: ((WhiteboardCommand) -> Void)?
    var onToggleQuickTerminal: (() -> Void)?
    var onPickScreenColor: (() -> Void)?
    var onToggleScratchpad: (() -> Void)?
    var onKeepAwakeCommand: (() -> Void)?
    var onPinClipboardImage: ((ImageClipboardContent) -> Void)?
    var onRecognizeClipboardImage: ((ImageClipboardContent) -> Void)?
    var onTranslateClipboardImage: ((ImageClipboardContent) -> Void)?
    var onScanClipboardImageQRCode: ((ImageClipboardContent) -> Void)?
    var onEditClipboardImage: ((ImageClipboardContent) -> Void)?
    var onOpenClipboardImage: ((ImageClipboardContent) -> Void)?
    var onSaveClipboardImage: ((ImageClipboardContent) -> Void)?
    var onSendClipboardImageToWhiteboard: ((ImageClipboardContent) -> Void)?
    var onUploadClipboard: (() -> Void)?

    private let settingsStore: SettingsStore
    private let discoveryService: AppDiscoveryService
    private let launchHistoryStore: LaunchHistoryStore
    private let clipboardStore: ClipboardStore
    private let calculator = CalculatorEvaluator()
    private let devUtilityEvaluator = DevUtilityEvaluator()
    private let fileSearchService = LocalFileSearchService()
    private let currentBundleID = Bundle.main.bundleIdentifier?.lowercased()
    private let discoveryRefreshInterval: TimeInterval = 8

    private var apps: [AppEntry] = []
    private var lastDiscoveryAt: Date?
    private var isResettingForHide = false
    private var clipboardSearchTask: Task<Void, Never>?
    private var fileSearchTask: Task<Void, Never>?
    private var keepAwakeRemainingMinutes: Int?

    private var commands: [CommandEntry] {
        var entries = [
            CommandEntry(
                id: "meow.preferences",
                title: L10n.cmdPreferencesTitle,
                subtitle: L10n.cmdPreferencesSubtitle,
                keywords: ["settings", "preferences", "menu bar", "dock", "auto launch", "toggle",
                           "设置", "偏好设置", "菜单栏", "自动启动"]
            ),
            CommandEntry(
                id: "meow.ai.chat",
                title: L10n.cmdAIChatTitle,
                subtitle: L10n.cmdAIChatSubtitle,
                keywords: ["ai", "chat", "ask", "assistant", "summarize", "rewrite",
                           "人工智能", "聊天", "助手", "总结", "改写"]
            ),
            CommandEntry(
                id: "meow.health.start",
                title: L10n.cmdHealthStartTitle,
                subtitle: L10n.cmdHealthStartSubtitle,
                keywords: ["health", "focus", "timer", "work", "break", "start",
                           "健康", "专注", "计时", "休息", "开始"]
            ),
            CommandEntry(
                id: "meow.health.pause",
                title: L10n.cmdHealthPauseTitle,
                subtitle: L10n.cmdHealthPauseSubtitle,
                keywords: ["health", "pause", "resume", "focus", "timer",
                           "健康", "暂停", "继续", "专注", "计时"]
            ),
            CommandEntry(
                id: "meow.health.break",
                title: L10n.cmdHealthBreakTitle,
                subtitle: L10n.cmdHealthBreakSubtitle,
                keywords: ["health", "break", "rest", "stretch",
                           "健康", "休息", "伸展"]
            ),
            CommandEntry(
                id: "meow.health.skip",
                title: L10n.cmdHealthSkipTitle,
                subtitle: L10n.cmdHealthSkipSubtitle,
                keywords: ["health", "skip", "break", "rest",
                           "健康", "跳过", "休息"]
            ),
            CommandEntry(
                id: "meow.quit",
                title: L10n.cmdQuitTitle,
                subtitle: L10n.cmdQuitSubtitle,
                keywords: ["quit", "exit", "退出"]
            ),
        ]
        if settings.keepAwake.enabled {
            let isRunning = keepAwakeState.isStartingOrActive
            let subtitle: String
            switch keepAwakeState {
            case let .active(session):
                let detail: String
                if session.duration == .indefinite {
                    detail = L10n.keepAwakeDurationIndefinite
                } else {
                    detail = String(
                        format: L10n.keepAwakeRemainingMinutes,
                        keepAwakeRemainingMinutes ?? 0
                    )
                }
                subtitle = L10n.cmdKeepAwakeActiveSubtitle(
                    mode: session.mode.displayName,
                    detail: detail
                )
            case .starting:
                subtitle = L10n.cmdKeepAwakeStartingSubtitle
            case let .unavailable(message):
                subtitle = L10n.cmdKeepAwakeUnavailableSubtitle(message: message)
            case .idle:
                subtitle = L10n.cmdKeepAwakeConfiguredSubtitle(
                    mode: settings.keepAwake.mode.displayName,
                    detail: settings.keepAwake.duration.displayName
                )
            }

            entries.insert(
                CommandEntry(
                    id: "meow.keepAwake",
                    title: isRunning ? L10n.cmdKeepAwakeStopTitle : L10n.cmdKeepAwakeStartTitle,
                    subtitle: subtitle,
                    keywords: ["keep awake", "prevent sleep", "system sleep", "display sleep", "wake",
                               "保持唤醒", "防止睡眠", "系统睡眠", "显示器睡眠", "唤醒"]
                ),
                at: min(2, entries.count)
            )
        }
        if settings.whiteboard.enabled {
            entries.insert(
                contentsOf: [
                    CommandEntry(
                        id: "meow.whiteboard.toggle",
                        title: L10n.cmdWhiteboardToggleTitle,
                        subtitle: L10n.cmdWhiteboardToggleSubtitle,
                        keywords: ["whiteboard", "draw", "canvas", "edit", "白板", "画布", "绘图", "编辑"]
                    ),
                    CommandEntry(
                        id: "meow.whiteboard.show",
                        title: L10n.cmdWhiteboardOpenTitle,
                        subtitle: L10n.cmdWhiteboardOpenSubtitle,
                        keywords: ["whiteboard", "show", "desktop", "白板", "显示", "桌面"]
                    ),
                    CommandEntry(
                        id: "meow.whiteboard.latest",
                        title: L10n.cmdWhiteboardLatestTitle,
                        subtitle: L10n.cmdWhiteboardLatestSubtitle,
                        keywords: ["whiteboard", "screenshot", "image", "白板", "截图", "图片"]
                    ),
                ],
                at: min(2, entries.count)
            )
        }
        entries.insert(
            CommandEntry(
                id: "meow.colorPicker",
                title: L10n.colorPickerTitle,
                subtitle: L10n.colorPickerLauncherSubtitle,
                keywords: ["color", "picker", "eyedropper", "hex", "rgb", "hsl", "swatch",
                           "取色", "取色器", "吸管", "颜色", "色值"]
            ),
            at: min(2, entries.count)
        )
        if settings.scratchpad.enabled {
            entries.insert(
                CommandEntry(
                    id: "meow.scratchpad",
                    title: L10n.scratchpadTitle,
                    subtitle: L10n.scratchpadLauncherSubtitle,
                    keywords: ["scratchpad", "note", "notes", "pad", "editor", "text", "draft", "memo",
                               "草稿", "草稿纸", "便签", "记事本", "编辑器"]
                ),
                at: min(2, entries.count)
            )
        }
        if settings.quickTerminal.enabled {
            entries.insert(
                CommandEntry(
                    id: "meow.quickTerminal",
                    title: L10n.quickTerminalTitle,
                    subtitle: L10n.quickTerminalLauncherSubtitle,
                    keywords: ["terminal", "term", "shell", "zsh", "bash", "cli", "cmd", "quick",
                               "终端", "快捷终端", "命令行"]
                ),
                at: min(2, entries.count)
            )
        }
        if settings.authenticatorEnabled {
            entries.insert(
                CommandEntry(
                    id: "meow.authenticator",
                    title: L10n.cmdAuthenticatorTitle,
                    subtitle: L10n.cmdAuthenticatorSubtitle,
                    keywords: ["totp", "2fa", "otp", "authenticator", "code",
                               "验证码", "两步验证", "动态口令", "认证器", "身份验证器"]
                ),
                at: 2
            )
        }
        if settings.fileHosting.s3.isEnabled {
            entries.insert(
                CommandEntry(
                    id: "meow.upload.clipboard",
                    title: L10n.cmdUploadClipboardTitle,
                    subtitle: L10n.cmdUploadClipboardSubtitle,
                    keywords: ["upload", "file", "image", "clipboard", "上传", "文件", "图片", "剪贴板"]
                ),
                at: min(2, entries.count)
            )
        }
        if settings.screenshot.enabled {
            entries.insert(
                contentsOf: [
                    CommandEntry(
                        id: "meow.screenshot.region",
                        title: L10n.cmdScreenshotRegionTitle,
                        subtitle: L10n.cmdScreenshotRegionSubtitle,
                        keywords: ["screenshot", "capture", "region", "area", "截图", "截屏", "区域截图"]
                    ),
                    CommandEntry(
                        id: "meow.screenshot.scrolling",
                        title: L10n.cmdScreenshotScrollingTitle,
                        subtitle: L10n.cmdScreenshotScrollingSubtitle,
                        keywords: ["screenshot", "capture", "scroll", "long", "page",
                                   "截图", "滚动截图", "长截图", "截长图"]
                    ),
                    CommandEntry(
                        id: "meow.screenshot.window",
                        title: L10n.cmdScreenshotWindowTitle,
                        subtitle: L10n.cmdScreenshotWindowSubtitle,
                        keywords: ["screenshot", "capture", "window", "截图", "截屏", "窗口截图"]
                    ),
                    CommandEntry(
                        id: "meow.screenshot.edit",
                        title: L10n.cmdScreenshotEditTitle,
                        subtitle: L10n.cmdScreenshotEditSubtitle,
                        keywords: ["screenshot", "capture", "edit", "annotate",
                                   "截图", "编辑截图", "标注"]
                    ),
                    CommandEntry(
                        id: "meow.screenshot.display",
                        title: L10n.cmdScreenshotDisplayTitle,
                        subtitle: L10n.cmdScreenshotDisplaySubtitle,
                        keywords: ["screenshot", "capture", "display", "screen", "full screen",
                                   "截图", "截屏", "全屏截图", "显示器"]
                    ),
                    CommandEntry(
                        id: "meow.screenshot.history",
                        title: L10n.cmdScreenshotHistoryTitle,
                        subtitle: L10n.cmdScreenshotHistorySubtitle,
                        keywords: ["screenshot", "capture", "history", "截图", "截图历史"]
                    ),
                    CommandEntry(
                        id: "meow.screenshot.ocr.latest",
                        title: L10n.cmdScreenshotOCRTitle,
                        subtitle: L10n.cmdScreenshotOCRSubtitle,
                        keywords: ["screenshot", "image", "ocr", "recognize", "text",
                                   "截图", "图片", "文字识别", "提取文字"]
                    ),
                    CommandEntry(
                        id: "meow.screenshot.translate.latest",
                        title: L10n.cmdScreenshotTranslateTitle,
                        subtitle: L10n.cmdScreenshotTranslateSubtitle,
                        keywords: ["screenshot", "image", "ocr", "translate",
                                   "截图", "图片", "翻译", "识别翻译"]
                    ),
                    CommandEntry(
                        id: "meow.screenshot.pin.latest",
                        title: L10n.cmdScreenshotPinTitle,
                        subtitle: L10n.cmdScreenshotPinSubtitle,
                        keywords: ["screenshot", "image", "clipboard", "pin", "float",
                                   "截图", "图片", "剪贴板", "贴图", "置顶"]
                    ),
                ],
                at: min(2, entries.count)
            )
        }
        if settings.recording.enabled {
            entries.insert(
                contentsOf: [
                    CommandEntry(
                        id: "meow.recording.display",
                        title: L10n.cmdRecordingDisplayTitle,
                        subtitle: L10n.cmdRecordingDisplaySubtitle,
                        keywords: ["record", "screen", "display", "录屏", "屏幕录制", "显示器"]
                    ),
                    CommandEntry(
                        id: "meow.recording.region",
                        title: L10n.cmdRecordingRegionTitle,
                        subtitle: L10n.cmdRecordingRegionSubtitle,
                        keywords: ["record", "region", "area", "录屏", "区域录制"]
                    ),
                    CommandEntry(
                        id: "meow.recording.window",
                        title: L10n.cmdRecordingWindowTitle,
                        subtitle: L10n.cmdRecordingWindowSubtitle,
                        keywords: ["record", "window", "录屏", "窗口录制"]
                    ),
                    CommandEntry(
                        id: "meow.recording.windows",
                        title: L10n.cmdRecordingWindowsTitle,
                        subtitle: L10n.cmdRecordingWindowsSubtitle,
                        keywords: ["record", "multiple", "windows", "录屏", "多个窗口", "多窗口"]
                    ),
                    CommandEntry(
                        id: "meow.recording.application",
                        title: L10n.cmdRecordingApplicationTitle,
                        subtitle: L10n.cmdRecordingApplicationSubtitle,
                        keywords: ["record", "application", "app", "录屏", "应用录制"]
                    ),
                    CommandEntry(
                        id: "meow.recording.audio",
                        title: L10n.cmdRecordingAudioTitle,
                        subtitle: L10n.cmdRecordingAudioSubtitle,
                        keywords: ["record", "system audio", "sound", "录音", "系统音频"]
                    ),
                    CommandEntry(
                        id: "meow.recording.history",
                        title: L10n.cmdRecordingHistoryTitle,
                        subtitle: L10n.cmdRecordingHistorySubtitle,
                        keywords: ["recording", "history", "video", "录屏历史", "视频"]
                    ),
                    CommandEntry(
                        id: "meow.recording.mobile",
                        title: L10n.cmdRecordingMobileTitle,
                        subtitle: L10n.cmdRecordingMobileSubtitle,
                        keywords: ["record", "iphone", "ipad", "mobile", "录制手机", "移动设备"]
                    ),
                ],
                at: min(2, entries.count)
            )
        }
        return entries
    }

    init(
        settingsStore: SettingsStore,
        discoveryService: AppDiscoveryService,
        launchHistoryStore: LaunchHistoryStore,
        clipboardStore: ClipboardStore
    ) {
        self.settingsStore = settingsStore
        self.discoveryService = discoveryService
        self.launchHistoryStore = launchHistoryStore
        self.clipboardStore = clipboardStore
        settings = settingsStore.load()
    }

    func load() {
        _ = refreshInstalledApps(force: true)
    }

    /// Re-evaluates results with the current language bundle.
    func refresh() {
        refreshResults()
    }

    func updateKeepAwakeState(_ state: KeepAwakeState, remainingMinutes: Int? = nil) {
        let stateChanged = keepAwakeState != state
        let remainingTimeChanged = keepAwakeRemainingMinutes != remainingMinutes
        guard stateChanged || remainingTimeChanged else { return }
        keepAwakeState = state
        keepAwakeRemainingMinutes = remainingMinutes
        refreshResults()
    }

    /// Refreshes installed app discovery; throttled by default to keep launcher opening snappy.
    @discardableResult
    func refreshInstalledApps(force: Bool = false) -> Bool {
        let now = Date()
        if !force,
           let lastDiscoveryAt,
           now.timeIntervalSince(lastDiscoveryAt) < discoveryRefreshInterval
        {
            return false
        }

        lastDiscoveryAt = now
        let discovered = discoveryService.discoverApplications().filter { !isCurrentApp($0) }
        apps = discovered
        refreshResults()
        return true
    }

    /// Resets transient launcher state without triggering another search pass while hiding.
    func resetForHide() {
        clipboardSearchTask?.cancel()
        fileSearchTask?.cancel()
        isResettingForHide = true
        query = ""
        isResettingForHide = false
        results = []
        Task { [fileSearchService] in
            await fileSearchService.clearCache()
        }
    }

    func deleteClipboardItem(_ item: SearchItem) {
        guard settings.clipboardHistoryEnabled else { return }
        guard case let .clipboard(entry) = item else { return }
        clipboardStore.delete(entry)
    }

    func clearClipboardItems() {
        guard settings.clipboardHistoryEnabled else { return }
        clipboardStore.clearAll()
    }

    func toggleClipboardPinned(_ item: SearchItem) {
        guard settings.clipboardHistoryEnabled else { return }
        guard case let .clipboard(entry) = item else { return }
        clipboardStore.togglePinned(entry)
    }

    func copyClipboardItem(_ item: SearchItem) {
        guard settings.clipboardHistoryEnabled else { return }
        guard case let .clipboard(entry) = item else { return }
        clipboardStore.writeToPasteboard(entry)
    }

    func pinClipboardImage(_ item: SearchItem) {
        guard case let .clipboard(entry) = item,
              case let .image(image) = entry.content
        else { return }
        onPinClipboardImage?(image)
    }

    func recognizeClipboardImage(_ item: SearchItem) {
        guard case let .clipboard(entry) = item,
              case let .image(image) = entry.content
        else { return }
        onRecognizeClipboardImage?(image)
    }

    func translateClipboardImage(_ item: SearchItem) {
        guard case let .clipboard(entry) = item,
              case let .image(image) = entry.content
        else { return }
        onTranslateClipboardImage?(image)
    }

    func scanClipboardImageQRCode(_ item: SearchItem) {
        guard case let .clipboard(entry) = item,
              case let .image(image) = entry.content
        else { return }
        onScanClipboardImageQRCode?(image)
    }

    func editClipboardImage(_ item: SearchItem) {
        guard case let .clipboard(entry) = item,
              case let .image(image) = entry.content
        else { return }
        onEditClipboardImage?(image)
    }

    func openClipboardImage(_ item: SearchItem) {
        guard case let .clipboard(entry) = item,
              case let .image(image) = entry.content
        else { return }
        onOpenClipboardImage?(image)
    }

    func saveClipboardImage(_ item: SearchItem) {
        guard case let .clipboard(entry) = item,
              case let .image(image) = entry.content
        else { return }
        onSaveClipboardImage?(image)
    }

    func sendClipboardImageToWhiteboard(_ item: SearchItem) {
        guard settings.whiteboard.enabled,
              case let .clipboard(entry) = item,
              case let .image(image) = entry.content
        else { return }
        onSendClipboardImageToWhiteboard?(image)
    }

    func openAIChat(prompt: String?) {
        guard let prompt else {
            onOpenAIChat?(nil)
            return
        }
        onOpenAIChat?(AIChatInitialInput(text: prompt))
    }

    func openAIChat(prompt: String, imagePath: String) {
        onOpenAIChat?(AIChatInitialInput(text: prompt, imagePath: imagePath))
    }

    func updateKeystrokeOverlayPlacement(position: KeystrokeOverlayPosition, point: KeystrokeOverlayPoint?) {
        var updated = settings
        updated.keystrokeVisualizerOverlayPosition = position
        updated.keystrokeVisualizerOverlayPoint = point
        settings = updated
    }

    func updateLauncherHotkey(keyCode: UInt32, modifiers: UInt32) {
        var updated = settings
        updated.hotkeyKeyCode = keyCode
        updated.hotkeyModifiers = modifiers
        settings = updated
    }

    func updateFinderHotkey(keyCode: UInt32, modifiers: UInt32) {
        var updated = settings
        updated.finderHotkeyKeyCode = keyCode
        updated.finderHotkeyModifiers = modifiers
        settings = updated
    }

    func setWhiteboardHotkeyRegistrationError(_ message: String?) {
        whiteboardHotkeyRegistrationError = message
    }

    func setQuickTerminalHotkeyRegistrationError(_ message: String?) {
        quickTerminalHotkeyRegistrationError = message
    }

    func setScratchpadHotkeyRegistrationError(_ message: String?) {
        scratchpadHotkeyRegistrationError = message
    }

    func setFinderHotkeyRegistrationError(_ message: String?) {
        finderHotkeyRegistrationError = message
    }

    func updateTranslateHotkey(keyCode: UInt32, modifiers: UInt32) {
        var updated = settings
        updated.translateHotkeyKeyCode = keyCode
        updated.translateHotkeyModifiers = modifiers
        settings = updated
    }

    func updateTextActionsHotkey(keyCode: UInt32, modifiers: UInt32) {
        var updated = settings
        updated.textActionsHotkeyKeyCode = keyCode
        updated.textActionsHotkeyModifiers = modifiers
        settings = updated
    }

    func updateColorPickerHotkey(keyCode: UInt32, modifiers: UInt32) {
        var updated = settings
        updated.colorPickerHotkeyKeyCode = keyCode
        updated.colorPickerHotkeyModifiers = modifiers
        settings = updated
    }

    func updateAIChatHotkey(keyCode: UInt32, modifiers: UInt32) {
        var updated = settings
        updated.aiChatHotkeyKeyCode = keyCode
        updated.aiChatHotkeyModifiers = modifiers
        settings = updated
    }

    func activate(_ item: SearchItem) {
        switch item {
        case let .app(app):
            launchHistoryStore.recordLaunch(id: app.id)
            if let onLaunchApplication {
                onLaunchApplication(app)
            } else {
                NSWorkspace.shared.openApplication(at: app.url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
            }
            // Clear results directly to reduce retained memory without triggering a full search refresh.
            results = []
        case let .command(command):
            run(command)
        case let .clipboard(entry):
            onPasteClipboard?(entry)
            results = []
        case let .calculation(calculation):
            onCopyText?(calculation.result)
            results = []
        case let .devUtility(utility):
            onCopyText?(utility.copyText)
            results = []
        case let .file(file):
            NSWorkspace.shared.open(file.url)
            results = []
        }
    }

    private func run(_ command: CommandEntry) {
        switch command.id {
        case "meow.preferences":
            onOpenPreferences?()
        case "meow.ai.chat":
            onOpenAIChat?(nil)
        case "meow.authenticator":
            onOpenAuthenticator?()
        case "meow.quickTerminal":
            onToggleQuickTerminal?()
        case "meow.colorPicker":
            onPickScreenColor?()
        case "meow.scratchpad":
            onToggleScratchpad?()
        case "meow.upload.clipboard":
            onUploadClipboard?()
        case "meow.health.start":
            onHealthCommand?(.start)
        case "meow.health.pause":
            onHealthCommand?(.pauseResume)
        case "meow.health.break":
            onHealthCommand?(.startBreak)
        case "meow.health.skip":
            onHealthCommand?(.skipBreak)
        case "meow.whiteboard.show":
            onWhiteboardCommand?(.show)
        case "meow.whiteboard.toggle":
            onWhiteboardCommand?(.toggleEditing)
        case "meow.whiteboard.latest":
            onWhiteboardCommand?(.importLatestScreenshot)
        case "meow.screenshot.region":
            onScreenshotCommand?(.captureRegion)
        case "meow.screenshot.scrolling":
            onScreenshotCommand?(.captureScrolling)
        case "meow.screenshot.edit":
            onScreenshotCommand?(.captureAndEdit)
        case "meow.screenshot.window":
            onScreenshotCommand?(.captureWindow)
        case "meow.screenshot.display":
            onScreenshotCommand?(.captureDisplay)
        case "meow.screenshot.history":
            onScreenshotCommand?(.openHistory)
        case "meow.screenshot.ocr.latest":
            if let image = latestClipboardImage() {
                onRecognizeClipboardImage?(image)
            }
        case "meow.screenshot.translate.latest":
            if let image = latestClipboardImage() {
                onTranslateClipboardImage?(image)
            }
        case "meow.screenshot.pin.latest":
            if let image = latestClipboardImage() {
                onPinClipboardImage?(image)
            }
        case "meow.recording.display":
            onRecordingCommand?(.recordDisplay)
        case "meow.recording.region":
            onRecordingCommand?(.recordRegion)
        case "meow.recording.window":
            onRecordingCommand?(.recordWindow)
        case "meow.recording.windows":
            onRecordingCommand?(.recordWindows)
        case "meow.recording.application":
            onRecordingCommand?(.recordApplication)
        case "meow.recording.audio":
            onRecordingCommand?(.recordSystemAudio)
        case "meow.recording.history":
            onRecordingCommand?(.openHistory)
        case "meow.recording.mobile":
            onRecordingCommand?(.recordMobileDevice)
        case "meow.keepAwake":
            onKeepAwakeCommand?()
        case "meow.quit":
            NSApp.terminate(nil)
        default:
            break
        }
    }

    var recentClipboardItems: [SearchItem] {
        guard settings.clipboardHistoryEnabled else { return [] }
        return clipboardStore.getEntries()
            .prefix(maxSearchResults)
            .map { .clipboard($0) }
    }

    private func refreshResults() {
        clipboardSearchTask?.cancel()
        fileSearchTask?.cancel()

        if settings.fileSearch.enabled,
           let fileQuery = LocalFileSearchService.extractFileQuery(from: query)
        {
            isSearchingClipboard = false
            let currentRawQuery = query
            let fileSettings = settings.fileSearch
            let roots = fileSettings.resolvedRootURLs()
            let maxDepth = fileSettings.maxDepth
            fileSearchTask = Task { [weak self] in
                guard let self else { return }
                await fileSearchService.configure(roots: roots, maxDepth: maxDepth)
                let matches = await fileSearchService.search(query: fileQuery, limit: maxSearchResults)
                guard !Task.isCancelled, self.query == currentRawQuery else { return }
                self.results = matches.map { .file($0) }
            }
            return
        }

        let rawQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let q = rawQuery.lowercased()
        if q.isEmpty {
            // Keep the hotkey launcher quiet until the user starts searching.
            isSearchingClipboard = false
            results = []
            return
        }

        if q.hasPrefix("="),
           let calculation = calculationResult(for: String(q.dropFirst()))
        {
            isSearchingClipboard = false
            results = [.calculation(calculation)]
            return
        }

        let devUtilities = devUtilityEvaluator.evaluate(rawQuery).map { SearchItem.devUtility($0) }
        let inlineCalculation = inlineCalculationResult(for: q)

        let shouldSearchClipboard = settings.clipboardHistoryEnabled
        isSearchingClipboard = shouldSearchClipboard
        let immediateClipboard = shouldSearchClipboard
            ? clipboardStore.getEntries().filter {
                $0.content.searchText.localizedCaseInsensitiveContains(q)
            }
            : []
        var ranked = rankedSearchResults(query: q, clipboardEntries: immediateClipboard)
        if let inlineCalculation {
            ranked.insert(.calculation(inlineCalculation), at: 0)
        }
        if !devUtilities.isEmpty {
            ranked.insert(contentsOf: devUtilities, at: 0)
        }
        results = ranked

        guard shouldSearchClipboard else { return }
        clipboardSearchTask = Task { [weak self] in
            guard let self else { return }
            let persisted = await clipboardStore.search(q, limit: maxSearchResults)
            guard !Task.isCancelled,
                  query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == q
            else { return }
            var updatedResults = rankedSearchResults(query: q, clipboardEntries: persisted)
            if let inlineCalculation {
                updatedResults.insert(.calculation(inlineCalculation), at: 0)
            }
            if !devUtilities.isEmpty {
                updatedResults.insert(contentsOf: devUtilities, at: 0)
            }
            if updatedResults != results {
                results = updatedResults
            }
            isSearchingClipboard = false
        }
    }

    private func rankedSearchResults(
        query q: String,
        clipboardEntries: [ClipboardEntry]
    ) -> [SearchItem] {
        let matchedCommands = commands.compactMap { command -> LauncherSearchMatch? in
            let hay = ([command.title, command.subtitle] + command.keywords).joined(separator: " ").lowercased()
            guard let baseScore = LauncherSearchScorer.scoreIfMatching(text: hay, query: q) else { return nil }
            return LauncherSearchMatch(
                item: .command(command),
                score: baseScore + 15
            )
        }

        let matchedApps = apps.compactMap { app -> LauncherSearchMatch? in
            let hay = [app.name, app.bundleId ?? ""].joined(separator: " ").lowercased()
            guard let base = LauncherSearchScorer.scoreIfMatching(text: hay, query: q) else { return nil }
            let history = launchHistoryStore.score(for: app.id)
            return LauncherSearchMatch(item: .app(app), score: base + history)
        }

        let matchedClipboard = clipboardEntries.map { entry in
            LauncherSearchMatch(item: .clipboard(entry), score: entry.isPinned ? 200 : 5)
        }

        return LauncherSearchResultRanker.rank(
            matches: matchedCommands + matchedApps + matchedClipboard,
            limit: maxSearchResults
        )
    }

    private func calculationResult(for rawExpression: String) -> CalculationEntry? {
        let expression = rawExpression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !expression.isEmpty,
              let value = calculator.evaluate(expression)
        else { return nil }
        return CalculationEntry(
            expression: expression,
            result: NSDecimalNumber(decimal: value).stringValue
        )
    }

    private func inlineCalculationResult(for query: String) -> CalculationEntry? {
        guard CalculatorEvaluator.isImplicitArithmeticQuery(query) else { return nil }
        return calculationResult(for: query)
    }

    private func latestClipboardImage() -> ImageClipboardContent? {
        for entry in clipboardStore.getEntries() {
            if case let .image(image) = entry.content {
                return image
            }
        }
        return nil
    }

    private func latestClipboardText() -> String? {
        for entry in clipboardStore.getEntries() {
            if case let .text(text) = entry.content,
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            {
                return text
            }
        }
        return nil
    }

    private func isCurrentApp(_ app: AppEntry) -> Bool {
        if let currentBundleID,
           let appBundleID = app.bundleId?.lowercased(),
           appBundleID == currentBundleID
        {
            return true
        }

        return false
    }
}
