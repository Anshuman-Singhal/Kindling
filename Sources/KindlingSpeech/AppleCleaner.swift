import Foundation
import KindlingCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// AI cleanup with Apple's on-device model (macOS 26 with Apple Intelligence on).
/// Nothing to download, runs on this Mac. Falls back to the plain rules when
/// the model isn't available or its answer doesn't look like an edit.
public enum AppleCleaner {
    public enum Status: Equatable, Sendable {
        case available
        case unavailable(String)
    }

    public static var status: Status {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available:
                return .available
            case .unavailable(.appleIntelligenceNotEnabled):
                return .unavailable("Turn on Apple Intelligence in System Settings")
            case .unavailable(.modelNotReady):
                return .unavailable("Apple's model is still downloading")
            case .unavailable(.deviceNotEligible):
                return .unavailable("This Mac can't run Apple's model")
            case .unavailable:
                return .unavailable("Apple's model isn't available")
            }
        }
        return .unavailable("Needs macOS 26")
        #else
        return .unavailable("Needs macOS 26")
        #endif
    }

    /// Polishes text the rules have already cleaned (`TextCleaner.clean`), the same text the live
    /// box shows, so the model only ever tidies and never decides what you took back. Goes line by
    /// line: your line breaks stay, and a line whose answer looks wrong keeps the rules' text.
    /// Nil if the model isn't available or no answer was any good.
    public static func polish(_ cleaned: String, style: String = "", context: AppContext = .other,
                              thorough: Bool = false) async -> String? {
        var lines = cleaned.components(separatedBy: "\n")
        var polished = false
        for (i, line) in lines.enumerated() where SmartCleanup.needsModel(line, style: style, thorough: thorough) {
            // Thorough does best with worked examples (see `Kindling --cleanup-check`).
            guard let result = await run(line, style: style, context: context, thorough: thorough,
                                         strategy: thorough ? .examples : .whole), result.accepted else { continue }
            lines[i] = result.output
            polished = true
        }
        return polished ? lines.joined(separator: "\n") : nil
    }

    /// Ways to ask the model, compared by `Kindling --cleanup-check`.
    public enum Strategy: String, CaseIterable, Sendable {
        /// The whole dictation in one go, rules only.
        case whole
        /// The whole dictation, after worked examples.
        case examples
        /// Piece by piece, rules only.
        case pieces
        /// Piece by piece, each after worked examples.
        case piecesWithExamples = "pieces+examples"
        /// The rules, then the whole dictation after worked examples. What the app does for Thorough.
        case rulesThenExamples = "rules+examples"
    }

    /// The model's answer and whether the safety check took it. Nil if the model
    /// isn't available or failed. With pieces, a piece the check turns away keeps
    /// the plain-rules text, and `accepted` says whether every piece was taken.
    public static func run(_ transcript: String, style: String = "", context: AppContext = .other,
                           thorough: Bool = false, strategy: Strategy = .whole) async -> (output: String, accepted: Bool)? {
        switch strategy {
        case .whole:
            return await once(transcript, style: style, context: context, thorough: thorough, examples: false)
        case .examples:
            return await once(transcript, style: style, context: context, thorough: thorough, examples: true)
        case .rulesThenExamples:
            return await once(TextCleaner.clean(transcript, thorough: thorough),
                              style: style, context: context, thorough: thorough, examples: true)
        case .pieces, .piecesWithExamples:
            var parts: [String] = []
            var all = true
            var anyAnswer = false
            for piece in SmartCleanup.chunks(transcript) {
                let result = await once(piece, style: style, context: context, thorough: thorough,
                                        examples: strategy == .piecesWithExamples)
                if result != nil { anyAnswer = true }
                if let result, result.accepted {
                    parts.append(result.output)
                } else {
                    all = false
                    parts.append(TextCleaner.clean(piece, thorough: thorough))
                }
            }
            return anyAnswer ? (parts.joined(separator: " "), all) : nil
        }
    }

    static func once(_ transcript: String, style: String, context: AppContext, thorough: Bool,
                     examples: Bool) async -> (output: String, accepted: Bool)? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { return nil }
            do {
                var instructions = SmartCleanup.instructions(style: style, thorough: thorough)
                if let note = context.promptNote { instructions += "\n- \(note)" }
                let session = LanguageModelSession(instructions: instructions)
                let options = GenerationOptions(sampling: .greedy)
                let prompt = examples ? SmartCleanup.examplePrompt(for: transcript) : SmartCleanup.prompt(for: transcript)
                let response = try await session.respond(to: prompt, options: options)
                let output = TextCleaner.finish(SmartCleanup.unwrap(response.content))
                return (output, SmartCleanup.accept(input: transcript, output: output, thorough: thorough))
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }

    /// Edit Mode: applies a spoken instruction to selected text. Nil if the model
    /// isn't available or its answer doesn't look like an edit.
    public static func edit(_ text: String, instruction: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { return nil }
            do {
                let session = LanguageModelSession(instructions: SmartCleanup.editInstructions)
                let response = try await session.respond(to: SmartCleanup.editPrompt(text: text, instruction: instruction),
                                                         options: GenerationOptions(sampling: .greedy))
                let output = SmartCleanup.unwrap(response.content)
                return SmartCleanup.acceptEdit(original: text, output: output) ? output : nil
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }
}
