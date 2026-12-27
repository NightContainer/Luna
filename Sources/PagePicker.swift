import SwiftUI
import UIKit

/// A segmented Picker is 48 points high in iOS 26's navigation bar, which cuts it off while a page slides.
struct PagePicker: UIViewRepresentable {
    @Binding var selection: Library.Page

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = Control(items: Library.Page.allCases.map(\.rawValue))
        control.setTitleTextAttributes([.font: UIFont.systemFont(ofSize: 14, weight: .medium)], for: .normal)
        control.setContentHuggingPriority(.required, for: .vertical)
        control.setContentHuggingPriority(.required, for: .horizontal)
        control.addTarget(context.coordinator, action: #selector(Coordinator.changed), for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.selection = $selection
        let index = Library.Page.allCases.firstIndex(of: selection) ?? 0
        if control.selectedSegmentIndex != index { control.selectedSegmentIndex = index }
    }

    func makeCoordinator() -> Coordinator { Coordinator(selection: $selection) }

    @MainActor
    final class Coordinator: NSObject {
        var selection: Binding<Library.Page>

        init(selection: Binding<Library.Page>) {
            self.selection = selection
        }

        @objc func changed(_ control: UISegmentedControl) {
            selection.wrappedValue = Library.Page.allCases[control.selectedSegmentIndex]
        }
    }

    private final class Control: UISegmentedControl {
        private static let size: CGSize = {
            if #available(iOS 26.0, *) { return CGSize(width: 190, height: 44) }
            return CGSize(width: 190, height: 32)
        }()

        override var intrinsicContentSize: CGSize { Self.size }
        override func sizeThatFits(_ size: CGSize) -> CGSize { Self.size }
    }
}
