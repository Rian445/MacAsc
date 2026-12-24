import SwiftUI

extension DropdownView {
    
    var timeTrackerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Time Tracker", count: viewModel.timeEvents.filter { !$0.isClosed }.count) {
                ChipButton(title: isCreatingTimeEvent ? "Cancel" : "New Event", icon: isCreatingTimeEvent ? "xmark" : "plus", isActive: !isCreatingTimeEvent) {
                    if isCreatingTimeEvent {
                        closeTimeEventForm()
                    } else {
                        startTimeEvent(in: "")
                    }
                }
            }
            
            timeCategoryTabs
            
            if !viewModel.isNotificationAuthorized {
                notificationWarning
            }
            
            if timeTrackerCategoryTab == "General" {
                timeToolbar
                if isAddingTimeFolder {
                    newTimeFolderField
                }
            }
            
            if isCreatingTimeEvent || editingTimeEventId != nil {
                timeEventForm
            }
            
            if timeTrackerCategoryTab == "General" {
                groupedTimeEvents
            } else if filteredTimeEvents.isEmpty {
                EmptyState(icon: "timer", title: emptyCategoryTitle, message: "Matching timers will appear here.")
            } else {
                ForEach(filteredTimeEvents) { timeEventCard($0) }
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
    
    // MARK: - Categories
    
    private var timeCategoryTabs: some View {
        HStack(spacing: 3) {
            ForEach([("General", "Active"), ("Closing Date", "Due soon"), ("Passed", "Passed"), ("Closed", "Closed")], id: \.0) { category, title in
                let isSelected = timeTrackerCategoryTab == category
                let count = timeEvents(in: category).count
                
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.2)) { timeTrackerCategoryTab = category }
                }) {
                    HStack(spacing: 4) {
                        Text(title)
                            .font(DS.mono(9.5, isSelected ? .bold : .medium))
                        if count > 0 {
                            Text("\(count)")
                                .font(DS.mono(8.5, .bold))
                                .opacity(0.65)
                        }
                    }
                    .lineLimit(1)
                    .foregroundColor(isSelected ? DS.onAccent : DS.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(isSelected ? DS.accent(.blue.opacity(0.85)) : Color.clear)
                    .cornerRadius(DS.size(6, 4))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(category == "Closing Date" ? "Due within 3 days" : title)
            }
        }
        .padding(3)
        .background(DS.color(Color.white.opacity(0.04), DS.card))
        .cornerRadius(DS.radius)
        .overlay(
            RoundedRectangle(cornerRadius: DS.radius)
                .strokeBorder(DS.color(Color.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
        )
    }
    
    private var filteredTimeEvents: [TimeEvent] { timeEvents(in: timeTrackerCategoryTab) }
    
    private func timeEvents(in category: String) -> [TimeEvent] {
        switch category {
        case "Closing Date":
            let limit = Calendar.current.date(byAdding: .day, value: 3, to: liveNow) ?? liveNow.addingTimeInterval(86400 * 3)
            return viewModel.timeEvents.filter { !$0.isClosed && $0.targetDate > liveNow && $0.targetDate <= limit }
        case "Passed":
            return viewModel.timeEvents.filter { !$0.isClosed && $0.targetDate <= liveNow }
        case "Closed":
            return viewModel.timeEvents.filter { $0.isClosed }
        default:
            return viewModel.timeEvents.filter { !$0.isClosed }
        }
    }
    
    private var emptyCategoryTitle: String {
        switch timeTrackerCategoryTab {
        case "Closed": return "No closed events"
        case "Passed": return "No passed events"
        default: return "Nothing due soon"
        }
    }
    
    // MARK: - Toolbar
    
    private var timeToolbar: some View {
        let folders = viewModel.timeEventFolderOrder
        let areAllCollapsed = !folders.isEmpty && folders.allSatisfy { collapsedTimeFolders.contains($0) }
        
        return HStack(spacing: 6) {
            if !folders.isEmpty {
                ChipButton(title: areAllCollapsed ? "Expand" : "Collapse", icon: areAllCollapsed ? "chevron.down" : "chevron.up") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        collapsedTimeFolders = areAllCollapsed ? [] : Set(folders)
                    }
                }
                .help(areAllCollapsed ? "Expand all folders" : "Collapse all folders")
            }
            ChipButton(title: isTimeTrackerEditMode ? "Done" : "Edit", icon: isTimeTrackerEditMode ? "checkmark" : "pencil", isActive: isTimeTrackerEditMode) {
                withAnimation(.easeInOut(duration: 0.2)) { isTimeTrackerEditMode.toggle() }
            }
            .help(isTimeTrackerEditMode ? "Finish editing" : "Edit timers and folders")
            Spacer(minLength: 0)
            ChipButton(title: "New Folder", icon: "folder.badge.plus") {
                newTimeFolderNameInput = ""
                withAnimation(.spring(response: 0.3)) { isAddingTimeFolder.toggle() }
            }
        }
    }
    
    private var newTimeFolderField: some View {
        let name = newTimeFolderNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        
        func addFolder() {
            guard !name.isEmpty else { return }
            viewModel.addTimeEventFolder(name: name)
            isAddingTimeFolder = false
        }
        
        return HStack(spacing: 6) {
            TextField("Folder name (e.g. Work)", text: $newTimeFolderNameInput)
                .font(DS.mono(11))
                .inputField()
                .onSubmit(addFolder)
            RowIconButton(icon: "checkmark", help: "Add folder", tint: .blue, isFilled: true, action: addFolder)
                .disabled(name.isEmpty)
            RowIconButton(icon: "xmark", help: "Cancel") { isAddingTimeFolder = false }
        }
    }
    
    private var notificationWarning: some View {
        HStack(spacing: 8) {
            Image(systemName: "bell.slash.fill")
                .font(DS.mono(11))
                .foregroundColor(DS.accent(.orange))
            Text("Deadline alerts are off in System Settings")
                .font(DS.mono(10, .medium))
                .foregroundColor(DS.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            ChipButton(title: "Turn On", icon: "gearshape", isActive: true, tint: .orange) {
                viewModel.openSystemNotificationSettings()
            }
        }
        .rowCard(isHighlighted: true, tint: .orange)
    }
    
    // MARK: - Event List
    
    @ViewBuilder
    private var groupedTimeEvents: some View {
        let rootEvents = viewModel.timeEvents.filter { !$0.isClosed && $0.folder.isEmpty }
        
        if rootEvents.isEmpty && viewModel.timeEventFolderOrder.isEmpty {
            EmptyState(icon: "timer", title: "No timers yet", message: "Count down to an event, or up from one that passed.")
        } else {
            ForEach(rootEvents) { timeEventCard($0) }
            
            ForEach(viewModel.timeEventFolderOrder, id: \.self) { folder in
                let events = viewModel.timeEvents.filter { !$0.isClosed && $0.folder == folder }
                
                VStack(alignment: .leading, spacing: 8) {
                    timeFolderHeader(folder, count: events.count)
                    
                    if !collapsedTimeFolders.contains(folder) {
                        VStack(alignment: .leading, spacing: 8) {
                            if events.isEmpty {
                                Text("No active timers in this folder.")
                                    .font(DS.mono(10))
                                    .foregroundColor(DS.muted)
                            }
                            ForEach(events) { timeEventCard($0) }
                        }
                        .padding(.leading, 12)
                    }
                }
            }
        }
    }
    
    private func timeFolderHeader(_ folder: String, count: Int) -> some View {
        let isCollapsed = collapsedTimeFolders.contains(folder)
        
        return HStack(spacing: 4) {
            FolderLabel(name: folder, count: count, isCollapsed: isCollapsed, tint: .orange) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if isCollapsed {
                        collapsedTimeFolders.remove(folder)
                    } else {
                        collapsedTimeFolders.insert(folder)
                    }
                }
            }
            if isTimeTrackerEditMode {
                RowIconButton(icon: "chevron.up", help: "Move up") { viewModel.moveTimeEventFolderUp(name: folder) }
                    .disabled(viewModel.timeEventFolderOrder.first == folder)
                RowIconButton(icon: "chevron.down", help: "Move down") { viewModel.moveTimeEventFolderDown(name: folder) }
                    .disabled(viewModel.timeEventFolderOrder.last == folder)
                RowIconButton(icon: "plus", help: "Add a timer to this folder", tint: .blue) { startTimeEvent(in: folder) }
                RowIconButton(icon: "trash", help: "Delete folder and keep its timers", tint: .red) { viewModel.deleteTimeEventFolder(name: folder) }
            }
        }
        .folderHeader()
    }
    
    private func timeEventCard(_ event: TimeEvent) -> some View {
        let isFuture = event.targetDate > liveNow
        let isUrgent = !event.isClosed && isFuture && event.targetDate.timeIntervalSince(liveNow) <= 86400
        let status: (text: String, icon: String, tint: Color) = event.isClosed ? ("Closed", "checkmark", .gray)
            : isUrgent ? ("Less than 24h", "exclamationmark.triangle.fill", .yellow)
            : isFuture ? ("Coming up", "arrow.down.right", .cyan)
            : ("Passed", "clock.arrow.circlepath", .orange)
        
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(event.title)
                    .font(DS.mono(12, .semibold))
                    .foregroundColor(event.isClosed ? DS.muted : DS.ink)
                    .lineLimit(1)
                    .help(event.title)
                Spacer(minLength: 4)
                if isTimeTrackerEditMode {
                    RowIconButton(icon: event.isClosed ? "arrow.uturn.backward" : "checkmark", help: event.isClosed ? "Reopen timer" : "Close timer", tint: .green) {
                        viewModel.toggleTimeEventClosed(id: event.id)
                    }
                    RowIconButton(icon: "pencil", help: "Edit event", tint: .blue) { editTimeEvent(event) }
                    RowIconButton(icon: "trash", help: "Delete event", tint: .red) { viewModel.deleteTimeEvent(id: event.id) }
                }
            }
            
            Text(event.isClosed ? "Timer off" : timeDifference(to: event.targetDate))
                .font(DS.font(.system(size: 17, weight: .heavy, design: .monospaced), DS.pixel(15, bold: true)))
                .foregroundColor(event.isClosed ? DS.muted : DS.accent(status.tint))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            
            HStack(spacing: 5) {
                Badge(text: status.text, icon: status.icon, tint: status.tint)
                if event.timerType == .restart {
                    Badge(text: event.restartFrequency.rawValue + (event.restartCount > 0 ? " ×\(event.restartCount)" : ""), icon: "repeat", tint: .purple)
                        .help(event.restartCount > 0 ? "Restarted \(event.restartCount) times" : "Restarts automatically")
                }
                if timeTrackerCategoryTab != "General" && !event.folder.isEmpty {
                    Badge(text: event.folder, icon: "folder.fill", tint: .orange)
                }
                Spacer(minLength: 2)
                Text(event.targetDate.formatted(date: .abbreviated, time: .shortened))
                    .font(DS.mono(9))
                    .foregroundColor(DS.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .rowCard(isHighlighted: highlightedTimeEventId == event.id || isUrgent, tint: highlightedTimeEventId == event.id ? .cyan : .yellow)
    }
    
    /// Time left until a date, or since it passed, such as "5d 18h 53m 20s"
    private func timeDifference(to date: Date) -> String {
        let isFuture = date > liveNow
        let units: Set<Calendar.Component> = isFuture ? [.day, .hour, .minute, .second] : [.year, .day, .hour, .minute, .second]
        let parts = Calendar.current.dateComponents(units, from: isFuture ? liveNow : date, to: isFuture ? date : liveNow)
        let values = [(parts.year ?? 0, "y"), (parts.day ?? 0, "d"), (parts.hour ?? 0, "h"), (parts.minute ?? 0, "m"), (parts.second ?? 0, "s")]
        return values.drop { $0.0 == 0 && $0.1 != "s" }.map { "\($0.0)\($0.1)" }.joined(separator: " ")
    }
    
    // MARK: - Event Form
    
    private func startTimeEvent(in folder: String) {
        timeEventTitleInput = ""
        timeEventFolderInput = folder
        timeEventDateInput = Date().addingTimeInterval(86400)
        timeEventTimerTypeInput = .unlimited
        timeEventFrequencyInput = .daily
        editingTimeEventId = nil
        withAnimation(.spring(response: 0.35)) { isCreatingTimeEvent = true }
    }
    
    private func editTimeEvent(_ event: TimeEvent) {
        editingTimeEventId = event.id
        timeEventTitleInput = event.title
        timeEventFolderInput = event.folder
        timeEventDateInput = event.targetDate
        timeEventTimerTypeInput = event.timerType
        timeEventFrequencyInput = event.restartFrequency
        isCreatingTimeEvent = false
    }
    
    private func closeTimeEventForm() {
        withAnimation(.spring(response: 0.35)) {
            isCreatingTimeEvent = false
            editingTimeEventId = nil
        }
    }
    
    private func saveTimeEvent() {
        if let id = editingTimeEventId {
            viewModel.updateTimeEvent(
                id: id,
                title: timeEventTitleInput,
                folder: timeEventFolderInput,
                targetDate: timeEventDateInput,
                timerType: timeEventTimerTypeInput,
                restartFrequency: timeEventFrequencyInput,
                isClosed: viewModel.timeEvents.first { $0.id == id }?.isClosed ?? false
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
        closeTimeEventForm()
    }
    
    private var timeEventForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(editingTimeEventId != nil ? "Edit Event" : "New Event")
                .font(DS.mono(12, .semibold))
                .foregroundColor(DS.ink)
            
            TextField("Title (e.g. Birthday, Launch)", text: $timeEventTitleInput)
                .font(DS.mono(12))
                .inputField()
            
            SettingRow("Folder", icon: "folder") {
                Picker("Folder", selection: $timeEventFolderInput) {
                    Text("None").tag("")
                    ForEach(viewModel.timeEventFolderOrder, id: \.self) { Text($0).tag($0) }
                }
                .compactMenu()
            }
            
            SettingRow("Type", icon: "timer") {
                Picker("Type", selection: $timeEventTimerTypeInput) {
                    Text("Unlimited").tag(TimerType.unlimited)
                    Text("Once").tag(TimerType.oneTime)
                    Text("Repeat").tag(TimerType.restart)
                }
                .compactSegments()
            }
            .help("Unlimited keeps counting after the date. Once closes on the date. Repeat starts again.")
            
            if timeEventTimerTypeInput == .restart {
                SettingRow("Every", icon: "repeat") {
                    Picker("Every", selection: $timeEventFrequencyInput) {
                        Text("Day").tag(RestartFrequency.daily)
                        Text("Week").tag(RestartFrequency.weekly)
                        Text("Month").tag(RestartFrequency.monthly)
                        Text("Year").tag(RestartFrequency.yearly)
                    }
                    .compactSegments()
                }
            }
            
            timeEventDateRow
            
            HStack(spacing: 8) {
                WideButton(title: "Cancel", isPrimary: false, action: closeTimeEventForm)
                WideButton(title: editingTimeEventId != nil ? "Save Changes" : "Create Timer", action: saveTimeEvent)
            }
        }
        .panelCard()
    }
    
    /// Repeating timers only ask for the parts of the date that matter
    private var timeEventDateRow: some View {
        let frequency = timeEventTimerTypeInput == .restart ? timeEventFrequencyInput : .yearly
        let title = frequency == .daily ? "Time" : (frequency == .yearly ? "Date" : "Day")
        
        return SettingRow(title, icon: "calendar") {
            HStack(spacing: 6) {
                if frequency == .weekly {
                    Picker("Day", selection: timeEventWeeklyDayBinding) {
                        // Monday first; Calendar numbers the days from Sunday
                        ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in
                            Text(Calendar.current.weekdaySymbols[day - 1]).tag(day)
                        }
                    }
                    .compactMenu()
                } else if frequency == .monthly {
                    Picker("Day", selection: timeEventMonthlyDayBinding) {
                        ForEach(1...31, id: \.self) { Text("Day \($0)").tag($0) }
                    }
                    .compactMenu()
                }
                DatePicker("Date", selection: $timeEventDateInput, displayedComponents: frequency == .yearly ? [.date, .hourAndMinute] : [.hourAndMinute])
                    .datePickerStyle(.field)
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
            }
        }
    }
    
    private var timeEventWeeklyDayBinding: Binding<Int> {
        Binding(
            get: { Calendar.current.component(.weekday, from: timeEventDateInput) },
            set: { weekday in
                let calendar = Calendar.current
                let offset = weekday - calendar.component(.weekday, from: timeEventDateInput)
                if let date = calendar.date(byAdding: .day, value: offset, to: timeEventDateInput) {
                    timeEventDateInput = date
                }
            }
        )
    }
    
    private var timeEventMonthlyDayBinding: Binding<Int> {
        Binding(
            get: { Calendar.current.component(.day, from: timeEventDateInput) },
            set: { day in
                var parts = Calendar.current.dateComponents([.year, .month, .hour, .minute, .second], from: timeEventDateInput)
                parts.day = day
                if let date = Calendar.current.date(from: parts) {
                    timeEventDateInput = date
                }
            }
        )
    }
    
    // MARK: - Live Ticker
    
    /// Ticks every second, only while this page is visible
    func startTimeTickerIfNeeded() {
        guard safeTopTab == 5 && !showSettings else {
            stopTimeTicker()
            return
        }
        guard timeTicker == nil else { return }
        liveNow = Date()
        viewModel.checkAndProcessRestartTimers(now: liveNow)
        viewModel.checkAndNotifyUpcomingEvents(now: liveNow)
        timeTicker = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak viewModel] _ in
            DispatchQueue.main.async { [weak viewModel] in
                guard let viewModel else { return }
                liveNow = Date()
                viewModel.checkAndProcessRestartTimers(now: liveNow)
            }
        }
    }
    
    func stopTimeTicker() {
        timeTicker?.invalidate()
        timeTicker = nil
    }
}

extension View {
    /// Small pop-up menu picker
    func compactMenu() -> some View {
        pickerStyle(.menu)
            .labelsHidden()
            .controlSize(.small)
            .frame(maxWidth: 150)
            .fixedSize()
    }
}
