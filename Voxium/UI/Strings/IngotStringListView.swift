// IngotStringListView.swift
// Voxium – Phase 10 Annotations & Ingot Strings UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI
import SwiftData

// MARK: - IngotStringListView

/// A list of all IngotStrings (playlists) with search, create, and delete capabilities.
/// Selecting a string navigates to the StringBuilderView.
struct IngotStringListView: View {

    // MARK: – Data

    @Query(sort: \IngotString.modifiedAt, order: .reverse)
    private var allStrings: [IngotString]

    @Environment(\.modelContext) private var modelContext

    // MARK: – State

    @State private var searchText: String = ""
    @State private var selectedStringID: UUID?

    // MARK: – Computed

    /// Strings filtered by the search text.
    private var filteredStrings: [IngotString] {
        guard !searchText.isEmpty else { return allStrings }
        let query = searchText.lowercased()
        return allStrings.filter { string in
            string.name.lowercased().contains(query) ||
            (string.descriptionText?.lowercased().contains(query) ?? false) ||
            string.tags.contains { $0.value.lowercased().contains(query) }
        }
    }

    // MARK: – Body

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))
            searchBar
            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))
            stringList
        }
        .background(ForgeTheme.forgeBlack)
    }

    // MARK: – Subviews

    private var header: some View {
        HStack {
            Label("Ingot Strings", systemImage: "list.bullet.rectangle.portrait")
                .font(ForgeTheme.titleFont(size: 14))
                .foregroundStyle(ForgeTheme.steamWhite)

            Spacer()

            Text("\(allStrings.count)")
                .font(ForgeTheme.monoFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(ForgeTheme.anvilGray))

            Button {
                createNewString()
            } label: {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(ForgeTheme.moltenOrange)
            }
            .buttonStyle(.plain)
            .help("Create new string")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(ForgeTheme.cooledSteel)

            TextField("Search strings...", text: $searchText)
                .textFieldStyle(.plain)
                .font(ForgeTheme.bodyFont(size: 12))
                .foregroundStyle(ForgeTheme.steamWhite)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(ForgeTheme.cooledSteel)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(ForgeTheme.anvilGray.opacity(0.5))
    }

    private var stringList: some View {
        ScrollView {
            LazyVStack(spacing: 4) {
                if filteredStrings.isEmpty {
                    emptyState
                } else {
                    ForEach(filteredStrings, id: \.id) { ingotString in
                        stringRow(ingotString)
                    }
                }
            }
            .padding(8)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "list.bullet.rectangle.portrait")
                .font(.system(size: 28))
                .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.5))
            Text(searchText.isEmpty ? "No strings yet" : "No matching strings")
                .font(ForgeTheme.bodyFont(size: 12))
                .foregroundStyle(ForgeTheme.cooledSteel)
            if searchText.isEmpty {
                Text("Create a string to organise ingots into playlists")
                    .font(ForgeTheme.captionFont(size: 10))
                    .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }

    private func stringRow(_ ingotString: IngotString) -> some View {
        HStack(alignment: .top, spacing: 10) {
            // Icon
            Image(systemName: "list.bullet.rectangle.portrait.fill")
                .font(.system(size: 18))
                .foregroundStyle(ForgeTheme.moltenOrange)
                .frame(width: 24, height: 24)

            // Details
            VStack(alignment: .leading, spacing: 3) {
                Text(ingotString.name.isEmpty ? "Untitled String" : ingotString.name)
                    .font(ForgeTheme.bodyFont(size: 13))
                    .foregroundStyle(ForgeTheme.steamWhite)
                    .lineLimit(1)

                HStack(spacing: 8) {
                    Label("\(ingotString.entryCount) entries", systemImage: "square.stack")
                        .font(ForgeTheme.captionFont(size: 10))
                        .foregroundStyle(ForgeTheme.cooledSteel)

                    Text(formattedDate(ingotString.modifiedAt))
                        .font(ForgeTheme.captionFont(size: 10))
                        .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
                }

                if let desc = ingotString.descriptionText, !desc.isEmpty {
                    Text(desc)
                        .font(ForgeTheme.captionFont(size: 10))
                        .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.7))
                        .lineLimit(2)
                }
            }

            Spacer()

            // Chevron
            Image(systemName: "chevron.right")
                .font(.system(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.4))
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selectedStringID == ingotString.id ? ForgeTheme.anvilGray : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(ForgeTheme.cooledSteel.opacity(0.1), lineWidth: 0.5)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedStringID = ingotString.id
        }
        .contextMenu {
            Button("Duplicate") {
                duplicateString(ingotString)
            }
            Divider()
            Button("Delete", role: .destructive) {
                deleteString(ingotString)
            }
        }
    }

    // MARK: – Helpers

    private func formattedDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    private func createNewString() {
        let newString = IngotString(name: "New String")
        modelContext.insert(newString)
        selectedStringID = newString.id
    }

    private func duplicateString(_ original: IngotString) {
        let copy = IngotString(
            name: original.name + " (Copy)",
            entries: original.entries,
            descriptionText: original.descriptionText,
            tags: original.tags
        )
        modelContext.insert(copy)
    }

    private func deleteString(_ ingotString: IngotString) {
        if selectedStringID == ingotString.id {
            selectedStringID = nil
        }
        modelContext.delete(ingotString)
    }
}

// MARK: - Preview

#Preview("Ingot String List") {
    IngotStringListView()
        .frame(width: 300, height: 500)
}
