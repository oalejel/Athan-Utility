//
//  FajrAthan.swift
//  Athan Utility
//
//  Recordings of the Fajr athan, which adds "prayer is better than sleep". They are only
//  used when the app itself plays the full athan (AthanPlayView). Notifications keep the
//  regular athan sound.
//

import Foundation

enum FajrAthan: String, CaseIterable, Identifiable {
    case makkah, madina, quba, calm, newark, texas, malmo, turkiye, indonesia

    var id: String { rawValue }
    var filename: String { "fajr-" + rawValue }

    var title: String {
        switch self {
        case .makkah: return NSLocalizedString("Makkah", comment: "")
        case .madina: return NSLocalizedString("Madina", comment: "")
        case .quba: return NSLocalizedString("fajr_athan_quba", value: "Quba Mosque", comment: "The mosque in Madinah")
        case .calm: return "Mohammed Amin"
        case .newark: return "Newark, Delaware"
        case .texas: return "Richardson, Texas"
        case .malmo: return Self.country("SE")
        case .turkiye: return Self.country("TR")
        case .indonesia: return Self.country("ID")
        }
    }

    /// Mosque or muezzin, as the source names it. Proper names, so not localized.
    var subtitle: String? {
        switch self {
        case .makkah, .madina, .calm: return nil
        case .quba: return "Abdullah Al-Sharif"
        case .newark: return "Shahid Bajwa, Masjid Isa Ibn-e-Maryam"
        case .texas: return "IANT Masjid"
        case .malmo: return "Besim Azemi, Malmö"
        case .turkiye: return "Somuncu Baba, Darende"
        case .indonesia: return "Djazuli, Masjid Jami’ Pekalongan"
        }
    }

    /// Who to credit and where it came from. All are CC BY, which requires both.
    var credit: (name: String, url: String) {
        switch self {
        case .makkah: return ("Abdul Aziz (Makkah)", "https://www.youtube.com/watch?v=qmQsx0oDtF4")
        case .madina: return ("Bits & Pieces (Madina)", "https://www.youtube.com/watch?v=I5iOZCwIGYQ")
        case .quba: return ("مسجد قباء (Quba Mosque)", "https://www.youtube.com/watch?v=rN2XHa1hpEU")
        case .calm: return ("Mohammed Amin", "https://www.youtube.com/watch?v=51Alg40pXgc")
        case .newark: return ("Shahid Bajwa, Tarbia.TV", "https://www.youtube.com/watch?v=6TmruRy6YdM")
        case .texas: return ("IANT Masjid", "https://www.youtube.com/watch?v=6yqhzDnF5ec")
        case .malmo: return ("Besim Azemi, Islamic Center Malmö", "https://commons.wikimedia.org/wiki/File:Eid_al-Fitr_Fajr_azan_at_Malm%C3%B6_Mosque_-_19_August_2012.webm")
        case .turkiye: return ("Hulusi Efendi Vakfı", "https://www.youtube.com/watch?v=9Mky8PHCBi8")
        case .indonesia: return ("Djazuli, Agung Ilmiawan", "https://www.youtube.com/watch?v=OMNqU8jxpkU")
        }
    }

    /// The closest recording to a regular athan sound: the same mosque where there is one,
    /// otherwise a similar style. Nil when Fajr should play the regular sound: nothing close
    /// exists, or it is a short tone. Someone who chose a beep should not be met with a four
    /// minute athan at dawn.
    static func matching(_ sound: NotificationSettings.Sounds) -> FajrAthan? {
        switch sound {
        case .ios_default, .echo: return nil
        case .makkah: return .makkah
        case .madina: return .madina
        // No free Al-Aqsa Fajr recording is close in pace and clarity, so these keep the
        // regular athan. The "Egypt" recording is Naji Qazzaz at Al-Aqsa.
        case .alaqsa, .alaqsa2, .egypt: return nil
        case .alqatami: return .quba
        case .abdulbaset, .abdulghaffar, .zakariya: return .calm
        }
    }

    /// What "Match My Athan" does for this sound, in words.
    static func matchDescription(for sound: NotificationSettings.Sounds) -> String {
        if let match = matching(sound) { return match.title }
        switch sound {
        case .ios_default, .echo: return Strings.fajrAthanShortTone
        default: return Strings.fajrAthanNoMatch
        }
    }

    private static func country(_ code: String) -> String {
        Locale.current.localizedString(forRegionCode: code) ?? code
    }
}

extension NotificationSettings {
    /// On unless the user turned it off.
    var usesFajrAthan: Bool {
        get { !(fajrAthanDisabled ?? false) }
        set { fajrAthanDisabled = !newValue }
    }

    /// The recording the user picked, or nil to follow the regular athan sound.
    var chosenFajrAthan: FajrAthan? {
        get { fajrAthanID.flatMap(FajrAthan.init(rawValue:)) }
        set { fajrAthanID = newValue?.rawValue }
    }

    /// The recording to play in the app at Fajr, or nil to play the regular sound.
    var fajrAthanToPlay: FajrAthan? {
        guard usesFajrAthan else { return nil }
        return chosenFajrAthan ?? FajrAthan.matching(selectedSound)
    }
}
