import SwiftUI

struct VocabularyView: View {
    @EnvironmentObject private var store: KeylexStore
    @EnvironmentObject private var audio: PronunciationService

    @State private var searchQuery: String = ""
    @State private var filter: VocabListFilter = .all
    @State private var showImportSheet: Bool = false
    @State private var selectedWord: WordEntry?
    @State private var deckPendingDelete: Deck?
    @State private var deckPendingRename: Deck?
    @State private var renameText: String = ""

    private var activeDeck: Deck {
        store.activeDeck
    }

    private var summary: DeckStatsSummary {
        store.deckStats(for: activeDeck)
    }

    private var filteredWords: [WordEntry] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return activeDeck.words.filter { word in
            let status = store.status(for: word.id)
            let matchesFilter: Bool
            switch filter {
            case .all: matchesFilter = true
            case .new: matchesFilter = status == .new
            case .learning: matchesFilter = status == .learning
            case .mastered: matchesFilter = status == .mastered
            }
            guard matchesFilter else { return false }
            guard !query.isEmpty else { return true }

            if word.name.lowercased().contains(query) { return true }
            if word.trans.contains(where: { $0.lowercased().contains(query) }) { return true }
            if store.effectiveMnemonic(for: word).lowercased().contains(query) { return true }
            if word.example.lowercased().contains(query) { return true }
            return false
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KeylexTheme.sectionSpacing) {
                    headerRow

                    deckStrip

                    metricsRow

                    searchBar

                    filterChips

                    wordListSection
                }
                .padding(.horizontal, KeylexTheme.pagePadding)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(KeylexTheme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showImportSheet) {
                ImportDeckSheet()
            }
            .sheet(item: $selectedWord) { word in
                WordDetailSheet(word: word, deckID: activeDeck.id)
            }
            .alert("删除词库", isPresented: Binding(
                get: { deckPendingDelete != nil },
                set: { if !$0 { deckPendingDelete = nil } }
            )) {
                Button("取消", role: .cancel) { deckPendingDelete = nil }
                Button("删除", role: .destructive) {
                    if let target = deckPendingDelete {
                        store.deleteDeck(id: target.id)
                    }
                    deckPendingDelete = nil
                }
            } message: {
                Text("将删除「\(deckPendingDelete?.title ?? "")」及对应学习记录。")
            }
            .alert("重命名词库", isPresented: Binding(
                get: { deckPendingRename != nil },
                set: { if !$0 { deckPendingRename = nil } }
            )) {
                TextField("词库名称", text: $renameText)
                Button("取消", role: .cancel) { deckPendingRename = nil }
                Button("保存") {
                    if let target = deckPendingRename {
                        store.renameDeck(id: target.id, newTitle: renameText)
                    }
                    deckPendingRename = nil
                }
            }
        }
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("词库")
                    .font(.largeTitle.weight(.bold))
                    .foregroundColor(KeylexTheme.textPrimary)
                Text("共 \(store.allDecks.count) 个词库 · \(store.totalWordsAcrossAllDecks) 词")
                    .font(.caption)
                    .foregroundColor(KeylexTheme.textSecondary)
                    .monospacedDigit()
            }

            Spacer()

            Button {
                showImportSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                    Text("导入")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                        .fill(KeylexTheme.accent)
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Deck Strip

    private var deckStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(store.allDecks) { deck in
                    let isSelected = deck.id == activeDeck.id
                    let ds = store.deckStats(for: deck)

                    Button {
                        store.selectDeck(id: deck.id)
                        HapticsService.selection(enabled: store.preferences.hapticsEnabled)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(deck.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(isSelected ? KeylexTheme.accent : KeylexTheme.textPrimary)
                                    .lineLimit(1)

                                if !deck.isBuiltIn {
                                    Image(systemName: "square.and.arrow.down")
                                        .font(.caption2)
                                        .foregroundColor(KeylexTheme.textWeak)
                                }
                            }

                            Text("\(ds.mastered)/\(ds.total) 已掌握")
                                .font(.caption2)
                                .foregroundColor(KeylexTheme.textSecondary)
                                .monospacedDigit()

                            SlimProgressBar(progress: ds.masteryRatio, height: 3)
                        }
                        .padding(12)
                        .frame(width: 156, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isSelected ? KeylexTheme.surface : KeylexTheme.canvasSecondary)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(isSelected ? KeylexTheme.accent : KeylexTheme.border, lineWidth: isSelected ? 1.5 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if !deck.isBuiltIn {
                            Button {
                                renameText = deck.title
                                deckPendingRename = deck
                            } label: {
                                Label("重命名", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                deckPendingDelete = deck
                            } label: {
                                Label("删除词库", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Metrics Row

    private var metricsRow: some View {
        HStack(spacing: 10) {
            metricCard(title: "总词数", value: summary.total, targetFilter: .all, tint: KeylexTheme.textPrimary)
            metricCard(title: "已掌握", value: summary.mastered, targetFilter: .mastered, tint: KeylexTheme.success)
            metricCard(title: "需复习", value: summary.learning, targetFilter: .learning, tint: KeylexTheme.warning)
        }
    }

    private func metricCard(title: String, value: Int, targetFilter: VocabListFilter, tint: Color) -> some View {
        let isActive = filter == targetFilter
        return Button {
            filter = targetFilter
            HapticsService.selection(enabled: store.preferences.hapticsEnabled)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.caption)
                    .foregroundColor(KeylexTheme.textSecondary)
                Text("\(value)")
                    .font(.title2.weight(.bold))
                    .foregroundColor(tint)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(KeylexTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isActive ? KeylexTheme.accentBorder : KeylexTheme.border, lineWidth: isActive ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Search & Filter

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline)
                .foregroundColor(KeylexTheme.textWeak)

            TextField("搜索英文、释义或例句", text: $searchQuery)
                .font(.subheadline)
                .foregroundColor(KeylexTheme.textPrimary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundColor(KeylexTheme.textWeak)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                .fill(KeylexTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                .strokeBorder(KeylexTheme.border, lineWidth: 1)
        )
    }

    private var filterChips: some View {
        HStack(spacing: 8) {
            ForEach(VocabListFilter.allCases) { item in
                let isSelected = filter == item
                Button {
                    filter = item
                    HapticsService.selection(enabled: store.preferences.hapticsEnabled)
                } label: {
                    Text(item.label)
                        .font(.caption.weight(isSelected ? .semibold : .medium))
                        .foregroundColor(isSelected ? KeylexTheme.accent : KeylexTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? KeylexTheme.accentSoft : KeylexTheme.surface)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(isSelected ? KeylexTheme.accentBorder : KeylexTheme.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }

    // MARK: - Word List

    @ViewBuilder
    private var wordListSection: some View {
        let items = filteredWords
        if items.isEmpty {
            EmptyStateView(
                icon: "magnifyingglass",
                title: "没有匹配的词条",
                subtitle: "尝试调整搜索关键词或切换筛选状态。",
                actionTitle: "清空筛选"
            ) {
                searchQuery = ""
                filter = .all
            }
            .padding(.top, 12)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, word in
                    wordRow(word)
                    if index < items.count - 1 {
                        Rectangle()
                            .fill(KeylexTheme.border)
                            .frame(height: 1)
                            .padding(.leading, 16)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: KeylexTheme.radiusPanel, style: .continuous)
                    .fill(KeylexTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: KeylexTheme.radiusPanel, style: .continuous)
                    .strokeBorder(KeylexTheme.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: KeylexTheme.radiusPanel, style: .continuous))
        }
    }

    private func wordRow(_ word: WordEntry) -> some View {
        let status = store.status(for: word.id)
        let isSpeaking = audio.isSpeaking && audio.activeText == word.name

        return HStack(spacing: 12) {
            Button {
                selectedWord = word
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(word.name)
                        .font(.body.weight(.semibold))
                        .foregroundColor(KeylexTheme.textPrimary)
                        .lineLimit(1)

                    Text(word.primaryDefinitionPreview)
                        .font(.caption)
                        .foregroundColor(KeylexTheme.textSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                audio.speak(text: word.name, accent: store.preferences.defaultAccent)
                HapticsService.light(enabled: store.preferences.hapticsEnabled)
            } label: {
                Image(systemName: isSpeaking ? "waveform" : "speaker.wave.2")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(isSpeaking ? KeylexTheme.accent : KeylexTheme.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isSpeaking ? KeylexTheme.accentSoft : KeylexTheme.canvasSecondary)
                    )
            }
            .buttonStyle(.plain)

            statusIndicator(status)

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundColor(KeylexTheme.textWeak)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func statusIndicator(_ status: WordStatus) -> some View {
        let color: Color
        switch status {
        case .mastered: color = KeylexTheme.success
        case .learning: color = KeylexTheme.warning
        case .new: color = KeylexTheme.textWeak
        }
        return Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .accessibilityLabel(status.label)
    }
}
