import json, sys, collections
d = json.load(open(sys.argv[1])); fns = sys.argv[2:]
for f in fns:
    rows = [r for r in d["rows"] if r["fn"].endswith(":" + f)]
    tot = sum(r["gas"] for r in rows)
    by = collections.Counter(); cnt = collections.Counter()
    for r in rows: by[(r["contract"], r["op"])] += r["gas"]; cnt[(r["contract"], r["op"])] += r["count"]
    print(f"== {f} total {tot:,}")
    for k, g in by.most_common(40): print(f"   {k[0][:14]:14} {k[1]:14} n={cnt[k]:>6} gas={g:>7}")
