import Foundation
import SwiftUI

@MainActor
final class KeylexStore: ObservableObject {
    @Published private(set) var builtInDeck: Deck
    @Published private(set) var customDecks: [Deck]
    @Published private(set) var progressMap: [String: WordProgress]
    @Published private(set) var sessions: [String: StudySessionState]
    @Published var preferences: AppPreferences {
        didSet {
            persistence.savePreferences(preferences)
        }
    }
    @Published private(set) var stats: DailyStudyStats
    @Published private(set) var undoStack: [StudyUndoSnapshot] = []
    @Published var selectedTab: Int = 0

    private let persistence: PersistenceService

    init(persistence: PersistenceService = .shared) {
        self.persistence = persistence
        let builtIn = persistence.loadBuiltInDeck()
        let customs = persistence.loadCustomDecks()
        self.builtInDeck = builtIn
        self.customDecks = customs
        self.progressMap = persistence.loadProgress()
        self.sessions = persistence.loadSessions()
        var loadedPrefs = persistence.loadPreferences()
        self.stats = persistence.loadStats()

        // Ensure activeDeckID points to a valid deck
        let availableIDs = Set([builtIn.id] + customs.map { $0.id })
        if !availableIDs.contains(loadedPrefs.activeDeckID) {
            loadedPrefs.activeDeckID = builtIn.id
        }
        self.preferences = loadedPrefs

        ensureSessionExists(for: activeDeck.id)
    }

    // MARK: - Decks

    var allDecks: [Deck] {
        [builtInDeck] + customDecks
    }

    var activeDeck: Deck {
        allDecks.first(where: { $0.id == preferences.activeDeckID }) ?? builtInDeck
    }

    func deck(by id: String) -> Deck? {
        allDecks.first(where: { $0.id == id })
    }

    func word(by id: String, in deck: Deck? = nil) -> WordEntry? {
        let targetDeck = deck ?? activeDeck
        if let found = targetDeck.words.first(where: { $0.id == id }) {
            return found
        }
        for d in allDecks {
            if let found = d.words.first(where: { $0.id == id }) {
                return found
            }
        }
        return nil
    }

    func selectDeck(id: String) {
        guard deck(by: id) != nil else { return }
        if preferences.activeDeckID != id {
            preferences.activeDeckID = id
            undoStack.removeAll()
        }
        ensureSessionExists(for: id)
    }

    @discardableResult
    func addImportedDeck(title: String, words: [WordEntry], switchToDeck: Bool = true) -> Deck {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = trimmed.isEmpty ? "导入词库" : trimmed
        let newDeck = Deck(
            id: "deck_\(UUID().uuidString)",
            title: finalTitle,
            subtitle: "导入 · \(words.count) 词",
            isBuiltIn: false,
            createdAt: Date(),
            words: words
        )
        customDecks.insert(newDeck, at: 0)
        persistence.saveCustomDecks(customDecks)

        if switchToDeck {
            preferences.activeDeckID = newDeck.id
            undoStack.removeAll()
            startOrRebuildSession(for: newDeck.id, filter: .all, shuffle: false)
            selectedTab = 0
        } else {
            ensureSessionExists(for: newDeck.id)
        }
        return newDeck
    }

    func renameDeck(id: String, newTitle: String) {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = customDecks.firstIndex(where: { $0.id == id }) else { return }
        customDecks[index].title = trimmed
        persistence.saveCustomDecks(customDecks)
    }

    func deleteDeck(id: String) {
        guard let index = customDecks.firstIndex(where: { $0.id == id }) else { return }
        let removed = customDecks.remove(at: index)
        persistence.saveCustomDecks(customDecks)

        // Clean up progress and session for deleted deck
        let removedIDs = Set(removed.words.map { $0.id })
        for wordID in removedIDs {
            progressMap.removeValue(forKey: wordID)
        }
        sessions.removeValue(forKey: id)
        persistence.saveProgress(progressMap)
        persistence.saveSessions(sessions)

        if preferences.activeDeckID == id {
            preferences.activeDeckID = builtInDeck.id
            undoStack.removeAll()
            ensureSessionExists(for: builtInDeck.id)
        }
    }

    // MARK: - Study Session & Review Queue

    var currentSession: StudySessionState {
        if let existing = sessions[activeDeck.id] {
            return existing
        }
        let created = makeSession(for: activeDeck, filter: .all, shuffle: false)
        return created
    }

    var currentWord: WordEntry? {
        guard let id = currentSession.pendingIDs.first else { return nil }
        return word(by: id, in: activeDeck)
    }

    var upcomingWords: [WordEntry] {
        currentSession.pendingIDs.dropFirst().prefix(2).compactMap { word(by: $0, in: activeDeck) }
    }

    var canUndo: Bool {
        !undoStack.isEmpty
    }

    func ensureSessionExists(for deckID: String) {
        guard let targetDeck = deck(by: deckID) else { return }
        let validIDs = Set(targetDeck.words.map { $0.id })

        if var existing = sessions[deckID] {
            let filteredPending = existing.pendingIDs.filter { validIDs.contains($0) }
            let filteredCompleted = existing.completedIDs.filter { validIDs.contains($0) }
            let filteredUnknown = existing.sessionUnknownIDs.filter { validIDs.contains($0) }
            if filteredPending.count != existing.pendingIDs.count
                || filteredCompleted.count != existing.completedIDs.count
                || filteredUnknown.count != existing.sessionUnknownIDs.count {
                existing.pendingIDs = filteredPending
                existing.completedIDs = filteredCompleted
                existing.sessionUnknownIDs = filteredUnknown
                existing.totalCount = max(existing.totalCount, filteredPending.count + filteredCompleted.count)
                sessions[deckID] = existing
                persistence.saveSessions(sessions)
            }
            return
        }

        let created = makeSession(for: targetDeck, filter: .all, shuffle: false)
        sessions[deckID] = created
        persistence.saveSessions(sessions)
    }

    func startOrRebuildSession(
        for deckID: String? = nil,
        filter: StudyFilter? = nil,
        shuffle: Bool? = nil,
        startingAt wordID: String? = nil
    ) {
        let targetID = deckID ?? activeDeck.id
        guard let targetDeck = deck(by: targetID) else { return }

        let existing = sessions[targetID]
        let chosenFilter = filter ?? existing?.filter ?? .all
        let chosenShuffle = shuffle ?? existing?.isShuffled ?? false

        var newSession = makeSession(
            for: targetDeck,
            filter: chosenFilter,
            shuffle: chosenShuffle,
            startingAt: wordID
        )
        newSession.updatedAt = Date()
        sessions[targetID] = newSession
        undoStack.removeAll()
        persistence.saveSessions(sessions)

        if targetID != preferences.activeDeckID {
            preferences.activeDeckID = targetID
        }
    }

    func jumpToWord(wordID: String, in deckID: String? = nil) {
        let targetID = deckID ?? activeDeck.id
        selectDeck(id: targetID)
        startOrRebuildSession(for: targetID, filter: .all, shuffle: false, startingAt: wordID)
        selectedTab = 0
    }

    func toggleShuffle() {
        let current = currentSession
        let nextShuffle = !current.isShuffled
        if current.isFinished {
            startOrRebuildSession(for: activeDeck.id, filter: current.filter, shuffle: nextShuffle)
            return
        }

        var updated = current
        updated.isShuffled = nextShuffle
        if nextShuffle {
            updated.pendingIDs.shuffle()
        } else {
            let orderMap = Dictionary(uniqueKeysWithValues: activeDeck.words.enumerated().map { ($0.element.id, $0.offset) })
            updated.pendingIDs.sort { (orderMap[$0] ?? Int.max) < (orderMap[$1] ?? Int.max) }
        }
        updated.updatedAt = Date()
        sessions[activeDeck.id] = updated
        persistence.saveSessions(sessions)
    }

    func recordDecision(known: Bool) {
        var session = currentSession
        guard let wordID = session.pendingIDs.first else { return }

        // Save undo snapshot (capped at 20)
        let snapshot = StudyUndoSnapshot(
            wordID: wordID,
            previousProgress: progressMap[wordID],
            previousSession: session,
            previousStats: stats
        )
        undoStack.append(snapshot)
        if undoStack.count > 20 {
            undoStack.removeFirst()
        }

        // Update word progress
        var progress = progressMap[wordID] ?? WordProgress()
        progress.reviewCount += 1
        progress.lastReviewedAt = Date()

        session.pendingIDs.removeFirst()

        if known {
            progress.status = .mastered
            progress.knownStreak += 1
            if !session.completedIDs.contains(wordID) {
                session.completedIDs.append(wordID)
            }
        } else {
            progress.status = .learning
            progress.knownStreak = 0
            progress.lapses += 1
            if !session.sessionUnknownIDs.contains(wordID) {
                session.sessionUnknownIDs.append(wordID)
            }
            // Re-insert unfamiliar word back into the review queue so it cycles back
            let insertIndex = min(3, session.pendingIDs.count)
            session.pendingIDs.insert(wordID, at: insertIndex)
        }

        progressMap[wordID] = progress
        session.updatedAt = Date()
        sessions[activeDeck.id] = session
        stats.increment()

        persistence.saveProgress(progressMap)
        persistence.saveSessions(sessions)
        persistence.saveStats(stats)
    }

    func undoLastDecision() {
        guard let snapshot = undoStack.popLast() else { return }
        if let prev = snapshot.previousProgress {
            progressMap[snapshot.wordID] = prev
        } else {
            progressMap.removeValue(forKey: snapshot.wordID)
        }
        sessions[snapshot.previousSession.deckID] = snapshot.previousSession
        stats = snapshot.previousStats

        persistence.saveProgress(progressMap)
        persistence.saveSessions(sessions)
        persistence.saveStats(stats)
    }

    func reviewSessionUnknowns() {
        let unknowns = currentSession.sessionUnknownIDs
        let validIDs = Set(activeDeck.words.map { $0.id })
        let filtered = unknowns.filter { validIDs.contains($0) }
        guard !filtered.isEmpty else {
            startOrRebuildSession(for: activeDeck.id, filter: .needsReview, shuffle: false)
            return
        }

        let focused = StudySessionState(
            deckID: activeDeck.id,
            pendingIDs: filtered,
            completedIDs: [],
            sessionUnknownIDs: [],
            totalCount: filtered.count,
            filter: .needsReview,
            isShuffled: false,
            updatedAt: Date()
        )
        sessions[activeDeck.id] = focused
        undoStack.removeAll()
        persistence.saveSessions(sessions)
    }

    // MARK: - Word Progress & Mnemonics

    func status(for wordID: String) -> WordStatus {
        progressMap[wordID]?.status ?? .new
    }

    func progress(for wordID: String) -> WordProgress {
        progressMap[wordID] ?? WordProgress()
    }

    func setWordStatus(wordID: String, status: WordStatus) {
        var entry = progressMap[wordID] ?? WordProgress()
        entry.status = status
        entry.lastReviewedAt = Date()
        if status == .mastered {
            entry.knownStreak = max(1, entry.knownStreak)
        } else if status == .new {
            entry.knownStreak = 0
            entry.reviewCount = 0
            entry.lapses = 0
            entry.lastReviewedAt = nil
        }
        progressMap[wordID] = entry
        persistence.saveProgress(progressMap)
    }

    func effectiveMnemonic(for word: WordEntry) -> String {
        if let custom = progressMap[word.id]?.customMnemonic {
            return custom.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return word.mnemonic.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func updateMnemonic(for wordID: String, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var entry = progressMap[wordID] ?? WordProgress()
        entry.customMnemonic = trimmed.isEmpty ? nil : trimmed
        progressMap[wordID] = entry
        persistence.saveProgress(progressMap)
    }

    func resetDeckProgress(deckID: String) {
        guard let targetDeck = deck(by: deckID) else { return }
        for word in targetDeck.words {
            if let existing = progressMap[word.id] {
                if let mnemonic = existing.customMnemonic, !mnemonic.isEmpty {
                    progressMap[word.id] = WordProgress(customMnemonic: mnemonic)
                } else {
                    progressMap.removeValue(forKey: word.id)
                }
            }
        }
        persistence.saveProgress(progressMap)
        startOrRebuildSession(for: deckID, filter: .all, shuffle: false)
    }

    // MARK: - Stats

    var todayReviewedCount: Int {
        stats.count(for: Date())
    }

    var currentStreakDays: Int {
        stats.currentStreak(referenceDate: Date())
    }

    var totalWordsAcrossAllDecks: Int {
        allDecks.reduce(0) { $0 + $1.words.count }
    }

    var totalMasteredAcrossAllDecks: Int {
        allDecks.reduce(0) { sum, deck in
            sum + deck.words.filter { status(for: $0.id) == .mastered }.count
        }
    }

    func deckStats(for deck: Deck) -> DeckStatsSummary {
        var mastered = 0
        var learning = 0
        var unseen = 0
        for word in deck.words {
            switch status(for: word.id) {
            case .mastered: mastered += 1
            case .learning: learning += 1
            case .new: unseen += 1
            }
        }
        return DeckStatsSummary(
            total: deck.words.count,
            mastered: mastered,
            learning: learning,
            unseen: unseen
        )
    }

    func flushAll() {
        persistence.saveCustomDecks(customDecks)
        persistence.saveProgress(progressMap)
        persistence.saveSessions(sessions)
        persistence.saveStats(stats)
        persistence.savePreferences(preferences)
    }

    // MARK: - Private Session Builder

    private func makeSession(
        for deck: Deck,
        filter: StudyFilter,
        shuffle: Bool,
        startingAt wordID: String? = nil
    ) -> StudySessionState {
        var pool: [WordEntry]
        switch filter {
        case .all:
            pool = deck.words
        case .unmastered:
            pool = deck.words.filter { status(for: $0.id) != .mastered }
        case .needsReview:
            pool = deck.words.filter { status(for: $0.id) == .learning }
        }

        var ids = pool.map { $0.id }
        if shuffle {
            ids.shuffle()
        }

        if let targetID = wordID, let idx = ids.firstIndex(of: targetID) {
            let tail = Array(ids[idx...])
            let head = Array(ids[..<idx])
            ids = tail + head
        }

        return StudySessionState(
            deckID: deck.id,
            pendingIDs: ids,
            completedIDs: [],
            sessionUnknownIDs: [],
            totalCount: ids.count,
            filter: filter,
            isShuffled: shuffle,
            updatedAt: Date()
        )
    }
}
