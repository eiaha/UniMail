import Foundation

/// Parsed RFC 5545 iCalendar (`.ics`) meeting invitation summary for rendering a native invite card.
public struct CalendarInviteInfo: Identifiable, Hashable, Sendable {
    public let id: String
    public let summary: String
    public let startDate: Date?
    public let endDate: Date?
    public let isAllDay: Bool
    public let location: String?
    public let organizer: String?
    public let rawICSData: Data

    public init(
        id: String = UUID().uuidString,
        summary: String,
        startDate: Date?,
        endDate: Date?,
        isAllDay: Bool,
        location: String?,
        organizer: String?,
        rawICSData: Data
    ) {
        self.id = id
        self.summary = summary
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.location = location
        self.organizer = organizer
        self.rawICSData = rawICSData
    }
}

public enum CalendarInviteParser {
    /// Extracts the first `VEVENT` calendar invitation from a message's `.ics` / `text/calendar` attachments or body.
    public static func extract(from message: MailMessage) -> CalendarInviteInfo? {
        for att in message.attachments {
            let isICS = att.mimeType.lowercased().contains("calendar")
                || att.filename.lowercased().hasSuffix(".ics")
            if isICS, let data = att.data, let parsed = parse(icsData: data) {
                return parsed
            }
        }
        if let text = message.textBody, text.contains("BEGIN:VEVENT"),
           let data = text.data(using: .utf8),
           let parsed = parse(icsData: data) {
            return parsed
        }
        return nil
    }

    public static func parse(icsData: Data) -> CalendarInviteInfo? {
        guard let rawText = String(data: icsData, encoding: .utf8)
            ?? String(data: icsData, encoding: .isoLatin1),
              rawText.contains("BEGIN:VEVENT") else {
            return nil
        }

        // Unfold RFC 5545 continuation lines (CRLF + space/tab)
        let normalized = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var unfoldedLines: [String] = []
        for line in normalized.components(separatedBy: "\n") {
            if (line.hasPrefix(" ") || line.hasPrefix("\t")), !unfoldedLines.isEmpty {
                unfoldedLines[unfoldedLines.count - 1] += String(line.dropFirst())
            } else {
                unfoldedLines.append(line)
            }
        }

        var inEvent = false
        var summary: String?
        var location: String?
        var organizer: String?
        var startDate: Date?
        var endDate: Date?
        var isAllDay = false

        for line in unfoldedLines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.uppercased() == "BEGIN:VEVENT" {
                inEvent = true
                continue
            }
            if trimmed.uppercased() == "END:VEVENT" {
                break
            }
            guard inEvent, let colonIdx = trimmed.firstIndex(of: ":") else { continue }
            let leftPart = String(trimmed[..<colonIdx])
            let valuePart = String(trimmed[trimmed.index(after: colonIdx)...])
            let keyName = leftPart.split(separator: ";").first.map { String($0).uppercased() } ?? ""

            switch keyName {
            case "SUMMARY":
                summary = unescapeICS(valuePart)
            case "LOCATION":
                let loc = unescapeICS(valuePart).trimmingCharacters(in: .whitespacesAndNewlines)
                if !loc.isEmpty { location = loc }
            case "ORGANIZER":
                organizer = parseOrganizer(leftPart: leftPart, valuePart: valuePart)
            case "DTSTART":
                let parsed = parseICSDate(valuePart, params: leftPart)
                startDate = parsed.date
                isAllDay = parsed.isAllDay
            case "DTEND":
                endDate = parseICSDate(valuePart, params: leftPart).date
            default:
                break
            }
        }

        let finalSummary = (summary?.isEmpty == false) ? summary! : "日历会议邀请"
        return CalendarInviteInfo(
            summary: finalSummary,
            startDate: startDate,
            endDate: endDate,
            isAllDay: isAllDay,
            location: location,
            organizer: organizer,
            rawICSData: icsData
        )
    }

    private static func unescapeICS(_ text: String) -> String {
        text.replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\N", with: "\n")
            .replacingOccurrences(of: "\\,", with: ",")
            .replacingOccurrences(of: "\\;", with: ";")
            .replacingOccurrences(of: "\\\\", with: "\\")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseOrganizer(leftPart: String, valuePart: String) -> String? {
        // Check CN=Display Name parameter first
        for param in leftPart.split(separator: ";").dropFirst() {
            if param.uppercased().hasPrefix("CN=") {
                let cn = String(param.dropFirst(3)).trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
                if !cn.isEmpty { return cn }
            }
        }
        let cleaned = valuePart
            .replacingOccurrences(of: "mailto:", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func parseICSDate(_ raw: String, params: String) -> (date: Date?, isAllDay: Bool) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.count == 8, value.allSatisfy(\.isNumber) {
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.dateFormat = "yyyyMMdd"
            return (fmt.date(from: value), true)
        }
        if value.hasSuffix("Z") {
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.timeZone = TimeZone(secondsFromGMT: 0)
            fmt.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            return (fmt.date(from: value), false)
        }
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        if let tzRange = params.range(of: "TZID=", options: .caseInsensitive) {
            let afterTZ = params[tzRange.upperBound...]
            let tzName = String(afterTZ.split(separator: ";").first ?? "")
                .trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
            if let tz = TimeZone(identifier: tzName) {
                fmt.timeZone = tz
            }
        }
        fmt.dateFormat = "yyyyMMdd'T'HHmmss"
        return (fmt.date(from: value), false)
    }
}
