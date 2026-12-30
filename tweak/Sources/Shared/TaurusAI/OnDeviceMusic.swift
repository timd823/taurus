// Apple Intelligence's language model asked what a message wants to hear, for SGAIModel.h: iOS 26 and the iPhones that
// have it. Nothing leaves the phone.
import Foundation
import FoundationModels
import os

@objc(SGOnDeviceMusic)
public final class SGOnDeviceMusic: NSObject {
    private static let log = Logger(subsystem: "spotifyglass", category: "taurusai")

    @objc(available:) public static func available(_ languageTag: String) -> Bool {
        guard #available(iOS 26.0, *) else { return false }
        let model = SystemLanguageModel.default
        let target = Locale.Language(identifier: languageTag)
        return model.availability == .available && model.supportedLanguages.contains { $0.languageCode == target.languageCode }
    }

    @objc(searchesFor:done:) public static func searches(for message: String, done: @escaping ([String]?) -> Void) {
        guard #available(iOS 26.0, *) else {
            DispatchQueue.main.async { done(nil) }
            return
        }
        Task {
            var found: [String]?
            do {
                let session = LanguageModelSession(model: .default, instructions: """
                    You help find music. You get what a listener typed and answer with three short phrases, one to four words \
                    each, that would find playlists of that music on Spotify: genres, moods, moments or decades, worded as \
                    playlists are named. Keep names of artists and genres as they are typed. No whole sentences.
                    """)
                let schema = try GenerationSchema(root: DynamicGenerationSchema(arrayOf: DynamicGenerationSchema(type: String.self),
                                                                                minimumElements: 3, maximumElements: 3), dependencies: [])
                let options = GenerationOptions(sampling: .greedy, maximumResponseTokens: 100)
                found = try await session.respond(to: "The listener typed: " + String(message.prefix(300)), schema: schema, options: options)
                    .content.value([String].self)
            } catch {
                log.error("searches: \(String(describing: error), privacy: .public)")
            }
            let answer = found
            DispatchQueue.main.async { done(answer) }
        }
    }
}
