"""Per-function gas difference between two attr.py outputs. usage: attrdiff.py before.txt after.txt"""
import re, sys
def load(p):
    d = {}
    for line in open(p):
        m = re.match(r"\s+([\d,]+)\s+[\d.]+%\s+.*?\s(\S+\.sol:.*)$", line) or re.match(r"\s+([\d,]+)\s+[\d.]+%\s+(\S+\.sol:.*)$", line)
        if m: d.setdefault(m.group(2), int(m.group(1).replace(",", "")))
    return d
a, b = load(sys.argv[1]), load(sys.argv[2])
rows = sorted(((b.get(k, 0) - a.get(k, 0), k, a.get(k, 0), b.get(k, 0)) for k in set(a) | set(b)), key=lambda r: r[0])
for r in rows:
    if abs(r[0]) >= 1000: print(f"{r[0]:>9,} {r[2]:>9,} -> {r[3]:>9,}  {r[1]}")
