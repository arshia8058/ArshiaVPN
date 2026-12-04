package service

import (
	"bytes"
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"errors"
	"fmt"
	"unicode/utf8"

	"golang.org/x/crypto/scrypt"
)

// An encrypted backup (security audit M2): the backup's zip file sealed with
// AES-256-GCM under a key derived from a passphrase the user types, with
// scrypt. The zip holds the accounts' sign-in (refresh) tokens, so a file
// left in Downloads or sent over a messenger must be useless without the
// passphrase. Backups made before this (plain zip files) are still taken in.
//
// Layout (all of it is the GCM's additional data up to the ciphertext, so
// no header byte can be changed unnoticed):
//
//	magic   8 bytes  "AVPNBAK1"
//	kdf     1 byte   1 = scrypt
//	logN    1 byte   scrypt N = 1<<logN
//	r       1 byte
//	p       1 byte
//	salt   16 bytes
//	nonce  12 bytes
//	ciphertext + 16-byte GCM tag
//
// The library used is golang.org/x/crypto/scrypt, already a dependency of
// the core (go.mod), and the standard library's AES-GCM.

const (
	backupMagic     = "AVPNBAK1"
	backupKDFScrypt = 1
	// scrypt's cost: N=2^15, r=8, p=1 (32 MiB, a fraction of a second on a
	// phone), the parameters recommended for interactive use.
	backupScryptLogN = 15
	backupScryptR    = 8
	backupScryptP    = 1
	// backupMaxLogN, backupMaxMemory and backupMaxWork bound what a file
	// may ask for when it is opened, so a crafted file cannot make the phone
	// spend gigabytes (scrypt takes 128*r*N bytes: logN 20 with r 32 alone
	// was 4 GiB) or minutes. The memory is 4 times what a backup made here
	// needs, the work 16 times.
	backupMaxLogN    = 20
	backupMaxMemory  = 128 << 20
	backupMaxWork    = 16 * 128 * backupScryptR << backupScryptLogN
	backupSaltSize   = 16
	backupHeaderSize = len(backupMagic) + 4 + backupSaltSize + 12
	// minBackupPassphrase is the shortest passphrase taken, in characters.
	minBackupPassphrase = 8
)

var (
	// errBackupPassphrase is a wrong passphrase, or a damaged file: GCM
	// cannot tell them apart.
	errBackupPassphrase = errors.New("the passphrase is wrong, or the backup file is damaged")
	// errBackupNeedsPassphrase is an encrypted backup opened without one.
	errBackupNeedsPassphrase = errors.New("this backup is encrypted; enter its passphrase")
)

// isEncryptedBackup reports whether data is an encrypted backup.
func isEncryptedBackup(data []byte) bool {
	return bytes.HasPrefix(data, []byte(backupMagic))
}

// checkBackupPassphrase refuses a passphrase too short to protect tokens.
func checkBackupPassphrase(passphrase string) error {
	if utf8.RuneCountInString(passphrase) < minBackupPassphrase {
		return fmt.Errorf("the passphrase must be at least %d characters", minBackupPassphrase)
	}
	return nil
}

// backupCostAllowed reports whether scrypt parameters read from a file are
// within what the app opens: each in its range, and the memory (128*r*N
// bytes) and the work (p times that) within backupMaxMemory and
// backupMaxWork.
func backupCostAllowed(logN, r, p int) bool {
	if logN < 10 || logN > backupMaxLogN || r < 1 || r > 32 || p < 1 || p > 16 {
		return false
	}
	memory := int64(128*r) << logN
	return memory <= backupMaxMemory && int64(p)*memory <= backupMaxWork
}

func backupKey(passphrase string, salt []byte, logN, r, p int) ([]byte, error) {
	return scrypt.Key([]byte(passphrase), salt, 1<<logN, r, p, 32)
}

// encryptBackup seals plain (a backup's zip) under passphrase.
func encryptBackup(plain []byte, passphrase string) ([]byte, error) {
	if err := checkBackupPassphrase(passphrase); err != nil {
		return nil, err
	}
	header := make([]byte, backupHeaderSize)
	copy(header, backupMagic)
	i := len(backupMagic)
	header[i], header[i+1], header[i+2], header[i+3] = backupKDFScrypt, backupScryptLogN, backupScryptR, backupScryptP
	salt := header[i+4 : i+4+backupSaltSize]
	nonce := header[i+4+backupSaltSize:]
	if _, err := rand.Read(salt); err != nil {
		return nil, err
	}
	if _, err := rand.Read(nonce); err != nil {
		return nil, err
	}
	key, err := backupKey(passphrase, salt, backupScryptLogN, backupScryptR, backupScryptP)
	if err != nil {
		return nil, err
	}
	aead, err := newBackupAEAD(key)
	if err != nil {
		return nil, err
	}
	return aead.Seal(header, nonce, plain, header), nil
}

// decryptBackup opens an encrypted backup with passphrase.
func decryptBackup(data []byte, passphrase string) ([]byte, error) {
	if !isEncryptedBackup(data) {
		return nil, errors.New("this is not an encrypted backup")
	}
	if passphrase == "" {
		return nil, errBackupNeedsPassphrase
	}
	if len(data) < backupHeaderSize+16 {
		return nil, errBackupPassphrase
	}
	header := data[:backupHeaderSize]
	i := len(backupMagic)
	kdf, logN, r, p := header[i], int(header[i+1]), int(header[i+2]), int(header[i+3])
	if kdf != backupKDFScrypt || !backupCostAllowed(logN, r, p) {
		return nil, errors.New("this backup was made by a newer version of the app, or is damaged")
	}
	salt := header[i+4 : i+4+backupSaltSize]
	nonce := header[i+4+backupSaltSize:]
	key, err := backupKey(passphrase, salt, logN, r, p)
	if err != nil {
		return nil, err
	}
	aead, err := newBackupAEAD(key)
	if err != nil {
		return nil, err
	}
	plain, err := aead.Open(nil, nonce, data[backupHeaderSize:], header)
	if err != nil {
		return nil, errBackupPassphrase
	}
	return plain, nil
}

func newBackupAEAD(key []byte) (cipher.AEAD, error) {
	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, err
	}
	return cipher.NewGCM(block)
}

// openBackupData is a backup's zip: data itself for a plain (older) backup,
// or data decrypted with passphrase.
func openBackupData(data []byte, passphrase string) ([]byte, error) {
	if !isEncryptedBackup(data) {
		return data, nil
	}
	return decryptBackup(data, passphrase)
}
