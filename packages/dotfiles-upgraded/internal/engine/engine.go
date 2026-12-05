// Package engine implements the announce → switch → record loop.
//
// Every effect the loop depends on (time, CI's announcements, the rebuild
// itself) arrives through an interface.
package engine

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"time"

	"dotfiles-upgraded/internal/announce"
	"dotfiles-upgraded/internal/state"
)

// Clock abstracts the passage of time.
type Clock interface {
	Now() time.Time
	// Sleep returns false when ctx ended before d elapsed.
	Sleep(ctx context.Context, d time.Duration) bool
}

// Switcher applies a commit to this host, from the source tree narHash names.
type Switcher interface {
	Switch(ctx context.Context, sha, narHash string) error
}

// Notifier delivers CI's signed announcements of commits that passed.
type Notifier interface {
	// Wake fires when an announcement arrives.
	Wake() <-chan struct{}
	// Take returns the newest verified announcement not yet taken.
	Take() (announce.Announcement, bool)
	Status() announce.Status
}

// Reporter delivers a commit this host gave up on. An error whose Permanent
// method reports true drops the report; any other error retries it next cycle.
type Reporter interface {
	Report(ctx context.Context, f state.Failure) error
}

// Config holds the tuning the module surface exposes.
type Config struct {
	// ExitAfterSwitch lets a stable supervisor reload the newly activated binary.
	ExitAfterSwitch bool
	MaxAttempts     int
	// IdleInterval is how long a cycle waits for an announcement before the
	// next one, which retries an undelivered failure report.
	IdleInterval time.Duration
}

const (
	// backoffBase and backoffMax bound the retry schedule between switch
	// attempts: long enough for a transient outage to heal, short enough that
	// a fixed cache is picked up within the hour.
	backoffBase = 1 * time.Minute
	backoffMax  = 30 * time.Minute
	// statusRefresh is how often status.json is rewritten while the daemon
	// waits. Its updatedAt then shows the daemon alive between announcements
	// that are hours apart, and its stream fields stay current.
	statusRefresh = 2 * time.Minute
)

// Store is the subset of state persistence the engine needs.
type Store interface {
	Load() state.State
	Save(state.State) error
	WriteStatus(state.Status) error
}

// Engine runs the loop. GitHub, whose TLS a quantum adversary can forge, is
// never asked: only an announcement signed with ML-DSA starts a switch.
type Engine struct {
	Config   Config
	Notifier Notifier
	Switcher Switcher
	Store    Store
	Clock    Clock
	Log      *slog.Logger
	// Reporter is optional; without one, failures stay in the log and
	// status.json.
	Reporter Reporter

	st              state.State
	consecutiveFail int
	lastError       *string
	phase           state.Phase
	phaseSince      time.Time
	// checkedAt and nextCheck are the last cycle's lastCheck and nextCheck,
	// which a status refresh between cycles keeps.
	checkedAt time.Time
	nextCheck time.Time
}

// New prepares an engine with state loaded from the store.
func New(cfg Config, notifier Notifier, sw Switcher, store Store, clock Clock, log *slog.Logger) *Engine {
	e := &Engine{
		Config:   cfg,
		Notifier: notifier,
		Switcher: sw,
		Store:    store,
		Clock:    clock,
		Log:      log,
	}
	e.st = store.Load()
	switch {
	case e.st.LastSeenSha == "":
		e.setPhase(state.PhaseWaiting)
	case e.st.LastSeenSha == e.st.LastSuccessSha:
		e.setPhase(state.PhaseUpToDate)
	case e.st.Ignored(e.st.LastSeenSha):
		e.setPhase(e.st.IgnoreReasons[e.st.LastSeenSha])
	default:
		// A switch the daemon did not finish; the relay's replay of the
		// announcement resumes it.
		e.setPhase(state.PhaseWaiting)
	}
	return e
}

// Run polls until ctx ends.
func (e *Engine) Run(ctx context.Context) {
	for {
		previous := e.st.LastSuccessSha
		wait := e.RunOnce(ctx)
		if e.Config.ExitAfterSwitch && e.st.LastSuccessSha != previous {
			return
		}
		if ctx.Err() != nil {
			return
		}
		if !e.wait(ctx, wait) {
			return
		}
	}
}

// wait sleeps for d, ending early when the Notifier wakes, and refreshes
// status.json meanwhile. It returns false once ctx has ended.
func (e *Engine) wait(ctx context.Context, d time.Duration) bool {
	sleepCtx, cancel := context.WithCancel(ctx)
	exited := make(chan struct{})
	go func() {
		defer close(exited)
		select {
		case <-e.Notifier.Wake():
			cancel()
		case <-sleepCtx.Done():
		}
	}()
	e.sleep(sleepCtx, d)
	cancel()
	<-exited
	return ctx.Err() == nil
}

// sleep waits for d in steps of statusRefresh, refreshing status.json after
// each. It returns false once ctx has ended.
func (e *Engine) sleep(ctx context.Context, d time.Duration) bool {
	for d > 0 {
		chunk := min(d, statusRefresh)
		if !e.Clock.Sleep(ctx, chunk) {
			return false
		}
		d -= chunk
		if d > 0 {
			e.refreshStatus()
		}
	}
	return true
}

// refreshStatus rewrites status.json between writes that report a decision:
// only updatedAt and the stream fields change, so lastCheck and nextCheck stay
// those of the last one.
func (e *Engine) refreshStatus() {
	next := e.nextCheck
	e.writeStatusAt(e.checkedAt, &next)
}

// RunOnce performs one cycle and returns how long to wait before the next.
func (e *Engine) RunOnce(ctx context.Context) time.Duration {
	wait := e.cycle(ctx)
	e.checkedAt = e.Clock.Now()
	e.nextCheck = e.checkedAt.Add(wait)
	next := e.nextCheck
	e.writeStatusAt(e.checkedAt, &next)
	return wait
}

// cycle is one pass of the state machine; the returned duration is the delay
// before the next, which an announcement cuts short.
func (e *Engine) cycle(ctx context.Context) time.Duration {
	e.deliverFailure(ctx)
	if a, ok := e.Notifier.Take(); ok {
		e.applyAnnouncement(ctx, a)
	}
	return e.Config.IdleInterval
}

// applyAnnouncement switches to an announced commit. The relay replays the
// newest announcement on every connection, so one at the Seq last taken is a
// replay: it settles a commit already applied, and resumes a switch to it that
// a restart or reboot cut off.
func (e *Engine) applyAnnouncement(ctx context.Context, a announce.Announcement) {
	switch {
	case a.Seq < e.st.AnnouncedSeq:
		e.Log.Debug("older announcement", "seq", a.Seq, "sha", a.Sha)
		return
	case a.Seq == e.st.AnnouncedSeq:
		if a.Sha != e.st.LastSeenSha {
			e.Log.Warn("replayed announcement names another commit", "seq", a.Seq, "sha", a.Sha)
			return
		}
		e.Log.Debug("announcement replayed", "seq", a.Seq, "sha", a.Sha)
	default:
		e.Log.Info("announced", "sha", a.Sha, "seq", a.Seq)
		e.st.AnnouncedSeq = a.Seq
		e.st.LastSeenSha = a.Sha
		e.persist()
	}

	if a.Sha == e.st.LastSuccessSha {
		e.clearFailures()
		e.setPhase(state.PhaseUpToDate)
		return
	}
	if e.st.Ignored(a.Sha) {
		e.setPhase(e.st.IgnoreReasons[a.Sha])
		return
	}
	e.attemptSwitch(ctx, a.Sha, a.NarHash)
}

// attemptSwitch retries a failing switch with bounded backoff, then gives up on
// the SHA. A transient fault and a genuinely broken commit are indistinguishable
// by exit code, so retrying first lets transients heal while the ignore keeps a
// bad commit from blocking the next one.
func (e *Engine) attemptSwitch(ctx context.Context, sha, narHash string) {
	attempts := e.Config.MaxAttempts
	if attempts < 1 {
		attempts = 1
	}

	var err error
	for attempt := 1; attempt <= attempts; attempt++ {
		e.setPhase(state.PhaseSwitching)
		e.writeStatus(nil)
		err = e.Switcher.Switch(ctx, sha, narHash)
		if err == nil {
			now := e.Clock.Now()
			e.st.LastSuccessSha = sha
			e.st.LastSuccessAt = &now
			e.st.ClearIgnored()
			e.persist()
			e.consecutiveFail = 0
			e.lastError = nil
			e.setPhase(state.PhaseUpToDate)
			e.Log.Info("switched", "sha", sha)
			return
		}
		if ctx.Err() != nil {
			e.recordFailure(fmt.Sprintf("switch interrupted: %v", err))
			return
		}

		e.recordFailure(fmt.Sprintf("switch attempt %d/%d failed: %v", attempt, attempts, err))
		e.Log.Warn("switch failed", "sha", sha, "attempt", attempt, "attempts", attempts, "error", err)

		if attempt == attempts {
			break
		}
		wait := Backoff(attempt)
		e.checkedAt = e.Clock.Now()
		e.nextCheck = e.checkedAt.Add(wait)
		next := e.nextCheck
		e.setPhase(state.PhaseRetrying)
		e.writeStatusAt(e.checkedAt, &next)
		if !e.sleep(ctx, wait) {
			return
		}
	}

	e.Log.Warn("giving up on sha", "sha", sha, "attempts", attempts)
	if e.Reporter != nil {
		failure := &state.Failure{
			Sha:      sha,
			Attempts: attempts,
			Error:    err.Error(),
			FailedAt: e.Clock.Now(),
		}
		var output interface{ RebuildOutput() []string }
		if errors.As(err, &output) {
			failure.Output = output.RebuildOutput()
		}
		e.st.PendingFailure = failure
	}
	e.ignore(sha, state.PhaseSwitchFailed)
	e.deliverFailure(ctx)
}

// deliverFailure sends the pending failure report, keeping it for the next
// cycle when the webhook cannot be reached. Only the latest failure is kept: an
// older one was about a commit this host has since moved past or given up on.
func (e *Engine) deliverFailure(ctx context.Context) {
	failure := e.st.PendingFailure
	if failure == nil || e.Reporter == nil {
		return
	}
	err := e.Reporter.Report(ctx, *failure)
	var permanent interface{ Permanent() bool }
	switch {
	case err == nil:
		e.Log.Info("reported switch failure", "sha", failure.Sha)
	case errors.As(err, &permanent) && permanent.Permanent():
		e.Log.Warn("dropping switch failure report", "sha", failure.Sha, "error", err)
	default:
		e.Log.Warn("could not report switch failure, retrying next cycle", "sha", failure.Sha, "error", err)
		return
	}
	e.st.PendingFailure = nil
	e.persist()
}

// Backoff returns the delay after a given attempt number (1-based), doubling
// from backoffBase and clamped at backoffMax.
func Backoff(attempt int) time.Duration {
	if attempt < 1 {
		attempt = 1
	}
	d := backoffBase
	for i := 1; i < attempt; i++ {
		d *= 2
		if d >= backoffMax {
			return backoffMax
		}
	}
	return d
}

func (e *Engine) ignore(sha string, reason state.Phase) {
	e.st.Ignore(sha, reason)
	e.setPhase(reason)
	e.persist()
}

// setPhase restarts phaseSince only on a change, so it measures how long the
// host has been in the phase rather than since the last poll.
func (e *Engine) setPhase(phase state.Phase) {
	if phase != e.phase {
		e.phase = phase
		e.phaseSince = e.Clock.Now()
	}
}

func (e *Engine) persist() {
	if err := e.Store.Save(e.st); err != nil {
		e.Log.Warn("could not save state", "error", err)
	}
}

func (e *Engine) clearFailures() {
	e.consecutiveFail = 0
	e.lastError = nil
}

func (e *Engine) recordFailure(msg string) {
	e.consecutiveFail++
	e.lastError = &msg
}

func (e *Engine) writeStatus(nextCheck *time.Time) {
	e.writeStatusAt(e.Clock.Now(), nextCheck)
}

func (e *Engine) writeStatusAt(lastCheck time.Time, nextCheck *time.Time) {
	st := state.Status{
		UpdatedAt:           e.Clock.Now(),
		LastCheck:           lastCheck,
		Phase:               e.phase,
		PhaseSince:          e.phaseSince,
		TipSha:              e.st.LastSeenSha,
		NextCheck:           nextCheck,
		LastSuccessSha:      e.st.LastSuccessSha,
		LastSuccessAt:       e.st.LastSuccessAt,
		LastError:           e.lastError,
		ConsecutiveFailures: e.consecutiveFail,
		IgnoredShas:         e.st.IgnoredShas,
	}
	ns := e.Notifier.Status()
	st.Notify = &state.NotifyStatus{
		Connected:    ns.Connected,
		LastEventAt:  ns.LastEventAt,
		AnnouncedSeq: e.st.AnnouncedSeq,
	}
	if err := e.Store.WriteStatus(st); err != nil {
		e.Log.Warn("could not write status", "error", err)
	}
}
