// DockPosition.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - DockPosition

/// The position of the Voxium dock overlay on screen.
enum DockPosition: String, Codable, CaseIterable, Sendable {
    case left
    case right
    case top
    case bottom
    case floating

    /// A human-readable display name.
    var displayName: String {
        switch self {
        case .left:     return "Left"
        case .right:    return "Right"
        case .top:      return "Top"
        case .bottom:   return "Bottom"
        case .floating: return "Floating"
        }
    }
}
