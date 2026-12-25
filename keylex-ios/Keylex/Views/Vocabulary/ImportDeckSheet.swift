import SwiftUI
import UniformTypeIdentifiers

struct ImportDeckSheet: View {
    @EnvironmentObject private var store: KeylexStore
    @Environment(\.dismiss) private var dismiss

    @State private var sourceType: ImportSourceType = .file
    @State private var showFileImporter: Bool = false
    @State private var pastedText: String = ""
    @State private var deckTitle: String = ""
    @State private var switchAfterImport: Bool = true
    @State private var preview: ImportPreviewResult?
    @State private var errorMessage: String?

    private var allowedTypes: [UTType] {
        var types: [UTType] = [.commaSeparatedText, .tabSeparatedText, .plainText, .json]
        if let xlsx = UTType(filenameExtension: "xlsx") {
            types.insert(xlsx, at: 0)
        }
        return types
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KeylexTheme.sectionSpacing) {
                    Picker("导入方式", selection: $sourceType) {
                        ForEach(ImportSourceType.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: sourceType) { _ in
                        errorMessage = nil
                    }

                    if sourceType == .file {
                        fileImportCard
                    } else {
                        pasteImportCard
                    }

                    if let errorMessage = errorMessage {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.subheadline)
                                .foregroundColor(KeylexTheme.danger)
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundColor(KeylexTheme.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(KeylexTheme.dangerSoft)
                        )
                    }

                    if let preview = preview {
                        previewSection(preview)
                    }
                }
                .padding(KeylexTheme.pagePadding)
            }
            .background(KeylexTheme.canvas.ignoresSafeArea())
            .navigationTitle("导入词库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundColor(KeylexTheme.textSecondary)
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: allowedTypes,
                allowsMultipleSelection: false
            ) { result in
                handleFileSelection(result)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - File Mode

    private var fileImportCard: some View {
        SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 20) {
            VStack(spacing: 14) {
                Image(systemName: "doc.badge.plus")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundColor(KeylexTheme.accent)
                    .frame(width: 60, height: 60)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(KeylexTheme.accentSoft)
                    )

                VStack(spacing: 4) {
                    Text("选择表格或文本文件")
                        .font(.headline)
                        .foregroundColor(KeylexTheme.textPrimary)
                    Text("支持 .xlsx、.csv、.tsv、.txt、.json（UTF-8 / GB18030）")
                        .font(.caption)
                        .foregroundColor(KeylexTheme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                Button {
                    showFileImporter = true
                } label: {
                    Text("打开文件选择器")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                                .fill(KeylexTheme.accent)
                        )
                }
                .buttonStyle(.plain)

                Rectangle()
                    .fill(KeylexTheme.border)
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 5) {
                    Text("列格式说明")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(KeylexTheme.textSecondary)
                    Text("• 两列：英文、中文释义（有表头或无表头均可）")
                        .font(.caption2)
                        .foregroundColor(KeylexTheme.textWeak)
                    Text("• 多列：支持英文、释义、词性、音标、谐音、例句、例句翻译")
                        .font(.caption2)
                        .foregroundColor(KeylexTheme.textWeak)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Paste Mode

    private var pasteImportCard: some View {
        SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("每行一条单词")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(KeylexTheme.textPrimary)
                    Spacer()
                    Button("填入示例") {
                        pastedText = """
                        material\tn. 材料，原料\t马提瑞尔
                        prototype\tn. 原型，样机
                        yield\tn. 良率；v. 产出
                        fixture\tn. 夹具，固定装置
                        calibration\tn. 校准，标定
                        """
                        errorMessage = nil
                    }
                    .font(.caption.weight(.medium))
                    .foregroundColor(KeylexTheme.accent)
                    .buttonStyle(.plain)
                }

                ZStack(alignment: .topLeading) {
                    if pastedText.isEmpty {
                        Text("支持 Tab、逗号、竖线、破折号或双空格分隔\n示例：\nmaterial, n. 材料，原料\nprototype - 原型，样机")
                            .font(.caption)
                            .foregroundColor(KeylexTheme.textWeak)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 12)
                    }

                    TextEditor(text: $pastedText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 150)
                        .padding(4)
                        .scrollContentBackground(.hidden)
                }
                .background(
                    RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                        .fill(KeylexTheme.canvasSecondary)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                        .strokeBorder(KeylexTheme.border, lineWidth: 1)
                )

                Button {
                    parsePastedContent()
                } label: {
                    Text("解析并预览")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: KeylexTheme.radiusControl, style: .continuous)
                                .fill(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? KeylexTheme.textWeak : KeylexTheme.accent)
                        )
                }
                .buttonStyle(.plain)
                .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    // MARK: - Preview & Save

    private func previewSection(_ result: ImportPreviewResult) -> some View {
        VStack(alignment: .leading, spacing: KeylexTheme.sectionSpacing) {
            SurfaceCard(cornerRadius: KeylexTheme.radiusPanel, padding: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("导入预览")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(KeylexTheme.textPrimary)
                        Spacer()
                        Text("来源：\(result.sourceFormat)")
                            .font(.caption2.weight(.medium))
                            .foregroundColor(KeylexTheme.textSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(KeylexTheme.neutralSoft)
                            )
                    }

                    HStack(spacing: 8) {
                        badge(text: "识别 \(result.words.count) 词", tint: KeylexTheme.success, bg: KeylexTheme.successSoft)
                        if result.skippedRows > 0 {
                            badge(text: "跳过 \(result.skippedRows) 行", tint: KeylexTheme.warning, bg: KeylexTheme.warningSoft)
                        }
                    }

                    Text("识别列：\(result.detectedColumns.joined(separator: " / "))")
                        .font(.caption)
                        .foregroundColor(KeylexTheme.textSecondary)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("词库名称")
                            .font(.caption.weight(.medium))
                            .foregroundColor(KeylexTheme.textSecondary)
                        TextField("输入新词库名称", text: $deckTitle)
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
                    }

                    Toggle("导入后立即切换到该词库", isOn: $switchAfterImport)
                        .font(.subheadline)
                        .tint(KeylexTheme.accent)

                    Rectangle()
                        .fill(KeylexTheme.border)
                        .frame(height: 1)

                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(result.words.prefix(5)) { word in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(word.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(KeylexTheme.textPrimary)
                                    .frame(minWidth: 90, alignment: .leading)
                                    .lineLimit(1)

                                Text(word.primaryDefinitionPreview)
                                    .font(.caption)
                                    .foregroundColor(KeylexTheme.textSecondary)
                                    .lineLimit(1)

                                Spacer()
                            }
                        }

                        if result.words.count > 5 {
                            Text("还有 \(result.words.count - 5) 个词未展开…")
                                .font(.caption2)
                                .foregroundColor(KeylexTheme.textWeak)
                        }
                    }
                }
            }

            Button {
                saveImportedDeck(result)
            } label: {
                Text("保存并创建词库（\(result.words.count) 词）")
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
    }

    private func badge(text: String, tint: Color, bg: Color) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundColor(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(bg)
            )
    }

    // MARK: - Actions

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        errorMessage = nil
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                let parsed = try WordImportParser.parseFile(at: url)
                preview = parsed
                deckTitle = parsed.suggestedTitle
                HapticsService.success(enabled: store.preferences.hapticsEnabled)
            } catch {
                preview = nil
                errorMessage = error.localizedDescription
                HapticsService.warning(enabled: store.preferences.hapticsEnabled)
            }
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    private func parsePastedContent() {
        errorMessage = nil
        do {
            let parsed = try WordImportParser.parseText(pastedText, suggestedTitle: "粘贴词库")
            preview = parsed
            if deckTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                deckTitle = parsed.suggestedTitle
            }
            HapticsService.success(enabled: store.preferences.hapticsEnabled)
        } catch {
            preview = nil
            errorMessage = error.localizedDescription
            HapticsService.warning(enabled: store.preferences.hapticsEnabled)
        }
    }

    private func saveImportedDeck(_ result: ImportPreviewResult) {
        let finalTitle = deckTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? result.suggestedTitle
            : deckTitle
        store.addImportedDeck(title: finalTitle, words: result.words, switchToDeck: switchAfterImport)
        HapticsService.success(enabled: store.preferences.hapticsEnabled)
        dismiss()
    }
}
