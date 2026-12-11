"""CALLDATALOAD / CALLDATACOPY counts per (contract file:function) in two trace.py outputs."""
import collections, json, sys
a, b = (json.load(open(p)) for p in sys.argv[1:3])
def c(d):
    x = collections.Counter()
    for r in d["rows"]:
        if r["op"] in ("CALLDATALOAD", "CALLDATACOPY"): x[(r["op"], r["fn"])] += r["count"]
    return x
ca, cb = c(a), c(b)
for k in sorted(set(ca) | set(cb)):
    if ca[k] != cb[k]: print(k, ca[k], cb[k], cb[k] - ca[k])
