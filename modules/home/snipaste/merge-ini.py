"""Set declared keys in Snipaste's config.ini, keeping every other key.

Usage: merge-ini.py [--check] CONFIG SETTINGS_JSON

SETTINGS_JSON maps each section to its keys and their values, already
written as Qt's INI format stores them. With --check nothing is written,
and the exit status is 1 when a declared key differs from the file.
"""

import configparser
import json
import os
import sys
import tempfile
from pathlib import Path


def load(path: Path) -> configparser.ConfigParser:
    parser = configparser.ConfigParser(interpolation=None, delimiters=("=",), strict=False)
    # Qt's keys are case-sensitive.
    parser.optionxform = str  # type: ignore[assignment, method-assign]
    if path.exists():
        parser.read(path, encoding="utf-8")
    return parser


def render(parser: configparser.ConfigParser) -> str:
    lines: list[str] = []
    for section in parser.sections():
        if lines:
            lines.append("")
        lines.append(f"[{section}]")
        lines.extend(f"{key}={value}" for key, value in parser.items(section))
    return "\n".join(lines) + "\n"


def main(argv: list[str]) -> int:
    check = argv[:1] == ["--check"]
    if check:
        argv = argv[1:]
    if len(argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    config = Path(argv[0])
    settings: dict[str, dict[str, str]] = json.loads(Path(argv[1]).read_text(encoding="utf-8"))

    parser = load(config)
    stale = any(
        parser.get(section, key, fallback=None) != value
        for section, keys in settings.items()
        for key, value in keys.items()
    )
    if check or not stale:
        return 1 if stale else 0

    for section, keys in settings.items():
        if not parser.has_section(section):
            parser.add_section(section)
        for key, value in keys.items():
            parser.set(section, key, value)

    config.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=config.parent, prefix=".config.ini.")
    with os.fdopen(fd, "w", encoding="utf-8") as out:
        out.write(render(parser))
    Path(tmp).chmod(0o644)
    Path(tmp).replace(config)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
