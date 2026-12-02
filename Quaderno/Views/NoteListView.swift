import SwiftUI

/// Colonna centrale: le note della cartella selezionata, o i risultati della ricerca.
struct NoteListView: View {
    @Environment(VaultStore.self) private var vault
    @Binding var showAgenda: Bool

    var body: some View {
        @Bindable var vault = vault
        let notes = vault.visibleNotes

        List(selection: $vault.selectedNote) {
            ForEach(notes) { note in
                NoteRow(note: note)
                    .tag(note.id)
                    .contextMenu {
                        Button(role: .destructive) {
                            vault.delete(note)
                        } label: {
                            Label("Elimina", systemImage: "trash")
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) {
                            vault.delete(note)
                        } label: {
                            Label("Elimina", systemImage: "trash")
                        }
                    }
            }
        }
        .overlay {
            if notes.isEmpty {
                if vault.searchText.isEmpty {
                    ContentUnavailableView(
                        "Nessuna nota",
                        systemImage: "square.and.pencil",
                        description: Text("Crea la prima nota di questa cartella.")
                    )
                } else {
                    ContentUnavailableView.search(text: vault.searchText)
                }
            }
        }
        .navigationTitle(vault.currentTitle)
        .searchable(text: $vault.searchText, prompt: "Cerca nelle note")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    vault.createNote()
                } label: {
                    Label("Nuova nota", systemImage: "square.and.pencil")
                }
            }
            #if os(iOS)
            ToolbarItem(placement: .secondaryAction) {
                AgendaToggleButton(showAgenda: $showAgenda)
            }
            #endif
        }
    }
}

private struct NoteRow: View {
    let note: NoteItem

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(note.title)
                .font(.headline)
                .lineLimit(1)
            if !note.preview.isEmpty {
                Text(note.preview)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Text(note.modified, format: .relative(presentation: .named))
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}
