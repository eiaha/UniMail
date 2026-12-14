package protocols

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/tls"
	"encoding/base64"
	"encoding/hex"
	"fmt"
	"mime"
	"net"
	"net/smtp"
	"strconv"
	"strings"
	"time"

	"unimail-mobilecore/internal/models"
)

type loginAuth struct {
	username, password string
	allowInsecure      bool
}

func (a *loginAuth) Start(server *smtp.ServerInfo) (string, []byte, error) {
	if (server == nil || !server.TLS) && !a.allowInsecure {
		return "", nil, fmt.Errorf("拒绝在未加密连接上发送 SMTP 登录凭据")
	}
	return "LOGIN", []byte{}, nil
}

func (a *loginAuth) Next(fromServer []byte, more bool) ([]byte, error) {
	if !more {
		return nil, nil
	}
	prompt := strings.ToLower(string(fromServer))
	if strings.Contains(prompt, "user") {
		return []byte(a.username), nil
	}
	if strings.Contains(prompt, "pass") {
		return []byte(a.password), nil
	}
	return nil, nil
}

type xoauth2Auth struct {
	email, token  string
	allowInsecure bool
}

func (a *xoauth2Auth) Start(server *smtp.ServerInfo) (string, []byte, error) {
	if (server == nil || !server.TLS) && !a.allowInsecure {
		return "", nil, fmt.Errorf("拒绝在未加密连接上发送 OAuth2 令牌")
	}
	raw := fmt.Sprintf("user=%s\x01auth=Bearer %s\x01\x01", a.email, a.token)
	return "XOAUTH2", []byte(raw), nil
}

func (a *xoauth2Auth) Next(_ []byte, more bool) ([]byte, error) {
	if more {
		return []byte{}, nil
	}
	return nil, nil
}

// ExtractMessageIDHeader reads the Message-ID header line from a generated outgoing MIME message.
func ExtractMessageIDHeader(rawMIME []byte) string {
	for _, line := range strings.Split(string(rawMIME), "\r\n") {
		if line == "" {
			break
		}
		if len(line) > 11 && strings.EqualFold(line[:11], "Message-ID:") {
			return strings.TrimSpace(line[11:])
		}
	}
	return ""
}

func SendSMTPMessage(
	ctx context.Context,
	acc models.MailAccount,
	password string,
	oauthToken string,
	req models.SendEmailRequest,
) ([]byte, error) {
	rawMIME := BuildOutgoingMIME(acc, req)
	addr := net.JoinHostPort(acc.SMTPHost, strconv.Itoa(acc.SMTPPort))
	dialer := &net.Dialer{Timeout: 20 * time.Second}

	var conn net.Conn
	var err error
	if acc.SMTPSecurity == models.SecurityImplicitTLS {
		tlsDialer := &tls.Dialer{
			NetDialer: dialer,
			Config:    &tls.Config{ServerName: acc.SMTPHost, MinVersion: tls.VersionTLS12},
		}
		conn, err = tlsDialer.DialContext(ctx, "tcp", addr)
	} else {
		conn, err = dialer.DialContext(ctx, "tcp", addr)
	}
	if err != nil {
		return rawMIME, fmt.Errorf("连接 SMTP 服务器 %s 失败: %w", addr, err)
	}
	defer conn.Close()

	client, err := smtp.NewClient(conn, acc.SMTPHost)
	if err != nil {
		return rawMIME, fmt.Errorf("初始化 SMTP 失败: %w", err)
	}
	defer client.Quit()

	if acc.SMTPSecurity == models.SecurityStartTLS {
		ok, _ := client.Extension("STARTTLS")
		if !ok {
			return rawMIME, fmt.Errorf("SMTP 服务器不支持 STARTTLS 加密，已中止发送以保护凭据")
		}
		if err := client.StartTLS(&tls.Config{ServerName: acc.SMTPHost, MinVersion: tls.VersionTLS12}); err != nil {
			return rawMIME, fmt.Errorf("SMTP STARTTLS 失败: %w", err)
		}
	}

	allowInsecure := acc.SMTPSecurity == models.SecurityPlain
	if acc.AuthMethod == models.AuthOAuth2 && oauthToken != "" {
		if err := client.Auth(&xoauth2Auth{email: acc.EmailAddress, token: oauthToken, allowInsecure: allowInsecure}); err != nil {
			return rawMIME, fmt.Errorf("SMTP XOAUTH2 认证失败: %w", err)
		}
	} else {
		if err := client.Auth(smtp.PlainAuth("", acc.EmailAddress, password, acc.SMTPHost)); err != nil {
			if err2 := client.Auth(&loginAuth{username: acc.EmailAddress, password: password, allowInsecure: allowInsecure}); err2 != nil {
				return rawMIME, fmt.Errorf("SMTP 登录认证失败: %w", err)
			}
		}
	}

	if err := client.Mail(acc.EmailAddress); err != nil {
		return rawMIME, fmt.Errorf("SMTP MAIL FROM 失败: %w", err)
	}
	allRecipients := make([]models.EmailAddress, 0, len(req.To)+len(req.Cc)+len(req.Bcc))
	allRecipients = append(allRecipients, req.To...)
	allRecipients = append(allRecipients, req.Cc...)
	allRecipients = append(allRecipients, req.Bcc...)
	for _, r := range allRecipients {
		if strings.TrimSpace(r.Address) == "" {
			continue
		}
		if err := client.Rcpt(strings.TrimSpace(r.Address)); err != nil {
			return rawMIME, fmt.Errorf("收件人 %s 被拒收: %w", r.Address, err)
		}
	}

	w, err := client.Data()
	if err != nil {
		return rawMIME, fmt.Errorf("SMTP DATA 失败: %w", err)
	}
	if _, err := w.Write(rawMIME); err != nil {
		return rawMIME, err
	}
	if err := w.Close(); err != nil {
		return rawMIME, fmt.Errorf("SMTP 提交邮件失败: %w", err)
	}
	return rawMIME, nil
}

func BuildOutgoingMIME(acc models.MailAccount, req models.SendEmailRequest) []byte {
	var buf bytes.Buffer
	msgID := fmt.Sprintf("<%s.%d@unimail.local>", randomHex(8), time.Now().UnixNano())
	fromHdr := formatMIMEAddr(models.EmailAddress{Name: acc.DisplayName, Address: acc.EmailAddress})

	buf.WriteString("From: " + fromHdr + "\r\n")
	if len(req.To) > 0 {
		buf.WriteString("To: " + formatMIMEAddrList(req.To) + "\r\n")
	}
	if len(req.Cc) > 0 {
		buf.WriteString("Cc: " + formatMIMEAddrList(req.Cc) + "\r\n")
	}
	buf.WriteString("Subject: " + mime.BEncoding.Encode("utf-8", req.Subject) + "\r\n")
	buf.WriteString("Date: " + time.Now().Format(time.RFC1123Z) + "\r\n")
	buf.WriteString("Message-ID: " + msgID + "\r\n")
	if strings.TrimSpace(req.InReplyTo) != "" {
		buf.WriteString("In-Reply-To: " + strings.TrimSpace(req.InReplyTo) + "\r\n")
	}
	if strings.TrimSpace(req.References) != "" {
		buf.WriteString("References: " + strings.TrimSpace(req.References) + "\r\n")
	}
	buf.WriteString("MIME-Version: 1.0\r\n")
	buf.WriteString("X-Mailer: UniMail/" + models.AppVersion + " (Windows)\r\n")

	var inlineAtts, regularAtts []models.OutgoingAttachment
	for _, a := range req.Attachments {
		raw := a.RawData
		if len(raw) == 0 && a.DataB64 != "" {
			raw, _ = base64.StdEncoding.DecodeString(a.DataB64)
		}
		a.RawData = raw
		if a.IsInline && a.ContentID != "" {
			inlineAtts = append(inlineAtts, a)
		} else {
			regularAtts = append(regularAtts, a)
		}
	}

	altBoundary := "unimail-alt-" + randomHex(8)
	var altBuf bytes.Buffer
	altBuf.WriteString("--" + altBoundary + "\r\n")
	altBuf.WriteString("Content-Type: text/plain; charset=\"utf-8\"\r\n")
	altBuf.WriteString("Content-Transfer-Encoding: base64\r\n\r\n")
	altBuf.WriteString(wrapBase64([]byte(req.TextBody)))
	altBuf.WriteString("\r\n")
	if strings.TrimSpace(req.HTMLBody) != "" {
		altBuf.WriteString("--" + altBoundary + "\r\n")
		altBuf.WriteString("Content-Type: text/html; charset=\"utf-8\"\r\n")
		altBuf.WriteString("Content-Transfer-Encoding: base64\r\n\r\n")
		altBuf.WriteString(wrapBase64([]byte(req.HTMLBody)))
		altBuf.WriteString("\r\n")
	}
	altBuf.WriteString("--" + altBoundary + "--\r\n")

	bodyContentType := fmt.Sprintf("multipart/alternative; boundary=\"%s\"", altBoundary)
	bodyBytes := altBuf.Bytes()

	if len(inlineAtts) > 0 {
		relBoundary := "unimail-rel-" + randomHex(8)
		var relBuf bytes.Buffer
		relBuf.WriteString("--" + relBoundary + "\r\n")
		relBuf.WriteString("Content-Type: " + bodyContentType + "\r\n\r\n")
		relBuf.Write(bodyBytes)
		for _, a := range inlineAtts {
			mt := a.MIMEType
			if mt == "" {
				mt = "application/octet-stream"
			}
			relBuf.WriteString("--" + relBoundary + "\r\n")
			relBuf.WriteString(fmt.Sprintf("Content-Type: %s; name=\"%s\"\r\n", mt, mime.BEncoding.Encode("utf-8", a.Filename)))
			relBuf.WriteString("Content-Transfer-Encoding: base64\r\n")
			relBuf.WriteString(fmt.Sprintf("Content-ID: <%s>\r\n", strings.Trim(a.ContentID, "<>")))
			relBuf.WriteString(fmt.Sprintf("Content-Disposition: inline; filename=\"%s\"\r\n\r\n", mime.BEncoding.Encode("utf-8", a.Filename)))
			relBuf.WriteString(wrapBase64(a.RawData))
			relBuf.WriteString("\r\n")
		}
		relBuf.WriteString("--" + relBoundary + "--\r\n")
		bodyContentType = fmt.Sprintf("multipart/related; boundary=\"%s\"", relBoundary)
		bodyBytes = relBuf.Bytes()
	}

	if len(regularAtts) > 0 {
		mixBoundary := "unimail-mix-" + randomHex(8)
		buf.WriteString(fmt.Sprintf("Content-Type: multipart/mixed; boundary=\"%s\"\r\n\r\n", mixBoundary))
		buf.WriteString("--" + mixBoundary + "\r\n")
		buf.WriteString("Content-Type: " + bodyContentType + "\r\n\r\n")
		buf.Write(bodyBytes)
		for _, a := range regularAtts {
			mt := a.MIMEType
			if mt == "" {
				mt = "application/octet-stream"
			}
			encName := mime.BEncoding.Encode("utf-8", a.Filename)
			buf.WriteString("--" + mixBoundary + "\r\n")
			buf.WriteString(fmt.Sprintf("Content-Type: %s; name=\"%s\"\r\n", mt, encName))
			buf.WriteString("Content-Transfer-Encoding: base64\r\n")
			buf.WriteString(fmt.Sprintf("Content-Disposition: attachment; filename=\"%s\"\r\n\r\n", encName))
			buf.WriteString(wrapBase64(a.RawData))
			buf.WriteString("\r\n")
		}
		buf.WriteString("--" + mixBoundary + "--\r\n")
	} else {
		buf.WriteString("Content-Type: " + bodyContentType + "\r\n\r\n")
		buf.Write(bodyBytes)
	}

	return buf.Bytes()
}

func formatMIMEAddr(a models.EmailAddress) string {
	if strings.TrimSpace(a.Name) == "" {
		return a.Address
	}
	return fmt.Sprintf("%s <%s>", mime.BEncoding.Encode("utf-8", a.Name), a.Address)
}

func formatMIMEAddrList(list []models.EmailAddress) string {
	out := make([]string, 0, len(list))
	for _, a := range list {
		out = append(out, formatMIMEAddr(a))
	}
	return strings.Join(out, ", ")
}

func wrapBase64(data []byte) string {
	enc := base64.StdEncoding.EncodeToString(data)
	var b strings.Builder
	for i := 0; i < len(enc); i += 76 {
		end := i + 76
		if end > len(enc) {
			end = len(enc)
		}
		b.WriteString(enc[i:end])
		b.WriteString("\r\n")
	}
	return b.String()
}

func randomHex(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}
