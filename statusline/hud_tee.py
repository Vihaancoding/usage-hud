"""Statusline wrapper: save rate_limits for the HUD, then pass stdin unchanged to the real statusline.

Usage (settings.json statusLine.command):
  /usr/bin/python3 -I /path/to/hud_tee.py <real statusline command...>
Must never break the statusline: any save error is swallowed.
"""
import json
import os
import subprocess
import sys
import tempfile
import time

OUT = os.path.expanduser("~/Library/Application Support/UsageHUD/usage.json")


def merge(old, new):
    """Every open session writes here, idle ones with stale values. Usage only rises within a
    window, so per window keep the max for the same resets_at, and the newest resets_at wins."""
    out = dict(old)
    for k, w in new.items():
        cur = old.get(k)
        if not isinstance(w, dict) or "resets_at" not in w:
            continue
        if not isinstance(cur, dict) or w["resets_at"] > cur.get("resets_at", 0):
            out[k] = w
        elif w["resets_at"] == cur["resets_at"] and w.get("used_percentage", 0) > cur.get("used_percentage", 0):
            out[k] = w
    return out


def save(raw, path=OUT):
    try:
        limits = json.loads(raw).get("rate_limits")
        if not limits:  # absent before the session's first API response, or on API-key accounts
            return
        try:
            with open(path) as f:
                old = json.load(f)["rate_limits"]
        except (OSError, ValueError, KeyError, TypeError):
            old = {}
        merged = merge(old, limits)
        if merged == old:
            return  # nothing new; also keeps captured_at meaning "last time a value changed"
        os.makedirs(os.path.dirname(path), exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), suffix=".tmp")
        with os.fdopen(fd, "w") as f:
            json.dump({"captured_at": int(time.time()), "rate_limits": merged}, f)
        os.replace(tmp, path)  # atomic: the HUD never reads a half-written file
    except Exception:
        pass


def main():
    raw = sys.stdin.buffer.read()
    save(raw)
    if len(sys.argv) > 1:
        sys.exit(subprocess.run(sys.argv[1:], input=raw).returncode)


if __name__ == "__main__":
    main()
