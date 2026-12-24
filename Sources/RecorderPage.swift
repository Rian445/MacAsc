import SwiftUI

extension DropdownView {
    
    var screenRecorderSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            recorderControls
            
            if let error = viewModel.recordingError {
                recordingErrorCard(error)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("Preferences")
                recorderPreferences
                    .disabled(viewModel.recordingPhase != .idle)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("Recent Recordings", count: viewModel.recentRecordings.isEmpty ? nil : viewModel.recentRecordings.count)
                if viewModel.recentRecordings.isEmpty {
                    EmptyState(icon: "video.slash", title: "No recordings yet", message: "Your latest recordings will appear here.")
                }
                ForEach(viewModel.recentRecordings, id: \.self) { recordingRow($0) }
            }
        }
    }
    
    private var recorderControls: some View {
        let isRecording = viewModel.isRecording, isPaused = viewModel.isRecordingPaused
        let area = viewModel.screenRecordCaptureMode == "selected" ? "Selection" : "Full screen"
        let status: String = {
            switch viewModel.recordingPhase {
            case .idle: return "Ready to record"
            case .starting: return "Starting..."
            case .recording: return isPaused ? "Paused" : "Recording"
            case .saving: return "Saving..."
            }
        }()
        
        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                IconTile(icon: isPaused ? "pause.fill" : "record.circle", tint: isRecording ? .red : .blue, isFilled: isRecording)
                VStack(alignment: .leading, spacing: 2) {
                    Text(status)
                        .font(DS.mono(12, .semibold))
                        .foregroundColor(DS.ink)
                    Text("\(area), \(viewModel.screenRecordFps) FPS, \(viewModel.screenRecordQuality.capitalized)")
                        .font(DS.mono(10))
                        .foregroundColor(DS.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if isRecording {
                    Text(formatDuration(viewModel.recordingDuration))
                        .font(DS.font(.system(size: 15, weight: .bold, design: .monospaced), DS.mono(15, .bold)))
                        .foregroundColor(DS.accent(.red))
                }
            }
            
            if isRecording {
                HStack(spacing: 8) {
                    WideButton(title: isPaused ? "Resume" : "Pause", icon: isPaused ? "play.fill" : "pause.fill", isPrimary: false) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            isPaused ? viewModel.resumeScreenRecording() : viewModel.pauseScreenRecording()
                        }
                    }
                    WideButton(title: "Stop", icon: "stop.fill", tint: .red) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { viewModel.stopScreenRecording() }
                    }
                }
                .disabled(viewModel.recordingPhase == .saving)
            } else {
                WideButton(title: "Start Recording", icon: "record.circle") {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { viewModel.startScreenRecording() }
                }
                .disabled(viewModel.recordingPhase != .idle)
            }
        }
        .panelCard()
    }
    
    private func recordingErrorCard(_ error: Error) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(DS.mono(11))
                .foregroundColor(DS.accent(.orange))
            Text(error.localizedDescription)
                .font(DS.mono(10, .medium))
                .foregroundColor(DS.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if let url = (error as? RecordingError)?.settingsURL {
                ChipButton(title: "Open", icon: "gearshape", isActive: true, tint: .orange) { NSWorkspace.shared.open(url) }
                    .help("Open System Settings")
            }
            RowIconButton(icon: "xmark", help: "Dismiss") { viewModel.recordingError = nil }
        }
        .rowCard(isHighlighted: true, tint: .orange)
    }
    
    private var recorderPreferences: some View {
        VStack(spacing: 8) {
            SettingRow("Resolution", icon: "aspectratio") {
                Picker("Resolution", selection: Binding(get: { viewModel.screenRecordResolution }, set: { viewModel.setScreenRecordResolution($0) })) {
                    Text("Native").tag("native")
                    Text("1080p").tag("1080p")
                    Text("720p").tag("720p")
                }
                .compactSegments()
            }
            DSRule(glassOpacity: 0.08)
            
            SettingRow("Area", icon: "rectangle.dashed") {
                Picker("Area", selection: Binding(get: { viewModel.screenRecordCaptureMode }, set: { viewModel.setScreenRecordCaptureMode($0) })) {
                    Text("Full Screen").tag("fullscreen")
                    Text("Selection").tag("selected")
                }
                .compactSegments()
            }
            DSRule(glassOpacity: 0.08)
            
            SettingRow("Frame rate", icon: "speedometer") {
                Picker("Frame rate", selection: Binding(get: { viewModel.screenRecordFps }, set: { viewModel.setScreenRecordFps($0) })) {
                    Text("30 FPS").tag(30)
                    Text("60 FPS").tag(60)
                }
                .compactSegments()
            }
            DSRule(glassOpacity: 0.08)
            
            VStack(alignment: .leading, spacing: 2) {
                SettingRow("Quality", icon: "slider.horizontal.3") {
                    Picker("Quality", selection: Binding(get: { viewModel.screenRecordQuality }, set: { viewModel.setScreenRecordQuality($0) })) {
                        Text("Low").tag("low")
                        Text("Medium").tag("medium")
                        Text("Balanced").tag("balanced")
                        Text("High").tag("high")
                        Text("Ultra").tag("ultra")
                    }
                    .compactMenu()
                }
                Text(qualityDescription)
                    .font(DS.mono(9))
                    .foregroundColor(DS.muted)
                    .padding(.leading, 26)
            }
            DSRule(glassOpacity: 0.08)
            
            SettingRow("Microphone", icon: viewModel.screenRecordMicEnabled ? "mic.fill" : "mic.slash.fill") {
                Toggle("Microphone", isOn: Binding(get: { viewModel.screenRecordMicEnabled }, set: { _ in viewModel.toggleScreenRecordMic() }))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.mini)
            }
            DSRule(glassOpacity: 0.08)
            
            HStack(spacing: 8) {
                Image(systemName: "folder.fill")
                    .font(DS.mono(11))
                    .foregroundColor(DS.accent(.yellow.opacity(0.85)))
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Save to")
                        .font(DS.mono(11, .medium))
                        .foregroundColor(DS.ink)
                    Text(NSString(string: viewModel.screenRecordSavePath).abbreviatingWithTildeInPath)
                        .font(DS.mono(9))
                        .foregroundColor(DS.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 4)
                ChipButton(title: "Browse", icon: "folder") { viewModel.selectScreenRecordSavePath() }
                    .help("Choose where recordings are saved")
            }
        }
        .panelCard()
    }
    
    private var qualityDescription: String {
        switch viewModel.screenRecordQuality {
        case "low": return "Smallest files, softer picture"
        case "medium": return "Small files, clear picture"
        case "high": return "Very sharp, larger files"
        case "ultra": return "Sharpest picture, largest files"
        default: return "Looks like High, with smaller files"
        }
    }
    
    private func recordingRow(_ url: URL) -> some View {
        let progress = viewModel.compression.flatMap { $0.url == url ? $0.progress : nil }
        
        return HStack(spacing: 6) {
            HStack(spacing: 10) {
                IconTile(icon: "video.fill", tint: .red)
                VStack(alignment: .leading, spacing: 3) {
                    Text(url.lastPathComponent)
                        .font(DS.mono(10.5, .medium))
                        .foregroundColor(DS.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let progress {
                        Text("Compressing to 1080p, \(Int(progress * 100))%")
                            .font(DS.mono(9, .semibold))
                            .foregroundColor(DS.accent(.blue))
                    } else if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                        Text(Int64(size).formattedStorageSize())
                            .font(DS.mono(9))
                            .foregroundColor(DS.muted)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { NSWorkspace.shared.open(url) }
            .help("Play \(url.lastPathComponent)")
            
            if progress != nil {
                RowIconButton(icon: "xmark", help: "Stop compressing", tint: .red) { viewModel.cancelCompression() }
            } else if viewModel.compressibleRecordings.contains(url) {
                RowIconButton(icon: "arrow.down.right.and.arrow.up.left", help: "Compress to a small 1080p copy", tint: .blue) {
                    viewModel.compressRecording(url)
                }
                .disabled(viewModel.compression != nil)
            }
            RowIconButton(icon: "folder", help: "Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            RowIconButton(icon: "play.fill", help: "Play recording", tint: .green) {
                NSWorkspace.shared.open(url)
            }
        }
        .rowCard()
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let seconds = Int(duration)
        return String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60)
    }
}

extension View {
    /// Small segmented picker as wide as its options, so it lines up with the row's edge
    func compactSegments() -> some View {
        pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
    }
}
