import SwiftUI
import UIKit

// LunaMain.m calls these on the main thread.

@_cdecl("LunaDidLoad")
func lunaDidLoad() {
    _ = AddOn.atLaunch
}

@_cdecl("LunaDidStart")
func lunaDidStart() {
    Task { @MainActor in
        await Library.shared.refreshSourcesIfNeeded()
    }
}

@_cdecl("LunaMakeViewController")
func makeLunaViewController() -> Unmanaged<UIViewController> {
    MainActor.assumeIsolated {
        Unmanaged.passRetained(UIHostingController(rootView: LunaView())).autorelease()
    }
}

@_cdecl("LunaOpenSourceLink")
func openSourceLink(_ link: NSURL) {
    let query = URLComponents(url: link as URL, resolvingAgainstBaseURL: false)?.queryItems
    guard let address = query?.first(where: { $0.name == "url" })?.value else { return }
    MainActor.assumeIsolated {
        Library.shared.page = .sources
        Library.shared.sourceToAdd = SourceAddress(text: address)
    }
}
