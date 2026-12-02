import SwiftUI
import UniformTypeIdentifiers

/// Prima schermata: scegli la cartella dove vivono le note.
struct WelcomeView: View {
    @Environment(VaultStore.self) private var vault
    @State private var showImporter = false

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "text.book.closed")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.tint)

            Text("Benvenuto in Quaderno")
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)

            Text("Le tue note sono semplici file Markdown dentro una cartella che scegli tu. Restano tuoi, anche senza questa app.\n\nPer averle su iPhone e Mac, scegli una cartella dentro **iCloud Drive**.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)

            Button {
                showImporter = true
            } label: {
                Label("Scegli cartella", systemImage: "folder")
                    .padding(.horizontal, 8)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result {
                vault.openFolder(url)
            }
        }
    }
}
