import SwiftUI

// Deprecated: Replaced by QuotaExhaustedOverlay
// This file is kept temporarily to satisfy Xcode pbxproj references
struct RewardedAdOverlay: View {
    @Binding var isPresented: Bool
    var onWatchAd: () -> Void
    var body: some View {
        EmptyView()
    }
}
