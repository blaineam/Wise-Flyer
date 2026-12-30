//
//  WiseFlyerApp.swift
//  WiseFlyer
//
//  SwiftUI App entry point
//

import SwiftUI
import AVFoundation
import MillerSuite

@main
struct WiseFlyerApp: SwiftUI.App {
    init() {
        // DEBUG-only UI-test mode (isolated defaults, no Game Center). Must run
        // before anything reads UserDefaults. A no-op in Release.
        UITestMode.configureAtLaunch()

        // Was the game played here before it became free? Asked before this launch is counted.
        Hangar.noteFirstLaunch(defaults: AppDefaults.store)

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
                // One level above the game's own sheets, which SwiftUI allows only one of.
                .suiteOffer(PlansOffer.center) { FlyerPaywallView(onClose: { PlansOffer.center.isPresented = false }) }
                // Finishes purchases and shares membership; shows nothing.
                .onAppear {
                    SuiteShop.shared.start()
                    FlyerShop.shared.start()
                }
                .transaction { transaction in
                    if UITestMode.isActive { transaction.disablesAnimations = true }
                }
        }
    }
}
