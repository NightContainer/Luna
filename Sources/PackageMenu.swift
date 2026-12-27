import SwiftUI
import UIKit

extension View {
    /// `page` is previewed, and opened by tapping the preview.
    @ViewBuilder
    func packageMenu(_ page: Route, offer: Library.Offer?, addOn: AddOn?) -> some View {
        if #available(iOS 16.0, *) {
            background(RowMenu(page: page) { PackageAction.all(offer: offer, addOn: addOn) })
        } else {
            contextMenu { PackageActions(offer: offer, addOn: addOn) }
        }
    }
}

/// UIKit's menu on the row's cell, as SwiftUI's can't tell when its preview is tapped
@available(iOS 16.0, *)
private struct RowMenu: UIViewRepresentable {
    let page: Route
    let actions: () -> [PackageAction]

    func makeUIView(context: Context) -> CellFinder {
        CellFinder(interaction: UIContextMenuInteraction(delegate: context.coordinator))
    }

    func updateUIView(_ view: CellFinder, context: Context) {
        context.coordinator.menu = self
        context.coordinator.openRoute = context.environment.openRoute
    }

    func makeCoordinator() -> Coordinator { Coordinator(menu: self) }

    final class CellFinder: UIView {
        private let interaction: UIContextMenuInteraction

        init(interaction: UIContextMenuInteraction) {
            self.interaction = interaction
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            let cell = window == nil ? nil : sequence(first: self as UIView, next: \.superview).first { $0 is UICollectionViewCell }
            guard interaction.view !== cell else { return }
            interaction.view?.removeInteraction(interaction)
            cell?.addInteraction(interaction)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIContextMenuInteractionDelegate {
        var menu: RowMenu
        var openRoute: (Route) -> Void = { _ in }

        init(menu: RowMenu) {
            self.menu = menu
        }

        func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                    configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
            let page = menu.page, actions = menu.actions()
            return UIContextMenuConfiguration(identifier: nil) {
                let controller = UIHostingController(rootView: PackageView(route: page))
                controller.preferredContentSize = CGSize(width: 340, height: 460)
                return controller
            } actionProvider: { _ in
                actions.isEmpty ? nil : UIMenu(children: actions.map { action in
                    var attributes: UIMenuElement.Attributes = []
                    if action.isDestructive { attributes.insert(.destructive) }
                    if action.isDisabled { attributes.insert(.disabled) }
                    return UIAction(title: action.title, image: UIImage(systemName: action.systemImage), attributes: attributes) { _ in
                        action.perform()
                    }
                })
            }
        }

        func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configuration: UIContextMenuConfiguration,
                                    highlightPreviewForItemWithIdentifier identifier: any NSCopying) -> UITargetedPreview? {
            guard let cell = interaction.view, cell.window != nil else { return nil }
            let parameters = UIPreviewParameters()
            parameters.backgroundColor = .secondarySystemGroupedBackground
            parameters.visiblePath = UIBezierPath(roundedRect: cell.bounds, cornerRadius: 20)
            return UITargetedPreview(view: cell, parameters: parameters)
        }

        func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                    willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration,
                                    animator: any UIContextMenuInteractionCommitAnimating) {
            let route = menu.page, openRoute = openRoute
            animator.preferredCommitStyle = .pop
            animator.addCompletion {
                // The preview has already grown into the page
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { openRoute(route) }
            }
        }
    }
}
