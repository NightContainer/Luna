import SwiftUI

extension UserDefaults {
    static let luna = UserDefaults(suiteName: "com.nightcontainer.luna")!
}

enum InstalledSort: String, CaseIterable {
    case name = "Name"
    case date = "Date Installed"
    case state = "Status"

    func sort(_ addOns: [AddOn], reversed: Bool) -> [AddOn] {
        var sorted = addOns.sorted { $0.name.isBefore($1.name) }
        switch self {
        case .name: break
        case .date: sorted.sort { $0.installDate > $1.installDate }
        case .state: sorted.sort { $0.isEnabled && !$1.isEnabled }
        }
        return reversed ? sorted.reversed() : sorted
    }
}

enum PackageSort: String, CaseIterable {
    case name = "Name"
    case date = "Last Updated"
    case author = "Author"
    case source = "Source"

    func sort(_ offers: [Library.Offer], reversed: Bool) -> [Library.Offer] {
        var sorted = offers.sorted { $0.package.name.isBefore($1.package.name) }
        switch self {
        case .name: break
        case .date: sorted.sort { ($0.package.lastUpdated ?? "") > ($1.package.lastUpdated ?? "") }
        case .author: sorted.sort { ($0.package.author ?? "").isBefore($1.package.author ?? "") }
        case .source: sorted.sort { $0.source.source.name.isBefore($1.source.source.name) }
        }
        return reversed ? sorted.reversed() : sorted
    }
}

enum SourceSort: String, CaseIterable {
    case date = "Date Added"
    case name = "Name"
    case packages = "Packages"

    func sort(_ sources: [Library.SavedSource], reversed: Bool) -> [Library.SavedSource] {
        var sorted = sources
        switch self {
        case .date: break
        case .name: sorted.sort { $0.source.name.isBefore($1.source.name) }
        case .packages: sorted.sort { $0.source.packages.count > $1.source.packages.count }
        }
        return reversed ? sorted.reversed() : sorted
    }
}

private extension String {
    func isBefore(_ other: String) -> Bool { localizedStandardCompare(other) == .orderedAscending }
}

struct SortMenu<Sort: RawRepresentable & Hashable>: View where Sort.RawValue == String {
    let options: [Sort]
    @Binding var sort: Sort
    @Binding var isReversed: Bool

    var body: some View {
        Menu {
            Picker("Sort By", selection: $sort) {
                ForEach(options, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.inline)
            Toggle("Reverse Order", isOn: $isReversed)
        } label: {
            Label("Sort", systemImage: "arrow.up.arrow.down")
        }
    }
}
