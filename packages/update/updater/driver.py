"""``nix run .#update [-- names...] [--list] [--stage] [--report FILE]``."""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
import traceback
from pathlib import Path
from typing import Any, NamedTuple

from . import UpdateError, nix
from .kinds import run_kind
from .package import Package
from .pins import compare_releases

# Packages are discovered on one system so the list does not depend on the
# machine; each update then evaluates and builds on the machine's own system.
DISCOVERY_SYSTEM = "x86_64-linux"
FLAKE_SYSTEMS = ("x86_64-linux", "aarch64-linux", "aarch64-darwin")

# A package that fails to evaluate is reported, not skipped, so a broken
# updater config fails the run.
DISCOVER = """
pkgs: builtins.listToAttrs (map (name:
  let
    pkg = pkgs.${name};
    found = builtins.tryEval (
      let updater = pkg.passthru.updater or null; in
      if updater == null then null
      else builtins.deepSeq updater {
        inherit updater;
        inherit (pkg) version;
        pname = pkg.pname or name;
        changelog = pkg.meta.changelog or null;
      });
  in { inherit name; value = if found.success then found.value else { error = true; }; }
) (builtins.attrNames pkgs))
"""

NAME = re.compile(r"[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)*")

Snapshot = dict[str, bytes]


def snapshot(directory: Path) -> Snapshot:
    return {
        str(path.relative_to(directory)): path.read_bytes()
        for path in sorted(directory.rglob("*"))
        if path.is_file()
    }


def restore(directory: Path, saved: Snapshot) -> None:
    for path in directory.rglob("*"):
        if path.is_file() and str(path.relative_to(directory)) not in saved:
            path.unlink()
    for relative, content in saved.items():
        (directory / relative).write_bytes(content)


def changed_files(directory: Path, saved: Snapshot) -> list[Path]:
    now = snapshot(directory)
    names = {n for n in now.keys() | saved.keys() if now.get(n) != saved.get(n)}
    return [directory / n for n in sorted(names)]


class Update(NamedTuple):
    name: str
    old: str
    new: str
    changelog: str | None


def report(updates: list[Update]) -> str:
    """The updates as a section of the nightly commit's message."""
    rows = [
        (
            u.name,
            f"{u.old} -> {u.new}" if u.old != u.new else f"{u.new} (pins refreshed)",
            u.changelog or "",
        )
        for u in updates
    ]
    widths = [max(len(row[i]) for row in rows) for i in range(2)]
    lines = [
        f"  {name.ljust(widths[0])}  {change.ljust(widths[1])}  {changelog}".rstrip()
        for name, change, changelog in rows
    ]
    return "\n".join(["Package pins:", *lines]) + "\n"


def discover(root: Path) -> dict[str, dict[str, Any]]:
    found = nix.eval_json(f"{root}#packages.{DISCOVERY_SYSTEM}", apply=DISCOVER)
    return {name: info for name, info in sorted(found.items()) if info is not None}


def evaluation_error(root: Path, name: str) -> str:
    result = nix.run(
        ["nix", "eval", "--json", f"{root}#packages.{DISCOVERY_SYSTEM}.{name}.passthru.updater"],
        capture=True,
        check=False,
    )
    return result.stderr.strip()[-2000:] or "evaluation failed"


# The tree of every agent skill. A package whose output ships skills must keep
# it building, so an upstream bump that breaks a skill patch fails here and
# reverts only that package.
SKILLS_PACKAGE = "agent-skills"


def check_targets(pkg: Package, targets: list[str]) -> None:
    """Build each target on this system, and evaluate it on the others."""
    pairs = [{"system": s, "path": t.split(".")} for t in targets for s in FLAKE_SYSTEMS]
    apply = f"""
    ps: map (pair:
      let p = builtins.foldl' (a: n: if a == null then null else a.${{n}} or null)
        ps.${{pair.system}} pair.path;
      in if p != null && builtins.elem pair.system (p.meta.platforms or [ pair.system ])
         then map (o: p.${{o}}.outPath) (p.outputs or [ "out" ]) else null
    ) (builtins.fromJSON {json.dumps(json.dumps(pairs))})
    """
    outputs = nix.eval_json(f"{pkg.root}#packages", apply=apply)
    ships_skills = False
    for pair, paths in zip(pairs, outputs, strict=True):
        target = ".".join(pair["path"])
        if pair["system"] == pkg.system and paths is not None:
            nix.run(["nix", "build", "--no-link", f"{pkg.root}#packages.{pkg.system}.{target}"])
            ships_skills |= any(Path(path, "share/skills").is_dir() for path in paths)
        elif paths is not None:
            print(f"{target} evaluates on {pair['system']}", file=sys.stderr)
    if ships_skills:
        check_skills(pkg)


def check_skills(pkg: Package) -> None:
    packages = f"{pkg.root}#packages.{pkg.system}"
    if not nix.eval_json(packages, apply=f"ps: ps ? {SKILLS_PACKAGE}"):
        return
    try:
        nix.run(["nix", "build", "--no-link", f"{packages}.{SKILLS_PACKAGE}"])
    except UpdateError as error:
        raise UpdateError(
            f"packages.{pkg.system}.{SKILLS_PACKAGE} fails with this update\n{error}"
        ) from None


def update(pkg: Package, *, stage: bool) -> Update | None:
    """Update one package; return the update, or None when unchanged."""
    if stage and nix.git("status", "--porcelain", "--", str(pkg.dir)):
        raise UpdateError(f"{pkg.dir} has uncommitted changes")
    saved = snapshot(pkg.dir)
    outside = nix.git("status", "--porcelain")
    created: list[Path] = []
    try:
        run_kind(pkg)
        changed = changed_files(pkg.dir, saved)
        if not changed:
            return None
        # The flake sees only tracked files, so a file the kind created is
        # staged as an intent before anything evaluates.
        created = [p for p in changed if str(p.relative_to(pkg.dir)) not in saved]
        if created:
            nix.git("add", "--intent-to-add", "--", *map(str, created))
        for attr in pkg.updater.get("followBranch", []):
            pkg.follow_branch(attr)
        for attr in pkg.updater.get("subpackages", []):
            pkg.refresh_hash(attr)
        changed = changed_files(pkg.dir, saved)
        nix.run(["treefmt", *[str(p) for p in changed if p.exists()]], cwd=pkg.root)
        if not changed_files(pkg.dir, saved):
            return None
        if _outside_changed(pkg, outside):
            raise UpdateError("the updater changed files outside its package")
        info = nix.eval_json(
            pkg.attr(), apply="p: { inherit (p) version; changelog = p.meta.changelog or null; }"
        )
        new = info["version"]
        if compare_releases(new, pkg.version) < 0 and not pkg.updater.get("allowDowngrade"):
            raise UpdateError(f"refusing to downgrade {pkg.version} -> {new}")
        check_targets(pkg, [pkg.name, *pkg.updater.get("alsoBuild", [])])
        if stage:
            nix.git("add", "-A", "--", str(pkg.dir))
    except BaseException:
        if created:
            nix.git("rm", "--cached", "--quiet", "--", *map(str, created))
        restore(pkg.dir, saved)
        raise
    return Update(pkg.name, pkg.version, new, info["changelog"])


def _outside_changed(pkg: Package, before: str) -> bool:
    prefix = str(pkg.dir.relative_to(pkg.root)) + "/"
    after = nix.git("status", "--porcelain")

    def outside(status: str) -> set[str]:
        return {line for line in status.splitlines() if not line[3:].startswith(prefix)}

    return outside(after) != outside(before)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="update", description=__doc__)
    parser.add_argument("names", nargs="*", help="packages to update (default: all)")
    parser.add_argument("--list", action="store_true", help="list updatable packages")
    # The nightly lane commits the staged updates together with the flake
    # inputs, so a night's updates take one commit.
    parser.add_argument("--stage", action="store_true", help="stage each update that passes")
    parser.add_argument("--report", type=Path, help="write the updates for a commit message")
    args = parser.parse_args(argv)

    root = Path(nix.git("rev-parse", "--show-toplevel").strip())
    os.chdir(root)
    # Child nix calls, nix-update's included, use the flake's substituters.
    os.environ["NIX_CONFIG"] = os.environ.get("NIX_CONFIG", "") + "\naccept-flake-config = true\n"

    for name in args.names:
        if not NAME.fullmatch(name):
            parser.error(f"not a package name: {name!r}")
    found = discover(root)
    unknown = [n for n in args.names if n not in found]
    if unknown:
        parser.error(f"no updatable package named {', '.join(unknown)}")
    selected = args.names or list(found)

    failed: dict[str, str] = {}
    for name in selected:
        if found[name].get("error"):
            failed[name] = evaluation_error(root, name)
    if args.list:
        for name in selected:
            if name not in failed:
                info = found[name]
                print(f"{name}  {info['version']}  {info['updater']['kind']}")
        for name, error in failed.items():
            print(f"{name}: {error}", file=sys.stderr)
        return 1 if failed else 0

    system = nix.current_system()
    updates: list[Update] = []
    for name in selected:
        if name in failed:
            continue
        info = found[name]
        pkg = Package(
            name=name,
            version=info["version"],
            system=system,
            root=root,
            pname=info["pname"],
            changelog=info["changelog"],
            updater=info["updater"],
        )
        print(f"=== {name} {pkg.version}", file=sys.stderr, flush=True)
        try:
            result = update(pkg, stage=args.stage)
        except Exception as error:  # one package must not stop the rest
            if not isinstance(error, UpdateError):
                traceback.print_exc()
            failed[name] = str(error) or type(error).__name__
            print(f"FAIL {name}: {failed[name]}", file=sys.stderr, flush=True)
            continue
        if result is None:
            print(f"OK   {name}: up to date", file=sys.stderr, flush=True)
        else:
            updates.append(result)
            print(f"OK   {name}: {result.old} -> {result.new}", file=sys.stderr, flush=True)

    if args.report and updates:
        args.report.write_text(report(updates))
    print("\nSummary", file=sys.stderr)
    for u in updates:
        print(f"  updated  {u.name}  {u.old} -> {u.new}", file=sys.stderr)
    for name, error in failed.items():
        print(f"  failed   {name}  {error.splitlines()[0] if error else ''}", file=sys.stderr)
    if not updates and not failed:
        print("  every package is up to date", file=sys.stderr)
    return 1 if failed else 0
