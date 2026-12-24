import SwiftUI

extension DropdownView {
    
    var quickNotesSection: some View {
        Group {
            if editingNote != nil || isCreatingFullNote {
                fullWindowNoteView
            } else {
                quickNotesListView
            }
        }
    }
    
    // MARK: - Note List
    
    private var quickNotesListView: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Saved Notes", count: viewModel.quickNotes.isEmpty ? nil : viewModel.quickNotes.count) {
                ChipButton(title: "New Note", icon: "plus", isActive: true) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        closeNote()
                        isCreatingFullNote = true
                        isNoteEditingMode = true
                    }
                }
            }
            
            if viewModel.quickNotes.isEmpty {
                EmptyState(icon: "note.text", title: "No notes yet", message: "Click New Note to write your first one.")
            } else {
                noteSearchField
                noteToolbar
                noteResults
            }
        }
    }
    
    private var noteSearchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(DS.mono(10))
                .foregroundColor(DS.muted)
            TextField("Search titles, text and folders", text: $noteSearchQuery)
                .textFieldStyle(.plain)
                .font(DS.mono(11))
            if !noteSearchQuery.isEmpty {
                Button(action: { noteSearchQuery = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(DS.mono(10))
                        .foregroundColor(DS.muted)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
        }
        .inputBox()
    }
    
    private var noteToolbar: some View {
        let folderPaths = viewModel.folderTree(in: .notes).flatMap(\.allPaths)
        let areAllCollapsed = !folderPaths.isEmpty && folderPaths.allSatisfy { collapsedNotesFolders.contains($0) }
        
        return HStack(spacing: 6) {
            if !folderPaths.isEmpty {
                ChipButton(title: areAllCollapsed ? "Expand" : "Collapse", icon: areAllCollapsed ? "chevron.down" : "chevron.up") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        collapsedNotesFolders = areAllCollapsed ? [] : Set(folderPaths)
                    }
                }
                .help(areAllCollapsed ? "Expand all folders" : "Collapse all folders")
            }
            ChipButton(title: isNotesListEditMode ? "Done" : "Edit", icon: isNotesListEditMode ? "checkmark" : "pencil", isActive: isNotesListEditMode) {
                withAnimation(.easeInOut(duration: 0.2)) { isNotesListEditMode.toggle() }
            }
            .help(isNotesListEditMode ? "Finish editing notes" : "Edit saved notes")
            ChipButton(title: isNoteSortActive ? "Done" : "Sort", icon: isNoteSortActive ? "checkmark" : "arrow.up.arrow.down", isActive: isNoteSortActive) {
                withAnimation(.easeInOut(duration: 0.2)) { isNoteSortActive.toggle() }
            }
            .help(isNoteSortActive ? "Finish sorting" : "Reorder notes and folders")
        }
    }
    
    @ViewBuilder
    private var noteResults: some View {
        let notes = noteSearchQuery.isEmpty ? viewModel.quickNotes : viewModel.quickNotes.filter {
            $0.title.localizedCaseInsensitiveContains(noteSearchQuery) ||
            $0.content.localizedCaseInsensitiveContains(noteSearchQuery) ||
            ($0.folder?.localizedCaseInsensitiveContains(noteSearchQuery) ?? false)
        }
        
        if notes.isEmpty {
            EmptyState(icon: "magnifyingglass", title: "No matches", message: "No note contains \"\(noteSearchQuery)\".")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(notes.filter { ($0.folder ?? "").isEmpty }) { noteRow(for: $0) }
                
                // Built from the matching notes, so a search also hides folders without a match
                ForEach(FolderTree.build(from: notes, order: viewModel.quickNoteFolderOrder)) { rootNode in
                    FolderNodeView(
                        viewModel: viewModel,
                        section: .notes,
                        items: notes,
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
    
    private func noteRow(for note: QuickNote) -> some View {
        let siblings = viewModel.quickNotes.filter { $0.folder == note.folder }
        // Only look at the start, since notes can be several megabytes long
        let preview = note.content.prefix(120).split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        
        return HStack(spacing: 6) {
            HStack(spacing: 10) {
                IconTile(icon: "doc.text.fill", tint: .orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text(note.title)
                        .font(DS.mono(12, .semibold))
                        .foregroundColor(DS.ink)
                        .lineLimit(1)
                    Text("\(note.dateCreated.formatted(date: .abbreviated, time: .omitted))  \(preview)")
                        .font(DS.mono(9))
                        .foregroundColor(DS.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { openNote(note, editing: false) }
            .accessibilityAddTraits(.isButton)
            .help("Open note")
            
            if isNoteSortActive {
                RowIconButton(icon: "chevron.up", help: "Move up") { moveNote(note, by: -1) }
                    .disabled(siblings.first?.id == note.id)
                RowIconButton(icon: "chevron.down", help: "Move down") { moveNote(note, by: 1) }
                    .disabled(siblings.last?.id == note.id)
            }
            if isNotesListEditMode {
                RowIconButton(icon: "pencil", help: "Edit note", tint: .blue) { openNote(note, editing: true) }
                RowIconButton(icon: "trash", help: "Delete note", tint: .red) { confirmDelete(note) }
            }
            if !isNoteSortActive && !isNotesListEditMode {
                copyButton(for: note, text: note.content)
            }
        }
        .rowCard()
    }
    
    private func copyButton(for note: QuickNote, text: String) -> some View {
        let isCopied = copiedNoteId == note.id
        return RowIconButton(icon: isCopied ? "checkmark" : "doc.on.doc", help: isCopied ? "Copied" : "Copy note text", tint: isCopied ? .green : .blue, isFilled: isCopied) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            withAnimation { copiedNoteId = note.id }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                withAnimation {
                    if copiedNoteId == note.id { copiedNoteId = nil }
                }
            }
        }
    }
    
    // MARK: - Actions
    
    private func openNote(_ note: QuickNote, editing: Bool) {
        editingNote = note
        newNoteTitle = note.title
        newNoteContent = note.content
        newNoteFolder = note.folder ?? ""
        isCreatingFullNote = false
        isNoteEditingMode = editing
    }
    
    private func closeNote() {
        editingNote = nil
        isCreatingFullNote = false
        isNoteEditingMode = false
        newNoteTitle = ""
        newNoteContent = ""
        newNoteFolder = ""
    }
    
    private func confirmDelete(_ note: QuickNote) {
        noteToDelete = note
        showNoteDeleteConfirmation = true
    }
    
    private func moveNote(_ note: QuickNote, by offset: Int) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            viewModel.moveItem(id: note.id, by: offset, in: .notes)
        }
    }
    
    // MARK: - Open Note
    
    private var fullWindowNoteView: some View {
        let isEditing = isCreatingFullNote || isNoteEditingMode
        
        return VStack(alignment: .leading, spacing: 8) {
            noteTopBar(isEditing: isEditing)
            
            if isEditing {
                TextField("Title", text: $newNoteTitle)
                    .font(DS.mono(12, .semibold))
                    .inputField()
                
                HStack(spacing: 6) {
                    TextField("Folder (optional, e.g. Work/Projects)", text: $newNoteFolder)
                        .font(DS.mono(11))
                        .inputField()
                    
                    let folders = FolderTree.menuEntries(viewModel.folderTree(in: .notes))
                    if !folders.isEmpty {
                        FolderMenu(folders: folders, selection: $newNoteFolder)
                    }
                }
            }
            
            ZStack(alignment: .topLeading) {
                if isEditing {
                    TextEditor(text: $newNoteContent)
                        .font(DS.mono(12))
                        .foregroundColor(DS.ink)
                        .scrollContentBackground(.hidden)
                        .padding(4)
                } else {
                    // Native text view: opens and scrolls huge notes smoothly
                    ReadOnlyNoteTextView(text: newNoteContent)
                        .padding(4)
                }
                if newNoteContent.isEmpty {
                    Text(isEditing ? "Write your note here..." : "This note is empty.")
                        .font(DS.mono(12))
                        .foregroundColor(DS.muted)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DS.color(Color.white.opacity(0.05), DS.paper))
            .cornerRadius(DS.radius)
            .overlay(
                RoundedRectangle(cornerRadius: DS.radius)
                    .strokeBorder(DS.color(Color.white.opacity(0.08), DS.border), lineWidth: DS.borderWidth)
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .panelCard()
    }
    
    private func noteTopBar(isEditing: Bool) -> some View {
        let canSave = !newNoteTitle.isEmpty && !newNoteContent.isEmpty
        
        return HStack(spacing: 6) {
            RowIconButton(icon: "chevron.left", help: "Back to notes") {
                withAnimation(.easeInOut(duration: 0.2)) { closeNote() }
            }
            
            VStack(alignment: .leading, spacing: 1) {
                Text(isCreatingFullNote ? "New Note" : (isEditing ? "Edit Note" : newNoteTitle))
                    .font(DS.mono(13, .bold))
                    .foregroundColor(DS.ink)
                    .lineLimit(1)
                if !isEditing && !newNoteFolder.isEmpty {
                    Label(newNoteFolder, systemImage: "folder.fill")
                        .font(DS.mono(9))
                        .foregroundColor(DS.accent(.orange.opacity(0.9)))
                        .lineLimit(1)
                }
            }
            .help(isEditing ? "" : newNoteTitle)
            
            Spacer(minLength: 4)
            
            if let note = editingNote {
                copyButton(for: note, text: newNoteContent)
                RowIconButton(icon: "trash", help: "Delete note", tint: .red) { confirmDelete(note) }
                if isEditing {
                    ChipButton(title: "Save", icon: "checkmark", isActive: canSave) {
                        viewModel.updateQuickNote(id: note.id, title: newNoteTitle, content: newNoteContent, folder: newNoteFolder)
                        withAnimation(.easeInOut(duration: 0.2)) { isNoteEditingMode = false }
                    }
                    .disabled(!canSave)
                } else {
                    RowIconButton(icon: "pencil", help: "Edit note", tint: .blue, isFilled: true) {
                        withAnimation(.easeInOut(duration: 0.2)) { isNoteEditingMode = true }
                    }
                }
            } else {
                ChipButton(title: "Create", icon: "plus", isActive: canSave) {
                    viewModel.addQuickNote(title: newNoteTitle, content: newNoteContent, folder: newNoteFolder)
                    withAnimation(.easeInOut(duration: 0.2)) { closeNote() }
                }
                .disabled(!canSave)
            }
        }
    }
}

/// Menu that fills in an existing folder's path
struct FolderMenu: View {
    let folders: [(path: String, label: String)]
    @Binding var selection: String
    
    var body: some View {
        Menu {
            ForEach(folders, id: \.path) { folder in
                Button(folder.label) { selection = folder.path }
            }
        } label: {
            Image(systemName: "folder")
                .font(DS.mono(11))
        }
        .menuStyle(.borderlessButton)
        .foregroundColor(DS.ink)
        .frame(width: 40)
        .help("Choose from existing folders")
    }
}
