import CryptoKit
import Foundation

enum Installer {
    /// Installs a .framework, a .dylib, or a zip with one inside. `identifier` and `sha256` are what the source says it is.
    /// Returns the add-on's identifier, nil for a .dylib.
    static func install(_ file: URL, identifier: String? = nil, sha256: String? = nil) async throws -> String? {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("Luna-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        if let sha256 {
            let hash = SHA256.hash(data: try Data(contentsOf: file)).map { String(format: "%02x", $0) }.joined()
            guard hash == sha256.lowercased() else { throw LunaError("The download doesn't match what the source lists.") }
        }

        let addOn = try unpack(file, to: staging)
        let staged = try inspect(addOn)
        if let identifier, staged.identifier != identifier {
            throw LunaError("The source lists \(identifier), but the download is \(staged.identifier ?? "a .dylib").")
        }
        try await sign(staged.executable)
        try fm.setAttributes([.creationDate: Date()], ofItemAtPath: addOn.path)

        // An update can have another file name
        let fileName = addOn.lastPathComponent
        let old = try AddOn.installed().first {
            staged.identifier != nil ? $0.identifier == staged.identifier : $0.target == staged.target && $0.fileName == fileName
        }
        let directory = staged.target.directory
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(old?.isEnabled == false ? fileName + AddOn.disabledSuffix : fileName)

        // Moved away instead of overwritten, as it can be loaded
        let backup = staging.appendingPathComponent("old")
        if let old { try fm.moveItem(at: old.url, to: backup) }
        do {
            try fm.moveItem(at: addOn, to: destination)
        } catch {
            if let old { try? fm.moveItem(at: backup, to: old.url) }
            throw error
        }
        return staged.identifier
    }

    private static func unpack(_ file: URL, to folder: URL) throws -> URL {
        let fm = FileManager.default
        func isAddOn(_ url: URL) -> Bool { ["framework", "dylib"].contains(url.pathExtension) }

        if isAddOn(file) {
            let copy = folder.appendingPathComponent(file.lastPathComponent)
            try fm.copyItem(at: file, to: copy)
            return copy
        }

        let contents = folder.appendingPathComponent("contents", isDirectory: true)
        try fm.createDirectory(at: contents, withIntermediateDirectories: true)
        guard LunaExtract(file, contents) else { throw LunaError("This isn't a zip file.") }
        try? fm.removeItem(at: contents.appendingPathComponent("__MACOSX"))

        var addOns: [URL] = []
        let enumerator = fm.enumerator(at: contents, includingPropertiesForKeys: nil)
        while let url = enumerator?.nextObject() as? URL {
            guard isAddOn(url) else { continue }
            addOns.append(url)
            enumerator?.skipDescendants()
        }
        guard addOns.count == 1 else {
            throw LunaError(addOns.isEmpty ? "There is no add-on in this file." : "There is more than one add-on in this file.")
        }
        return addOns[0]
    }

    private static func inspect(_ addOn: URL) throws -> (executable: URL, identifier: String?, target: AddOn.Target) {
        guard addOn.pathExtension == "framework" else { return (addOn, nil, .liveContainer) }
        guard let info = NSDictionary(contentsOf: addOn.appendingPathComponent("Info.plist")),
              let identifier = info["CFBundleIdentifier"] as? String else {
            throw LunaError("The add-on has no bundle identifier.")
        }
        if let minimum = info["MinimumOSVersion"] as? String, isVersion(DeviceInfo.osVersion, olderThan: minimum) {
            throw LunaError("The add-on needs iOS \(minimum) or later.")
        }
        let targetName = info["LunaTarget"] as? String ?? AddOn.Target.liveContainer.rawValue
        guard let target = AddOn.Target(rawValue: targetName) else {
            throw LunaError("The add-on has an unknown target: \(targetName)")
        }
        let name = info["CFBundleExecutable"] as? String ?? addOn.deletingPathExtension().lastPathComponent
        let executable = addOn.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: executable.path) else { throw LunaError("The add-on has no executable.") }
        return (executable, identifier, target)
    }

    private static func sign(_ executable: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            LunaSign(executable) { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }
}
