// Command dotfiles-upgraded keeps one host converged on the upstream dotfiles
// repository: it switches to each commit CI announces, with a signature only CI
// can make, by running the platform's rebuild command.
//
// `dotfiles-upgraded announce` is the CI side: it signs and publishes the
// announcement of a passing commit. `dotfiles-upgraded keygen` makes CI's
// signing key.
package main

import (
	"context"
	"flag"
	"fmt"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"dotfiles-upgraded/internal/announce"
	"dotfiles-upgraded/internal/engine"
	"dotfiles-upgraded/internal/report"
	"dotfiles-upgraded/internal/state"
	"dotfiles-upgraded/internal/switcher"
)

func main() {
	command := run
	if len(os.Args) > 1 {
		switch os.Args[1] {
		case "announce":
			command = runAnnounce
		case "keygen":
			command = runKeygen
		}
	}
	if err := command(); err != nil {
		fmt.Fprintln(os.Stderr, "dotfiles-upgraded: "+err.Error())
		os.Exit(1)
	}
}

type options struct {
	exitAfterSwitch bool
	mode            string
	configuration   string
	flakeRef        string
	repo            string
	ref             string
	stateDir        string
	maxAttempts     int
	switchTimeout   time.Duration
	failureWebhook  string
	webhookToken    string
	notifyURL       string
	notifyKeys      string
}

func run() error {
	var opt options
	flag.StringVar(&opt.mode, "mode", "", "rebuild mode: nixos, darwin or home-manager (required)")
	flag.StringVar(&opt.configuration, "configuration", "", "flake output name to switch to, e.g. mudd or wenxuan@mars (required)")
	flag.StringVar(&opt.flakeRef, "flake", "github:whexy/dotfiles", "flake reference to switch to")
	flag.StringVar(&opt.repo, "repo", "whexy/dotfiles", "GitHub owner/name announcements must name")
	flag.StringVar(&opt.ref, "ref", "master", "branch announcements must name")
	flag.StringVar(&opt.stateDir, "state-dir", "", "directory holding state.json, status.json and the switch lock (required)")
	flag.IntVar(&opt.maxAttempts, "max-attempts", 3, "switch attempts before a commit is ignored")
	flag.DurationVar(&opt.switchTimeout, "switch-timeout", 6*time.Hour, "hard limit on a single rebuild")
	flag.StringVar(&opt.failureWebhook, "failure-webhook", "", "URL to POST a commit this host gave up switching to")
	flag.StringVar(&opt.webhookToken, "failure-webhook-token-file", "", "file holding the failure webhook's bearer token")
	flag.StringVar(&opt.notifyURL, "notify-url", "", "ntfy topic URL carrying CI's announcements (required)")
	flag.StringVar(&opt.notifyKeys, "notify-mldsa-public-key", "", "comma-separated base64 ML-DSA-87 keys, any of which may sign announcements (required)")
	flag.BoolVar(&opt.exitAfterSwitch, "exit-after-switch", false, "exit after a successful switch so a stable supervisor can reload the active binary")
	flag.Parse()

	if opt.mode == "" {
		return fmt.Errorf("--mode is required")
	}
	mode, err := switcher.ParseMode(opt.mode)
	if err != nil {
		return err
	}
	if opt.configuration == "" {
		return fmt.Errorf("--configuration is required")
	}
	if opt.stateDir == "" {
		return fmt.Errorf("--state-dir is required")
	}
	if opt.maxAttempts < 1 {
		return fmt.Errorf("--max-attempts must be at least 1")
	}
	if opt.notifyURL == "" || opt.notifyKeys == "" {
		return fmt.Errorf("--notify-url and --notify-mldsa-public-key are required")
	}
	verifier, err := announce.ParseMLDSAPublicKeys(opt.notifyKeys)
	if err != nil {
		return fmt.Errorf("--notify-mldsa-public-key: %w", err)
	}

	log := slog.New(slog.NewTextHandler(os.Stderr, &slog.HandlerOptions{Level: slog.LevelInfo}))

	store, err := state.NewStore(opt.stateDir, log)
	if err != nil {
		return err
	}

	hostname, err := os.Hostname()
	if err != nil {
		hostname = opt.configuration
	}

	sw := &switcher.Exec{
		Mode:          mode,
		FlakeRef:      opt.flakeRef,
		Configuration: opt.configuration,
		LockPath:      store.LockPath(),
		Timeout:       opt.switchTimeout,
		Log:           log,
	}
	sub := announce.NewSubscriber(opt.notifyURL, verifier, opt.repo, opt.ref, log)

	eng := engine.New(engine.Config{
		ExitAfterSwitch: opt.exitAfterSwitch,
		MaxAttempts:     opt.maxAttempts,
		IdleInterval:    10 * time.Minute,
	}, sub, sw, store, realClock{}, log)
	if opt.failureWebhook != "" {
		eng.Reporter = &report.Webhook{
			URL:           opt.failureWebhook,
			TokenFile:     opt.webhookToken,
			Host:          hostname,
			Configuration: opt.configuration,
			Mode:          string(mode),
		}
	}

	ctx, stop := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer stop()
	go sub.Run(ctx)

	log.Info("starting",
		"mode", string(mode),
		"configuration", opt.configuration,
		"repo", opt.repo,
		"ref", opt.ref,
		"failureWebhook", opt.failureWebhook,
		"notifyURL", opt.notifyURL,
		"statusFile", store.StatusPath(),
	)

	eng.Run(ctx)
	log.Info("stopped")
	return nil
}

// runAnnounce signs the announcement of a commit that passed CI and publishes
// it. The signing key and the relay's token arrive in the environment, which
// is how Woodpecker hands a step its secrets.
func runAnnounce() error {
	fs := flag.NewFlagSet("announce", flag.ExitOnError)
	url := fs.String("url", "", "ntfy topic URL to publish to (required)")
	repo := fs.String("repo", "whexy/dotfiles", "GitHub owner/name the commit belongs to")
	ref := fs.String("ref", "master", "branch the commit is the tip of")
	sha := fs.String("sha", "", "commit that passed CI (required)")
	narHash := fs.String("nar-hash", "", "NAR hash of the commit's source tree, which hosts pin their fetch to (required)")
	seq := fs.Int64("seq", 0, "CI pipeline number, which orders announcements (required)")
	keys := fs.String("mldsa-public-keys", "", "comma-separated base64 ML-DSA-87 keys hosts verify with; ROLLOUT_MLDSA_KEY must match one (required)")
	fs.Parse(os.Args[2:])
	if *url == "" || *sha == "" || *narHash == "" || *seq <= 0 || *keys == "" {
		return fmt.Errorf("announce needs --url, --sha, --nar-hash, --mldsa-public-keys and a positive --seq")
	}

	key, err := announce.ParseMLDSAPrivateKey(os.Getenv("ROLLOUT_MLDSA_KEY"))
	if err != nil {
		return fmt.Errorf("ROLLOUT_MLDSA_KEY: %w", err)
	}
	wants, err := announce.ParseMLDSAPublicKeys(*keys)
	if err != nil {
		return fmt.Errorf("--mldsa-public-keys: %w", err)
	}
	listed := false
	for _, want := range wants {
		listed = listed || want.Equal(key.PublicKey())
	}
	if !listed {
		return fmt.Errorf("ROLLOUT_MLDSA_KEY matches none of --mldsa-public-keys; hosts would reject the announcement")
	}
	token := os.Getenv("NTFY_ROLLOUT_TOKEN")
	if token == "" {
		return fmt.Errorf("NTFY_ROLLOUT_TOKEN is empty")
	}

	message, err := announce.Sign(key, announce.Announcement{
		Repo:    *repo,
		Ref:     *ref,
		Sha:     *sha,
		NarHash: *narHash,
		Seq:     *seq,
		Time:    time.Now().UTC(),
	})
	if err != nil {
		return err
	}

	client := &http.Client{Timeout: 30 * time.Second}
	for attempt := 1; ; attempt++ {
		err = announce.Publish(context.Background(), client, *url, token, message)
		if err == nil {
			fmt.Printf("announced %s (seq %d) to %s\n", *sha, *seq, *url)
			return nil
		}
		if attempt == 3 {
			return fmt.Errorf("publish: %w", err)
		}
		fmt.Fprintf(os.Stderr, "publish attempt %d failed: %v\n", attempt, err)
		time.Sleep(time.Duration(attempt) * 10 * time.Second)
	}
}

// runKeygen makes an ML-DSA-87 signing key. The seed goes to stdout, which must
// not be a terminal, so it can be piped into the CI secret without being shown;
// the public key goes to --public-key-file.
func runKeygen() error {
	fs := flag.NewFlagSet("keygen", flag.ExitOnError)
	publicKeyFile := fs.String("public-key-file", "", "file to write the base64 public key to (required)")
	fs.Parse(os.Args[2:])
	if *publicKeyFile == "" {
		return fmt.Errorf("keygen needs --public-key-file")
	}
	if info, err := os.Stdout.Stat(); err != nil || info.Mode()&os.ModeCharDevice != 0 {
		return fmt.Errorf("refusing to write the seed to a terminal; pipe stdout into the secret store")
	}
	seed, public, err := announce.GenerateMLDSAKey()
	if err != nil {
		return err
	}
	if err := os.WriteFile(*publicKeyFile, []byte(public+"\n"), 0o644); err != nil {
		return err
	}
	_, err = fmt.Fprint(os.Stdout, seed)
	return err
}
