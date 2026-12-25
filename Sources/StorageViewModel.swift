import SwiftUI
import Combine
import AppKit
import UniformTypeIdentifiers
@preconcurrency import UserNotifications

@MainActor
class StorageViewModel: ObservableObject {
    // MARK: - Published Properties
    @Published var internalDrive: DriveInfo?
    @Published var externalDrives: [DriveInfo] = []
    @Published var appItems: [AppItem] = []
    @Published var storageBreakdown = StorageBreakdown()
    @Published var driveBreakdowns: [String: StorageBreakdown] = [:]
    @Published var pinnedFolders: [PinnedFolder] = []
    @Published var isScanning = false
    @Published var lastScanTime: Date?
    @Published var isMoleInstalled = false
    @Published var customCommands: [TerminalCommand] = []
    @Published var runningCommandIds: Set<UUID> = []
    @Published var quickNotes: [QuickNote] = []
    @Published var appBundleSize: Int64 = 0
    @Published var appSettingsSize: Int64 = 0
    @Published var appCommandsSize: Int64 = 0
    @Published var appNotesSize: Int64 = 0
    @Published var appGeneralSettingsSize: Int64 = 0
    @Published var isAntigravityInstalled = false
    @Published var enableDiskInsight = true
    @Published var enableCustomCommands = true
    @Published var enableQuickNotes = true
    @Published var enableScreenRecorder = true
    @Published var enableTimeTracker = true
    @Published var enableSystem = true
    let system = SystemControls()
    @Published var isNotificationAuthorized: Bool = true
    @Published var tabOrder: [Int] = StorageViewModel.allTabIds
    @Published var timeEvents: [TimeEvent] = []
    @Published var timeEventFolderOrder: [String] = []
    @Published var tabShortcuts: [Int: TabShortcut] = [:]
    @Published var customCommandFolderOrder: [String] = []
    @Published var quickNoteFolderOrder: [String] = []
    @Published var selectedLogo: String = "walter"
    @Published var selectedRecordLogo: String = "phoenix"
    @Published var appTheme: AppTheme = .whiteDotted
    
    // Antigravity Usage Quotas
    @Published var agyUsageGroups: [AgyUsageGroup] = []
    @Published var agyUsageQuotas: [AgyUsageQuota] = []
    @Published var isFetchingAgyUsage: Bool = false
    @Published var agyUsageLastFetched: Date? = nil
    @Published var agyUsageError: String? = nil
    
    // Screen Recorder state variables
    @Published var screenRecordResolution: String = "native"
    @Published var screenRecordCaptureMode: String = "fullscreen"
    @Published var screenRecordSavePath: String = "~/Desktop"
    @Published var screenRecordMicEnabled: Bool = false
    @Published var screenRecordFps: Int = 60
    @Published var screenRecordQuality: String = "balanced"
    enum RecordingPhase {
        case idle, starting, recording, saving
    }
    @Published var recordingPhase: RecordingPhase = .idle
    @Published var recordingError: Error? = nil
    /// Recent recordings that a 1080p copy can be made of
    @Published var compressibleRecordings: Set<URL> = []
    /// The recording being compressed, and how much of it is done
    @Published var compression: (url: URL, progress: Double)? = nil
    /// Whether the recorder page is on screen, where the area selection is also shown
    var isRecorderVisible = false
    var isRecording: Bool { recordingPhase == .recording || recordingPhase == .saving }
    @Published var isRecordingPaused: Bool = false
    @Published var recordingDuration: TimeInterval = 0
    @Published var recentRecordings: [URL] = []
    
    private let recorder = ScreenRecorder()
    private var compressor: RecordingCompressor? = nil
    private var recordingTimer: AnyCancellable? = nil
    private var recordingStartTime: Date? = nil
    private var accumulatedDuration: TimeInterval = 0
    private var antigravityPath: String? = nil
    
    // MARK: - Dependencies & Listeners
    private let storageManager = StorageManager()
    private var cancellables = Set<AnyCancellable>()
    private var runningCommandsTimer: AnyCancellable? = nil
    
    init() {
        // Load tweak settings
        loadTweakSettings()
        // Listen to macOS notifications for physical volume changes
        setupVolumeMonitor()
        // Load custom pinned folders
        loadPinnedFolders()
        // Load custom terminal commands
        loadCustomCommands()
        // Load quick notes
        loadQuickNotes()
        // Load cached storage breakdown
        loadStorageBreakdown()
        // Run initial scans
        refresh()
    }
    
    /// Loads the Tweak settings for enabling/disabling dashboard tabs, custom tab ordering, and sort preferences
    private func loadTweakSettings() {
        SettingsBackup.repairStoredTypes(in: .standard)
        let savedTheme = AppTheme(rawValue: UserDefaults.standard.string(forKey: "SelectedAppTheme") ?? "") ?? .whiteDotted
        self.appTheme = savedTheme
        DS.currentTheme = savedTheme
        loadTabVisibility()
        
        self.customCommandFolderOrder = UserDefaults.standard.stringArray(forKey: "CustomCommandFolderOrder") ?? []
        self.quickNoteFolderOrder = UserDefaults.standard.stringArray(forKey: "QuickNoteFolderOrder") ?? []
        
        self.tabOrder = Self.normalizedTabOrder(UserDefaults.standard.array(forKey: "DashboardTabOrder") as? [Int] ?? [])
        
        self.selectedLogo = UserDefaults.standard.string(forKey: "SelectedLogo") ?? "walter"
        self.selectedRecordLogo = UserDefaults.standard.string(forKey: "SelectedRecordLogo") ?? "phoenix"
        NotificationCenter.default.post(name: Notification.Name("UpdateMenuBarIcon"), object: nil)
        
        loadTabShortcuts()
        loadScreenRecorderPreferences()
        loadTimeEvents()
    }
    
    private func loadTabVisibility() {
        self.enableDiskInsight = UserDefaults.standard.object(forKey: "TweakDiskInsight") as? Bool ?? true
        self.enableCustomCommands = UserDefaults.standard.object(forKey: "TweakCustomCommands") as? Bool ?? true
        self.enableQuickNotes = UserDefaults.standard.object(forKey: "TweakQuickNote") as? Bool ?? true
        self.enableScreenRecorder = UserDefaults.standard.object(forKey: "TweakScreenRecorder") as? Bool ?? true
        self.enableTimeTracker = UserDefaults.standard.object(forKey: "TweakTimeTracker") as? Bool ?? true
        self.enableSystem = UserDefaults.standard.object(forKey: "TweakSystem") as? Bool ?? true
    }
    
    /// IDs of the available tabs. 3 belonged to the removed AI chat; the other IDs keep their numbers
    /// because saved tab orders, shortcuts and backups refer to them.
    nonisolated static let allTabIds = [0, 1, 2, 4, 5, 6]
    
    /// Drops unknown tabs from a saved order and appends any that are missing
    nonisolated static func normalizedTabOrder(_ saved: [Int]) -> [Int] {
        let known = saved.filter { allTabIds.contains($0) }
        return known + allTabIds.filter { !known.contains($0) }
    }
    
    // MARK: - Command & Note Folders
    
    enum FolderSection {
        case commands, notes
    }
    
    func folderTree(in section: FolderSection) -> [FolderNode] {
        switch section {
        case .commands: return FolderTree.build(from: customCommands, order: customCommandFolderOrder)
        case .notes: return FolderTree.build(from: quickNotes, order: quickNoteFolderOrder)
        }
    }
    
    func moveFolder(_ path: String, by offset: Int, in section: FolderSection) {
        switch section {
        case .commands: FolderTree.move(path, by: offset, items: customCommands, order: &customCommandFolderOrder)
        case .notes: FolderTree.move(path, by: offset, items: quickNotes, order: &quickNoteFolderOrder)
        }
        saveFolders(in: section)
    }
    
    func deleteFolder(_ path: String, deleteContents: Bool, in section: FolderSection) {
        switch section {
        case .commands: FolderTree.delete(path, deleteContents: deleteContents, items: &customCommands, order: &customCommandFolderOrder)
        case .notes: FolderTree.delete(path, deleteContents: deleteContents, items: &quickNotes, order: &quickNoteFolderOrder)
        }
        saveFolders(in: section)
    }
    
    /// Moves a folder into another one ("" is the top level)
    func nestFolder(_ path: String, into parent: String, in section: FolderSection) {
        switch section {
        case .commands: FolderTree.nest(path, into: parent, items: &customCommands, order: &customCommandFolderOrder)
        case .notes: FolderTree.nest(path, into: parent, items: &quickNotes, order: &quickNoteFolderOrder)
        }
        saveFolders(in: section)
    }
    
    /// Moves a folder one level up
    func unnestFolder(_ path: String, in section: FolderSection) {
        guard path.contains("/") else { return }
        nestFolder(path, into: FolderTree.parent(of: FolderTree.parent(of: path)), in: section)
    }
    
    func moveItem(id: UUID, by offset: Int, in section: FolderSection) {
        switch section {
        case .commands: FolderTree.moveItem(id: id, by: offset, in: &customCommands)
        case .notes: FolderTree.moveItem(id: id, by: offset, in: &quickNotes)
        }
        saveFolders(in: section)
    }
    
    private func saveFolders(in section: FolderSection) {
        switch section {
        case .commands:
            saveCustomCommands()
            UserDefaults.standard.set(customCommandFolderOrder, forKey: "CustomCommandFolderOrder")
        case .notes:
            saveQuickNotes()
            UserDefaults.standard.set(quickNoteFolderOrder, forKey: "QuickNoteFolderOrder")
        }
    }
    
    /// Moves a tab up in the display order
    func moveTabUp(at index: Int) {
        guard index > 0 && index < tabOrder.count else { return }
        tabOrder.swapAt(index, index - 1)
        saveTabOrder()
    }
    
    /// Moves a tab down in the display order
    func moveTabDown(at index: Int) {
        guard index >= 0 && index < tabOrder.count - 1 else { return }
        tabOrder.swapAt(index, index + 1)
        saveTabOrder()
    }
    
    /// Resets tab display order to default
    func resetTabOrder() {
        tabOrder = Self.allTabIds
        saveTabOrder()
    }
    
    /// Persists tabOrder to UserDefaults
    func saveTabOrder() {
        UserDefaults.standard.set(tabOrder, forKey: "DashboardTabOrder")
    }

    // MARK: - Tab Keyboard Shortcuts
    
    /// Loads saved tab keyboard shortcuts or initializes defaults
    func loadTabShortcuts() {
        if let data = UserDefaults.standard.data(forKey: "TabKeyboardShortcuts"),
           let saved = try? JSONDecoder().decode([String: TabShortcut].self, from: data) {
            var map: [Int: TabShortcut] = [:]
            for (k, v) in saved {
                if let id = Int(k), Self.allTabIds.contains(id) { map[id] = v }
            }
            // Self-healing default shortcut injection for Screen Recorder and Time Tracker tabs
            if map[4] == nil {
                let cmdModifier = NSEvent.ModifierFlags.command.rawValue
                map[4] = TabShortcut(key: "5", modifiers: cmdModifier)
            }
            if map[5] == nil {
                let cmdModifier = NSEvent.ModifierFlags.command.rawValue
                map[5] = TabShortcut(key: "6", modifiers: cmdModifier)
            }
            if map[6] == nil {
                // ⌘4 is free unless the user gave it to another tab
                let shortcut = TabShortcut(key: "4", modifiers: NSEvent.ModifierFlags.command.rawValue)
                map[6] = map.values.contains(shortcut) ? TabShortcut(key: "7", modifiers: shortcut.modifiers) : shortcut
            }
            self.tabShortcuts = map
        } else {
            resetTabShortcutsToDefault()
        }
    }
    
    /// Resets tab shortcuts to default (Cmd+1 for Disk, Cmd+2 for Commands, Cmd+3 for Notes, Cmd+5 for Recorder, Cmd+6 for Time Tracker, Cmd+4 for System)
    func resetTabShortcutsToDefault() {
        let cmdModifier = NSEvent.ModifierFlags.command.rawValue
        self.tabShortcuts = [
            0: TabShortcut(key: "1", modifiers: cmdModifier),
            1: TabShortcut(key: "2", modifiers: cmdModifier),
            2: TabShortcut(key: "3", modifiers: cmdModifier),
            4: TabShortcut(key: "5", modifiers: cmdModifier),
            5: TabShortcut(key: "6", modifiers: cmdModifier),
            6: TabShortcut(key: "4", modifiers: cmdModifier)
        ]
        saveTabShortcuts()
    }
    
    /// Saves tab keyboard shortcuts to UserDefaults
    func saveTabShortcuts() {
        var strMap: [String: TabShortcut] = [:]
        for (k, v) in tabShortcuts {
            strMap[String(k)] = v
        }
        if let encoded = try? JSONEncoder().encode(strMap) {
            UserDefaults.standard.set(encoded, forKey: "TabKeyboardShortcuts")
        }
    }
    
    /// Sets or updates the shortcut for a tab
    func setTabShortcut(tabId: Int, key: String, modifiers: UInt) {
        let cleanKey = key.lowercased()
        self.tabShortcuts[tabId] = TabShortcut(key: cleanKey, modifiers: modifiers)
        saveTabShortcuts()
    }

    /// Reads the remaining Antigravity quota from the `agy` CLI
    func fetchAgyUsage() {
        guard let path = antigravityPath else {
            agyUsageError = "Antigravity CLI (agy) not found."
            return
        }
        isFetchingAgyUsage = true
        agyUsageError = nil
        
        Task {
            defer { isFetchingAgyUsage = false }
            do {
                let (data, usage) = try await Task.detached(priority: .userInitiated) {
                    let data = try Shell.output(of: path, ["--output-format", "json", "-p", "/usage"], environment: Shell.environment())
                    return (data, AntigravityQuota.parse(data))
                }.value
                guard !usage.quotas.isEmpty || !usage.groups.isEmpty else {
                    let output = String(decoding: data, as: UTF8.self)
                    let isError = output.contains("unexpected argument") || output.contains("Error")
                    agyUsageError = isError ? output.trimmingCharacters(in: .whitespacesAndNewlines) : "No quota limits returned by agy."
                    return
                }
                agyUsageGroups = usage.groups
                agyUsageQuotas = usage.quotas
                agyUsageLastFetched = Date()
            } catch {
                agyUsageError = "Failed to run agy /usage: \(error.localizedDescription)"
            }
        }
    }
    
    /// Shows or hides a dashboard tab
    func setTweak(_ key: String, value: Bool) {
        UserDefaults.standard.set(value, forKey: key)
        loadTabVisibility()
        if key == "TweakTimeTracker" {
            checkAndProcessRestartTimers()
            checkAndNotifyUpcomingEvents()
        }
    }
    
    /// Switches the app-wide UI theme and persists the choice
    func setAppTheme(_ theme: AppTheme) {
        DS.currentTheme = theme
        appTheme = theme
        UserDefaults.standard.set(theme.rawValue, forKey: "SelectedAppTheme")
    }
    
    // MARK: - Intent Methods
    
    /// Triggers a full storage and file scan asynchronously
    func refresh() {
        guard !isScanning else { return }
        isScanning = true
        
        // Check for mo/mole installation
        checkMoleInstallation()
        // Look for the Antigravity CLI in the background and refresh its quota if installed
        Task {
            antigravityPath = await Task.detached { AntigravityQuota.locateCLI() }.value
            isAntigravityInstalled = antigravityPath != nil
            if isAntigravityInstalled { fetchAgyUsage() }
        }
        
        // Scan pinned folder sizes in background
        scanPinnedFolderSizes()
        
        Task {
            // 1. Instantly get drive info
            let drives = storageManager.fetchDrives()
            self.internalDrive = drives.first(where: { $0.isInternal })
            self.externalDrives = drives.filter { !$0.isInternal }
            
            // 2. Perform background scans for apps and files concurrently
            async let apps = storageManager.scanApplications()
            async let breakdown = storageManager.scanFilesAndCategories()
            
            let scannedApps = await apps
            var scannedBreakdown = await breakdown
            
            // Set the appsSize for the internal drive
            scannedBreakdown.appsSize = scannedApps.reduce(0) { $0 + $1.size }
            
            // 3. Scan external drives breakdown concurrently
            var extBreakdowns: [String: StorageBreakdown] = [:]
            for drive in self.externalDrives {
                let driveURL = URL(fileURLWithPath: drive.path)
                let extBreakdown = await storageManager.scanDriveBreakdown(at: driveURL)
                extBreakdowns[drive.path] = extBreakdown
            }
            
            // 4. Update state on MainActor
            self.appItems = scannedApps
            self.storageBreakdown = scannedBreakdown
            self.saveStorageBreakdown()
            self.driveBreakdowns = extBreakdowns
            self.isScanning = false
            self.lastScanTime = Date()
        }
    }
    
    /// Unmounts and ejects an external drive safely
    func eject(drive: DriveInfo) {
        guard !drive.isInternal else { return }
        let url = URL(fileURLWithPath: drive.path)
        
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: url)
            NSLog("Volume successfully ejected: \(drive.name)")
            self.refreshDrivesOnly()
        } catch {
            NSLog("Failed to eject volume: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Private Helpers
    
    private func setupVolumeMonitor() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        
        Publishers.Merge3(
            workspaceCenter.publisher(for: NSWorkspace.didMountNotification),
            workspaceCenter.publisher(for: NSWorkspace.didUnmountNotification),
            workspaceCenter.publisher(for: NSWorkspace.didRenameVolumeNotification)
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in
            self?.refreshDrivesOnly()
        }
        .store(in: &cancellables)
    }
    
    private func refreshDrivesOnly() {
        let drives = storageManager.fetchDrives()
        self.internalDrive = drives.first(where: { $0.isInternal })
        self.externalDrives = drives.filter { !$0.isInternal }
    }
    
    // MARK: - Stored Values
    
    private func store<Value: Encodable>(_ value: Value, forKey key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
    
    private func stored<Value: Decodable>(_ type: Value.Type, forKey key: String) -> Value? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
    
    // MARK: - Pinned Folders Management
    
    /// Launches an NSOpenPanel directory picker to select and pin a directory.
    func addPinnedFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: NSHomeDirectory())
        panel.message = "Choose a folder to pin for quick storage analysis"
        
        // Force the app to become active so the file picker gets focus immediately
        NSApp.activate(ignoringOtherApps: true)
        // Elevate window level so it floats above other windows
        panel.level = .floating
        
        if panel.runModal() == .OK {
            if let url = panel.url {
                let path = url.path
                // Prevent duplicate paths
                if !pinnedFolders.contains(where: { $0.path == path }) {
                    let folder = PinnedFolder(name: url.lastPathComponent, path: path)
                    self.pinnedFolders.append(folder)
                    self.savePinnedFolders()
                    self.scanPinnedFolderSizes()
                }
            }
        }
    }
    
    /// Unpins a directory by ID
    func removePinnedFolder(id: UUID) {
        pinnedFolders.removeAll { $0.id == id }
        savePinnedFolders()
    }
    
    /// Refreshes the byte size of all pinned folders asynchronously
    func scanPinnedFolderSizes() {
        Task {
            for folder in pinnedFolders {
                let size = await storageManager.getDirectorySizeAsync(at: URL(fileURLWithPath: folder.path))
                // Look the folder up again: it may have been unpinned during the scan
                if let index = pinnedFolders.firstIndex(where: { $0.id == folder.id }), pinnedFolders[index].size != size {
                    pinnedFolders[index].size = size
                }
            }
            savePinnedFolders()
        }
    }
    
    /// Opens the specified folder directly in Finder
    func openFolder(path: String) {
        let url = URL(fileURLWithPath: path)
        // First try standard URL opening. If it fails, fall back to explicit Finder viewer selection.
        if !NSWorkspace.shared.open(url) {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: path)
        }
    }
    
    /// Save custom pinned folders to UserDefaults
    private func savePinnedFolders() {
        store(pinnedFolders, forKey: "PinnedFolders")
    }
    
    /// Load custom pinned folders from UserDefaults
    private func loadPinnedFolders() {
        pinnedFolders = stored([PinnedFolder].self, forKey: "PinnedFolders") ?? pinnedFolders
    }
    
    // MARK: - Mole Utility Methods
    
    /// Helper to find the active path of the mo/mole binary
    private func getMoleBinaryPath() -> String? {
        let commonPaths = [
            "/opt/homebrew/bin/mo",
            "/usr/local/bin/mo",
            "/usr/bin/mo",
            "/bin/mo",
            "\(NSHomeDirectory())/.local/bin/mo"
        ]
        return commonPaths.first { FileManager.default.fileExists(atPath: $0) }
    }
    
    /// Checks if the mole/mo utility is installed on the user's system
    func checkMoleInstallation() {
        self.isMoleInstalled = (getMoleBinaryPath() != nil)
    }
    
    /// Launches the macOS Terminal app and runs the interactive `mo` command using a temporary executable .command file
    func runMole() {
        guard let binaryPath = getMoleBinaryPath() else { return }
        
        Shell.openInTerminal(named: "clean_with_mole.command", script: """
        #!/bin/bash
        "\(binaryPath)"
        exec $SHELL
        """)
    }
    
    /// Opens the official Mole GitHub repository in the browser
    func downloadMole() {
        if let url = URL(string: "https://github.com/tw93/mole") {
            NSWorkspace.shared.open(url)
        }
    }
    
    // MARK: - Custom Terminal Commands
    
    /// Active background processes for silent custom commands
    private var silentProcessMap: [UUID: Process] = [:]
    
    /// Adds a new terminal command and persists it
    func addCustomCommand(name: String, command: String, folder: String?, tag: String?, runSilent: Bool = false) {
        guard !name.isEmpty, !command.isEmpty else { return }
        let newCmd = TerminalCommand(id: UUID(), name: name, command: command, folder: FolderTree.clean(folder), tag: FolderTree.clean(tag), runSilent: runSilent)
        self.customCommands.append(newCmd)
        saveCustomCommands()
    }
    
    /// Updates an existing terminal command details and persists it
    func updateCustomCommand(id: UUID, name: String, command: String, folder: String?, tag: String?, runSilent: Bool = false) {
        guard !name.isEmpty, !command.isEmpty else { return }
        if let idx = customCommands.firstIndex(where: { $0.id == id }) {
            customCommands[idx].name = name
            customCommands[idx].command = command
            customCommands[idx].folder = FolderTree.clean(folder)
            customCommands[idx].tag = FolderTree.clean(tag)
            customCommands[idx].runSilent = runSilent
            saveCustomCommands()
        }
    }
    
    /// Removes a custom command by ID
    func removeCustomCommand(id: UUID) {
        customCommands.removeAll { $0.id == id }
        saveCustomCommands()
    }
    
    /// Executes a custom command inside a temporary shell script in Terminal or silently in background
    func runCustomCommand(_ cmd: TerminalCommand) {
        // If configured to run in Silent Mode, execute in background via Process without opening Terminal
        if cmd.runSilent == true {
            if silentProcessMap[cmd.id] != nil { return } // Already running
            
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = ["-c", cmd.command]
            process.environment = Shell.environment()
            process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
            
            process.terminationHandler = { [weak self] _ in
                DispatchQueue.main.async {
                    self?.runningCommandIds.remove(cmd.id)
                    self?.silentProcessMap.removeValue(forKey: cmd.id)
                }
            }
            
            self.silentProcessMap[cmd.id] = process
            self.runningCommandIds.insert(cmd.id)
            
            do {
                try process.run()
            } catch {
                self.runningCommandIds.remove(cmd.id)
                self.silentProcessMap.removeValue(forKey: cmd.id)
                NSLog("Failed to run silent command \(cmd.name): \(error.localizedDescription)")
            }
            return
        }
        
        do {
            let fileURL = try Shell.writeCommandFile(named: "custom_command_\(cmd.id.uuidString).command", script: """
            #!/bin/bash
            \(cmd.command)
            exec $SHELL
            """)
            
            // Add to running IDs immediately
            self.runningCommandIds.insert(cmd.id)
            
            if let tag = cmd.tag, !tag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let allowedChars = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
                let cleanTag = tag.components(separatedBy: allowedChars.inverted).joined().trimmingCharacters(in: .whitespacesAndNewlines)
                
                if !cleanTag.isEmpty {
                    // AppleScript to search for a tab with cleanTag as title and execute the script inside it.
                    // If not found, runs the script in a new tab/window and sets its custom title.
                    let appleScript = """
                    tell application "Terminal"
                        activate
                        set foundTab to missing value
                        repeat with w in windows
                            repeat with t in tabs of w
                                try
                                    if custom title of t is "\(cleanTag)" then
                                        set foundTab to t
                                        exit repeat
                                    end if
                                end try
                            end repeat
                            if foundTab is not missing value then exit repeat
                        end repeat
                        
                        if foundTab is not missing value then
                            do script "\(fileURL.path)" in foundTab
                        else
                            set newTab to (do script "\(fileURL.path)")
                            delay 0.5
                            set custom title of newTab to "\(cleanTag)"
                        end if
                    end tell
                    """
                    
                    let process = Process()
                    process.launchPath = "/usr/bin/osascript"
                    process.arguments = ["-e", appleScript]
                    try process.run()
                } else {
                    NSWorkspace.shared.open(fileURL)
                }
            } else {
                // Launch the command file in Terminal normally (opens a new window)
                NSWorkspace.shared.open(fileURL)
            }
            
            // Trigger a scan check after a short delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.checkRunningCommands()
            }
        } catch {
            NSLog("Failed to run custom command: \(error.localizedDescription)")
        }
    }
    
    /// Launches an interactive macOS Terminal window to update Mac ASC via Homebrew
    func runUpdateInTerminal() {
        Shell.openInTerminal(named: "macasc_update.command", script: #"""
        #!/bin/bash
        clear
        echo "🚀 ======================================="
        echo "   Updating Mac ASC via Homebrew"
        echo "   ======================================="
        echo ""
        export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
        
        if ! command -v brew &> /dev/null; then
            echo "❌ Error: Homebrew ('brew') was not found on your system."
            echo "Please install Homebrew from https://brew.sh to use this updater."
            echo ""
            exec $SHELL
            exit 1
        fi
        
        echo "🛑 Step 1/4: Quitting running Mac ASC app to prepare for update..."
        killall "Mac ASC" 2>/dev/null || pkill -f "Mac ASC" 2>/dev/null || true
        sleep 1
        echo "   App quit successfully."
        echo ""
        
        echo "📦 Step 2/4: Updating tap repository..."
        TAP_DIR="$(brew --repo 2>/dev/null)/Library/Taps/rian445/homebrew-macasc"
        if [ -d "$TAP_DIR" ]; then
            git -C "$TAP_DIR" pull --quiet 2>/dev/null || true
        else
            brew tap Rian445/MacAsc https://github.com/Rian445/MacAsc.git
        fi
        echo ""
        
        echo "🔐 Step 3/4: Trusting tap..."
        brew trust rian445/macasc 2>/dev/null || true
        echo ""
        
        echo "⚡ Step 4/4: Installing / Upgrading Mac ASC Cask..."
        brew reinstall --cask macasc 2>/dev/null || brew upgrade --cask --force macasc 2>/dev/null || brew install --cask --force macasc
        echo ""
        
        echo -e "\033[1;36m  __  __   _    ____     _    ____   ____ \033[0m"
        echo -e "\033[1;36m |  \/  | / \  / ___|   / \  / ___| / ___|\033[0m"
        echo -e "\033[1;36m | |\/| |/ _ \| |      / _ \ \___ \| |    \033[0m"
        echo -e "\033[1;36m | |  | / ___ \ |___  / ___ \ ___) | |___ \033[0m"
        echo -e "\033[1;36m |_|  |/_/   \_\_____/_/   \_\____/ \____|\033[0m"
        echo -e "\033[1;32m  _   _ ____  ____    _  _____ _____ ____  \033[0m"
        echo -e "\033[1;32m | | | |  _ \|  _ \  / \|_   _| ____|  _ \ \033[0m"
        echo -e "\033[1;32m | | | | |_) | | | |/ _ \ | | |  _| | | | |\033[0m"
        echo -e "\033[1;32m | |_| |  __/| |_| / ___ \| | | |___| |_| |\033[0m"
        echo -e "\033[1;32m  \___/|_|   |____/_/   \_\_| |_____|____/ \033[0m"
        echo ""
        echo "  ======================================================="
        echo "   🎉 Mac ASC has been successfully updated! 🎉"
        echo "   Previous app was quit. Restarting Mac ASC now..."
        echo "   (You can close this Terminal window at any time)"
        echo "  ======================================================="
        echo ""
        echo "🚀 Relaunching Mac ASC..."
        open -a "Mac ASC" 2>/dev/null || open /Applications/"Mac ASC.app" 2>/dev/null || true
        echo ""
        exec $SHELL
        """#)
    }
    
    /// Stops one command, whether it runs silently or in Terminal
    func stopCustomCommand(id: UUID) {
        runningCommandIds.remove(id)
        silentProcessMap.removeValue(forKey: id)?.terminate()
        interruptTerminalCommands(matching: ["custom_command_\(id.uuidString).command"])
    }
    
    /// Stops every command started by this app
    func stopAllRunningCommands() {
        runningCommandIds.removeAll()
        silentProcessMap.values.forEach { $0.terminate() }
        silentProcessMap.removeAll()
        interruptTerminalCommands(matching: ["custom_command_", "clean_with_mole.command"])
    }
    
    private func interruptTerminalCommands(matching patterns: [String]) {
        Task {
            await Task.detached(priority: .userInitiated) { Shell.interruptProcesses(matching: patterns) }.value
            try? await Task.sleep(nanoseconds: 500_000_000)
            checkRunningCommands()
        }
    }
    
    /// Updates which custom commands are currently running
    func checkRunningCommands() {
        guard !customCommands.isEmpty || !runningCommandIds.isEmpty else { return }
        Task {
            let terminalIds = await Task.detached(priority: .utility) { Shell.runningCommandIds() }.value
            let running = terminalIds.union(silentProcessMap.filter { $0.value.isRunning }.keys)
            // Publishing redraws the whole window, so only do it on a real change
            if running != runningCommandIds { runningCommandIds = running }
        }
    }
    
    /// Starts a recurring timer to poll running commands every 2 seconds while DropdownView is visible
    func startMonitoringRunningCommands() {
        guard runningCommandsTimer == nil else { return }
        // Run initial check immediately
        checkRunningCommands()
        // Then poll every 2 seconds
        runningCommandsTimer = Timer.publish(every: 2.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.checkRunningCommands()
            }
    }
    
    /// Stops the recurring background monitoring timer
    func stopMonitoringRunningCommands() {
        runningCommandsTimer?.cancel()
        runningCommandsTimer = nil
    }
    
    /// Scans the size of the app itself and its local settings/plist storage
    func scanAppSelfSizes() {
        Task.detached(priority: .background) {
            let fileManager = FileManager.default
            
            // 1. App Bundle Size (.app folder size)
            let bundlePath = Bundle.main.bundlePath
            let bundleURL = URL(fileURLWithPath: bundlePath)
            var computedBundleSize: Int64 = 0
            
            let keys: [URLResourceKey] = [.fileSizeKey, .isRegularFileKey]
            if let enumerator = fileManager.enumerator(
                at: bundleURL,
                includingPropertiesForKeys: keys,
                options: []
            ) {
                while let fileURL = enumerator.nextObject() as? URL {
                    if let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                       values.isRegularFile == true {
                        computedBundleSize += Int64(values.fileSize ?? 0)
                    }
                }
            }
            
            // 2. App Settings plist size (~/Library/Preferences/com.rian445.MacASC.plist)
            let homeDir = fileManager.homeDirectoryForCurrentUser
            let plistURL = homeDir.appendingPathComponent("Library/Preferences/com.rian445.MacASC.plist")
            var computedSettingsSize: Int64 = 0
            if let attributes = try? fileManager.attributesOfItem(atPath: plistURL.path),
               let sizeVal = attributes[.size] as? Int64 {
                computedSettingsSize = sizeVal
            }
            
            // 3. User Data Breakdown from UserDefaults
            let commandsData = UserDefaults.standard.data(forKey: "CustomCommands")
            let computedCommandsSize = Int64(commandsData?.count ?? 0)
            
            let notesData = UserDefaults.standard.data(forKey: "QuickNotes")
            let computedNotesSize = Int64(notesData?.count ?? 0)
            
            let computedGeneralSettingsSize = max(0, computedSettingsSize - computedCommandsSize - computedNotesSize)
            
            // Create immutable copies to capture safely in Sendable closure
            let finalBundleSize = computedBundleSize
            let finalSettingsSize = computedSettingsSize
            let finalCommandsSize = computedCommandsSize
            let finalNotesSize = computedNotesSize
            let finalGeneralSettingsSize = computedGeneralSettingsSize
            
            // Post update back to the main thread
            await MainActor.run {
                self.appBundleSize = finalBundleSize
                self.appSettingsSize = finalSettingsSize
                self.appCommandsSize = finalCommandsSize
                self.appNotesSize = finalNotesSize
                self.appGeneralSettingsSize = finalGeneralSettingsSize
            }
        }
    }
    
    /// Save custom commands to UserDefaults
    private func saveCustomCommands() {
        store(customCommands, forKey: "CustomCommands")
    }
    
    /// Load custom commands from UserDefaults
    private func loadCustomCommands() {
        customCommands = stored([TerminalCommand].self, forKey: "CustomCommands") ?? customCommands
    }
    
    // MARK: - Quick Notes Methods
    
    /// Adds a new quick note and persists it
    func addQuickNote(title: String, content: String, folder: String?) {
        guard !title.isEmpty, !content.isEmpty else { return }
        let newNote = QuickNote(id: UUID(), title: title, content: content, dateCreated: Date(), folder: FolderTree.clean(folder))
        self.quickNotes.append(newNote)
        saveQuickNotes()
    }
    
    /// Updates an existing quick note details and persists it
    func updateQuickNote(id: UUID, title: String, content: String, folder: String?) {
        guard !title.isEmpty, !content.isEmpty else { return }
        if let idx = quickNotes.firstIndex(where: { $0.id == id }) {
            quickNotes[idx].title = title
            quickNotes[idx].content = content
            quickNotes[idx].folder = FolderTree.clean(folder)
            saveQuickNotes()
        }
    }
    
    /// Removes a quick note by ID
    func removeQuickNote(id: UUID) {
        quickNotes.removeAll { $0.id == id }
        saveQuickNotes()
    }
    
    /// Save quick notes to UserDefaults
    private func saveQuickNotes() {
        store(quickNotes, forKey: "QuickNotes")
    }
    
    /// Load quick notes from UserDefaults
    private func loadQuickNotes() {
        quickNotes = stored([QuickNote].self, forKey: "QuickNotes") ?? quickNotes
    }
    
    /// Save storage breakdown cache to UserDefaults
    private func saveStorageBreakdown() {
        store(storageBreakdown, forKey: "CachedStorageBreakdown")
    }
    
    /// Load storage breakdown cache from UserDefaults
    private func loadStorageBreakdown() {
        storageBreakdown = stored(StorageBreakdown.self, forKey: "CachedStorageBreakdown") ?? storageBreakdown
    }
    
    // MARK: - Settings Backup & Restore Utility
    
    /// Exports all user settings, tab sorting order, folder sorting orders, pinned folders, commands, notes, time events, and tweaks to a JSON file
    func backupUserSettings() {
        let exportDict = SettingsBackup.export(from: .standard)
        
        let savePanel = NSSavePanel()
        savePanel.title = "Export Settings Backup"
        savePanel.allowedContentTypes = [UTType.json]
        savePanel.nameFieldStringValue = "macasc_backup.json"
        
        if savePanel.runModal() == .OK, let url = savePanel.url {
            do {
                let encoder = JSONEncoder()
                encoder.outputFormatting = .prettyPrinted
                let jsonData = try encoder.encode(exportDict)
                try jsonData.write(to: url)
            } catch {
                NSLog("Failed to write settings backup: \(error.localizedDescription)")
            }
        }
    }
    
    /// Imports a JSON settings backup file, decoding and updating Preferences, tab ordering, folder ordering, and UI state
    func restoreUserSettings() {
        let openPanel = NSOpenPanel()
        openPanel.title = "Import Settings Backup"
        openPanel.allowedContentTypes = [UTType.json]
        openPanel.canChooseFiles = true
        openPanel.canChooseDirectories = false
        openPanel.allowsMultipleSelection = false
        
        if openPanel.runModal() == .OK, let url = openPanel.url {
            do {
                let data = try Data(contentsOf: url)
                let decoder = JSONDecoder()
                let importDict = try decoder.decode([String: String].self, from: data)
                
                SettingsBackup.restore(importDict, into: .standard)
                
                // Reload preferences, tab orders, folder orders, and cache into memory
                loadTweakSettings()
                loadPinnedFolders()
                loadCustomCommands()
                loadQuickNotes()
                loadStorageBreakdown()

            } catch {
                NSLog("Failed to restore settings backup: \(error.localizedDescription)")
            }
        }
    }
    
    // MARK: - Screen Recorder Methods
    
    func loadScreenRecorderPreferences() {
        self.screenRecordResolution = UserDefaults.standard.string(forKey: "ScreenRecordResolution") ?? "native"
        self.screenRecordCaptureMode = UserDefaults.standard.string(forKey: "ScreenRecordCaptureMode") ?? "fullscreen"
        self.screenRecordSavePath = UserDefaults.standard.string(forKey: "ScreenRecordSavePath") ?? "~/Desktop"
        self.screenRecordMicEnabled = UserDefaults.standard.bool(forKey: "ScreenRecordMicEnabled")
        self.screenRecordFps = UserDefaults.standard.object(forKey: "ScreenRecordFps") as? Int ?? 60
        self.screenRecordQuality = UserDefaults.standard.string(forKey: "ScreenRecordQuality") ?? "balanced"
        loadRecentRecordings()
    }
    
    func saveScreenRecorderPreferences() {
        UserDefaults.standard.set(screenRecordResolution, forKey: "ScreenRecordResolution")
        UserDefaults.standard.set(screenRecordCaptureMode, forKey: "ScreenRecordCaptureMode")
        UserDefaults.standard.set(screenRecordSavePath, forKey: "ScreenRecordSavePath")
        UserDefaults.standard.set(screenRecordMicEnabled, forKey: "ScreenRecordMicEnabled")
        UserDefaults.standard.set(screenRecordFps, forKey: "ScreenRecordFps")
        UserDefaults.standard.set(screenRecordQuality, forKey: "ScreenRecordQuality")
    }
    
    func setScreenRecordResolution(_ val: String) {
        self.screenRecordResolution = val
        saveScreenRecorderPreferences()
    }
    
    func setScreenRecordCaptureMode(_ val: String) {
        self.screenRecordCaptureMode = val
        saveScreenRecorderPreferences()
        if val == "selected" {
            CropSelectionWindow.show()
        } else {
            CropSelectionWindow.hide()
        }
    }
    
    func setScreenRecordFps(_ val: Int) {
        self.screenRecordFps = val
        saveScreenRecorderPreferences()
    }
    
    func setScreenRecordQuality(_ val: String) {
        self.screenRecordQuality = val
        saveScreenRecorderPreferences()
    }
    
    func toggleScreenRecordMic() {
        self.screenRecordMicEnabled.toggle()
        saveScreenRecorderPreferences()
    }
    
    func selectScreenRecordSavePath() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select Save Directory"
        
        if panel.runModal() == .OK {
            if let url = panel.url {
                self.screenRecordSavePath = url.path
                saveScreenRecorderPreferences()
                loadRecentRecordings()
            }
        }
    }
    
    func setSelectedLogo(_ val: String) {
        self.selectedLogo = val
        UserDefaults.standard.set(val, forKey: "SelectedLogo")
        NotificationCenter.default.post(name: Notification.Name("UpdateMenuBarIcon"), object: nil)
    }
    
    func getLogoFileInfo() -> (name: String, ext: String) {
        switch selectedLogo {
        case "spiderman":
            return ("icons8-spider-man-new-25", "png")
        case "batman":
            return ("icons8-batman-logo-25", "png")
        case "classic":
            return ("externaldrive", "system")
        default:
            return ("icons8-walter-white", "svg")
        }
    }
    
    func setSelectedRecordLogo(_ val: String) {
        self.selectedRecordLogo = val
        UserDefaults.standard.set(val, forKey: "SelectedRecordLogo")
        NotificationCenter.default.post(name: Notification.Name("UpdateMenuBarIcon"), object: nil)
    }
    
    func getRecordLogoFileInfo() -> (name: String, ext: String) {
        switch selectedRecordLogo {
        case "recording":
            return ("icons8-recording-50.apng", "apng")
        case "fire":
            return ("icons8-fire-40.apng", "apng")
        default:
            return ("icons8-phoenix-30.apng", "apng")
        }
    }
    
    // MARK: - Time Tracker Folders & Auto-Restart Logic
    
    func saveTimeEventFolderOrder() {
        UserDefaults.standard.set(timeEventFolderOrder, forKey: "TimeEventFolderOrder")
    }
    
    func loadTimeEventFolderOrder() {
        if let saved = UserDefaults.standard.stringArray(forKey: "TimeEventFolderOrder") {
            self.timeEventFolderOrder = saved
        } else {
            self.timeEventFolderOrder = []
            saveTimeEventFolderOrder()
        }
    }
    
    func addTimeEventFolder(name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty && !timeEventFolderOrder.contains(clean) else { return }
        timeEventFolderOrder.append(clean)
        saveTimeEventFolderOrder()
    }
    
    func deleteTimeEventFolder(name: String) {
        timeEventFolderOrder.removeAll { $0 == name }
        for i in 0..<timeEvents.count {
            if timeEvents[i].folder == name {
                timeEvents[i].folder = "" // Re-assign to root/uncategorized
            }
        }
        saveTimeEventFolderOrder()
        saveTimeEvents()
    }
    
    func moveTimeEventFolderUp(name: String) {
        guard let idx = timeEventFolderOrder.firstIndex(of: name), idx > 0 else { return }
        timeEventFolderOrder.swapAt(idx, idx - 1)
        saveTimeEventFolderOrder()
    }
    
    func moveTimeEventFolderDown(name: String) {
        guard let idx = timeEventFolderOrder.firstIndex(of: name), idx < timeEventFolderOrder.count - 1 else { return }
        timeEventFolderOrder.swapAt(idx, idx + 1)
        saveTimeEventFolderOrder()
    }
    
    /// Auto-restarts recurring timers and auto-closes One-Time timers when targetDate <= now
    func checkAndProcessRestartTimers(now: Date = Date()) {
        var updated = false
        let calendar = Calendar.current
        
        for i in 0..<timeEvents.count {
            guard !timeEvents[i].isClosed else { continue }
            
            if timeEvents[i].timerType == .oneTime && timeEvents[i].targetDate <= now {
                timeEvents[i].isClosed = true
                updated = true
                continue
            }
            
            if timeEvents[i].timerType == .restart {
                var loopCount = 0
                while timeEvents[i].targetDate <= now && loopCount < 500 {
                    loopCount += 1
                    updated = true
                    timeEvents[i].restartCount += 1
                    timeEvents[i].lastNotified24hDate = nil
                    let oldTarget = timeEvents[i].targetDate
                    
                    switch timeEvents[i].restartFrequency {
                    case .daily:
                        timeEvents[i].targetDate = calendar.date(byAdding: .day, value: 1, to: oldTarget) ?? oldTarget.addingTimeInterval(86400)
                    case .weekly:
                        timeEvents[i].targetDate = calendar.date(byAdding: .day, value: 7, to: oldTarget) ?? oldTarget.addingTimeInterval(86400 * 7)
                    case .monthly:
                        timeEvents[i].targetDate = calendar.date(byAdding: .month, value: 1, to: oldTarget) ?? oldTarget.addingTimeInterval(86400 * 30)
                    case .yearly:
                        timeEvents[i].targetDate = calendar.date(byAdding: .year, value: 1, to: oldTarget) ?? oldTarget.addingTimeInterval(86400 * 365)
                    }
                }
            }
        }
        
        if updated {
            saveTimeEvents()
        }
    }
    
    /// Drops the seconds, since events are set to the minute
    private static func roundedToMinute(_ date: Date) -> Date {
        Calendar.current.dateInterval(of: .minute, for: date)?.start ?? date
    }
    
    func addTimeEvent(title: String, folder: String, targetDate: Date, timerType: TimerType, restartFrequency: RestartFrequency) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? "Untitled Event" : cleanTitle
        let cleanFolder = folder.trimmingCharacters(in: .whitespacesAndNewlines)
        
        let normalizedDate = Self.roundedToMinute(targetDate)
        
        let newEvent = TimeEvent(
            id: UUID(),
            title: finalTitle,
            folder: cleanFolder,
            targetDate: normalizedDate,
            createdAt: Date(),
            timerType: timerType,
            restartFrequency: restartFrequency,
            isClosed: false,
            restartCount: 0,
            lastNotified24hDate: nil
        )
        timeEvents.append(newEvent)
        saveTimeEvents()
        checkAndNotifyUpcomingEvents()
    }
    
    func updateTimeEvent(id: UUID, title: String, folder: String, targetDate: Date, timerType: TimerType, restartFrequency: RestartFrequency, isClosed: Bool) {
        if let index = timeEvents.firstIndex(where: { $0.id == id }) {
            let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanFolder = folder.trimmingCharacters(in: .whitespacesAndNewlines)
            
            let normalizedDate = Self.roundedToMinute(targetDate)
            
            // If target date changed, reset notification flag so user gets notified for the new deadline
            if timeEvents[index].targetDate != normalizedDate {
                timeEvents[index].lastNotified24hDate = nil
            }
            
            timeEvents[index].title = cleanTitle.isEmpty ? "Untitled Event" : cleanTitle
            timeEvents[index].folder = cleanFolder
            timeEvents[index].targetDate = normalizedDate
            timeEvents[index].timerType = timerType
            timeEvents[index].restartFrequency = restartFrequency
            timeEvents[index].isClosed = isClosed
            saveTimeEvents()
            checkAndNotifyUpcomingEvents()
        }
    }
    
    func toggleTimeEventClosed(id: UUID) {
        if let index = timeEvents.firstIndex(where: { $0.id == id }) {
            timeEvents[index].isClosed.toggle()
            saveTimeEvents()
            checkAndNotifyUpcomingEvents()
        }
    }
    
    func deleteTimeEvent(id: UUID) {
        timeEvents.removeAll(where: { $0.id == id })
        saveTimeEvents()
    }
    
    func saveTimeEvents() {
        store(timeEvents, forKey: "SavedTimeEvents")
    }
    
    func loadTimeEvents() {
        loadTimeEventFolderOrder()
        if let data = UserDefaults.standard.data(forKey: "SavedTimeEvents") {
            // Never replace existing data with the examples below, even if it can't be read
            guard var decoded = try? JSONDecoder().decode([TimeEvent].self, from: data) else {
                NSLog("Failed to read saved time events")
                return
            }
            
            for i in decoded.indices {
                decoded[i].targetDate = Self.roundedToMinute(decoded[i].targetDate)
            }
            self.timeEvents = decoded
        } else {
            // Default initial example events if none exist
            let calendar = Calendar.current
            let futureDate = calendar.date(byAdding: .day, value: 30, to: Date()) ?? Date()
            let pastDate = calendar.date(byAdding: .year, value: -1, to: Date()) ?? Date()
            
            self.timeEvents = [
                TimeEvent(id: UUID(), title: "Project Milestone", folder: "", targetDate: Self.roundedToMinute(futureDate), createdAt: Date(), timerType: .unlimited, restartFrequency: .daily, isClosed: false, restartCount: 0, lastNotified24hDate: nil),
                TimeEvent(id: UUID(), title: "Mac ASC Release", folder: "", targetDate: Self.roundedToMinute(pastDate), createdAt: Date(), timerType: .unlimited, restartFrequency: .daily, isClosed: false, restartCount: 0, lastNotified24hDate: nil)
            ]
            saveTimeEvents()
        }
        checkAndProcessRestartTimers()
        checkAndNotifyUpcomingEvents()
        startTimeTrackerBackgroundNotificationTimer()
    }
    
    // MARK: - Time Tracker Notification Checker
    private var timeTrackerNotificationCancellable: AnyCancellable?
    
    func startTimeTrackerBackgroundNotificationTimer() {
        guard timeTrackerNotificationCancellable == nil else { return }
        timeTrackerNotificationCancellable = Timer.publish(every: 60.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self = self, self.enableTimeTracker else { return }
                self.checkAndProcessRestartTimers()
                self.checkAndNotifyUpcomingEvents()
            }
    }
    
    /// Scans all active time tracker events and triggers a system notification
    /// if any event has less than 24 hours remaining until its targetDate.
    func checkAndNotifyUpcomingEvents(now: Date = Date()) {
        guard enableTimeTracker else { return }
        var updated = false
        
        for i in 0..<timeEvents.count {
            let event = timeEvents[i]
            guard !event.isClosed else { continue }
            guard event.targetDate > now else { continue }
            
            let timeRemaining = event.targetDate.timeIntervalSince(now)
            // If remaining time is <= 24 hours (86,400 seconds)
            if timeRemaining <= 86400 {
                // Check if already notified for this exact target date
                let alreadyNotified: Bool
                if let lastNotified = event.lastNotified24hDate {
                    alreadyNotified = abs(lastNotified.timeIntervalSince(event.targetDate)) < 60
                } else {
                    alreadyNotified = false
                }
                
                if !alreadyNotified {
                    timeEvents[i].lastNotified24hDate = event.targetDate
                    updated = true
                    
                    let totalMinutes = max(1, Int(ceil(timeRemaining / 60)))
                    let hours = totalMinutes / 60
                    let minutes = totalMinutes % 60
                    let remainingStr: String
                    if hours > 0 && minutes > 0 {
                        remainingStr = "\(hours)h \(minutes)m"
                    } else if hours > 0 {
                        remainingStr = "\(hours)h"
                    } else {
                        remainingStr = "\(minutes)m"
                    }
                    
                    let title = "Mac ASC • Time Tracker"
                    let subtitle = "\(event.title) - Less than 1 day left!"
                    let body = "\"\(event.title)\" has less than 24 hours remaining (\(remainingStr) left). Due: \(event.targetDate.formatted(date: .numeric, time: .shortened))."
                    
                    sendSystemNotification(title: title, subtitle: subtitle, message: body, eventId: event.id)
                }
            }
        }
        
        if updated {
            saveTimeEvents()
        }
    }
    
    func checkNotificationSettings() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.isNotificationAuthorized = (settings.authorizationStatus == .authorized)
            }
        }
    }
    
    func openSystemNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
    
    func sendSystemNotification(title: String, subtitle: String, message: String, eventId: UUID? = nil) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = title
        if !subtitle.isEmpty {
            content.subtitle = subtitle
        }
        content.body = message
        content.sound = .default
        if let id = eventId {
            content.userInfo = ["eventId": id.uuidString]
        }
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        center.add(request) { [weak self] error in
            if let error = error {
                print("[Mac ASC] Notification delivery error: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    self?.checkNotificationSettings()
                }
            }
        }
    }
    
    func startScreenRecording() {
        guard recordingPhase == .idle else { return }
        // A silent recording is only noticed when it's too late
        guard !(screenRecordMicEnabled && system.isMicMuted) else {
            recordingError = RecordingError.microphoneMuted
            return
        }
        recordingPhase = .starting
        recordingError = nil
        
        let folder = URL(fileURLWithPath: (screenRecordSavePath as NSString).expandingTildeInPath)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH.mm.ss"
        let url = folder.appendingPathComponent("recording_\(formatter.string(from: Date())).mov")
        
        let usesArea = screenRecordCaptureMode == "selected"
        let options = RecordingOptions(
            resolution: screenRecordResolution,
            fps: screenRecordFps,
            quality: screenRecordQuality,
            usesMicrophone: screenRecordMicEnabled,
            area: usesArea ? CropSelectionWindow.getCropRect() : nil
        )
        CropSelectionWindow.hide()
        
        // Recording needs the video encoder for itself
        compressor?.isPaused = true
        recorder.onFinish = { [weak self] _, error in self?.recordingDidFinish(error: error) }
        Task {
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try await recorder.start(savingTo: url, options: options)
            } catch {
                recordingDidFinish(error: error)
                return
            }
            recordingPhase = .recording
            startRecordingTimer()
            // Get out of the way
            NotificationCenter.default.post(name: Notification.Name("ClosePopover"), object: nil)
        }
    }
    
    private func startRecordingTimer() {
        recordingStartTime = Date()
        recordingTimer = Timer.publish(every: 1.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.updateRecordingDuration() }
    }
    
    private func recordingDidFinish(error: Error?) {
        recordingPhase = .idle
        isRecordingPaused = false
        recordingTimer = nil
        recordingStartTime = nil
        recordingDuration = 0
        accumulatedDuration = 0
        recordingError = error
        compressor?.isPaused = false
        loadRecentRecordings()
        if screenRecordCaptureMode == "selected" && isRecorderVisible {
            CropSelectionWindow.show()
        }
    }
    
    private func updateRecordingDuration() {
        recordingDuration = accumulatedDuration + (recordingStartTime.map { Date().timeIntervalSince($0) } ?? 0)
    }
    
    func pauseScreenRecording() {
        guard recordingPhase == .recording && !isRecordingPaused else { return }
        recorder.pause()
        isRecordingPaused = true
        updateRecordingDuration()
        accumulatedDuration = recordingDuration
        recordingStartTime = nil
        
        // Show utility window when recording is paused
        NotificationCenter.default.post(name: Notification.Name("ShowPopover"), object: nil)
    }
    
    func resumeScreenRecording() {
        guard recordingPhase == .recording && isRecordingPaused else { return }
        recorder.resume()
        isRecordingPaused = false
        recordingStartTime = Date()
        
        // Close window immediately when recording resumes
        NotificationCenter.default.post(name: Notification.Name("ClosePopover"), object: nil)
    }
    
    func stopScreenRecording() {
        Task { await finishScreenRecording() }
    }
    
    /// Stops recording and returns once the file is saved
    func finishScreenRecording() async {
        if recordingPhase == .recording {
            recordingPhase = .saving
            await recorder.stop()
        }
        while recordingPhase == .saving {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
    }
    
    /// Makes a small 1080p copy of a recording in the background, next to the original
    func compressRecording(_ url: URL) {
        guard compressor == nil else { return }
        let compressor = RecordingCompressor()
        self.compressor = compressor
        compression = (url, 0)
        recordingError = nil
        let onProgress: @Sendable (Double) -> Void = { [weak self] progress in
            Task { @MainActor in self?.updateCompression(progress) }
        }
        
        Task {
            // Without this, macOS slows down apps that have no window
            let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Compressing a recording")
            do {
                _ = try await compressor.compress(url, onProgress: onProgress)
            } catch {
                recordingError = error
            }
            ProcessInfo.processInfo.endActivity(activity)
            self.compressor = nil
            compression = nil
            loadRecentRecordings()
        }
    }
    
    func cancelCompression() {
        compressor?.cancel()
    }
    
    private func updateCompression(_ progress: Double) {
        // Every change redraws the window, so only follow whole percents
        guard let current = compression, progress - current.progress >= 0.01 else { return }
        compression = (current.url, progress)
    }
    
    func loadRecentRecordings() {
        let path = (screenRecordSavePath as NSString).expandingTildeInPath
        let folderURL = URL(fileURLWithPath: path)
        
        let fileKeys: [URLResourceKey] = [.contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: fileKeys,
            options: .skipsHiddenFiles
        ) else {
            self.recentRecordings = []
            return
        }
        
        // Filter for video files (mp4 and mov) and sort by modification date descending (newest first)
        let sortedVideos = files
            .filter { ["mp4", "mov"].contains($0.pathExtension.lowercased()) }
            .sorted { file1, file2 in
                let date1 = (try? file1.resourceValues(forKeys: Set(fileKeys)).contentModificationDate) ?? Date.distantPast
                let date2 = (try? file2.resourceValues(forKeys: Set(fileKeys)).contentModificationDate) ?? Date.distantPast
                return date1 > date2
            }
        
        let recent = Array(sortedVideos.prefix(5))
        self.recentRecordings = recent
        Task {
            var compressible = Set<URL>()
            for url in recent where await RecordingCompressor.canCompress(url) { compressible.insert(url) }
            if compressible != compressibleRecordings { compressibleRecordings = compressible }
        }
    }
}

// MARK: - Models

struct TabShortcut: Codable, Equatable {
    var key: String
    var modifiers: UInt
    
    var displayString: String {
        var str = ""
        let flags = NSEvent.ModifierFlags(rawValue: modifiers)
        if flags.contains(.control) { str += "⌃" }
        if flags.contains(.option) { str += "⌥" }
        if flags.contains(.shift) { str += "⇧" }
        if flags.contains(.command) { str += "⌘" }
        str += key.uppercased()
        return str
    }
}

struct TerminalCommand: FolderItem, Codable, Equatable {
    let id: UUID
    var name: String
    var command: String
    var folder: String?
    var tag: String?
    var runSilent: Bool? = false
}

struct QuickNote: FolderItem, Codable, Equatable {
    let id: UUID
    var title: String
    var content: String
    var dateCreated: Date
    var folder: String?
}

enum TimerType: String, Codable, CaseIterable {
    case unlimited = "Unlimited"
    case restart = "Restart"
    case oneTime = "One-Time"
}

enum RestartFrequency: String, Codable, CaseIterable {
    case daily = "Daily"
    case weekly = "Weekly"
    case monthly = "Monthly"
    case yearly = "Yearly"
}

struct TimeEvent: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var folder: String = ""
    var targetDate: Date
    var createdAt: Date = Date()
    
    var timerType: TimerType = .unlimited
    var restartFrequency: RestartFrequency = .daily
    
    var isClosed: Bool = false
    var restartCount: Int = 0
    var lastNotified24hDate: Date? = nil
}

extension TimeEvent {
    /// Events saved before folders and timer types existed lack those fields, so they fall back to defaults
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        targetDate = try values.decode(Date.self, forKey: .targetDate)
        createdAt = try values.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        folder = try values.decodeIfPresent(String.self, forKey: .folder) ?? ""
        timerType = try values.decodeIfPresent(TimerType.self, forKey: .timerType) ?? .unlimited
        restartFrequency = try values.decodeIfPresent(RestartFrequency.self, forKey: .restartFrequency) ?? .daily
        isClosed = try values.decodeIfPresent(Bool.self, forKey: .isClosed) ?? false
        restartCount = try values.decodeIfPresent(Int.self, forKey: .restartCount) ?? 0
        lastNotified24hDate = try values.decodeIfPresent(Date.self, forKey: .lastNotified24hDate)
    }
}
