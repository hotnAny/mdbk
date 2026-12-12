import Foundation

/// Text of a note as the editor sees it: always "\n" line endings.
/// `usesCRLF` remembers the file's original endings so saving restores them (spec §5.1).
struct LoadedNote: Equatable {
    var text: String
    var usesCRLF: Bool
}

enum FileStoreError: LocalizedError {
    case notUTF8(URL)
    var errorDescription: String? {
        switch self {
        case .notUTF8(let url): return "\(url.lastPathComponent) is not UTF-8 text."
        }
    }
}

/// All disk access for notes and folders.
enum FileStore {
    static let markdownExtensions: Set<String> = ["md", "markdown"]

    static func isMarkdown(_ url: URL) -> Bool {
        markdownExtensions.contains(url.pathExtension.lowercased())
    }

    static func load(_ url: URL) throws -> LoadedNote {
        let data = try Data(contentsOf: url)
        guard let raw = String(data: data, encoding: .utf8) else { throw FileStoreError.notUTF8(url) }
        let crlf = raw.contains("\r\n")
        return LoadedNote(text: crlf ? raw.replacingOccurrences(of: "\r\n", with: "\n") : raw,
                          usesCRLF: crlf)
    }

    /// Atomic UTF-8 write: the data goes to a temp file that then replaces `url`.
    static func save(_ note: LoadedNote, to url: URL) throws {
        let out = note.usesCRLF ? note.text.replacingOccurrences(of: "\n", with: "\r\n") : note.text
        try Data(out.utf8).write(to: url, options: .atomic)
    }

    /// Children of `dir` shown in the sidebar: folders and Markdown files, no hidden
    /// items, folders first, then Finder-style name order.
    static func listing(of dir: URL) -> [(url: URL, isDirectory: Bool)] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        let entries: [(url: URL, isDirectory: Bool)] = urls.compactMap { url in
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            return (isDir || isMarkdown(url)) ? (url, isDir) : nil
        }
        return entries.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            return a.url.lastPathComponent.localizedStandardCompare(b.url.lastPathComponent) == .orderedAscending
        }
    }

    /// `dir/base.ext`, or `dir/base 2.ext`, `dir/base 3.ext`, ... if taken.
    static func uniqueURL(in dir: URL, base: String, ext: String?) -> URL {
        func make(_ name: String) -> URL {
            let u = dir.appendingPathComponent(name)
            return ext.map { u.appendingPathExtension($0) } ?? u
        }
        var candidate = make(base)
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = make("\(base) \(n)")
            n += 1
        }
        return candidate
    }

    static func createNote(in dir: URL) throws -> URL {
        let url = uniqueURL(in: dir, base: "Untitled", ext: "md")
        try Data().write(to: url, options: .withoutOverwriting)
        return url
    }

    static func createFolder(in dir: URL) throws -> URL {
        let url = uniqueURL(in: dir, base: "New Folder", ext: nil)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }

    /// Renames in place. `newName` is the full file name, extension included.
    static func rename(_ url: URL, to newName: String) throws -> URL {
        let dest = url.deletingLastPathComponent().appendingPathComponent(newName)
        if dest.path == url.path { return url }
        try FileManager.default.moveItem(at: url, to: dest)
        return dest
    }

    static func trash(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    /// True if `url` is `ancestor` or lies inside it.
    static func url(_ url: URL, isWithin ancestor: URL) -> Bool {
        let p = url.standardizedFileURL.path, a = ancestor.standardizedFileURL.path
        return p == a || p.hasPrefix(a.hasSuffix("/") ? a : a + "/")
    }
}
