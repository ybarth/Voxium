# Voxium — Development Guide

## Project Overview

Voxium is a macOS TTS/STT clipboard forge application targeting macOS 15+ (Tahoe) on ARM M-series, built with Swift 6.0 and SwiftUI. It functions as an OS-wide integrated text-to-speech and speech-to-text utility built around the clipboard. The core abstraction is the **ingot** — a block of text with rich metadata, hierarchical nesting, and subdivisions called **bars**. The app follows a smelter/forge metaphor.

## Build Instructions

```bash
# Generate Xcode project (requires xcodegen)
xcodegen generate

# Build from command line
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project Voxium.xcodeproj -scheme Voxium -configuration Debug build
```

The `DEVELOPER_DIR` override is needed if `xcode-select` points to CommandLineTools instead of Xcode.app.

## Architecture

- **Target**: macOS 15.0+, ARM64, Swift 6.0 strict concurrency
- **Activation policy**: `.regular` during development (`.accessory` for production — no Dock icon)
- **Bundle ID**: `com.voxium.app`
- **Persistence**: SwiftData with `@Model` classes and custom `ValueTransformer` subclasses
- **AI**: Protocol-based multi-provider abstraction (OpenAI, Anthropic, Gemini, Replicate, Perplexity) with LLM Council mode
- **API keys**: Stored in macOS Keychain via `SecureKeyStore`; `.env` file for initial migration only (gitignored)

## Key Subsystems (123 Swift files)

| Subsystem | Path | Description |
|---|---|---|
| App | `Voxium/App/` | Entry point, AppDelegate, AppState, FocusManager |
| Models | `Voxium/Models/` | 10 SwiftData @Model classes + 14 value types |
| AI | `Voxium/AI/` | Provider protocol, 5 providers, router, LLM Council |
| Smelter | `Voxium/Smelter/` | 5-stage async ingestion pipeline |
| SchemeEngine | `Voxium/SchemeEngine/` | NL→rule compiler + rule executor |
| SpeechEngine | `Voxium/SpeechEngine/` | TTS (AVSpeechSynthesizer + AVAudioEngine), STT (SFSpeechRecognizer), voice commands |
| Documents | `Voxium/Documents/` | Import (PDF, Word, Markdown, RTF, TXT) and export |
| Services | `Voxium/Services/` | Clipboard, hotkeys, screen capture, accessibility, overlay, audio feedback, permissions |
| UI | `Voxium/UI/` | Menu bar, floating dock, repository, settings, highlighting, annotations, strings |
| Persistence | `Voxium/Persistence/` | SmelterActor (@ModelActor), schema migrations |

## Swift 6 Concurrency Patterns Used

- All AI providers are `actor` types with `nonisolated func complete()` for protocol conformance
- `@unchecked Sendable` on types wrapping non-Sendable Apple frameworks (AVAudioPCMBuffer, AXUIElement, SmelterContext)
- `NSLock.withLock {}` instead of manual lock/unlock in async contexts
- `shutdown()` methods instead of `deinit` on `@MainActor` classes (deinit can't access non-Sendable stored properties)
- Raw string `"AXTrustedCheckOptionPrompt"` instead of `kAXTrustedCheckOptionPrompt` global (not concurrency-safe)
- `ScreenCaptureKit` instead of deprecated `CGWindowListCreateImage`

## Session Summary (2026-03-12)

### What Was Built

Implemented the complete Voxium application from scratch — all 14 phases of the architectural plan — across 123 Swift files organized into 10 subsystems:

1. **Foundation & Scaffolding** — Xcode project (via XcodeGen), entitlements, Info.plist, AppDelegate with `.accessory` policy, FocusManager, SingleInstanceGuard, BuildBadge, ForgeTheme
2. **Data Model** — 10 SwiftData `@Model` classes (Ingot, Bar, Annotation, IngotString, IngotScheme, AudioRecording, IngotSnapshot, VoiceProfile, CustomDictionary, UserPreferences) with 14 value types and 9 custom ValueTransformers
3. **Repository UI** — RepositoryView, IngotRowView, IngotDetailView, SearchFilterBar, ChannelSwitcher, IngotFilter
4. **System Services** — PermissionManager with onboarding flow, ClipboardMonitor (pasteboard polling), HotkeyManager (CGEvent tap), HotkeyConflictDetector, HotkeyExperimentSession, SecureKeyStore (Keychain)
5. **AI Integration** — AIProvider protocol, 5 concrete providers (OpenAI, Anthropic, Gemini, Replicate, Perplexity), AIRouter with routing config, LLMCouncil (fan-out + chair deliberation)
6. **Smelter Pipeline** — 5-stage async pipeline (Capture, AIParse, SchemeExecute, AttributeResolve, Persist), SmelterContext, fail-soft error collection
7. **TTS Core** — TTSRenderer (offline AVSpeechSynthesizer.write()), TTSPlaybackPipeline (AVAudioEngine graph with TimePitch), WordBoundaryTracker, GranularityMapper, ForcedAligner, VoiceProfileManager, BarAnnouncer, TTSAudioCache
8. **Highlighting & Overlay** — HighlightableTextView (NSTextView wrapper), HighlightLayerManager, OverlayWindowController/HighlightView, AXTextDetector, ScreenTextFinder
9. **STT & Dictation** — STTEngine, AudioCapture, DictationSession, TranscriptionTracker, AudioTextAlignment, DictationAudioPlayer, CustomDictionaryManager, TranscriptionCorrector, EditingSuggester
10. **Annotations & Ingot Strings** — Annotation model + UI (sidebar, editor), IngotString model + UI (list, builder, playback controls)
11. **Document Import** — DocumentImporter protocol, PDFImporter (PDFKit + Vision OCR), WordImporter (OOXML ZIP/XML), MarkdownImporter, RTFImporter, PlainTextImporter
12. **Document Export** — DocumentExporter protocol, PDFExporter, WordExporter, MarkdownExporter, RTFExporter, PlainTextExporter
13. **Voice Commands** — VoiceCommandRouter, CommandGrammar, VoiceFindReplace, IngotCommands, AXTextInserter (3-strategy fallback)
14. **UI Polish** — SonicFeedbackEngine, SoundBank, ProgressOverlay, Settings views (APIKeyPanel, HotkeyConfigView, PermissionStatusView), SettingsView

### Build Fixes Applied

Resolved ~40+ compilation errors across multiple build/fix cycles:

- **Duplicate type definitions** — Resolved duplicates for SmelterActor, SmelterError, StructuralHint, VoiceProfile, HotkeyAction, PermissionStatus, HotkeyExperimentSession
- **Swift 6 strict concurrency** — Added `nonisolated` to all AI provider `complete()` methods, `await` for actor-isolated calls from nonisolated contexts, `@unchecked Sendable` wrappers, `NSLock.withLock` patterns
- **deinit on @MainActor classes** — Replaced 5 deinit blocks with `shutdown()` methods (ClipboardMonitor, HotkeyExperimentSession, HotkeyRecordingSession, FocusManager, PermissionManager, SonicFeedbackEngine, DictationAudioPlayer)
- **Deprecated APIs** — Replaced `CGWindowListCreateImage` with ScreenCaptureKit (`SCScreenshotManager`), replaced `kAXTrustedCheckOptionPrompt` with raw string
- **Missing imports** — Added `import AppKit`, `import Carbon.HIToolbox` where needed
- **Type mismatches** — Fixed UInt/UInt64, struct-with-recursive-reference (ConditionDTO → class), non-ObjC-representable @objc property
- **SwiftData crash** — Fixed empty `Schema([])` to include all 10 model types, registered all 9 ValueTransformers before container creation
- **Invisible app** — Changed activation policy from `.accessory` to `.regular` during development
