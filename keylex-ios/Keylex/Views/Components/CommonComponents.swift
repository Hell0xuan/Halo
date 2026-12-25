import SwiftUI

struct SurfaceCard<Content: View>: View {
    var cornerRadius: CGFloat = KeylexTheme.radiusPanel
    var padding: CGFloat = 16
    var borderColor: Color = KeylexTheme.border
    var backgroundColor: Color = KeylexTheme.surface
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(backgroundColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1)
            )
    }
}

struct StatusPill: View {
    let status: WordStatus

    private var foreground: Color {
        switch status {
        case .new: return KeylexTheme.textSecondary
        case .learning: return KeylexTheme.warning
        case .mastered: return KeylexTheme.success
        }
    }

    private var background: Color {
        switch status {
        case .new: return KeylexTheme.neutralSoft
        case .learning: return KeylexTheme.warningSoft
        case .mastered: return KeylexTheme.successSoft
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(foreground)
                .frame(width: 6, height: 6)
            Text(status.label)
                .font(.caption.weight(.medium))
                .foregroundColor(foreground)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(background)
        )
    }
}

struct AccentTogglePill: View {
    @Binding var accent: AccentType
    var onChange: ((AccentType) -> Void)? = nil

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AccentType.allCases) { option in
                let isSelected = accent == option
                Button {
                    if accent != option {
                        accent = option
                        onChange?(option)
                    }
                } label: {
                    Text(option.shortLabel)
                        .font(.subheadline.weight(isSelected ? .semibold : .medium))
                        .foregroundColor(isSelected ? KeylexTheme.accent : KeylexTheme.textSecondary)
                        .frame(width: 30, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected ? KeylexTheme.surface : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(isSelected ? KeylexTheme.border : Color.clear, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.displayName)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(KeylexTheme.neutralSoft)
        )
    }
}

struct SlimProgressBar: View {
    let progress: Double
    var height: CGFloat = 5
    var fillColor: Color = KeylexTheme.accent
    var trackColor: Color = KeylexTheme.neutralSoft

    private var clamped: Double {
        min(1.0, max(0.0, progress))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(trackColor)
                    .frame(height: height)

                Capsule(style: .continuous)
                    .fill(fillColor)
                    .frame(width: max(clamped > 0 ? height : 0, geo.size.width * clamped), height: height)
                    .animation(.easeOut(duration: 0.25), value: clamped)
            }
        }
        .frame(height: height)
    }
}

struct SegmentedMasteryBar: View {
    let masteredRatio: Double
    let learningRatio: Double
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            let totalWidth = geo.size.width
            let mWidth = max(0, min(totalWidth, totalWidth * masteredRatio))
            let lWidth = max(0, min(totalWidth - mWidth, totalWidth * learningRatio))

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(KeylexTheme.neutralSoft)
                    .frame(height: height)

                HStack(spacing: 0) {
                    if mWidth > 0 {
                        Rectangle()
                            .fill(KeylexTheme.success)
                            .frame(width: mWidth, height: height)
                    }
                    if lWidth > 0 {
                        Rectangle()
                            .fill(KeylexTheme.warning)
                            .frame(width: lWidth, height: height)
                    }
                }
                .clipShape(Capsule(style: .continuous))
            }
        }
        .frame(height: height)
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .medium))
                .foregroundColor(KeylexTheme.textWeak)
                .frame(width: 56, height: 56)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(KeylexTheme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(KeylexTheme.border, lineWidth: 1)
                )

            VStack(spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(KeylexTheme.textPrimary)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(KeylexTheme.textSecondary)
                    .multilineTextAlignment(.center)
            }

            if let actionTitle = actionTitle, let action = action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                                .fill(KeylexTheme.accent)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

struct ExampleSentenceText: View {
    let sentence: String
    let targetWord: String

    var body: some View {
        Text(highlightedAttributedString())
            .font(.subheadline)
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func highlightedAttributedString() -> AttributedString {
        var result = AttributedString(sentence)
        result.foregroundColor = KeylexTheme.textPrimary

        let trimmed = targetWord.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return result }

        let escaped = NSRegularExpression.escapedPattern(for: trimmed)
        let pattern = "\\b\(escaped)\\w*\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return result
        }

        let nsRange = NSRange(sentence.startIndex..<sentence.endIndex, in: sentence)
        let matches = regex.matches(in: sentence, options: [], range: nsRange)
        for match in matches {
            if let swiftRange = Range(match.range, in: sentence),
               let attrRange = Range(swiftRange, in: result) {
                result[attrRange].foregroundColor = KeylexTheme.accent
                result[attrRange].inlinePresentationIntent = .stronglyEmphasized
            }
        }
        return result
    }
}
