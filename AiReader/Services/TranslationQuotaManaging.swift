import Foundation
import Combine

@MainActor
protocol TranslationQuotaManaging: AnyObject {
    var availableQuotaChars: Int { get }
    var isOutOfQuota: Bool { get }
    var totalCharsTranslated: Int { get }
    var estimatedMoneySaved: Double { get }
    var totalAdsWatched: Int { get }
    
    func consumeQuota(charCount: Int) -> Bool
    func canTranslate(charCount: Int) -> Bool
    
    @discardableResult
    func rewardForAd() -> Int
    
    func resetQuotaIfNeeded()
}
