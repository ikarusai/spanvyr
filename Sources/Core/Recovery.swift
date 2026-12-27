import Darwin
import Foundation

/// One disposable draft per single-window session. Never treat a draft as a
/// permanent document or infer ownership of an arbitrary file from its name.
struct RecoveryJournal: Sendable {
    let url: URL?
    private var owned: Data?

    init(_ url: URL?) { self.url = url }

    func requireDocument(_ candidate: URL) throws {
        try require(!ProjectFile.sameLocation(candidate,url),
                    "That file is Studio’s temporary recovery draft. Use Save As to keep a separate project.")
    }

    /// Inspect the directory entry itself. In particular, never move a directory
    /// tree or follow a link in place of a regular recovery file.
    private func present(_ path: URL) throws -> Bool {
        let kind: FileAttributeType?
        do {
            kind = try FileManager.default.attributesOfItem(atPath:path.path)[.type] as? FileAttributeType
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return false
        }
        try require(kind == .typeRegular, "A folder or link occupies the recovery path. It was left untouched.")
        return true
    }

    func read() throws -> Data? {
        guard let url, try present(url) else { return nil }
        return try ProjectFile.readBytes(url)
    }

    /// Only call after validation and geometry regeneration have both succeeded.
    mutating func accept(_ bytes: Data) { owned = bytes }

    mutating func clear() throws {
        guard let url, let owned else { return }
        guard (try? read()) == owned else {
            // A missing or externally changed item no longer belongs to this session.
            self.owned = nil
            return
        }
        // unlink never recursively removes a directory, even if the entry
        // changes between the comparison above and the filesystem call.
        let removed = url.withUnsafeFileSystemRepresentation { path -> Bool in
            guard let path else { return false }
            return Darwin.unlink(path) == 0 || errno == ENOENT
        }
        try require(removed,"Could not clear the local recovery draft.")
        self.owned = nil
    }

    /// Return the preserved filename if an unowned draft occupied the slot.
    mutating func write(_ project:Project) throws -> String? {
        guard let url else { return nil }
        let bytes = try ProjectFile.data(project)
        let folder = url.deletingLastPathComponent()
        let files = FileManager.default
        try files.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let kind = try files.attributesOfItem(atPath:folder.path)[.type] as? FileAttributeType
        try require(kind == .typeDirectory,"Choose a recovery directory without a symbolic link.")
        var preserved: String?
        if try present(url) {
            let unchanged = owned.map { (try? ProjectFile.readBytes(url)) == $0 } ?? false
            if !unchanged {
                let prior = folder.appendingPathComponent("Previous-\(UUID().uuidString).spanvyr")
                try files.moveItem(at:url,to:prior)
                owned = nil
                preserved = prior.lastPathComponent
            }
        }
        try bytes.write(to:url,options:.atomic)
        owned = bytes
        return preserved
    }
}
