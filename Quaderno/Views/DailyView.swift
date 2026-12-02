import SwiftUI

/// La vista "Oggi": in alto gli appuntamenti, a lato i to do del giorno,
/// al centro la nota giornaliera. Solo ciò che riguarda questo giorno.
struct DailyView: View {
    let day: Date

    @Environment(VaultStore.self) private var vault
    @Environment(AgendaStore.self) private var agenda
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @State private var showNewEvent = false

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
                if isCompact {
                    compactLayout(path: path)
                } else {
                    regularLayout(path: path)
                }
            }
        }
        .task(id: day) { agenda.show(day: day) }
        .sheet(isPresented: $showNewEvent) {
            NewEventSheet(day: day)
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    // MARK: - Mac e iPad: note al centro, to do a destra

    private func regularLayout(path: String) -> some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                header
                eventsStrip
                Divider()
                editor(path: path)
            }
            Divider()
            List {
                if agenda.remindersAccess == .granted {
                    ReminderSections()
                } else {
                    AccessPrompt()
                }
            }
            .frame(width: 300)
        }
    }

    // MARK: - iPhone: tutto in colonna, to do richiudibili

    @AppStorage("dailyRemindersExpanded") private var remindersExpanded = true

    private func compactLayout(path: String) -> some View {
        VStack(spacing: 0) {
            header
            eventsStrip
            Divider()
            compactReminders
            Divider()
            editor(path: path)
        }
    }

    private var compactReminders: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.snappy) { remindersExpanded.toggle() }
            } label: {
                HStack {
                    Text(agenda.isToday ? "Da fare oggi" : "Da fare")
                        .font(.subheadline.weight(.semibold))
                    let count = agenda.todayReminders.count + agenda.overdueReminders.count
                    if count > 0 {
                        Text("\(count)")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.15), in: Capsule())
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(remindersExpanded ? 0 : -90))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, EditorTheme.sideMargin)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if remindersExpanded {
                List {
                    if agenda.remindersAccess == .granted {
                        ReminderSections()
                    } else {
                        AccessPrompt()
                    }
                }
                .listStyle(.plain)
                .frame(maxHeight: 240)
            }
        }
    }

    // MARK: - Pezzi comuni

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
                if !Calendar.current.isDateInToday(day) {
                    Button("Oggi") { vault.showDay(.now) }
                }
                Button { move(by: 1) } label: { Image(systemName: "chevron.right") }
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

    private var eventsStrip: some View {
        Group {
            if agenda.eventsAccess == .granted {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Array(agenda.events.enumerated()), id: \.offset) { _, event in
                            EventCard(event: event)
                        }
                        AddCardButton(title: agenda.events.isEmpty ? "Appuntamento" : "Evento") {
                            showNewEvent = true
                        }
                    }
                    .padding(.horizontal, EditorTheme.sideMargin + 5)
                    .padding(.vertical, 12)
                }
            } else {
                AccessPrompt()
                    .padding(.horizontal, EditorTheme.sideMargin + 5)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: EditorTheme.columnWidth)
        .frame(maxWidth: .infinity)
    }

    private func editor(path: String) -> some View {
        NoteEditorView(path: path, createsFileOnFirstSave: true)
            .id(path)
    }

    private func move(by days: Int) {
        if let newDay = Calendar.current.date(byAdding: .day, value: days, to: day) {
            vault.showDay(newDay)
        }
    }
}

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
