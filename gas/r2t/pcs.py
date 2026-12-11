import json, sys
d = json.load(open(sys.argv[1])); c = sys.argv[2]; f = sys.argv[3]; mn = int(sys.argv[4])
rows = sorted([r for r in d["rows"] if r["contract"] == c and r["fn"].endswith(":" + f) and r["count"] >= mn], key=lambda r: r["pc"])
for r in rows: print(r["pc"], r["op"], r["count"], r["gas"])
