//
//  LargeClockView.swift
//  Athan Utility
//
//  A big analog clock for the iPad main screen, where the summary tiles were. People
//  leave the app running on an iPad across the room and want the time readable from
//  there.
//

import SwiftUI

final class LargeClockSettings: ObservableObject {
    static let shared = LargeClockSettings()

    /// What fills the leading pane under the current prayer.
    enum Panel: String, CaseIterable { case clock, summary }
    enum Style: String, CaseIterable { case glass, light, clear }
    enum Numerals: String, CaseIterable { case western, arabic, persian }
    enum Tint: String, CaseIterable { case white, gold, mint, sky, rose }

    private let store = UserDefaults.standard

    /// nil until the person picks one, which means the clock. iPad only: iPhone Duo keeps
    /// the summary, where its prayer tracker lives.
    @Published var panelChoice: Panel? { didSet { store.set(panelChoice?.rawValue, forKey: "largeClock.panel") } }
    @Published var style: Style { didSet { store.set(style.rawValue, forKey: "largeClock.style") } }
    @Published var numerals: Numerals { didSet { store.set(numerals.rawValue, forKey: "largeClock.numerals") } }
    @Published var tint: Tint { didSet { store.set(tint.rawValue, forKey: "largeClock.tint") } }
    @Published var showsSeconds: Bool { didSet { store.set(showsSeconds, forKey: "largeClock.seconds") } }
    /// The time in digits in the lower middle of the face.
    @Published var showsDigital: Bool { didSet { store.set(showsDigital, forKey: "largeClock.digital") } }

    private init() {
        panelChoice = store.string(forKey: "largeClock.panel").flatMap(Panel.init(rawValue:))
        style = store.string(forKey: "largeClock.style").flatMap(Style.init(rawValue:)) ?? .glass
        tint = store.string(forKey: "largeClock.tint").flatMap(Tint.init(rawValue:)) ?? .white
        showsSeconds = store.object(forKey: "largeClock.seconds") as? Bool ?? true
        showsDigital = store.bool(forKey: "largeClock.digital")
        // Default to the digits the app's language reads in.
        let lang = Bundle.main.preferredLocalizations.first ?? "en"
        let fallback: Numerals = lang.hasPrefix("ar") ? .arabic : (lang.hasPrefix("fa") || lang.hasPrefix("ur")) ? .persian : .western
        numerals = store.string(forKey: "largeClock.numerals").flatMap(Numerals.init(rawValue:)) ?? fallback
    }

    var panel: Panel { panelChoice ?? .clock }

    /// An hour numeral (1-12) in the chosen digits.
    func numeral(_ n: Int) -> String {
        let f = NumberFormatter()
        f.locale = locale
        return f.string(from: NSNumber(value: n)) ?? String(n)
    }

    /// The app's language with the chosen digits, so "م" / "PM" still follow the app.
    var locale: Locale {
        let lang = Bundle.main.preferredLocalizations.first ?? "en"
        let nu: String
        switch numerals {
        case .western: nu = "latn"
        case .arabic:  nu = "arab"
        case .persian: nu = "arabext"
        }
        return Locale(identifier: "\(lang)@numbers=\(nu)")
    }

}

extension LargeClockSettings.Tint {
    /// On the white face the pale colors would vanish, so it gets deeper versions
    /// (and "white" becomes a classic red second hand).
    func color(on style: LargeClockSettings.Style) -> Color {
        guard style == .light else { return color }
        switch self {
        case .white: return Color(.sRGB, red: 0.86, green: 0.2, blue: 0.16, opacity: 1)
        case .gold:  return Color(.sRGB, red: 0.86, green: 0.56, blue: 0.0, opacity: 1)
        case .mint:  return Color(.sRGB, red: 0.0, green: 0.62, blue: 0.47, opacity: 1)
        case .sky:   return Color(.sRGB, red: 0.1, green: 0.45, blue: 0.9, opacity: 1)
        case .rose:  return Color(.sRGB, red: 0.88, green: 0.22, blue: 0.4, opacity: 1)
        }
    }

    var color: Color {
        switch self {
        case .white: return .white
        case .gold:  return Color(.sRGB, red: 1.0, green: 0.84, blue: 0.5, opacity: 1)
        case .mint:  return Color(.sRGB, red: 0.6, green: 0.95, blue: 0.82, opacity: 1)
        case .sky:   return Color(.sRGB, red: 0.6, green: 0.82, blue: 1.0, opacity: 1)
        case .rose:  return Color(.sRGB, red: 1.0, green: 0.68, blue: 0.74, opacity: 1)
        }
    }
}

extension LargeClockSettings.Style {
    var title: String {
        switch self {
        case .glass: return NSLocalizedString("large_clock_style_glass", value: "Glass", comment: "Clock style: frosted dark face")
        case .light: return NSLocalizedString("large_clock_style_light", value: "Light", comment: "Clock style: white face, dark gray numbers")
        case .clear: return NSLocalizedString("large_clock_style_clear", value: "Clear", comment: "Clock style: no face, just the numbers and hands")
        }
    }
}

extension LargeClockSettings.Numerals {
    /// Shown in its own digits, which reads the same in every language.
    var sample: String {
        switch self {
        case .western: return "123"
        case .arabic:  return "١٢٣"
        case .persian: return "۱۲۳"
        }
    }
    var title: String {
        switch self {
        case .western: return NSLocalizedString("large_clock_numerals_western", value: "Western", comment: "Digits 0-9")
        case .arabic:  return NSLocalizedString("large_clock_numerals_arabic", value: "Arabic", comment: "Arabic-Indic digits")
        case .persian: return NSLocalizedString("large_clock_numerals_persian", value: "Persian & Urdu", comment: "Extended Arabic-Indic digits")
        }
    }
}

/// An analog clock, always square: as big as the space it is given allows.
struct LargeClockView: View {
    @ObservedObject var settings = LargeClockSettings.shared
    var timeZone: TimeZone = LocationSettings.shared.timeZone
    @State private var shown = false

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 1)) { _ in
            GeometryReader { g in
                face(athanNow(), side: min(g.size.width, g.size.height))
                    .frame(width: g.size.width, height: g.size.height)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .opacity(shown ? 1 : 0)
        .scaleEffect(shown ? 1 : 0.96)
        .onAppear { withAnimation(.easeOut(duration: 0.9)) { shown = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(digitalTime(athanNow())))
        .accessibilityIdentifier("largeClock")
    }

    private var ink: Color { settings.style == .light ? Color(white: 0.22) : .white }

    private func face(_ now: Date, side: CGFloat) -> some View {
        let r = side / 2
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.hour, .minute, .second, .nanosecond], from: now)
        let sec = Double(c.second ?? 0)
        let min = Double(c.minute ?? 0) + sec / 60
        let hour = Double((c.hour ?? 0) % 12) + min / 60

        return ZStack {
            dial(r)

            // Minute and hour ticks.
            ForEach(0..<60, id: \.self) { i in
                let major = i % 5 == 0
                Capsule()
                    .fill(ink.opacity(major ? 0.9 : 0.35))
                    .frame(width: major ? r * 0.022 : r * 0.009, height: major ? r * 0.075 : r * 0.04)
                    .offset(y: -r * 0.9 + (major ? r * 0.0375 : r * 0.02))
                    .rotationEffect(.degrees(Double(i) * 6))
            }

            // Hour numerals, upright, in the chosen digits.
            ForEach(1...12, id: \.self) { n in
                let a = Double(n) * .pi / 6
                Text(settings.numeral(n))
                    .font(.system(size: r * 0.14, weight: .semibold, design: .rounded))
                    .foregroundColor(ink)
                    .offset(x: CGFloat(sin(a)) * r * 0.66, y: -CGFloat(cos(a)) * r * 0.66)
            }

            if settings.showsDigital {
                Text(faceTime(now))
                    .font(.system(size: r * 0.12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(ink.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: r * 0.9)
                    .offset(y: r * 0.36)
            }

            hand(length: r * 0.48, width: r * 0.05, color: ink)
                .rotationEffect(.degrees(hour * 30))
            hand(length: r * 0.72, width: r * 0.034, color: ink)
                .rotationEffect(.degrees(min * 6))
            if settings.showsSeconds {
                // Thick enough to find across a room, with a round counterweight so the
                // hand reads as one shape even when it crosses the others.
                let second = settings.tint.color(on: settings.style)
                ZStack {
                    hand(length: r * 0.84, width: r * 0.024, color: second, tail: r * 0.2)
                    Circle().fill(second)
                        .frame(width: r * 0.07, height: r * 0.07)
                        .offset(y: r * 0.17)
                }
                .shadow(color: .black.opacity(settings.style == .light ? 0.2 : 0.5), radius: r * 0.012)
                .rotationEffect(.degrees(sec * 6))
            }
            Circle().fill(settings.showsSeconds ? settings.tint.color(on: settings.style) : ink).frame(width: r * 0.09, height: r * 0.09)
            Circle().fill(settings.style == .light ? Color(white: 0.97) : Color.black.opacity(0.6)).frame(width: r * 0.025, height: r * 0.025)
        }
        .frame(width: side, height: side)
        .environment(\.layoutDirection, .leftToRight) // a clock never mirrors
    }

    @ViewBuilder private func dial(_ r: CGFloat) -> some View {
        switch settings.style {
        case .glass:
            Circle().fill(.ultraThinMaterial)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                .environment(\.colorScheme, .dark)
        case .light:
            Circle().fill(Color(white: 0.97))
                .shadow(color: .black.opacity(0.28), radius: r * 0.06, y: r * 0.02)
        case .clear:
            Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        }
    }

    /// A hand drawn pointing at 12, pivoting on the centre.
    private func hand(length: CGFloat, width: CGFloat, color: Color, tail: CGFloat = 0) -> some View {
        Capsule()
            .fill(color)
            .frame(width: width, height: length + tail)
            .offset(y: -(length - tail) / 2)
            .shadow(color: .black.opacity(settings.style == .light ? 0.15 : 0.3), radius: width * 0.6, y: width * 0.3)
    }

    /// Full time with AM/PM, for VoiceOver.
    private func digitalTime(_ now: Date) -> String {
        let df = DateFormatter()
        df.locale = settings.locale
        df.timeZone = timeZone
        df.setLocalizedDateFormatFromTemplate("jmm")
        return df.string(from: now)
    }

    /// The time in the middle of the face: no AM/PM, since the dial already reads as a
    /// 12-hour clock and the label would clash with digits from another script.
    private func faceTime(_ now: Date) -> String {
        let df = DateFormatter()
        df.locale = settings.locale
        df.timeZone = timeZone
        let pattern = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: settings.locale) ?? "h"
        df.dateFormat = pattern.contains("H") || pattern.contains("k") ? "HH:mm" : "h:mm"
        return df.string(from: now)
    }
}

/// Settings > Large Clock: everything applies live, with a preview at the top.
struct LargeClockSettingsView: View {
    @ObservedObject var settings = LargeClockSettings.shared
    @Binding var activeSection: SettingsSectionType

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Strings.largeClock)
                .font(.largeTitle)
                .bold()
                .foregroundColor(.white)
                .padding([.leading, .trailing, .top])
                .padding([.leading, .trailing, .top])

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    LargeClockView()
                        .frame(width: 240, height: 240)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)

                    section(NSLocalizedString("large_clock_main_screen", value: "Main screen", comment: "What the main screen's left side shows")) {
                        Picker("", selection: Binding(get: { settings.panel },
                                                      set: { settings.panelChoice = $0 })) {
                            Text(NSLocalizedString("large_clock_panel_clock", value: "Large clock", comment: "")).tag(LargeClockSettings.Panel.clock)
                            Text(NSLocalizedString("large_clock_panel_summary", value: "Settings summary", comment: "")).tag(LargeClockSettings.Panel.summary)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("largeClockPanelPicker")
                    }

                    section(NSLocalizedString("large_clock_style", value: "Style", comment: "")) {
                        HStack(spacing: 10) {
                            ForEach(LargeClockSettings.Style.allCases, id: \.self) { style in
                                choice(selected: settings.style == style, id: "largeClockStyle_\(style.rawValue)",
                                       action: { settings.style = style }) {
                                    VStack(spacing: 6) {
                                        stylePreview(style)
                                            .frame(width: 56, height: 56)
                                            .frame(maxWidth: .infinity)
                                        Text(style.title).font(.footnote.weight(.semibold)).foregroundColor(.white)
                                    }
                                }
                            }
                        }
                    }

                    section(NSLocalizedString("large_clock_numerals", value: "Numerals", comment: "")) {
                        HStack(spacing: 10) {
                            ForEach(LargeClockSettings.Numerals.allCases, id: \.self) { n in
                                choice(selected: settings.numerals == n, id: "largeClockNumerals_\(n.rawValue)",
                                       action: { settings.numerals = n }) {
                                    VStack(spacing: 4) {
                                        Text(n.sample)
                                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                                            .foregroundColor(.white)
                                        Text(n.title)
                                            .font(.footnote.weight(.semibold))
                                            .foregroundColor(.white.opacity(0.8))
                                            .lineLimit(1).minimumScaleFactor(0.7)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 64)
                                }
                            }
                        }
                    }

                    section(NSLocalizedString("large_clock_color", value: "Color", comment: "")) {
                        HStack(spacing: 14) {
                            ForEach(LargeClockSettings.Tint.allCases, id: \.self) { t in
                                Button { settings.tint = t } label: {
                                    Circle()
                                        .fill(t.color(on: settings.style))
                                        .frame(width: 36, height: 36)
                                        .overlay(Circle().strokeBorder(Color.white, lineWidth: settings.tint == t ? 3 : 0).padding(-5))
                                        .frame(width: 46, height: 46)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("largeClockTint_\(t.rawValue)")
                            }
                        }
                        // The color is the second hand's.
                        .opacity(settings.showsSeconds ? 1 : 0.35)
                        .disabled(!settings.showsSeconds)
                    }

                    VStack(spacing: 0) {
                        Toggle(isOn: $settings.showsSeconds.animation()) {
                            Text(NSLocalizedString("large_clock_seconds", value: "Second hand", comment: ""))
                                .font(.headline).bold().foregroundColor(.white)
                        }
                        .accessibilityIdentifier("largeClockSecondsToggle")
                        .padding()
                        Divider().background(Color.white.opacity(0.15), ignoresSafeAreaEdges: [])
                        Toggle(isOn: $settings.showsDigital.animation()) {
                            Text(NSLocalizedString("large_clock_digital", value: "Digital time in the middle", comment: ""))
                                .font(.headline).bold().foregroundColor(.white)
                        }
                        .accessibilityIdentifier("largeClockDigitalToggle")
                        .padding()
                    }
                    .tint(.green)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
                }
                .padding(.horizontal)
                .padding(.horizontal)
                .padding(.bottom)
            }

            HStack {
                Spacer()
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation { activeSection = .General }
                } label: {
                    Text(Strings.done).footerDoneStyle()
                }
                .accessibilityIdentifier("largeClockDoneButton")
            }
            .padding()
            .padding([.leading, .trailing, .bottom])
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).bold().foregroundColor(.white)
            content()
        }
    }

    private func choice<Label: View>(selected: Bool, id: String, action: @escaping () -> Void,
                                     @ViewBuilder label: () -> Label) -> some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeInOut(duration: 0.2)) { action() }
        }) {
            label()
                .padding(8)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(selected ? 0.18 : 0.06)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(selected ? 0.9 : 0), lineWidth: 2))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// A tiny face at ten past ten.
    private func stylePreview(_ style: LargeClockSettings.Style) -> some View {
        let ink = style == .light ? Color(white: 0.22) : Color.white
        return ZStack {
            switch style {
            case .glass: Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
            case .light: Circle().fill(Color(white: 0.97))
            case .clear: Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 1)
            }
            ForEach(0..<12, id: \.self) { i in
                Capsule().fill(ink.opacity(0.8)).frame(width: 1.5, height: 4)
                    .offset(y: -22).rotationEffect(.degrees(Double(i) * 30))
            }
            Capsule().fill(ink).frame(width: 3, height: 14).offset(y: -7).rotationEffect(.degrees(305))
            Capsule().fill(ink).frame(width: 2.5, height: 20).offset(y: -10).rotationEffect(.degrees(60))
            Circle().fill(ink).frame(width: 4, height: 4)
        }
    }
}
