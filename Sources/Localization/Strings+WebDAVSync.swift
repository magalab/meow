import Foundation

extension L10n {
    static var prefsSectionSync: String { loc("prefs.section.sync") }

    static var webdavEnabledTitle: String { loc("webdav.enabled.title") }
    static var webdavEnabledSubtitle: String { loc("webdav.enabled.subtitle") }
    static var webdavServerSectionTitle: String { loc("webdav.server.section.title") }
    static var webdavServerURL: String { loc("webdav.server.url") }
    static var webdavServerURLPlaceholder: String { loc("webdav.server.url.placeholder") }
    static var webdavUsername: String { loc("webdav.username") }
    static var webdavPassword: String { loc("webdav.password") }
    static var webdavPasswordHint: String { loc("webdav.password.hint") }
    static var webdavRemotePath: String { loc("webdav.remote.path") }
    static var webdavRemotePathPlaceholder: String { loc("webdav.remote.path.placeholder") }
    static var webdavTestConnection: String { loc("webdav.test.connection") }
    static var webdavTestingConnection: String { loc("webdav.testing.connection") }
    static var webdavConnectionSuccess: String { loc("webdav.connection.success") }

    static var webdavAutoSyncTitle: String { loc("webdav.autosync.title") }
    static var webdavAutoSyncSubtitle: String { loc("webdav.autosync.subtitle") }
    static var webdavSyncOnLaunchTitle: String { loc("webdav.synconlaunch.title") }
    static var webdavSyncOnLaunchSubtitle: String { loc("webdav.synconlaunch.subtitle") }

    static var webdavModulesSectionTitle: String { loc("webdav.modules.section.title") }
    static var webdavModulesSecurityNote: String { loc("webdav.modules.security.note") }
    static var webdavModuleAppearance: String { loc("webdav.module.appearance") }
    static var webdavModuleAppearanceDesc: String { loc("webdav.module.appearance.desc") }
    static var webdavModuleHotkeys: String { loc("webdav.module.hotkeys") }
    static var webdavModuleHotkeysDesc: String { loc("webdav.module.hotkeys.desc") }
    static var webdavModuleClipboard: String { loc("webdav.module.clipboard") }
    static var webdavModuleClipboardDesc: String { loc("webdav.module.clipboard.desc") }
    static var webdavModuleAI: String { loc("webdav.module.ai") }
    static var webdavModuleAIDesc: String { loc("webdav.module.ai.desc") }
    static var webdavModuleFileHosting: String { loc("webdav.module.filehosting") }
    static var webdavModuleFileHostingDesc: String { loc("webdav.module.filehosting.desc") }
    static var webdavModuleHealthReminder: String { loc("webdav.module.healthreminder") }
    static var webdavModuleHealthReminderDesc: String { loc("webdav.module.healthreminder.desc") }
    static var webdavModuleKeepAwake: String { loc("webdav.module.keepawake") }
    static var webdavModuleKeepAwakeDesc: String { loc("webdav.module.keepawake.desc") }
    static var webdavModuleSystemMonitor: String { loc("webdav.module.systemmonitor") }
    static var webdavModuleSystemMonitorDesc: String { loc("webdav.module.systemmonitor.desc") }

    static var webdavActionsSectionTitle: String { loc("webdav.actions.section.title") }
    static var webdavSyncNow: String { loc("webdav.action.syncnow") }
    static var webdavSyncing: String { loc("webdav.action.syncing") }
    static var webdavPushAll: String { loc("webdav.action.pushall") }
    static var webdavPullAll: String { loc("webdav.action.pullall") }
    static var webdavOpenBackups: String { loc("webdav.action.openbackups") }
    static var webdavLastSyncedNever: String { loc("webdav.lastsynced.never") }
    static func webdavLastSynced(_ formatted: String) -> String {
        String(format: loc("webdav.lastsynced.format"), formatted)
    }

    static var webdavStatusUpToDate: String { loc("webdav.status.uptodate") }
    static func webdavStatusSynced(pushed: Int, pulled: Int) -> String {
        String(format: loc("webdav.status.synced"), pushed, pulled)
    }

    static var webdavErrorNotConfigured: String { loc("webdav.error.notconfigured") }
    static var webdavErrorInvalidURL: String { loc("webdav.error.invalidurl") }
    static var webdavErrorCredentialUnavailable: String { loc("webdav.error.credentialunavailable") }
    static var webdavErrorNoModulesSelected: String { loc("webdav.error.nomodulesselected") }
    static var webdavErrorRemoteMissing: String { loc("webdav.error.remotemissing") }
}
