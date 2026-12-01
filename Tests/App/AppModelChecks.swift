import Foundation

// Runs the real AppModel against the stand-ins in AppModelFakes.swift. `Scripts/check-app-model.sh`
// points it at a scratch data folder and the real model catalog. Each check starts a fresh AppModel.

@main
struct AppModelChecks {
    @MainActor static func main() async {
        var passed = 0
        var failed = false
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "amanuensis-app-model-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        for (index, (name, check)) in checks.enumerated() {
            dataDirectory = root.appendingPathComponent("\(index)")
            setenv(AppDataDirectory.environmentKey, dataDirectory.path, 1)
            do {
                try await check()
                passed += 1
                print("PASS: \(name)")
            } catch {
                print("FAIL: \(name): \(error)")
                failed = true
            }
        }
        if failed { exit(1) }
        print("\(passed) app model checks passed.")
    }

    @MainActor static let checks: [(String, @MainActor () async throws -> Void)] = [
        ("A recording is transcribed, pasted and saved", dictationCompletes),
        ("Sleep while Stop is still closing the file keeps the audio", stopThenSleepKeepsAudio),
        ("Sleep during a History retry keeps the retry's audio", sleepDuringRetryKeepsAudio),
        ("Cancel during a History retry removes the retry's audio", cancelDuringRetryRemovesAudio),
        (
            "Releasing push-to-talk does not end a recording another control started",
            pushToTalkReleaseIsScoped
        ),
    ]

    /// Where the current check's AppModel keeps its data.
    @MainActor static var dataDirectory = URL(fileURLWithPath: "/")

    @MainActor static func dictationCompletes() async throws {
        let model = makeModel()
        model.toggleRecording()
        try await until { model.phase == .recording }
        model.toggleRecording()
        try await until { model.phase == .complete }
        let entry = try require(model.history.first, "History has the recording")
        try expect(entry.finalText == "Hello from the fake speech engine", "final text: \(entry.finalText)")
        try expect(TextDelivery.current?.delivered == [entry.finalText], "The text was pasted once")
        try expect(audioExists(entry, in: model), "The audio is kept")
    }

    @MainActor static func stopThenSleepKeepsAudio() async throws {
        let model = makeModel()
        model.audio.holdsStop = true
        model.toggleRecording()
        try await until { model.phase == .recording }
        // Stop, then sleep before the capture has handed over its file.
        model.toggleRecording()
        try await until { model.audio.isStopping }
        let preserving = Task { await model.preserveUnfinishedRecording() }
        try await until { model.statusMessage == "Saving unfinished work…" }
        try await settle()
        model.audio.finishStop()
        try await finish(preserving)
        let entry = try require(model.history.first, "History has the recording")
        try expect(entry.status == .interrupted, "status: \(entry.status)")
        try expect(audioExists(entry, in: model), "The only audio survives, so Retry can use it")
    }

    @MainActor static func sleepDuringRetryKeepsAudio() async throws {
        let model = makeModel()
        model.toggleRecording()
        try await until { model.phase == .recording }
        model.toggleRecording()
        try await until { model.phase == .complete }
        let original = try require(model.history.first, "History has the recording")
        model.appleSpeech.holdsTranscription = true
        let retrying = Task { await model.retryRecording(original) }
        try await until { model.appleSpeech.isTranscribing }
        // Preservation cancels the held transcription, which ends the retry.
        try await finish(Task { await model.preserveUnfinishedRecording() })
        try await finish(retrying)
        let attempt = try require(model.history.first { $0.id != original.id }, "History has the retry")
        try expect(attempt.status == .interrupted, "status: \(attempt.status)")
        try expect(audioExists(attempt, in: model), "The retry keeps its own audio")
        try expect(audioExists(original, in: model), "The original keeps its audio")
    }

    @MainActor static func cancelDuringRetryRemovesAudio() async throws {
        let model = makeModel()
        model.toggleRecording()
        try await until { model.phase == .recording }
        model.toggleRecording()
        try await until { model.phase == .complete }
        let original = try require(model.history.first, "History has the recording")
        model.appleSpeech.holdsTranscription = true
        let retrying = Task { await model.retryRecording(original) }
        try await until { model.appleSpeech.isTranscribing }
        let attempt = try require(model.history.first { $0.id != original.id }, "History has the retry")
        // Cancel asks for a second press to confirm.
        model.requestCancelRecording()
        model.requestCancelRecording()
        try await finish(retrying)
        try await until { model.phase == .idle }
        try expect(!model.history.contains { $0.id == attempt.id }, "The retry's row is gone")
        try expect(!audioExists(attempt, in: model), "No audio is left without a row")
        try expect(audioExists(original, in: model), "The original keeps its audio")
    }

    @MainActor static func pushToTalkReleaseIsScoped() async throws {
        let model = makeModel()
        // A recording started from the button or menu.
        model.toggleRecording()
        try await until { model.phase == .recording }
        shortcuts().onPushToTalk(false)
        try await settle()
        try expect(model.phase == .recording, "phase after a stray release: \(model.phase)")
        model.toggleRecording()
        try await until { model.phase == .complete }
        // A recording the toggle shortcut started survives a push-to-talk press and release.
        shortcuts().onToggle()
        try await until { model.phase == .recording }
        shortcuts().onPushToTalk(true)
        shortcuts().onPushToTalk(false)
        try await settle()
        try expect(model.phase == .recording, "phase after push-to-talk: \(model.phase)")
        // A recording push-to-talk started still ends on release.
        model.toggleRecording()
        try await until { model.phase == .complete }
        shortcuts().onPushToTalk(true)
        try await until { model.phase == .recording }
        shortcuts().onPushToTalk(false)
        try await until { model.phase == .complete }
    }

    // MARK: Helpers

    /// A fresh AppModel that dictates in English, which the speech stand-in transcribes, whatever the
    /// Mac's language.
    @MainActor static func makeModel() -> AppModel {
        let model = AppModel()
        model.settings.dictationLanguage = .english
        return model
    }

    /// Waits for a task, failing instead of hanging if it does not end.
    @MainActor static func finish(_ task: Task<Void, Never>) async throws {
        var done = false
        Task {
            await task.value
            done = true
        }
        try await until { done }
    }

    @MainActor static func audioExists(_ entry: RecordingEntry, in model: AppModel) -> Bool {
        guard let name = entry.audioFileName else { return false }
        let url = dataDirectory.appendingPathComponent("Recordings").appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path)
    }

    @MainActor static func shortcuts() -> GlobalShortcuts { GlobalShortcuts.current! }

    /// Lets queued main-actor work run.
    @MainActor static func settle() async throws {
        for _ in 0..<50 { await Task.yield() }
        try await Task.sleep(for: .milliseconds(50))
    }

    @MainActor static func until(_ condition: () -> Bool, timeout: Duration = .seconds(5)) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            guard ContinuousClock.now < deadline else { throw Failure("Timed out waiting") }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    static func expect(_ condition: Bool, _ message: String) throws {
        if !condition { throw Failure(message) }
    }

    static func require<T>(_ value: T?, _ message: String) throws -> T {
        guard let value else { throw Failure(message) }
        return value
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }
}
