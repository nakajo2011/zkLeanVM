"""Executed-opcode comparison of two gas/profile/trace.py outputs (original vs candidate).

usage: python3 -I opcode_diff.py orig.json cand.json
Prints per-opcode count/gas deltas, the invariants that must hold if only safety checks were removed
(KECCAK256 count and byte histogram, MULMOD/ADDMOD/MUL/MOD, CALLDATALOAD/CALLDATACOPY, calls, returns,
copy sizes), and the per-function gas delta.
"""
import collections, json, sys

a, b = (json.load(open(p)) for p in sys.argv[1:3])

def ops(d):
    c = collections.defaultdict(lambda: [0, 0])
    for r in d["rows"]:
        x = c[r["op"]]; x[0] += r["count"]; x[1] += r["gas"]
    return c

oa, ob = ops(a), ops(b)
print(f"gasUsed {a['gasUsed']:,} -> {b['gasUsed']:,} ({b['gasUsed'] - a['gasUsed']:+,})")
print("| op | count orig | count cand | d count | d gas |\n|---|---:|---:|---:|---:|")
tot = 0
for op in sorted(set(oa) | set(ob), key=lambda o: (ob[o][1] - oa[o][1])):
    dc, dg = ob[op][0] - oa[op][0], ob[op][1] - oa[op][1]; tot += dg
    if dc or dg: print(f"| {op} | {oa[op][0]:,} | {ob[op][0]:,} | {dc:+,} | {dg:+,} |")
print(f"| total | | | | {tot:+,} |")

def kec(d):
    h = collections.Counter()
    for k in d["kec"]: h[k["size"]] += k["count"]
    return h
ka, kb = kec(a), kec(b)
print("KECCAK256 histogram identical:", ka == kb, "count", sum(ka.values()), sum(kb.values()),
      "bytes", sum(s * n for s, n in ka.items()), sum(s * n for s, n in kb.items()))
inv = ("MULMOD", "ADDMOD", "MUL", "MOD", "KECCAK256", "CALLDATALOAD", "CALLDATACOPY", "STATICCALL", "CALL",
       "RETURNDATACOPY", "MCOPY", "EXP", "DIV", "RETURN", "REVERT")
print("unchanged counts:", {o: oa[o][0] == ob[o][0] for o in inv if oa[o][0] or ob[o][0]})
print("copies identical:", a["copy"] == b["copy"], " returns identical:", a["rets"] == b["rets"],
      " call arg/ret sizes identical:", [(c["to"], c["argsLen"], c["retLen"]) for c in a["calls"]] == [(c["to"], c["argsLen"], c["retLen"]) for c in b["calls"]])

fa, fb = collections.Counter(), collections.Counter()
for r in a["rows"]: fa[r["fn"]] += r["gas"]
for r in b["rows"]: fb[r["fn"]] += r["gas"]
print("per-function gas delta (top 25):")
for fn in sorted(set(fa) | set(fb), key=lambda f: fb[f] - fa[f])[:25]:
    print(f"  {fb[fn] - fa[fn]:+10,}  {fn}")
