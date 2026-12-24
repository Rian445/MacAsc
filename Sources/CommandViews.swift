import SwiftUI

/// A saved command. Clicking it runs the command.
struct CommandRowView: View {
    let command: TerminalCommand
    let isRunning: Bool
    let isEditMode: Bool
    let isSortActive: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onRun: () -> Void
    let onStop: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onMove: (Int) -> Void
    
    private var isSilent: Bool { command.runSilent == true }
    
    var body: some View {
        HStack(spacing: 6) {
            HStack(spacing: 10) {
                IconTile(icon: isSilent ? "moon.fill" : "terminal.fill",
                         tint: isRunning ? .green : (isSilent ? .purple : .blue),
                         isFilled: isRunning)
                
                VStack(alignment: .leading, spacing: 3) {
                    Text(command.name)
                        .font(DS.mono(12, .semibold))
                        .foregroundColor(DS.ink)
                        .lineLimit(1)
                    
                    HStack(spacing: 5) {
                        if let tag = FolderTree.clean(command.tag) {
                            Badge(text: tag, icon: "tag.fill", tint: .blue)
                                .frame(maxWidth: 90, alignment: .leading)
                                .fixedSize()
                        }
                        Text(command.command)
                            .font(DS.font(.system(size: 9, design: .monospaced), DS.mono(9)))
                            .foregroundColor(DS.muted)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onRun)
            .accessibilityElement(children: .combine)
            .accessibilityValue(isRunning ? "Running" : "")
            .help(command.command + (isSilent ? "\n\nRuns silently in the background" : "\n\nRuns in Terminal"))
            
            if isSortActive {
                RowIconButton(icon: "chevron.up", help: "Move up") { onMove(-1) }
                    .disabled(!canMoveUp)
                RowIconButton(icon: "chevron.down", help: "Move down") { onMove(1) }
                    .disabled(!canMoveDown)
            }
            if isEditMode {
                RowIconButton(icon: "pencil", help: "Edit command", tint: .blue, action: onEdit)
                RowIconButton(icon: "trash", help: "Delete command", tint: .red, action: onDelete)
            }
            if isRunning {
                RowIconButton(icon: "stop.fill", help: "Stop this running command", tint: .orange, isFilled: true, action: onStop)
            } else if !isEditMode && !isSortActive {
                RowIconButton(icon: "play.fill", help: "Run command", tint: .green, action: onRun)
            }
        }
        .rowCard(isHighlighted: isRunning)
    }
}
