package store

import (
	"database/sql"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"

	_ "modernc.org/sqlite"

	"unimail-windows/internal/models"
)

type MailStore struct {
	mu     sync.RWMutex
	db     *sql.DB
	dbPath string
}

func Open(dataDir string) (*MailStore, error) {
	if err := os.MkdirAll(dataDir, 0o700); err != nil {
		return nil, err
	}
	dbPath := filepath.Join(dataDir, "unimail.db")
	db, err := sql.Open("sqlite", dbPath+"?_pragma=journal_mode(WAL)&_pragma=synchronous(NORMAL)&_pragma=busy_timeout(5000)&_pragma=foreign_keys(ON)&_pragma=temp_store(MEMORY)&_pragma=cache_size(-32000)&_pragma=mmap_size(67108864)")
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(1)
	s := &MailStore{db: db, dbPath: dbPath}
	if err := s.migrate(); err != nil {
		_ = db.Close()
		return nil, err
	}
	return s, nil
}

func (s *MailStore) CheckpointWAL() error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.db != nil {
		_, err := s.db.Exec(`PRAGMA wal_checkpoint(TRUNCATE)`)
		return err
	}
	return nil
}

// CheckpointWALIfNeeded performs lightweight post-sync WAL maintenance:
// PASSIVE normally, or TRUNCATE when `-wal` grows beyond truncateThresholdBytes.
func (s *MailStore) CheckpointWALIfNeeded(truncateThresholdBytes int64) {
	if truncateThresholdBytes <= 0 {
		truncateThresholdBytes = 1 << 20
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.db == nil {
		return
	}
	walSize := int64(0)
	if info, err := os.Stat(s.dbPath + "-wal"); err == nil {
		walSize = info.Size()
	}
	if walSize >= truncateThresholdBytes {
		_, _ = s.db.Exec(`PRAGMA wal_checkpoint(TRUNCATE)`)
	} else {
		_, _ = s.db.Exec(`PRAGMA wal_checkpoint(PASSIVE)`)
	}
}

// CompactDatabase merges WAL and runs SQLite VACUUM to reclaim freed disk space.
func (s *MailStore) CompactDatabase() (beforeBytes int64, afterBytes int64, err error) {
	totalBytes := func() int64 {
		var sum int64
		for _, p := range []string{s.dbPath, s.dbPath + "-wal", s.dbPath + "-shm"} {
			if info, stErr := os.Stat(p); stErr == nil {
				sum += info.Size()
			}
		}
		return sum
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.db == nil {
		return 0, 0, fmt.Errorf("数据库未打开")
	}
	beforeBytes = totalBytes()
	if _, err = s.db.Exec(`PRAGMA wal_checkpoint(TRUNCATE)`); err != nil {
		return beforeBytes, beforeBytes, err
	}
	if _, err = s.db.Exec(`VACUUM`); err != nil {
		return beforeBytes, beforeBytes, err
	}
	_, _ = s.db.Exec(`PRAGMA wal_checkpoint(TRUNCATE)`)
	afterBytes = totalBytes()
	return beforeBytes, afterBytes, nil
}

func (s *MailStore) Close() error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.db != nil {
		_, _ = s.db.Exec(`PRAGMA wal_checkpoint(TRUNCATE)`)
		err := s.db.Close()
		s.db = nil
		return err
	}
	return nil
}

func (s *MailStore) DBPath() string { return s.dbPath }

func (s *MailStore) migrate() error {
	schema := `
	CREATE TABLE IF NOT EXISTS accounts (
		id TEXT PRIMARY KEY,
		display_name TEXT NOT NULL,
		email_address TEXT NOT NULL,
		provider_id TEXT NOT NULL,
		imap_host TEXT NOT NULL,
		imap_port INTEGER NOT NULL,
		imap_security TEXT NOT NULL,
		smtp_host TEXT NOT NULL,
		smtp_port INTEGER NOT NULL,
		smtp_security TEXT NOT NULL,
		auth_method TEXT NOT NULL DEFAULT 'password',
		oauth_provider TEXT NOT NULL DEFAULT '',
		oauth_client_id TEXT NOT NULL DEFAULT '',
		requires_imap_id INTEGER NOT NULL DEFAULT 0,
		signature TEXT NOT NULL DEFAULT '',
		color TEXT NOT NULL DEFAULT 'blue',
		is_enabled INTEGER NOT NULL DEFAULT 1,
		is_demo INTEGER NOT NULL DEFAULT 0,
		last_sync_date TEXT DEFAULT '',
		last_error TEXT DEFAULT ''
	);

	CREATE TABLE IF NOT EXISTS folders (
		id TEXT PRIMARY KEY,
		account_id TEXT NOT NULL,
		imap_name TEXT NOT NULL,
		display_name TEXT NOT NULL,
		role TEXT NOT NULL,
		unread_count INTEGER NOT NULL DEFAULT 0,
		total_count INTEGER NOT NULL DEFAULT 0,
		uid_validity INTEGER NOT NULL DEFAULT 0,
		FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
	);

	CREATE TABLE IF NOT EXISTS messages (
		id TEXT PRIMARY KEY,
		account_id TEXT NOT NULL,
		folder_id TEXT NOT NULL,
		folder_role TEXT NOT NULL,
		uid INTEGER NOT NULL,
		message_id_header TEXT DEFAULT '',
		in_reply_to TEXT DEFAULT '',
		references_header TEXT DEFAULT '',
		subject TEXT NOT NULL DEFAULT '',
		from_name TEXT DEFAULT '',
		from_address TEXT NOT NULL DEFAULT '',
		to_json TEXT NOT NULL DEFAULT '[]',
		cc_json TEXT NOT NULL DEFAULT '[]',
		bcc_json TEXT NOT NULL DEFAULT '[]',
		date_unix INTEGER NOT NULL,
		snippet TEXT NOT NULL DEFAULT '',
		text_body TEXT DEFAULT '',
		html_body TEXT DEFAULT '',
		is_read INTEGER NOT NULL DEFAULT 0,
		is_starred INTEGER NOT NULL DEFAULT 0,
		has_attachments INTEGER NOT NULL DEFAULT 0,
		is_body_loaded INTEGER NOT NULL DEFAULT 0,
		size INTEGER NOT NULL DEFAULT 0,
		label TEXT DEFAULT '',
		note TEXT DEFAULT '',
		snooze_until INTEGER DEFAULT 0,
		FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
	);

	CREATE INDEX IF NOT EXISTS idx_messages_account_folder ON messages(account_id, folder_id);
	CREATE INDEX IF NOT EXISTS idx_messages_date ON messages(date_unix DESC);
	CREATE INDEX IF NOT EXISTS idx_messages_role ON messages(folder_role);
	CREATE INDEX IF NOT EXISTS idx_messages_folder_read ON messages(folder_id, is_read);
	CREATE INDEX IF NOT EXISTS idx_messages_folder_date ON messages(folder_id, date_unix DESC);
	CREATE INDEX IF NOT EXISTS idx_messages_role_date ON messages(folder_role, date_unix DESC);
	CREATE INDEX IF NOT EXISTS idx_messages_from_addr ON messages(from_address COLLATE NOCASE);

	CREATE TABLE IF NOT EXISTS attachments (
		id TEXT PRIMARY KEY,
		message_id TEXT NOT NULL,
		filename TEXT NOT NULL,
		mime_type TEXT NOT NULL,
		size INTEGER NOT NULL DEFAULT 0,
		content_id TEXT DEFAULT '',
		is_inline INTEGER NOT NULL DEFAULT 0,
		data BLOB,
		FOREIGN KEY (message_id) REFERENCES messages(id) ON DELETE CASCADE
	);
	CREATE INDEX IF NOT EXISTS idx_attachments_message_id ON attachments(message_id);
	CREATE INDEX IF NOT EXISTS idx_attachments_inline ON attachments(is_inline, message_id);

	CREATE TABLE IF NOT EXISTS rules (
		id TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		is_enabled INTEGER NOT NULL DEFAULT 1,
		account_id TEXT DEFAULT '',
		match_field TEXT NOT NULL,
		match_keyword TEXT NOT NULL,
		action TEXT NOT NULL,
		target_folder_id TEXT DEFAULT '',
		created_at INTEGER NOT NULL
	);

	CREATE TABLE IF NOT EXISTS templates (
		id TEXT PRIMARY KEY,
		name TEXT NOT NULL,
		category TEXT NOT NULL,
		subject TEXT NOT NULL,
		body TEXT NOT NULL,
		is_built_in INTEGER NOT NULL DEFAULT 0,
		created_at INTEGER NOT NULL,
		updated_at INTEGER NOT NULL
	);

	CREATE TABLE IF NOT EXISTS vip_contacts (
		address TEXT PRIMARY KEY
	);

	CREATE TABLE IF NOT EXISTS kv_settings (
		key TEXT PRIMARY KEY,
		value TEXT NOT NULL
	);
	`
	if _, err := s.db.Exec(schema); err != nil {
		return err
	}
	// Idempotent schema evolution for existing v3.x databases
	_, _ = s.db.Exec(`ALTER TABLE folders ADD COLUMN uid_validity INTEGER NOT NULL DEFAULT 0`)
	return nil
}

func (s *MailStore) BackupTo(destPath string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, _ = s.db.Exec(`PRAGMA wal_checkpoint(TRUNCATE)`)
	escaped := strings.ReplaceAll(destPath, "'", "''")
	_, err := s.db.Exec(fmt.Sprintf("VACUUM INTO '%s'", escaped))
	return err
}

func (s *MailStore) UpdateAccountSyncStatus(accountID string, syncDate *time.Time, lastErr string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if syncDate != nil {
		_, err := s.db.Exec(`UPDATE accounts SET last_sync_date = ?, last_error = ? WHERE id = ?`, syncDate.UTC().Format(time.RFC3339), lastErr, accountID)
		return err
	}
	_, err := s.db.Exec(`UPDATE accounts SET last_error = ? WHERE id = ?`, lastErr, accountID)
	return err
}

// --- Accounts ---

func (s *MailStore) UpsertAccount(acc models.MailAccount) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	syncStr := ""
	if acc.LastSyncDate != nil {
		syncStr = acc.LastSyncDate.UTC().Format(time.RFC3339)
	}
	_, err := s.db.Exec(`
		INSERT INTO accounts (
			id, display_name, email_address, provider_id,
			imap_host, imap_port, imap_security,
			smtp_host, smtp_port, smtp_security,
			auth_method, oauth_provider, oauth_client_id,
			requires_imap_id, signature, color, is_enabled, is_demo, last_sync_date, last_error
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(id) DO UPDATE SET
			display_name=excluded.display_name,
			email_address=excluded.email_address,
			provider_id=excluded.provider_id,
			imap_host=excluded.imap_host,
			imap_port=excluded.imap_port,
			imap_security=excluded.imap_security,
			smtp_host=excluded.smtp_host,
			smtp_port=excluded.smtp_port,
			smtp_security=excluded.smtp_security,
			auth_method=excluded.auth_method,
			oauth_provider=excluded.oauth_provider,
			oauth_client_id=excluded.oauth_client_id,
			requires_imap_id=excluded.requires_imap_id,
			signature=excluded.signature,
			color=excluded.color,
			is_enabled=excluded.is_enabled,
			is_demo=excluded.is_demo,
			last_sync_date=excluded.last_sync_date,
			last_error=excluded.last_error
	`, acc.ID, acc.DisplayName, acc.EmailAddress, acc.ProviderID,
		acc.IMAPHost, acc.IMAPPort, string(acc.IMAPSecurity),
		acc.SMTPHost, acc.SMTPPort, string(acc.SMTPSecurity),
		string(acc.AuthMethod), acc.OAuthProvider, acc.OAuthClientID,
		boolToInt(acc.RequiresIMAPID), acc.Signature, string(acc.Color),
		boolToInt(acc.IsEnabled), boolToInt(acc.IsDemo), syncStr, acc.LastError)
	return err
}

func (s *MailStore) FetchAccounts() ([]models.MailAccount, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	rows, err := s.db.Query(`
		SELECT id, display_name, email_address, provider_id,
			imap_host, imap_port, imap_security,
			smtp_host, smtp_port, smtp_security,
			auth_method, oauth_provider, oauth_client_id,
			requires_imap_id, signature, color, is_enabled, is_demo, last_sync_date, last_error
		FROM accounts ORDER BY is_demo ASC, display_name ASC
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []models.MailAccount{}
	for rows.Next() {
		var a models.MailAccount
		var imapSec, smtpSec, authM, col, syncStr string
		var reqID, enabled, demo int
		if err := rows.Scan(
			&a.ID, &a.DisplayName, &a.EmailAddress, &a.ProviderID,
			&a.IMAPHost, &a.IMAPPort, &imapSec,
			&a.SMTPHost, &a.SMTPPort, &smtpSec,
			&authM, &a.OAuthProvider, &a.OAuthClientID,
			&reqID, &a.Signature, &col, &enabled, &demo, &syncStr, &a.LastError,
		); err != nil {
			return nil, err
		}
		a.IMAPSecurity = models.SecurityMode(imapSec)
		a.SMTPSecurity = models.SecurityMode(smtpSec)
		a.AuthMethod = models.AuthMethod(authM)
		if a.AuthMethod == "" {
			a.AuthMethod = models.AuthPassword
		}
		a.Color = models.AccountColor(col)
		a.RequiresIMAPID = reqID != 0
		a.IsEnabled = enabled != 0
		a.IsDemo = demo != 0
		if syncStr != "" {
			if t, err := time.Parse(time.RFC3339, syncStr); err == nil {
				a.LastSyncDate = &t
			}
		}
		out = append(out, a)
	}
	return out, nil
}

func (s *MailStore) DeleteAccount(accountID string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.Exec(`DELETE FROM accounts WHERE id = ?`, accountID)
	return err
}

func (s *MailStore) DeleteDemoAccounts() error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.Exec(`DELETE FROM accounts WHERE is_demo = 1`)
	return err
}

// --- Folders ---

func (s *MailStore) UpsertFolders(folders []models.MailFolder) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	stmt, err := tx.Prepare(`
		INSERT INTO folders (id, account_id, imap_name, display_name, role, unread_count, total_count)
		VALUES (?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(id) DO UPDATE SET
			display_name=excluded.display_name,
			role=excluded.role,
			unread_count=excluded.unread_count,
			total_count=excluded.total_count
	`)
	if err != nil {
		_ = tx.Rollback()
		return err
	}
	defer stmt.Close()
	for _, f := range folders {
		if _, err := stmt.Exec(f.ID, f.AccountID, f.IMAPName, f.DisplayName, string(f.Role), f.UnreadCount, f.TotalCount); err != nil {
			_ = tx.Rollback()
			return err
		}
	}
	return tx.Commit()
}

func (s *MailStore) FetchFolders() ([]models.MailFolder, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	rows, err := s.db.Query(`
		SELECT f.id, f.account_id, f.imap_name, f.display_name, f.role,
			COALESCE(c.unread_cnt, 0) AS unread_cnt,
			COALESCE(c.total_cnt, 0) AS total_cnt
		FROM folders f
		LEFT JOIN (
			SELECT folder_id,
				SUM(CASE WHEN is_read = 0 THEN 1 ELSE 0 END) AS unread_cnt,
				COUNT(*) AS total_cnt
			FROM messages
			GROUP BY folder_id
		) c ON c.folder_id = f.id
		ORDER BY CASE f.role
			WHEN 'inbox' THEN 1
			WHEN 'sent' THEN 2
			WHEN 'drafts' THEN 3
			WHEN 'archive' THEN 4
			WHEN 'junk' THEN 5
			WHEN 'trash' THEN 6
			ELSE 7
		END, f.display_name ASC
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []models.MailFolder{}
	for rows.Next() {
		var f models.MailFolder
		var role string
		if err := rows.Scan(&f.ID, &f.AccountID, &f.IMAPName, &f.DisplayName, &role, &f.UnreadCount, &f.TotalCount); err != nil {
			return nil, err
		}
		f.Role = models.FolderRole(role)
		out = append(out, f)
	}
	return out, nil
}

func (s *MailStore) GetFolderUIDValidity(folderID string) uint32 {
	s.mu.RLock()
	defer s.mu.RUnlock()
	var uv uint32
	_ = s.db.QueryRow(`SELECT COALESCE(uid_validity, 0) FROM folders WHERE id = ?`, folderID).Scan(&uv)
	return uv
}

func (s *MailStore) SetFolderUIDValidity(folderID string, uidValidity uint32) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.Exec(`UPDATE folders SET uid_validity = ? WHERE id = ?`, uidValidity, folderID)
	return err
}

// ResetFolderForUIDValidityChange purges stale UID-backed messages when the IMAP server changes a folder's UIDVALIDITY.
func (s *MailStore) ResetFolderForUIDValidityChange(folderID string, newUIDValidity uint32) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	if _, err := tx.Exec(`
		DELETE FROM messages
		WHERE folder_id = ? AND uid > 0 AND id NOT LIKE '%::local-%' AND id NOT LIKE '%::draft-%'
	`, folderID); err != nil {
		_ = tx.Rollback()
		return err
	}
	if _, err := tx.Exec(`UPDATE folders SET uid_validity = ? WHERE id = ?`, newUIDValidity, folderID); err != nil {
		_ = tx.Rollback()
		return err
	}
	return tx.Commit()
}

// --- Messages ---

func (s *MailStore) UpsertMessages(messages []models.MailMessage) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	stmt, err := tx.Prepare(`
		INSERT INTO messages (
			id, account_id, folder_id, folder_role, uid,
			message_id_header, in_reply_to, references_header,
			subject, from_name, from_address, to_json, cc_json, bcc_json,
			date_unix, snippet, text_body, html_body,
			is_read, is_starred, has_attachments, is_body_loaded, size,
			label, note, snooze_until
		) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(id) DO UPDATE SET
			folder_id=excluded.folder_id,
			folder_role=excluded.folder_role,
			uid=CASE WHEN excluded.uid > 0 THEN excluded.uid ELSE messages.uid END,
			to_json=excluded.to_json,
			cc_json=excluded.cc_json,
			bcc_json=excluded.bcc_json,
			date_unix=excluded.date_unix,
			subject=excluded.subject,
			snippet=CASE WHEN excluded.snippet != '' THEN excluded.snippet ELSE messages.snippet END,
			text_body=CASE WHEN excluded.is_body_loaded = 1 THEN excluded.text_body ELSE messages.text_body END,
			html_body=CASE WHEN excluded.is_body_loaded = 1 THEN excluded.html_body ELSE messages.html_body END,
			is_read=excluded.is_read,
			is_starred=excluded.is_starred,
			has_attachments=MAX(messages.has_attachments, excluded.has_attachments),
			is_body_loaded=MAX(messages.is_body_loaded, excluded.is_body_loaded),
			size=MAX(messages.size, excluded.size),
			label=CASE WHEN excluded.label != '' THEN excluded.label ELSE messages.label END,
			note=CASE WHEN excluded.note != '' THEN excluded.note ELSE messages.note END,
			snooze_until=CASE WHEN excluded.snooze_until != 0 THEN excluded.snooze_until ELSE messages.snooze_until END
	`)
	if err != nil {
		_ = tx.Rollback()
		return err
	}
	defer stmt.Close()

	attStmt, err := tx.Prepare(`
		INSERT INTO attachments (id, message_id, filename, mime_type, size, content_id, is_inline, data)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(id) DO UPDATE SET
			data=COALESCE(excluded.data, attachments.data),
			size=MAX(attachments.size, excluded.size)
	`)
	if err != nil {
		_ = tx.Rollback()
		return err
	}
	defer attStmt.Close()

	for _, m := range messages {
		// Reconcile any local uid=0 placeholder (moved or locally sent) matching (folder_id, message_id_header)
		if m.UID > 0 && strings.TrimSpace(m.MessageIDHeader) != "" {
			var phID, phLabel, phNote string
			var phSnooze int64
			errPh := tx.QueryRow(`
				SELECT id, label, note, snooze_until
				FROM messages
				WHERE folder_id = ? AND uid = 0 AND message_id_header = ? AND id != ?
				LIMIT 1
			`, m.FolderID, m.MessageIDHeader, m.ID).Scan(&phID, &phLabel, &phNote, &phSnooze)
			if errPh == nil && phID != "" {
				if m.Label == "" && phLabel != "" {
					m.Label = phLabel
				}
				if m.Note == "" && phNote != "" {
					m.Note = phNote
				}
				if m.SnoozeUntil == nil && phSnooze > 0 {
					t := time.Unix(phSnooze, 0)
					m.SnoozeUntil = &t
				}
				_, _ = tx.Exec(`DELETE FROM messages WHERE id = ?`, phID)
			}
		}

		toJSON, _ := json.Marshal(nonNilAddrs(m.To))
		ccJSON, _ := json.Marshal(nonNilAddrs(m.Cc))
		bccJSON, _ := json.Marshal(nonNilAddrs(m.Bcc))
		var snooze int64
		if m.SnoozeUntil != nil {
			snooze = m.SnoozeUntil.Unix()
		}
		if _, err := stmt.Exec(
			m.ID, m.AccountID, m.FolderID, string(m.FolderRole), m.UID,
			m.MessageIDHeader, m.InReplyTo, m.References,
			m.Subject, m.From.Name, m.From.Address, string(toJSON), string(ccJSON), string(bccJSON),
			m.Date.Unix(), m.Snippet, m.TextBody, m.HTMLBody,
			boolToInt(m.IsRead), boolToInt(m.IsStarred), boolToInt(m.HasAttachments || len(m.Attachments) > 0),
			boolToInt(m.IsBodyLoaded), m.Size, m.Label, m.Note, snooze,
		); err != nil {
			_ = tx.Rollback()
			return err
		}
		for _, att := range m.Attachments {
			raw := att.RawData
			if len(raw) == 0 && att.DataB64 != "" {
				raw, _ = base64.StdEncoding.DecodeString(att.DataB64)
			}
			attID := att.ID
			if attID == "" {
				attID = fmt.Sprintf("%s::%s", m.ID, att.Filename)
			}
			if _, err := attStmt.Exec(attID, m.ID, att.Filename, att.MIMEType, max(att.Size, len(raw)), att.ContentID, boolToInt(att.IsInline), raw); err != nil {
				_ = tx.Rollback()
				return err
			}
		}
	}
	return tx.Commit()
}

type MessageQuery struct {
	AccountID      string
	FolderID       string
	FolderRole     models.FolderRole
	UnreadOnly     bool
	StarredOnly    bool
	HasAttachOnly  bool
	TodoOnly       bool
	SearchText     string
	Limit          int
	IncludeBodies  bool
}

func (s *MailStore) QueryMessages(q MessageQuery) ([]models.MailMessage, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()

	var where []string
	var args []any

	if q.AccountID != "" {
		where = append(where, "account_id = ?")
		args = append(args, q.AccountID)
	}
	if q.FolderID != "" {
		where = append(where, "folder_id = ?")
		args = append(args, q.FolderID)
	} else if q.FolderRole != "" {
		where = append(where, "folder_role = ?")
		args = append(args, string(q.FolderRole))
	} else if !q.TodoOnly && !q.StarredOnly && q.SearchText == "" {
		where = append(where, "folder_role NOT IN ('trash', 'junk')")
	}
	if q.UnreadOnly {
		where = append(where, "is_read = 0 AND folder_role NOT IN ('trash', 'junk', 'sent', 'drafts')")
	}
	if q.StarredOnly {
		where = append(where, "is_starred = 1 AND folder_role != 'trash'")
	}
	if q.HasAttachOnly {
		where = append(where, "has_attachments = 1")
	}
	if q.TodoOnly {
		where = append(where, "(snooze_until > 0 OR label != '' OR note != '') AND folder_role != 'trash'")
	}
	if strings.TrimSpace(q.SearchText) != "" {
		tokens := strings.Fields(strings.TrimSpace(q.SearchText))
		for _, tok := range tokens {
			low := strings.ToLower(tok)
			switch {
			case low == "is:unread":
				where = append(where, "is_read = 0")
			case low == "is:read":
				where = append(where, "is_read = 1")
			case low == "is:starred" || low == "is:flagged":
				where = append(where, "is_starred = 1")
			case low == "has:attachment" || low == "has:attachments":
				where = append(where, "has_attachments = 1")
			case strings.HasPrefix(low, "from:") && len(tok) > 5:
				like := "%" + tok[5:] + "%"
				where = append(where, "(from_name LIKE ? OR from_address LIKE ?)")
				args = append(args, like, like)
			case strings.HasPrefix(low, "to:") && len(tok) > 3:
				like := "%" + tok[3:] + "%"
				where = append(where, "(to_json LIKE ? OR cc_json LIKE ?)")
				args = append(args, like, like)
			case strings.HasPrefix(low, "subject:") && len(tok) > 8:
				like := "%" + tok[8:] + "%"
				where = append(where, "subject LIKE ?")
				args = append(args, like)
			case strings.HasPrefix(low, "label:") && len(tok) > 6:
				like := "%" + tok[6:] + "%"
				where = append(where, "label LIKE ?")
				args = append(args, like)
			default:
				like := "%" + tok + "%"
				where = append(where, "(subject LIKE ? OR from_name LIKE ? OR from_address LIKE ? OR snippet LIKE ? OR text_body LIKE ? OR label LIKE ? OR note LIKE ?)")
				args = append(args, like, like, like, like, like, like, like)
			}
		}
	}

	limit := q.Limit
	if limit <= 0 {
		limit = 300
	}

	cols := `id, account_id, folder_id, folder_role, uid,
		message_id_header, in_reply_to, references_header,
		subject, from_name, from_address, to_json, cc_json, bcc_json,
		date_unix, snippet, is_read, is_starred, has_attachments, is_body_loaded, size, label, note, snooze_until`
	if q.IncludeBodies {
		cols += `, text_body, html_body`
	}

	sqlStr := "SELECT " + cols + " FROM messages"
	if len(where) > 0 {
		sqlStr += " WHERE " + strings.Join(where, " AND ")
	}
	sqlStr += " ORDER BY date_unix DESC LIMIT ?"
	args = append(args, limit)

	rows, err := s.db.Query(sqlStr, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := []models.MailMessage{}
	for rows.Next() {
		m, err := scanMessageRow(rows, q.IncludeBodies)
		if err != nil {
			return nil, err
		}
		out = append(out, m)
	}
	return out, nil
}

func (s *MailStore) FetchMessageDetail(messageID string) (*models.MailMessage, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	rows, err := s.db.Query(`
		SELECT id, account_id, folder_id, folder_role, uid,
			message_id_header, in_reply_to, references_header,
			subject, from_name, from_address, to_json, cc_json, bcc_json,
			date_unix, snippet, is_read, is_starred, has_attachments, is_body_loaded, size, label, note, snooze_until,
			text_body, html_body
		FROM messages WHERE id = ?
	`, messageID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	if !rows.Next() {
		return nil, nil
	}
	msg, err := scanMessageRow(rows, true)
	if err != nil {
		return nil, err
	}
	rows.Close()

	attRows, err := s.db.Query(`
		SELECT id, message_id, filename, mime_type, size, content_id, is_inline, data
		FROM attachments WHERE message_id = ?
	`, messageID)
	if err == nil {
		defer attRows.Close()
		for attRows.Next() {
			var a models.MailAttachment
			var isInline int
			var raw []byte
			if scanErr := attRows.Scan(&a.ID, &a.MessageID, &a.Filename, &a.MIMEType, &a.Size, &a.ContentID, &isInline, &raw); scanErr == nil {
				a.IsInline = isInline != 0
				a.RawData = raw
				if len(raw) > 0 && a.IsInline {
					a.DataB64 = base64.StdEncoding.EncodeToString(raw)
				}
				msg.Attachments = append(msg.Attachments, a)
			}
		}
	}
	return &msg, nil
}

func (s *MailStore) FetchAttachmentBytes(attachmentID string) (*models.MailAttachment, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	row := s.db.QueryRow(`SELECT id, message_id, filename, mime_type, size, content_id, is_inline, data FROM attachments WHERE id = ?`, attachmentID)
	var a models.MailAttachment
	var isInline int
	var raw []byte
	if err := row.Scan(&a.ID, &a.MessageID, &a.Filename, &a.MIMEType, &a.Size, &a.ContentID, &isInline, &raw); err != nil {
		return nil, err
	}
	a.IsInline = isInline != 0
	a.RawData = raw
	a.DataB64 = base64.StdEncoding.EncodeToString(raw)
	return &a, nil
}

func (s *MailStore) UpdateMessageRead(id string, isRead bool) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.Exec(`UPDATE messages SET is_read = ? WHERE id = ?`, boolToInt(isRead), id)
	return err
}

func (s *MailStore) UpdateMessageStarred(id string, isStarred bool) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.Exec(`UPDATE messages SET is_starred = ? WHERE id = ?`, boolToInt(isStarred), id)
	return err
}

func (s *MailStore) MoveMessageFolder(id, folderID string, role models.FolderRole) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.Exec(`UPDATE messages SET folder_id = ?, folder_role = ?, uid = 0 WHERE id = ?`, folderID, string(role), id)
	return err
}

func (s *MailStore) UpdateMessageMeta(id string, label, note *string, snoozeUnix *int64) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if label != nil {
		if _, err := s.db.Exec(`UPDATE messages SET label = ? WHERE id = ?`, *label, id); err != nil {
			return err
		}
	}
	if note != nil {
		if _, err := s.db.Exec(`UPDATE messages SET note = ? WHERE id = ?`, *note, id); err != nil {
			return err
		}
	}
	if snoozeUnix != nil {
		if _, err := s.db.Exec(`UPDATE messages SET snooze_until = ? WHERE id = ?`, *snoozeUnix, id); err != nil {
			return err
		}
	}
	return nil
}

func (s *MailStore) DeleteMessageHard(id string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.Exec(`DELETE FROM messages WHERE id = ?`, id)
	return err
}

func (s *MailStore) HighestUID(folderID string) uint32 {
	s.mu.RLock()
	defer s.mu.RUnlock()
	var uid sql.NullInt64
	_ = s.db.QueryRow(`SELECT MAX(uid) FROM messages WHERE folder_id = ? AND uid > 0 AND id NOT LIKE '%::local-%' AND id NOT LIKE '%::draft-%'`, folderID).Scan(&uid)
	if uid.Valid && uid.Int64 > 0 {
		return uint32(uid.Int64)
	}
	return 0
}

// ExistingUIDs returns every stored remote UID for a folder so sync can heal any missing UID gaps.
func (s *MailStore) ExistingUIDs(folderID string) map[uint32]bool {
	s.mu.RLock()
	defer s.mu.RUnlock()
	out := make(map[uint32]bool)
	rows, err := s.db.Query(`SELECT uid FROM messages WHERE folder_id = ? AND uid > 0 AND id NOT LIKE '%::local-%' AND id NOT LIKE '%::draft-%'`, folderID)
	if err != nil {
		return out
	}
	defer rows.Close()
	for rows.Next() {
		var u uint32
		if rows.Scan(&u) == nil && u > 0 {
			out[u] = true
		}
	}
	return out
}

// Fast indexed correspondence counts used on every message click (avoids re-fetching bodies/attachments or 600 rows)
func (s *MailStore) CountCorrespondence(msg *models.MailMessage) (sameSubj int, sameSender int) {
	if msg == nil {
		return 0, 0
	}
	s.mu.RLock()
	defer s.mu.RUnlock()

	sender := strings.TrimSpace(msg.From.Address)
	if sender != "" {
		_ = s.db.QueryRow(`
			SELECT COUNT(*) FROM messages
			WHERE from_address = ? COLLATE NOCASE AND folder_role NOT IN ('trash', 'junk')
		`, sender).Scan(&sameSender)
	}

	normSubj := normalizeSubject(msg.Subject)
	if normSubj != "" {
		like := "%" + normSubj + "%"
		rows, err := s.db.Query(`
			SELECT subject FROM messages
			WHERE folder_role NOT IN ('trash', 'junk') AND subject LIKE ?
			LIMIT 200
		`, like)
		if err == nil {
			defer rows.Close()
			for rows.Next() {
				var subj string
				if rows.Scan(&subj) == nil && normalizeSubject(subj) == normSubj {
					sameSubj++
				}
			}
		}
	}
	return sameSubj, sameSender
}

// Fast indexed non-inline attachment count for sidebar badge without loading catalog rows
func (s *MailStore) CountAttachments() int {
	s.mu.RLock()
	defer s.mu.RUnlock()
	var cnt int
	_ = s.db.QueryRow(`
		SELECT COUNT(*)
		FROM attachments a
		JOIN messages m ON m.id = a.message_id
		WHERE a.is_inline = 0 AND m.folder_role != 'trash'
	`).Scan(&cnt)
	return cnt
}

// Correspondence queries (Same Thread Subject & Same Sender History)
func (s *MailStore) FetchCorrespondence(messageID string) (sameSubject []models.MailMessage, sameSender []models.MailMessage, err error) {
	msg, err := s.FetchMessageDetail(messageID)
	if err != nil || msg == nil {
		return []models.MailMessage{}, []models.MailMessage{}, err
	}
	normSubj := normalizeSubject(msg.Subject)
	all, err := s.QueryMessages(MessageQuery{Limit: 600})
	if err != nil {
		return nil, nil, err
	}
	sameSubject = []models.MailMessage{}
	sameSender = []models.MailMessage{}
	senderLower := strings.ToLower(strings.TrimSpace(msg.From.Address))
	for _, m := range all {
		if normSubj != "" && normalizeSubject(m.Subject) == normSubj {
			sameSubject = append(sameSubject, m)
		}
		if senderLower != "" && strings.ToLower(strings.TrimSpace(m.From.Address)) == senderLower {
			sameSender = append(sameSender, m)
		}
	}
	return sameSubject, sameSender, nil
}

func normalizeSubject(s string) string {
	out := strings.TrimSpace(strings.ToLower(s))
	prefixes := []string{"re:", "fw:", "fwd:", "回复:", "回复：", "转发:", "转发："}
	changed := true
	for changed {
		changed = false
		for _, p := range prefixes {
			if strings.HasPrefix(out, p) {
				out = strings.TrimSpace(strings.TrimPrefix(out, p))
				changed = true
			}
		}
	}
	return out
}

// --- Attachments Catalog ---

func (s *MailStore) FetchAttachmentCatalog() ([]models.AttachmentCatalogItem, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	rows, err := s.db.Query(`
		SELECT a.id, a.message_id, m.account_id, a.filename, a.mime_type, a.size,
			m.subject, m.from_name, m.from_address, m.date_unix
		FROM attachments a
		JOIN messages m ON m.id = a.message_id
		WHERE a.is_inline = 0 AND m.folder_role != 'trash'
		ORDER BY m.date_unix DESC
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []models.AttachmentCatalogItem{}
	for rows.Next() {
		var it models.AttachmentCatalogItem
		var unix int64
		if err := rows.Scan(&it.ID, &it.MessageID, &it.AccountID, &it.Filename, &it.MIMEType, &it.Size, &it.MessageSubject, &it.SenderName, &it.SenderAddress, &unix); err != nil {
			return nil, err
		}
		it.MessageDate = time.Unix(unix, 0)
		it.Category = models.ClassifyAttachment(it.Filename, it.MIMEType)
		out = append(out, it)
	}
	return out, nil
}

// --- Contacts ---

func (s *MailStore) FetchContacts() ([]models.ContactSummary, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	vipSet := map[string]bool{}
	if vr, err := s.db.Query(`SELECT address FROM vip_contacts`); err == nil {
		for vr.Next() {
			var addr string
			if vr.Scan(&addr) == nil {
				vipSet[strings.ToLower(addr)] = true
			}
		}
		vr.Close()
	}

	rows, err := s.db.Query(`
		SELECT from_address, from_name, account_id, date_unix
		FROM messages
		WHERE from_address != '' AND folder_role != 'trash'
		ORDER BY date_unix DESC
	`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	byAddr := map[string]*models.ContactSummary{}
	accSets := map[string]map[string]bool{}
	for rows.Next() {
		var addr, name, accID string
		var unix int64
		if err := rows.Scan(&addr, &name, &accID, &unix); err != nil {
			return nil, err
		}
		key := strings.ToLower(strings.TrimSpace(addr))
		if key == "" {
			continue
		}
		c, ok := byAddr[key]
		if !ok {
			c = &models.ContactSummary{
				Address:       addr,
				Name:          name,
				LastMessageAt: time.Unix(unix, 0),
				IsVIP:         vipSet[key],
			}
			byAddr[key] = c
			accSets[key] = map[string]bool{}
		}
		c.MessageCount++
		if c.Name == "" && name != "" {
			c.Name = name
		}
		if t := time.Unix(unix, 0); t.After(c.LastMessageAt) {
			c.LastMessageAt = t
		}
		accSets[key][accID] = true
	}

	out := make([]models.ContactSummary, 0, len(byAddr))
	for k, c := range byAddr {
		for aid := range accSets[k] {
			c.AccountIDs = append(c.AccountIDs, aid)
		}
		out = append(out, *c)
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].IsVIP != out[j].IsVIP {
			return out[i].IsVIP
		}
		if out[i].MessageCount != out[j].MessageCount {
			return out[i].MessageCount > out[j].MessageCount
		}
		return out[i].LastMessageAt.After(out[j].LastMessageAt)
	})
	return out, nil
}

func (s *MailStore) ToggleVIPContact(address string) (bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	key := strings.ToLower(strings.TrimSpace(address))
	var cnt int
	_ = s.db.QueryRow(`SELECT COUNT(*) FROM vip_contacts WHERE address = ?`, key).Scan(&cnt)
	if cnt > 0 {
		_, err := s.db.Exec(`DELETE FROM vip_contacts WHERE address = ?`, key)
		return false, err
	}
	_, err := s.db.Exec(`INSERT OR REPLACE INTO vip_contacts(address) VALUES (?)`, key)
	return true, err
}

// --- Rules ---

func (s *MailStore) FetchRules() ([]models.MailRule, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	rows, err := s.db.Query(`SELECT id, name, is_enabled, account_id, match_field, match_keyword, action, target_folder_id, created_at FROM rules ORDER BY created_at DESC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []models.MailRule{}
	for rows.Next() {
		var r models.MailRule
		var enabled int
		var field, action string
		var unix int64
		if err := rows.Scan(&r.ID, &r.Name, &enabled, &r.AccountID, &field, &r.MatchKeyword, &action, &r.TargetFolderID, &unix); err != nil {
			return nil, err
		}
		r.IsEnabled = enabled != 0
		r.MatchField = models.MailRuleField(field)
		r.Action = models.MailRuleAction(action)
		r.CreatedAt = time.Unix(unix, 0)
		out = append(out, r)
	}
	return out, nil
}

func (s *MailStore) UpsertRule(r models.MailRule) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if r.CreatedAt.IsZero() {
		r.CreatedAt = time.Now()
	}
	_, err := s.db.Exec(`
		INSERT INTO rules (id, name, is_enabled, account_id, match_field, match_keyword, action, target_folder_id, created_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(id) DO UPDATE SET
			name=excluded.name, is_enabled=excluded.is_enabled, account_id=excluded.account_id,
			match_field=excluded.match_field, match_keyword=excluded.match_keyword,
			action=excluded.action, target_folder_id=excluded.target_folder_id
	`, r.ID, r.Name, boolToInt(r.IsEnabled), r.AccountID, string(r.MatchField), r.MatchKeyword, string(r.Action), r.TargetFolderID, r.CreatedAt.Unix())
	return err
}

func (s *MailStore) DeleteRule(id string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.Exec(`DELETE FROM rules WHERE id = ?`, id)
	return err
}

// --- Templates ---

func (s *MailStore) EnsureBuiltInTemplates() error {
	existing, err := s.FetchTemplates()
	if err != nil {
		return err
	}
	if len(existing) > 0 {
		return nil
	}
	for _, tpl := range models.BuiltInTemplates() {
		if err := s.UpsertTemplate(tpl); err != nil {
			return err
		}
	}
	return nil
}

func (s *MailStore) FetchTemplates() ([]models.MailTemplate, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	rows, err := s.db.Query(`SELECT id, name, category, subject, body, is_built_in, created_at, updated_at FROM templates ORDER BY is_built_in ASC, updated_at DESC`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := []models.MailTemplate{}
	for rows.Next() {
		var t models.MailTemplate
		var builtIn int
		var cUnix, uUnix int64
		if err := rows.Scan(&t.ID, &t.Name, &t.Category, &t.Subject, &t.Body, &builtIn, &cUnix, &uUnix); err != nil {
			return nil, err
		}
		t.IsBuiltIn = builtIn != 0
		t.CreatedAt = time.Unix(cUnix, 0)
		t.UpdatedAt = time.Unix(uUnix, 0)
		out = append(out, t)
	}
	return out, nil
}

func (s *MailStore) UpsertTemplate(t models.MailTemplate) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	now := time.Now()
	if t.CreatedAt.IsZero() {
		t.CreatedAt = now
	}
	t.UpdatedAt = now
	_, err := s.db.Exec(`
		INSERT INTO templates (id, name, category, subject, body, is_built_in, created_at, updated_at)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(id) DO UPDATE SET
			name=excluded.name, category=excluded.category, subject=excluded.subject,
			body=excluded.body, updated_at=excluded.updated_at
	`, t.ID, t.Name, t.Category, t.Subject, t.Body, boolToInt(t.IsBuiltIn), t.CreatedAt.Unix(), t.UpdatedAt.Unix())
	return err
}

func (s *MailStore) DeleteTemplate(id string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.Exec(`DELETE FROM templates WHERE id = ?`, id)
	return err
}

// --- Preferences & Stats ---

func (s *MailStore) LoadPreferences() models.AppPreferences {
	s.mu.RLock()
	defer s.mu.RUnlock()
	prefs := models.DefaultPreferences()
	var val string
	if err := s.db.QueryRow(`SELECT value FROM kv_settings WHERE key = 'preferences'`).Scan(&val); err == nil && val != "" {
		_ = json.Unmarshal([]byte(val), &prefs)
	}
	if prefs.Language == "" {
		prefs.Language = "system"
	}
	return prefs
}

func (s *MailStore) SavePreferences(prefs models.AppPreferences) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	raw, err := json.Marshal(prefs)
	if err != nil {
		return err
	}
	_, err = s.db.Exec(`INSERT OR REPLACE INTO kv_settings(key, value) VALUES ('preferences', ?)`, string(raw))
	return err
}

func (s *MailStore) Counts() (accounts, messages, attachments int) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	_ = s.db.QueryRow(`SELECT COUNT(*) FROM accounts`).Scan(&accounts)
	_ = s.db.QueryRow(`SELECT COUNT(*) FROM messages`).Scan(&messages)
	_ = s.db.QueryRow(`SELECT COUNT(*) FROM attachments WHERE is_inline = 0`).Scan(&attachments)
	return
}

func (s *MailStore) TotalInboxUnread() int {
	s.mu.RLock()
	defer s.mu.RUnlock()
	var n int
	_ = s.db.QueryRow(`SELECT COUNT(*) FROM messages WHERE folder_role = 'inbox' AND is_read = 0`).Scan(&n)
	return n
}

func (s *MailStore) CountStarred() int {
	s.mu.RLock()
	defer s.mu.RUnlock()
	var n int
	_ = s.db.QueryRow(`SELECT COUNT(*) FROM messages WHERE is_starred = 1 AND folder_role != 'trash'`).Scan(&n)
	return n
}

func (s *MailStore) CountTodos() int {
	s.mu.RLock()
	defer s.mu.RUnlock()
	var n int
	_ = s.db.QueryRow(`SELECT COUNT(*) FROM messages WHERE (snooze_until > 0 OR label != '' OR note != '') AND folder_role != 'trash'`).Scan(&n)
	return n
}

func (s *MailStore) LowestUID(folderID string) uint32 {
	s.mu.RLock()
	defer s.mu.RUnlock()
	var uid uint32
	_ = s.db.QueryRow(`SELECT COALESCE(MIN(uid), 0) FROM messages WHERE folder_id = ? AND uid > 0 AND id NOT LIKE '%::local-%' AND id NOT LIKE '%::draft-%'`, folderID).Scan(&uid)
	return uid
}

// ReconcileFolderState aligns local synced messages in a folder with remote IMAP truth:
// 1. When searchSucceeded is true, deletes local UID-backed messages that no longer exist on the IMAP server (including legitimately empty folders).
// 2. Updates local is_read / is_starred flags to match remote \Seen / \Flagged state.
func (s *MailStore) ReconcileFolderState(folderID string, liveRemoteUIDs map[uint32]bool, searchSucceeded bool, remoteFlags map[uint32][2]bool) (int, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	rows, err := s.db.Query(`
		SELECT id, uid, is_read, is_starred
		FROM messages
		WHERE folder_id = ? AND uid > 0 AND id NOT LIKE '%::local-%' AND id NOT LIKE '%::draft-%'
	`, folderID)
	if err != nil {
		return 0, err
	}
	type localRow struct {
		id        string
		uid       uint32
		isRead    bool
		isStarred bool
	}
	var locals []localRow
	for rows.Next() {
		var r localRow
		var rd, st int
		if scanErr := rows.Scan(&r.id, &r.uid, &rd, &st); scanErr == nil {
			r.isRead = rd != 0
			r.isStarred = st != 0
			locals = append(locals, r)
		}
	}
	rows.Close()

	if len(locals) == 0 {
		return 0, nil
	}

	tx, err := s.db.Begin()
	if err != nil {
		return 0, err
	}
	changed := 0
	for _, r := range locals {
		if searchSucceeded && !liveRemoteUIDs[r.uid] {
			if _, err := tx.Exec(`DELETE FROM messages WHERE id = ?`, r.id); err == nil {
				changed++
			}
			continue
		}
		if fl, ok := remoteFlags[r.uid]; ok {
			if fl[0] != r.isRead || fl[1] != r.isStarred {
				if _, err := tx.Exec(`UPDATE messages SET is_read = ?, is_starred = ? WHERE id = ?`, boolToInt(fl[0]), boolToInt(fl[1]), r.id); err == nil {
					changed++
				}
			}
		}
	}
	if err := tx.Commit(); err != nil {
		_ = tx.Rollback()
		return 0, err
	}
	return changed, nil
}

func (s *MailStore) DeleteFolder(folderID string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, _ = s.db.Exec(`DELETE FROM messages WHERE folder_id = ?`, folderID)
	_, err := s.db.Exec(`DELETE FROM folders WHERE id = ?`, folderID)
	return err
}

func (s *MailStore) RenameFolder(folderID, newIMAPName, newDisplayName string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	var accountID string
	if err := tx.QueryRow(`SELECT account_id FROM folders WHERE id = ?`, folderID).Scan(&accountID); err != nil {
		_ = tx.Rollback()
		return err
	}
	newFolderID := accountID + "::" + newIMAPName
	if newFolderID == folderID {
		if _, err := tx.Exec(`UPDATE folders SET imap_name = ?, display_name = ? WHERE id = ?`, newIMAPName, newDisplayName, folderID); err != nil {
			_ = tx.Rollback()
			return err
		}
	} else {
		if _, err := tx.Exec(`UPDATE folders SET id = ?, imap_name = ?, display_name = ? WHERE id = ?`, newFolderID, newIMAPName, newDisplayName, folderID); err != nil {
			_ = tx.Rollback()
			return err
		}
		if _, err := tx.Exec(`UPDATE messages SET folder_id = ? WHERE folder_id = ?`, newFolderID, folderID); err != nil {
			_ = tx.Rollback()
			return err
		}
	}
	return tx.Commit()
}

func (s *MailStore) FetchUnreadForMarkAllRead(view, accountID, folderID string) ([]models.MailMessage, error) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	where := []string{"is_read = 0", "uid > 0", "id NOT LIKE '%::local-%'", "id NOT LIKE '%::draft-%'"}
	args := []any{}
	if accountID != "" {
		where = append(where, "account_id = ?")
		args = append(args, accountID)
	}
	if folderID != "" {
		where = append(where, "folder_id = ?")
		args = append(args, folderID)
	} else if view == "unifiedInbox" || view == "inbox" {
		where = append(where, "folder_role = 'inbox'")
	}
	rows, err := s.db.Query(`SELECT id, account_id, folder_id, folder_role, uid FROM messages WHERE `+strings.Join(where, " AND "), args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []models.MailMessage
	for rows.Next() {
		var m models.MailMessage
		var role string
		if rows.Scan(&m.ID, &m.AccountID, &m.FolderID, &role, &m.UID) == nil {
			m.FolderRole = models.FolderRole(role)
			out = append(out, m)
		}
	}
	return out, nil
}

func (s *MailStore) EmptyTrash(accountID string) (int, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	var res sql.Result
	var err error
	if accountID != "" {
		res, err = s.db.Exec(`DELETE FROM messages WHERE account_id = ? AND folder_role IN ('trash', 'junk')`, accountID)
	} else {
		res, err = s.db.Exec(`DELETE FROM messages WHERE folder_role IN ('trash', 'junk')`)
	}
	if err != nil {
		return 0, err
	}
	n, _ := res.RowsAffected()
	return int(n), nil
}

func (s *MailStore) MarkAllRead(view, accountID, folderID string) (int, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	where := []string{"is_read = 0"}
	args := []any{}
	if accountID != "" {
		where = append(where, "account_id = ?")
		args = append(args, accountID)
	}
	if folderID != "" {
		where = append(where, "folder_id = ?")
		args = append(args, folderID)
	} else if view == "unifiedInbox" || view == "inbox" {
		where = append(where, "folder_role = 'inbox'")
	}
	res, err := s.db.Exec(`UPDATE messages SET is_read = 1 WHERE `+strings.Join(where, " AND "), args...)
	if err != nil {
		return 0, err
	}
	n, _ := res.RowsAffected()
	return int(n), nil
}

// --- Helpers ---

func scanMessageRow(rows *sql.Rows, withBody bool) (models.MailMessage, error) {
	var m models.MailMessage
	var role, toJSON, ccJSON, bccJSON string
	var unix, snooze int64
	var isRead, isStarred, hasAtt, bodyLoaded int
	var err error
	if withBody {
		err = rows.Scan(
			&m.ID, &m.AccountID, &m.FolderID, &role, &m.UID,
			&m.MessageIDHeader, &m.InReplyTo, &m.References,
			&m.Subject, &m.From.Name, &m.From.Address, &toJSON, &ccJSON, &bccJSON,
			&unix, &m.Snippet, &isRead, &isStarred, &hasAtt, &bodyLoaded, &m.Size, &m.Label, &m.Note, &snooze,
			&m.TextBody, &m.HTMLBody,
		)
	} else {
		err = rows.Scan(
			&m.ID, &m.AccountID, &m.FolderID, &role, &m.UID,
			&m.MessageIDHeader, &m.InReplyTo, &m.References,
			&m.Subject, &m.From.Name, &m.From.Address, &toJSON, &ccJSON, &bccJSON,
			&unix, &m.Snippet, &isRead, &isStarred, &hasAtt, &bodyLoaded, &m.Size, &m.Label, &m.Note, &snooze,
		)
	}
	if err != nil {
		return m, err
	}
	m.FolderRole = models.FolderRole(role)
	m.Date = time.Unix(unix, 0)
	m.IsRead = isRead != 0
	m.IsStarred = isStarred != 0
	m.HasAttachments = hasAtt != 0
	m.IsBodyLoaded = bodyLoaded != 0
	if snooze > 0 {
		t := time.Unix(snooze, 0)
		m.SnoozeUntil = &t
	}
	_ = json.Unmarshal([]byte(toJSON), &m.To)
	_ = json.Unmarshal([]byte(ccJSON), &m.Cc)
	_ = json.Unmarshal([]byte(bccJSON), &m.Bcc)
	if m.To == nil {
		m.To = []models.EmailAddress{}
	}
	if m.Cc == nil {
		m.Cc = []models.EmailAddress{}
	}
	return m, nil
}

func boolToInt(b bool) int {
	if b {
		return 1
	}
	return 0
}

func nonNilAddrs(in []models.EmailAddress) []models.EmailAddress {
	if in == nil {
		return []models.EmailAddress{}
	}
	return in
}
