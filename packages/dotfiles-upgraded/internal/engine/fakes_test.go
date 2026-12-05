package engine

import (
	"context"
	"io"
	"log/slog"
	"time"

	"dotfiles-upgraded/internal/announce"
	"dotfiles-upgraded/internal/state"
)

type rolloutStore struct{ st state.State }

func (s *rolloutStore) Load() state.State            { return s.st }
func (s *rolloutStore) Save(st state.State) error    { s.st = st; return nil }
func (*rolloutStore) WriteStatus(state.Status) error { return nil }

type rolloutClock struct{}

func (rolloutClock) Now() time.Time                            { return time.Unix(100, 0) }
func (rolloutClock) Sleep(context.Context, time.Duration) bool { return false }

type rolloutSwitch struct{ shas, narHashes []string }

func (s *rolloutSwitch) Switch(_ context.Context, sha, narHash string) error {
	s.shas = append(s.shas, sha)
	s.narHashes = append(s.narHashes, narHash)
	return nil
}

type fakeNotifier struct {
	pending []announce.Announcement
	wake    chan struct{}
}

func (n *fakeNotifier) Wake() <-chan struct{} { return n.wake }
func (n *fakeNotifier) Status() announce.Status {
	return announce.Status{Connected: true}
}
func (n *fakeNotifier) Take() (announce.Announcement, bool) {
	if len(n.pending) == 0 {
		return announce.Announcement{}, false
	}
	a := n.pending[0]
	n.pending = n.pending[1:]
	return a, true
}

const (
	shaA    = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
	shaB    = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
	narHash = "sha256-Z/4DBd2hWZu4djjcUPH58qeMXGErCKcKJhR5DFQR040="
)

func announced(sha string, seq int64) announce.Announcement {
	return announce.Announcement{Repo: "whexy/dotfiles", Ref: "master", Sha: sha, NarHash: narHash, Seq: seq}
}

func testEngine(sw Switcher, st state.State, pending ...announce.Announcement) (*Engine, *rolloutStore, *fakeNotifier) {
	store := &rolloutStore{st: st}
	notifier := &fakeNotifier{pending: pending, wake: make(chan struct{}, 1)}
	e := New(Config{MaxAttempts: 1, IdleInterval: 10 * time.Minute}, notifier, sw, store, rolloutClock{},
		slog.New(slog.NewTextHandler(io.Discard, nil)))
	return e, store, notifier
}
