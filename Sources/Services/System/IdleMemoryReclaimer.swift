import AppKit
import Foundation

/// Reclaims transient caches, hidden SwiftUI view trees, and heavy ML models
/// during idle periods, system sleep, or macOS memory pressure events.
@MainActor
final class IdleMemoryReclaimer {
    struct Actions {
        let purgeImageCaches: @MainActor () -> Void
        let trimClipboardMemory: @MainActor () -> Void
        let releaseIdleWindows: @MainActor () -> Void
        let unloadSpeechModelIfIdle: @MainActor () -> Void
    }

    private let actions: Actions
    private let idleDelay: Duration
    private var idleTask: Task<Void, Never>?
    private var memoryPressureSource: DispatchSourceMemoryPressure?

    init(
        actions: Actions,
        idleDelay: Duration = .seconds(45)
    ) {
        self.actions = actions
        self.idleDelay = idleDelay
    }

    func start() {
        guard memoryPressureSource == nil else { return }
        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.reclaimImmediately(reason: "memory-pressure")
            }
        }
        source.resume()
        memoryPressureSource = source
    }

    func stop() {
        idleTask?.cancel()
        idleTask = nil
        memoryPressureSource?.cancel()
        memoryPressureSource = nil
    }

    /// Cancels any pending idle sweep when the user actively interacts with a panel.
    func noteUserActivity() {
        idleTask?.cancel()
        idleTask = nil
    }

    /// Schedules a gentle idle sweep after panels are dismissed.
    func scheduleIdleReclaim() {
        idleTask?.cancel()
        let delay = idleDelay
        idleTask = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.reclaimIdleResources()
        }
    }

    func reclaimImmediately(reason: String) {
        idleTask?.cancel()
        idleTask = nil
        reclaimIdleResources()
        actions.unloadSpeechModelIfIdle()
        MeowLog.app.debug("Reclaimed idle memory (reason: \(reason, privacy: .public))")
    }

    private func reclaimIdleResources() {
        actions.purgeImageCaches()
        actions.trimClipboardMemory()
        actions.releaseIdleWindows()
    }
}
