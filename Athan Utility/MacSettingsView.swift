//
//  MacSettingsView.swift
//  Athan Utility (Mac Catalyst)
//
//  A native grouped Form for the Mac Settings detail pane, replacing the custom gradient
//  scroll UI on Mac. Changes apply immediately to AthanManager and reschedule notifications,
//  matching the rest of the Mac surfaces.
//

#if targetEnvironment(macCatalyst)
import SwiftUI
import Adhan

@available(iOS 16.0, *)
struct MacSettingsView: View {
    @State private var method: PrayerMethod
    @State private var madhab: Madhab
    @State private var latRule: HighLatitudeRule
    @State private var sound: NotificationSettings.Sounds
    @State private var isDynamic: Bool
    @State private var bellVersion = 0
    @State private var isPreviewingSound = false
    @State private var remindersEnabled: Bool
    @State private var reminderLeadMinutes: Int
    @State private var reminderRepeatEnabled: Bool
    @State private var reminderRepeatMinutes: Int
    @State private var reminderPrayerVersion = 0
    @State private var showReminderPrayers = false

    private let methods = PrayerMethod.allMethods
    private let leadPresets = [15, 20, 25, 30]
    private let repeatPresets = [5, 10, 15]

    init() {
        let ps = AthanManager.shared.prayerSettings
        _method = State(initialValue: ps.method)
        _madhab = State(initialValue: ps.madhab)
        _latRule = State(initialValue: ps.latitudeRule ?? .middleOfTheNight)
        _sound = State(initialValue: AthanManager.shared.notificationSettings.selectedSound)
        _isDynamic = State(initialValue: AthanManager.shared.appearanceSettings.isDynamic)

        let allSettings = AthanManager.shared.notificationSettings.settings
        let ishaEndOn = AthanManager.shared.notificationSettings.ishaEndReminderEnabled
            ?? (allSettings[.isha]?.reminderAlertEnabled ?? true)
        let anyReminderOn = ishaEndOn || Prayer.allCases.contains { allSettings[$0]?.reminderAlertEnabled == true }
        let reference = Prayer.allCases.compactMap { allSettings[$0] }.first(where: { $0.reminderAlertEnabled }) ?? allSettings[.fajr]
        let lead = min(120, max(1, reference?.reminderOffset ?? 15))
        let repeatVal = reference?.reminderRepeatInterval ?? 0
        _remindersEnabled = State(initialValue: anyReminderOn)
        _reminderLeadMinutes = State(initialValue: lead)
        _reminderRepeatEnabled = State(initialValue: repeatVal > 0)
        _reminderRepeatMinutes = State(initialValue: repeatVal > 0 ? min(60, repeatVal) : 5)
    }

    var body: some View {
        // Two earlier attempts at "scroll from the side margins too" both broke
        // something worse: per-row .listRowInsets only inset row CONTENT (not the
        // grouped-style background card, which stayed full-width — ugly stretched
        // cells), and nesting the Form in an outer ScrollView with its own
        // scrolling disabled + fixedSize(vertical:) collapsed to zero height on
        // Mac Catalyst (a blank pane). Reverted to the plain, original structure:
        // the Form handles its own scrolling, over its own (narrower, centered)
        // width — the same as any inset content list in a native Mac app; hovering
        // the blank side margins simply isn't part of its scroll area, which is
        // standard AppKit/Catalyst list behavior, not a bug.
        Form {
                Section(NSLocalizedString("calc_section", value: "Calculation", comment: "")) {
                    Picker(NSLocalizedString("Calculation Method", value: "Method", comment: ""), selection: $method) {
                        ForEach(methods, id: \.self) { Text($0.localizedString()).tag($0) }
                    }
                    .onChange(of: method) { _ in applyPrayer() }

                    Picker(NSLocalizedString("madhab_asr", value: "Asr (Madhab)", comment: ""), selection: $madhab) {
                        ForEach(Madhab.allCases, id: \.self) { Text($0.stringValue()).tag($0) }
                    }
                    .onChange(of: madhab) { _ in applyPrayer() }

                    Picker(NSLocalizedString("High Latitude Rule", value: "High Latitude Rule", comment: ""), selection: $latRule) {
                        ForEach(HighLatitudeRule.allCases, id: \.self) { Text($0.localizedString()).tag($0) }
                    }
                    .onChange(of: latRule) { _ in applyPrayer() }
                }

                Section(NSLocalizedString("notif_section", value: "Notifications", comment: "")) {
                    HStack {
                        Text(NSLocalizedString("athan_sound", value: "Athan Sound", comment: ""))
                        Spacer()
                        Button(action: toggleSoundPreview) {
                            HStack(spacing: 4) {
                                Image(systemName: isPreviewingSound ? "stop.fill" : "play.fill")
                                    .font(.system(size: 10, weight: .bold))
                                Text(isPreviewingSound
                                     ? NSLocalizedString("stop", value: "Stop", comment: "Button that stops the athan sound preview currently playing")
                                     : NSLocalizedString("preview", value: "Preview", comment: "Button that plays a short sample of the selected athan sound"))
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(Color.accentColor))
                        }
                        .buttonStyle(.plain)
                        Spacer()
                        Picker("", selection: $sound) {
                            ForEach(NotificationSettings.Sounds.allCases, id: \.self) { Text($0.localizedString()).tag($0) }
                        }
                        .labelsHidden()
                        .onChange(of: sound) { _ in
                            // A different sound was picked — stop any in-flight preview of
                            // the OLD sound rather than let it keep playing under the new
                            // selection, which would desync the Preview/Stop button state.
                            if isPreviewingSound { NoteSoundPlayer.stopAudio(); isPreviewingSound = false }
                            applySound()
                        }
                        .fixedSize()
                    }
                }

                Section(NSLocalizedString("alerts_section", value: "Prayer Alerts", comment: "")) {
                    ForEach(0..<6, id: \.self) { i in
                        let p = Prayer(index: i)
                        Toggle(p.localizedOrCustomString(), isOn: bellBinding(p))
                    }
                }

                Section(
                    header: Text(NSLocalizedString("before_prayer_ends_section", value: "Before Prayer Ends", comment: "")),
                    footer: Text(reminderSummaryText)
                ) {
                    Toggle(NSLocalizedString("before_prayer_ends_toggle", value: "Notify before prayer ends", comment: ""), isOn: $remindersEnabled)
                        .onChange(of: remindersEnabled) { enabled in
                            applyRemindersMasterToggle(enabled)
                        }

                    if remindersEnabled {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(NSLocalizedString("before_prayer_start_label", value: "Start before next prayer", comment: ""))
                                Spacer()
                                Text("\(reminderLeadMinutes) min")
                                    .foregroundColor(.secondary)
                                    .monospacedDigit()
                                Stepper("", value: $reminderLeadMinutes, in: 1...120)
                                    .labelsHidden()
                                    .onChange(of: reminderLeadMinutes) { _ in applyReminderTiming() }
                            }
                            HStack(spacing: 6) {
                                ForEach(leadPresets, id: \.self) { mins in
                                    presetPill(label: "\(mins)m", selected: reminderLeadMinutes == mins) {
                                        reminderLeadMinutes = mins
                                        applyReminderTiming()
                                    }
                                }
                                Spacer()
                            }
                        }

                        Toggle(NSLocalizedString("before_prayer_repeat_toggle", value: "Repeat until prayer time", comment: ""), isOn: $reminderRepeatEnabled)
                            .onChange(of: reminderRepeatEnabled) { _ in applyReminderTiming() }

                        if reminderRepeatEnabled {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(NSLocalizedString("before_prayer_repeat_label", value: "Repeat every", comment: ""))
                                    Spacer()
                                    Text("\(reminderRepeatMinutes) min")
                                        .foregroundColor(.secondary)
                                        .monospacedDigit()
                                    Stepper("", value: $reminderRepeatMinutes, in: 1...60)
                                        .labelsHidden()
                                        .onChange(of: reminderRepeatMinutes) { _ in applyReminderTiming() }
                                }
                                HStack(spacing: 6) {
                                    ForEach(repeatPresets, id: \.self) { mins in
                                        presetPill(label: "Every \(mins)m", selected: reminderRepeatMinutes == mins) {
                                            reminderRepeatMinutes = mins
                                            applyReminderTiming()
                                        }
                                    }
                                    Spacer()
                                }
                            }
                        }

                        DisclosureGroup(NSLocalizedString("before_prayer_apply_prayers", value: "Apply to Prayers", comment: ""), isExpanded: $showReminderPrayers) {
                            ForEach(0..<6, id: \.self) { i in
                                let p = Prayer(index: i)
                                Toggle(reminderPrayerRowLabel(p), isOn: reminderPrayerBinding(p))
                            }
                            Toggle(midnightRowLabel, isOn: ishaEndReminderBinding)
                        }
                    }
                }

                Section(NSLocalizedString("appearance_section", value: "Appearance", comment: "")) {
                    Toggle(NSLocalizedString("dynamic_colors", value: "Dynamic colors by prayer", comment: ""), isOn: $isDynamic)
                        .onChange(of: isDynamic) { _ in applyAppearance() }
                }

                // macOS 26 owns whether this app may appear in the menu bar: dragging the
                // icon out turns Athan Utility off under System Settings > Control Center >
                // "Allow in the Menu Bar", and from then on the system refuses to place any
                // status item we create. Nothing in here can undo that, so the only honest
                // control is one that creates the item and takes the user to the switch.
                Section(header: Text(NSLocalizedString("menubar_section", value: "Menu Bar", comment: "")),
                        footer: Text(NSLocalizedString("menubar_enable_subtitle", value: "To add Athan Utility back to your menu bar, enable Athan Utility in your macOS settings.", comment: ""))) {
                    // Plain accent-coloured row text, not a filled pill — the grouped
                    // Form row is already the button's container, and a capsule inside it
                    // reads as a button within a button.
                    Button(action: enableInMenuBar) {
                        Label(NSLocalizedString("menubar_enable_button", value: "Enable in Menu Bar", comment: ""),
                              systemImage: "menubar.arrow.up.rectangle")
                    }
                }

                Section {
                    HStack {
                        Text(NSLocalizedString("version", value: "Version", comment: ""))
                        Spacer()
                        Text(appVersion).foregroundColor(.secondary)
                    }
                }
            }
        .formStyle(.grouped)
        .frame(maxWidth: 600)                       // negative space on the sides; tighter rows
        .frame(maxWidth: .infinity, alignment: .center)
        // No navigationTitle: this is the split view's secondary controller now, so
        // Catalyst renders one as a title above the pane. The sidebar already says which
        // section you're in.
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        return v
    }

    private var reminderSummaryText: String {
        guard remindersEnabled else {
            return "Off. Enable to receive notifications before each prayer window ends."
        }
        let interval = reminderRepeatEnabled ? reminderRepeatMinutes : 0
        let offsets = NotificationsManager.reminderOffsets(
            leadMinutes: reminderLeadMinutes,
            repeatInterval: interval,
            maxGapMinutes: nil
        )
        if offsets.count <= 1 {
            let m = offsets.first ?? reminderLeadMinutes
            return "Sends 1 notification at \(m) min before the next prayer comes in."
        }
        let list = offsets.map { "\($0)" }.joined(separator: ", ")
        return "Sends \(offsets.count) notifications at \(list) min before the next prayer comes in."
    }

    private func reminderPrayerRowLabel(_ p: Prayer) -> String {
        if p == .dhuhr || p == .fajr {
            return p.localizedOrCustomString()
        }
        return "\(p.localizedOrCustomString()) (\(p.previous().localizedOrCustomString()) ends)"
    }

    private var midnightRowLabel: String {
        let midnight = NSLocalizedString("ribbon_midnight", value: "Midnight", comment: "Islamic midnight, halfway from Maghrib to Fajr")
        return "\(midnight) (\(Prayer.isha.localizedOrCustomString()) ends)"
    }

    @ViewBuilder
    private func presetPill(label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(selected ? .white : .secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(selected ? Color.accentColor : Color.secondary.opacity(0.18))
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Apply

    private func applyPrayer() {
        guard let ps = AthanManager.shared.prayerSettings.copy() as? PrayerSettings else { return }
        ps.method = method
        ps.madhab = madhab
        ps.latitudeRule = latRule
        AthanManager.shared.prayerSettings = ps
        AthanManager.shared.reloadSettingsAndNotifications()
    }

    private func applySound() {
        guard let ns = AthanManager.shared.notificationSettings.copy() as? NotificationSettings else { return }
        ns.selectedSound = sound
        AthanManager.shared.notificationSettings = ns
        AthanManager.shared.reloadSettingsAndNotifications()
    }

    /// Create the status item and open the macOS switch that decides whether it may be
    /// shown. Both halves are needed: flipping the switch does nothing if the app never
    /// vends an item, and vending one does nothing while the switch is off.
    private func enableInMenuBar() {
        MenuBarSettings.isHidden = false
        // restoreItem(), not ensureItem(): after a drag removal AppKit has detached that
        // NSStatusItem for good, so only a from-scratch recreate can work.
        MenuBarBridge.shared.restoreItem()
        if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") {
            UIApplication.shared.open(url)
        }
    }

    private func toggleSoundPreview() {
        if isPreviewingSound {
            NoteSoundPlayer.stopAudio()
            isPreviewingSound = false
        } else {
            // Flip back to "Preview" automatically once the sample finishes on
            // its own (stopAudio() below is the manual-stop path and does NOT
            // trigger this — AVAudioPlayer's delegate only fires on natural
            // completion).
            NoteSoundPlayer.onFinishedPlaying = {
                DispatchQueue.main.async { isPreviewingSound = false }
            }
            NoteSoundPlayer.playPreviewAudio(for: sound.rawValue)
            isPreviewingSound = true
        }
    }

    private func applyAppearance() {
        guard let ap = AthanManager.shared.appearanceSettings.copy() as? AppearanceSettings else { return }
        ap.isDynamic = isDynamic
        AthanManager.shared.appearanceSettings = ap
    }

    private func bellBinding(_ p: Prayer) -> Binding<Bool> {
        Binding(
            get: {
                _ = bellVersion
                return AthanManager.shared.notificationSettings.settings[p]?.athanAlertEnabled ?? false
            },
            set: { newVal in
                guard let ns = AthanManager.shared.notificationSettings.copy() as? NotificationSettings,
                      let s = ns.settings[p] else { return }
                s.athanAlertEnabled = newVal
                AthanManager.shared.notificationSettings = ns
                AthanManager.shared.reloadSettingsAndNotifications()
                bellVersion += 1
            }
        )
    }

    private func applyRemindersMasterToggle(_ enabled: Bool) {
        guard let ns = AthanManager.shared.notificationSettings.copy() as? NotificationSettings else { return }
        let interval = reminderRepeatEnabled ? reminderRepeatMinutes : 0
        for p in Prayer.allCases {
            guard let s = ns.settings[p] else { continue }
            s.reminderAlertEnabled = enabled
            s.reminderOffset = reminderLeadMinutes
            s.reminderRepeatInterval = interval
        }
        ns.ishaEndReminderEnabled = enabled
        AthanManager.shared.notificationSettings = ns
        AthanManager.shared.reloadSettingsAndNotifications()
        reminderPrayerVersion += 1
    }

    private func applyReminderTiming() {
        guard let ns = AthanManager.shared.notificationSettings.copy() as? NotificationSettings else { return }
        let interval = reminderRepeatEnabled ? reminderRepeatMinutes : 0
        for p in Prayer.allCases {
            guard let s = ns.settings[p] else { continue }
            s.reminderOffset = reminderLeadMinutes
            s.reminderRepeatInterval = interval
        }
        AthanManager.shared.notificationSettings = ns
        AthanManager.shared.reloadSettingsAndNotifications()
    }

    private func reminderPrayerBinding(_ p: Prayer) -> Binding<Bool> {
        Binding(
            get: {
                _ = reminderPrayerVersion
                return AthanManager.shared.notificationSettings.settings[p]?.reminderAlertEnabled ?? false
            },
            set: { newVal in
                guard let ns = AthanManager.shared.notificationSettings.copy() as? NotificationSettings,
                      let s = ns.settings[p] else { return }
                s.reminderAlertEnabled = newVal
                s.reminderOffset = reminderLeadMinutes
                s.reminderRepeatInterval = reminderRepeatEnabled ? reminderRepeatMinutes : 0
                AthanManager.shared.notificationSettings = ns
                AthanManager.shared.reloadSettingsAndNotifications()
                reminderPrayerVersion += 1
                let ishaEndOn = ns.ishaEndReminderEnabled ?? (ns.settings[.isha]?.reminderAlertEnabled ?? true)
                remindersEnabled = ishaEndOn || Prayer.allCases.contains { ns.settings[$0]?.reminderAlertEnabled == true }
            }
        )
    }

    private var ishaEndReminderBinding: Binding<Bool> {
        Binding(
            get: {
                _ = reminderPrayerVersion
                let ns = AthanManager.shared.notificationSettings
                return ns.ishaEndReminderEnabled ?? (ns.settings[.isha]?.reminderAlertEnabled ?? true)
            },
            set: { newVal in
                guard let ns = AthanManager.shared.notificationSettings.copy() as? NotificationSettings else { return }
                ns.ishaEndReminderEnabled = newVal
                AthanManager.shared.notificationSettings = ns
                AthanManager.shared.reloadSettingsAndNotifications()
                reminderPrayerVersion += 1
                remindersEnabled = newVal || Prayer.allCases.contains { ns.settings[$0]?.reminderAlertEnabled == true }
            }
        )
    }
}
#endif
