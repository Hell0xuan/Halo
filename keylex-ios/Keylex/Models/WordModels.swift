import Foundation
import SwiftUI

enum AccentType: String, Codable, CaseIterable, Identifiable {
    case us
    case uk

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .us: return "美"
        case .uk: return "英"
        }
    }

    var displayName: String {
        switch self {
        case .us: return "美式发音"
        case .uk: return "英式发音"
        }
    }

    var fullOptionLabel: String {
        switch self {
        case .us: return "美式 US"
        case .uk: return "英式 UK"
        }
    }

    /// Youdao dictvoice API type parameter: 1 = UK, 2 = US.
    var youdaoType: Int {
        switch self {
        case .us: return 2
        case .uk: return 1
        }
    }

    var bcp47: String {
        switch self {
        case .us: return "en-US"
        case .uk: return "en-GB"
        }
    }
}

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum WordStatus: String, Codable, CaseIterable, Identifiable {
    case new
    case learning
    case mastered

    var id: String { rawValue }

    var label: String {
        switch self {
        case .new: return "新词"
        case .learning: return "需复习"
        case .mastered: return "已掌握"
        }
    }
}

enum StudyFilter: String, Codable, CaseIterable, Identifiable {
    case all
    case unmastered
    case needsReview

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "全部"
        case .unmastered: return "未掌握"
        case .needsReview: return "需复习"
        }
    }
}

enum VocabListFilter: String, CaseIterable, Identifiable {
    case all
    case new
    case learning
    case mastered

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "全部"
        case .new: return "新词"
        case .learning: return "需复习"
        case .mastered: return "已掌握"
        }
    }
}

struct ParsedMeaning: Hashable, Identifiable {
    var id: String { "\(pos ?? "")|\(definition)" }
    let pos: String?
    let definition: String
}

struct RawBuiltInWord: Decodable {
    let name: String
    let trans: [String]
    let usphone: String?
    let ukphone: String?
    let example: String?
    let exampleTrans: String?
    let mnemonic: String?
    let pos: String?
}

struct WordEntry: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let trans: [String]
    let usphone: String
    let ukphone: String
    let mnemonic: String
    let example: String
    let exampleTrans: String

    init(
        id: String,
        name: String,
        trans: [String],
        usphone: String = "",
        ukphone: String = "",
        mnemonic: String = "",
        example: String = "",
        exampleTrans: String = ""
    ) {
        self.id = id
        self.name = name
        self.trans = trans
        self.usphone = usphone
        self.ukphone = ukphone
        self.mnemonic = mnemonic
        self.example = example
        self.exampleTrans = exampleTrans
    }

    func phonetic(for accent: AccentType) -> String {
        let primary = (accent == .us ? usphone : ukphone).trimmingCharacters(in: .whitespacesAndNewlines)
        if !primary.isEmpty { return primary }
        let fallback = (accent == .us ? ukphone : usphone).trimmingCharacters(in: .whitespacesAndNewlines)
        return fallback
    }

    var primaryDefinitionPreview: String {
        trans.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    var parsedMeanings: [ParsedMeaning] {
        let items = trans.map { Self.parseMeaningLine($0) }.filter { !$0.definition.isEmpty }
        return items
    }

    private static let posPattern: NSRegularExpression? = {
        let token = #"(?:vt|vi|adj|adv|prep|conj|pron|num|art|int|aux|abbr|phr|modal|n|v)\."#
        let pattern = #"^\s*(\#(token)(?:\s*/\s*\#(token))*)\s+(.+)$"#
        return try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }()

    static func parseMeaningLine(_ raw: String) -> ParsedMeaning {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ParsedMeaning(pos: nil, definition: "")
        }

        if let regex = posPattern {
            let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            if let match = regex.firstMatch(in: trimmed, options: [], range: range),
               let posRange = Range(match.range(at: 1), in: trimmed),
               let defRange = Range(match.range(at: 2), in: trimmed) {
                let pos = trimmed[posRange].replacingOccurrences(of: " ", with: "")
                let def = String(trimmed[defRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                return ParsedMeaning(pos: pos, definition: def)
            }
        }

        return ParsedMeaning(pos: nil, definition: trimmed)
    }
}

struct Deck: Identifiable, Codable, Hashable {
    let id: String
    var title: String
    var subtitle: String
    let isBuiltIn: Bool
    let createdAt: Date
    let words: [WordEntry]

    static let builtInID = "builtin_work_285"
}

struct WordProgress: Codable, Hashable {
    var status: WordStatus = .new
    var reviewCount: Int = 0
    var lapses: Int = 0
    var knownStreak: Int = 0
    var lastReviewedAt: Date?
    var customMnemonic: String?

    init(
        status: WordStatus = .new,
        reviewCount: Int = 0,
        lapses: Int = 0,
        knownStreak: Int = 0,
        lastReviewedAt: Date? = nil,
        customMnemonic: String? = nil
    ) {
        self.status = status
        self.reviewCount = reviewCount
        self.lapses = lapses
        self.knownStreak = knownStreak
        self.lastReviewedAt = lastReviewedAt
        self.customMnemonic = customMnemonic
    }
}

struct StudySessionState: Codable, Equatable {
    var deckID: String
    var pendingIDs: [String]
    var completedIDs: [String]
    var sessionUnknownIDs: [String]
    var totalCount: Int
    var filter: StudyFilter
    var isShuffled: Bool
    var updatedAt: Date

    var isFinished: Bool {
        totalCount > 0 && pendingIDs.isEmpty
    }

    var progressRatio: Double {
        guard totalCount > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completedIDs.count) / Double(totalCount)))
    }
}

struct AppPreferences: Codable, Equatable {
    var appearance: AppearanceMode = .system
    var defaultAccent: AccentType = .us
    var autoPronounceOnCard: Bool = false
    var autoPronounceOnFlip: Bool = false
    var hapticsEnabled: Bool = true
    var activeDeckID: String = Deck.builtInID
}

struct DailyStudyStats: Codable, Equatable {
    var dailyCounts: [String: Int] = [:]

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func dayKey(for date: Date = Date()) -> String {
        dayFormatter.string(from: date)
    }

    mutating func increment(for date: Date = Date()) {
        let key = Self.dayKey(for: date)
        dailyCounts[key, default: 0] += 1
    }

    mutating func decrement(for date: Date = Date()) {
        let key = Self.dayKey(for: date)
        let next = max(0, dailyCounts[key, default: 0] - 1)
        if next == 0 {
            dailyCounts.removeValue(forKey: key)
        } else {
            dailyCounts[key] = next
        }
    }

    func count(for date: Date = Date()) -> Int {
        dailyCounts[Self.dayKey(for: date), default: 0]
    }

    func currentStreak(referenceDate: Date = Date()) -> Int {
        let calendar = Calendar(identifier: .gregorian)
        var streak = 0
        var cursor = calendar.startOfDay(for: referenceDate)

        if count(for: cursor) == 0 {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor),
                  count(for: yesterday) > 0 else {
                return 0
            }
            cursor = yesterday
        }

        while count(for: cursor) > 0 {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return streak
    }
}

struct DeckStatsSummary: Equatable {
    let total: Int
    let mastered: Int
    let learning: Int
    let unseen: Int

    var masteryRatio: Double {
        guard total > 0 else { return 0 }
        return Double(mastered) / Double(total)
    }

    var learningRatio: Double {
        guard total > 0 else { return 0 }
        return Double(learning) / Double(total)
    }
}

struct StudyUndoSnapshot {
    let wordID: String
    let previousProgress: WordProgress?
    let previousSession: StudySessionState
    let previousStats: DailyStudyStats
}
