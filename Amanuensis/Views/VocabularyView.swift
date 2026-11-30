import SwiftUI

/// Saved spellings, each with the texts a model has been seen to write instead. One form adds an entry,
/// or edits the one chosen from the list.
struct VocabularyView: View {
    @Bindable var model: AppModel
    @State private var editing: UUID?
    @State private var spelling = ""
    @State private var soundsLike = ""
    @State private var search = ""
    @FocusState private var spellingFocused: Bool
    private var entries: [VocabularyEntry] {
        guard !search.isEmpty else { return model.vocabulary }
        return model.vocabulary.filter { $0.phrases.contains { $0.localizedCaseInsensitiveContains(search) } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            ScreenHeader(
                title: "Your words, spelled your way.",
                subtitle: "Save how a name or term is spelled, and every model's result uses it.")
            SettingsCard {
                HStack {
                    TextField("Spelling, such as Marimo Hub", text: $spelling).focused($spellingFocused)
                    TextField("Sounds like, optional, separated by semicolons", text: $soundsLike)
                    if editing != nil { Button("Cancel", action: reset) }
                    Button(editing == nil ? "Add" : "Save", action: save).buttonStyle(.borderedProminent)
                        .disabled(spelling.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }.textFieldStyle(.roundedBorder).onSubmit(save)
                Text(
                    "Corrections apply to the finished text with every model, local or API. An entry matches its words in any capitalization, and also joined or hyphenated, such as “marimohub” or “Marimo-Hub”. If a model writes something else, such as “Mirimo Hub”, copy it from Result in History into Sounds like. API models also receive your spellings as hints. In languages written without spaces, such as Chinese, Japanese and Thai, an entry matches anywhere in the text, so a short one can match inside a longer word."
                )
                .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                TextField("Find a word", text: $search).textFieldStyle(.roundedBorder).frame(maxWidth: 220)
            }
            if entries.isEmpty {
                ContentUnavailableView(
                    search.isEmpty ? "A vocabulary of your own" : "No matching words",
                    systemImage: "text.book.closed",
                    description: Text(
                        search.isEmpty
                            ? "Add your name, a project, or a term you use often."
                            : "Try another word or phrase.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(entries) { entry in
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.spelling).textSelection(.enabled)
                            if !entry.soundsLike.isEmpty {
                                Text("Sounds like \(entry.soundsLike.joined(separator: ", "))")
                                    .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                        Spacer()
                        Button {
                            edit(entry)
                        } label: {
                            Image(systemName: "pencil")
                        }
                        .buttonStyle(.borderless).foregroundStyle(.secondary).accessibilityLabel(
                            "Edit \(entry.spelling)")
                        Button {
                            if editing == entry.id { reset() }
                            model.removeVocabulary(entry.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless).foregroundStyle(.secondary).accessibilityLabel(
                            "Remove \(entry.spelling)")
                    }.padding(.vertical, 7)
                }.listStyle(.inset).clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }.padding(28)
    }

    private func edit(_ entry: VocabularyEntry) {
        editing = entry.id
        spelling = entry.spelling
        soundsLike = entry.soundsLike.joined(separator: "; ")
        spellingFocused = true
    }

    /// Semicolons separate sounds-like texts because a text copied from History can contain a comma.
    private func save() {
        let entry = VocabularyEntry(
            id: editing ?? UUID(), spelling: spelling,
            soundsLike: soundsLike.split(separator: ";").map(String.init))
        guard model.saveVocabulary(entry) else { return }
        reset()
    }

    private func reset() {
        editing = nil
        spelling = ""
        soundsLike = ""
        spellingFocused = true
    }
}
