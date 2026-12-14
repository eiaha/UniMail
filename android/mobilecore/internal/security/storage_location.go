package security

import (
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"runtime"
	"sort"
	"strings"
	"time"
)

type storagePointer struct {
	CustomDataDir string `json:"customDataDir"`
}

func DefaultDataDir() string {
	if env := strings.TrimSpace(os.Getenv("UNIMAIL_STORAGE_DIR")); env != "" {
		return env
	}
	if runtime.GOOS == "windows" {
		if appData := os.Getenv("APPDATA"); appData != "" {
			return filepath.Join(appData, "UniMail")
		}
	}
	home, _ := os.UserHomeDir()
	if runtime.GOOS == "darwin" {
		return filepath.Join(home, "Library", "Application Support", "UniMail-Windows")
	}
	return filepath.Join(home, ".unimail")
}

func pointerFilePath() string {
	return filepath.Join(DefaultDataDir(), "storage-pointer.json")
}

func ActiveDataDir() string {
	if env := strings.TrimSpace(os.Getenv("UNIMAIL_STORAGE_DIR")); env != "" {
		_ = os.MkdirAll(env, 0o700)
		return env
	}
	def := DefaultDataDir()
	_ = os.MkdirAll(def, 0o700)
	raw, err := os.ReadFile(pointerFilePath())
	if err == nil {
		var ptr storagePointer
		if json.Unmarshal(raw, &ptr) == nil && strings.TrimSpace(ptr.CustomDataDir) != "" {
			_ = os.MkdirAll(ptr.CustomDataDir, 0o700)
			return ptr.CustomDataDir
		}
	}
	return def
}

func DetectOneDriveDir() string {
	for _, key := range []string{"OneDriveCommercial", "OneDriveConsumer", "OneDrive"} {
		if v := strings.TrimSpace(os.Getenv(key)); v != "" {
			if st, err := os.Stat(v); err == nil && st.IsDir() {
				return filepath.Join(v, "UniMail")
			}
		}
	}
	home, _ := os.UserHomeDir()
	cand := filepath.Join(home, "OneDrive")
	if st, err := os.Stat(cand); err == nil && st.IsDir() {
		return filepath.Join(cand, "UniMail")
	}
	return ""
}

func SetCustomDataDir(targetDir string, migrate bool) error {
	targetDir = strings.TrimSpace(targetDir)
	if targetDir == "" {
		return fmt.Errorf("存储路径不能为空")
	}
	if err := os.MkdirAll(targetDir, 0o700); err != nil {
		return err
	}
	current := ActiveDataDir()
	if migrate && filepath.Clean(current) != filepath.Clean(targetDir) {
		for _, suffix := range []string{"-wal", "-shm"} {
			_ = os.Remove(filepath.Join(targetDir, "unimail.db"+suffix))
		}
		for _, name := range []string{"unimail.db", "vault.key", "vault.enc"} {
			src := filepath.Join(current, name)
			dst := filepath.Join(targetDir, name)
			if _, err := os.Stat(src); err == nil {
				if err := copyFile(src, dst, 0o600); err != nil {
					return err
				}
			}
		}
	}
	raw, _ := json.MarshalIndent(storagePointer{CustomDataDir: targetDir}, "", "  ")
	if err := os.MkdirAll(filepath.Dir(pointerFilePath()), 0o700); err != nil {
		return err
	}
	return os.WriteFile(pointerFilePath(), raw, 0o600)
}

func ListBackups(dataDir string) []string {
	backupDir := filepath.Join(dataDir, "backups")
	entries, err := os.ReadDir(backupDir)
	if err != nil {
		return []string{}
	}
	var out []string
	for _, e := range entries {
		if e.IsDir() && strings.HasPrefix(e.Name(), "backup-") {
			out = append(out, filepath.Join(backupDir, e.Name()))
		}
	}
	sort.Sort(sort.Reverse(sort.StringSlice(out)))
	return out
}

func CreateBackupSnapshot(dataDir string, dbBackupFn func(destDB string) error) (string, error) {
	stamp := time.Now().Format("20060102-150405")
	destDir := filepath.Join(dataDir, "backups", "backup-"+stamp)
	if err := os.MkdirAll(destDir, 0o700); err != nil {
		return "", err
	}
	if err := dbBackupFn(filepath.Join(destDir, "unimail.db")); err != nil {
		return "", err
	}
	for _, name := range []string{"vault.key", "vault.enc"} {
		src := filepath.Join(dataDir, name)
		if _, err := os.Stat(src); err == nil {
			_ = copyFile(src, filepath.Join(destDir, name), 0o600)
		}
	}
	return destDir, nil
}

func ResetCustomDataDir() error {
	_ = os.Remove(pointerFilePath())
	return nil
}

func RestoreBackupSnapshot(backupDir, targetDataDir string) error {
	srcDB := filepath.Join(backupDir, "unimail.db")
	if _, err := os.Stat(srcDB); err != nil {
		return fmt.Errorf("备份目录缺少 unimail.db: %w", err)
	}
	if err := os.MkdirAll(targetDataDir, 0o700); err != nil {
		return err
	}
	for _, suffix := range []string{"-wal", "-shm"} {
		_ = os.Remove(filepath.Join(targetDataDir, "unimail.db"+suffix))
	}
	if err := copyFile(srcDB, filepath.Join(targetDataDir, "unimail.db"), 0o600); err != nil {
		return err
	}
	for _, name := range []string{"vault.key", "vault.enc"} {
		src := filepath.Join(backupDir, name)
		if _, err := os.Stat(src); err == nil {
			_ = copyFile(src, filepath.Join(targetDataDir, name), 0o600)
		}
	}
	return nil
}

func copyFile(src, dst string, perm os.FileMode) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	out, err := os.OpenFile(dst, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, perm)
	if err != nil {
		return err
	}
	defer out.Close()
	_, err = io.Copy(out, in)
	return err
}
