import Foundation

enum ImportSourceType: String, CaseIterable, Identifiable {
    case file
    case paste

    var id: String { rawValue }

    var label: String {
        switch self {
        case .file: return "文件导入"
        case .paste: return "粘贴文本"
        }
    }
}

struct ImportPreviewResult: Equatable {
    let suggestedTitle: String
    let detectedColumns: [String]
    let words: [WordEntry]
    let skippedRows: Int
    let sourceFormat: String
}

enum ImportError: LocalizedError {
    case fileAccessDenied
    case unsupportedFormat(String)
    case unreadableEncoding
    case emptyInput
    case invalidXLSX(String)
    case noValidWordsFound

    var errorDescription: String? {
        switch self {
        case .fileAccessDenied:
            return "无法读取所选文件，请重新选择或检查文件权限。"
        case .unsupportedFormat(let ext):
            return "不支持的文件格式（.\(ext)），请选择 xlsx、csv、tsv、txt 或 json 文件。"
        case .unreadableEncoding:
            return "文件编码无法识别，请另存为 UTF-8 或 GB18030 格式后重试。"
        case .emptyInput:
            return "没有检测到可导入的内容。"
        case .invalidXLSX(let detail):
            return "Excel 文件解析失败：\(detail)"
        case .noValidWordsFound:
            return "未识别到有效的英文单词与释义。请确保至少包含「英文」和「中文释义」两列。"
        }
    }
}
