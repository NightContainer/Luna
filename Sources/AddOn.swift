import Foundation

/// A file in LiveContainer's Tweaks/UIAddOns. LiveContainer skips the ones that end in ".disabled".
struct AddOn: Identifiable, Hashable {
    static let disabledSuffix = ".disabled"
    static let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Tweaks/UIAddOns", isDirectory: true)

    /// What LiveContainer loaded. LunaDidLoad reads it first.
    static let atLaunch = (try? installed()) ?? []

    /// Without ".disabled"
    let fileName: String
    let name: String
    /// nil for a .dylib, as is the version
    let identifier: String?
    let version: String?
    let isEnabled: Bool
    let installDate: Date

    var id: String { fileName }
    var isLuna: Bool { fileName == Bundle(for: LunaBundleToken.self).bundleURL.lastPathComponent }

    var url: URL {
        Self.directory.appendingPathComponent(isEnabled ? fileName : fileName + Self.disabledSuffix)
    }

    var iconURL: URL { url.appendingPathComponent("Icon.png") }

    private init?(url: URL) {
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
        case "dylib" where !isDirectory:
            name = (fileName as NSString).deletingPathExtension
            identifier = nil
            version = nil
        default:
            return nil
        }
    }

    static func installed() throws -> [AddOn] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.path) else { return [] }
        return try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey, .creationDateKey], options: .skipsHiddenFiles)
            .compactMap(AddOn.init)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func setEnabled(_ enabled: Bool) throws {
        guard enabled != isEnabled else { return }
        let newName = enabled ? fileName : fileName + Self.disabledSuffix
        try FileManager.default.moveItem(at: url, to: Self.directory.appendingPathComponent(newName))
    }

    func delete() throws {
        try FileManager.default.removeItem(at: url)
    }
}

final class LunaBundleToken {}
