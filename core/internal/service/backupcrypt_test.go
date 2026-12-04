package service

import (
	"bytes"
	"errors"
	"testing"
)

// An encrypted backup opens with its passphrase alone, and any change to
// it is caught.
func TestBackupEncryptionRoundTrip(t *testing.T) {
	plain := []byte("PK\x03\x04 a zip with refresh_token inside")
	sealed, err := encryptBackup(plain, "correct horse battery")
	if err != nil {
		t.Fatal(err)
	}
	if !isEncryptedBackup(sealed) || bytes.Contains(sealed, []byte("refresh_token")) {
		t.Fatal("not sealed")
	}
	got, err := decryptBackup(sealed, "correct horse battery")
	if err != nil || !bytes.Equal(got, plain) {
		t.Fatalf("round trip: %q %v", got, err)
	}
	if _, err := decryptBackup(sealed, "wrong horse battery"); !errors.Is(err, errBackupPassphrase) {
		t.Fatalf("wrong passphrase: %v", err)
	}
	if _, err := decryptBackup(sealed, ""); !errors.Is(err, errBackupNeedsPassphrase) {
		t.Fatalf("no passphrase: %v", err)
	}
	for _, at := range []int{len(backupMagic) + 5, backupHeaderSize - 1, backupHeaderSize, len(sealed) - 1} {
		damaged := bytes.Clone(sealed)
		damaged[at] ^= 1
		if _, err := decryptBackup(damaged, "correct horse battery"); !errors.Is(err, errBackupPassphrase) {
			t.Fatalf("byte %d changed: %v", at, err)
		}
	}
	if _, err := decryptBackup(sealed[:backupHeaderSize+3], "correct horse battery"); !errors.Is(err, errBackupPassphrase) {
		t.Fatalf("cut short: %v", err)
	}
	// Two files of the same backup differ (salt and nonce).
	again, _ := encryptBackup(plain, "correct horse battery")
	if bytes.Equal(again, sealed) {
		t.Fatal("same output twice")
	}
}

// A short passphrase is refused, and a file asking scrypt for too much
// memory is not opened.
func TestBackupEncryptionLimits(t *testing.T) {
	if _, err := encryptBackup([]byte("x"), "1234567"); err == nil {
		t.Fatal("a 7-character passphrase was taken")
	}
	if _, err := encryptBackup([]byte("x"), "رمز‌عبور‌خوب"); err != nil {
		t.Fatalf("a Persian passphrase: %v", err)
	}
	sealed, _ := encryptBackup([]byte("x"), "correct horse battery")
	sealed[len(backupMagic)+1] = backupMaxLogN + 1
	if _, err := decryptBackup(sealed, "correct horse battery"); err == nil || errors.Is(err, errBackupPassphrase) {
		t.Fatalf("an expensive file: %v", err)
	}
}

// A plain backup passes through openBackupData untouched.
func TestOpenBackupDataPlain(t *testing.T) {
	zip := []byte("PK\x03\x04...")
	got, err := openBackupData(zip, "")
	if err != nil || !bytes.Equal(got, zip) {
		t.Fatalf("%q %v", got, err)
	}
}

// A file's scrypt parameters are bounded together, not one by one: each in
// its range could still ask for 4 GiB (logN 20, r 32) and crash the phone
// before the passphrase was even checked.
func TestBackupCostBound(t *testing.T) {
	if !backupCostAllowed(backupScryptLogN, backupScryptR, backupScryptP) {
		t.Fatal("the app's own parameters are refused")
	}
	for _, c := range []struct{ logN, r, p int }{
		{20, 32, 1}, // 4 GiB
		{20, 8, 1},  // 1 GiB
		{17, 8, 1},  // 128 MiB: allowed alone ...
		{18, 8, 1},  // 256 MiB
		{15, 32, 1}, // 128 MiB ...
		{17, 8, 16}, // ... but not 16 times
		{9, 8, 1},
		{15, 0, 1},
		{15, 8, 0},
	} {
		allowed := backupCostAllowed(c.logN, c.r, c.p)
		want := c == struct{ logN, r, p int }{17, 8, 1} || c == struct{ logN, r, p int }{15, 32, 1}
		if allowed != want {
			t.Errorf("logN=%d r=%d p=%d: allowed=%v, want %v", c.logN, c.r, c.p, allowed, want)
		}
	}
	// A file asking for 4 GiB is refused as damaged, before scrypt runs.
	sealed, _ := encryptBackup([]byte("x"), "correct horse battery")
	i := len(backupMagic)
	sealed[i+1], sealed[i+2] = 20, 32
	if _, err := decryptBackup(sealed, "correct horse battery"); err == nil || errors.Is(err, errBackupPassphrase) {
		t.Fatalf("a 4 GiB file: %v", err)
	}
}
