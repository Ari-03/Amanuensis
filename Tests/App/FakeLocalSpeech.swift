import Foundation

// Stands in for the LocalSpeech package in `Scripts/check-app-model.sh`, so the real AppModel compiles
// without MLX. The checks transcribe with the fake Apple Speech engine, so nothing here is called.

public actor LocalSpeechEngine {
    public init() {}
    public nonisolated func cancel() {}
    public func prepare(modelDirectory: URL, family: String) async throws {}
    public func transcribe(
        audioURL: URL, modelDirectory: URL, family: String, language: String?
    ) async throws -> SpeechTranscript { SpeechTranscript(text: "", seconds: 0) }
    public func unload() async {}
}

public struct SpeechTranscript: Sendable, Equatable {
    public var text: String
    public var seconds: Double
    public init(text: String, seconds: Double) {
        self.text = text
        self.seconds = seconds
    }
}

public final class LiveTranscription: Sendable {
    public enum Update: Sendable {
        case committed(String)
        case discarded
    }

    public init(
        engine: LocalSpeechEngine, modelDirectory: URL, family: String, language: String?,
        sampleRate: Double, onUpdate: @escaping @Sendable (Update) -> Void
    ) {}
    public func append(pcm16 samples: UnsafeBufferPointer<Int16>) {}
    public func begin(after preparation: Task<Void, Never>?) {}
    public func finish(audioURL: URL) async throws -> SpeechTranscript {
        SpeechTranscript(text: "", seconds: 0)
    }
    public func cancel() {}
    public func wait() async {}
}
