// Package announce carries CI's verdict on a commit to the hosts. CI signs an
// Announcement and publishes it to an ntfy topic; each daemon subscribes,
// verifies the signature, and switches without asking GitHub. The relay is
// untrusted: it can delay or drop announcements, never forge one.
package announce

import (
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

// signingContext, the FIPS 204 context string, separates these signatures from
// any other message signed with the same key.
const signingContext = "dotfiles-upgraded announcement v1\n"

// ML-DSA, unlike ed25519, is not forgeable with a quantum computer. CI signs
// once per commit, so the strongest parameter set costs only a few KiB per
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
	// the signature then covers what is built, not only its name.
	NarHash string `json:"narHash"`
	// Seq is the CI pipeline number, which grows with every pipeline the
	// repository starts. A host takes only an announcement with a higher Seq
	// than the last it took, so replaying an older one cannot roll it back.
	Seq  int64     `json:"seq"`
	Time time.Time `json:"time"`
}

type envelope struct {
	Payload string `json:"payload"`
	MLDSA   string `json:"mldsa"`
}

// Verifier holds the keys a host accepts. Any one of them verifies, so a
// rotation can list the old and new key together.
type Verifier []*mldsa.PublicKey

// ParseMLDSAPrivateKey decodes a base64 ML-DSA-87 seed (32 bytes).
func ParseMLDSAPrivateKey(b64 string) (*mldsa.PrivateKey, error) {
	seed, err := base64.StdEncoding.DecodeString(b64)
	if err != nil {
		return nil, fmt.Errorf("ML-DSA signing key is not base64: %w", err)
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

// Sign returns the message CI publishes for a.
func Sign(key *mldsa.PrivateKey, a Announcement) (string, error) {
	if err := a.validate(); err != nil {
		return "", err
	}
	payload, err := json.Marshal(a)
	if err != nil {
		return "", err
	}
	sig, err := key.Sign(nil, payload, mldsaOptions)
	if err != nil {
		return "", err
	}
	msg, err := json.Marshal(envelope{
		Payload: base64.StdEncoding.EncodeToString(payload),
		MLDSA:   base64.StdEncoding.EncodeToString(sig),
	})
	return string(msg), err
}

// Verify checks message's ML-DSA signature against v and returns the
// announcement it carries. Any other signature in the message, ed25519
// included, is ignored: it proves nothing against a quantum adversary.
func (v Verifier) Verify(message string) (Announcement, error) {
	var env envelope
	if err := json.Unmarshal([]byte(message), &env); err != nil {
		return Announcement{}, fmt.Errorf("not an announcement: %w", err)
	}
	payload, err := base64.StdEncoding.DecodeString(env.Payload)
	if err != nil {
		return Announcement{}, fmt.Errorf("payload is not base64: %w", err)
	}
	if env.MLDSA == "" {
		return Announcement{}, errors.New("no ML-DSA signature")
	}
	sig, err := base64.StdEncoding.DecodeString(env.MLDSA)
	if err != nil {
		return Announcement{}, fmt.Errorf("ML-DSA signature is not base64: %w", err)
	}
	if !v.verify(payload, sig) {
		return Announcement{}, errors.New("bad ML-DSA signature")
	}
	var a Announcement
	if err := json.Unmarshal(payload, &a); err != nil {
		return Announcement{}, fmt.Errorf("decode payload: %w", err)
	}
	return a, a.validate()
}

func (v Verifier) verify(payload, sig []byte) bool {
	for _, key := range v {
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
	case !narHashPattern.MatchString(a.NarHash):
		return fmt.Errorf("announcement narHash is not a sha256 SRI hash: %.64q", a.NarHash)
	case a.Seq <= 0:
		return fmt.Errorf("announcement seq %d is not positive", a.Seq)
	}
	return nil
}
