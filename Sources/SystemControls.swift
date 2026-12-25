import AppKit

/// The switches on the System page
@MainActor
final class SystemControls: ObservableObject {
    @Published private(set) var hidesIcons = false
    @Published private(set) var areIconsHidden = false
    @Published private(set) var showsDivider = true
    @Published private(set) var hiddenIconsNote: String?
    @Published private(set) var iconsError: Error?
    
    @Published private(set) var keepsAwake = false
    
    @Published private(set) var showsHiddenFiles = false
    @Published private(set) var isRestartingFinder = false
    @Published private(set) var hiddenFilesError: String?
    
    @Published private(set) var isMicMuted = false
    @Published private(set) var unmutableMics: [String] = []
    
    private let muter = MicrophoneMuter()
    private var hider: MenuBarHider?
    private var awakeActivity: NSObjectProtocol?
    
    /// Turns the switches back on that were on when the app was last open. Needs the menu bar icon to exist.
    func restore(mainButton: @escaping () -> NSStatusBarButton?) {
        let defaults = UserDefaults.standard
        showsDivider = defaults.object(forKey: "SystemShowDivider") as? Bool ?? true
        muter.onUncontrollableChange = { [weak self] names in self?.unmutableMics = names }
        let hider = MenuBarHider(mainButton: mainButton)
        hider.isDividerVisible = showsDivider
        hider.onDividerClick = { [weak self] in self?.toggleIcons() }
        self.hider = hider
        
        refresh()
        if defaults.bool(forKey: "SystemKeepAwake") { setKeepsAwake(true) }
        if defaults.bool(forKey: "SystemMuteMic") { setMicMuted(true) }
        if defaults.bool(forKey: "SystemHideIcons") {
            hidesIcons = true
            hider.addDivider()
            Task {
                // The menu bar takes a moment after launch to put icons in their places
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                await hideIcons(mayAsk: false)
            }
        }
    }
    
    /// Undoes what shouldn't outlast the app. The switches come back at the next launch.
    func shutDown() {
        muter.stop()
        hider?.show()
    }
    
    /// Hidden files can also be changed in Finder itself
    func refresh() {
        if !isRestartingFinder { showsHiddenFiles = HiddenFiles.areShown }
    }
    
    // MARK: - Menu bar icons
    
    func setHidesIcons(_ isOn: Bool) {
        hidesIcons = isOn
        iconsError = nil
        hiddenIconsNote = nil
        UserDefaults.standard.set(isOn, forKey: "SystemHideIcons")
        if isOn {
            hider?.addDivider()
            Task {
                try? await Task.sleep(nanoseconds: 500_000_000)
                await hideIcons()
            }
        } else {
            hider?.removeDivider()
            areIconsHidden = false
        }
    }
    
    func setShowsDivider(_ isOn: Bool) {
        showsDivider = isOn
        hider?.isDividerVisible = isOn
        UserDefaults.standard.set(isOn, forKey: "SystemShowDivider")
    }
    
    /// Shows the hidden icons for a while, or hides them again
    func toggleIcons() {
        guard hidesIcons else { return }
        if areIconsHidden {
            hider?.show()
            areIconsHidden = false
        } else {
            Task { await hideIcons() }
        }
    }
    
    private func hideIcons(mayAsk: Bool = true) async {
        guard hidesIcons, let hider else { return }
        iconsError = nil
        hiddenIconsNote = nil
        do {
            let count = try await hider.hide(mayAsk: mayAsk)
            // It may have been switched off in the meantime
            guard hidesIcons else { return hider.removeDivider() }
            areIconsHidden = hider.isHiding
            if count == 0 { hiddenIconsNote = "Nothing is left of the divider yet. Hold ⌘ and drag icons to its left side." }
        } catch {
            areIconsHidden = false
            iconsError = error
        }
    }
    
    // MARK: - Keep awake
    
    func setKeepsAwake(_ isOn: Bool) {
        if isOn, awakeActivity == nil {
            awakeActivity = ProcessInfo.processInfo.beginActivity(
                options: [.idleSystemSleepDisabled, .idleDisplaySleepDisabled], reason: "Keep Awake is on in Mac ASC"
            )
        } else if !isOn, let activity = awakeActivity {
            ProcessInfo.processInfo.endActivity(activity)
            awakeActivity = nil
        }
        keepsAwake = isOn
        UserDefaults.standard.set(isOn, forKey: "SystemKeepAwake")
    }
    
    // MARK: - Hidden files
    
    func setShowsHiddenFiles(_ isOn: Bool) {
        guard !isRestartingFinder else { return }
        isRestartingFinder = true
        hiddenFilesError = nil
        showsHiddenFiles = isOn
        Task {
            do {
                try await HiddenFiles.setShown(isOn)
            } catch {
                hiddenFilesError = error.localizedDescription
            }
            isRestartingFinder = false
            refresh()
        }
    }
    
    // MARK: - Microphone
    
    func setMicMuted(_ isOn: Bool) {
        isOn ? muter.start() : muter.stop()
        isMicMuted = isOn
        UserDefaults.standard.set(isOn, forKey: "SystemMuteMic")
    }
}
