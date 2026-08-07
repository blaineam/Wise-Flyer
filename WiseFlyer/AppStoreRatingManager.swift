//
//  AppStoreRatingManager.swift
//  EnterSpace
//
//  A non-invasive, reusable app store rating manager that follows Apple's guidelines.
//  - Only prompts once per user
//  - Tracks usage locally (no external servers)
//  - Uses native StoreKit review prompt
//  - Simple integration across all apps
//

import Foundation
import StoreKit
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Manager for requesting app store ratings in a user-friendly, non-invasive way
public class AppStoreRatingManager {

    // MARK: - Singleton

    public static let shared = AppStoreRatingManager()

    // MARK: - Configuration

    /// Minimum number of app launches before considering showing rating prompt
    private let minimumLaunchCount = 10

    /// Minimum number of days since first launch before showing prompt
    private let minimumDaysSinceFirstLaunch = 7

    /// Minimum number of significant actions before prompting
    private let minimumSignificantActions = 3

    /// Days before another attempt is allowed. Apple's own quota is ~3/year, so
    /// asking sooner is wasted regardless.
    private let minimumDaysBetweenAttempts = 120

    // MARK: - UserDefaults Keys

    private let firstLaunchDateKey = "AppStoreRating_FirstLaunchDate"
    private let launchCountKey = "AppStoreRating_LaunchCount"
    private let significantActionCountKey = "AppStoreRating_SignificantActionCount"
    private let hasRequestedReviewKey = "AppStoreRating_HasRequestedReview"
    private let lastReviewRequestDateKey = "AppStoreRating_LastReviewRequestDate"

    // MARK: - Initialization

    private init() {
        // Record first launch date if not already set
        if UserDefaults.standard.object(forKey: firstLaunchDateKey) == nil {
            UserDefaults.standard.set(Date(), forKey: firstLaunchDateKey)
        }
    }

    // MARK: - Public Methods

    /// Call this method when your app launches
    public func incrementLaunchCount() {
        let currentCount = UserDefaults.standard.integer(forKey: launchCountKey)
        UserDefaults.standard.set(currentCount + 1, forKey: launchCountKey)

        #if DEBUG
        print("📊 AppStoreRating: Launch count: \(currentCount + 1)")
        #endif
    }

    /// Call this method when the user completes a significant action
    /// (e.g., completes a sync, creates a remote, successfully transfers files)
    public func incrementSignificantActionCount() {
        let currentCount = UserDefaults.standard.integer(forKey: significantActionCountKey)
        UserDefaults.standard.set(currentCount + 1, forKey: significantActionCountKey)

        #if DEBUG
        print("📊 AppStoreRating: Significant action count: \(currentCount + 1)")
        #endif
    }

    /// Request a review if conditions are met
    /// Call this after a positive user experience (e.g., successful sync completion)
    public func requestReviewIfAppropriate() {
        guard shouldRequestReview() else {
            return
        }

        // Mark that we've requested a review
        UserDefaults.standard.set(true, forKey: hasRequestedReviewKey)
        UserDefaults.standard.set(Date(), forKey: lastReviewRequestDateKey)

        // Request review using StoreKit
        // This will show the native iOS/macOS review prompt
        // Apple controls when/if the prompt actually appears
        #if os(iOS) && !targetEnvironment(appExtension)
        Task { @MainActor in
            if #available(iOS 18.0, *) {
                // Use new AppStore API for iOS 18+
                if let windowScene = getWindowScene() {
                    AppStore.requestReview(in: windowScene)
                    #if DEBUG
                    print("⭐️ AppStoreRating: Review requested (iOS 18+ AppStore API)")
                    #endif
                }
            } else if let windowScene = getWindowScene() {
                // Use SKStoreReviewController for iOS 14-17
                SKStoreReviewController.requestReview(in: windowScene)
                #if DEBUG
                print("⭐️ AppStoreRating: Review requested (iOS 14+)")
                #endif
            }
        }
        #elseif os(macOS)
        if #available(macOS 15.0, *) {
            Task { @MainActor in
                // Use new AppStore API for macOS 15+
                if let window = NSApplication.shared.keyWindow,
                   let viewController = window.contentViewController {
                    AppStore.requestReview(in: viewController)
                    #if DEBUG
                    print("⭐️ AppStoreRating: Review requested (macOS 15+ AppStore API)")
                    #endif
                }
            }
        } else {
            // Use SKStoreReviewController for macOS 14 and earlier
            DispatchQueue.main.async {
                SKStoreReviewController.requestReview()
                #if DEBUG
                print("⭐️ AppStoreRating: Review requested (macOS 14 and earlier)")
                #endif
            }
        }
        #endif
    }

    /// Reset all tracking (useful for testing)
    public func resetForTesting() {
        UserDefaults.standard.removeObject(forKey: firstLaunchDateKey)
        UserDefaults.standard.removeObject(forKey: launchCountKey)
        UserDefaults.standard.removeObject(forKey: significantActionCountKey)
        UserDefaults.standard.removeObject(forKey: hasRequestedReviewKey)
        UserDefaults.standard.removeObject(forKey: lastReviewRequestDateKey)

        // Reset first launch date
        UserDefaults.standard.set(Date(), forKey: firstLaunchDateKey)

        #if DEBUG
        print("🔄 AppStoreRating: Reset for testing")
        #endif
    }

    // MARK: - Private Methods

    private func shouldRequestReview() -> Bool {
        // Cooldown between attempts, NOT a permanent one-shot. StoreKit shows the
        // sheet at most ~3x a year and may show nothing at all — so marking the
        // install "asked" the first time we CALL it burned the only chance on a
        // prompt the user very likely never saw.
        if let lastRequest = UserDefaults.standard.object(forKey: lastReviewRequestDateKey) as? Date {
            let daysSinceLast = Calendar.current.dateComponents([.day], from: lastRequest, to: Date()).day ?? 0
            if daysSinceLast < minimumDaysBetweenAttempts { return false }
        } else if UserDefaults.standard.bool(forKey: hasRequestedReviewKey) {
            // Legacy install: asked once, no date recorded. Seed one so the
            // cooldown can start running instead of blocking forever.
            UserDefaults.standard.set(Date(), forKey: lastReviewRequestDateKey)
            return false
        }

        // Check launch count
        let launchCount = UserDefaults.standard.integer(forKey: launchCountKey)
        guard launchCount >= minimumLaunchCount else {
            #if DEBUG
            print("📊 AppStoreRating: Not enough launches (\(launchCount)/\(minimumLaunchCount))")
            #endif
            return false
        }

        // Check days since first launch
        guard let firstLaunchDate = UserDefaults.standard.object(forKey: firstLaunchDateKey) as? Date else {
            #if DEBUG
            print("📊 AppStoreRating: No first launch date found")
            #endif
            return false
        }

        let daysSinceFirstLaunch = Calendar.current.dateComponents([.day], from: firstLaunchDate, to: Date()).day ?? 0
        guard daysSinceFirstLaunch >= minimumDaysSinceFirstLaunch else {
            #if DEBUG
            print("📊 AppStoreRating: Not enough days since first launch (\(daysSinceFirstLaunch)/\(minimumDaysSinceFirstLaunch))")
            #endif
            return false
        }

        // Check significant action count
        let actionCount = UserDefaults.standard.integer(forKey: significantActionCountKey)
        guard actionCount >= minimumSignificantActions else {
            #if DEBUG
            print("📊 AppStoreRating: Not enough significant actions (\(actionCount)/\(minimumSignificantActions))")
            #endif
            return false
        }

        #if DEBUG
        print("✅ AppStoreRating: All conditions met - requesting review")
        #endif
        return true
    }

    #if os(iOS) && !targetEnvironment(appExtension)
    private func getWindowScene() -> UIWindowScene? {
        return UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive })
            as? UIWindowScene
    }
    #endif
}
