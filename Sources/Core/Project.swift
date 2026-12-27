import Darwin
import Foundation

/// Authored data only. Every mutation must pass the same checks as a file opened from disk.
struct Project: Codable, Equatable, Sendable {
    static let format = 3
    var version = 1
    var needsIDE: Bool {
        requirements != nil || settings?.materials != nil || parts.contains { $0.parameterCode != nil || $0.sketch?.construction != nil } || readings.contains { $0.originalRow != nil }
    }
    var needsStudyFormat: Bool {
        parameters != nil || views != nil || parts.contains { $0.loadCases != nil } ||
            requirements?.contains { $0.metric == .caseTravel || $0.metric == .caseStress } == true
    }
    mutating func updateFormat() {
        if needsStudyFormat { version = Self.format }
        else if needsIDE && version == 1 { version = 2 }
    }
    var id = UUID()
    var title: String
    var parts: [Part]
    var note = ""
    var requirements: [Requirement]?
    var parameters: ParameterBook?
    var views: [SavedView]?
    var observations: [Reading]?
    var readings: [Reading] {
        get { observations ?? [] }
        set { observations = newValue.isEmpty ? nil : newValue }
    }
    var settings: SearchSpec?
    var savedVariants: [Variant]?
    var variants: [Variant] {
        get { savedVariants ?? [] }
        set { savedVariants = newValue.isEmpty ? nil : newValue }
    }
    var searchSpec: SearchSpec { settings ?? SearchSpec() }

    func part(_ id: UUID?) -> Part? { parts.first { $0.id == id } }
    var groups: [String] {
        var seen = Set<String>()
        return parts.compactMap { seen.insert($0.group).inserted ? $0.group : nil }
    }

    func validate() throws {
        try require((1...Self.format).contains(version) && (version >= 2 || !needsIDE) && (version >= 3 || !needsStudyFormat),
                    "Use format 3 for shared parameters, saved views or load cases.")
        try validateText(title, "Project name", max: 160)
        try require(note.utf8.count <= 2000, "Keep the drawing annotation within 2,000 UTF-8 bytes.")
        try require(note.unicodeScalars.allSatisfy { scalar in
            scalar.properties.generalCategory != .control || scalar == "\t" || scalar == "\n" || scalar == "\r"
        },"Remove non-printing control characters from the drawing annotation.")
        try require(readings.count <= 250 && Set(readings.map(\.id)).count == readings.count,
                    "The notebook accepts up to 250 uniquely identified trials per project.")
        for item in readings { try item.validate() }
        if let requirements {
            try require(requirements.count <= 128 && Set(requirements.map(\.id)).count == requirements.count,"Use up to 128 uniquely named checks.")
            for r in requirements {
                try r.validate()
                try require(r.metric.worldAxis == nil || r.part == id,"Assembly envelope rules must reference the project UUID.")
            }
        }
        try settings?.validate()
        try require(variants.count <= 24 && Set(variants.map(\.id)).count == variants.count,"Use up to 24 distinct variants per project.")
        for variant in variants { try variant.validate() }
        try require(parts.count <= 200, "This edition supports up to 200 components in a document.")
        try require(Set(parts.map(\.id)).count == parts.count, "Duplicate component IDs in the project.")
        for part in parts { try part.validate() }
        if let parameters { try parameters.verify(parts) }
        if let views {
            try require(views.count <= 24 && Set(views.map(\.name)).count == views.count,"Use up to 24 uniquely named views.")
            for item in views { try item.validate() }
        }
        let trusses = Set(parts.filter { $0.kind == .truss }.map(\.id))
        try require(constructionIDs.isDisjoint(with:trusses), "A truss cannot be a Boolean tool.")
        let patternIDs = Set(parts.filter { $0.pattern != nil }.map(\.id))
        try require(constructionIDs.isDisjoint(with:patternIDs), "Use one solid as a Boolean tool. Remove its pattern first.")
        _ = try resolvedFrames()
    }

    func numbered(_ root: String) -> String {
        let names = Set(parts.map(\.name))
        if !names.contains(root) { return root }
        var n = 2
        while names.contains("\(root) \(n)") { n += 1 }
        return "\(root) \(n)"
    }
}

enum ProjectFile {
    static let maxBytes = 8 * 1024 * 1024

    // Different JSON decoders can keep different values when keys repeat. Inspect
    // the original UTF-8 bytes before converting objects into dictionaries. Syntax,
    // types and bounds are still checked by the schema decoders below.
    static func rejectDuplicateKeys(_ data: Data) throws {
        let bytes = Array(data)
        try require(!bytes.contains(0) && String(bytes:bytes,encoding:.utf8) != nil,"Use UTF-8 JSON.")
        var depth = 0
        var keys = [Set<String>]()
        var i = 0
        while i < bytes.count {
            // Strings are consumed as a whole below. Bound container nesting
            // before allocating key sets or entering either Foundation decoder.
            if bytes[i] == 123 || bytes[i] == 91 {
                depth += 1
                try require(depth <= 64, "JSON exceeds the nesting limit.")
            } else if bytes[i] == 125 || bytes[i] == 93 {
                depth -= 1
                try require(depth >= 0,"Unbalanced JSON.")
            }
            switch bytes[i] {
            case 123: keys.append([]) // {
            case 125: // }
                guard keys.popLast() != nil else { throw StudioError("Invalid JSON object.") }
            case 34: // string
                let start = i
                var escaped = false
                i += 1
                while i < bytes.count && bytes[i] != 34 {
                    if bytes[i] == 92 { escaped = true; i += 1 }
                    i += 1
                }
                guard i < bytes.count else { throw StudioError("Unterminated JSON string.") }
                var next = i + 1
                while next < bytes.count && (bytes[next] == 32 || bytes[next] == 9 || bytes[next] == 10 || bytes[next] == 13) {
                    next += 1
                }
                if next < bytes.count && bytes[next] == 58 {
                    guard !keys.isEmpty else { throw StudioError("Invalid JSON key.") }
                    let key = escaped ? try JSONDecoder().decode(String.self,from:Data(bytes[start...i]))
                                      : String(decoding:bytes[(start+1)..<i],as:UTF8.self)
                    guard keys[keys.count-1].insert(key).inserted else { throw StudioError("Duplicate JSON field.") }
                }
            default: break
            }
            i += 1
        }
    }

    static func data(_ project: Project) throws -> Data {
        try project.validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let result = try encoder.encode(project)
        try require(result.count <= maxBytes, "The encoded project exceeds the 8 MiB limit.")
        return result
    }

    // Codable ignores additional keys by default. Reject unsupported non-null fields
    // instead of silently dropping operations or requirement constraints on the next save.
    static func checkKeys(_ original: Any, _ known: Any) throws {
        if let values = original as? [String:Any], let supported = known as? [String:Any] {
            for (key,value) in values where !(value is NSNull) {
                guard let item = supported[key] else { throw StudioError("Unsupported project field “"+String(key.prefix(60))+"”.") }
                try checkKeys(value,item)
            }
        } else if let values = original as? [Any], let supported = known as? [Any] {
            try require(values.count == supported.count,"Unrecognized array elements.")
            for (value,item) in zip(values,supported) { try checkKeys(value,item) }
        }
    }

    static func decode(_ data: Data) throws -> Project {
        struct Version: Decodable { let version: Int }
        try require(!data.isEmpty && data.count <= maxBytes, "Select a non-empty project smaller than 8 MiB.")
        let decoder = JSONDecoder()
        do {
            try rejectDuplicateKeys(data)
            let version = try decoder.decode(Version.self, from: data)
            try require((1...Project.format).contains(version.version), "Unsupported format \(version.version). This app reads version \(Project.format).")
            var project = try decoder.decode(Project.self, from: data)
            project.updateFormat()
            try project.validate()
            try checkKeys(JSONSerialization.jsonObject(with:data),JSONSerialization.jsonObject(with:JSONEncoder().encode(project)))
            for part in project.parts where part.parameterCode != nil {
                try require(ParameterCode.source(part) == part.parameterCode,"Source and dimensions disagree. Regenerate the parameter source before opening.")
            }
            return project
        } catch let problem as DecodingError {
            let message: String
            switch problem {
            case .keyNotFound(let key, _): message = "Missing field “\(key.stringValue)”."
            case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
                let key = context.codingPath.map(\.stringValue).joined(separator: ".")
                message = key.isEmpty ? "Check the JSON and file format." : "Invalid value in \(key.prefix(120))."
            @unknown default: message = "Check the project format."
            }
            throw StudioError("Couldn’t read project. \(message)")
        }
    }

    static func readBytes(_ url: URL) throws -> Data {
        try require(url.isFileURL, "Studio reads local files only.")
        // Check the opened descriptor, never a separate lookup of the same name.
        // O_NONBLOCK also lets us reject a FIFO before waiting for a writer.
        let fd = url.withUnsafeFileSystemRepresentation { path -> Int32 in
            guard let path else { return -1 }
            return Darwin.open(path,O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        }
        try require(fd >= 0,"Choose a readable file, not a symbolic link.")
        let handle = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
        defer { try? handle.close() }
        var info = stat()
        try require(fstat(fd,&info) == 0 && info.st_mode & S_IFMT == S_IFREG && info.st_size <= maxBytes,
                    "Choose a regular file up to 8 MiB.")
        let bytes = try handle.read(upToCount:maxBytes + 1) ?? Data()
        try require(bytes.count <= maxBytes, "The project exceeds the 8 MiB limit.")
        return bytes
    }

    static func load(_ url: URL) throws -> Project {
        try decode(readBytes(url))
    }

    /// A save panel may refer to a file through a linked parent, an alternate
    /// spelling on a case-insensitive volume or a second name for the same inode.
    /// The last component may not yet exist, so resolve the parent separately.
    static func sameLocation(_ proposed:URL, _ existing:URL?) -> Bool {
        guard let existing, proposed.isFileURL, existing.isFileURL else { return false }
        func sameItem(_ a:URL, _ b:URL) -> Bool {
            if a.path == b.path { return true }
            let left = a.resolvingSymlinksInPath(), right = b.resolvingSymlinksInPath()
            if left.path == right.path { return true }
            guard let x = try? left.resourceValues(forKeys:[.fileResourceIdentifierKey]).fileResourceIdentifier,
                  let y = try? right.resourceValues(forKeys:[.fileResourceIdentifierKey]).fileResourceIdentifier else { return false }
            return x.isEqual(y)
        }
        let a = proposed.standardizedFileURL, b = existing.standardizedFileURL
        if sameItem(a,b) { return true }
        let parent = b.deletingLastPathComponent()
        guard sameItem(a.deletingLastPathComponent(),parent) else { return false }
        if a.lastPathComponent == b.lastPathComponent { return true }
        let sensitive = try? parent.resourceValues(forKeys:[.volumeSupportsCaseSensitiveNamesKey]).volumeSupportsCaseSensitiveNames
        return sensitive != true && a.lastPathComponent.caseInsensitiveCompare(b.lastPathComponent) == .orderedSame
    }

    static func validateDestination(_ url: URL) throws {
        try require(url.isFileURL, "Choose a local destination.")
        var info = stat()
        let result = url.withUnsafeFileSystemRepresentation { path -> Bool in
            guard let path else { return false }
            if lstat(path,&info) == 0 { return info.st_mode & S_IFMT == S_IFREG }
            return errno == ENOENT
        }
        try require(result,"Choose a regular destination without a symbolic link.")
    }

    static func save(_ project: Project, to url: URL) throws {
        try validateDestination(url)
        try data(project).write(to: url, options: .atomic)
    }

    static var recoveryURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("ai.ikarus.spanvyr/Recovery.spanvyr")
    }
}
