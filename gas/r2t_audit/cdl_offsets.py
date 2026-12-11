"""state_compare.py with non-region CALLDATALOAD keyed by contract:offset; prints the differing keys.
usage: same as gas/audit/state_compare.py"""
import sys, json
from pathlib import Path
src = (Path(__file__).resolve().parent.parent / "audit" / "state_compare.py").read_text()
src = src.replace("sys.exit(0 if ok else 1)", "")
src = src.replace("else: other[nm] += n", "else: other[nm + ':' + str(off - min([i for i, _ in where[f].values()] or [0]))] += n")
exec(compile(src, "state_compare_patched", "exec"), {"__name__": "__main__"})
r = json.load(open(sys.argv[3]))
for fx, v in r.items():
    if not isinstance(v, dict) or "other_calldataload" not in v: continue
    a, b = v["other_calldataload"]
    for k in sorted(set(a) | set(b)):
        if a.get(k, 0) != b.get(k, 0): print(fx, k, a.get(k, 0), b.get(k, 0))
