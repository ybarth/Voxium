// StringBuilderView.swift
// Voxium – Phase 10 Annotations & Ingot Strings UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI
import SwiftData

// MARK: - StringBuilderView

/// A two-column layout for composing an IngotString.
/// Left column: ordered string entries with configuration.
/// Right column: repository browser for dragging ingots into the string.
struct StringBuilderView: View {

    // MARK: – Properties

    @Bindable var ingotString: IngotString

    @Query(sort: \Ingot.modifiedAt, order: .reverse)
    private var allIngots: [Ingot]

    @Query(sort: \VoiceProfile.name)
    private var voiceProfiles: [VoiceProfile]

    @Environment(\.modelContext) private var modelContext

    // MARK: – State

    @State private var repositorySearchText: String = ""
    @State private var isEditingMetadata: Bool = false

    // MARK: – Computed

    /// The repository ingots filtered by the search term.
    private var filteredRepositoryIngots: [Ingot] {
        guard !repositorySearchText.isEmpty else { return allIngots }
        let query = repositorySearchText.lowercased()
        return allIngots.filter { $0.rawText.lowercased().contains(query) }
    }

    /// Sorted entries by their sort order.
    private var sortedEntries: [IngotStringEntry] {
        ingotString.entries.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// Concatenated text preview of all entries.
    private var concatenatedPreview: String {
        sortedEntries.compactMap { entry in
            allIngots.first { $0.id == entry.ingotID }?.textPreview
        }.joined(separator: "\n\n")
    }

    /// Estimated duration in seconds, based on ~150 words per minute.
    private var estimatedDuration: TimeInterval {
        let totalText = sortedEntries.compactMap { entry in
            allIngots.first { $0.id == entry.ingotID }?.rawText
        }.joined(separator: " ")
        let wordCount = totalText.split(separator: " ").count
        let speechSeconds = Double(wordCount) / 150.0 * 60.0
        let pauseSeconds = sortedEntries.reduce(0.0) { $0 + $1.pauseBefore }
        return speechSeconds + pauseSeconds
    }

    /// Formatted duration string.
    private var durationString: String {
        let total = Int(estimatedDuration)
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    // MARK: – Body

    var body: some View {
        VStack(spacing: 0) {
            metadataHeader
            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))
            HSplitView {
                entriesColumn
                    .frame(minWidth: 320)
                repositoryColumn
                    .frame(minWidth: 260)
            }
        }
        .background(ForgeTheme.forgeBlack)
    }

    // MARK: – Metadata Header

    private var metadataHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if isEditingMetadata {
                    TextField("String Name", text: $ingotString.name)
                        .textFieldStyle(.plain)
                        .font(ForgeTheme.titleFont(size: 16))
                        .foregroundStyle(ForgeTheme.steamWhite)
                        .onSubmit { isEditingMetadata = false }
                } else {
                    Text(ingotString.name.isEmpty ? "Untitled String" : ingotString.name)
                        .font(ForgeTheme.titleFont(size: 16))
                        .foregroundStyle(ForgeTheme.steamWhite)
                        .onTapGesture { isEditingMetadata = true }
                }

                Spacer()

                HStack(spacing: 12) {
                    Label("\(ingotString.entryCount) entries", systemImage: "square.stack")
                        .font(ForgeTheme.captionFont(size: 10))
                        .foregroundStyle(ForgeTheme.cooledSteel)

                    Label(durationString, systemImage: "clock")
                        .font(ForgeTheme.monoFont(size: 10))
                        .foregroundStyle(ForgeTheme.cooledSteel)

                    Menu {
                        Button("Duplicate String") { duplicateString() }
                        Button("Merge with Another...") { /* placeholder */ }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(ForgeTheme.cooledSteel)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
            }

            if isEditingMetadata {
                descriptionEditor
                tagEditor
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var descriptionEditor: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Description")
                .font(ForgeTheme.captionFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)

            let descBinding = Binding<String>(
                get: { ingotString.descriptionText ?? "" },
                set: { ingotString.descriptionText = $0.isEmpty ? nil : $0 }
            )

            TextField("Optional description...", text: descBinding)
                .textFieldStyle(.plain)
                .font(ForgeTheme.bodyFont(size: 12))
                .foregroundStyle(ForgeTheme.steamWhite)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(ForgeTheme.anvilGray)
                )
        }
    }

    private var tagEditor: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Tags")
                .font(ForgeTheme.captionFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)

            HStack(spacing: 4) {
                ForEach(ingotString.tags, id: \.self) { tag in
                    Text(tag.description)
                        .font(ForgeTheme.captionFont(size: 9))
                        .foregroundStyle(ForgeTheme.steamWhite)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(ForgeTheme.anvilGray))
                }
                if ingotString.tags.isEmpty {
                    Text("No tags")
                        .font(ForgeTheme.captionFont(size: 9))
                        .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.5))
                }
            }
        }
    }

    // MARK: – Entries Column (Left)

    private var entriesColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Entries")
                    .font(ForgeTheme.titleFont(size: 12))
                    .foregroundStyle(ForgeTheme.steamWhite)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.2))

            if sortedEntries.isEmpty {
                entriesEmptyState
            } else {
                entriesList
            }

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.2))
            previewSection
        }
        .background(ForgeTheme.forgeBlack)
    }

    private var entriesEmptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "arrow.left.circle")
                .font(.system(size: 24))
                .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.4))
            Text("Drag ingots here")
                .font(ForgeTheme.bodyFont(size: 12))
                .foregroundStyle(ForgeTheme.cooledSteel)
            Text("from the repository on the right")
                .font(ForgeTheme.captionFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.5))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var entriesList: some View {
        ScrollView {
            LazyVStack(spacing: 4) {
                ForEach(Array(sortedEntries.enumerated()), id: \.element.ingotID) { index, entry in
                    entryRow(entry, index: index)
                }
            }
            .padding(8)
        }
    }

    private func entryRow(_ entry: IngotStringEntry, index: Int) -> some View {
        let ingot = allIngots.first { $0.id == entry.ingotID }

        return VStack(alignment: .leading, spacing: 6) {
            // Header: number, name, remove button
            HStack {
                Text("\(index + 1).")
                    .font(ForgeTheme.monoFont(size: 11))
                    .foregroundStyle(ForgeTheme.moltenOrange)
                    .frame(width: 24, alignment: .leading)

                Text(ingot?.textPreview ?? "Unknown Ingot")
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(ForgeTheme.steamWhite)
                    .lineLimit(1)

                Spacer()

                Button {
                    removeEntry(at: index)
                } label: {
                    Image(systemName: "xmark.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(ForgeTheme.emberRed.opacity(0.7))
                }
                .buttonStyle(.plain)
                .help("Remove entry")
            }

            // Configuration row
            HStack(spacing: 12) {
                // Bar range selector
                barRangeSelector(index: index, barCount: ingot?.barCount ?? 0)

                // Voice profile override
                voiceProfilePicker(index: index)

                // Pause stepper
                pauseStepper(index: index)

                // Annotations toggle
                annotationsToggle(index: index)
            }
        }
        .padding(8)
        .forgeCard(cornerRadius: 8)
        .draggable(entry.ingotID.uuidString)
    }

    private func barRangeSelector(index: Int, barCount: Int) -> some View {
        HStack(spacing: 4) {
            Text("Bars:")
                .font(ForgeTheme.captionFont(size: 9))
                .foregroundStyle(ForgeTheme.cooledSteel)

            if barCount > 0 {
                let startBinding = Binding<Int>(
                    get: { ingotString.entries[safe: index]?.barRangeStart ?? 0 },
                    set: { updateEntry(at: index) { $0.barRangeStart = $1 == 0 ? nil : $1 }($0) }
                )
                let endBinding = Binding<Int>(
                    get: { ingotString.entries[safe: index]?.barRangeEnd ?? barCount },
                    set: { updateEntry(at: index) { $0.barRangeEnd = $1 >= barCount ? nil : $1 }($0) }
                )

                Stepper(value: startBinding, in: 0...barCount) {
                    Text("\(startBinding.wrappedValue)")
                        .font(ForgeTheme.monoFont(size: 9))
                        .foregroundStyle(ForgeTheme.steamWhite)
                }
                .controlSize(.mini)

                Text("-")
                    .font(ForgeTheme.captionFont(size: 9))
                    .foregroundStyle(ForgeTheme.cooledSteel)

                Stepper(value: endBinding, in: 0...barCount) {
                    Text("\(endBinding.wrappedValue)")
                        .font(ForgeTheme.monoFont(size: 9))
                        .foregroundStyle(ForgeTheme.steamWhite)
                }
                .controlSize(.mini)
            } else {
                Text("all")
                    .font(ForgeTheme.monoFont(size: 9))
                    .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.5))
            }
        }
    }

    private func voiceProfilePicker(index: Int) -> some View {
        Picker("Voice", selection: voiceProfileBinding(index: index)) {
            Text("Default")
                .tag(nil as UUID?)
            ForEach(voiceProfiles, id: \.id) { profile in
                Text(profile.name)
                    .tag(profile.id as UUID?)
            }
        }
        .labelsHidden()
        .controlSize(.mini)
        .frame(maxWidth: 80)
    }

    private func pauseStepper(index: Int) -> some View {
        HStack(spacing: 2) {
            Text("Pause:")
                .font(ForgeTheme.captionFont(size: 9))
                .foregroundStyle(ForgeTheme.cooledSteel)

            Stepper(
                value: pauseBinding(index: index),
                in: 0...30,
                step: 0.5
            ) {
                Text(String(format: "%.1fs", pauseBinding(index: index).wrappedValue))
                    .font(ForgeTheme.monoFont(size: 9))
                    .foregroundStyle(ForgeTheme.steamWhite)
            }
            .controlSize(.mini)
        }
    }

    private func annotationsToggle(index: Int) -> some View {
        Toggle(isOn: annotationsBinding(index: index)) {
            Image(systemName: "note.text")
                .font(.system(size: 9))
        }
        .toggleStyle(.checkbox)
        .controlSize(.mini)
        .help("Include annotations")
    }

    // MARK: – Preview Section

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Preview")
                .font(ForgeTheme.captionFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)

            ScrollView {
                Text(concatenatedPreview.isEmpty ? "No entries to preview" : concatenatedPreview)
                    .font(ForgeTheme.bodyFont(size: 11))
                    .foregroundStyle(concatenatedPreview.isEmpty ? ForgeTheme.cooledSteel.opacity(0.5) : ForgeTheme.steamWhite)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 80)
        }
        .padding(12)
    }

    // MARK: – Repository Column (Right)

    private var repositoryColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Repository")
                    .font(ForgeTheme.titleFont(size: 12))
                    .foregroundStyle(ForgeTheme.steamWhite)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.2))

            // Search
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10))
                    .foregroundStyle(ForgeTheme.cooledSteel)
                TextField("Search ingots...", text: $repositorySearchText)
                    .textFieldStyle(.plain)
                    .font(ForgeTheme.bodyFont(size: 11))
                    .foregroundStyle(ForgeTheme.steamWhite)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(ForgeTheme.anvilGray.opacity(0.5))

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.2))

            // Ingot list
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(filteredRepositoryIngots, id: \.id) { ingot in
                        repositoryIngotRow(ingot)
                    }
                }
                .padding(8)
            }
        }
        .background(ForgeTheme.anvilGray.opacity(0.3))
    }

    private func repositoryIngotRow(_ ingot: Ingot) -> some View {
        HStack(spacing: 8) {
            // Color indicator
            Circle()
                .fill(ingot.color?.color ?? ForgeTheme.cooledSteel)
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(ingot.textPreview)
                    .font(ForgeTheme.bodyFont(size: 11))
                    .foregroundStyle(ForgeTheme.steamWhite)
                    .lineLimit(2)

                HStack(spacing: 6) {
                    Text("\(ingot.barCount) bars")
                        .font(ForgeTheme.captionFont(size: 9))
                        .foregroundStyle(ForgeTheme.cooledSteel)

                    Text(ingot.channel.rawValue)
                        .font(ForgeTheme.captionFont(size: 9))
                        .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
                }
            }

            Spacer()

            // Add button
            Button {
                addIngotToString(ingot)
            } label: {
                Image(systemName: "plus.circle")
                    .font(.system(size: 14))
                    .foregroundStyle(ForgeTheme.moltenOrange)
            }
            .buttonStyle(.plain)
            .help("Add to string")
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(ForgeTheme.anvilGray.opacity(0.5))
        )
        .draggable(ingot.id.uuidString)
    }

    // MARK: – Entry Bindings

    private func voiceProfileBinding(index: Int) -> Binding<UUID?> {
        Binding<UUID?>(
            get: { ingotString.entries[safe: index]?.overrideVoiceProfileID },
            set: { newValue in
                guard ingotString.entries.indices.contains(index) else { return }
                ingotString.entries[index].overrideVoiceProfileID = newValue
                ingotString.modifiedAt = Date()
            }
        )
    }

    private func pauseBinding(index: Int) -> Binding<TimeInterval> {
        Binding<TimeInterval>(
            get: { ingotString.entries[safe: index]?.pauseBefore ?? 0 },
            set: { newValue in
                guard ingotString.entries.indices.contains(index) else { return }
                ingotString.entries[index].pauseBefore = newValue
                ingotString.modifiedAt = Date()
            }
        )
    }

    private func annotationsBinding(index: Int) -> Binding<Bool> {
        Binding<Bool>(
            get: { ingotString.entries[safe: index]?.includeAnnotations ?? false },
            set: { newValue in
                guard ingotString.entries.indices.contains(index) else { return }
                ingotString.entries[index].includeAnnotations = newValue
                ingotString.modifiedAt = Date()
            }
        )
    }

    // MARK: – Mutation Helpers

    private func updateEntry(at index: Int, _ mutate: @escaping (inout IngotStringEntry, Int) -> Void) -> (Int) -> Void {
        return { newValue in
            guard ingotString.entries.indices.contains(index) else { return }
            mutate(&ingotString.entries[index], newValue)
            ingotString.modifiedAt = Date()
        }
    }

    private func addIngotToString(_ ingot: Ingot) {
        let entry = IngotStringEntry(
            ingotID: ingot.id,
            sortOrder: ingotString.entries.count
        )
        ingotString.entries.append(entry)
        ingotString.modifiedAt = Date()
    }

    private func removeEntry(at index: Int) {
        let sorted = sortedEntries
        guard sorted.indices.contains(index) else { return }
        let entryToRemove = sorted[index]
        ingotString.entries.removeAll { $0.ingotID == entryToRemove.ingotID && $0.sortOrder == entryToRemove.sortOrder }
        // Re-index sort orders.
        for i in ingotString.entries.indices {
            ingotString.entries[i].sortOrder = i
        }
        ingotString.modifiedAt = Date()
    }

    private func duplicateString() {
        let copy = IngotString(
            name: ingotString.name + " (Copy)",
            entries: ingotString.entries,
            descriptionText: ingotString.descriptionText,
            tags: ingotString.tags
        )
        modelContext.insert(copy)
    }
}

// MARK: - Safe Collection Subscript

private extension Collection {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Preview

#Preview("String Builder") {
    StringBuilderView(ingotString: IngotString(name: "Preview String"))
        .frame(width: 700, height: 500)
}
