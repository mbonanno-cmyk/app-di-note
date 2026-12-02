import SwiftUI

@main
struct QuadernoApp: App {
    @State private var vault = VaultStore()
    @State private var agenda = AgendaStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(vault)
                .environment(agenda)
        }
        #if os(macOS)
        .defaultSize(width: 1240, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Nuova nota") { vault.createNote() }
                    .keyboardShortcut("n", modifiers: .command)
                    .disabled(vault.rootURL == nil)
                Button("Nuova cartella") { vault.createFolder() }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .disabled(vault.rootURL == nil)
            }
        }
        #endif
    }
}
