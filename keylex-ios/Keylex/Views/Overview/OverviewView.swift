import SwiftUI

struct OverviewView: View {
    @EnvironmentObject private var store: KeylexStore
    @EnvironmentObject private var audio: PronunciationService

    @State private var showImportSheet: Bool = false
    @State private var showResetAlert: Bool = false
    @State private var cacheSizeText: String = "0 KB"
    @State private var cacheClearedNotice: Bool = false

    private var activeSummary: DeckStatsSummary {
        store.deckStats(for: store.activeDeck)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KeylexTheme.sectionSpacing) {
                    header

                    statsBentoGrid

                    activeDeckBreakdownCard

                    preferencesCard

                    dataCard

                    footer
                }
                .padding(.horizontal, KeylexTheme.pagePadding)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .background(KeylexTheme.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showImportSheet) {
                ImportDeckSheet()
            }
            .alert("重置当前词库学习记录", isPresented: $showResetAlert) {
                Button("取消", role: .cancel) {}
                Button("重置", role: .destructive) {
                    store.resetDeckProgress(deckID: store.activeDeck.id)
                    HapticsService.warning(enabled: store.preferences.hapticsEnabled)
                }
            } message: {
                Text("将清空「\(store.activeDeck.title)」的掌握状态与复习次数，自定义的谐音助记会保留。")
            }
            .onAppear {
                refreshCacheSize()
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("概览")
                .font(.largeTitle.weight(.bold))
                .foregroundColor(KeylexTheme.textPrimary)
            Text("学习统计与偏好设置")
                .font(.caption)
                .foregroundColor(KeylexTheme.textSecondary)
        }
    }

    // MARK: - 2x2 Bento Stats

    private var statsBentoGrid: some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: 10),
                GridItem(.flexible(), spacing: 10)
            ],
            spacing: 10
        ) {
            bentoStat(title: "今日练习", value: "\(store.todayReviewedCount)", unit: "次", tint: KeylexTheme.accent)
            bentoStat(title: "连续天数", value: "\(store.currentStreakDays)", unit: "天", tint: KeylexTheme.textPrimary)
            bentoStat(title: "累计掌握", value: "\(store.totalMasteredAcrossAllDecks)", unit: "词", tint: KeylexTheme.success)
            bentoStat(title: "词库总数", value: "\(store.allDecks.count)", unit: "个", tint: KeylexTheme.textPrimary)
        }
    }

    private func bentoStat(title: String, value: String, unit: String, tint: Color) -> some View {
        SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundColor(KeylexTheme.textSecondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(tint)
                        .monospacedDigit()
                    Text(unit)
                        .font(.caption)
                        .foregroundColor(KeylexTheme.textWeak)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Active Deck Breakdown

    private var activeDeckBreakdownCard: some View {
        SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("当前词库")
                            .font(.caption.weight(.medium))
                            .foregroundColor(KeylexTheme.textWeak)
                        Text(store.activeDeck.title)
                            .font(.headline)
                            .foregroundColor(KeylexTheme.textPrimary)
                    }
                    Spacer()
                    Text("\(Int((activeSummary.masteryRatio * 100).rounded()))%")
                        .font(.title3.weight(.bold))
                        .foregroundColor(KeylexTheme.accent)
                        .monospacedDigit()
                }

                SegmentedMasteryBar(
                    masteredRatio: activeSummary.masteryRatio,
                    learningRatio: activeSummary.learningRatio,
                    height: 8
                )

                HStack(spacing: 14) {
                    legendDot(color: KeylexTheme.success, label: "已掌握", count: activeSummary.mastered)
                    legendDot(color: KeylexTheme.warning, label: "需复习", count: activeSummary.learning)
                    legendDot(color: KeylexTheme.textWeak, label: "未学习", count: activeSummary.unseen)
                }
            }
        }
    }

    private func legendDot(color: Color, label: String, count: Int) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text("\(label) \(count)")
                .font(.caption)
                .foregroundColor(KeylexTheme.textSecondary)
                .monospacedDigit()
        }
    }

    // MARK: - Preferences

    private var preferencesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("偏好设置")

            SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 0) {
                VStack(spacing: 0) {
                    HStack {
                        rowLabel(icon: "circle.lefthalf.filled", title: "外观模式")
                        Spacer()
                        Picker("外观模式", selection: Binding(
                            get: { store.preferences.appearance },
                            set: { store.preferences.appearance = $0 }
                        )) {
                            ForEach(AppearanceMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(KeylexTheme.accent)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    divider

                    HStack {
                        rowLabel(icon: "waveform", title: "默认发音")
                        Spacer()
                        AccentTogglePill(
                            accent: Binding(
                                get: { store.preferences.defaultAccent },
                                set: { store.preferences.defaultAccent = $0 }
                            )
                        ) { _ in
                            HapticsService.selection(enabled: store.preferences.hapticsEnabled)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)

                    divider

                    Toggle(isOn: Binding(
                        get: { store.preferences.autoPronounceOnCard },
                        set: { store.preferences.autoPronounceOnCard = $0 }
                    )) {
                        rowLabel(icon: "speaker.wave.2", title: "切卡自动发音")
                    }
                    .tint(KeylexTheme.accent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    divider

                    Toggle(isOn: Binding(
                        get: { store.preferences.autoPronounceOnFlip },
                        set: { store.preferences.autoPronounceOnFlip = $0 }
                    )) {
                        rowLabel(icon: "rectangle.portrait.rotate", title: "翻面自动发音")
                    }
                    .tint(KeylexTheme.accent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)

                    divider

                    Toggle(isOn: Binding(
                        get: { store.preferences.hapticsEnabled },
                        set: { store.preferences.hapticsEnabled = $0 }
                    )) {
                        rowLabel(icon: "iphone.radiowaves.left.and.right", title: "触感反馈")
                    }
                    .tint(KeylexTheme.accent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
        }
    }

    // MARK: - Data & Storage

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("词库与数据")

            SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 0) {
                VStack(spacing: 0) {
                    Button {
                        showImportSheet = true
                    } label: {
                        HStack {
                            rowLabel(icon: "square.and.arrow.down", title: "导入新词库")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(KeylexTheme.textWeak)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    divider

                    Button {
                        audio.clearAudioCache()
                        refreshCacheSize()
                        HapticsService.success(enabled: store.preferences.hapticsEnabled)
                        withAnimation { cacheClearedNotice = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                            withAnimation { cacheClearedNotice = false }
                        }
                    } label: {
                        HStack {
                            rowLabel(icon: "internaldrive", title: "清理发音缓存")
                            Spacer()
                            Text(cacheClearedNotice ? "已清理" : cacheSizeText)
                                .font(.caption)
                                .foregroundColor(cacheClearedNotice ? KeylexTheme.success : KeylexTheme.textSecondary)
                                .monospacedDigit()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    divider

                    Button {
                        showResetAlert = true
                    } label: {
                        HStack {
                            rowLabel(icon: "arrow.counterclockwise", title: "重置当前词库学习记录", tint: KeylexTheme.danger)
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 10) {
            Image("KeylexLogo")
                .resizable()
                .scaledToFill()
                .frame(width: 28, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(KeylexTheme.border, lineWidth: 0.8)
                )

            VStack(alignment: .leading, spacing: 1) {
                Text("Keylex 1.0")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(KeylexTheme.textPrimary)
                Text("有道在线发音 · 失败自动回退本地语音 · 学习记录本地持久化")
                    .font(.caption2)
                    .foregroundColor(KeylexTheme.textWeak)
            }
            Spacer()
        }
        .padding(.top, 6)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundColor(KeylexTheme.textSecondary)
            .padding(.horizontal, 4)
    }

    private func rowLabel(icon: String, title: String, tint: Color = KeylexTheme.textPrimary) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundColor(tint == KeylexTheme.danger ? KeylexTheme.danger : KeylexTheme.textSecondary)
                .frame(width: 20)
            Text(title)
                .font(.subheadline)
                .foregroundColor(tint)
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(KeylexTheme.border)
            .frame(height: 1)
            .padding(.leading, 46)
    }

    private func refreshCacheSize() {
        let bytes = audio.cacheSizeBytes()
        cacheSizeText = PronunciationService.formattedBytes(bytes)
    }
}
