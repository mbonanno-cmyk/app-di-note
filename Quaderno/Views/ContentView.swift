import SwiftUI

struct ContentView: View {
    @Environment(VaultStore.self) private var vault

    var body: some View {
        Group {
            if vault.rootURL == nil {
                WelcomeView()
            } else {
                MainSplitView()
            }
        }
        #if os(macOS)
        .frame(minWidth: 860, minHeight: 520)
        #endif
    }
}

/// Le tre colonne: cartelle | note (o giorni) | editor (o vista Oggi),
/// più il pannello agenda a destra quando sei su una nota normale.
struct MainSplitView: View {
    @Environment(VaultStore.self) private var vault
    @Environment(AgendaStore.self) private var agenda
    @Environment(\.scenePhase) private var scenePhase

    #if os(macOS)
    @State private var showAgenda = true
    #else
    @State private var showAgenda = false
    #endif
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    /// Su iPhone l'app si apre direttamente sulla vista Oggi.
    @State private var compactColumn: NavigationSplitViewColumn = .detail

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility, preferredCompactColumn: $compactColumn) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 320)
        } content: {
            Group {
                if vault.isShowingToday {
                    DiaryListView()
                } else {
                    NoteListView(showAgenda: $showAgenda)
                }
            }
            .navigationSplitViewColumnWidth(min: 240, ideal: 300, max: 420)
        } detail: {
            Group {
                if vault.isShowingToday {
                    DailyView(day: vault.selectedDay ?? Calendar.current.startOfDay(for: .now))
                } else if let path = vault.selectedNote {
                    NoteEditorView(path: path)
                        .id(path)
                } else {
                    ContentUnavailableView(
                        "Nessuna nota aperta",
                        systemImage: "doc.text",
                        description: Text("Scegli una nota dall'elenco o creane una nuova.")
                    )
                }
            }
            .toolbar {
                if !vault.isShowingToday {
                    ToolbarItem(placement: .primaryAction) {
                        AgendaToggleButton(showAgenda: $showAgenda)
                    }
                }
            }
        }
        .inspector(isPresented: inspectorBinding) {
            AgendaPanel()
                .inspectorColumnWidth(min: 260, ideal: 300, max: 420)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                vault.rollOverIfNewDay()
                if vault.isShowingToday, let day = vault.selectedDay {
                    agenda.show(day: day)
                }
                Task {
                    await vault.rescan()
                    await agenda.reload()
                }
            }
        }
        .alert("Qualcosa non ha funzionato", isPresented: errorBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(vault.lastError ?? agenda.lastError ?? "")
        }
    }

    /// Nella vista Oggi l'agenda è già sullo schermo: il pannello laterale si nasconde.
    private var inspectorBinding: Binding<Bool> {
        Binding(
            get: { showAgenda && !vault.isShowingToday },
            set: { showAgenda = $0 }
        )
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { vault.lastError != nil || agenda.lastError != nil },
            set: { isPresented in
                if !isPresented {
                    vault.lastError = nil
                    agenda.lastError = nil
                }
            }
        )
    }
}

struct AgendaToggleButton: View {
    @Binding var showAgenda: Bool

    var body: some View {
        Button {
            showAgenda.toggle()
        } label: {
            Label("Agenda", systemImage: "calendar")
        }
        .help("Mostra o nascondi eventi e promemoria")
    }
}
