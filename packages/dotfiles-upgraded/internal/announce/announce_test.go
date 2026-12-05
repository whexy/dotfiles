package announce

import (
	"context"
	"crypto/ed25519"
	"crypto/mldsa"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

const sha = "1234567890123456789012345678901234567890"

func testKey(t *testing.T, fill byte) ed25519.PrivateKey {
	t.Helper()
	key, err := ParsePrivateKey(base64.StdEncoding.EncodeToString(bytesOf(fill, ed25519.SeedSize)))
	if err != nil {
		t.Fatal(err)
	}
	return key
}

func bytesOf(b byte, n int) []byte {
	out := make([]byte, n)
	for i := range out {
		out[i] = b
	}
	return out
}

func testMLDSAKey(t *testing.T, fill byte) *mldsa.PrivateKey {
	t.Helper()
	key, err := ParseMLDSAPrivateKey(base64.StdEncoding.EncodeToString(bytesOf(fill, mldsa.PrivateKeySize)))
	if err != nil {
		t.Fatal(err)
	}
	return key
}

func sign(t *testing.T, key ed25519.PrivateKey, a Announcement) string {
	t.Helper()
	return signWith(t, Signer{Ed25519: key}, a)
}

func signWith(t *testing.T, s Signer, a Announcement) string {
	t.Helper()
	msg, err := s.Sign(a)
	if err != nil {
		t.Fatal(err)
	}
	return msg
}

func edVerifier(key ed25519.PrivateKey) Verifier {
	return Verifier{Ed25519: key.Public().(ed25519.PublicKey)}
}

// retamper rewrites the payload of msg; its signatures stay as they were.
func retamper(t *testing.T, msg string, edit func(string) string) string {
	t.Helper()
	var env envelope
	if err := json.Unmarshal([]byte(msg), &env); err != nil {
		t.Fatal(err)
	}
	payload, _ := base64.StdEncoding.DecodeString(env.Payload)
	env.Payload = base64.StdEncoding.EncodeToString([]byte(edit(string(payload))))
	out, _ := json.Marshal(env)
	return string(out)
}

func TestVerify(t *testing.T) {
	key := testKey(t, 1)
	pub := key.Public().(ed25519.PublicKey)
	a := Announcement{Repo: "whexy/dotfiles", Ref: "master", Sha: sha, Seq: 7, Time: time.Unix(100, 0).UTC()}
	msg := sign(t, key, a)

	got, err := edVerifier(key).Verify(msg)
	if err != nil || got != a {
		t.Fatalf("Verify = %+v, %v; want %+v", got, err, a)
	}

	if _, err := edVerifier(testKey(t, 2)).Verify(msg); err == nil {
		t.Fatal("accepted a message signed with another key")
	}

	var env envelope
	json.Unmarshal([]byte(msg), &env)
	payload, _ := base64.StdEncoding.DecodeString(env.Payload)
	env.Payload = base64.StdEncoding.EncodeToString([]byte(strings.Replace(string(payload), `"seq":7`, `"seq":9`, 1)))
	tampered, _ := json.Marshal(env)
	if _, err := (Verifier{Ed25519: pub}).Verify(string(tampered)); err == nil {
		t.Fatal("accepted a tampered payload")
	}

	// A signature over the bare payload, without the context, is not valid.
	env.Payload = base64.StdEncoding.EncodeToString(payload)
	env.Signature = base64.StdEncoding.EncodeToString(ed25519.Sign(key, payload))
	bare, _ := json.Marshal(env)
	if _, err := (Verifier{Ed25519: pub}).Verify(string(bare)); err == nil {
		t.Fatal("accepted a signature made without the signing context")
	}
}

// While the fleet moves to ML-DSA, a host holding both keys takes an
// announcement signed with either or both, and every signature it carries
// must hold.
func TestVerifyDuringMove(t *testing.T) {
	ed, pq := testKey(t, 1), testMLDSAKey(t, 1)
	host := Verifier{Ed25519: ed.Public().(ed25519.PublicKey), MLDSA: []*mldsa.PublicKey{pq.PublicKey()}}
	a := Announcement{Repo: "whexy/dotfiles", Ref: "master", Sha: sha, Seq: 7, Time: time.Unix(100, 0).UTC(),
		NarHash: "sha256-Z/4DBd2hWZu4djjcUPH58qeMXGErCKcKJhR5DFQR040="}

	for name, signer := range map[string]Signer{
		"ed25519 only": {Ed25519: ed},
		"ML-DSA only":  {MLDSA: pq},
		"both":         {Ed25519: ed, MLDSA: pq},
	} {
		got, err := host.Verify(signWith(t, signer, a))
		if err != nil || got != a {
			t.Errorf("%s: Verify = %+v, %v; want %+v", name, got, err, a)
		}
	}

	// A valid ed25519 signature does not carry a forged ML-DSA one.
	forged := signWith(t, Signer{Ed25519: ed, MLDSA: testMLDSAKey(t, 2)}, a)
	if _, err := host.Verify(forged); err == nil {
		t.Error("accepted an ML-DSA signature from another key beside a valid ed25519 one")
	}
	tampered := retamper(t, signWith(t, Signer{MLDSA: pq}, a), func(p string) string {
		return strings.Replace(p, sha, strings.Repeat("f", 40), 1)
	})
	if _, err := host.Verify(tampered); err == nil {
		t.Error("accepted a tampered ML-DSA announcement")
	}
	if _, err := host.Verify(`{"payload":"e30="}`); err == nil {
		t.Error("accepted an unsigned announcement")
	}

	// Daemons from before ML-DSA read the ed25519 signature under its old
	// name and ignore the new field.
	var old struct{ Payload, Signature string }
	json.Unmarshal([]byte(signWith(t, Signer{Ed25519: ed, MLDSA: pq}, a)), &old)
	payload, _ := base64.StdEncoding.DecodeString(old.Payload)
	sig, _ := base64.StdEncoding.DecodeString(old.Signature)
	if !ed25519.Verify(ed.Public().(ed25519.PublicKey), append([]byte(signingContext), payload...), sig) {
		t.Error("an ed25519-only daemon cannot verify what CI signs with both keys")
	}
}

func TestVerifyMLDSA(t *testing.T) {
	pq, next := testMLDSAKey(t, 1), testMLDSAKey(t, 2)
	a := Announcement{Repo: "whexy/dotfiles", Ref: "master", Sha: sha, Seq: 7, Time: time.Unix(100, 0).UTC()}
	host := Verifier{MLDSA: []*mldsa.PublicKey{pq.PublicKey(), next.PublicKey()}}

	// A rotation lists the old and new key together; either verifies.
	for _, key := range []*mldsa.PrivateKey{pq, next} {
		if _, err := host.Verify(signWith(t, Signer{MLDSA: key}, a)); err != nil {
			t.Errorf("rejected a listed key: %v", err)
		}
	}
	if _, err := host.Verify(signWith(t, Signer{MLDSA: testMLDSAKey(t, 3)}, a)); err == nil {
		t.Error("accepted an unlisted key")
	}

	// The context separates these signatures from anything else the key signs.
	var env envelope
	json.Unmarshal([]byte(signWith(t, Signer{MLDSA: pq}, a)), &env)
	payload, _ := base64.StdEncoding.DecodeString(env.Payload)
	bare, _ := pq.Sign(nil, payload, nil)
	env.MLDSA = base64.StdEncoding.EncodeToString(bare)
	msg, _ := json.Marshal(env)
	if _, err := host.Verify(string(msg)); err == nil {
		t.Error("accepted an ML-DSA signature made without the signing context")
	}
}

// The relay must carry an announcement signed with both keys; ntfy's default
// message size limit is 4 KiB, so the relay raises it (clusters-work,
// docs/ntfy.md).
func TestMessageSize(t *testing.T) {
	a := Announcement{Repo: "whexy/dotfiles", Ref: "master", Sha: sha, Seq: 1 << 40, Time: time.Now().UTC(),
		NarHash: "sha256-Z/4DBd2hWZu4djjcUPH58qeMXGErCKcKJhR5DFQR040="}
	msg := signWith(t, Signer{Ed25519: testKey(t, 1), MLDSA: testMLDSAKey(t, 1)}, a)
	if len(msg) > 8<<10 {
		t.Fatalf("an announcement signed with both keys is %d bytes", len(msg))
	}
}

func TestSignRejectsInvalid(t *testing.T) {
	key := testKey(t, 1)
	for name, a := range map[string]Announcement{
		"short sha": {Repo: "r", Ref: "master", Sha: "abc", Seq: 1},
		"zero seq":  {Repo: "r", Ref: "master", Sha: sha},
		"no ref":    {Repo: "r", Sha: sha, Seq: 1},
		"nar hash":  {Repo: "r", Ref: "master", Sha: sha, Seq: 1, NarHash: "sha256-x&y"},
	} {
		if _, err := (Signer{Ed25519: key}).Sign(a); err == nil {
			t.Errorf("%s: signed", name)
		}
	}
}

func TestParseKeys(t *testing.T) {
	if _, err := ParsePrivateKey("not base64!"); err == nil {
		t.Error("accepted a non-base64 seed")
	}
	if _, err := ParsePrivateKey(base64.StdEncoding.EncodeToString(bytesOf(1, 31))); err == nil {
		t.Error("accepted a 31-byte seed")
	}
	if _, err := ParsePublicKey(base64.StdEncoding.EncodeToString(bytesOf(1, 33))); err == nil {
		t.Error("accepted a 33-byte public key")
	}
	if _, err := ParseMLDSAPrivateKey(base64.StdEncoding.EncodeToString(bytesOf(1, 31))); err == nil {
		t.Error("accepted a 31-byte ML-DSA seed")
	}
	pub := base64.StdEncoding.EncodeToString(testMLDSAKey(t, 1).PublicKey().Bytes())
	if keys, err := ParseMLDSAPublicKeys(pub + "," + pub); err != nil || len(keys) != 2 {
		t.Errorf("ParseMLDSAPublicKeys = %d keys, %v; want 2", len(keys), err)
	}
	if _, err := ParseMLDSAPublicKeys(pub + ","); err == nil {
		t.Error("accepted an empty ML-DSA public key")
	}
	seed, public, err := GenerateMLDSAKey()
	if err != nil {
		t.Fatal(err)
	}
	key, _ := ParseMLDSAPrivateKey(seed)
	if got := base64.StdEncoding.EncodeToString(key.PublicKey().Bytes()); got != public {
		t.Error("the generated public key is not the seed's")
	}
}

// relay serves an ntfy JSON stream: each connection gets the queued lines, then
// stays open until the test closes hold.
type relay struct {
	lines chan string
	hold  chan struct{}
}

func (r *relay) ServeHTTP(w http.ResponseWriter, req *http.Request) {
	if req.URL.Path != "/dotfiles-rollout/json" || req.URL.Query().Get("since") != "latest" {
		http.NotFound(w, req)
		return
	}
	flusher := w.(http.Flusher)
	fmt.Fprintln(w, `{"id":"o","event":"open","topic":"dotfiles-rollout"}`)
	flusher.Flush()
	for {
		select {
		case line := <-r.lines:
			fmt.Fprintln(w, line)
			flusher.Flush()
		case <-r.hold:
			return
		case <-req.Context().Done():
			return
		}
	}
}

func messageLine(msg string) string {
	raw, _ := json.Marshal(map[string]string{"id": "m", "event": "message", "topic": "dotfiles-rollout", "message": msg})
	return string(raw)
}

func waitFor(t *testing.T, what string, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for !cond() {
		if time.Now().After(deadline) {
			t.Fatalf("timed out waiting for %s", what)
		}
		time.Sleep(5 * time.Millisecond)
	}
}

func TestSubscriber(t *testing.T) {
	key := testKey(t, 1)
	r := &relay{lines: make(chan string, 16), hold: make(chan struct{})}
	server := httptest.NewServer(r)
	defer server.Close()

	sub := NewSubscriber(server.URL+"/dotfiles-rollout/", edVerifier(key), "whexy/dotfiles", "master",
		slog.New(slog.NewTextHandler(io.Discard, nil)))
	sub.Grace = 0
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go sub.Run(ctx)

	waitFor(t, "connection", func() bool { return sub.Healthy() && sub.Status().Connected })
	if _, ok := sub.Take(); ok {
		t.Fatal("announcement before any message")
	}

	announced := Announcement{Repo: "whexy/dotfiles", Ref: "master", Sha: sha, Seq: 5}
	r.lines <- `{"id":"k","event":"keepalive"}`
	r.lines <- messageLine(sign(t, testKey(t, 2), Announcement{Repo: "whexy/dotfiles", Ref: "master", Sha: sha, Seq: 99}))
	r.lines <- messageLine(sign(t, key, Announcement{Repo: "whexy/dotfiles", Ref: "other", Sha: sha, Seq: 98}))
	r.lines <- messageLine(sign(t, key, Announcement{Repo: "whexy/dotfiles", Ref: "master", Sha: sha, Seq: 4}))
	r.lines <- messageLine(sign(t, key, announced))
	r.lines <- messageLine(sign(t, key, Announcement{Repo: "whexy/dotfiles", Ref: "master", Sha: sha, Seq: 3}))

	select {
	case <-sub.Wake():
	case <-time.After(5 * time.Second):
		t.Fatal("no wake for an announcement")
	}
	waitFor(t, "every line", func() bool { return len(r.lines) == 0 })
	time.Sleep(50 * time.Millisecond)
	got, ok := sub.Take()
	if !ok || got.Seq != 5 {
		t.Fatalf("Take = %+v, %v; want the seq 5 announcement", got, ok)
	}
	if _, ok := sub.Take(); ok {
		t.Fatal("the same announcement was taken twice")
	}
	if sub.Status().LastEventAt == nil {
		t.Fatal("no event time recorded")
	}

	// The relay goes away: the stream turns unhealthy once it stays down
	// past Grace, and the engine is woken to poll GitHub.
	close(r.hold)
	waitFor(t, "disconnect", func() bool { return !sub.Status().Connected })
	server.Close()
	select {
	case <-sub.Wake():
	case <-time.After(10 * time.Second):
		t.Fatal("no wake when the stream turned unhealthy")
	}
	if sub.Healthy() {
		t.Fatal("still healthy past the grace period")
	}
}

func TestPublish(t *testing.T) {
	var gotAuth, gotBody string
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotAuth = r.Header.Get("Authorization")
		body, _ := io.ReadAll(r.Body)
		gotBody = string(body)
		if gotAuth != "Bearer tk_ok" {
			http.Error(w, `{"code":40301}`, http.StatusForbidden)
		}
	}))
	defer server.Close()

	if err := Publish(context.Background(), server.Client(), server.URL+"/dotfiles-rollout", "tk_ok", "hello"); err != nil {
		t.Fatal(err)
	}
	if gotBody != "hello" {
		t.Fatalf("body = %q", gotBody)
	}
	if err := Publish(context.Background(), server.Client(), server.URL+"/dotfiles-rollout", "tk_bad", "hello"); err == nil || !strings.Contains(err.Error(), "403") {
		t.Fatalf("err = %v, want the 403", err)
	}
}
