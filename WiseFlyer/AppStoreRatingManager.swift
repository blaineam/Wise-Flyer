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

        print("📊 AppStoreRating: Launch count: \(currentCount + 1)")
    }

    /// Call this method when the user completes a significant action
    /// (e.g., completes a sync, creates a remote, successfully transfers files)
    public func incrementSignificantActionCount() {
        let currentCount = UserDefaults.standard.integer(forKey: significantActionCountKey)
        UserDefaults.standard.set(currentCount + 1, forKey: significantActionCountKey)

        print("📊 AppStoreRating: Significant action count: \(currentCount + 1)")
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
        if #available(iOS 13.0, *) {
            Task { @MainActor in
                if #available(iOS 18.0, *) {
                    // Use new AppStore API for iOS 18+
                    if let windowScene = getWindowScene() {
                        AppStore.requestReview(in: windowScene)
                        print("⭐️ AppStoreRating: Review requested (iOS 18+ AppStore API)")
                    }
                } else if #available(iOS 14.0, *), let windowScene = getWindowScene() {
                    // Use SKStoreReviewController for iOS 14-17
                    SKStoreReviewController.requestReview(in: windowScene)
                    print("⭐️ AppStoreRating: Review requested (iOS 14-17)")
                } else {
                    // Fallback for iOS 13.x (no window scene)
                    SKStoreReviewController.requestReview()
                    print("⭐️ AppStoreRating: Review requested (iOS 13.x)")
                }
            }
        } else if #available(iOS 10.3, *) {
            // For iOS 10.3-12.x, call directly on main thread
            DispatchQueue.main.async {
                SKStoreReviewController.requestReview()
                print("⭐️ AppStoreRating: Review requested (iOS 10.3-12.x)")
            }
        }
        #elseif os(macOS)
        if #available(macOS 15.0, *) {
            Task { @MainActor in
                // Use new AppStore API for macOS 15+
                // On macOS, we need to get the current window's content view controller
                if let window = NSApplication.shared.keyWindow,
                   let viewController = window.contentViewController {
                    AppStore.requestReview(in: viewController)
                    print("⭐️ AppStoreRating: Review requested (macOS 15+ AppStore API)")
                } else {
                    // Fallback if no view controller is available
                    SKStoreReviewController.requestReview()
                    print("⭐️ AppStoreRating: Review requested (macOS 15+ fallback)")
                }
            }
        } else {
            // Fallback for macOS 14 and earlier
            DispatchQueue.main.async {
                SKStoreReviewController.requestReview()
                print("⭐️ AppStoreRating: Review requested (macOS 14 and earlier)")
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

        print("🔄 AppStoreRating: Reset for testing")
    }

    // MARK: - Private Methods

    private func shouldRequestReview() -> Bool {
        // Check if we've already requested a review (following Apple's guideline to only ask once)
        if UserDefaults.standard.bool(forKey: hasRequestedReviewKey) {
            print("📊 AppStoreRating: Already requested review - skipping")
            return false
        }

        // Check launch count
        let launchCount = UserDefaults.standard.integer(forKey: launchCountKey)
        guard launchCount >= minimumLaunchCount else {
            print("📊 AppStoreRating: Not enough launches (\(launchCount)/\(minimumLaunchCount))")
            return false
        }

        // Check days since first launch
        guard let firstLaunchDate = UserDefaults.standard.object(forKey: firstLaunchDateKey) as? Date else {
            print("📊 AppStoreRating: No first launch date found")
            return false
        }

        let daysSinceFirstLaunch = Calendar.current.dateComponents([.day], from: firstLaunchDate, to: Date()).day ?? 0
        guard daysSinceFirstLaunch >= minimumDaysSinceFirstLaunch else {
            print("📊 AppStoreRating: Not enough days since first launch (\(daysSinceFirstLaunch)/\(minimumDaysSinceFirstLaunch))")
            return false
        }

        // Check significant action count
        let actionCount = UserDefaults.standard.integer(forKey: significantActionCountKey)
        guard actionCount >= minimumSignificantActions else {
            print("📊 AppStoreRating: Not enough significant actions (\(actionCount)/\(minimumSignificantActions))")
            return false
        }

        print("✅ AppStoreRating: All conditions met - requesting review")
        return true
    }

    #if os(iOS) && !targetEnvironment(appExtension)
    @available(iOS 13.0, *)
    private func getWindowScene() -> UIWindowScene? {
        return UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive })
            as? UIWindowScene
    }
    #endif
}
