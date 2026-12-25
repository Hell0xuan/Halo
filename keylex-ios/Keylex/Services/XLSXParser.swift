import Compression
import Foundation

enum XLSXParser {
    static func parseRows(from data: Data) throws -> [[String]] {
        let entries = try readZipEntries(from: data)
        guard !entries.isEmpty else {
            throw ImportError.invalidXLSX("压缩包为空")
        }

        var sharedStrings: [String] = []
        if let sharedData = entries["xl/sharedStrings.xml"] ?? findCaseInsensitive(entries, target: "xl/sharedstrings.xml") {
            let parser = SharedStringsXMLParser()
            sharedStrings = parser.parse(data: sharedData)
        }

        guard let sheetPath = resolveFirstSheetPath(in: entries),
              let sheetData = entries[sheetPath] ?? findCaseInsensitive(entries, target: sheetPath) else {
            throw ImportError.invalidXLSX("找不到工作表 XML")
        }

        let worksheetParser = WorksheetXMLParser(sharedStrings: sharedStrings)
        return worksheetParser.parse(data: sheetData)
    }

    // MARK: - Minimal ZIP Reader (STORE + DEFLATE)

    private struct ZipEntryMeta {
        let name: String
        let compressionMethod: UInt16
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    private static func readZipEntries(from data: Data) throws -> [String: Data] {
        let bytes = [UInt8](data)
        let count = bytes.count
        guard count >= 22 else {
            throw ImportError.invalidXLSX("文件头无效")
        }

        // Locate End of Central Directory (0x06054b50)
        let minOffset = max(0, count - 22 - 65535)
        var eocdOffset: Int?
        var idx = count - 22
        while idx >= minOffset {
            if bytes[idx] == 0x50 && bytes[idx + 1] == 0x4B && bytes[idx + 2] == 0x05 && bytes[idx + 3] == 0x06 {
                eocdOffset = idx
                break
            }
            idx -= 1
        }

        guard let eocd = eocdOffset else {
            throw ImportError.invalidXLSX("非有效的 xlsx/zip 文件")
        }

        let totalEntries = Int(readUInt16(bytes, at: eocd + 10))
        let cdOffset = Int(readUInt32(bytes, at: eocd + 16))
        guard cdOffset >= 0 && cdOffset < count else {
            throw ImportError.invalidXLSX("中央目录偏移异常")
        }

        var metas: [ZipEntryMeta] = []
        var cursor = cdOffset
        for _ in 0..<totalEntries {
            guard cursor + 46 <= count,
                  readUInt32(bytes, at: cursor) == 0x02014B50 else {
                break
            }

            let method = readUInt16(bytes, at: cursor + 10)
            let compressedSize = Int(readUInt32(bytes, at: cursor + 20))
            let uncompressedSize = Int(readUInt32(bytes, at: cursor + 24))
            let nameLen = Int(readUInt16(bytes, at: cursor + 28))
            let extraLen = Int(readUInt16(bytes, at: cursor + 30))
            let commentLen = Int(readUInt16(bytes, at: cursor + 32))
            let localOffset = Int(readUInt32(bytes, at: cursor + 42))

            let nameStart = cursor + 46
            let nameEnd = nameStart + nameLen
            guard nameEnd <= count else { break }

            let nameData = Data(bytes[nameStart..<nameEnd])
            if let name = String(data: nameData, encoding: .utf8), !name.hasSuffix("/") {
                metas.append(
                    ZipEntryMeta(
                        name: name,
                        compressionMethod: method,
                        compressedSize: compressedSize,
                        uncompressedSize: uncompressedSize,
                        localHeaderOffset: localOffset
                    )
                )
            }

            cursor = nameEnd + extraLen + commentLen
        }

        var result: [String: Data] = [:]
        for meta in metas {
            let lower = meta.name.lowercased()
            let needed = lower == "xl/sharedstrings.xml"
                || lower == "xl/workbook.xml"
                || lower == "xl/_rels/workbook.xml.rels"
                || (lower.hasPrefix("xl/worksheets/") && lower.hasSuffix(".xml"))
            guard needed else { continue }

            let lh = meta.localHeaderOffset
            guard lh + 30 <= count,
                  readUInt32(bytes, at: lh) == 0x04034B50 else {
                continue
            }
            let localNameLen = Int(readUInt16(bytes, at: lh + 26))
            let localExtraLen = Int(readUInt16(bytes, at: lh + 28))
            let payloadStart = lh + 30 + localNameLen + localExtraLen
            let payloadEnd = payloadStart + meta.compressedSize
            guard payloadStart >= 0 && payloadEnd <= count else { continue }

            let compressed = Data(bytes[payloadStart..<payloadEnd])
            if meta.compressionMethod == 0 {
                result[meta.name] = compressed
            } else if meta.compressionMethod == 8 {
                if let inflated = inflateDeflateRaw(compressed, expectedSize: meta.uncompressedSize) {
                    result[meta.name] = inflated
                }
            }
        }

        return result
    }

    private static func inflateDeflateRaw(_ compressed: Data, expectedSize: Int) -> Data? {
        guard !compressed.isEmpty else { return Data() }

        var capacity = max(expectedSize + 1024, compressed.count * 4, 4096)
        let maxCapacity = 64 * 1024 * 1024

        while capacity <= maxCapacity {
            var destination = [UInt8](repeating: 0, count: capacity)
            let decodedSize = compressed.withUnsafeBytes { rawBuffer -> Int in
                guard let sourcePtr = rawBuffer.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(
                    &destination,
                    capacity,
                    sourcePtr,
                    compressed.count,
                    nil,
                    COMPRESSION_ZLIB
                )
            }

            if decodedSize == 0 {
                return nil
            }
            if decodedSize < capacity {
                return Data(destination.prefix(decodedSize))
            }
            capacity *= 2
        }

        return nil
    }

    private static func resolveFirstSheetPath(in entries: [String: Data]) -> String? {
        if let workbookData = entries["xl/workbook.xml"] ?? findCaseInsensitive(entries, target: "xl/workbook.xml"),
           let relsData = entries["xl/_rels/workbook.xml.rels"] ?? findCaseInsensitive(entries, target: "xl/_rels/workbook.xml.rels") {
            let firstRid = WorkbookXMLParser().parseFirstSheetRelationshipID(data: workbookData)
            if let rid = firstRid {
                let rels = WorkbookRelsXMLParser().parse(data: relsData)
                if let target = rels[rid] {
                    var normalized = target.trimmingCharacters(in: .whitespacesAndNewlines)
                    if normalized.hasPrefix("/") {
                        normalized.removeFirst()
                    }
                    if !normalized.lowercased().hasPrefix("xl/") {
                        normalized = "xl/" + normalized
                    }
                    if entries[normalized] != nil || findCaseInsensitive(entries, target: normalized) != nil {
                        return normalized
                    }
                }
            }
        }

        if entries["xl/worksheets/sheet1.xml"] != nil {
            return "xl/worksheets/sheet1.xml"
        }

        return entries.keys
            .filter { $0.lowercased().hasPrefix("xl/worksheets/") && $0.lowercased().hasSuffix(".xml") }
            .sorted()
            .first
    }

    private static func findCaseInsensitive(_ dict: [String: Data], target: String) -> Data? {
        let lower = target.lowercased()
        return dict.first(where: { $0.key.lowercased() == lower })?.value
    }

    private static func readUInt16(_ bytes: [UInt8], at offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }

    private static func readUInt32(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    // MARK: - XML Parsers

    private final class SharedStringsXMLParser: NSObject, XMLParserDelegate {
        private var strings: [String] = []
        private var inSI = false
        private var inT = false
        private var inPhonetic = false
        private var currentItem = ""

        func parse(data: Data) -> [String] {
            let parser = XMLParser(data: data)
            parser.delegate = self
            parser.parse()
            return strings
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            let name = localName(elementName)
            if name == "si" {
                inSI = true
                currentItem = ""
            } else if name == "rPh" {
                inPhonetic = true
            } else if name == "t" && inSI && !inPhonetic {
                inT = true
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if inT {
                currentItem += string
            }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            let name = localName(elementName)
            if name == "t" {
                inT = false
            } else if name == "rPh" {
                inPhonetic = false
            } else if name == "si" {
                strings.append(currentItem)
                inSI = false
                currentItem = ""
            }
        }
    }

    private final class WorkbookXMLParser: NSObject, XMLParserDelegate {
        private var firstRid: String?

        func parseFirstSheetRelationshipID(data: Data) -> String? {
            let parser = XMLParser(data: data)
            parser.delegate = self
            parser.parse()
            return firstRid
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            if firstRid == nil && localName(elementName) == "sheet" {
                firstRid = attributeDict["r:id"] ?? attributeDict["id"]
            }
        }
    }

    private final class WorkbookRelsXMLParser: NSObject, XMLParserDelegate {
        private var mapping: [String: String] = [:]

        func parse(data: Data) -> [String: String] {
            let parser = XMLParser(data: data)
            parser.delegate = self
            parser.parse()
            return mapping
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            if localName(elementName) == "Relationship",
               let id = attributeDict["Id"],
               let target = attributeDict["Target"] {
                mapping[id] = target
            }
        }
    }

    private final class WorksheetXMLParser: NSObject, XMLParserDelegate {
        private let sharedStrings: [String]
        private var rows: [[String]] = []
        private var currentRow: [Int: String] = [:]
        private var maxColInRow = -1

        private var inCell = false
        private var inValue = false
        private var inInlineText = false
        private var currentCellType = ""
        private var currentColIndex = 0
        private var currentText = ""

        init(sharedStrings: [String]) {
            self.sharedStrings = sharedStrings
        }

        func parse(data: Data) -> [[String]] {
            let parser = XMLParser(data: data)
            parser.delegate = self
            parser.parse()
            return rows
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            let name = localName(elementName)
            if name == "row" {
                currentRow = [:]
                maxColInRow = -1
            } else if name == "c" {
                inCell = true
                currentCellType = attributeDict["t"] ?? ""
                currentText = ""
                if let ref = attributeDict["r"], let col = Self.columnIndex(from: ref) {
                    currentColIndex = col
                } else {
                    currentColIndex = maxColInRow + 1
                }
            } else if name == "v" && inCell {
                inValue = true
                currentText = ""
            } else if name == "t" && inCell && currentCellType == "inlineStr" {
                inInlineText = true
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if inValue || inInlineText {
                currentText += string
            }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            let name = localName(elementName)
            if name == "v" {
                inValue = false
            } else if name == "t" {
                inInlineText = false
            } else if name == "c" && inCell {
                let resolved: String
                if currentCellType == "s" {
                    if let idx = Int(currentText.trimmingCharacters(in: .whitespacesAndNewlines)),
                       idx >= 0 && idx < sharedStrings.count {
                        resolved = sharedStrings[idx]
                    } else {
                        resolved = ""
                    }
                } else {
                    resolved = currentText
                }
                let trimmed = resolved.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    currentRow[currentColIndex] = trimmed
                    if currentColIndex > maxColInRow {
                        maxColInRow = currentColIndex
                    }
                }
                inCell = false
            } else if name == "row" {
                if maxColInRow >= 0 {
                    var dense = [String](repeating: "", count: maxColInRow + 1)
                    for (col, val) in currentRow {
                        dense[col] = val
                    }
                    rows.append(dense)
                }
            }
        }

        private static func columnIndex(from cellRef: String) -> Int? {
            var value = 0
            var foundLetter = false
            for scalar in cellRef.unicodeScalars {
                let code = scalar.value
                if code >= 65 && code <= 90 {
                    foundLetter = true
                    value = value * 26 + Int(code - 64)
                } else if code >= 97 && code <= 122 {
                    foundLetter = true
                    value = value * 26 + Int(code - 96)
                } else {
                    break
                }
            }
            return foundLetter ? (value - 1) : nil
        }
    }

    private static func localName(_ elementName: String) -> String {
        if let colon = elementName.lastIndex(of: ":") {
            return String(elementName[elementName.index(after: colon)...])
        }
        return elementName
    }
}
