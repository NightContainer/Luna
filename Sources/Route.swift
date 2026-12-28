import SwiftUI

enum Route: Hashable {
    /// nil for every source's
    case packages(source: URL?)
    case offered(source: URL, identifier: String)
    case installed(AddOn)
    case versions(source: URL, identifier: String)
    case settings(AddOn)
    /// The versions of each, by id. `source` is the one of the package that needs them.
    case dependencies([String: String], source: URL?)
}

struct RouteView: View {
    let route: Route

    var body: some View {
        switch route {
        case .packages(let source): PackageList(source: source)
        case .offered, .installed: PackageView(route: route)
        case .versions(let source, let identifier): VersionList(source: source, identifier: identifier)
        case .settings(let addOn): SettingsPage(addOn: addOn).ignoresSafeArea(.container)
        case .dependencies(let dependencies, let source): DependencyList(dependencies: dependencies, source: source)
        }
    }
}

private struct SettingsPage: UIViewControllerRepresentable {
    let addOn: AddOn

    func makeUIViewController(context: Context) -> UIViewController {
        LunaSettingsPage(addOn.fileName)?() ?? UIViewController()
    }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

/// NavigationView's links stop responding after going back, so it's only used on iOS 15.
struct LunaNavigation<Root: View>: View {
    @State private var path: [Route] = []
    @ViewBuilder let root: () -> Root

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack(path: $path) {
                root()
                    .navigationDestination(for: Route.self) { RouteView(route: $0) }
            }
            .environment(\.openRoute) { path.append($0) }
        } else {
            NavigationView { root() }
                .navigationViewStyle(.stack)
        }
    }
}

struct RouteLink<Label: View>: View {
    let route: Route
    @ViewBuilder let label: () -> Label

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationLink(value: route, label: label)
        } else {
            NavigationLink { RouteView(route: route) } label: { label() }
        }
    }
}

private struct OpenRouteKey: EnvironmentKey {
    static let defaultValue: (Route) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Pushes a page (iOS 16 and later)
    var openRoute: (Route) -> Void {
        get { self[OpenRouteKey.self] }
        set { self[OpenRouteKey.self] = newValue }
    }
}
