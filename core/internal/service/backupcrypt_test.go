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
