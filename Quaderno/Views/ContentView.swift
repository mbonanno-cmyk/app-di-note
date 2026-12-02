import SwiftUI

struct ContentView: View {
    @Environment(VaultStore.self) private var vault

    var body: some View {
        Group {
            if vault.rootURL == nil {
                WelcomeView()
            } else {
                MainView()
            }
        }
        #if os(macOS)
        .frame(minWidth: 860, minHeight: 520)
        #endif
    }
}

/// Sceglie tra la pagina di diario a schermo intero e la vista a colonne.
/// (La pagina intera è una schermata separata: nascondere le colonne via codice
/// su Mac a volte le fa riapparire vuote.)
struct MainView: View {
    @Environment(VaultStore.self) private var vault
    @Environment(AgendaStore.self) private var agenda
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    /// Ricorda se ti piace il diario a pagina intera.
    @AppStorage("diaryFullPage") private var diaryFullPage = true

    private var canUseFullPage: Bool {
        #if os(iOS)
        horizontalSizeClass != .compact
        #else
        true
        #endif
    }

    var body: some View {
        Group {
            if vault.isShowingToday && diaryFullPage && canUseFullPage {
                NavigationStack {
                    DailyView(day: vault.selectedDay ?? Calendar.current.startOfDay(for: .now))
                        .toolbar {
                            ToolbarItem(placement: .primaryAction) {
                                FullPageButton(isFullPage: true) { diaryFullPage = false }
                            }
                        }
                }
            } else {
                MainSplitView(diaryFullPage: $diaryFullPage)
            }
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

/// Le tre colonne: cartelle | note (o giorni) | editor (o vista Oggi),
/// più il pannello agenda a destra quando sei su una nota normale.
struct MainSplitView: View {
    @Binding var diaryFullPage: Bool

    @Environment(VaultStore.self) private var vault

    #if os(macOS)
    @State private var showAgenda = true
    #else
    @State private var showAgenda = false
    /// Su iPhone l'app si apre direttamente sulla vista Oggi.
    @State private var compactColumn: NavigationSplitViewColumn = .detail
    #endif

    var body: some View {
        splitView
            .inspector(isPresented: inspectorBinding) {
                AgendaPanel()
                    .inspectorColumnWidth(min: 260, ideal: 300, max: 420)
            }
    }

    @ViewBuilder
    private var splitView: some View {
        #if os(iOS)
        NavigationSplitView(preferredCompactColumn: $compactColumn) {
            sidebar
        } content: {
            content
        } detail: {
            detail
        }
        #else
        NavigationSplitView {
            sidebar
        } content: {
            content
        } detail: {
            detail
        }
        #endif
    }

    private var sidebar: some View {
        SidebarView()
            .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 320)
    }

    private var content: some View {
        Group {
            if vault.isShowingToday {
                DiaryListView()
            } else {
                NoteListView(showAgenda: $showAgenda)
            }
        }
        .navigationSplitViewColumnWidth(min: 240, ideal: 300, max: 420)
    }

    private var detail: some View {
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
                    FullPageButton(isFullPage: false) { diaryFullPage = true }
                }
            } else {
                ToolbarItem(placement: .primaryAction) {
                    AgendaToggleButton(showAgenda: $showAgenda)
                }
            }
        }
    }

    /// Nella vista Oggi l'agenda è già sullo schermo: il pannello laterale si nasconde.
    private var inspectorBinding: Binding<Bool> {
        Binding(
            get: { showAgenda && !vault.isShowingToday },
            set: { showAgenda = $0 }
        )
    }
}

/// Passa dalla pagina di diario da sola alla vista con le colonne, e viceversa.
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
