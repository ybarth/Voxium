// RepositoryView.swift
// Voxium – Phase 3 Repository UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI
import SwiftData

// MARK: - RepositoryView

/// Main SwiftUI view for browsing and managing Ingots.
///
/// Uses a three-column `NavigationSplitView`:
///   - **Sidebar**: channel switcher, search/filter bar, ingot list
///   - **Detail**: full `IngotDetailView` for the selected ingot
///
/// Filtering is driven by the shared `IngotFilter` model, and sort order
/// can be toggled between createdAt, modifiedAt, and manual sortOrder.
struct RepositoryView: View {

    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appState: AppState

    // MARK: – Query & State

    @Query(sort: \Ingot.modifiedAt, order: .reverse)
    private var allIngots: [Ingot]

    @State private var filter = IngotFilter()
    @State private var selectedIngotID: UUID? = nil
    @State private var sortOrder: IngotSortOrder = .modifiedAt
    @State private var sortAscending: Bool = false

    var body: some View {
        NavigationSplitView {
            sidebarContent
                .navigationSplitViewColumnWidth(min: 260, ideal: 320, max: 420)
        } detail: {
            detailContent
        }
        .background(ForgeTheme.forgeBlack)
    }

    // MARK: – Sidebar

    @ViewBuilder
    private var sidebarContent: some View {
        VStack(spacing: 0) {
            // Channel switcher.
            ChannelSwitcher(selectedChannels: $filter.selectedChannels)
                .padding(.vertical, 8)

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.2))

            // Search and filter bar.
            SearchFilterBar(filter: filter)

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.2))

            // Sort control.
            sortBar

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.2))

            // Ingot list.
            if filteredIngots.isEmpty {
                emptyStateView
            } else {
                ingotList
            }
        }
        .background(ForgeTheme.forgeBlack)
    }

    // MARK: – Sort Bar

    @ViewBuilder
    private var sortBar: some View {
        HStack(spacing: 8) {
            Text("Sort:")
                .font(ForgeTheme.captionFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)

            Picker("", selection: $sortOrder) {
                ForEach(IngotSortOrder.allCases, id: \.self) { order in
                    Text(order.displayName).tag(order)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 200)

            Button {
                sortAscending.toggle()
            } label: {
                Image(systemName: sortAscending ? "arrow.up" : "arrow.down")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(ForgeTheme.cooledSteel)
            }
            .buttonStyle(.plain)
            .help(sortAscending ? "Ascending" : "Descending")

            Spacer()

            Text("\(filteredIngots.count) ingots")
                .font(ForgeTheme.monoFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    // MARK: – Ingot List

    @ViewBuilder
    private var ingotList: some View {
        List(selection: $selectedIngotID) {
            ForEach(filteredIngots, id: \.id) { ingot in
                IngotRowView(ingot: ingot) {
                    toggleFavourite(ingot)
                }
                .tag(ingot.id)
                .listRowBackground(
                    selectedIngotID == ingot.id
                        ? ForgeTheme.anvilGray.opacity(0.6)
                        : Color.clear
                )
            }
            .onMove { from, to in
                reorderIngots(from: from, to: to)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .onKeyPress(.upArrow) {
            navigateList(direction: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            navigateList(direction: 1)
            return .handled
        }
    }

    // MARK: – Empty State

    @ViewBuilder
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "tray")
                .font(.system(size: 40))
                .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.3))

            if filter.isActive {
                Text("No ingots match the current filters")
                    .font(ForgeTheme.bodyFont(size: 14))
                    .foregroundStyle(ForgeTheme.cooledSteel)
                Button("Clear Filters") {
                    filter.reset()
                }
                .buttonStyle(.forgeButton(isPrimary: false))
            } else {
                Text("No ingots yet")
                    .font(ForgeTheme.bodyFont(size: 14))
                    .foregroundStyle(ForgeTheme.cooledSteel)
                Text("Capture text from the clipboard, dictation, or import a document to get started.")
                    .font(ForgeTheme.captionFont(size: 12))
                    .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: – Detail

    @ViewBuilder
    private var detailContent: some View {
        if let selectedID = selectedIngotID,
           let ingot = allIngots.first(where: { $0.id == selectedID }) {
            IngotDetailView(ingot: ingot)
        } else {
            VStack(spacing: 12) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 36))
                    .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.3))
                Text("Select an ingot to view details")
                    .font(ForgeTheme.bodyFont(size: 14))
                    .foregroundStyle(ForgeTheme.cooledSteel)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(ForgeTheme.forgeBlack)
        }
    }

    // MARK: – Filtered & Sorted Data

    private var filteredIngots: [Ingot] {
        let matched = allIngots.filter { filter.matches($0) }
        return matched.sorted { a, b in
            let comparison: Bool
            switch sortOrder {
            case .createdAt:
                comparison = a.createdAt < b.createdAt
            case .modifiedAt:
                comparison = a.modifiedAt < b.modifiedAt
            case .sortOrder:
                comparison = a.sortOrder < b.sortOrder
            }
            return sortAscending ? comparison : !comparison
        }
    }

    // MARK: – Actions

    private func navigateList(direction: Int) {
        let ingots = filteredIngots
        guard !ingots.isEmpty else { return }

        if let currentID = selectedIngotID,
           let currentIndex = ingots.firstIndex(where: { $0.id == currentID }) {
            let newIndex = max(0, min(ingots.count - 1, currentIndex + direction))
            selectedIngotID = ingots[newIndex].id
        } else {
            // No selection; select first or last.
            selectedIngotID = direction > 0 ? ingots.first?.id : ingots.last?.id
        }
    }

    private func reorderIngots(from source: IndexSet, to destination: Int) {
        var ordered = filteredIngots
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, ingot) in ordered.enumerated() {
            ingot.sortOrder = index
            ingot.modifiedAt = Date()
        }
    }

    private func toggleFavourite(_ ingot: Ingot) {
        if let index = ingot.tags.firstIndex(where: { $0.key == "favourite" }) {
            ingot.tags.remove(at: index)
        } else {
            ingot.tags.append(TagValue(key: "favourite", value: "true"))
        }
        ingot.modifiedAt = Date()
    }
}

// MARK: - Preview

#Preview("Repository View") {
    RepositoryView()
        .environmentObject(AppState())
        .modelContainer(for: Ingot.self, inMemory: true)
        .frame(width: 800, height: 600)
}
