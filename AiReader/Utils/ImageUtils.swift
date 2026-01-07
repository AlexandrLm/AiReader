//
//  ImageUtils.swift
//  AiReader
//
//  Created by AI Assistant on 2026/01/07.
//

import UIKit
import SwiftUI

extension UIImage {
    /// Вычисляет средний цвет изображения
    func averageColor() -> Color? {
        // Уменьшаем изображение до 1 пикселя для получения среднего цвета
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
