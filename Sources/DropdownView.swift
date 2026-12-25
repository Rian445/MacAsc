import SwiftUI
import AppKit

struct DropdownView: View {
    @ObservedObject var viewModel: StorageViewModel
    @State var selectedTab: Int = 0 // 0 = Apps, 1 = Files & Folders
    @State var showAllApps = false
    
    @State var currentTopTab: Int = 0 // 0 = Disk Insight, 1 = Custom Commands
    @State var newCommandName = ""
    @State var newCommandString = ""
    @State var newCommandFolder = ""
    @State var newCommandTag = ""
    @State var isAddFormExpanded = false
    
    @State var commandToDelete: TerminalCommand? = nil
    @State var showDeleteConfirmation = false
    
    @State var editingCommand: TerminalCommand? = nil
    @State var newCommandRunSilent: Bool = false
    @State var keyMonitor: Any? = nil
    @State var recordingShortcutTabId: Int? = nil
    @State var accumulatedScrollX: CGFloat = 0
    @State var swipeCooldownActive: Bool = false
    @State var lastSwipeTime: Date = Date.distantPast
    @State var collapsedFolders: Set<String> = []
    
    // Quick Notes State
    @State var newNoteTitle = ""
    @State var newNoteContent = ""
    @State var newNoteFolder = ""
    @State var isCreatingFullNote = false
    @State var isNoteEditingMode = false
    @State var noteSearchQuery = ""
    @State var editingNote: QuickNote? = nil
    @State var noteToDelete: QuickNote? = nil
    @State var showNoteDeleteConfirmation = false
    @State var copiedNoteId: UUID? = nil
    @State var collapsedNotesFolders: Set<String> = []
    
    // Tab Paging State
    @State var tabPageIndex: Int = 0
    @State var isBackwardSlide: Bool = false
    
    // Sort Mode State
    @State var isCommandSortActive = false
    @State var isNoteSortActive = false
    
    // Edit Mode State
    @State var isCommandEditMode = false
    @State var isNotesListEditMode = false
    
    // Folder Delete State
    @State var folderToDelete: String? = nil
    @State var folderToDeleteSection: StorageViewModel.FolderSection = .commands
    @State var showDeleteFolderDialog = false
    
    // Settings Navigation State
    @State var showSettings = false
    @State var settingsActiveTab = 0 // 0 = About, 1 = Tweak
    
    // Time Tracker State
    @State var liveNow: Date = Date()
    @State var timeTicker: Timer? = nil
    @State var timeTrackerCategoryTab: String = "General" // "General", "Closing Date", "Passed", "Closed"
    @State var collapsedTimeFolders: Set<String> = []
    @State var isTimeTrackerEditMode: Bool = false
    @State var isCreatingTimeEvent: Bool = false
    @State var editingTimeEventId: UUID? = nil
    @State var timeEventTitleInput: String = ""
    @State var timeEventFolderInput: String = ""
    @State var timeEventDateInput: Date = Date()
    @State var timeEventTimerTypeInput: TimerType = .unlimited
    @State var timeEventFrequencyInput: RestartFrequency = .daily
    @State var isAddingTimeFolder: Bool = false
    @State var newTimeFolderNameInput: String = ""
    @State var highlightedTimeEventId: UUID? = nil
    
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
                        viewModel.isRecorderVisible = true
                        if viewModel.screenRecordCaptureMode == "selected" && viewModel.recordingPhase == .idle {
                            CropSelectionWindow.show()
                        }
                    }
                    .onDisappear {
                        viewModel.isRecorderVisible = false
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
                } else if tabToRender == 6 {
                    // System Switches View
                    ScrollView(.vertical, showsIndicators: false) {
                        SystemPage(system: viewModel.system)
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
        // Views read theme colors from DS, which SwiftUI can't observe, so without this unchanged
        // views would keep the old colors. The page and open settings are stored outside, so they stay.
        .id(viewModel.appTheme)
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
            5: AppTab(id: 5, title: "Time Tracker", icon: "timer", accentColor: DS.accent(.orange)),
            6: AppTab(id: 6, title: "System", icon: "switch.2", accentColor: DS.accent(.green))
        ]
        
        var result: [AppTab] = []
        for id in viewModel.tabOrder {
            guard let tab = allTabsMap[id] else { continue }
            if id == 0 && viewModel.enableDiskInsight { result.append(tab) }
            else if id == 1 && viewModel.enableCustomCommands { result.append(tab) }
            else if id == 2 && viewModel.enableQuickNotes { result.append(tab) }
            else if id == 4 && viewModel.enableScreenRecorder { result.append(tab) }
            else if id == 5 && viewModel.enableTimeTracker { result.append(tab) }
            else if id == 6 && viewModel.enableSystem { result.append(tab) }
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
    
    func tabInfoForId(_ id: Int) -> (title: String, icon: String, color: Color) {
        switch id {
        case 0: return ("Disk Insight", "chart.pie.fill", DS.accent(.cyan))
        case 1: return ("Custom Commands", "terminal.fill", DS.accent(.blue))
        case 2: return ("Quick Note", "note.text", DS.accent(.yellow))
        case 4: return ("Screen Recorder", "record.circle", DS.accent(.red))
        case 5: return ("Time Tracker", "timer", DS.accent(.orange))
        case 6: return ("System", "switch.2", DS.accent(.green))
        default: return ("Tab", "square.fill", .white)
        }
    }
    
    func isTabEnabled(_ id: Int) -> Bool {
        switch id {
        case 0: return viewModel.enableDiskInsight
        case 1: return viewModel.enableCustomCommands
        case 2: return viewModel.enableQuickNotes
        case 4: return viewModel.enableScreenRecorder
        case 5: return viewModel.enableTimeTracker
        case 6: return viewModel.enableSystem
        default: return false
        }
    }
    
    func bindingForTabId(_ id: Int) -> Binding<Bool> {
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
        case 6:
            return Binding(get: { viewModel.enableSystem }, set: { viewModel.setTweak("TweakSystem", value: $0) })
        default:
            return .constant(true)
        }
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

    var appLogoImage: NSImage? {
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
    
}

// MARK: - List Rows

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
    
    func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    // Custom Commands Section
    private var customCommandsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            commandForm
            
            // Saved Commands list
            VStack(alignment: .leading, spacing: 8) {
                if !viewModel.customCommands.isEmpty {
                    commandToolbar
                }
                
                if viewModel.customCommands.isEmpty {
                    EmptyState(icon: "terminal", title: "No commands yet", message: "Save a command above, then run it with one click.")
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
    
    // MARK: Command Form
    
    private var commandForm: some View {
        let canSave = !newCommandName.isEmpty && !newCommandString.isEmpty
        
        return VStack(alignment: .leading, spacing: 10) {
            Button(action: {
                withAnimation(.easeInOut(duration: 0.25)) {
                    if isAddFormExpanded {
                        closeCommandForm()
                    } else {
                        isAddFormExpanded = true
                    }
                }
            }) {
                HStack {
                    Text(editingCommand == nil ? "New Command" : "Edit Command")
                        .font(DS.mono(12, .semibold))
                        .foregroundColor(DS.ink)
                    Spacer()
                    Image(systemName: isAddFormExpanded ? "minus.circle.fill" : "plus.circle.fill")
                        .font(DS.mono(14))
                        .foregroundColor(DS.accent(.blue))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isAddFormExpanded ? "Close the form" : "Add a terminal command")
            
            if isAddFormExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Name (e.g. Brew Update)", text: $newCommandName)
                        .font(DS.mono(12))
                        .inputField()
                    
                    TextField("Command (e.g. brew update)", text: $newCommandString)
                        .font(DS.font(.system(size: 11, design: .monospaced), DS.mono(11)))
                        .inputField()
                    
                    HStack(spacing: 6) {
                        TextField("Folder (optional)", text: $newCommandFolder)
                            .font(DS.mono(12))
                            .inputField()
                        
                        let folders = FolderTree.menuEntries(viewModel.folderTree(in: .commands))
                        if !folders.isEmpty {
                            FolderMenu(folders: folders, selection: $newCommandFolder)
                        }
                    }
                    
                    TextField("Terminal window tag (optional)", text: $newCommandTag)
                        .font(DS.mono(12))
                        .inputField()
                        .help("Commands with the same tag share one Terminal window")
                    
                    HStack(spacing: 8) {
                        Image(systemName: "moon.fill")
                            .font(DS.mono(11))
                            .foregroundColor(DS.accent(.purple))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Silent mode")
                                .font(DS.mono(11, .medium))
                                .foregroundColor(DS.ink)
                            Text("Runs in the background, no Terminal window")
                                .font(DS.mono(9))
                                .foregroundColor(DS.muted)
                        }
                        Spacer(minLength: 0)
                        Toggle("Silent mode", isOn: $newCommandRunSilent)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    .padding(.vertical, 4)
                    
                    HStack(spacing: 8) {
                        if editingCommand != nil {
                            WideButton(title: "Cancel", isPrimary: false) {
                                withAnimation(.easeInOut(duration: 0.2)) { closeCommandForm() }
                            }
                        }
                        WideButton(title: editingCommand == nil ? "Add Command" : "Save Changes", action: saveCommandForm)
                            .disabled(!canSave)
                    }
                }
            }
        }
        .panelCard()
    }
    
    private func saveCommandForm() {
        if let cmd = editingCommand {
            viewModel.updateCustomCommand(id: cmd.id, name: newCommandName, command: newCommandString, folder: newCommandFolder, tag: newCommandTag, runSilent: newCommandRunSilent)
        } else {
            viewModel.addCustomCommand(name: newCommandName, command: newCommandString, folder: newCommandFolder, tag: newCommandTag, runSilent: newCommandRunSilent)
        }
        withAnimation(.easeInOut(duration: 0.2)) { closeCommandForm() }
    }
    
    private func closeCommandForm() {
        editingCommand = nil
        newCommandName = ""
        newCommandString = ""
        newCommandFolder = ""
        newCommandTag = ""
        newCommandRunSilent = false
        isAddFormExpanded = false
    }
    
    // MARK: Command Toolbar
    
    private var commandToolbar: some View {
        let folderPaths = viewModel.folderTree(in: .commands).flatMap(\.allPaths)
        let areAllCollapsed = !folderPaths.isEmpty && folderPaths.allSatisfy { collapsedFolders.contains($0) }
        let runningCount = viewModel.runningCommandIds.count
        
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Saved Commands", count: viewModel.customCommands.count) {
                if runningCount > 0 {
                    Text("\(runningCount) running")
                        .font(DS.mono(10, .semibold))
                        .foregroundColor(DS.accent(.green))
                }
            }
            
            HStack(spacing: 6) {
                if !folderPaths.isEmpty {
                    ChipButton(title: areAllCollapsed ? "Expand" : "Collapse", icon: areAllCollapsed ? "chevron.down" : "chevron.up") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            collapsedFolders = areAllCollapsed ? [] : Set(folderPaths)
                        }
                    }
                    .help(areAllCollapsed ? "Expand all folders" : "Collapse all folders")
                }
                
                ChipButton(title: isCommandEditMode ? "Done" : "Edit", icon: isCommandEditMode ? "checkmark" : "pencil", isActive: isCommandEditMode) {
                    withAnimation(.easeInOut(duration: 0.2)) { isCommandEditMode.toggle() }
                }
                .help(isCommandEditMode ? "Finish editing commands" : "Edit saved commands")
                
                ChipButton(title: isCommandSortActive ? "Done" : "Sort", icon: isCommandSortActive ? "checkmark" : "arrow.up.arrow.down", isActive: isCommandSortActive) {
                    withAnimation(.easeInOut(duration: 0.2)) { isCommandSortActive.toggle() }
                }
                .help(isCommandSortActive ? "Finish sorting" : "Reorder commands and folders")
                
                Spacer(minLength: 0)
                
                // Stands out only while something is running
                ChipButton(title: "Stop All", icon: "stop.fill", isActive: runningCount > 0, tint: .red) {
                    viewModel.stopAllRunningCommands()
                }
                .help("Stop all running commands by sending Ctrl+C multiple times")
            }
        }
    }
    
    private func commandRow(for cmd: TerminalCommand) -> some View {
        let siblings = viewModel.customCommands.filter { $0.folder == cmd.folder }
        return CommandRowView(
            command: cmd,
            isRunning: viewModel.runningCommandIds.contains(cmd.id),
            isEditMode: isCommandEditMode,
            isSortActive: isCommandSortActive,
            canMoveUp: siblings.first?.id != cmd.id,
            canMoveDown: siblings.last?.id != cmd.id,
            onRun: { viewModel.runCustomCommand(cmd) },
            onStop: { viewModel.stopCustomCommand(id: cmd.id) },
            onEdit: {
                editingCommand = cmd
                newCommandName = cmd.name
                newCommandString = cmd.command
                newCommandFolder = cmd.folder ?? ""
                newCommandTag = cmd.tag ?? ""
                newCommandRunSilent = cmd.runSilent ?? false
                withAnimation(.easeInOut(duration: 0.25)) {
                    isAddFormExpanded = true
                }
            },
            onDelete: {
                commandToDelete = cmd
                showDeleteConfirmation = true
            },
            onMove: { offset in
                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                    viewModel.moveItem(id: cmd.id, by: offset, in: .commands)
                }
            }
        )
    }
    
}

// MARK: - Nested Folder Tree View Helpers

/// Arrow, icon, name and item count of a folder. Clicking it opens or closes the folder.
struct FolderLabel: View {
    let name: String
    let count: Int
    let isCollapsed: Bool
    let tint: Color
    let onToggle: () -> Void
    
    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 6) {
                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                    .font(DS.mono(9, .bold))
                    .foregroundColor(DS.muted)
                    .frame(width: 10)
                Image(systemName: "folder.fill")
                    .font(DS.mono(11))
                    .foregroundColor(DS.accent(tint.opacity(0.85)))
                Text(name)
                    .font(DS.mono(11, .bold))
                    .foregroundColor(DS.ink)
                    .lineLimit(1)
                Text("\(count)")
                    .font(DS.mono(10, .semibold))
                    .foregroundColor(DS.muted)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isCollapsed ? "Open folder" : "Close folder")
    }
}

extension View {
    /// Bar behind a folder's name, highlighted while something is dragged over it
    func folderHeader(isDropTargeted: Bool = false) -> some View {
        self
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .background(DS.color(Color.white.opacity(isDropTargeted ? 0.15 : 0.02), isDropTargeted ? DS.card : DS.paper))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(DS.color(isDropTargeted ? Color.blue : Color.white.opacity(0.05), isDropTargeted ? DS.ink : DS.border), lineWidth: DS.borderWidth)
            )
    }
}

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
    
    @State var isDropTargeted = false
    
    private var folderColor: Color { section == .commands ? .yellow : .orange }
    
    private func move(by offset: Int) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            viewModel.moveFolder(node.fullPath, by: offset, in: section)
        }
    }

    var body: some View {
        let isCollapsed = collapsedFolders.contains(node.fullPath)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                FolderLabel(name: node.name, count: node.itemCount(in: items), isCollapsed: isCollapsed, tint: folderColor) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        if isCollapsed {
                            collapsedFolders.remove(node.fullPath)
                        } else {
                            collapsedFolders.insert(node.fullPath)
                        }
                    }
                }
                if isEditMode {
                    RowIconButton(icon: "trash", help: "Delete folder '\(node.name)'", tint: .red) { onDeleteFolder(node.fullPath) }
                }
                if isSortActive {
                    if level > 0 {
                        RowIconButton(icon: "arrow.uturn.backward", help: "Move out of parent folder", tint: folderColor) {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                viewModel.unnestFolder(node.fullPath, in: section)
                            }
                        }
                    }
                    RowIconButton(icon: "chevron.up", help: "Move up") { move(by: -1) }
                    RowIconButton(icon: "chevron.down", help: "Move down") { move(by: 1) }
                }
            }
            .folderHeader(isDropTargeted: isDropTargeted)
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
