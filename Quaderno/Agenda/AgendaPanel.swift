import EventKit
import SwiftUI

/// Il pannello a destra con eventi e promemoria del giorno.
struct AgendaPanel: View {
    @Environment(AgendaStore.self) private var agenda
    @State private var newReminderTitle = ""

    var body: some View {
        List {
            Section {
                dayHeader
            }

            if !agenda.hasFullAccess {
                Section {
                    accessView
                }
            }

            if agenda.eventsAccess == .granted {
                Section("Eventi") {
                    if agenda.events.isEmpty {
                        Text("Nessun evento")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(agenda.events.enumerated()), id: \.offset) { _, event in
                            EventRow(event: event)
                        }
                    }
                }
            }

            if agenda.remindersAccess == .granted {
                Section("Promemoria") {
                    ForEach(agenda.dueReminders, id: \.calendarItemIdentifier) { reminder in
                        ReminderRow(reminder: reminder)
                    }
                    TextField("Nuovo promemoria", text: $newReminderTitle)
                        .onSubmit {
                            agenda.addReminder(title: newReminderTitle)
                            newReminderTitle = ""
                        }
                }

                if !agenda.undatedReminders.isEmpty {
                    Section("Senza scadenza") {
                        ForEach(agenda.undatedReminders, id: \.calendarItemIdentifier) { reminder in
                            ReminderRow(reminder: reminder)
                        }
                    }
                }

                if !agenda.completedReminders.isEmpty {
                    Section("Completati") {
                        ForEach(agenda.completedReminders, id: \.calendarItemIdentifier) { reminder in
                            ReminderRow(reminder: reminder)
                        }
                    }
                }
            }
        }
        .task { await agenda.reload() }
        .refreshable { await agenda.reload() }
    }

    private var dayHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(agenda.isToday ? "Oggi" : agenda.day.formatted(.dateTime.weekday(.wide)))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Text(agenda.day.formatted(.dateTime.day().month(.wide)))
                    .font(.title3.weight(.bold))
            }
            Spacer()
            Button { agenda.goToPreviousDay() } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(.borderless)
            if !agenda.isToday {
                Button("Oggi") { agenda.goToToday() }
                    .buttonStyle(.borderless)
            }
            Button { agenda.goToNextDay() } label: {
                Image(systemName: "chevron.right")
            }
            .buttonStyle(.borderless)
        }
    }

    @ViewBuilder
    private var accessView: some View {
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
        } else {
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

private struct EventRow: View {
    let event: EKEvent

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(event.calendar.map { Color(cgColor: $0.cgColor) } ?? Color.accentColor)
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title ?? "Senza titolo")
                    .lineLimit(2)
                Text(timeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private var timeText: String {
        if event.isAllDay { return "Tutto il giorno" }
        let start = event.startDate.formatted(date: .omitted, time: .shortened)
        let end = event.endDate.formatted(date: .omitted, time: .shortened)
        return "\(start) – \(end)"
    }
}

private struct ReminderRow: View {
    @Environment(AgendaStore.self) private var agenda
    let reminder: EKReminder

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button {
                agenda.toggle(reminder)
            } label: {
                Image(systemName: reminder.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.body)
                    .foregroundStyle(reminder.calendar.map { Color(cgColor: $0.cgColor) } ?? Color.accentColor)
            }
            .buttonStyle(.borderless)

            VStack(alignment: .leading, spacing: 2) {
                Text(reminder.title ?? "")
                    .strikethrough(reminder.isCompleted)
                    .foregroundStyle(reminder.isCompleted ? .secondary : .primary)
                if let due = reminder.resolvedDueDate, !reminder.isCompleted {
                    Text(dueText(due))
                        .font(.caption)
                        .foregroundStyle(isOverdue(due) ? Color.red : Color.secondary)
                }
            }
        }
    }

    private func isOverdue(_ due: Date) -> Bool {
        reminder.hasDueTime ? due < .now : due < Calendar.current.startOfDay(for: .now)
    }

    private func dueText(_ due: Date) -> String {
        if Calendar.current.isDateInToday(due) {
            return reminder.hasDueTime ? due.formatted(date: .omitted, time: .shortened) : "Oggi"
        }
        return due.formatted(.dateTime.day().month(.abbreviated))
    }
}
