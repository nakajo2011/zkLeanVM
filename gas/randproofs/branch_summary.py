"""Summarize branches.py output, split into the existing 8 proofs and the new ones:
python3 -I branch_summary.py <branches.jsonl>..."""
import json, sys
LABEL = {"10": "sampleBase reject (1) / accept (0)", "11": "sampleExt5Packed 4-lane chunk rejected (1) / taken (0)",
         "12": "sampleExt5Packed single candidate rejected (1) / accepted (0)", "20": "weights inner == ONE (1) / not (0)",
         "21": "weights common == ONE (1) / not (0)", "22": "packed eq product acc == ONE (1) / not (0)",
         "23": "eq cache: even-distance reuse (0) / odd -> rebuild (1) / first (2) / no base points (3)",
         "24": "statement with empty point (1) / not (0)", "25": "hornerFrom acc == 0 start (1) / acc != 0 (0)",
         "26": "LogUp GKR padding 0/1 skipped (1) / combined (0)", "27": "grouped LogUp num == ONE (1) / general (0)",
         "30": "Merkle batches with duplicate indices", "31": "Merkle batches with leaf sibling pairs",
         "40": "leaf fold width (16, 32 kernels; others generic)"}
groups = {"existing 8": {}, "new": {}}; n = {"existing 8": 0, "new": 0}
for path in sys.argv[1:]:
    for l in open(path):
        if not l.startswith('{"file"'): continue
        p = json.loads(l); g = "new" if "/randproofs/" in p["file"] else "existing 8"; n[g] += 1
        for site, c in p["counts"].items():
            t = groups[g].setdefault(site, {})
            if site in ("30", "31", "32"):
                t["batches"] = t.get("batches", 0) + c["events"]; t["nonzero"] = t.get("nonzero", 0) + c["nonzero"]
                t["total"] = t.get("total", 0) + c["sum"]; t["proofs"] = t.get("proofs", 0) + (c["nonzero"] > 0)
            else:
                for k, v in c.items(): t[k] = t.get(k, 0) + v
print(f"| site | existing 8 ({n['existing 8']} proofs) | new ({n['new']} proofs) |\n|---|---|---|")
for site in sorted(LABEL):
    def fmt(g):
        c = groups[g].get(site)
        if not c: return "never reached"
        if site in ("30", "31"): return f"{c['nonzero']} of {c['batches']} batches ({c['proofs']} proofs), {c['total']} in all"
        return ", ".join(f"{k}: {v}" for k, v in sorted(c.items(), key=lambda kv: int(kv[0])))
    print(f"| {site} {LABEL[site]} | {fmt('existing 8')} | {fmt('new')} |")
