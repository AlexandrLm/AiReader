import Foundation
import Combine

@MainActor
protocol TranslationEnergyManaging: ObservableObject {
    var currentEnergy: Double { get }
    var isOutOfEnergy: Bool { get }
    var timeUntilNextRegen: TimeInterval { get }
    var isDailyBonusAvailable: Bool { get }
    var currentStreak: Int { get }
    var totalCharsTranslated: Int { get }
    
    var estimatedMoneySaved: Double { get }
    var shouldShowEnergyBar: Bool { get }
    var energyPercentage: Double { get }
    var overchargePercentage: Double { get }
    var energyColor: EnergyColor { get }
    var totalAdsWatched: Int { get }
    var formattedTimeUntilRegen: String { get }
    
    func consumeEnergy(charCount: Int) -> Bool
    func canTranslate(charCount: Int) -> Bool
    
    @discardableResult
    func rewardForAd() -> Double
    
    func claimDailyBonus() -> (base: Double, streakBonus: Double)?
    func resetEnergy()
    func recheckDailyBonus()
}
