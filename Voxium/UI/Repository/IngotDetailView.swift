// IngotDetailView.swift
// Voxium – Phase 3 Repository UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI
import SwiftData

// MARK: - IngotDetailView

/// Full detail view for a selected Ingot, displayed in the repository's
/// trailing column. Provides text editing, bar management, metadata display,
/// tag editing, colour picking, playback, annotation sidebar, and actions.
struct IngotDetailView: View {

    /// The Ingot being displayed / edited.
    @Bindable var ingot: Ingot

    @Environment(\.modelContext) private var modelContext

    /// App-wide state for playback control.
    @EnvironmentObject private var appState: AppState

    // MARK: – Local State

    @State private var editableText: String = ""
    @State private var showTagEditor: Bool = false
    @State private var showDeleteConfirmation: Bool = false
    @State private var newTagKey: String = ""
    @State private var newTagValue: String = ""
    @State private var showAnnotationSidebar: Bool = false
    @State private var selectedColor: Color = ForgeTheme.moltenOrange

    var body: some View {
        HSplitView {
            mainContent
                .frame(minWidth: 320)

            if showAnnotationSidebar {
                annotationSidebarContent
                    .frame(minWidth: 220, idealWidth: 260, maxWidth: 320)
            }
        }
        .onAppear {
            syncFromIngot()
        }
        .onChange(of: ingot.id) {
            syncFromIngot()
        }
        .background(ForgeTheme.forgeBlack)
    }

    // MARK: – Main Content

    @ViewBuilder
    private var mainContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Header.
                headerSection

                Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

                // Editable raw text.
                textEditorSection

                Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

                // Bar list.
                barListSection

                Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

                // Metadata.
                metadataSection

                Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

                // Tags.
                tagSection

                Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

                // Colour picker.
                colorPickerSection

                Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

                // Actions.
                actionsSection
            }
            .padding(20)
        }
    }

    // MARK: – Header

    @ViewBuilder
    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(selectedColor)
                        .frame(width: 12, height: 12)
                    Text("Ingot")
                        .font(ForgeTheme.titleFont(size: 18))
                        .foregroundStyle(ForgeTheme.steamWhite)
                    Image(systemName: ingot.channel.iconName)
                        .foregroundStyle(ForgeTheme.cooledSteel)
                }
                Text(ingot.id.uuidString.prefix(8) + "…")
                    .font(ForgeTheme.monoFont(size: 10))
                    .foregroundStyle(ForgeTheme.cooledSteel)
            }

            Spacer()

            // Playback button.
            Button {
                appState.currentIngotID = ingot.id
                appState.togglePlayback()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isCurrentlyPlaying ? "pause.fill" : "play.fill")
                    Text(isCurrentlyPlaying ? "Pause" : "Play")
                }
            }
            .buttonStyle(.forgeButton())

            // Annotation sidebar toggle.
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showAnnotationSidebar.toggle()
                }
            } label: {
                Image(systemName: "sidebar.trailing")
                    .font(.system(size: 14))
                    .foregroundStyle(
                        showAnnotationSidebar
                            ? ForgeTheme.moltenOrange
                            : ForgeTheme.cooledSteel
                    )
            }
            .buttonStyle(.plain)
            .help("Toggle annotation sidebar")
        }
    }

    // MARK: – Text Editor

    @ViewBuilder
    private var textEditorSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Raw Text")
                .font(ForgeTheme.bodyFont(size: 12))
                .foregroundStyle(ForgeTheme.cooledSteel)

            TextEditor(text: $editableText)
                .font(ForgeTheme.bodyFont(size: 13))
                .foregroundStyle(ForgeTheme.steamWhite)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(ForgeTheme.anvilGray)
                )
                .frame(minHeight: 120, maxHeight: 300)
                .onChange(of: editableText) {
                    ingot.rawText = editableText
                    ingot.modifiedAt = Date()
                }
        }
    }

    // MARK: – Bar List

    @ViewBuilder
    private var barListSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Bars (\(ingot.bars.count))")
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(ForgeTheme.cooledSteel)
                Spacer()
                Button {
                    addBar()
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 13))
                }
                .buttonStyle(.plain)
                .foregroundStyle(ForgeTheme.moltenOrange)
                .help("Add new bar")
            }

            if sortedBars.isEmpty {
                Text("No bars defined. Click + to add one.")
                    .font(ForgeTheme.captionFont(size: 11))
                    .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
                    .padding(.vertical, 8)
            } else {
                List {
                    ForEach(sortedBars, id: \.id) { bar in
                        BarRowView(bar: bar)
                    }
                    .onMove { from, to in
                        reorderBars(from: from, to: to)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 80, maxHeight: 200)
            }
        }
    }

    // MARK: – Metadata Helpers

    private func metaLabel(_ text: String) -> some View {
        Text(text)
            .font(ForgeTheme.captionFont(size: 11))
            .foregroundStyle(ForgeTheme.cooledSteel)
    }

    private func metaValue(_ text: String) -> some View {
        Text(text)
            .font(ForgeTheme.bodyFont(size: 12))
            .foregroundStyle(ForgeTheme.steamWhite)
    }

    // MARK: – Metadata

    @ViewBuilder
    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Metadata")
                .font(ForgeTheme.bodyFont(size: 12))
                .foregroundStyle(ForgeTheme.cooledSteel)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                GridRow {
                    metaLabel("Channel")
                    metaValue(ingot.channel.displayName)
                }
                GridRow {
                    metaLabel("Created")
                    metaValue(dateString(ingot.createdAt))
                }
                GridRow {
                    metaLabel("Modified")
                    metaValue(dateString(ingot.modifiedAt))
                }
                GridRow {
                    metaLabel("Scheme")
                    metaValue(ingot.appliedScheme?.name ?? "None")
                }
                GridRow {
                    metaLabel("Bars")
                    metaValue("\(ingot.bars.count)")
                }
                GridRow {
                    metaLabel("Snapshots")
                    metaValue("\(ingot.snapshots.count)")
                }
            }
        }
    }

    // MARK: – Tags

    @ViewBuilder
    private var tagSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Tags")
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(ForgeTheme.cooledSteel)
                Spacer()
                Button {
                    showTagEditor.toggle()
                } label: {
                    Image(systemName: showTagEditor ? "minus.circle" : "plus.circle")
                        .font(.system(size: 13))
                }
                .buttonStyle(.plain)
                .foregroundStyle(ForgeTheme.moltenOrange)
            }

            // Existing tags.
            if ingot.tags.isEmpty {
                Text("No tags")
                    .font(ForgeTheme.captionFont(size: 11))
                    .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
            } else {
                FlowLayout(spacing: 4) {
                    ForEach(ingot.tags, id: \.self) { tag in
                        HStack(spacing: 3) {
                            Text("\(tag.key):\(tag.value)")
                                .font(ForgeTheme.captionFont(size: 10))
                            Button {
                                removeTag(tag)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8, weight: .bold))
                            }
                            .buttonStyle(.plain)
                        }
                        .foregroundStyle(ForgeTheme.steamWhite)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(ForgeTheme.moltenOrange.opacity(0.25)))
                    }
                }
            }

            // Tag editor.
            if showTagEditor {
                HStack(spacing: 6) {
                    TextField("Key", text: $newTagKey)
                        .textFieldStyle(.plain)
                        .font(ForgeTheme.bodyFont(size: 12))
                        .foregroundStyle(ForgeTheme.steamWhite)
                        .frame(maxWidth: 100)
                        .padding(4)
                        .background(RoundedRectangle(cornerRadius: 4).fill(ForgeTheme.anvilGray))

                    TextField("Value", text: $newTagValue)
                        .textFieldStyle(.plain)
                        .font(ForgeTheme.bodyFont(size: 12))
                        .foregroundStyle(ForgeTheme.steamWhite)
                        .padding(4)
                        .background(RoundedRectangle(cornerRadius: 4).fill(ForgeTheme.anvilGray))
                        .onSubmit { addTag() }

                    Button("Add") {
                        addTag()
                    }
                    .buttonStyle(.forgeButton(isPrimary: false))
                    .disabled(newTagKey.isEmpty || newTagValue.isEmpty)
                }
            }
        }
    }

    // MARK: – Colour Picker

    @ViewBuilder
    private var colorPickerSection: some View {
        HStack(spacing: 12) {
            Text("Colour")
                .font(ForgeTheme.bodyFont(size: 12))
                .foregroundStyle(ForgeTheme.cooledSteel)

            ColorPicker("", selection: $selectedColor, supportsOpacity: true)
                .labelsHidden()
                .onChange(of: selectedColor) {
                    let nsColor = NSColor(selectedColor)
                    ingot.color = CodableColor(nsColor: nsColor)
                    ingot.modifiedAt = Date()
                }
        }
    }

    // MARK: – Actions

    @ViewBuilder
    private var actionsSection: some View {
        HStack(spacing: 12) {
            Button {
                duplicateIngot()
            } label: {
                Label("Duplicate", systemImage: "doc.on.doc")
            }
            .buttonStyle(.forgeButton(isPrimary: false))

            Button {
                createSnapshot()
            } label: {
                Label("Snapshot", systemImage: "camera")
            }
            .buttonStyle(.forgeButton(isPrimary: false))

            Button {
                addToString()
            } label: {
                Label("Add to String", systemImage: "link.badge.plus")
            }
            .buttonStyle(.forgeButton(isPrimary: false))

            Spacer()

            Button {
                showDeleteConfirmation = true
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .buttonStyle(.forgeButton(isPrimary: false))
            .foregroundStyle(ForgeTheme.emberRed)
            .alert("Delete Ingot?", isPresented: $showDeleteConfirmation) {
                Button("Cancel", role: .cancel) { }
                Button("Delete", role: .destructive) {
                    deleteIngot()
                }
            } message: {
                Text("This will permanently delete this ingot and all its bars, annotations, and snapshots.")
            }
        }
    }

    // MARK: – Annotation Sidebar

    @ViewBuilder
    private var annotationSidebarContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Annotations")
                    .font(ForgeTheme.titleFont(size: 14))
                    .foregroundStyle(ForgeTheme.steamWhite)
                Spacer()
                Text("\(ingot.annotations.count)")
                    .font(ForgeTheme.monoFont(size: 11))
                    .foregroundStyle(ForgeTheme.cooledSteel)
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)

            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))

            if ingot.annotations.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "text.bubble")
                        .font(.system(size: 24))
                        .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.4))
                    Text("No annotations yet")
                        .font(ForgeTheme.bodyFont(size: 12))
                        .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(sortedAnnotations, id: \.id) { annotation in
                            AnnotationRowView(annotation: annotation)
                        }
                    }
                    .padding(.horizontal, 12)
                }
            }
        }
        .background(ForgeTheme.anvilGray.opacity(0.5))
    }

    // MARK: – Computed

    private var isCurrentlyPlaying: Bool {
        appState.isPlaying && appState.currentIngotID == ingot.id
    }

    private var sortedBars: [Bar] {
        ingot.bars.sorted { $0.sortOrder < $1.sortOrder }
    }

    private var sortedAnnotations: [Annotation] {
        ingot.annotations.sorted { $0.sortOrder < $1.sortOrder }
    }

    // MARK: – Actions

    private func syncFromIngot() {
        editableText = ingot.rawText
        if let c = ingot.color {
            selectedColor = c.color
        } else {
            selectedColor = ForgeTheme.moltenOrange
        }
    }

    private func addBar() {
        let newBar = Bar(
            startOffset: 0,
            endOffset: ingot.rawText.count,
            sortOrder: ingot.bars.count
        )
        newBar.ingot = ingot
        ingot.bars.append(newBar)
        ingot.modifiedAt = Date()
    }

    private func reorderBars(from source: IndexSet, to destination: Int) {
        var ordered = sortedBars
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, bar) in ordered.enumerated() {
            bar.sortOrder = index
        }
        ingot.modifiedAt = Date()
    }

    private func addTag() {
        let trimmedKey = newTagKey.trimmingCharacters(in: .whitespaces)
        let trimmedValue = newTagValue.trimmingCharacters(in: .whitespaces)
        guard !trimmedKey.isEmpty, !trimmedValue.isEmpty else { return }
        ingot.tags.append(TagValue(key: trimmedKey, value: trimmedValue))
        ingot.modifiedAt = Date()
        newTagKey = ""
        newTagValue = ""
    }

    private func removeTag(_ tag: TagValue) {
        ingot.tags.removeAll { $0 == tag }
        ingot.modifiedAt = Date()
    }

    private func duplicateIngot() {
        let copy = Ingot(
            rawText: ingot.rawText,
            channel: ingot.channel,
            parsedSpans: ingot.parsedSpans,
            colorData: ingot.colorData,
            texture: ingot.texture,
            tags: ingot.tags,
            sortOrder: ingot.sortOrder + 1,
            metadata: ingot.metadata
        )
        modelContext.insert(copy)
    }

    private func createSnapshot() {
        let barsData = (try? JSONEncoder().encode(
            ingot.bars.map { BarSnapshot(startOffset: $0.startOffset, endOffset: $0.endOffset, sortOrder: $0.sortOrder) }
        )) ?? Data()
        let snapshot = IngotSnapshot(
            rawText: ingot.rawText,
            barsData: barsData,
            changeDescription: "Manual snapshot"
        )
        snapshot.ingot = ingot
        ingot.snapshots.append(snapshot)
        ingot.modifiedAt = Date()
    }

    private func addToString() {
        // Create a new IngotString with this ingot as the first entry.
        let entry = IngotStringEntry(ingotID: ingot.id, sortOrder: 0)
        let newString = IngotString(
            name: "String containing \(ingot.textPreview.prefix(30))",
            entries: [entry]
        )
        modelContext.insert(newString)
    }

    private func deleteIngot() {
        modelContext.delete(ingot)
    }

    private func dateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}

// MARK: - BarSnapshot (Codable helper)

/// Lightweight Codable representation of a Bar's layout for snapshot storage.
private struct BarSnapshot: Codable {
    var startOffset: Int
    var endOffset: Int
    var sortOrder: Int
}

// MARK: - BarRowView

/// A compact row for displaying a Bar in the detail view's bar list.
private struct BarRowView: View {

    let bar: Bar

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "rectangle.split.3x1")
                .font(.system(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)

            VStack(alignment: .leading, spacing: 2) {
                Text(barPreview)
                    .font(ForgeTheme.bodyFont(size: 11))
                    .foregroundStyle(ForgeTheme.steamWhite)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text("[\(bar.startOffset)–\(bar.endOffset)] · \(bar.tags.count) tags")
                    .font(ForgeTheme.monoFont(size: 9))
                    .foregroundStyle(ForgeTheme.cooledSteel)
            }

            Spacer()

            Text("#\(bar.sortOrder)")
                .font(ForgeTheme.monoFont(size: 9))
                .foregroundStyle(ForgeTheme.cooledSteel)
        }
        .padding(.vertical, 3)
    }

    private var barPreview: String {
        let text = bar.text
        if text.isEmpty { return "(empty)" }
        if text.count <= 60 { return text.replacingOccurrences(of: "\n", with: " ") }
        return String(text.prefix(57)).replacingOccurrences(of: "\n", with: " ") + "..."
    }
}

// MARK: - AnnotationRowView

/// A compact row for displaying an Annotation in the detail sidebar.
private struct AnnotationRowView: View {

    let annotation: Annotation

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: annotation.annotationType.iconName)
                    .font(.system(size: 10))
                    .foregroundStyle(annotationColor)

                Text(annotation.annotationType.displayName)
                    .font(ForgeTheme.captionFont(size: 10))
                    .foregroundStyle(annotationColor)

                if annotation.aiGenerated {
                    Image(systemName: "sparkle")
                        .font(.system(size: 8))
                        .foregroundStyle(ForgeTheme.sparkGold)
                }

                Spacer()

                if annotation.resolved {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(.green)
                }
            }

            Text(annotation.content)
                .font(ForgeTheme.bodyFont(size: 11))
                .foregroundStyle(ForgeTheme.steamWhite)
                .lineLimit(3)
        }
        .padding(8)
        .forgeCard(cornerRadius: 8)
    }

    private var annotationColor: Color {
        switch annotation.annotationType {
        case .question:    return ForgeTheme.sparkGold
        case .comment:     return ForgeTheme.cooledSteel
        case .instruction: return ForgeTheme.moltenOrange
        }
    }
}
