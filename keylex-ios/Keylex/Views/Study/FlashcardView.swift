import SwiftUI

struct FlashcardView: View {
    let word: WordEntry
    let status: WordStatus
    let progress: WordProgress
    let mnemonic: String
    let accent: AccentType
    let isFlipped: Bool
    let dragOffsetWidth: CGFloat
    let isSpeakingCurrent: Bool
    let onFlip: () -> Void
    let onSpeakWord: () -> Void
    let onSpeakExample: () -> Void
    let onEditMnemonic: () -> Void

    private var swipeProgress: Double {
        min(1.0, max(0.0, abs(Double(dragOffsetWidth) - 0) / 110.0))
    }

    private var activeBorderColor: Color {
        if dragOffsetWidth > 22 {
            return KeylexTheme.success.opacity(0.35 + swipeProgress * 0.65)
        } else if dragOffsetWidth < -22 {
            return KeylexTheme.danger.opacity(0.35 + swipeProgress * 0.65)
        }
        return KeylexTheme.border
    }

    var body: some View {
        ZStack {
            FlipCard3D(
                rotation: isFlipped ? 180 : 0,
                front: {
                    cardFront
                },
                back: {
                    cardBack
                }
            )
            .animation(.spring(response: 0.42, dampingFraction: 0.82), value: isFlipped)

            // Swipe Decision Badges
            if dragOffsetWidth > 22 {
                VStack {
                    HStack {
                        swipeBadge(title: "认识", icon: "checkmark", color: KeylexTheme.success)
                            .opacity(min(1.0, Double(dragOffsetWidth - 20) / 70.0))
                        Spacer()
                    }
                    Spacer()
                }
                .padding(20)
                .allowsHitTesting(false)
            } else if dragOffsetWidth < -22 {
                VStack {
                    HStack {
                        Spacer()
                        swipeBadge(title: "不认识", icon: "arrow.counterclockwise", color: KeylexTheme.danger)
                            .opacity(min(1.0, Double(-dragOffsetWidth - 20) / 70.0))
                    }
                    Spacer()
                }
                .padding(20)
                .allowsHitTesting(false)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: KeylexTheme.radiusCard, style: .continuous)
                .strokeBorder(activeBorderColor, lineWidth: abs(dragOffsetWidth) > 22 ? 1.8 : 1)
        )
        .shadow(color: Color.black.opacity(0.045), radius: 16, x: 0, y: 8)
    }

    // MARK: - Card Front

    private var cardFront: some View {
        VStack(spacing: 0) {
            HStack {
                StatusPill(status: status)

                if progress.reviewCount > 0 {
                    Text("已练 \(progress.reviewCount) 次")
                        .font(.caption2.weight(.medium))
                        .foregroundColor(KeylexTheme.textWeak)
                        .monospacedDigit()
                }

                Spacer()

                Text("正面")
                    .font(.caption.weight(.medium))
                    .foregroundColor(KeylexTheme.textWeak)
            }

            Spacer(minLength: 16)

            VStack(spacing: 18) {
                Text(word.name)
                    .font(.system(size: 40, weight: .bold, design: .default))
                    .foregroundColor(KeylexTheme.textPrimary)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.45)
                    .lineLimit(2)
                    .padding(.horizontal, 8)

                Button {
                    onSpeakWord()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isSpeakingCurrent ? "waveform" : "speaker.wave.2.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(KeylexTheme.accent)

                        let phone = word.phonetic(for: accent)
                        if !phone.isEmpty {
                            Text("/\(phone)/")
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(KeylexTheme.textPrimary)
                        } else {
                            Text("\(accent.displayName) · 点击朗读")
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(KeylexTheme.textSecondary)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(
                        Capsule(style: .continuous)
                            .fill(isSpeakingCurrent ? KeylexTheme.accentSoft : KeylexTheme.canvasSecondary)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(isSpeakingCurrent ? KeylexTheme.accentBorder : KeylexTheme.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 16)

            HStack(spacing: 6) {
                Image(systemName: "hand.tap")
                    .font(.caption)
                Text("轻点卡片翻转查看释义")
                    .font(.caption.weight(.medium))
            }
            .foregroundColor(KeylexTheme.textWeak)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: KeylexTheme.radiusCard, style: .continuous)
                .fill(KeylexTheme.surface)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onFlip()
        }
    }

    // MARK: - Card Back

    private var cardBack: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(word.name)
                        .font(.title2.weight(.bold))
                        .foregroundColor(KeylexTheme.textPrimary)
                        .lineLimit(2)

                    let phone = word.phonetic(for: accent)
                    Text(!phone.isEmpty ? "/\(phone)/" : accent.displayName)
                        .font(.caption.weight(.medium))
                        .foregroundColor(KeylexTheme.textSecondary)
                }

                Spacer(minLength: 8)

                HStack(spacing: 8) {
                    Button {
                        onSpeakWord()
                    } label: {
                        Image(systemName: isSpeakingCurrent ? "waveform" : "speaker.wave.2.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(KeylexTheme.accent)
                            .frame(width: 34, height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(KeylexTheme.accentSoft)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("朗读单词")

                    Button {
                        onEditMnemonic()
                    } label: {
                        Image(systemName: mnemonic.isEmpty ? "lightbulb" : "lightbulb.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(mnemonic.isEmpty ? KeylexTheme.textSecondary : KeylexTheme.accent)
                            .frame(width: 34, height: 34)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(mnemonic.isEmpty ? KeylexTheme.neutralSoft : KeylexTheme.accentSoft)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("编辑谐音助记")
                }
            }
            .padding(.bottom, 14)

            Rectangle()
                .fill(KeylexTheme.border)
                .frame(height: 1)

            // Body
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    // Meanings
                    VStack(alignment: .leading, spacing: 9) {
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
                                    .font(.body.weight(.semibold))
                                    .foregroundColor(KeylexTheme.textPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    // Mnemonic
                    if !mnemonic.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("谐音 / 助记")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(KeylexTheme.accent)
                                Spacer()
                                Button("编辑") {
                                    onEditMnemonic()
                                }
                                .font(.caption.weight(.medium))
                                .foregroundColor(KeylexTheme.accent)
                                .buttonStyle(.plain)
                            }
                            Text(mnemonic)
                                .font(.subheadline)
                                .foregroundColor(KeylexTheme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(KeylexTheme.accentSoft)
                        )
                    } else {
                        Button {
                            onEditMnemonic()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                    .font(.caption.weight(.semibold))
                                Text("添加谐音或助记提示")
                                    .font(.caption.weight(.medium))
                            }
                            .foregroundColor(KeylexTheme.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(KeylexTheme.canvasSecondary)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(KeylexTheme.border, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // Example
                    if !word.example.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("例句")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(KeylexTheme.textWeak)

                                Spacer()

                                Button {
                                    onSpeakExample()
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "speaker.wave.2")
                                            .font(.caption2.weight(.semibold))
                                        Text("朗读")
                                            .font(.caption2.weight(.medium))
                                    }
                                    .foregroundColor(KeylexTheme.accent)
                                }
                                .buttonStyle(.plain)
                            }

                            VStack(alignment: .leading, spacing: 6) {
                                ExampleSentenceText(sentence: word.example, targetWord: word.name)

                                if !word.exampleTrans.isEmpty {
                                    Text(word.exampleTrans)
                                        .font(.caption)
                                        .foregroundColor(KeylexTheme.textSecondary)
                                        .lineSpacing(3)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(KeylexTheme.canvasSecondary)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(KeylexTheme.border, lineWidth: 1)
                            )
                        }
                    }
                }
                .padding(.top, 14)
                .padding(.bottom, 8)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                onFlip()
            }

            HStack {
                Spacer()
                Text("左滑不认识 · 右滑认识 · 轻点翻回")
                    .font(.caption2)
                    .foregroundColor(KeylexTheme.textWeak)
                Spacer()
            }
            .padding(.top, 6)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: KeylexTheme.radiusCard, style: .continuous)
                .fill(KeylexTheme.surface)
        )
    }

    private func swipeBadge(title: String, icon: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
            Text(title)
                .font(.subheadline.weight(.bold))
        }
        .foregroundColor(color)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(KeylexTheme.surface.opacity(0.95))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(color, lineWidth: 1.5)
        )
    }
}

private struct FlipCard3D<Front: View, Back: View>: View, Animatable {
    var rotation: Double
    @ViewBuilder let front: () -> Front
    @ViewBuilder let back: () -> Back

    var animatableData: Double {
        get { rotation }
        set { rotation = newValue }
    }

    var body: some View {
        let showingBack = rotation >= 90
        ZStack {
            front()
                .opacity(showingBack ? 0 : 1)
                .allowsHitTesting(!showingBack)

            back()
                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                .opacity(showingBack ? 1 : 0)
                .allowsHitTesting(showingBack)
        }
        .rotation3DEffect(.degrees(rotation), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
    }
}
