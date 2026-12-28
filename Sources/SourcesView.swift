import SwiftUI
import UIKit

struct SourcesView: View {
    @ObservedObject private var library = Library.shared
    @AppStorage("SourceSort", store: .luna) private var sort = SourceSort.date
    @AppStorage("SourceSortReversed", store: .luna) private var isReversed = false

    var body: some View {
        List {
            if library.sources.isEmpty {
                Button("Add Source") { library.sourceToAdd = SourceAddress() }
            } else {
                RouteLink(route: .packages(source: nil)) {
                    row(name: "All Packages", detail: nil, count: library.offers.count,
                        isRefreshing: !library.refreshing.isEmpty) {
                        Image(systemName: "square.grid.2x2.fill")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundStyle(.tint)
                    }
                }
                .contextMenu { RefreshButton(source: nil) }
                Section {
                    ForEach(sort.sort(library.sources, reversed: isReversed)) { source in
                        RouteLink(route: .packages(source: source.url)) {
                            sourceRow(source)
                        }
                        .contextMenu { SourceActions(source: source) }
                        .swipeActions {
                            Button(role: .destructive) { library.removeSource(source) } label: { Label("Remove", systemImage: "trash") }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable { await library.refreshSources() }
    }

    private func sourceRow(_ source: Library.SavedSource) -> some View {
        row(name: source.source.name, detail: source.url.host, count: source.source.packages.count,
            isRefreshing: library.refreshing.contains(source.url), hasError: library.sourceErrors[source.url] != nil) {
            RemoteImage(urls: [source.url(source.source.iconURL)].compactMap { $0 }, maxSize: 40) { _ in
                Image(systemName: "globe")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func row<Icon: View>(name: String, detail: String?, count: Int, isRefreshing: Bool, hasError: Bool = false,
                                 @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 12) {
            icon()
                .iconShape(size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if isRefreshing {
                ProgressView()
            } else if hasError {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Couldn't refresh")
            }
            Text(String(count))
                .foregroundStyle(.secondary)
        }
    }
}

private struct SourceActions: View {
    let source: Library.SavedSource
    var willRemove: () -> Void = {}

    var body: some View {
        RefreshButton(source: source.url)
        Button { UIPasteboard.general.string = source.url.absoluteString } label: {
            Label("Copy Address", systemImage: "doc.on.doc")
        }
        Button(role: .destructive) {
            willRemove()
            Library.shared.removeSource(source)
        } label: {
            Label("Remove Source", systemImage: "trash")
        }
    }
}

private struct RefreshButton: View {
    let source: URL?

    var body: some View {
        Button { Task { await Library.shared.refreshSources(source) } } label: {
            Label("Refresh", systemImage: "arrow.clockwise")
        }
    }
}

struct PackageList: View {
    let source: URL?
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var library = Library.shared
    @State private var query = ""
    @AppStorage private var sort: PackageSort
    @AppStorage private var isReversed: Bool

    init(source: URL?) {
        self.source = source
        let key = source == nil ? "AllPackagesSort" : "PackageSort"
        _sort = AppStorage(wrappedValue: .name, key, store: .luna)
        _isReversed = AppStorage(wrappedValue: false, key + "Reversed", store: .luna)
    }

    private var title: String { source == nil ? "All Packages" : saved?.source.name ?? "" }
    private var isRefreshing: Bool { source.map(library.refreshing.contains) ?? !library.refreshing.isEmpty }

    private var saved: Library.SavedSource? { library.sources.first { $0.url == source } }

    private var offers: [Library.Offer] {
        let offers = library.offers
            .filter { source == nil || $0.source.url == source }
            .filter { offer in
                query.isEmpty || [offer.package.name, offer.package.author, offer.package.description].contains {
                    $0?.localizedStandardContains(query) == true
                }
            }
        return sort.sort(offers, reversed: isReversed)
    }

    var body: some View {
        List {
            if query.isEmpty, let source, let error = library.sourceErrors[source] {
                Label("Couldn't refresh: \(error)", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section {
                ForEach(offers) { offer in
                    OfferRow(offer: offer)
                }
            } header: {
                if query.isEmpty, let description = saved?.source.description {
                    Text(description)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query)
        .refreshable { await library.refreshSources() }
        .task { await library.refreshSourcesIfNeeded(source, maxAge: 30) }
        .toolbar {
            ToolbarItem(placement: .principal) {
                // Padded on both sides, so the spinner doesn't move the title
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .padding(.horizontal, 28)
                    .overlay(alignment: .trailing) {
                        if isRefreshing { ProgressView() }
                    }
            }
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                SortMenu(options: PackageSort.allCases.filter { source == nil || $0 != .source }, sort: $sort,
                         isReversed: $isReversed)
                if let saved {
                    Menu {
                        SourceActions(source: saved) { dismiss() }
                    } label: {
                        Label("Source Options", systemImage: "ellipsis")
                    }
                }
            }
        }
    }
}

private struct OfferRow: View {
    let offer: Library.Offer
    @ObservedObject private var library = Library.shared

    var body: some View {
        let route = Route.offered(source: offer.source.url, identifier: offer.package.id)
        RouteLink(route: route) {
            HStack(spacing: 12) {
                PackageIcon(offer: offer, addOn: nil, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(offer.package.name)
                    if let detail = offer.package.description ?? offer.package.author {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
                PackageButton(offer: offer)
            }
        }
        .packageMenu(route, offer: offer, addOn: library.addOn(offer.package.id))
    }
}

struct DependencyList: View {
    let dependencies: [String: String]
    let source: URL?
    @ObservedObject private var library = Library.shared

    var body: some View {
        List(dependencies.sorted { $0.key < $1.key }, id: \.key) { identifier, range in
            if let offer = library.dependency(identifier, in: [range], from: source)?.offer {
                OfferRow(offer: offer)
            } else if let addOn = library.addOn(identifier) {
                RouteLink(route: .installed(addOn)) {
                    HStack(spacing: 12) {
                        PackageIcon(offer: nil, addOn: addOn, size: 48)
                        Text(addOn.name)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(identifier)
                    Text("\(range) isn't in your sources")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Dependencies")
        .navigationBarTitleDisplayMode(.inline)
    }
}
