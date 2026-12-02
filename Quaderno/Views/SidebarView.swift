import SwiftUI
import UniformTypeIdentifiers

/// Colonna di sinistra: "Tutte le note" e l'albero delle cartelle.
struct SidebarView: View {
    @Environment(VaultStore.self) private var vault
    @State private var showImporter = false

    var body: some View {
        @Bindable var vault = vault

        List(selection: $vault.sidebarSelection) {
            Section {
                Label("Oggi", systemImage: "sun.max")
                    .tag(SidebarItem.today)
                Label("Tutte le note", systemImage: "tray.full")
                    .tag(SidebarItem.allNotes)
            }

            Section("Cartelle") {
                if let rootPath = vault.rootPath {
                    Label(vault.rootName, systemImage: "house")
                        .tag(SidebarItem.folder(rootPath))
                }
                OutlineGroup(vault.folders, children: \.children) { folder in
                    Label(folder.name, systemImage: "folder")
                        .tag(SidebarItem.folder(folder.path))
                }
            }
        }
        .navigationTitle("Quaderno")
        .toolbar {
            ToolbarItem {
                Menu {
                    Button {
                        vault.createFolder()
                    } label: {
                        Label("Nuova cartella", systemImage: "folder.badge.plus")
                    }
                    Button {
                        Task { await vault.rescan() }
                    } label: {
                        Label("Aggiorna", systemImage: "arrow.clockwise")
                    }
                    Divider()
                    Button {
                        showImporter = true
                    } label: {
                        Label("Cambia cartella…", systemImage: "folder")
                    }
                } label: {
                    Label("Altro", systemImage: "ellipsis.circle")
                }
            }
        }
        .refreshable { await vault.rescan() }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result {
                vault.openFolder(url)
            }
        }
    }
}
