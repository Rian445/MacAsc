import SwiftUI

extension DropdownView {
    
    var settingsView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                TabButton(title: "About", isSelected: settingsActiveTab == 0, accentColor: .blue) { settingsActiveTab = 0 }
                TabButton(title: "Tweak", isSelected: settingsActiveTab == 1, accentColor: .blue) { settingsActiveTab = 1 }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            
            DSRule(glassOpacity: 0.15)
            
            ScrollView(.vertical, showsIndicators: true) {
                Group {
                    if settingsActiveTab == 0 {
                        aboutPanel
                    } else {
                        tweakPanel
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .frame(maxHeight: .infinity)
    }
    
    // MARK: - Tweak
    
    private var tweakPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("Appearance")
                VStack(alignment: .leading, spacing: 10) {
                    appearancePicker("Theme", icon: "circle.lefthalf.filled", selection: Binding(get: { viewModel.appTheme }, set: { viewModel.setAppTheme($0) })) {
                        ForEach(AppTheme.allCases) { Text($0.title).tag($0) }
                    }
                    DSRule(glassOpacity: 0.12)
                    appearancePicker("Menu bar icon", icon: "menubar.rectangle", selection: Binding(get: { viewModel.selectedLogo }, set: { viewModel.setSelectedLogo($0) })) {
                        Text("Classic").tag("classic")
                        Text("Walter").tag("walter")
                        Text("Spider").tag("spiderman")
                        Text("Batman").tag("batman")
                    }
                    DSRule(glassOpacity: 0.12)
                    appearancePicker("Icon while recording", icon: "record.circle", selection: Binding(get: { viewModel.selectedRecordLogo }, set: { viewModel.setSelectedRecordLogo($0) })) {
                        Text("Phoenix").tag("phoenix")
                        Text("Record").tag("recording")
                        Text("Fire").tag("fire")
                    }
                }
                .panelCard()
            }
            
            tabSettings
            
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("Backup")
                VStack(alignment: .leading, spacing: 10) {
                    Text("Saves your commands, notes, timers, pinned folders and settings to one file.")
                        .font(DS.mono(10))
                        .foregroundColor(DS.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        WideButton(title: "Export...", icon: "square.and.arrow.up") { viewModel.backupUserSettings() }
                        WideButton(title: "Import...", icon: "square.and.arrow.down", isPrimary: false) { viewModel.restoreUserSettings() }
                    }
                }
                .panelCard()
            }
        }
    }
    
    private func appearancePicker<Value: Hashable, Options: View>(_ title: String, icon: String, selection: Binding<Value>, @ViewBuilder options: () -> Options) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SettingRow(title, icon: icon) { EmptyView() }
            Picker(title, selection: selection, content: options)
                .compactSegments()
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
    
    /// One row per tab: shortcut, order and visibility
    private var tabSettings: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Tabs")
            Text("Click a shortcut to change it. Shortcuts work while Mac ASC is open.")
                .font(DS.mono(10))
                .foregroundColor(DS.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 2)
            
            ForEach(Array(viewModel.tabOrder.enumerated()), id: \.element) { index, id in
                let tab = tabInfoForId(id)
                let isEnabled = isTabEnabled(id)
                
                HStack(spacing: 6) {
                    Image(systemName: tab.icon)
                        .font(DS.mono(11))
                        .foregroundColor(isEnabled ? DS.accent(tab.color) : DS.muted)
                        .frame(width: 18)
                    Text(tab.title)
                        .font(DS.mono(11, .semibold))
                        .foregroundColor(isEnabled ? DS.ink : DS.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 2)
                    
                    shortcutButton(for: id)
                        .disabled(!isEnabled)
                    RowIconButton(icon: "chevron.up", help: "Move up") {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { viewModel.moveTabUp(at: index) }
                    }
                    .disabled(index == 0)
                    RowIconButton(icon: "chevron.down", help: "Move down") {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { viewModel.moveTabDown(at: index) }
                    }
                    .disabled(index == viewModel.tabOrder.count - 1)
                    Toggle("Show \(tab.title)", isOn: bindingForTabId(id))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                        .help(isEnabled ? "Hide this tab" : "Show this tab")
                }
                .rowCard()
            }
            
            HStack(spacing: 6) {
                Spacer()
                ChipButton(title: "Reset Order", icon: "arrow.counterclockwise") {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { viewModel.resetTabOrder() }
                }
                ChipButton(title: "Reset Shortcuts", icon: "arrow.counterclockwise") { viewModel.resetTabShortcutsToDefault() }
            }
        }
    }
    
    private func shortcutButton(for id: Int) -> some View {
        let isRecording = recordingShortcutTabId == id
        return Button(action: { recordingShortcutTabId = isRecording ? nil : id }) {
            Text(isRecording ? "Press key" : viewModel.tabShortcuts[id]?.displayString ?? "None")
                .font(DS.mono(10, .bold))
                .foregroundColor(isRecording ? DS.onAccent : DS.ink)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 7)
                .frame(height: 22)
                .background(isRecording ? DS.accent(.blue) : DS.color(.white.opacity(0.13), DS.paper))
                .cornerRadius(DS.size(6, 4))
                .dottedOutline(radius: 4, color: isRecording ? DS.ink : DS.border)
        }
        .buttonStyle(.plain)
        .help(isRecording ? "Press the new key combination, or click to cancel" : "Change shortcut")
    }
    
    // MARK: - About
    
    private var aboutPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                if let logo = appLogoImage {
                    Image(nsImage: logo)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 44, height: 44)
                        .cornerRadius(8)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mac ASC")
                        .font(DS.font(.headline.weight(.bold), DS.pixel(17, bold: true)))
                        .foregroundColor(DS.ink)
                    Text("Version 2.1.0")
                        .font(DS.mono(10))
                        .foregroundColor(DS.muted)
                }
                Spacer()
            }
            .panelCard()
            
            WideButton(title: "Update App via Homebrew", icon: "terminal.fill", isPrimary: false) { viewModel.runUpdateInTerminal() }
                .help("Launch Terminal to update Mac ASC via Homebrew")
            
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("Developer")
                VStack(alignment: .leading, spacing: 8) {
                    aboutRow("person.fill") { Text("Rian Islam Aornob").fontWeight(.semibold) }
                    aboutRow("globe") { Link("Portfolio Website", destination: URL(string: "https://portfolio-rian-islams-projects.vercel.app/")!).foregroundColor(DS.accent(.blue)).underline() }
                    aboutRow("envelope.fill") { Text(verbatim: "rianislam@duck.com").textSelection(.enabled) }
                    aboutRow("swift") { Text("Swift, SwiftUI, AppKit") }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .panelCard()
            }
            
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("Security & Privacy")
                VStack(alignment: .leading, spacing: 8) {
                    aboutRow("wifi.slash", tint: .green) { Text("100% Offline (No online footprint)") }
                    aboutRow("shield.fill", tint: .green) { Text("ATS Lock (OS rejects internet)") }
                    aboutRow("checkmark.seal.fill", tint: .green) { Text("Zero External Dependencies") }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .panelCard()
            }
            
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("Space Used")
                VStack(spacing: 7) {
                    sizeRow("App", viewModel.appBundleSize)
                    sizeRow("Settings and cache", viewModel.appGeneralSettingsSize)
                    sizeRow("Saved commands", viewModel.appCommandsSize)
                    sizeRow("Quick notes", viewModel.appNotesSize)
                    DSRule(glassOpacity: 0.3)
                    sizeRow("Total", viewModel.appBundleSize + viewModel.appSettingsSize, isTotal: true)
                }
                .panelCard()
            }
        }
    }
    
    private func aboutRow<Content: View>(_ icon: String, tint: Color = .blue, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(DS.mono(10))
                .foregroundColor(DS.accent(tint))
                .frame(width: 18)
            content()
                .font(DS.mono(11))
                .foregroundColor(DS.ink)
        }
    }
    
    private func sizeRow(_ title: String, _ size: Int64, isTotal: Bool = false) -> some View {
        HStack {
            Text(title)
                .foregroundColor(isTotal ? DS.ink : DS.muted)
            Spacer()
            Text(size.formattedStorageSize())
                .foregroundColor(isTotal ? DS.accent(.blue) : DS.ink)
        }
        .font(DS.mono(11, isTotal ? .bold : .regular))
    }
}
