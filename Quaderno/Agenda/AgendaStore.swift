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
    private(set) var dueReminders: [EKReminder] = []
    private(set) var undatedReminders: [EKReminder] = []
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

    func goToToday() { setDay(.now) }
    func goToNextDay() { setDay(Calendar.current.date(byAdding: .day, value: 1, to: day) ?? day) }
    func goToPreviousDay() { setDay(Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day) }

    private func setDay(_ date: Date) {
        day = Calendar.current.startOfDay(for: date)
        Task { await reload() }
    }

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
            dueReminders = []
            undatedReminders = []
            completedReminders = []
            return
        }

        let incomplete = await fetchReminders(
            store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        )
        let completed = await fetchReminders(
            store.predicateForCompletedReminders(withCompletionDateStarting: start, ending: end, calendars: nil)
        )

        // "In scadenza": scadono entro il giorno mostrato (compresi quelli in ritardo).
        dueReminders = incomplete
            .filter { reminder in
                guard let due = reminder.resolvedDueDate else { return false }
                return due < end
            }
            .sorted { ($0.resolvedDueDate ?? .distantFuture) < ($1.resolvedDueDate ?? .distantFuture) }

        undatedReminders = incomplete
            .filter { $0.dueDateComponents == nil }
            .sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }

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
