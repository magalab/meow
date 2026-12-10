import AppKit
import SwiftUI
import NaturalLanguage
@preconcurrency import Translation

// MARK: - Public panel view

/// Top-level SwiftUI view for the floating translation panel.
enum TranslationLanguageResolver {
    static func makeConfiguration(for text: String) -> TranslationSession.Configuration {
        let sourceIdentifier = detectLanguageIdentifier(for: text)
        let targetIdentifier = preferredTargetIdentifier(sourceIdentifier: sourceIdentifier)

        // Never leave source nil, otherwise Translation may show a language picker.
        let source = Locale.Language(
            identifier: sourceIdentifier ?? fallbackSourceIdentifier(forTargetIdentifier: targetIdentifier)
        )
        let target = Locale.Language(identifier: targetIdentifier)
        return TranslationSession.Configuration(source: source, target: target)
    }

    private static func detectLanguageIdentifier(for text: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        if let lang = recognizer.dominantLanguage, lang != .undetermined {
            let id = lang.rawValue.lowercased()
            if id.hasPrefix("zh") {
                return "zh-Hans"
            }
            if id.hasPrefix("en") {
                return "en"
            }
            return lang.rawValue
        }
        if text.unicodeScalars.contains(where: { (0x4E00 ... 0x9FFF).contains($0.value) }) {
            return "zh-Hans"
        }
        if text.contains(where: { $0.isASCII && $0.isLetter }) {
            return "en"
        }
        return nil
    }

    private static func preferredTargetIdentifier(sourceIdentifier: String?) -> String {
        let systemPreferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
        var target = systemPreferred.hasPrefix("zh") ? "zh-Hans" : "en"

        guard let sourceIdentifier else { return target }
        let source = sourceIdentifier.lowercased()

        // If source and target are the same family, flip to the opposite language.
        if source.hasPrefix("zh"), target.lowercased().hasPrefix("zh") {
            target = "en"
        } else if source.hasPrefix("en"), target.lowercased().hasPrefix("en") {
            target = "zh-Hans"
        }

        return target
    }

    private static func fallbackSourceIdentifier(forTargetIdentifier targetIdentifier: String) -> String {
        targetIdentifier.lowercased().hasPrefix("zh") ? "en" : "zh-Hans"
    }
}

struct TranslationPanelView: View {
    @ObservedObject private var lang = LanguageManager.shared
    @Environment(\.colorScheme) private var colorScheme
    private let panelWidth: CGFloat = 520

    let sourceText: String
    /// Set true when capture() found that AX permission is missing.
    var axPermissionDenied: Bool = false
    var sourceImagePath: String?
    var theme: AppTheme = .gingerCat
    let onDismiss: () -> Void

    private var palette: ThemePalette {
        MeowTheme.palette(theme: theme, scheme: colorScheme)
    }

    var body: some View {
        let _ = lang.refreshToken
        Group {
            if axPermissionDenied && sourceText.isEmpty {
                noPermissionView
            } else if sourceText.isEmpty {
                noSelectionView
            } else {
                TranslationContentView(
                    sourceText: sourceText,
                    sourceImagePath: sourceImagePath,
                    onDismiss: onDismiss
                )
            }
        }
        .frame(minWidth: panelWidth, maxWidth: panelWidth, maxHeight: .infinity, alignment: .topLeading)
        .background(
            MeowGlassSurface(palette: palette, material: .hudWindow, cornerRadius: 14)
        )
    }

    private var noPermissionView: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.shield")
                .font(.system(size: 36))
                .foregroundStyle(.orange)
            Text(L10n.translateNeedAccessibility)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 8) {
                Button(L10n.translateOpenPrivacy) {
                    NSWorkspace.shared.open(
                        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
                    )
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                Button(L10n.translateDismiss) { onDismiss() }
                    .controlSize(.small)
            }
        }
        .padding(32)
        .frame(width: panelWidth)
    }

    private var noSelectionView: some View {
        VStack(spacing: 16) {
            Image(systemName: "text.bubble")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text(L10n.translateNoSelection)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button(L10n.translateDismiss) { onDismiss() }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
        }
        .padding(32)
        .frame(width: panelWidth)
    }
}


// MARK: - Translation view

private struct TranslationContentView: View {
    private let panelWidth: CGFloat = 520

    let sourceText: String
    let sourceImagePath: String?
    let onDismiss: () -> Void

    @State private var translatedText: String = ""
    @State private var isTranslating = true
    @State private var errorMessage: String?
    @State private var didCopyTranslation = false
    // Start nil — set onAppear so the task fires exactly once per view lifetime.
    @State private var config: TranslationSession.Configuration? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().opacity(0.45)
            sourceSection
            Divider().opacity(0.45)
            translationSection
        }
        .frame(minWidth: panelWidth, maxWidth: panelWidth, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            config = TranslationLanguageResolver.makeConfiguration(for: sourceText)
        }
        .translationTask(config) { session in
            isTranslating = true
            errorMessage = nil
            translatedText = ""
            didCopyTranslation = false
            do {
                let response = try await session.translate(sourceText)
                translatedText = response.targetText
            } catch {
                errorMessage = error.localizedDescription
            }
            isTranslating = false
        }
    }

    // MARK: Sub-views

    private var header: some View {
        HStack {
            Label(L10n.translateTitle, systemImage: "translate")
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
            Spacer()
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private var sourceSection: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 12) {
                if let sourceImagePath,
                   let image = NSImage(contentsOfFile: sourceImagePath)
                {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 96, height: 72)
                        .background(Color.black.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }

                Text(sourceText)
                    .font(.system(size: 13))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(minHeight: sourceSectionHeight, maxHeight: sourceSectionHeight)
    }

    private var translationSection: some View {
        Group {
            if isTranslating {
                HStack(spacing: 8) {
                    ProgressView().scaleEffect(0.75)
                    Text(L10n.translateTranslating)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            } else if let err = errorMessage {
                Text(err)
                    .font(.system(size: 12))
                    .foregroundStyle(.red)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
            } else {
                ZStack(alignment: .topTrailing) {
                    ScrollView {
                        Text(translatedText)
                            .font(.system(size: 13))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 16)
                            .padding(.trailing, 52)
                            .padding(.vertical, 12)
                    }
                    copyTranslationButton
                        .padding(.top, 8)
                        .padding(.trailing, 10)
                }
                .frame(minHeight: translationSectionHeight, maxHeight: translationSectionHeight)
            }
        }
    }

    private var copyTranslationButton: some View {
        Button {
            copyTranslation()
        } label: {
            Image(systemName: didCopyTranslation ? "checkmark" : "doc.on.doc")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(didCopyTranslation ? .green : .secondary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(didCopyTranslation ? L10n.translateCopied : L10n.translateCopy)
        .accessibilityLabel(didCopyTranslation ? L10n.translateCopied : L10n.translateCopy)
        .disabled(translatedText.isEmpty)
    }

    private var sourceSectionHeight: CGFloat {
        estimatedSectionHeight(for: sourceText, minHeight: 54, maxHeight: 190)
    }

    private var translationSectionHeight: CGFloat {
        if translatedText.isEmpty {
            return max(64, sourceSectionHeight)
        }
        return estimatedSectionHeight(for: translatedText, minHeight: 64, maxHeight: 210)
    }

    private func estimatedSectionHeight(for text: String, minHeight: CGFloat, maxHeight: CGFloat) -> CGFloat {
        let newlineCount = text.split(separator: "\n", omittingEmptySubsequences: false).count
        let wrappedLines = max(0, text.count / 48)
        let lines = max(1, newlineCount + wrappedLines)
        let estimated = CGFloat(lines) * 22 + 26
        return min(max(estimated, minHeight), maxHeight)
    }

    private func copyTranslation() {
        guard !translatedText.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(translatedText, forType: .string)

        didCopyTranslation = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            didCopyTranslation = false
        }
    }
}
