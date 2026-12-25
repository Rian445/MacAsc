import AppKit

/// Shows or hides hidden files in Finder
enum HiddenFiles {
    private static let finder = "com.apple.finder"
    private static let key = "AppleShowAllFiles"
    
    enum Failure: LocalizedError {
        case finderBusy
        var errorDescription: String? { "Finder is busy, for example copying files. Try again when it's done." }
    }
    
    /// Read from Finder itself, which also changes it when the user presses ⌘⇧.
    static var areShown: Bool {
        CFPreferencesAppSynchronize(finder as CFString)
        let value = CFPreferencesCopyAppValue(key as CFString, finder as CFString)
        return (value as? Bool) ?? ["1", "true", "yes"].contains((value as? String)?.lowercased())
    }
    
    /// Finder only reads this setting when it starts. It is asked to quit rather than killed, so it can
    /// refuse while copying files, and it reopens its windows afterwards.
    @MainActor
    static func setShown(_ isShown: Bool) async throws {
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: finder).first
        if let running {
            running.terminate()
            for _ in 0..<50 where !running.isTerminated {
                try await Task.sleep(nanoseconds: 100_000_000)
            }
            guard running.isTerminated else { throw Failure.finderBusy }
        }
        // Written while Finder is closed, or it would save its old value over it when quitting
        CFPreferencesSetAppValue(key as CFString, isShown as CFBoolean, finder as CFString)
        CFPreferencesAppSynchronize(finder as CFString)
        
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: finder) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }
}
