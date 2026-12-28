import Foundation

/// A file in one of LiveContainer's Tweaks folders. LiveContainer skips the ones that end in ".disabled".
struct AddOn: Identifiable, Hashable {
    /// LunaTarget in the Info.plist
    enum Target: String, CaseIterable {
        case liveContainer = "LiveContainer"
        case guests = "Guests"

        var folder: String { self == .guests ? "global" : "UIAddOns" }
        var directory: URL { AddOn.tweaks.appendingPathComponent(folder, isDirectory: true) }
    }

    static let disabledSuffix = ".disabled"
    private static let tweaks = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Tweaks", isDirectory: true)

    /// What LiveContainer loaded. LunaDidLoad reads it first.
    static let atLaunch = (try? installed()) ?? []

    let target: Target
    /// Without ".disabled"
    let fileName: String
    let name: String
    /// nil for a .dylib, as is the version
    let identifier: String?
    let version: String?
    /// The versions it works with of each add-on it needs, by identifier
    let dependencies: [String: String]
    let isEnabled: Bool
    let installDate: Date

    var id: String { target.folder + "/" + fileName }
    var isLuna: Bool { fileName == Bundle(for: LunaBundleToken.self).bundleURL.lastPathComponent }

    var url: URL {
        target.directory.appendingPathComponent(isEnabled ? fileName : fileName + Self.disabledSuffix)
    }

    var iconURL: URL { url.appendingPathComponent("Icon.png") }

    private init?(url: URL, target: Target) {
        self.target = target
        let diskName = url.lastPathComponent
        isEnabled = !diskName.hasSuffix(Self.disabledSuffix)
        fileName = isEnabled ? diskName : String(diskName.dropLast(Self.disabledSuffix.count))

        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .creationDateKey])
        let isDirectory = values?.isDirectory ?? false
        installDate = values?.creationDate ?? .distantPast
        switch (fileName as NSString).pathExtension {
        case "framework" where isDirectory:
            // Bundle would return the old version after an update
            let info = NSDictionary(contentsOf: url.appendingPathComponent("Info.plist"))
            name = info?["CFBundleDisplayName"] as? String ?? info?["CFBundleName"] as? String
                ?? (fileName as NSString).deletingPathExtension
            identifier = info?["CFBundleIdentifier"] as? String
            version = info?["CFBundleShortVersionString"] as? String
            dependencies = info?["LunaDependencies"] as? [String: String] ?? [:]
        case "dylib" where !isDirectory:
            name = (fileName as NSString).deletingPathExtension
            identifier = nil
            version = nil
            dependencies = [:]
        default:
            return nil
        }
    }

    static func installed() throws -> [AddOn] {
        let fm = FileManager.default
        return try Target.allCases.flatMap { target -> [AddOn] in
            let directory = target.directory
            guard fm.fileExists(atPath: directory.path) else { return [] }
            return try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey, .creationDateKey], options: .skipsHiddenFiles)
                .compactMap { AddOn(url: $0, target: target) }
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func setEnabled(_ enabled: Bool) throws {
        guard enabled != isEnabled else { return }
        let newName = enabled ? fileName : fileName + Self.disabledSuffix
        try FileManager.default.moveItem(at: url, to: target.directory.appendingPathComponent(newName))
    }

    func delete() throws {
        try FileManager.default.removeItem(at: url)
    }
}

final class LunaBundleToken {}
