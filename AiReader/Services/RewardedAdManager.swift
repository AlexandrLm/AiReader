import Foundation
import UIKit
import Combine
import YandexMobileAds
import os

/// Manages rewarded video ads via Yandex Mobile Ads SDK
/// Handles loading, showing, and rewarding users for watching ads
@MainActor
final class RewardedAdManager: NSObject, ObservableObject {
    
    // MARK: - Published Properties
    
    /// Whether an ad is currently loaded and ready to show
    @Published private(set) var isAdReady: Bool = false
    
    /// Whether an ad is currently loading
    @Published private(set) var isLoading: Bool = false
    
    /// Error message if ad failed to load
    @Published private(set) var errorMessage: String?
    
    /// Whether ad loading should be attempted (false for Pro users)
    var shouldLoadAds: Bool {
        !RevenueCatSubscriptionManager.shared.isPro
    }
    
    // MARK: - Configuration
    
    /// Ad Unit ID from Yandex Partner cabinet
    private static let adUnitId = "R-M-18467475-1"
    
    /// Maximum retry attempts for loading ads
    private static let maxRetries = 3
    
    /// Delay between retry attempts (seconds)
    private static let retryDelay: TimeInterval = 5.0
    
    // MARK: - Private Properties
    
    private var rewardedAdLoader: RewardedAdLoader?
    private var rewardedAd: RewardedAd?
    
    private var retryCount = 0
    private var onRewardCallback: ((Bool) -> Void)?
    private var didEarnReward = false
    private let energyManager: any TranslationEnergyManaging
    
    // MARK: - Singleton
    
    static let shared = RewardedAdManager()
    
    private override init() {
        self.energyManager = TranslationEnergyManager.shared
        super.init()
    }
    
    // MARK: - Public Methods
    
    /// Initialize the Yandex Ads SDK
    /// Call this once at app startup
    func configure() {
        guard shouldLoadAds else {
            #if DEBUG
            Log.info("[Ads] Ads disabled for Pro users")
            #endif
            return
        }
        
        // Initialize Yandex Ads SDK
        MobileAds.initializeSDK()
        
        #if DEBUG
        Log.info("[Ads] Yandex Ads SDK initialized")
        #endif
        
        // Preload first ad
        loadAd()
    }
    
    /// Load a rewarded ad
    func loadAd() {
        guard shouldLoadAds else { return }
        guard !isLoading else { return }
        
        isLoading = true
        errorMessage = nil
        
        #if DEBUG
        Log.info("[Ads] Loading rewarded ad...")
        #endif
        
        // Create loader if needed
        if rewardedAdLoader == nil {
            rewardedAdLoader = RewardedAdLoader()
            rewardedAdLoader?.delegate = self
        }
        
        // Create ad request configuration
        let configuration = AdRequestConfiguration(adUnitID: Self.adUnitId)
        rewardedAdLoader?.loadAd(with: configuration)
    }
    
    /// Show the rewarded ad
    /// - Parameters:
    ///   - viewController: The view controller to present the ad from
    ///   - completion: Called with `true` if user earned reward, `false` otherwise
    func showAd(from viewController: UIViewController, completion: @escaping (Bool) -> Void) {
        guard let rewardedAd = rewardedAd, isAdReady else {
            #if DEBUG
            Log.warning("[Ads] No ad ready to show")
            #endif
            completion(false)
            return
        }
        
        onRewardCallback = completion
        didEarnReward = false
        
        #if DEBUG
        Log.info("[Ads] Showing rewarded ad...")
        #endif
        
        rewardedAd.delegate = self
        rewardedAd.show(from: viewController)
    }
    
    /// Check if ad is ready and load if not
    func ensureAdReady() {
        if !isAdReady && !isLoading && shouldLoadAds {
            loadAd()
        }
    }
    
    // MARK: - Private Methods
    
    private func handleAdLoadSuccess(ad: RewardedAd) {
        self.rewardedAd = ad
        isLoading = false
        isAdReady = true
        retryCount = 0
        errorMessage = nil
        
        #if DEBUG
        Log.info("[Ads] Rewarded ad loaded successfully")
        #endif
    }
    
    private func handleAdLoadFailure(error: Error) {
        isLoading = false
        isAdReady = false
        errorMessage = error.localizedDescription
        
        #if DEBUG
        Log.error("[Ads] Failed to load ad: \(error.localizedDescription)")
        #endif
        
        // Retry with exponential backoff
        if retryCount < Self.maxRetries {
            retryCount += 1
            let delay = Self.retryDelay * Double(retryCount)
            
            #if DEBUG
            Log.info("[Ads] Retrying ad load in \(delay)s (attempt \(retryCount)/\(Self.maxRetries))")
            #endif
            
            Task {
                do {
                    try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                } catch {
                    Log.error("[Ads] Retry sleep interrupted: \(error.localizedDescription)")
                }
                loadAd()
            }
        }
    }
    
    private func handleAdClosed() {
        isAdReady = false
        rewardedAd = nil
        
        if didEarnReward {
            // Grant energy reward (now returns tuple with main, bank, and bonus)
            let reward = energyManager.rewardForAd()
            
            #if DEBUG
            Log.info("[Ads] User earned reward: +\(reward.toMain) to main, +\(reward.toBank) to bank (bonus: +\(reward.bonus))")
            #endif
        }
        
        onRewardCallback?(didEarnReward)
        onRewardCallback = nil
        didEarnReward = false
        
        // Preload next ad
        loadAd()
    }
}

// MARK: - RewardedAdLoaderDelegate

extension RewardedAdManager: RewardedAdLoaderDelegate {
    nonisolated func rewardedAdLoader(_ adLoader: RewardedAdLoader, didLoad rewardedAd: RewardedAd) {
        Task { @MainActor in
            handleAdLoadSuccess(ad: rewardedAd)
        }
    }
    
    nonisolated func rewardedAdLoader(_ adLoader: RewardedAdLoader, didFailToLoadWithError error: AdRequestError) {
        Task { @MainActor in
            handleAdLoadFailure(error: error.error)
        }
    }
}

// MARK: - RewardedAdDelegate

extension RewardedAdManager: RewardedAdDelegate {
    nonisolated func rewardedAd(_ rewardedAd: RewardedAd, didReward reward: Reward) {
        // User watched the full ad and earned reward
        Task { @MainActor in
            didEarnReward = true
            
            #if DEBUG
            Log.info("[Ads] User earned reward: \(reward.amount) \(reward.type)")
            #endif
        }
    }
    
    nonisolated func rewardedAdDidDismiss(_ rewardedAd: RewardedAd) {
        Task { @MainActor in
            handleAdClosed()
        }
    }
    
    nonisolated func rewardedAd(_ rewardedAd: RewardedAd, didFailToShowWithError error: Error) {
        Task { @MainActor in
            #if DEBUG
            Log.error("[Ads] Failed to show ad: \(error.localizedDescription)")
            #endif
            
            didEarnReward = false
            onRewardCallback?(false)
            onRewardCallback = nil
            
            // Reload ad
            loadAd()
        }
    }
    
    nonisolated func rewardedAdDidShow(_ rewardedAd: RewardedAd) {
        #if DEBUG
        Log.info("[Ads] Rewarded ad is now showing")
        #endif
    }
    
    nonisolated func rewardedAdDidClick(_ rewardedAd: RewardedAd) {
        #if DEBUG
        Log.info("[Ads] User clicked on ad")
        #endif
    }
    
    nonisolated func rewardedAd(_ rewardedAd: RewardedAd, willPresentScreen viewController: UIViewController?) {
        // Ad will present fullscreen
    }
}
