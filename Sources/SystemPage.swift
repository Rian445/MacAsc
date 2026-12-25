import SwiftUI

/// Switches for the Mac itself
struct SystemPage: View {
    @ObservedObject var system: SystemControls
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("System")
            
            SwitchCard("Hide menu bar icons", detail: "Hides the icons left of the divider", icon: "menubar.arrow.up.rectangle", tint: .blue,
                       isOn: Binding(get: { system.hidesIcons }, set: { system.setHidesIcons($0) })) {
                if system.hidesIcons {
                    iconOptions
                }
            }
            
            SwitchCard("Keep awake", detail: "The Mac and screen stay on", icon: "cup.and.saucer.fill", tint: .orange,
                       isOn: Binding(get: { system.keepsAwake }, set: { system.setKeepsAwake($0) })) {
                if system.keepsAwake {
                    note("Closing the lid still puts a MacBook to sleep.")
                }
            }
            
            SwitchCard("Show hidden files", detail: system.isRestartingFinder ? "Restarting Finder..." : "Finder restarts to show or hide them", icon: "eye.fill", tint: .purple,
                       isOn: Binding(get: { system.showsHiddenFiles }, set: { system.setShowsHiddenFiles($0) })) {
                if let error = system.hiddenFilesError {
                    note(error, isWarning: true)
                }
            }
            .disabled(system.isRestartingFinder)
            
            SwitchCard("Mute microphone", detail: system.unmutableMics.isEmpty ? "No app can hear you" : "Mutes every microphone it can", icon: system.isMicMuted ? "mic.slash.fill" : "mic.fill", tint: .red,
                       isOn: Binding(get: { system.isMicMuted }, set: { system.setMicMuted($0) })) {
                if !system.unmutableMics.isEmpty {
                    note("Can't be muted by the Mac: \(system.unmutableMics.joined(separator: ", ")). Apps could still use it.", isWarning: true)
                }
            }
        }
        .onAppear { system.refresh() }
    }
    
    @ViewBuilder
    private var iconOptions: some View {
        DSRule(glassOpacity: 0.12)
        SettingRow("Show divider", icon: "line.diagonal") {
            Toggle("Show divider", isOn: Binding(get: { system.showsDivider }, set: { system.setShowsDivider($0) }))
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.mini)
        }
        SettingRow("Hidden icons", icon: "ellipsis") {
            ChipButton(title: system.areIconsHidden ? "Show" : "Hide", icon: system.areIconsHidden ? "eye" : "eye.slash") { system.toggleIcons() }
        }
        if let error = system.iconsError {
            note(error.localizedDescription, isWarning: true)
            if case MenuBarHider.Failure.needsAccessibility = error {
                ChipButton(title: "Open System Settings", icon: "gearshape", isActive: true, tint: .orange) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
                }
            }
        } else {
            note(system.hiddenIconsNote ?? "Hold ⌘ and drag icons across the divider to choose which ones hide. Click the divider to show or hide them.")
        }
    }
    
    private func note(_ text: String, isWarning: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: isWarning ? "exclamationmark.triangle.fill" : "info.circle")
                .foregroundColor(isWarning ? DS.accent(.orange) : DS.muted)
            Text(text)
                .foregroundColor(isWarning ? DS.ink : DS.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(DS.mono(9.5))
    }
}

/// A card with a main switch, and more below it when needed
struct SwitchCard<Extra: View>: View {
    let title: String
    let detail: String
    let icon: String
    let tint: Color
    @Binding var isOn: Bool
    let extra: Extra
    
    init(_ title: String, detail: String, icon: String, tint: Color, isOn: Binding<Bool>, @ViewBuilder extra: () -> Extra) {
        self.title = title
        self.detail = detail
        self.icon = icon
        self.tint = tint
        _isOn = isOn
        self.extra = extra()
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                IconTile(icon: icon, tint: tint, isFilled: isOn)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(DS.mono(12, .semibold))
                        .foregroundColor(DS.ink)
                    Text(detail)
                        .font(DS.mono(9.5))
                        .foregroundColor(DS.muted)
                }
                .lineLimit(1)
                Spacer(minLength: 4)
                Toggle(title, isOn: $isOn)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.small)
            }
            extra
        }
        .rowCard(isHighlighted: isOn, tint: tint)
    }
}
