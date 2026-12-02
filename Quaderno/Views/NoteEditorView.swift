import SwiftUI

/// La nota aperta: solo testo Markdown, nessun titolo obbligatorio.
/// Salva da sola mezzo secondo dopo che smetti di scrivere.
struct NoteEditorView: View {
    let path: String
    /// Vero per la nota giornaliera: il file viene creato solo quando inizi a scrivere.
    var createsFileOnFirstSave = false

    @Environment(VaultStore.self) private var vault
    @Environment(\.scenePhase) private var scenePhase

    @State private var text = ""
    @State private var savedText = ""
    @State private var isLoaded = false
    @State private var saveTask: Task<Void, Never>?

    private var url: URL { URL(fileURLWithPath: path) }

    var body: some View {
        Group {
            if isLoaded {
                MarkdownEditor(text: $text)
                    .padding(.top, EditorTheme.topMargin)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task { await load() }
        .onChange(of: text) { scheduleSave() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: reloadIfChangedElsewhere()
            default: save()
            }
        }
        .onDisappear {
            saveTask?.cancel()
            save()
            vault.syncFileNameWithHeading(path: path, text: savedText)
        }
    }

    // MARK: - Caricamento e salvataggio

    private func load() async {
        let url = self.url
        if createsFileOnFirstSave && !FileManager.default.fileExists(atPath: url.path) {
            isLoaded = true
            return
        }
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
        guard isLoaded, text != savedText else { return }
        guard createsFileOnFirstSave || vault.hasNote(path) else { return }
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
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        Task {
            guard let disk = try? await Task.detached(operation: { try NoteIO.read(url) }).value else { return }
            if disk != savedText && text == savedText {
                text = disk
                savedText = disk
            }
        }
    }
}
