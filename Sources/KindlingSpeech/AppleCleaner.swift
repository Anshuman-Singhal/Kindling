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

    /// Returns cleaned text, or nil if the model isn't available or gave a bad answer.
    public static func clean(_ transcript: String, style: String = "", context: AppContext = .other,
                             thorough: Bool = false) async -> String? {
        guard let result = await run(transcript, style: style, context: context, thorough: thorough),
              result.accepted else { return nil }
        return result.output
    }

    /// The model's answer and whether the safety check took it. Nil if the model
    /// isn't available or failed. Used by `clean` and by `--cleanup-check`.
    public static func run(_ transcript: String, style: String = "", context: AppContext = .other,
                           thorough: Bool = false) async -> (output: String, accepted: Bool)? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { return nil }
            do {
                var instructions = SmartCleanup.instructions(style: style, thorough: thorough)
                if let note = context.promptNote { instructions += "\n- \(note)" }
                let session = LanguageModelSession(instructions: instructions)
                let options = GenerationOptions(sampling: .greedy)
                let response = try await session.respond(to: SmartCleanup.prompt(for: transcript), options: options)
                let output = SmartCleanup.unwrap(response.content)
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
