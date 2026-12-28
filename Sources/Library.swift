import SwiftUI

struct SourceAddress: Identifiable {
    let id = UUID()
    var text = ""
}

@MainActor
final class Library: ObservableObject {
    static let shared = Library()

    struct SavedSource: Codable, Identifiable {
        let url: URL
        var source: Source

        var id: URL { url }

        /// Addresses in a source can be relative to it.
        func url(_ address: String?) -> URL? {
            address.flatMap { URL(string: $0, relativeTo: url)?.absoluteURL }
        }
    }

    struct Offer: Identifiable {
        let source: SavedSource
        let package: Source.Package

        var id: String { "\(source.url) \(package.id)" }
        var iconURL: URL? { source.url(package.iconURL) }
    }

    enum Page: String, CaseIterable {
        case installed = "Installed"
        case sources = "Sources"
    }

    @Published private(set) var addOns = AddOn.atLaunch
    @Published private(set) var sources: [SavedSource]
    @Published private(set) var sourceErrors: [URL: String] = [:]
    @Published private(set) var refreshing: Set<URL> = []
    private var lastRefresh: [URL: Date] = [:]
    /// A package's id, or an imported file's name
    @Published private(set) var installing: String?
    @Published private(set) var downloadProgress: Double?
    @Published var page = Page.installed
    @Published var sourceToAdd: SourceAddress?
    @Published var isShowingError = false
    private(set) var errorMessage = ""
    @Published var isAskingToUninstall = false
    private(set) var addOnToUninstall: AddOn?
    @Published var isAskingToSwitch = false
    /// To enable or disable, and what changes with it
    private(set) var toSwitch: (addOn: AddOn, others: [AddOn])?

    var needsRestart: Bool {
        addOns.contains { restartEffect(on: $0) != nil } || AddOn.atLaunch.contains { old in
            old.isEnabled && !addOns.contains { $0.id == old.id }
        }
    }

    func restartEffect(on addOn: AddOn) -> String? {
        let loaded = AddOn.atLaunch.first { $0.id == addOn.id && $0.isEnabled }
        if !addOn.isEnabled { return loaded == nil ? nil : "Disabled after restart" }
        if loaded == nil { return "Enabled after restart" }
        return loaded == addOn ? nil : "Updates after restart"
    }

    let device = DeviceInfo(osVersion: DeviceInfo.osVersion,
                            kind: UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone")

    /// The source each add-on was installed from
    private var origins: [String: URL]

    private static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Luna", isDirectory: true)
    private static let sourcesFile = folder.appendingPathComponent("Sources.json")
    private static let originsFile = folder.appendingPathComponent("Origins.json")
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()

    private init() {
        sources = Self.read(Self.sourcesFile) ?? [Self.defaultSource].compactMap { $0 }
        origins = Self.read(Self.originsFile) ?? [:]
    }

    static let defaultSource: SavedSource? = {
        let empty = Data(#"{"name": "Luna Add-on", "packages": []}"#.utf8)
        guard let url = URL(string: "https://github.com/NightContainer/nightcontainer.github.io/releases/download/source/source.json"),
              let source = try? Source(json: empty) else { return nil }
        return SavedSource(url: url, source: source)
    }()

    private static func read<T: Decodable>(_ file: URL) -> T? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private static func write<T: Encodable>(_ value: T, to file: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: file, options: .atomic)
    }

    // MARK: Add-ons

    func reload() {
        attempt { addOns = try AddOn.installed() }
        updateBadge()
    }

    /// Asks first if others have to change with it.
    func setEnabled(_ enabled: Bool, _ addOn: AddOn) {
        if enabled, let missing = addOn.dependencies.first(where: { identifier, range in
            !isVersion(self.addOn(identifier)?.version, in: range)
        }) {
            return show(LunaError("\(addOn.name) needs \(name(of: missing.key)) \(missing.value), which isn't installed."))
        }
        let others = enabled ? disabledDependencies(of: addOn) : dependents(of: addOn)
        if others.isEmpty { return setEnabled(enabled, [addOn]) }
        toSwitch = (addOn, others)
        isAskingToSwitch = true
    }

    func setEnabled(_ enabled: Bool, _ addOns: [AddOn]) {
        attempt { for addOn in addOns { try addOn.setEnabled(enabled) } }
        reload()
    }

    private func disabledDependencies(of addOn: AddOn) -> [AddOn] {
        related(to: addOn) { $0.dependencies.keys.compactMap(self.addOn).filter { !$0.isEnabled } }
    }

    /// The enabled add-ons that need it
    func dependents(of addOn: AddOn) -> [AddOn] {
        related(to: addOn) { needed in
            addOns.filter { $0.isEnabled && needed.identifier.map($0.dependencies.keys.contains) == true }
        }
    }

    /// The ones `next` gives for the add-on, for those, and so on
    private func related(to addOn: AddOn, next: (AddOn) -> [AddOn]) -> [AddOn] {
        var found = [addOn], index = 0
        while index < found.count {
            found += next(found[index]).filter { !found.contains($0) }
            index += 1
        }
        return Array(found.dropFirst())
    }

    func askToUninstall(_ addOn: AddOn) {
        addOnToUninstall = addOn
        isAskingToUninstall = true
    }

    func uninstall(_ addOn: AddOn) {
        setEnabled(false, dependents(of: addOn))
        attempt {
            try addOn.delete()
            if let identifier = addOn.identifier { try setOrigin(nil, of: identifier) }
        }
        reload()
    }

    func importFile(_ url: URL) async {
        await install(url.lastPathComponent) {
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            guard let identifier = try await Installer.install(url) else { return nil }
            try self.setOrigin(nil, of: identifier)
            self.reload()
            if let addOn = self.addOn(identifier) {
                try await self.fetch(self.missing(addOn.dependencies, of: addOn.name, identifier, addOn.version ?? "0", from: nil))
            }
            return identifier
        }
    }

    func install(_ version: Source.Version, of offer: Offer) async {
        await install(offer.package.id) {
            let package = offer.package
            if let conflict = self.conflict(of: version, of: package) { throw LunaError(conflict + ".") }
            let missing = try self.missing(version.dependencies ?? [:], of: package.name, package.id, version.version,
                                           from: offer.source.url)
            try await self.fetch(missing + [(version, offer)])
            return offer.package.id
        }
    }

    /// The dependencies to install, each after its own. `version` is what the one that needs them has or will have.
    private func missing(_ dependencies: [String: String], of name: String, _ identifier: String, _ version: String,
                         from source: URL?) throws -> [(Source.Version, Offer)] {
        var found: [(Source.Version, Offer)] = [], planned = [identifier: version], demands: [String: [Demand]] = [:]
        func find(_ dependencies: [String: String], of name: String, from source: URL?) throws {
            for (identifier, range) in dependencies.sorted(by: { $0.key < $1.key }) {
                demands[identifier, default: []].append(Demand(name: name, range: range))
                if isVersion(planned[identifier] ?? addOn(identifier)?.version, in: range) { continue }
                let demands = self.demands(on: identifier, except: Set(planned.keys)) + demands[identifier, default: []]
                guard planned[identifier] == nil,
                      let (version, offer) = dependency(identifier, in: demands.map(\.range), from: source) else {
                    throw LunaError("\(describe(demands, on: identifier)), but your sources have no such version.")
                }
                planned[identifier] = version.version
                try find(version.dependencies ?? [:], of: offer.package.name, from: offer.source.url)
                found.append((version, offer))
            }
        }
        try find(dependencies, of: name, from: source)
        return found
    }

    /// The versions of an add-on that another one works with
    private struct Demand {
        let name: String
        let range: String
    }

    private func demands(on identifier: String, except changing: Set<String> = []) -> [Demand] {
        addOns.filter { !changing.contains($0.identifier ?? "") }.compactMap { addOn in
            addOn.dependencies[identifier].map { Demand(name: addOn.name, range: $0) }
        }
    }

    /// The installed add-ons that don't work with it, as "A needs B <2.0"
    private func conflict(of version: Source.Version, of package: Source.Package) -> String? {
        let broken = demands(on: package.id).filter { !isVersion(version.version, in: $0.range) }
        return broken.isEmpty ? nil : describe(broken, on: package.id)
    }

    private func describe(_ demands: [Demand], on identifier: String) -> String {
        demands.map { "\($0.name) needs \(name(of: identifier)) \($0.range)" }.formatted(.list(type: .and))
    }

    /// The newest in `source` that fits, or else in any
    func dependency(_ identifier: String, in ranges: [String], from source: URL?) -> (version: Source.Version, offer: Offer)? {
        let fitting = offers.filter { $0.package.id == identifier }.compactMap { offer in
            offer.package.newestVersion(for: device, in: ranges).map { (version: $0, offer: offer) }
        }
        return fitting.first { $0.offer.source.url == source }
            ?? fitting.max { isVersion($0.version.version, olderThan: $1.version.version) }
    }

    private func fetch(_ versions: [(Source.Version, Offer)]) async throws {
        defer { downloadProgress = nil }
        for (index, (version, offer)) in versions.enumerated() {
            guard let url = offer.source.url(version.downloadURL) else {
                throw LunaError("The source has an invalid download address.")
            }
            let (file, response) = try await download(url) { (Double(index) + $0) / Double(versions.count) }
            defer { try? FileManager.default.removeItem(at: file) }
            downloadProgress = Double(index + 1) / Double(versions.count)
            try Self.check(response)
            _ = try await Installer.install(file, identifier: offer.package.id, sha256: version.sha256)
            try setOrigin(offer.source.url, of: offer.package.id)
        }
    }

    /// The caller deletes the file. `overall` turns its progress into the whole installation's.
    private func download(_ url: URL, overall: @escaping (Double) -> Double) async throws -> (URL, URLResponse) {
        var observation: NSKeyValueObservation?
        defer { observation?.invalidate() }
        return try await withCheckedThrowingContinuation { continuation in
            let task = session.downloadTask(with: url) { file, response, error in
                guard let file, let response else {
                    return continuation.resume(throwing: error ?? URLError(.unknown))
                }
                // The system deletes it when this returns
                let copy = FileManager.default.temporaryDirectory.appendingPathComponent("Luna-\(UUID().uuidString).zip")
                continuation.resume(with: Result {
                    try FileManager.default.moveItem(at: file, to: copy)
                    return (copy, response)
                })
            }
            observation = task.progress.observe(\.fractionCompleted) { [weak self] progress, _ in
                let fraction = overall(progress.fractionCompleted)
                Task { @MainActor in self?.showProgress(fraction, of: task) }
            }
            task.resume()
        }
    }

    private func showProgress(_ fraction: Double, of task: URLSessionTask) {
        // In steps, as each one redraws the lists
        guard task.state == .running, fraction >= (downloadProgress ?? 0) + 0.02 else { return }
        downloadProgress = fraction
    }

    func installUpdates() async {
        for (_, offer, version) in updates {
            // Another update can have needed it
            if addOn(offer.package.id)?.version == version.version { continue }
            await install(version, of: offer)
            if isShowingError { return }
        }
    }

    func restart() {
        if !LunaRestart() {
            show(LunaError("LiveContainer couldn't restart. Close it in the app switcher and open it again."))
        }
    }

    private func setOrigin(_ source: URL?, of identifier: String) throws {
        guard origins[identifier] != source else { return }
        origins[identifier] = source
        try Self.write(origins, to: Self.originsFile)
    }

    /// `action` returns the add-on's identifier.
    private func install(_ id: String, _ action: () async throws -> String?) async {
        guard installing == nil else { return }
        installing = id
        defer { installing = nil }
        var identifier: String?
        do {
            identifier = try await action()
        } catch {
            show(error)
        }
        reload()
        if let addOn = identifier.flatMap(addOn), addOn.isEnabled { setEnabled(true, disabledDependencies(of: addOn)) }
    }

    func show(_ error: Error) {
        errorMessage = error.localizedDescription
        isShowingError = true
    }

    private func attempt(_ action: () throws -> Void) {
        do {
            try action()
        } catch {
            show(error)
        }
    }

    // MARK: Packages

    var offers: [Offer] {
        sources.flatMap { source in source.source.packages.map { Offer(source: source, package: $0) } }
    }

    func offer(_ identifier: String, from source: URL) -> Offer? {
        sources.first { $0.url == source }.flatMap { source in
            source.source.packages.first { $0.id == identifier }.map { Offer(source: source, package: $0) }
        }
    }

    func offer(for addOn: AddOn) -> Offer? { addOn.identifier.flatMap(newestOffer) }

    /// The newest one in any source. If several have it, the one the add-on came from.
    private func newestOffer(of identifier: String) -> Offer? {
        let origin = origins[identifier]
        return offers.filter { $0.package.id == identifier }.max { a, b in
            let versionA = newestVersion(of: a.package)?.version
            let versionB = newestVersion(of: b.package)?.version
            if isVersion(versionA, olderThan: versionB) { return true }
            return a.source.url != origin && b.source.url == origin && !isVersion(versionB, olderThan: versionA)
        }
    }

    /// The name of the source it came from, or its address if that source was removed
    func origin(of addOn: AddOn) -> String? {
        guard let url = addOn.identifier.flatMap({ origins[$0] }) else { return nil }
        return sources.first { $0.url == url }?.source.name ?? url.absoluteString
    }

    func addOn(_ identifier: String) -> AddOn? {
        addOns.first { $0.identifier == identifier }
    }

    private func name(of identifier: String) -> String {
        addOn(identifier)?.name ?? newestOffer(of: identifier)?.package.name ?? identifier
    }

    /// The newest that the device and the installed add-ons work with
    func newestVersion(of package: Source.Package) -> Source.Version? {
        package.newestVersion(for: device, in: demands(on: package.id).map(\.range))
    }

    func update(for addOn: AddOn, in offer: Offer) -> Source.Version? {
        guard let newest = newestVersion(of: offer.package), isVersion(addOn.version, olderThan: newest.version) else { return nil }
        return newest
    }

    /// Why the newest version isn't offered as an update
    func blockedUpdate(for addOn: AddOn, in offer: Offer) -> String? {
        guard let newest = offer.package.newestVersion(for: device), isVersion(addOn.version, olderThan: newest.version),
              let conflict = conflict(of: newest, of: offer.package) else { return nil }
        return "Version \(newest.version) is available, but \(conflict)."
    }

    /// Why the newest version doesn't run on this device, or the installed one, as a source can raise what it requires
    func unsupported(_ addOn: AddOn, in offer: Offer) -> String? {
        let package = offer.package
        guard let newest = package.newestFirst.first else { return nil }
        let isUpdate = isVersion(addOn.version, olderThan: newest.version)
        guard let version = isUpdate ? newest : package.versions.first(where: { $0.version == addOn.version }),
              !version.supports(device), let requirements = version.requirements else { return nil }
        let text = isUpdate ? "Version \(version.version) is available, but requires \(requirements)."
            : "The source says this version requires \(requirements)."
        return package.newestVersion(for: device) == nil ? text + " If you uninstall it, you can't install it again." : text
    }

    var updates: [(addOn: AddOn, offer: Offer, version: Source.Version)] { updates(for: addOns) }

    func updates(for addOns: [AddOn]) -> [(addOn: AddOn, offer: Offer, version: Source.Version)] {
        addOns.compactMap { addOn in
            guard let offer = offer(for: addOn), let version = update(for: addOn, in: offer) else { return nil }
            return (addOn, offer, version)
        }
    }

    private func updateBadge() {
        let count = updates.count
        LunaSetBadge(count > 0 ? String(count) : nil)
    }

    // MARK: Sources

    /// Only sources that weren't read in the last `maxAge` seconds. Every source if `source` is nil.
    func refreshSourcesIfNeeded(_ source: URL? = nil, maxAge: TimeInterval = 300) async {
        updateBadge()
        await refresh(sources.map(\.url).filter { url in
            (source == nil || url == source) && (lastRefresh[url].map { $0.distance(to: .now) > maxAge } ?? true)
        })
    }

    func addSource(_ address: String) async throws {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text), url.host != nil else { throw LunaError("This isn't a valid address.") }
        let source = try await fetch(url)
        sources.removeAll { $0.url == url }
        sources.append(SavedSource(url: url, source: source))
        sourceErrors[url] = nil
        lastRefresh[url] = Date()
        try saveSources()
        page = .sources
    }

    func removeSource(_ source: SavedSource) {
        sources.removeAll { $0.url == source.url }
        attempt(saveSources)
    }

    /// Every source if `source` is nil.
    func refreshSources(_ source: URL? = nil) async {
        await refresh(source.map { [$0] } ?? sources.map(\.url))
    }

    private func refresh(_ urls: [URL]) async {
        let urls = urls.filter { !refreshing.contains($0) }
        guard !urls.isEmpty else { return }
        refreshing.formUnion(urls)
        // In its own task, as SwiftUI cancels the caller's when the page closes
        await Task {
            await withTaskGroup(of: Void.self) { group in
                for url in urls {
                    group.addTask { await self.readSource(url) }
                }
            }
            attempt(saveSources)
        }.value
    }

    private func readSource(_ url: URL) async {
        defer { refreshing.remove(url) }
        do {
            let source = try await fetch(url)
            guard let index = sources.firstIndex(where: { $0.url == url }) else { return }
            sources[index].source = source
            sourceErrors[url] = nil
            lastRefresh[url] = Date()
        } catch {
            sourceErrors[url] = error.localizedDescription
        }
    }

    private func fetch(_ url: URL) async throws -> Source {
        try Self.checkIsSecure(url)
        let (data, response) = try await session.data(from: url)
        try Self.check(response)
        if let finalURL = response.url { try Self.checkIsSecure(finalURL) }
        return try Source(json: data)
    }

    private func saveSources() throws {
        try Self.write(sources, to: Self.sourcesFile)
        updateBadge()
    }

    /// Downloads are checked against the source, so the source itself must come over https or the local network.
    private static func checkIsSecure(_ url: URL) throws {
        if url.scheme == "https" { return }
        let host = url.host ?? ""
        let isLocal = host == "localhost" || host.hasSuffix(".local") || host.hasPrefix("192.168.") || host.hasPrefix("10.")
        guard url.scheme == "http", isLocal else {
            throw LunaError("A source needs an https address, unless it's in your local network.")
        }
    }

    private static func check(_ response: URLResponse) throws {
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            throw LunaError("The server returned an error (\(status)).")
        }
    }
}
