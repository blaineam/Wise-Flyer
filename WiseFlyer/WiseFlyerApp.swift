//
//  WiseFlyerApp.swift
//  WiseFlyer
//
//  SwiftUI App entry point
//

import SwiftUI
import AVFoundation

@main
struct WiseFlyerApp: SwiftUI.App {
    init() {
        // Configure audio session to prevent glitchy/choppy sounds
        configureAudioSession()

        // Track app launch for rating prompt
        AppStoreRatingManager.shared.incrementLaunchCount()
    }

    private func configureAudioSession() {
        do {
            let audioSession = AVAudioSession.sharedInstance()
            // Use ambient category to mix with other audio and not interrupt
            try audioSession.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try audioSession.setActive(true)
        } catch {
            #if DEBUG
            print("Failed to configure audio session: \(error)")
            #endif
        }
    }

    var body: some SwiftUI.Scene {
        SwiftUI.WindowGroup {
            GameView()
        }
    }
}
