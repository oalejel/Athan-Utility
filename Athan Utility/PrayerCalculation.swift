//
//  PrayerCalculation.swift
//  Athan Utility
//
//  The pure prayer-time calculation, kept out of AthanManager so targets that must not
//  carry its location manager / WatchConnectivity side effects (the watch complication
//  widget) compute times exactly the same way the app does.
//

import Foundation
import CoreLocation
import Adhan

/// Prayer times for the calendar day containing `referenceDate`, in `timeZone`.
/// Has no side effects.
func calculatePrayerTimes(referenceDate: Date,
                          coordinate: CLLocationCoordinate2D,
                          timeZone: TimeZone?,
                          prayerSettings: PrayerSettings,
                          adjustments: PrayerAdjustments?) -> PrayerTimes? {
    var cal = Calendar(identifier: Calendar.Identifier.gregorian)
    cal.timeZone = timeZone ?? cal.timeZone // if we want to pass a custom time zone not based on the device time zone
    let date = cal.dateComponents([.year, .month, .day], from: referenceDate)

    let method = prayerSettings.method
    var params = method.base.params
    params.madhab = prayerSettings.madhab
    params.highLatitudeRule = prayerSettings.latitudeRule
    // custom minute offsets
    if let adjustments = adjustments {
        params.adjustments = adjustments
    }

    // handle ummAlQura +30m isha adjustment on ramadan
    // note: add +1day to reference date to account for taraweeh
    //      being on the night before the first day of ramadan
    let hijriCal = Calendar(identifier: .islamicUmmAlQura)
    // +1 calendar day (DST-safe) so taraweeh on the night before Ramadan's
    // first day gets the +30m isha adjustment.
    let refPlusDay = cal.date(byAdding: .day, value: 1, to: referenceDate) ?? referenceDate.addingTimeInterval(24 * 60 * 60)
    let islamicComponents = hijriCal.dateComponents([.month], from: refPlusDay)
    if method == .standard(.ummAlQura) && islamicComponents.month == 9 {
        params.adjustments.isha += 30
    }

    let coordinates = method.applyRules(to: &params, coordinate: coordinate, date: date, calendar: cal)

    if let times = PrayerTimes(coordinates: coordinates, date: date, calculationParameters: params),
       abs(coordinate.latitude) < 60 || hasUsableSun(coordinates, date: date, params: params, userAdjustments: adjustments) {
        return times
    }
    // The sun doesn't rise or set here on this day (or only grazes the horizon, which puts
    // Asr on top of Dhuhr): the day of latitude 45° on the same meridian, the Islamic Fiqh
    // Council's ruling for places beyond 66°.
    let proxy = Coordinates(latitude: coordinate.latitude < 0 ? -45 : 45, longitude: coordinate.longitude)
    return PrayerTimes(coordinates: proxy, date: date, calculationParameters: params)
}

/// Whether the method gives a full set of prayers, in order, before the user's own minute
/// adjustments.
private func hasUsableSun(_ coordinates: Coordinates, date: DateComponents, params: CalculationParameters,
                          userAdjustments: PrayerAdjustments?) -> Bool {
    var plain = params
    if let user = userAdjustments {
        plain.adjustments.sunrise -= user.sunrise
        plain.adjustments.dhuhr -= user.dhuhr
        plain.adjustments.asr -= user.asr
        plain.adjustments.maghrib -= user.maghrib
    }
    guard let t = PrayerTimes(coordinates: coordinates, date: date, calculationParameters: plain) else { return false }
    return t.sunrise < t.dhuhr && t.dhuhr < t.asr && t.asr < t.maghrib
}
