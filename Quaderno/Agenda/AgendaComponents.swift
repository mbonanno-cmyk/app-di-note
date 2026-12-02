import EventKit
import SwiftUI

// Pezzi riutilizzati sia nella vista Oggi sia nel pannello laterale.

private extension EKCalendar {
    var swiftUIColor: Color { Color(cgColor: cgColor) }
}

private func calendarColor(_ calendar: EKCalendar?) -> Color {
    calendar?.swiftUIColor ?? .accentColor
}

func eventTimeText(_ event: EKEvent) -> String {
    if event.isAllDay { return "Tutto il giorno" }
    let start = event.startDate.formatted(date: .omitted, time: .shortened)
    let end = event.endDate.formatted(date: .omitted, time: .shortened)
    return "\(start) – \(end)"
}

// MARK: - Eventi

/// Riga evento per le liste (pannello laterale).
struct EventRow: View {
    let event: EKEvent

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(calendarColor(event.calendar))
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title ?? "Senza titolo")
                    .lineLimit(2)
                Text(eventTimeText(event))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Card evento per la striscia orizzontale in cima alla vista Oggi.
struct EventCard: View {
    let event: EKEvent

    var body: some View {
        let color = calendarColor(event.calendar)
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 3) {
                Text(eventTimeText(event))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(event.title ?? "Senza titolo")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: 180, height: 64, alignment: .leading)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Bottone "+" con lo stesso aspetto delle card.
struct AddCardButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "plus")
                .font(.subheadline.weight(.medium))
                .frame(width: 120, height: 64)
                .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
    }
}

// MARK: - Promemoria

struct ReminderRow: View {
    @Environment(AgendaStore.self) private var agenda
    let reminder: EKReminder

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button {
                agenda.toggle(reminder)
            } label: {
                Image(systemName: reminder.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.body)
                    .foregroundStyle(calendarColor(reminder.calendar))
            }
            .buttonStyle(.borderless)

            VStack(alignment: .leading, spacing: 2) {
                Text(reminder.title ?? "")
                    .strikethrough(reminder.isCompleted)
                    .foregroundStyle(reminder.isCompleted ? .secondary : .primary)
                if let due = reminder.resolvedDueDate, !reminder.isCompleted, let text = dueText(due) {
                    Text(text)
                        .font(.caption)
                        .foregroundStyle(isOverdue(due) ? Color.red : Color.secondary)
                }
            }
        }
    }

    private func isOverdue(_ due: Date) -> Bool {
        reminder.hasDueTime ? due < .now : due < Calendar.current.startOfDay(for: .now)
    }

    /// Per i promemoria di oggi mostra solo l'orario (se c'è); per quelli in ritardo la data.
    private func dueText(_ due: Date) -> String? {
        if Calendar.current.isDate(due, inSameDayAs: agenda.day) {
            return reminder.hasDueTime ? due.formatted(date: .omitted, time: .shortened) : nil
        }
        return due.formatted(.dateTime.day().month(.abbreviated))
    }
}

/// Le sezioni dei promemoria del giorno, da mettere dentro una `List`.
struct ReminderSections: View {
    @Environment(AgendaStore.self) private var agenda
    @State private var newReminderTitle = ""

    var body: some View {
        Section(agenda.isToday ? "Da fare oggi" : "Da fare") {
            if agenda.todayReminders.isEmpty {
                Text("Niente in scadenza")
                    .foregroundStyle(.secondary)
            }
            ForEach(agenda.todayReminders, id: \.calendarItemIdentifier) { reminder in
                ReminderRow(reminder: reminder)
            }
            HStack(spacing: 10) {
                Image(systemName: "plus")
                    .foregroundStyle(.secondary)
                TextField("Nuovo promemoria", text: $newReminderTitle)
                    .textFieldStyle(.plain)
                    .onSubmit {
                        agenda.addReminder(title: newReminderTitle)
                        newReminderTitle = ""
                    }
            }
        }

        if !agenda.overdueReminders.isEmpty {
            Section("In ritardo") {
                ForEach(agenda.overdueReminders, id: \.calendarItemIdentifier) { reminder in
                    ReminderRow(reminder: reminder)
                }
            }
        }

        if !agenda.completedReminders.isEmpty {
            Section("Fatti") {
                ForEach(agenda.completedReminders, id: \.calendarItemIdentifier) { reminder in
                    ReminderRow(reminder: reminder)
                }
            }
        }
    }
}

// MARK: - Permessi

struct AccessPrompt: View {
    @Environment(AgendaStore.self) private var agenda

    var body: some View {
        if agenda.needsPermissionRequest {
            VStack(alignment: .leading, spacing: 8) {
                Text("Collega Calendario e Promemoria per vedere la tua giornata accanto alle note.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Collega") {
                    Task { await agenda.requestAccess() }
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.vertical, 4)
        } else if !agenda.hasFullAccess {
            Text(deniedMessage)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var deniedMessage: String {
        #if os(macOS)
        "Accesso negato. Puoi attivarlo in Impostazioni di Sistema › Privacy e sicurezza › Calendari / Promemoria."
        #else
        "Accesso negato. Puoi attivarlo in Impostazioni › Privacy e sicurezza › Calendari / Promemoria."
        #endif
    }
}

// MARK: - Nuovo evento

struct NewEventSheet: View {
    let day: Date

    @Environment(AgendaStore.self) private var agenda
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var isAllDay = false
    @State private var start: Date
    @State private var end: Date
    @State private var calendarID = ""

    init(day: Date) {
        self.day = day
        let start = Self.defaultStart(for: day)
        _start = State(initialValue: start)
        _end = State(initialValue: start.addingTimeInterval(60 * 60))
    }

    /// Oggi: la prossima ora piena. Altri giorni: alle 9.
    private static func defaultStart(for day: Date) -> Date {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) {
            let nextHour = calendar.date(byAdding: .hour, value: 1, to: .now) ?? .now
            return calendar.date(bySettingHour: calendar.component(.hour, from: nextHour), minute: 0, second: 0, of: nextHour) ?? nextHour
        }
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
    }

    private var startComponents: DatePickerComponents {
        isAllDay ? [.date] : [.date, .hourAndMinute]
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Titolo", text: $title)
                Toggle("Tutto il giorno", isOn: $isAllDay)
                DatePicker("Inizio", selection: $start, displayedComponents: startComponents)
                if !isAllDay {
                    DatePicker("Fine", selection: $end, in: start..., displayedComponents: [.date, .hourAndMinute])
                }
                Picker("Calendario", selection: $calendarID) {
                    ForEach(agenda.writableCalendars, id: \.calendarIdentifier) { calendar in
                        Text(calendar.title).tag(calendar.calendarIdentifier)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Nuovo evento")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aggiungi") {
                        agenda.addEvent(title: title, start: start, end: end,
                                        isAllDay: isAllDay, calendarID: calendarID.isEmpty ? nil : calendarID)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
            .onChange(of: start) { _, newStart in
                if end <= newStart { end = newStart.addingTimeInterval(60 * 60) }
            }
            .onAppear {
                if calendarID.isEmpty { calendarID = agenda.defaultEventCalendarID ?? "" }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 320)
        #endif
    }
}
