# Amanuensis

A native macOS dictation app with local speech recognition, optional transcript cleanup, and your own API keys. Compatible downloaded models have no subscription or usage quota.

The Release app builds and its signature verifies. Packaged Whisper-to-S1-mini processing passed with network access denied. This remains a development build: live microphone capture, system audio, cross-app insertion, and real API calls still need validation. See [implementation status](docs/implementation-status.md) for the evidence and remaining work.

## Download

Download an `Amanuensis-<version>-arm64.dmg` from [GitHub Releases](https://github.com/Ari-03/Amanuensis/releases). It requires an Apple Silicon Mac running macOS 26 or later. Open the DMG, drag Amanuensis to Applications, eject the disk, and launch the installed app. Models download separately.

Nightlies are marked **Pre-release** and publish after each successful merge build on `main`. The newest 30 nightlies remain available. Stable releases appear when a maintainer tags a tested version; the [latest stable release](https://github.com/Ari-03/Amanuensis/releases/latest) link becomes available after the first stable is published. If the Releases list is empty, the first successful nightly has not published yet.

The `.sig` beside each DMG lets the app verify automatic updates; you only need to download the DMG. Releases from `0.2.0-nightly.39` on are signed with Developer ID and notarized by Apple. Earlier ones were ad-hoc signed, so macOS may block them.

## Build and run

Requirements:

- An Apple Silicon Mac running macOS 26 or later.
- Full Xcode with a Swift 6.3 or newer toolchain and the Metal Toolchain component installed. The app uses Swift 6 language mode.
- CMake for building the bundled S1-mini helper.
- [uv](https://docs.astral.sh/uv/) for the local HTTP server used by the updater smoke check.
- Internet access for the initial dependency fetch and model downloads.

From the repository root:

```sh
xcodebuild -version
xcrun swift --version
cmake --version
Scripts/build.sh
open artifacts/Amanuensis.app
```

`Scripts/build.sh` builds the Release app for arm64, copies it to `artifacts/Amanuensis.app`, and verifies its ad-hoc signature. Dependency sources and build products are not committed. If the build reports a missing Metal compiler, install Xcode's Metal Toolchain component before retrying.

The verified development artifact is approximately 59 MB, excluding downloaded model files. On this development Mac, Whisper Tiny, Parakeet V2, Cohere Transcribe, and S1-mini are already imported into the app. Its saved configuration uses Parakeet V2 for speech. A fresh installation still defaults to Apple Speech as described below.

For development in Xcode, open `Amanuensis.xcodeproj`, select the Amanuensis scheme, and build or run. The build phase fetches the pinned llama.cpp source and builds the S1-mini helper automatically, then reuses CMake's incremental build cache. No generated helper binary needs to be copied between checkouts. CMake installed through Homebrew or its standard macOS app is found even when Xcode is launched from Finder. The first helper build needs internet access and takes longer. Swift Package Manager at the repository root builds the core test target, not the complete macOS app.

## DMG and automated builds

```sh
Scripts/package-dmg.sh
```

This builds the Release app and creates `artifacts/Amanuensis-0.2.0-arm64.dmg` with an Applications shortcut and installation instructions. The version comes from the app's Xcode marketing version; CI overrides it for nightlies and tagged releases as described under Updates. The script verifies the disk image, mounts it read-only, checks the app and helper signatures, and prints the SHA-256 digest in the build log. To package an app you have already built, use `Scripts/package-dmg.sh --skip-build`; rebuild first if the source has changed.

Open the DMG, drag Amanuensis to Applications, eject the disk, and launch the installed app. It requires Apple Silicon and macOS 26 or later. Downloaded models and your personal data are not included.

The [macOS workflow](.github/workflows/macos.yml) runs the existing checks and builds a DMG for every pull request to `main` and every push to `main`. It also supports manual runs from GitHub Actions. Successful main push builds publish a signed nightly to Releases at that run's exact commit. PR and manual runs only produce build artifacts. Each main run keeps its own place even when several PRs merge close together; superseded PR builds are canceled.

Build artifacts remain available for 30 days from the run's **Artifacts** section on the [Actions page](https://github.com/Ari-03/Amanuensis/actions/workflows/macos.yml). Use Releases for installing the app and receiving updates. A failed build, updater check, or signing verification does not publish a release.

CI uses an Apple Silicon `macos-26` runner with Xcode 26.6, checks the Metal compiler, and installs Apple's Metal Toolchain component if needed. Swift dependencies use the committed `Package.resolved`; the helper source is pinned and checksum-verified. See GitHub's [runner inventory](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md).

CI caches Xcode's `DerivedData` to reuse downloaded dependencies and compiled code. Each run still builds the app and verifies the DMG. Caches are isolated by runner image, architecture, and Xcode version. Restoration prefers matching dependency/build settings, then falls back to an earlier build with the same toolchain; Xcode rebuilds changed inputs and resolves the committed dependency versions. A cache miss performs a full build. The first build on `main` populates a cache that later PRs can reuse; GitHub prevents `main` from restoring PR caches. Older caches are automatically evicted under GitHub's [cache storage and access rules](https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching).

Nightly and stable releases are signed with Developer ID and notarized, using the secrets described in [release signing](docs/release-signing.md). Local, pull request, and manual builds stay ad-hoc signed, so macOS may block a downloaded copy. For one you trust, follow [Apple's instructions for opening an app from an unidentified developer](https://support.apple.com/en-us/102445).

The repository's `main` protection requires pull requests, the **Checks** and **Build DMG** jobs, an up-to-date branch, and resolved review conversations. It blocks force pushes and branch deletion and applies to administrators too. Required reviewer approvals stay at zero so a sole maintainer can merge their own PR after CI passes. GitHub stores these settings outside the repository, under **Settings → Branches**.

## Updates

The app checks GitHub Releases for newer builds. **Settings → Updates** shows the installed version, a **Stable** or **Preview** channel picker, an automatic-check toggle, and **Check now**. The app menu also has **Check for Updates…**. Automatic checks run shortly after launch and every six hours. Stable receives only full releases. Preview receives nightlies, other prereleases, and stable releases, choosing the newest version. A fresh nightly install starts on Preview; existing saved channel choices are preserved. Select Preview on an existing `0.1.0` install to receive nightlies. Switching a newer nightly to Stable waits for a newer stable release and does not downgrade the app.

When a newer version exists on the chosen channel, the app downloads its disk image, verifies the Ed25519 signature published beside it, and shows **Restart to update** on Home, in Settings, and in the menu-bar menu. Installing mounts the image, copies the app next to the running bundle, verifies its code signature and version, clears quarantine, swaps the bundles, and relaunches. Installing is blocked while recording, and it fails with an explanation if the app runs from a read-only or translocated location. A rejected signature discards the download. Updating from an ad-hoc signed build may mean granting Accessibility access again. Updates between Developer ID builds are expected to keep it; see [release signing](docs/release-signing.md#updating-existing-installs).

## Publishing releases

`MARKETING_VERSION` in the Xcode project is the next stable target. Main builds append `-nightly.<workflow-run-number>`, for example `0.2.0-nightly.123`. The same version appears in the release tag, DMG filename, and app bundle. Re-running a failed workflow keeps its version. Nightlies are prereleases and never replace the Latest stable release.

To publish a stable release, verify that the tested main commit has the intended `MARKETING_VERSION`, then tag that commit. For example, when the tested tip of main has version `0.2.0`:

```sh
git fetch origin main --tags
git tag -a v0.2.0 origin/main -m "Amanuensis 0.2.0"
git push origin v0.2.0
```

The [release workflow](.github/workflows/release.yml) rejects a tag whose base version differs from the project or whose commit is outside main's history. It runs checks, builds the DMG with the tag's version, signs and notarizes it with Developer ID if the secrets are set, verifies the updater, signs the DMG for the updater, and publishes a release. The newest stable version becomes Latest. Stable release notes compare against the previous stable tag, including changes made across intervening nightlies. Tags such as `v0.2.0-preview.1` remain available for deliberate prereleases; `-nightly.*` tags are reserved for the main workflow.

After publishing a stable release, merge a PR advancing `MARKETING_VERSION` to the next target, for example `0.2.1`, before further development. PR checks reject a development base at or below the newest published stable. This keeps the update sequence ordered:

```text
0.1.0 < 0.2.0-nightly.123 < 0.2.0-nightly.124 < 0.2.0 < 0.2.1-nightly.125
```

Publication assembles the DMG and its `.sig` in a draft before making the release public. If an upload fails, rerun the failed workflow to finish the draft. A retry verifies an already published release and leaves its files intact. Fix a bad published build with a newer version; do not move its tag or replace its assets. Only automatic nightlies participate in retention cleanup; stable and manually tagged preview releases remain available.

The updater ignores drafts and releases without both matching assets. Publishing a stable version rebuilds the app with that stable version; changing a nightly release's title or prerelease flag alone is insufficient.

Update signing is already configured for this repository. For a new repository only, generate a key pair, keep the private key out of the repository, and add it as the `AMANUENSIS_UPDATE_PRIVATE_KEY` repository secret:

```sh
xcrun swift Scripts/update-key.swift generate ~/.config/amanuensis/update-signing-key
gh secret set AMANUENSIS_UPDATE_PRIVATE_KEY < ~/.config/amanuensis/update-signing-key
```

The command prints the public key, which belongs in `BuildSupport/Info.plist` under `AmanuensisUpdatePublicKey`. Installed apps only accept updates signed with the matching private key, so replacing the key strands existing installations until they update manually. The same script signs and verifies files; the workflow verifies each DMG against the public key inside the built app before publishing. Builds without a repository or public key in their Info.plist show that updates are unavailable. Speech smoke runs never check for updates.

## First recording

On first launch, Home shows a setup checklist with three steps:

1. **Microphone.** **Allow** shows the macOS prompt. If access was denied, **Open System Settings** goes to the microphone privacy pane. If an organization or Screen Time manages microphone access, the step says so. When allowed, the step shows the microphone that will be used. Open **Sound** to order microphones and turn off inputs you never want used.
2. **A speech model.** Done when the current mode's speech model can record in its language. **Prepare Apple Speech** lets macOS download the assets for that language. **Download and use** fetches a local model for the language, Parakeet TDT 0.6B V2 for English (2.47 GB), Parakeet V3 for its 25 European languages, else Whisper large-v3-turbo, with byte progress and Cancel. When it finishes, every mode still on Apple Speech whose language it handles switches to it. Other models are in **Models**.
3. **Text insertion.** **Allow** opens Accessibility settings so text can be pasted into other apps. **Skip** keeps results on the clipboard for you to paste with ⌘V.

A fourth, optional step, **Cleanup**, names the modes that use a cleanup model and offers two ways to get one: download S1-mini, which runs on this Mac, or set up an API, which sends transcript text to its provider and needs **Require local processing** turned off. Connecting an API turns on cleanup for modes that already chose it. Other modes use it only after you choose **Use … for** them. The step names only the modes still without working cleanup, and is not shown once there are none or after **Not now**. It never holds up setup; if it is still open when the checklist closes, it stays on Home as a card.

The checklist closes when the first two steps are done and the third is done or skipped, or when you choose **Hide setup**. It is not shown if you have recorded before. Permission changes made in System Settings show up when you return to the app. After setup, Home still shows cards for Apple Speech preparation and Accessibility if they stop being ready; the Accessibility card stays hidden if you chose Skip, and the pill still offers **Allow paste** after each dictation.

Message, Mail, Notes, and Meeting clean up with S1-mini, which is not installed at first. Until it is, they still record and give you the plain transcript: the pill says **(no cleanup)** with **Open Modes**, and Home and History say why cleanup was skipped. The same goes for a mode whose cleanup API has no key or server. Nothing is sent to another provider instead, and a mode whose API **Require local processing** refuses stays blocked. Wherever you choose a mode (Home, the recorder, the menu bar, and Modes), a mode that cannot record yet says what it needs, such as **Needs Apple Speech**, one that records without its cleanup says so, such as **Cleanup needs S1-mini**, and both stay selectable. In the mode editor, the speech and cleanup pickers list every model, grouped as ready to use, needs download (with its size), and needs an API key or setup; a speech model that cannot transcribe the mode's language is marked. Choosing a model that needs a download shows a **Download** row with its size, byte progress, Cancel, and any error; an API model without a key points to Models. Message uses casual cleanup, Mail uses polished cleanup, and Notes and Meeting use lists. Custom starts without cleanup. Meeting also captures system audio and keeps its output in History without auto-pasting.

To record, press **⌥⌘Space**, then press it again to finish. The text goes into the field that has focus when it is ready, so you can start in one place and finish in another. If you move while transcription or cleanup runs, the text follows you. Escape asks for confirmation; press Escape again within five seconds to discard the transcription. Recording continues while the prompt is open. Choose **Keep going** or wait for the prompt to close to dismiss it. Cancel buttons use the same confirmation. The shortcut can be edited on Home or in Settings.

**Settings → Keyboard shortcuts → Hold to record** lets the same shortcut also work while held. A press shorter than 300 ms still starts or finishes a recording. Hold it longer and the recording ends when you let go; letting go before recording has started cancels it. It is off at first, because without it a long press starts a recording that continues after you let go. It needs a shortcut with a key; to hold only modifiers, use Push to talk, which stays a separate shortcut. Mode shortcuts always toggle.

Completed transcripts appear in **History**, with Original and Result views. With automatic paste enabled, the transcript is also copied to your clipboard, replacing its previous contents. If the focused field is not one Amanuensis can verify, or the editor does not accept the paste, press **⌘V** yourself. The transcript stays on the clipboard after a paste attempt until you copy something else. Cleanup failure preserves the original transcript in History and does not automatically insert it. The pill offers **Paste original**, which sends the original transcript, with filler removal and vocabulary corrections applied, to the field that has focus when you click. It uses the same focus check and clipboard fallback as automatic paste. While cleanup runs, the pill shows **Skip** and a cancel button, and hovering does not move them. **Skip** stops cleanup and delivers the original transcript the same way a mode without cleanup would; History notes that cleanup was skipped. A mode's **Remove um, uh and similar fillers** switch, off at first, leaves hesitations such as um, uh, erm and hmm out of English results. It runs before cleanup, so it never touches a cleanup model's output, and it does nothing when the mode's language is not English or is detected. Words such as "like" and "so" stay, and so does anything uncertain: "uh-huh", a capitalized "Um" with no comma or period after it, a filler touching a dash or quote, one after a number, and any spelling or sounds-like text in Vocabulary. Original in History keeps every word. **Vocabulary** saves how names and terms are spelled. A spelling corrects the same letters in any capitalization, run together or hyphenated, so "Marimo Hub" also fixes "marimo hub" and "Marimohub". When a model writes something else, such as "Mirimo Hub", add that text from History's Result as what the entry sounds like; it matches the same way. Corrections apply once to the finished text, after cleanup, with every model, and a History retry uses the current list. **Copy last transcript** in the menu-bar menu copies the newest transcript in History. **Settings → Keyboard shortcuts → Paste last transcript** sets a shortcut, unset at first, that pastes the newest finished transcript into the field that has focus, with the same focus check, clipboard fallback and pill message as automatic paste. Its History entry does not change. It skips recordings that ended without a result, and does nothing while a recording is in progress or processing.

The recorder rests as a small bar and expands while recording or processing. Hover while idle to choose a mode or start recording with the microphone button. While recording, the pill shows the active mode (which automatic app modes may have chosen) and the elapsed time; Notch shows only the mode's icon. During recording, the bars show microphone frequencies from low on the left to high on the right. Louder sounds raise the bars, and silence returns them to dots. Processing labels display in full. With a local model, Home and Mini show the text transcribed so far while you record; Mini puts the last line or two beside the pill, on the side facing the middle of the screen. It is a preview of the raw text: nothing is inserted until you stop, and cleanup may change it. **Settings → Appearance → Show text while recording** turns the Mini preview off. Notch and Hidden never show it.

When a job ends, the pill says how: for example **Inserted in Mail**, **Copied. Press ⌘V**, **Saved to History**, or **No speech detected**. These close after two seconds; hovering the pill keeps them open. Failures such as **Needs Apple Speech** or **Cleanup failed** stay, with one action (Open Models, Paste original, Show in History, and so on) and a dismiss button, until you use one or start another recording. Hidden shows nothing for successes and shows failures and skipped cleanup in a temporary floating pill, as Notch does, because failure actions need more room than the menu bar can guarantee. VoiceOver announces failures, skipped cleanup and the paste-permission hint.

**Mini** is a floating pill. Drag it, including across displays, to reveal 17 screen positions, then release to snap to the highlighted position. These positions are also available in **Settings → Appearance → Screen position**, which appears only for Mini. Its placement is saved. Top and bottom positions sit eight points inside the available screen edge and expand inward, clear of the menu bar and Dock.

Starting a recording moves the controls to the display containing the mouse pointer, keeping Mini's chosen position on that display. They stay there through recording and processing, even if the pointer moves elsewhere.

**Notch** stays inside the menu bar, beside the camera or centered when there is no camera cutout. Before the first recording, it uses the MacBook display or the primary display. Its controls expand horizontally within the menu bar. It ignores saved Mini positions and cannot be dragged. Switching styles preserves Mini's saved position.

Shortcuts can also use two or more modifier keys without a letter or space, such as **⌥⌘**. Press and release the combination to toggle recording. Modifier-only push-to-talk starts after a brief hold and finishes when a modifier is released. Typing another key cancels a modifier gesture. These shortcuts need Accessibility access to work in other apps; ordinary key shortcuts do not.

Automatic paste requires **System Settings → Privacy & Security → Accessibility → Amanuensis**. If permission is missing, the transcript is still copied to the clipboard, and the pill shows **Copied. Press ⌘V** with **Allow paste**, which opens Accessibility settings. Like other results, it closes after two seconds and does not appear with Hidden selected. Before recording, hovering the pill also shows an orange warning that opens the same settings. After granting access, focus your text field and start a new recording.

Grant access to the copy of Amanuensis you are running. Development builds use ad-hoc signing, so an older build's Accessibility entry may not authorize a freshly rebuilt copy. The app checks both Accessibility trust and permission to send the paste keystroke. Compatible editors can support replacing selected text even when replacing their entire value is unavailable.

Normal quit and system sleep preserve unfinished audio and text for recovery. Confirming cancellation discards the active recording. Confirmation temporarily uses a floating panel so the full prompt stays visible, including with Notch or Hidden selected. Your recorder style is restored when the prompt closes. Deleting an active recording from History uses its existing Delete confirmation.

**Require local processing** starts enabled. To use OpenAI or Groq transcription, or OpenAI or Claude cleanup, configure the provider in Models, select it in a mode, and turn off that restriction in Settings. Credentials are stored in macOS Keychain. Testing a provider queries model metadata; it does not upload audio or transcript text. API transcription uploads a 16 kHz mono copy of the recording, so up to 13 minutes fit in the providers' 25 MB limit; the saved recording stays as it was. API transcription and cleanup receive your vocabulary spellings as hints; what an entry sounds like stays on this Mac.

**OpenAI-compatible** rows work with any server that speaks the OpenAI HTTP dialect, such as OpenRouter, Fireworks, or an LM Studio or Ollama server: transcription through `POST {base}/audio/transcriptions` and cleanup through `POST {base}/chat/completions`, with the same language, vocabulary and cleanup instructions as the other providers. Enter a base URL, an optional key, and a model ID for each row. The address must use `https`, except `http` to this Mac (`localhost`, `127.x.x.x`, `::1`). A key is sent only to the address it was saved with; saving a new address removes the old key unless you enter one. Such a server always counts as an API for Require local processing, even on this Mac. The OpenAI, Groq, Claude and compatible sheets list the server's `GET /models` IDs beside the model field, which still takes a typed ID when the list fails or is empty.

Meeting capture also needs the macOS screen/system-audio recording permission. Speaker identification is not implemented.

**Playback while recording** can lower or mute outputs with writable macOS volume controls, including devices that expose virtual main volume. Some display and digital audio outputs have no such control. If adjustment is unavailable, the error names the output so you can choose Keep playing or switch outputs. Playback restores when capture ends, while preserving volume changes you make during recording.

## Languages

**Settings → Dictation language** sets the language modes record in. On a fresh install it starts as the Mac's preferred language when some speech model handles it, else English. Configurations saved by earlier releases keep English. Each mode can override it in the mode editor's **Language** picker, which lists the languages its speech model handles. **Detect automatically** appears only for models that can detect the language: Parakeet V3 and Ultra, Qwen3-ASR, Nemotron 3.5 ASR and the API rows. Apple Speech, Whisper, Cohere Transcribe and Moonshine need a chosen language. The pinned MLX Whisper has no detection pass, and it produced garbage when asked to detect.

The language is fixed on the recording when it starts, so a History retry uses it again. If the mode's speech model cannot handle the language, recording does not start. The pill shows, for example, **Parakeet TDT 0.6B V2 can't do French** with **Open Modes**. The same marker appears wherever a mode is chosen, and the mode editor explains it and offers a ready model that can. S1-mini cleanup is English only; the editor warns when a mode pairs it with another language but still records. API cleanup is told to reply in the transcript's language unless a Custom mode's instructions say otherwise.

Apple Speech prepares each language separately, and you can keep dictating in a ready language while another downloads. macOS lets an app keep five Apple Speech languages; preparing a sixth releases one that neither Settings nor any mode uses, and if all five are in use, the system's "Too many allocated locales" error is shown. Where macOS has several regions for a language, the app keeps the one already installed, then follows your preferred languages.

## Models and data

**Models** has Speech and Cleanup tabs, filters for All, Downloaded, On this Mac and API, a language filter for speech, and three orders: catalog, smallest download, and fastest on this Mac. Each row shows a factual summary, its languages, size, where it runs, and which modes use it. A ready model has **Use in mode**, which refuses a mode whose language the model cannot transcribe, and speech models have **Try it**, which records with that model alone (no cleanup, no paste, the Settings language), shows the transcript and its timing in the row, and saves it to History like any recording. Speed appears only after this Mac has transcribed a recording of 5 seconds or more with the model since it was installed. It is the total transcription time over the total audio of its ten newest such recordings, leaving out recordings with no speech, for example "30 s of audio in 1.4 s on this Mac". For an API model the time includes the upload and the provider, so it reads "30 s of audio in 3.7 s, including network time". A dropped connection during a download resumes the current file with an HTTP Range request, up to four attempts; if it still fails, **Retry** continues from the bytes already downloaded until the app quits, and **Discard** deletes them. Before install, every file is checked against its listed size, and against its SHA-256 where the hub publishes one, which it does for the large weight files but not for small files such as configuration.

The catalog is `Amanuensis/Models/ModelCatalog.json`, decoded once at launch; a missing or broken file stops the app with the reason. Its download sizes and language lists come from publisher metadata, recorded in [model catalog sources](docs/research/model-catalog-sources.md). The local speech catalog contains twelve Whisper checkpoints and an 8-bit large-v3-turbo, Parakeet V2, V3 and Ultra, Cohere Transcribe, Moonshine Tiny and Base (English), Qwen3-ASR 0.6B and 1.7B (30 languages including Chinese, Japanese and Korean) and Nemotron 3.5 ASR 0.6B (35 languages, streaming-capable). These use the bundled MLX speech runtime. Each family is one entry in `LocalSpeechFamily` in the LocalSpeech package, which says how to load it, which files it needs and how it takes the language; the app asks it instead of repeating that knowledge. Imports require the compatible weights and metadata described in [LocalSpeech](Packages/LocalSpeech/README.md); arbitrary `.pt`, whisper.cpp `.bin`, GGUF speech, and Core ML files are not interchangeable.

S1-mini uses its official pinned Q4_K_M GGUF through a bundled llama.cpp helper. It needs no Superwhisper installation or account. See [helper documentation](BuildSupport/S1Mini/README.md) for the model checksum, license, supported formatting, and limits.

Local speech models prepare while recording and stay loaded for up to 60 seconds after transcription. With a local model, the microphone recording is cut at pauses and each finished part is transcribed while you keep speaking, so after Stop only the last part is left. The final transcript still comes from the saved audio file: a part's text written during recording is reused only if the file holds exactly the same samples, so the result is the same as transcribing the saved file cut the same way, and nothing heard only during recording can end up in the text. A file that was never transcribed live, such as a History retry, is cut into longer parts, which can give slightly different words. If anything goes wrong during recording, the rest is transcribed after Stop, which then takes a little longer than without live transcription; Console shows how much was reused and why live transcription stopped. Apple Speech, API models and meeting mode transcribe after Stop. S1-mini reuses one helper across cleanup chunks and recordings, with a fresh inference context for each request and the same idle expiry. Memory pressure, cancellation, model removal, sleep, and quit release retained resources. The [performance investigation](docs/research/transcription-performance.md) records measurements and validation.

Settings, history, model files, and recordings live under `~/Library/Application Support/Amanuensis/`. Default retention is seven days for audio and until deleted for transcripts. Usage totals survive history deletion and can be reset separately in Settings. Setting `AMANUENSIS_DATA_DIRECTORY` to an absolute path replaces that folder, including S1-mini's helper jobs.

## Checks

```sh
Scripts/check.sh
Scripts/check-recorder.sh
Scripts/check-updater.sh
swift test --package-path Packages/LocalSpeech
BuildSupport/S1Mini/smoke-test.sh /absolute/path/to/s1-mini-q4_k_m.gguf
```

`Scripts/check.sh` runs strict Swift formatting, core tests, SQLite storage checks, network checks, shortcuts, playback, paste-permission checks, helper isolation, release-version, signing and publication checks, and a whitespace check. Release checks use fake API responses and throwaway keys; they do not publish anything. `Scripts/check-recorder.sh` requires a macOS desktop session and checks native resizing, drag targets, snapping, outcome sizing and clicks, and permission recovery without posting global input. `Scripts/check-updater.sh` needs uv, a built app, and its DMG. It serves the DMG from a local HTTP server with a throwaway signing key and checks saved channel preferences, release pagination, signature rejection, bundle/tag mismatches, verified download, and the in-place bundle swap against a scratch copy of the app. CI runs it after every DMG build. The final command above runs real S1-mini inference and requires the model. Proof runs and checks that launch the app or open `LocalStore` must set `AMANUENSIS_DATA_DIRECTORY` to an absolute scratch path so they never touch real History or models; a relative path is refused rather than ignored.

Real Whisper Tiny, Parakeet V2, and Cohere transcription also passed with network access denied on one short synthetic English sentence. On November 10, 2026, synthesized French, German, Spanish and Japanese sentences transcribed through Whisper Tiny and Cohere with an explicit language, and Apple Speech transcribed French and German after preparing their assets. On November 23, Parakeet V3, Parakeet Ultra, Qwen3-ASR 1.7B and Whisper large-v3-turbo in both forms transcribed real and synthesized speech in several languages, with detection where they claim it ([results](docs/research/model-catalog-sources.md#rows-added-november-23-2026)). A packaged-app smoke test covered Whisper Tiny through S1-mini, including bundled Metal resources. These checks do not establish microphone capture, cross-app insertion, broad model accuracy, or performance benchmarks.
