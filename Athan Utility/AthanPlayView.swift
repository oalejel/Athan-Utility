//
//  AthanPlayView.swift
//  Athan Utility
//
//  Created by Omar Al-Ejel on 1/1/21.
//  Copyright © 2021 Omar Alejel. All rights reserved.
//

import SwiftUI
import Adhan

struct AthanPlayView: View, Equatable {
    static func == (lhs: AthanPlayView, rhs: AthanPlayView) -> Bool {
        return lhs.currentPrayer == rhs.currentPrayer && lhs.playing == rhs.playing
    }

    /// Drive visibility off the shared flag so the control is present wherever the view is.
    private var isAudible: Bool { playback.isPlayingFullAthan }
    
    @Binding var currentPrayer: Prayer?
    // Playback state is shared, not local: switching to Settings gives this view a new
    // identity, and local @State reset to false — fading out the only stop button while
    // the athan carried on playing.
    @ObservedObject private var playback = AthanPlaybackState.shared
    @State var playing = false
        
    var body: some View {
        
        Button(action: {
            if isAudible {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                Timer.scheduledTimer(withTimeInterval: 0.01, repeats: false) { t1 in
                    playing = false
                    NoteSoundPlayer.fadeAndStopAudio()
                }
            }
        }, label: {
            Image(systemName: "speaker.wave.2.fill")
                .foregroundColor(Color(.lightText))
        })
        .opacity(isAudible ? 1 : 0)
        .allowsHitTesting(isAudible)
        .animation(.easeInOut)
        .onValueChanged(currentPrayer) { x in
            // if fajr happened 30 seconds ago, time interval since now will be -30
            // we want a time interval mag greater than 60 to return false
            
            // non-nil and not playing (not that it would be getting an update while playing in most circumstances
            
            let timeSinceLastPlay = Date().timeIntervalSince(playback.lastPlayDate)
            if let current = currentPrayer, !playing, timeSinceLastPlay > 60 {
                // get date for newly begun prayer
                let date = AthanManager.shared.guaranteedCurrentPrayerTime()
                // if less than a second since start and allowing 0.5 seconds early, then
                let timeSince = -1 * date.timeIntervalSinceNow
                if timeSince < 60 && timeSince > -0.5 {

                    // This live in-app trigger is the ONLY athan playback path that
                    // doesn't go through UNNotificationContent.sound (see
                    // NotificationsManager), so it's the one place that can silently
                    // ignore "silent mode" / a per-prayer sound-off toggle if it
                    // doesn't check the setting itself. On Mac this fires even when
                    // the window is hidden to the menu bar, since the SwiftUI view
                    // tree — and this onValueChanged — keeps running in the
                    // background: that's why muting from the sidebar previously had
                    // no effect while the app or menu bar item was active.
                    let settings = AthanManager.shared.notificationSettings
                    var allowed = settings.playsSound(for: current)
                    #if targetEnvironment(macCatalyst)
                    // The Mac app is always running, so a prayer whose bell is off would
                    // otherwise still be heard here with no notification to explain it.
                    if settings.settings[current]?.athanAlertEnabled == false { allowed = false }
                    #endif
                    guard allowed else {
                        playback.lastPlayDate = Date()
                        return
                    }

                    // Before playing, not after: this fires several times as the prayer
                    // changes, and each pass restarted the athan from the beginning.
                    playback.lastPlayDate = Date()

                    // get duration of audio we start to play
                    let duration: Float
                    if current == .fajr, let fajrAthan = settings.fajrAthanToPlay {
                        duration = NoteSoundPlayer.playFajrAthan(fajrAthan)
                    } else {
                        duration = NoteSoundPlayer.playFullAudio(for: settings.selectedSound.rawValue)
                    }
                    
                    // dont display controls for anything for very short beeps
                    if duration < 3 { return }
                    
                    // run timer to make visible in 0.05 seconds and save the fact that we just played this salah
                    // then another timer to hide the view after duration
                    Timer.scheduledTimer(withTimeInterval: 0.05, repeats: false) { t1 in
                        playing = true
                        playback.lastPlayDate = Date()
                        Timer.scheduledTimer(withTimeInterval: TimeInterval(duration), repeats: false) { t2 in
                            playing = false
                            NoteSoundPlayer.fadeAndStopAudio()
                        }
                    }
                }
            }
        }
//        Image(systemName: "pause.fill")
//        Image(systemName: "play.fill"
        
        
    }
}
