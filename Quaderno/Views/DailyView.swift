import EventKit
import SwiftUI

/// La pagina di diario: come un foglio diviso in tre.
/// In alto a sinistra gli appuntamenti, in alto a destra le cose da fare,
/// sotto la nota del giorno. Solo ciò che riguarda questo giorno.
struct DailyView: View {
    let day: Date

    @Environment(VaultStore.self) private var vault
    @Environment(AgendaStore.self) private var agenda
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    private var isCompact: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    var body: some View {
        Group {
            if let path = vault.dailyNotePath(for: day) {
                VStack(spacing: 0) {
                    header
                    topBoxes
                        .padding(.horizontal, EditorTheme.sideMargin)
                        .padding(.vertical, 12)
                        .frame(maxWidth: EditorTheme.columnWidth)
                        .frame(maxWidth: .infinity)
                    NoteEditorView(path: path, createsFileOnFirstSave: true)
                        .id(path)
                }
            }
        }
        .task(id: day) { agenda.show(day: day) }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    // MARK: - I due riquadri in alto

    @ViewBuilder
    private var topBoxes: some View {
        if isCompact {
            VStack(spacing: 10) {
                EventsBox(day: day, rowLimit: 4)
                TodosBox(rowLimit: 4)
            }
        } else {
            HStack(alignment: .top, spacing: 12) {
                EventsBox(day: day, rowLimit: 6)
                    .frame(maxHeight: .infinity, alignment: .top)
                TodosBox(rowLimit: 6)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            // I due riquadri hanno sempre la stessa altezza (quella del più lungo).
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Intestazione con la data

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(headerLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Text(headerTitle)
                    .font(.system(size: EditorTheme.titleSize, weight: .bold))
            }
            Spacer()
            HStack(spacing: 14) {
                Button { move(by: -1) } label: { Image(systemName: "chevron.left") }
                    .help("Giorno precedente")
                if !Calendar.current.isDateInToday(day) {
                    Button("Oggi") { vault.showDay(.now) }
                }
                Button { move(by: 1) } label: { Image(systemName: "chevron.right") }
                    .help("Giorno successivo")
            }
            .buttonStyle(.borderless)
            .font(.body.weight(.medium))
        }
        .padding(.horizontal, EditorTheme.sideMargin + 5)
        .padding(.top, EditorTheme.topMargin)
        .frame(maxWidth: EditorTheme.columnWidth)
        .frame(maxWidth: .infinity)
    }

    /// "Oggi", "Ieri", "Domani" oppure l'anno.
    private var headerLabel: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) || calendar.isDateInYesterday(day) || calendar.isDateInTomorrow(day) {
            return DailyNotes.relativeTitle(for: day)
        }
        return day.formatted(.dateTime.year())
    }

    private var headerTitle: String {
        let text = day.formatted(.dateTime.weekday(.wide).day().month(.wide))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private func move(by days: Int) {
        if let newDay = Calendar.current.date(byAdding: .day, value: days, to: day) {
            vault.showDay(newDay)
        }
    }
}

// MARK: - Riquadro generico

/// Il contenitore dei due scompartimenti: titolo, contatore, "+", righe,
/// e "+N altre" se le righe sono troppe.
private struct DayBox<Rows: View>: View {
    let title: String
    let count: Int
    let addHelp: String
    let onAdd: () -> Void
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                if count > 0 {
                    Text("\(count)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .help(addHelp)
            }
            rows()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct MoreButton: View {
    let hidden: Int
    @Binding var isExpanded: Bool

    var body: some View {
        if hidden > 0 || isExpanded {
            Button(isExpanded ? "Mostra meno" : "+\(hidden) altre") {
                withAnimation(.snappy) { isExpanded.toggle() }
            }
            .buttonStyle(.borderless)
            .font(.caption.weight(.medium))
        }
    }
}

// MARK: - Appuntamenti

private struct EventsBox: View {
    let day: Date
    let rowLimit: Int

    @Environment(AgendaStore.self) private var agenda
    @State private var showNewEvent = false
    @State private var isExpanded = false

    var body: some View {
        let events = agenda.events
        let visible = isExpanded ? events : Array(events.prefix(rowLimit))

        DayBox(title: "Appuntamenti", count: events.count, addHelp: "Nuovo appuntamento") {
            if agenda.eventsAccess == .granted {
                showNewEvent = true
            } else {
                Task { await agenda.requestAccess() }
            }
        } rows: {
            if agenda.eventsAccess != .granted {
                AccessPrompt()
            } else if events.isEmpty {
                Text("Nessun appuntamento")
                    .font(.callout)
                    .foregroundStyle(.tertiary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(visible.enumerated()), id: \.offset) { _, event in
                        CompactEventRow(event: event)
                    }
                    MoreButton(hidden: events.count - visible.count, isExpanded: $isExpanded)
                }
            }
        }
        .sheet(isPresented: $showNewEvent) {
            NewEventSheet(day: day)
        }
    }
}

private struct CompactEventRow: View {
    let event: EKEvent

    private var isPast: Bool {
        !event.isAllDay && (event.endDate ?? .distantFuture) < .now
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(event.isAllDay ? "Giorno" : (event.startDate ?? .now).formatted(date: .omitted, time: .shortened))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 50, alignment: .leading)
            Circle()
                .fill(event.calendar.map { Color(cgColor: $0.cgColor) } ?? Color.accentColor)
                .frame(width: 7, height: 7)
            Text(event.title ?? "Senza titolo")
                .font(.callout)
                .lineLimit(1)
        }
        .opacity(isPast ? 0.45 : 1)
    }
}

// MARK: - Cose da fare

private struct TodosBox: View {
    let rowLimit: Int

    @Environment(AgendaStore.self) private var agenda
    @State private var isExpanded = false
    @State private var isAdding = false
    @State private var newTitle = ""
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        // Prima quelle di oggi, poi quelle in ritardo, in fondo quelle già fatte.
        let open = agenda.todayReminders + agenda.overdueReminders
        let all = open + agenda.completedReminders
        let visible = isExpanded ? all : Array(all.prefix(rowLimit))

        DayBox(title: agenda.isToday ? "Da fare oggi" : "Da fare", count: open.count, addHelp: "Nuova cosa da fare") {
            if agenda.remindersAccess == .granted {
                isAdding = true
                isFieldFocused = true
            } else {
                Task { await agenda.requestAccess() }
            }
        } rows: {
            if agenda.remindersAccess != .granted {
                AccessPrompt()
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    if isAdding {
                        HStack(spacing: 10) {
                            Image(systemName: "circle")
                                .foregroundStyle(.tertiary)
                            TextField("Cosa devi fare?", text: $newTitle)
                                .textFieldStyle(.plain)
                                .font(.callout)
                                .focused($isFieldFocused)
                                .onSubmit(submit)
                        }
                    }
                    if all.isEmpty && !isAdding {
                        Text("Niente da fare")
                            .font(.callout)
                            .foregroundStyle(.tertiary)
                    }
                    ForEach(visible, id: \.calendarItemIdentifier) { reminder in
                        ReminderRow(reminder: reminder)
                            .font(.callout)
                    }
                    MoreButton(hidden: all.count - visible.count, isExpanded: $isExpanded)
                }
            }
        }
        .onChange(of: isFieldFocused) { _, focused in
            if !focused && newTitle.trimmingCharacters(in: .whitespaces).isEmpty {
                isAdding = false
            }
        }
    }

    /// Invio: salva e lascia il campo aperto per la prossima. Invio a vuoto: chiude.
    private func submit() {
        let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.isEmpty {
            isAdding = false
            return
        }
        agenda.addReminder(title: title)
        newTitle = ""
        isFieldFocused = true
    }
}

// MARK: - Elenco dei giorni

/// Colonna centrale quando sei su "Oggi": l'elenco dei giorni del diario.
struct DiaryListView: View {
    @Environment(VaultStore.self) private var vault

    var body: some View {
        @Bindable var vault = vault

        List(selection: $vault.selectedDay) {
            ForEach(vault.diaryDays, id: \.self) { day in
                DiaryRow(day: day, note: vault.dailyNotePath(for: day).flatMap { vault.note(at: $0) })
                    .tag(day)
            }
        }
        .navigationTitle("Diario")
    }
}

private struct DiaryRow: View {
    let day: Date
    let note: NoteItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(DailyNotes.relativeTitle(for: day))
                .font(.headline)
            if let preview = note?.preview, !preview.isEmpty {
                Text(preview)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            } else {
                Text(note == nil ? "Ancora vuota" : DailyNotes.displayTitle(for: day))
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
    }
}
