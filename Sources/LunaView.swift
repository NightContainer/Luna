import SwiftUI
import UniformTypeIdentifiers

struct LunaView: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var library = Library.shared
    @State private var isRestarting = false

    var body: some View {
        VStack(spacing: 0) {
            LunaNavigation {
                RootPage()
            }

            if library.needsRestart {
                HStack {
                    Text("Restart to apply changes")
                    Spacer()
                    Button("Restart") { isRestarting = true }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .disabled(library.installing != nil)
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
                .background(.bar)
            }
        }
        .task {
            library.reload()
            await library.refreshSourcesIfNeeded()
        }
        .onChange(of: scenePhase) { phase in
            guard phase == .active else { return }
            library.reload()
            Task { await library.refreshSourcesIfNeeded() }
        }
        .onChange(of: library.page) { _ in
            Task { await library.refreshSourcesIfNeeded() }
        }
        .sheet(item: $library.sourceToAdd) { address in
            AddSourceView(address: address.text)
        }
        .alert("Restart LiveContainer?", isPresented: $isRestarting) {
            Button("Restart") { library.restart() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Apps running in it will close.")
        }
        .alert(library.errorMessage, isPresented: $library.isShowingError) {}
        .alert("Uninstall \(library.addOnToUninstall?.name ?? "")?", isPresented: $library.isAskingToUninstall,
               presenting: library.addOnToUninstall) { addOn in
            Button("Uninstall", role: .destructive) { library.uninstall(addOn) }
            Button("Cancel", role: .cancel) {}
        } message: { addOn in
            if addOn.isLuna {
                Text("Your other add-ons won't get updates. To get Luna back, you'll have to install it by hand.")
            } else {
                let others = library.dependents(of: addOn)
                if !others.isEmpty { Text("This also disables \(names(others)).") }
            }
        }
        .alert("\(library.toSwitch?.addOn.isEnabled == true ? "Disable" : "Enable") \(library.toSwitch?.addOn.name ?? "")?",
               isPresented: $library.isAskingToSwitch, presenting: library.toSwitch) { addOn, others in
            Button(addOn.isEnabled ? "Disable" : "Enable") { library.setEnabled(!addOn.isEnabled, [addOn] + others) }
            Button("Cancel", role: .cancel) {}
        } message: { addOn, others in
            Text("This also \(addOn.isEnabled ? "disables" : "enables") \(names(others)).")
        }
    }

    private func names(_ addOns: [AddOn]) -> String { addOns.map(\.name).formatted(.list(type: .and)) }
}

private struct RootPage: View {
    @ObservedObject private var library = Library.shared
    @State private var isImporting = false
    @AppStorage("InstalledSort", store: .luna) private var installedSort = InstalledSort.name
    @AppStorage("InstalledSortReversed", store: .luna) private var isInstalledReversed = false
    @AppStorage("SourceSort", store: .luna) private var sourceSort = SourceSort.date
    @AppStorage("SourceSortReversed", store: .luna) private var isSourceReversed = false

    private static let importTypes: [UTType] = [.zip, .framework] + [UTType(filenameExtension: "dylib")].compactMap { $0 }

    var body: some View {
        ZStack {
            switch library.page {
            case .installed: InstalledView()
            case .sources: SourcesView()
            }
        }
        .navigationTitle("Luna")
        .navigationBarTitleDisplayMode(.inline)
        // Shared by both pages, or its changes wouldn't animate
        .toolbar {
            ToolbarItem(placement: .principal) {
                PagePicker(selection: $library.page)
                    .fixedSize()
                    .padding(.horizontal, 4)
            }
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                switch library.page {
                case .installed:
                    SortMenu(options: InstalledSort.allCases, sort: $installedSort, isReversed: $isInstalledReversed)
                case .sources:
                    SortMenu(options: SourceSort.allCases, sort: $sourceSort, isReversed: $isSourceReversed)
                }
                Button(action: add) {
                    // Not for an update, whose row shows it
                    if library.page == .installed, let installing = library.installing,
                       !library.addOns.contains(where: { $0.identifier == installing }) {
                        ProgressView()
                    } else {
                        addLabel
                    }
                }
                .disabled(library.page == .installed && library.installing != nil)
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: Self.importTypes) { result in
            switch result {
            case .success(let url): Task { await library.importFile(url) }
            case .failure(let error): library.show(error)
            }
        }
    }

    private func add() {
        switch library.page {
        case .installed: isImporting = true
        case .sources: library.sourceToAdd = SourceAddress()
        }
    }

    @ViewBuilder
    private var addLabel: some View {
        let isInstalled = library.page == .installed
        let label = Label(isInstalled ? "Import File" : "Add Source", systemImage: isInstalled ? "square.and.arrow.down" : "plus")
        if #available(iOS 17.0, *) {
            label
                .contentTransition(.symbolEffect(.replace))
                .animation(.default, value: library.page)
        } else {
            label
        }
    }
}
