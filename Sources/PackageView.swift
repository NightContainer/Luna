import SwiftUI

struct PackageView: View {
    /// .offered or .installed
    let route: Route
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var library = Library.shared
    @State private var screenshot: Screenshot?

    private struct Screenshot: Identifiable {
        let id: URL
    }

    private var offer: Library.Offer? {
        switch route {
        case .offered(let source, let identifier): return library.offer(identifier, from: source)
        case .installed(let addOn): return library.offer(for: addOn)
        default: return nil
        }
    }

    private var addOn: AddOn? {
        switch route {
        case .offered(_, let identifier): return library.addOn(identifier)
        case .installed(let addOn):
            // An update can have another file name
            return library.addOns.first { $0.id == addOn.id || $0.identifier != nil && $0.identifier == addOn.identifier }
        default: return nil
        }
    }

    var body: some View {
        let offer = offer, addOn = addOn
        let version = offer.flatMap { library.newestVersion(of: $0.package) ?? $0.package.newestFirst.first }
        List {
            // A row would clip the images with its rounded corners
            Section {} header: {
                header(offer, addOn)
                    .textCase(nil)
                    .foregroundStyle(Color.primary)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }

            if let offer, let addOn {
                let warnings = [library.blockedUpdate(for: addOn, in: offer), library.unsupported(addOn, in: offer)].compactMap { $0 }
                ForEach(warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if let addOn, !addOn.isLuna {
                Section {
                    Toggle("Enable", isOn: Binding(get: { addOn.isEnabled }, set: { library.setEnabled($0, addOn) }))
                    if addOn.target == .liveContainer, LunaSettingsPage(addOn.fileName) != nil {
                        RouteLink(route: .settings(addOn)) { Text("Settings") }
                    }
                }
            }

            if let offer {
                Section {
                    if let text = offer.package.longDescription ?? offer.package.description {
                        Text(markdown(text))
                    }
                    if let homepage = offer.source.url(offer.package.homepage), isWeb(homepage) {
                        Link("Website", destination: homepage)
                    }
                }
                if let version { whatsNew(version, offer) }
            }

            Section {
                if let offer {
                    if let size = version?.size { info("Size", ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) }
                    if let requirements = version?.requirements { info("Requires", requirements) }
                    info("Source", offer.source.source.name)
                    if let origin = addOn.flatMap(library.origin), origin != offer.source.source.name {
                        info("Installed From", origin)
                    }
                } else if let addOn {
                    info("File", addOn.id)
                }
                let dependencies = version?.dependencies ?? addOn?.dependencies ?? [:]
                if !dependencies.isEmpty {
                    RouteLink(route: .dependencies(dependencies, source: offer?.source.url)) {
                        info("Dependencies", String(dependencies.count))
                    }
                }
            } footer: {
                footer(offer, addOn, version)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(offer?.package.name ?? addOn?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if !PackageAction.all(offer: offer, addOn: addOn).isEmpty {
                    Menu {
                        PackageActions(offer: offer, addOn: addOn)
                    } label: {
                        Label("Actions", systemImage: "ellipsis")
                    }
                }
            }
        }
        // Keeps descriptions from opening livecontainer:// links
        .environment(\.openURL, OpenURLAction { isWeb($0) ? .systemAction : .discarded })
        .onChange(of: offer == nil && addOn == nil) { isGone in
            if isGone { dismiss() }
        }
        .fullScreenCover(item: $screenshot) { screenshot in
            ScreenshotViewer(urls: (offer?.package.screenshotURLs ?? []).compactMap { offer?.source.url($0) }, selection: screenshot.id)
        }
    }

    private func header(_ offer: Library.Offer?, _ addOn: AddOn?) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let banner = offer.flatMap({ $0.source.url($0.package.bannerURL) }) {
                Color(.secondarySystemFill)
                    .frame(height: 170)
                    .overlay {
                        RemoteImage(urls: [banner], maxSize: 430, contentMode: .fill) { _ in Color.clear }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityHidden(true)
            }
            HStack(spacing: 14) {
                PackageIcon(offer: offer, addOn: addOn, size: 72)
                VStack(alignment: .leading, spacing: 3) {
                    Text(offer?.package.name ?? addOn?.name ?? "")
                        .font(.title2.bold())
                    if let author = offer?.package.author {
                        Text(author)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let offer { PackageButton(offer: offer, isProminent: true) }
            }
            if let offer {
                let screenshots = (offer.package.screenshotURLs ?? []).compactMap { offer.source.url($0) }
                if !screenshots.isEmpty { gallery(screenshots) }
            }
        }
    }

    private func gallery(_ urls: [URL]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                    Button { screenshot = Screenshot(id: url) } label: {
                        RemoteImage(urls: [url], maxSize: 340) { _ in
                            Color(.secondarySystemFill)
                                .frame(width: 157)
                        }
                        .frame(height: 340)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Screenshot \(index + 1)")
                }
            }
        }
    }

    private func whatsNew(_ version: Source.Version, _ offer: Library.Offer) -> some View {
        Section("What's New") {
            VersionSummary(version: version)
            if offer.package.versions.count > 1 {
                RouteLink(route: .versions(source: offer.source.url, identifier: offer.package.id)) {
                    Text("Version History")
                }
            }
        }
    }

    private func info(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name)
            Spacer(minLength: 16)
            Text(value)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func footer(_ offer: Library.Offer?, _ addOn: AddOn?, _ version: Source.Version?) -> some View {
        Text([addOn?.version ?? version?.version, offer?.package.id ?? addOn?.identifier]
            .compactMap { $0 }.joined(separator: " • "))
            .multilineTextAlignment(.center)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 16)
    }

    private func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }

    private func isWeb(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased())
    }
}

struct VersionSummary: View {
    let version: Source.Version

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(version.version)
                    .font(.headline)
                Spacer()
                if let date = version.date.flatMap(Self.date) {
                    Text(date, format: .dateTime.day().month().year())
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if let changelog = version.changelog {
                Text(changelog)
                    .font(.subheadline)
            }
        }
    }

    private static func date(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: text)
    }
}

struct VersionList: View {
    let source: URL
    let identifier: String
    @ObservedObject private var library = Library.shared

    var body: some View {
        List {
            if let offer = library.offer(identifier, from: source) {
                let installed = library.addOn(offer.package.id)
                ForEach(Array(offer.package.newestFirst.enumerated()), id: \.offset) { _, version in
                    Section {
                        VersionSummary(version: version)
                        if installed?.version == version.version {
                            Text("Installed")
                                .foregroundStyle(.secondary)
                        } else if version.supports(library.device) {
                            Button("Install") {
                                Task { await library.install(version, of: offer) }
                            }
                            .disabled(library.installing != nil)
                        } else if let requirements = version.requirements {
                            Text("Requires \(requirements)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Version History")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ScreenshotViewer: View {
    let urls: [URL]
    @State var selection: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            TabView(selection: $selection) {
                ForEach(urls, id: \.self) { url in
                    RemoteImage(urls: [url], maxSize: 960) { isLoading in
                        if isLoading { ProgressView() }
                    }
                    .padding(.horizontal)
                    .tag(url)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: urls.count > 1 ? .always : .never))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .navigationViewStyle(.stack)
    }
}
