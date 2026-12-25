import CoreFoundation
import Foundation

enum WordImportParser {
    static func parseFile(at url: URL) throws -> ImportPreviewResult {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw ImportError.fileAccessDenied
        }

        let ext = url.pathExtension.lowercased()
        let baseTitle = url.deletingPathExtension().lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let suggestedTitle = baseTitle.isEmpty ? "导入词库" : baseTitle

        switch ext {
        case "xlsx":
            let rows = try XLSXParser.parseRows(from: data)
            return try buildResult(from: rows, suggestedTitle: suggestedTitle, sourceFormat: "XLSX")

        case "csv":
            let text = try decodeText(from: data)
            let rows = parseCSV(text, delimiter: ",")
            return try buildResult(from: rows, suggestedTitle: suggestedTitle, sourceFormat: "CSV")

        case "tsv":
            let text = try decodeText(from: data)
            let rows = parseCSV(text, delimiter: "\t")
            return try buildResult(from: rows, suggestedTitle: suggestedTitle, sourceFormat: "TSV")

        case "txt", "text", "md", "":
            let text = try decodeText(from: data)
            let rows = parseDelimitedTextRows(text)
            return try buildResult(from: rows, suggestedTitle: suggestedTitle, sourceFormat: "TXT")

        case "json":
            return try parseJSON(data, suggestedTitle: suggestedTitle)

        default:
            throw ImportError.unsupportedFormat(ext)
        }
    }

    static func parseText(_ text: String, suggestedTitle: String = "粘贴词库") throws -> ImportPreviewResult {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            throw ImportError.emptyInput
        }

        let rows = parseDelimitedTextRows(cleaned)
        return try buildResult(from: rows, suggestedTitle: suggestedTitle, sourceFormat: "文本")
    }

    // MARK: - Encoding

    private static func decodeText(from data: Data) throws -> String {
        guard !data.isEmpty else {
            throw ImportError.emptyInput
        }

        var working = data
        // Strip UTF-8 BOM
        if working.count >= 3 && working[0] == 0xEF && working[1] == 0xBB && working[2] == 0xBF {
            working = working.dropFirst(3)
        }

        if let utf8 = String(data: working, encoding: .utf8) {
            return utf8
        }
        if let utf16 = String(data: working, encoding: .utf16) {
            return utf16
        }

        let gbRaw = CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        )
        let gbEncoding = String.Encoding(rawValue: gbRaw)
        if let gb = String(data: working, encoding: gbEncoding) {
            return gb
        }

        throw ImportError.unreadableEncoding
    }

    // MARK: - JSON

    private static func parseJSON(_ data: Data, suggestedTitle: String) throws -> ImportPreviewResult {
        guard let rawWords = try? JSONDecoder().decode([RawBuiltInWord].self, from: data) else {
            throw ImportError.noValidWordsFound
        }
        let deckID = UUID().uuidString.prefix(8)
        let entries = rawWords.enumerated().compactMap { index, raw -> WordEntry? in
            let name = raw.name.trimmingCharacters(in: .whitespacesAndNewlines)
            var meanings = raw.trans.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            guard !name.isEmpty, !meanings.isEmpty else { return nil }
            if let pos = raw.pos?.trimmingCharacters(in: .whitespacesAndNewlines), !pos.isEmpty {
                meanings = meanings.map { WordEntry.parseMeaningLine($0).pos == nil ? "\(pos) \($0)" : $0 }
            }
            return WordEntry(
                id: "imp_\(deckID)_\(index)",
                name: name,
                trans: meanings,
                usphone: (raw.usphone ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                ukphone: (raw.ukphone ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                mnemonic: (raw.mnemonic ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                example: (raw.example ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                exampleTrans: (raw.exampleTrans ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        guard !entries.isEmpty else {
            throw ImportError.noValidWordsFound
        }
        return ImportPreviewResult(
            suggestedTitle: suggestedTitle,
            detectedColumns: ["英文", "释义", "音标/例句"],
            words: entries,
            skippedRows: max(0, rawWords.count - entries.count),
            sourceFormat: "JSON"
        )
    }

    // MARK: - RFC 4180 CSV / TSV Parser

    private static func parseCSV(_ input: String, delimiter: Character) -> [[String]] {
        let normalized = input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false
        var index = normalized.startIndex

        while index < normalized.endIndex {
            let ch = normalized[index]
            if inQuotes {
                if ch == "\"" {
                    let next = normalized.index(after: index)
                    if next < normalized.endIndex && normalized[next] == "\"" {
                        currentField.append("\"")
                        index = normalized.index(after: next)
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                if ch == "\"" && currentField.trimmingCharacters(in: .whitespaces).isEmpty {
                    currentField = ""
                    inQuotes = true
                } else if ch == delimiter {
                    currentRow.append(currentField.trimmingCharacters(in: .whitespacesAndNewlines))
                    currentField = ""
                } else if ch == "\n" {
                    currentRow.append(currentField.trimmingCharacters(in: .whitespacesAndNewlines))
                    if currentRow.contains(where: { !$0.isEmpty }) {
                        rows.append(currentRow)
                    }
                    currentRow = []
                    currentField = ""
                } else {
                    currentField.append(ch)
                }
            }
            index = normalized.index(after: index)
        }

        currentRow.append(currentField.trimmingCharacters(in: .whitespacesAndNewlines))
        if currentRow.contains(where: { !$0.isEmpty }) {
            rows.append(currentRow)
        }
        return rows
    }

    // MARK: - Smart TXT / Pasted Text Row Splitter

    private static func parseDelimitedTextRows(_ input: String) -> [[String]] {
        let lines = input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !lines.isEmpty else { return [] }

        // Check if clearly tab-separated
        let tabCount = lines.filter { $0.contains("\t") }.count
        if tabCount * 2 >= lines.count {
            return parseCSV(input, delimiter: "\t")
        }

        // Check pipe-separated
        let pipeCount = lines.filter { $0.contains("|") }.count
        if pipeCount * 2 >= lines.count {
            return lines.map { $0.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) } }
        }

        // Check comma-separated (avoiding breaking Chinese sentences when no English word prefix)
        let commaCount = lines.filter { $0.contains(",") }.count
        if commaCount * 2 >= lines.count {
            return parseCSV(input, delimiter: ",")
        }

        // Line-by-line smart fallback
        return lines.map { splitSingleLine($0) }
    }

    private static func splitSingleLine(_ line: String) -> [String] {
        let separators = ["\t", "|", "；", ";", " — ", " - ", " : ", "：", ":"]
        for sep in separators {
            if line.contains(sep) {
                let parts = line.components(separatedBy: sep)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                if parts.count >= 2 {
                    return parts
                }
            }
        }

        // Two or more spaces
        if let regex = try? NSRegularExpression(pattern: #"\s{2,}"#) {
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            let matches = regex.matches(in: line, range: range)
            if !matches.isEmpty {
                var parts: [String] = []
                var last = line.startIndex
                for match in matches {
                    if let r = Range(match.range, in: line) {
                        parts.append(String(line[last..<r.lowerBound]).trimmingCharacters(in: .whitespaces))
                        last = r.upperBound
                    }
                }
                parts.append(String(line[last...]).trimmingCharacters(in: .whitespaces))
                let cleaned = parts.filter { !$0.isEmpty }
                if cleaned.count >= 2 {
                    return cleaned
                }
            }
        }

        // English word followed by whitespace + CJK / POS / phonetic
        if let regex = try? NSRegularExpression(pattern: #"^([A-Za-z][A-Za-z0-9'’\-\s]{0,40}?)\s+(\[.*\]|/.*\/|(?:n|v|vt|vi|adj|adv|prep|conj|pron|num|art|int)\..*|[\u4e00-\u9fff].*)$"#) {
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            if let match = regex.firstMatch(in: line, range: range),
               let r1 = Range(match.range(at: 1), in: line),
               let r2 = Range(match.range(at: 2), in: line) {
                return [
                    String(line[r1]).trimmingCharacters(in: .whitespaces),
                    String(line[r2]).trimmingCharacters(in: .whitespaces)
                ]
            }
        }

        return [line]
    }

    // MARK: - Column Mapping

    private enum FieldKind: String {
        case word = "英文"
        case meaning = "释义"
        case pos = "词性"
        case usphone = "美音"
        case ukphone = "英音"
        case mnemonic = "谐音"
        case example = "例句"
        case exampleTrans = "例句翻译"
    }

    private static func buildResult(from rawRows: [[String]], suggestedTitle: String, sourceFormat: String) throws -> ImportPreviewResult {
        let rows = rawRows.filter { row in row.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) }
        guard !rows.isEmpty else {
            throw ImportError.emptyInput
        }

        var startIndex = 0
        var columnMap: [FieldKind: Int] = [:]

        if let headerMap = detectHeaderRow(rows[0]) {
            columnMap = headerMap
            startIndex = 1
        }

        let deckToken = String(UUID().uuidString.prefix(8))
        var words: [WordEntry] = []
        var skipped = 0
        var seenHeaderlessKinds: Set<FieldKind> = []

        for rowIndex in startIndex..<rows.count {
            let row = rows[rowIndex]
            let entry: WordEntry?
            if !columnMap.isEmpty {
                entry = buildEntry(from: row, map: columnMap, id: "imp_\(deckToken)_\(words.count)")
            } else {
                let (built, usedKinds) = buildHeaderlessEntry(from: row, id: "imp_\(deckToken)_\(words.count)")
                entry = built
                seenHeaderlessKinds.formUnion(usedKinds)
            }

            if let entry = entry {
                words.append(entry)
            } else {
                skipped += 1
            }
        }

        guard !words.isEmpty else {
            throw ImportError.noValidWordsFound
        }

        let detectedLabels: [String]
        if !columnMap.isEmpty {
            detectedLabels = columnMap.sorted(by: { $0.value < $1.value }).map { $0.key.rawValue }
        } else {
            let order: [FieldKind] = [.word, .meaning, .pos, .usphone, .mnemonic, .example, .exampleTrans]
            detectedLabels = order.filter { seenHeaderlessKinds.contains($0) }.map { $0.rawValue }
        }

        return ImportPreviewResult(
            suggestedTitle: suggestedTitle,
            detectedColumns: detectedLabels.isEmpty ? ["英文", "释义"] : detectedLabels,
            words: words,
            skippedRows: skipped,
            sourceFormat: sourceFormat
        )
    }

    private static func detectHeaderRow(_ row: [String]) -> [FieldKind: Int]? {
        var map: [FieldKind: Int] = [:]
        for (idx, cell) in row.enumerated() {
            let key = cell.lowercased()
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "_", with: "")

            guard !key.isEmpty else { continue }

            if ["word", "english", "name", "term", "vocab", "英文", "单词", "词条", "英语", "词汇"].contains(key) {
                if map[.word] == nil { map[.word] = idx }
            } else if ["trans", "translation", "meaning", "meanings", "chinese", "definition", "def", "cn", "zh", "释义", "中文", "翻译", "意思", "含义", "中文释义"].contains(key) {
                if map[.meaning] == nil { map[.meaning] = idx }
            } else if ["pos", "partofspeech", "词性"].contains(key) {
                if map[.pos] == nil { map[.pos] = idx }
            } else if ["usphone", "phonetic", "ipa", "phone", "pronunciation", "音标", "美音", "美式音标"].contains(key) {
                if map[.usphone] == nil { map[.usphone] = idx }
            } else if ["ukphone", "英音", "英式音标"].contains(key) {
                if map[.ukphone] == nil { map[.ukphone] = idx }
            } else if ["mnemonic", "homophone", "note", "tip", "谐音", "助记", "谐音记忆", "记忆技巧", "备注"].contains(key) {
                if map[.mnemonic] == nil { map[.mnemonic] = idx }
            } else if ["example", "sentence", "eg", "例句", "英文例句"].contains(key) {
                if map[.example] == nil { map[.example] = idx }
            } else if ["exampletrans", "sentencecn", "examplechinese", "例句翻译", "例句中文", "例句释义"].contains(key) {
                if map[.exampleTrans] == nil { map[.exampleTrans] = idx }
            }
        }

        if map[.word] != nil && map[.meaning] != nil {
            return map
        }
        return nil
    }

    private static func value(in row: [String], at index: Int?) -> String {
        guard let idx = index, idx >= 0 && idx < row.count else { return "" }
        return row[idx].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func buildEntry(from row: [String], map: [FieldKind: Int], id: String) -> WordEntry? {
        let word = value(in: row, at: map[.word])
        let rawMeaning = value(in: row, at: map[.meaning])
        guard !word.isEmpty, !rawMeaning.isEmpty else { return nil }

        let pos = value(in: row, at: map[.pos])
        let meanings = splitMeanings(rawMeaning, defaultPOS: pos)
        guard !meanings.isEmpty else { return nil }

        return WordEntry(
            id: id,
            name: word,
            trans: meanings,
            usphone: stripPhoneticSlashes(value(in: row, at: map[.usphone])),
            ukphone: stripPhoneticSlashes(value(in: row, at: map[.ukphone])),
            mnemonic: value(in: row, at: map[.mnemonic]),
            example: value(in: row, at: map[.example]),
            exampleTrans: value(in: row, at: map[.exampleTrans])
        )
    }

    private static func buildHeaderlessEntry(from row: [String], id: String) -> (WordEntry?, Set<FieldKind>) {
        let nonEmpty = row.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard nonEmpty.count >= 2 else { return (nil, []) }

        var usedKinds: Set<FieldKind> = [.word, .meaning]
        let word = nonEmpty[0]
        var meaning = ""
        var pos = ""
        var usphone = ""
        var mnemonic = ""
        var example = ""
        var exampleTrans = ""

        if nonEmpty.count == 2 {
            meaning = nonEmpty[1]
        } else {
            var remaining: [String] = []
            for cell in nonEmpty.dropFirst() {
                if usphone.isEmpty && looksLikePhonetic(cell) {
                    usphone = stripPhoneticSlashes(cell)
                    usedKinds.insert(.usphone)
                } else if pos.isEmpty && looksLikePOSOnly(cell) {
                    pos = cell
                    usedKinds.insert(.pos)
                } else {
                    remaining.append(cell)
                }
            }

            if remaining.isEmpty {
                return (nil, [])
            }

            meaning = remaining[0]
            if remaining.count >= 2 {
                let second = remaining[1]
                if looksLikeEnglishSentence(second) {
                    example = second
                    usedKinds.insert(.example)
                } else {
                    mnemonic = second
                    usedKinds.insert(.mnemonic)
                }
            }
            if remaining.count >= 3 {
                let third = remaining[2]
                if example.isEmpty && looksLikeEnglishSentence(third) {
                    example = third
                    usedKinds.insert(.example)
                } else if !example.isEmpty && exampleTrans.isEmpty {
                    exampleTrans = third
                    usedKinds.insert(.exampleTrans)
                } else if mnemonic.isEmpty {
                    mnemonic = third
                    usedKinds.insert(.mnemonic)
                }
            }
            if remaining.count >= 4 {
                let fourth = remaining[3]
                if !example.isEmpty && exampleTrans.isEmpty {
                    exampleTrans = fourth
                    usedKinds.insert(.exampleTrans)
                }
            }
        }

        // Guard against obviously empty or reversed non-word lines
        guard !word.isEmpty, !meaning.isEmpty else { return (nil, []) }

        let meanings = splitMeanings(meaning, defaultPOS: pos)
        guard !meanings.isEmpty else { return (nil, []) }

        let entry = WordEntry(
            id: id,
            name: word,
            trans: meanings,
            usphone: usphone,
            ukphone: "",
            mnemonic: mnemonic,
            example: example,
            exampleTrans: exampleTrans
        )
        return (entry, usedKinds)
    }

    private static func splitMeanings(_ raw: String, defaultPOS: String) -> [String] {
        let parts = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: CharacterSet(charactersIn: "\n;；"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let baseList = parts.isEmpty ? [raw.trimmingCharacters(in: .whitespacesAndNewlines)] : parts
        return baseList.compactMap { item in
            guard !item.isEmpty else { return nil }
            if !defaultPOS.isEmpty && WordEntry.parseMeaningLine(item).pos == nil {
                let normalizedPOS = defaultPOS.hasSuffix(".") ? defaultPOS : "\(defaultPOS)."
                return "\(normalizedPOS) \(item)"
            }
            return item
        }
    }

    private static func stripPhoneticSlashes(_ value: String) -> String {
        var text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if (text.hasPrefix("/") && text.hasSuffix("/")) || (text.hasPrefix("[") && text.hasSuffix("]")) {
            if text.count >= 2 {
                text.removeFirst()
                text.removeLast()
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func looksLikePhonetic(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 && trimmed.count <= 48 else { return false }
        return (trimmed.hasPrefix("/") && trimmed.hasSuffix("/"))
            || (trimmed.hasPrefix("[") && trimmed.hasSuffix("]"))
    }

    private static func looksLikePOSOnly(_ text: String) -> Bool {
        let lowered = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed: Set<String> = [
            "n", "n.", "v", "v.", "vt", "vt.", "vi", "vi.",
            "adj", "adj.", "adv", "adv.", "prep", "prep.",
            "conj", "conj.", "pron", "pron.", "num", "num.",
            "art", "art.", "int", "int.", "aux", "aux.", "abbr", "abbr.", "phr", "phr."
        ]
        return allowed.contains(lowered)
    }

    private static func looksLikeEnglishSentence(_ text: String) -> Bool {
        let asciiLetters = text.unicodeScalars.filter { (65...90).contains($0.value) || (97...122).contains($0.value) }.count
        let spaces = text.filter { $0 == " " }.count
        return asciiLetters >= 8 && spaces >= 2
    }
}
