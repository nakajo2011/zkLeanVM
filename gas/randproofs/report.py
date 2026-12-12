"""Tables for RESULTS.md: python3 -I report.py <out/seed dir>[,<out/seed dir>...] <existing calldata.bin>...

Each seed dir holds check.jsonl (check.sh) and manifest.jsonl (gen.sh); proofs are named <seed>/<name>.
Prints markdown: the range of every verifier-visible shape parameter over the existing proofs and over
existing + new, the saving by fold schedule, and the per-proof table (shape, generation cost, gas of both builds).
"""
import json, sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from describe import describe  # noqa: E402

rows, summary, man = [], [], {}
for seed_dir in sys.argv[1].split(","):
    seed = Path(seed_dir).name
    for l in open(Path(seed_dir) / "check.jsonl"):
        if not l.startswith("{"): continue
        r = json.loads(l)
        if r.get("summary"): summary.append(dict(r, seed=seed))
        elif "name" in r: r["name"] = f"{seed}/{r['name']}"; rows.append(r)
    for l in open(Path(seed_dir) / "manifest.jsonl"):
        m = json.loads(l); man[f"{seed}/{m['name']}"] = m
existing = [describe(open(p, "rb").read()) for p in sys.argv[2:]]


def fields(s):
    rs = s["rounds"]
    return {
        "d = WHIR variables (committed polynomials)": s["whir"]["variables"],
        "d parity": "even" if s["whir"]["variables"] % 2 == 0 else "odd",
        "node log memory": s["node_log_memory"],
        "node table logs (exec, ext, poseidon)": tuple(s["node_table_logs"]),
        "grouped sumcheck rounds (max height)": s["grouped_sumcheck_rounds"],
        "WHIR rounds (+ final)": s["whir_rounds"],
        "fold schedule": tuple(s["schedule"]),
        "first fold": s["whir"]["firstFold"], "next fold": s["whir"]["nextFold"],
        "final sumcheck rounds": s["whir"]["finalRounds"],
        "rate (log inv)": s["rate"],
        "commitment OOD": s["whir"]["commitmentOod"],
        "round OOD": tuple(r[4] for r in rs),
        "first-round queries": rs[0][3], "final queries": s["final"][3],
        "starting folding PoW": s["whir"]["firstPow"],
        "query PoW (rounds, final)": tuple(r[5] for r in rs) + (s["final"][5],),
        "folding PoW per round": tuple(r[6] for r in rs),
        "tree heights": tuple(s["tree_heights"]),
        "leaf widths (lanes)": tuple(s["leaf_widths"]),
        "openings codec": s["codec"], "bytecode log (node program)": s["bytecode_log"],
        "program dims (spark, lift, node)": tuple(s["program_dims"]),
        "fixed-program data length": s["actual_data_len"],
        "statement prefix lengths": tuple(s["prefix_lens"]),
        "spark / lift point lengths": (s["spark_point_len"], s["lift_point_len"]),
        "calldata bytes": s["bytes"],
        "est. Merkle hashes": s["merkle_hashes_est"],
    }


def rng(vals):
    c = Counter(vals)
    if all(isinstance(v, int) for v in c) and len(c) > 4:
        return f"{min(c)}..{max(c)} ({len(c)} values)"
    return ", ".join(str(v).replace(" ", "") for v in sorted(c, key=str)) + ("" if len(c) < 2 else f" ({len(c)} values)")


new = [r["shape"] for r in rows if r.get("shape")]
print("| parameter | existing 8 | existing 8 + new |\n|---|---|---|")
for k in fields(existing[0]):
    print(f"| {k} | {rng([fields(s)[k] for s in existing])} | {rng([fields(s)[k] for s in existing + new])} |")
sigs = Counter(r["signature"] for r in rows)
print(f"\n{len(rows)} new proofs, {len(sigs)} distinct verifier-visible shape signatures.\n")

# Saving by fold (first, next): leaves of 2^fold scalars go through the table kernels only for fold 4 / 5
# (widths 16 / 32); any other fold takes the generic foldLeaf loop.
by = {}
for r in rows:
    if "saving_pct" not in r: continue
    s = r["shape"]; k = (s["whir"]["firstFold"], s["whir"]["nextFold"])
    by.setdefault(k, []).append(r["saving_pct"])
print("| first fold, next fold | fold path | proofs | saving % min / median / max |\n|---|---|---|---|")
for k in sorted(by):
    v = sorted(by[k]); path = "kernels only" if set(k) <= {4, 5} else ("mixed" if set(k) & {4, 5} else "generic only")
    print(f"| {k[0]}, {k[1]} | {path} | {len(v)} | {v[0]} / {v[len(v) // 2]} / {v[-1]} |")
print()
print("| proof | d | mem / tables | schedule | rate | queries (rounds; final) | qPoW / fPoW | heights | bytes | prove s | peak GiB | orig gas | cand gas | saving % | muts (orig acc) | ok |")
print("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
for r in rows:
    s = r["shape"]; m = man.get(r["name"], {}).get("result", {})
    rs = s["rounds"]
    ok = r["orig_accepts"] and r["cand_accepts"] and r["returndata_equal"] and r["mutation_divergences"] == 0
    print(f"| {r['name']} | {s['whir']['variables']} | {s['node_log_memory']} / {','.join(map(str, s['node_table_logs']))} | "
          f"{'-'.join(map(str, s['schedule']))}+{s['whir']['finalRounds']} | {s['rate']} | "
          f"{','.join(str(x[3]) for x in rs)}; {s['final'][3]} | "
          f"{','.join(str(x[5]) for x in rs)},{s['final'][5]} / {s['whir']['firstPow']}:{','.join(str(x[6]) for x in rs)} | "
          f"{min(s['tree_heights'])}..{max(s['tree_heights'])} | {s['bytes']:,} | {m.get('seconds', '?')} | {m.get('peak_rss_gib', '?')} | "
          f"{r.get('orig_tx_gas', 0):,} | {r.get('cand_tx_gas', 0):,} | {r.get('saving_pct', '?')} | {r['mutations']} ({r['orig_accepts_mutated']}) | {'yes' if ok else '**NO**'} |")
sv = [r["saving_pct"] for r in rows if "saving_pct" in r]
if sv: print(f"\nsaving: min {min(sv)}%, max {max(sv)}%, median {sorted(sv)[len(sv)//2]}%")
for s in summary: print("\nchecker summary:", json.dumps({k: s[k] for k in ("proofs", "n_failures", "ok")}))
