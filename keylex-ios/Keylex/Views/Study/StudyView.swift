import SwiftUI

struct StudyView: View {
    @EnvironmentObject private var store: KeylexStore
    @EnvironmentObject private var audio: PronunciationService

    @State private var isFlipped: Bool = false
    @State private var dragOffset: CGSize = .zero
    @State private var isAnimatingOut: Bool = false
    @State private var showDeckSwitcher: Bool = false
    @State private var showImportSheet: Bool = false
    @State private var editingMnemonicWord: WordEntry?
    @State private var mnemonicDraft: String = ""
    @State private var showResetAlert: Bool = false

    private var session: StudySessionState {
        store.currentSession
    }

    private var activeWord: WordEntry? {
        store.currentWord
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, KeylexTheme.pagePadding)
                    .padding(.top, 8)
                    .padding(.bottom, 12)

                progressSection
                    .padding(.horizontal, KeylexTheme.pagePadding)
                    .padding(.bottom, 14)

                cardStage
                    .padding(.horizontal, KeylexTheme.pagePadding)

                if activeWord != nil {
                    actionBar
                        .padding(.horizontal, KeylexTheme.pagePadding)
                        .padding(.top, 18)
                        .padding(.bottom, 14)
                } else {
                    Spacer(minLength: 16)
                }
            }
            .background(KeylexTheme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showDeckSwitcher) {
                DeckSwitcherSheet {
                    showImportSheet = true
                }
            }
            .sheet(isPresented: $showImportSheet) {
                ImportDeckSheet()
            }
            .sheet(item: $editingMnemonicWord) { word in
                MnemonicEditorSheet(word: word, draft: $mnemonicDraft) { savedText in
                    store.updateMnemonic(for: word.id, text: savedText)
                }
            }
            .alert("重新开始本轮", isPresented: $showResetAlert) {
                Button("取消", role: .cancel) {}
                Button("重新开始", role: .destructive) {
                    resetCardVisualState()
                    store.startOrRebuildSession(for: store.activeDeck.id, filter: session.filter, shuffle: session.isShuffled)
                }
            } message: {
                Text("将清空本轮排队进度并重新开始当前筛选范围，已保存的掌握记录会保留。")
            }
            .onChange(of: store.preferences.activeDeckID) { _ in
                resetCardVisualState()
            }
            .onChange(of: activeWord?.id) { newID in
                if let newID = newID,
                   store.preferences.autoPronounceOnCard,
                   let word = store.word(by: newID, in: store.activeDeck) {
                    audio.speak(text: word.name, accent: store.preferences.defaultAccent)
                }
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                showDeckSwitcher = true
            } label: {
                HStack(spacing: 6) {
                    Text(store.activeDeck.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(KeylexTheme.textPrimary)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(KeylexTheme.textSecondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                        .fill(KeylexTheme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                        .strokeBorder(KeylexTheme.border, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            AccentTogglePill(
                accent: Binding(
                    get: { store.preferences.defaultAccent },
                    set: { store.preferences.defaultAccent = $0 }
                )
            ) { newAccent in
                HapticsService.selection(enabled: store.preferences.hapticsEnabled)
                if let word = activeWord {
                    audio.speak(text: word.name, accent: newAccent)
                }
            }

            Menu {
                Section("学习范围") {
                    ForEach(StudyFilter.allCases) { filter in
                        Button {
                            resetCardVisualState()
                            store.startOrRebuildSession(for: store.activeDeck.id, filter: filter, shuffle: session.isShuffled)
                        } label: {
                            HStack {
                                Text(filter.label)
                                if session.filter == filter {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section("队列选项") {
                    Button {
                        store.toggleShuffle()
                        resetCardVisualState()
                    } label: {
                        Label(
                            session.isShuffled ? "切换为顺序" : "随机打乱队列",
                            systemImage: session.isShuffled ? "list.number" : "shuffle"
                        )
                    }

                    Toggle(isOn: Binding(
                        get: { store.preferences.autoPronounceOnCard },
                        set: { store.preferences.autoPronounceOnCard = $0 }
                    )) {
                        Label("切卡自动发音", systemImage: "speaker.wave.2")
                    }

                    Button {
                        showResetAlert = true
                    } label: {
                        Label("重新开始本轮", systemImage: "arrow.counterclockwise")
                    }
                }
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(KeylexTheme.textPrimary)
                    .frame(width: 36, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                            .fill(KeylexTheme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                            .strokeBorder(KeylexTheme.border, lineWidth: 1)
                    )
            }
        }
    }

    // MARK: - Progress Section

    private var progressSection: some View {
        VStack(spacing: 7) {
            SlimProgressBar(progress: session.progressRatio, height: 5)

            HStack {
                HStack(spacing: 8) {
                    Text("已掌握 \(session.completedIDs.count) / \(session.totalCount)")
                        .font(.caption.weight(.medium))
                        .foregroundColor(KeylexTheme.textPrimary)
                        .monospacedDigit()

                    if session.filter != .all {
                        Text(session.filter.label)
                            .font(.caption2.weight(.medium))
                            .foregroundColor(KeylexTheme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(KeylexTheme.accentSoft)
                            )
                    }

                    if session.isShuffled {
                        Text("随机")
                            .font(.caption2.weight(.medium))
                            .foregroundColor(KeylexTheme.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(KeylexTheme.neutralSoft)
                            )
                    }
                }

                Spacer()

                Text("待复习 \(session.pendingIDs.count)")
                    .font(.caption.weight(.medium))
                    .foregroundColor(KeylexTheme.textSecondary)
                    .monospacedDigit()
            }
        }
    }

    // MARK: - Card Stage

    private var cardStage: some View {
        GeometryReader { geo in
            let maxCardHeight = max(320, min(520, geo.size.height - 16))
            let dragFraction = min(1.0, abs(Double(dragOffset.width)) / 140.0)

            ZStack {
                if let current = activeWord {
                    let previewCards = store.upcomingWords
                    ForEach(Array(previewCards.enumerated().reversed()), id: \.element.id) { index, previewWord in
                        let depth = Double(index + 1)
                        let baseScale = 1.0 - (depth * 0.045)
                        let scale = min(1.0, baseScale + (index == 0 ? dragFraction * 0.045 : 0))
                        let yOffset = CGFloat(depth * 12.0) - (index == 0 ? CGFloat(dragFraction * 10.0) : 0)

                        SurfaceCard(
                            cornerRadius: KeylexTheme.radiusCard,
                            padding: 24,
                            borderColor: KeylexTheme.border,
                            backgroundColor: KeylexTheme.surface
                        ) {
                            VStack {
                                Spacer()
                                Text(previewWord.name)
                                    .font(.title2.weight(.bold))
                                    .foregroundColor(KeylexTheme.textWeak.opacity(0.45))
                                Spacer()
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: maxCardHeight)
                        .scaleEffect(scale)
                        .offset(y: yOffset)
                        .opacity(1.0 - depth * 0.22)
                        .allowsHitTesting(false)
                    }

                    let wordProgress = store.progress(for: current.id)
                    let isSpeakingCurrent = audio.isSpeaking && audio.activeText == current.name

                    FlashcardView(
                        word: current,
                        status: wordProgress.status,
                        progress: wordProgress,
                        mnemonic: store.effectiveMnemonic(for: current),
                        accent: store.preferences.defaultAccent,
                        isFlipped: isFlipped,
                        dragOffsetWidth: dragOffset.width,
                        isSpeakingCurrent: isSpeakingCurrent,
                        onFlip: {
                            flipCurrentCard(current)
                        },
                        onSpeakWord: {
                            audio.speak(text: current.name, accent: store.preferences.defaultAccent)
                            HapticsService.light(enabled: store.preferences.hapticsEnabled)
                        },
                        onSpeakExample: {
                            audio.speak(text: current.example, accent: store.preferences.defaultAccent)
                            HapticsService.light(enabled: store.preferences.hapticsEnabled)
                        },
                        onEditMnemonic: {
                            mnemonicDraft = store.effectiveMnemonic(for: current)
                            editingMnemonicWord = current
                        }
                    )
                    .id(current.id)
                    .frame(maxWidth: .infinity)
                    .frame(height: maxCardHeight)
                    .offset(x: dragOffset.width, y: dragOffset.height * 0.28)
                    .rotationEffect(.degrees(Double(dragOffset.width) / 26.0))
                    .gesture(swipeGesture)
                } else {
                    emptyOrCompletedView
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard !isAnimatingOut else { return }
                dragOffset = value.translation
            }
            .onEnded { value in
                guard !isAnimatingOut else { return }
                let threshold: CGFloat = 95
                let predicted = value.predictedEndTranslation.width
                if value.translation.width > threshold || predicted > 170 {
                    commitSwipe(known: true)
                } else if value.translation.width < -threshold || predicted < -170 {
                    commitSwipe(known: false)
                } else {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    // MARK: - Bottom Action Bar

    private var actionBar: some View {
        HStack(spacing: 12) {
            Button {
                commitSwipe(known: false)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.subheadline.weight(.semibold))
                    Text("不认识")
                        .font(.body.weight(.semibold))
                }
                .foregroundColor(KeylexTheme.danger)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(KeylexTheme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(KeylexTheme.danger.opacity(0.42), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(isAnimatingOut)

            Button {
                undoLast()
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(store.canUndo ? KeylexTheme.textPrimary : KeylexTheme.textWeak)
                    .frame(width: 52, height: 52)
                    .background(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(KeylexTheme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(KeylexTheme.border, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!store.canUndo || isAnimatingOut)
            .accessibilityLabel("撤销上一张")

            Button {
                commitSwipe(known: true)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.bold))
                    Text("认识")
                        .font(.body.weight(.semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(KeylexTheme.accent)
                )
            }
            .buttonStyle(.plain)
            .disabled(isAnimatingOut)
        }
    }

    // MARK: - Completed / Empty View

    @ViewBuilder
    private var emptyOrCompletedView: some View {
        if session.isFinished {
            SurfaceCard(cornerRadius: KeylexTheme.radiusCard, padding: 24) {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(KeylexTheme.success)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("本轮学习已完成")
                                .font(.title3.weight(.bold))
                                .foregroundColor(KeylexTheme.textPrimary)
                            Text(store.activeDeck.title)
                                .font(.subheadline)
                                .foregroundColor(KeylexTheme.textSecondary)
                        }
                    }

                    HStack(spacing: 10) {
                        summaryMetricBox(title: "本轮掌握", value: "\(session.completedIDs.count)", tint: KeylexTheme.success)
                        summaryMetricBox(title: "曾标生词", value: "\(session.sessionUnknownIDs.count)", tint: KeylexTheme.warning)
                        summaryMetricBox(title: "今日累计", value: "\(store.todayReviewedCount)", tint: KeylexTheme.accent)
                    }

                    VStack(spacing: 10) {
                        if !session.sessionUnknownIDs.isEmpty {
                            Button {
                                resetCardVisualState()
                                store.reviewSessionUnknowns()
                            } label: {
                                Text("复习本轮生词（\(session.sessionUnknownIDs.count)）")
                                    .font(.body.weight(.semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 48)
                                    .background(
                                        RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                                            .fill(KeylexTheme.accent)
                                    )
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            resetCardVisualState()
                            store.startOrRebuildSession(for: store.activeDeck.id, filter: .all, shuffle: session.isShuffled)
                        } label: {
                            Text("重新开始全部词汇")
                                .font(.body.weight(.semibold))
                                .foregroundColor(KeylexTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(
                                    RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                                        .fill(KeylexTheme.canvasSecondary)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                                        .strokeBorder(KeylexTheme.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else {
            EmptyStateView(
                icon: "rectangle.stack",
                title: session.filter == .all ? "当前词库为空" : "该筛选下暂无词汇",
                subtitle: session.filter == .all ? "可点击右上角切换词库，或导入自己的单词。" : "切换回「全部」继续学习。",
                actionTitle: session.filter == .all ? "导入新词库" : "学习全部词汇"
            ) {
                if session.filter == .all {
                    showImportSheet = true
                } else {
                    store.startOrRebuildSession(for: store.activeDeck.id, filter: .all, shuffle: false)
                }
            }
        }
    }

    private func summaryMetricBox(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundColor(KeylexTheme.textSecondary)
            Text(value)
                .font(.title2.weight(.bold))
                .foregroundColor(tint)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(KeylexTheme.canvasSecondary)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(KeylexTheme.border, lineWidth: 1)
        )
    }

    // MARK: - Interactions

    private func flipCurrentCard(_ word: WordEntry) {
        HapticsService.light(enabled: store.preferences.hapticsEnabled)
        isFlipped.toggle()
        if isFlipped && store.preferences.autoPronounceOnFlip {
            audio.speak(text: word.name, accent: store.preferences.defaultAccent)
        }
    }

    private func commitSwipe(known: Bool) {
        guard !isAnimatingOut, activeWord != nil else { return }
        isAnimatingOut = true

        if known {
            HapticsService.success(enabled: store.preferences.hapticsEnabled)
        } else {
            HapticsService.warning(enabled: store.preferences.hapticsEnabled)
        }

        let targetX: CGFloat = known ? 520 : -520
        withAnimation(.easeIn(duration: 0.21)) {
            dragOffset = CGSize(width: targetX, height: 24)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            store.recordDecision(known: known)
            isFlipped = false
            dragOffset = .zero
            isAnimatingOut = false
        }
    }

    private func undoLast() {
        guard store.canUndo else { return }
        HapticsService.selection(enabled: store.preferences.hapticsEnabled)
        resetCardVisualState()
        store.undoLastDecision()
    }

    private func resetCardVisualState() {
        dragOffset = .zero
        isFlipped = false
        isAnimatingOut = false
    }
}

private struct MnemonicEditorSheet: View {
    let word: WordEntry
    @Binding var draft: String
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(word.name)
                        .font(.title3.weight(.bold))
                        .foregroundColor(KeylexTheme.textPrimary)
                    Text(word.primaryDefinitionPreview)
                        .font(.subheadline)
                        .foregroundColor(KeylexTheme.textSecondary)
                }

                TextField("输入谐音、词根或记忆提示…", text: $draft, axis: .vertical)
                    .lineLimit(3...6)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                            .fill(KeylexTheme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                            .strokeBorder(KeylexTheme.border, lineWidth: 1)
                    )

                Text("留空保存即可清除当前助记。")
                    .font(.caption)
                    .foregroundColor(KeylexTheme.textWeak)

                Spacer()
            }
            .padding(KeylexTheme.pagePadding)
            .background(KeylexTheme.canvas.ignoresSafeArea())
            .navigationTitle("谐音 / 助记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundColor(KeylexTheme.textSecondary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(draft)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundColor(KeylexTheme.accent)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
