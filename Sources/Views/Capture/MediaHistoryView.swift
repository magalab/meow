import MeowRecording
import SwiftUI

enum MediaHistoryTab: String, CaseIterable, Identifiable {
    case screenshots
    case recordings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .screenshots: return L10n.prefsSectionScreenshot
        case .recordings: return L10n.prefsSectionRecording
        }
    }
}

struct MediaHistoryView: View {
    let theme: AppTheme
    let makeCaptureHistoryView: (AppTheme) -> CaptureHistoryView
    let recordingHistoryContext: RecordingHistoryContext
    @State private var selectedTab: MediaHistoryTab
    @ObservedObject private var lang = LanguageManager.shared
    @Environment(\.colorScheme) private var colorScheme

    init(
        theme: AppTheme,
        initialTab: MediaHistoryTab = .screenshots,
        makeCaptureHistoryView: @escaping (AppTheme) -> CaptureHistoryView,
        recordingHistoryContext: RecordingHistoryContext
    ) {
        self.theme = theme
        self._selectedTab = State(initialValue: initialTab)
        self.makeCaptureHistoryView = makeCaptureHistoryView
        self.recordingHistoryContext = recordingHistoryContext
    }

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    var body: some View {
        let _ = lang.refreshToken
        ZStack {
            NativeVisualEffectView(
                material: .underWindowBackground,
                blendingMode: .behindWindow,
                state: .followsWindowActiveState
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Picker("", selection: $selectedTab) {
                        ForEach(MediaHistoryTab.allCases) { tab in
                            Text(tab.title).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 280)
                }
                .padding(.top, 12)
                .padding(.bottom, 10)
                .padding(.horizontal, 16)

                Divider()

                Group {
                    switch selectedTab {
                    case .screenshots:
                        makeCaptureHistoryView(theme)
                    case .recordings:
                        RecordingHistoryView(
                            store: recordingHistoryContext.store,
                            theme: theme,
                            onDelete: recordingHistoryContext.onDelete,
                            onTrim: recordingHistoryContext.onTrim
                        )
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 740, minHeight: 520)
    }
}
