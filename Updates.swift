// Updates for the copy downloaded from GitHub, through Sparkle (https://sparkle-project.org). About once a week, and
// whenever the user chooses Check for Updates, Sparkle reads the appcast that each GitHub release carries
// (appcast.xml, made by ./build.sh --notarize). If there's a newer version it shows what's new and, with one click,
// downloads it, checks it's signed with this project's update key, replaces the app and relaunches it.
// The App Sandbox can't replace the app itself, so Sparkle does that in its Installer XPC service
// (SUEnableInstallerLauncherService and the mach-lookup exceptions in desktopcloth-github.entitlements).
// The Mac App Store copy is built with -D APPSTORE (./build.sh --appstore). There the App Store updates the app,
// and apps from the store must not update themselves, so this file compiles to nothing, Sparkle isn't linked and the
// menu has no item.
#if !APPSTORE
import AppKit
import Sparkle

enum Updates {
    private static let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil,
                                                                 userDriverDelegate: nil)

    // On unless the user turned it off in the menu, in Settings (the welcome window) or in Sparkle's own prompt.
    static var checksAutomatically: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    // Called at launch. Sparkle keeps its own schedule (SUScheduledCheckInterval, a week) across launches.
    static func startAutomaticChecks() {
        // Versions up to 1.2.5 checked GitHub themselves and kept the switch under their own key. Carry it over once.
        let defaults = UserDefaults.standard
        if let old = defaults.object(forKey: "checkForUpdatesAutomatically") as? Bool {
            if defaults.object(forKey: "SUEnableAutomaticChecks") == nil { defaults.set(old, forKey: "SUEnableAutomaticChecks") }
            for key in ["checkForUpdatesAutomatically", "lastUpdateCheck", "skippedVersion"] { defaults.removeObject(forKey: key) }
        }
        controller.startUpdater()
    }

    // From the menu: always says what it found, including that this is the latest version.
    static func check() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }
}
#endif
