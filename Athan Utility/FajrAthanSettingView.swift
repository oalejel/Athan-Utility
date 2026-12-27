//
//  FajrAthanSettingView.swift
//  Athan Utility
//
//  Turn the Fajr athan on or off, choose a recording, and listen to each one.
//

import SwiftUI

@available(iOS 14.0, *)
struct FajrAthanSettingView: View {
    @Binding var tempNotificationSettings: NotificationSettings
    @Binding var activeSection: SettingsSectionType

    @State private var enabled = true
    @State private var choice: FajrAthan?
    @State private var playing: FajrAthan?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Strings.fajrAthan)
                .font(.largeTitle)
                .bold()
                .foregroundColor(.white)
                .padding([.leading, .top])
                .padding([.leading, .top])

            ScrollView(showsIndicators: true) {
                VStack(alignment: .leading, spacing: nil) {
                    Toggle(isOn: $enabled.animation()) {
                        Text(Strings.useFajrAthan)
                            .font(.headline)
                            .bold()
                            .foregroundColor(.white)
                    }
                    .toggleStyle(SwitchToggleStyle(tint: .green))
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).foregroundColor(.init(.sRGB, white: 1, opacity: 0.1)))
                    .accessibilityIdentifier("fajr-athan-toggle")
                    .onChange(of: enabled) { on in
                        if !on { stop() }
                    }

                    Text(Strings.fajrAthanInfo)
                        .fixedSize(horizontal: false, vertical: true)
                        .font(.caption)
                        .foregroundColor(Color(.lightText))
                        .padding(.bottom, 6)

                    if enabled {
                        let match = FajrAthan.matching(tempNotificationSettings.selectedSound)
                        row(id: "match", title: Strings.matchMyAthan,
                            subtitle: FajrAthan.matchDescription(for: tempNotificationSettings.selectedSound),
                            selected: choice == nil, recording: match) { choice = nil }

                        ForEach(FajrAthan.allCases) { r in
                            row(id: r.rawValue, title: r.title, subtitle: r.subtitle,
                                selected: choice == r, recording: r) { choice = r }
                        }
                    }
                }
                .padding()
                .padding([.leading, .trailing])
            }

            HStack(alignment: .center) {
                Spacer()
                Button(action: {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    save()
                    AthanManager.shared.notificationSettings = tempNotificationSettings
                    withAnimation { activeSection = .General }
                }) {
                    Text(Strings.done)
                        .footerDoneStyle()
                }
            }
            .padding()
            .padding([.leading, .trailing, .bottom])
        }
        .onAppear {
            enabled = tempNotificationSettings.usesFajrAthan
            choice = tempNotificationSettings.chosenFajrAthan
            NoteSoundPlayer.onFinishedPlaying = { DispatchQueue.main.async { playing = nil } }
        }
        // Also covers leaving with the edge swipe, which skips Done.
        .onDisappear {
            stop()
            NoteSoundPlayer.onFinishedPlaying = nil
        }
    }

    /// Tapping a row selects it and plays it. Tapping the one that is playing stops it.
    private func row(id: String, title: String, subtitle: String?, selected: Bool,
                     recording: FajrAthan?, select: @escaping () -> Void) -> some View {
        let isPlaying = selected && recording != nil && playing == recording
        return Button(action: {
            withAnimation {
                if isPlaying { stop(); return }
                select()
                save()
                if let recording = recording {
                    _ = NoteSoundPlayer.playFajrAthan(recording)
                    playing = recording
                } else {
                    stop()
                }
            }
        }, label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .bold()
                        .foregroundColor(.white)
                    if let subtitle = subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundColor(Color(.lightText))
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer()
                if isPlaying {
                    Image(systemName: "stop.circle.fill")
                        .foregroundColor(.white)
                        .font(.title3)
                        .accessibilityLabel(Text(NSLocalizedString("stop", value: "Stop", comment: "")))
                }
                Image(systemName: "checkmark")
                    .foregroundColor(.white)
                    .font(Font.headline.weight(.bold))
                    .opacity(selected ? 1 : 0)
            }
            .padding()
        })
        .buttonStyle(ScalingButtonStyle())
        .accessibilityIdentifier("fajr-athan-" + id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func save() {
        tempNotificationSettings.usesFajrAthan = enabled
        tempNotificationSettings.chosenFajrAthan = choice
    }

    private func stop() {
        playing = nil
        NoteSoundPlayer.fadeAndStopAudio()
    }
}
