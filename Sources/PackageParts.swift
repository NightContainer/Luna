import SwiftUI
import UIKit

struct PackageButton: View {
    let offer: Library.Offer
    var isProminent = false
    @ObservedObject private var library = Library.shared

    var body: some View {
        let addOn = library.addOn(offer.package.id)
        if library.installing == offer.package.id {
            InstallProgress()
        } else if let addOn {
            if let version = library.update(for: addOn, in: offer) {
                button("Update", version)
            } else if let effect = library.restartEffect(on: addOn) {
                RestartLabel(effect)
                    .padding(.trailing, 12)
            } else {
                status(library.blockedUpdate(for: addOn, in: offer) == nil ? "Installed" : "Update Blocked")
            }
        } else if let version = library.newestVersion(of: offer.package) ?? offer.package.newestVersion(for: library.device) {
            button("Get", version)
        } else {
            status("Not Supported")
        }
    }

    @ViewBuilder
    private func button(_ title: String, _ version: Source.Version) -> some View {
        let button = Button {
            Task { await library.install(version, of: offer) }
        } label: {
            Text(title)
                .fontWeight(.semibold)
        }
        .buttonBorderShape(.capsule)
        .disabled(library.installing != nil)
        if isProminent {
            button.buttonStyle(.borderedProminent)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    private func status(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            // In line with a button's title
            .padding(.trailing, 12)
    }
}

struct RestartLabel: View {
    private let effect: String

    init(_ effect: String) {
        self.effect = effect
    }

    var body: some View {
        Text(effect)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 84, alignment: .trailing)
    }
}

struct PackageAction: Identifiable {
    let title: String
    let systemImage: String
    var isDestructive = false
    var isDisabled = false
    let perform: () -> Void

    var id: String { title }

    @MainActor
    static func all(offer: Library.Offer?, addOn: AddOn?) -> [PackageAction] {
        let library = Library.shared
        let isBusy = library.installing != nil
        var actions: [PackageAction] = []

        func install(_ title: String, _ systemImage: String, _ version: Source.Version, _ offer: Library.Offer) {
            actions.append(PackageAction(title: title, systemImage: systemImage, isDisabled: isBusy) {
                Task { await library.install(version, of: offer) }
            })
        }

        if let offer {
            if let addOn {
                if let version = library.update(for: addOn, in: offer) {
                    install("Update", "arrow.up.circle", version, offer)
                }
                if let version = offer.package.versions.first(where: { $0.version == addOn.version }), version.supports(library.device) {
                    install("Reinstall", "arrow.clockwise", version, offer)
                }
            } else if let version = library.newestVersion(of: offer.package) ?? offer.package.newestVersion(for: library.device) {
                install("Get", "arrow.down.circle", version, offer)
            }
        }
        if let addOn, !addOn.isLuna {
            actions.append(PackageAction(title: addOn.isEnabled ? "Disable" : "Enable", systemImage: "power", isDisabled: isBusy) {
                library.setEnabled(!addOn.isEnabled, addOn)
            })
        }
        if let addOn {
            actions.append(PackageAction(title: "Uninstall", systemImage: "trash", isDestructive: true, isDisabled: isBusy) {
                library.askToUninstall(addOn)
            })
        }
        return actions
    }
}

struct PackageActions: View {
    let offer: Library.Offer?
    let addOn: AddOn?
    @ObservedObject var library = Library.shared

    var body: some View {
        ForEach(PackageAction.all(offer: offer, addOn: addOn)) { action in
            Button(role: action.isDestructive ? .destructive : nil, action: action.perform) {
                Label(action.title, systemImage: action.systemImage)
            }
            .disabled(action.isDisabled)
        }
    }
}

struct InstallProgress: View {
    @ObservedObject private var library = Library.shared

    var body: some View {
        if let progress = library.downloadProgress, progress < 1 {
            ZStack {
                Circle()
                    .stroke(Color(.systemFill), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.15), value: progress)
            }
            .frame(width: 22, height: 22)
            .accessibilityElement()
            .accessibilityLabel("Downloading")
            .accessibilityValue(Text(progress, format: .percent.precision(.fractionLength(0))))
        } else {
            ProgressView()
        }
    }
}

struct PackageIcon: View {
    let offer: Library.Offer?
    let addOn: AddOn?
    let size: CGFloat

    var body: some View {
        RemoteImage(urls: [offer?.iconURL, addOn?.iconURL].compactMap { $0 }, maxSize: size) { isLoading in
            if !isLoading, let placeholder = Self.placeholder {
                Image(uiImage: placeholder)
                    .resizable()
            }
        }
        .iconShape(size: size)
    }

    private static let placeholder = Bundle(for: LunaBundleToken.self).url(forResource: "Placeholder", withExtension: "png")
        .flatMap { UIImage(contentsOfFile: $0.path) }
}

extension View {
    func iconShape(size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        return frame(width: size, height: size)
            .background(Color(.secondarySystemFill))
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5) }
            .accessibilityHidden(true)
    }
}
