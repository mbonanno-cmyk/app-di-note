import Foundation

/// Una nota = un file .md dentro la cartella scelta.
/// Identifichiamo tutto con il percorso del file (`path`), così è sempre coerente.
struct NoteItem: Identifiable, Hashable, Sendable {
    let path: String
    let folderPath: String
    var modified: Date
    var preview: String

    var id: String { path }
    var url: URL { URL(fileURLWithPath: path) }
    var title: String { url.deletingPathExtension().lastPathComponent }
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
        let folders = scanFolder(root, result: &result)
        result.folders = folders
        return result
    }

    private static func scanFolder(_ directory: URL, result: inout Result) -> [FolderNode] {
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
                let children = scanFolder(url, result: &result)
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
                result.notes.append(NoteItem(
                    path: url.path,
                    folderPath: directory.path,
                    modified: values?.contentModificationDate ?? .distantPast,
                    preview: makePreview(text)
                ))
                result.contents[url.path] = text
            }
        }
        return folders.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Le prime righe della nota, senza i simboli Markdown, per l'elenco.
    static func makePreview(_ text: String) -> String {
        var lines: [String] = []
        for raw in text.split(separator: "\n", omittingEmptySubsequences: true) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") { continue }
            while let first = line.first, "#>-*+".contains(first) {
                line.removeFirst()
            }
            line = line
                .replacingOccurrences(of: "[ ] ", with: "")
                .replacingOccurrences(of: "[x] ", with: "")
                .replacingOccurrences(of: "[[", with: "")
                .replacingOccurrences(of: "]]", with: "")
                .trimmingCharacters(in: .whitespaces)
            if !line.isEmpty { lines.append(line) }
            if lines.count == 2 { break }
        }
        return String(lines.joined(separator: " · ").prefix(140))
    }
}
