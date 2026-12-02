import Foundation

/// Una nota = un file .md dentro la cartella scelta.
/// Identifichiamo tutto con il percorso del file (`path`), così è sempre coerente.
struct NoteItem: Identifiable, Hashable, Sendable {
    let path: String
    let folderPath: String
    /// Il titolo mostrato: l'heading iniziale, se c'è, altrimenti la prima riga.
    var title: String
    var modified: Date
    var preview: String

    var id: String { path }
    var url: URL { URL(fileURLWithPath: path) }
    var fileName: String { url.deletingPathExtension().lastPathComponent }
}

struct FolderNode: Identifiable, Hashable, Sendable {
    let path: String
    let name: String
    var children: [FolderNode]?

    var id: String { path }
}

/// Legge la cartella sul disco e costruisce l'albero di cartelle e l'elenco delle note.
/// Gira in background, quindi non tocca l'interfaccia.
enum VaultScanner {
    struct Result: Sendable {
        var folders: [FolderNode] = []
        var notes: [NoteItem] = []
        var contents: [String: String] = [:]
    }

    static let noteExtensions: Set<String> = ["md", "markdown"]

    static func scan(root: URL) -> Result {
        var result = Result()
        let folders = scanFolder(root, root: root, result: &result)
        result.folders = folders
        return result
    }

    private static func scanFolder(_ directory: URL, root: URL, result: inout Result) -> [FolderNode] {
        let fileManager = FileManager.default
        guard let names = try? fileManager.contentsOfDirectory(atPath: directory.path) else { return [] }

        var folders: [FolderNode] = []
        for name in names {
            // File nascosti (.trash, .obsidian, segnaposto di iCloud non ancora scaricati...)
            if name.hasPrefix(".") {
                if name.hasSuffix(".icloud") {
                    let realName = String(name.dropFirst().dropLast(".icloud".count))
                    try? fileManager.startDownloadingUbiquitousItem(at: directory.appendingPathComponent(realName))
                }
                continue
            }

            let url = directory.appendingPathComponent(name)
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else { continue }

            if isDirectory.boolValue {
                let children = scanFolder(url, root: root, result: &result)
                folders.append(FolderNode(path: url.path, name: name, children: children.isEmpty ? nil : children))
            } else if noteExtensions.contains(url.pathExtension.lowercased()) {
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .ubiquitousItemDownloadingStatusKey])
                var text = ""
                let status = values?.ubiquitousItemDownloadingStatus
                if status == nil || status == .current {
                    text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
                } else {
                    try? fileManager.startDownloadingUbiquitousItem(at: url)
                }
                let summary = summarize(text, path: url.path, root: root)
                result.notes.append(NoteItem(
                    path: url.path,
                    folderPath: directory.path,
                    title: summary.title,
                    modified: values?.contentModificationDate ?? .distantPast,
                    preview: summary.preview
                ))
                result.contents[url.path] = text
            }
        }
        return folders.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: - Titolo e anteprima

    /// Se la nota è una giornaliera, il titolo è la data.
    /// Altrimenti: la prima riga (heading o testo normale) è il titolo, le successive l'anteprima.
    static func summarize(_ text: String, path: String, root: URL) -> (title: String, preview: String) {
        let url = URL(fileURLWithPath: path)
        let dailyFolder = root.appendingPathComponent(DailyNotes.folderName).path
        let isDaily = url.deletingLastPathComponent().path == dailyFolder
        let dailyDate = isDaily ? DailyNotes.date(fromFileName: url.deletingPathExtension().lastPathComponent) : nil

        var title: String?
        var previewLines: [String] = []
        for raw in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") { continue }
            let line = cleanLine(trimmed)
            if line.isEmpty { continue }
            if title == nil && dailyDate == nil {
                title = String(line.prefix(80))
                continue
            }
            previewLines.append(line)
            if previewLines.count == 2 { break }
        }

        let finalTitle: String
        if let dailyDate {
            finalTitle = DailyNotes.displayTitle(for: dailyDate)
        } else {
            finalTitle = title ?? "Nuova nota"
        }
        return (finalTitle, String(previewLines.joined(separator: " · ").prefix(140)))
    }

    /// Toglie i simboli Markdown da una riga, per mostrarla come testo semplice.
    private static func cleanLine(_ line: String) -> String {
        var line = line
        while let first = line.first, "#>-*+".contains(first) {
            line.removeFirst()
        }
        return line
            .replacingOccurrences(of: "[ ] ", with: "")
            .replacingOccurrences(of: "[x] ", with: "")
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "[[", with: "")
            .replacingOccurrences(of: "]]", with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    /// Il testo del primo `# Heading`, solo se è la prima riga non vuota della nota.
    static func leadingHeading(_ text: String) -> String? {
        guard let first = text.split(separator: "\n", omittingEmptySubsequences: true).first else { return nil }
        let line = first.trimmingCharacters(in: .whitespaces)
        guard line.hasPrefix("# ") else { return nil }
        let heading = line.dropFirst(2).trimmingCharacters(in: .whitespaces)
        return heading.isEmpty ? nil : heading
    }
}
