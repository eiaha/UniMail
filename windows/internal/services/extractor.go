package services

import (
	"bytes"
	"encoding/base64"
	"fmt"
	"mime"
	"regexp"
	"strings"

	"golang.org/x/net/html"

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
	reAnchorHref  = regexp.MustCompile(`(?is)<a\b[^>]*\bhref\s*=\s*["'](https?://[^"'\s]+)["'][^>]*>([\s\S]*?)</a>`)
	reHTMLTags    = regexp.MustCompile(`<[^>]+>`)
	rePlainURL    = regexp.MustCompile(`https?://[^\s<>"'()]+`)
	reUnsubWord   = regexp.MustCompile(`(?i)(unsubscribe|opt[\s-]?out|manage\s+subscription|email\s+preferences|退订|取消订阅|退訂|停止接收|配信停止|購読解除)`)
	reTrackerURL  = regexp.MustCompile(`(?i)(mailtrack|open\.php|pixel\.|track\.|sendgrid\.net/wf/open|list-manage\.com/track|hubspotlinks|ct\.sendgrid)`)
	reCSSComment  = regexp.MustCompile(`(?s)/\*.*?\*/`)
	reCSSImport   = regexp.MustCompile(`(?i)@import\b[^;]*;?`)
	reCSSDanger   = regexp.MustCompile(`(?i)(expression\s*\([^)]*\)|-moz-binding\s*:[^;"]*|behavior\s*:[^;"]*)`)
	reCSSURL      = regexp.MustCompile(`(?i)url\s*\(([^)]*)\)`)
	reCSSScheme   = regexp.MustCompile(`(?i)(javascript|vbscript)\s*:|data\s*:\s*(text/html|image/svg)`)
	reStyle1pxW   = regexp.MustCompile(`(?i)(?:^|;)\s*width\s*:\s*1px\b`)
	reStyle1pxH   = regexp.MustCompile(`(?i)(?:^|;)\s*height\s*:\s*1px\b`)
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
		// Reject javascript:, vbscript:, file:, etc.
		return "none"
	})
	if reCSSScheme.MatchString(s) {
		s = reCSSScheme.ReplaceAllString(s, "")
	}
	return s
}

func isTrackerImage(n *html.Node) bool {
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
	if w == "1" && h == "1" {
		return true
	}
	if reStyle1pxW.MatchString(st) && reStyle1pxH.MatchString(st) {
		return true
	}
	if src != "" && reTrackerURL.MatchString(src) {
		return true
	}
	return false
}

// ExtractUnsubscribeURL finds a safe http(s) unsubscribe link from HTML anchor tags or plain-text footers.
func ExtractUnsubscribeURL(htmlBody, textBody string) string {
	cleanURL := func(raw string) string {
		u := strings.TrimSpace(strings.ReplaceAll(raw, "&amp;", "&"))
		u = strings.TrimRight(u, ".,;)>]")
		lower := strings.ToLower(u)
		if (!strings.HasPrefix(lower, "https://") && !strings.HasPrefix(lower, "http://")) || len(u) > 1024 {
			return ""
		}
		return u
	}

	if strings.TrimSpace(htmlBody) != "" {
		// Scan anchor tags (prioritize explicit unsubscribe label text, then URL keyword)
		matches := reAnchorHref.FindAllStringSubmatch(htmlBody, 250)
		urlFallback := ""
		for _, m := range matches {
			if len(m) < 3 {
				continue
			}
			href := cleanURL(m[1])
			if href == "" {
				continue
			}
			label := strings.TrimSpace(reHTMLTags.ReplaceAllString(m[2], " "))
			if reUnsubWord.MatchString(label) {
				return href
			}
			if urlFallback == "" && reUnsubWord.MatchString(href) {
				urlFallback = href
			}
		}
		if urlFallback != "" {
			return urlFallback
		}
	}

	if strings.TrimSpace(textBody) != "" {
		for _, line := range strings.Split(textBody, "\n") {
			if !reUnsubWord.MatchString(line) {
				continue
			}
			if u := rePlainURL.FindString(line); u != "" {
				if cleaned := cleanURL(u); cleaned != "" {
					return cleaned
				}
			}
		}
	}
	return ""
}

// PrepareReaderHTML sanitizes email HTML with an allowlist DOM parser, expands safe raster cid: images,
// strips dangerous tags/events/schemes, blocks tracking pixels, and optionally blocks remote images & CSS url(http...).
// Returns (preparedHTML, blockedTrackerCount, blockedRemoteImageCount).
func PrepareReaderHTML(msg models.MailMessage, blockTrackers, blockRemoteImages bool) (string, int, int) {
	htmlStr := msg.HTMLBody
	if strings.TrimSpace(htmlStr) == "" {
		return "", 0, 0
	}

	// Build cid: map strictly restricted to safe raster image MIME types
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
		return "", 0, 0
	}

	blockedTrackers := 0
	blockedRemote := 0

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
					// Unknown/disallowed wrapper tag: sanitize children and promote them up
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

				if tag == "img" && blockTrackers && isTrackerImage(c) {
					blockedTrackers++
					parent.RemoveChild(c)
					c = next
					continue
				}

				if tag == "style" {
					// Keep only safe attributes on <style> and sanitize CSS text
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

				// Sanitize attributes via strict allowlist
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

	var buf bytes.Buffer
	if err := html.Render(&buf, doc); err != nil {
		return "", blockedTrackers, blockedRemote
	}
	return buf.String(), blockedTrackers, blockedRemote
}
