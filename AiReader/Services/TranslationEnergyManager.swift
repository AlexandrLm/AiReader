import Foundation
import Combine

/// Manages translation energy for free users with gamification
/// Pro users have unlimited energy
@MainActor
final class TranslationEnergyManager: ObservableObject {
    
    // MARK: - Published Properties
    
    /// Current energy level (0-100 for free users)
    @Published private(set) var currentEnergy: Double = 100
    
    /// Whether the user is currently out of energy
    @Published private(set) var isOutOfEnergy: Bool = false
    
    /// Time until next passive regeneration
    @Published private(set) var timeUntilNextRegen: TimeInterval = 0
    
    /// Whether daily bonus is available to claim
    @Published private(set) var isDailyBonusAvailable: Bool = false
    
    /// Current streak (consecutive days)
    @Published private(set) var currentStreak: Int = 0
    
    /// Total characters translated (for stats)
    @Published private(set) var totalCharsTranslated: Int = 0
    
    // MARK: - Energy Bank Properties
    
    /// Energy Bank balance - stores overflow energy from ads
    @Published private(set) var energyBank: Double = 0
    
    /// Current bank level based on accumulated energy
    @Published private(set) var bankLevel: BankLevel = .bronze
    
    /// Estimated money saved (based on typical translation costs)
    var estimatedMoneySaved: Double {
        // Average cost: $0.02 per 100 chars (based on typical API pricing)
        Double(totalCharsTranslated) / 100.0 * 0.02
    }
    
    /// Whether energy bar should be shown (hidden for Pro users)
    var shouldShowEnergyBar: Bool {
        !RevenueCatSubscriptionManager.shared.isPro
    }
    
    // MARK: - Configuration
    
    /// Energy granted per ad view
    static let energyPerAd: Double = 50
    
    /// Characters that can be translated per 1 energy unit
    static let charsPerEnergy: Double = 300
    
    /// Passive regeneration per hour
    static let passiveRegenRatePerHour: Double = 5
    
    /// Maximum energy from passive regeneration (increased from 30)
    static let passiveRegenMax: Double = 50
    
    /// Maximum energy level
    static let maxEnergy: Double = 100
    
    /// Minimum energy to start translation
    static let minEnergyToTranslate: Double = 1
    
    /// Daily bonus base amount
    static let dailyBonusBase: Double = 20
    
    /// Streak bonus per consecutive day (max 5 days = +25)
    static let streakBonusPerDay: Double = 5
    
    /// Maximum streak days for bonus calculation
    static let maxStreakDays: Int = 5
    
    // MARK: - Energy Bank Configuration
    
    /// Bank bonus per 100 energy accumulated (percentage)
    static let bankBonusPercentPerHundred: Double = 1.0
    
    /// Maximum bank bonus percentage
    static let maxBankBonusPercent: Double = 10.0
    
    // MARK: - Cache Keys
    
    private enum CacheKeys {
        static let currentEnergy = "TranslationEnergy_Current"
        static let lastRegenTime = "TranslationEnergy_LastRegenTime"
        static let totalAdsWatched = "TranslationEnergy_TotalAdsWatched"
        static let lastDailyBonusDate = "TranslationEnergy_LastDailyBonusDate"
        static let currentStreak = "TranslationEnergy_CurrentStreak"
        static let totalCharsTranslated = "TranslationEnergy_TotalChars"
        static let energyBank = "TranslationEnergy_Bank"
    }
    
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
        
        let energyNeeded = Double(charCount) / Self.charsPerEnergy
        
        // Auto-withdraw from bank if main energy is low
        if currentEnergy < Self.minEnergyToTranslate && energyBank > 0 {
            withdrawFromBank()
        }
        
        if currentEnergy < Self.minEnergyToTranslate {
            isOutOfEnergy = true
            return false
        }
        
        currentEnergy = max(0, currentEnergy - energyNeeded)
        
        // Auto-withdraw from bank when depleted
        if currentEnergy < Self.minEnergyToTranslate && energyBank > 0 {
            withdrawFromBank()
        }
        
        isOutOfEnergy = currentEnergy < Self.minEnergyToTranslate && energyBank <= 0
        saveEnergy()
        trackCharsTranslated(charCount)
        
        #if DEBUG
        print("[Energy] Consumed: -\(String(format: "%.1f", energyNeeded)) (remaining: \(String(format: "%.1f", currentEnergy)), bank: \(String(format: "%.0f", energyBank)))")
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
        return currentEnergy >= Self.minEnergyToTranslate
    }
    
    /// Reward energy after watching an ad
    /// - Returns: Total reward including bank bonus (energy to main + energy to bank)
    @discardableResult
    func rewardForAd() -> (toMain: Double, toBank: Double, bonus: Double) {
        let baseReward = Self.energyPerAd
        let bonus = calculateBankBonus()
        let totalReward = baseReward + bonus
        
        // Calculate how much goes to main vs bank
        let spaceInMain = Self.maxEnergy - currentEnergy
        let toMain = min(totalReward, spaceInMain)
        let toBank = totalReward - toMain
        
        // Apply rewards
        currentEnergy += toMain
        energyBank += toBank
        isOutOfEnergy = false
        
        // Update bank level
        updateBankLevel()
        
        // Save state
        saveEnergy()
        saveBankEnergy()
        incrementAdsWatched()
        
        #if DEBUG
        print("[Energy] Rewarded: +\(String(format: "%.1f", toMain)) to main, +\(String(format: "%.1f", toBank)) to bank (bonus: \(String(format: "%.1f", bonus)))")
        print("[Energy] Bank balance: \(String(format: "%.0f", energyBank)) (\(bankLevel.rawValue))")
        #endif
        
        return (toMain, toBank, bonus)
    }
    
    /// Calculate bank bonus based on current bank balance
    /// - Returns: Bonus energy (up to 10% of base reward)
    func calculateBankBonus() -> Double {
        let bonusPercent = min(
            Self.maxBankBonusPercent,
            (energyBank / 100.0) * Self.bankBonusPercentPerHundred
        )
        return Self.energyPerAd * bonusPercent / 100.0
    }
    
    /// Withdraw energy from bank to fill main energy
    /// - Returns: Amount withdrawn
    @discardableResult
    func withdrawFromBank() -> Double {
        guard energyBank > 0 else { return 0 }
        
        let needed = Self.maxEnergy - currentEnergy
        let withdrawal = min(needed, energyBank)
        
        energyBank -= withdrawal
        currentEnergy += withdrawal
        isOutOfEnergy = currentEnergy < Self.minEnergyToTranslate && energyBank <= 0
        
        updateBankLevel()
        saveEnergy()
        saveBankEnergy()
        
        #if DEBUG
        print("[EnergyBank] Withdrew \(String(format: "%.1f", withdrawal)) from bank (remaining: \(String(format: "%.0f", energyBank)))")
        #endif
        
        return withdrawal
    }
    
    /// Update bank level based on current balance
    private func updateBankLevel() {
        let newLevel: BankLevel
        switch energyBank {
        case 1000...:
            newLevel = .diamond
        case 500..<1000:
            newLevel = .gold
        case 100..<500:
            newLevel = .silver
        default:
            newLevel = .bronze
        }
        
        if newLevel != bankLevel {
            bankLevel = newLevel
            #if DEBUG
            print("[EnergyBank] Level up: \(newLevel.rawValue)!")
            #endif
        }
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
                currentStreak = min(currentStreak + 1, Self.maxStreakDays)
            } else if daysDiff > 1 {
                // Streak broken
                currentStreak = 1
            }
        } else {
            currentStreak = 1
        }
        
        // Calculate bonus
        let baseBonus = Self.dailyBonusBase
        let streakBonus = Double(min(currentStreak, Self.maxStreakDays)) * Self.streakBonusPerDay
        let totalBonus = baseBonus + streakBonus
        
        // Apply bonus
        let previousEnergy = currentEnergy
        currentEnergy = min(Self.maxEnergy, currentEnergy + totalBonus)
        isOutOfEnergy = false
        
        // Save state
        saveDailyBonusClaimed()
        saveStreak()
        saveEnergy()
        isDailyBonusAvailable = false
        
        let actualAdded = currentEnergy - previousEnergy
        
        #if DEBUG
        print("🎁 Daily bonus claimed: +\(baseBonus) base + \(streakBonus) streak = \(totalBonus) (actual: \(actualAdded))")
        print("🔥 Current streak: \(currentStreak) days")
        #endif
        
        return (baseBonus, min(streakBonus, actualAdded - baseBonus))
    }
    
    /// Get energy percentage (0.0 - 1.0)
    var energyPercentage: Double {
        if RevenueCatSubscriptionManager.shared.isPro {
            return 1.0
        }
        return currentEnergy / Self.maxEnergy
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
        UserDefaults.standard.integer(forKey: CacheKeys.totalAdsWatched)
    }
    
    /// Get formatted time until next regen
    var formattedTimeUntilRegen: String {
        formatTime(timeUntilNextRegen)
    }
    
    /// Reset energy to max (for testing)
    func resetEnergy() {
        currentEnergy = Self.maxEnergy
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
        
        let lastRegenTime = UserDefaults.standard.double(forKey: CacheKeys.lastRegenTime)
        guard lastRegenTime > 0 else {
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: CacheKeys.lastRegenTime)
            return
        }
        
        let now = Date().timeIntervalSince1970
        let hoursPassed = (now - lastRegenTime) / 3600
        
        if hoursPassed >= 1 {
            // Only regen if below passive max
            if currentEnergy < Self.passiveRegenMax {
                let regenAmount = min(
                    hoursPassed * Self.passiveRegenRatePerHour,
                    Self.passiveRegenMax - currentEnergy
                )
                
                if regenAmount > 0 {
                    currentEnergy = min(Self.passiveRegenMax, currentEnergy + regenAmount)
                    isOutOfEnergy = currentEnergy < Self.minEnergyToTranslate
                    saveEnergy()
                    
                    #if DEBUG
                    print("[Energy] Passive regen: +\(String(format: "%.1f", regenAmount)) after \(Int(hoursPassed))h")
                    #endif
                }
            }
            
            UserDefaults.standard.set(now, forKey: CacheKeys.lastRegenTime)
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
        let lastRegenTime = UserDefaults.standard.double(forKey: CacheKeys.lastRegenTime)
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
            print("🎁 Daily bonus available! Current streak: \(currentStreak)")
        }
        #endif
    }
    
    private func getLastDailyBonusDate() -> Date? {
        let timestamp = UserDefaults.standard.double(forKey: CacheKeys.lastDailyBonusDate)
        return timestamp > 0 ? Date(timeIntervalSince1970: timestamp) : nil
    }
    
    private func saveDailyBonusClaimed() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: CacheKeys.lastDailyBonusDate)
    }
    
    private func saveStreak() {
        UserDefaults.standard.set(currentStreak, forKey: CacheKeys.currentStreak)
    }
    
    // MARK: - Pro Status Observation
    
    private func observeProStatus() {
        RevenueCatSubscriptionManager.shared.$isProUser
            .sink { [weak self] isPro in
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
        UserDefaults.standard.set(totalCharsTranslated, forKey: CacheKeys.totalCharsTranslated)
    }
    
    private func loadStats() {
        totalCharsTranslated = UserDefaults.standard.integer(forKey: CacheKeys.totalCharsTranslated)
        currentStreak = UserDefaults.standard.integer(forKey: CacheKeys.currentStreak)
        
        // Load bank energy
        energyBank = UserDefaults.standard.double(forKey: CacheKeys.energyBank)
        updateBankLevel()
    }
    
    // MARK: - Persistence
    
    private func loadCachedEnergy() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: CacheKeys.currentEnergy) != nil {
            currentEnergy = defaults.double(forKey: CacheKeys.currentEnergy)
        } else {
            // First launch - start with full energy
            currentEnergy = Self.maxEnergy
        }
        isOutOfEnergy = currentEnergy < Self.minEnergyToTranslate && energyBank <= 0
    }
    
    private func saveEnergy() {
        UserDefaults.standard.set(currentEnergy, forKey: CacheKeys.currentEnergy)
    }
    
    private func incrementAdsWatched() {
        let current = UserDefaults.standard.integer(forKey: CacheKeys.totalAdsWatched)
        UserDefaults.standard.set(current + 1, forKey: CacheKeys.totalAdsWatched)
    }
    
    private func saveBankEnergy() {
        UserDefaults.standard.set(energyBank, forKey: CacheKeys.energyBank)
    }
    
    // MARK: - Helpers
    
    private func formatTime(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds) / 60
        let remainingSeconds = Int(seconds) % 60
        
        if minutes >= 60 {
            let hours = minutes / 60
            let remainingMinutes = minutes % 60
            return "\(hours)ч \(remainingMinutes)м"
        } else if minutes > 0 {
            return "\(minutes)м"
        } else {
            return "\(remainingSeconds)с"
        }
    }
}

// MARK: - Energy Color

enum EnergyColor {
    case critical  // Red - below 20%
    case warning   // Yellow - 20-50%
    case good      // Green - above 50%
    case pro       // Purple/Gold - Pro user
    
    var primary: String {
        switch self {
        case .critical: return "#FF4444"
        case .warning: return "#FFB800"
        case .good: return "#44DD44"
        case .pro: return "#9D4EDD"
        }
    }
    
    var secondary: String {
        switch self {
        case .critical: return "#CC0000"
        case .warning: return "#CC9500"
        case .good: return "#22AA22"
        case .pro: return "#7B2CBF"
        }
    }
}

// MARK: - Bank Level

/// Bank level based on accumulated energy
enum BankLevel: String {
    case bronze = "Бронза"
    case silver = "Серебро"
    case gold = "Золото"
    case diamond = "Бриллиант"
    
    /// Icon for the level
    var icon: String {
        switch self {
        case .bronze: return "🥉"
        case .silver: return "🥈"
        case .gold: return "🥇"
        case .diamond: return "💎"
        }
    }
    
    /// Primary color hex
    var primaryColor: String {
        switch self {
        case .bronze: return "#CD7F32"
        case .silver: return "#C0C0C0"
        case .gold: return "#FFD700"
        case .diamond: return "#B9F2FF"
        }
    }
    
    /// Secondary color hex
    var secondaryColor: String {
        switch self {
        case .bronze: return "#8B4513"
        case .silver: return "#808080"
        case .gold: return "#DAA520"
        case .diamond: return "#4169E1"
        }
    }
    
    /// Minimum energy required for this level
    var minEnergy: Double {
        switch self {
        case .bronze: return 0
        case .silver: return 100
        case .gold: return 500
        case .diamond: return 1000
        }
    }
}
