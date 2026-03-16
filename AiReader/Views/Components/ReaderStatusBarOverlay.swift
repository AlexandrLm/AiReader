import SwiftUI
import Combine

struct ReaderStatusBarOverlay: View {
    let progress: Double
    let theme: ReaderTheme
    let isPagedMode: Bool
    let currentPageIndex: Int
    let totalPages: Int
    
    @State private var batteryLevel: Float = UIDevice.current.batteryLevel
    @State private var batteryState: UIDevice.BatteryState = UIDevice.current.batteryState
    @State private var currentTime = Date()
    
    private let timer = Timer.publish(every: 10, on: .main, in: .common).autoconnect()
    
    var body: some View {
        GeometryReader { outerGeo in
            VStack {
                Spacer()
                
                VStack(spacing: 4) {
                    // Existing Progress Bar
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(theme.textColor.opacity(0.08))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [theme.tintColor.opacity(0.8), theme.tintColor],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: geo.size.width * max(0, min(1, progress)))
                                .animation(.easeOut(duration: 0.3), value: progress)
                        }
                    }
                    .frame(height: 3)
                    .padding(.horizontal, ReaderTheme.horizontalPadding)
                    
                    HStack {
                        // Time
                        Text(timeString)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                        
                        Spacer()
                        
                        // Progress
                        Text(progressString)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        
                        Spacer()
                        
                        // Battery
                        HStack(spacing: 3) {
                            Image(systemName: batteryIcon)
                                .font(.system(size: 11))
                            Text(batteryText)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                        }
                    }
                    .foregroundColor(theme.textColor.opacity(0.5))
                    .padding(.horizontal, ReaderTheme.horizontalPadding)
                }
                .padding(.bottom, outerGeo.safeAreaInsets.bottom > 0 ? 17 : 5)
                .opacity(0.8)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .onAppear {
            UIDevice.current.isBatteryMonitoringEnabled = true
            updateBattery()
        }
        .onReceive(timer) { _ in
            currentTime = Date()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
            updateBattery()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)) { _ in
            updateBattery()
        }
    }
    
    private var timeString: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: currentTime)
    }
    
    private var progressString: String {
        if isPagedMode && totalPages > 0 {
            return "\(currentPageIndex + 1)/\(totalPages)"
        } else {
            return "\(Int(progress * 100))%"
        }
    }
    
    private var batteryText: String {
        batteryLevel >= 0 ? String(format: "%.0f%%", batteryLevel * 100) : "---%"
    }
    
    private var batteryIcon: String {
        if batteryState == .charging || batteryState == .full {
            return "battery.100.bolt"
        }
        if batteryLevel < 0.2 {
            return "battery.25"
        } else if batteryLevel < 0.5 {
            return "battery.50"
        } else if batteryLevel < 0.75 {
            return "battery.75"
        } else {
            return "battery.100"
        }
    }
    
    private func updateBattery() {
        batteryLevel = UIDevice.current.batteryLevel
        batteryState = UIDevice.current.batteryState
    }
}
