import Foundation

/// One row in the sidebar tree. Children are read from disk the first time they are
/// asked for, and re-read by `refresh()`.
final class FileNode {
    let url: URL
    let isDirectory: Bool
    weak var parent: FileNode?
    private var cachedChildren: [FileNode]?

    init(url: URL, isDirectory: Bool, parent: FileNode? = nil) {
        self.url = url.standardizedFileURL
        self.isDirectory = isDirectory
        self.parent = parent
    }

    /// Folders show their full name; notes hide the `.md` extension.
    var displayName: String {
        isDirectory ? url.lastPathComponent : url.deletingPathExtension().lastPathComponent
    }

    var children: [FileNode] {
        if cachedChildren == nil { cachedChildren = load(reusing: []) }
        return cachedChildren!
    }

    /// Re-reads this folder. Nodes whose URL still exists are kept, so the outline view
    /// keeps their expanded state.
    func refresh() {
        guard isDirectory else { return }
        cachedChildren = load(reusing: cachedChildren ?? [])
    }

    /// Re-reads this folder and every folder below it whose children were loaded.
    func refreshLoaded() {
        guard isDirectory, cachedChildren != nil else { return }
        refresh()
        cachedChildren?.forEach { $0.refreshLoaded() }
    }

    /// Finds the node for `target` among already-loaded descendants, loading folders on
    /// the way down.
    func find(_ target: URL) -> FileNode? {
        let t = target.standardizedFileURL
        if t.path == url.path { return self }
        guard isDirectory, FileStore.url(t, isWithin: url) else { return nil }
        for child in children {
            if let hit = child.find(t) { return hit }
        }
        return nil
    }

    private func load(reusing old: [FileNode]) -> [FileNode] {
        let byPath = Dictionary(old.map { ($0.url.path, $0) }, uniquingKeysWith: { a, _ in a })
        return FileStore.listing(of: url).map { entry in
            let u = entry.url.standardizedFileURL
            if let existing = byPath[u.path], existing.isDirectory == entry.isDirectory { return existing }
            return FileNode(url: u, isDirectory: entry.isDirectory, parent: self)
        }
    }
}
