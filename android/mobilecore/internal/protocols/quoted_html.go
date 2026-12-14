package protocols

import (
	"fmt"
	"html"
	"regexp"
	"strings"

	"unimail-mobilecore/internal/models"
)

type QuoteStyle string

const (
	QuoteReply   QuoteStyle = "reply"
	QuoteForward QuoteStyle = "forward"
)

var (
	reStyleBlock  = regexp.MustCompile(`(?is)<style\b[^>]*>[\s\S]*?</style>`)
	reBodyTag     = regexp.MustCompile(`(?is)<body\b([^>]*)>([\s\S]*?)</body>`)
	reBgColorAttr = regexp.MustCompile(`(?i)bgcolor\s*=\s*["']?([^"'\s>]+)["']?`)
	reStyleAttr   = regexp.MustCompile(`(?i)style\s*=\s*"([^"]*)"`)
	reDocTags     = []*regexp.Regexp{
		regexp.MustCompile(`(?i)<!DOCTYPE[^>]*>`),
		regexp.MustCompile(`(?is)<head\b[^>]*>[\s\S]*?</head>`),
		regexp.MustCompile(`(?i)</?html\b[^>]*>`),
		regexp.MustCompile(`(?i)</?body\b[^>]*>`),
	}
)

// BuildQuotedBlockHTML preserves original email HTML tables, <style> blocks, body styles, and cid: inline images.
func BuildQuotedBlockHTML(original models.MailMessage, style QuoteStyle, formattedDate string) string {
	headerTitle := "原始邮件"
	if style == QuoteForward {
		headerTitle = "转发邮件"
	}
	senderText := formatAddrText(original.From)
	toText := formatAddrListText(original.To)
	ccText := formatAddrListText(original.Cc)

	var meta strings.Builder
	meta.WriteString(fmt.Sprintf(`<div><strong style="color:#666;">发件人：</strong>%s</div>`, html.EscapeString(senderText)))
	meta.WriteString(fmt.Sprintf("\n<div><strong style=\"color:#666;\">发送时间：</strong>%s</div>", html.EscapeString(formattedDate)))
	if toText != "" {
		meta.WriteString(fmt.Sprintf("\n<div><strong style=\"color:#666;\">收件人：</strong>%s</div>", html.EscapeString(toText)))
	}
	if ccText != "" {
		meta.WriteString(fmt.Sprintf("\n<div><strong style=\"color:#666;\">抄送：</strong>%s</div>", html.EscapeString(ccText)))
	}
	meta.WriteString(fmt.Sprintf("\n<div><strong style=\"color:#666;\">主题：</strong>%s</div>", html.EscapeString(original.Subject)))

	var innerHTML string
	if strings.TrimSpace(original.HTMLBody) != "" {
		innerHTML = ExtractEmbeddableHTML(original.HTMLBody)
	} else {
		plain := original.TextBody
		if plain == "" {
			plain = original.Snippet
		}
		innerHTML = fmt.Sprintf(`<div style="white-space:pre-wrap; font-family:'Segoe UI', 'Microsoft YaHei UI', sans-serif; font-size:14px; line-height:1.65;">%s</div>`, html.EscapeString(plain))
	}

	headerBlock := fmt.Sprintf(`<div style="margin:18px 0 12px 0; padding:10px 14px; background:#f5f6f8; border:1px solid #e5e7eb; border-radius:6px; font-family:'Segoe UI', 'Microsoft YaHei UI', sans-serif; font-size:12px; line-height:1.65; color:#4b5563;">
  <div style="font-weight:600; color:#374151; margin-bottom:4px;">---------- %s ----------</div>
  %s
</div>`, headerTitle, meta.String())

	if style == QuoteReply {
		return fmt.Sprintf(`<div class="unimail-quote-container">%s<blockquote type="cite" class="unimail-quoted-body" style="margin:0; padding:0 0 0 12px; border-left:3px solid #d0d7de; background:transparent; color:inherit;">%s</blockquote></div>`, headerBlock, innerHTML)
	}
	return fmt.Sprintf(`<div class="unimail-forward-container">%s<div class="unimail-quoted-body" style="margin-top:8px;">%s</div></div>`, headerBlock, innerHTML)
}

func ComposeFullHTML(userHTML, userPlainText, quotedBlockHTML string) string {
	var userFrag string
	if strings.TrimSpace(userHTML) != "" {
		userFrag = ExtractEmbeddableHTML(userHTML)
	} else if strings.TrimSpace(userPlainText) != "" {
		userFrag = fmt.Sprintf(`<div style="white-space:pre-wrap; font-family:'Segoe UI', 'Microsoft YaHei UI', sans-serif; font-size:14px; line-height:1.65;">%s</div>`, html.EscapeString(userPlainText))
	} else {
		userFrag = "<div><br></div>"
	}

	return fmt.Sprintf(`<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
</head>
<body style="margin:0; padding:0; font-family:'Segoe UI', 'Microsoft YaHei UI', sans-serif; font-size:14px; line-height:1.65;">
<div class="unimail-reply-body">%s</div>
%s
</body>
</html>`, userFrag, quotedBlockHTML)
}

func BuildQuotedPlainText(original models.MailMessage, style QuoteStyle, formattedDate string) string {
	origText := original.TextBody
	if origText == "" {
		if original.HTMLBody != "" {
			origText = StripHTML(original.HTMLBody)
		} else {
			origText = original.Snippet
		}
	}
	sender := formatAddrText(original.From)
	if style == QuoteForward {
		return fmt.Sprintf("---------- 转发邮件 ----------\n发件人：%s\n发送时间：%s\n主题：%s\n\n%s", sender, formattedDate, original.Subject, origText)
	}
	lines := strings.Split(origText, "\n")
	for i, l := range lines {
		lines[i] = "> " + l
	}
	return fmt.Sprintf("在 %s，%s 写道：\n%s", formattedDate, sender, strings.Join(lines, "\n"))
}

func ExtractEmbeddableHTML(rawHTML string) string {
	styles := reStyleBlock.FindAllString(rawHTML, -1)
	var bodyInner string
	var wrapperStyles []string
	if m := reBodyTag.FindStringSubmatch(rawHTML); len(m) >= 3 {
		attrs := m[1]
		bodyInner = m[2]
		if bg := reBgColorAttr.FindStringSubmatch(attrs); len(bg) >= 2 {
			wrapperStyles = append(wrapperStyles, "background-color:"+bg[1]+";")
		}
		if st := reStyleAttr.FindStringSubmatch(attrs); len(st) >= 2 {
			v := strings.TrimSpace(st[1])
			if v != "" {
				if !strings.HasSuffix(v, ";") {
					v += ";"
				}
				wrapperStyles = append(wrapperStyles, v)
			}
		}
	} else {
		bodyInner = rawHTML
		for _, re := range reDocTags {
			bodyInner = re.ReplaceAllString(bodyInner, "")
		}
		bodyInner = strings.TrimSpace(bodyInner)
	}

	styledInner := bodyInner
	if len(wrapperStyles) > 0 {
		styledInner = fmt.Sprintf(`<div style="%s">%s</div>`, strings.Join(wrapperStyles, " "), bodyInner)
	}
	var headStyles []string
	for _, st := range styles {
		if !strings.Contains(bodyInner, st) {
			headStyles = append(headStyles, st)
		}
	}
	if len(headStyles) > 0 {
		return strings.Join(headStyles, "\n") + "\n" + styledInner
	}
	return styledInner
}

func formatAddrText(a models.EmailAddress) string {
	if strings.TrimSpace(a.Name) != "" {
		return fmt.Sprintf("%s <%s>", strings.TrimSpace(a.Name), a.Address)
	}
	return a.Address
}

func formatAddrListText(list []models.EmailAddress) string {
	parts := make([]string, 0, len(list))
	for _, a := range list {
		parts = append(parts, formatAddrText(a))
	}
	return strings.Join(parts, "; ")
}
