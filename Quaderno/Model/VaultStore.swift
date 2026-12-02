import Foundation
import Observation

enum SidebarItem: Hashable {
    case allNotes
    case folder(String)
}

/// Il "cervello" dell'app: sa quale cartella hai scelto, quali note ci sono,
/// cosa è selezionato. Le note restano semplici file: qui c'è solo una copia in memoria
/// per mostrarle e cercarle velocemente.
@MainActor
@Observable
final class VaultStore {
    private(set) var rootURL: URL?
    private(set) var folders: [FolderNode] = []
    private(set) var notes: [NoteItem] = []
    private(set) var isScanning = false

    var sidebarSelection: SidebarItem? = .allNotes
    var selectedNote: String?
    var searchText = ""
    var lastError: String?

    @ObservationIgnored private var contents: [String: String] = [:]
    @ObservationIgnored private var securityScopedURL: URL?

    private static let bookmarkKey = "vaultBookmark"
    #if os(macOS)
    private static let bookmarkCreationOptions: URL.BookmarkCreationOptions = [.withSecurityScope]
    private static let bookmarkResolutionOptions: URL.BookmarkResolutionOptions = [.withSecurityScope]
    #else
    private static let bookmarkCreationOptions: URL.BookmarkCreationOptions = []
    private static let bookmarkResolutionOptions: URL.BookmarkResolutionOptions = []
    #endif

    init() {
        restoreBookmark()
    }

    // MARK: - Informazioni per l'interfaccia

    var rootName: String { rootURL?.lastPathComponent ?? "Quaderno" }
    var rootPath: String? { rootURL?.path }

    var currentTitle: String {
        if !searchText.isEmpty { return "Ricerca" }
        switch sidebarSelection {
        case .folder(let path):
            return path == rootPath ? rootName : URL(fileURLWithPath: path).lastPathComponent
        default:
            return "Tutte le note"
        }
    }

    /// Le note da mostrare nell'elenco, in base a cartella selezionata e ricerca.
    var visibleNotes: [NoteItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let list: [NoteItem]
        if !query.isEmpty {
            list = notes.filter { note in
                note.title.localizedCaseInsensitiveContains(query)
                    || (contents[note.id]?.localizedCaseInsensitiveContains(query) ?? false)
            }
        } else if case .folder(let path) = sidebarSelection {
            list = notes.filter { $0.folderPath == path }
        } else {
            list = notes
        }
        return list.sorted { $0.modified > $1.modified }
    }

    func hasNote(_ path: String) -> Bool {
        notes.contains { $0.id == path }
    }

    /// Dove creare una nuova nota o cartella.
    private var targetFolder: URL? {
        if case .folder(let path) = sidebarSelection {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        return rootURL
    }

    // MARK: - Scelta della cartella

    func openFolder(_ url: URL) {
        let accessing = url.startAccessingSecurityScopedResource()
        do {
            let data = try url.bookmarkData(options: Self.bookmarkCreationOptions,
                                            includingResourceValuesForKeys: nil,
                                            relativeTo: nil)
            UserDefaults.standard.set(data, forKey: Self.bookmarkKey)
        } catch {
            lastError = "Non riesco a ricordare questa cartella: \(error.localizedDescription)"
        }
        setRoot(url, accessing: accessing)
    }

    func closeFolder() {
        securityScopedURL?.stopAccessingSecurityScopedResource()
        securityScopedURL = nil
        UserDefaults.standard.removeObject(forKey: Self.bookmarkKey)
        rootURL = nil
        folders = []
        notes = []
        contents = [:]
        selectedNote = nil
    }

    private func restoreBookmark() {
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) else { return }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: data,
                                 options: Self.bookmarkResolutionOptions,
                                 relativeTo: nil,
                                 bookmarkDataIsStale: &isStale) else {
            UserDefaults.standard.removeObject(forKey: Self.bookmarkKey)
            return
        }
        let accessing = url.startAccessingSecurityScopedResource()
        if isStale, let fresh = try? url.bookmarkData(options: Self.bookmarkCreationOptions,
                                                      includingResourceValuesForKeys: nil,
                                                      relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: Self.bookmarkKey)
        }
        setRoot(url, accessing: accessing)
    }

    private func setRoot(_ url: URL, accessing: Bool) {
        securityScopedURL?.stopAccessingSecurityScopedResource()
        securityScopedURL = accessing ? url : nil
        rootURL = URL(fileURLWithPath: url.standardizedFileURL.path, isDirectory: true)
        sidebarSelection = .allNotes
        selectedNote = nil
        searchText = ""
        Task { await rescan() }
    }

    // MARK: - Lettura della cartella

    func rescan() async {
        guard let root = rootURL else { return }
        isScanning = true
        let result = await Task.detached(priority: .userInitiated) {
            VaultScanner.scan(root: root)
        }.value
        isScanning = false
        guard root == rootURL else { return }
        folders = result.folders
        notes = result.notes
        contents = result.contents
        if let selected = selectedNote, !hasNote(selected) {
            selectedNote = nil
        }
    }

    // MARK: - Operazioni sulle note

    func createNote() {
        guard let folder = targetFolder else { return }
        let url = NoteIO.uniqueURL(in: folder, base: "Senza titolo", pathExtension: "md")
        do {
            try NoteIO.write("", to: url)
            let note = NoteItem(path: url.path, folderPath: folder.path, modified: .now, preview: "")
            notes.append(note)
            contents[note.id] = ""
            searchText = ""
            selectedNote = note.id
        } catch {
            lastError = "Non riesco a creare la nota: \(error.localizedDescription)"
        }
    }

    func createFolder() {
        guard let parent = targetFolder else { return }
        let url = NoteIO.uniqueURL(in: parent, base: "Nuova cartella", pathExtension: nil)
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            Task {
                await rescan()
                sidebarSelection = .folder(url.path)
            }
        } catch {
            lastError = "Non riesco a creare la cartella: \(error.localizedDescription)"
        }
    }

    /// Non cancelliamo mai davvero: spostiamo in `.trash` dentro la cartella (come Obsidian).
    func delete(_ note: NoteItem) {
        guard let root = rootURL else { return }
        let trash = root.appendingPathComponent(".trash", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
            let destination = NoteIO.uniqueURL(in: trash, base: note.title, pathExtension: note.url.pathExtension)
            try NoteIO.move(from: note.url, to: destination)
            notes.removeAll { $0.id == note.id }
            contents[note.id] = nil
            if selectedNote == note.id { selectedNote = nil }
        } catch {
            lastError = "Non riesco a eliminare la nota: \(error.localizedDescription)"
        }
    }

    /// Rinomina il file della nota. Restituisce il nuovo percorso.
    @discardableResult
    func rename(notePath: String, to newTitle: String) -> String? {
        let clean = newTitle
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let index = notes.firstIndex(where: { $0.id == notePath }) else { return nil }
        let old = notes[index]
        guard clean != old.title else { return notePath }

        let folder = URL(fileURLWithPath: old.folderPath, isDirectory: true)
        let destination = NoteIO.uniqueURL(in: folder, base: clean, pathExtension: old.url.pathExtension)
        do {
            try NoteIO.move(from: old.url, to: destination)
            let newPath = destination.path
            notes[index] = NoteItem(path: newPath, folderPath: old.folderPath, modified: .now, preview: old.preview)
            contents[newPath] = contents.removeValue(forKey: notePath)
            if selectedNote == notePath { selectedNote = newPath }
            return newPath
        } catch {
            lastError = "Non riesco a rinominare la nota: \(error.localizedDescription)"
            return nil
        }
    }

    /// Chiamato dall'editor dopo ogni salvataggio, per aggiornare elenco e ricerca.
    func noteSaved(path: String, text: String) {
        contents[path] = text
        guard let index = notes.firstIndex(where: { $0.id == path }) else { return }
        notes[index].modified = .now
        notes[index].preview = VaultScanner.makePreview(text)
    }
}
