import AppKit
import NaturalLanguage
import SwiftUI
@preconcurrency import Translation

enum TextActionsVisuals {
    static let symbol = "text.badge.star"
}

enum TextAction: Hashable, Sendable {
    case translate
    case askAI

    static func available() -> [TextAction] {
        [.translate, .askAI]
    }

    var title: String {
        switch self {
        case .translate: return L10n.textActionsTranslate
        case .askAI: return L10n.textActionsAskAI
        }
    }

    var symbol: String {
        switch self {
        case .translate: return "translate"
        case .askAI: return "sparkles"
        }
    }
}

struct TextActionsPanelView: View {
    @ObservedObject private var lang = LanguageManager.shared
    let text: String
    let theme: AppTheme
    let onAction: (TextAction) -> Void
    let onResize: ((NSSize) -> Void)?
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isShowingInlineTranslation = false
    @State private var translatedText = ""
    @State private var isTranslating = false
    @State private var translationError: String?
    @State private var didCopyTranslation = false
    @State private var translationConfig: TranslationSession.Configuration?

    init(
        text: String,
        theme: AppTheme,
        onAction: @escaping (TextAction) -> Void,
        onResize: ((NSSize) -> Void)? = nil,
        onDismiss: @escaping () -> Void
    ) {
        self.text = text
        self.theme = theme
        self.onAction = onAction
        self.onResize = onResize
        self.onDismiss = onDismiss
    }

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    private var currentSize: NSSize {
        isShowingInlineTranslation
            ? NSSize(width: 480, height: 340)
            : NSSize(width: 440, height: 180)
    }

    var body: some View {
        let _ = lang.refreshToken
        ZStack {
            MeowGlassSurface(palette: palette, material: .hudWindow, cornerRadius: 14)

            VStack(alignment: .leading, spacing: 0) {
                header
                Divider().opacity(0.45)
                textPreview
                if isShowingInlineTranslation {
                    Divider().opacity(0.45)
                    inlineTranslationSection
                }
                Divider().opacity(0.45)
                actions
            }
        }
        .frame(width: currentSize.width, height: currentSize.height)
        .translationTask(translationConfig) { session in
            isTranslating = true
            translationError = nil
            translatedText = ""
            didCopyTranslation = false
            do {
                let response = try await session.translate(text)
                translatedText = response.targetText
            } catch {
                translationError = error.localizedDescription
            }
            isTranslating = false
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: isShowingInlineTranslation ? "translate" : TextActionsVisuals.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.preferencesAccent)
                .frame(width: 26, height: 26)
                .background(palette.iconChipBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Text(isShowingInlineTranslation ? L10n.textActionsTranslate : L10n.textActionsTitle)
                .font(.system(size: 14, weight: .bold, design: .rounded))

            Spacer()

            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.actionCancel)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var textPreview: some View {
        ScrollView {
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(isShowingInlineTranslation ? .secondary : .primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxHeight: isShowingInlineTranslation ? 92 : .infinity, alignment: .top)
    }

    private var inlineTranslationSection: some View {
        ZStack(alignment: .topTrailing) {
            if isTranslating {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(L10n.translateTranslating)
                        .font(.system(size: 12.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(14)
            } else if let translationError {
                Text(translationError)
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(14)
            } else {
                ScrollView {
                    Text(translatedText)
                        .font(.system(size: 13.5, weight: .medium))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 14)
                        .padding(.trailing, 42)
                        .padding(.vertical, 10)
                }

                Button {
                    copyTranslation()
                } label: {
                    Image(systemName: didCopyTranslation ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(didCopyTranslation ? .green : .secondary)
                        .frame(width: 26, height: 26)
                        .background(palette.iconChipBackground, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
                .padding(.trailing, 10)
                .disabled(translatedText.isEmpty)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            ForEach(TextAction.available(), id: \.self) { action in
                Button {
                    if action == .translate {
                        triggerInlineTranslation()
                    } else {
                        onAction(action)
                    }
                } label: {
                    Label(action.title, systemImage: action.symbol)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                }
                .buttonStyle(.borderedProminent)
                .tint(action == .translate && isShowingInlineTranslation ? palette.preferencesAccent : palette.launcherAccent)
                .controlSize(.small)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func triggerInlineTranslation() {
        isShowingInlineTranslation = true
        onResize?(NSSize(width: 480, height: 340))
        translationConfig = TranslationLanguageResolver.makeConfiguration(for: text)
    }

    private func copyTranslation() {
        guard !translatedText.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(translatedText, forType: .string)
        didCopyTranslation = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            didCopyTranslation = false
        }
    }
}
