//
//  AthanAppIntents.swift
//  Athan Utility
//
//  Siri, Spotlight and Shortcuts (iOS 17+, which is when a prayer can have several spellings;
//  earlier systems keep the SiriKit extension). Two questions, asked however people ask them:
//  "when is the next prayer?" and "when is Maghrib?".
//
//  Siri only matches a built-in phrase that contains the app's name. The alternative names in
//  Info.plist (INAlternativeAppNames: "Athan", "Adhan", "Azan") are what make that natural:
//  "When is the next athan" already contains one.
//
//  Phrases are written in English here and translated in <lang>.lproj/AppShortcuts.strings,
//  keyed by the English phrase. Answers use LocalizedStringResource, so they come out in
//  Siri's language, which can differ from the app's.
//

import Foundation
import SwiftUI
import AppIntents
import Adhan

// MARK: - Answers

@available(iOS 17.0, *)
enum AthanSiriSupport {
    enum Failure: Error, CustomLocalizedStringResourceConvertible {
        /// The app has never had a location, so any time would be for the default city.
        case noLocation
        case noTimes

        var localizedStringResource: LocalizedStringResource {
            switch self {
            case .noLocation: return LocalizedStringResource("siri_no_location", defaultValue: "Open the app and set your location first, then ask again.")
            case .noTimes: return LocalizedStringResource("siri_no_times", defaultValue: "I couldn’t work out the prayer times. Open the app to check your location.")
            }
        }
    }

    struct Answer {
        let prayer: Prayer
        /// The time being asked about: the next one coming up.
        let date: Date
        /// Set when today's has already gone by and `date` is tomorrow's.
        var passedToday: Date? = nil
        var isTomorrow = false
        let dialog: LocalizedStringResource
    }

    static let obligatory: [Prayer] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

    /// Times for the days around `now`, by the calendar of the place they are for. Yesterday is
    /// included because its Isha can fall after midnight.
    private static func days(around now: Date) throws -> (calendar: Calendar, times: [Int: PrayerTimes]) {
        let manager = AthanManager.shared
        let location = manager.locationSettings
        let unset = LocationSettings.defaultSetting()
        if location.locationName.isEmpty,
           location.locationCoordinate.latitude == unset.locationCoordinate.latitude,
           location.locationCoordinate.longitude == unset.locationCoordinate.longitude {
            throw Failure.noLocation
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = location.timeZone
        var result: [Int: PrayerTimes] = [:]
        for offset in -1...1 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let times = manager.calculateTimes(referenceDate: day, customTimeZone: location.timeZone,
                                                     adjustments: manager.notificationSettings.adjustments())
            else { throw Failure.noTimes }
            result[offset] = times
        }
        return (calendar, result)
    }

    static func nextPrayer(now: Date = athanNow()) throws -> Answer {
        let (calendar, times) = try days(around: now)
        let upcoming = (-1...1).flatMap { offset in obligatory.map { ($0, times[offset]!.time(for: $0)) } }
            .filter { $0.1 > now }
            .min { $0.1 < $1.1 }
        guard let (prayer, date) = upcoming else { throw Failure.noTimes }
        let name = spokenName(prayer), left = timeLeft(from: now, to: date)
        let tomorrow = !calendar.isDate(date, inSameDayAs: now)
        return Answer(prayer: prayer, date: date, isTomorrow: tomorrow, dialog: tomorrow
            ? LocalizedStringResource("siri_next_tomorrow", defaultValue: "The next prayer is \(name) tomorrow at \(date, format: clockStyle), in \(left, format: leftStyle).")
            : LocalizedStringResource("siri_next_sentence", defaultValue: "The next prayer is \(name) at \(date, format: clockStyle), in \(left, format: leftStyle)."))
    }

    static func time(of prayer: Prayer, now: Date = athanNow()) throws -> Answer {
        let (calendar, times) = try days(around: now)
        let all = (-1...1).map { times[$0]!.time(for: prayer) }
        guard let date = all.first(where: { $0 > now }) else { throw Failure.noTimes }
        let name = spokenName(prayer)
        if calendar.isDate(date, inSameDayAs: now) {
            return Answer(prayer: prayer, date: date,
                          dialog: LocalizedStringResource("siri_prayer_today", defaultValue: "\(name) is at \(date, format: clockStyle), in \(timeLeft(from: now, to: date), format: leftStyle)."))
        }
        // Someone asking just after the adhan wants today's time, not only tomorrow's.
        if let earlier = all.last(where: { $0 <= now }), calendar.isDate(earlier, inSameDayAs: now) {
            return Answer(prayer: prayer, date: date, passedToday: earlier, isTomorrow: true,
                          dialog: LocalizedStringResource("siri_prayer_passed", defaultValue: "\(name) was at \(earlier, format: clockStyle) today. Tomorrow it’s at \(date, format: clockStyle)."))
        }
        return Answer(prayer: prayer, date: date, isTomorrow: true,
                      dialog: LocalizedStringResource("siri_prayer_tomorrow", defaultValue: "\(name) is tomorrow at \(date, format: clockStyle)."))
    }

    // MARK: Words

    // Times and durations go into the sentence unformatted, so that they are written out in
    // the language the sentence ends up in.

    private static var clockStyle: Date.FormatStyle {
        Date.FormatStyle(date: .omitted, time: .shortened, timeZone: AthanManager.shared.locationSettings.timeZone)
    }

    /// In full words ("2 hours, 5 minutes"), because it is read aloud.
    private static var leftStyle: Duration.UnitsFormatStyle { .units(allowed: [.hours, .minutes], width: .wide) }

    private static func timeLeft(from now: Date, to date: Date) -> Duration {
        .seconds(max(1, Int((date.timeIntervalSince(now) / 60).rounded())) * 60)
    }

    /// The user's own name for the prayer, or its name as it reads inside a sentence.
    private static func spokenName(_ prayer: Prayer) -> LocalizedStringResource {
        if let custom = PrayerSettings.shared.customNames[prayer], !custom.isEmpty {
            return LocalizedStringResource(stringLiteral: custom)
        }
        switch prayer {
        case .fajr: return LocalizedStringResource("siri_name_fajr", defaultValue: "Fajr")
        case .sunrise: return LocalizedStringResource("siri_name_sunrise", defaultValue: "Sunrise")
        case .dhuhr: return LocalizedStringResource("siri_name_dhuhr", defaultValue: "Dhuhr")
        case .asr: return LocalizedStringResource("siri_name_asr", defaultValue: "Asr")
        case .maghrib: return LocalizedStringResource("siri_name_maghrib", defaultValue: "Maghrib")
        case .isha: return LocalizedStringResource("siri_name_isha", defaultValue: "Isha")
        }
    }
}

/// Shown under Siri's spoken answer.
@available(iOS 17.0, *)
struct PrayerAnswerView: View {
    let answer: AthanSiriSupport.Answer

    /// "New York" from "New York, NY": the card is narrow, and the city is enough.
    private var city: String {
        let name = AthanManager.shared.locationSettings.locationName
        let first = name.split(whereSeparator: { ",،、，".contains($0) }).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        return first.contains(where: \.isLetter) ? first : name
    }

    var body: some View {
        // Lined up on the first line, so a city that wraps grows downwards and leaves the
        // prayer's name level with its time.
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: answer.prayer.sfSymbolName())
                .font(.title2)
                .foregroundColor(.accentColor)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(answer.prayer.localizedOrCustomString()).font(.headline)
                if !city.isEmpty {
                    Text(city)
                        .font(.footnote).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(answer.date, style: .time).font(.title2.weight(.semibold)).lineLimit(1)
                Text(answer.date, style: .relative)
                    .font(.footnote).foregroundColor(.secondary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .environment(\.timeZone, AthanManager.shared.locationSettings.timeZone)
        .padding()
    }
}

// MARK: - Intents

@available(iOS 17.0, *)
enum PrayerAppEnum: String, AppEnum {
    case fajr, sunrise, dhuhr, asr, maghrib, isha

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Prayer"
    /// Synonyms are the other spellings Siri may hear ("Zuhr", "Subh"). This has to stay a
    /// plain literal: the build tool reads it from the source.
    static var caseDisplayRepresentations: [PrayerAppEnum: DisplayRepresentation] = [
        .fajr: DisplayRepresentation(title: "Fajr", synonyms: ["siri_syn_fajr_1", "siri_syn_fajr_2"]),
        .sunrise: DisplayRepresentation(title: "Sunrise", synonyms: ["siri_syn_sunrise_1", "siri_syn_sunrise_2"]),
        .dhuhr: DisplayRepresentation(title: "Dhuhr", synonyms: ["siri_syn_dhuhr_1", "siri_syn_dhuhr_2", "siri_syn_dhuhr_3"]),
        .asr: DisplayRepresentation(title: "Asr", synonyms: ["siri_syn_asr_1", "siri_syn_asr_2"]),
        .maghrib: DisplayRepresentation(title: "Maghrib", synonyms: ["siri_syn_maghrib_1", "siri_syn_maghrib_2"]),
        .isha: DisplayRepresentation(title: "Isha", synonyms: ["siri_syn_isha_1", "siri_syn_isha_2"])
    ]

    var prayer: Prayer {
        switch self {
        case .fajr: return .fajr
        case .sunrise: return .sunrise
        case .dhuhr: return .dhuhr
        case .asr: return .asr
        case .maghrib: return .maghrib
        case .isha: return .isha
        }
    }
}

@available(iOS 17.0, *)
struct NextPrayerAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Next Prayer Time"
    static var description = IntentDescription("Find the next prayer and how long until it.")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Date> & ProvidesDialog & ShowsSnippetView {
        let answer = try AthanSiriSupport.nextPrayer()
        return .result(value: answer.date, dialog: IntentDialog(answer.dialog), view: PrayerAnswerView(answer: answer))
    }
}

@available(iOS 17.0, *)
struct PrayerTimeAppIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Prayer Time"
    static var description = IntentDescription("Get the time for a specific prayer today.")
    static var openAppWhenRun = false

    @Parameter(title: "Prayer", requestValueDialog: "siri_which_prayer")
    var prayer: PrayerAppEnum

    static var parameterSummary: some ParameterSummary { Summary("Get the time of \(\.$prayer)") }

    init() {}
    init(prayer: PrayerAppEnum) { self.prayer = prayer }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Date> & ProvidesDialog & ShowsSnippetView {
        let answer = try AthanSiriSupport.time(of: prayer.prayer)
        return .result(value: answer.date, dialog: IntentDialog(answer.dialog), view: PrayerAnswerView(answer: answer))
    }
}

// MARK: - Phrases

@available(iOS 17.0, *)
struct AthanAppShortcuts: AppShortcutsProvider {
    // Every phrase needs a line in each AppShortcuts.strings. The Siri sheet in Settings shows
    // some of them (SiriPhrase), so keep those in step too.
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NextPrayerAppIntent(),
            phrases: [
                "When is the next prayer in \(.applicationName)",
                "When is the next \(.applicationName)",
                "What time is the next \(.applicationName)",
                "How long until the next \(.applicationName)",
                "What is the next prayer in \(.applicationName)",
                "How long until the next prayer in \(.applicationName)",
                "Next \(.applicationName)",
                "Next prayer in \(.applicationName)",
                "\(.applicationName) next prayer"
            ],
            shortTitle: "Next Prayer",
            systemImageName: "moon.stars.fill"
        )
        AppShortcut(
            intent: PrayerTimeAppIntent(),
            phrases: [
                "When is \(\.$prayer) in \(.applicationName)",
                "What time is \(\.$prayer) in \(.applicationName)",
                "When is \(\.$prayer) \(.applicationName)",
                "What time is \(\.$prayer) \(.applicationName)",
                "How long until \(\.$prayer) in \(.applicationName)",
                "\(\.$prayer) time in \(.applicationName)",
                "\(.applicationName) \(\.$prayer) time",
                "\(.applicationName) time for \(\.$prayer)",
                "Get a prayer time in \(.applicationName)"
            ],
            shortTitle: "Prayer Time",
            systemImageName: "sun.max.fill"
        )
    }
}

/// Phrases quoted in the app, read from the same table Siri uses so they can't drift apart.
enum SiriPhrase: String, CaseIterable {
    case nextAthan = "When is the next ${applicationName}"
    case untilNext = "How long until the next ${applicationName}"
    case whenIs = "When is ${prayer} in ${applicationName}"
    case whatTime = "What time is ${prayer} in ${applicationName}"

    /// The short name to say, "Athan" in English.
    static var spokenAppName: String { NSLocalizedString("Athan", tableName: "InfoPlist", value: "Athan", comment: "") }

    var text: String {
        let prayer: Prayer = self == .whatTime ? .fajr : .maghrib
        return NSLocalizedString(rawValue, tableName: "AppShortcuts", value: rawValue, comment: "")
            .replacingOccurrences(of: "${applicationName}", with: Self.spokenAppName)
            .replacingOccurrences(of: "${prayer}", with: NSLocalizedString("siri_name_\(prayer.stringValue().lowercased())", comment: ""))
    }
}

// MARK: - Shortcuts made with the old SiriKit intents
//
// On iOS 17+ these take over the old "Add to Siri" shortcuts, so a phrase someone recorded
// years ago gives the same answer as everything above. Hidden from the Shortcuts library.

@available(iOS 17.0, *)
struct MigratedNextPrayerIntent: AppIntent, CustomIntentMigratedAppIntent {
    static let intentClassName = "NextPrayerIntent"
    static var title: LocalizedStringResource = "Next Prayer Time"
    static var openAppWhenRun = false
    static var isDiscoverable: Bool { false }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Date> & ProvidesDialog & ShowsSnippetView {
        let answer = try AthanSiriSupport.nextPrayer()
        return .result(value: answer.date, dialog: IntentDialog(answer.dialog), view: PrayerAnswerView(answer: answer))
    }
}

@available(iOS 17.0, *)
struct MigratedGetFajrIntent: AppIntent, CustomIntentMigratedAppIntent {
    static let intentClassName = "GetFajrIntent"
    static var title: LocalizedStringResource = "Fajr"
    static var openAppWhenRun = false
    static var isDiscoverable: Bool { false }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Date> & ProvidesDialog & ShowsSnippetView {
        let answer = try AthanSiriSupport.time(of: .fajr)
        return .result(value: answer.date, dialog: IntentDialog(answer.dialog), view: PrayerAnswerView(answer: answer))
    }
}

@available(iOS 17.0, *)
struct MigratedGetThuhrIntent: AppIntent, CustomIntentMigratedAppIntent {
    static let intentClassName = "GetThuhrIntent"
    static var title: LocalizedStringResource = "Dhuhr"
    static var openAppWhenRun = false
    static var isDiscoverable: Bool { false }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Date> & ProvidesDialog & ShowsSnippetView {
        let answer = try AthanSiriSupport.time(of: .dhuhr)
        return .result(value: answer.date, dialog: IntentDialog(answer.dialog), view: PrayerAnswerView(answer: answer))
    }
}

@available(iOS 17.0, *)
struct MigratedGetAsrIntent: AppIntent, CustomIntentMigratedAppIntent {
    static let intentClassName = "GetAsrIntent"
    static var title: LocalizedStringResource = "Asr"
    static var openAppWhenRun = false
    static var isDiscoverable: Bool { false }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Date> & ProvidesDialog & ShowsSnippetView {
        let answer = try AthanSiriSupport.time(of: .asr)
        return .result(value: answer.date, dialog: IntentDialog(answer.dialog), view: PrayerAnswerView(answer: answer))
    }
}

@available(iOS 17.0, *)
struct MigratedGetMaghribIntent: AppIntent, CustomIntentMigratedAppIntent {
    static let intentClassName = "GetMaghribIntent"
    static var title: LocalizedStringResource = "Maghrib"
    static var openAppWhenRun = false
    static var isDiscoverable: Bool { false }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Date> & ProvidesDialog & ShowsSnippetView {
        let answer = try AthanSiriSupport.time(of: .maghrib)
        return .result(value: answer.date, dialog: IntentDialog(answer.dialog), view: PrayerAnswerView(answer: answer))
    }
}

@available(iOS 17.0, *)
struct MigratedGetIshaIntent: AppIntent, CustomIntentMigratedAppIntent {
    static let intentClassName = "GetIshaIntent"
    static var title: LocalizedStringResource = "Isha"
    static var openAppWhenRun = false
    static var isDiscoverable: Bool { false }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Date> & ProvidesDialog & ShowsSnippetView {
        let answer = try AthanSiriSupport.time(of: .isha)
        return .result(value: answer.date, dialog: IntentDialog(answer.dialog), view: PrayerAnswerView(answer: answer))
    }
}
