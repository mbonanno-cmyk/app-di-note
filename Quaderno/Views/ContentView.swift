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
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    /// Ricorda se ti piace il diario a pagina intera.
    @AppStorage("diaryFullPage") private var diaryFullPage = true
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
                if vault.isShowingToday {
                    ToolbarItem(placement: .primaryAction) {
                        FullPageButton(isFullPage: columnVisibility == .detailOnly) {
                            diaryFullPage = columnVisibility != .detailOnly
                            applyColumnLayout()
                        }
                    }
                } else {
                    ToolbarItem(placement: .primaryAction) {
                        AgendaToggleButton(showAgenda: $showAgenda)
                    }
                }
            }
        }
        .onAppear { applyColumnLayout() }
        .onChange(of: vault.isShowingToday) { applyColumnLayout() }
        .onChange(of: columnVisibility) { _, visibility in
            // Se riapri la barra laterale con il pulsante di sistema, ce lo ricordiamo.
            if vault.isShowingToday { diaryFullPage = visibility == .detailOnly }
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

    /// Nel diario a pagina intera restano solo il foglio del giorno; altrove tutte le colonne.
    private func applyColumnLayout() {
        columnVisibility = (vault.isShowingToday && diaryFullPage) ? .detailOnly : .all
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

/// Nasconde o mostra le colonne a sinistra, per avere la pagina di diario da sola.
/// Su iPhone non serve (si vede già una colonna alla volta), quindi non compare.
struct FullPageButton: View {
    let isFullPage: Bool
    let action: () -> Void

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    var body: some View {
        #if os(iOS)
        if horizontalSizeClass != .compact { button }
        #else
        button
        #endif
    }

    private var button: some View {
        Button(action: action) {
            Label(isFullPage ? "Mostra colonne" : "Pagina intera",
                  systemImage: isFullPage ? "sidebar.left" : "book.pages")
        }
        .keyboardShortcut("d", modifiers: [.command, .shift])
        .help(isFullPage ? "Mostra cartelle e giorni (⇧⌘D)" : "Solo la pagina di diario (⇧⌘D)")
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
