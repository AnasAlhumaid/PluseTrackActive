//
//  SportyTheme.swift
//  PulseTrack
//

import SwiftUI

enum SportyTheme {
    static let bgTop = Color(red: 0.06, green: 0.09, blue: 0.14)
    static let bgBottom = Color(red: 0.02, green: 0.04, blue: 0.07)
    static let neon = Color(red: 0.18, green: 1.0, blue: 0.62)
    static let neonDim = Color(red: 0.12, green: 0.72, blue: 0.48)
    static let orangeBurst = Color(red: 1.0, green: 0.45, blue: 0.12)
    static let ice = Color(red: 0.55, green: 0.82, blue: 1.0)
    static let cardStroke = Color.white.opacity(0.12)
    static let textSecondary = Color.white.opacity(0.62)

    static let backgroundGradient = LinearGradient(
        colors: [bgTop, bgBottom],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let accentGradient = LinearGradient(
        colors: [neon, ice.opacity(0.85)],
        startPoint: .leading,
        endPoint: .trailing
    )
}
