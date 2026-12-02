import Foundation

/// Lettura e scrittura dei file Markdown.
/// Usa NSFileCoordinator così iCloud Drive sa quando l'app sta toccando un file
/// (evita conflitti e, se il file non è ancora scaricato, ne avvia il download).
enum NoteIO {
    static func read(_ url: URL) throws -> String {
        var coordinationError: NSError?
        var result: Result<String, Error> = .failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: [], error: &coordinationError) { readURL in
            result = Result { try String(contentsOf: readURL, encoding: .utf8) }
        }
        if let coordinationError { throw coordinationError }
        return try result.get()
    }

    static func write(_ text: String, to url: URL) throws {
        // Crea la cartella se non esiste ancora (es. "Diario" la prima volta).
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: url, options: .forReplacing, error: &coordinationError) { writeURL in
            do {
                try text.write(to: writeURL, atomically: true, encoding: .utf8)
            } catch {
                writeError = error
            }
        }
        if let error = (coordinationError as Error?) ?? writeError { throw error }
    }

    static func move(from source: URL, to destination: URL) throws {
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinationError: NSError?
        var moveError: Error?
        coordinator.coordinate(writingItemAt: source, options: .forMoving,
                               writingItemAt: destination, options: .forReplacing,
                               error: &coordinationError) { src, dst in
            do {
                coordinator.item(at: src, willMoveTo: dst)
                try FileManager.default.moveItem(at: src, to: dst)
                coordinator.item(at: src, didMoveTo: dst)
            } catch {
                moveError = error
            }
        }
        if let error = (coordinationError as Error?) ?? moveError { throw error }
    }

    /// Restituisce un URL libero: "Nome", poi "Nome 2", "Nome 3"...
    static func uniqueURL(in folder: URL, base: String, pathExtension: String?) -> URL {
        let fileManager = FileManager.default
        var index = 1
        while true {
            let name = index == 1 ? base : "\(base) \(index)"
            var url = folder.appendingPathComponent(name)
            if let pathExtension, !pathExtension.isEmpty {
                url = url.appendingPathExtension(pathExtension)
            }
            if !fileManager.fileExists(atPath: url.path) { return url }
            index += 1
        }
    }
}
