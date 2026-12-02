import SwiftUI

/// La nota aperta: titolo (= nome del file) e testo Markdown.
/// Salva da sola mezzo secondo dopo che smetti di scrivere.
struct NoteEditorView: View {
    let path: String

    @Environment(VaultStore.self) private var vault
    @Environment(\.scenePhase) private var scenePhase

    @State private var text = ""
    @State private var savedText = ""
    @State private var title = ""
    @State private var isLoaded = false
    @State private var saveTask: Task<Void, Never>?
    @FocusState private var isTitleFocused: Bool

    private var url: URL { URL(fileURLWithPath: path) }
    private var fileTitle: String { url.deletingPathExtension().lastPathComponent }

    var body: some View {
        Group {
            if isLoaded {
                VStack(spacing: 0) {
                    titleField
                    MarkdownEditor(text: $text)
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task { await load() }
        .onChange(of: text) { scheduleSave() }
        .onChange(of: isTitleFocused) { _, focused in
            if !focused { commitRename() }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: reloadIfChangedElsewhere()
            default: save()
            }
        }
        .onDisappear {
            saveTask?.cancel()
            save()
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var titleField: some View {
        TextField("Titolo", text: $title)
            .font(.system(size: EditorTheme.titleSize, weight: .bold))
            .textFieldStyle(.plain)
            .focused($isTitleFocused)
            .onSubmit { commitRename() }
            // +5 = margine interno che il campo di testo aggiunge da solo: così titolo e testo sono allineati.
            .padding(.horizontal, EditorTheme.sideMargin + 5)
            .padding(.top, EditorTheme.topMargin)
            .padding(.bottom, 4)
            .frame(maxWidth: EditorTheme.columnWidth)
            .frame(maxWidth: .infinity)
    }

    // MARK: - Caricamento e salvataggio

    private func load() async {
        let url = self.url
        title = fileTitle
        do {
            let content = try await Task.detached { try NoteIO.read(url) }.value
            text = content
            savedText = content
        } catch {
            vault.lastError = "Non riesco ad aprire la nota: \(error.localizedDescription)"
        }
        isLoaded = true
    }

    private func scheduleSave() {
        guard isLoaded, text != savedText else { return }
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            save()
        }
    }

    private func save() {
        guard isLoaded, text != savedText, vault.hasNote(path) else { return }
        do {
            try NoteIO.write(text, to: url)
            savedText = text
            vault.noteSaved(path: path, text: text)
        } catch {
            vault.lastError = "Salvataggio non riuscito: \(error.localizedDescription)"
        }
    }

    /// Se la nota è stata modificata su un altro dispositivo e qui non hai modifiche
    /// in sospeso, ricarica la versione nuova.
    private func reloadIfChangedElsewhere() {
        guard isLoaded, text == savedText else { return }
        let url = self.url
        Task {
            guard let disk = try? await Task.detached(operation: { try NoteIO.read(url) }).value else { return }
            if disk != savedText && text == savedText {
                text = disk
                savedText = disk
            }
        }
    }

    private func commitRename() {
        let wanted = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard wanted != fileTitle else { return }
        guard !wanted.isEmpty else {
            title = fileTitle
            return
        }
        save()
        if vault.rename(notePath: path, to: wanted) == nil {
            title = fileTitle
        }
    }
}
