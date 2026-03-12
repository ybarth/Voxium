// AnnotationSidebarView.swift
// Voxium – Phase 10 Annotations & Ingot Strings UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI
import SwiftData

// MARK: - AnnotationFilterMode

/// Controls which annotations are visible in the sidebar.
enum AnnotationFilterMode: String, CaseIterable, Sendable {
    case all
    case unresolved
    case aiGenerated

    var displayName: String {
        switch self {
        case .all:          return "All"
        case .unresolved:   return "Unresolved"
        case .aiGenerated:  return "AI Generated"
        }
    }

    var iconName: String {
        switch self {
        case .all:          return "line.3.horizontal.decrease.circle"
        case .unresolved:   return "circle"
        case .aiGenerated:  return "sparkles"
        }
    }
}

// MARK: - AnnotationSidebarView

/// A sidebar view displaying annotations grouped by type for a given Ingot.
/// Supports filtering, resolved toggling, and deletion.
struct AnnotationSidebarView: View {

    // MARK: – Properties

    /// The Ingot whose annotations are displayed.
    @Bindable var ingot: Ingot

    /// Callback invoked when an annotation is selected, providing the associated bar (if any).
    var onSelectAnnotation: ((Annotation) -> Void)?

    @Environment(\.modelContext) private var modelContext

    @State private var filterMode: AnnotationFilterMode = .all
    @State private var showingEditor: Bool = false
    @State private var editingAnnotation: Annotation?

    // MARK: – Computed

    /// Annotations after applying the current filter mode.
    private var filteredAnnotations: [Annotation] {
        let base = ingot.annotations.sorted { $0.sortOrder < $1.sortOrder }
        switch filterMode {
        case .all:
            return base
        case .unresolved:
            return base.filter { !$0.resolved }
        case .aiGenerated:
            return base.filter { $0.aiGenerated }
        }
    }

    /// Annotations grouped by their annotation type.
    private var groupedAnnotations: [(type: AnnotationType, items: [Annotation])] {
        let grouped = Dictionary(grouping: filteredAnnotations, by: \.annotationType)
        // Maintain stable ordering: question, comment, instruction.
        return AnnotationType.allCases.compactMap { type in
            guard let items = grouped[type], !items.isEmpty else { return nil }
            return (type: type, items: items)
        }
    }

    // MARK: – Body

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))
            filterBar
            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))
            annotationList
        }
        .background(ForgeTheme.forgeBlack)
        .sheet(isPresented: $showingEditor) {
            AnnotationEditorView(
                ingot: ingot,
                existingAnnotation: editingAnnotation,
                onSave: { savedAnnotation in
                    if editingAnnotation == nil {
                        ingot.annotations.append(savedAnnotation)
                        modelContext.insert(savedAnnotation)
                    }
                    editingAnnotation = nil
                    showingEditor = false
                },
                onCancel: {
                    editingAnnotation = nil
                    showingEditor = false
                }
            )
        }
    }

    // MARK: – Subviews

    private var header: some View {
        HStack {
            Label("Annotations", systemImage: "note.text")
                .font(ForgeTheme.titleFont(size: 14))
                .foregroundStyle(ForgeTheme.steamWhite)

            Spacer()

            Text("\(filteredAnnotations.count)")
                .font(ForgeTheme.monoFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(ForgeTheme.anvilGray))

            Button {
                editingAnnotation = nil
                showingEditor = true
            } label: {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(ForgeTheme.moltenOrange)
            }
            .buttonStyle(.plain)
            .help("Add annotation")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var filterBar: some View {
        HStack(spacing: 4) {
            ForEach(AnnotationFilterMode.allCases, id: \.self) { mode in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        filterMode = mode
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode.iconName)
                            .font(.system(size: 9))
                        Text(mode.displayName)
                            .font(ForgeTheme.captionFont(size: 10))
                    }
                    .foregroundStyle(filterMode == mode ? ForgeTheme.steamWhite : ForgeTheme.cooledSteel)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(filterMode == mode ? ForgeTheme.anvilGray : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private var annotationList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if groupedAnnotations.isEmpty {
                    emptyState
                } else {
                    ForEach(groupedAnnotations, id: \.type) { group in
                        annotationGroup(type: group.type, items: group.items)
                    }
                }
            }
            .padding(12)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "note.text.badge.plus")
                .font(.system(size: 28))
                .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.5))
            Text("No annotations")
                .font(ForgeTheme.bodyFont(size: 12))
                .foregroundStyle(ForgeTheme.cooledSteel)
            Text("Tap + to add one")
                .font(ForgeTheme.captionFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }

    private func annotationGroup(type: AnnotationType, items: [Annotation]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: type.iconName)
                    .font(.system(size: 11))
                    .foregroundStyle(iconColor(for: type))
                Text(type.displayName + "s")
                    .font(ForgeTheme.bodyFont(size: 11))
                    .foregroundStyle(ForgeTheme.cooledSteel)
                Text("(\(items.count))")
                    .font(ForgeTheme.captionFont(size: 9))
                    .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
            }
            .padding(.bottom, 2)

            ForEach(items, id: \.id) { annotation in
                annotationRow(annotation)
            }
        }
    }

    private func annotationRow(_ annotation: Annotation) -> some View {
        HStack(alignment: .top, spacing: 8) {
            // Type icon
            Image(systemName: annotation.annotationType.iconName)
                .font(.system(size: 12))
                .foregroundStyle(iconColor(for: annotation.annotationType))
                .frame(width: 18, height: 18)

            // Content
            VStack(alignment: .leading, spacing: 3) {
                Text(annotation.content)
                    .font(ForgeTheme.bodyFont(size: 12))
                    .foregroundStyle(annotation.resolved ? ForgeTheme.cooledSteel : ForgeTheme.steamWhite)
                    .lineLimit(3)
                    .strikethrough(annotation.resolved, color: ForgeTheme.cooledSteel.opacity(0.5))

                HStack(spacing: 6) {
                    if annotation.aiGenerated {
                        aiBadge
                    }
                    if let bar = annotation.bar {
                        Text("Bar \(bar.sortOrder + 1)")
                            .font(ForgeTheme.captionFont(size: 9))
                            .foregroundStyle(ForgeTheme.cooledSteel.opacity(0.6))
                    }
                }
            }

            Spacer()

            // Resolved toggle
            Button {
                annotation.resolved.toggle()
                annotation.modifiedAt = Date()
            } label: {
                Image(systemName: annotation.resolved ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(annotation.resolved ? ForgeTheme.sparkGold : ForgeTheme.cooledSteel.opacity(0.4))
            }
            .buttonStyle(.plain)
            .help(annotation.resolved ? "Mark unresolved" : "Mark resolved")
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(ForgeTheme.anvilGray)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(ForgeTheme.cooledSteel.opacity(0.15), lineWidth: 0.5)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelectAnnotation?(annotation)
        }
        .contextMenu {
            Button("Edit") {
                editingAnnotation = annotation
                showingEditor = true
            }
            Divider()
            Button("Delete", role: .destructive) {
                deleteAnnotation(annotation)
            }
        }
    }

    private var aiBadge: some View {
        HStack(spacing: 2) {
            Image(systemName: "sparkles")
                .font(.system(size: 8))
            Text("AI")
                .font(ForgeTheme.captionFont(size: 8))
        }
        .foregroundStyle(ForgeTheme.sparkGold)
        .padding(.horizontal, 5)
        .padding(.vertical, 1)
        .background(
            Capsule().fill(ForgeTheme.sparkGold.opacity(0.15))
        )
    }

    // MARK: – Helpers

    private func iconColor(for type: AnnotationType) -> Color {
        switch type {
        case .question:    return ForgeTheme.moltenOrange
        case .comment:     return ForgeTheme.cooledSteel
        case .instruction: return ForgeTheme.sparkGold
        }
    }

    private func deleteAnnotation(_ annotation: Annotation) {
        ingot.annotations.removeAll { $0.id == annotation.id }
        modelContext.delete(annotation)
    }
}

// MARK: - Preview

#Preview("Annotation Sidebar") {
    AnnotationSidebarView(ingot: Ingot(rawText: "Preview ingot text."))
        .frame(width: 280, height: 500)
        .background(ForgeTheme.forgeBlack)
}
