// CommandGrammar.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation

// MARK: - CommandType

/// All recognised voice command types.
enum CommandType: String, Sendable, CaseIterable {

    // Navigation
    case goToBar
    case nextBar
    case previousBar
    case goToIngot

    // Selection
    case select
    case selectAll

    // Find & Replace
    case find
    case replace

    // Editing
    case delete
    case undo
    case redo
    case copy
    case cut
    case paste

    // Playback
    case play
    case pause
    case stop
    case speed

    // Dictation
    case startDictation
    case stopDictation

    // Annotations
    case annotate
    case addQuestion
    case addComment

    // Ingot Operations
    case newIngot
    case deleteIngot
    case mergeBars
    case splitHere

    // Scheme & Appearance
    case tagAs
    case setColor
    case setScheme

    // Strings (Playlists)
    case addToPlaylist

    /// A human-readable display name.
    var displayName: String {
        switch self {
        case .goToBar:          return "Go to Bar"
        case .nextBar:          return "Next Bar"
        case .previousBar:      return "Previous Bar"
        case .goToIngot:        return "Go to Ingot"
        case .select:           return "Select"
        case .selectAll:        return "Select All"
        case .find:             return "Find"
        case .replace:          return "Replace"
        case .delete:           return "Delete"
        case .undo:             return "Undo"
        case .redo:             return "Redo"
        case .copy:             return "Copy"
        case .cut:              return "Cut"
        case .paste:            return "Paste"
        case .play:             return "Play"
        case .pause:            return "Pause"
        case .stop:             return "Stop"
        case .speed:            return "Speed"
        case .startDictation:   return "Start Dictation"
        case .stopDictation:    return "Stop Dictation"
        case .annotate:         return "Annotate"
        case .addQuestion:      return "Add Question"
        case .addComment:       return "Add Comment"
        case .newIngot:         return "New Ingot"
        case .deleteIngot:      return "Delete Ingot"
        case .mergeBars:        return "Merge Bars"
        case .splitHere:        return "Split Here"
        case .tagAs:            return "Tag As"
        case .setColor:         return "Set Colour"
        case .setScheme:        return "Set Scheme"
        case .addToPlaylist:    return "Add to Playlist"
        }
    }
}

// MARK: - ParsedCommand

/// The result of successfully parsing a voice command from text input.
struct ParsedCommand: Sendable {

    /// The identified command type.
    let commandType: CommandType

    /// Named arguments extracted from the input.
    /// Keys depend on the command: "text", "number", "name", "target", "replacement".
    let arguments: [String: String]

    /// The raw input text that was parsed.
    let rawInput: String
}

// MARK: - GrammarRule

/// A single pattern-matching rule for a voice command.
private struct GrammarRule: Sendable {

    /// The command this rule produces.
    let commandType: CommandType

    /// Keyword prefixes that trigger this rule. Matched case-insensitively.
    /// Multiple alternatives are separated by `|`.
    let patterns: [String]

    /// The named argument key for the captured text after the keyword.
    /// `nil` if the command has no arguments.
    let captureKey: String?

    /// Additional secondary capture for two-argument commands (e.g. replace X with Y).
    let secondarySeparator: String?
    let secondaryCaptureKey: String?
}

// MARK: - CommandGrammar

/// Defines and parses voice command patterns from natural speech input.
///
/// Grammar rules match keyword prefixes with flexibility for natural speech
/// variations (e.g. "go to bar 5", "go to bar number 5", "bar 5").
struct CommandGrammar: Sendable {

    // MARK: – Rules

    /// The complete set of grammar rules, ordered by specificity (most specific first).
    private static let rules: [GrammarRule] = [

        // Navigation
        GrammarRule(commandType: .goToBar,
                    patterns: ["go to bar", "go to bar number", "bar number", "jump to bar"],
                    captureKey: "number", secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .nextBar,
                    patterns: ["next bar", "forward"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .previousBar,
                    patterns: ["previous bar", "back", "go back"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .goToIngot,
                    patterns: ["go to ingot", "open ingot", "switch to ingot"],
                    captureKey: "name", secondarySeparator: nil, secondaryCaptureKey: nil),

        // Find & Replace (replace must come before find in rule order)
        GrammarRule(commandType: .replace,
                    patterns: ["replace", "change"],
                    captureKey: "text", secondarySeparator: " with ", secondaryCaptureKey: "replacement"),
        GrammarRule(commandType: .find,
                    patterns: ["find", "search for", "look for"],
                    captureKey: "text", secondarySeparator: nil, secondaryCaptureKey: nil),

        // Selection
        GrammarRule(commandType: .selectAll,
                    patterns: ["select all", "select everything"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .select,
                    patterns: ["select"],
                    captureKey: "text", secondarySeparator: nil, secondaryCaptureKey: nil),

        // Editing
        GrammarRule(commandType: .delete,
                    patterns: ["delete", "remove"],
                    captureKey: "text", secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .undo,
                    patterns: ["undo"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .redo,
                    patterns: ["redo"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .copy,
                    patterns: ["copy"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .cut,
                    patterns: ["cut"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .paste,
                    patterns: ["paste"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),

        // Playback
        GrammarRule(commandType: .play,
                    patterns: ["play", "resume"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .pause,
                    patterns: ["pause"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .stop,
                    patterns: ["stop"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .speed,
                    patterns: ["speed", "set speed to", "set speed", "playback speed"],
                    captureKey: "number", secondarySeparator: nil, secondaryCaptureKey: nil),

        // Dictation
        GrammarRule(commandType: .startDictation,
                    patterns: ["start dictation", "begin dictation", "start recording"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .stopDictation,
                    patterns: ["stop dictation", "end dictation", "stop recording"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),

        // Annotations
        GrammarRule(commandType: .annotate,
                    patterns: ["annotate this", "annotate"],
                    captureKey: "text", secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .addQuestion,
                    patterns: ["add question", "question"],
                    captureKey: "text", secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .addComment,
                    patterns: ["add comment", "comment"],
                    captureKey: "text", secondarySeparator: nil, secondaryCaptureKey: nil),

        // Ingot Operations
        GrammarRule(commandType: .newIngot,
                    patterns: ["new ingot", "create ingot"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .deleteIngot,
                    patterns: ["delete ingot", "remove ingot"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .mergeBars,
                    patterns: ["merge bars", "merge", "combine bars"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .splitHere,
                    patterns: ["split here", "split"],
                    captureKey: nil, secondarySeparator: nil, secondaryCaptureKey: nil),

        // Scheme & Appearance
        GrammarRule(commandType: .tagAs,
                    patterns: ["tag as", "tag"],
                    captureKey: "text", secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .setColor,
                    patterns: ["color", "colour", "set color", "set colour"],
                    captureKey: "text", secondarySeparator: nil, secondaryCaptureKey: nil),
        GrammarRule(commandType: .setScheme,
                    patterns: ["set scheme", "apply scheme", "scheme"],
                    captureKey: "name", secondarySeparator: nil, secondaryCaptureKey: nil),

        // Strings
        GrammarRule(commandType: .addToPlaylist,
                    patterns: ["add to playlist", "add to string"],
                    captureKey: "name", secondarySeparator: nil, secondaryCaptureKey: nil),
    ]

    // MARK: – Public API

    /// Attempts to parse a voice command from the given text input.
    ///
    /// Matches against all grammar rules in priority order and returns the
    /// first successful match.
    ///
    /// - Parameter input: The raw speech text to parse.
    /// - Returns: A `ParsedCommand` if a match was found, or `nil`.
    static func parse(input: String) -> ParsedCommand? {
        let normalised = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalised.isEmpty else { return nil }

        for rule in rules {
            if let command = tryMatch(input: normalised, rule: rule, rawInput: input) {
                return command
            }
        }

        return nil
    }

    /// Returns all supported command types.
    static var supportedCommands: [CommandType] {
        CommandType.allCases
    }

    /// Returns a human-readable list of example commands for help text.
    static var exampleCommands: [String] {
        [
            "\"find [text]\" – Search for text",
            "\"replace [text] with [text]\" – Find and replace",
            "\"select [text]\" – Select specific text",
            "\"go to bar [number]\" – Navigate to a bar",
            "\"speed [number]\" – Set playback speed",
            "\"play\" / \"pause\" / \"stop\" – Playback control",
            "\"annotate [text]\" – Add an annotation",
            "\"add question [text]\" – Add a question",
            "\"tag as [tag]\" – Tag the current ingot",
            "\"new ingot\" – Create a new ingot",
            "\"add to playlist [name]\" – Add to a string",
        ]
    }

    // MARK: – Private: Pattern Matching

    /// Attempts to match the input against a single grammar rule.
    private static func tryMatch(
        input: String,
        rule: GrammarRule,
        rawInput: String
    ) -> ParsedCommand? {
        for pattern in rule.patterns {
            let loweredPattern = pattern.lowercased()

            // Check if the input starts with this pattern.
            guard input.hasPrefix(loweredPattern) else { continue }

            var arguments: [String: String] = [:]

            // Extract the text after the pattern.
            let remainder = String(input.dropFirst(loweredPattern.count))
                .trimmingCharacters(in: .whitespaces)

            if let captureKey = rule.captureKey {
                if let separator = rule.secondarySeparator,
                   let secondaryKey = rule.secondaryCaptureKey {
                    // Two-argument command (e.g. "replace X with Y").
                    let separatorLower = separator.lowercased()
                    if let sepRange = remainder.range(of: separatorLower) {
                        let first = String(remainder[remainder.startIndex ..< sepRange.lowerBound])
                            .trimmingCharacters(in: .whitespaces)
                        let second = String(remainder[sepRange.upperBound...])
                            .trimmingCharacters(in: .whitespaces)

                        if !first.isEmpty { arguments[captureKey] = first }
                        if !second.isEmpty { arguments[secondaryKey] = second }
                    } else if !remainder.isEmpty {
                        // No separator found; treat entire remainder as the primary argument.
                        arguments[captureKey] = remainder
                    }
                } else if !remainder.isEmpty {
                    // Single-argument command.
                    arguments[captureKey] = remainder
                }
            }

            return ParsedCommand(
                commandType: rule.commandType,
                arguments: arguments,
                rawInput: rawInput
            )
        }

        return nil
    }
}
