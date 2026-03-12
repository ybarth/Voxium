// AnnotationEditorView.swift
// Voxium – Phase 10 Annotations & Ingot Strings UI
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import SwiftUI
import SwiftData

// MARK: - AnnotationEditorView

/// A sheet/popover for creating or editing an annotation attached to an Ingot.
/// Supports type selection, content editing, optional bar targeting, and AI generation.
struct AnnotationEditorView: View {

    // MARK: – Properties

    /// The Ingot this annotation belongs to.
    let ingot: Ingot

    /// When non-nil, the editor is in "edit" mode for this existing annotation.
    let existingAnnotation: Annotation?

    /// Called with the saved annotation (new or updated).
    var onSave: ((Annotation) -> Void)?

    /// Called when the user cancels editing.
    var onCancel: (() -> Void)?

    // MARK: – State

    @State private var selectedType: AnnotationType = .comment
    @State private var content: String = ""
    @State private var selectedBarID: UUID?
    @State private var isGeneratingAI: Bool = false

    // MARK: – Computed

    /// Whether the Save button should be enabled.
    private var canSave: Bool {
        !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The Ingot's bars sorted by sort order for the bar picker.
    private var sortedBars: [Bar] {
        ingot.bars.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// Whether we are editing an existing annotation (vs. creating a new one).
    private var isEditing: Bool {
        existingAnnotation != nil
    }

    // MARK: – Body

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleBar
            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))
            editorContent
            Divider().overlay(ForgeTheme.cooledSteel.opacity(0.3))
            actionBar
        }
        .frame(width: 420, height: 380)
        .background(ForgeTheme.forgeBlack)
        .onAppear {
            populateFromExisting()
        }
    }

    // MARK: – Subviews

    private var titleBar: some View {
        HStack {
            Text(isEditing ? "Edit Annotation" : "New Annotation")
                .font(ForgeTheme.titleFont(size: 14))
                .foregroundStyle(ForgeTheme.steamWhite)
            Spacer()
            Button {
                onCancel?()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(ForgeTheme.cooledSteel)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var editorContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                typePicker
                barSelector
                contentEditor
                aiGenerateButton
            }
            .padding(16)
        }
    }

    private var typePicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Type")
                .font(ForgeTheme.captionFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)

            HStack(spacing: 6) {
                ForEach(AnnotationType.allCases, id: \.self) { type in
                    Button {
                        selectedType = type
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: type.iconName)
                                .font(.system(size: 11))
                                .foregroundStyle(typeIconColor(for: type))
                            Text(type.displayName)
                                .font(ForgeTheme.bodyFont(size: 11))
                        }
                        .foregroundStyle(selectedType == type ? ForgeTheme.steamWhite : ForgeTheme.cooledSteel)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(selectedType == type ? ForgeTheme.anvilGray : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(
                                    selectedType == type
                                        ? typeIconColor(for: type).opacity(0.5)
                                        : ForgeTheme.cooledSteel.opacity(0.2),
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var barSelector: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Target Bar (optional)")
                .font(ForgeTheme.captionFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)

            Picker("Bar", selection: $selectedBarID) {
                Text("Entire Ingot")
                    .tag(nil as UUID?)

                ForEach(sortedBars, id: \.id) { bar in
                    Text("Bar \(bar.sortOrder + 1): \(barPreview(bar))")
                        .tag(bar.id as UUID?)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .tint(ForgeTheme.moltenOrange)
        }
    }

    private var contentEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Content")
                .font(ForgeTheme.captionFont(size: 10))
                .foregroundStyle(ForgeTheme.cooledSteel)

            TextEditor(text: $content)
                .font(ForgeTheme.bodyFont(size: 12))
                .foregroundStyle(ForgeTheme.steamWhite)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 100, maxHeight: 160)
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(ForgeTheme.anvilGray)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(ForgeTheme.cooledSteel.opacity(0.2), lineWidth: 1)
                )
        }
    }

    private var aiGenerateButton: some View {
        Button {
            generateWithAI()
        } label: {
            HStack(spacing: 6) {
                if isGeneratingAI {
                    ProgressView()
                        .controlSize(.small)
                        .tint(ForgeTheme.sparkGold)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12))
                }
                Text(isGeneratingAI ? "Generating..." : "Generate with AI")
                    .font(ForgeTheme.bodyFont(size: 12))
            }
            .foregroundStyle(ForgeTheme.sparkGold)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(ForgeTheme.sparkGold.opacity(0.1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(ForgeTheme.sparkGold.opacity(0.3), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isGeneratingAI)
    }

    private var actionBar: some View {
        HStack {
            Spacer()

            Button("Cancel") {
                onCancel?()
            }
            .buttonStyle(.forgeButton(isPrimary: false))

            Button(isEditing ? "Update" : "Save") {
                saveAnnotation()
            }
            .buttonStyle(.forgeButton(isPrimary: true))
            .disabled(!canSave)
            .opacity(canSave ? 1.0 : 0.5)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: – Helpers

    private func typeIconColor(for type: AnnotationType) -> Color {
        switch type {
        case .question:    return ForgeTheme.moltenOrange
        case .comment:     return ForgeTheme.cooledSteel
        case .instruction: return ForgeTheme.sparkGold
        }
    }

    private func barPreview(_ bar: Bar) -> String {
        let text = bar.text
        if text.count <= 30 {
            return text
        }
        return String(text.prefix(27)) + "..."
    }

    private func populateFromExisting() {
        guard let annotation = existingAnnotation else { return }
        selectedType = annotation.annotationType
        content = annotation.content
        selectedBarID = annotation.bar?.id
    }

    private func saveAnnotation() {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let selectedBar = sortedBars.first { $0.id == selectedBarID }

        if let annotation = existingAnnotation {
            // Update existing.
            annotation.annotationType = selectedType
            annotation.content = trimmed
            annotation.bar = selectedBar
            annotation.modifiedAt = Date()
            onSave?(annotation)
        } else {
            // Create new.
            let annotation = Annotation(
                annotationType: selectedType,
                content: trimmed,
                sortOrder: ingot.annotations.count
            )
            annotation.bar = selectedBar
            onSave?(annotation)
        }
    }

    private func generateWithAI() {
        // Placeholder for AI annotation generation.
        // In production, this calls the AI service to analyse the ingot text
        // and populate the content field with a suggested annotation.
        isGeneratingAI = true

        // Simulate AI generation with a brief delay.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(800))

            let prefix: String
            switch selectedType {
            case .question:
                prefix = "What is the main point of this passage?"
            case .comment:
                prefix = "This section discusses key themes that may benefit from further elaboration."
            case .instruction:
                prefix = "Read this section with emphasis on the key terms."
            }
            content = prefix
            isGeneratingAI = false
        }
    }
}

// MARK: - Preview

#Preview("Annotation Editor") {
    AnnotationEditorView(
        ingot: Ingot(rawText: "Preview text for annotation editor."),
        existingAnnotation: nil,
        onSave: { _ in },
        onCancel: {}
    )
}
