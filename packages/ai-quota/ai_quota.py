"""Print what is left of each AI provider's quota, one line per window.

Percentages are of the window's whole quota. AGE is how old the provider's
reading is. The API address comes from AI_QUOTA_URL.
"""

import argparse
import http.client
import json
import math
import os
import sys
import urllib.request
from collections import Counter
from datetime import UTC, datetime

TIMEOUT_SECONDS = 10
HEADER = (
    "PROVIDER",
    "ACCOUNT",
    "WINDOW",
    "LEFT",
    "USED",
    "RESETS (UTC)",
    "RESETS (LOCAL)",
    "IN",
    "AGE",
)


def fetch(url):
    # Cloudflare, in front of the API, may refuse urllib's own user agent.
    request = urllib.request.Request(url, headers={"User-Agent": "ai-quota"})
    with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as response:
        if response.status != 200:
            raise ValueError(f"HTTP status {response.status}")
        return response.read()


def parse_time(value):
    time = datetime.fromisoformat(value)
    if time.tzinfo is None:
        raise ValueError(f"time without a zone: {value}")
    return time


def percent(value):
    return f"{value:.1f}".removesuffix(".0") + "%"


def span(seconds):
    minutes, seconds = divmod(int(seconds), 60)
    hours, minutes = divmod(minutes, 60)
    days, hours = divmod(hours, 24)
    if days:
        return f"{days}d {hours}h"
    if hours:
        return f"{hours}h {minutes}m"
    return f"{minutes}m" if minutes else f"{seconds}s"


def window_cells(meter, now):
    used = meter["percent"]
    if used is None:
        left_cell = used_cell = "unknown"
    elif isinstance(used, bool) or not math.isfinite(used) or used < 0:
        raise ValueError(f"bad percent: {used}")
    else:
        left_cell, used_cell = percent(max(0, 100 - used)), percent(used)

    if meter["reset_at"] is None:
        return [meter["label"], left_cell, used_cell, "unknown", "unknown", "unknown"]
    reset = parse_time(meter["reset_at"])
    until = (reset - now).total_seconds()
    return [
        meter["label"],
        left_cell,
        used_cell,
        f"{reset.astimezone(UTC):%Y-%m-%d %H:%M}",
        f"{reset.astimezone():%Y-%m-%d %H:%M %Z}",
        span(until) if until > 0 else "passed",
    ]


def rows(data, now):
    """Yield the cells of each line; a line without a window ends in a message."""
    if not data["providers"]:
        raise ValueError("no providers")
    for provider in data["providers"]:
        name = provider["provider"]
        accounts = provider["accounts"]
        if not accounts:
            yield [name, "-", "no accounts"]
        names = Counter(account["name"] for account in accounts)
        for account in accounts:
            title = account["name"]
            if names[title] > 1:
                title += f" ({account['id']})"
            observed = account["observed_at"]
            age = (
                "unknown"
                if observed is None
                else span(max(0, (now - parse_time(observed)).total_seconds()))
            )
            if account["error"] is not None:
                yield [name, title, f"error: {account['error']} (reading age: {age})"]
            elif not account["meters"]:
                yield [name, title, f"no quota windows reported (reading age: {age})"]
            else:
                for meter in account["meters"]:
                    yield [name, title, *window_cells(meter, now), age]


def table(data, now):
    lines = [HEADER, *rows(data, now)]
    widths = [
        max(len(line[column]) for line in lines if len(line) == len(HEADER) or column < 2)
        for column in range(len(HEADER))
    ]
    return "\n".join(
        "  ".join(cell.ljust(width) for cell, width in zip(line, widths, strict=False)).rstrip()
        for line in lines
    )


def main():
    parser = argparse.ArgumentParser(
        prog="ai-quota",
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--json", action="store_true", help="print the API response unchanged")
    args = parser.parse_args()

    url = os.environ.get("AI_QUOTA_URL")
    if not url:
        sys.exit("ai-quota: AI_QUOTA_URL is not set; it must hold the quota API's address")

    try:
        body = fetch(url)
    except (OSError, ValueError, http.client.HTTPException) as error:
        sys.exit(f"ai-quota: cannot read {url}: {error}")

    # The table is complete before any of it is printed, so a response that
    # turns bad halfway prints no numbers.
    try:
        text = table(json.loads(body), datetime.now(UTC))
    except (ValueError, KeyError, TypeError, AttributeError, OverflowError) as error:
        sys.exit(f"ai-quota: unexpected response from {url}: {type(error).__name__}: {error}")

    if args.json:
        sys.stdout.buffer.write(body)
    else:
        print(text)


if __name__ == "__main__":
    main()
