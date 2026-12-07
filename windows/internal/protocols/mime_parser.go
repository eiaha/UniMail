package protocols

import (
	"bytes"
	"encoding/base64"
	"fmt"
	"html"
	"io"
	"mime"
	"mime/multipart"
	"mime/quotedprintable"
	"net/mail"
	"regexp"
	"strings"
	"time"

	"golang.org/x/text/encoding"
	"golang.org/x/text/encoding/charmap"
	"golang.org/x/text/encoding/japanese"
	"golang.org/x/text/encoding/korean"
	"golang.org/x/text/encoding/simplifiedchinese"
	"golang.org/x/text/encoding/traditionalchinese"
	"golang.org/x/text/transform"

	"unimail-windows/internal/models"
)

type ParsedMIME struct {
	Subject         string
	From            models.EmailAddress
	To              []models.EmailAddress
	Cc              []models.EmailAddress
	Date            time.Time
	MessageIDHeader string
	InReplyTo       string
	References      string
	TextBody        string
	HTMLBody        string
	Snippet         string
	Attachments     []models.MailAttachment
}

func charsetDecoder(charset string) encoding.Encoding {
	cs := strings.ToLower(strings.TrimSpace(charset))
	cs = strings.Trim(cs, `"'`)
	switch cs {
	case "", "utf-8", "utf8", "us-ascii", "ascii":
		return nil
	case "gb18030", "gbk", "gb2312", "gb_2312-80", "csgb2312", "x-gbk", "cp936":
		return simplifiedchinese.GB18030
	case "big5", "big5-hkscs", "cp950":
		return traditionalchinese.Big5
	case "shift_jis", "shift-jis", "sjis", "cp932":
		return japanese.ShiftJIS
	case "iso-2022-jp":
		return japanese.ISO2022JP
	case "euc-jp":
		return japanese.EUCJP
	case "euc-kr", "ks_c_5601-1987":
		return korean.EUCKR
	case "iso-8859-1", "latin1", "windows-1252", "cp1252":
		return charmap.Windows1252
	default:
		return nil
	}
}

func DecodeCharset(raw []byte, charset string) string {
	enc := charsetDecoder(charset)
	if enc == nil {
		return string(raw)
	}
	decoded, _, err := transform.Bytes(enc.NewDecoder(), raw)
	if err != nil {
		return string(raw)
	}
	return string(decoded)
}

var wordDecoder = &mime.WordDecoder{
	CharsetReader: func(charset string, input io.Reader) (io.Reader, error) {
		enc := charsetDecoder(charset)
		if enc == nil {
			return input, nil
		}
		return transform.NewReader(input, enc.NewDecoder()), nil
	},
}

func DecodeMIMEHeader(val string) string {
	if val == "" {
		return ""
	}
	dec, err := wordDecoder.DecodeHeader(val)
	if err != nil {
		return val
	}
	return dec
}

func ParseAddressList(raw string) []models.EmailAddress {
	if strings.TrimSpace(raw) == "" {
		return []models.EmailAddress{}
	}
	decoded := DecodeMIMEHeader(raw)
	list, err := mail.ParseAddressList(decoded)
	if err != nil {
		// Fallback loose parser
		parts := strings.Split(decoded, ",")
		out := make([]models.EmailAddress, 0, len(parts))
		for _, p := range parts {
			p = strings.TrimSpace(p)
			if p == "" {
				continue
			}
			if lt := strings.IndexByte(p, '<'); lt >= 0 {
				if gt := strings.IndexByte(p[lt:], '>'); gt > 0 {
					name := strings.Trim(strings.TrimSpace(p[:lt]), `"'`)
					addr := strings.TrimSpace(p[lt+1 : lt+gt])
					out = append(out, models.EmailAddress{Name: name, Address: addr})
					continue
				}
			}
			if strings.Contains(p, "@") {
				out = append(out, models.EmailAddress{Address: strings.Trim(p, "<>\"' ")})
			}
		}
		return out
	}
	out := make([]models.EmailAddress, 0, len(list))
	for _, a := range list {
		out = append(out, models.EmailAddress{Name: DecodeMIMEHeader(a.Name), Address: a.Address})
	}
	return out
}

func ParseRawMessage(messageID string, raw []byte) ParsedMIME {
	res := ParsedMIME{
		Date:        time.Now(),
		To:          []models.EmailAddress{},
		Cc:          []models.EmailAddress{},
		Attachments: []models.MailAttachment{},
	}
	msg, err := mail.ReadMessage(bytes.NewReader(raw))
	if err != nil {
		res.TextBody = string(raw)
		res.Snippet = MakeSnippet(res.TextBody)
		return res
	}

	res.Subject = DecodeMIMEHeader(msg.Header.Get("Subject"))
	if res.Subject == "" {
		res.Subject = "(无主题)"
	}
	froms := ParseAddressList(msg.Header.Get("From"))
	if len(froms) > 0 {
		res.From = froms[0]
	}
	res.To = ParseAddressList(msg.Header.Get("To"))
	res.Cc = ParseAddressList(msg.Header.Get("Cc"))
	res.MessageIDHeader = strings.TrimSpace(msg.Header.Get("Message-ID"))
	res.InReplyTo = strings.TrimSpace(msg.Header.Get("In-Reply-To"))
	res.References = strings.TrimSpace(msg.Header.Get("References"))
	if dt, err := msg.Header.Date(); err == nil {
		res.Date = dt
	}

	ct := msg.Header.Get("Content-Type")
	cte := msg.Header.Get("Content-Transfer-Encoding")
	bodyBytes, _ := io.ReadAll(msg.Body)
	parseMIMEPart(messageID, ct, cte, msg.Header.Get("Content-Disposition"), msg.Header.Get("Content-ID"), bodyBytes, &res, 0)

	if res.TextBody == "" && res.HTMLBody != "" {
		res.TextBody = StripHTML(res.HTMLBody)
	}
	if res.TextBody != "" {
		res.Snippet = MakeSnippet(res.TextBody)
	} else {
		res.Snippet = MakeSnippet(StripHTML(res.HTMLBody))
	}
	return res
}

func parseMIMEPart(messageID, contentType, transferEncoding, disposition, contentID string, body []byte, out *ParsedMIME, depth int) {
	if depth > 10 {
		return
	}
	if strings.TrimSpace(contentType) == "" {
		contentType = "text/plain; charset=utf-8"
	}
	mediaType, params, err := mime.ParseMediaType(contentType)
	if err != nil {
		mediaType = "text/plain"
		params = map[string]string{}
	}
	mediaType = strings.ToLower(mediaType)

	if strings.HasPrefix(mediaType, "multipart/") {
		boundary := params["boundary"]
		if boundary == "" {
			return
		}
		mr := multipart.NewReader(bytes.NewReader(body), boundary)
		for {
			part, err := mr.NextPart()
			if err != nil {
				break
			}
			pBody, _ := io.ReadAll(part)
			parseMIMEPart(
				messageID,
				part.Header.Get("Content-Type"),
				part.Header.Get("Content-Transfer-Encoding"),
				part.Header.Get("Content-Disposition"),
				part.Header.Get("Content-ID"),
				pBody,
				out,
				depth+1,
			)
		}
		return
	}

	decodedBytes := decodeTransferEncoding(body, transferEncoding)

	dispType, dispParams, _ := mime.ParseMediaType(disposition)
	dispType = strings.ToLower(dispType)
	filename := DecodeMIMEHeader(dispParams["filename"])
	if filename == "" {
		filename = DecodeMIMEHeader(params["name"])
	}
	cleanCID := strings.Trim(strings.TrimSpace(contentID), "<>")
	isTextBodyType := mediaType == "text/plain" || mediaType == "text/html"
	isInline := dispType == "inline" || (cleanCID != "" && strings.HasPrefix(mediaType, "image/"))
	var isAttachment bool
	if isTextBodyType {
		// Do NOT treat text/plain or text/html with Content-Disposition: inline (and no filename) as an attachment.
		isAttachment = dispType == "attachment" || filename != ""
		if !isAttachment {
			isInline = false
		}
	} else {
		isAttachment = dispType == "attachment" || filename != "" || isInline
	}

	if isAttachment {
		if filename == "" {
			ext := "bin"
			if slash := strings.IndexByte(mediaType, '/'); slash >= 0 {
				ext = mediaType[slash+1:]
			}
			filename = fmt.Sprintf("attachment-%d.%s", len(out.Attachments)+1, ext)
		}
		out.Attachments = append(out.Attachments, models.MailAttachment{
			ID:        fmt.Sprintf("%s::att-%d", messageID, len(out.Attachments)+1),
			MessageID: messageID,
			Filename:  filename,
			MIMEType:  mediaType,
			Size:      len(decodedBytes),
			ContentID: cleanCID,
			IsInline:  isInline,
			RawData:   decodedBytes,
		})
		return
	}

	text := DecodeCharset(decodedBytes, params["charset"])
	switch mediaType {
	case "text/html":
		if out.HTMLBody == "" {
			out.HTMLBody = text
		} else {
			out.HTMLBody += "\n" + text
		}
	case "text/plain":
		if out.TextBody == "" {
			out.TextBody = text
		} else {
			out.TextBody += "\n" + text
		}
	}
}

func decodeTransferEncoding(raw []byte, enc string) []byte {
	switch strings.ToLower(strings.TrimSpace(enc)) {
	case "base64":
		cleaned := bytes.Map(func(r rune) rune {
			if r == '\r' || r == '\n' || r == ' ' || r == '\t' {
				return -1
			}
			return r
		}, raw)
		if dst, err := base64.StdEncoding.DecodeString(string(cleaned)); err == nil {
			return dst
		}
		if dst, err := base64.RawStdEncoding.DecodeString(strings.TrimRight(string(cleaned), "=")); err == nil {
			return dst
		}
		return raw
	case "quoted-printable":
		dec, err := io.ReadAll(quotedprintable.NewReader(bytes.NewReader(raw)))
		if err == nil {
			return dec
		}
		return raw
	default:
		return raw
	}
}

var (
	styleStripRe  = regexp.MustCompile(`(?is)<style\b[^>]*>.*?</style>`)
	scriptStripRe = regexp.MustCompile(`(?is)<script\b[^>]*>.*?</script>`)
	tagStripRe    = regexp.MustCompile(`(?s)<[^>]+>`)
	spaceStripRe  = regexp.MustCompile(`\s+`)
)

func StripHTML(in string) string {
	if in == "" {
		return ""
	}
	s := styleStripRe.ReplaceAllString(in, " ")
	s = scriptStripRe.ReplaceAllString(s, " ")
	s = strings.NewReplacer("<br>", "\n", "<br/>", "\n", "<br />", "\n", "</p>", "\n", "</div>", "\n", "</tr>", "\n").Replace(s)
	s = tagStripRe.ReplaceAllString(s, " ")
	s = html.UnescapeString(s)
	lines := strings.Split(s, "\n")
	var out []string
	for _, l := range lines {
		t := strings.TrimSpace(spaceStripRe.ReplaceAllString(l, " "))
		if t != "" {
			out = append(out, t)
		}
	}
	return strings.Join(out, "\n")
}

func MakeSnippet(text string) string {
	s := strings.TrimSpace(spaceStripRe.ReplaceAllString(text, " "))
	runes := []rune(s)
	if len(runes) > 180 {
		return string(runes[:180]) + "…"
	}
	return s
}
