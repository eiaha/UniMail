package services

import (
	"bytes"
	"encoding/base64"
	"fmt"
	"mime"
	"net/url"
	"regexp"
	"sort"
	"strings"
	"unicode"

	"golang.org/x/net/html"

	"unimail-mobilecore/internal/models"
)

var (
	otpRegexes = []*regexp.Regexp{
		regexp.MustCompile(`(?i)(?:验证码|校验码|动态码|安全码|一次性代码|口令)[^\dA-Za-z]{0,16}(\d{4,8})\b`),
		regexp.MustCompile(`(?i)(?:verification\s+code|security\s+code|one-time\s+code|login\s+code|passcode|OTP|your\s+code(?:\s+is)?)[^\dA-Za-z]{0,16}(\d{4,8})\b`),
	}
	trackingRegex = regexp.MustCompile(`(?i)\b((?:SF|JD|YT|ZT|ST|YD|EMS)\d{9,15})\b`)
	ticketRegexes = []*regexp.Regexp{
		regexp.MustCompile(`(?i)(?:工单号|工单编号|服务单号|客服单号|案件编号|咨询编号)[\s：:#No.]*([A-Za-z0-9][A-Za-z0-9_-]{3,24})`),
		regexp.MustCompile(`(?i)(?:\b(?:ticket|case|support\s+request|request|incident)(?:\s+(?:id|no\.?|number))?)\s*(?:#|:|is\b)?\s*#?([A-Za-z0-9][A-Za-z0-9_-]{3,24})\b`),
	}
	receiptRegexes = []*regexp.Regexp{
		regexp.MustCompile(`(?i)(?:收据号|收据编号|发票号|发票号码|订单号|订单编号|交易单号)[\s：:#No.]*([A-Za-z0-9][A-Za-z0-9_-]{3,28})`),
		regexp.MustCompile(`(?i)(?:\b(?:receipt|invoice|order)(?:\s+(?:id|no\.?|number))?)\s*(?:#|:|is\b)?\s*#?([A-Za-z0-9][A-Za-z0-9_-]{3,28})\b`),
	}
	amountRegex = regexp.MustCompile(`(?i)(?:¥|￥|RMB\s*|USD\s*|\$)(\d{1,3}(?:,\d{3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)`)
)

func hasDigit(s string) bool {
	for _, r := range s {
		if unicode.IsDigit(r) {
			return true
		}
	}
	return false
}

func firstIdentifierCapture(re *regexp.Regexp, text string) string {
	matches := re.FindAllStringSubmatch(text, -1)
	for _, m := range matches {
		if len(m) < 2 {
			continue
		}
		val := strings.Trim(m[1], ".,;:)]}")
		if len(val) >= 4 && hasDigit(val) {
			return val
		}
	}
	return ""
}

// ExtractSmartHighlights extracts otp, tracking, ticket, receipt, and amount highlights (#13).
func ExtractSmartHighlights(subject, text string) []models.SmartHighlight {
	runes := []rune(text)
	if len(runes) > 4000 {
		text = string(runes[:4000])
	}
	combined := subject + "\n" + text
	seen := map[string]bool{}
	claimedValues := map[string]bool{}
	var out []models.SmartHighlight

	add := func(kind models.SmartHighlightKind, label, val string, searchable bool) {
		id := string(kind) + "::" + val
		if seen[id] {
			return
		}
		seen[id] = true
		claimedValues[strings.ToLower(val)] = true
		out = append(out, models.SmartHighlight{
			ID:           id,
			Kind:         kind,
			Label:        label,
			CopyValue:    val,
			IsSearchable: searchable,
		})
	}

	// 1. Verification / OTP codes
	for _, re := range otpRegexes {
		if m := re.FindStringSubmatch(combined); len(m) >= 2 {
			add(models.HighlightVerificationCode, "验证码 "+m[1], m[1], false)
			break
		}
	}

	// 2. Express tracking numbers
	if m := trackingRegex.FindStringSubmatch(combined); len(m) >= 2 {
		val := strings.ToUpper(m[1])
		add(models.HighlightTrackingNumber, "运单 "+val, val, true)
	}

	// 3. Support Ticket / Case IDs (#13)
	for _, re := range ticketRegexes {
		if ticket := firstIdentifierCapture(re, combined); ticket != "" && !claimedValues[strings.ToLower(ticket)] {
			add(models.HighlightTicketNumber, "工单号 "+ticket, ticket, true)
			break
		}
	}

	// 4. Receipt / Invoice / Order IDs (#13)
	for _, re := range receiptRegexes {
		if receipt := firstIdentifierCapture(re, combined); receipt != "" && !claimedValues[strings.ToLower(receipt)] {
			add(models.HighlightReceiptNumber, "收据号 "+receipt, receipt, true)
			break
		}
	}

	// 5. Amounts
	if m := amountRegex.FindStringSubmatch(combined); len(m) >= 1 {
		val := strings.TrimSpace(m[0])
		add(models.HighlightAmount, "金额 "+val, val, false)
	}

	return out
}

var (
	reAnchorHref  = regexp.MustCompile(`(?is)<a\b[^>]*\bhref\s*=\s*["']((?:https?://|mailto:)[^"'\s]+)["'][^>]*>([\s\S]*?)</a>`)
	reHTMLTags    = regexp.MustCompile(`<[^>]+>`)
	rePlainURL    = regexp.MustCompile(`https?://[^\s<>"'()]+`)
	reUnsubWord   = regexp.MustCompile(`(?i)(unsubscribe|opt[\s-]?out|manage\s+(?:subscription|preferences)|email\s+preferences|退订|取消订阅|不再接收|取消关注|退訂|停止接收|配信停止|購読解除)`)
	reTrackerURL  = regexp.MustCompile(`(?i)(mailtrack|open\.php|pixel\.|track\.|sendgrid\.net/wf/open|list-manage\.com/track|mandrillapp\.com/track/open|awstrack\.me/i0/|hubspotlinks|ct\.sendgrid|track/open|spacer\.gif|t\.sidekickopen|trk\.klclick|click\.pstmrk\.it|mailfoogae\.appspot\.com/t|beacon\.gif|open-track)`)
	reCSSComment  = regexp.MustCompile(`(?s)/\*.*?\*/`)
	reCSSImport   = regexp.MustCompile(`(?i)@import\b[^;]*;?`)
	reCSSDanger   = regexp.MustCompile(`(?i)(expression\s*\([^)]*\)|-moz-binding\s*:[^;"]*|behavior\s*:[^;"]*)`)
	reCSSURL      = regexp.MustCompile(`(?i)url\s*\(([^)]*)\)`)
	reCSSScheme   = regexp.MustCompile(`(?i)(javascript|vbscript)\s*:|data\s*:\s*(text/html|image/svg)`)
	reStyle1pxW   = regexp.MustCompile(`(?i)(?:^|;)\s*width\s*:\s*[01]px?\b`)
	reStyle1pxH   = regexp.MustCompile(`(?i)(?:^|;)\s*height\s*:\s*[01]px?\b`)
	reStyleHidden = regexp.MustCompile(`(?i)(?:display\s*:\s*none|visibility\s*:\s*hidden|opacity\s*:\s*0(?:\s*;|\s*$))`)
)

const blankPlaceholderGIF = "data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw=="

var safeRasterImageMIMEs = map[string]bool{
	"image/png":  true,
	"image/jpeg": true,
	"image/gif":  true,
	"image/webp": true,
	"image/bmp":  true,
}

func normalizeSafeRasterMIME(raw string) (string, bool) {
	mt, _, err := mime.ParseMediaType(strings.TrimSpace(raw))
	if err != nil {
		mt = strings.ToLower(strings.TrimSpace(raw))
	} else {
		mt = strings.ToLower(strings.TrimSpace(mt))
	}
	if mt == "image/jpg" {
		mt = "image/jpeg"
	}
	return mt, safeRasterImageMIMEs[mt]
}

var dropSubtreeTags = map[string]bool{
	"script":   true,
	"iframe":   true,
	"frame":    true,
	"frameset": true,
	"object":   true,
	"embed":    true,
	"applet":   true,
	"svg":      true,
	"math":     true,
	"meta":     true,
	"base":     true,
	"link":     true,
	"form":     true,
	"input":    true,
	"button":   true,
	"select":   true,
	"textarea": true,
	"option":   true,
	"optgroup": true,
	"fieldset": true,
	"portal":   true,
	"template": true,
	"audio":    true,
	"video":    true,
	"source":   true,
	"track":    true,
	"canvas":   true,
	"marquee":  true,
	"xmp":      true,
}

var allowedHTMLTags = map[string]bool{
	"html": true, "head": true, "body": true, "style": true,
	"div": true, "span": true, "p": true, "br": true, "hr": true,
	"pre": true, "code": true, "blockquote": true, "q": true, "cite": true,
	"abbr": true, "address": true, "time": true,
	"h1": true, "h2": true, "h3": true, "h4": true, "h5": true, "h6": true,
	"b": true, "i": true, "u": true, "s": true, "strong": true, "em": true,
	"small": true, "big": true, "sub": true, "sup": true, "mark": true,
	"del": true, "ins": true, "strike": true, "tt": true, "font": true, "center": true,
	"a": true, "img": true,
	"ul": true, "ol": true, "li": true, "dl": true, "dt": true, "dd": true,
	"table": true, "thead": true, "tbody": true, "tfoot": true,
	"tr": true, "th": true, "td": true, "caption": true, "colgroup": true, "col": true,
	"header": true, "footer": true, "main": true, "section": true, "article": true,
	"aside": true, "nav": true, "figure": true, "figcaption": true, "details": true,
	"summary": true, "wbr": true, "bdi": true, "bdo": true,
}

var allowedGlobalAttrs = map[string]bool{
	"id": true, "class": true, "style": true, "title": true, "dir": true, "lang": true,
	"align": true, "valign": true, "width": true, "height": true,
	"bgcolor": true, "color": true, "border": true, "cellpadding": true, "cellspacing": true,
	"colspan": true, "rowspan": true, "nowrap": true, "face": true, "size": true,
	"start": true, "role": true, "aria-label": true, "aria-hidden": true,
}

func stripControlChars(s string) string {
	return strings.Map(func(r rune) rune {
		if r < 0x20 || r == 0x7f {
			return -1
		}
		return r
	}, s)
}

func sanitizeHrefURL(raw string) (string, bool) {
	cleaned := strings.TrimSpace(stripControlChars(raw))
	if cleaned == "" {
		return "", false
	}
	low := strings.ToLower(cleaned)
	if strings.HasPrefix(low, "http://") || strings.HasPrefix(low, "https://") ||
		strings.HasPrefix(low, "mailto:") || strings.HasPrefix(low, "tel:") ||
		strings.HasPrefix(low, "#") {
		return cleaned, true
	}
	return "", false
}

func sanitizeDataImageURL(raw string) (string, bool) {
	cleaned := strings.TrimSpace(stripControlChars(raw))
	low := strings.ToLower(cleaned)
	if !strings.HasPrefix(low, "data:") {
		return "", false
	}
	rest := low[5:]
	semi := strings.IndexAny(rest, ";,")
	if semi <= 0 {
		return "", false
	}
	mt := strings.TrimSpace(rest[:semi])
	if _, ok := normalizeSafeRasterMIME(mt); !ok {
		return "", false
	}
	return cleaned, true
}

func sanitizeCSS(css string, cidMap map[string]string, blockRemoteImages bool, blockedRemoteCount *int) string {
	if strings.TrimSpace(css) == "" {
		return ""
	}
	s := reCSSComment.ReplaceAllString(css, "")
	s = reCSSImport.ReplaceAllString(s, "")
	s = reCSSDanger.ReplaceAllString(s, "")
	s = reCSSURL.ReplaceAllStringFunc(s, func(match string) string {
		sub := reCSSURL.FindStringSubmatch(match)
		if len(sub) < 2 {
			return "none"
		}
		inner := strings.TrimSpace(stripControlChars(sub[1]))
		inner = strings.Trim(inner, `"' `)
		low := strings.ToLower(inner)
		if inner == "" {
			return "none"
		}
		if strings.HasPrefix(low, "cid:") {
			key := strings.ToLower(strings.Trim(strings.TrimPrefix(inner, inner[:4]), "<>"))
			if uri, ok := cidMap[key]; ok {
				return fmt.Sprintf(`url("%s")`, uri)
			}
			return "none"
		}
		if strings.HasPrefix(low, "http://") || strings.HasPrefix(low, "https://") || strings.HasPrefix(low, "//") {
			if blockRemoteImages {
				*blockedRemoteCount++
				return "none"
			}
			return match
		}
		if strings.HasPrefix(low, "data:") {
			if safe, ok := sanitizeDataImageURL(inner); ok {
				return fmt.Sprintf(`url("%s")`, safe)
			}
			return "none"
		}
		return "none"
	})
	if reCSSScheme.MatchString(s) {
		s = reCSSScheme.ReplaceAllString(s, "")
	}
	return s
}

func inspectTrackerImage(n *html.Node) (bool, string) {
	var src, w, h, st string
	for _, a := range n.Attr {
		k := strings.ToLower(strings.TrimSpace(a.Key))
		v := strings.TrimSpace(a.Val)
		switch k {
		case "src":
			src = v
		case "width":
			w = strings.TrimSuffix(strings.ToLower(v), "px")
		case "height":
			h = strings.TrimSuffix(strings.ToLower(v), "px")
		case "style":
			st = v
		}
	}
	lowSrc := strings.ToLower(src)
	if src == "" || strings.HasPrefix(lowSrc, "data:") || strings.HasPrefix(lowSrc, "cid:") {
		return false, ""
	}
	isTracker := false
	if (w == "1" && h == "1") || w == "0" || h == "0" {
		isTracker = true
	} else if (reStyle1pxW.MatchString(st) && reStyle1pxH.MatchString(st)) || reStyleHidden.MatchString(st) {
		isTracker = true
	} else if reTrackerURL.MatchString(src) {
		isTracker = true
	}
	if !isTracker {
		return false, ""
	}
	host := ""
	if u, err := url.Parse(src); err == nil && u.Host != "" {
		host = strings.ToLower(u.Hostname())
	}
	return true, host
}

// ExtractUnsubscribeTarget finds a safe http(s) or mailto: unsubscribe target from HTML or plain text.
func ExtractUnsubscribeTarget(htmlBody, textBody string) *models.UnsubscribeTarget {
	makeTarget := func(raw string) *models.UnsubscribeTarget {
		u := strings.TrimSpace(strings.ReplaceAll(raw, "&amp;", "&"))
		u = strings.TrimRight(u, ".,;)>]")
		lower := strings.ToLower(u)
		if len(u) > 1024 {
			return nil
		}
		isMailto := strings.HasPrefix(lower, "mailto:")
		if !isMailto && !strings.HasPrefix(lower, "https://") && !strings.HasPrefix(lower, "http://") {
			return nil
		}
		parsed, err := url.Parse(u)
		if err != nil {
			return nil
		}
		hostDisplay := parsed.Host
		if hostDisplay == "" {
			hostDisplay = u
		}
		return &models.UnsubscribeTarget{
			URL:         u,
			IsMailto:    isMailto,
			HostDisplay: hostDisplay,
		}
	}

	if strings.TrimSpace(htmlBody) != "" {
		matches := reAnchorHref.FindAllStringSubmatch(htmlBody, 250)
		var urlFallback *models.UnsubscribeTarget
		for _, m := range matches {
			if len(m) < 3 {
				continue
			}
			target := makeTarget(m[1])
			if target == nil {
				continue
			}
			label := strings.TrimSpace(reHTMLTags.ReplaceAllString(m[2], " "))
			if reUnsubWord.MatchString(label) {
				return target
			}
			if urlFallback == nil && reUnsubWord.MatchString(target.URL) {
				urlFallback = target
			}
		}
		if urlFallback != nil {
			return urlFallback
		}
	}

	if strings.TrimSpace(textBody) != "" {
		for _, line := range strings.Split(textBody, "\n") {
			if !reUnsubWord.MatchString(line) {
				continue
			}
			if u := rePlainURL.FindString(line); u != "" {
				if target := makeTarget(u); target != nil {
					return target
				}
			}
		}
	}
	return nil
}

// ExtractUnsubscribeURL finds a safe http(s) unsubscribe link from HTML anchor tags or plain-text footers.
func ExtractUnsubscribeURL(htmlBody, textBody string) string {
	target := ExtractUnsubscribeTarget(htmlBody, textBody)
	if target == nil || target.IsMailto {
		return ""
	}
	return target.URL
}

// PrepareReaderHTML sanitizes email HTML and returns (preparedHTML, blockedTrackerCount, blockedRemoteImageCount).
func PrepareReaderHTML(msg models.MailMessage, blockTrackers, blockRemoteImages bool) (string, int, int) {
	out, trackers, _, remote := PrepareReaderHTMLDetailed(msg, blockTrackers, blockRemoteImages)
	return out, trackers, remote
}

// PrepareReaderHTMLDetailed sanitizes email HTML and returns
// (preparedHTML, blockedTrackerCount, blockedTrackerDomains, blockedRemoteImageCount).
func PrepareReaderHTMLDetailed(msg models.MailMessage, blockTrackers, blockRemoteImages bool) (string, int, []string, int) {
	htmlStr := msg.HTMLBody
	if strings.TrimSpace(htmlStr) == "" {
		return "", 0, []string{}, 0
	}

	cidMap := map[string]string{}
	for _, att := range msg.Attachments {
		if att.ContentID == "" || (len(att.RawData) == 0 && att.DataB64 == "") {
			continue
		}
		mt, ok := normalizeSafeRasterMIME(att.MIMEType)
		if !ok {
			continue
		}
		b64 := att.DataB64
		if b64 == "" {
			b64 = base64.StdEncoding.EncodeToString(att.RawData)
		}
		key := strings.ToLower(strings.Trim(strings.TrimSpace(att.ContentID), "<>"))
		if key != "" {
			cidMap[key] = fmt.Sprintf("data:%s;base64,%s", mt, b64)
		}
	}

	doc, err := html.Parse(strings.NewReader(htmlStr))
	if err != nil {
		return "", 0, []string{}, 0
	}

	blockedTrackers := 0
	blockedRemote := 0
	trackerDomainSet := map[string]bool{}

	var sanitizeChildren func(parent *html.Node)
	sanitizeChildren = func(parent *html.Node) {
		for c := parent.FirstChild; c != nil; {
			next := c.NextSibling
			switch c.Type {
			case html.CommentNode:
				parent.RemoveChild(c)
			case html.ElementNode:
				tag := strings.ToLower(strings.TrimSpace(c.Data))
				if dropSubtreeTags[tag] {
					parent.RemoveChild(c)
					c = next
					continue
				}
				if !allowedHTMLTags[tag] {
					sanitizeChildren(c)
					for grand := c.FirstChild; grand != nil; {
						gNext := grand.NextSibling
						c.RemoveChild(grand)
						parent.InsertBefore(grand, c)
						grand = gNext
					}
					parent.RemoveChild(c)
					c = next
					continue
				}

				if tag == "img" && blockTrackers {
					if isTrk, host := inspectTrackerImage(c); isTrk {
						blockedTrackers++
						if host != "" {
							trackerDomainSet[host] = true
						}
						parent.RemoveChild(c)
						c = next
						continue
					}
				}

				if tag == "style" {
					var cleanAttrs []html.Attribute
					for _, a := range c.Attr {
						k := strings.ToLower(strings.TrimSpace(a.Key))
						if k == "type" && strings.EqualFold(strings.TrimSpace(a.Val), "text/css") {
							cleanAttrs = append(cleanAttrs, html.Attribute{Key: "type", Val: "text/css"})
						} else if k == "media" && !strings.HasPrefix(k, "on") {
							cleanAttrs = append(cleanAttrs, html.Attribute{Key: "media", Val: stripControlChars(a.Val)})
						}
					}
					c.Attr = cleanAttrs
					for sc := c.FirstChild; sc != nil; {
						sNext := sc.NextSibling
						if sc.Type == html.TextNode {
							sc.Data = sanitizeCSS(sc.Data, cidMap, blockRemoteImages, &blockedRemote)
						} else {
							c.RemoveChild(sc)
						}
						sc = sNext
					}
					c = next
					continue
				}

				var cleanAttrs []html.Attribute
				for _, a := range c.Attr {
					k := strings.ToLower(strings.TrimSpace(a.Key))
					if k == "" || strings.HasPrefix(k, "on") || a.Namespace != "" {
						continue
					}
					switch {
					case k == "style":
						cleaned := sanitizeCSS(a.Val, cidMap, blockRemoteImages, &blockedRemote)
						if cleaned != "" {
							cleanAttrs = append(cleanAttrs, html.Attribute{Key: "style", Val: cleaned})
						}
					case tag == "a" && k == "href":
						if safe, ok := sanitizeHrefURL(a.Val); ok {
							cleanAttrs = append(cleanAttrs, html.Attribute{Key: "href", Val: safe})
						}
					case tag == "a" && (k == "target" || k == "rel" || k == "name"):
						cleanAttrs = append(cleanAttrs, html.Attribute{Key: k, Val: stripControlChars(a.Val)})
					case tag == "img" && k == "src":
						rawSrc := strings.TrimSpace(stripControlChars(a.Val))
						lowSrc := strings.ToLower(rawSrc)
						if strings.HasPrefix(lowSrc, "cid:") {
							key := strings.ToLower(strings.Trim(rawSrc[4:], "<>"))
							if uri, ok := cidMap[key]; ok {
								cleanAttrs = append(cleanAttrs, html.Attribute{Key: "src", Val: uri})
							}
						} else if strings.HasPrefix(lowSrc, "http://") || strings.HasPrefix(lowSrc, "https://") || strings.HasPrefix(lowSrc, "//") {
							if blockRemoteImages {
								blockedRemote++
								cleanAttrs = append(cleanAttrs, html.Attribute{Key: "src", Val: blankPlaceholderGIF})
							} else {
								cleanAttrs = append(cleanAttrs, html.Attribute{Key: "src", Val: rawSrc})
							}
						} else if strings.HasPrefix(lowSrc, "data:") {
							if safe, ok := sanitizeDataImageURL(rawSrc); ok {
								cleanAttrs = append(cleanAttrs, html.Attribute{Key: "src", Val: safe})
							}
						}
					case tag == "img" && k == "alt":
						cleanAttrs = append(cleanAttrs, html.Attribute{Key: "alt", Val: a.Val})
					case (tag == "table" || tag == "td" || tag == "th" || tag == "tr" || tag == "body") && k == "background":
						rawBg := strings.TrimSpace(stripControlChars(a.Val))
						lowBg := strings.ToLower(rawBg)
						if strings.HasPrefix(lowBg, "cid:") {
							key := strings.ToLower(strings.Trim(rawBg[4:], "<>"))
							if uri, ok := cidMap[key]; ok {
								cleanAttrs = append(cleanAttrs, html.Attribute{Key: "background", Val: uri})
							}
						} else if strings.HasPrefix(lowBg, "http://") || strings.HasPrefix(lowBg, "https://") || strings.HasPrefix(lowBg, "//") {
							if blockRemoteImages {
								blockedRemote++
							} else {
								cleanAttrs = append(cleanAttrs, html.Attribute{Key: "background", Val: rawBg})
							}
						} else if strings.HasPrefix(lowBg, "data:") {
							if safe, ok := sanitizeDataImageURL(rawBg); ok {
								cleanAttrs = append(cleanAttrs, html.Attribute{Key: "background", Val: safe})
							}
						}
					case allowedGlobalAttrs[k]:
						cleanAttrs = append(cleanAttrs, html.Attribute{Key: k, Val: stripControlChars(a.Val)})
					}
				}
				c.Attr = cleanAttrs
				sanitizeChildren(c)
			}
			c = next
		}
	}

	sanitizeChildren(doc)

	domains := make([]string, 0, len(trackerDomainSet))
	for d := range trackerDomainSet {
		domains = append(domains, d)
	}
	sort.Strings(domains)

	var buf bytes.Buffer
	if err := html.Render(&buf, doc); err != nil {
		return "", blockedTrackers, domains, blockedRemote
	}
	return buf.String(), blockedTrackers, domains, blockedRemote
}
