// IngotFilter.swift
// Voxium – Phase 3 Repository UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import SwiftData

// MARK: - IngotFilter

/// Multi-dimensional filter model for narrowing the displayed set of Ingots
/// in the Repository view. Supports text search, channel selection, date
/// ranges, tag matching, and boolean flags.
@Observable
final class IngotFilter {

    // MARK: – Filter Properties

    /// Free-text search applied against `rawText` and tag values.
    var searchText: String = ""

    /// Only show Ingots whose channel is in this set.
    /// An empty set means "show all channels" (no channel restriction).
    var selectedChannels: Set<IngestionChannel> = []

    /// Inclusive start date. `nil` means no lower bound.
    var dateRangeStart: Date? = nil

    /// Inclusive end date. `nil` means no upper bound.
    var dateRangeEnd: Date? = nil

    /// Only show Ingots that carry at least one of these tag keys.
    /// Empty means no tag restriction.
    var selectedTags: Set<String> = []

    /// When `true`, only show Ingots marked as favourites (tag key "favourite").
    var favoritesOnly: Bool = false

    /// When `true`, only show Ingots that have at least one Annotation.
    var hasAnnotations: Bool = false

    /// When `true`, only show Ingots referenced by at least one IngotString.
    var inString: Bool = false

    // MARK: – Computed State

    /// Whether any filter is currently active.
    var isActive: Bool {
        !searchText.isEmpty ||
        !selectedChannels.isEmpty ||
        dateRangeStart != nil ||
        dateRangeEnd != nil ||
        !selectedTags.isEmpty ||
        favoritesOnly ||
        hasAnnotations ||
        inString
    }

    /// The number of individual active filter dimensions.
    var activeFilterCount: Int {
        var count = 0
        if !searchText.isEmpty      { count += 1 }
        if !selectedChannels.isEmpty { count += 1 }
        if dateRangeStart != nil || dateRangeEnd != nil { count += 1 }
        if !selectedTags.isEmpty     { count += 1 }
        if favoritesOnly             { count += 1 }
        if hasAnnotations            { count += 1 }
        if inString                  { count += 1 }
        return count
    }

    // MARK: – In-Memory Match

    /// Tests whether a given Ingot passes all currently-active filters.
    /// Used for client-side filtering when `@Query` predicates are insufficient.
    func matches(_ ingot: Ingot) -> Bool {
        // Channel filter.
        if !selectedChannels.isEmpty {
            guard selectedChannels.contains(ingot.channel) else { return false }
        }

        // Free-text search.
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            let textMatch = ingot.rawText.lowercased().contains(query)
            let tagMatch = ingot.tags.contains { tag in
                tag.key.lowercased().contains(query) ||
                tag.value.lowercased().contains(query)
            }
            guard textMatch || tagMatch else { return false }
        }

        // Date range.
        if let start = dateRangeStart {
            guard ingot.createdAt >= start else { return false }
        }
        if let end = dateRangeEnd {
            guard ingot.createdAt <= end else { return false }
        }

        // Tag filter.
        if !selectedTags.isEmpty {
            let ingotTagKeys = Set(ingot.tags.map(\.key))
            guard !selectedTags.isDisjoint(with: ingotTagKeys) else { return false }
        }

        // Favourites.
        if favoritesOnly {
            guard ingot.tags.contains(where: { $0.key == "favourite" }) else { return false }
        }

        // Annotations.
        if hasAnnotations {
            guard !ingot.annotations.isEmpty else { return false }
        }

        // In-string filter is evaluated externally (requires IngotString access).
        // The caller must handle `inString` separately when needed.

        return true
    }

    // MARK: – SwiftData Predicate

    /// Produces a `Predicate<Ingot>` suitable for use with SwiftData `@Query`.
    ///
    /// - Note: SwiftData predicates have limited expressiveness compared to
    ///   in-memory matching. Complex filters (tag content, annotation count)
    ///   fall back to post-query `matches(_:)` filtering.
    func predicate() -> Predicate<Ingot> {
        let search = searchText.lowercased()
        let channelRaws = selectedChannels.map(\.rawValue)
        let hasChannelFilter = !channelRaws.isEmpty
        let hasSearch = !search.isEmpty
        let startDate = dateRangeStart
        let endDate = dateRangeEnd

        return #Predicate<Ingot> { ingot in
            // Channel filter.
            (!hasChannelFilter || channelRaws.contains(ingot.channelRawValue))
            &&
            // Free-text search (rawText only; tag search done post-query).
            (!hasSearch || ingot.rawText.localizedStandardContains(search))
            &&
            // Date range start.
            (startDate == nil || ingot.createdAt >= startDate!)
            &&
            // Date range end.
            (endDate == nil || ingot.createdAt <= endDate!)
        }
    }

    // MARK: – Reset

    /// Clears all filter criteria back to their defaults.
    func reset() {
        searchText = ""
        selectedChannels = []
        dateRangeStart = nil
        dateRangeEnd = nil
        selectedTags = []
        favoritesOnly = false
        hasAnnotations = false
        inString = false
    }
}

// MARK: - IngotSortOrder

/// Sort keys available in the repository list.
enum IngotSortOrder: String, CaseIterable, Sendable {
    case createdAt
    case modifiedAt
    case sortOrder

    var displayName: String {
        switch self {
        case .createdAt:  return "Date Created"
        case .modifiedAt: return "Date Modified"
        case .sortOrder:  return "Manual Order"
        }
    }

    /// Returns a `SortDescriptor<Ingot>` for the chosen key (descending by default).
    func descriptor(ascending: Bool = false) -> SortDescriptor<Ingot> {
        switch self {
        case .createdAt:  return SortDescriptor(\Ingot.createdAt, order: ascending ? .forward : .reverse)
        case .modifiedAt: return SortDescriptor(\Ingot.modifiedAt, order: ascending ? .forward : .reverse)
        case .sortOrder:  return SortDescriptor(\Ingot.sortOrder, order: ascending ? .forward : .reverse)
        }
    }
}
