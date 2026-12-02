import EventKit
import SwiftUI

/// Il pannello a destra (quando sei su una nota normale) con la giornata.
struct AgendaPanel: View {
    @Environment(AgendaStore.self) private var agenda
    @State private var showNewEvent = false

    var body: some View {
        List {
            Section {
                dayHeader
            }

            if !agenda.hasFullAccess {
                Section {
                    AccessPrompt()
                }
            }

            if agenda.eventsAccess == .granted {
                Section("Appuntamenti") {
                    if agenda.events.isEmpty {
                        Text("Nessun appuntamento")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(Array(agenda.events.enumerated()), id: \.offset) { _, event in
                        EventRow(event: event)
                    }
                    Button {
                        showNewEvent = true
                    } label: {
                        Label("Nuovo evento", systemImage: "plus")
                    }
                    .buttonStyle(.borderless)
                }
            }

            if agenda.remindersAccess == .granted {
                ReminderSections()
            }
        }
        .task { await agenda.reload() }
        .refreshable { await agenda.reload() }
        .sheet(isPresented: $showNewEvent) {
            NewEventSheet(day: agenda.day)
        }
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
}
