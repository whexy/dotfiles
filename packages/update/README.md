# update

Updates the upstream pins of this flake's packages. Each package that fetches
an upstream release declares how it is updated, as data in `passthru.updater`,
and this driver runs it.

```sh
nix run .#update                # every updatable package
nix run .#update -- asc cf      # only these
nix run .#update -- --list      # what it would update
```

It builds each updated package and its `alsoBuild` on this system and
evaluates them on the others. When one of them ships `share/skills`, it also
builds `packages.<system>.agent-skills`, so a bump that breaks a skill patch
is caught. A package that fails is restored and reported, the rest continue,
and the run exits non-zero.

To test an updater, downgrade the package's pin and run it on that package.

## Declare an updater

Build `passthru.updater` with `flake.lib.updater`
([`lib/updater.nix`](../../lib/updater.nix)), which rejects a missing or
unknown field at evaluation. Set `meta.changelog` too: update commits link to
it. A package that stays frozen sets `passthru.updater = null;` with a comment
saying why.

The kinds, cheapest first:

| Kind                 | Pins                                                                                              |
| -------------------- | ------------------------------------------------------------------------------------------------- |
| `nix-update`         | inline, with `nix-update --flake <name>` and the package's `args`                                 |
| `github-branch`      | the head of a GitHub repository's default branch, with its commit date as `version`               |
| `npm`                | an npm tarball, its vendored package-lock.json and `npmDepsHash`                                  |
| `platform-binaries`  | one prebuilt archive per platform, downloaded to hash it                                          |
| `manifest-checksums` | per-platform binaries whose hashes the vendor's manifest lists, so nothing is downloaded          |
| `script`             | whatever the package's own `update.py` `main()` writes, with the `updater` library and `settings` |

`github-branch`, `platform-binaries`, `manifest-checksums` and `script` write
`sources.json` (`npm` only its prebuilds' pins), which the package reads with
`lib.importJSON`; `flake.lib.platformBinary` fetches a per-platform pin from it
with the `urlTemplate` and `platforms` the updater gets.

- `npm`: `flake.lib.npmTarball` sets up `lockfileFilter`, the jq filter that
  both the package's `postPatch` and the lockfile regeneration apply.
  `prebuilds` names dependencies whose install script downloads a prebuilt
  archive; their pins follow each dependency's version in the lockfile, and
  the package hands the archive to the install script.
- `script`: an `UpdateError` raised in `update.py` fails that package. This
  package's lint, typecheck and tests cover every `update.py`.

Any kind also takes `subpackages`, `followBranch`, `alsoBuild` and
`allowDowngrade`; `lib/updater.nix` says what each does.

## The nightly lane

The `update` step in `.woodpecker.yml` ([`ci/update.sh`](../../ci/update.sh))
runs `nix flake update`, then `nix run .#update -- --stage --report <file>`,
which stages each package that passes and writes its old and new version and
changelog to the file. The lane commits the inputs and packages together as
`chore: update dependencies`, with the input report and the package pins in
the body, and pushes after the shared check (`ci/check.sh`). When master moved during the run, each push first
rebases onto it and checks the rebased tree again.
