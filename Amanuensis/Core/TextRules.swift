import Foundation

/// Rewrites vocabulary to its saved spelling in one pass, then capitalizes the first letter. Works across
/// scripts: caseless scripts are left alone, and in scripts written without spaces, such as Chinese,
/// Japanese and Thai, a phrase matches wherever it appears.
enum TextRules: Sendable {
    /// An entry's spelling and each sounds-like text match their words in any capitalization, with any
    /// whitespace between them, or joined or hyphenated ("marimohub", "Marimo-Hub"), since speech models
    /// write all three. Matches are whole words, a possessive "'s" may follow, the longest phrase wins,
    /// and replaced text is never matched again.
    static func apply(_ text: String, vocabulary: [VocabularyEntry], capitalize: Bool) -> String {
        let rules = vocabulary.enumerated().flatMap { offset, entry in
            entry.phrases.map { Rule(phrase: $0, spelling: entry.spelling, order: offset) }
        }.filter { !$0.words.isEmpty }.sorted {
            if $0.length != $1.length { return $0.length > $1.length }
            return $0.order < $1.order
        }

        var result = ""
        var cursor = text.startIndex
        // A first letter written by the dictionary keeps its case, so "iPhone" never becomes "IPhone".
        var dictionaryWroteFirstLetter = false
        while cursor < text.endIndex {
            let match =
                startsWholeWord(at: cursor, in: text)
                ? rules.lazy.compactMap { rule in
                    rule.end(matchingAt: cursor, in: text).map { (end: $0, spelling: rule.spelling) }
                }.first { endsWholeWord(at: $0.end, in: text) } : nil
            if let match {
                if !result.contains(where: \.isLetter) {
                    dictionaryWroteFirstLetter = match.spelling.contains(where: \.isLetter)
                }
                result.append(match.spelling)
                cursor = match.end
            } else {
                result.append(text[cursor])
                cursor = text.index(after: cursor)
            }
        }

        // Title case, not upper case: Georgian keeps its letters, and "ǆ" becomes "ǅ" rather than "Ǆ".
        if capitalize, !dictionaryWroteFirstLetter,
            let firstLetter = result.firstIndex(where: { $0.isLetter })
        {
            let end = result.index(after: firstLetter)
            let scalars = result[firstLetter].unicodeScalars
            let titled =
                (scalars.first?.properties.titlecaseMapping ?? "")
                + String(String.UnicodeScalarView(scalars.dropFirst()))
            result.replaceSubrange(firstLetter..<end, with: titled)
        }
        return result
    }

    /// A hesitation that is never a word, the punctuation that may be dropped with it, and the spaces after.
    /// "Mr. Um" is a name; anything else touching the word makes it something other than a filler.
    private static let filler =
        #"(?<!\S)(?<!\b(?:Mr|Mrs|Ms|Dr|Prof)\. )([Uu]m{1,3}|[Uu]h{1,3}|[Uu]hm{1,2}|[Ee]rm{1,2}|[Hh]m{1,3})"#
        + #"(\.\.\.|…|[,.])?(?!\S)[ \t]*"#

    /// Leaves standalone "um", "uh" and similar out of an English transcript. A comma beside one stays once
    /// between two words, so list items never run together. Anything uncertain is kept: a capitalized one
    /// inside a sentence or without punctuation (names), one touching a dash or quote, one after a
    /// number, and every vocabulary phrase.
    static func removingFillers(from text: String, keeping vocabulary: [VocabularyEntry]) -> String {
        // Spaced, joined or hyphenated, and longest first, as `apply` matches them.
        let words = vocabulary.flatMap(\.phrases).map { $0.split(whereSeparator: \.isWhitespace) }
            .filter { !$0.isEmpty }.sorted {
                $0.joined(separator: " ").count > $1.joined(separator: " ").count
            }
        let phrases = words.map {
            $0.map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: #"(?:\s+|-)?"#)
        }.joined(separator: "|")
        // A phrase matches first and whole, without the filler's capture group.
        let kept = phrases.isEmpty ? "" : #"(?<!\w)(?i:\#(phrases))(?!\w)|"#
        guard let pattern = try? NSRegularExpression(pattern: kept + filler) else { return text }
        var result = ""
        var cursor = text.startIndex
        // A capitalized filler was left out, so the next word starts its sentence.
        var capitalizeNext = false
        func copy(upTo end: String.Index) {
            guard cursor < end else { return }
            let word = text[cursor..<end].prefix(while: \.isLetter)
            // A word with its own capitals, such as "iPhone", keeps them.
            if capitalizeNext, let first = word.first, word == word.lowercased() {
                result += first.uppercased()
                cursor = text.index(after: cursor)
            }
            result += text[cursor..<end]
            cursor = end
            capitalizeNext = false
        }
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard Range(match.range(at: 1), in: text) != nil, let range = Range(match.range, in: text)
            else { continue }
            copy(upTo: range.lowerBound)
            let last = result.lastIndex { $0 != " " && $0 != "\t" }
            let before = last.map { result[$0] }
            let punctuation = Range(match.range(at: 2), in: text).map { text[$0] } ?? ""
            let isCapital = text[cursor].isUppercase
            let opensSentence = before.map { $0.isNewline || ".?!…".contains($0) } ?? true
            let joins = before.map { $0.isLetter || $0 == "," } ?? false
            guard opensSentence ? !isCapital || !punctuation.isEmpty : joins && !isCapital else { continue }
            cursor = range.upperBound
            let endsLine = cursor == text.endIndex || text[cursor].isNewline
            result.removeSubrange((last.map(result.index(after:)) ?? result.startIndex)...)
            if !opensSentence {
                // One comma at most, and none before the end of a sentence or line.
                if punctuation != "," && !punctuation.isEmpty || endsLine {
                    while result.last == "," { result.removeLast() }
                    result += punctuation == "," ? "" : punctuation
                } else if result.last != "," {
                    result += punctuation
                }
            }
            if !endsLine, result.last?.isNewline == false { result += " " }
            capitalizeNext = capitalizeNext || opensSentence && isCapital
        }
        copy(upTo: text.endIndex)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Counts letter/number runs, retaining internal apostrophes in contractions and names.
    static func wordCount(_ text: String) -> Int {
        var count = 0
        var inWord = false
        for index in text.indices {
            let character = text[index]
            if character.isLetter || character.isNumber {
                if !inWord { count += 1 }
                inWord = true
            } else if isApostrophe(character), inWord {
                let next = text.index(after: index)
                inWord = next < text.endIndex && (text[next].isLetter || text[next].isNumber)
            } else {
                inWord = false
            }
        }
        return count
    }

    /// One phrase an entry matches, split into words.
    private struct Rule {
        var words: [Substring]
        var length: Int
        var spelling: String
        var order: Int

        init(phrase: String, spelling: String, order: Int) {
            words = phrase.split(whereSeparator: \.isWhitespace)
            // Extra spaces in a saved phrase must not let it outrank a longer one.
            length = words.joined(separator: " ").count
            self.spelling = spelling
            self.order = order
        }

        /// Where the phrase ends if it starts at `start`, compared case-insensitively.
        func end(matchingAt start: String.Index, in text: String) -> String.Index? {
            var index = start
            for (position, word) in words.enumerated() {
                if position > 0 {
                    let gap = text[index...].prefix(while: \.isWhitespace)
                    if !gap.isEmpty {
                        index = gap.endIndex
                    } else if index < text.endIndex, text[index] == "-" {
                        index = text.index(after: index)
                    }
                }
                guard
                    let range = text.range(
                        of: word, options: [.anchored, .caseInsensitive], range: index..<text.endIndex,
                        locale: Locale(identifier: "en_US_POSIX"))
                else { return nil }
                index = range.upperBound
            }
            return index
        }
    }

    private static func startsWholeWord(at index: String.Index, in text: String) -> Bool {
        guard index > text.startIndex else { return true }
        let previous = text.index(before: index)
        if isUnspaced(text[previous]) || isUnspaced(text[index]) { return true }
        if isWordCharacter(text[previous]) { return false }
        if isApostrophe(text[previous]), previous > text.startIndex {
            return !isWordCharacter(text[text.index(before: previous)])
        }
        return true
    }

    private static func endsWholeWord(at index: String.Index, in text: String) -> Bool {
        guard index < text.endIndex else { return true }
        if isUnspaced(text[index]) || (index > text.startIndex && isUnspaced(text[text.index(before: index)]))
        {
            return true
        }
        if isWordCharacter(text[index]) { return false }
        let next = text.index(after: index)
        if isApostrophe(text[index]), next < text.endIndex {
            // A possessive "'s" may follow: "Marimo Hub's".
            if text[next] == "s" || text[next] == "S" {
                let afterS = text.index(after: next)
                if afterS == text.endIndex || !isWordCharacter(text[afterS]) { return true }
            }
            return !isWordCharacter(text[next])
        }
        return true
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
            || character.unicodeScalars.contains {
                $0.properties.generalCategory == .nonspacingMark
                    || $0.properties.generalCategory == .spacingMark
                    || $0.properties.generalCategory == .enclosingMark
            }
    }

    /// Han, kana, Thai, Lao, Myanmar and Khmer are written without spaces between words, so a word
    /// boundary cannot be found from the characters around a match.
    private static func isUnspaced(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first else { return false }
        if scalar.properties.isIdeographic { return true }
        switch scalar.value {
        case 0x3040...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F,  // Hiragana and Katakana
            0x0E00...0x0EFF,  // Thai and Lao
            0x1000...0x109F,  // Myanmar
            0x1780...0x17FF:  // Khmer
            return true
        default: return false
        }
    }

    private static func isApostrophe(_ character: Character) -> Bool {
        character == "'" || character == "’"
    }
}

extension RecordingEntry {
    /// What cleanup and vocabulary start from. Fillers are left out here rather than from a cleanup model's
    /// output, which may be in another language where "um" is a word. Detection does not say which
    /// language was spoken, so only a recording set to English qualifies.
    func transcript(keeping vocabulary: [VocabularyEntry]) -> String {
        guard mode.removesFillers, transcriptionLanguage == .english else { return rawText }
        return TextRules.removingFillers(from: rawText, keeping: vocabulary)
    }
}
