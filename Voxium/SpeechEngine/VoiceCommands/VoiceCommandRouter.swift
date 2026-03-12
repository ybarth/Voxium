// VoiceCommandRouter.swift
// Voxium – Phase 9 STT & Dictation
// macOS 15+ (Tahoe) · ARM M-series · Swift 6.0

import Foundation
import os.log

// MARK: - VoiceCommandMode

/// The operating mode of the voice command router.
enum VoiceCommandMode: String, Sendable {

    /// In dictation mode, only speech beginning with a keyword prefix is treated
    /// as a command; everything else is transcribed as text.
    case dictation

    /// In command mode, all recognised speech is routed to command handlers.
    case command
}

// MARK: - CommandResult

/// The outcome of routing a voice command.
enum CommandResult: Sendable {

    /// The command was recognised and executed successfully.
    case executed(description: String)

    /// The input was not recognised as any command.
    case notRecognized

    /// The input could match multiple commands; disambiguation is needed.
    case ambiguous([String])
}

// MARK: - CommandDomain

/// Organisational grouping for command handlers.
enum CommandDomain: String, Sendable, CaseIterable {
    case navigation
    case editing
    case playback
    case annotations
    case strings
    case ingotOperations
    case appearance
}

// MARK: - CommandHandler

/// A closure that handles a parsed command and returns a result description.
/// Returns `nil` if the handler cannot process this command.
typealias CommandHandler = @Sendable (ParsedCommand) async -> String?

// MARK: - VoiceCommandRouter

/// Routes recognised speech to registered command handlers.
///
/// Supports two modes:
/// - **Dictation mode**: Only speech beginning with a keyword prefix (e.g. "hey vox")
///   is treated as a command.
/// - **Command mode**: All speech is interpreted as commands.
@MainActor
final class VoiceCommandRouter: ObservableObject {

    // MARK: – Configuration

    /// The keyword prefix required to trigger commands in dictation mode.
    /// Set to an empty string to disable the prefix requirement.
    var keywordPrefix: String = "hey vox"

    // MARK: – Published State

    /// The current operating mode.
    @Published var mode: VoiceCommandMode = .dictation

    /// Description of the last executed command.
    @Published private(set) var lastCommandDescription: String?

    /// Whether the router is actively listening for commands.
    @Published private(set) var isActive: Bool = false

    // MARK: – Private State

    /// Registered handlers keyed by command domain.
    private var handlers: [CommandDomain: [CommandType: CommandHandler]] = [:]

    /// Global handler called for any command before domain handlers.
    private var globalPreHandler: ((@Sendable (ParsedCommand) async -> Void))?

    private let logger = Logger(subsystem: "com.voxium.app", category: "VoiceCommandRouter")

    // MARK: – Init

    init() {
        // Initialise empty handler dictionaries for all domains.
        for domain in CommandDomain.allCases {
            handlers[domain] = [:]
        }
    }

    // MARK: – Handler Registration

    /// Registers a command handler for a specific command type and domain.
    ///
    /// - Parameters:
    ///   - commandType: The command this handler processes.
    ///   - domain: The organisational domain of the handler.
    ///   - handler: The closure to execute when the command is recognised.
    func register(
        for commandType: CommandType,
        domain: CommandDomain,
        handler: @escaping CommandHandler
    ) {
        handlers[domain, default: [:]][commandType] = handler
    }

    /// Registers handlers for multiple commands in a domain at once.
    ///
    /// - Parameters:
    ///   - commandHandlers: A dictionary mapping command types to handlers.
    ///   - domain: The domain for all handlers.
    func registerBatch(
        _ commandHandlers: [CommandType: CommandHandler],
        domain: CommandDomain
    ) {
        for (type, handler) in commandHandlers {
            handlers[domain, default: [:]][type] = handler
        }
    }

    /// Sets a global pre-handler invoked before any domain handler.
    ///
    /// Useful for logging, analytics, or UI feedback.
    func setPreHandler(_ handler: @escaping @Sendable (ParsedCommand) async -> Void) {
        globalPreHandler = handler
    }

    // MARK: – Public API

    /// Activates the router, marking it as ready to process commands.
    func activate() {
        isActive = true
        logger.info("Voice command router activated (mode: \(self.mode.rawValue))")
    }

    /// Deactivates the router.
    func deactivate() {
        isActive = false
        logger.info("Voice command router deactivated")
    }

    /// Routes recognised speech text through the command system.
    ///
    /// In dictation mode, the text must begin with the configured `keywordPrefix`
    /// for the command to be processed. In command mode, all text is evaluated.
    ///
    /// - Parameters:
    ///   - text: The recognised speech text.
    ///   - mode: Override the current mode for this invocation. Defaults to the router's mode.
    /// - Returns: A `CommandResult` indicating the outcome.
    func route(text: String, mode: VoiceCommandMode? = nil) async -> CommandResult {
        let activeMode = mode ?? self.mode

        // In dictation mode, check for keyword prefix.
        let commandText: String
        if activeMode == .dictation {
            let lowered = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let prefix = keywordPrefix.lowercased()

            guard !prefix.isEmpty, lowered.hasPrefix(prefix) else {
                return .notRecognized
            }

            commandText = String(text.dropFirst(keywordPrefix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            commandText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard !commandText.isEmpty else {
            return .notRecognized
        }

        // Parse the command.
        guard let parsed = CommandGrammar.parse(input: commandText) else {
            logger.info("Voice command not recognised: \"\(commandText)\"")
            return .notRecognized
        }

        // Invoke pre-handler if set.
        if let preHandler = globalPreHandler {
            await preHandler(parsed)
        }

        // Find and invoke the registered handler.
        let result = await executeHandler(for: parsed)

        switch result {
        case .executed(let description):
            lastCommandDescription = description
            logger.info("Executed command: \(parsed.commandType.rawValue) → \(description)")
        case .notRecognized:
            logger.info("No handler registered for: \(parsed.commandType.rawValue)")
        case .ambiguous(let options):
            logger.info("Ambiguous command: \(options.joined(separator: ", "))")
        }

        return result
    }

    // MARK: – Private: Handler Execution

    /// Searches all domains for a handler matching the parsed command type.
    private func executeHandler(for command: ParsedCommand) async -> CommandResult {
        for domain in CommandDomain.allCases {
            guard let domainHandlers = handlers[domain],
                  let handler = domainHandlers[command.commandType] else {
                continue
            }

            if let description = await handler(command) {
                return .executed(description: description)
            }
        }

        return .notRecognized
    }
}
