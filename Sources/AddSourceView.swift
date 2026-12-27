import SwiftUI

struct AddSourceView: View {
    @Environment(\.dismiss) private var dismiss
    @State var address: String
    @State private var isAdding = false
    @State private var errorMessage: String?
    @ObservedObject private var library = Library.shared

    private static let icon = Bundle(for: LunaBundleToken.self).url(forResource: "Icon", withExtension: "png")

    private var suggestion: Library.SavedSource? {
        Library.defaultSource.flatMap { source in
            library.sources.contains { $0.url == source.url } ? nil : source
        }
    }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    TextField("https://", text: $address)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .disabled(isAdding)
                        .onSubmit(add)
                } footer: {
                    Text("Add-ons can do anything LiveContainer can, including reading your apps' data.")
                }
                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
                if let suggestion {
                    Section("Suggested") {
                        Button {
                            address = suggestion.url.absoluteString
                            add()
                        } label: {
                            HStack(spacing: 12) {
                                RemoteImage(urls: [Self.icon].compactMap { $0 }, maxSize: 40) { _ in Color.clear }
                                    .iconShape(size: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(suggestion.source.name)
                                        .foregroundStyle(Color.primary)
                                    Text(suggestion.url.absoluteString)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .disabled(isAdding)
                    }
                }
            }
            .navigationTitle("Add Source")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isAdding {
                        ProgressView()
                    } else {
                        Button("Add", action: add)
                            .disabled(address.isEmpty)
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func add() {
        guard !isAdding else { return }
        isAdding = true
        errorMessage = nil
        Task {
            do {
                try await Library.shared.addSource(address)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            isAdding = false
        }
    }
}
