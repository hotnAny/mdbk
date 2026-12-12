import Foundation
import Testing
@testable import mdbk

/// A fresh temporary folder per test, removed afterwards.
private final class TempDir {
    let url: URL
    init() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("mdbk-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
    deinit { try? FileManager.default.removeItem(at: url) }
    func write(_ name: String, _ text: String = "") throws -> URL {
        let u = url.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: u)
        return u
    }
    func mkdir(_ name: String) throws {
        try FileManager.default.createDirectory(at: url.appendingPathComponent(name), withIntermediateDirectories: true)
    }
}

@Suite struct FileStoreTests {
    @Test func loadAndSaveKeepCRLF() throws {
        let dir = try TempDir()
        let url = try dir.write("a.md", "one\r\ntwo\r\n")
        var note = try FileStore.load(url)
        #expect(note == LoadedNote(text: "one\ntwo\n", usesCRLF: true))
        note.text += "three\n"
        try FileStore.save(note, to: url)
        #expect(try String(contentsOf: url, encoding: .utf8) == "one\r\ntwo\r\nthree\r\n")
    }

    @Test func loadAndSaveKeepLF() throws {
        let dir = try TempDir()
        let url = try dir.write("a.md", "one\ntwo")
        let note = try FileStore.load(url)
        #expect(note == LoadedNote(text: "one\ntwo", usesCRLF: false))
        try FileStore.save(note, to: url)
        #expect(try String(contentsOf: url, encoding: .utf8) == "one\ntwo")
    }

    @Test func rejectsNonUTF8() throws {
        let dir = try TempDir()
        let url = dir.url.appendingPathComponent("bad.md")
        try Data([0xFF, 0xFE, 0xFD]).write(to: url)
        #expect(throws: FileStoreError.self) { try FileStore.load(url) }
    }

    @Test func listingFiltersAndSorts() throws {
        let dir = try TempDir()
        _ = try dir.write("b.md"); _ = try dir.write("a 10.md"); _ = try dir.write("a 2.markdown")
        _ = try dir.write("image.png"); _ = try dir.write(".hidden.md")
        try dir.mkdir("zfolder"); try dir.mkdir("Afolder"); try dir.mkdir(".git")
        let names = FileStore.listing(of: dir.url).map(\.url.lastPathComponent)
        #expect(names == ["Afolder", "zfolder", "a 2.markdown", "a 10.md", "b.md"])
    }

    @Test func createNoteAndFolderPickUniqueNames() throws {
        let dir = try TempDir()
        let n1 = try FileStore.createNote(in: dir.url)
        let n2 = try FileStore.createNote(in: dir.url)
        let f1 = try FileStore.createFolder(in: dir.url)
        let f2 = try FileStore.createFolder(in: dir.url)
        #expect([n1, n2, f1, f2].map(\.lastPathComponent) == ["Untitled.md", "Untitled 2.md", "New Folder", "New Folder 2"])
    }

    @Test func renameMovesFile() throws {
        let dir = try TempDir()
        let url = try dir.write("old.md", "x")
        let new = try FileStore.rename(url, to: "new.md")
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try String(contentsOf: new, encoding: .utf8) == "x")
    }

    @Test func renameOntoExistingFails() throws {
        let dir = try TempDir()
        let a = try dir.write("a.md", "a"); _ = try dir.write("b.md", "b")
        #expect(throws: (any Error).self) { try FileStore.rename(a, to: "b.md") }
    }

    @Test func isWithin() {
        let root = URL(fileURLWithPath: "/v")
        #expect(FileStore.url(URL(fileURLWithPath: "/v/a.md"), isWithin: root))
        #expect(FileStore.url(root, isWithin: root))
        #expect(!FileStore.url(URL(fileURLWithPath: "/vault2/a.md"), isWithin: root))
    }
}

@Suite struct FileNodeTests {
    @Test func findLoadsNestedFolders() throws {
        let dir = try TempDir()
        let deep = try dir.write("x/y/z.md")
        let root = FileNode(url: dir.url, isDirectory: true)
        let node = try #require(root.find(deep))
        #expect(node.displayName == "z")
        #expect(node.parent?.displayName == "y")
    }

    @Test func refreshKeepsExistingNodes() throws {
        let dir = try TempDir()
        try dir.mkdir("keep")
        let root = FileNode(url: dir.url, isDirectory: true)
        let before = root.children[0]
        _ = try dir.write("new.md")
        root.refresh()
        #expect(root.children.count == 2)
        #expect(root.children[0] === before)
    }
}
