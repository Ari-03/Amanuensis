import Testing

@testable import AmanuensisCore

struct TextRulesTests {
    @Test func capitalizationFollowsEachScriptsOwnRules() {
        #expect(TextRules.apply("привет, мир", vocabulary: [], capitalize: true) == "Привет, мир")
        #expect(TextRules.apply("ελάτε αύριο", vocabulary: [], capitalize: true) == "Ελάτε αύριο")
        // Georgian has no sentence capitals; upper-casing would switch to the Mtavruli alphabet.
        #expect(TextRules.apply("გამარჯობა", vocabulary: [], capitalize: true) == "გამარჯობა")
        // Caseless scripts pass through unchanged.
        #expect(TextRules.apply("مرحبا بالعالم", vocabulary: [], capitalize: true) == "مرحبا بالعالم")
        #expect(TextRules.apply("「会議は木曜です」", vocabulary: [], capitalize: true) == "「会議は木曜です」")
        // A digraph letter takes its title form.
        #expect(TextRules.apply("ǆungla", vocabulary: [], capitalize: true) == "ǅungla")
    }

    private func apply(_ text: String, _ vocabulary: [VocabularyEntry], capitalize: Bool = false) -> String {
        TextRules.apply(text, vocabulary: vocabulary, capitalize: capitalize)
    }

    @Test(arguments: [
        ("Open Marimo hub, please.", "Open Marimo Hub, please."),
        ("marimo hub and MARIMO HUB", "Marimo Hub and Marimo Hub"),
        ("marimohub, Marimo-Hub, marimo   hub", "Marimo Hub, Marimo Hub, Marimo Hub"),
        ("Marimo Hub's notes", "Marimo Hub's notes"),
        ("marimo hub’s notes", "Marimo Hub’s notes"),
        ("marry mo hub", "Marimo Hub"),
        ("Marry  mo\nhub!", "Marimo Hub!"),
        ("“merry mo hub”; (Maremo Hub).", "“Marimo Hub”; (Marimo Hub)."),
        // Whole words only, and no guessing at near misses nobody saved.
        (
            "Marimo Hubs, xmarimohub, _marimo hub, marimohub2",
            "Marimo Hubs, xmarimohub, _marimo hub, marimohub2"
        ),
        ("marry mohub, Marry-Mo-Hub", "Marimo Hub, Marimo Hub"),
        ("marimo have, merry me hub", "marimo have, merry me hub"),
    ])
    func spellingsAndSoundsLikeBecomeTheSpelling(text: String, expected: String) {
        let entry = VocabularyEntry(
            spelling: "Marimo Hub", soundsLike: ["marry mo hub", "merry mo hub", "Maremo Hub"])
        #expect(apply(text, [entry]) == expected)
    }

    /// What local Parakeet V2, then S1-mini, wrote for five synthesized sentences that each said "Marimo Hub".
    @Test(arguments: [
        ("Please open Mirimo Hub and check the notebook.", "please open mirimo hub and check the notebook"),
        ("I pushed the fix to Mirimohub this morning.", "i pushed the fix to mirimohub this morning"),
        ("Send the Miramo hub link to the team.", "send the miramo hub link to the team"),
        ("Mirimo Hub is where we keep the dashboards.", "mirimo hub is where we keep the dashboards"),
        (
            "Can you share the Mirimo Hub workspace with me?",
            "can you share the mirimo hub workspace with me?"
        ),
    ])
    func realLocalOutputGetsTheSpelling(transcript: String, cleaned: String) {
        let entry = VocabularyEntry(spelling: "Marimo Hub", soundsLike: ["Mirimo Hub", "Miramo Hub"])
        for text in [transcript, cleaned] {
            #expect(apply(text, [entry], capitalize: true).contains("Marimo Hub"))
        }
        #expect(apply(transcript, [VocabularyEntry(spelling: "Marimo Hub")]) == transcript)
    }

    @Test func phrasesMatchInsideScriptsWrittenWithoutSpaces() {
        let vocabulary = [
            VocabularyEntry(spelling: "Tokyo", soundsLike: ["东京"]),
            VocabularyEntry(spelling: "サラ", soundsLike: ["さら"]),
        ]
        #expect(apply("我在东京工作。", vocabulary, capitalize: true) == "我在Tokyo工作。")
        #expect(apply("メモをさらさんに送って", vocabulary) == "メモをサラさんに送って")
    }

    @Test func spacedNonLatinScriptsKeepWholeWordMatching() {
        let vocabulary = [
            VocabularyEntry(spelling: "Mir", soundsLike: ["мир"]),
            VocabularyEntry(spelling: "Namaste", soundsLike: ["नमस्ते"]),
        ]
        #expect(apply("Мир и мирный мир", vocabulary) == "Mir и мирный Mir")
        // Devanagari vowel signs are part of the word, so a longer word is not split.
        #expect(apply("नमस्ते नमस्तेजी", vocabulary) == "Namaste नमस्तेजी")
    }

    @Test func longestPhraseWinsAndReplacementsDoNotCascade() {
        let vocabulary = [
            VocabularyEntry(spelling: "great", soundsLike: ["super"]),
            VocabularyEntry(spelling: "Superwhisper", soundsLike: ["super whisper"]),
            VocabularyEntry(spelling: "another app", soundsLike: ["Superwhisper"]),
        ]
        #expect(apply("super whisper is super", vocabulary) == "Superwhisper is great")
    }

    @Test func extraSpacesInASavedPhraseDoNotOutrankALongerOne() {
        let vocabulary = [
            VocabularyEntry(spelling: "Short", soundsLike: ["foo      bar"]),
            VocabularyEntry(spelling: "Long", soundsLike: ["foo bar baz"]),
        ]
        #expect(apply("foo bar baz", vocabulary) == "Long")
    }

    @Test func equalLengthPhrasesUseTheFirstEntry() {
        let vocabulary = [
            VocabularyEntry(spelling: "first", soundsLike: ["hello"]),
            VocabularyEntry(spelling: "second", soundsLike: ["HELLO"]),
        ]
        #expect(apply("Hello", vocabulary) == "first")
    }

    @Test func literalMatchingPreservesPunctuation() {
        let vocabulary = [VocabularyEntry(spelling: "$Swift\\code", soundsLike: ["c++"])]
        #expect(
            apply("  C++, (c++).\nc++20 xc++", vocabulary) == "  $Swift\\code, ($Swift\\code).\nc++20 xc++")
    }

    @Test func wordBoundariesProtectContractionsAndNames() {
        let vocabulary = [
            VocabularyEntry(spelling: "could", soundsLike: ["can"]),
            VocabularyEntry(spelling: "Niall", soundsLike: ["Neil"]),
        ]
        #expect(
            apply("can can't can’t candy _can can2 'can' ‘can’ O'Neil O’Neil Neil!", vocabulary)
                == "could can't can’t candy _can can2 'could' ‘could’ O'Neil O’Neil Niall!")
    }

    @Test func unicodeNamesMatchWithoutRemovingAccents() {
        let vocabulary = [VocabularyEntry(spelling: "José García", soundsLike: ["josé"])]
        #expect(
            apply("JOSÉ, josé, jose, joséphine", vocabulary) == "José García, José García, jose, joséphine")
    }

    @Test func emptyEntriesDoNotChangeText() {
        let vocabulary = [VocabularyEntry(spelling: ""), VocabularyEntry(spelling: "  ")]
        #expect(apply("  aritra\n", vocabulary) == "  aritra\n")
        #expect(apply("", vocabulary, capitalize: true) == "")
    }

    @Test func capitalizationKeepsALetterTheDictionaryWrote() {
        let vocabulary = [
            VocabularyEntry(spelling: "iPhone", soundsLike: ["eye phone"]),
            VocabularyEntry(spelling: "Marimo Hub"),
        ]
        #expect(apply("eye phone settings", vocabulary, capitalize: true) == "iPhone settings")
        #expect(apply("“iphone” settings", vocabulary, capitalize: true) == "“iPhone” settings")
        #expect(apply("open marimohub", vocabulary, capitalize: true) == "Open Marimo Hub")
        // Without an entry, a sentence still starts with a capital.
        #expect(apply("ipad settings", vocabulary, capitalize: true) == "Ipad settings")
    }

    @Test func capitalizationFindsFirstLetterAndPreservesRest() {
        #expect(
            TextRules.apply("  \"éclair and NASA\"", vocabulary: [], capitalize: true)
                == "  \"Éclair and NASA\"")
        // Title case: a word-initial ß becomes "Ss", not the all-caps "SS".
        #expect(TextRules.apply("123... ßeta", vocabulary: [], capitalize: true) == "123... Sseta")
        #expect(TextRules.apply("42 🎉", vocabulary: [], capitalize: true) == "42 🎉")
    }

    @Test func countsWordsAcrossPunctuationAndUnicode() {
        #expect(TextRules.wordCount("Hello, world!\nDon't split O’Neil. José has 42 notes.") == 9)
        #expect(TextRules.wordCount("   ... 🎉  ") == 0)
        #expect(TextRules.wordCount("") == 0)
        #expect(TextRules.wordCount("'hello' well-known") == 3)
    }
}
