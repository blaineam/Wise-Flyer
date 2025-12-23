//
//  WiseFlyerApp.swift
//  WiseFlyer
//
//  SwiftUI App entry point
//

import SwiftUI

@main
struct WiseFlyerApp: SwiftUI.App {
    init() {
        // Track app launch for rating prompt
        AppStoreRatingManager.shared.incrementLaunchCount()
    }

    var body: some SwiftUI.Scene {
        SwiftUI.WindowGroup {
            GameView()
        }
    }
}
