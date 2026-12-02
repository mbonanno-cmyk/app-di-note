import Foundation

/// Regole per le note giornaliere: una per giorno, in `Diario/AAAA-MM-GG.md`
/// (lo stesso formato che usa Obsidian, così restano compatibili).
enum DailyNotes {
    static let folderName = "Diario"

    private static let fileFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func fileName(for date: Date) -> String {
        fileFormatter.string(from: date)
    }

    static func date(fromFileName name: String) -> Date? {
        guard name.count == 10, let date = fileFormatter.date(from: name) else { return nil }
        return Calendar.current.startOfDay(for: date)
    }

    /// "Mercoledì 2 dicembre 2026"
    static func displayTitle(for date: Date) -> String {
        let text = date.formatted(.dateTime.weekday(.wide).day().month(.wide).year())
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// "Oggi", "Ieri", "Domani" oppure la data.
    static func relativeTitle(for date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Oggi" }
        if calendar.isDateInYesterday(date) { return "Ieri" }
        if calendar.isDateInTomorrow(date) { return "Domani" }
        return displayTitle(for: date)
    }
}
