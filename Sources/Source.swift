import Foundation

/// The format is in the README.
struct Source: Codable, Equatable {
    let name: String
    let description: String?
    let iconURL: String?
    let packages: [Package]

    struct Package: Codable, Equatable, Identifiable {
        let id: String
        let name: String
        let author: String?
        let description: String?
        /// Inline Markdown
        let longDescription: String?
        let homepage: String?
        let iconURL: String?
        let bannerURL: String?
        let screenshotURLs: [String]?
        let versions: [Version]

        func newestVersion(for device: DeviceInfo, in ranges: [String] = []) -> Version? {
            versions.filter { version in
                version.supports(device) && ranges.allSatisfy { isVersion(version.version, in: $0) }
            }.max { isVersion($0.version, olderThan: $1.version) }
        }

        var lastUpdated: String? { versions.compactMap(\.date).max() }

        var newestFirst: [Version] {
            versions.sorted { isVersion($1.version, olderThan: $0.version) }
        }
    }

    struct Version: Codable, Equatable {
        let version: String
        let minOS: String?
        let maxOS: String?
        /// "iphone", "ipad"
        let devices: [String]?
        /// The versions it works with of each package it needs, by id
        let dependencies: [String: String]?
        /// yyyy-MM-dd
        let date: String?
        let changelog: String?
        let size: Int64?
        let downloadURL: String
        let sha256: String

        func supports(_ device: DeviceInfo) -> Bool {
            if let minOS, isVersion(device.osVersion, olderThan: minOS) { return false }
            if let maxOS, isVersion(maxOS, olderThan: device.osVersion) { return false }
            if let devices, !devices.contains(device.kind) { return false }
            return true
        }

        /// Such as "iOS 16.0 or later, iPad"
        var requirements: String? {
            var parts: [String] = []
            switch (minOS, maxOS) {
            case let (min?, max?): parts.append("iOS \(min) to \(max)")
            case let (min?, nil): parts.append("iOS \(min) or later")
            case let (nil, max?): parts.append("iOS \(max) or earlier")
            case (nil, nil): break
            }
            if let devices {
                let names = ["iphone": "iPhone", "ipad": "iPad"]
                parts.append(devices.map { names[$0] ?? $0 }.joined(separator: " and "))
            }
            return parts.isEmpty ? nil : parts.joined(separator: ", ")
        }
    }

    init(json: Data) throws {
        do {
            self = try JSONDecoder().decode(Source.self, from: json)
        } catch let error as DecodingError {
            throw LunaError("This isn't a valid source: \(error.summary)")
        }
        guard Set(packages.map(\.id)).count == packages.count else {
            throw LunaError("This isn't a valid source: two packages have the same id")
        }
    }
}

struct LunaError: LocalizedError {
    let errorDescription: String?

    init(_ message: String) {
        errorDescription = message
    }
}

struct DeviceInfo {
    let osVersion: String
    /// "iphone" or "ipad"
    let kind: String

    static var osVersion: String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }
}

/// 1.10 is newer than 1.9, and 1.0 is the same as 1. nil is older than any.
func isVersion(_ a: String?, olderThan b: String?) -> Bool {
    func parts(_ version: String?) -> [Int] { (version ?? "0").split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 } }
    let a = parts(a), b = parts(b)
    for i in 0..<max(a.count, b.count) {
        let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
        if x != y { return x < y }
    }
    return false
}

/// `range` is like "^1.2" or ">=1.0 <2.0". nil isn't in any, and nothing is in one that can't be read.
func isVersion(_ version: String?, in range: String) -> Bool {
    let conditions = range.replacingOccurrences(of: "([<>=^]) +", with: "$1", options: .regularExpression).split(separator: " ")
    return version != nil && !conditions.isEmpty && conditions.allSatisfy { condition in
        let sign = condition.prefix { "<>=^".contains($0) }, limit = String(condition.dropFirst(sign.count))
        guard limit.range(of: #"^[0-9]+(\.[0-9]+)*$"#, options: .regularExpression) != nil else { return false }
        let isOlder = isVersion(version, olderThan: limit), isNewer = isVersion(limit, olderThan: version)
        switch sign {
        case "", ">=": return !isOlder
        case ">": return isNewer
        case "<": return isOlder
        case "<=": return !isNewer
        case "=": return !isOlder && !isNewer
        case "^":
            // The first number that isn't 0 stays the same
            var next = limit.split(separator: ".").map { Int($0) ?? 0 }
            let index = next.firstIndex { $0 != 0 } ?? next.count - 1
            next[index] += 1
            return !isOlder && isVersion(version, olderThan: next[...index].map(String.init).joined(separator: "."))
        default: return false
        }
    }
}

private extension DecodingError {
    var summary: String {
        func path(_ context: Context) -> String {
            let path = context.codingPath.map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: ".")
            return path.isEmpty ? "the file" : path
        }
        switch self {
        case .keyNotFound(let key, let context): return "\"\(key.stringValue)\" is missing from \(path(context))"
        case .typeMismatch(_, let context), .valueNotFound(_, let context): return "\(path(context)) has the wrong type"
        case .dataCorrupted(let context): return "\(path(context)) can't be read"
        @unknown default: return localizedDescription
        }
    }
}
