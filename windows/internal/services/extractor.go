package services

import (
	"encoding/base64"
	"fmt"
	"regexp"
	"strings"

	"unimail-windows/internal/models"
)

var (
	otpRegexes = []*regexp.Regexp{
		regexp.MustCompile(`(?i)(?:验证码|校验码|动态码|安全码|一次性代码|口令)[^\dA-Za-z]{0,16}(\d{4,8})\b`),
		regexp.MustCompile(`(?i)(?:verification\s+code|security\s+code|one-time\s+code|login\s+code|passcode|OTP|your\s+code(?:\s+is)?)[^\dA-Za-z]{0,16}(\d{4,8})\b`),
	}
	trackingRegex = regexp.MustCompile(`(?i)\b((?:SF|JD|YT|ZT|ST|YD|EMS)\d{9,15})\b`)
	amountRegex   = regexp.MustCompile(`(?i)(?:¥|￥|RMB\s*|USD\s*|\$)(\d{1,3}(?:,\d{3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)`)
)

func ExtractSmartHighlights(subject, text string) []models.SmartHighlight {
	runes := []rune(text)
	if len(runes) > 4000 {
		text = string(runes[:4000])
	}
	combined := subject + "\n" + text
	seen := map[string]bool{}
	var out []models.SmartHighlight

	add := func(kind models.SmartHighlightKind, label, val string) {
		id := string(kind) + "::" + val
		if seen[id] {
			return
		}
		seen[id] = true
		out = append(out, models.SmartHighlight{ID: id, Kind: kind, Label: label, CopyValue: val})
	}

	for _, re := range otpRegexes {
		if m := re.FindStringSubmatch(combined); len(m) >= 2 {
			add(models.HighlightVerificationCode, "验证码 "+m[1], m[1])
			break
		}
	}
	if m := trackingRegex.FindStringSubmatch(combined); len(m) >= 2 {
		val := strings.ToUpper(m[1])
		add(models.HighlightTrackingNumber, "运单 "+val, val)
	}
	if m := amountRegex.FindStringSubmatch(combined); len(m) >= 1 {
		val := strings.TrimSpace(m[0])
		add(models.HighlightAmount, "金额 "+val, val)
	}
	return out
}

var (
	reScriptTag   = regexp.MustCompile(`(?is)<script\b[^>]*>[\s\S]*?</script>`)
	reTrackerImg  = regexp.MustCompile(`(?is)<img\b[^>]*(?:width\s*=\s*["']?1["']?[^>]*height\s*=\s*["']?1["']?|height\s*=\s*["']?1["']?[^>]*width\s*=\s*["']?1["']?|mailtrack|open\.php|pixel\.|track\.|sendgrid\.net/wf/open|list-manage\.com/track|hubspotlinks|ct\.sendgrid)[^>]*>`)
	reRemoteImg   = regexp.MustCompile(`(?i)(<img\b[^>]*\bsrc\s*=\s*["'])(https?://[^"']+)(["'])`)
	reCIDRef      = regexp.MustCompile(`(?i)cid:([^"'\s>)]+)`)
)

// PrepareReaderHTML resolves inline cid: images, strips scripts, blocks tracking pixels, and optionally blocks remote images.
func PrepareReaderHTML(msg models.MailMessage, blockTrackers, blockRemoteImages bool) (string, int) {
	htmlStr := msg.HTMLBody
	if strings.TrimSpace(htmlStr) == "" {
		return "", 0
	}
	htmlStr = reScriptTag.ReplaceAllString(htmlStr, "")

	// Inline cid: replacement
	if len(msg.Attachments) > 0 {
		cidMap := map[string]string{}
		for _, att := range msg.Attachments {
			if att.ContentID != "" && (len(att.RawData) > 0 || att.DataB64 != "") {
				b64 := att.DataB64
				if b64 == "" {
					b64 = base64.StdEncoding.EncodeToString(att.RawData)
				}
				mt := att.MIMEType
				if mt == "" {
					mt = "image/png"
				}
				cidMap[strings.ToLower(strings.Trim(att.ContentID, "<>"))] = fmt.Sprintf("data:%s;base64,%s", mt, b64)
			}
		}
		if len(cidMap) > 0 {
			htmlStr = reCIDRef.ReplaceAllStringFunc(htmlStr, func(match string) string {
				key := strings.ToLower(strings.TrimPrefix(match, "cid:"))
				if uri, ok := cidMap[key]; ok {
					return uri
				}
				return match
			})
		}
	}

	blockedCount := 0
	if blockTrackers {
		matches := reTrackerImg.FindAllString(htmlStr, -1)
		blockedCount = len(matches)
		htmlStr = reTrackerImg.ReplaceAllString(htmlStr, "")
	}
	if blockRemoteImages {
		htmlStr = reRemoteImg.ReplaceAllString(htmlStr, `${1}data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==${3}`)
	}
	return htmlStr, blockedCount
}
