import Foundation
import Combine
import os

/// Manages translation energy for free users with gamification
/// Pro users have unlimited energy
@MainActor
@Observable
final class TranslationEnergyManager: TranslationEnergyManaging {
    
    // MARK: - Published Properties
    
    /// Current energy level (0-100 for free users)
    private(set) var currentEnergy: Double = 100
    
    /// Whether the user is currently out of energy
    private(set) var isOutOfEnergy: Bool = false
    
    /// Time until next passive regeneration
    private(set) var timeUntilNextRegen: TimeInterval = 0
    
    /// Whether daily bonus is available to claim
    private(set) var isDailyBonusAvailable: Bool = false
    
    /// Current streak (consecutive days)
    private(set) var currentStreak: Int = 0
    
    /// Total characters translated (for stats)
    private(set) var totalCharsTranslated: Int = 0
    
    // MARK: - Stats Properties
    
    /// Estimated money saved (based on typical translation costs)
    var estimatedMoneySaved: Double {
        // Average cost: $0.02 per 100 chars (based on typical API pricing)
        Double(totalCharsTranslated) / 100.0 * 0.02
    }
    
    /// Whether energy bar should be shown (hidden for Pro users)
    var shouldShowEnergyBar: Bool {
        !RevenueCatSubscriptionManager.shared.isPro
    }
    
    
    // MARK: - Cache Keys
    
    // Extracted to UserSettingsService

    
    // MARK: - Private Properties
    
    private var regenTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Singleton
    
    static let shared = TranslationEnergyManager()
    
    private init() {
        loadCachedEnergy()
        loadStats()
        applyPassiveRegeneration()
        checkDailyBonus()
        startRegenTimer()
        observeProStatus()
    }
    
    // MARK: - Public Methods
    
    /// Consume energy for translation
    /// - Parameter charCount: Number of characters translated
    /// - Returns: True if translation can proceed, false if out of energy
    func consumeEnergy(charCount: Int) -> Bool {
        // Pro users have unlimited energy
        if RevenueCatSubscriptionManager.shared.isPro {
            trackCharsTranslated(charCount)
            return true
        }
        
        let energyNeeded = Double(charCount) / AppConfiguration.Ads.charsPerEnergy
        
        if currentEnergy < AppConfiguration.Ads.minEnergyToTranslate {
            isOutOfEnergy = true
            return false
        }
        
        currentEnergy = max(0, currentEnergy - energyNeeded)
        
        isOutOfEnergy = currentEnergy < AppConfiguration.Ads.minEnergyToTranslate
        saveEnergy()
        trackCharsTranslated(charCount)
        
        #if DEBUG
        Log.info("[Energy] Consumed: -\\(String(format: \"%.1f\", energyNeeded)) (remaining: \\(String(format: \"%.1f\", currentEnergy)))", category: Log.translation)
        #endif
        
        return true
    }
    
    /// Check if user can translate given character count
    /// - Parameter charCount: Number of characters to translate
    /// - Returns: True if enough energy available
    func canTranslate(charCount: Int) -> Bool {
        if RevenueCatSubscriptionManager.shared.isPro {
            return true
        }
        return currentEnergy >= AppConfiguration.Ads.minEnergyToTranslate
    }
    
    /// Reward energy after watching an ad
    @discardableResult
    func rewardForAd() -> Double {
        let reward = AppConfiguration.Ads.energyPerAd
        
        // Apply rewards indefinitely
        currentEnergy += reward
        isOutOfEnergy = false
        
        // Save state
        saveEnergy()
        incrementAdsWatched()
        
        #if DEBUG
        Log.info("[Energy] Rewarded: +\\(String(format: \"%.1f\", reward)) to main (total: \\(String(format: \"%.1f\", currentEnergy)))", category: Log.translation)
        #endif
        
        return reward
    }
    
    /// Claim daily bonus if available
    /// - Returns: Tuple of (base bonus, streak bonus) or nil if not available
    func claimDailyBonus() -> (base: Double, streakBonus: Double)? {
        guard isDailyBonusAvailable else { return nil }
        
        // Update streak
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        
        if let lastDate = getLastDailyBonusDate() {
            let lastDay = calendar.startOfDay(for: lastDate)
            let daysDiff = calendar.dateComponents([.day], from: lastDay, to: today).day ?? 0
            
            if daysDiff == 1 {
                // Consecutive day - increase streak
                currentStreak = min(currentStreak + 1, AppConfiguration.Ads.maxStreakDays)
            } else if daysDiff > 1 {
                // Streak broken
                currentStreak = 1
            }
        } else {
            currentStreak = 1
        }
        
        // Calculate bonus
        let baseBonus = AppConfiguration.Ads.dailyBonusBase
        let streakBonus = Double(min(currentStreak, AppConfiguration.Ads.maxStreakDays)) * AppConfiguration.Ads.streakBonusPerDay
        let totalBonus = baseBonus + streakBonus
        
        // Apply bonus indefinitely
        let previousEnergy = currentEnergy
        currentEnergy += totalBonus
        isOutOfEnergy = false
        
        // Save state
        saveDailyBonusClaimed()
        saveStreak()
        saveEnergy()
        isDailyBonusAvailable = false
        
        let actualAdded = currentEnergy - previousEnergy
        
        #if DEBUG
        Log.info("🎁 Daily bonus claimed: +\\(baseBonus) base + \\(streakBonus) streak = \\(totalBonus) (actual: \\(actualAdded))", category: Log.translation)
        Log.info("🔥 Current streak: \\(currentStreak) days", category: Log.translation)
        #endif
        
        return (baseBonus, min(streakBonus, actualAdded - baseBonus))
    }
    
    /// Get energy percentage (0.0 - 1.0) for primary UI (caps at 1.0)
    var energyPercentage: Double {
        if RevenueCatSubscriptionManager.shared.isPro {
            return 1.0
        }
        return min(1.0, currentEnergy / AppConfiguration.Ads.maxEnergy)
    }
    
    /// Get overcharge percentage for values > 100
    var overchargePercentage: Double {
        if RevenueCatSubscriptionManager.shared.isPro || currentEnergy <= AppConfiguration.Ads.maxEnergy {
            return 0.0
        }
        // Allows values like 150 to be 50% overcharged, 250 to be 50% (third ring)
        return (currentEnergy.truncatingRemainder(dividingBy: AppConfiguration.Ads.maxEnergy)) / AppConfiguration.Ads.maxEnergy
    }
    
    /// Get energy color based on level
    var energyColor: EnergyColor {
        if RevenueCatSubscriptionManager.shared.isPro {
            return .pro
        }
        
        switch energyPercentage {
        case 0..<0.2:
            return .critical
        case 0.2..<0.5:
            return .warning
        default:
            return .good
        }
    }
    
    /// Total ads watched by user
    var totalAdsWatched: Int {
        UserSettingsService.shared.totalAdsWatched
    }
    
    /// Get formatted time until next regen
    var formattedTimeUntilRegen: String {
        formatTime(timeUntilNextRegen)
    }
    
    /// Reset energy to max (for testing)
    func resetEnergy() {
        currentEnergy = AppConfiguration.Ads.maxEnergy
        isOutOfEnergy = false
        saveEnergy()
    }
    
    /// Force check daily bonus (useful after app comes to foreground)
    func recheckDailyBonus() {
        checkDailyBonus()
    }
    
    // MARK: - Passive Regeneration
    
    private func applyPassiveRegeneration() {
        guard !RevenueCatSubscriptionManager.shared.isPro else { return }
        
        let lastRegenTime = UserSettingsService.shared.lastRegenTime
        guard lastRegenTime > 0 else {
            UserSettingsService.shared.lastRegenTime = Date().timeIntervalSince1970
            return
        }
        
        let now = Date().timeIntervalSince1970
        let hoursPassed = (now - lastRegenTime) / 3600
        
        if hoursPassed >= 1 {
            // Only regen if below passive max
            if currentEnergy < AppConfiguration.Ads.passiveRegenMax {
                let regenAmount = min(
                    hoursPassed * AppConfiguration.Ads.passiveRegenRatePerHour,
                    AppConfiguration.Ads.passiveRegenMax - currentEnergy
                )
                
                if regenAmount > 0 {
                    currentEnergy = min(AppConfiguration.Ads.passiveRegenMax, currentEnergy + regenAmount)
                    isOutOfEnergy = currentEnergy < AppConfiguration.Ads.minEnergyToTranslate
                    saveEnergy()
                    
                    #if DEBUG
                    Log.info("[Energy] Passive regen: +\\(String(format: \"%.1f\", regenAmount)) after \\(Int(hoursPassed))h", category: Log.translation)
                    #endif
                }
            }
            UserSettingsService.shared.lastRegenTime = now
        }
        
        updateTimeUntilNextRegen()
    }
    
    private func startRegenTimer() {
        regenTimer?.invalidate()
        regenTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.applyPassiveRegeneration()
                self?.checkDailyBonus()
            }
        }
    }
    
    private func updateTimeUntilNextRegen() {
        let lastRegenTime = UserSettingsService.shared.lastRegenTime
        let nextRegenTime = lastRegenTime + 3600 // 1 hour
        let now = Date().timeIntervalSince1970
        timeUntilNextRegen = max(0, nextRegenTime - now)
    }
    
    // MARK: - Daily Bonus
    
    private func checkDailyBonus() {
        guard !RevenueCatSubscriptionManager.shared.isPro else {
            isDailyBonusAvailable = false
            return
        }
        
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        
        if let lastBonusDate = getLastDailyBonusDate() {
            let lastDay = calendar.startOfDay(for: lastBonusDate)
            isDailyBonusAvailable = !calendar.isDate(lastDay, inSameDayAs: today)
            
            // Check if streak should be broken
            let daysDiff = calendar.dateComponents([.day], from: lastDay, to: today).day ?? 0
            if daysDiff > 1 {
                // Streak will reset when claiming next bonus
            }
        } else {
            isDailyBonusAvailable = true
        }
        
        #if DEBUG
        if isDailyBonusAvailable {
            Log.info("🎁 Daily bonus available! Current streak: \\(currentStreak)", category: Log.translation)
        }
        #endif
    }
    
    private func getLastDailyBonusDate() -> Date? {
        let timestamp = UserSettingsService.shared.lastDailyBonusDate
        return timestamp > 0 ? Date(timeIntervalSince1970: timestamp) : nil
    }
    
    private func saveDailyBonusClaimed() {
        UserSettingsService.shared.lastDailyBonusDate = Date().timeIntervalSince1970
    }
    
    private func saveStreak() {
        UserSettingsService.shared.currentStreak = currentStreak
    }
    
    // MARK: - Pro Status Observation
    
    private func observeProStatus() {
        NotificationCenter.default.publisher(for: RevenueCatSubscriptionManager.proStatusDidChange)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                let isPro = RevenueCatSubscriptionManager.shared.isProUser
                if isPro {
                    // Pro users always have full energy conceptually
                    self?.isOutOfEnergy = false
                    self?.isDailyBonusAvailable = false
                } else {
                    self?.checkDailyBonus()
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
        currentStreak = UserSettingsService.shared.currentStreak
    }
    
    // MARK: - Persistence
    
    private func loadCachedEnergy() {
        if let current = UserSettingsService.shared.currentEnergy {
            currentEnergy = current
        } else {
            // First launch - start with full energy
            currentEnergy = AppConfiguration.Ads.maxEnergy
        }
        isOutOfEnergy = currentEnergy < AppConfiguration.Ads.minEnergyToTranslate
    }
    
    private func saveEnergy() {
        UserSettingsService.shared.currentEnergy = currentEnergy
    }
    
    private func incrementAdsWatched() {
        UserSettingsService.shared.totalAdsWatched += 1
    }
    
    // MARK: - Helpers
    
    private func formatTime(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        let remainingSeconds = Int(seconds) % 60
        
        if minutes >= 60 {
            let hours = minutes / 60
            let remainingMinutes = minutes % 60
            return "\\(hours)ч \\(remainingMinutes)м"
        } else if minutes > 0 {
            return "\\(minutes)м"
        } else {
            return "\\(remainingSeconds)с"
        }
    }
}

// MARK: - Energy Color

enum EnergyColor {
    case critical  // Red - below 20%
    case warning   // Yellow - 20-50%
    case good      // Green - above 50%
    case pro       // Purple/Gold - Pro user
}
