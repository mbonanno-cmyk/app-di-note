import EventKit
import Foundation
import Observation

/// Parla con Calendario e Promemoria di Apple tramite EventKit.
/// Non copia nulla: legge e scrive direttamente nei tuoi calendari e liste,
/// quindi se spunti un promemoria su iPhone qui si aggiorna da solo (e viceversa).
@MainActor
@Observable
final class AgendaStore {
    enum Access { case notDetermined, granted, denied }

    @ObservationIgnored let store = EKEventStore()
    @ObservationIgnored private var changeObserver: NSObjectProtocol?

    private(set) var eventsAccess: Access = .notDetermined
    private(set) var remindersAccess: Access = .notDetermined
    private(set) var day: Date = Calendar.current.startOfDay(for: .now)
    private(set) var events: [EKEvent] = []
    /// Promemoria che scadono nel giorno mostrato.
    private(set) var todayReminders: [EKReminder] = []
    /// Promemoria non fatti con scadenza passata (solo se il giorno mostrato è oggi).
    private(set) var overdueReminders: [EKReminder] = []
    /// Promemoria completati nel giorno mostrato.
    private(set) var completedReminders: [EKReminder] = []
    var lastError: String?

    init() {
        refreshAccessState()
        changeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.reload() }
        }
        Task { await reload() }
    }

    var hasFullAccess: Bool { eventsAccess == .granted && remindersAccess == .granted }
    var needsPermissionRequest: Bool { eventsAccess == .notDetermined || remindersAccess == .notDetermined }
    var isToday: Bool { Calendar.current.isDateInToday(day) }

    /// Calendari in cui si possono aggiungere eventi.
    var writableCalendars: [EKCalendar] {
        store.calendars(for: .event)
            .filter { $0.allowsContentModifications }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    var defaultEventCalendarID: String? {
        store.defaultCalendarForNewEvents?.calendarIdentifier
    }

    // MARK: - Permessi

    private func refreshAccessState() {
        eventsAccess = Self.access(for: .event)
        remindersAccess = Self.access(for: .reminder)
    }

    private static func access(for type: EKEntityType) -> Access {
        switch EKEventStore.authorizationStatus(for: type) {
        case .fullAccess: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    func requestAccess() async {
        do {
            if eventsAccess == .notDetermined {
                _ = try await store.requestFullAccessToEvents()
            }
            if remindersAccess == .notDetermined {
                _ = try await store.requestFullAccessToReminders()
            }
        } catch {
            lastError = error.localizedDescription
        }
        refreshAccessState()
        await reload()
    }

    // MARK: - Navigazione tra i giorni

    func show(day date: Date) {
        let newDay = Calendar.current.startOfDay(for: date)
        guard newDay != day else { return }
        day = newDay
        Task { await reload() }
    }

    func goToToday() { show(day: .now) }
    func goToNextDay() { show(day: Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day) }
    func goToPreviousDay() { show(day: Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day) }

    // MARK: - Caricamento

    func reload() async {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start

        if eventsAccess == .granted {
            let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
            events = store.events(matching: predicate).sorted { a, b in
                if a.isAllDay != b.isAllDay { return a.isAllDay }
                return (a.startDate ?? .distantPast) < (b.startDate ?? .distantPast)
            }
        } else {
            events = []
        }

        guard remindersAccess == .granted else {
            todayReminders = []
            overdueReminders = []
            completedReminders = []
            return
        }

        // Solo i promemoria con una scadenza: quelli senza data qui sono "rumore".
        let incomplete = await fetchReminders(
            store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: end, calendars: nil)
        )
        let completed = await fetchReminders(
            store.predicateForCompletedReminders(withCompletionDateStarting: start, ending: end, calendars: nil)
        )

        let byDueDate: (EKReminder, EKReminder) -> Bool = {
            ($0.resolvedDueDate ?? .distantFuture) < ($1.resolvedDueDate ?? .distantFuture)
        }

        todayReminders = incomplete
            .filter { reminder in
                guard let due = reminder.resolvedDueDate else { return false }
                return due >= start && due < end
            }
            .sorted(by: byDueDate)

        overdueReminders = isToday
            ? incomplete
                .filter { reminder in
                    guard let due = reminder.resolvedDueDate else { return false }
                    return due < start
                }
                .sorted(by: byDueDate)
            : []

        completedReminders = completed
            .sorted { ($0.completionDate ?? .distantPast) > ($1.completionDate ?? .distantPast) }
    }

    private func fetchReminders(_ predicate: NSPredicate) async -> [EKReminder] {
        await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: reminders ?? [])
            }
        }
    }

    // MARK: - Azioni

    func toggle(_ reminder: EKReminder) {
        reminder.isCompleted.toggle()
        do {
            try store.save(reminder, commit: true)
        } catch {
            reminder.isCompleted.toggle()
            lastError = "Non riesco ad aggiornare il promemoria: \(error.localizedDescription)"
        }
        Task { await reload() }
    }

    /// Crea un promemoria con scadenza nel giorno mostrato.
    func addReminder(title: String) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        guard let list = store.defaultCalendarForNewReminders() else {
            lastError = "Non trovo una lista predefinita in Promemoria."
            return
        }
        let reminder = EKReminder(eventStore: store)
        reminder.title = clean
        reminder.calendar = list
        reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day], from: day)
        do {
            try store.save(reminder, commit: true)
        } catch {
            lastError = "Non riesco a creare il promemoria: \(error.localizedDescription)"
        }
        Task { await reload() }
    }

    func addEvent(title: String, start: Date, end: Date, isAllDay: Bool, calendarID: String?) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let event = EKEvent(eventStore: store)
        event.title = clean
        event.isAllDay = isAllDay
        event.startDate = start
        event.endDate = isAllDay ? start : max(end, start.addingTimeInterval(5 * 60))
        event.calendar = calendarID.flatMap { store.calendar(withIdentifier: $0) } ?? store.defaultCalendarForNewEvents
        guard event.calendar != nil else {
            lastError = "Non trovo un calendario in cui salvare l'evento."
            return
        }
        do {
            try store.save(event, span: .thisEvent, commit: true)
        } catch {
            lastError = "Non riesco a creare l'evento: \(error.localizedDescription)"
        }
        Task { await reload() }
    }
}

extension EKReminder {
    var resolvedDueDate: Date? {
        guard let components = dueDateComponents else { return nil }
        return Calendar.current.date(from: components)
    }

    /// Vero se la scadenza ha anche un orario (non solo il giorno).
    var hasDueTime: Bool {
        dueDateComponents?.hour != nil
    }
}
