package engine

import (
	"context"
	"testing"
	"time"

	"dotfiles-upgraded/internal/state"
)

func TestAnnouncementSwitches(t *testing.T) {
	sw := &rolloutSwitch{}
	e, store, _ := testEngine(sw, state.State{LastSuccessSha: shaA, LastSeenSha: shaA, AnnouncedSeq: 11}, announced(shaB, 12))

	wait := e.RunOnce(context.Background())

	if len(sw.shas) != 1 || sw.shas[0] != shaB || sw.narHashes[0] != narHash {
		t.Fatalf("switches = %v %v, want [%s] from [%s]", sw.shas, sw.narHashes, shaB, narHash)
	}
	if store.st.LastSuccessSha != shaB || store.st.LastSeenSha != shaB || store.st.AnnouncedSeq != 12 {
		t.Fatalf("state = %+v", store.st)
	}
	if e.phase != state.PhaseUpToDate || wait != 10*time.Minute {
		t.Fatalf("phase = %s, wait = %s", e.phase, wait)
	}
}

func TestOlderAnnouncementIsIgnored(t *testing.T) {
	sw := &rolloutSwitch{}
	e, _, _ := testEngine(sw, state.State{LastSuccessSha: shaA, LastSeenSha: shaA, AnnouncedSeq: 12}, announced(shaB, 11))

	e.RunOnce(context.Background())

	if len(sw.shas) != 0 {
		t.Fatalf("switched to an older announcement: %v", sw.shas)
	}
}

// The relay replays the newest announcement on every connection.
func TestReplayedAnnouncement(t *testing.T) {
	t.Run("of the applied commit settles a failure", func(t *testing.T) {
		sw := &rolloutSwitch{}
		e, _, _ := testEngine(sw, state.State{LastSuccessSha: shaA, LastSeenSha: shaA, AnnouncedSeq: 12}, announced(shaA, 12))
		e.recordFailure("switch interrupted")
		e.RunOnce(context.Background())
		if len(sw.shas) != 0 || e.phase != state.PhaseUpToDate || e.consecutiveFail != 0 || e.lastError != nil {
			t.Fatalf("switches = %v, phase = %s, failures = %d", sw.shas, e.phase, e.consecutiveFail)
		}
	})
	t.Run("resumes a switch a restart cut off", func(t *testing.T) {
		sw := &rolloutSwitch{}
		e, store, _ := testEngine(sw, state.State{LastSuccessSha: shaA, LastSeenSha: shaB, AnnouncedSeq: 12}, announced(shaB, 12))
		if e.phase != state.PhaseWaiting {
			t.Fatalf("phase before the replay = %s", e.phase)
		}
		e.RunOnce(context.Background())
		if len(sw.shas) != 1 || sw.shas[0] != shaB || store.st.LastSuccessSha != shaB {
			t.Fatalf("switches = %v, state = %+v", sw.shas, store.st)
		}
	})
	t.Run("naming another commit is refused", func(t *testing.T) {
		sw := &rolloutSwitch{}
		e, store, _ := testEngine(sw, state.State{LastSuccessSha: shaA, LastSeenSha: shaA, AnnouncedSeq: 12}, announced(shaB, 12))
		e.RunOnce(context.Background())
		if len(sw.shas) != 0 || store.st.LastSeenSha != shaA {
			t.Fatalf("switches = %v, state = %+v", sw.shas, store.st)
		}
	})
}

func TestAnnouncedIgnoredShaStaysIgnored(t *testing.T) {
	st := state.State{LastSuccessSha: shaA, LastSeenSha: shaB, AnnouncedSeq: 3}
	st.Ignore(shaB, state.PhaseSwitchFailed)
	sw := &rolloutSwitch{}
	e, _, _ := testEngine(sw, st, announced(shaB, 3))
	if e.phase != state.PhaseSwitchFailed {
		t.Fatalf("phase on start = %s", e.phase)
	}

	e.RunOnce(context.Background())

	if len(sw.shas) != 0 || e.phase != state.PhaseSwitchFailed {
		t.Fatalf("switches = %v, phase = %s", sw.shas, e.phase)
	}
}

func TestStartingPhase(t *testing.T) {
	for want, st := range map[state.Phase]state.State{
		state.PhaseWaiting:  {},
		state.PhaseUpToDate: {LastSuccessSha: shaA, LastSeenSha: shaA},
	} {
		if e, _, _ := testEngine(&rolloutSwitch{}, st); e.phase != want {
			t.Errorf("state %+v: phase = %s, want %s", st, e.phase, want)
		}
	}
}

// blockingClock sleeps until its context ends.
type blockingClock struct{}

func (blockingClock) Now() time.Time { return time.Unix(100, 0) }
func (blockingClock) Sleep(ctx context.Context, _ time.Duration) bool {
	<-ctx.Done()
	return false
}

func TestWakeEndsTheWait(t *testing.T) {
	e, _, notifier := testEngine(&rolloutSwitch{}, state.State{})
	e.Clock = blockingClock{}
	notifier.wake <- struct{}{}

	done := make(chan bool)
	go func() { done <- e.wait(context.Background(), time.Hour) }()
	select {
	case ok := <-done:
		if !ok {
			t.Fatal("a wake read as the context ending")
		}
	case <-time.After(5 * time.Second):
		t.Fatal("the wake did not end the wait")
	}

	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if e.wait(ctx, time.Hour) {
		t.Fatal("an ended context read as a wake")
	}
}

// steppingClock advances by each Sleep and counts them.
type steppingClock struct{ now time.Time }

func (c *steppingClock) Now() time.Time { return c.now }
func (c *steppingClock) Sleep(ctx context.Context, d time.Duration) bool {
	c.now = c.now.Add(d)
	return ctx.Err() == nil
}

type statusStore struct {
	rolloutStore
	written []state.Status
}

func (s *statusStore) WriteStatus(st state.Status) error {
	s.written = append(s.written, st)
	return nil
}

func TestWaitRefreshesStatus(t *testing.T) {
	e, _, _ := testEngine(&rolloutSwitch{}, state.State{LastSuccessSha: shaA, LastSeenSha: shaA})
	clock := &steppingClock{now: time.Unix(1000, 0)}
	store := &statusStore{}
	e.Clock, e.Store = clock, store

	e.RunOnce(context.Background())
	cycle := store.written[len(store.written)-1]
	store.written = nil

	if !e.wait(context.Background(), 10*time.Minute) {
		t.Fatal("wait reported the context ending")
	}
	// 10 minutes in 2-minute steps: a refresh after each of the first four.
	if len(store.written) != 4 {
		t.Fatalf("refreshes = %d, want 4", len(store.written))
	}
	for _, st := range store.written {
		if !st.LastCheck.Equal(cycle.LastCheck) || st.NextCheck == nil || !st.NextCheck.Equal(*cycle.NextCheck) {
			t.Fatalf("refresh moved lastCheck/nextCheck: %+v, cycle %+v", st, cycle)
		}
		if st.Notify == nil || !st.Notify.Connected {
			t.Fatalf("refresh without the stream state: %+v", st.Notify)
		}
		if !st.UpdatedAt.After(cycle.UpdatedAt) {
			t.Fatalf("refresh kept updatedAt %s", st.UpdatedAt)
		}
	}
}
