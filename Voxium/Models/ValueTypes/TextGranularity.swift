// TextGranularity.swift
// Voxium – Phase 2 Data Model
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - TextGranularity

/// Describes the granularity level of a parsed text span.
/// Ordered from finest (word) to coarsest (ingot).
enum TextGranularity: String, Codable, CaseIterable, Sendable {
    case word
    case clause
    case sentence
    case paragraph
    case bar
    case ingot
}

// MARK: - Comparable

extension TextGranularity: Comparable {

    /// Numeric rank for ordering. Lower values are finer grained.
    private var rank: Int {
        switch self {
        case .word:      return 0
        case .clause:    return 1
        case .sentence:  return 2
        case .paragraph: return 3
        case .bar:       return 4
        case .ingot:     return 5
        }
    }

    static func < (lhs: TextGranularity, rhs: TextGranularity) -> Bool {
        lhs.rank < rhs.rank
    }
}
