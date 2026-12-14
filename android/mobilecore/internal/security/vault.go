package security

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"os"
	"path/filepath"
	"sync"

	"unimail-mobilecore/internal/models"
)

// Vault stores account passwords & OAuth2 token bundles encrypted with AES-256-GCM.
type Vault struct {
	mu      sync.Mutex
	dir     string
	key     []byte
	secrets map[string]string
}

func NewVault(dataDir string) (*Vault, error) {
	if err := os.MkdirAll(dataDir, 0o700); err != nil {
		return nil, err
	}
	v := &Vault{
		dir:     dataDir,
		secrets: make(map[string]string),
	}
	if err := v.loadOrCreateKey(); err != nil {
		return nil, err
	}
	if err := v.loadVault(); err != nil {
		return nil, err
	}
	return v, nil
}

func (v *Vault) keyPath() string   { return filepath.Join(v.dir, "vault.key") }
func (v *Vault) vaultPath() string { return filepath.Join(v.dir, "vault.enc") }

func (v *Vault) loadOrCreateKey() error {
	data, err := os.ReadFile(v.keyPath())
	if err == nil && len(data) >= 32 {
		if decoded, decErr := base64.StdEncoding.DecodeString(string(data)); decErr == nil && len(decoded) == 32 {
			v.key = decoded
			return nil
		}
		if len(data) == 32 {
			v.key = data
			return nil
		}
	}
	key := make([]byte, 32)
	if _, err := io.ReadFull(rand.Reader, key); err != nil {
		return err
	}
	v.key = key
	enc := base64.StdEncoding.EncodeToString(key)
	return os.WriteFile(v.keyPath(), []byte(enc), 0o600)
}

func (v *Vault) loadVault() error {
	raw, err := os.ReadFile(v.vaultPath())
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	block, err := aes.NewCipher(v.key)
	if err != nil {
		return err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return err
	}
	if len(raw) < gcm.NonceSize() {
		return nil
	}
	nonce := raw[:gcm.NonceSize()]
	ciphertext := raw[gcm.NonceSize():]
	plain, err := gcm.Open(nil, nonce, ciphertext, nil)
	if err != nil {
		return nil
	}
	var m map[string]string
	if err := json.Unmarshal(plain, &m); err != nil {
		return nil
	}
	v.secrets = m
	return nil
}

func (v *Vault) persistLocked() error {
	plain, err := json.Marshal(v.secrets)
	if err != nil {
		return err
	}
	block, err := aes.NewCipher(v.key)
	if err != nil {
		return err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err := io.ReadFull(rand.Reader, nonce); err != nil {
		return err
	}
	sealed := gcm.Seal(nonce, nonce, plain, nil)
	tmp := v.vaultPath() + ".tmp"
	if err := os.WriteFile(tmp, sealed, 0o600); err != nil {
		return err
	}
	return os.Rename(tmp, v.vaultPath())
}

func (v *Vault) SavePassword(accountID, password string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	v.secrets["pw::"+accountID] = password
	return v.persistLocked()
}

func (v *Vault) GetPassword(accountID string) (string, bool) {
	v.mu.Lock()
	defer v.mu.Unlock()
	val, ok := v.secrets["pw::"+accountID]
	return val, ok
}

func (v *Vault) SaveOAuthTokens(accountID string, bundle models.OAuthTokenBundle) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	raw, err := json.Marshal(bundle)
	if err != nil {
		return err
	}
	v.secrets["oauth::"+accountID] = string(raw)
	return v.persistLocked()
}

func (v *Vault) GetOAuthTokens(accountID string) (*models.OAuthTokenBundle, bool) {
	v.mu.Lock()
	defer v.mu.Unlock()
	raw, ok := v.secrets["oauth::"+accountID]
	if !ok || raw == "" {
		return nil, false
	}
	var b models.OAuthTokenBundle
	if err := json.Unmarshal([]byte(raw), &b); err != nil {
		return nil, false
	}
	return &b, true
}

func (v *Vault) DeleteAccountSecrets(accountID string) error {
	v.mu.Lock()
	defer v.mu.Unlock()
	delete(v.secrets, "pw::"+accountID)
	delete(v.secrets, "oauth::"+accountID)
	return v.persistLocked()
}

func HashPIN(pin string) string {
	sum := sha256.Sum256([]byte("unimail-win-pin-v1::" + pin))
	return hex.EncodeToString(sum[:])
}
