import Foundation

enum CSVParser {
    static func parse(_ input: String) -> [[String]] {
        // Normalize line endings. Critical: Swift's Character iteration treats CRLF
        // as a single grapheme cluster, so the raw \r/\n switch cases never match
        // when the source uses Windows-style line endings (as Google Sheets does).
        var text = input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        if text.first == "\u{FEFF}" {
            text.removeFirst()
        }

        var rows: [[String]] = []
        var field = ""
        var row: [String] = []
        var inQuotes = false
        var i = text.startIndex

        func endRow() {
            row.append(field)
            rows.append(row)
            row = []
            field = ""
        }

        while i < text.endIndex {
            let ch = text[i]
            if inQuotes {
                if ch == "\"" {
                    let next = text.index(after: i)
                    if next < text.endIndex, text[next] == "\"" {
                        field.append("\"")
                        i = text.index(after: next)
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(ch)
                }
            } else {
                switch ch {
                case "\"":
                    inQuotes = true
                case ",":
                    row.append(field)
                    field = ""
                case "\n":
                    endRow()
                default:
                    field.append(ch)
                }
            }
            i = text.index(after: i)
        }
        if !field.isEmpty || !row.isEmpty {
            endRow()
        }
        return rows
    }
}
