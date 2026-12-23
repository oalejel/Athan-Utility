//
//  RegionalMethods.swift
//  Athan Utility
//
//  Calculation methods the Adhan package doesn't ship. Adhan's CalculationMethod is a
//  closed enum, so the app's picker works in terms of PrayerMethod: every Adhan method,
//  plus regional authorities layered on top of one of them. PrayerSettings stores the
//  regional choice separately from `calculationMethod` (which keeps the base method),
//  so older archives and older watch builds still decode and fall back to the base.
//
//  Only depends on Foundation + Adhan so every target that calculates times can use it.
//

import Foundation
import CoreLocation
import Adhan

enum PrayerMethod: Hashable, Codable {
    case standard(CalculationMethod)
    /// Ministry of Awqaf, Islamic Affairs and Holy Places, Jordan:
    /// Fajr 18°, Isha 18°, Maghrib 5 minutes after sunset.
    case jordan
    /// Inter-Masajed Shura of Edmonton (Al Rashid Mosque's published calendar). Fajr 18° and
    /// Isha 17°, with seasonal rules for the summer months when twilight never ends.
    case edmonton
    /// Islamsk Råd Norge (Islamic Council Norway), the shared national timetable:
    /// Fajr 16°, Isha 15°, with seasonal rules for the light months and the far north.
    case norway

    /// Every method offered in the pickers, in display order.
    static var allMethods: [PrayerMethod] {
        CalculationMethod.allCases.filter { $0 != .other }.map(PrayerMethod.standard) + [.jordan, .edmonton, .norway]
    }

    /// The Adhan method stored in `PrayerSettings.calculationMethod`. For regional methods,
    /// the closest standard one, which is what an older build reading the archive will use.
    var base: CalculationMethod {
        switch self {
        case .standard(let method): return method
        case .jordan, .edmonton, .norway: return .muslimWorldLeague
        }
    }

    /// Persisted in `PrayerSettings.regionalMethod`; nil for standard methods.
    var regionalID: String? {
        switch self {
        case .standard: return nil
        case .jordan: return "jordan"
        case .edmonton: return "edmonton"
        case .norway: return "norway"
        }
    }

    init(base: CalculationMethod, regionalID: String?) {
        switch regionalID {
        case "jordan": self = .jordan
        case "edmonton": self = .edmonton
        case "norway": self = .norway
        default: self = .standard(base)
        }
    }

    /// Applies this method's rules to `params`, which already carry the base method's
    /// angles plus the user's madhab, latitude rule and minute adjustments.
    /// Returns the coordinates to calculate at: the location itself, except where the sun
    /// doesn't rise or set there and the method takes the shape of the day from elsewhere.
    func applyRules(to params: inout CalculationParameters, coordinate: CLLocationCoordinate2D,
                    date: DateComponents, calendar: Calendar) -> Coordinates {
        switch self {
        case .standard:
            break
        case .jordan:
            params.ishaAngle = 18
            params.adjustments.maghrib += 5
        case .edmonton:
            EdmontonIMS.applyRules(to: &params, coordinate: coordinate, date: date, calendar: calendar)
        case .norway:
            return NorwayIRN.applyRules(to: &params, coordinate: coordinate, date: date)
        }
        return Coordinates(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
}

/// "Prayer Times Calculation for Edmonton and Surrounding Area" (Inter-Masajed Shura).
/// Times stay on 18° / 17° except:
///
/// Fajr
/// - May 21 – Jul 20: the Fajr period is the same fraction of the night as at latitude 45°
///   on the same day (18°).
/// - Apr 21 – May 20: that fraction is held at its April 20 value.
/// - Jul 21 – Aug 20: held at its August 21 value.
///
/// Isha
/// - Apr 21 – Aug 20: 1 hour 15 minutes after sunset.
/// - Mar 21 – Apr 20: the gap after sunset moves linearly from its 17° value on March 20
///   to 1h15 on April 21.
/// - Aug 21 – Sep 20: moves linearly from 1h15 on August 21 to its 17° value on September 21.
///
/// Adhan's PrayerTimes can't be edited after the fact, so the rules are expressed as
/// parameters for the day: a minute adjustment on Fajr and an `ishaInterval` for Isha.
enum EdmontonIMS {
    static let summerIshaMinutes = 75

    static func applyRules(to params: inout CalculationParameters, coordinate: CLLocationCoordinate2D,
                           date: DateComponents, calendar: Calendar) {
        let coordinates = Coordinates(latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard let year = date.year, let month = date.month, let day = date.day else { return }
        let monthDay = month * 100 + day
        // Reference calculations use the plain angles, without the user's minute adjustments
        // (those are still applied on top of the final result).
        var plain = params
        plain.adjustments = PrayerAdjustments()
        plain.ishaInterval = 0

        func components(_ m: Int, _ d: Int) -> DateComponents {
            DateComponents(year: year, month: m, day: d)
        }
        func daysBetween(_ a: DateComponents, _ b: DateComponents) -> Double? {
            guard let from = calendar.date(from: a), let to = calendar.date(from: b),
                  let days = calendar.dateComponents([.day], from: from, to: to).day else { return nil }
            return Double(days)
        }
        /// Minutes from sunset to Isha at 17° on the given day.
        func ishaGap(_ day: DateComponents) -> Double? {
            guard let times = PrayerTimes(coordinates: coordinates, date: day, calculationParameters: plain) else { return nil }
            return times.isha.timeIntervalSince(times.maghrib) / 60
        }
        /// (sunrise − Fajr) / (previous sunset → sunrise) at 18°.
        func fajrFraction(at coords: Coordinates, on day: DateComponents) -> Double? {
            guard let dayDate = calendar.date(from: day),
                  let previousDate = calendar.date(byAdding: .day, value: -1, to: dayDate),
                  let today = PrayerTimes(coordinates: coords, date: day, calculationParameters: plain),
                  let previous = PrayerTimes(coordinates: coords,
                                             date: calendar.dateComponents([.year, .month, .day], from: previousDate),
                                             calculationParameters: plain) else { return nil }
            let night = today.sunrise.timeIntervalSince(previous.maghrib)
            guard night > 0 else { return nil }
            return today.sunrise.timeIntervalSince(today.fajr) / night
        }

        // Isha
        switch monthDay {
        case 421...820:
            params.ishaInterval = summerIshaMinutes
        case 321...420:
            if let start = ishaGap(components(3, 20)),
               let elapsed = daysBetween(components(3, 20), date),
               let span = daysBetween(components(3, 20), components(4, 21)), span > 0 {
                let gap = start + (Double(summerIshaMinutes) - start) * elapsed / span
                params.ishaInterval = Int(gap.rounded())
            }
        case 821...920:
            if let end = ishaGap(components(9, 21)),
               let elapsed = daysBetween(components(8, 21), date),
               let span = daysBetween(components(8, 21), components(9, 21)), span > 0 {
                let gap = Double(summerIshaMinutes) + (end - Double(summerIshaMinutes)) * elapsed / span
                params.ishaInterval = Int(gap.rounded())
            }
        default:
            break
        }

        // Fajr
        let fraction: Double?
        switch monthDay {
        case 521...720:
            fraction = fajrFraction(at: Coordinates(latitude: 45, longitude: coordinate.longitude), on: date)
        case 421...520:
            fraction = fajrFraction(at: coordinates, on: components(4, 20))
        case 721...820:
            fraction = fajrFraction(at: coordinates, on: components(8, 21))
        default:
            fraction = nil
        }
        if let fraction = fraction,
           let dayDate = calendar.date(from: date),
           let previousDate = calendar.date(byAdding: .day, value: -1, to: dayDate),
           let today = PrayerTimes(coordinates: coordinates, date: date, calculationParameters: plain),
           let previous = PrayerTimes(coordinates: coordinates,
                                      date: calendar.dateComponents([.year, .month, .day], from: previousDate),
                                      calculationParameters: plain) {
            let night = today.sunrise.timeIntervalSince(previous.maghrib)
            let target = today.sunrise.addingTimeInterval(-fraction * night)
            let shift = target.timeIntervalSince(today.fajr) / 60
            params.adjustments.fajr += Int(shift.rounded())
        }
    }
}

/// The timetable Islamsk Råd Norge publishes for every municipality (bonnetid.no). The
/// council doesn't publish the rules behind it, so these were derived from its 2026 tables
/// for Kristiansand, Oslo, Bergen, Trondheim, Bodø and Tromsø.
///
/// Everywhere: Fajr 16°, Isha 15°, Maghrib 4 minutes after sunset, and Dhuhr 5 minutes after
/// solar noon (10 between the equinoxes).
///
/// South of 66°, while twilight is too long:
/// - Fajr keeps the clock time it had when it reached 150 minutes before sunrise in spring
///   (161 in late summer; both grow towards the north), and is never closer to sunrise than an hour.
/// - Isha, from the day it reaches 22:00 summer time, moves in a straight line to its value
///   at the solstice, and is never closer to Maghrib than 40 minutes.
///
/// North of 66°:
/// - Fajr and Isha are at most 9 hours from solar noon.
/// - Around the midnight sun and the polar night the day takes the length it has in Makkah,
///   centred on local solar noon, easing in and out over the surrounding weeks.
///
/// Where the council's table prints a sunrise earlier than Fajr (midnight sun), sunrise
/// follows Makkah too, so the prayers stay in order.
enum NorwayIRN {
    /// Where the sun stops setting in June.
    private static let polarLatitude = 65.7
    private static let makkahLatitude = 21.4225

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private struct Day {
        var fajr, sunrise, dhuhr, asr, maghrib, isha: Date
    }

    static func applyRules(to params: inout CalculationParameters, coordinate: CLLocationCoordinate2D,
                           date: DateComponents) -> Coordinates {
        params.fajrAngle = 16
        params.ishaAngle = 15
        let here = Coordinates(latitude: coordinate.latitude, longitude: coordinate.longitude)
        // Chosen by hand somewhere else: just the angles, with the user's latitude rule.
        guard (57...82).contains(coordinate.latitude), (3...33).contains(coordinate.longitude),
              let year = date.year, let month = date.month, let dayOfMonth = date.day,
              let day = utc.date(from: DateComponents(year: year, month: month, day: dayOfMonth)) else { return here }
        params.highLatitudeRule = .middleOfTheNight

        var plain = params
        plain.adjustments = PrayerAdjustments()
        let model = Model(coordinate: coordinate, here: here, params: plain, year: year)
        guard let target = coordinate.latitude < polarLatitude ? model.southern(day) : model.northern(day) else { return here }

        // PrayerTimes can't be edited afterwards, so the rules become minute adjustments on
        // top of the plain times: local ones, or Makkah's where the sun doesn't rise or set.
        let atMakkahLatitude = Coordinates(latitude: makkahLatitude, longitude: coordinate.longitude)
        let base: Day, coordinates: Coordinates
        if let local = model.plainDay(day, at: here) {
            (base, coordinates) = (local, here)
        } else if let proxy = model.plainDay(day, at: atMakkahLatitude) {
            (base, coordinates) = (proxy, atMakkahLatitude)
        } else { return here }

        func minutes(_ a: Date, _ b: Date) -> Int { Int((a.timeIntervalSince(b) / 60).rounded()) }
        params.adjustments.fajr += minutes(target.fajr, base.fajr)
        params.adjustments.sunrise += minutes(target.sunrise, base.sunrise)
        params.adjustments.dhuhr += minutes(target.dhuhr, base.dhuhr)
        params.adjustments.asr += minutes(target.asr, base.asr)
        params.adjustments.maghrib += minutes(target.maghrib, base.maghrib)
        params.adjustments.isha += minutes(target.isha, base.isha)
        return coordinates
    }

    private struct Model {
        let coordinate: CLLocationCoordinate2D
        let here: Coordinates
        let params: CalculationParameters
        let year: Int

        // MARK: Days

        func day(_ month: Int, _ day: Int, year: Int? = nil) -> Date {
            utc.date(from: DateComponents(year: year ?? self.year, month: month, day: day))!
        }

        func adding(_ days: Int, to d: Date) -> Date { d + TimeInterval(days) * 86400 }
        func days(from a: Date, to b: Date) -> Double { b.timeIntervalSince(a) / 86400 }

        /// First day in the range for which `test` holds, given that it holds from then on.
        func first(from a: Date, to b: Date, where test: (Date) -> Bool) -> Date? {
            guard test(b) else { return nil }
            var lo = 0, hi = Int(days(from: a, to: b))
            while lo < hi {
                let mid = (lo + hi) / 2
                if test(adding(mid, to: a)) { hi = mid } else { lo = mid + 1 }
            }
            return adding(lo, to: a)
        }

        /// Last day in the range for which `test` holds, given that it holds up to then.
        func last(from a: Date, to b: Date, where test: (Date) -> Bool) -> Date? {
            guard test(a) else { return nil }
            var lo = 0, hi = Int(days(from: a, to: b))
            while lo < hi {
                let mid = (lo + hi + 1) / 2
                if test(adding(mid, to: a)) { lo = mid } else { hi = mid - 1 }
            }
            return adding(lo, to: a)
        }

        // MARK: Sun

        func plainDay(_ d: Date, at c: Coordinates, params p: CalculationParameters? = nil) -> Day? {
            let comps = utc.dateComponents([.year, .month, .day], from: d)
            guard let t = PrayerTimes(coordinates: c, date: comps, calculationParameters: p ?? params) else { return nil }
            return Day(fajr: t.fajr, sunrise: t.sunrise, dhuhr: t.dhuhr, asr: t.asr, maghrib: t.maghrib, isha: t.isha)
        }

        /// The plain day with the council's margins on Dhuhr and Maghrib. Adhan's Muslim
        /// World League base already puts Dhuhr a minute after noon.
        func local(_ d: Date) -> Day? {
            guard var t = plainDay(d, at: here) else { return nil }
            t.dhuhr += dhuhrMargin(d)
            t.maghrib += 4 * 60
            return t
        }

        func dhuhrMargin(_ d: Date) -> TimeInterval {
            let c = utc.dateComponents([.month, .day], from: d)
            return (321...920).contains(c.month! * 100 + c.day!) ? 9 * 60 : 4 * 60
        }

        /// Hours of daylight; 0 in the polar night and 24 under the midnight sun.
        func daylight(_ d: Date) -> Double {
            let n = days(from: day(1, 1, year: 2000), to: d)
            let rad = Double.pi / 180
            let g = (357.529 + 0.98560028 * n) * rad
            let lambda = (280.459 + 0.98564736 * n + 1.915 * sin(g) + 0.020 * sin(2 * g)) * rad
            let decl = asin(sin(23.439 * rad) * sin(lambda))
            let phi = coordinate.latitude * rad
            let cosH = (sin(-0.833 * rad) - sin(phi) * sin(decl)) / (cos(phi) * cos(decl))
            if cosH >= 1 { return 0 }
            if cosH <= -1 { return 24 }
            return acos(cosH) / rad / 7.5
        }

        // MARK: South of 66°

        func southern(_ d: Date) -> Day? {
            guard var t = local(d) else { return nil }
            let solstice = day(6, 21)
            let spring = d <= solstice

            // True as well where twilight lasts all night and Adhan caps Fajr at the middle of it.
            func fajrReaches(_ gap: Double, _ x: Date) -> Bool {
                guard let t = plainDay(x, at: here) else { return true }
                let halfNight = (86400 - t.maghrib.timeIntervalSince(t.sunrise)) / 120
                return t.sunrise.timeIntervalSince(t.fajr) / 60 >= min(gap, halfNight - 3)
            }
            let fajrHold = spring
                ? first(from: day(3, 1), to: solstice) { fajrReaches(150 + 4.4 * max(0, coordinate.latitude - 63.4), $0) }
                : last(from: adding(1, to: solstice), to: day(10, 5)) { fajrReaches(161 + 1.6 * max(0, coordinate.latitude - 60), $0) }
            if let hold = fajrHold, spring ? d >= hold : d <= hold, let held = plainDay(hold, at: here)?.fajr {
                t.fajr = min(held + d.timeIntervalSince(hold), t.sunrise - 3600)
            }

            func reachesTen(_ x: Date) -> Bool { plainDay(x, at: here).map { $0.isha >= x + 20 * 3600 } ?? true }
            let ishaHold = spring
                ? first(from: day(2, 1), to: solstice, where: reachesTen)
                : last(from: solstice, to: day(11, 1), where: reachesTen)
            if let hold = ishaHold, spring ? d >= hold : d <= hold,
               let start = plainDay(hold, at: here)?.isha, let peak = local(solstice)?.maghrib {
                let line = lerp(d, hold, start, solstice, peak + 40 * 60)
                t.isha = max(line, t.maghrib + 40 * 60)
            }
            t.asr = max(t.asr, t.dhuhr + t.maghrib.timeIntervalSince(t.dhuhr) / 4)
            return t
        }

        // MARK: North of 66°

        /// The day as long as it is in Makkah, around solar noon here.
        func makkah(_ d: Date) -> Day? {
            var p = params
            p.fajrAngle = 18.5
            p.ishaAngle = 17
            guard var t = plainDay(d, at: Coordinates(latitude: makkahLatitude, longitude: coordinate.longitude), params: p) else { return nil }
            t.dhuhr += dhuhrMargin(d)
            return t
        }

        /// Local times where the sun rises and sets, Makkah's otherwise.
        func northernPlain(_ d: Date) -> Day? {
            guard let shape = makkah(d) else { return nil }
            let noon = shape.dhuhr - dhuhrMargin(d) - 60
            guard var t = local(d) else { return shape }
            let sunset = t.maghrib - 4 * 60
            t.fajr = max(t.fajr, noon - 9 * 3600)
            t.isha = min(t.isha, noon + 9 * 3600)
            t.maghrib = min(max(t.maghrib, noon + 126 * 60), t.isha - 55 * 60)
            // With the sun this low at noon, the shadow rule puts Asr on top of Dhuhr.
            let midAfternoon = t.dhuhr + t.maghrib.timeIntervalSince(t.dhuhr) / 2
            t.asr = t.asr < sunset ? max(t.asr, midAfternoon) : midAfternoon
            t.asr = min(t.asr, t.maghrib - 20 * 60)
            return t
        }

        func northern(_ d: Date) -> Day? {
            guard var t = northernPlain(d) else { return nil }

            // Midnight sun, eased in over two weeks: Maghrib first, then Fajr and Isha.
            let solstice = day(6, 21)
            let north = coordinate.latitude - 67.3
            let springHours = 16.3 - 0.1 * north, autumnHours = 16.6 - 0.3 * north
            func long(_ x: Date) -> Bool { daylight(x) >= (x < solstice ? springHours : autumnHours) }
            if let from = first(from: day(3, 1), to: solstice, where: long),
               let to = last(from: solstice, to: day(10, 1), where: long), d >= from, d <= to {
                let ease: (Int) -> (Date, Date)? = { week in
                    if d <= adding(7 * (week + 1), to: from) { return (adding(7 * week, to: from), adding(7 * (week + 1), to: from)) }
                    if d >= adding(-7 * (week + 1), to: to) { return (adding(-7 * week, to: to), adding(-7 * (week + 1), to: to)) }
                    return nil
                }
                t.asr = blend(d, ease(0), \.asr) ?? t.asr
                t.maghrib = blend(d, ease(0), \.maghrib) ?? t.maghrib
                t.fajr = blend(d, ease(1), \.fajr) ?? t.fajr
                t.sunrise = blend(d, ease(1), \.sunrise) ?? t.sunrise
                t.isha = blend(d, ease(1), \.isha) ?? t.isha
                t.sunrise = max(t.sunrise, t.fajr + 15 * 60)
                return t
            }

            // Polar night, eased in and out over about a month.
            let midwinterYear = d < solstice ? year - 1 : year
            let midwinter = day(12, 21, year: midwinterYear)
            guard daylight(midwinter) == 0,
                  let start = first(from: day(9, 25, year: midwinterYear), to: midwinter, where: { daylight($0) == 0 }),
                  let end = last(from: midwinter, to: day(3, 20, year: midwinterYear + 1), where: { daylight($0) == 0 }) else { return t }
            let into = (adding(-29, to: start), start)
            let out = (adding(27, to: end), adding(-1, to: end))
            guard d >= into.0, d <= out.0 else { return t }
            let ease: (Date, Date)? = d <= into.1 ? into : (d >= out.1 ? out : nil)
            let sunrise = local(d)?.sunrise
            for key in [\Day.fajr, \.asr, \.maghrib, \.isha] {
                t[keyPath: key] = blend(d, ease, key) ?? t[keyPath: key]
            }
            // No sunrise to show: the council prints solar noon.
            t.sunrise = min(sunrise ?? .distantFuture, t.dhuhr - 5 * 60)
            return t
        }

        /// Between the local time on the first day of `ease` and Makkah's on the second, as
        /// a straight line on the clock; Makkah's outright when there is nothing to ease.
        func blend(_ d: Date, _ ease: (Date, Date)?, _ key: KeyPath<Day, Date>) -> Date? {
            guard let (a, b) = ease else { return makkah(d)?[keyPath: key] }
            if (a <= b && d < a) || (a > b && d > a) { return nil }
            guard let start = northernPlain(a)?[keyPath: key], let end = makkah(b)?[keyPath: key] else { return nil }
            return lerp(d, a, start, b, end)
        }

        func lerp(_ d: Date, _ a: Date, _ ta: Date, _ b: Date, _ tb: Date) -> Date {
            guard a != b else { return tb + d.timeIntervalSince(b) }
            let clockA = ta.timeIntervalSince(a), clockB = tb.timeIntervalSince(b)
            return d + clockA + (clockB - clockA) * days(from: a, to: d) / days(from: a, to: b)
        }
    }
}
