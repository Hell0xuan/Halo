import SwiftUI

struct WordDetailSheet: View {
    @EnvironmentObject private var store: KeylexStore
    @EnvironmentObject private var audio: PronunciationService
    @Environment(\.dismiss) private var dismiss

    let word: WordEntry
    let deckID: String

    @State private var mnemonicText: String = ""
    @State private var savedBannerVisible: Bool = false

    private var currentProgress: WordProgress {
        store.progress(for: word.id)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KeylexTheme.sectionSpacing) {
                    // Header Card
                    SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 18) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(alignment: .top) {
                                Text(word.name)
                                    .font(.system(size: 30, weight: .bold))
                                    .foregroundColor(KeylexTheme.textPrimary)
                                Spacer()
                                StatusPill(status: currentProgress.status)
                            }

                            HStack(spacing: 10) {
                                ForEach(AccentType.allCases) { accent in
                                    let phone = word.phonetic(for: accent)
                                    let active = audio.isSpeaking && audio.activeText == word.name && audio.activeAccent == accent
                                    Button {
                                        audio.speak(text: word.name, accent: accent)
                                        HapticsService.light(enabled: store.preferences.hapticsEnabled)
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: active ? "waveform" : "speaker.wave.2.fill")
                                                .font(.caption.weight(.semibold))
                                                .foregroundColor(KeylexTheme.accent)
                                            Text(phone.isEmpty ? accent.fullOptionLabel : "\(accent.shortLabel) /\(phone)/")
                                                .font(.caption.weight(.medium))
                                                .foregroundColor(KeylexTheme.textPrimary)
                                                .lineLimit(1)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .frame(maxWidth: .infinity)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(active ? KeylexTheme.accentSoft : KeylexTheme.canvasSecondary)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(active ? KeylexTheme.accentBorder : KeylexTheme.border, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            HStack(spacing: 16) {
                                statInline(title: "复习次数", value: "\(currentProgress.reviewCount)")
                                statInline(title: "标生词", value: "\(currentProgress.lapses)")
                                statInline(title: "连续认识", value: "\(currentProgress.knownStreak)")
                            }
                            .padding(.top, 2)
                        }
                    }

                    // Meanings
                    SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("释义")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(KeylexTheme.textWeak)

                            ForEach(word.parsedMeanings) { item in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    if let pos = item.pos {
                                        Text(pos)
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(KeylexTheme.accent)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(
                                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                    .fill(KeylexTheme.accentSoft)
                                            )
                                    }
                                    Text(item.definition)
                                        .font(.body.weight(.medium))
                                        .foregroundColor(KeylexTheme.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // Example
                    if !word.example.isEmpty {
                        SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 18) {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("例句")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(KeylexTheme.textWeak)
                                    Spacer()
                                    Button {
                                        audio.speak(text: word.example, accent: store.preferences.defaultAccent)
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "speaker.wave.2")
                                                .font(.caption.weight(.semibold))
                                            Text("朗读例句")
                                                .font(.caption.weight(.medium))
                                        }
                                        .foregroundColor(KeylexTheme.accent)
                                    }
                                    .buttonStyle(.plain)
                                }

                                ExampleSentenceText(sentence: word.example, targetWord: word.name)

                                if !word.exampleTrans.isEmpty {
                                    Text(word.exampleTrans)
                                        .font(.subheadline)
                                        .foregroundColor(KeylexTheme.textSecondary)
                                        .lineSpacing(3)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    // Mnemonic Editor
                    SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("谐音 / 助记")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(KeylexTheme.textWeak)
                                Spacer()
                                if savedBannerVisible {
                                    Text("已保存")
                                        .font(.caption.weight(.medium))
                                        .foregroundColor(KeylexTheme.success)
                                }
                            }

                            TextField("添加谐音、词根或记忆提示…", text: $mnemonicText, axis: .vertical)
                                .lineLimit(2...4)
                                .font(.subheadline)
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(KeylexTheme.canvasSecondary)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(KeylexTheme.border, lineWidth: 1)
                                )

                            Button {
                                store.updateMnemonic(for: word.id, text: mnemonicText)
                                HapticsService.success(enabled: store.preferences.hapticsEnabled)
                                withAnimation { savedBannerVisible = true }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                    withAnimation { savedBannerVisible = false }
                                }
                            } label: {
                                Text("保存助记")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(KeylexTheme.accent)
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    // Status Control
                    SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 18) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("掌握状态")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(KeylexTheme.textWeak)

                            Picker("掌握状态", selection: Binding(
                                get: { currentProgress.status },
                                set: { newStatus in
                                    store.setWordStatus(wordID: word.id, status: newStatus)
                                    HapticsService.selection(enabled: store.preferences.hapticsEnabled)
                                }
                            )) {
                                ForEach(WordStatus.allCases) { st in
                                    Text(st.label).tag(st)
                                }
                            }
                            .pickerStyle(.segmented)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Button {
                        store.jumpToWord(wordID: word.id, in: deckID)
                        dismiss()
                    } label: {
                        Text("从该词开始学习")
                            .font(.body.weight(.semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(KeylexTheme.accent)
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(KeylexTheme.pagePadding)
            }
            .background(KeylexTheme.canvas.ignoresSafeArea())
            .navigationTitle("词条详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .foregroundColor(KeylexTheme.accent)
                }
            }
            .onAppear {
                mnemonicText = store.effectiveMnemonic(for: word)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func statInline(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundColor(KeylexTheme.textWeak)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(KeylexTheme.textPrimary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
