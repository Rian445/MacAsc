import SwiftUI

extension DropdownView {
    
    // MARK: - Drives
    
    func internalStorageSection(for drive: DriveInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            driveSummary(drive, breakdown: viewModel.storageBreakdown)
            
            DSRule(glassOpacity: 0.15)
            
            Button(action: {
                viewModel.isMoleInstalled ? viewModel.runMole() : viewModel.downloadMole()
            }) {
                HStack(spacing: 8) {
                    Image(systemName: viewModel.isMoleInstalled ? "sparkles" : "arrow.down.circle")
                        .font(DS.mono(12, .semibold))
                        .foregroundColor(DS.accent(viewModel.isMoleInstalled ? .blue : .orange))
                    Text(viewModel.isMoleInstalled ? "Clean with Mole" : "Get Mole to clean your Mac")
                        .font(DS.mono(11, .semibold))
                        .foregroundColor(DS.ink)
                    Spacer()
                    Image(systemName: viewModel.isMoleInstalled ? "terminal" : "arrow.up.right")
                        .font(DS.mono(10))
                        .foregroundColor(DS.muted)
                }
                .inputBox()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(viewModel.isMoleInstalled ? "Launch Mole in Terminal to clean your system" : "Open Mole's GitHub page to download it")
        }
        .panelCard()
    }
    
    @ViewBuilder
    var externalStorageSection: some View {
        if !viewModel.externalDrives.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("External Storage", count: viewModel.externalDrives.count)
                ForEach(viewModel.externalDrives) { drive in
                    driveSummary(drive, breakdown: viewModel.driveBreakdowns[drive.path] ?? StorageBreakdown())
                        .panelCard()
                }
            }
        }
    }
    
    /// Name, usage bar and category sizes of a drive
    private func driveSummary(_ drive: DriveInfo, breakdown: StorageBreakdown) -> some View {
        let segments = calculateSegments(for: drive, breakdown: breakdown)
        
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                IconTile(icon: drive.isInternal ? "internaldrive.fill" : "externaldrive.fill", tint: drive.isInternal ? .blue : .green)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(drive.name)
                        .font(DS.mono(12, .semibold))
                        .foregroundColor(DS.ink)
                        .lineLimit(1)
                    Text("\(drive.formattedUsed) of \(drive.formattedTotal) used")
                        .font(DS.mono(10))
                        .foregroundColor(DS.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(drive.formattedFree)
                        .font(DS.mono(12, .bold))
                        .foregroundColor(DS.ink)
                    Text("free")
                        .font(DS.mono(10))
                        .foregroundColor(DS.muted)
                }
                .fixedSize()
                
                if !drive.isInternal {
                    RowIconButton(icon: "eject.fill", help: "Eject \(drive.name)", tint: .red) {
                        viewModel.eject(drive: drive)
                    }
                }
            }
            
            StackedProgressBar(segments: segments)
            
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 6) {
                ForEach(segments.filter { $0.name != "Free Space" && (drive.isInternal || $0.size > 0) }) { segment in
                    HStack(spacing: 5) {
                        Circle()
                            .fill(segment.color)
                            .frame(width: 7, height: 7)
                        Text(segment.name)
                            .font(DS.mono(10))
                            .foregroundColor(DS.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 2)
                        Text(segment.formattedSize)
                            .font(DS.mono(10, .semibold))
                            .foregroundColor(DS.ink)
                            .fixedSize()
                    }
                }
            }
        }
    }
    
    private func calculateSegments(for drive: DriveInfo, breakdown: StorageBreakdown) -> [ProgressSegment] {
        let categorized = breakdown.appsSize + breakdown.developerSize + breakdown.documentsSize + breakdown.mediaSize
        
        func segment(_ name: String, _ size: Int64, _ glass: Color, _ dotted: Color) -> ProgressSegment {
            let fraction = drive.totalSpace > 0 ? Double(size) / Double(drive.totalSpace) : 0
            return ProgressSegment(name: name, value: fraction, color: DS.color(glass, dotted), size: size)
        }
        return [
            segment("Applications", breakdown.appsSize, .blue, DS.ink),
            segment("Developer", breakdown.developerSize, .purple, DS.ink.opacity(0.68)),
            segment("Documents", breakdown.documentsSize, .orange, DS.ink.opacity(0.44)),
            segment("Media", breakdown.mediaSize, .teal, DS.ink.opacity(0.24)),
            // Whatever is used but not categorized
            segment("System/Other", max(0, drive.usedSpace - categorized), .gray, DS.inkMuted.opacity(0.45)),
            segment("Free Space", drive.freeSpace, .secondary.opacity(0.15), DS.border)
        ]
    }
    
    // MARK: - Pinned Folders
    
    var pinnedFoldersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Pinned Folders", count: viewModel.pinnedFolders.isEmpty ? nil : viewModel.pinnedFolders.count) {
                ChipButton(title: "Pin Folder", icon: "plus") { viewModel.addPinnedFolder() }
                    .help("Choose a folder to track its size")
            }
            
            if viewModel.pinnedFolders.isEmpty {
                EmptyState(icon: "pin", title: "Nothing pinned", message: "Pin a folder to keep an eye on its size.")
            }
            ForEach(viewModel.pinnedFolders) { folder in
                HStack(spacing: 8) {
                    HStack(spacing: 10) {
                        FileIconView(path: folder.path, fallbackSystemName: "folder.fill")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(folder.name)
                                .font(DS.mono(12, .semibold))
                                .foregroundColor(DS.ink)
                                .lineLimit(1)
                            Text(folder.truncatedPath)
                                .font(DS.mono(9))
                                .foregroundColor(DS.muted)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer(minLength: 4)
                        Text(folder.formattedSize)
                            .font(DS.mono(11, .semibold))
                            .foregroundColor(DS.ink)
                            .fixedSize()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { viewModel.openFolder(path: folder.path) }
                    .help("Open in Finder")
                    
                    RowIconButton(icon: "pin.slash", help: "Unpin folder", tint: .red) {
                        viewModel.removePinnedFolder(id: folder.id)
                    }
                }
                .rowCard()
            }
        }
    }
    
    // MARK: - Antigravity Quota
    
    var diskInsightAgyUsageSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Antigravity Quota") {
                if let last = viewModel.agyUsageLastFetched {
                    Text(formatDate(last))
                        .font(DS.mono(9))
                        .foregroundColor(DS.muted)
                        .help("Last updated")
                }
                RowIconButton(icon: viewModel.isFetchingAgyUsage ? "hourglass" : "arrow.clockwise", help: "Refresh quota only") {
                    viewModel.fetchAgyUsage()
                }
                .disabled(viewModel.isFetchingAgyUsage)
            }
            
            if viewModel.agyUsageGroups.isEmpty && viewModel.agyUsageQuotas.isEmpty {
                EmptyState(icon: "gauge", title: "No quota yet", message: viewModel.agyUsageError ?? "Click the refresh button to check it.")
            } else if !viewModel.agyUsageGroups.isEmpty {
                ForEach(viewModel.agyUsageGroups) { group in
                    let isGemini = group.name.lowercased().contains("gemini")
                    let name = isGemini ? "Gemini" : (group.name.lowercased().contains("claude") ? "Claude + GPT" : group.name)
                    quotaRow(name: name, icon: isGemini ? "sparkles" : "cpu.fill", tint: isGemini ? .blue : .purple, quotas: group.quotas)
                        .help(group.description.isEmpty ? group.name : group.description)
                }
            } else {
                ForEach(viewModel.agyUsageQuotas) { quota in
                    quotaRow(name: quota.category, icon: "cpu.fill", tint: .purple, quotas: [quota])
                }
            }
        }
    }
    
    private func quotaRow(name: String, icon: String, tint: Color, quotas: [AgyUsageQuota]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(DS.mono(10))
                    .foregroundColor(DS.accent(tint))
                Text(name)
                    .font(DS.mono(11, .semibold))
                    .foregroundColor(DS.ink)
                    .lineLimit(1)
            }
            HStack(alignment: .top, spacing: 14) {
                ForEach(quotas) { quotaGauge($0) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .rowCard()
    }
    
    private func quotaGauge(_ quota: AgyUsageQuota) -> some View {
        let label = quota.limitType.contains("Weekly") ? "Weekly"
            : (quota.limitType.contains("Five") || quota.limitType.contains("5") ? "5 hour" : quota.limitType)
        let isAvailable = quota.refreshString == "Quota available"
        let color = DS.color(quota.fraction >= 0.5 ? .green : (quota.fraction >= 0.2 ? .orange : .red), DS.ink)
        
        return HStack(spacing: 8) {
            CircularQuotaRing(fraction: quota.fraction, color: color, size: 22, lineWidth: 3.5)
                .padding(2)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(quota.percentageString)
                        .font(DS.font(.system(size: 11, weight: .bold, design: .monospaced), DS.mono(11, .bold)))
                        .foregroundColor(color)
                    Text(label)
                        .font(DS.mono(9))
                        .foregroundColor(DS.muted)
                }
                .lineLimit(1)
                Text(isAvailable ? "Available" : quota.refreshString.replacingOccurrences(of: "Refreshes in", with: "Resets in"))
                    .font(DS.mono(9))
                    .foregroundColor(DS.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .help("\(quota.limitType): \(quota.percentageString)\nStatus: \(quota.refreshString)")
    }
    
    // MARK: - Apps & Files
    
    var breakdownSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                TabButton(title: "Top Apps", isSelected: selectedTab == 0) { selectedTab = 0 }
                TabButton(title: "Largest Files", isSelected: selectedTab == 1) { selectedTab = 1 }
            }
            .padding(.bottom, 2)
            
            if selectedTab == 0 {
                appList
            } else if viewModel.storageBreakdown.topFiles.isEmpty {
                listPlaceholder("No large files found.")
            } else {
                ForEach(viewModel.storageBreakdown.topFiles) { file in
                    FinderRow(name: file.name, detail: file.truncatedPath, size: file.formattedSize, path: file.path, icon: "doc")
                }
            }
        }
        .panelCard()
    }
    
    @ViewBuilder
    private var appList: some View {
        if viewModel.appItems.isEmpty {
            listPlaceholder("No applications found.")
        } else {
            ForEach(showAllApps ? viewModel.appItems : Array(viewModel.appItems.prefix(5))) { app in
                FinderRow(name: app.name, size: app.formattedSize, path: app.path, icon: "app.gift")
            }
            if viewModel.appItems.count > 5 {
                let hidden = viewModel.appItems.dropFirst(5)
                let hiddenSize = hidden.reduce(0) { $0 + $1.size }.formattedStorageSize()
                WideButton(title: showAllApps ? "Show Less" : "Show \(hidden.count) More (\(hiddenSize))", isPrimary: false) {
                    withAnimation { showAllApps.toggle() }
                }
                .padding(.top, 2)
            }
        }
    }
    
    @ViewBuilder
    private func listPlaceholder(_ emptyText: String) -> some View {
        HStack(spacing: 8) {
            if viewModel.isScanning {
                ProgressView()
                    .controlSize(.small)
            }
            Text(viewModel.isScanning ? "Analyzing files..." : emptyText)
                .font(DS.mono(11))
                .foregroundColor(DS.muted)
        }
        .frame(height: 100)
    }
}

/// An app or file that can be revealed in Finder
struct FinderRow: View {
    let name: String
    var detail: String? = nil
    let size: String
    let path: String
    let icon: String
    
    @State private var isHovered = false
    
    var body: some View {
        HStack(spacing: 10) {
            FileIconView(path: path, fallbackSystemName: icon)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(DS.mono(12, .medium))
                    .foregroundColor(DS.ink)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let detail {
                    Text(detail)
                        .font(DS.mono(9))
                        .foregroundColor(DS.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 4)
            Text(size)
                .font(DS.mono(11, .semibold))
                .foregroundColor(DS.muted)
                .fixedSize()
            Image(systemName: "arrow.up.forward.app")
                .font(DS.mono(10))
                .foregroundColor(isHovered ? DS.accent(.blue) : DS.muted)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        .background(isHovered ? DS.color(.white.opacity(0.08), DS.paper) : Color.clear)
        .cornerRadius(6)
        .contentShape(Rectangle())
        .onTapGesture {
            guard !path.isEmpty else { return }
            NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: "")
        }
        .onHover { isHovered = $0 }
        .help("Reveal in Finder")
        .accessibilityAddTraits(.isButton)
    }
}
