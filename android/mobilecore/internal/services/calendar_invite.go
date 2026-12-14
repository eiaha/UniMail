package services

import (
	"strings"
	"time"

	"unimail-mobilecore/internal/models"
)

// ExtractCalendarInvite parses the first VEVENT from .ics / text/calendar attachments or message text.
func ExtractCalendarInvite(msg models.MailMessage) *models.CalendarInviteInfo {
	for _, att := range msg.Attachments {
		isICS := strings.Contains(strings.ToLower(att.MIMEType), "calendar") ||
			strings.HasSuffix(strings.ToLower(att.Filename), ".ics")
		if isICS && len(att.RawData) > 0 {
			if info := ParseICS(att.RawData); info != nil {
				return info
			}
		}
	}
	if strings.Contains(msg.TextBody, "BEGIN:VEVENT") {
		if info := ParseICS([]byte(msg.TextBody)); info != nil {
			return info
		}
	}
	return nil
}

// ParseICS parses RFC 5545 iCalendar VEVENT data into a CalendarInviteInfo.
func ParseICS(icsData []byte) *models.CalendarInviteInfo {
	rawText := string(icsData)
	if !strings.Contains(rawText, "BEGIN:VEVENT") {
		return nil
	}

	normalized := strings.ReplaceAll(rawText, "\r\n", "\n")
	normalized = strings.ReplaceAll(normalized, "\r", "\n")

	var unfolded []string
	for _, line := range strings.Split(normalized, "\n") {
		if (strings.HasPrefix(line, " ") || strings.HasPrefix(line, "\t")) && len(unfolded) > 0 {
			unfolded[len(unfolded)-1] += line[1:]
		} else {
			unfolded = append(unfolded, line)
		}
	}

	inEvent := false
	var summary, location, organizer string
	var startDate, endDate *time.Time
	isAllDay := false

	for _, line := range unfolded {
		trimmed := strings.TrimSpace(line)
		upper := strings.ToUpper(trimmed)
		if upper == "BEGIN:VEVENT" {
			inEvent = true
			continue
		}
		if upper == "END:VEVENT" {
			break
		}
		if !inEvent {
			continue
		}
		colonIdx := strings.IndexByte(trimmed, ':')
		if colonIdx < 0 {
			continue
		}
		leftPart := trimmed[:colonIdx]
		valuePart := trimmed[colonIdx+1:]
		keyName := strings.ToUpper(strings.SplitN(leftPart, ";", 2)[0])

		switch keyName {
		case "SUMMARY":
			summary = unescapeICS(valuePart)
		case "LOCATION":
			loc := strings.TrimSpace(unescapeICS(valuePart))
			if loc != "" {
				location = loc
			}
		case "ORGANIZER":
			organizer = parseICSOrganizer(leftPart, valuePart)
		case "DTSTART":
			dt, allDay := parseICSDate(valuePart, leftPart)
			startDate = dt
			isAllDay = allDay
		case "DTEND":
			dt, _ := parseICSDate(valuePart, leftPart)
			endDate = dt
		}
	}

	if strings.TrimSpace(summary) == "" {
		summary = "日历会议邀请"
	}
	return &models.CalendarInviteInfo{
		Summary:   summary,
		StartDate: startDate,
		EndDate:   endDate,
		IsAllDay:  isAllDay,
		Location:  location,
		Organizer: organizer,
		RawICS:    rawText,
	}
}

func unescapeICS(text string) string {
	r := strings.NewReplacer(
		`\n`, "\n",
		`\N`, "\n",
		`\,`, ",",
		`\;`, ";",
		`\\`, `\`,
	)
	return strings.TrimSpace(r.Replace(text))
}

func parseICSOrganizer(leftPart, valuePart string) string {
	params := strings.Split(leftPart, ";")
	for i := 1; i < len(params); i++ {
		p := strings.TrimSpace(params[i])
		if len(p) >= 3 && strings.EqualFold(p[:3], "CN=") {
			cn := strings.Trim(strings.TrimSpace(p[3:]), `" `)
			if cn != "" {
				return cn
			}
		}
	}
	cleaned := strings.TrimSpace(valuePart)
	if len(cleaned) >= 7 && strings.EqualFold(cleaned[:7], "mailto:") {
		cleaned = strings.TrimSpace(cleaned[7:])
	}
	return cleaned
}

func parseICSDate(raw, params string) (*time.Time, bool) {
	val := strings.TrimSpace(raw)
	if len(val) == 8 && isAllDigits(val) {
		if t, err := time.Parse("20060102", val); err == nil {
			return &t, true
		}
		return nil, true
	}
	if strings.HasSuffix(val, "Z") {
		if t, err := time.Parse("20060102T150405Z", val); err == nil {
			return &t, false
		}
		return nil, false
	}
	loc := time.Local
	upperParams := strings.ToUpper(params)
	if idx := strings.Index(upperParams, "TZID="); idx >= 0 {
		after := params[idx+5:]
		tzName := strings.Trim(strings.SplitN(after, ";", 2)[0], `" `)
		if loaded, err := time.LoadLocation(tzName); err == nil {
			loc = loaded
		}
	}
	if t, err := time.ParseInLocation("20060102T150405", val, loc); err == nil {
		return &t, false
	}
	return nil, false
}

func isAllDigits(s string) bool {
	for _, r := range s {
		if r < '0' || r > '9' {
			return false
		}
	}
	return len(s) > 0
}
