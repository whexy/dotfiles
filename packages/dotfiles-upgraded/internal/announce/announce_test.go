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

const (
	sha     = "1234567890123456789012345678901234567890"
	narHash = "sha256-Z/4DBd2hWZu4djjcUPH58qeMXGErCKcKJhR5DFQR040="
)

func bytesOf(b byte, n int) []byte {
	out := make([]byte, n)
	for i := range out {
		out[i] = b
	}
	return out
}

func testKey(t *testing.T, fill byte) *mldsa.PrivateKey {
	t.Helper()
	key, err := ParseMLDSAPrivateKey(base64.StdEncoding.EncodeToString(bytesOf(fill, mldsa.PrivateKeySize)))
	if err != nil {
		t.Fatal(err)
	}
	return key
}

func verifier(keys ...*mldsa.PrivateKey) Verifier {
	var v Verifier
	for _, key := range keys {
		v = append(v, key.PublicKey())
	}
	return v
}

func sign(t *testing.T, key *mldsa.PrivateKey, a Announcement) string {
	t.Helper()
	msg, err := Sign(key, a)
	if err != nil {
		t.Fatal(err)
	}
	return msg
}

func announcement(seq int64) Announcement {
	return Announcement{Repo: "whexy/dotfiles", Ref: "master", Sha: sha, NarHash: narHash, Seq: seq, Time: time.Unix(100, 0).UTC()}
}

func TestVerify(t *testing.T) {
	key := testKey(t, 1)
	a := announcement(7)
	msg := sign(t, key, a)

	got, err := verifier(key).Verify(msg)
	if err != nil || got != a {
		t.Fatalf("Verify = %+v, %v; want %+v", got, err, a)
	}
	if _, err := verifier(testKey(t, 2)).Verify(msg); err == nil {
		t.Fatal("accepted a message signed with another key")
	}

	// A rotation lists the old and new key together; either verifies.
	if _, err := verifier(testKey(t, 2), key).Verify(msg); err != nil {
		t.Fatalf("rejected a listed key: %v", err)
	}

	var env envelope
	json.Unmarshal([]byte(msg), &env)
	payload, _ := base64.StdEncoding.DecodeString(env.Payload)
	for name, edit := range map[string]func(string) string{
		"seq": func(p string) string { return strings.Replace(p, `"seq":7`, `"seq":9`, 1) },
		"sha": func(p string) string { return strings.Replace(p, sha, strings.Repeat("f", 40), 1) },
		"narHash": func(p string) string {
			return strings.Replace(p, narHash, "sha256-Y/4DBd2hWZu4djjcUPH58qeMXGErCKcKJhR5DFQR040=", 1)
		},
	} {
		tampered := env
		tampered.Payload = base64.StdEncoding.EncodeToString([]byte(edit(string(payload))))
		raw, _ := json.Marshal(tampered)
		if _, err := verifier(key).Verify(string(raw)); err == nil {
			t.Errorf("accepted a tampered %s", name)
		}
	}

	// The context separates these signatures from anything else the key signs.
	bare, _ := key.Sign(nil, payload, nil)
	withoutContext := env
	withoutContext.MLDSA = base64.StdEncoding.EncodeToString(bare)
	raw, _ := json.Marshal(withoutContext)
	if _, err := verifier(key).Verify(string(raw)); err == nil {
		t.Fatal("accepted a signature made without the signing context")
	}
}

// ed25519 proves nothing against a quantum adversary, so a message signed with
// it alone is refused, however valid the signature.
func TestVerifyIgnoresEd25519(t *testing.T) {
	ed := ed25519.NewKeyFromSeed(bytesOf(1, ed25519.SeedSize))
	payload, _ := json.Marshal(announcement(7))
	sig := ed25519.Sign(ed, append([]byte(signingContext), payload...))
	msg, _ := json.Marshal(map[string]string{
		"payload":   base64.StdEncoding.EncodeToString(payload),
		"signature": base64.StdEncoding.EncodeToString(sig),
	})
	if _, err := verifier(testKey(t, 1)).Verify(string(msg)); err == nil {
		t.Fatal("accepted an ed25519-only announcement")
	}
}

func TestSignRejectsInvalid(t *testing.T) {
	key := testKey(t, 1)
	for name, a := range map[string]Announcement{
		"short sha":   {Repo: "r", Ref: "master", Sha: "abc", NarHash: narHash, Seq: 1},
		"zero seq":    {Repo: "r", Ref: "master", Sha: sha, NarHash: narHash},
		"no ref":      {Repo: "r", Sha: sha, NarHash: narHash, Seq: 1},
		"no nar hash": {Repo: "r", Ref: "master", Sha: sha, Seq: 1},
		"nar hash":    {Repo: "r", Ref: "master", Sha: sha, Seq: 1, NarHash: "sha256-x&y"},
	} {
		if _, err := Sign(key, a); err == nil {
			t.Errorf("%s: signed", name)
		}
	}
}

func TestParseKeys(t *testing.T) {
	if _, err := ParseMLDSAPrivateKey("not base64!"); err == nil {
		t.Error("accepted a non-base64 seed")
	}
	if _, err := ParseMLDSAPrivateKey(base64.StdEncoding.EncodeToString(bytesOf(1, 31))); err == nil {
		t.Error("accepted a 31-byte seed")
	}
	pub := base64.StdEncoding.EncodeToString(testKey(t, 1).PublicKey().Bytes())
	if keys, err := ParseMLDSAPublicKeys(pub + "," + pub); err != nil || len(keys) != 2 {
		t.Errorf("ParseMLDSAPublicKeys = %d keys, %v; want 2", len(keys), err)
	}
	if _, err := ParseMLDSAPublicKeys(pub + ","); err == nil {
		t.Error("accepted an empty public key")
	}
	if _, err := ParseMLDSAPublicKeys(base64.StdEncoding.EncodeToString(bytesOf(1, 32))); err == nil {
		t.Error("accepted an ed25519-sized public key")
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

// ntfy's default message size limit is 4 KiB, below an ML-DSA-87 signature, so
// the relay raises it (clusters-work, docs/ntfy.md).
func TestMessageSize(t *testing.T) {
	a := announcement(1 << 40)
	a.Time = time.Now().UTC()
	if msg := sign(t, testKey(t, 1), a); len(msg) > 8<<10 {
		t.Fatalf("an announcement is %d bytes", len(msg))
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

	sub := NewSubscriber(server.URL+"/dotfiles-rollout/", verifier(key), "whexy/dotfiles", "master",
		slog.New(slog.NewTextHandler(io.Discard, nil)))
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go sub.Run(ctx)

	waitFor(t, "connection", func() bool { return sub.Status().Connected })
	if _, ok := sub.Take(); ok {
		t.Fatal("announcement before any message")
	}

	announced := announcement(5)
	r.lines <- `{"id":"k","event":"keepalive"}`
	r.lines <- messageLine(sign(t, testKey(t, 2), announcement(99)))
	r.lines <- messageLine(sign(t, key, Announcement{Repo: "whexy/dotfiles", Ref: "other", Sha: sha, NarHash: narHash, Seq: 98}))
	r.lines <- messageLine(sign(t, key, announcement(4)))
	r.lines <- messageLine(sign(t, key, announced))
	r.lines <- messageLine(sign(t, key, announcement(3)))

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

	// The relay goes away: the stream is reported down.
	close(r.hold)
	waitFor(t, "disconnect", func() bool { return !sub.Status().Connected })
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
