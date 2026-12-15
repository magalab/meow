import AppKit
import MeowClipboard
import SwiftUI
import MeowLauncher

extension Notification.Name {
    static let meowLauncherDidHide = Notification.Name("meow.launcher.didHide")
}

private enum LauncherFilter: CaseIterable, Hashable {
    case all
    case applications
    case clipboard
    case commands

    var title: String {
        switch self {
        case .all: return L10n.filterAll
        case .applications: return L10n.filterApplications
        case .clipboard: return L10n.filterClipboard
        case .commands: return L10n.filterCommands
        }
    }

    var symbolName: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .applications: return "app.fill"
        case .clipboard: return "doc.on.clipboard"
        case .commands: return "terminal"
        }
    }
}

struct LauncherView: View {
    @ObservedObject var viewModel: LauncherViewModel
    @ObservedObject private var lang = LanguageManager.shared
    @Environment(\.colorScheme) private var colorScheme
    var onDismiss: () -> Void
    var onLauncherHeightChange: ((CGFloat) -> Void)?
    @State private var selectedID: SearchItem.ID?
    @FocusState private var isSearchFieldFocused: Bool
    @State private var keyMonitor: Any?
    @State private var scrollResetToken: Int = 0
    @State private var showActionMenu = false
    @State private var actionMenuSelectionIndex = 0
    @State private var showClearClipboardConfirmation = false
    @State private var selectedFilter: LauncherFilter = .all
    @State private var launcherHeightUpdateWorkItem: DispatchWorkItem?

    private var groupedResults: [(title: String, items: [SearchItem])] {
        let devUtilities = filteredResults.filter {
            if case .devUtility = $0 { return true }
            return false
        }
        let files = filteredResults.filter {
            if case .file = $0 { return true }
            return false
        }
        let calculations = filteredResults.filter {
            if case .calculation = $0 { return true }
            return false
        }
        let commands = filteredResults.filter {
            if case .command = $0 { return true }
            return false
        }
        let apps = filteredResults.filter {
            if case .app = $0 { return true }
            return false
        }
        let clipboard = filteredResults.filter {
            if case .clipboard = $0 { return true }
            return false
        }
        let pinnedClipboard = clipboard.filter {
            guard case let .clipboard(entry) = $0 else { return false }
            return entry.isPinned
        }
        let regularClipboard = clipboard.filter {
            guard case let .clipboard(entry) = $0 else { return false }
            return !entry.isPinned
        }

        var sections: [(title: String, items: [SearchItem])] = []
        if !files.isEmpty {
            sections.append((L10n.launcherSectionFiles, files))
        }
        if !devUtilities.isEmpty {
            sections.append((L10n.launcherSectionDevUtilities, devUtilities))
        }
        if !calculations.isEmpty {
            if pinnedClipboard.isEmpty && !commands.isEmpty {
                sections.append((L10n.launcherSectionCommands, calculations + commands))
            } else {
                sections.append(("=", calculations))
            }
        }
        if !pinnedClipboard.isEmpty {
            sections.append((L10n.launcherSectionPinnedClipboard, pinnedClipboard))
        }
        if !commands.isEmpty && (calculations.isEmpty || !pinnedClipboard.isEmpty) {
            sections.append((L10n.launcherSectionCommands, commands))
        }
        if !apps.isEmpty {
            sections.append((L10n.launcherSectionApplications, apps))
        }
        if !regularClipboard.isEmpty {
            sections.append((L10n.launcherSectionClipboard, regularClipboard))
        }
        return sections
    }

    private var filteredResults: [SearchItem] {
        switch selectedFilter {
        case .all:
            return viewModel.results
        case .applications:
            return viewModel.results.filter {
                if case .app = $0 { return true }
                return false
            }
        case .clipboard:
            if isQueryEmpty {
                return viewModel.recentClipboardItems
            }
            return viewModel.results.filter {
                if case .clipboard = $0 { return true }
                return false
            }
        case .commands:
            return viewModel.results.filter {
                switch $0 {
                case .command, .calculation, .devUtility: return true
                default: return false
                }
            }
        }
    }

    private var orderedResults: [SearchItem] {
        groupedResults.flatMap(\.items)
    }

    private var isQueryEmpty: Bool {
        viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var shouldShowResults: Bool {
        !isQueryEmpty || selectedFilter == .clipboard
    }

    private var selectedClipboardEntry: ClipboardEntry? {
        guard let item = selectedSearchItem(),
              case let .clipboard(entry) = item
        else { return nil }
        return entry
    }

    private var preferredHeight: CGFloat {
        guard shouldShowResults else { return 54 }
        if selectedClipboardEntry != nil || selectedFilter == .clipboard {
            return 460
        }
        // Use discrete height bands so typing stays stable without leaving
        // excessive empty glass for 1-3 results.
        let count = orderedResults.count
        if count <= 2 {
            return 220
        } else if count <= 5 {
            return 340
        }
        return 460
    }

    private var palette: ThemePalette {
        MeowTheme.palette(theme: viewModel.settings.theme, scheme: colorScheme)
    }

    var body: some View {
        let _ = lang.refreshToken
        ZStack {
            MeowGlassSurface(palette: palette, material: .hudWindow, cornerRadius: 14)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(palette.launcherAccent)

                    TextField(L10n.searchPlaceholder, text: $viewModel.query)
                        .textFieldStyle(.plain)
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                        .focused($isSearchFieldFocused)
                        .onSubmit {
                            activateCurrentSelection()
                        }

                    Spacer()

                    HStack(spacing: 4) {
                        ForEach(LauncherFilter.allCases, id: \.self) { filter in
                            Button {
                                selectedFilter = filter
                            } label: {
                                Image(systemName: filter.symbolName)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(selectedFilter == filter ? Color.primary : .secondary)
                                    .frame(width: 28, height: 26)
                                    .background(
                                        selectedFilter == filter
                                            ? palette.filterCapsuleBackground
                                            : Color.clear,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                            .help(filter.title)
                            .accessibilityLabel(filter.title)
                        }
                    }
                }
                .frame(height: 54)
                .padding(.horizontal, 14)

                if shouldShowResults {
                    Divider()
                        .opacity(0.45)

                    HStack(spacing: 10) {
                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(spacing: 6) {
                                    ForEach(Array(groupedResults.enumerated()), id: \.offset) { sectionIndex, section in
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack(spacing: 8) {
                                            Text(section.title)
                                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                                .foregroundStyle(.secondary)
                                                .textCase(.uppercase)

                                            Spacer(minLength: 8)

                                            if containsClipboardItems(section.items) {
                                                Button {
                                                    showClearClipboardConfirmation = true
                                                } label: {
                                                    Image(systemName: "trash")
                                                        .font(.system(size: 11, weight: .bold))
                                                }
                                                .buttonStyle(.plain)
                                                .foregroundStyle(.secondary)
                                                .help(L10n.clipboardClearAll)
                                                .accessibilityLabel(L10n.clipboardClearAll)
                                            }
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.top, sectionIndex == 0 ? 4 : 8)

                                        ForEach(section.items) { item in
                                            Button {
                                                selectedID = item.id
                                                viewModel.activate(item)
                                            } label: {
                                                HStack(spacing: 11) {
                                                    SearchItemIcon(
                                                        item: item,
                                                        theme: viewModel.settings.theme,
                                                        showClipboardImagePreviews: viewModel.settings.clipboardShowImagePreviews
                                                    )

                                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                                        let isSelected = selectedID == item.id
                                                        Text(item.primaryText)
                                                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                                                            .foregroundStyle(Color.primary)
                                                            .lineLimit(1)
                                                            .truncationMode(.tail)
                                                            .layoutPriority(1)

                                                        Text(item.secondaryText)
                                                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                                                            .foregroundStyle(isSelected ? Color.primary.opacity(0.82) : Color.secondary)
                                                            .lineLimit(1)
                                                            .truncationMode(.tail)
                                                    }

                                                    Spacer()
                                                }
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(
                                                    selectedID == item.id
                                                        ? palette.selectionBackground
                                                        : Color.clear,
                                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                )
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .stroke(
                                                            selectedID == item.id
                                                                ? palette.selectionStroke
                                                                : Color.clear,
                                                            lineWidth: 0.75
                                                        )
                                                )
                                            }
                                            .buttonStyle(.plain)
                                            .id(item.id)
                                            .modifier(
                                                ClipboardContextMenu(
                                                    item: item,
                                                    onTogglePinned: { viewModel.toggleClipboardPinned(item) },
                                                    onDelete: { viewModel.deleteClipboardItem(item) }
                                                )
                                            )
                                        }
                                    }
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                            }
                            .scrollIndicators(.hidden)
                            .onChange(of: selectedID) { _, id in
                                guard let id else { return }
                                withAnimation(.snappy(duration: 0.12)) {
                                    proxy.scrollTo(id, anchor: .center)
                                }
                            }
                            .onChange(of: scrollResetToken) { _, _ in
                                var transaction = Transaction()
                                transaction.animation = nil
                                withTransaction(transaction) {
                                    if let firstID = orderedResults.first?.id {
                                        proxy.scrollTo(firstID, anchor: .top)
                                    }
                                }
                            }
                        }

                        if let clipboardEntry = selectedClipboardEntry {
                            LauncherClipboardPreviewPane(
                                entry: clipboardEntry,
                                palette: palette
                            )
                            .frame(width: 248)
                            .padding(.top, 8)
                            .padding(.bottom, 8)
                            .padding(.trailing, 10)
                            .transition(.opacity)
                        }
                    }
                }
            }
            .padding(0)
        }
        .frame(minWidth: 640, minHeight: preferredHeight)
        .onAppear {
            onLauncherHeightChange?(preferredHeight)
            selectedID = orderedResults.first?.id
            DispatchQueue.main.async {
                isSearchFieldFocused = true
            }

            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
                guard NSApp.keyWindow is LauncherPanel else { return event }
                let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                let selectedItem = selectedSearchItem()

                switch event.keyCode {
                case 53: // Escape
                    if showActionMenu {
                        showActionMenu = false
                    } else if !viewModel.query.isEmpty {
                        viewModel.query = ""
                    } else {
                        onDismiss()
                    }
                    return nil
                case 40: // K
                    if flags.contains(.command) {
                        toggleActionMenu()
                        return nil
                    }
                    return event
                case 36: // Return/Enter
                    if showActionMenu {
                        if flags.contains(.command), canPerformAction(.showInFinder, on: selectedItem) {
                            if let selectedItem {
                                executeActionMenu(.showInFinder, selected: selectedItem)
                            }
                            return nil
                        }
                        executeHighlightedAction(selectedItem)
                        return nil
                    }
                    if flags.contains(.command) {
                        revealSelectedInFinder()
                        return nil
                    }
                    return event
                case 48: // Tab
                    let filters = LauncherFilter.allCases
                    guard let currentIndex = filters.firstIndex(of: selectedFilter) else { return event }
                    let step = flags.contains(.shift) ? -1 : 1
                    let nextIndex = (currentIndex + step + filters.count) % filters.count
                    selectedFilter = filters[nextIndex]
                    return nil
                case 8: // C
                    if showActionMenu, flags.contains(.command) {
                        if flags.contains(.shift) {
                            if canPerformAction(.copyPath, on: selectedItem), let selectedItem {
                                executeActionMenu(.copyPath, selected: selectedItem)
                            }
                        } else {
                            if canPerformAction(.copy, on: selectedItem), let selectedItem {
                                executeActionMenu(.copy, selected: selectedItem)
                            }
                        }
                        return nil
                    }
                    return event
                case 0: // A
                    if showActionMenu, flags.contains(.command) {
                        if canPerformAction(.askAI, on: selectedItem), let selectedItem {
                            executeActionMenu(.askAI, selected: selectedItem)
                        }
                        return nil
                    }
                    return event
                case 35: // P
                    if flags.contains(.command), let selectedItem,
                       case .clipboard = selectedItem
                    {
                        viewModel.toggleClipboardPinned(selectedItem)
                        return nil
                    }
                    return event
                case 51: // Delete / Backspace
                    if showActionMenu, flags.contains(.command) {
                        if canPerformAction(.delete, on: selectedItem), let selectedItem {
                            executeActionMenu(.delete, selected: selectedItem)
                        }
                        return nil
                    }
                    return event
                case 125: // Down arrow
                    if showActionMenu {
                        moveActionMenuSelection(step: 1, selectedItem)
                        return nil
                    }
                    moveSelection(step: 1)
                    return nil
                case 126: // Up arrow
                    if showActionMenu {
                        moveActionMenuSelection(step: -1, selectedItem)
                        return nil
                    }
                    moveSelection(step: -1)
                    return nil
                default:
                    return event
                }
            }
        }
        .onChange(of: viewModel.results) { _, _ in
            if selectedID == nil || !filteredResults.contains(where: { $0.id == selectedID }) {
                selectedID = orderedResults.first?.id
            }
            if !viewModel.isSearchingClipboard {
                scheduleLauncherHeightUpdate()
            }
        }
        .onChange(of: viewModel.query) { _, _ in
            if !viewModel.isSearchingClipboard {
                scheduleLauncherHeightUpdate()
            }
        }
        .onChange(of: viewModel.isSearchingClipboard) { _, isSearching in
            if !isSearching {
                scheduleLauncherHeightUpdate()
            }
        }
        .onChange(of: selectedID) { _, _ in
            if !viewModel.isSearchingClipboard {
                scheduleLauncherHeightUpdate()
            }
        }
        .onChange(of: selectedFilter) { _, _ in
            selectedID = orderedResults.first?.id
            scrollResetToken += 1
            if !viewModel.isSearchingClipboard {
                scheduleLauncherHeightUpdate()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            guard notification.object is LauncherPanel else { return }
            DispatchQueue.main.async {
                isSearchFieldFocused = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .meowLauncherDidHide)) { _ in
            DispatchQueue.main.async {
                showActionMenu = false
                actionMenuSelectionIndex = 0
                selectedID = orderedResults.first?.id
                scrollResetToken += 1
            }
        }
        .onExitCommand {
            onDismiss()
        }
        .onDisappear {
            launcherHeightUpdateWorkItem?.cancel()
            launcherHeightUpdateWorkItem = nil
            if let keyMonitor {
                NSEvent.removeMonitor(keyMonitor)
                self.keyMonitor = nil
            }
        }
        .overlay {
            if showActionMenu {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture {
                        showActionMenu = false
                    }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if showActionMenu, let selectedID, let selected = orderedResults.first(where: { $0.id == selectedID }) {
                let actions = actionMenuActions(for: selected)
                ActionMenu(
                    selectedItem: selected,
                    showsWhiteboardAction: viewModel.settings.whiteboard.enabled,
                    highlightedAction: actions.isEmpty ? nil : actions[actionMenuSelectionIndex.clamped(to: 0 ... (actions.count - 1))],
                    onAction: { action in
                        executeActionMenu(action, selected: selected)
                    }
                )
                .frame(width: 290)
                .padding(.trailing, 18)
                .padding(.bottom, 18)
            }
        }
        .alert(L10n.clipboardClearAllTitle, isPresented: $showClearClipboardConfirmation) {
            Button(L10n.actionCancel, role: .cancel) {}
            Button(L10n.clipboardClearAll, role: .destructive) {
                clearClipboardItems()
            }
        } message: {
            Text(L10n.clipboardClearAllMessage)
        }
    }

    private func scheduleLauncherHeightUpdate() {
        launcherHeightUpdateWorkItem?.cancel()
        let height = preferredHeight
        let callback = onLauncherHeightChange
        let workItem = DispatchWorkItem {
            callback?(height)
        }
        launcherHeightUpdateWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(80), execute: workItem)
    }

    private func activateCurrentSelection() {
        guard !orderedResults.isEmpty else { return }
        if let selectedID,
           let selected = orderedResults.first(where: { $0.id == selectedID })
        {
            viewModel.activate(selected)
            return
        }
        let first = orderedResults[0]
        selectedID = first.id
        viewModel.activate(first)
    }

    private func moveSelection(step: Int) {
        guard !orderedResults.isEmpty else { return }

        guard let currentID = selectedID,
              let currentIndex = orderedResults.firstIndex(where: { $0.id == currentID })
        else {
            selectedID = orderedResults[0].id
            return
        }

        let count = orderedResults.count
        let nextIndex = (currentIndex + step + count) % count
        selectedID = orderedResults[nextIndex].id
    }

    private func revealSelectedInFinder() {
        guard let selectedID,
              let selected = orderedResults.first(where: { $0.id == selectedID }) else { return }
        switch selected {
        case let .app(app):
            NSWorkspace.shared.activateFileViewerSelecting([app.url])
        case let .file(file):
            NSWorkspace.shared.activateFileViewerSelecting([file.url])
        default:
            break
        }
    }

    private func showActionMenuForSelected() {
        guard selectedID != nil else { return }
        actionMenuSelectionIndex = 0
        showActionMenu = true
    }

    private func toggleActionMenu() {
        if showActionMenu {
            showActionMenu = false
        } else {
            showActionMenuForSelected()
        }
    }

    private func copySelectedPath() {
        guard let selectedID,
              let selected = orderedResults.first(where: { $0.id == selectedID }) else { return }
        let path: String
        switch selected {
        case let .app(app):
            path = app.url.path
        case let .file(file):
            path = file.path
        default:
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(path, forType: .string)
    }

    private func copyClipboardContent() {
        guard let selectedID,
              let selected = orderedResults.first(where: { $0.id == selectedID }) else { return }
        viewModel.copyClipboardItem(selected)
    }

    private func deleteSelectedClipboardItem() {
        guard let selectedID,
              let selected = orderedResults.first(where: { $0.id == selectedID }) else { return }
        viewModel.deleteClipboardItem(selected)
    }

    private func clearClipboardItems() {
        viewModel.clearClipboardItems()
        showActionMenu = false
        selectedID = orderedResults.first?.id
    }

    private func containsClipboardItems(_ items: [SearchItem]) -> Bool {
        items.contains {
            if case .clipboard = $0 {
                return true
            }
            return false
        }
    }

    private func selectedSearchItem() -> SearchItem? {
        guard let selectedID else { return nil }
        return orderedResults.first(where: { $0.id == selectedID })
    }

    private func actionMenuActions(for item: SearchItem) -> [ActionMenuAction] {
        switch item {
        case .app, .file:
            return [.open, .showInFinder, .copyPath]
        case let .clipboard(entry):
            var actions: [ActionMenuAction] = [
                .paste,
                .copy,
                entry.isPinned ? .unpinHistory : .pinHistory,
            ]
            if case .image = entry.content {
                if viewModel.settings.whiteboard.enabled {
                    actions.append(.sendToWhiteboard)
                }
                actions += [
                    .openImage, .saveImageAs, .edit, .pin,
                    .recognizeText, .translateImageText, .scanQRCode,
                ]
            }
            actions += [.askAI, .delete]
            return actions
        case .command, .calculation, .devUtility:
            return [.execute]
        }
    }

    private func moveActionMenuSelection(step: Int, _ selectedItem: SearchItem?) {
        guard let selectedItem else { return }
        let actions = actionMenuActions(for: selectedItem)
        guard !actions.isEmpty else { return }
        let count = actions.count
        actionMenuSelectionIndex = (actionMenuSelectionIndex + step + count) % count
    }

    private func executeHighlightedAction(_ selectedItem: SearchItem?) {
        guard let selectedItem else { return }
        let actions = actionMenuActions(for: selectedItem)
        guard !actions.isEmpty else { return }
        let index = actionMenuSelectionIndex.clamped(to: 0 ... (actions.count - 1))
        executeActionMenu(actions[index], selected: selectedItem)
    }

    private func canPerformAction(_ action: ActionMenuAction, on selectedItem: SearchItem?) -> Bool {
        guard let selectedItem else { return false }
        switch (selectedItem, action) {
        case (.app, .open), (.app, .showInFinder), (.app, .copyPath),
             (.file, .open), (.file, .showInFinder), (.file, .copyPath):
            return true
        case (.clipboard, .paste), (.clipboard, .copy), (.clipboard, .askAI),
             (.clipboard, .pinHistory), (.clipboard, .unpinHistory),
             (.clipboard, .openImage), (.clipboard, .saveImageAs),
             (.clipboard, .pin), (.clipboard, .recognizeText),
             (.clipboard, .translateImageText), (.clipboard, .scanQRCode),
             (.clipboard, .edit), (.clipboard, .sendToWhiteboard),
             (.clipboard, .delete):
            return true
        case (.command, .execute):
            return true
        case (.calculation, .execute), (.devUtility, .execute):
            return true
        default:
            return false
        }
    }

    private func executeActionMenu(_ action: ActionMenuAction, selected: SearchItem) {
        switch action {
        case .open, .execute, .paste:
            viewModel.activate(selected)
        case .openImage:
            viewModel.openClipboardImage(selected)
        case .saveImageAs:
            viewModel.saveClipboardImage(selected)
        case .showInFinder:
            revealSelectedInFinder()
        case .copyPath:
            copySelectedPath()
        case .copy:
            copyClipboardContent()
        case .pinHistory, .unpinHistory:
            viewModel.toggleClipboardPinned(selected)
        case .askAI:
            askAIAboutClipboard(selected)
        case .pin:
            viewModel.pinClipboardImage(selected)
        case .recognizeText:
            viewModel.recognizeClipboardImage(selected)
        case .translateImageText:
            viewModel.translateClipboardImage(selected)
        case .scanQRCode:
            viewModel.scanClipboardImageQRCode(selected)
        case .edit:
            viewModel.editClipboardImage(selected)
        case .sendToWhiteboard:
            viewModel.sendClipboardImageToWhiteboard(selected)
        case .delete:
            viewModel.deleteClipboardItem(selected)
        }
        showActionMenu = false
    }

    private func askAIAboutClipboard(_ selected: SearchItem) {
        guard case let .clipboard(entry) = selected else { return }
        if case let .image(image) = entry.content {
            let path = image.originalPath ?? image.thumbnailPath
            viewModel.openAIChat(prompt: L10n.aiImagePrompt, imagePath: path)
            return
        }
        let prompt = "\(L10n.aiClipboardPrompt)\n\n\(entry.content.aiContextText)"
        viewModel.openAIChat(prompt: prompt)
    }
}
