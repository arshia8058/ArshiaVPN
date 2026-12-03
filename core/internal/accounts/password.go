package accounts

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"sync"

	"golang.org/x/crypto/hkdf"

	"github.com/arshia8058/ArshiaVPN/core/internal/fxa"
	"github.com/arshia8058/ArshiaVPN/core/internal/securefile"
)

// The Firefox Account password is kept so that an account whose tokens were
// revoked can sign in again without the user typing it. It is encrypted with
// AES-256-GCM under a key the host provides (UseHostKey: on Android, a seed
// the app keeps in the Android Keystore, so the data folder alone cannot
// decrypt it) and, where no host key is given (the desktop), under a random
// key file next to the accounts (secret.key) - which only keeps the password
// out of plain sight.

const (
	secretKeyFileName = "secret.key"
	passwordPrefix    = "v1:"
	// passwordKeyInfo separates this key from any other use of the same seed.
	passwordKeyInfo = "arshia password key v2"
)

var (
	hostKeyMu sync.RWMutex
	hostKey   []byte
)

// UseHostKey makes stored passwords encrypt under key, 32 bytes from the
// host's keystore, before any account is read. A password written under the
// key file is re-encrypted the first time it is read, so moving to a host key
// needs no migration pass and keeps the accounts usable if the host stops
// providing one.
func UseHostKey(key []byte) error {
	if len(key) != 32 {
		return fmt.Errorf("host key must be 32 bytes, got %d", len(key))
	}
	derived := make([]byte, 32)
	if _, err := io.ReadFull(hkdf.New(sha256.New, key, nil, []byte(passwordKeyInfo)), derived); err != nil {
		return fmt.Errorf("deriving the password key: %w", err)
	}
	hostKeyMu.Lock()
	hostKey = derived
	hostKeyMu.Unlock()
	return nil
}

// currentHostKey is the key UseHostKey installed, or nil.
func currentHostKey() []byte {
	hostKeyMu.RLock()
	defer hostKeyMu.RUnlock()
	return hostKey
}

// ErrNoPassword reports an account without a stored password.
var ErrNoPassword = errors.New("no stored password")

// SetPassword stores the account's password, encrypted, in its credentials
// file. An empty password removes it.
func (s *Store) SetPassword(id, password string) error {
	if err := validID(id); err != nil {
		return err
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	file, err := s.readCredentialsFileLocked(id)
	if err != nil {
		return err
	}
	if password == "" {
		file.Password = ""
	} else {
		key, err := s.passwordKeyLocked()
		if err != nil {
			return err
		}
		if file.Password, err = encryptPassword(key, password); err != nil {
			return err
		}
	}
	return s.writeCredentialsFileLocked(id, file)
}

// Password returns the account's stored password, or ErrNoPassword.
func (s *Store) Password(id string) (string, error) {
	if err := validID(id); err != nil {
		return "", err
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	file, err := s.readCredentialsFileLocked(id)
	if err != nil {
		return "", err
	}
	if file.Password == "" {
		return "", ErrNoPassword
	}
	key, err := s.passwordKeyLocked()
	if err != nil {
		return "", err
	}
	password, err := decryptPassword(key, file.Password)
	if err == nil {
		return password, nil
	}
	// A password written under the key file before the host gave a key: read
	// it with that key, and keep it under the host's from now on.
	if legacy, ok := s.legacyKeyLocked(); ok {
		if password, legacyErr := decryptPassword(legacy, file.Password); legacyErr == nil {
			if blob, encryptErr := encryptPassword(key, password); encryptErr == nil {
				file.Password = blob
				if writeErr := s.writeCredentialsFileLocked(id, file); writeErr != nil && Warn != nil {
					Warn(fmt.Sprintf("re-encrypting the password of %s failed: %v", id, writeErr))
				}
			}
			return password, nil
		}
	}
	return "", err
}

// HasPassword reports whether the account has a stored password.
func (s *Store) HasPassword(id string) bool {
	if validID(id) != nil {
		return false
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	file, err := s.readCredentialsFileLocked(id)
	return err == nil && file.Password != ""
}

// passwordKeyLocked returns the key a password is encrypted with: the host's,
// when it gave one, else the key file's.
func (s *Store) passwordKeyLocked() ([]byte, error) {
	if key := currentHostKey(); key != nil {
		return key, nil
	}
	return s.secretKeyLocked()
}

// legacyKeyLocked returns the key file's key when there is one, without ever
// creating it: used to read a password written before the host gave a key.
func (s *Store) legacyKeyLocked() ([]byte, bool) {
	key, err := readSecretKey(filepath.Join(s.dir, secretKeyFileName))
	return key, err == nil
}

// readSecretKey reads a key file; it never writes one.
func readSecretKey(path string) ([]byte, error) {
	data, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	key, err := hex.DecodeString(strings.TrimSpace(string(data)))
	if err != nil || len(key) != 32 {
		return nil, fmt.Errorf("%s is damaged; remove it and sign in again", secretKeyFileName)
	}
	return key, nil
}

// secretKeyLocked returns the key file's key, creating it on first use.
func (s *Store) secretKeyLocked() ([]byte, error) {
	path := filepath.Join(s.dir, secretKeyFileName)
	key, err := readSecretKey(path)
	if err == nil {
		return key, nil
	}
	if !errors.Is(err, os.ErrNotExist) {
		return nil, err
	}
	key = make([]byte, 32)
	if _, err := rand.Read(key); err != nil {
		return nil, err
	}
	if err := securefile.WritePrivate(path, []byte(hex.EncodeToString(key)+"\n")); err != nil {
		return nil, err
	}
	return key, nil
}

func encryptPassword(key []byte, password string) (string, error) {
	aead, err := newAEAD(key)
	if err != nil {
		return "", err
	}
	nonce := make([]byte, aead.NonceSize())
	if _, err := rand.Read(nonce); err != nil {
		return "", err
	}
	sealed := aead.Seal(nonce, nonce, []byte(password), nil)
	return passwordPrefix + base64.StdEncoding.EncodeToString(sealed), nil
}

func decryptPassword(key []byte, blob string) (string, error) {
	if !strings.HasPrefix(blob, passwordPrefix) {
		return "", errors.New("unknown password format")
	}
	sealed, err := base64.StdEncoding.DecodeString(strings.TrimPrefix(blob, passwordPrefix))
	if err != nil {
		return "", err
	}
	aead, err := newAEAD(key)
	if err != nil {
		return "", err
	}
	if len(sealed) < aead.NonceSize() {
		return "", errors.New("stored password is damaged")
	}
	plain, err := aead.Open(nil, sealed[:aead.NonceSize()], sealed[aead.NonceSize():], nil)
	if err != nil {
		return "", errors.New("stored password cannot be decrypted (was secret.key replaced?)")
	}
	return string(plain), nil
}

func newAEAD(key []byte) (cipher.AEAD, error) {
	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, err
	}
	return cipher.NewGCM(block)
}

// credentialsFile is the on-disk credentials.json: the OAuth tokens plus
// the encrypted password.
type credentialsFile struct {
	fxa.SavedTokens
	Password string `json:"password,omitempty"`
}

func (s *Store) readCredentialsFileLocked(id string) (credentialsFile, error) {
	var file credentialsFile
	data, err := os.ReadFile(filepath.Join(s.dir, id, credentialsFileName))
	if err != nil {
		return file, err
	}
	if err := json.Unmarshal(data, &file); err != nil {
		return file, fmt.Errorf("parsing credentials of account %s: %w", id, err)
	}
	return file, nil
}

func (s *Store) writeCredentialsFileLocked(id string, file credentialsFile) error {
	data, err := json.MarshalIndent(file, "", "  ")
	if err != nil {
		return err
	}
	return securefile.WritePrivate(filepath.Join(s.dir, id, credentialsFileName), append(data, '\n'))
}
