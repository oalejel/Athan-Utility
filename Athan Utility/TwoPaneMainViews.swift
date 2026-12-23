//
//  TwoPaneMainViews.swift
//  Athan Utility
//
//  Pieces used only by the main screen's two-pane layout (regular width: iPhone Duo's
//  inner display, iPad): the date header, the summary of the settings the times are
//  calculated with, and the 24-hour day ribbon that spans both panes.
//

import SwiftUI
import Adhan

// MARK: - Date header

/// Gregorian date over the Hijri date, which keeps the single-column layout's
/// behaviour: tap it for the calendar callout, and tap the times list to reveal arrows
/// that step through days.
struct TwoPaneDateHeader: View {
    /// Under the portrait clock: centred on it, a little larger, with a day arrow on each
    /// side of the Hijri date so that the date keeps the middle while they are hidden.
    var centered = false

    @ObservedObject private var browse = DayBrowseState.shared
    @ObservedObject private var callout = HijriCalloutState.shared
    @State private var hijriRevision = 0

    private var gregorianString: String {
        let df = DateFormatter()
        df.setLocalizedDateFormatFromTemplate("EEEEMMMMd")
        df.timeZone = LocationSettings.shared.timeZone
        if Locale.preferredLanguages.first?.hasPrefix("ar") ?? false {
            df.locale = Locale(identifier: "ar_SY")
        }
        return df.string(from: browse.displayDate)
    }

    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: centered ? 0 : 2) {
            // Redrawn every minute: a screen left on overnight must not keep yesterday's date.
            TimelineView(.everyMinute) { _ in
                Text(gregorianString)
                    .font((centered ? Font.title2 : .title3).weight(.bold))
                    .foregroundColor(.white)
                    .lineLimit(centered ? 1 : nil)
                    .minimumScaleFactor(centered ? 0.6 : 1)
            }
            HStack(spacing: 0) {
                if centered { dayArrow(systemName: "chevron.backward", delta: -1) }
                HStack(spacing: 6) {
                    TimelineView(.everyMinute) { _ in
                        Text(MainSwiftUI.hijriDateString(date: browse.displayDate, isAccessibilityLabel: false))
                            .font((centered ? Font.title3 : .body).weight(.semibold))
                            .foregroundColor(Color(.lightText))
                            .lineLimit(centered ? 1 : nil)
                            .id(hijriRevision)
                            .accessibilityLabel(MainSwiftUI.hijriDateString(date: browse.displayDate, isAccessibilityLabel: true))
                    }
                    if !browse.offsetLabel.isEmpty {
                        Text(browse.offsetLabel)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(.yellow)
                            .transition(.opacity)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.2)) { callout.isPresented.toggle() }
                }
                .accessibilityElement(children: .combine)
                .accessibilityHint(Text(NSLocalizedString("hijri_tap_hint", value: "Double-tap to show today's Gregorian date and calendar options", comment: "")))
                .accessibilityAddTraits(.isButton)

                if centered {
                    dayArrow(systemName: "chevron.forward", delta: 1)
                } else {
                    dayArrow(systemName: "chevron.left", delta: -1)
                    dayArrow(systemName: "chevron.right", delta: 1)
                }
            }
            .overlay(
                Group {
                    if callout.isPresented {
                        HijriCalloutView(
                            onChange: { hijriRevision += 1 },
                            onDone: { withAnimation(.easeInOut(duration: 0.2)) { callout.isPresented = false } },
                            pointsUp: centered
                        )
                        .fixedSize()
                        .alignmentGuide(.top) { _ in -30 } // drop below the date line
                        .offset(y: centered ? 32 : 0)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                    }
                },
                alignment: centered ? .top : .topLeading
            )
            .zIndex(callout.isPresented ? 10 : 0)
        }
    }

    private func dayArrow(systemName: String, delta: Int) -> some View {
        Button {
            browse.step(delta)
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Color(.lightText))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(browse.isActive ? 1 : 0)
        .allowsHitTesting(browse.isActive)
        .accessibilityLabel(Text(delta < 0
            ? NSLocalizedString("day_previous", value: "Previous day", comment: "")
            : NSLocalizedString("day_next", value: "Next day", comment: "")))
        .accessibilityHidden(!browse.isActive)
    }
}

// MARK: - Settings summary

/// What today's times are calculated with, as six tiles that each open the matching
/// part of Settings. Text wraps rather than truncating, so a long method name such as
/// "Moonsighting Committee" reads in full.
struct SettingsSummaryGrid: View, Equatable {
    /// Changes whenever the times are recalculated, which is what a settings change does.
    /// The grid re-reads settings only then, not on every one-second tick of the screen.
    let refreshKey: Date
    /// Puts the prayer log in the Asr tile's place (Asr moves into the Method tile).
    /// Only the opened iPhone Duo for now; iPad keeps the Asr tile.
    var showsPrayerLog = false
    let onOpen: (SettingsSectionType, SettingsScrollTarget?) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.refreshKey == rhs.refreshKey && lhs.showsPrayerLog == rhs.showsPrayerLog
    }

    private enum Cell { case setting(SettingTileModel), prayerLog }

    var body: some View {
        let tiles: [Cell] = showsPrayerLog
            ? SettingTileModel.current(asrInMethod: true).enumerated().flatMap { i, t in i == 0 ? [.setting(t), .prayerLog] : [.setting(t)] }
            : SettingTileModel.current().map { .setting($0) }
        VStack(spacing: 8) {
            ForEach(0..<(tiles.count + 1) / 2, id: \.self) { row in
                HStack(alignment: .top, spacing: 8) {
                    cell(tiles[row * 2])
                    if row * 2 + 1 < tiles.count {
                        cell(tiles[row * 2 + 1])
                    } else {
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Title and drawing side by side when the title fits on one line; otherwise the
    /// drawing goes above it, so a long title never breaks mid-word.
    @ViewBuilder private func titleRow(_ t: SettingTileModel) -> some View {
        let title = Text(t.label.uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(0.6)
            .foregroundColor(.white.opacity(0.55))
        let glyph = SettingGlyph(kind: t.glyph).frame(width: 40, height: 22)
        let stacked = VStack(alignment: .leading, spacing: 4) {
            glyph
            title.fixedSize(horizontal: false, vertical: true)
        }
        if #available(iOS 16.0, *) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 8) {
                    title.lineLimit(1).fixedSize()
                    Spacer(minLength: 0)
                    glyph
                }
                stacked
            }
        } else {
            stacked
        }
    }

    @ViewBuilder private func cell(_ c: Cell) -> some View {
        switch c {
        case .setting(let t): tile(t)
        case .prayerLog: PrayerLogTile()
        }
    }

    private func tile(_ t: SettingTileModel) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onOpen(t.section, t.scrollTarget)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                titleRow(t)
                Text(t.value)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text(t.detail)
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(white: 0, opacity: 0.26)))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(t.label): \(t.value). \(t.detail)"))
        .accessibilityAddTraits(.isButton)
    }
}

struct SettingTileModel {
    enum Glyph {
        case method, asr(hanafi: Bool), alerts([AlertDot]), reminder, latitude, adjustments
    }
    enum AlertDot { case sound, silent, off }

    let label: String
    let value: String
    let detail: String
    let glyph: Glyph
    let section: SettingsSectionType
    var scrollTarget: SettingsScrollTarget? = nil

    private static let fivePrayers: [Prayer] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

    static func current(asrInMethod: Bool = false) -> [SettingTileModel] {
        let manager = AthanManager.shared
        let ps = manager.prayerSettings
        let notes = manager.notificationSettings
        if asrInMethod {
            return [method(ps, withAsr: true), alerts(notes), reminders(notes), latitude(ps), adjustments(notes)]
        }
        return [method(ps), asr(ps, times: manager.todayTimes), alerts(notes),
                reminders(notes), latitude(ps), adjustments(notes)]
    }

    private static func degrees(_ value: Double) -> String {
        let f = NumberFormatter()
        f.maximumFractionDigits = 1
        return (f.string(from: NSNumber(value: value)) ?? "\(value)") + "°"
    }

    private static func method(_ ps: PrayerSettings, withAsr: Bool = false) -> SettingTileModel {
        var params = ps.method.base.params
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = LocationSettings.shared.timeZone
        ps.method.applyRules(to: &params, coordinate: LocationSettings.shared.locationCoordinate,
                             date: cal.dateComponents([.year, .month, .day], from: athanNow()), calendar: cal)
        let fajr = String(format: NSLocalizedString("summary_fajr_angle", value: "Fajr %@", comment: "Fajr twilight angle, e.g. Fajr 15°"), degrees(params.fajrAngle))
        let isha = params.ishaInterval > 0
            ? String(format: NSLocalizedString("summary_isha_interval", value: "Isha %d min after Maghrib", comment: ""), params.ishaInterval)
            : String(format: NSLocalizedString("summary_isha_angle", value: "Isha %@", comment: "Isha twilight angle, e.g. Isha 15°"), degrees(params.ishaAngle))
        return SettingTileModel(label: NSLocalizedString("summary_method", value: "Method", comment: "Settings summary tile title"),
                                value: ps.method.localizedString(),
                                detail: ([fajr, isha] + (withAsr ? [asrName(ps)] : [])).joined(separator: " · "),
                                glyph: .method, section: .CalculationMethod)
    }

    private static func asrName(_ ps: PrayerSettings) -> String {
        ps.madhab == .hanafi
            ? NSLocalizedString("summary_asr_hanafi_short", value: "Asr Hanafi", comment: "Method tile detail")
            : NSLocalizedString("summary_asr_standard_short", value: "Asr standard", comment: "Method tile detail")
    }

    private static func asr(_ ps: PrayerSettings, times: PrayerTimes?) -> SettingTileModel {
        let hanafi = ps.madhab == .hanafi
        var detail = hanafi
            ? NSLocalizedString("summary_asr_hanafi", value: "Shadow twice its height", comment: "How Hanafi Asr is defined")
            : NSLocalizedString("summary_asr_standard", value: "Shadow equals its height", comment: "How standard Asr is defined")
        if let asr = times?.asr {
            let df = DateFormatter()
            df.timeStyle = .short
            df.timeZone = LocationSettings.shared.timeZone
            detail += " · " + df.string(from: asr)
        }
        return SettingTileModel(label: Prayer.asr.localizedOrCustomString(),
                                value: hanafi ? ps.madhab.stringValue()
                                              : NSLocalizedString("summary_asr_standard_name", value: "Standard", comment: "Shafi'i, Maliki and Hanbali Asr"),
                                detail: detail, glyph: .asr(hanafi: hanafi), section: .General, scrollTarget: .madhab)
    }

    private static func alerts(_ notes: NotificationSettings) -> SettingTileModel {
        func dot(_ p: Prayer) -> AlertDot {
            guard let s = notes.settings[p], s.athanAlertEnabled else { return .off }
            return s.athanSoundEnabled ? .sound : .silent
        }
        let dots = [Prayer.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha].map(dot)
        let main = fivePrayers.map(dot)
        let sound = main.filter { $0 == .sound }.count
        let silent = main.filter { $0 == .silent }.count
        let value: String
        if sound > 0 {
            value = String(format: NSLocalizedString("summary_alerts_sound", value: "Sound for %d prayers", comment: ""), sound)
        } else if silent > 0 {
            value = String(format: NSLocalizedString("summary_alerts_silent", value: "Silent for %d prayers", comment: ""), silent)
        } else {
            value = NSLocalizedString("summary_off", value: "Off", comment: "")
        }
        var parts: [String] = []
        if sound > 0 && silent > 0 {
            parts.append(String(format: NSLocalizedString("summary_alerts_more_silent", value: "%d silent", comment: ""), silent))
        }
        switch dots[1] {
        case .sound: parts.append(NSLocalizedString("summary_sunrise_sound", value: "Sunrise has sound", comment: ""))
        case .silent: parts.append(NSLocalizedString("summary_sunrise_silent", value: "Sunrise is silent", comment: ""))
        case .off: parts.append(NSLocalizedString("summary_sunrise_off", value: "No Sunrise alert", comment: ""))
        }
        return SettingTileModel(label: NSLocalizedString("summary_alerts", value: "Athan alerts", comment: ""),
                                value: value, detail: parts.joined(separator: " · "),
                                glyph: .alerts(dots), section: .General, scrollTarget: .notifications)
    }

    private static func reminders(_ notes: NotificationSettings) -> SettingTileModel {
        let on = fivePrayers.filter { notes.settings[$0]?.reminderAlertEnabled ?? false }
        let offsets = Set(on.compactMap { notes.settings[$0]?.reminderOffset })
        let value: String
        if on.isEmpty {
            value = NSLocalizedString("summary_off", value: "Off", comment: "")
        } else if offsets.count == 1, let m = offsets.first {
            value = String(format: NSLocalizedString("summary_reminder_minutes", value: "%d min before", comment: ""), m)
        } else {
            value = NSLocalizedString("summary_reminder_varies", value: "Varies by prayer", comment: "")
        }
        let detail: String
        if on.isEmpty {
            detail = NSLocalizedString("summary_reminder_none", value: "No reminders before prayers", comment: "")
        } else if on.count == fivePrayers.count {
            detail = NSLocalizedString("summary_reminder_every", value: "Every prayer", comment: "")
        } else {
            detail = ListFormatter.localizedString(byJoining: on.map { $0.localizedOrCustomString() })
        }
        return SettingTileModel(label: NSLocalizedString("summary_reminders", value: "Reminders", comment: ""),
                                value: value, detail: detail, glyph: .reminder, section: .General, scrollTarget: .notifications)
    }

    private static func latitude(_ ps: PrayerSettings) -> SettingTileModel {
        let rule = ps.latitudeRule ?? .middleOfTheNight
        let detail = latitudeRuleChangesTimes(ps)
            ? NSLocalizedString("summary_latitude_active", value: "Setting Fajr and Isha today", comment: "")
            : NSLocalizedString("summary_latitude_idle", value: "Not needed here today", comment: "")
        return SettingTileModel(label: Strings.highLatitudeRuleTitle, value: rule.localizedString(),
                                detail: detail, glyph: .latitude, section: .General, scrollTarget: .highLatitude)
    }

    /// Whether the high-latitude rule is what decides today's Fajr or Isha here. Each rule
    /// only clamps times that the twilight angle would put too deep into the night, so
    /// when every rule gives the same Fajr and Isha, none of them is in play.
    private static func latitudeRuleChangesTimes(_ ps: PrayerSettings) -> Bool {
        let manager = AthanManager.shared
        let tz = manager.locationSettings.timeZone
        func times(_ rule: HighLatitudeRule) -> PrayerTimes? {
            let copy = ps.copy() as! PrayerSettings
            copy.latitudeRule = rule
            return manager.calculateTimes(referenceDate: athanNow(), customTimeZone: tz,
                                          adjustments: nil, prayerSettingsOverride: copy)
        }
        let all = [HighLatitudeRule.middleOfTheNight, .seventhOfTheNight, .twilightAngle].compactMap(times)
        guard let mine = times(ps.latitudeRule ?? .middleOfTheNight), !all.isEmpty else { return false }
        let fajrs = all.map(\.fajr), ishas = all.map(\.isha)
        if Set(fajrs).count == 1 && Set(ishas).count == 1 { return false }
        // the unclamped time is the earliest Fajr and latest Isha any rule gives
        return mine.fajr > fajrs.min()! || mine.isha < ishas.max()!
            || (Set(fajrs).count == all.count && Set(ishas).count == all.count)
    }

    private static func adjustments(_ notes: NotificationSettings) -> SettingTileModel {
        let all: [Prayer] = [.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha]
        let changed = all.compactMap { p -> (Prayer, Int)? in
            let m = notes.settings[p]?.athanOffset ?? 0
            return m == 0 ? nil : (p, m)
        }
        func signed(_ m: Int) -> String { m > 0 ? "+\(m)" : "\u{2212}\(abs(m))" }
        let value: String, detail: String
        if changed.isEmpty {
            value = NSLocalizedString("summary_adjust_none", value: "None", comment: "No prayer time adjustments")
            detail = NSLocalizedString("summary_adjust_none_detail", value: "Times shown as calculated", comment: "")
        } else {
            value = changed.count == 1
                ? String(format: NSLocalizedString("summary_adjust_one", value: "%@ %@ min", comment: "e.g. Fajr +2 min"),
                         changed[0].0.localizedOrCustomString(), signed(changed[0].1))
                : String(format: NSLocalizedString("summary_adjust_many", value: "%d times adjusted", comment: ""), changed.count)
            detail = changed.count == 1
                ? NSLocalizedString("summary_adjust_one_detail", value: "Others as calculated", comment: "")
                : changed.map { "\($0.0.localizedOrCustomString()) \(signed($0.1))" }.joined(separator: " · ")
        }
        return SettingTileModel(label: NSLocalizedString("summary_adjust", value: "Adjustments", comment: "Prayer time minute adjustments"),
                                value: value, detail: detail, glyph: .adjustments, section: .General, scrollTarget: .notifications)
    }
}

/// Small explanatory drawings beside each tile's title.
private struct SettingGlyph: View {
    let kind: SettingTileModel.Glyph

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let faint = GraphicsContext.Shading.color(.white.opacity(0.5))
            let peach = Color(red: 1, green: 0.82, blue: 0.65)
            switch kind {
            case .method:
                // horizon, with the sun below it at dawn (left) and nightfall (right)
                ctx.stroke(Path { $0.move(to: .init(x: 1, y: 7)); $0.addLine(to: .init(x: w - 1, y: 7)) }, with: faint, lineWidth: 1.5)
                let rays = Path { p in
                    p.move(to: .init(x: w / 2, y: 7)); p.addLine(to: .init(x: 4, y: 14))
                    p.move(to: .init(x: w / 2, y: 7)); p.addLine(to: .init(x: w - 4, y: 14))
                }
                ctx.stroke(rays, with: .color(.white.opacity(0.85)), style: .init(lineWidth: 1.5, dash: [2, 2]))
                ctx.fill(Path(ellipseIn: .init(x: 0.8, y: 11.8, width: 6.4, height: 6.4)), with: .color(peach))
                ctx.fill(Path(ellipseIn: .init(x: w - 7.2, y: 11.8, width: 6.4, height: 6.4)), with: .color(Color(red: 0.62, green: 0.71, blue: 1)))
            case .asr(let hanafi):
                // a stick and its afternoon shadow: once its height, or twice
                ctx.fill(Path(ellipseIn: .init(x: w - 8, y: 1, width: 6, height: 6)), with: .color(peach))
                ctx.stroke(Path { $0.move(to: .init(x: 1, y: h - 2)); $0.addLine(to: .init(x: w - 1, y: h - 2)) }, with: faint, lineWidth: 1.5)
                let base = CGPoint(x: 26, y: h - 2), stick: CGFloat = 9
                ctx.stroke(Path { $0.move(to: base); $0.addLine(to: .init(x: base.x, y: base.y - stick)) },
                           with: .color(.white), style: .init(lineWidth: 2.5, lineCap: .round))
                ctx.stroke(Path { $0.move(to: base); $0.addLine(to: .init(x: base.x - stick * (hanafi ? 2 : 1), y: base.y)) },
                           with: .color(.white.opacity(0.45)), style: .init(lineWidth: 4, lineCap: .round))
            case .alerts(let dots):
                // one dot per time, Fajr to Isha: filled for sound, ringed for silent
                let step = (w - 8) / CGFloat(max(1, dots.count - 1))
                for (i, d) in dots.enumerated() {
                    let c = CGPoint(x: 4 + CGFloat(i) * step, y: h / 2)
                    switch d {
                    case .sound: ctx.fill(Path(ellipseIn: .init(x: c.x - 3, y: c.y - 3, width: 6, height: 6)), with: .color(.green))
                    case .silent: ctx.stroke(Path(ellipseIn: .init(x: c.x - 2.6, y: c.y - 2.6, width: 5.2, height: 5.2)), with: .color(.green), lineWidth: 1.4)
                    case .off: ctx.stroke(Path(ellipseIn: .init(x: c.x - 2.4, y: c.y - 2.4, width: 4.8, height: 4.8)), with: faint, lineWidth: 1.2)
                    }
                }
            case .reminder:
                // a clock face with the quarter hour before the athan shaded
                let c = CGPoint(x: w - 11, y: h / 2), r: CGFloat = 9
                ctx.stroke(Path(ellipseIn: .init(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.6)), lineWidth: 1.5)
                var wedge = Path()
                wedge.move(to: c)
                wedge.addArc(center: c, radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
                wedge.closeSubpath()
                ctx.fill(wedge, with: .color(peach.opacity(0.85)))
            case .latitude:
                // sunset to Fajr, split at the middle of the night
                ctx.fill(Path(roundedRect: .init(x: 2, y: 8, width: w - 4, height: 7), cornerRadius: 3.5), with: .color(.white.opacity(0.18)))
                ctx.fill(Path(roundedRect: .init(x: 2, y: 8, width: (w - 4) / 2, height: 7), cornerRadius: 3.5), with: .color(Color(red: 0.62, green: 0.71, blue: 1).opacity(0.6)))
                ctx.stroke(Path { $0.move(to: .init(x: w / 2, y: 3)); $0.addLine(to: .init(x: w / 2, y: h - 2)) }, with: .color(.white), lineWidth: 1.5)
            case .adjustments:
                // a minute slider resting at zero
                ctx.stroke(Path { $0.move(to: .init(x: 3, y: h / 2)); $0.addLine(to: .init(x: w - 3, y: h / 2)) },
                           with: .color(.white.opacity(0.35)), style: .init(lineWidth: 2, lineCap: .round))
                ctx.fill(Path(ellipseIn: .init(x: w / 2 - 5, y: h / 2 - 5, width: 10, height: 10)), with: .color(.white))
                let pm = Path { p in
                    p.move(to: .init(x: 3, y: 4)); p.addLine(to: .init(x: 8, y: 4))
                    p.move(to: .init(x: 5.5, y: 1.5)); p.addLine(to: .init(x: 5.5, y: 6.5))
                    p.move(to: .init(x: w - 8, y: 4)); p.addLine(to: .init(x: w - 3, y: 4))
                }
                ctx.stroke(pm, with: .color(.white.opacity(0.6)), style: .init(lineWidth: 1.4, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Day ribbon

/// Today from midnight to midnight: the sky's colour through the day, the sun's path
/// (which peaks lower on short days), the last third of the night, a marker for now,
/// and every prayer named beneath. Names that would collide drop to a second row,
/// which is what keeps a four-hour winter day in the far north readable.
struct DayRibbonView: View, Equatable {
    let times: PrayerTimes
    /// nil while browsing another day: "now" isn't on it.
    let now: Date?
    let current: Prayer?
    let timeZone: TimeZone
    /// Taller on iPad, where there is room for it.
    var stripHeight: CGFloat = 64

    static func == (l: Self, r: Self) -> Bool {
        l.stripHeight == r.stripHeight && l.times.fajr == r.times.fajr && l.times.isha == r.times.isha && l.times.asr == r.times.asr
            && l.current == r.current && l.timeZone == r.timeZone
            && l.now.map { Int($0.timeIntervalSince1970 / 60) } == r.now.map { Int($0.timeIntervalSince1970 / 60) }
    }

    private static let rowPitch: CGFloat = 19
    private static let labelFont = UIFont.systemFont(ofSize: 12, weight: .bold)

    private struct Mark { let name: String; let hour: Double; let isCurrent: Bool; let isLastThird: Bool }

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        return c
    }

    /// Hours since local midnight, wrapped into 0..<24.
    private func hour(_ d: Date) -> Double {
        let start = calendar.startOfDay(for: times.dhuhr)
        let h = d.timeIntervalSince(start) / 3600
        return (h.truncatingRemainder(dividingBy: 24) + 24).truncatingRemainder(dividingBy: 24)
    }

    private var night: (middle: Date, lastThird: Date, length: TimeInterval)? {
        guard let s = SunnahTimes(from: times) else { return nil }
        return (s.middleOfTheNight, s.lastThirdOfTheNight, 2 * s.middleOfTheNight.timeIntervalSince(times.maghrib))
    }

    private var marks: [Mark] {
        var m: [Mark] = [Prayer.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha].map {
            Mark(name: $0.localizedOrCustomString(), hour: hour(times.time(for: $0)), isCurrent: $0 == current, isLastThird: false)
        }
        if let n = night {
            m.append(Mark(name: NSLocalizedString("ribbon_midnight", value: "Midnight", comment: "Islamic midnight, halfway from Maghrib to Fajr"),
                          hour: hour(n.middle), isCurrent: false, isLastThird: false))
            m.append(Mark(name: NSLocalizedString("ribbon_last_third", value: "Last third", comment: "Start of the last third of the night"),
                          hour: hour(n.lastThird), isCurrent: false, isLastThird: true))
        }
        return m.sorted { $0.hour < $1.hour }
    }

    private static func duration(_ t: TimeInterval) -> String {
        let f = DateComponentsFormatter()
        f.allowedUnits = [.hour, .minute]
        f.unitsStyle = .short
        return f.string(from: t) ?? ""
    }

    private var dayLength: TimeInterval { times.maghrib.timeIntervalSince(times.sunrise) }

    private var summary: String {
        let df = DateFormatter()
        df.timeStyle = .short
        df.timeZone = timeZone
        return String(format: NSLocalizedString("ribbon_a11y", value: "Today's sky: %@ of daylight, sunrise %@, sunset %@.", comment: ""),
                      Self.duration(dayLength), df.string(from: times.sunrise), df.string(from: times.maghrib))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(NSLocalizedString("ribbon_title", value: "Today's sky", comment: "Title over the 24-hour day ribbon").uppercased())
                    .font(.system(size: 12, weight: .bold))
                    .tracking(0.7)
                    .foregroundColor(.white.opacity(0.6))
                Spacer()
                Text(lengthsLine)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundColor(.white.opacity(0.65))
            }
            GeometryReader { g in
                let w = g.size.width
                let placed = place(marks, width: w)
                ZStack(alignment: .topLeading) {
                    strip(width: w)
                        .frame(width: w, height: stripHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    ForEach(placed.indices, id: \.self) { i in
                        let p = placed[i]
                        Rectangle()
                            .fill(Color.white.opacity(0.4))
                            .frame(width: 1, height: 4 + CGFloat(p.row) * Self.rowPitch)
                            .offset(x: p.x, y: stripHeight)
                        Text(p.mark.name)
                            .font(Font(Self.labelFont))
                            .foregroundColor(p.mark.isLastThird ? Color(red: 1, green: 0.82, blue: 0.65) : .white)
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 7)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.white.opacity(p.mark.isCurrent ? 0.2 : 0)))
                            .position(x: p.center, y: stripHeight + 4 + CGFloat(p.row) * Self.rowPitch + 9)
                    }
                }
            }
            .frame(height: stripHeight + labelsHeight(width: nil))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(summary))
    }

    private var lengthsLine: String {
        var s = String(format: NSLocalizedString("ribbon_daylight", value: "%@ daylight", comment: ""), Self.duration(dayLength))
        if let n = night {
            s += " · " + String(format: NSLocalizedString("ribbon_night", value: "%@ night", comment: ""), Self.duration(n.length))
        }
        return s
    }

    private struct Placed { let mark: Mark; let x: CGFloat; let center: CGFloat; let row: Int }

    /// Puts each name on the first row where it clears the one before it.
    private func place(_ marks: [Mark], width w: CGFloat) -> [Placed] {
        var rowEnds: [CGFloat] = []
        return marks.map { m in
            let x = CGFloat(m.hour / 24) * w
            let half = ((m.name as NSString).size(withAttributes: [.font: Self.labelFont]).width + 14) / 2
            let center = min(max(x, half), w - half) // keep names at the ends inside the strip
            var row = rowEnds.firstIndex { center - half - $0 >= 6 } ?? rowEnds.count
            row = min(row, 2)
            if row < rowEnds.count { rowEnds[row] = center + half } else { rowEnds.append(center + half) }
            return Placed(mark: m, x: x, center: center, row: row)
        }
    }

    /// Height of the label rows. Measured against a nominal width because the
    /// GeometryReader can't report its width before it is given a height; a ribbon that
    /// spans both panes is never narrow enough for that to add a row.
    private func labelsHeight(width: CGFloat?) -> CGFloat {
        let rows = (place(marks, width: width ?? 700).map(\.row).max() ?? 0) + 1
        return 4 + CGFloat(rows) * Self.rowPitch + 2
    }

    private func strip(width w: CGFloat) -> some View {
        let h = stripHeight
        let sunrise = hour(times.sunrise), maghrib = hour(times.maghrib), dhuhr = hour(times.dhuhr)
        let fajr = hour(times.fajr)
        var isha = hour(times.isha)
        if isha < maghrib { isha = 24 } // Isha after midnight: dusk runs to the end of the day
        func f(_ x: Double) -> CGFloat { CGFloat(min(max(x / 24, 0), 1)) }
        let nightColor = Color(red: 0.043, green: 0.071, blue: 0.251)
        let stops: [Gradient.Stop] = [
            .init(color: nightColor, location: 0),
            .init(color: nightColor, location: f(fajr)),
            .init(color: Color(red: 0.79, green: 0.54, blue: 0.42), location: f(sunrise)),
            .init(color: Color(red: 0.31, green: 0.61, blue: 0.84), location: f(min(sunrise + 0.75, dhuhr))),
            .init(color: Color(red: 0.31, green: 0.61, blue: 0.84), location: f(max(maghrib - 0.75, dhuhr))),
            .init(color: Color(red: 0.85, green: 0.53, blue: 0.37), location: f(maghrib)),
            .init(color: Color(red: 0.165, green: 0.184, blue: 0.43), location: f(isha)),
            .init(color: nightColor, location: 1)
        ]
        // Sun height: crosses the horizon at sunrise and sunset, peaks at Dhuhr.
        let dayHours = (maghrib - sunrise)
        let c = cos(Double.pi * dayHours / 24)
        let peak = Double(h) * (0.07 + 0.3 * (1 - c) / 2)
        let k = peak / max(1 - c, 0.0001)
        let horizon = Double(h) / 2
        func y(_ hr: Double) -> CGFloat {
            CGFloat(min(max(horizon - k * (cos((hr - dhuhr) / 24 * 2 * .pi) - c), 3), Double(h) - 3))
        }
        let nowHour = now.map(hour)
        return ZStack(alignment: .topLeading) {
            LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
            Canvas { ctx, size in
                if let n = night {
                    let a = hour(n.lastThird), b = fajr
                    let bars: [(Double, Double)] = a <= b ? [(a, b)] : [(a, 24), (0, b)]
                    for (s, e) in bars {
                        ctx.fill(Path(CGRect(x: CGFloat(s / 24) * w, y: h - 5, width: CGFloat((e - s) / 24) * w, height: 5)),
                                 with: .color(Color(red: 1, green: 0.82, blue: 0.65).opacity(0.75)))
                    }
                }
                ctx.stroke(Path { $0.move(to: .init(x: 0, y: horizon)); $0.addLine(to: .init(x: w, y: horizon)) },
                           with: .color(.white.opacity(0.35)), lineWidth: 1)
                var sun = Path()
                for i in 0...144 {
                    let hr = Double(i) / 6
                    let pt = CGPoint(x: CGFloat(hr / 24) * w, y: y(hr))
                    if i == 0 { sun.move(to: pt) } else { sun.addLine(to: pt) }
                }
                ctx.stroke(sun, with: .color(.white.opacity(0.8)), style: .init(lineWidth: 2, dash: [5, 5]))
                if let nh = nowHour {
                    let x = CGFloat(nh / 24) * w
                    ctx.stroke(Path { $0.move(to: .init(x: x, y: 0)); $0.addLine(to: .init(x: x, y: h)) }, with: .color(.white), lineWidth: 2)
                    let dot = CGRect(x: x - 6, y: y(nh) - 6, width: 12, height: 12)
                    ctx.fill(Path(ellipseIn: dot), with: .color(Color(red: 1, green: 0.82, blue: 0.65)))
                    ctx.stroke(Path(ellipseIn: dot), with: .color(.white), lineWidth: 2)
                }
            }
        }
    }
}

// MARK: - Prayer log (iPhone Duo only for now)

/// Which of the five daily prayers the user marked as prayed, per calendar day in the
/// location's time zone. Stored locally as `[day: [prayer]]`; nothing leaves the device.
final class PrayerLog: ObservableObject {
    static let shared = PrayerLog()
    static let prayers: [Prayer] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

    private static let storeKey = "prayerLog.v1"
    /// UI tests get a fixed, in-memory history so runs don't depend on earlier ones.
    private let isDemo = CommandLine.arguments.contains("-UITEST_DEMO")
    @Published private(set) var days: [String: Set<String>]

    private init() {
        if isDemo {
            days = PrayerLog.demoHistory()
        } else {
            let raw = UserDefaults.standard.dictionary(forKey: PrayerLog.storeKey) as? [String: [String]] ?? [:]
            days = raw.mapValues(Set.init)
        }
    }

    static func key(_ p: Prayer) -> String { p.stringValue().lowercased() }

    static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = LocationSettings.shared.timeZone
        return cal
    }

    static func dayKey(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    func isDone(_ p: Prayer, on date: Date) -> Bool {
        days[PrayerLog.dayKey(date)]?.contains(PrayerLog.key(p)) ?? false
    }

    func count(on date: Date) -> Int { days[PrayerLog.dayKey(date)]?.count ?? 0 }

    func set(_ p: Prayer, done: Bool, on date: Date) {
        let day = PrayerLog.dayKey(date)
        var set = days[day] ?? []
        if done { set.insert(PrayerLog.key(p)) } else { set.remove(PrayerLog.key(p)) }
        days[day] = set.isEmpty ? nil : set
        guard !isDemo else { return }
        UserDefaults.standard.set(days.mapValues { Array($0).sorted() }, forKey: PrayerLog.storeKey)
    }

    func toggle(_ p: Prayer, on date: Date) { set(p, done: !isDone(p, on: date), on: date) }

    /// Today back to the first day anything was recorded (at most a year), newest first.
    func historyDays(through today: Date) -> [Date] {
        let cal = PrayerLog.calendar
        let start = cal.startOfDay(for: today)
        let oldestKey = days.keys.min() ?? PrayerLog.dayKey(today)
        var out: [Date] = []
        for back in 0..<366 {
            guard let d = cal.date(byAdding: .day, value: -back, to: start) else { break }
            out.append(d)
            if PrayerLog.dayKey(d) <= oldestKey { break }
        }
        return out
    }

    private static func demoHistory() -> [String: Set<String>] {
        // Two weeks of plausible history ending yesterday, with a few gaps.
        let cal = calendar
        let today = cal.startOfDay(for: athanNow())
        let missed: [Int: [Prayer]] = [1: [.fajr], 3: [.asr, .isha], 6: [.fajr], 9: [.dhuhr], 12: [.fajr, .asr]]
        var out: [String: Set<String>] = [:]
        for back in 1...14 {
            guard let d = cal.date(byAdding: .day, value: -back, to: today) else { continue }
            let skip = Set((missed[back] ?? []).map(key))
            out[dayKey(d)] = Set(prayers.map(key)).subtracting(skip)
        }
        return out
    }
}

/// Settings-grid tile for the day's prayers. Starts as a single "mark completed" button
/// for the prayer whose time is now; after the first mark it shows the day's checklist.
struct PrayerLogTile: View {
    @ObservedObject private var log = PrayerLog.shared
    @State private var now = athanNow()
    @State private var showHistory = false
    private let tick = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    private func time(_ p: Prayer) -> Date? { AthanManager.shared.todayTimes?.time(for: p) }
    private func hasStarted(_ p: Prayer) -> Bool { (time(p) ?? .distantFuture) <= now }
    /// The latest of the five prayers whose time has come today.
    private var currentPrayer: Prayer? { PrayerLog.prayers.last(where: hasStarted) }

    var body: some View {
        let doneToday = log.count(on: now)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                Text(NSLocalizedString("prayer_log_title", value: "Today's prayers", comment: "Prayer tracker tile title").uppercased())
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.6)
                    .foregroundColor(.white.opacity(0.55))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    showHistory = true
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white.opacity(0.8))
                        .frame(width: 30, height: 22)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(NSLocalizedString("prayer_log_history", value: "Prayer history", comment: "")))
                .accessibilityIdentifier("prayerLogMore")
            }

            ZStack(alignment: .topLeading) {
                if doneToday == 0, let p = currentPrayer {
                    markButton(p).transition(.opacity)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        checklist
                        countLine(doneToday)
                    }
                    .transition(.opacity)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(white: 0, opacity: 0.26)))
        .onReceive(tick) { _ in now = athanNow() }
        .sheet(isPresented: $showHistory) {
            PrayerLogHistoryView(isPresented: $showHistory)
        }
    }

    private func countLine(_ doneToday: Int) -> some View {
            Text(String(format: NSLocalizedString("prayer_log_count", value: "%d of 5 today", comment: "Prayers marked completed today"), doneToday))
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.7))
    }

    private func markButton(_ p: Prayer) -> some View {
        VStack(alignment: .leading, spacing: 6) {
        Text(p.localizedOrCustomString())
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(.white)
            .lineLimit(1)
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeInOut(duration: 0.35)) { log.set(p, done: true, on: now) }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle")
                Text(NSLocalizedString("prayer_log_mark", value: "Mark completed", comment: "Button that marks the current prayer as prayed"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(Capsule().fill(Color.white.opacity(0.16)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(String(format: NSLocalizedString("prayer_log_mark_a11y", value: "Mark %@ completed", comment: ""), p.localizedOrCustomString())))
        .accessibilityIdentifier("prayerLogMark")
        }
    }

    /// One size for all five names: the largest at which the longest name (custom names
    /// included) fits its column, capped at 10 pt.
    private func nameFontSize(column: CGFloat) -> CGFloat {
        let font = UIFont.systemFont(ofSize: 10, weight: .semibold)
        let widest = PrayerLog.prayers
            .map { ($0.localizedOrCustomString() as NSString).size(withAttributes: [.font: font]).width }
            .max() ?? 1
        return max(7, 10 * min(1, (column - 6) / widest))
    }

    private var checklist: some View {
        GeometryReader { g in
        let nameSize = nameFontSize(column: g.size.width / CGFloat(PrayerLog.prayers.count))
        HStack(spacing: 0) {
            ForEach(PrayerLog.prayers, id: \.self) { p in
                let done = log.isDone(p, on: now)
                let started = hasStarted(p)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.2)) { log.toggle(p, on: now) }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(done ? .green : .white.opacity(0.7))
                        Text(p.localizedOrCustomString())
                            .font(.system(size: nameSize, weight: .semibold))
                            .foregroundColor(.white.opacity(0.8))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85) // measuring is close, not exact
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // A prayer can't be completed before its time; already-marked ones stay editable.
                .disabled(!started && !done)
                .opacity(started || done ? 1 : 0.35)
                .accessibilityLabel(Text(p.localizedOrCustomString()))
                .accessibilityValue(Text(done ? NSLocalizedString("prayer_log_done", value: "Completed", comment: "")
                                              : NSLocalizedString("prayer_log_open", value: "Not marked", comment: "")))
                .accessibilityIdentifier("prayerLogCheck_\(PrayerLog.key(p))")
            }
        }
        }
        .frame(height: 38)
    }
}

/// Every recorded day, newest first, with a filled or open circle per prayer.
/// Circles can be tapped to fix a day after the fact.
struct PrayerLogHistoryView: View {
    @Binding var isPresented: Bool
    @ObservedObject private var log = PrayerLog.shared

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEE MMM d")
        return f
    }()

    var body: some View {
        let today = athanNow()
        let days = log.historyDays(through: today)
        NavigationView {
            List {
                Section {
                    ForEach(days, id: \.self) { day in
                        row(day, isToday: PrayerLog.dayKey(day) == PrayerLog.dayKey(today))
                    }
                } header: {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0).frame(maxWidth: .infinity)
                        ForEach(PrayerLog.prayers, id: \.self) { p in
                            Text(p.localizedOrCustomString())
                                .font(.system(size: 11, weight: .semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .frame(width: 52)
                        }
                    }
                }
            }
            .navigationTitle(NSLocalizedString("prayer_log_history", value: "Prayer history", comment: ""))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(Strings.done) { isPresented = false }
                        .accessibilityIdentifier("prayerLogHistoryDone")
                }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
    }

    private func row(_ day: Date, isToday: Bool) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(isToday ? NSLocalizedString("prayer_log_today", value: "Today", comment: "") : Self.dayFormat.string(from: day))
                    .font(.system(size: 15, weight: .semibold))
                Text(String(format: NSLocalizedString("prayer_log_of_five", value: "%d of 5", comment: ""), log.count(on: day)))
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(PrayerLog.prayers, id: \.self) { p in
                let done = log.isDone(p, on: day)
                let notYet = isToday && (AthanManager.shared.todayTimes?.time(for: p) ?? .distantFuture) > athanNow()
                Button {
                    log.toggle(p, on: day)
                } label: {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .foregroundColor(done ? .green : .secondary)
                        .frame(width: 52, height: 36)
                }
                .buttonStyle(.plain)
                .disabled(notYet && !done)
                .opacity(notYet && !done ? 0.35 : 1)
                .accessibilityLabel(Text(p.localizedOrCustomString()))
                .accessibilityValue(Text(done ? NSLocalizedString("prayer_log_done", value: "Completed", comment: "")
                                              : NSLocalizedString("prayer_log_open", value: "Not marked", comment: "")))
            }
        }
        .accessibilityIdentifier("prayerLogDay_\(PrayerLog.dayKey(day))")
    }
}
