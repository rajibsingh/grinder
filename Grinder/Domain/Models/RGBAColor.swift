import AppKit
import SwiftUI

/// Codable sRGB color representation for storing custom Focus, Rest, and Pause colors in UserDefaults.
struct RGBAColor: Codable, Equatable, Hashable, Sendable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    static let defaultFocusBlue = RGBAColor(red: 0.0, green: 0.478, blue: 1.0, alpha: 1.0)
    static let defaultRestGreen = RGBAColor(red: 0.204, green: 0.780, blue: 0.349, alpha: 1.0)
    static let defaultPauseAmber = RGBAColor(red: 0.850, green: 0.635, blue: 0.235, alpha: 1.0)

    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(color: Color) {
        let nsColor = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.systemBlue
        self.red = Double(nsColor.redComponent)
        self.green = Double(nsColor.greenComponent)
        self.blue = Double(nsColor.blueComponent)
        self.alpha = Double(nsColor.alphaComponent)
    }
}
