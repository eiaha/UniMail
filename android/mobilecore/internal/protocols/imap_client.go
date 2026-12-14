package protocols

import (
	"bufio"
	"bytes"
	"context"
	"crypto/tls"
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"net"
	"regexp"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"unimail-mobilecore/internal/models"
)

var ErrIdleUnsupported = errors.New("服务器不支持 IDLE")

type IMAPClient struct {
	conn            net.Conn
	br              *bufio.Reader
	bw              *bufio.Writer
	tagSeq          int
	host            string
	lastUIDValidity uint32
	lastExists      int
	lastUIDNext     uint32
	closeMu         sync.Mutex
	closeOnce       sync.Once
	onClose         func()
}

func (c *IMAPClient) LastExists() int      { return c.lastExists }
func (c *IMAPClient) LastUIDNext() uint32  { return c.lastUIDNext }

// SetOnClose registers a single-fire cleanup callback invoked when Close or ForceClose completes.
func (c *IMAPClient) SetOnClose(fn func()) {
	c.closeMu.Lock()
	c.onClose = fn
	c.closeMu.Unlock()
}

func (c *IMAPClient) LastUIDValidity() uint32 {
	return c.lastUIDValidity
}

type IMAPRawMessage struct {
	UID       uint32
	IsRead    bool
	IsStarred bool
	Size      int
	Raw       []byte
}

func DialIMAP(ctx context.Context, host string, port int, sec models.SecurityMode) (*IMAPClient, error) {
	addr := net.JoinHostPort(host, strconv.Itoa(port))
	dialer := &net.Dialer{Timeout: 18 * time.Second}
	var conn net.Conn
	var err error
	if sec == models.SecurityImplicitTLS {
		tlsDialer := &tls.Dialer{
			NetDialer: dialer,
			Config:    &tls.Config{ServerName: host, MinVersion: tls.VersionTLS12},
		}
		conn, err = tlsDialer.DialContext(ctx, "tcp", addr)
	} else {
		conn, err = dialer.DialContext(ctx, "tcp", addr)
	}
	if err != nil {
		return nil, fmt.Errorf("连接 IMAP 服务器 %s 失败: %w", addr, err)
	}
	c := &IMAPClient{
		conn: conn,
		br:   bufio.NewReaderSize(conn, 64*1024),
		bw:   bufio.NewWriterSize(conn, 16*1024),
		host: host,
	}
	_ = conn.SetDeadline(time.Now().Add(20 * time.Second))
	if _, err := c.readLine(); err != nil {
		_ = conn.Close()
		return nil, fmt.Errorf("读取 IMAP 欢迎语失败: %w", err)
	}
	if sec == models.SecurityStartTLS {
		if _, err := c.cmd("STARTTLS"); err != nil {
			_ = conn.Close()
			return nil, fmt.Errorf("STARTTLS 失败: %w", err)
		}
		tlsConn := tls.Client(conn, &tls.Config{ServerName: host, MinVersion: tls.VersionTLS12})
		if err := tlsConn.HandshakeContext(ctx); err != nil {
			_ = conn.Close()
			return nil, fmt.Errorf("STARTTLS 握手失败: %w", err)
		}
		c.conn = tlsConn
		c.br = bufio.NewReaderSize(tlsConn, 64*1024)
		c.bw = bufio.NewWriterSize(tlsConn, 16*1024)
	}
	_ = c.conn.SetDeadline(time.Time{})
	return c, nil
}

func (c *IMAPClient) runOnClose() {
	c.closeOnce.Do(func() {
		c.closeMu.Lock()
		fn := c.onClose
		c.onClose = nil
		c.closeMu.Unlock()
		if fn != nil {
			fn()
		}
	})
}

func (c *IMAPClient) Close() error {
	defer c.runOnClose()
	if c.conn == nil {
		return nil
	}
	_, _ = c.cmd("LOGOUT")
	return c.conn.Close()
}

// ForceClose immediately tears down the underlying TCP socket without waiting for LOGOUT
// (safe to call from another goroutine to preempt an active IMAP IDLE session).
func (c *IMAPClient) ForceClose() error {
	defer c.runOnClose()
	if c.conn == nil {
		return nil
	}
	return c.conn.Close()
}

func (c *IMAPClient) nextTag() string {
	c.tagSeq++
	return fmt.Sprintf("U%04d", c.tagSeq)
}

func (c *IMAPClient) readLine() (string, error) {
	line, err := c.br.ReadString('\n')
	if err != nil {
		return "", err
	}
	return strings.TrimRight(line, "\r\n"), nil
}

func (c *IMAPClient) writeRaw(s string) error {
	if _, err := c.bw.WriteString(s); err != nil {
		return err
	}
	return c.bw.Flush()
}

var reLiteralEnd = regexp.MustCompile(`\{(\d+)\}$`)

// readResponse reads untagged lines (including literal byte blocks) until the tagged status line arrives.
func (c *IMAPClient) readResponse(tag string) ([]string, [][]byte, error) {
	var lines []string
	var literals [][]byte
	for {
		line, err := c.readLine()
		if err != nil {
			return lines, literals, err
		}
		if strings.HasPrefix(line, tag+" ") {
			rest := strings.TrimSpace(strings.TrimPrefix(line, tag+" "))
			upper := strings.ToUpper(rest)
			if strings.HasPrefix(upper, "OK") {
				return lines, literals, nil
			}
			return lines, literals, fmt.Errorf("IMAP 错误: %s", rest)
		}
		lines = append(lines, line)
		if m := reLiteralEnd.FindStringSubmatch(line); len(m) == 2 {
			size, _ := strconv.Atoi(m[1])
			if size >= 0 && size < 50*1024*1024 {
				buf := make([]byte, size)
				if _, err := io.ReadFull(c.br, buf); err != nil {
					return lines, literals, err
				}
				literals = append(literals, buf)
			} else if size >= 50*1024*1024 {
				// Drain oversized literal cleanly so the IMAP TCP stream never desynchronizes
				if _, err := io.CopyN(io.Discard, c.br, int64(size)); err != nil {
					return lines, literals, err
				}
			}
		}
	}
}

func (c *IMAPClient) cmd(command string) ([]string, error) {
	_ = c.conn.SetDeadline(time.Now().Add(35 * time.Second))
	defer c.conn.SetDeadline(time.Time{})
	tag := c.nextTag()
	if err := c.writeRaw(tag + " " + command + "\r\n"); err != nil {
		return nil, err
	}
	lines, _, err := c.readResponse(tag)
	return lines, err
}

func (c *IMAPClient) SendIMAPID() {
	_, _ = c.cmd(`ID ("name" "UniMail" "version" "` + models.AppVersion + `" "vendor" "UniMail" "support-email" "support@unimail.app")`)
}

func hasNonASCII(s string) bool {
	for i := 0; i < len(s); i++ {
		if s[i] >= 0x80 {
			return true
		}
	}
	return false
}

func (c *IMAPClient) cmdLoginWithLiterals(username, password string) error {
	_ = c.conn.SetDeadline(time.Now().Add(35 * time.Second))
	defer c.conn.SetDeadline(time.Time{})
	tag := c.nextTag()
	userBytes := []byte(stripCRLF(username))
	passBytes := []byte(stripCRLF(password))

	if err := c.writeRaw(fmt.Sprintf("%s LOGIN {%d}\r\n", tag, len(userBytes))); err != nil {
		return err
	}
	cont, err := c.readLine()
	if err != nil {
		return err
	}
	if !strings.HasPrefix(cont, "+") {
		return fmt.Errorf("IMAP LOGIN 握手失败: %s", cont)
	}
	if _, err := c.bw.Write(userBytes); err != nil {
		return err
	}
	if err := c.writeRaw(fmt.Sprintf(" {%d}\r\n", len(passBytes))); err != nil {
		return err
	}
	cont, err = c.readLine()
	if err != nil {
		return err
	}
	if !strings.HasPrefix(cont, "+") {
		return fmt.Errorf("IMAP LOGIN 密码握手失败: %s", cont)
	}
	if _, err := c.bw.Write(passBytes); err != nil {
		return err
	}
	if err := c.writeRaw("\r\n"); err != nil {
		return err
	}
	_, _, err = c.readResponse(tag)
	return err
}

func (c *IMAPClient) Login(username, password string, sendIMAPID bool) error {
	if sendIMAPID {
		c.SendIMAPID()
	}
	var err error
	if hasNonASCII(username) || hasNonASCII(password) {
		err = c.cmdLoginWithLiterals(username, password)
	} else {
		cmd := fmt.Sprintf("LOGIN %s %s", quoteIMAP(username), quoteIMAP(password))
		_, err = c.cmd(cmd)
	}
	if err != nil {
		return err
	}
	if sendIMAPID {
		c.SendIMAPID()
	}
	return nil
}

func (c *IMAPClient) AuthenticateXOAuth2(email, accessToken string) error {
	authStr := fmt.Sprintf("user=%s\x01auth=Bearer %s\x01\x01", email, accessToken)
	b64 := base64.StdEncoding.EncodeToString([]byte(authStr))
	_ = c.conn.SetDeadline(time.Now().Add(25 * time.Second))
	defer c.conn.SetDeadline(time.Time{})
	tag := c.nextTag()
	if err := c.writeRaw(fmt.Sprintf("%s AUTHENTICATE XOAUTH2 %s\r\n", tag, b64)); err != nil {
		return err
	}
	for {
		line, err := c.readLine()
		if err != nil {
			return err
		}
		if strings.HasPrefix(line, "+") {
			// Server sent SASL challenge error payload; send empty line to terminate and get tagged NO
			_ = c.writeRaw("\r\n")
			continue
		}
		if strings.HasPrefix(line, tag+" ") {
			rest := strings.TrimSpace(strings.TrimPrefix(line, tag+" "))
			if strings.HasPrefix(strings.ToUpper(rest), "OK") {
				return nil
			}
			if strings.Contains(strings.ToLower(rest), "user is authenticated but not connected") {
				return fmt.Errorf("Outlook / Microsoft 365 服务器临时拒绝连接（%s），请稍后重试；若持续出现请在账号设置中重新进行 Microsoft OAuth 授权并确认邮箱已启用 IMAP", rest)
			}
			return fmt.Errorf("XOAUTH2 认证失败（请在账号设置中重新授权登录）: %s", rest)
		}
	}
}

var reListLine = regexp.MustCompile(`(?i)^\* LIST \(([^)]*)\) (?:"([^"]*)"|NIL) (?:"((?:\\.|[^"])*)"|(.+))$`)

func unescapeIMAPQuoted(s string) string {
	s = strings.ReplaceAll(s, `\"`, `"`)
	s = strings.ReplaceAll(s, `\\`, `\`)
	return s
}

func (c *IMAPClient) ListFolders(accountID string) ([]models.MailFolder, error) {
	_ = c.conn.SetDeadline(time.Now().Add(35 * time.Second))
	defer c.conn.SetDeadline(time.Time{})
	tag := c.nextTag()
	if err := c.writeRaw(tag + " LIST \"\" \"*\"\r\n"); err != nil {
		return nil, err
	}
	lines, literals, err := c.readResponse(tag)
	if err != nil {
		return nil, err
	}
	out := []models.MailFolder{}
	seen := map[string]bool{}
	hasInbox := false
	litIdx := 0
	for _, line := range lines {
		var literalVal string
		hasLit := false
		if reLiteralEnd.MatchString(line) && litIdx < len(literals) {
			literalVal = string(literals[litIdx])
			litIdx++
			hasLit = true
		}
		m := reListLine.FindStringSubmatch(line)
		if len(m) < 5 {
			continue
		}
		attrs := strings.ToLower(m[1])
		if strings.Contains(attrs, `\noselect`) {
			continue
		}
		var rawName string
		if hasLit {
			rawName = literalVal
		} else if m[3] != "" {
			rawName = unescapeIMAPQuoted(m[3])
		} else {
			rawName = strings.Trim(strings.TrimSpace(m[4]), `"`)
		}
		if rawName == "" || seen[rawName] {
			continue
		}
		seen[rawName] = true
		if strings.EqualFold(rawName, "INBOX") {
			hasInbox = true
		}
		decoded := ModifiedUTF7Decode(rawName)
		role := classifyFolderRole(attrs, decoded)
		disp := localizedFolderDisplay(role, decoded)
		out = append(out, models.MailFolder{
			ID:          accountID + "::" + rawName,
			AccountID:   accountID,
			IMAPName:    rawName,
			DisplayName: disp,
			Role:        role,
		})
	}
	if !hasInbox {
		out = append([]models.MailFolder{{
			ID: accountID + "::INBOX", AccountID: accountID, IMAPName: "INBOX", DisplayName: "收件箱", Role: models.RoleInbox,
		}}, out...)
	}
	return out, nil
}

var (
	reUIDValidity = regexp.MustCompile(`(?i)\[UIDVALIDITY\s+(\d+)\]`)
	reUIDNext     = regexp.MustCompile(`(?i)\[UIDNEXT\s+(\d+)\]`)
	reExists      = regexp.MustCompile(`(?i)^\*\s+(\d+)\s+EXISTS\b`)
)

func parseUIDValidity(lines []string) uint32 {
	for _, l := range lines {
		if m := reUIDValidity.FindStringSubmatch(l); len(m) == 2 {
			if v, err := strconv.ParseUint(m[1], 10, 32); err == nil {
				return uint32(v)
			}
		}
	}
	return 0
}

func parseUIDNext(lines []string) uint32 {
	for _, l := range lines {
		if m := reUIDNext.FindStringSubmatch(l); len(m) == 2 {
			if v, err := strconv.ParseUint(m[1], 10, 32); err == nil {
				return uint32(v)
			}
		}
	}
	return 0
}

func parseExists(lines []string) int {
	for _, l := range lines {
		if m := reExists.FindStringSubmatch(l); len(m) == 2 {
			if v, err := strconv.Atoi(m[1]); err == nil {
				return v
			}
		}
	}
	return 0
}

func (c *IMAPClient) Select(mailbox string) error {
	lines, err := c.cmd("SELECT " + quoteIMAP(mailbox))
	if err != nil && strings.Contains(strings.ToLower(err.Error()), "unsafe login") {
		// NetEase 163/126 RFC 2971 auto-recovery
		c.SendIMAPID()
		lines, err = c.cmd("SELECT " + quoteIMAP(mailbox))
	}
	if err == nil {
		c.lastUIDValidity = parseUIDValidity(lines)
		c.lastUIDNext = parseUIDNext(lines)
		c.lastExists = parseExists(lines)
	}
	return err
}

// Examine opens a mailbox in strict RFC 3501 READ-ONLY mode so background sync, IDLE, and body fetches
// can NEVER flip \Seen or mutate any server flags (even on quirky enterprise IMAP servers).
func (c *IMAPClient) Examine(mailbox string) error {
	lines, err := c.cmd("EXAMINE " + quoteIMAP(mailbox))
	if err != nil && strings.Contains(strings.ToLower(err.Error()), "unsafe login") {
		// NetEase 163/126 RFC 2971 auto-recovery
		c.SendIMAPID()
		lines, err = c.cmd("EXAMINE " + quoteIMAP(mailbox))
	}
	if err == nil {
		c.lastUIDValidity = parseUIDValidity(lines)
		c.lastUIDNext = parseUIDNext(lines)
		c.lastExists = parseExists(lines)
	}
	return err
}

func (c *IMAPClient) CreateMailbox(name string) error {
	_, err := c.cmd("CREATE " + quoteIMAP(ModifiedUTF7Encode(name)))
	return err
}

func (c *IMAPClient) RenameMailbox(oldIMAPName, newDisplayName string) error {
	_, err := c.cmd("RENAME " + quoteIMAP(oldIMAPName) + " " + quoteIMAP(ModifiedUTF7Encode(newDisplayName)))
	return err
}

func (c *IMAPClient) DeleteMailbox(imapName string) error {
	_, err := c.cmd("DELETE " + quoteIMAP(imapName))
	return err
}

func (c *IMAPClient) UIDSearchAll() ([]uint32, error) {
	return c.UIDSearchAfter(0)
}

func (c *IMAPClient) UIDSearchAfter(afterUID uint32) ([]uint32, error) {
	cmd := "UID SEARCH ALL"
	if afterUID > 0 {
		cmd = fmt.Sprintf("UID SEARCH UID %d:*", afterUID+1)
	}
	lines, err := c.cmd(cmd)
	if err != nil {
		return nil, err
	}
	var uids []uint32
	for _, l := range lines {
		if strings.HasPrefix(strings.ToUpper(l), "* SEARCH") {
			fields := strings.Fields(l)[2:]
			for _, f := range fields {
				if v, err := strconv.ParseUint(f, 10, 32); err == nil {
					if uint32(v) > afterUID {
						uids = append(uids, uint32(v))
					}
				}
			}
		}
	}
	sort.Slice(uids, func(i, j int) bool { return uids[i] < uids[j] })
	return uids, nil
}

var (
	reFetchUID   = regexp.MustCompile(`(?i)\bUID\s+(\d+)`)
	reFetchFlags = regexp.MustCompile(`(?i)\bFLAGS\s+\(([^)]*)\)`)
	reFetchSize  = regexp.MustCompile(`(?i)\bRFC822\.SIZE\s+(\d+)`)
)

func countParenDelta(line string) int {
	delta := 0
	inQuote := false
	escaped := false
	for i := 0; i < len(line); i++ {
		ch := line[i]
		if escaped {
			escaped = false
			continue
		}
		if ch == '\\' && inQuote {
			escaped = true
			continue
		}
		if ch == '"' {
			inQuote = !inQuote
			continue
		}
		if !inQuote {
			if ch == '(' {
				delta++
			} else if ch == ')' {
				delta--
			}
		}
	}
	return delta
}

func (c *IMAPClient) UIDSearchHeader(field, value string) ([]uint32, error) {
	lines, err := c.cmd(fmt.Sprintf("UID SEARCH HEADER %s %s", stripCRLF(field), quoteIMAP(value)))
	if err != nil {
		return nil, err
	}
	var uids []uint32
	for _, l := range lines {
		if strings.HasPrefix(strings.ToUpper(l), "* SEARCH") {
			fields := strings.Fields(l)[2:]
			for _, f := range fields {
				if v, err := strconv.ParseUint(f, 10, 32); err == nil {
					uids = append(uids, uint32(v))
				}
			}
		}
	}
	sort.Slice(uids, func(i, j int) bool { return uids[i] < uids[j] })
	return uids, nil
}

// UIDFetchHeaders downloads lightweight RFC 2822 headers + flags + size (~1 KB/mail) so 500+ emails sync in seconds.
func (c *IMAPClient) UIDFetchHeaders(uids []uint32) ([]IMAPRawMessage, error) {
	return c.uidFetchRaw(uids, "BODY.PEEK[HEADER.FIELDS (FROM TO CC SUBJECT DATE MESSAGE-ID IN-REPLY-TO REFERENCES CONTENT-TYPE)]", true)
}

// UIDFetchMessages downloads complete raw RFC 2822 message bodies + attachments.
func (c *IMAPClient) UIDFetchMessages(uids []uint32) ([]IMAPRawMessage, error) {
	return c.uidFetchRaw(uids, "BODY.PEEK[]", false)
}

func (c *IMAPClient) uidFetchRaw(uids []uint32, bodySpec string, allowEmptyBody bool) ([]IMAPRawMessage, error) {
	if len(uids) == 0 {
		return nil, nil
	}
	parts := make([]string, len(uids))
	for i, u := range uids {
		parts[i] = strconv.FormatUint(uint64(u), 10)
	}
	_ = c.conn.SetDeadline(time.Now().Add(120 * time.Second))
	defer c.conn.SetDeadline(time.Time{})

	tag := c.nextTag()
	cmd := fmt.Sprintf("%s UID FETCH %s (UID FLAGS RFC822.SIZE %s)\r\n", tag, strings.Join(parts, ","), bodySpec)
	if err := c.writeRaw(cmd); err != nil {
		return nil, err
	}

	const maxLiteralSize = 50 * 1024 * 1024
	var results []IMAPRawMessage
	for {
		line, err := c.readLine()
		if err != nil {
			return results, err
		}
		if strings.HasPrefix(line, tag+" ") {
			rest := strings.TrimSpace(strings.TrimPrefix(line, tag+" "))
			if strings.HasPrefix(strings.ToUpper(rest), "OK") {
				return results, nil
			}
			return results, fmt.Errorf("UID FETCH 失败: %s", rest)
		}
		if strings.HasPrefix(line, "* ") && strings.Contains(strings.ToUpper(line), "FETCH") {
			var item IMAPRawMessage
			parseMeta := func(s string) {
				if item.UID == 0 {
					if m := reFetchUID.FindStringSubmatch(s); len(m) == 2 {
						v, _ := strconv.ParseUint(m[1], 10, 32)
						item.UID = uint32(v)
					}
				}
				if m := reFetchFlags.FindStringSubmatch(s); len(m) == 2 {
					fl := strings.ToLower(m[1])
					item.IsRead = strings.Contains(fl, `\seen`)
					item.IsStarred = strings.Contains(fl, `\flagged`)
				}
				if item.Size == 0 {
					if m := reFetchSize.FindStringSubmatch(s); len(m) == 2 {
						item.Size, _ = strconv.Atoi(m[1])
					}
				}
			}

			curLine := line
			parenDepth := countParenDelta(curLine)
			parseMeta(curLine)
			sawBodyLiteral := false

			for {
				if m := reLiteralEnd.FindStringSubmatch(curLine); len(m) == 2 {
					sawBodyLiteral = true
					litSize, _ := strconv.Atoi(m[1])
					if litSize > 0 {
						if litSize <= maxLiteralSize {
							buf := make([]byte, litSize)
							if _, err := io.ReadFull(c.br, buf); err != nil {
								return results, err
							}
							if len(buf) > len(item.Raw) {
								item.Raw = buf
							}
							if item.Size == 0 {
								item.Size = len(buf)
							}
						} else {
							// Drain oversized literal cleanly so the IMAP TCP stream never desynchronizes
							if _, err := io.CopyN(io.Discard, c.br, int64(litSize)); err != nil {
								return results, err
							}
						}
					}
				}
				if parenDepth <= 0 {
					break
				}
				nextLine, err := c.readLine()
				if err != nil {
					return results, err
				}
				curLine = nextLine
				parenDepth += countParenDelta(curLine)
				parseMeta(curLine)
			}

			// Ignore unsolicited flag-only FETCH updates with no body literal; allow empty header literals when fetching headers.
			if item.UID > 0 && (len(item.Raw) > 0 || (allowEmptyBody && sawBodyLiteral)) {
				results = append(results, item)
			}
		}
	}
}

type IMAPFlags struct {
	IsRead    bool
	IsStarred bool
}

func formatUIDSet(uids []uint32) string {
	parts := make([]string, len(uids))
	for i, u := range uids {
		parts[i] = strconv.FormatUint(uint64(u), 10)
	}
	return strings.Join(parts, ",")
}

// UIDFetchFlags fetches lightweight \Seen and \Flagged state for a list of UIDs without downloading bodies.
func (c *IMAPClient) UIDFetchFlags(uids []uint32) (map[uint32]IMAPFlags, error) {
	out := make(map[uint32]IMAPFlags, len(uids))
	if len(uids) == 0 {
		return out, nil
	}
	lines, err := c.cmd(fmt.Sprintf("UID FETCH %s (UID FLAGS)", formatUIDSet(uids)))
	if err != nil {
		return out, err
	}
	for _, l := range lines {
		if !strings.HasPrefix(l, "* ") || !strings.Contains(strings.ToUpper(l), "FETCH") {
			continue
		}
		mu := reFetchUID.FindStringSubmatch(l)
		if len(mu) != 2 {
			continue
		}
		v, err := strconv.ParseUint(mu[1], 10, 32)
		if err != nil || v == 0 {
			continue
		}
		var fl IMAPFlags
		if mf := reFetchFlags.FindStringSubmatch(l); len(mf) == 2 {
			low := strings.ToLower(mf[1])
			fl.IsRead = strings.Contains(low, `\seen`)
			fl.IsStarred = strings.Contains(low, `\flagged`)
		}
		out[uint32(v)] = fl
	}
	return out, nil
}

func (c *IMAPClient) UIDStoreFlag(uid uint32, flag string, add bool) error {
	return c.UIDBatchStoreFlag([]uint32{uid}, flag, add)
}

func (c *IMAPClient) UIDBatchStoreFlag(uids []uint32, flag string, add bool) error {
	if len(uids) == 0 {
		return nil
	}
	op := "+FLAGS.SILENT"
	if !add {
		op = "-FLAGS.SILENT"
	}
	_, err := c.cmd(fmt.Sprintf("UID STORE %s %s (%s)", formatUIDSet(uids), op, flag))
	return err
}

func (c *IMAPClient) uidExpungeOrFallback(uidSet string) error {
	if _, err := c.cmd(fmt.Sprintf("UID EXPUNGE %s", uidSet)); err == nil {
		return nil
	}
	_, err := c.cmd("EXPUNGE")
	return err
}

func (c *IMAPClient) UIDMoveOrCopyDelete(uid uint32, destMailbox string) error {
	return c.UIDBatchMoveOrCopyDelete([]uint32{uid}, destMailbox)
}

func (c *IMAPClient) UIDBatchMoveOrCopyDelete(uids []uint32, destMailbox string) error {
	if len(uids) == 0 {
		return nil
	}
	set := formatUIDSet(uids)
	// Prefer RFC 6851 atomic UID MOVE when supported by server
	if _, err := c.cmd(fmt.Sprintf("UID MOVE %s %s", set, quoteIMAP(destMailbox))); err == nil {
		return nil
	}
	if _, err := c.cmd(fmt.Sprintf("UID COPY %s %s", set, quoteIMAP(destMailbox))); err != nil {
		return err
	}
	if _, err := c.cmd(fmt.Sprintf(`UID STORE %s +FLAGS.SILENT (\Deleted)`, set)); err != nil {
		return err
	}
	return c.uidExpungeOrFallback(set)
}

func (c *IMAPClient) UIDDeletePermanent(uids []uint32) error {
	if len(uids) == 0 {
		return nil
	}
	set := formatUIDSet(uids)
	if _, err := c.cmd(fmt.Sprintf(`UID STORE %s +FLAGS.SILENT (\Deleted)`, set)); err != nil {
		return err
	}
	return c.uidExpungeOrFallback(set)
}

func (c *IMAPClient) ExpungeAll() error {
	uids, err := c.UIDSearchAll()
	if err != nil || len(uids) == 0 {
		return err
	}
	return c.UIDDeletePermanent(uids)
}

func (c *IMAPClient) Append(mailbox string, flags string, raw []byte) error {
	_ = c.conn.SetDeadline(time.Now().Add(45 * time.Second))
	defer c.conn.SetDeadline(time.Time{})
	tag := c.nextTag()
	header := fmt.Sprintf("%s APPEND %s (%s) {%d}\r\n", tag, quoteIMAP(mailbox), flags, len(raw))
	if err := c.writeRaw(header); err != nil {
		return err
	}
	cont, err := c.readLine()
	if err != nil {
		return err
	}
	if !strings.HasPrefix(cont, "+") {
		return fmt.Errorf("APPEND 握手失败: %s", cont)
	}
	if _, err := c.bw.Write(raw); err != nil {
		return err
	}
	if err := c.writeRaw("\r\n"); err != nil {
		return err
	}
	_, _, err = c.readResponse(tag)
	return err
}

// WaitIdle enters RFC 2177 IMAP IDLE and returns true when server notifies EXISTS/RECENT/EXPUNGE.
func (c *IMAPClient) WaitIdle(ctx context.Context, timeout time.Duration) (bool, error) {
	tag := c.nextTag()
	_ = c.conn.SetDeadline(time.Now().Add(10 * time.Second))
	if err := c.writeRaw(tag + " IDLE\r\n"); err != nil {
		return false, err
	}
	for {
		cont, err := c.readLine()
		if err != nil {
			return false, err
		}
		if strings.HasPrefix(cont, "+") {
			break
		}
		if strings.HasPrefix(cont, tag+" ") {
			rest := strings.ToUpper(strings.TrimSpace(strings.TrimPrefix(cont, tag+" ")))
			if strings.HasPrefix(rest, "BAD") || strings.HasPrefix(rest, "NO") {
				return false, ErrIdleUnsupported
			}
			return false, fmt.Errorf("IDLE 意外结束: %s", cont)
		}
	}

	doneCh := make(chan struct{})
	go func() {
		select {
		case <-ctx.Done():
			_ = c.conn.SetReadDeadline(time.Now())
		case <-doneCh:
		}
	}()
	defer close(doneCh)

	_ = c.conn.SetReadDeadline(time.Now().Add(timeout))
	notified := false
	for {
		line, err := c.readLine()
		if err != nil {
			break
		}
		upper := strings.ToUpper(line)
		if strings.Contains(upper, " EXISTS") || strings.Contains(upper, " RECENT") || strings.Contains(upper, " EXPUNGE") {
			notified = true
			break
		}
	}
	_ = c.conn.SetDeadline(time.Now().Add(8 * time.Second))
	_ = c.writeRaw("DONE\r\n")
	_, _, _ = c.readResponse(tag)
	_ = c.conn.SetDeadline(time.Time{})
	return notified, nil
}

func stripCRLF(s string) string {
	return strings.Map(func(r rune) rune {
		if r == '\r' || r == '\n' || r == 0 {
			return -1
		}
		return r
	}, s)
}

func quoteIMAP(s string) string {
	cleaned := stripCRLF(s)
	var b bytes.Buffer
	b.WriteByte('"')
	for i := 0; i < len(cleaned); i++ {
		if cleaned[i] == '"' || cleaned[i] == '\\' {
			b.WriteByte('\\')
		}
		b.WriteByte(cleaned[i])
	}
	b.WriteByte('"')
	return b.String()
}

func classifyFolderRole(attrsLower, decodedName string) models.FolderRole {
	// 1. Trust RFC 6154 Special-Use IMAP attributes first (Gmail, Outlook, Exchange, Dovecot, iCloud)
	if strings.Contains(attrsLower, `\inbox`) {
		return models.RoleInbox
	}
	if strings.Contains(attrsLower, `\sent`) {
		return models.RoleSent
	}
	if strings.Contains(attrsLower, `\drafts`) {
		return models.RoleDrafts
	}
	if strings.Contains(attrsLower, `\trash`) {
		return models.RoleTrash
	}
	if strings.Contains(attrsLower, `\junk`) {
		return models.RoleJunk
	}
	if strings.Contains(attrsLower, `\archive`) {
		return models.RoleArchive
	}
	if strings.Contains(attrsLower, `\all`) {
		return models.RoleAllMail
	}

	// 2. Exact match on standard top-level / Gmail / Exchange system folder names
	// (avoids misclassifying custom subfolders like "Projects/Sent Docs" or "Work/Archive 2024")
	n := strings.ToLower(strings.TrimSpace(decodedName))
	if n == "inbox" {
		return models.RoleInbox
	}
	// Strip standard Gmail/INBOX container prefix only for exact well-known system names
	leaf := n
	if strings.HasPrefix(n, "[gmail]/") {
		leaf = strings.TrimPrefix(n, "[gmail]/")
	} else if strings.HasPrefix(n, "[google mail]/") {
		leaf = strings.TrimPrefix(n, "[google mail]/")
	} else if strings.Contains(n, "/") || strings.Contains(n, ".") {
		// Arbitrary nested user subfolders (e.g. "Work/Archive 2024") stay RoleCustom!
		return models.RoleCustom
	}

	switch leaf {
	case "sent", "sent mail", "sent items", "sent messages", "已发送", "发件箱", "送信済み", "送信済みメール":
		return models.RoleSent
	case "drafts", "draft", "草稿", "草稿箱", "下書き":
		return models.RoleDrafts
	case "trash", "deleted", "deleted items", "deleted messages", "bin", "废纸篓", "已删除", "ゴミ箱":
		return models.RoleTrash
	case "junk", "junk email", "junk e-mail", "spam", "垃圾邮件", "迷惑メール":
		return models.RoleJunk
	case "archive", "archives", "归档", "アーカイブ":
		return models.RoleArchive
	case "all mail", "所有邮件", "全部邮件", "すべてのメール":
		return models.RoleAllMail
	}
	return models.RoleCustom
}

func localizedFolderDisplay(role models.FolderRole, decoded string) string {
	switch role {
	case models.RoleInbox:
		return "收件箱"
	case models.RoleSent:
		return "已发送"
	case models.RoleDrafts:
		return "草稿箱"
	case models.RoleTrash:
		return "废纸篓"
	case models.RoleJunk:
		return "垃圾邮件"
	case models.RoleArchive:
		return "归档"
	case models.RoleAllMail:
		return "全部邮件"
	default:
		return decoded
	}
}
