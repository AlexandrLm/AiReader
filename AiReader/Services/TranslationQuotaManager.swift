import Foundation
import Combine
import os
import UIKit

/// Manages AI character quota for free users.
/// Pro users have unlimited quota.
@MainActor
@Observable
final class TranslationQuotaManager: TranslationQuotaManaging {
    
    // MARK: - Published Properties
    
    private(set) var availableQuotaChars: Int = AppConfiguration.Ads.dailyFreeQuotaChars
    private(set) var isOutOfQuota: Bool = false
    private(set) var totalCharsTranslated: Int = 0
    
    // MARK: - Stats Properties
    
    var estimatedMoneySaved: Double {
        Double(totalCharsTranslated) / 100.0 * 0.02
    }
    
    var totalAdsWatched: Int {
        UserSettingsService.shared.totalAdsWatched
    }
    
    // MARK: - Private Properties
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Singleton
    
    static let shared = TranslationQuotaManager()
    
    private init() {
        loadCachedQuota()
        loadStats()
        resetQuotaIfNeeded()
        observeProStatus()
        
        // Setup App state observers to reset quota if needed on foreground
        NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.resetQuotaIfNeeded()
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Public Methods
    
    func consumeQuota(charCount: Int) -> Bool {
        if RevenueCatSubscriptionManager.shared.isPro {
            trackCharsTranslated(charCount)
            return true
        }
        
        if availableQuotaChars <= 0 {
            isOutOfQuota = true
            return false
        }
        
        availableQuotaChars = max(0, availableQuotaChars - charCount)
        isOutOfQuota = availableQuotaChars <= 0
        saveQuota()
        trackCharsTranslated(charCount)
        
        #if DEBUG
        Log.info("[Quota] Consumed: -\\(charCount) (remaining: \\(availableQuotaChars))", category: Log.translation)
        #endif
        
        return true
    }
    
    func canTranslate(charCount: Int) -> Bool {
        if RevenueCatSubscriptionManager.shared.isPro {
            return true
        }
        return availableQuotaChars > 0
    }
    
    @discardableResult
    func rewardForAd() -> Int {
        let reward = AppConfiguration.Ads.adRewardQuotaChars
        
        availableQuotaChars += reward
        isOutOfQuota = false
        
        saveQuota()
        incrementAdsWatched()
        
        #if DEBUG
        Log.info("[Quota] Rewarded: +\\(reward) (total: \\(availableQuotaChars))", category: Log.translation)
        #endif
        
        return reward
    }
    
    func resetQuotaIfNeeded() {
        guard !RevenueCatSubscriptionManager.shared.isPro else { return }
        
        let lastReset = UserSettingsService.shared.lastQuotaResetDate
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        
        if lastReset == 0 || !calendar.isDate(Date(timeIntervalSince1970: lastReset), inSameDayAs: today) {
            // New day, reset quota
            availableQuotaChars = AppConfiguration.Ads.dailyFreeQuotaChars
            isOutOfQuota = false
            UserSettingsService.shared.lastQuotaResetDate = today.timeIntervalSince1970
            saveQuota()
            
            #if DEBUG
            Log.info("[Quota] Daily quota reset to \\(AppConfiguration.Ads.dailyFreeQuotaChars)", category: Log.translation)
            #endif
        }
    }
    
    // MARK: - Pro Status Observation
    
    private func observeProStatus() {
        NotificationCenter.default.publisher(for: RevenueCatSubscriptionManager.proStatusDidChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                let isPro = RevenueCatSubscriptionManager.shared.isProUser
                if isPro {
                    self?.isOutOfQuota = false
                } else {
                    self?.resetQuotaIfNeeded()
                }
            }
            .store(in: &cancellables)
    }
    
    // MARK: - Stats Tracking
    
    private func trackCharsTranslated(_ count: Int) {
        totalCharsTranslated += count
        UserSettingsService.shared.totalCharsTranslated = totalCharsTranslated
    }
    
    private func loadStats() {
        totalCharsTranslated = UserSettingsService.shared.totalCharsTranslated
    }
    
    // MARK: - Persistence
    
    private func loadCachedQuota() {
        if let current = UserSettingsService.shared.availableQuotaChars {
            availableQuotaChars = current
        } else {
            availableQuotaChars = AppConfiguration.Ads.dailyFreeQuotaChars
        }
        isOutOfQuota = availableQuotaChars <= 0
    }
    
    private func saveQuota() {
        UserSettingsService.shared.availableQuotaChars = availableQuotaChars
    }
    
    private func incrementAdsWatched() {
        UserSettingsService.shared.totalAdsWatched += 1
    }
}
