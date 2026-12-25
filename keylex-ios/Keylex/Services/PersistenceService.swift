import Foundation

final class PersistenceService {
    static let shared = PersistenceService()

    private let fileManager = FileManager.default
    private let baseDirectory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    private enum FileName {
        static let customDecks = "custom_decks.json"
        static let progress = "progress.json"
        static let sessions = "sessions.json"
        static let stats = "stats.json"
        static let preferences = "preferences.json"
    }

    init() {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        baseDirectory = appSupport.appendingPathComponent("Keylex", isDirectory: true)

        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        ensureDirectoryExists()
    }

    private func ensureDirectoryExists() {
        if !fileManager.fileExists(atPath: baseDirectory.path) {
            try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        }
    }

    private func fileURL(_ name: String) -> URL {
        ensureDirectoryExists()
        return baseDirectory.appendingPathComponent(name, isDirectory: false)
    }

    // MARK: - Built-in Deck

    func loadBuiltInDeck() -> Deck {
        guard let url = Bundle.main.url(forResource: "words", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rawWords = try? JSONDecoder().decode([RawBuiltInWord].self, from: data) else {
            return Deck(
                id: Deck.builtInID,
                title: "工作核心词库",
                subtitle: "内置词库",
                isBuiltIn: true,
                createdAt: Date(timeIntervalSince1970: 0),
                words: []
            )
        }

        let entries: [WordEntry] = rawWords.enumerated().map { index, raw in
            var meanings = raw.trans.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if let pos = raw.pos?.trimmingCharacters(in: .whitespacesAndNewlines), !pos.isEmpty {
                meanings = meanings.map { line in
                    let parsed = WordEntry.parseMeaningLine(line)
                    return parsed.pos == nil ? "\(pos) \(line)" : line
                }
            }
            return WordEntry(
                id: "builtin_\(index)",
                name: raw.name.trimmingCharacters(in: .whitespacesAndNewlines),
                trans: meanings,
                usphone: (raw.usphone ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                ukphone: (raw.ukphone ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                mnemonic: (raw.mnemonic ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                example: (raw.example ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                exampleTrans: (raw.exampleTrans ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }

        return Deck(
            id: Deck.builtInID,
            title: "工作核心词库",
            subtitle: "内置 · \(entries.count) 词",
            isBuiltIn: true,
            createdAt: Date(timeIntervalSince1970: 0),
            words: entries
        )
    }

    // MARK: - Generic Atomic Read/Write

    private func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        let url = fileURL(name)
        guard fileManager.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? decoder.decode(T.self, from: data)
    }

    private func save<T: Encodable>(_ value: T, to name: String) {
        let url = fileURL(name)
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    // MARK: - Domain Persistence

    func loadCustomDecks() -> [Deck] {
        load([Deck].self, from: FileName.customDecks) ?? []
    }

    func saveCustomDecks(_ decks: [Deck]) {
        save(decks, to: FileName.customDecks)
    }

    func loadProgress() -> [String: WordProgress] {
        load([String: WordProgress].self, from: FileName.progress) ?? [:]
    }

    func saveProgress(_ progress: [String: WordProgress]) {
        save(progress, to: FileName.progress)
    }

    func loadSessions() -> [String: StudySessionState] {
        load([String: StudySessionState].self, from: FileName.sessions) ?? [:]
    }

    func saveSessions(_ sessions: [String: StudySessionState]) {
        save(sessions, to: FileName.sessions)
    }

    func loadStats() -> DailyStudyStats {
        load(DailyStudyStats.self, from: FileName.stats) ?? DailyStudyStats()
    }

    func saveStats(_ stats: DailyStudyStats) {
        save(stats, to: FileName.stats)
    }

    func loadPreferences() -> AppPreferences {
        load(AppPreferences.self, from: FileName.preferences) ?? AppPreferences()
    }

    func savePreferences(_ preferences: AppPreferences) {
        save(preferences, to: FileName.preferences)
    }
}
