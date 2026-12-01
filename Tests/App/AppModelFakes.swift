import AppKit
import Foundation
import Observation
import SwiftUI

// Stand-ins for the hardware, system and network services the real AppModel creates, for
// `Scripts/check-app-model.sh`. Each one has the members AppModel uses, and the capture and shortcuts
// fakes let a check drive a recording the way the microphone and keyboard would.

/// A microphone that writes a placeholder file on start and finishes its file only when the check says.
@MainActor @Observable
final class AudioCapture {
    private(set) var devices = [MicrophoneDevice(id: "fake", name: "Fake microphone", isConnected: true)]
    private(set) var selectedDeviceName = "Fake microphone"
    private(set) var level = 0.0
    private(set) var spectrum = AudioSpectrum.silence
    private(set) var duration = 0.0
    var onInterruption: (@MainActor (String) -> Void)?
    nonisolated static let sampleRate = 48_000.0
    static var access: MicrophoneAccess { .granted }
    static func requestAccess() async -> Bool { true }

    /// While true, `stop` waits for `finishStop`, as the real capture does while it closes the file.
    var holdsStop = false
    private(set) var outputURL: URL?
    private var stopWaiters: [CheckedContinuation<CapturedAudio, any Error>] = []

    func refreshDevices() {}

    func start(
        preferences: [MicrophonePreference], outputURL: URL,
        samples: (@Sendable (UnsafeBufferPointer<Int16>) -> Void)? = nil
    ) async throws {
        try Data("RIFF".utf8).write(to: outputURL)
        self.outputURL = outputURL
    }

    func stop() async throws -> CapturedAudio {
        guard let outputURL else { throw CancellationError() }
        guard holdsStop else {
            self.outputURL = nil
            return CapturedAudio(url: outputURL, duration: 1)
        }
        return try await withCheckedThrowingContinuation { stopWaiters.append($0) }
    }

    /// Hands the finished file to every waiting `stop`. After that the file is no longer the capture's.
    func finishStop() {
        let waiters = stopWaiters
        stopWaiters = []
        for waiter in waiters {
            if let outputURL {
                waiter.resume(returning: CapturedAudio(url: outputURL, duration: 1))
            } else {
                waiter.resume(throwing: CancellationError())
            }
        }
        if !waiters.isEmpty { outputURL = nil }
    }

    /// Discards the recording and its file, as the real capture does.
    func cancel() {
        if let outputURL { try? FileManager.default.removeItem(at: outputURL) }
        outputURL = nil
        finishStop()
    }

    func cancelAndWait() async { cancel() }
}

@MainActor @Observable
final class AppleSpeechEngine {
    private(set) var locales: [String: Locale]? = ["en": Locale(identifier: "en_US")]
    private(set) var readyLanguages: Set<String> = ["en"]
    var transcript = "hello from the fake speech engine"
    /// While true, `transcribe` waits for `finishTranscription` or `cancel`.
    var holdsTranscription = false
    var isTranscribing: Bool { pending != nil }
    private var pending: CheckedContinuation<String, any Error>?
    func checkReadiness() async throws {}
    func prepare(language code: String, keeping: Set<String>) async throws {}
    func transcribe(url: URL, language code: String) async throws -> String {
        guard holdsTranscription else { return transcript }
        return try await withCheckedThrowingContinuation { pending = $0 }
    }
    func finishTranscription() {
        pending?.resume(returning: transcript)
        pending = nil
    }
    func cancel() {
        pending?.resume(throwing: CancellationError())
        pending = nil
    }
}

@MainActor @Observable
final class ModelLibrary {
    let models: [ModelDescriptor]
    var inUseModelIDs: Set<String> = []
    private(set) var installations: [String: ModelInstallation] = [:]
    private(set) var installedModelIDs: Set<String> = []

    init(rootURL: URL, installations: [ModelInstallation], onChange: @escaping ([ModelInstallation]) -> Void)
    {
        let catalog = ProcessInfo.processInfo.environment["AMANUENSIS_MODEL_CATALOG"] ?? ""
        models = try! ModelDescriptor.catalog(from: Data(contentsOf: URL(fileURLWithPath: catalog)))
    }

    func refreshInstalledModels() {}
    func install(_ model: ModelDescriptor) async throws {}
    func remove(_ model: ModelDescriptor) throws {}
    func localURL(for modelID: String) -> URL? { nil }
}

@MainActor @Observable
final class AppUpdater {
    var isInstalling = false
    func startAutomaticChecks() {}
}

@MainActor
final class S1MiniRunner {
    static var isAvailable: Bool { true }
    func clean(text: String, modelURL: URL, mode: DictationMode) async throws -> String { text }
    func cancel() {}
    func unload() async {}
}

enum DeliveryOutcome: Equatable {
    case commandPosted(app: String)
    case copied
    case accessibilityRequired
    case held(String)
    var message: String { "delivered" }
}

@MainActor
final class TextDelivery {
    /// The instance the current AppModel made.
    static var current: TextDelivery?
    init() { Self.current = self }
    static var isAccessibilityTrusted: Bool { true }
    static func requestAccessibility() {}
    private(set) var delivered: [String] = []
    func deliver(text: String) -> DeliveryOutcome {
        delivered.append(text)
        return .commandPosted(app: "Fake app")
    }
    func copy(text: String) -> Bool { true }
}

/// Keeps the callbacks AppModel registers, so a check can press and release shortcuts.
@MainActor
final class GlobalShortcuts {
    /// The instance the current AppModel made.
    static var current: GlobalShortcuts?
    init() { Self.current = self }
    private(set) var registrationErrors: [String] = []
    var onToggle: () -> Void = {}
    var onToggleHoldEnd: () -> Void = {}
    var onPushToTalk: (Bool) -> Void = { _ in }

    func setBindings(
        toggle: ShortcutBinding, holdsToRecord: Bool = false, pushToTalk: ShortcutBinding?,
        changeMode: ShortcutBinding?, pasteLast: ShortcutBinding? = nil, onToggle: @escaping () -> Void,
        onToggleHoldEnd: @escaping () -> Void = {}, onPushToTalk: @escaping (Bool) -> Void,
        onChangeMode: @escaping () -> Void, onPasteLast: @escaping () -> Void = {},
        onCancel: @escaping () -> Void, modeBindings: [UUID: ShortcutBinding] = [:],
        onModeRecording: @escaping (UUID) -> Void = { _ in }, onInterruption: (() -> Void)? = nil
    ) -> Bool {
        self.onToggle = onToggle
        self.onToggleHoldEnd = onToggleHoldEnd
        self.onPushToTalk = onPushToTalk
        return true
    }

    func setRecordingActive(_ active: Bool) {}
}

@MainActor
final class RecorderPanelController {
    var onPlacementChanged: ((RecorderPlacement) -> Void)?
    var onDraggingChanged: ((Bool) -> Void)?
    func show(content: AnyView, style: RecorderStyle, placement: RecorderPlacement?) {}
    func hide() {}
    func resize(to size: NSSize) {}
    func showPreview(_ text: String?) {}
    func followDisplay(containing point: NSPoint) {}
    func updateDrag(translation: CGSize) {}
    func finishDrag(at mouse: NSPoint) {}
    func cancelDrag() {}
}

struct RecorderView: View {
    init(model: AppModel) {}
    var body: some View { EmptyView() }
}

@MainActor
final class PlaybackController {
    private(set) var restorationError: String?
    func begin(_ behavior: PlaybackBehavior) throws {}
    func end() {}
}

@MainActor
final class CloudProviders {
    init(
        allowCloud: @escaping @MainActor () -> Bool,
        compatibleBaseURL: @escaping @MainActor () -> String? = { nil }
    ) {}
    func cancel() {}
    func transcribe(
        audioURL: URL, model: ModelDescriptor, language: SpeechLanguage, vocabulary: [VocabularyEntry]
    ) async throws -> String { "" }
    func clean(
        text: String, model: ModelDescriptor, mode: DictationMode, vocabulary: [VocabularyEntry]
    ) async throws -> String { text }
    func validate(
        provider: ModelFamily, modelID: String, server: URL? = nil, key: String? = nil
    ) async throws -> String { "" }
    func listModels(provider: ModelFamily, server: URL? = nil, key: String? = nil) async throws -> [String] {
        []
    }
}

/// No Keychain: the checks use no API providers.
enum CredentialStore {
    static func set(_ value: String, for provider: ModelFamily, server: URL? = nil) throws {}
    static func get(for provider: ModelFamily, server: URL? = nil) throws -> String? { nil }
    static func remove(for provider: ModelFamily) throws {}
}

enum ModelCatalog {
    static func recommendedSpeech(for language: SpeechLanguage) -> ModelDescriptor? { nil }
}
