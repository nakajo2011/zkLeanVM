"""Per-execution gas of a solc helper block starting at pc (measurement only). usage: helper.py trace.json contract pc [pc ...]"""
import json, sys
d = json.load(open(sys.argv[1])); c = sys.argv[2]
for start in map(int, sys.argv[3:]):
    rows = sorted([r for r in d["rows"] if r["contract"] == c and start <= r["pc"] < start + 60], key=lambda r: r["pc"])
    g, out = 0, []
    for r in rows:
        out.append("%s x%d" % (r["op"], r["count"])); g += r["gas"]
        if r["op"] == "JUMP": break
    n = rows[0]["count"]; print(c, start, "execs", n, "gas/exec", round(g / n, 1)); print("  " + ", ".join(out))
