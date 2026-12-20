import AppKit
import SwiftUI

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }
    func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension Color {
    /// The app's coral, from the icon: used for highlights on Updates and Year in Review.
    static let brand = Color(red: 1, green: 0.353, blue: 0.322)
    /// The icon's deeper raspberry, for gradients with `brand`.
    static let brandDeep = Color(red: 0.91, green: 0.204, blue: 0.29)
}
