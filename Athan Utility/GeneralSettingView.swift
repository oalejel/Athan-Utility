//
//  GeneralSettingView.swift
//  Athan Utility
//
//  Created by Omar Al-Ejel on 12/26/20.
//  Copyright © 2020 Omar Alejel. All rights reserved.
//

import SwiftUI
import AppIntents
import Adhan
import StoreKit
import MessageUI

// Every modal in the settings screen is presented through ONE `.sheet(item:)`.
// Stacking multiple `.sheet` modifiers in a single view tree made SwiftUI
// mispresent (e.g. tapping the Widgets feature opened the Calendar sheet), so
// all of them funnel through this one identifiable selection instead.
enum GeneralSettingsSheet: Identifiable {
    case feature(AdoptedFeature)
    case mail
    case discover
    case privacy
    case acknowledgements
    case debug

    var id: String {
        switch self {
        case .feature(let f):   return "feature.\(f.rawValue)"
        case .mail:             return "mail"
        case .discover:         return "discover"
        case .privacy:          return "privacy"
        case .acknowledgements: return "acknowledgements"
        case .debug:            return "debug"
        }
    }
}

@available(iOS 13.0.0, *)
struct GeneralSettingView: View {
    @EnvironmentObject var manager: ObservableAthanManager
    
    @Binding var tempLocationSettings: LocationSettings
    @Binding var tempNotificationSettings: NotificationSettings
    @Binding var tempPrayerSettings: PrayerSettings
    @Binding var tempAppearanceSettings: AppearanceSettings
    /// The Fajr athan row's second line: what will play, or Off.
    private var fajrAthanSummary: String {
        guard tempNotificationSettings.usesFajrAthan else { return Strings.fajrAthanOff }
        return tempNotificationSettings.fajrAthanToPlay?.title ?? tempNotificationSettings.selectedSound.localizedString()
    }

    @State var selectedLatitudeRule = AthanManager.shared.prayerSettings.latitudeRule ?? .middleOfTheNight
    
    // used to trigger transition back
    @Binding var parentSession: PresentedSectionType
    
    @Binding var activeSettingsSection: SettingsSectionType
    @Binding var dismissSounds: Bool
    @State var settingsState: SettingsSectionType
    
    let calculationMethods = PrayerMethod.allMethods
    let madhabs = Madhab.allCases
    let latitudeRules = HighLatitudeRule.allCases
    
    @State var contentOffset = CGFloat(0)
    @Environment(\.horizontalSizeClass) private var hSizeClass
    @Binding var savedOffset: CGFloat
    @Binding var scrollTarget: SettingsScrollTarget?
    @State var scrollHeight = CGFloat(300) // to be adjusted on appearance
    // Single source of truth for every settings modal (see GeneralSettingsSheet).
    @State private var activeSheet: GeneralSettingsSheet?
    
    // Developer contact properties
    @State private var mailCompositionResult: Result<MFMailComposeResult, Error>? = nil
    
    @State var proxy: Any? = nil

    private var isMac: Bool {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        return false
        #endif
    }

    // One-line summary shown on the Fajr Alarm entry row. Reuses the same
    // localized format strings as the settings screen so Arabic / RTL and
    // non-Latin minute characters render correctly.
    private var fajrAlarmSummary: String {
        let s = FajrAlarmSettings.shared
        guard s.enabled else { return Strings.fajrAlarmSummaryOff }
        // Enabled in our settings but blocked by the system: no alarm is
        // actually scheduled, so don't report an active alarm time here.
        if FajrAlarmManager.shared.currentAuthorizationState() == .denied {
            return Strings.fajrAlarmPermissionNeeded
        }
        switch s.alarms.count {
        case 0:
            return Strings.fajrAlarmSummaryOff
        case 1:
            return FajrAlarmSettings.offsetDescription(s.alarms[0])
        default:
            // Several prayers: name them rather than repeating each offset.
            let names = s.alarms.map { $0.target.displayName }
            return ListFormatter.localizedString(byJoining: names)
        }
    }

    // Row title for the Fajr Alarm entry cell — reflects on/off state instead of
    // repeating the "Fajr Alarm" section header directly above it.
    private var fajrAlarmStateTitle: String {
        FajrAlarmSettings.shared.enabled ? Strings.fajrAlarmStateOn : Strings.fajrAlarmStateOff
    }

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                // Keep the white inside the hairline. The plain .background(Color)
                // fills into the safe area, and this divider touches the top edge,
                // so it painted a white band behind the status bar in Settings.
                Divider()
                    .background(Color.white, ignoresSafeAreaEdges: [])
                    .onAppear {
                        print(tempNotificationSettings.selectedSound)
                    }
                
                TrackableScrollView(contentOffset: $contentOffset) {
                    ZStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: nil) {
                            VStack(alignment: .leading, spacing: 0) {
                                
                                Text(Strings.settings) // title
                                    .font(.largeTitle)
                                    .bold()
                                    .foregroundColor(.white)
                                    .onDisappear {
                                        savedOffset = contentOffset
                                    }

                                // Feature-adoption grid: tiles collapse to checkmark pills as explored.
                                if #available(iOS 14.0, *) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(NSLocalizedString("features_section_title", value: "Featured", comment: "Header above the feature-adoption grid at the top of Settings"))
                                            .font(.headline)
                                            .bold()
                                            .foregroundColor(.white)
                                            .padding(.top)
                                        Divider()
                                            .background(Color.white, ignoresSafeAreaEdges: [])
                                    }
                                    SettingsFeatureGrid(onSelect: { activeSheet = .feature($0) })
                                        .padding(.top, 8)
                                }

                                VStack(alignment: .leading) { // stack of each settings selector
                                    Group { // Color picker
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(Strings.appearance)
                                                .font(.headline)
                                                .bold()
                                                .foregroundColor(.white)
                                                .padding(.top)
                                            Divider()
                                                .background(Color.white, ignoresSafeAreaEdges: [])
                                        }
                                        
                                        
                                        
                                        Button(action: {
                                            withAnimation {
                                                activeSettingsSection = .Colors
                                            }
                                        }, label: {
                                            HStack {
                                                Text(Strings.colors)
                                                    .font(.headline)
                                                    .bold()
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)
                                                
                                                Spacer()
                                                    .frame(maxWidth: .infinity)
                                                
                                                
                                                
                                                
                                                GeometryReader { circleG in
                                                    let colorPairs: [(Color, Color)] = tempAppearanceSettings.isDynamic ? Prayer.allCases.reversed().map { tempAppearanceSettings.colors(for: $0) } : [tempAppearanceSettings.colors(for: nil)]
                                                    
                                                    HStack {
                                                        Spacer()
                                                        ZStack {
                                                            ForEach(0..<colorPairs.count) { cIndex in
                                                                let gradPair = colorPairs[cIndex]
                                                                Circle()
                                                                    .strokeBorder(Color(.sRGB, white: 1, opacity: 0.5), lineWidth: 1)
                                                                    .background(
                                                                        LinearGradient(gradient: Gradient(colors: [gradPair.0, gradPair.1]), startPoint: .topLeading, endPoint: .bottomTrailing)
                                                                            .mask(Circle())
                                                                        //                                                                        Circle().foregroundColor(.white)
                                                                    )
                                                                    .frame(width: circleG.size.height, height: circleG.size.height)
                                                                    .offset(x: CGFloat(cIndex) * circleG.size.height / -2, y: 0)
                                                            }
                                                        }
                                                    }
                                                }
                                                
                                                Image(systemName: "chevron.right")
                                                    .foregroundColor(.white)
                                                    .font(Font.headline.weight(.bold))
                                                    .flipsForRightToLeftLayoutDirection(true)
                                                //                                                .padding()
                                            }
                                            .padding()
                                        })
                                        .buttonStyle(ScalingButtonStyle())
                                        
                                        // The big clock is on the iPad's two-pane main screen only;
                                        // iPhone Duo keeps its summary.
                                        if hSizeClass == .regular && !isMac && UIDevice.current.userInterfaceIdiom == .pad {
                                            Button(action: {
                                                withAnimation {
                                                    activeSettingsSection = .LargeClock
                                                }
                                            }, label: {
                                                HStack {
                                                    Text(Strings.largeClock)
                                                        .font(.headline)
                                                        .bold()
                                                        .foregroundColor(.white)
                                                        .lineLimit(1)

                                                    Spacer()

                                                    Image(systemName: "clock")
                                                        .foregroundColor(.white.opacity(0.8))
                                                    Image(systemName: "chevron.right")
                                                        .foregroundColor(.white)
                                                        .font(Font.headline.weight(.bold))
                                                        .flipsForRightToLeftLayoutDirection(true)
                                                }
                                                .padding()
                                            })
                                            .buttonStyle(ScalingButtonStyle())
                                            .accessibilityIdentifier("largeClockSettingsRow")
                                        }

                                        Button(action: {
                                            withAnimation {
                                                activeSettingsSection = .CustomNames
                                            }
                                        }, label: {
                                            HStack {
                                                Text(Strings.customPrayerNames)
                                                    .font(.headline)
                                                    .bold()
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)
                                                
                                                Spacer()
                                                
                                                Image(systemName: "chevron.right")
                                                    .foregroundColor(.white)
                                                    .font(Font.headline.weight(.bold))
                                                    .flipsForRightToLeftLayoutDirection(true)
                                            }
                                            .padding()
                                        })
                                        .buttonStyle(ScalingButtonStyle())
                                        
                                        Button(action: {
                                            UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
                                        }, label: {
                                            HStack {
                                                Text(Strings.changeLanguage)
                                                    .font(.headline)
                                                    .bold()
                                                    .foregroundColor(.white)
                                                    .padding()
                                                Spacer()
                                                Image(systemName: "globe")
                                                    .foregroundColor(.white)
                                                    .font(Font.headline.weight(.bold))
                                                    .padding()
                                            }
                                        })
                                        .buttonStyle(ScalingButtonStyle())
                                        .padding(.bottom)
                                    }
                                    
                                    
                                    Group { // calculation method group
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(Strings.calculationMethod)
                                                .font(.headline)
                                                .bold()
                                                .foregroundColor(.white)
                                            
                                            Divider()
                                                .background(Color.white, ignoresSafeAreaEdges: [])
                                        }
                                        
                                        Button(action: { // calculation method button
                                            withAnimation {
                                                activeSettingsSection = .CalculationMethod
                                            }
                                        }, label: {
                                            HStack {
                                                Text(tempPrayerSettings.method.localizedString())
                                                    .font(.headline)
                                                    .bold()
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)
                                                
                                                Spacer()
                                                
                                                Image(systemName: "chevron.right")
                                                    .foregroundColor(.white)
                                                    .font(Font.headline.weight(.bold))
                                                    .flipsForRightToLeftLayoutDirection(true)
                                            }
                                            .padding()
                                        })
                                        .buttonStyle(ScalingButtonStyle())
                                        
                                        Text(Strings.calculationDescription)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .lineLimit(nil)
                                            .font(.caption)
                                            .foregroundColor(Color(.lightText))
                                            .padding(.bottom)
                                        
                                        /*
                                         Picker(selection: $tempPrayerSettings.calculationMethod, label: Text("Picker"), content: {
                                         ForEach(0..<calculationMethods.count) { mIndex in
                                         let method = calculationMethods[mIndex]
                                         Text(method.localizedString())
                                         .foregroundColor(.white)
                                         .tag(method)
                                         .listRowInsets(EdgeInsets())
                                         }
                                         })
                                         .pickerStyle(WheelPickerStyle())
                                         .labelsHidden()
                                         .scaledToFit()
                                         .foregroundColor(.white)
                                         
                                         //                                .frame(width: g.size.width * 0.8)
                                         //                                .padding([.leading, .trailing])
                                         Text("Calculation methods primarily differ in Fajr and Isha sun angles.")
                                         .fixedSize(horizontal: false, vertical: true)
                                         .lineLimit(nil)
                                         .font(.caption)
                                         .foregroundColor(Color(.lightText))
                                         .padding(.bottom)
                                         */
                                        
                                        
                                        
                                    } // calculation method group
                                    
                                    
                                    Group { // madhab group
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(Strings.madhab)
                                                .font(.headline)
                                                .bold()
                                                .foregroundColor(.white)
                                            Divider()
                                                .background(Color.white, ignoresSafeAreaEdges: [])
                                        }
                                        .id(SettingsScrollTarget.madhab)
                                        
                                        Picker(selection: $tempPrayerSettings.madhab, label: Text("Picker"), content: {
                                            ForEach(0..<madhabs.count) { mIndex in
                                                let madhab = madhabs[mIndex]
                                                Text(madhab.stringValue())
                                                    .foregroundColor(.white)
                                                    .autocapitalization(UITextAutocapitalizationType.words)
                                                    .tag(madhab)
                                            }
                                        })
                                        .pickerStyle(SegmentedPickerStyle())
                                        .labelsHidden()
                                        .foregroundColor(.white)
                                        
                                        Text(Strings.methodDescription)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .lineLimit(nil)
                                            .font(.caption)
                                            .foregroundColor(Color(.lightText))
                                            .padding(.bottom)
                                    } // madhab group
                                    
                                    Group { // latitude adjustment group
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(Strings.highLatitudeRuleTitle)
                                                .font(.headline)
                                                .bold()
                                                .foregroundColor(.white)
                                            Divider()
                                                .background(Color.white, ignoresSafeAreaEdges: [])
                                        }
                                        .id(SettingsScrollTarget.highLatitude)
                                        
                                        HStack {
                                            Spacer()
                                            Picker(selection: $selectedLatitudeRule, label: Text("Latitude Rule Picker"), content: {
                                                ForEach(latitudeRules, id: \.self.rawValue) { latRule in
                                                    Text(latRule.localizedString())
                                                        .tag(latRule)
                                                        .foregroundColor(.white)
                                                        .autocapitalization(UITextAutocapitalizationType.words)
                                                }
                                            })
                                            .labelsHidden()
                                            .accentColor(.white)
                                            Spacer()
                                        }
                                        .background(
                                            RoundedRectangle(cornerRadius: 12)
                                                .foregroundColor(.init(.sRGB, white: 1, opacity: 0.1))
                                        )
                                        
                                        Text(Strings.highLatitudeExplanation + "\"\(HighLatitudeRule.recommended(for: tempLocationSettings.locationCoordinate).localizedString())\"")
                                            .fixedSize(horizontal: false, vertical: true)
                                            .lineLimit(nil)
                                            .font(.caption)
                                            .foregroundColor(Color(.lightText))
                                            .padding(.bottom, 6)
                                    } // high lat rule group
                                    
                                    Group { // athan sounds group
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(Strings.athanSound)
                                                .font(.headline)
                                                .bold()
                                                .foregroundColor(.white)
                                            Divider()
                                                .background(Color.white, ignoresSafeAreaEdges: [])
                                        }
                                        
                                        Button(action: {
                                            withAnimation {
                                                activeSettingsSection = .Sounds
                                            }
                                        }, label: {
                                            HStack {
                                                Text(tempNotificationSettings.selectedSound.localizedString())
                                                    .font(.headline)
                                                    .bold()
                                                    .foregroundColor(.white)
                                                    .padding()
                                                Spacer()
                                                Image(systemName: "chevron.right")
                                                    .foregroundColor(.white)
                                                    .font(Font.headline.weight(.bold))
                                                    .flipsForRightToLeftLayoutDirection(true)
                                                    .padding()
                                            }
                                        })
                                        .buttonStyle(ScalingButtonStyle())

                                        Button(action: {
                                            withAnimation {
                                                activeSettingsSection = .FajrAthan
                                            }
                                        }, label: {
                                            HStack {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(Strings.fajrAthan)
                                                        .font(.headline)
                                                        .bold()
                                                        .foregroundColor(.white)
                                                    Text(fajrAthanSummary)
                                                        .font(.caption)
                                                        .foregroundColor(Color(.lightText))
                                                }
                                                .multilineTextAlignment(.leading)
                                                .fixedSize(horizontal: false, vertical: true)
                                                .padding()
                                                Spacer()
                                                Image(systemName: "chevron.right")
                                                    .foregroundColor(.white)
                                                    .font(Font.headline.weight(.bold))
                                                    .flipsForRightToLeftLayoutDirection(true)
                                                    .padding()
                                            }
                                        })
                                        .buttonStyle(ScalingButtonStyle())
                                        .accessibilityIdentifier("fajr-athan-row")
                                    } // athan sounds group
                                    
                                    Text(Strings.athanSoundDescription)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .lineLimit(nil)
                                        .font(.caption)
                                        .foregroundColor(Color(.lightText))
                                    
                                    Group {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(Strings.notifications)
                                                .font(.headline)
                                                .bold()
                                                .foregroundColor(.white)
                                                .padding(.top)
                                            Divider()
                                                .background(Color.white, ignoresSafeAreaEdges: [])
                                        }
                                        .id(SettingsScrollTarget.notifications)
                                        
                                        let prayers = Prayer.allCases
                                        ForEach(prayers, id: \.self) { p in
                                            Button(action: {
                                                withAnimation {
                                                    activeSettingsSection = .Prayer(p)
                                                }
                                            }, label: {
                                                HStack {
                                                    
                                                    PrayerSymbol(prayerType: p)
                                                        .padding([.leading, .top, .bottom])
                                                        .foregroundColor(.white)
                                                        .frame(width: 26)
                                                    
                                                    Text("\(p.localizedOrCustomString())")
                                                        .font(.headline)
                                                        .bold()
                                                        .foregroundColor(.white)
                                                        .padding(.leading, 2)
                                                    
                                                    Spacer()
                                                    
                                                    HStack(spacing: 0) {
                                                        Group { // tags to preview settings
                                                            if let setting = tempNotificationSettings.settings[p] {
                                                                Image(systemName: setting.athanSoundEnabled ? "bell.circle" : "bell.slash.circle")
                                                                Image(systemName: setting.athanSoundEnabled ? "speaker.wave.2.circle" : "speaker.slash.circle")
                                                                if setting.reminderAlertEnabled {
                                                                    Image(systemName: "clock.arrow.circlepath")
                                                                }
                                                            }
                                                        }
                                                        .foregroundColor(.white)
                                                        .font(Font.headline)
                                                        .flipsForRightToLeftLayoutDirection(true)
                                                    }
                                                    
                                                    Image(systemName: "chevron.right")
                                                        .foregroundColor(.white)
                                                        .font(Font.headline.weight(.bold))
                                                        .flipsForRightToLeftLayoutDirection(true)
                                                        .padding()
                                                }
                                            })
                                            .buttonStyle(ScalingButtonStyle())
                                            .padding(.top, 1)
                                        }
                                    }
                                    
                                    Group { // Fajr alarm (AlarmKit, iOS 26+)
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(Strings.fajrAlarm)
                                                .font(.headline)
                                                .bold()
                                                .foregroundColor(.white)
                                                .padding(.top)
                                            Divider()
                                                .background(Color.white, ignoresSafeAreaEdges: [])
                                        }

                                        Button(action: {
                                            withAnimation {
                                                activeSettingsSection = .FajrAlarm
                                            }
                                        }, label: {
                                            HStack {
                                                Image(systemName: "alarm")
                                                    .padding([.leading, .top, .bottom])
                                                    .foregroundColor(.white)
                                                    .font(Font.headline.weight(.bold))
                                                    .frame(width: 26)
                                                Text(fajrAlarmStateTitle)
                                                    .font(.headline)
                                                    .bold()
                                                    .foregroundColor(.white)
                                                    .padding(.leading, 2)
                                                Spacer()
                                                Text(fajrAlarmSummary)
                                                    .font(.subheadline)
                                                    .foregroundColor(Color(.lightText))
                                                    .lineLimit(1)
                                                Image(systemName: "chevron.right")
                                                    .foregroundColor(.white)
                                                    .font(Font.headline.weight(.bold))
                                                    .flipsForRightToLeftLayoutDirection(true)
                                                    .padding()
                                            }
                                        })
                                        .buttonStyle(ScalingButtonStyle())

                                        Text(Strings.fajrAlarmEntryDescription)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .lineLimit(nil)
                                            .font(.caption)
                                            .foregroundColor(Color(.lightText))
                                            .padding(.bottom)
                                    }

                                    VStack(spacing: 8) {
                                        Divider()
                                            .background(Color.white, ignoresSafeAreaEdges: [])

                                        // Siri works without setup from iOS 17; this records a phrase before that.
                                        if #available(iOS 17.0, *) {
                                            ShortcutsLink()
                                        } else {
                                            IntentIntegratedController()
                                                .frame(height: 50)
                                        }
                                        Divider()
                                            .background(Color.white, ignoresSafeAreaEdges: [])
                                    }
                                    
                                    
                                    
                                    Group {
                                        
                                        HStack { // about the developer
                                            Spacer()
                                            VStack(alignment: .center) {
                                                Text(Strings.developedBy)
                                                    .font(Font.headline.weight(.medium))
                                                Text("Free Palestine 🇵🇸")
                                                    .font(Font.headline.weight(.medium))
                                            }
                                            .foregroundColor(.white)
                                            Spacer()
                                        }
                                        .padding([.top, .bottom])
                                        
                                        Button(action: { // send feedback
                                            activeSheet = .mail
                                        }, label: {
                                            HStack {
                                                Spacer()
                                                Image(systemName: "envelope")
                                                    .font(Font.headline.weight(.medium))
                                                    .foregroundColor(.white)
                                                Text(Strings.sendFeedback)
                                                    .font(Font.headline.weight(.medium))
                                                    .foregroundColor(.white)
                                                Spacer()
                                            }
                                            .padding()
                                        })
                                        .buttonStyle(ScalingButtonStyle(color: Color(.sRGB, white: 1, opacity: 0.2)))

                                        Button(action: { // discover features (always available here)
                                            activeSheet = .discover
                                        }, label: {
                                            HStack {
                                                Spacer()
                                                Image(systemName: "lightbulb.fill")
                                                    .font(Font.headline.weight(.medium))
                                                    .foregroundColor(.white)
                                                Text(Strings.discoverFeatures)
                                                    .font(Font.headline.weight(.medium))
                                                    .foregroundColor(.white)
                                                Spacer()
                                            }
                                            .padding()
                                        })
                                        .buttonStyle(ScalingButtonStyle(color: Color(.sRGB, white: 1, opacity: 0.2)))

                                        Button(action: { // privacy notes
                                            activeSheet = .privacy
                                        }, label: {
                                            HStack {
                                                Spacer()
                                                Image(systemName: "hand.raised.fill")
                                                    .font(Font.headline.weight(.medium))
                                                    .foregroundColor(.white)
                                                Text(Strings.privacyNotes)
                                                    .font(Font.headline.weight(.medium))
                                                    .foregroundColor(.white)
                                                Spacer()
                                            }
                                            .padding()
                                        })
                                        .buttonStyle(ScalingButtonStyle(color: Color(.sRGB, white: 1, opacity: 0.2)))

                                        Button(action: { // acknowledgements
                                            activeSheet = .acknowledgements
                                        }, label: {
                                            HStack {
                                                Spacer()
                                                Image(systemName: "heart.text.square.fill")
                                                    .font(Font.headline.weight(.medium))
                                                    .foregroundColor(.white)
                                                Text(Strings.acknowledgements)
                                                    .font(Font.headline.weight(.medium))
                                                    .foregroundColor(.white)
                                                Spacer()
                                            }
                                            .padding()
                                        })
                                        .buttonStyle(ScalingButtonStyle(color: Color(.sRGB, white: 1, opacity: 0.2)))

                                        #if DEBUG
                                        Button(action: { // debug tools (DEBUG builds only)
                                            activeSheet = .debug
                                        }, label: {
                                            HStack {
                                                Spacer()
                                                Image(systemName: "ladybug.fill")
                                                    .font(Font.headline.weight(.medium))
                                                    .foregroundColor(.white)
                                                Text(NSLocalizedString("debug_tools", value: "Debug Tools", comment: ""))
                                                    .font(Font.headline.weight(.medium))
                                                    .foregroundColor(.white)
                                                Spacer()
                                            }
                                            .padding()
                                        })
                                        .buttonStyle(ScalingButtonStyle(color: Color(.sRGB, white: 1, opacity: 0.2)))
                                        #endif

                                        Button(action: { // rate the app
                                            SKStoreReviewController.requestReview()
                                        }, label: {
                                            VStack(spacing: 0) {
                                                HStack(spacing: 1) {
                                                    ForEach(0..<5) { i in
                                                        Image(systemName: "star.fill")
                                                            .foregroundColor(.orange)
                                                            .font(Font.headline.weight(.medium))
                                                    }
                                                }
                                                HStack() {
                                                    Spacer()
                                                    Text(Strings.rateAthanUtility)
                                                        .font(Font.headline.weight(.medium))
                                                        .foregroundColor(.white)
                                                    Spacer()
                                                }
                                            }.padding()
                                            
                                        })
                                        .buttonStyle(ScalingButtonStyle(color: Color(.sRGB, white: 1, opacity: 0.2)))
                                    }
                                }
                            }
                            .padding()
                            .padding()
                            .overlay(
                                GeometryReader { contentG in
                                    Color.clear.onAppear {
                                        // Measure real content height first, then restore scroll
                                        // position against it — doing this from the title's onAppear
                                        // instead used the CGFloat(300) placeholder default (this
                                        // GeometryReader hadn't fired yet), wildly inflating the
                                        // savedOffset/scrollHeight fraction and scrolling the title
                                        // out of view on load.
                                        scrollHeight = contentG.size.height
                                        // Opened from a summary tile: show that tile's setting.
                                        if #available(iOS 14.0, *), let target = scrollTarget {
                                            scrollTarget = nil
                                            DispatchQueue.main.async {
                                                // Not flush with the top edge, where the header would sit under the status bar.
                                                withAnimation { (proxy as? ScrollViewProxy)?.scrollTo(target, anchor: UnitPoint(x: 0.5, y: 0.08)) }
                                            }
                                            return
                                        }
                                        // Only restore a previously-saved scroll position. On the
                                        // first open savedOffset is ~0; scrolling to reference id 0
                                        // (which sits below a leading Spacer in the marker stack)
                                        // pushed the "Settings" title up and out of view. Leaving the
                                        // scroll untouched keeps the title anchored at the top.
                                        if #available(iOS 14.0, *), savedOffset > 1, scrollHeight > 1 {
                                            let id = Int((savedOffset / scrollHeight) * 100)
                                            (proxy as? ScrollViewProxy)?.scrollTo(id, anchor: .top)
                                        }
                                    }
                                }
                            )
                        }
                        
                        // scroll reference points trick
                        VStack(alignment: .leading, spacing: 0) {
                            Spacer()
                            ForEach(0..<100) { i in
                                Color.clear
                                    .frame(height: 1)
                                    .id(Int(i))
                                Spacer()
                            }
                        }
                        // These anchors sit ON TOP of the whole settings stack (later
                        // ZStack child), and Color.clear is hit-testable in SwiftUI — so
                        // 100 invisible strips were swallowing taps across the content,
                        // which read as tiles near the top responding to a tap a row off.
                        // They exist only as scroll targets; they must never take input.
                        .allowsHitTesting(false)
                    }
                    .frame(width: g.size.width)
                }
                // On Mac this view is a NavigationSplitView detail pane; ignoring the safe area
                // makes it bleed under the sidebar, so only ignore it on iOS/iPadOS.
                .edgesIgnoringSafeArea(isMac ? [] : .all)

                // footer divider
                Divider()
                    .background(Color.white, ignoresSafeAreaEdges: [])
                
                HStack(alignment: .center) {
                    Spacer()
                    Button(action: { // DONE button
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        
                        print(tempPrayerSettings.method)
                        print(tempPrayerSettings.madhab)
                        print(tempPrayerSettings.customNames)
                        
                        print(tempLocationSettings.locationCoordinate)
                        print(tempLocationSettings.locationName)
                        
                        print(tempNotificationSettings.selectedSound)
                        print(tempNotificationSettings.settings)
                        print("^settings")
                        
                        // update all settings unconditionally in case we change components of
                        // the settings
                        tempPrayerSettings.latitudeRule = selectedLatitudeRule
                        AthanManager.shared.prayerSettings = tempPrayerSettings
                        
                        // MUST also save here because multiple views can modify this setting
                        AthanManager.shared.notificationSettings = tempNotificationSettings // saving this in other view
                        AthanManager.shared.locationSettings = tempLocationSettings // unnecessary but will keep for now
                        
                        // appearance settings already get saved when we leave the colors view
                        AthanManager.shared.appearanceSettings = tempAppearanceSettings
                        
                        AthanManager.shared.reloadSettingsAndNotifications()
                        
                        withAnimation {
                            parentSession = .Main // tell parent to go back
                        }
                    }) {
                        Text(Strings.done)
                            .footerDoneStyle()
                    }
                    .accessibilityIdentifier("settingsDoneButton")
                }
                .padding()
                .padding([.leading, .trailing, .bottom])
                .frame(width: g.size.width)
                .padding([.top])
                .transition(.opacity)
            }
            // The ONE sheet presenter for the whole settings screen.
            .sheet(item: $activeSheet) { sheet in
                sheetView(for: sheet)
            }
        }
    }

    // Binding that a sheet's own close button drives (set false → dismiss).
    private var sheetDismissBinding: Binding<Bool> {
        Binding(get: { activeSheet != nil }, set: { if !$0 { activeSheet = nil } })
    }

    @ViewBuilder private func sheetView(for sheet: GeneralSettingsSheet) -> some View {
        switch sheet {
        case .feature(let f):
            if #available(iOS 14.0, *) {
                adoptedFeatureSheet(f).preferredColorScheme(.dark)
            }
        case .mail:
            if MFMailComposeViewController.canSendMail() {
                MailView(result: $mailCompositionResult) { composer in
                    composer.setSubject("Feedback for Athan Utility")
                    composer.title = "Email Developer"
                    composer.setToRecipients(["athan.utility@gmail.com"])
                }
            } else {
                Text(NSLocalizedString("no_mail_configured", value: "No email account is set up on this device.", comment: ""))
                    .padding()
            }
        case .discover:
            FeatureDiscoveryView().preferredColorScheme(.dark)
        case .privacy:
            PrivacyInfoView(isVisible: sheetDismissBinding).preferredColorScheme(.dark)
        case .acknowledgements:
            AcknowledgementsView(isVisible: sheetDismissBinding).preferredColorScheme(.dark)
        case .debug:
            #if DEBUG
            DebugSettingsView(isVisible: sheetDismissBinding).preferredColorScheme(.dark)
            #else
            EmptyView()
            #endif
        }
    }
}

#Preview {
    ZStack {
        LinearGradient(gradient: Gradient(colors: [Color.black, Color(.sRGB, red: Double(25)/255 , green: Double(78)/255 , blue: Double(135)/255, opacity: 1)]), startPoint: .topLeading, endPoint: .bottomTrailing)
            .edgesIgnoringSafeArea(.all)
        SettingsView(parentSession: .constant(.Settings))
    }
    .environmentObject(ObservableAthanManager.shared)
}

extension View {
    /// The bottom-corner "Done" on every settings screen. As bare text its tap target
    /// was the word itself: fine for "Done", but Arabic "تم" is two glyphs, about
    /// 18pt wide, and people tapping a few points off got nothing and were stuck in
    /// Settings. 64x44 keeps the word against the screen edge (trailing alignment
    /// flips in right-to-left) and the negative padding keeps the footer's height.
    func footerDoneStyle() -> some View {
        self
            .foregroundColor(Color(.lightText))
            .font(Font.body.weight(.bold))
            .frame(minWidth: 64, minHeight: 44, alignment: .trailing)
            .contentShape(Rectangle())
            .padding(.vertical, -11)
    }
}
