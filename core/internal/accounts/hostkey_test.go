package accounts

import (
	"bytes"
	"encoding/hex"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/arshia8058/ArshiaVPN/core/internal/fxa"
)

// hostKeyFor and clearHostKey keep the package-wide key from leaking between
// tests, which run in one process.
func hostKeyFor(t *testing.T, seed byte) []byte {
	t.Helper()
	key := bytes.Repeat([]byte{seed}, 32)
	if err := UseHostKey(key); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		hostKeyMu.Lock()
		hostKey = nil
		hostKeyMu.Unlock()
	})
	return key
}

// TestHostKeyEncryptsAndTheKeyFileCannotRead pins the point of the host key:
// a password stored with it is not readable with the folder's key file alone,
// which is what a backup or a copy of the folder gives an attacker.
func TestHostKeyEncryptsAndTheKeyFileCannotRead(t *testing.T) {
	dir := t.TempDir()
	store, err := OpenStore(dir)
	if err != nil {
		t.Fatal(err)
	}
	acc, _, err := store.Add("user@example.com", &fxa.SavedTokens{AccessToken: "a1", RefreshToken: "r1", ObtainedAt: time.Now(), ExpiresIn: 3600}, time.Now())
	if err != nil {
		t.Fatal(err)
	}
	hostKeyFor(t, 7)
	const secret = "correct horse battery staple"
	if err := store.SetPassword(acc.ID, secret); err != nil {
		t.Fatal(err)
	}
	if got, err := store.Password(acc.ID); err != nil || got != secret {
		t.Fatalf("password with the host key: %q %v", got, err)
	}
	// No key file is made when the host gives a key.
	if _, err := os.Stat(filepath.Join(dir, "accounts", secretKeyFileName)); !os.IsNotExist(err) {
		t.Fatalf("a key file was written beside the accounts: %v", err)
	}
	// The ciphertext alone, with a key file made here, does not open.
	other := bytes.Repeat([]byte{9}, 32)
	if err := os.WriteFile(filepath.Join(dir, "accounts", secretKeyFileName), []byte(hex.EncodeToString(other)+"\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	hostKeyMu.Lock()
	hostKey = nil
	hostKeyMu.Unlock()
	if _, err := store.Password(acc.ID); err == nil {
		t.Fatal("the key file must not decrypt a password written under the host key")
	}
	raw, err := os.ReadFile(filepath.Join(dir, "accounts", acc.ID, "credentials.json"))
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(raw), secret) {
		t.Fatalf("the password is in the clear:\\n%s", raw)
	}
}

// TestHostKeyReEncryptsAPasswordWrittenUnderTheKeyFile is the upgrade path: an
// account stored before the host gave a key must keep working, and be kept
// under the host's key afterwards.
func TestHostKeyReEncryptsAPasswordWrittenUnderTheKeyFile(t *testing.T) {
	dir := t.TempDir()
	store, err := OpenStore(dir)
	if err != nil {
		t.Fatal(err)
	}
	acc, _, err := store.Add("user@example.com", &fxa.SavedTokens{AccessToken: "a1", RefreshToken: "r1", ObtainedAt: time.Now(), ExpiresIn: 3600}, time.Now())
	if err != nil {
		t.Fatal(err)
	}
	const secret = "old password"
	if err := store.SetPassword(acc.ID, secret); err != nil { // under the key file
		t.Fatal(err)
	}
	legacy, err := readSecretKey(filepath.Join(dir, "accounts", secretKeyFileName))
	if err != nil {
		t.Fatal(err)
	}
	before, err := os.ReadFile(filepath.Join(dir, "accounts", acc.ID, "credentials.json"))
	if err != nil {
		t.Fatal(err)
	}

	hostKeyFor(t, 11)
	if got, err := store.Password(acc.ID); err != nil || got != secret {
		t.Fatalf("password after the host key arrived: %q %v", got, err)
	}
	after, err := os.ReadFile(filepath.Join(dir, "accounts", acc.ID, "credentials.json"))
	if err != nil {
		t.Fatal(err)
	}
	if bytes.Equal(before, after) {
		t.Fatal("the password was not re-encrypted under the host key")
	}
	// The re-encrypted one opens with the host key and not with the file key.
	hostKeyMu.Lock()
	hostKey = nil
	hostKeyMu.Unlock()
	if _, err := store.Password(acc.ID); err == nil {
		t.Fatal("after re-encryption the key file must not open the password")
	}
	_ = legacy
	hostKeyFor(t, 11)
	if got, err := store.Password(acc.ID); err != nil || got != secret {
		t.Fatalf("password under the host key again: %q %v", got, err)
	}
}

// TestUseHostKeyRejectsAShortKey keeps a truncated seed from silently
// becoming a key.
func TestUseHostKeyRejectsAShortKey(t *testing.T) {
	if err := UseHostKey(make([]byte, 16)); err == nil {
		t.Fatal("a 16-byte key was accepted")
	}
	if currentHostKey() != nil {
		t.Fatal("a rejected key was kept")
	}
}

// TestUpgradeFrom220KeepsTheSignIn is the 2.2.0 -> 2.3.x update as the phone
// sees it: an account written by 2.2.0 (tokens, and a password under the key
// file), then a new app that hands the core its keystore seed before it opens
// the store. The account stays signed in with the same tokens, the password
// still reads (and moves under the host key), and a later start reads it again.
func TestUpgradeFrom220KeepsTheSignIn(t *testing.T) {
	dir := t.TempDir()
	old, err := OpenStore(dir)
	if err != nil {
		t.Fatal(err)
	}
	tokens := &fxa.SavedTokens{AccessToken: "a-220", RefreshToken: "r-220", ObtainedAt: time.Now(), ExpiresIn: 3600}
	acc, _, err := old.Add("user@example.com", tokens, time.Now())
	if err != nil {
		t.Fatal(err)
	}
	if err := old.SetPassword(acc.ID, "pw-220"); err != nil {
		t.Fatal(err)
	}

	hostKeyFor(t, 42) // 2.3.x: SetSecretSeed before Start
	for start := range 2 {
		store, err := OpenStore(dir)
		if err != nil {
			t.Fatal(err)
		}
		list, err := store.List()
		if err != nil || len(list) != 1 || list[0].ID != acc.ID {
			t.Fatalf("start %d: accounts %v %v", start, list, err)
		}
		creds, err := store.Credentials(acc.ID)
		if err != nil || creds.RefreshToken != "r-220" || creds.AccessToken != "a-220" {
			t.Fatalf("start %d: tokens %+v %v", start, creds, err)
		}
		if !store.HasPassword(acc.ID) {
			t.Fatalf("start %d: the password is gone", start)
		}
		if got, err := store.Password(acc.ID); err != nil || got != "pw-220" {
			t.Fatalf("start %d: password %q %v", start, got, err)
		}
	}
}
