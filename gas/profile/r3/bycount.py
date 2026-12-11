"""Gas of one pc-attributed function grouped by execution count (separates deduplicated bodies).
usage: bycount.py trace.json contract fnsubstring"""
import json, sys, collections
d = json.load(open(sys.argv[1])); C = collections.defaultdict(lambda: [0, 0, collections.Counter()])
for r in d["rows"]:
    if r["contract"] == sys.argv[2] and sys.argv[3] in r["fn"]:
        c = C[r["count"]]; c[0] += r["gas"]; c[1] += 1; c[2][r["op"]] += r["count"]
tot = sum(v[0] for v in C.values()); print("total", tot)
for n, (g, k, ops) in sorted(C.items(), key=lambda x: -x[1][0])[:int(sys.argv[4]) if len(sys.argv) > 4 else 15]:
    print(f"count {n:6d}: {g:>8,} gas over {k:4d} pcs = {g/n:8.1f} gas/execution  MUL {ops['MUL']//max(n,1)} MOD {ops['MOD']//max(n,1)} MULMOD {ops['MULMOD']//max(n,1)}")
