// Package announce carries CI's verdict on a commit to the hosts. CI signs an
// Announcement and publishes it to an ntfy topic; each daemon subscribes,
// verifies the signature, and switches without asking GitHub. The relay is
// untrusted: it can delay or drop announcements, never forge one.
package announce

import (
	"crypto/ed25519"
	"crypto/mldsa"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"regexp"
	"strings"
	"time"

	"dotfiles-upgraded/internal/commit"
)

// signingContext separates these signatures from any other message signed with
// the same key: ed25519 signs it as a prefix of the payload, ML-DSA as its
// FIPS 204 context string.
const signingContext = "dotfiles-upgraded announcement v1\n"

// ML-DSA replaces ed25519, which a quantum computer can forge. CI signs once
// per commit, so the strongest parameter set costs only a few KiB per
// announcement.
var mldsaParams = mldsa.MLDSA87()

var mldsaOptions = &mldsa.Options{Context: signingContext}

// narHashPattern is the SRI form Nix prints for a source tree's NAR hash.
var narHashPattern = regexp.MustCompile(`^sha256-[A-Za-z0-9+/]{43}=$`)

// Announcement says that Sha, the tip of Ref in Repo, passed CI.
type Announcement struct {
	Repo string `json:"repo"`
	Ref  string `json:"ref"`
	Sha  string `json:"sha"`
	// NarHash is the NAR hash of Sha's source tree. The host pins its fetch
	// to it, so a forged download of the commit fails instead of building:
	// the signature then covers what is built, not only its name. Empty in
	// announcements from before CI sent it.
	NarHash string `json:"narHash,omitempty"`
	// Seq is the CI pipeline number, which grows with every pipeline the
	// repository starts. A host takes only an announcement with a higher Seq
	// than the last it took, so replaying an older one cannot roll it back.
	Seq  int64     `json:"seq"`
	Time time.Time `json:"time"`
}

// envelope keeps the ed25519 signature under the name daemons from before
// ML-DSA read, so they still take what CI signs with both.
type envelope struct {
	Payload   string `json:"payload"`
	Signature string `json:"signature,omitempty"`
	MLDSA     string `json:"mldsa,omitempty"`
}

// Signer holds CI's signing keys; a nil key does not sign.
type Signer struct {
	Ed25519 ed25519.PrivateKey
	MLDSA   *mldsa.PrivateKey
}

// Verifier holds the keys a host accepts. ed25519 is optional; any one of the
// ML-DSA keys verifies, so a rotation can list the old and new key together.
type Verifier struct {
	Ed25519 ed25519.PublicKey
	MLDSA   []*mldsa.PublicKey
}

func decodeSeed(b64, what string) ([]byte, error) {
	seed, err := base64.StdEncoding.DecodeString(b64)
	if err != nil {
		return nil, fmt.Errorf("%s is not base64: %w", what, err)
	}
	return seed, nil
}

// ParsePrivateKey decodes a base64 ed25519 seed (32 bytes).
func ParsePrivateKey(b64 string) (ed25519.PrivateKey, error) {
	seed, err := decodeSeed(b64, "signing key")
	if err != nil {
		return nil, err
	}
	if len(seed) != ed25519.SeedSize {
		return nil, fmt.Errorf("signing key is %d bytes, want a %d-byte ed25519 seed", len(seed), ed25519.SeedSize)
	}
	return ed25519.NewKeyFromSeed(seed), nil
}

// ParsePublicKey decodes a base64 ed25519 public key (32 bytes).
func ParsePublicKey(b64 string) (ed25519.PublicKey, error) {
	raw, err := base64.StdEncoding.DecodeString(b64)
	if err != nil {
		return nil, fmt.Errorf("public key is not base64: %w", err)
	}
	if len(raw) != ed25519.PublicKeySize {
		return nil, fmt.Errorf("public key is %d bytes, want %d", len(raw), ed25519.PublicKeySize)
	}
	return ed25519.PublicKey(raw), nil
}

// ParseMLDSAPrivateKey decodes a base64 ML-DSA-87 seed (32 bytes).
func ParseMLDSAPrivateKey(b64 string) (*mldsa.PrivateKey, error) {
	seed, err := decodeSeed(b64, "ML-DSA signing key")
	if err != nil {
		return nil, err
	}
	key, err := mldsa.NewPrivateKey(mldsaParams, seed)
	if err != nil {
		return nil, fmt.Errorf("ML-DSA signing key: %w", err)
	}
	return key, nil
}

// ParseMLDSAPublicKeys decodes a comma-separated list of base64 ML-DSA-87
// public keys.
func ParseMLDSAPublicKeys(list string) ([]*mldsa.PublicKey, error) {
	var keys []*mldsa.PublicKey
	for _, b64 := range strings.Split(list, ",") {
		raw, err := base64.StdEncoding.DecodeString(b64)
		if err != nil {
			return nil, fmt.Errorf("ML-DSA public key is not base64: %w", err)
		}
		key, err := mldsa.NewPublicKey(mldsaParams, raw)
		if err != nil {
			return nil, fmt.Errorf("ML-DSA public key: %w", err)
		}
		keys = append(keys, key)
	}
	return keys, nil
}

// GenerateMLDSAKey returns a new ML-DSA-87 key as its base64 seed and public key.
func GenerateMLDSAKey() (seed, public string, err error) {
	key, err := mldsa.GenerateKey(mldsaParams)
	if err != nil {
		return "", "", err
	}
	return base64.StdEncoding.EncodeToString(key.Bytes()),
		base64.StdEncoding.EncodeToString(key.PublicKey().Bytes()), nil
}

// Sign returns the message CI publishes for a, signed with every key s holds.
func (s Signer) Sign(a Announcement) (string, error) {
	if s.Ed25519 == nil && s.MLDSA == nil {
		return "", errors.New("no signing key")
	}
	if err := a.validate(); err != nil {
		return "", err
	}
	payload, err := json.Marshal(a)
	if err != nil {
		return "", err
	}
	env := envelope{Payload: base64.StdEncoding.EncodeToString(payload)}
	if s.Ed25519 != nil {
		sig := ed25519.Sign(s.Ed25519, append([]byte(signingContext), payload...))
		env.Signature = base64.StdEncoding.EncodeToString(sig)
	}
	if s.MLDSA != nil {
		sig, err := s.MLDSA.Sign(nil, payload, mldsaOptions)
		if err != nil {
			return "", err
		}
		env.MLDSA = base64.StdEncoding.EncodeToString(sig)
	}
	msg, err := json.Marshal(env)
	return string(msg), err
}

// Verify checks message and returns the announcement it carries. Every
// signature the message carries for a key v holds must be valid, and at least
// one must be present: a valid ed25519 signature does not excuse a forged
// ML-DSA one.
func (v Verifier) Verify(message string) (Announcement, error) {
	var env envelope
	if err := json.Unmarshal([]byte(message), &env); err != nil {
		return Announcement{}, fmt.Errorf("not an announcement: %w", err)
	}
	payload, err := base64.StdEncoding.DecodeString(env.Payload)
	if err != nil {
		return Announcement{}, fmt.Errorf("payload is not base64: %w", err)
	}
	verified := false
	if v.Ed25519 != nil && env.Signature != "" {
		sig, err := base64.StdEncoding.DecodeString(env.Signature)
		if err != nil {
			return Announcement{}, fmt.Errorf("signature is not base64: %w", err)
		}
		if !ed25519.Verify(v.Ed25519, append([]byte(signingContext), payload...), sig) {
			return Announcement{}, errors.New("bad ed25519 signature")
		}
		verified = true
	}
	if len(v.MLDSA) > 0 && env.MLDSA != "" {
		sig, err := base64.StdEncoding.DecodeString(env.MLDSA)
		if err != nil {
			return Announcement{}, fmt.Errorf("ML-DSA signature is not base64: %w", err)
		}
		if !verifyMLDSA(v.MLDSA, payload, sig) {
			return Announcement{}, errors.New("bad ML-DSA signature")
		}
		verified = true
	}
	if !verified {
		return Announcement{}, errors.New("no signature this host accepts")
	}
	var a Announcement
	if err := json.Unmarshal(payload, &a); err != nil {
		return Announcement{}, fmt.Errorf("decode payload: %w", err)
	}
	return a, a.validate()
}

func verifyMLDSA(keys []*mldsa.PublicKey, payload, sig []byte) bool {
	for _, key := range keys {
		if mldsa.Verify(key, payload, sig, mldsaOptions) == nil {
			return true
		}
	}
	return false
}

func (a Announcement) validate() error {
	switch {
	case a.Repo == "" || a.Ref == "":
		return errors.New("announcement names no repository or ref")
	// The sha ends up in the flake ref the host builds.
	case !commit.IsObjectID(a.Sha):
		return fmt.Errorf("announcement sha is not a commit: %.64q", a.Sha)
	// So does the NAR hash.
	case a.NarHash != "" && !narHashPattern.MatchString(a.NarHash):
		return fmt.Errorf("announcement narHash is not a sha256 SRI hash: %.64q", a.NarHash)
	case a.Seq <= 0:
		return fmt.Errorf("announcement seq %d is not positive", a.Seq)
	}
	return nil
}
