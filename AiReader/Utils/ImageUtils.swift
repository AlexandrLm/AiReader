import UIKit
import SwiftUI

extension UIImage {
    /// Calculates the average color of the image by downscaling it to 1x1.
    func averageColor() -> Color? {
        let size = CGSize(width: 1, height: 1)
        
        UIGraphicsBeginImageContextWithOptions(size, false, 0)
        defer { UIGraphicsEndImageContext() }
        
        draw(in: CGRect(origin: .zero, size: size))
        
        guard let context = UIGraphicsGetCurrentContext(),
              let data = context.data else { return nil }
        
        let pixelBuffer = data.bindMemory(to: UInt8.self, capacity: 4)
        
        let red = CGFloat(pixelBuffer[0]) / 255.0
        let green = CGFloat(pixelBuffer[1]) / 255.0
        let blue = CGFloat(pixelBuffer[2]) / 255.0
        let alpha = CGFloat(pixelBuffer[3]) / 255.0
        
        return Color(uiColor: UIColor(red: red, green: green, blue: blue, alpha: alpha))
    }
}
