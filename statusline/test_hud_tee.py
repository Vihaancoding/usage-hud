"""Run: /usr/bin/python3 -I statusline/test_hud_tee.py"""
import json, os, subprocess, sys, tempfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hud_tee import save

d = tempfile.mkdtemp()
p = os.path.join(d, "sub", "usage.json")
rl = {"five_hour": {"used_percentage": 23.5, "resets_at": 1738425600}, "seven_day": {"used_percentage": 41.2, "resets_at": 1738857600}}
save(json.dumps({"model": {}, "rate_limits": rl}).encode(), p)
assert json.load(open(p))["rate_limits"] == rl
save(b'{"model": {}}', p)          # no rate_limits: keep the last good file
save(b"not json", p)               # garbage: no crash, file untouched
assert json.load(open(p))["rate_limits"] == rl
assert [f for f in os.listdir(os.path.dirname(p))] == ["usage.json"]  # no stray temp files

# Stale idle session (lower % in the same window, or an older window) must not overwrite.
def put(fh, fr, sh, sr):
    save(json.dumps({"rate_limits": {"five_hour": {"used_percentage": fh, "resets_at": fr},
                                     "seven_day": {"used_percentage": sh, "resets_at": sr}}}).encode(), p)
    return json.load(open(p))["rate_limits"]
r = put(10, 1738425600, 30, 1738857600)
assert r["five_hour"]["used_percentage"] == 23.5 and r["seven_day"]["used_percentage"] == 41.2, r
r = put(5, 1738400000, 99, 1738800000)  # older windows, even with a higher %
assert r == rl, r
r = put(1, 1738443600, 41.2, 1738857600)  # new 5h window resets the value down
assert r["five_hour"] == {"used_percentage": 1, "resets_at": 1738443600} and r["seven_day"] == rl["seven_day"], r

# Pass-through: downstream gets stdin byte-for-byte and its output and exit code come back.
here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "hud_tee.py")
r = subprocess.run([sys.executable, "-I", here, "cat"], input=b'{"x":1}', capture_output=True)
assert r.stdout == b'{"x":1}' and r.returncode == 0, r
print("ok")
