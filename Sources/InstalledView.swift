import SwiftUI

struct InstalledView: View {
    @ObservedObject private var library = Library.shared
    @AppStorage("InstalledSort", store: .luna) private var sort = InstalledSort.name
    @AppStorage("InstalledSortReversed", store: .luna) private var isReversed = false

    var body: some View {
        let addOns = sort.sort(library.addOns, reversed: isReversed)
        let updates = library.updates(for: addOns)
        List {
            if !updates.isEmpty {
                Section {
                    ForEach(updates, id: \.addOn.id) { update in
                        row(update.addOn, update: (update.offer, update.version))
                    }
                } header: {
                    HStack {
                        Text("Updates")
                        Spacer()
                        Button("Update All") {
                            Task { await library.installUpdates() }
                        }
                        .font(.footnote)
                        .disabled(library.installing != nil)
                    }
                }
            }
            Section {
                ForEach(addOns.filter { addOn in !updates.contains { $0.addOn == addOn } }) { addOn in
                    row(addOn)
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            library.reload()
            await library.refreshSources()
        }
    }

    private func row(_ addOn: AddOn, update: (offer: Library.Offer, version: Source.Version)? = nil) -> some View {
        let offer = library.offer(for: addOn)
        let version = addOn.version.map { version in update.map { "\(version) → \($0.version.version)" } ?? version }
        return RouteLink(route: .installed(addOn)) {
            HStack(spacing: 12) {
                PackageIcon(offer: offer, addOn: addOn, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(addOn.name)
                    if let author = offer?.package.author {
                        Text(author)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 0) {
                        if let version {
                            Text(version)
                                .layoutPriority(1)
                        }
                        if let identifier = addOn.identifier {
                            Text(version == nil ? identifier : " • " + identifier)
                                .truncationMode(.tail)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                Spacer()
                if let installing = library.installing, installing == addOn.identifier {
                    InstallProgress()
                } else if let update {
                    PackageButton(offer: update.offer)
                } else if let effect = library.restartEffect(on: addOn) {
                    RestartLabel(effect)
                } else if !addOn.isEnabled {
                    Text("Disabled")
                        .foregroundStyle(.secondary)
                } else if let offer, library.blockedUpdate(for: addOn, in: offer) != nil {
                    Text("Update Blocked")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .opacity(addOn.isEnabled ? 1 : 0.6)
        }
        .packageMenu(.installed(addOn), offer: offer, addOn: addOn)
        .swipeActions(edge: .trailing) {
            Button { library.askToUninstall(addOn) } label: { Label("Uninstall", systemImage: "trash") }
                .tint(.red)
        }
        .swipeActions(edge: .leading) {
            if !addOn.isLuna {
                Button { library.setEnabled(!addOn.isEnabled, addOn) } label: {
                    Label(addOn.isEnabled ? "Disable" : "Enable", systemImage: "power")
                }
                .tint(addOn.isEnabled ? .gray : .green)
            }
        }
    }
}
