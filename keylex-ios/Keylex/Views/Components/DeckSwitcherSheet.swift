import SwiftUI

struct DeckSwitcherSheet: View {
    @EnvironmentObject private var store: KeylexStore
    @Environment(\.dismiss) private var dismiss

    let onImportTapped: () -> Void

    @State private var deckPendingDelete: Deck?
    @State private var deckPendingRename: Deck?
    @State private var renameText: String = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(store.allDecks) { deck in
                        let summary = store.deckStats(for: deck)
                        let isActive = deck.id == store.activeDeck.id

                        Button {
                            store.selectDeck(id: deck.id)
                            HapticsService.selection(enabled: store.preferences.hapticsEnabled)
                            dismiss()
                        } label: {
                            SurfaceCard(
                                cornerRadius: KeylexTheme.radiusPanel,
                                padding: 16,
                                borderColor: isActive ? KeylexTheme.accent : KeylexTheme.border
                            ) {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack(alignment: .center, spacing: 10) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text(deck.title)
                                                    .font(.headline)
                                                    .foregroundColor(KeylexTheme.textPrimary)
                                                    .lineLimit(1)

                                                Text(deck.isBuiltIn ? "内置" : "导入")
                                                    .font(.caption2.weight(.medium))
                                                    .foregroundColor(isActive ? KeylexTheme.accent : KeylexTheme.textSecondary)
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(
                                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                            .fill(isActive ? KeylexTheme.accentSoft : KeylexTheme.neutralSoft)
                                                    )
                                            }

                                            Text("\(summary.total) 词 · 需复习 \(summary.learning)")
                                                .font(.caption)
                                                .foregroundColor(KeylexTheme.textSecondary)
                                                .monospacedDigit()
                                        }

                                        Spacer(minLength: 8)

                                        if !deck.isBuiltIn {
                                            Menu {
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
                                            } label: {
                                                Image(systemName: "ellipsis")
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundColor(KeylexTheme.textSecondary)
                                                    .frame(width: 30, height: 30)
                                            }
                                        }

                                        Image(systemName: isActive ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundColor(isActive ? KeylexTheme.accent : KeylexTheme.borderStrong)
                                    }

                                    VStack(spacing: 5) {
                                        SlimProgressBar(progress: summary.masteryRatio, height: 5)
                                        HStack {
                                            Text("已掌握 \(summary.mastered) / \(summary.total)")
                                                .font(.caption2)
                                                .foregroundColor(KeylexTheme.textSecondary)
                                                .monospacedDigit()
                                            Spacer()
                                            Text("\(Int((summary.masteryRatio * 100).rounded()))%")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundColor(KeylexTheme.textPrimary)
                                                .monospacedDigit()
                                        }
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            onImportTapped()
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus.circle.fill")
                                .font(.body.weight(.semibold))
                            Text("导入新词库")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundColor(KeylexTheme.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: KeylexTheme.radiusPanel, style: .continuous)
                                .fill(KeylexTheme.accentSoft)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: KeylexTheme.radiusPanel, style: .continuous)
                                .strokeBorder(KeylexTheme.accentBorder, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
                .padding(KeylexTheme.pagePadding)
            }
            .background(KeylexTheme.canvas.ignoresSafeArea())
            .navigationTitle("切换词库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .foregroundColor(KeylexTheme.accent)
                }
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
                Text("将删除「\(deckPendingDelete?.title ?? "")」及该词库的学习记录。")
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
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
