import SwiftUI

struct SettingsView: View {
    let folderAccess: FolderAccess
    var statsStore: StatsStore?
    var statsNameResolver: ((String) -> String)?

    @Environment(\.dismiss) private var dismiss
    @State private var isPresentingFolderPicker = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Library") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Path")
                            .font(.caption)
                            .foregroundStyle(PrydaTheme.inkDim)

                        Text(libraryPath)
                            .font(.callout.monospaced())
                            .foregroundStyle(PrydaTheme.ink)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 4)

                    Button {
                        isPresentingFolderPicker = true
                    } label: {
                        Label("Choose Folder", systemImage: "folder")
                    }
                }

                if let statsStore, let statsNameResolver {
                    Section {
                        NavigationLink {
                            StatsView(store: statsStore, nameResolver: statsNameResolver)
                        } label: {
                            Label("Listening Stats", systemImage: "chart.bar.fill")
                        }
                    }
                }

                if let errorMessage = folderAccess.lastErrorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(PrydaTheme.background)
            .foregroundStyle(PrydaTheme.ink)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .tint(PrydaTheme.accent)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $isPresentingFolderPicker) {
            FolderPickerView(folderAccess: folderAccess)
        }
    }

    private var libraryPath: String {
        folderAccess.selectedFolderURL?.path(percentEncoded: false) ?? "No folder selected"
    }
}

#Preview {
    SettingsView(folderAccess: FolderAccess())
}
