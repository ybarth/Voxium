// SearchFilterBar.swift
// Voxium – Phase 3 Repository UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI

// MARK: - SearchFilterBar

/// Top-of-list bar combining a search field, active filter chips, and a
/// popover for advanced multi-dimensional filtering.
struct SearchFilterBar: View {

    /// The shared filter model driving the repository query.
    @Bindable var filter: IngotFilter

    /// Whether the advanced filter popover is currently showing.
    @State private var showFilterPopover: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                // Search field.
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(ForgeTheme.cooledSteel)
                        .font(.system(size: 12))
                    TextField("Search ingots…", text: $filter.searchText)
                        .textFieldStyle(.plain)
                        .font(ForgeTheme.bodyFont(size: 13))
                        .foregroundStyle(ForgeTheme.steamWhite)
                    if !filter.searchText.isEmpty {
                        Button {
                            filter.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(ForgeTheme.cooledSteel)
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(ForgeTheme.anvilGray)
                )

                // Filter button with badge.
                Button {
                    showFilterPopover.toggle()
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(
                                filter.isActive
                                    ? ForgeTheme.moltenOrange
                                    : ForgeTheme.cooledSteel
                            )
                        if filter.activeFilterCount > 0 {
                            Text("\(filter.activeFilterCount)")
                                .font(ForgeTheme.monoFont(size: 8))
                                .foregroundStyle(ForgeTheme.steamWhite)
                                .padding(.horizontal, 3)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule().fill(ForgeTheme.emberRed)
                                )
                                .offset(x: 6, y: -6)
                        }
                    }
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showFilterPopover, arrowEdge: .bottom) {
                    FilterPopoverContent(filter: filter)
                }
            }

            // Active filter chips.
            if filter.isActive {
                activeFilterChips
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: – Active Filter Chips

    @ViewBuilder
    private var activeFilterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if !filter.selectedChannels.isEmpty {
                    filterChip(
                        label: "Channels: \(filter.selectedChannels.count)",
                        icon: "antenna.radiowaves.left.and.right"
                    ) {
                        filter.selectedChannels = []
                    }
                }

                if filter.dateRangeStart != nil || filter.dateRangeEnd != nil {
                    filterChip(label: "Date Range", icon: "calendar") {
                        filter.dateRangeStart = nil
                        filter.dateRangeEnd = nil
                    }
                }

                if !filter.selectedTags.isEmpty {
                    filterChip(
                        label: "Tags: \(filter.selectedTags.count)",
                        icon: "tag"
                    ) {
                        filter.selectedTags = []
                    }
                }

                if filter.favoritesOnly {
                    filterChip(label: "Favourites", icon: "star.fill") {
                        filter.favoritesOnly = false
                    }
                }

                if filter.hasAnnotations {
                    filterChip(label: "Annotated", icon: "text.bubble") {
                        filter.hasAnnotations = false
                    }
                }

                if filter.inString {
                    filterChip(label: "In String", icon: "link") {
                        filter.inString = false
                    }
                }

                // Clear all.
                if filter.activeFilterCount > 1 {
                    Button {
                        filter.reset()
                    } label: {
                        Text("Clear All")
                            .font(ForgeTheme.captionFont(size: 10))
                            .foregroundStyle(ForgeTheme.emberRed)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func filterChip(
        label: String,
        icon: String,
        onRemove: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 9))
            Text(label)
                .font(ForgeTheme.captionFont(size: 10))
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(ForgeTheme.steamWhite)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(
            Capsule().fill(ForgeTheme.anvilGray)
        )
        .overlay(
            Capsule().strokeBorder(ForgeTheme.cooledSteel.opacity(0.3), lineWidth: 0.5)
        )
    }
}

// MARK: - FilterPopoverContent

/// Advanced filter popover with channel multi-select, date range, tag filter,
/// and boolean toggles.
private struct FilterPopoverContent: View {

    @Bindable var filter: IngotFilter

    /// Local state for the tag text field.
    @State private var newTagText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header.
            HStack {
                Text("Filters")
                    .font(ForgeTheme.titleFont(size: 14))
                    .foregroundStyle(ForgeTheme.steamWhite)
                Spacer()
                Button("Reset") {
                    filter.reset()
                }
                .buttonStyle(.forgeButton(isPrimary: false))
                .font(ForgeTheme.captionFont(size: 11))
            }

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

            // Channel multi-select.
            VStack(alignment: .leading, spacing: 6) {
                Text("Channels")
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(ForgeTheme.cooledSteel)

                ForEach(IngestionChannel.allCases, id: \.self) { channel in
                    Toggle(isOn: Binding(
                        get: { filter.selectedChannels.contains(channel) },
                        set: { selected in
                            if selected {
                                filter.selectedChannels.insert(channel)
                            } else {
                                filter.selectedChannels.remove(channel)
                            }
                        }
                    )) {
                        HStack(spacing: 6) {
                            Image(systemName: channel.iconName)
                                .font(.system(size: 11))
                            Text(channel.displayName)
                                .font(ForgeTheme.bodyFont(size: 12))
                        }
                        .foregroundStyle(ForgeTheme.steamWhite)
                    }
                    .toggleStyle(.checkbox)
                }
            }

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

            // Date range.
            VStack(alignment: .leading, spacing: 6) {
                Text("Date Range")
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(ForgeTheme.cooledSteel)

                HStack(spacing: 8) {
                    DatePicker(
                        "From",
                        selection: Binding(
                            get: { filter.dateRangeStart ?? Date.distantPast },
                            set: { filter.dateRangeStart = $0 }
                        ),
                        displayedComponents: .date
                    )
                    .labelsHidden()

                    Text("–")
                        .foregroundStyle(ForgeTheme.cooledSteel)

                    DatePicker(
                        "To",
                        selection: Binding(
                            get: { filter.dateRangeEnd ?? Date() },
                            set: { filter.dateRangeEnd = $0 }
                        ),
                        displayedComponents: .date
                    )
                    .labelsHidden()
                }
            }

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

            // Tag filter.
            VStack(alignment: .leading, spacing: 6) {
                Text("Tags")
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(ForgeTheme.cooledSteel)

                HStack {
                    TextField("Add tag key…", text: $newTagText)
                        .textFieldStyle(.plain)
                        .font(ForgeTheme.bodyFont(size: 12))
                        .foregroundStyle(ForgeTheme.steamWhite)
                        .onSubmit {
                            addTag()
                        }
                    Button("Add") {
                        addTag()
                    }
                    .buttonStyle(.forgeButton(isPrimary: false))
                    .font(ForgeTheme.captionFont(size: 11))
                    .disabled(newTagText.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                if !filter.selectedTags.isEmpty {
                    FlowLayout(spacing: 4) {
                        ForEach(Array(filter.selectedTags).sorted(), id: \.self) { tag in
                            HStack(spacing: 3) {
                                Text(tag)
                                    .font(ForgeTheme.captionFont(size: 10))
                                Button {
                                    filter.selectedTags.remove(tag)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8, weight: .bold))
                                }
                                .buttonStyle(.plain)
                            }
                            .foregroundStyle(ForgeTheme.steamWhite)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(ForgeTheme.moltenOrange.opacity(0.3)))
                        }
                    }
                }
            }

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

            // Boolean toggles.
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Favourites only", isOn: $filter.favoritesOnly)
                    .toggleStyle(.checkbox)
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(ForgeTheme.steamWhite)

                Toggle("Has annotations", isOn: $filter.hasAnnotations)
                    .toggleStyle(.checkbox)
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(ForgeTheme.steamWhite)

                Toggle("In a string", isOn: $filter.inString)
                    .toggleStyle(.checkbox)
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(ForgeTheme.steamWhite)
            }
        }
        .padding(16)
        .frame(width: 280)
        .background(ForgeTheme.forgeBlack)
    }

    private func addTag() {
        let trimmed = newTagText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        filter.selectedTags.insert(trimmed)
        newTagText = ""
    }
}

// MARK: - FlowLayout

/// Simple horizontal wrapping layout for tag pills.
struct FlowLayout: Layout {

    var spacing: CGFloat = 4

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let result = layoutSubviews(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let result = layoutSubviews(proposal: proposal, subviews: subviews)
        for (index, position) in result.positions.enumerated() {
            subviews[index].place(
                at: CGPoint(
                    x: bounds.minX + position.x,
                    y: bounds.minY + position.y
                ),
                proposal: .unspecified
            )
        }
    }

    private struct LayoutResult {
        var positions: [CGPoint]
        var size: CGSize
    }

    private func layoutSubviews(
        proposal: ProposedViewSize,
        subviews: Subviews
    ) -> LayoutResult {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth, currentX > 0 {
                currentX = 0
                currentY += lineHeight + spacing
                lineHeight = 0
            }
            positions.append(CGPoint(x: currentX, y: currentY))
            lineHeight = max(lineHeight, size.height)
            currentX += size.width + spacing
            totalWidth = max(totalWidth, currentX - spacing)
        }

        return LayoutResult(
            positions: positions,
            size: CGSize(width: totalWidth, height: currentY + lineHeight)
        )
    }
}
