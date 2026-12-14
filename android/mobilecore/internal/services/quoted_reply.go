package services

import (
	"regexp"
	"strings"

	"unimail-mobilecore/internal/models"
	"unimail-mobilecore/internal/protocols"
)

type SplitReplyContent struct {
	LatestReply      string `json:"latestReply"`
	QuotedHistory    string `json:"quotedHistory,omitempty"`
	HasQuotedHistory bool   `json:"hasQuotedHistory"`
}

var plainQuoteHeaderPatterns = []*regexp.Regexp{
	regexp.MustCompile(`(?im)^On\s+.{6,160}\s+wrote:\s*$`),
	regexp.MustCompile(`(?im)^在\s*.{4,120}\s*写道[：:]\s*$`),
	regexp.MustCompile(`(?im)^-{2,}\s*(?:Original Message|原始邮件|Forwarded message|转发邮件|转发的邮件)\s*-{2,}\s*$`),
	regexp.MustCompile(`(?im)^_{8,}\s*$`),
	regexp.MustCompile(`(?im)^(?:From|发件人)\s*[：:]\s*.+\n(?:Sent|Date|发送时间|日期)\s*[：:]\s*.+`),
}

// SplitPlainTextReply splits a plain-text email body into LatestReply and QuotedHistory (#12).
func SplitPlainTextReply(text string) SplitReplyContent {
	normalized := strings.ReplaceAll(text, "\r\n", "\n")
	normalized = strings.ReplaceAll(normalized, "\r", "\n")

	earliest := -1
	for _, re := range plainQuoteHeaderPatterns {
		loc := re.FindStringIndex(normalized)
		if loc != nil && loc[0] > 0 {
			prefix := strings.TrimSpace(normalized[:loc[0]])
			if prefix != "" {
				if earliest < 0 || loc[0] < earliest {
					earliest = loc[0]
				}
			}
		}
	}

	// Detect a block of >= 2 consecutive `> ` quoted lines after non-empty reply prose
	lines := strings.Split(normalized, "\n")
	offset := 0
	hasProseBefore := false
	for idx, line := range lines {
		trimmed := strings.TrimSpace(line)
		if strings.HasPrefix(trimmed, ">") {
			nextIsQuoted := idx+1 < len(lines) && strings.HasPrefix(strings.TrimSpace(lines[idx+1]), ">")
			if hasProseBefore && nextIsQuoted {
				if earliest < 0 || offset < earliest {
					earliest = offset
				}
				break
			}
		} else if trimmed != "" {
			hasProseBefore = true
		}
		offset += len(line) + 1
	}

	if earliest <= 0 || earliest >= len(normalized) {
		return SplitReplyContent{
			LatestReply:      strings.TrimSpace(normalized),
			QuotedHistory:    "",
			HasQuotedHistory: false,
		}
	}

	latest := strings.TrimSpace(normalized[:earliest])
	quoted := strings.TrimSpace(normalized[earliest:])
	if latest == "" || quoted == "" {
		return SplitReplyContent{
			LatestReply:      strings.TrimSpace(normalized),
			QuotedHistory:    "",
			HasQuotedHistory: false,
		}
	}
	return SplitReplyContent{
		LatestReply:      latest,
		QuotedHistory:    quoted,
		HasQuotedHistory: true,
	}
}

// LatestReplyPlainText extracts plain-text of only the latest reply from a MailMessage.
func LatestReplyPlainText(msg models.MailMessage) SplitReplyContent {
	baseText := strings.TrimSpace(msg.TextBody)
	if baseText == "" && strings.TrimSpace(msg.HTMLBody) != "" {
		baseText = protocols.StripHTML(msg.HTMLBody)
	}
	if baseText == "" {
		baseText = msg.Snippet
	}
	return SplitPlainTextReply(baseText)
}

// HasHTMLQuotedHistory detects standard HTML quoted reply wrappers (#12).
func HasHTMLQuotedHistory(rawHTML string) bool {
	if strings.TrimSpace(rawHTML) == "" {
		return false
	}
	lower := strings.ToLower(rawHTML)
	markers := []string{
		`class="gmail_quote`,
		`class='gmail_quote`,
		`class="yahoo_quoted`,
		`class='yahoo_quoted`,
		`id="divrplyfwdmsg"`,
		`id='divrplyfwdmsg'`,
		`id="appendonsend"`,
		`class="unimail-quoted-body`,
		`class='unimail-quoted-body`,
		`<blockquote`,
	}
	for _, m := range markers {
		if strings.Contains(lower, m) {
			return true
		}
	}
	return false
}

// IsPredominantlyChinese returns true when text is predominantly CJK characters (#12).
func IsPredominantlyChinese(text string) bool {
	cjkCount := 0
	latinCount := 0
	for _, r := range text {
		if (r >= 0x4E00 && r <= 0x9FFF) || (r >= 0x3400 && r <= 0x4DBF) {
			cjkCount++
		} else if (r >= 'A' && r <= 'Z') || (r >= 'a' && r <= 'z') {
			latinCount++
		}
	}
	return cjkCount > 0 && cjkCount*2 >= latinCount
}
