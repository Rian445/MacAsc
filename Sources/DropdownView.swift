import SwiftUI
import AppKit

struct DropdownView: View {
    @ObservedObject var viewModel: StorageViewModel
    @State private var selectedTab: Int = 0 // 0 = Apps, 1 = Files & Folders
    @State private var showAllApps = false
    
    @State private var currentTopTab: Int = 0 // 0 = Disk Insight, 1 = Custom Commands
    @State private var newCommandName = ""
    @State private var newCommandString = ""
    @State private var newCommandFolder = ""
    @State private var newCommandTag = ""
    @State private var isAddFormExpanded = false
    
    @State private var commandToDelete: TerminalCommand? = nil
    @State private var showDeleteConfirmation = false
    
    @State private var editingCommand: TerminalCommand? = nil
    @State private var newCommandRunSilent: Bool = false
    @State private var keyMonitor: Any? = nil
    @State private var recordingShortcutTabId: Int? = nil
    @State private var accumulatedScrollX: CGFloat = 0
    @State private var swipeCooldownActive: Bool = false
    @State private var lastSwipeTime: Date = Date.distantPast
    @State private var collapsedFolders: Set<String> = []
    
    // Quick Notes State
    @State private var newNoteTitle = ""
    @State private var newNoteContent = ""
    @State private var newNoteFolder = ""
    @State private var isCreatingFullNote = false
    @State private var isNoteEditingMode = false
    @State private var noteSearchQuery = ""
    @State private var editingNote: QuickNote? = nil
    @State private var noteToDelete: QuickNote? = nil
    @State private var showNoteDeleteConfirmation = false
    @State private var copiedNoteId: UUID? = nil
    @State private var collapsedNotesFolders: Set<String> = []
    
    // Tab Paging State
    @State private var tabPageIndex: Int = 0
    @State private var isBackwardSlide: Bool = false
    
    // Sort Mode State
    @State private var isCommandSortActive = false
    @State private var isNoteSortActive = false
    
    // Edit Mode State
    @State private var isCommandEditMode = false
    @State private var isNotesListEditMode = false
    
    // Folder Delete State
    @State private var folderToDelete: String? = nil
    @State private var folderToDeleteSection: StorageViewModel.FolderSection = .commands
    @State private var showDeleteFolderDialog = false
    
    // Settings Navigation State
    @State private var showSettings = false
    @State private var settingsActiveTab = 0 // 0 = About, 1 = Tweak
    
    // Time Tracker State
    @State private var liveNow: Date = Date()
    @State private var timeTicker: Timer? = nil
    @State private var timeTrackerCategoryTab: String = "General" // "General", "Closing Date", "Passed", "Closed"
    @State private var collapsedTimeFolders: Set<String> = []
    @State private var isTimeTrackerEditMode: Bool = false
    @State private var isCreatingTimeEvent: Bool = false
    @State private var editingTimeEventId: UUID? = nil
    @State private var timeEventTitleInput: String = ""
    @State private var timeEventFolderInput: String = ""
    @State private var timeEventDateInput: Date = Date()
    @State private var timeEventTimerTypeInput: TimerType = .unlimited
    @State private var timeEventFrequencyInput: RestartFrequency = .daily
    @State private var isAddingTimeFolder: Bool = false
    @State private var newTimeFolderNameInput: String = ""
    @State private var highlightedTimeEventId: UUID? = nil
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            headerView
            
            DSRule(glassOpacity: 0.3)
            
            if showSettings {
                settingsView
            } else {
                // Top Tab Selector (segmented control with pagination slider)
                let enabledTabs = activeTabs
                if !enabledTabs.isEmpty {
                    HStack(spacing: 8) {
                        if enabledTabs.count > 2 {
                            Button(action: {
                                isBackwardSlide = true
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    let pageCount = max(1, (enabledTabs.count + 1) / 2)
                                    let newPageIndex = (tabPageIndex - 1 + pageCount) % pageCount
                                    tabPageIndex = newPageIndex
                                    
                                    let pageStart = newPageIndex * 2
                                    let pageTabs = Array(enabledTabs.dropFirst(pageStart).prefix(2))
                                    if !pageTabs.contains(where: { $0.id == currentTopTab }) {
                                        if let firstTab = pageTabs.first {
                                            currentTopTab = firstTab.id
                                        }
                                    }
                                }
                            }) {
                                Image(systemName: "chevron.left")
                                    .font(DS.mono(9, .bold))
                                    .foregroundColor(DS.ink)
                                    .padding(5)
                                    .background(DS.color(Color.white.opacity(0.08), DS.paper))
                                    .cornerRadius(DS.size(6, 4))
                                    .dottedOutline(radius: 4, color: DS.ink)
                            }
                            .buttonStyle(.plain)
                        }
                        
                        HStack(spacing: 4) {
                            if enabledTabs.count > 2 {
                                let pageStart = tabPageIndex * 2
                                let visibleTabs = Array(enabledTabs.dropFirst(pageStart).prefix(2))
                                ForEach(visibleTabs) { tab in
                                    TabButton(title: tab.title, isSelected: safeTopTab == tab.id, accentColor: tab.accentColor) {
                                        withAnimation(.easeInOut(duration: 0.22)) {
                                            currentTopTab = tab.id
                                        }
                                    }
                                }
                            } else {
                                // If 2 or fewer tabs, just show them in a simple row
                                ForEach(enabledTabs) { tab in
                                    TabButton(title: tab.title, isSelected: safeTopTab == tab.id, accentColor: tab.accentColor) {
                                        withAnimation(.easeInOut(duration: 0.22)) {
                                            currentTopTab = tab.id
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .id(tabPageIndex)
                        .transition(.asymmetric(
                            insertion: .move(edge: isBackwardSlide ? .leading : .trailing).combined(with: .opacity),
                            removal: .move(edge: isBackwardSlide ? .trailing : .leading).combined(with: .opacity)
                        ))
                        
                        if enabledTabs.count > 2 {
                            Button(action: {
                                isBackwardSlide = false
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    let pageCount = max(1, (enabledTabs.count + 1) / 2)
                                    let newPageIndex = (tabPageIndex + 1) % pageCount
                                    tabPageIndex = newPageIndex
                                    
                                    let pageStart = newPageIndex * 2
                                    let pageTabs = Array(enabledTabs.dropFirst(pageStart).prefix(2))
                                    if !pageTabs.contains(where: { $0.id == currentTopTab }) {
                                        if let firstTab = pageTabs.first {
                                            currentTopTab = firstTab.id
                                        }
                                    }
                                }
                            }) {
                                Image(systemName: "chevron.right")
                                    .font(DS.mono(9, .bold))
                                    .foregroundColor(DS.ink)
                                    .padding(5)
                                    .background(DS.color(Color.white.opacity(0.08), DS.paper))
                                    .cornerRadius(DS.size(6, 4))
                                    .dottedOutline(radius: 4, color: DS.ink)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(DS.color(Color.black.opacity(0.25), DS.card))
                    .cornerRadius(DS.size(8, DS.radius))
                    .dottedOutline(radius: DS.radius, color: DS.border)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 6)
                }
                
                // Content based on selected tab
                let tabToRender = safeTopTab
                if tabToRender == 0 {
                    // Scrollable Content - Disk Insight
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 16) {
                            // Internal Storage
                            if let internalDrive = viewModel.internalDrive {
                                internalStorageSection(for: internalDrive)
                            }
                            
                            // External Storage
                            externalStorageSection
                            
                            // Antigravity AI Quota Usage
                            if viewModel.isAntigravityInstalled {
                                diskInsightAgyUsageSection
                            }
                            
                            // Pinned Folders
                            pinnedFoldersSection
                            
                            // Breakdown Switcher and Lists
                            breakdownSection
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }
                    .frame(maxHeight: .infinity)
                    .background(Color.black.opacity(0.001))
                    .contentShape(Rectangle())
                } else if tabToRender == 1 {
                    // Custom Terminal Commands View
                    ScrollView(.vertical, showsIndicators: false) {
                        customCommandsSection
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                    }
                    .frame(maxHeight: .infinity)
                    .background(Color.black.opacity(0.001))
                    .contentShape(Rectangle())
                } else if tabToRender == 2 {
                    // Quick Notes View
                    if editingNote != nil || isCreatingFullNote {
                        quickNotesSection
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.black.opacity(0.001))
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            quickNotesSection
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                        }
                        .frame(maxHeight: .infinity)
                        .background(Color.black.opacity(0.001))
                        .contentShape(Rectangle())
                    }
                } else if tabToRender == 4 {
                    // Screen Recorder View
                    ScrollView(.vertical, showsIndicators: false) {
                        screenRecorderSection
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                    }
                    .frame(maxHeight: .infinity)
                    .background(Color.black.opacity(0.001))
                    .contentShape(Rectangle())
                    .onAppear {
                        viewModel.loadRecentRecordings()
                        if viewModel.screenRecordCaptureMode == "selected" && !viewModel.isRecording {
                            CropSelectionWindow.show()
                        }
                    }
                    .onDisappear {
                        CropSelectionWindow.hide()
                    }
                } else if tabToRender == 5 {
                    // Time Tracker & Event Countdowns View
                    ScrollView(.vertical, showsIndicators: false) {
                        timeTrackerSection
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                    }
                    .frame(maxHeight: .infinity)
                    .background(Color.black.opacity(0.001))
                    .contentShape(Rectangle())
                } else {
                    // Fallback empty view if all tabs disabled
                    VStack(spacing: 12) {
                        Spacer()
                        Image(systemName: "slider.horizontal.3")
                            .font(DS.mono(32))
                            .foregroundColor(DS.muted)
                        Text("All Tabs Hidden")
                            .font(DS.font(.subheadline, DS.mono(12, .medium)))
                            .fontWeight(.bold)
                        Text("Enable dashboard components in settings to view them.")
                            .font(DS.font(.system(size: 11), DS.mono(10.5)))
                            .foregroundColor(DS.muted)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                        Spacer()
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            
            DSRule(glassOpacity: 0.3)
            
            // Footer
            footerView
        }
        .frame(width: 360, height: 490)
        .dsPanel(theme: viewModel.appTheme)
        .confirmationDialog(
            "Are you sure you want to delete this command?",
            isPresented: $showDeleteConfirmation,
            presenting: commandToDelete
        ) { targetCmd in
            Button("Delete", role: .destructive) {
                viewModel.removeCustomCommand(id: targetCmd.id)
                commandToDelete = nil
            }
            Button("Cancel", role: .cancel) {
                commandToDelete = nil
            }
        } message: { targetCmd in
            Text("This action cannot be undone.")
        }
        .confirmationDialog(
            "Are you sure you want to delete this note?",
            isPresented: $showNoteDeleteConfirmation,
            presenting: noteToDelete
        ) { targetNote in
            Button("Delete", role: .destructive) {
                viewModel.removeQuickNote(id: targetNote.id)
                noteToDelete = nil
            }
            Button("Cancel", role: .cancel) {
                noteToDelete = nil
            }
        } message: { targetNote in
            Text("This action cannot be undone.")
        }
        .confirmationDialog(
            "Delete Folder '\(folderToDelete ?? "")'?",
            isPresented: $showDeleteFolderDialog
        ) {
            Button("Uncategorize Items", role: .none) {
                if let folder = folderToDelete {
                    viewModel.deleteFolder(folder, deleteContents: false, in: folderToDeleteSection)
                }
                folderToDelete = nil
            }
            Button("Delete Folder & All Contents", role: .destructive) {
                if let folder = folderToDelete {
                    viewModel.deleteFolder(folder, deleteContents: true, in: folderToDeleteSection)
                }
                folderToDelete = nil
            }
            Button("Cancel", role: .cancel) {
                folderToDelete = nil
            }
        } message: {
            Text("Choose whether to keep items (uncategorize) or delete all commands/notes inside this folder.")
        }
        .onAppear {
            viewModel.startMonitoringRunningCommands()
            viewModel.scanAppSelfSizes()
            setupKeyboardShortcutMonitor()
        }
        .onDisappear {
            viewModel.stopMonitoringRunningCommands()
            removeKeyboardShortcutMonitor()
            stopTimeTicker()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            guard let window = notification.object as? NSWindow, window.className.contains("KeyPanel") else { return }
            viewModel.startMonitoringRunningCommands()
            viewModel.scanAppSelfSizes()
            setupKeyboardShortcutMonitor()
            startTimeTickerIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { notification in
            guard let window = notification.object as? NSWindow, window.className.contains("KeyPanel") else { return }
            viewModel.stopMonitoringRunningCommands()
            removeKeyboardShortcutMonitor()
            stopTimeTicker()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("OpenTimeTrackerTab"))) { notif in
            currentTopTab = 5
            showSettings = false
            timeTrackerCategoryTab = "General"
            if let eventId = notif.object as? UUID {
                highlightedTimeEventId = eventId
                DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
                    if highlightedTimeEventId == eventId {
                        highlightedTimeEventId = nil
                    }
                }
            }
        }
    }
    
    // MARK: - Local Keyboard Shortcut & Scroll Swipe Monitor
    
    private func cycleTab(direction: Int) {
        let enabled = self.activeTabs
        guard !enabled.isEmpty else { return }
        
        let currentIndex = enabled.firstIndex(where: { $0.id == currentTopTab }) ?? 0
        let nextIndex = (currentIndex + direction + enabled.count) % enabled.count
        let nextTabId = enabled[nextIndex].id
        
        withAnimation(.easeInOut(duration: 0.22)) {
            currentTopTab = nextTabId
            tabPageIndex = nextIndex / 2
        }
    }
    
    private func setupKeyboardShortcutMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel]) { event in
            if event.type == .keyDown {
                // If actively recording a shortcut in Settings, capture key press!
                if let recordingTabId = self.recordingShortcutTabId {
                    let pressedKey = event.charactersIgnoringModifiers?.lowercased() ?? ""
                    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                    if !pressedKey.isEmpty {
                        viewModel.setTabShortcut(tabId: recordingTabId, key: pressedKey, modifiers: flags.rawValue)
                        DispatchQueue.main.async {
                            self.recordingShortcutTabId = nil
                        }
                        return nil // Consume event
                    }
                }
                
                // If user is actively typing text inside a TextField or TextEditor / NSTextView, ignore single key press without Command/Option/Control modifiers
                if let responder = NSApp.keyWindow?.firstResponder {
                    let responderType = String(describing: type(of: responder))
                    if responderType.contains("TextView") || responderType.contains("TextField") {
                        let hasModifier = event.modifierFlags.contains(.command) || event.modifierFlags.contains(.option) || event.modifierFlags.contains(.control)
                        if !hasModifier {
                            return event
                        }
                    }
                }
                
                let pressedKey = event.charactersIgnoringModifiers?.lowercased() ?? ""
                let currentFlags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                
                // Fixed standard macOS shortcut: Cmd + Comma (⌘,) opens/toggles Settings
                if pressedKey == "," && currentFlags.contains(.command) {
                    DispatchQueue.main.async {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                            showSettings.toggle()
                        }
                    }
                    return nil // Consume event
                }
                
                for (tabId, shortcut) in viewModel.tabShortcuts {
                    let targetFlags = NSEvent.ModifierFlags(rawValue: shortcut.modifiers).intersection(.deviceIndependentFlagsMask)
                    if pressedKey == shortcut.key.lowercased() && currentFlags == targetFlags {
                        if isTabEnabled(tabId) {
                            DispatchQueue.main.async {
                                withAnimation(.easeInOut(duration: 0.22)) {
                                    showSettings = false
                                    currentTopTab = tabId
                                    let enabledTabs = self.activeTabs
                                    if let tabIdx = enabledTabs.firstIndex(where: { $0.id == tabId }) {
                                        tabPageIndex = tabIdx / 2
                                    }
                                }
                            }
                            return nil // Consume event
                        }
                    }
                }
            } else if event.type == .scrollWheel {
                // Ignore scroll events when actively recording a shortcut
                if recordingShortcutTabId != nil {
                    return event
                }
                
                // Ignore momentum/inertia scrolls completely
                if !event.momentumPhase.isEmpty {
                    return event
                }
                
                let deltaX = event.scrollingDeltaX
                let deltaY = event.scrollingDeltaY
                
                // Switch tabs only when horizontal scrolling is dominant (e.g. 2-finger horizontal swipe/scroll)
                if abs(deltaX) > abs(deltaY) * 1.5 {
                    let phase = event.phase
                    
                    // Time-based debounce (minimum 400ms between any tab switches to prevent skipping)
                    let now = Date()
                    guard now.timeIntervalSince(lastSwipeTime) > 0.4 else {
                        return nil // Consume scroll event during cooldown
                    }
                    
                    if phase == .began {
                        accumulatedScrollX = 0
                        swipeCooldownActive = false
                    } else if phase == .changed {
                        if !swipeCooldownActive {
                            accumulatedScrollX += deltaX
                            let threshold: CGFloat = 80 // More responsive threshold
                            
                            if abs(accumulatedScrollX) > threshold {
                                swipeCooldownActive = true
                                lastSwipeTime = now
                                let direction = accumulatedScrollX > 0 ? -1 : 1
                                accumulatedScrollX = 0
                                DispatchQueue.main.async {
                                    self.cycleTab(direction: direction)
                                }
                            }
                        }
                    } else if phase == .ended || phase == .cancelled {
                        accumulatedScrollX = 0
                        swipeCooldownActive = false
                    } else if phase.isEmpty {
                        // Support for mice/momentum scrolling where phase might not be present
                        accumulatedScrollX += deltaX
                        let threshold: CGFloat = 30
                        if abs(accumulatedScrollX) > threshold {
                            lastSwipeTime = now
                            let direction = deltaX > 0 ? -1 : 1
                            accumulatedScrollX = 0
                            DispatchQueue.main.async {
                                self.cycleTab(direction: direction)
                            }
                        }
                    }
                    
                    // Consume the event to prevent parent ScrollViews from horizontal scrolling
                    return nil
                }
            }
            return event
        }
    }
    
    private func removeKeyboardShortcutMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        recordingShortcutTabId = nil
    }
    
    // MARK: - Dynamic Navigation & Tweak Settings Helpers
    
    struct AppTab: Identifiable, Equatable {
        let id: Int
        let title: String
        let icon: String
        let accentColor: Color
    }
    
    var activeTabs: [AppTab] {
        let allTabsMap: [Int: AppTab] = [
            0: AppTab(id: 0, title: "Disk Insight", icon: "chart.pie.fill", accentColor: DS.accent(.cyan)),
            1: AppTab(id: 1, title: "Custom Commands", icon: "terminal.fill", accentColor: DS.accent(.blue)),
            2: AppTab(id: 2, title: "Quick Note", icon: "note.text", accentColor: DS.accent(.yellow)),
            4: AppTab(id: 4, title: "Screen Recorder", icon: "record.circle", accentColor: DS.accent(.red)),
            5: AppTab(id: 5, title: "Time Tracker", icon: "timer", accentColor: DS.accent(.orange))
        ]
        
        var result: [AppTab] = []
        for id in viewModel.tabOrder {
            guard let tab = allTabsMap[id] else { continue }
            if id == 0 && viewModel.enableDiskInsight { result.append(tab) }
            else if id == 1 && viewModel.enableCustomCommands { result.append(tab) }
            else if id == 2 && viewModel.enableQuickNotes { result.append(tab) }
            else if id == 4 && viewModel.enableScreenRecorder { result.append(tab) }
            else if id == 5 && viewModel.enableTimeTracker { result.append(tab) }
        }
        return result
    }
    
    var safeTopTab: Int {
        let enabled = activeTabs
        if enabled.contains(where: { $0.id == currentTopTab }) {
            return currentTopTab
        }
        return enabled.first?.id ?? 0
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let hrs = Int(duration) / 3600
        let mins = (Int(duration) % 3600) / 60
        let secs = Int(duration) % 60
        return String(format: "%02d:%02d:%02d", hrs, mins, secs)
    }
    
    private var screenRecorderSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Main Recording Status/Control Card
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Circle()
                        .fill(DS.color(viewModel.isRecording ? Color.red : Color.gray, viewModel.isRecording ? DS.ink : DS.border))
                        .frame(width: 8, height: 8)
                        .scaleEffect(viewModel.isRecording ? 1.2 : 1.0)
                        .animation(
                            viewModel.isRecording ? 
                            Animation.easeInOut(duration: 0.8).repeatForever(autoreverses: true) : 
                            .default, 
                            value: viewModel.isRecording
                        )
                    
                    Text(viewModel.isRecording ? "RECORDING ACTIVE" : "SCREEN RECORDER STANDBY")
                        .font(DS.mono(8, .bold))
                        .foregroundColor(DS.muted)
                    
                    Spacer()
                    
                    if viewModel.isRecording {
                        Text(formatDuration(viewModel.recordingDuration))
                            .font(DS.font(.system(size: 11, weight: .bold, design: .monospaced), DS.mono(11, .bold)))
                            .foregroundColor(DS.accent(.red))
                    }
                }
                
                if viewModel.isRecording {
                    HStack(spacing: 8) {
                        // Pause / Resume button
                        Button(action: {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                if viewModel.isRecordingPaused {
                                    viewModel.resumeScreenRecording()
                                } else {
                                    viewModel.pauseScreenRecording()
                                }
                            }
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: viewModel.isRecordingPaused ? "play.fill" : "pause.fill")
                                    .font(DS.mono(10, .bold))
                                Text(viewModel.isRecordingPaused ? "Resume" : "Pause")
                                    .font(DS.mono(11, .bold))
                            }
                            .foregroundColor(DS.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(DS.accent(Color.orange.opacity(0.85)))
                            .cornerRadius(DS.radius)
                            .overlay(
                                RoundedRectangle(cornerRadius: DS.radius)
                                    .strokeBorder(DS.accent(Color.white.opacity(0.12)), lineWidth: DS.borderWidth)
                            )
                        }
                        .buttonStyle(.plain)
                        
                        // Stop button
                        Button(action: {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                viewModel.stopScreenRecording()
                            }
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "square.fill")
                                    .font(DS.mono(10, .bold))
                                Text("Stop")
                                    .font(DS.mono(11, .bold))
                            }
                            .foregroundColor(DS.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(DS.accent(Color.red.opacity(0.85)))
                            .cornerRadius(DS.radius)
                            .overlay(
                                RoundedRectangle(cornerRadius: DS.radius)
                                    .strokeBorder(DS.accent(Color.white.opacity(0.12)), lineWidth: DS.borderWidth)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    Button(action: {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            viewModel.startScreenRecording()
                        }
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "record.circle")
                                .font(DS.mono(12, .bold))
                            Text("Start Recording")
                                .font(DS.mono(11, .bold))
                        }
                        .foregroundColor(DS.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(DS.accent(Color.blue.opacity(0.85)))
                        .cornerRadius(DS.radius)
                        .overlay(
                            RoundedRectangle(cornerRadius: DS.radius)
                                .strokeBorder(DS.accent(Color.white.opacity(0.12)), lineWidth: DS.borderWidth)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(DS.color(Color.white.opacity(0.04), DS.card))
            .cornerRadius(DS.radius)
            .overlay(
                RoundedRectangle(cornerRadius: DS.radius)
                    .strokeBorder(DS.color(Color.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
            )
            
            // Preferences section
            VStack(alignment: .leading, spacing: 10) {
                Text("RECORDING PREFERENCES")
                    .font(DS.mono(8, .bold))
                    .foregroundColor(DS.muted)
                    .padding(.top, 2)
                
                VStack(spacing: 8) {
                    // Resolution selector
                    HStack {
                        Label("Resolution", systemImage: "arrow.up.left.and.down.right.and.arrow.up.right.and.down.left")
                            .font(DS.font(.system(size: 11), DS.mono(10.5)))
                            .foregroundColor(DS.muted)
                        
                        Spacer()
                        
                        Picker("", selection: Binding(
                            get: { viewModel.screenRecordResolution },
                            set: { viewModel.setScreenRecordResolution($0) }
                        )) {
                            Text("Native").tag("native")
                            Text("1080p").tag("1080p")
                            Text("720p").tag("720p")
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.small)
                        .font(DS.isGlass ? nil : DS.mono(10.5))
                        .frame(width: DS.size(190, 196))
                    }
                    
                    DSRule(glassOpacity: 0.08)
                    
                    // Capture area selector
                    HStack {
                        Label("Capture Area", systemImage: "rectangle.dashed.and.paperclip")
                            .font(DS.font(.system(size: 11), DS.mono(10.5)))
                            .foregroundColor(DS.muted)
                        
                        Spacer()
                        
                        Picker("", selection: Binding(
                            get: { viewModel.screenRecordCaptureMode },
                            set: { viewModel.setScreenRecordCaptureMode($0) }
                        )) {
                            Text("Full Screen").tag("fullscreen")
                            Text("Window").tag("selected")
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.small)
                        .font(DS.isGlass ? nil : DS.mono(10.5))
                        .frame(width: DS.size(190, 196))
                    }
                    
                    DSRule(glassOpacity: 0.08)
                    
                    // Frame rate (FPS)
                    HStack {
                        Label("Frame Rate", systemImage: "clock.arrow.2.circlepath")
                            .font(DS.font(.system(size: 11), DS.mono(10.5)))
                            .foregroundColor(DS.muted)
                        
                        Spacer()
                        
                        Picker("", selection: Binding(
                            get: { viewModel.screenRecordFps },
                            set: { viewModel.setScreenRecordFps($0) }
                        )) {
                            Text("30 FPS").tag(30)
                            Text("60 FPS").tag(60)
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.small)
                        .font(DS.isGlass ? nil : DS.mono(10.5))
                        .frame(width: DS.size(190, 196))
                    }
                    
                    DSRule(glassOpacity: 0.08)
                    
                    // Quality / Bitrate selector
                    let qualityLayout = DS.isGlass ? AnyLayout(HStackLayout()) : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    qualityLayout {
                        Label("Quality", systemImage: "slider.horizontal.3")
                            .font(DS.font(.system(size: 11), DS.mono(10.5)))
                            .foregroundColor(DS.muted)
                        
                        if DS.isGlass { Spacer() }
                        
                        Picker("", selection: Binding(
                            get: { viewModel.screenRecordQuality },
                            set: { viewModel.setScreenRecordQuality($0) }
                        )) {
                            Text("Low").tag("low")
                            Text("Medium").tag("medium")
                            Text("High").tag("high")
                            Text("Ultra").tag("ultra")
                        }
                        .pickerStyle(.segmented)
                        .controlSize(.small)
                        .font(DS.isGlass ? nil : DS.mono(10.5))
                        .frame(width: DS.isGlass ? 190 : nil)
                        .frame(maxWidth: DS.isGlass ? nil : .infinity)
                    }
                    
                    DSRule(glassOpacity: 0.08)
                    
                    // Mic toggle
                    HStack {
                        Label("Microphone", systemImage: viewModel.screenRecordMicEnabled ? "mic.fill" : "mic.slash.fill")
                            .font(DS.font(.system(size: 11), DS.mono(10.5)))
                            .foregroundColor(DS.muted)
                        
                        Spacer()
                        
                        Toggle("", isOn: Binding(
                            get: { viewModel.screenRecordMicEnabled },
                            set: { _ in viewModel.toggleScreenRecordMic() }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .scaleEffect(0.7)
                        .frame(width: 28, height: 16)
                    }
                    
                    DSRule(glassOpacity: 0.08)
                    
                    // Save path
                    HStack(spacing: 8) {
                        Image(systemName: "folder.fill")
                            .font(DS.mono(11))
                            .foregroundColor(DS.accent(.yellow.opacity(0.85)))
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Save Location")
                                .font(DS.mono(9, .bold))
                                .foregroundColor(DS.muted)
                            Text(viewModel.screenRecordSavePath)
                                .font(DS.mono(10))
                                .foregroundColor(DS.color(.white.opacity(0.75), DS.inkSecondary))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        
                        Spacer()
                        
                        Button(action: {
                            viewModel.selectScreenRecordSavePath()
                        }) {
                            Text("Browse")
                                .font(DS.mono(9.5, .semibold))
                                .foregroundColor(DS.ink)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(DS.color(Color.white.opacity(0.08), DS.card))
                                .cornerRadius(5)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5)
                                        .strokeBorder(DS.accent(Color.white.opacity(0.12)), lineWidth: DS.borderWidth)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 2)
                }
                .padding(10)
                .background(DS.color(Color.white.opacity(0.04), DS.card))
                .cornerRadius(DS.radius)
                .overlay(
                    RoundedRectangle(cornerRadius: DS.radius)
                        .strokeBorder(DS.color(Color.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
                )
            }
            
            // Recent Recordings listing
            VStack(alignment: .leading, spacing: 8) {
                Text("RECENT RECORDINGS")
                    .font(DS.mono(8, .bold))
                    .foregroundColor(DS.muted)
                    .padding(.top, 4)
                
                if viewModel.recentRecordings.isEmpty {
                    HStack {
                        Spacer()
                        VStack(spacing: 6) {
                            Image(systemName: "video.slash")
                                .font(DS.mono(14))
                                .foregroundColor(DS.color(.secondary.opacity(0.5), DS.inkMuted.opacity(0.5)))
                            Text("No recent screen recordings found")
                                .font(DS.mono(9.5))
                                .foregroundColor(DS.muted)
                        }
                        .padding(.vertical, 16)
                        Spacer()
                    }
                    .background(DS.color(Color.white.opacity(0.02), DS.paper))
                    .cornerRadius(DS.radius)
                } else {
                    VStack(spacing: 6) {
                        ForEach(viewModel.recentRecordings, id: \.self) { fileURL in
                            HStack(spacing: 8) {
                                Image(systemName: "video.fill")
                                    .font(DS.mono(10))
                                    .foregroundColor(DS.accent(.red.opacity(0.85)))
                                
                                Text(fileURL.lastPathComponent)
                                    .font(DS.mono(10.5))
                                    .foregroundColor(DS.accent(.white.opacity(0.85)))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                
                                Spacer()
                                
                                Button(action: {
                                    NSWorkspace.shared.open(fileURL)
                                }) {
                                    Image(systemName: "play.fill")
                                        .font(DS.mono(8))
                                        .foregroundColor(DS.ink)
                                        .padding(5)
                                        .background(DS.color(Color.white.opacity(0.08), DS.card))
                                        .cornerRadius(4)
                                }
                                .buttonStyle(.plain)
                                
                                Button(action: {
                                    NSWorkspace.shared.activateFileViewerSelecting([fileURL])
                                }) {
                                    Image(systemName: "folder")
                                        .font(DS.mono(8))
                                        .foregroundColor(DS.ink)
                                        .padding(5)
                                        .background(DS.color(Color.white.opacity(0.08), DS.card))
                                        .cornerRadius(4)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(DS.color(Color.white.opacity(0.02), DS.paper))
                            .cornerRadius(6)
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - Time Tracker & Event Countdowns Module
    
    private func startTimeTickerIfNeeded() {
        guard safeTopTab == 5 && !showSettings else {
            stopTimeTicker()
            return
        }
        if timeTicker == nil {
            liveNow = Date()
            viewModel.checkAndProcessRestartTimers(now: liveNow)
            viewModel.checkAndNotifyUpcomingEvents(now: liveNow)
            timeTicker = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak viewModel] _ in
                DispatchQueue.main.async { [weak viewModel] in
                    guard let viewModel = viewModel else { return }
                    self.liveNow = Date()
                    viewModel.checkAndProcessRestartTimers(now: self.liveNow)
                }
            }
        }
    }
    
    private func stopTimeTicker() {
        timeTicker?.invalidate()
        timeTicker = nil
    }
    
    private var timeEventWeeklyDayBinding: Binding<Int> {
        Binding(
            get: {
                Calendar.current.component(.weekday, from: timeEventDateInput)
            },
            set: { newWeekday in
                let cal = Calendar.current
                let currentWeekday = cal.component(.weekday, from: timeEventDateInput)
                let diff = newWeekday - currentWeekday
                if let updated = cal.date(byAdding: .day, value: diff, to: timeEventDateInput) {
                    timeEventDateInput = updated
                }
            }
        )
    }

    private var timeEventMonthlyDayBinding: Binding<Int> {
        Binding(
            get: {
                Calendar.current.component(.day, from: timeEventDateInput)
            },
            set: { newDay in
                let cal = Calendar.current
                var comps = cal.dateComponents([.year, .month, .hour, .minute, .second], from: timeEventDateInput)
                comps.day = newDay
                if let updated = cal.date(from: comps) {
                    timeEventDateInput = updated
                }
            }
        )
    }
    
    private func formatTimeEventDiff(title: String, targetDate: Date, now: Date) -> (isFuture: Bool, badgeText: String, headlineText: String, timerText: String) {
        let calendar = Calendar.current
        if targetDate > now {
            // Future Countdown
            let components = calendar.dateComponents([.day, .hour, .minute, .second], from: now, to: targetDate)
            let days = components.day ?? 0
            let hours = components.hour ?? 0
            let minutes = components.minute ?? 0
            let seconds = components.second ?? 0
            
            var timeStr = ""
            if days > 0 {
                timeStr = "\(days)d \(hours)h \(minutes)m \(seconds)s"
            } else if hours > 0 {
                timeStr = "\(hours)h \(minutes)m \(seconds)s"
            } else if minutes > 0 {
                timeStr = "\(minutes)m \(seconds)s"
            } else {
                timeStr = "\(seconds)s"
            }
            
            let headline = "\(title) coming in"
            return (true, "COMING IN", headline, timeStr)
        } else {
            // Past Elapsed (also applies seamlessly when a future date is reached!)
            let components = calendar.dateComponents([.year, .day, .hour, .minute, .second], from: targetDate, to: now)
            let years = components.year ?? 0
            let days = components.day ?? 0
            let hours = components.hour ?? 0
            let minutes = components.minute ?? 0
            let seconds = components.second ?? 0
            
            var timeStr = ""
            if years > 0 {
                timeStr = "\(years)y \(days)d \(hours)h \(minutes)m \(seconds)s"
            } else if days > 0 {
                timeStr = "\(days)d \(hours)h \(minutes)m \(seconds)s"
            } else if hours > 0 {
                timeStr = "\(hours)h \(minutes)m \(seconds)s"
            } else if minutes > 0 {
                timeStr = "\(minutes)m \(seconds)s"
            } else {
                timeStr = "\(seconds)s"
            }
            
            let headline = "\(title) passed for"
            return (false, "PASSED FOR", headline, timeStr)
        }
    }
    
    private var filteredTimeEvents: [TimeEvent] {
        let now = liveNow
        switch timeTrackerCategoryTab {
        case "General":
            return viewModel.timeEvents.filter { !$0.isClosed }
        case "Closing Date":
            let calendar = Calendar.current
            let threshold = calendar.date(byAdding: .day, value: 3, to: now) ?? now.addingTimeInterval(86400 * 3)
            return viewModel.timeEvents.filter { event in
                guard !event.isClosed else { return false }
                return event.targetDate > now && event.targetDate <= threshold
            }
        case "Passed":
            return viewModel.timeEvents.filter { event in
                guard !event.isClosed else { return false }
                return event.targetDate <= now
            }
        case "Closed":
            return viewModel.timeEvents.filter { $0.isClosed }
        default:
            return viewModel.timeEvents
        }
    }
    
    private func renderTimeEventCard(_ event: TimeEvent) -> some View {
        let diff = formatTimeEventDiff(title: event.title, targetDate: event.targetDate, now: liveNow)
        
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                // Line 1: Full Event Title (Never cropped!)
                Text(event.title)
                    .font(DS.mono(13, .bold))
                    .foregroundColor(DS.color(event.isClosed ? .secondary : .white, event.isClosed ? DS.inkMuted : DS.ink))
                    .lineLimit(1)
                
                // Line 2: Glowing Monospaced Live Ticker
                Text(event.isClosed ? "Timer Off" : diff.timerText)
                    .font(DS.font(.system(size: 16, weight: .heavy, design: .monospaced), DS.pixel(15)))
                    .foregroundColor(DS.color(event.isClosed ? .secondary : (diff.isFuture ? Color(red: 0.22, green: 0.74, blue: 0.98) : Color(red: 0.98, green: 0.57, blue: 0.24)), event.isClosed ? DS.inkMuted : (diff.isFuture ? DS.ink : DS.inkSecondary)))
                
                // Line 3: Sleek Single-Line Badges & Compact Target Details
                HStack(spacing: 6) {
                    let isUnder24h = !event.isClosed && diff.isFuture && event.targetDate.timeIntervalSince(liveNow) <= 86400
                    Text(event.isClosed ? "CLOSED" : (isUnder24h ? "< 24H LEFT" : diff.badgeText))
                        .font(DS.mono(7.5, .bold))
                        .foregroundColor(DS.color(event.isClosed ? .gray : (isUnder24h ? Color(red: 1.0, green: 0.8, blue: 0.2) : (diff.isFuture ? Color(red: 0.22, green: 0.74, blue: 0.98) : Color(red: 0.98, green: 0.57, blue: 0.24))), event.isClosed ? DS.inkMuted : DS.ink))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(DS.color((event.isClosed ? Color.gray : (isUnder24h ? Color.yellow : (diff.isFuture ? Color.cyan : Color.orange))).opacity(0.18), DS.paper))
                        .cornerRadius(4)
                    
                    if event.timerType == .restart {
                        Text(DS.isGlass ? "🔄 \(event.restartFrequency.rawValue)" : "↻ \(event.restartFrequency.rawValue)")
                            .font(DS.mono(7.5, .bold))
                            .foregroundColor(DS.accent(.purple))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(DS.color(Color.purple.opacity(0.18), DS.paper))
                            .cornerRadius(4)
                    }
                    
                    if timeTrackerCategoryTab != "General" && !event.folder.isEmpty {
                        Text(DS.isGlass ? "📁 \(event.folder)" : "▸ \(event.folder)")
                            .font(DS.mono(8.5))
                            .foregroundColor(DS.color(.secondary.opacity(0.85), DS.inkMuted.opacity(0.85)))
                            .lineLimit(1)
                    }
                    
                    Text("• \(event.targetDate.formatted(date: .numeric, time: .shortened))")
                        .font(DS.mono(8.5))
                        .foregroundColor(DS.color(.secondary.opacity(0.85), DS.inkMuted.opacity(0.85)))
                        .lineLimit(1)
                    
                    if event.restartCount > 0 {
                        Text(DS.isGlass ? "• 🔄 \(event.restartCount)x" : "• ↻ \(event.restartCount)x")
                            .font(DS.mono(8.5, .semibold))
                            .foregroundColor(DS.accent(.purple))
                            .lineLimit(1)
                    }
                }
                .padding(.top, 1)
                .lineLimit(1)
            }
            
            Spacer()
            
            if isTimeTrackerEditMode {
                HStack(spacing: 8) {
                    // Close / Re-open Toggle Button
                    Button(action: {
                        viewModel.toggleTimeEventClosed(id: event.id)
                    }) {
                        Image(systemName: event.isClosed ? "arrow.triangle.2.circlepath" : "checkmark.circle")
                            .font(DS.mono(11))
                            .foregroundColor(DS.accent(event.isClosed ? .green : .orange))
                    }
                    .buttonStyle(.plain)
                    .help(event.isClosed ? "Re-open Timer" : "Close Timer")
                    
                    Button(action: {
                        editingTimeEventId = event.id
                        timeEventTitleInput = event.title
                        timeEventFolderInput = event.folder
                        timeEventDateInput = event.targetDate
                        timeEventTimerTypeInput = event.timerType
                        timeEventFrequencyInput = event.restartFrequency
                        isCreatingTimeEvent = false
                    }) {
                        Image(systemName: "pencil")
                            .font(DS.font(.system(size: 11), DS.mono(10.5)))
                            .foregroundColor(DS.muted)
                    }
                    .buttonStyle(.plain)
                    .help("Edit Event")
                    
                    Button(action: {
                        viewModel.deleteTimeEvent(id: event.id)
                    }) {
                        Image(systemName: "trash")
                            .font(DS.mono(11))
                            .foregroundColor(DS.accent(.red.opacity(0.8)))
                    }
                    .buttonStyle(.plain)
                    .help("Delete Event")
                }
            }
        }
        .padding(11)
        .background(DS.color(highlightedTimeEventId == event.id ? Color.cyan.opacity(0.12) : Color.white.opacity(0.04), highlightedTimeEventId == event.id ? DS.paper : DS.card))
        .cornerRadius(DS.radius)
        .overlay(
            RoundedRectangle(cornerRadius: DS.radius)
                .strokeBorder(DS.color(highlightedTimeEventId == event.id ? Color.cyan : Color.white.opacity(0.08), highlightedTimeEventId == event.id ? DS.ink : DS.border), lineWidth: DS.size(highlightedTimeEventId == event.id ? 1.5 : 1, highlightedTimeEventId == event.id ? 2 : DS.borderWidth))
        )
    }
    
    private var timeTrackerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header / New Event Button
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("TIME TRACKER & COUNTDOWNS")
                        .font(DS.mono(8.5, .bold))
                        .foregroundColor(DS.muted)
                    
                    Text("\(viewModel.timeEvents.filter { !$0.isClosed }.count) Active Timers")
                        .font(DS.mono(13, .bold))
                        .foregroundColor(DS.ink)
                }
                
                Spacer()
                
                Button(action: {
                    timeEventTitleInput = ""
                    timeEventFolderInput = ""
                    timeEventDateInput = Date().addingTimeInterval(86400)
                    timeEventTimerTypeInput = .unlimited
                    timeEventFrequencyInput = .daily
                    editingTimeEventId = nil
                    withAnimation(.spring(response: 0.35)) {
                        isCreatingTimeEvent.toggle()
                    }
                }) {
                    HStack(spacing: 5) {
                        Image(systemName: isCreatingTimeEvent ? "xmark.circle.fill" : "plus.circle.fill")
                            .font(DS.mono(11, .bold))
                        Text(isCreatingTimeEvent ? "Cancel" : "New Event")
                            .font(DS.mono(11, .bold))
                    }
                    .foregroundColor(DS.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(DS.accent(Color.blue.opacity(0.85)))
                    .cornerRadius(DS.radius)
                    .overlay(
                        RoundedRectangle(cornerRadius: DS.radius)
                            .strokeBorder(DS.accent(Color.white.opacity(0.12)), lineWidth: DS.borderWidth)
                    )
                }
                .buttonStyle(.plain)
            }
            
            // Category Tabs Header (General, Closing Date, Passed, Closed)
            HStack(spacing: 3) {
                ForEach(["General", "Closing Date", "Passed", "Closed"], id: \.self) { cat in
                    let count: Int = {
                        switch cat {
                        case "General": return viewModel.timeEvents.filter { !$0.isClosed }.count
                        case "Closing Date":
                            let threshold = Calendar.current.date(byAdding: .day, value: 3, to: liveNow) ?? liveNow.addingTimeInterval(86400 * 3)
                            return viewModel.timeEvents.filter { !$0.isClosed && $0.targetDate > liveNow && $0.targetDate <= threshold }.count
                        case "Passed": return viewModel.timeEvents.filter { !$0.isClosed && $0.targetDate <= liveNow }.count
                        case "Closed": return viewModel.timeEvents.filter { $0.isClosed }.count
                        default: return 0
                        }
                    }()
                    
                    let isSelected = timeTrackerCategoryTab == cat
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            timeTrackerCategoryTab = cat
                        }
                    }) {
                        HStack(spacing: 4) {
                            Text(DS.isGlass ? cat == "Closing Date" ? "Closing (≤3d)" : cat : cat == "Closing Date" ? "Closing ≤3d" : cat)
                                .font(DS.font(.system(size: 10, weight: isSelected ? .bold : .medium), DS.mono(9, isSelected ? .bold : .medium)))
                            if count > 0 {
                                Text("\(count)")
                                    .font(DS.font(.system(size: 8, weight: .bold), DS.mono(7.5, .bold)))
                                    .padding(.horizontal, DS.size(4, 3))
                                    .padding(.vertical, 1)
                                    .background(DS.color(isSelected ? Color.white.opacity(0.2) : Color.white.opacity(0.08), isSelected ? DS.onInk.opacity(0.25) : DS.inkMuted.opacity(0.2)))
                                    .cornerRadius(5)
                            }
                        }
                        .foregroundColor(DS.color(isSelected ? .white : .secondary, isSelected ? DS.onInk : DS.inkMuted))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(DS.color(isSelected ? Color.blue.opacity(0.85) : Color.clear, isSelected ? DS.ink : Color.clear))
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(DS.color(Color.white.opacity(0.04), DS.card))
            .cornerRadius(DS.radius)
            .overlay(
                RoundedRectangle(cornerRadius: DS.radius)
                    .strokeBorder(DS.color(Color.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
            )
            
            // Notification Authorization Warning Banner (if disabled in macOS System Settings)
            if !viewModel.isNotificationAuthorized {
                HStack(spacing: 8) {
                    Image(systemName: "bell.slash.fill")
                        .foregroundColor(DS.accent(.orange))
                        .font(DS.mono(11))
                    Text("Deadline alerts disabled in macOS System Settings")
                        .font(DS.mono(10, .medium))
                        .foregroundColor(DS.accent(.white.opacity(0.85)))
                    Spacer()
                    Button(action: {
                        viewModel.openSystemNotificationSettings()
                    }) {
                        Text("Enable")
                            .font(DS.mono(9, .bold))
                            .foregroundColor(DS.color(.black, DS.onInk))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(DS.accent(Color.orange))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(DS.color(Color.orange.opacity(0.12), DS.paper))
                .cornerRadius(DS.radius)
                .overlay(
                    RoundedRectangle(cornerRadius: DS.radius)
                        .strokeBorder(DS.accent(Color.orange.opacity(0.35)), lineWidth: DS.borderWidth)
                )
            }
            
            // Folder Control Toolbar (Only visible in "General" tab)
            if timeTrackerCategoryTab == "General" {
                HStack(spacing: 6) {
                    let areAllCollapsed = !viewModel.timeEventFolderOrder.isEmpty && viewModel.timeEventFolderOrder.allSatisfy { collapsedTimeFolders.contains($0) }
                    
                    if !viewModel.timeEventFolderOrder.isEmpty {
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if areAllCollapsed {
                                    collapsedTimeFolders.removeAll()
                                } else {
                                    collapsedTimeFolders = Set(viewModel.timeEventFolderOrder)
                                }
                            }
                        }) {
                            HStack(spacing: 3) {
                                Image(systemName: areAllCollapsed ? "chevron.down.circle" : "chevron.up.circle")
                                    .font(DS.mono(9, .bold))
                                Text(areAllCollapsed ? "Expand" : "Collapse")
                                    .font(DS.mono(9, .bold))
                            }
                            .foregroundColor(DS.ink)
                            .padding(.vertical, 4)
                            .padding(.horizontal, 7)
                            .background(DS.color(Color.white.opacity(0.1), DS.card))
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)
                    }
                    
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isTimeTrackerEditMode.toggle()
                        }
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: isTimeTrackerEditMode ? "checkmark.circle.fill" : "pencil")
                                .font(DS.mono(9, .bold))
                            Text(isTimeTrackerEditMode ? "Done" : "Edit")
                                .font(DS.mono(9, .bold))
                        }
                        .foregroundColor(DS.color(.white, isTimeTrackerEditMode ? DS.onInk : DS.ink))
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(DS.color(isTimeTrackerEditMode ? Color.blue : Color.white.opacity(0.1), isTimeTrackerEditMode ? DS.ink : DS.card))
                        .cornerRadius(DS.size(6, 4))
                        .dottedOutline(radius: 4, color: isTimeTrackerEditMode ? DS.ink : DS.border)
                    }
                    .buttonStyle(.plain)
                    
                    Spacer()
                    
                    Button(action: {
                        newTimeFolderNameInput = ""
                        withAnimation(.spring(response: 0.3)) {
                            isAddingTimeFolder.toggle()
                        }
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "folder.badge.plus")
                                .font(DS.mono(9.5, .bold))
                            Text("+ Folder")
                                .font(DS.mono(9, .bold))
                        }
                        .foregroundColor(DS.ink)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(DS.color(Color.white.opacity(0.1), DS.card))
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                }
                
                // Add Folder Input Card
                if isAddingTimeFolder {
                    HStack(spacing: 8) {
                        TextField("Folder Name (e.g. Work, Personal)...", text: $newTimeFolderNameInput)
                            .textFieldStyle(.plain)
                            .font(DS.mono(11))
                            .padding(6)
                            .background(DS.color(Color.white.opacity(0.06), DS.paper))
                            .cornerRadius(6)
                        
                        Button("Add") {
                            let clean = newTimeFolderNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !clean.isEmpty {
                                viewModel.addTimeEventFolder(name: clean)
                                isAddingTimeFolder = false
                            }
                        }
                        .font(DS.mono(11, .bold))
                        .foregroundColor(DS.accent(.blue))
                        .buttonStyle(.plain)
                        
                        Button("Cancel") {
                            isAddingTimeFolder = false
                        }
                        .font(DS.mono(11))
                        .foregroundColor(DS.muted)
                        .buttonStyle(.plain)
                    }
                    .padding(8)
                    .background(DS.color(Color.white.opacity(0.03), DS.paper))
                    .cornerRadius(6)
                }
            }
            
            // Create / Edit Form Card
            if isCreatingTimeEvent || editingTimeEventId != nil {
                VStack(alignment: .leading, spacing: 10) {
                    Text(editingTimeEventId != nil ? "EDIT EVENT TIMER" : "CREATE NEW TIME TARGET")
                        .font(DS.mono(9, .bold))
                        .foregroundColor(DS.accent(.orange))
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text("EVENT TITLE")
                            .font(DS.mono(8.5, .semibold))
                            .foregroundColor(DS.muted)
                        
                        TextField("e.g. Daily Standup, Birthday, Launch", text: $timeEventTitleInput)
                            .textFieldStyle(.plain)
                            .font(DS.mono(12))
                            .padding(7)
                            .background(DS.color(Color.white.opacity(0.06), DS.paper))
                            .cornerRadius(6)
                    }
                    
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("FOLDER")
                                .font(DS.mono(8.5, .semibold))
                                .foregroundColor(DS.muted)
                            
                            Picker("", selection: $timeEventFolderInput) {
                                Text("(No Folder / Root)").tag("")
                                ForEach(viewModel.timeEventFolderOrder, id: \.self) { folderName in
                                    Text(folderName).tag(folderName)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                        }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text("MODE")
                                .font(DS.mono(8.5, .semibold))
                                .foregroundColor(DS.muted)
                            
                            Picker("", selection: $timeEventTimerTypeInput) {
                                Text("Unlimited").tag(TimerType.unlimited)
                                Text("One-Time").tag(TimerType.oneTime)
                                Text("Restart").tag(TimerType.restart)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }
                    }
                    
                    if timeEventTimerTypeInput == .restart {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("RESTART FREQUENCY")
                                .font(DS.mono(8.5, .semibold))
                                .foregroundColor(DS.accent(.orange))
                            
                            Picker("", selection: $timeEventFrequencyInput) {
                                Text("Daily").tag(RestartFrequency.daily)
                                Text("Weekly").tag(RestartFrequency.weekly)
                                Text("Monthly").tag(RestartFrequency.monthly)
                                Text("Yearly").tag(RestartFrequency.yearly)
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }
                        
                        switch timeEventFrequencyInput {
                        case .daily:
                            VStack(alignment: .leading, spacing: 4) {
                                Text("DAILY TIME")
                                    .font(DS.mono(8.5, .semibold))
                                    .foregroundColor(DS.muted)
                                
                                DatePicker("", selection: $timeEventDateInput, displayedComponents: [.hourAndMinute])
                                    .datePickerStyle(.field)
                                    .labelsHidden()
                                    .padding(4)
                                    .background(DS.color(Color.white.opacity(0.06), DS.paper))
                                    .cornerRadius(6)
                            }
                        case .weekly:
                            VStack(alignment: .leading, spacing: 4) {
                                Text("WEEKLY DAY & TIME")
                                    .font(DS.mono(8.5, .semibold))
                                    .foregroundColor(DS.muted)
                                
                                HStack(spacing: 8) {
                                    Picker("", selection: timeEventWeeklyDayBinding) {
                                        Text("Monday").tag(2)
                                        Text("Tuesday").tag(3)
                                        Text("Wednesday").tag(4)
                                        Text("Thursday").tag(5)
                                        Text("Friday").tag(6)
                                        Text("Saturday").tag(7)
                                        Text("Sunday").tag(1)
                                    }
                                    .pickerStyle(.menu)
                                    .labelsHidden()
                                    
                                    DatePicker("", selection: $timeEventDateInput, displayedComponents: [.hourAndMinute])
                                        .datePickerStyle(.field)
                                        .labelsHidden()
                                        .padding(4)
                                        .background(DS.color(Color.white.opacity(0.06), DS.paper))
                                        .cornerRadius(6)
                                }
                            }
                        case .monthly:
                            VStack(alignment: .leading, spacing: 4) {
                                Text("MONTHLY DAY & TIME")
                                    .font(DS.mono(8.5, .semibold))
                                    .foregroundColor(DS.muted)
                                
                                HStack(spacing: 8) {
                                    Picker("", selection: timeEventMonthlyDayBinding) {
                                        ForEach(1...31, id: \.self) { day in
                                            Text("Day \(day)").tag(day)
                                        }
                                    }
                                    .pickerStyle(.menu)
                                    .labelsHidden()
                                    
                                    DatePicker("", selection: $timeEventDateInput, displayedComponents: [.hourAndMinute])
                                        .datePickerStyle(.field)
                                        .labelsHidden()
                                        .padding(4)
                                        .background(DS.color(Color.white.opacity(0.06), DS.paper))
                                        .cornerRadius(6)
                                }
                            }
                        case .yearly:
                            VStack(alignment: .leading, spacing: 4) {
                                Text("YEARLY DATE & TIME")
                                    .font(DS.mono(8.5, .semibold))
                                    .foregroundColor(DS.muted)
                                
                                DatePicker("", selection: $timeEventDateInput, displayedComponents: [.date, .hourAndMinute])
                                    .datePickerStyle(.field)
                                    .labelsHidden()
                                    .padding(4)
                                    .background(DS.color(Color.white.opacity(0.06), DS.paper))
                                    .cornerRadius(6)
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("TARGET DATE & TIME")
                                .font(DS.mono(8.5, .semibold))
                                .foregroundColor(DS.muted)
                            
                            DatePicker("", selection: $timeEventDateInput, displayedComponents: [.date, .hourAndMinute])
                                .datePickerStyle(.field)
                                .labelsHidden()
                                .padding(4)
                                .background(DS.color(Color.white.opacity(0.06), DS.paper))
                                .cornerRadius(6)
                        }
                    }
                    
                    HStack {
                        Spacer()
                        
                        Button("Cancel") {
                            withAnimation(.spring(response: 0.35)) {
                                isCreatingTimeEvent = false
                                editingTimeEventId = nil
                            }
                        }
                        .buttonStyle(.plain)
                        .font(DS.mono(11))
                        .foregroundColor(DS.muted)
                        
                        Button(action: {
                            if let editId = editingTimeEventId {
                                let isClosedCurrent = viewModel.timeEvents.first(where: { $0.id == editId })?.isClosed ?? false
                                viewModel.updateTimeEvent(
                                    id: editId,
                                    title: timeEventTitleInput,
                                    folder: timeEventFolderInput,
                                    targetDate: timeEventDateInput,
                                    timerType: timeEventTimerTypeInput,
                                    restartFrequency: timeEventFrequencyInput,
                                    isClosed: isClosedCurrent
                                )
                            } else {
                                viewModel.addTimeEvent(
                                    title: timeEventTitleInput,
                                    folder: timeEventFolderInput,
                                    targetDate: timeEventDateInput,
                                    timerType: timeEventTimerTypeInput,
                                    restartFrequency: timeEventFrequencyInput
                                )
                            }
                            withAnimation(.spring(response: 0.35)) {
                                isCreatingTimeEvent = false
                                editingTimeEventId = nil
                            }
                        }) {
                            Text(editingTimeEventId != nil ? "Save Changes" : "Create Timer")
                                .font(DS.mono(11, .bold))
                                .foregroundColor(DS.onAccent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(DS.accent(Color.blue.opacity(0.85)))
                                .cornerRadius(DS.radius)
                                .overlay(
                                    RoundedRectangle(cornerRadius: DS.radius)
                                        .strokeBorder(DS.accent(Color.white.opacity(0.12)), lineWidth: DS.borderWidth)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .background(DS.color(Color.white.opacity(0.04), DS.card))
                .cornerRadius(DS.radius)
                .overlay(
                    RoundedRectangle(cornerRadius: DS.radius)
                        .strokeBorder(DS.color(Color.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
                )
            }
            
            // Events List View (by Category Tab)
            if timeTrackerCategoryTab == "General" {
                // GENERAL TAB: Render Folders & Timers as Collapsible Groups
                let rootEvents = viewModel.timeEvents.filter { !$0.isClosed && $0.folder.isEmpty }
                
                if rootEvents.isEmpty && viewModel.timeEventFolderOrder.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "timer")
                            .font(DS.mono(26))
                            .foregroundColor(DS.color(.secondary.opacity(0.5), DS.inkMuted.opacity(0.5)))
                        Text("No Timers Added Yet")
                            .font(DS.mono(12, .medium))
                            .foregroundColor(DS.muted)
                        Text("Click '+ New Event' or '+ New Folder' to get started.")
                            .font(DS.mono(10))
                            .foregroundColor(DS.color(.secondary.opacity(0.7), DS.inkMuted.opacity(0.7)))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 26)
                    .background(DS.color(Color.white.opacity(0.02), DS.paper))
                    .cornerRadius(DS.radius)
                } else {
                    VStack(spacing: 12) {
                        // Uncategorized / Root Timers
                        if !rootEvents.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                if !viewModel.timeEventFolderOrder.isEmpty {
                                    Text("UNCATEGORIZED")
                                        .font(DS.mono(8, .bold))
                                        .foregroundColor(DS.muted)
                                        .padding(.leading, 2)
                                }
                                
                                ForEach(rootEvents) { event in
                                    renderTimeEventCard(event)
                                }
                            }
                        }
                        
                        // User Folders with Collapsible Sections
                        ForEach(viewModel.timeEventFolderOrder, id: \.self) { folderName in
                            let folderEvents = viewModel.timeEvents.filter { !$0.isClosed && $0.folder == folderName }
                            let isCollapsed = collapsedTimeFolders.contains(folderName)
                            
                            VStack(alignment: .leading, spacing: 8) {
                                // Collapsible Folder Header
                                HStack(spacing: 6) {
                                    Button(action: {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            if isCollapsed {
                                                collapsedTimeFolders.remove(folderName)
                                            } else {
                                                collapsedTimeFolders.insert(folderName)
                                            }
                                        }
                                    }) {
                                        HStack(spacing: 6) {
                                            Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                                                .font(DS.mono(10, .bold))
                                                .foregroundColor(DS.muted)
                                            
                                            Image(systemName: "folder.fill")
                                                .font(DS.mono(11))
                                                .foregroundColor(DS.accent(.orange))
                                            
                                            Text(folderName)
                                                .font(DS.mono(12, .bold))
                                                .foregroundColor(DS.ink)
                                            
                                            Text("\(folderEvents.count)")
                                                .font(DS.mono(8.5, .bold))
                                                .foregroundColor(DS.accent(.orange))
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(DS.color(Color.orange.opacity(0.18), DS.paper))
                                                .cornerRadius(5)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    
                                    Spacer()
                                    
                                    if isTimeTrackerEditMode {
                                        HStack(spacing: 4) {
                                            Button(action: {
                                                viewModel.moveTimeEventFolderUp(name: folderName)
                                            }) {
                                                Image(systemName: "chevron.up")
                                                    .font(DS.mono(10))
                                                    .foregroundColor(DS.muted)
                                            }
                                            .buttonStyle(.plain)
                                            
                                            Button(action: {
                                                viewModel.moveTimeEventFolderDown(name: folderName)
                                            }) {
                                                Image(systemName: "chevron.down")
                                                    .font(DS.mono(10))
                                                    .foregroundColor(DS.muted)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        
                                        Button(action: {
                                            timeEventTitleInput = ""
                                            timeEventFolderInput = folderName
                                            timeEventDateInput = Date().addingTimeInterval(86400)
                                            timeEventTimerTypeInput = .unlimited
                                            timeEventFrequencyInput = .daily
                                            editingTimeEventId = nil
                                            withAnimation(.spring(response: 0.35)) {
                                                isCreatingTimeEvent = true
                                            }
                                        }) {
                                            Image(systemName: "plus.circle")
                                                .font(DS.mono(11))
                                                .foregroundColor(DS.accent(.orange))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Add timer to this folder")
                                        
                                        Button(action: {
                                            viewModel.deleteTimeEventFolder(name: folderName)
                                        }) {
                                            Image(systemName: "trash")
                                                .font(DS.mono(10))
                                                .foregroundColor(DS.accent(.red.opacity(0.7)))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Delete Folder")
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(DS.color(Color.white.opacity(0.04), DS.card))
                                .cornerRadius(6)
                                
                                // Collapsible Content
                                if !isCollapsed {
                                    if folderEvents.isEmpty {
                                        Text("No active timers in this folder.")
                                            .font(DS.mono(10))
                                            .foregroundColor(DS.color(.secondary.opacity(0.6), DS.inkMuted.opacity(0.6)))
                                            .padding(.leading, 12)
                                            .padding(.vertical, 4)
                                    } else {
                                        VStack(spacing: 8) {
                                            ForEach(folderEvents) { event in
                                                renderTimeEventCard(event)
                                            }
                                        }
                                        .padding(.leading, 6)
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                // CLOSING DATE, PASSED, and CLOSED TABS: Direct Clean Event List (No Folder Headers)
                if filteredTimeEvents.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "timer")
                            .font(DS.mono(26))
                            .foregroundColor(DS.color(.secondary.opacity(0.5), DS.inkMuted.opacity(0.5)))
                        Text(timeTrackerCategoryTab == "Closed" ? "No Closed Events" : (timeTrackerCategoryTab == "Passed" ? "No Passed Events" : "No Closing Timers"))
                            .font(DS.mono(12, .medium))
                            .foregroundColor(DS.muted)
                        Text("Timers matching this view will appear here.")
                            .font(DS.mono(10))
                            .foregroundColor(DS.color(.secondary.opacity(0.7), DS.inkMuted.opacity(0.7)))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 26)
                    .background(DS.color(Color.white.opacity(0.02), DS.paper))
                    .cornerRadius(DS.radius)
                } else {
                    VStack(spacing: 10) {
                        ForEach(filteredTimeEvents) { event in
                            renderTimeEventCard(event)
                        }
                    }
                }
            }
        }
        .padding(.bottom, 20)
        .onAppear {
            startTimeTickerIfNeeded()
            viewModel.checkNotificationSettings()
        }
        .onDisappear {
            stopTimeTicker()
        }
        .onChange(of: safeTopTab) { _ in
            startTimeTickerIfNeeded()
        }
        .onChange(of: showSettings) { _ in
            startTimeTickerIfNeeded()
        }
    }
    
    private func tabInfoForId(_ id: Int) -> (title: String, icon: String, color: Color) {
        switch id {
        case 0: return ("Disk Insight", "chart.pie.fill", DS.accent(.cyan))
        case 1: return ("Custom Commands", "terminal.fill", DS.accent(.blue))
        case 2: return ("Quick Note", "note.text", DS.accent(.yellow))
        case 4: return ("Screen Recorder", "record.circle", DS.accent(.red))
        case 5: return ("Time Tracker", "timer", DS.accent(.orange))
        default: return ("Tab", "square.fill", .white)
        }
    }
    
    private func isTabEnabled(_ id: Int) -> Bool {
        switch id {
        case 0: return viewModel.enableDiskInsight
        case 1: return viewModel.enableCustomCommands
        case 2: return viewModel.enableQuickNotes
        case 4: return viewModel.enableScreenRecorder
        case 5: return viewModel.enableTimeTracker
        default: return false
        }
    }
    
    private func bindingForTabId(_ id: Int) -> Binding<Bool> {
        switch id {
        case 0:
            return Binding(get: { viewModel.enableDiskInsight }, set: { viewModel.setTweak("TweakDiskInsight", value: $0) })
        case 1:
            return Binding(get: { viewModel.enableCustomCommands }, set: { viewModel.setTweak("TweakCustomCommands", value: $0) })
        case 2:
            return Binding(get: { viewModel.enableQuickNotes }, set: { viewModel.setTweak("TweakQuickNote", value: $0) })
        case 4:
            return Binding(get: { viewModel.enableScreenRecorder }, set: { viewModel.setTweak("TweakScreenRecorder", value: $0) })
        case 5:
            return Binding(get: { viewModel.enableTimeTracker }, set: { viewModel.setTweak("TweakTimeTracker", value: $0) })
        default:
            return .constant(true)
        }
    }
    
    private var settingsView: some View {
        VStack(spacing: 0) {
            Picker("", selection: $settingsActiveTab) {
                Text("About").tag(0)
                Text("Tweak").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 6)
            
            DSRule(glassOpacity: 0.15)
            
            if settingsActiveTab == 0 {
                ScrollView(.vertical, showsIndicators: true) {
                    aboutMePanel
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        // Menu Bar Logo Section
                        VStack(alignment: .leading, spacing: 6) {
                            Text("MENU BAR LOGO CUSTOMIZATION")
                                .font(DS.mono(8, .bold))
                                .foregroundColor(DS.muted)
                            
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Menu Bar Icon", systemImage: "paintpalette.fill")
                                    .font(DS.mono(11, .semibold))
                                    .foregroundColor(DS.accent(.white.opacity(0.85)))
                                
                                Picker("", selection: Binding(
                                    get: { viewModel.selectedLogo },
                                    set: { viewModel.setSelectedLogo($0) }
                                )) {
                                    Text("Classic").tag("classic")
                                    Text("Walter").tag("walter")
                                    Text("Spider").tag("spiderman")
                                    Text("Batman").tag("batman")
                                }
                                .pickerStyle(.segmented)
                                .controlSize(.small)
                                .frame(maxWidth: .infinity)
                            }
                            .padding(10)
                            .background(DS.color(Color.white.opacity(0.04), DS.card))
                            .cornerRadius(DS.radius)
                            .overlay(
                                RoundedRectangle(cornerRadius: DS.radius)
                                    .strokeBorder(DS.color(Color.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
                            )
                            
                            // Active Recording Logo Section
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Active Recording Icon", systemImage: "record.circle.fill")
                                    .font(DS.mono(11, .semibold))
                                    .foregroundColor(DS.accent(.white.opacity(0.85)))
                                
                                Picker("", selection: Binding(
                                    get: { viewModel.selectedRecordLogo },
                                    set: { viewModel.setSelectedRecordLogo($0) }
                                )) {
                                    Text("Phoenix").tag("phoenix")
                                    Text("Record").tag("recording")
                                    Text("Fire").tag("fire")
                                }
                                .pickerStyle(.segmented)
                                .controlSize(.small)
                                .frame(maxWidth: .infinity)
                            }
                            .padding(10)
                            .background(DS.color(Color.white.opacity(0.04), DS.card))
                            .cornerRadius(DS.radius)
                            .overlay(
                                RoundedRectangle(cornerRadius: DS.radius)
                                    .strokeBorder(DS.color(Color.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
                            )
                        }
                        
                        // Theme Section
                        VStack(alignment: .leading, spacing: 6) {
                            Text("THEME")
                                .font(DS.mono(8, .bold))
                                .foregroundColor(DS.muted)
                            
                            VStack(alignment: .leading, spacing: 8) {
                                Label("App Theme", systemImage: "circle.lefthalf.filled")
                                    .font(DS.mono(11, .semibold))
                                    .foregroundColor(DS.accent(.white.opacity(0.85)))
                                
                                Picker("", selection: Binding(
                                    get: { viewModel.appTheme },
                                    set: { viewModel.setAppTheme($0) }
                                )) {
                                    ForEach(AppTheme.allCases) { theme in
                                        Text(theme.title).tag(theme)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .controlSize(.small)
                                .frame(maxWidth: .infinity)
                            }
                            .padding(10)
                            .background(DS.color(Color.white.opacity(0.04), DS.card))
                            .cornerRadius(DS.radius)
                            .overlay(
                                RoundedRectangle(cornerRadius: DS.radius)
                                    .strokeBorder(DS.color(Color.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
                            )
                        }
                        
                        DSRule(glassOpacity: 0.12)
                            .padding(.vertical, 4)
                            
                        Text("TAB ORDER & DISPLAY TWEAKS")
                            .font(DS.mono(8, .bold))
                            .foregroundColor(DS.muted)
                            .padding(.top, 4)
                        
                        Text("Use ▲ and ▼ arrows to reorder navigation tabs, or toggle switches to show/hide them:")
                            .font(DS.mono(10))
                            .foregroundColor(DS.muted)
                            .padding(.bottom, 4)
                        
                        VStack(spacing: 8) {
                            ForEach(Array(viewModel.tabOrder.enumerated()), id: \.element) { index, tabId in
                                let tabInfo = tabInfoForId(tabId)
                                HStack(spacing: 8) {
                                    Image(systemName: tabInfo.icon)
                                        .foregroundColor(DS.accent(tabInfo.color))
                                        .font(DS.mono(11))
                                        .frame(width: 18)
                                    
                                    Text(tabInfo.title)
                                        .font(DS.mono(11, .semibold))
                                        .foregroundColor(DS.ink)
                                    
                                    Spacer()
                                    
                                    // Move Up & Down controls
                                    HStack(spacing: 3) {
                                        Button(action: {
                                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                                viewModel.moveTabUp(at: index)
                                            }
                                        }) {
                                            Image(systemName: "chevron.up")
                                                .font(DS.mono(9, .bold))
                                                .foregroundColor(DS.color(index > 0 ? .white : .secondary.opacity(0.3), index > 0 ? DS.ink : DS.inkMuted.opacity(0.4)))
                                                .padding(4)
                                                .background(DS.color(Color.white.opacity(index > 0 ? 0.08 : 0.02), index > 0 ? DS.card : DS.paper))
                                                .cornerRadius(4)
                                        }
                                        .disabled(index == 0)
                                        .buttonStyle(.plain)
                                        
                                        Button(action: {
                                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                                viewModel.moveTabDown(at: index)
                                            }
                                        }) {
                                            Image(systemName: "chevron.down")
                                                .font(DS.mono(9, .bold))
                                                .foregroundColor(DS.color(index < viewModel.tabOrder.count - 1 ? .white : .secondary.opacity(0.3), index < viewModel.tabOrder.count - 1 ? DS.ink : DS.inkMuted.opacity(0.4)))
                                                .padding(4)
                                                .background(DS.color(Color.white.opacity(index < viewModel.tabOrder.count - 1 ? 0.08 : 0.02), index < viewModel.tabOrder.count - 1 ? DS.card : DS.paper))
                                                .cornerRadius(4)
                                        }
                                        .disabled(index == viewModel.tabOrder.count - 1)
                                        .buttonStyle(.plain)
                                    }
                                    
                                    Toggle("", isOn: bindingForTabId(tabId))
                                        .toggleStyle(.switch)
                                        .labelsHidden()
                                        .scaleEffect(0.7)
                                        .frame(width: 28, height: 16)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(DS.color(tabInfo.color.opacity(0.08), DS.paper))
                                .cornerRadius(6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(DS.color(tabInfo.color.opacity(0.25), DS.border), lineWidth: DS.borderWidth)
                                )
                            }
                        }
                        .padding(8)
                        .background(DS.color(Color.white.opacity(0.03), DS.paper))
                        .cornerRadius(DS.radius)
                        
                        HStack {
                            Spacer()
                            Button(action: {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    viewModel.resetTabOrder()
                                }
                            }) {
                                Label("Reset Tab Order", systemImage: "arrow.counterclockwise")
                                    .font(DS.mono(9.5, .medium))
                                    .foregroundColor(DS.muted)
                            }
                            .buttonStyle(.plain)
                        }
                        
                        Text("Disabled features are hidden immediately from navigation tab bar.")
                            .font(DS.mono(9))
                            .foregroundColor(DS.color(.white.opacity(0.35), DS.inkMuted.opacity(0.7)))
                            .padding(.top, 6)
                        
                        DSRule(glassOpacity: 0.12)
                            .padding(.vertical, 4)
                        
                        // Tab Keyboard Shortcuts Section
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("TAB KEYBOARD SHORTCUTS")
                                    .font(DS.mono(8, .bold))
                                    .foregroundColor(DS.muted)
                                Spacer()
                                Button(action: {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                        viewModel.resetTabShortcutsToDefault()
                                    }
                                }) {
                                    Label("Reset Shortcuts", systemImage: "arrow.counterclockwise")
                                        .font(DS.mono(9.5, .medium))
                                        .foregroundColor(DS.muted)
                                }
                                .buttonStyle(.plain)
                            }
                            
                            Text("Shortcuts active when Mac ASC is open. Click any shortcut badge to record a new key combination:")
                                .font(DS.mono(10))
                                .foregroundColor(DS.muted)
                                .padding(.bottom, 2)
                            
                            VStack(spacing: 6) {
                                ForEach(StorageViewModel.allTabIds, id: \.self) { tabId in
                                    let tabInfo = tabInfoForId(tabId)
                                    let isEnabled = isTabEnabled(tabId)
                                    let shortcut = viewModel.tabShortcuts[tabId]
                                    let isRecording = recordingShortcutTabId == tabId
                                    
                                    HStack(spacing: 8) {
                                        Image(systemName: tabInfo.icon)
                                            .foregroundColor(DS.color(isEnabled ? tabInfo.color : .secondary, isEnabled ? DS.ink : DS.inkMuted))
                                            .font(DS.mono(11))
                                            .frame(width: 18)
                                        
                                        Text(tabInfo.title)
                                            .font(DS.mono(11, .semibold))
                                            .foregroundColor(DS.color(isEnabled ? .white : .secondary, isEnabled ? DS.ink : DS.inkMuted))
                                        
                                        Spacer()
                                        
                                        Button(action: {
                                            if recordingShortcutTabId == tabId {
                                                recordingShortcutTabId = nil
                                            } else {
                                                recordingShortcutTabId = tabId
                                            }
                                        }) {
                                            HStack(spacing: 4) {
                                                if isRecording {
                                                    Image(systemName: "keyboard.fill")
                                                        .font(DS.mono(9))
                                                        .foregroundColor(DS.color(.yellow, DS.onInk))
                                                    Text("Press Key...")
                                                        .font(DS.mono(10, .bold))
                                                        .foregroundColor(DS.color(.yellow, DS.onInk))
                                                } else {
                                                    Text(shortcut?.displayString ?? "None")
                                                        .font(DS.font(.system(size: 10, weight: .bold, design: .monospaced), DS.mono(10, .bold)))
                                                        .foregroundColor(DS.ink)
                                                }
                                            }
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(DS.color(isRecording ? Color.yellow.opacity(0.2) : Color.white.opacity(0.1), isRecording ? DS.ink : DS.card))
                                            .cornerRadius(5)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 5)
                                                    .strokeBorder(DS.color(isRecording ? Color.yellow.opacity(0.6) : Color.white.opacity(0.2), isRecording ? DS.ink : DS.ink), lineWidth: DS.borderWidth)
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        .disabled(!isEnabled)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(DS.color(Color.white.opacity(0.03), DS.paper))
                                    .cornerRadius(6)
                                }
                            }
                        }
                        .padding(8)
                        .background(DS.color(Color.white.opacity(0.03), DS.paper))
                        .cornerRadius(DS.radius)
                        
                        DSRule(glassOpacity: 0.12)
                            .padding(.vertical, 4)
                        
                        Text("BACKUP & RESTORE")
                            .font(DS.mono(8, .bold))
                            .foregroundColor(DS.muted)
                        
                        Text("Export your customized commands, quick notes, pinned folders, and time events, or import a previously saved backup file:")
                            .font(DS.mono(9.5))
                            .foregroundColor(DS.muted)
                            .padding(.bottom, 4)
                        
                        HStack(spacing: 12) {
                            Button(action: {
                                viewModel.backupUserSettings()
                            }) {
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.down.doc.fill")
                                    Text("Export Backup...")
                                }
                                .font(DS.mono(10.5, .bold))
                                .foregroundColor(DS.onAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(DS.accent(Color.blue))
                                .cornerRadius(6)
                            }
                            .buttonStyle(.plain)
                            
                            Button(action: {
                                viewModel.restoreUserSettings()
                            }) {
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.up.doc.fill")
                                    Text("Import Backup...")
                                }
                                .font(DS.mono(10.5, .bold))
                                .foregroundColor(DS.ink)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(DS.color(Color.white.opacity(0.08), DS.card))
                                .cornerRadius(6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(DS.accent(Color.white.opacity(0.12)), lineWidth: DS.borderWidth)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

// MARK: - Subviews

extension DropdownView {
    
    // Header
    private var headerView: some View {
        ZStack {
            // Left-aligned actions (Settings / Back button)
            HStack {
                if showSettings {
                    Button(action: {
                        showSettings = false
                    }) {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.left")
                                .font(DS.mono(11, .bold))
                            Text("Back")
                                .font(DS.mono(10, .bold))
                        }
                        .foregroundColor(DS.accent(.blue))
                    }
                    .buttonStyle(.plain)
                    .help("Back to Main Dashboard")
                } else {
                    Button(action: {
                        showSettings = true
                    }) {
                        Image(systemName: "gearshape")
                            .font(DS.mono(13, .semibold))
                            .foregroundColor(DS.muted)
                    }
                    .buttonStyle(.plain)
                    .help("Settings")
                }
                
                Spacer()
            }

            // Centered Title & Icon
            HStack(spacing: 6) {
                let logoInfo = viewModel.getLogoFileInfo()
                if logoInfo.ext == "system" {
                    Image(systemName: logoInfo.name)
                        .foregroundColor(DS.accent(.blue))
                        .font(DS.font(.title2, DS.pixel(22)))
                } else if let nsImage = LogoCache.image(named: logoInfo.name, extension: logoInfo.ext) {
                    Image(nsImage: nsImage)
                        .renderingMode(.template)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 23, height: 23)
                        .foregroundColor(DS.ink)
                } else {
                    Image(systemName: "externaldrive")
                        .foregroundColor(DS.accent(.blue))
                        .font(DS.font(.title3, DS.pixel(17)))
                }
                
                Text("Mac ASC")
                    .font(DS.font(.headline.weight(.bold), DS.pixel(17, bold: true)))
                    .foregroundColor(DS.ink)
                
                if viewModel.isScanning {
                    Circle()
                        .fill(DS.accent(Color.blue))
                        .frame(width: 6, height: 6)
                        .scaleEffect(viewModel.isScanning ? 1.2 : 1.0)
                        .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: viewModel.isScanning)
                }
            }
            
            // Right-aligned actions
            HStack {
                Spacer()
                
                Button(action: {
                    viewModel.refresh()
                }) {
                    Image(systemName: "arrow.clockwise")
                        .font(DS.mono(13, .semibold))
                        .foregroundColor(DS.muted)
                        .rotationEffect(.degrees(viewModel.isScanning ? 360 : 0))
                        .animation(viewModel.isScanning ? .linear(duration: 1.2).repeatForever(autoreverses: false) : .default, value: viewModel.isScanning)
                }
                .buttonStyle(.plain)
                .help("Scan disk spaces")
                .disabled(viewModel.isScanning)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var appLogoImage: NSImage? {
        if let bundleUrl = Bundle.main.url(forResource: "MacASC_logo", withExtension: "png"),
           let img = NSImage(contentsOf: bundleUrl) {
            return img
        }
        let devPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/MacASC_logo.png")
        if let img = NSImage(contentsOf: devPath) {
            return img
        }
        if let mainIcon = NSApplication.shared.applicationIconImage {
            return mainIcon
        }
        return nil
    }

    // About Me Popover Panel
    private var aboutMePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                if let logo = appLogoImage {
                    Image(nsImage: logo)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 28, height: 28)
                        .cornerRadius(5)
                } else {
                    Image(systemName: "externaldrive")
                        .foregroundColor(DS.accent(.blue))
                        .font(DS.font(.title3, DS.pixel(17)))
                }
                
                Text("Mac ASC")
                    .font(DS.font(.headline.weight(.bold), DS.pixel(17, bold: true)))
                    .foregroundColor(DS.ink)
            }
            
            DSRule(glassTint: 0.12)
            
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("DEVELOPED BY")
                        .font(DS.mono(8, .bold))
                        .foregroundColor(DS.muted)
                    Text("Rian Islam Aornob")
                        .font(DS.font(.subheadline, DS.mono(12, .medium)))
                        .fontWeight(.bold)
                        .foregroundColor(DS.ink)
                    
                    HStack(spacing: 4) {
                        Image(systemName: "globe")
                            .font(DS.mono(8))
                            .foregroundColor(DS.accent(.blue))
                        Link("Portfolio Website", destination: URL(string: "https://portfolio-rian-islams-projects.vercel.app/")!)
                            .font(DS.mono(9))
                            .foregroundColor(DS.accent(.blue))
                    }
                    .padding(.top, 1)
                    
                    HStack(spacing: 4) {
                        Image(systemName: "envelope.fill")
                            .font(DS.mono(8))
                            .foregroundColor(DS.muted)
                        Text("rianislam@duck.com")
                            .font(DS.mono(9))
                            .foregroundColor(DS.accent(.white.opacity(0.8)))
                    }
                }
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("LANGUAGES USED")
                        .font(DS.mono(8, .bold))
                        .foregroundColor(DS.muted)
                    Text("Swift, SwiftUI, AppKit")
                        .font(DS.font(.subheadline, DS.mono(12, .medium)))
                        .foregroundColor(DS.accent(.white.opacity(0.9)))
                }
                
                VStack(alignment: .leading, spacing: 4) {
                    Text("SECURITY & PRIVACY")
                        .font(DS.mono(8, .bold))
                        .foregroundColor(DS.muted)
                    
                    VStack(alignment: .leading, spacing: 6) {
                        Label {
                            Text("100% Offline (No online footprint)")
                                .font(DS.font(.caption, DS.mono(11)))
                                .foregroundColor(DS.accent(.white.opacity(0.85)))
                        } icon: {
                            Image(systemName: "wifi.slash")
                                .foregroundColor(DS.accent(.green))
                                .font(DS.mono(10))
                        }
                        
                        Label {
                            Text("ATS Lock (OS rejects internet)")
                                .font(DS.font(.caption, DS.mono(11)))
                                .foregroundColor(DS.accent(.white.opacity(0.85)))
                        } icon: {
                            Image(systemName: "shield.fill")
                                .foregroundColor(DS.accent(.green))
                                .font(DS.mono(10))
                        }
                        
                        Label {
                            Text("Zero External Dependencies")
                                .font(DS.font(.caption, DS.mono(11)))
                                .foregroundColor(DS.accent(.white.opacity(0.85)))
                        } icon: {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundColor(DS.accent(.green))
                                .font(DS.mono(10))
                        }
                    }
                }
                
                VStack(alignment: .leading, spacing: 5) {
                    Text("APPLICATION DISK FOOTPRINT")
                        .font(DS.mono(8, .bold))
                        .foregroundColor(DS.muted)
                    
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("App Binary (.app)")
                                .font(DS.mono(9))
                                .foregroundColor(DS.accent(.white.opacity(0.8)))
                            Spacer()
                            Text(viewModel.appBundleSize.formattedStorageSize())
                                .font(DS.mono(9))
                                .fontWeight(.medium)
                                .foregroundColor(DS.ink)
                        }
                        
                        DSRule(glassTint: 0.08)
                        
                        Text("USER DATA & CONFIG")
                            .font(DS.mono(7, .bold))
                            .foregroundColor(DS.muted)
                            .padding(.top, 1)
                        
                        HStack {
                            Text("General Settings & Cache:")
                                .font(DS.mono(9))
                                .foregroundColor(DS.color(.white.opacity(0.7), DS.inkSecondary))
                            Spacer()
                            Text(viewModel.appGeneralSettingsSize.formattedStorageSize())
                                .font(DS.mono(9))
                                .foregroundColor(DS.ink)
                        }
                        
                        HStack {
                            Text("Saved Commands:")
                                .font(DS.mono(9))
                                .foregroundColor(DS.color(.white.opacity(0.7), DS.inkSecondary))
                            Spacer()
                            Text(viewModel.appCommandsSize.formattedStorageSize())
                                .font(DS.mono(9))
                                .foregroundColor(DS.ink)
                        }
                        
                        HStack {
                            Text("Quick Notes:")
                                .font(DS.mono(9))
                                .foregroundColor(DS.color(.white.opacity(0.7), DS.inkSecondary))
                            Spacer()
                            Text(viewModel.appNotesSize.formattedStorageSize())
                                .font(DS.mono(9))
                                .foregroundColor(DS.ink)
                        }
                        
                        DSRule(glassTint: 0.08)
                        
                        HStack {
                            Text("Total Space:")
                                .font(DS.mono(9))
                                .fontWeight(.semibold)
                                .foregroundColor(DS.ink)
                            Spacer()
                            Text((viewModel.appBundleSize + viewModel.appSettingsSize).formattedStorageSize())
                                .font(DS.mono(9))
                                .fontWeight(.bold)
                                .foregroundColor(DS.accent(.blue))
                        }
                    }
                    .padding(6)
                    .background(DS.color(Color.white.opacity(0.03), DS.paper))
                    .cornerRadius(6)
                }
            }
            
            DSRule(glassTint: 0.12)
            
            VStack(spacing: 8) {
                HStack {
                    Spacer()
                    Text("Version 2.1.0")
                        .font(DS.mono(9))
                        .foregroundColor(DS.muted)
                    Spacer()
                }
                
                Button(action: {
                    viewModel.runUpdateInTerminal()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "terminal.fill")
                            .font(DS.mono(9, .bold))
                        Text("Update App via Homebrew")
                            .font(DS.mono(9.5, .semibold))
                    }
                    .foregroundColor(DS.accent(.cyan))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity)
                    .background(DS.color(Color.cyan.opacity(0.12), DS.paper))
                    .cornerRadius(6)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(DS.accent(Color.cyan.opacity(0.3)), lineWidth: DS.borderWidth)
                    )
                }
                .buttonStyle(.plain)
                .help("Launch Terminal to update Mac ASC via Homebrew")
            }
        }
        .padding(16)
        .frame(width: 260)
    }
    
    // Internal Storage Section
    private func internalStorageSection(for drive: DriveInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(drive.name)
                        .font(DS.font(.subheadline, DS.mono(12, .medium)))
                        .fontWeight(.semibold)
                    Text("Internal SSD")
                        .font(DS.font(.caption2, DS.mono(10)))
                        .foregroundColor(DS.muted)
                }
                Spacer()
                Text("\(drive.formattedUsed) of \(drive.formattedTotal) used")
                    .font(DS.font(.caption, DS.mono(11)))
                    .foregroundColor(DS.muted)
            }
            
            // Stacked custom progress bar
            let segments = calculateSegments(for: drive, breakdown: viewModel.storageBreakdown)
            StackedProgressBar(segments: segments)
            
            // Legend grid (5 used categories + Free Space = symmetrical 3x2 grid)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                ForEach(segments) { segment in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(DS.color(segment.name == "Free Space" ? Color.white.opacity(0.2) : segment.color, segment.name == "Free Space" ? DS.border : segment.color))
                            .frame(width: 8, height: 8)
                            .overlay(
                                Circle()
                                    .stroke(DS.color(segment.name == "Free Space" ? Color.white.opacity(0.4) : Color.clear, segment.name == "Free Space" ? DS.inkMuted : Color.clear), lineWidth: 0.8)
                            )
                        
                        Text(segment.name)
                            .font(DS.font(.caption2, DS.mono(10)))
                            .foregroundColor(DS.muted)
                        
                        Spacer()
                        
                        Text(segment.formattedSize)
                            .font(DS.font(.caption2, DS.mono(10)))
                            .foregroundColor(DS.accent(segment.name == "Free Space" ? .white.opacity(0.9) : .primary))
                            .fontWeight(.medium)
                    }
                }
            }
            .padding(.top, 4)
            
            DSRule(glassOpacity: 0.15)
                .padding(.vertical, 2)
            
            if viewModel.isMoleInstalled {
                Button(action: {
                    viewModel.runMole()
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(DS.mono(12, .semibold))
                            .foregroundColor(DS.accent(.blue))
                        
                        Text("Clean with Mole")
                            .font(DS.font(.caption2, DS.mono(10)))
                            .fontWeight(.semibold)
                            .foregroundColor(DS.accent(.primary))
                        
                        Spacer()
                        
                        Image(systemName: "terminal")
                            .font(DS.mono(10))
                            .foregroundColor(DS.muted)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 8)
                    .background(DS.color(Color.blue.opacity(0.12), DS.paper))
                    .cornerRadius(6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Launch Mole in Terminal to clean your system")
            } else {
                Button(action: {
                    viewModel.downloadMole()
                }) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.down.circle")
                            .font(DS.mono(12, .semibold))
                            .foregroundColor(DS.accent(.orange))
                        
                        Text("Wanna clean your Mac? Download Mole 1st")
                            .font(DS.font(.caption2, DS.mono(10)))
                            .fontWeight(.semibold)
                            .foregroundColor(DS.accent(.orange))
                        
                        Spacer()
                        
                        Image(systemName: "arrow.up.right")
                            .font(DS.mono(10))
                            .foregroundColor(DS.muted)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 8)
                    .background(DS.color(Color.orange.opacity(0.1), DS.paper))
                    .cornerRadius(6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open official GitHub to download Mole CLI")
            }
        }
        .padding(12)
        .background(DS.color(Color.white.opacity(0.04), DS.card))
        .cornerRadius(DS.size(12, 6))
        .overlay(
            RoundedRectangle(cornerRadius: DS.size(12, 6))
                .stroke(DS.color(Color.white.opacity(0.06), DS.border), lineWidth: DS.borderWidth)
        )
    }
    
    // External Storage Section
    private var externalStorageSection: some View {
        Group {
            if !viewModel.externalDrives.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("External Storage")
                        .font(DS.font(.caption, DS.mono(11)))
                        .fontWeight(.semibold)
                        .foregroundColor(DS.muted)
                        .padding(.leading, 2)
                    
                    ForEach(viewModel.externalDrives) { drive in
                        let breakdown = viewModel.driveBreakdowns[drive.path] ?? StorageBreakdown()
                        
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Image(systemName: "externaldrive.fill")
                                    .font(DS.font(.title3, DS.pixel(17)))
                                    .foregroundColor(DS.accent(.green))
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(drive.name)
                                        .font(DS.font(.subheadline, DS.mono(12, .medium)))
                                        .fontWeight(.semibold)
                                    Text("External Drive")
                                        .font(DS.font(.caption2, DS.mono(10)))
                                        .foregroundColor(DS.muted)
                                }
                                Spacer()
                                Button(action: {
                                    viewModel.eject(drive: drive)
                                }) {
                                    Image(systemName: "eject.fill")
                                        .font(DS.font(.caption2, DS.mono(10)))
                                        .foregroundColor(DS.accent(.red.opacity(0.8)))
                                }
                                .buttonStyle(.plain)
                                .help("Eject volume")
                            }
                            
                            HStack {
                                Text("\(drive.formattedUsed) of \(drive.formattedTotal) used")
                                    .font(DS.font(.caption2, DS.mono(10)))
                                    .foregroundColor(DS.muted)
                                Spacer()
                                Text("\(drive.formattedFree) free")
                                    .font(DS.font(.caption2, DS.mono(10)))
                                    .foregroundColor(DS.muted)
                            }
                            
                            // Stacked custom progress bar for external drive
                            let segments = calculateSegments(for: drive, breakdown: breakdown)
                            StackedProgressBar(segments: segments)
                            
                            // Legend grid for external drive
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                                ForEach(segments.filter { $0.name != "Free Space" && $0.size > 0 }) { segment in
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(segment.color)
                                            .frame(width: 8, height: 8)
                                        
                                        Text(segment.name)
                                            .font(DS.font(.caption2, DS.mono(10)))
                                            .foregroundColor(DS.muted)
                                        
                                        Spacer()
                                        
                                        Text(segment.formattedSize)
                                            .font(DS.font(.caption2, DS.mono(10)))
                                            .foregroundColor(DS.accent(.primary))
                                            .fontWeight(.medium)
                                    }
                                }
                            }
                            .padding(.top, 4)
                        }
                        .padding(12)
                        .background(DS.color(Color.white.opacity(0.04), DS.card))
                        .cornerRadius(DS.size(12, 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: DS.size(12, 6))
                                .stroke(DS.color(Color.white.opacity(0.06), DS.border), lineWidth: DS.borderWidth)
                        )
                    }
                }
            }
        }
    }
    
    // Pinned Folders Section
    private var pinnedFoldersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Pinned Folders")
                    .font(DS.font(.caption, DS.mono(11)))
                    .fontWeight(.semibold)
                    .foregroundColor(DS.muted)
                    .padding(.leading, 2)
                
                Spacer()
                
                Button(action: {
                    viewModel.addPinnedFolder()
                }) {
                    Image(systemName: "plus.circle.fill")
                        .font(DS.font(.subheadline, DS.mono(12, .medium)))
                        .foregroundColor(DS.accent(.blue))
                }
                .buttonStyle(.plain)
                .help("Pin a folder")
            }
            
            if viewModel.pinnedFolders.isEmpty {
                HStack {
                    Spacer()
                    Text("No pinned folders. Click + to add.")
                        .font(DS.font(.caption2, DS.mono(10)))
                        .foregroundColor(DS.muted)
                        .padding(.vertical, 10)
                    Spacer()
                }
                .background(DS.color(Color.white.opacity(0.02), DS.paper))
                .cornerRadius(DS.size(10, 6))
            } else {
                VStack(spacing: 6) {
                    ForEach(viewModel.pinnedFolders) { folder in
                        HStack(spacing: 10) {
                            HStack(spacing: 10) {
                                FileIconView(path: folder.path, fallbackSystemName: "folder.fill")
                                
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(folder.name)
                                        .font(DS.font(.subheadline, DS.mono(12, .medium)))
                                        .fontWeight(.medium)
                                        .foregroundColor(DS.accent(.primary))
                                        .lineLimit(1)
                                    Text(folder.truncatedPath)
                                        .font(DS.mono(9))
                                        .foregroundColor(DS.muted)
                                        .lineLimit(1)
                                }
                                
                                Spacer()
                                
                                Text(folder.formattedSize)
                                    .font(DS.font(.caption2, DS.mono(10)))
                                    .foregroundColor(DS.muted)
                                    .fontWeight(.medium)
                            }
                            .background(Color.white.opacity(0.001))
                            .contentShape(Rectangle())
                            .onTapGesture {
                                viewModel.openFolder(path: folder.path)
                            }
                            
                            Button(action: {
                                viewModel.removePinnedFolder(id: folder.id)
                            }) {
                                Image(systemName: "minus.circle.fill")
                                    .font(DS.font(.caption2, DS.mono(10)))
                                    .foregroundColor(DS.accent(.red.opacity(0.7)))
                            }
                            .buttonStyle(.plain)
                            .help("Unpin folder")
                        }
                        .padding(8)
                        .background(DS.color(Color.white.opacity(0.03), DS.paper))
                        .cornerRadius(DS.radius)
                    }
                }
            }
        }
    }
    
    // Antigravity AI Quota Usage Section on Disk Insight (Compact 1 line per model)
    private var diskInsightAgyUsageSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "gauge.with.needle.fill")
                        .font(DS.mono(10, .bold))
                        .foregroundColor(DS.accent(.cyan))
                    Text("Antigravity Quota")
                        .font(DS.font(.caption, DS.mono(11)))
                        .fontWeight(.semibold)
                        .foregroundColor(DS.muted)
                    
                    Button(action: {
                        viewModel.fetchAgyUsage()
                    }) {
                        Image(systemName: "arrow.clockwise")
                            .font(DS.mono(9, .semibold))
                            .foregroundColor(DS.accent(.cyan))
                            .rotationEffect(.degrees(viewModel.isFetchingAgyUsage ? 360 : 0))
                            .animation(viewModel.isFetchingAgyUsage ? .linear(duration: 1.0).repeatForever(autoreverses: false) : .default, value: viewModel.isFetchingAgyUsage)
                            .padding(2)
                    }
                    .buttonStyle(.plain)
                    .help("Refresh quota only")
                    .disabled(viewModel.isFetchingAgyUsage)
                }
                .padding(.leading, 2)
                
                Spacer()
                
                if let last = viewModel.agyUsageLastFetched {
                    Text("Updated: \(formatDate(last))")
                        .font(DS.mono(8.5))
                        .foregroundColor(DS.muted)
                }
            }
            
            if viewModel.agyUsageGroups.isEmpty && viewModel.agyUsageQuotas.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 3) {
                        Text("No quota cached yet.")
                            .font(DS.font(.caption2, DS.mono(10)))
                            .foregroundColor(DS.muted)
                        Text("Click ↻ above to update.")
                            .font(DS.mono(8.5))
                            .foregroundColor(DS.color(.secondary.opacity(0.8), DS.inkMuted.opacity(0.8)))
                    }
                    .padding(.vertical, 6)
                    Spacer()
                }
                .background(DS.color(Color.white.opacity(0.02), DS.paper))
                .cornerRadius(6)
            } else {
                VStack(spacing: 5) {
                    if !viewModel.agyUsageGroups.isEmpty {
                        ForEach(viewModel.agyUsageGroups) { group in
                            compactModelRow(group: group)
                        }
                    } else {
                        ForEach(viewModel.agyUsageQuotas) { item in
                            HStack(spacing: 8) {
                                Text(item.category)
                                    .font(DS.mono(10, .semibold))
                                    .foregroundColor(DS.ink)
                                    .frame(width: 98, alignment: .leading)
                                    .fixedSize()
                                compactQuotaPill(item: item)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(DS.color(Color.white.opacity(0.03), DS.paper))
                            .cornerRadius(6)
                        }
                    }
                }
            }
        }
    }
    
    private func compactModelRow(group: AgyUsageGroup) -> some View {
        let isGemini = group.name.lowercased().contains("gemini")
        let shortName = isGemini ? "Gemini" : (group.name.lowercased().contains("claude") ? "Claude + GPT" : group.name)
        
        return HStack(spacing: 8) {
            // Group Name & Icon (compact 1 line, fixed symmetrical column)
            HStack(spacing: 5) {
                Image(systemName: isGemini ? "sparkles" : "cpu.fill")
                    .font(DS.mono(9.5))
                    .foregroundColor(DS.accent(isGemini ? .blue : .purple))
                Text(shortName)
                    .font(DS.mono(10, .semibold))
                    .foregroundColor(DS.ink)
                    .fixedSize()
            }
            .frame(width: 98, alignment: .leading)
            .help(group.description.isEmpty ? group.name : group.description)
            
            // Both Quotas distributed symmetrically across the remaining width
            HStack(spacing: 6) {
                ForEach(group.quotas) { item in
                    compactQuotaPill(item: item)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(DS.color(Color.white.opacity(0.03), DS.paper))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(DS.color(Color.white.opacity(0.05), DS.border), lineWidth: DS.borderWidth)
        )
    }
    
    private func compactQuotaPill(item: AgyUsageQuota) -> some View {
        let label = item.limitType.contains("Weekly") ? "Wk" : (item.limitType.contains("Five") || item.limitType.contains("5") ? "5h" : item.limitType)
        let badgeColor: Color = DS.color(item.fraction >= 0.5 ? .green : (item.fraction >= 0.2 ? .orange : .red), item.fraction >= 0.2 ? DS.ink : DS.inkMuted)
        let shortTime = item.refreshString.replacingOccurrences(of: "Refreshes in ", with: "")
        
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                CircularQuotaRing(fraction: item.fraction, color: badgeColor, size: 11, lineWidth: 1.8)
                
                Text(label)
                    .font(DS.mono(8.5, .medium))
                    .foregroundColor(DS.muted)
                    .fixedSize()
                
                Spacer(minLength: 2)
                
                Text(item.percentageString)
                    .font(DS.font(.system(size: 9, weight: .bold, design: .monospaced), DS.mono(9, .bold)))
                    .foregroundColor(badgeColor)
                    .fixedSize()
            }
            
            HStack(spacing: 2.5) {
                if item.refreshString == "Quota available" {
                    Image(systemName: "checkmark.circle.fill")
                        .font(DS.mono(6.5))
                        .foregroundColor(DS.accent(.green))
                    Text("Available")
                        .font(DS.mono(7.5, .medium))
                        .foregroundColor(DS.accent(.green.opacity(0.9)))
                        .lineLimit(1)
                } else {
                    Image(systemName: "clock")
                        .font(DS.mono(6.5))
                        .foregroundColor(DS.muted)
                    Text("in \(shortTime)")
                        .font(DS.mono(7.5))
                        .foregroundColor(DS.muted)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DS.color(Color.white.opacity(0.04), DS.card))
        .cornerRadius(5)
        .help("\(item.limitType): \(item.percentageString)\nStatus: \(item.refreshString)")
    }
    
    // Breakdown Section
    private var breakdownSection: some View {
        VStack(spacing: 10) {
            // Tab Switcher
            HStack(spacing: 4) {
                TabButton(title: "Top Apps", isSelected: selectedTab == 0) {
                    selectedTab = 0
                }
                TabButton(title: "Largest Files", isSelected: selectedTab == 1) {
                    selectedTab = 1
                }
            }
            .padding(3)
            .background(DS.color(Color.black.opacity(0.2), DS.card))
            .cornerRadius(DS.radius)
            
            // Tab Contents
            if selectedTab == 0 {
                // Apps list
                if viewModel.isScanning && viewModel.appItems.isEmpty {
                    loadingPlaceholder
                } else if viewModel.appItems.isEmpty {
                    emptyPlaceholder(text: "No applications found.")
                } else {
                    VStack(spacing: 2) {
                        if showAllApps {
                            ForEach(viewModel.appItems) { app in
                                AppRow(app: app)
                            }
                            
                            Button(action: {
                                withAnimation {
                                    showAllApps = false
                                }
                            }) {
                                HStack {
                                    Spacer()
                                    Text("Show Less")
                                        .font(DS.font(.caption, DS.mono(11)))
                                        .foregroundColor(DS.accent(.blue))
                                        .fontWeight(.semibold)
                                    Spacer()
                                }
                                .padding(.vertical, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        } else {
                            let top5 = Array(viewModel.appItems.prefix(5))
                            ForEach(top5) { app in
                                AppRow(app: app)
                            }
                            
                            if viewModel.appItems.count > 5 {
                                let remaining = viewModel.appItems.suffix(from: 5)
                                let remainingSize = remaining.reduce(0) { $0 + $1.size }
                                
                                HStack(spacing: 10) {
                                    Image(systemName: "ellipsis.circle.fill")
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 20, height: 20)
                                        .foregroundColor(DS.muted)
                                    
                                    Text("Other Apps")
                                        .font(DS.font(.subheadline, DS.mono(12, .medium)))
                                        .foregroundColor(DS.accent(.primary))
                                    
                                    Spacer()
                                    
                                    Text(remainingSize.formattedStorageSize())
                                        .font(DS.font(.subheadline, DS.mono(12, .medium)))
                                        .foregroundColor(DS.accent(.blue))
                                        .fontWeight(.semibold)
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal, 8)
                                .background(DS.color(Color.white.opacity(0.04), DS.card))
                                .cornerRadius(6)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    withAnimation {
                                        showAllApps = true
                                    }
                                }
                                .help("Click to view all apps")
                            }
                        }
                    }
                }
            } else {
                // Files list
                if viewModel.isScanning && viewModel.storageBreakdown.topFiles.isEmpty {
                    loadingPlaceholder
                } else if viewModel.storageBreakdown.topFiles.isEmpty {
                    emptyPlaceholder(text: "No large files found.")
                } else {
                    VStack(spacing: 2) {
                        ForEach(viewModel.storageBreakdown.topFiles) { file in
                            FileRow(file: file)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(DS.color(Color.white.opacity(0.04), DS.card))
        .cornerRadius(DS.size(12, 6))
        .overlay(
            RoundedRectangle(cornerRadius: DS.size(12, 6))
                .stroke(DS.color(Color.white.opacity(0.06), DS.border), lineWidth: DS.borderWidth)
        )
    }
    
    // Footer
    private var footerView: some View {
        HStack(spacing: 10) {
            if let lastScan = viewModel.lastScanTime {
                Text("Last scan: \(formatDate(lastScan))")
                    .font(DS.font(.caption2, DS.mono(10)))
                    .foregroundColor(DS.muted)
            } else {
                Text("Scanning system...")
                    .font(DS.font(.caption2, DS.mono(10)))
                    .foregroundColor(DS.muted)
            }
            
            Spacer()
            
            Button(action: {
                NSApplication.shared.terminate(nil)
            }) {
                Text("Quit")
                    .font(DS.font(.caption.weight(.medium), DS.mono(11, .bold)))
                    .foregroundColor(DS.onAccent)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 12)
                    .background(DS.accent(Color.red.opacity(0.15)))
                    .cornerRadius(DS.size(6, 4))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(DS.color(Color.black.opacity(0.1), DS.card))
    }
    
    // Loading/Empty elements
    private var loadingPlaceholder: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text("Analyzing files...")
                .font(DS.font(.caption, DS.mono(11)))
                .foregroundColor(DS.muted)
        }
        .frame(height: 120)
    }
    
    private func emptyPlaceholder(text: String) -> some View {
        Text(text)
            .font(DS.font(.caption, DS.mono(11)))
            .foregroundColor(DS.muted)
            .frame(height: 120)
    }
}

// MARK: - List Rows

struct AppRow: View {
    let app: AppItem
    
    var body: some View {
        HStack(spacing: 8) {
            FileIconView(path: app.path, fallbackSystemName: "app.gift")
            
            Text(app.name)
                .font(DS.font(.subheadline, DS.mono(12, .medium)))
                .foregroundColor(DS.accent(.primary))
                .lineLimit(1)
            
            Spacer()
            
            Text(app.formattedSize)
                .font(DS.font(.subheadline, DS.mono(12, .medium)))
                .foregroundColor(DS.muted)
                .fontWeight(.medium)
            
            Button(action: {
                if !app.path.isEmpty {
                    NSWorkspace.shared.selectFile(app.path, inFileViewerRootedAtPath: "")
                }
            }) {
                Image(systemName: "arrow.up.forward.app")
                    .font(DS.mono(11))
                    .foregroundColor(DS.accent(.blue.opacity(0.85)))
                    .padding(5)
                    .background(DS.color(Color.white.opacity(0.06), DS.paper))
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)
            .help("Reveal in Finder")
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            if !app.path.isEmpty {
                NSWorkspace.shared.selectFile(app.path, inFileViewerRootedAtPath: "")
            }
        }
    }
}

struct FileRow: View {
    let file: FileItem
    
    var body: some View {
        HStack(spacing: 8) {
            FileIconView(path: file.path, fallbackSystemName: "doc")
            
            VStack(alignment: .leading, spacing: 1) {
                Text(file.name)
                    .font(DS.font(.subheadline, DS.mono(12, .medium)))
                    .foregroundColor(DS.accent(.primary))
                    .lineLimit(1)
                Text(file.truncatedPath)
                    .font(DS.mono(9))
                    .foregroundColor(DS.muted)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Text(file.formattedSize)
                .font(DS.font(.subheadline, DS.mono(12, .medium)))
                .foregroundColor(DS.muted)
                .fontWeight(.medium)
            
            Button(action: {
                if !file.path.isEmpty {
                    NSWorkspace.shared.selectFile(file.path, inFileViewerRootedAtPath: "")
                }
            }) {
                Image(systemName: "arrow.up.forward.app")
                    .font(DS.mono(11))
                    .foregroundColor(DS.accent(.blue.opacity(0.85)))
                    .padding(5)
                    .background(DS.color(Color.white.opacity(0.06), DS.paper))
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)
            .help("Reveal file in Finder")
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(Color.clear)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if !file.path.isEmpty {
                NSWorkspace.shared.selectFile(file.path, inFileViewerRootedAtPath: "")
            }
        }
    }
}

/// Keeps logos in memory, since the header redraws every second while a timer is visible
@MainActor
enum LogoCache {
    private static var images: [String: NSImage] = [:]
    
    static func image(named name: String, extension fileExtension: String) -> NSImage? {
        let key = "\(name).\(fileExtension)"
        if let image = images[key] { return image }
        guard let path = Bundle.main.path(forResource: name, ofType: fileExtension) else { return nil }
        images[key] = NSImage(contentsOfFile: path)
        return images[key]
    }
}

struct FileIconView: View {
    let path: String
    let fallbackSystemName: String
    
    var body: some View {
        if !path.isEmpty, FileManager.default.fileExists(atPath: path) {
            let image = NSWorkspace.shared.icon(forFile: path)
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 20, height: 20)
        } else {
            Image(systemName: fallbackSystemName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 20, height: 20)
                .foregroundColor(DS.muted)
        }
    }
}

// MARK: - Tab Button & Progress Components

struct CircularQuotaRing: View {
    let fraction: Double
    let color: Color
    var size: CGFloat = 13
    var lineWidth: CGFloat = 2.2
    
    var body: some View {
        ZStack {
            Circle()
                .stroke(DS.color(Color.white.opacity(0.12), DS.border), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(max(0.01, min(1.0, fraction))))
                .stroke(
                    color,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }
}

struct TabButton: View {
    let title: String
    let isSelected: Bool
    var accentColor: Color = .white
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(DS.font(.caption.weight(isSelected ? .bold : .medium), DS.pixel(9.5, bold: isSelected)))
                .foregroundColor(isSelected ? DS.onAccent : DS.color(.secondary, DS.inkSecondary))
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.size(6, 7))
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: DS.size(6, 4))
                            .fill(isSelected ? DS.color(accentColor.opacity(0.24), DS.ink) : DS.color(.white.opacity(0.001), DS.paper))
                        RoundedRectangle(cornerRadius: DS.size(6, 4))
                            .strokeBorder(isSelected ? DS.color(accentColor.opacity(0.5), DS.ink) : DS.color(.clear, DS.border), lineWidth: DS.borderWidth)
                    }
                )
                .animation(.easeInOut(duration: 0.22), value: isSelected)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct StackedProgressBar: View {
    let segments: [ProgressSegment]
    
    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(segments) { segment in
                    if segment.value > 0 {
                        Rectangle()
                            .fill(segment.color)
                            .frame(width: geo.size.width * CGFloat(segment.value))
                    }
                }
            }
            .cornerRadius(6)
        }
        .frame(height: 10)
    }
}

struct ProgressSegment: Identifiable {
    let id = UUID()
    let name: String
    let value: Double // Fraction (0 to 1)
    let color: Color
    let size: Int64
    
    var formattedSize: String {
        return size.formattedStorageSize()
    }
}

// MARK: - Helper Layout Functions

extension DropdownView {
    
    private func calculateSegments(for drive: DriveInfo, breakdown: StorageBreakdown) -> [ProgressSegment] {
        let total = drive.totalSpace
        let free = drive.freeSpace
        let used = drive.usedSpace
        
        let appsSpace = breakdown.appsSize
        let developerSpace = breakdown.developerSize
        let documentsSpace = breakdown.documentsSize
        let mediaSpace = breakdown.mediaSize
        
        // System and miscellaneous is anything left in used space
        let systemSpace = max(0, used - (appsSpace + developerSpace + documentsSpace + mediaSpace))
        
        func fraction(_ val: Int64) -> Double {
            guard total > 0 else { return 0 }
            return Double(val) / Double(total)
        }
        
        return [
            ProgressSegment(name: "Applications", value: fraction(appsSpace), color: DS.accent(.blue), size: appsSpace),
            ProgressSegment(name: "Developer", value: fraction(developerSpace), color: DS.color(.purple, DS.ink.opacity(0.68)), size: developerSpace),
            ProgressSegment(name: "Documents", value: fraction(documentsSpace), color: DS.color(.orange, DS.ink.opacity(0.44)), size: documentsSpace),
            ProgressSegment(name: "Media", value: fraction(mediaSpace), color: DS.color(.teal, DS.ink.opacity(0.24)), size: mediaSpace),
            ProgressSegment(name: "System / Other", value: fraction(systemSpace), color: DS.color(.gray, DS.inkMuted.opacity(0.45)), size: systemSpace),
            ProgressSegment(name: "Free Space", value: fraction(free), color: DS.color(.secondary.opacity(0.15), DS.border), size: free)
        ]
    }
    
    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    // Custom Commands Section
    private var customCommandsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Add/Edit Command Form
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(editingCommand == nil ? "Add Terminal Command" : "Edit Terminal Command")
                        .font(DS.font(.caption, DS.mono(11)))
                        .fontWeight(.semibold)
                        .foregroundColor(DS.muted)
                    
                    Spacer()
                    
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            if isAddFormExpanded {
                                // Collapse and reset input
                                editingCommand = nil
                                newCommandName = ""
                                newCommandString = ""
                                newCommandFolder = ""
                                newCommandTag = ""
                            }
                            isAddFormExpanded.toggle()
                        }
                    }) {
                        Image(systemName: isAddFormExpanded ? "minus.circle.fill" : "plus.circle.fill")
                            .font(DS.mono(14))
                            .foregroundColor(DS.accent(.blue))
                    }
                    .buttonStyle(.plain)
                }
                
                if isAddFormExpanded {
                    VStack(spacing: 8) {
                        TextField("Command Name (e.g. Brew Update)", text: $newCommandName)
                            .textFieldStyle(.plain)
                            .padding(8)
                            .background(DS.color(Color.white.opacity(0.06), DS.paper))
                            .cornerRadius(6)
                            .foregroundColor(DS.ink)
                            .font(DS.mono(12))
                        
                        TextField("Terminal Command (e.g. brew update)", text: $newCommandString)
                            .textFieldStyle(.plain)
                            .padding(8)
                            .background(DS.color(Color.white.opacity(0.06), DS.paper))
                            .cornerRadius(6)
                            .foregroundColor(DS.ink)
                            .font(DS.font(.system(size: 11, design: .monospaced), DS.mono(11)))
                            
                        HStack(spacing: 6) {
                            TextField("Folder Name (Optional)", text: $newCommandFolder)
                                .textFieldStyle(.plain)
                                .padding(8)
                                .background(DS.color(Color.white.opacity(0.06), DS.paper))
                                .cornerRadius(6)
                                .foregroundColor(DS.ink)
                                .font(DS.mono(12))
                            
                            let folderTree = viewModel.folderTree(in: .commands)
                            let formattedFolders = FolderTree.menuEntries(folderTree)
                            if !formattedFolders.isEmpty {
                                Menu {
                                    ForEach(formattedFolders, id: \.path) { item in
                                        Button(item.label) {
                                            newCommandFolder = item.path
                                        }
                                    }
                                } label: {
                                    Image(systemName: "folder.badge.plus")
                                        .font(DS.mono(11))
                                        .foregroundColor(DS.accent(.purple))
                                        .padding(8)
                                        .background(DS.color(Color.white.opacity(0.06), DS.paper))
                                        .cornerRadius(6)
                                }
                                .dsMenuStyle()
                                .help("Choose from existing folders")
                            }
                        }

                        TextField("Window Tag / Group (Optional)", text: $newCommandTag)
                            .textFieldStyle(.plain)
                            .padding(8)
                            .background(DS.color(Color.white.opacity(0.06), DS.paper))
                            .cornerRadius(6)
                            .foregroundColor(DS.ink)
                            .font(DS.mono(12))
                        
                        Toggle(isOn: $newCommandRunSilent) {
                            HStack(spacing: 5) {
                                Image(systemName: "speaker.slash.fill")
                                    .font(DS.mono(10))
                                    .foregroundColor(DS.accent(.purple))
                                Text("Run in Silent Mode (Background execution)")
                                    .font(DS.mono(11))
                                    .foregroundColor(DS.accent(.white.opacity(0.85)))
                            }
                        }
                        .toggleStyle(.checkbox)
                        .padding(.top, 2)
                        .help("Executes script silently in the background without opening Terminal.app")
                    }
                    .padding(.top, 4)
                    
                    HStack(spacing: 8) {
                        if editingCommand != nil {
                            Button(action: {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    newCommandName = ""
                                    newCommandString = ""
                                    newCommandFolder = ""
                                    newCommandTag = ""
                                    newCommandRunSilent = false
                                    editingCommand = nil
                                    isAddFormExpanded = false
                                }
                            }) {
                                Text("Cancel")
                                    .font(DS.font(.caption2, DS.mono(10)))
                                    .fontWeight(.bold)
                                    .padding(.vertical, 7)
                                    .frame(maxWidth: .infinity)
                                    .foregroundColor(DS.ink)
                                    .background(DS.color(Color.white.opacity(0.12), DS.card))
                                    .cornerRadius(6)
                            }
                            .buttonStyle(.plain)
                        }
                        
                        Button(action: {
                            if let cmd = editingCommand {
                                viewModel.updateCustomCommand(id: cmd.id, name: newCommandName, command: newCommandString, folder: newCommandFolder, tag: newCommandTag, runSilent: newCommandRunSilent)
                            } else {
                                viewModel.addCustomCommand(name: newCommandName, command: newCommandString, folder: newCommandFolder, tag: newCommandTag, runSilent: newCommandRunSilent)
                            }
                            newCommandName = ""
                            newCommandString = ""
                            newCommandFolder = ""
                            newCommandTag = ""
                            newCommandRunSilent = false
                            editingCommand = nil
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isAddFormExpanded = false
                            }
                        }) {
                            HStack {
                                Spacer()
                                Image(systemName: editingCommand == nil ? "plus.circle.fill" : "checkmark.circle.fill")
                                    .font(DS.mono(11, .bold))
                                Text(editingCommand == nil ? "Add Command" : "Save Changes")
                                    .font(DS.font(.caption2, DS.mono(10)))
                                    .fontWeight(.bold)
                                Spacer()
                            }
                            .padding(.vertical, 7)
                            .frame(maxWidth: .infinity)
                            .foregroundColor(DS.onAccent)
                            .background(DS.color(newCommandName.isEmpty || newCommandString.isEmpty ? Color.blue.opacity(0.3) : Color.blue, newCommandName.isEmpty || newCommandString.isEmpty ? DS.ink.opacity(0.35) : DS.ink))
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)
                        .disabled(newCommandName.isEmpty || newCommandString.isEmpty)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(12)
            .background(DS.color(Color.white.opacity(0.04), DS.card))
            .cornerRadius(DS.size(12, 6))
            .overlay(
                RoundedRectangle(cornerRadius: DS.size(12, 6))
                    .stroke(DS.color(Color.white.opacity(0.06), DS.border), lineWidth: DS.borderWidth)
            )
            
            // Saved Commands list
            VStack(alignment: .leading, spacing: 8) {
                Text("Saved Commands")
                    .font(DS.font(.caption, DS.mono(11)))
                    .fontWeight(.semibold)
                    .foregroundColor(DS.muted)
                    .padding(.leading, 2)
                
                if !viewModel.customCommands.isEmpty {
                    let allCommandFolderPaths = viewModel.folderTree(in: .commands).flatMap(\.allPaths)
                    let areAllCommandFoldersCollapsed = !allCommandFolderPaths.isEmpty && allCommandFolderPaths.allSatisfy { collapsedFolders.contains($0) }
                    
                    HStack(spacing: 6) {
                        if !allCommandFolderPaths.isEmpty {
                            Button(action: {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    if areAllCommandFoldersCollapsed {
                                        collapsedFolders.removeAll()
                                    } else {
                                        collapsedFolders = Set(allCommandFolderPaths)
                                    }
                                }
                            }) {
                                HStack(spacing: 3) {
                                    Image(systemName: areAllCommandFoldersCollapsed ? "chevron.down.circle" : "chevron.up.circle")
                                        .font(DS.mono(9, .bold))
                                    Text(areAllCommandFoldersCollapsed ? "Expand All" : "Collapse")
                                        .font(DS.mono(9, .bold))
                                }
                                .foregroundColor(DS.ink)
                                .padding(.vertical, 4)
                                .padding(.horizontal, 6)
                                .background(DS.color(Color.white.opacity(0.1), DS.card))
                                .cornerRadius(6)
                            }
                            .buttonStyle(.plain)
                            .help(areAllCommandFoldersCollapsed ? "Expand all folders" : "Collapse all folders")
                        }
                        
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isCommandEditMode.toggle()
                            }
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: isCommandEditMode ? "checkmark.circle.fill" : "pencil")
                                    .font(DS.mono(9, .bold))
                                Text(isCommandEditMode ? "Done" : "Edit")
                                    .font(DS.mono(9, .bold))
                            }
                            .foregroundColor(DS.color(.white, isCommandEditMode ? DS.onInk : DS.ink))
                            .padding(.vertical, 4)
                            .padding(.horizontal, 8)
                            .background(DS.color(isCommandEditMode ? Color.blue : Color.white.opacity(0.1), isCommandEditMode ? DS.ink : DS.card))
                            .cornerRadius(DS.size(6, 4))
                            .dottedOutline(radius: 4, color: isCommandEditMode ? DS.ink : DS.border)
                        }
                        .buttonStyle(.plain)
                        .help(isCommandEditMode ? "Finish editing commands" : "Edit saved commands")
                        
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isCommandSortActive.toggle()
                            }
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: isCommandSortActive ? "checkmark.circle.fill" : "arrow.up.arrow.down")
                                    .font(DS.mono(9, .bold))
                                Text(isCommandSortActive ? "Done" : "Sort")
                                    .font(DS.mono(9, .bold))
                            }
                            .foregroundColor(DS.color(.white, isCommandSortActive ? DS.onInk : DS.ink))
                            .padding(.vertical, 4)
                            .padding(.horizontal, 8)
                            .background(DS.color(isCommandSortActive ? Color.blue : Color.white.opacity(0.1), isCommandSortActive ? DS.ink : DS.card))
                            .cornerRadius(DS.size(6, 4))
                            .dottedOutline(radius: 4, color: isCommandSortActive ? DS.ink : DS.border)
                        }
                        .buttonStyle(.plain)
                        
                        Spacer()
                        
                        Button(action: {
                            viewModel.stopAllRunningCommands()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "xmark.octagon.fill")
                                    .font(DS.mono(9, .bold))
                                Text("Stop All")
                                        .font(DS.mono(9, .bold))
                            }
                            .foregroundColor(DS.onAccent)
                            .padding(.vertical, 4)
                            .padding(.horizontal, 8)
                            .background(DS.accent(Color.red.opacity(0.8)))
                            .cornerRadius(DS.size(6, 4))
                        }
                        .buttonStyle(.plain)
                        .help("Stop all commands running in Terminal by sending Ctrl+C multiple times")
                    }
                }
                
                if viewModel.customCommands.isEmpty {
                    HStack {
                        Spacer()
                        Text("No commands configured yet. Add one above!")
                            .font(DS.font(.caption2, DS.mono(10)))
                            .foregroundColor(DS.muted)
                            .padding(.vertical, 24)
                        Spacer()
                    }
                    .background(DS.color(Color.white.opacity(0.02), DS.paper))
                    .cornerRadius(DS.size(10, 6))
                } else {
                    let folderTree = viewModel.folderTree(in: .commands)
                    let uncategorized = viewModel.customCommands.filter { $0.folder == nil || $0.folder?.isEmpty == true }
                    
                    VStack(alignment: .leading, spacing: 10) {
                        // Uncategorized Saved Commands
                        if !uncategorized.isEmpty {
                            VStack(spacing: 6) {
                                ForEach(uncategorized) { cmd in
                                    commandRow(for: cmd)
                                }
                            }
                        }
                        
                        // Folder Tree Groupings
                        ForEach(folderTree) { rootNode in
                            FolderNodeView(
                                viewModel: viewModel,
                                section: .commands,
                                items: viewModel.customCommands,
                                node: rootNode,
                                level: 0,
                                collapsedFolders: $collapsedFolders,
                                isSortActive: isCommandSortActive,
                                isEditMode: isCommandEditMode,
                                onDeleteFolder: { path in
                                    folderToDelete = path
                                    folderToDeleteSection = .commands
                                    showDeleteFolderDialog = true
                                },
                                rowBuilder: { commandRow(for: $0) }
                            )
                        }
                    }
                }
            }
        }
    }
    
    // Command Row Builder Helper
    private func commandRow(for cmd: TerminalCommand) -> some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "terminal.fill")
                    .font(DS.mono(12))
                    .foregroundColor(DS.accent(.blue))
                
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(cmd.name)
                            .font(DS.font(.subheadline, DS.mono(12, .medium)))
                            .fontWeight(.medium)
                            .foregroundColor(DS.accent(.primary))
                            .lineLimit(1)
                        
                        if let tag = cmd.tag, !tag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            HStack(spacing: 2) {
                                Image(systemName: "tag.fill")
                                    .font(DS.mono(7))
                                Text(tag.trimmingCharacters(in: .whitespacesAndNewlines))
                                    .font(DS.mono(8, .bold))
                            }
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(DS.color(Color.blue.opacity(0.15), DS.paper))
                            .foregroundColor(DS.accent(.blue))
                            .cornerRadius(4)
                        }
                        
                        if cmd.runSilent == true {
                            HStack(spacing: 2) {
                                Image(systemName: "speaker.slash.fill")
                                    .font(DS.mono(7))
                                Text("Silent")
                                    .font(DS.mono(8, .bold))
                            }
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(DS.color(Color.purple.opacity(0.18), DS.paper))
                            .foregroundColor(DS.accent(.purple))
                            .cornerRadius(4)
                            .help("Executes silently in the background without launching Terminal")
                        }
                    }
                    Text(cmd.command)
                        .font(DS.font(.system(size: 9, design: .monospaced), DS.mono(9)))
                        .foregroundColor(DS.muted)
                        .lineLimit(1)
                }
                Spacer()
            }
            .background(Color.white.opacity(0.001))
            .contentShape(Rectangle())
            .onTapGesture {
                viewModel.runCustomCommand(cmd)
            }
            
            if isCommandSortActive {
                let groupCmds = viewModel.customCommands.filter { $0.folder == cmd.folder }
                let cmdIdx = groupCmds.firstIndex(where: { $0.id == cmd.id }) ?? 0
                
                HStack(spacing: 2) {
                    Button(action: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            viewModel.moveItem(id: cmd.id, by: -1, in: .commands)
                        }
                    }) {
                        Image(systemName: "chevron.up")
                            .font(DS.mono(9, .bold))
                            .foregroundColor(DS.color(cmdIdx > 0 ? .white : .secondary.opacity(0.3), cmdIdx > 0 ? DS.ink : DS.inkMuted.opacity(0.4)))
                            .padding(4)
                            .background(DS.color(Color.white.opacity(cmdIdx > 0 ? 0.1 : 0.02), cmdIdx > 0 ? DS.card : DS.paper))
                            .cornerRadius(4)
                    }
                    .disabled(cmdIdx == 0)
                    .buttonStyle(.plain)

                    Button(action: {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                            viewModel.moveItem(id: cmd.id, by: 1, in: .commands)
                        }
                    }) {
                        Image(systemName: "chevron.down")
                            .font(DS.mono(9, .bold))
                            .foregroundColor(DS.color(cmdIdx < groupCmds.count - 1 ? .white : .secondary.opacity(0.3), cmdIdx < groupCmds.count - 1 ? DS.ink : DS.inkMuted.opacity(0.4)))
                            .padding(4)
                            .background(DS.color(Color.white.opacity(cmdIdx < groupCmds.count - 1 ? 0.1 : 0.02), cmdIdx < groupCmds.count - 1 ? DS.card : DS.paper))
                            .cornerRadius(4)
                    }
                    .disabled(cmdIdx == groupCmds.count - 1)
                    .buttonStyle(.plain)
                }
            }
            
            if viewModel.runningCommandIds.contains(cmd.id) {
                Button(action: {
                    viewModel.stopCustomCommand(id: cmd.id)
                }) {
                    Image(systemName: "stop.circle.fill")
                        .font(DS.font(.caption2, DS.mono(10)))
                        .foregroundColor(DS.accent(.orange.opacity(0.8)))
                }
                .buttonStyle(.plain)
                .help("Stop this running command")
            }
            
            if isCommandEditMode {
                // Edit Command Button
                Button(action: {
                    editingCommand = cmd
                    newCommandName = cmd.name
                    newCommandString = cmd.command
                    newCommandFolder = cmd.folder ?? ""
                    newCommandTag = cmd.tag ?? ""
                    newCommandRunSilent = cmd.runSilent ?? false
                    withAnimation(.easeInOut(duration: 0.25)) {
                        isAddFormExpanded = true
                    }
                }) {
                    Image(systemName: "pencil.circle.fill")
                        .font(DS.font(.caption2, DS.mono(10)))
                        .foregroundColor(DS.accent(.blue.opacity(0.8)))
                }
                .buttonStyle(.plain)
                .help("Edit command")
                
                // Delete Command Button
                Button(action: {
                    commandToDelete = cmd
                    showDeleteConfirmation = true
                }) {
                    Image(systemName: "minus.circle.fill")
                        .font(DS.font(.caption2, DS.mono(10)))
                        .foregroundColor(DS.accent(.red.opacity(0.7)))
                }
                .buttonStyle(.plain)
                .help("Delete command")
            }
        }
        .padding(8)
        .background(DS.color(Color.white.opacity(0.03), DS.paper))
        .cornerRadius(DS.radius)
    }
    
    // Quick Notes Section Builder
    private var quickNotesSection: some View {
        Group {
            if editingNote != nil || isCreatingFullNote {
                fullWindowNoteView
            } else {
                quickNotesListView
            }
        }
    }
    
    // Full Window Note View (Creation & Viewing/Editing)
    private var fullWindowNoteView: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Full Window Top Navigation & Control Toolbar
            HStack(spacing: 6) {
                // Smaller Icon-only Back Button
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        editingNote = nil
                        isCreatingFullNote = false
                        isNoteEditingMode = false
                        newNoteTitle = ""
                        newNoteContent = ""
                        newNoteFolder = ""
                    }
                }) {
                    Image(systemName: "chevron.left")
                        .font(DS.mono(10, .bold))
                        .foregroundColor(DS.ink)
                        .padding(6)
                        .background(DS.color(Color.white.opacity(0.12), DS.card))
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("Back to Notes list")
                
                if !isCreatingFullNote && !isNoteEditingMode {
                    // READ-ONLY VIEWING MODE: Title + Folder Tag on Top Same Line
                    HStack(spacing: 6) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(newNoteTitle.isEmpty ? "Untitled Note" : newNoteTitle)
                                .font(DS.mono(13, .bold))
                                .foregroundColor(DS.ink)
                                .lineLimit(1)
                        }
                        
                        if !newNoteFolder.isEmpty {
                            HStack(spacing: 3) {
                                Image(systemName: "folder.fill")
                                    .font(DS.mono(9))
                                Text(newNoteFolder)
                                    .font(DS.mono(9, .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundColor(DS.accent(.orange.opacity(0.9)))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(DS.color(Color.orange.opacity(0.12), DS.paper))
                            .cornerRadius(4)
                            .fixedSize()
                        }
                    }
                }
                
                Spacer(minLength: 4)
                
                if let note = editingNote {
                    // Copy Content Button
                    Button(action: {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(newNoteContent, forType: .string)
                        withAnimation {
                            copiedNoteId = note.id
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            withAnimation {
                                if copiedNoteId == note.id { copiedNoteId = nil }
                            }
                        }
                    }) {
                        HStack(spacing: 3) {
                            Image(systemName: copiedNoteId == note.id ? "checkmark.circle.fill" : "doc.on.doc")
                                .font(DS.mono(10, .bold))
                            if copiedNoteId == note.id {
                                Text("Copied")
                                    .font(DS.mono(10, .bold))
                                    .lineLimit(1)
                            }
                        }
                        .foregroundColor(DS.accent(copiedNoteId == note.id ? .green : .white))
                        .padding(.vertical, 5)
                        .padding(.horizontal, 7)
                        .background(DS.color(Color.white.opacity(0.12), DS.card))
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .help("Copy note text")
                    
                    // Delete Note Button
                    Button(action: {
                        noteToDelete = note
                        showNoteDeleteConfirmation = true
                    }) {
                        Image(systemName: "trash.fill")
                            .font(DS.mono(10))
                            .foregroundColor(DS.accent(.red.opacity(0.85)))
                            .padding(6)
                            .background(DS.color(Color.red.opacity(0.15), DS.paper))
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .help("Delete note")
                    
                    if !isNoteEditingMode {
                        // EDIT BUTTON (Icon-only compact mode)
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isNoteEditingMode = true
                            }
                        }) {
                            Image(systemName: "pencil")
                                .font(DS.mono(10, .bold))
                                .foregroundColor(DS.onAccent)
                                .padding(6)
                                .background(DS.accent(Color.blue))
                                .cornerRadius(6)
                        }
                        .buttonStyle(.plain)
                        .fixedSize()
                        .help("Edit note")
                    } else {
                        // SAVE BUTTON (When in Editing Mode)
                        Button(action: {
                            viewModel.updateQuickNote(id: note.id, title: newNoteTitle, content: newNoteContent, folder: newNoteFolder)
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isNoteEditingMode = false
                            }
                        }) {
                            HStack(spacing: 3) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(DS.mono(10, .bold))
                                Text("Save")
                                    .font(DS.mono(11, .bold))
                                    .lineLimit(1)
                            }
                            .foregroundColor(DS.onAccent)
                            .padding(.vertical, 5)
                            .padding(.horizontal, 9)
                            .background(DS.color(newNoteTitle.isEmpty || newNoteContent.isEmpty ? Color.blue.opacity(0.3) : Color.blue, newNoteTitle.isEmpty || newNoteContent.isEmpty ? DS.ink.opacity(0.35) : DS.ink))
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)
                        .fixedSize()
                        .disabled(newNoteTitle.isEmpty || newNoteContent.isEmpty)
                    }
                } else if isCreatingFullNote {
                    // CREATE BUTTON (When creating a new note)
                    Button(action: {
                        viewModel.addQuickNote(title: newNoteTitle, content: newNoteContent, folder: newNoteFolder)
                        withAnimation(.easeInOut(duration: 0.2)) {
                            editingNote = nil
                            isCreatingFullNote = false
                            isNoteEditingMode = false
                            newNoteTitle = ""
                            newNoteContent = ""
                            newNoteFolder = ""
                        }
                    }) {
                        HStack(spacing: 3) {
                            Image(systemName: "plus.circle.fill")
                                .font(DS.mono(10, .bold))
                            Text("Create")
                                .font(DS.mono(11, .bold))
                                .lineLimit(1)
                        }
                        .foregroundColor(DS.onAccent)
                        .padding(.vertical, 5)
                        .padding(.horizontal, 9)
                        .background(DS.color(newNoteTitle.isEmpty || newNoteContent.isEmpty ? Color.blue.opacity(0.3) : Color.blue, newNoteTitle.isEmpty || newNoteContent.isEmpty ? DS.ink.opacity(0.35) : DS.ink))
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .disabled(newNoteTitle.isEmpty || newNoteContent.isEmpty)
                }
            }
            
            // Editable Title & Folder Inputs (Shown ONLY in Edit / Create Mode)
            if isCreatingFullNote || isNoteEditingMode {
                VStack(spacing: 6) {
                    TextField("Note Title...", text: $newNoteTitle)
                        .textFieldStyle(.plain)
                        .font(DS.mono(12, .semibold))
                        .padding(.vertical, 6)
                        .padding(.horizontal, 8)
                        .background(DS.color(Color.white.opacity(0.06), DS.paper))
                        .cornerRadius(6)
                        .foregroundColor(DS.ink)
                    
                    HStack(spacing: 6) {
                        Image(systemName: "folder")
                            .font(DS.mono(10))
                            .foregroundColor(DS.accent(.orange.opacity(0.8)))
                        
                        TextField("Folder / Subfolder (e.g. Work/Projects)", text: $newNoteFolder)
                            .textFieldStyle(.plain)
                            .font(DS.mono(11))
                            .foregroundColor(DS.ink)
                        
                        let folderTree = viewModel.folderTree(in: .notes)
                        let formattedFolders = FolderTree.menuEntries(folderTree)
                        if !formattedFolders.isEmpty {
                            Menu {
                                ForEach(formattedFolders, id: \.path) { item in
                                    Button(item.label) {
                                        newNoteFolder = item.path
                                    }
                                }
                            } label: {
                                HStack(spacing: 2) {
                                    Image(systemName: "folder.badge.plus")
                                        .font(DS.mono(9))
                                    Text("Select")
                                        .font(DS.mono(9, .semibold))
                                }
                                .foregroundColor(DS.accent(.orange))
                                .padding(.vertical, 4)
                                .padding(.horizontal, 6)
                                .background(DS.color(Color.white.opacity(0.06), DS.paper))
                                .cornerRadius(5)
                            }
                            .dsMenuStyle()
                            .fixedSize()
                            .help("Choose from existing folders")
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 8)
                    .background(DS.color(Color.white.opacity(0.04), DS.card))
                    .cornerRadius(6)
                }
            }
            
            // Full Window Text Content / Editor Area (High performance viewport rendering for huge notes)
            if isCreatingFullNote || isNoteEditingMode {
                // EDITABLE MODE: Full TextEditor
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $newNoteContent)
                        .font(DS.mono(12))
                        .foregroundColor(DS.ink)
                        .scrollContentBackground(.hidden)
                        .background(DS.color(Color.white.opacity(0.05), DS.paper))
                        .cornerRadius(DS.radius)
                        .overlay(
                            RoundedRectangle(cornerRadius: DS.radius)
                                .stroke(DS.color(Color.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
                        )
                    
                    if newNoteContent.isEmpty {
                        Text("Write your note content here...")
                            .foregroundColor(DS.color(.white.opacity(0.35), DS.inkMuted.opacity(0.7)))
                            .font(DS.mono(12))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                }
                .frame(maxHeight: .infinity)
            } else {
                // READ-ONLY VIEWING MODE: Smooth native scrolling, selection & 0ms load time for huge files!
                ZStack(alignment: .topLeading) {
                    ReadOnlyNoteTextView(text: newNoteContent)
                        .background(DS.color(Color.white.opacity(0.05), DS.paper))
                        .cornerRadius(DS.radius)
                        .overlay(
                            RoundedRectangle(cornerRadius: DS.radius)
                                .stroke(DS.color(Color.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
                        )
                    
                    if newNoteContent.isEmpty {
                        Text("No content in this note.")
                            .foregroundColor(DS.color(.white.opacity(0.35), DS.inkMuted.opacity(0.7)))
                            .font(DS.mono(12))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DS.color(Color.white.opacity(0.04), DS.card))
        .cornerRadius(DS.size(10, 6))
        .overlay(
            RoundedRectangle(cornerRadius: DS.size(10, 6))
                .stroke(DS.color(Color.white.opacity(0.06), DS.border), lineWidth: DS.borderWidth)
        )
    }
    
    // Saved Notes List Overview View
    private var quickNotesListView: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header Bar: "Quick Notes" + "+ Add Note" button
            HStack {
                Text("Saved Notes")
                    .font(DS.font(.caption, DS.mono(11)))
                    .fontWeight(.semibold)
                    .foregroundColor(DS.muted)
                    .padding(.leading, 2)
                
                Spacer()
                
                // "+ Add Note" Button (Full Window Mode Trigger)
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        editingNote = nil
                        newNoteTitle = ""
                        newNoteContent = ""
                        newNoteFolder = ""
                        isCreatingFullNote = true
                        isNoteEditingMode = true
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.circle.fill")
                            .font(DS.mono(11, .bold))
                        Text("Add Note")
                            .font(DS.font(.caption2, DS.mono(10)))
                            .fontWeight(.bold)
                    }
                    .foregroundColor(DS.onAccent)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 10)
                    .background(DS.accent(Color.blue))
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
            }
            
            // Search / Filter & Sort Controls
            if !viewModel.quickNotes.isEmpty {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(DS.mono(10))
                            .foregroundColor(DS.muted)
                        TextField("Filter notes...", text: $noteSearchQuery)
                            .textFieldStyle(.plain)
                            .font(DS.mono(11))
                            .foregroundColor(DS.ink)
                        if !noteSearchQuery.isEmpty {
                            Button(action: { noteSearchQuery = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(DS.mono(10))
                                    .foregroundColor(DS.muted)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(6)
                    .background(DS.color(Color.white.opacity(0.06), DS.paper))
                    .cornerRadius(6)
                    
                    Spacer()
                    
                    let allNoteFolderPaths = viewModel.folderTree(in: .notes).flatMap(\.allPaths)
                    let areAllNoteFoldersCollapsed = !allNoteFolderPaths.isEmpty && allNoteFolderPaths.allSatisfy { collapsedNotesFolders.contains($0) }
                    
                    if !allNoteFolderPaths.isEmpty {
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                if areAllNoteFoldersCollapsed {
                                    collapsedNotesFolders.removeAll()
                                } else {
                                    collapsedNotesFolders = Set(allNoteFolderPaths)
                                }
                            }
                        }) {
                            HStack(spacing: 3) {
                                Image(systemName: areAllNoteFoldersCollapsed ? "chevron.down.circle" : "chevron.up.circle")
                                    .font(DS.mono(9, .bold))
                                Text(areAllNoteFoldersCollapsed ? "Expand" : "Collapse")
                                    .font(DS.mono(9, .bold))
                            }
                            .foregroundColor(DS.ink)
                            .padding(.vertical, 4)
                            .padding(.horizontal, 6)
                            .background(DS.color(Color.white.opacity(0.1), DS.card))
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)
                    }
                    
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isNotesListEditMode.toggle()
                        }
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: isNotesListEditMode ? "checkmark.circle.fill" : "pencil")
                                .font(DS.mono(9, .bold))
                            Text(isNotesListEditMode ? "Done" : "Edit")
                                .font(DS.mono(9, .bold))
                        }
                        .foregroundColor(DS.color(.white, isNotesListEditMode ? DS.onInk : DS.ink))
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(DS.color(isNotesListEditMode ? Color.blue : Color.white.opacity(0.1), isNotesListEditMode ? DS.ink : DS.card))
                        .cornerRadius(DS.size(6, 4))
                        .dottedOutline(radius: 4, color: isNotesListEditMode ? DS.ink : DS.border)
                    }
                    .buttonStyle(.plain)
                    .help(isNotesListEditMode ? "Done editing" : "Edit notes")
                    
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isNoteSortActive.toggle()
                        }
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: isNoteSortActive ? "checkmark.circle.fill" : "arrow.up.arrow.down")
                                .font(DS.mono(9, .bold))
                            Text(isNoteSortActive ? "Done" : "Sort")
                                .font(DS.mono(9, .bold))
                        }
                        .foregroundColor(DS.color(.white, isNoteSortActive ? DS.onInk : DS.ink))
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(DS.color(isNoteSortActive ? Color.blue : Color.white.opacity(0.1), isNoteSortActive ? DS.ink : DS.card))
                        .cornerRadius(DS.size(6, 4))
                        .dottedOutline(radius: 4, color: isNoteSortActive ? DS.ink : DS.border)
                    }
                    .buttonStyle(.plain)
                }
            }
            
            // Notes List Content
            if viewModel.quickNotes.isEmpty {
                HStack {
                    Spacer()
                    Text("No notes saved yet. Click '+ Add Note' above!")
                        .font(DS.font(.caption2, DS.mono(10)))
                        .foregroundColor(DS.muted)
                        .padding(.vertical, 24)
                    Spacer()
                }
                .background(DS.color(Color.white.opacity(0.02), DS.paper))
                .cornerRadius(DS.size(10, 6))
            } else {
                let filteredNotes = noteSearchQuery.isEmpty ? viewModel.quickNotes : viewModel.quickNotes.filter {
                    $0.title.localizedCaseInsensitiveContains(noteSearchQuery) ||
                    $0.content.localizedCaseInsensitiveContains(noteSearchQuery) ||
                    ($0.folder?.localizedCaseInsensitiveContains(noteSearchQuery) ?? false)
                }
                
                if filteredNotes.isEmpty {
                    HStack {
                        Spacer()
                        Text("No matching notes found.")
                            .font(DS.font(.caption2, DS.mono(10)))
                            .foregroundColor(DS.muted)
                            .padding(.vertical, 16)
                        Spacer()
                    }
                } else {
                    let folderTree = viewModel.folderTree(in: .notes)
                    let uncategorized = filteredNotes.filter { $0.folder == nil || $0.folder?.isEmpty == true }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        // Uncategorized Notes
                        if !uncategorized.isEmpty {
                            VStack(spacing: 6) {
                                ForEach(uncategorized) { note in
                                    noteRow(for: note)
                                }
                            }
                        }
                        
                        // Folder Tree Groupings
                        ForEach(folderTree) { rootNode in
                            FolderNodeView(
                                viewModel: viewModel,
                                section: .notes,
                                items: viewModel.quickNotes,
                                node: rootNode,
                                level: 0,
                                collapsedFolders: $collapsedNotesFolders,
                                isSortActive: isNoteSortActive,
                                isEditMode: isNotesListEditMode,
                                onDeleteFolder: { path in
                                    folderToDelete = path
                                    folderToDeleteSection = .notes
                                    showDeleteFolderDialog = true
                                },
                                rowBuilder: { noteRow(for: $0) }
                            )
                        }
                    }
                }
            }
        }
    }
    
    // Note Row Builder Helper (Compact List Row)
    private func noteRow(for note: QuickNote) -> some View {
        HStack(spacing: 8) {
            Button(action: {
                editingNote = note
                newNoteTitle = note.title
                newNoteContent = note.content
                newNoteFolder = note.folder ?? ""
                isCreatingFullNote = false
                isNoteEditingMode = false
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "doc.text.fill")
                        .font(DS.mono(13))
                        .foregroundColor(DS.accent(.blue.opacity(0.85)))
                    
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(note.title)
                                .font(DS.font(.subheadline, DS.mono(12, .medium)))
                                .fontWeight(.semibold)
                                .foregroundColor(DS.ink)
                                .lineLimit(1)
                            
                            if let folder = note.folder, !folder.isEmpty {
                                Text(folder)
                                    .font(DS.mono(9, .medium))
                                    .foregroundColor(DS.accent(.orange.opacity(0.9)))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(DS.color(Color.orange.opacity(0.12), DS.paper))
                                    .cornerRadius(4)
                            }
                        }
                        
                        Text(note.dateCreated.formatted(date: .abbreviated, time: .shortened))
                            .font(DS.mono(9))
                            .foregroundColor(DS.muted)
                    }
                    
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            
            HStack(spacing: 6) {
                if isNoteSortActive {
                    let groupNotes = viewModel.quickNotes.filter { $0.folder == note.folder }
                    let noteIdx = groupNotes.firstIndex(where: { $0.id == note.id }) ?? 0
                    
                    HStack(spacing: 2) {
                        Button(action: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                viewModel.moveItem(id: note.id, by: -1, in: .notes)
                            }
                        }) {
                            Image(systemName: "chevron.up")
                                .font(DS.mono(9, .bold))
                                .foregroundColor(DS.color(noteIdx > 0 ? .white : .secondary.opacity(0.3), noteIdx > 0 ? DS.ink : DS.inkMuted.opacity(0.4)))
                                .padding(4)
                                .background(DS.color(Color.white.opacity(noteIdx > 0 ? 0.1 : 0.02), noteIdx > 0 ? DS.card : DS.paper))
                                .cornerRadius(4)
                        }
                        .disabled(noteIdx == 0)
                        .buttonStyle(.plain)

                        Button(action: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                viewModel.moveItem(id: note.id, by: 1, in: .notes)
                            }
                        }) {
                            Image(systemName: "chevron.down")
                                .font(DS.mono(9, .bold))
                                .foregroundColor(DS.color(noteIdx < groupNotes.count - 1 ? .white : .secondary.opacity(0.3), noteIdx < groupNotes.count - 1 ? DS.ink : DS.inkMuted.opacity(0.4)))
                                .padding(4)
                                .background(DS.color(Color.white.opacity(noteIdx < groupNotes.count - 1 ? 0.1 : 0.02), noteIdx < groupNotes.count - 1 ? DS.card : DS.paper))
                                .cornerRadius(4)
                        }
                        .disabled(noteIdx == groupNotes.count - 1)
                        .buttonStyle(.plain)
                    }
                }
                
                // Direct Copy Button (Copies note content directly to clipboard with visual feedback)
                Button(action: {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(note.content, forType: .string)
                    withAnimation {
                        copiedNoteId = note.id
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        withAnimation {
                            if copiedNoteId == note.id {
                                copiedNoteId = nil
                            }
                        }
                    }
                }) {
                    HStack(spacing: 3) {
                        Image(systemName: copiedNoteId == note.id ? "checkmark.circle.fill" : "doc.on.doc")
                            .font(DS.mono(11))
                            .foregroundColor(DS.accent(copiedNoteId == note.id ? .green : .blue.opacity(0.85)))
                        if copiedNoteId == note.id {
                            Text("Copied")
                                .font(DS.mono(9, .bold))
                                .foregroundColor(DS.accent(.green))
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 6)
                    .background(DS.color(Color.white.opacity(0.06), DS.paper))
                    .cornerRadius(5)
                }
                .buttonStyle(.plain)
                .help("Copy content to clipboard")
                
                if isNotesListEditMode {
                    // Edit Note Button
                    Button(action: {
                        editingNote = note
                        newNoteTitle = note.title
                        newNoteContent = note.content
                        newNoteFolder = note.folder ?? ""
                        isCreatingFullNote = false
                        isNoteEditingMode = true
                    }) {
                        Image(systemName: "pencil.circle.fill")
                            .font(DS.font(.caption2, DS.mono(10)))
                            .foregroundColor(DS.accent(.blue.opacity(0.8)))
                    }
                    .buttonStyle(.plain)
                    .help("Edit note")
                    
                    // Delete Note Button
                    Button(action: {
                        noteToDelete = note
                        showNoteDeleteConfirmation = true
                    }) {
                        Image(systemName: "minus.circle.fill")
                            .font(DS.font(.caption2, DS.mono(10)))
                            .foregroundColor(DS.accent(.red.opacity(0.7)))
                    }
                    .buttonStyle(.plain)
                    .help("Delete note")
                }
            }
        }
        .padding(8)
        .background(DS.color(Color.white.opacity(0.04), DS.card))
        .cornerRadius(DS.radius)
        .overlay(
            RoundedRectangle(cornerRadius: DS.radius)
                .stroke(DS.color(Color.white.opacity(0.06), DS.border), lineWidth: DS.borderWidth)
        )
    }
    
}

// MARK: - Nested Folder Tree View Helpers

/// A folder of commands or notes, with its subfolders
struct FolderNodeView<Item: FolderItem, Row: View>: View {
    let viewModel: StorageViewModel
    let section: StorageViewModel.FolderSection
    let items: [Item]
    let node: FolderNode
    let level: Int
    @Binding var collapsedFolders: Set<String>
    let isSortActive: Bool
    let isEditMode: Bool
    let onDeleteFolder: (String) -> Void
    let rowBuilder: (Item) -> Row
    
    @State private var isDropTargeted = false
    
    private var folderColor: Color { section == .commands ? .yellow : .orange }

    var body: some View {
        let isCollapsed = collapsedFolders.contains(node.fullPath)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if isCollapsed {
                            collapsedFolders.remove(node.fullPath)
                        } else {
                            collapsedFolders.insert(node.fullPath)
                        }
                    }
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                            .font(DS.mono(9, .bold))
                            .foregroundColor(DS.muted)
                        
                        Image(systemName: "folder.fill")
                            .font(DS.mono(11))
                            .foregroundColor(DS.accent(folderColor.opacity(0.85)))
                        
                        Text(node.name)
                            .font(DS.font(.caption, DS.mono(11)))
                            .fontWeight(.bold)
                            .foregroundColor(DS.muted)
                        
                        Spacer()
                        
                        Text("\(node.itemCount(in: items))")
                            .font(DS.mono(9, .semibold))
                            .foregroundColor(DS.muted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(DS.color(Color.white.opacity(0.08), DS.card))
                            .cornerRadius(4)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                
                if isEditMode {
                    Button(action: {
                        onDeleteFolder(node.fullPath)
                    }) {
                        Image(systemName: "minus.circle.fill")
                            .font(DS.mono(10))
                            .foregroundColor(DS.accent(.red.opacity(0.8)))
                    }
                    .buttonStyle(.plain)
                    .help("Delete folder '\(node.name)'")
                }
                
                if isSortActive {
                    HStack(spacing: 2) {
                        if level > 0 {
                            Button(action: {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                    viewModel.unnestFolder(node.fullPath, in: section)
                                }
                            }) {
                                Image(systemName: "arrow.uturn.backward")
                                    .font(DS.mono(8, .bold))
                                    .foregroundColor(DS.accent(folderColor))
                                    .padding(4)
                                    .background(DS.color(Color.white.opacity(0.1), DS.card))
                                    .cornerRadius(4)
                            }
                            .buttonStyle(.plain)
                            .help("Move out of parent folder")
                        }
                        
                        Button(action: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                viewModel.moveFolder(node.fullPath, by: -1, in: section)
                            }
                        }) {
                            Image(systemName: "chevron.up")
                                .font(DS.mono(9, .bold))
                                .foregroundColor(DS.ink)
                                .padding(4)
                                .background(DS.color(Color.white.opacity(0.1), DS.card))
                                .cornerRadius(4)
                        }
                        .buttonStyle(.plain)
                        
                        Button(action: {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                viewModel.moveFolder(node.fullPath, by: 1, in: section)
                            }
                        }) {
                            Image(systemName: "chevron.down")
                                .font(DS.mono(9, .bold))
                                .foregroundColor(DS.ink)
                                .padding(4)
                                .background(DS.color(Color.white.opacity(0.1), DS.card))
                                .cornerRadius(4)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
            .background(DS.color(Color.white.opacity(isDropTargeted ? 0.15 : 0.02), isDropTargeted ? DS.card : DS.paper))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(DS.color(isDropTargeted ? Color.blue : Color.clear, isDropTargeted ? DS.ink : DS.border), lineWidth: 1.5)
            )
            .onDrag {
                guard isSortActive else { return NSItemProvider() }
                return NSItemProvider(object: node.fullPath as NSString)
            }
            .onDrop(of: [.text], isTargeted: $isDropTargeted) { providers in
                guard isSortActive else { return false }
                for provider in providers {
                    _ = provider.loadObject(ofClass: String.self) { sourcePath, _ in
                        if let sourcePath = sourcePath, sourcePath != node.fullPath {
                            DispatchQueue.main.async {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                    viewModel.nestFolder(sourcePath, into: node.fullPath, in: section)
                                }
                            }
                        }
                    }
                }
                return true
            }
            
            if !isCollapsed {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(items.filter { $0.folder == node.fullPath }) { item in
                        rowBuilder(item)
                    }
                    
                    ForEach(node.subfolders) { childNode in
                        FolderNodeView(
                            viewModel: viewModel,
                            section: section,
                            items: items,
                            node: childNode,
                            level: level + 1,
                            collapsedFolders: $collapsedFolders,
                            isSortActive: isSortActive,
                            isEditMode: isEditMode,
                            onDeleteFolder: onDeleteFolder,
                            rowBuilder: rowBuilder
                        )
                    }
                }
                .padding(.leading, 12)
            }
        }
    }
}

// Native Read-Only Text View for High Performance Viewing & Scrolling of Large Notes
struct ReadOnlyNoteTextView: NSViewRepresentable {
    let text: String

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false

        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.font = DS.nsMono(12)
        textView.textColor = DS.nsInk
        textView.string = text
        textView.textContainerInset = NSSize(width: 4, height: 4)

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        if let textView = nsView.documentView as? NSTextView {
            if textView.string != text {
                textView.string = text
            }
            textView.textColor = DS.nsInk
        }
    }
}
