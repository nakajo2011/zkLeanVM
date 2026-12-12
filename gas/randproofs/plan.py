"""Seeded plan of random valid proofs: python3 -I plan.py <count> <seed> <out_dir> <explore_dir>

Writes <out_dir>/<name>/profiles.json and one JSON line per proof to <out_dir>/plan.jsonl:
{"name", "kind", "args": [randproof arguments, with PROFILES/OUT placeholders], "params": {...}}.

What the Solidity verifier sees is the terminal node: its WHIR profile (rate, fold schedule, queries, OOD,
PoW per round) and its size d = variables of the committed polynomials (with the node's table / memory log
heights, hence every sumcheck length, tree height and the WHIR round count). The witness (keys, message,
slot, statement) changes no control flow beyond data-dependent branches. So the plan is mostly a sweep of
shape parameters:
  dsweep   d = 23..26 via the lift profile (the node verifies the lift; a heavier lift grows the node's
           tables, memory and stacked polynomial), each with a node WHIR profile valid for that d
  whir     d = 23, node WHIR profile stratified over one feature per proof (fold schedule, round count,
           rate, OOD samples, PoW placement)
  stock    the five profiles in prover/profiles
  step     the recursive-step path (two salted step programs, chains of 1..3 steps)
  control  a few proofs of one shape with other keys / messages / slots / signature counts
Application-layer zk (zk_whir + zk_piop on `direct`) and min_table_logs / signature counts vary along.
"""
import json, random, sys
from pathlib import Path

count, seed = int(sys.argv[1]), int(sys.argv[2])
out, explore_dir = Path(sys.argv[3]), Path(sys.argv[4])
here = Path(__file__).resolve().parent
stock_dir = here.parent.parent / "prover" / "profiles"
rng = random.Random(seed)
STOCK = ["demo_90_n3", "demo_90_n3_g24", "demo_90_n2", "upstream_100", "upstream_100_zk"]
stock = {n: json.loads((stock_dir / f"{n}.json").read_text()) for n in STOCK}

# Lift profiles that put the terminal node at d stacked variables (measured, see RESULTS.md).
LIFT_FOR_D = json.loads((here / "profiles" / "lift_for_d.json").read_text())
# Largest d + node rate the prover handles here without exceeding ~10 GiB (domain 2^(d+rate)).
MAX_DOMAIN = 27


def load_explore(d):
    return [json.loads(l) for l in open(explore_dir / f"{d}.jsonl")]


EXPLORE = {int(d): load_explore(int(d)) for d in LIFT_FOR_D}


def feats(c):
    r = c["rounds"]
    return {
        "first_fold": c["node"]["first_folding_factor"], "next_fold": c["node"]["subsequent_folding_factor"],
        "rounds": len(r), "rate": c["node"]["log_inv_rate"],
        "ood2": c["commitment_ood"] > 1 or any(x[4] > 1 for x in r),
        "first_pow": c["first_pow"] > 0,
        "early_fold_pow": any(x[6] > 0 for x in r[:-1]),
        "last_fold_pow": r[-1][6] > 0,
        "all_pow_zero": c["first_pow"] == 0 and all(x[5] == 0 and x[6] == 0 for x in r) and c["final"][5] == 0,
        "rs": c["node"]["rs_domain_initial_reduction_factor"],
        "final_rounds": c["final_rounds"],
    }


FEATURES = ([("first_fold", k) for k in (3, 4, 6, 7, 8, 9)] + [("next_fold", k) for k in (3, 5, 6, 7, 8, 9)]
            + [("rounds", n) for n in (1, 2, 4, 5, 6)] + [("rate", r) for r in (1, 2, 4)]
            + [("ood2", True), ("first_pow", True), ("early_fold_pow", True), ("last_fold_pow", True),
               ("all_pow_zero", True), ("rs", 3)])
rng.shuffle(FEATURES)


def pick_node(d, feature=None, cheap=True):
    cands = [c for c in EXPLORE[d] if c["node"]["log_inv_rate"] + d <= max(MAX_DOMAIN, d + 1)]
    if feature:
        k, v = feature
        want = [c for c in cands if (feats(c)[k] >= v if k == "rs" else feats(c)[k] == v)]
        cands = want or cands
    if cheap:  # keep the node's PoW budget at or below the stock profiles' 28 bits
        cands = [c for c in cands if c["node"]["grinding_bits"] <= 28] or cands
    return rng.choice(cands)


def profile(base, node=None, lift=None, zk=None, min_logs=None):
    p = json.loads(json.dumps(stock[base]))
    if node: p["node"].update(node)
    if lift: p["lift"].update(lift)
    if zk is not None:
        p["direct"]["zk_whir"] = p["direct"]["zk_piop"] = zk
    if min_logs: p["min_table_logs"] = min_logs
    return p


def xmss_args(n=None):
    n = n or rng.choice([1, 2, 3, 4, 5, 6, 8, 10, 12, 14, 16])
    return n, [str(n), "PROFILES", str(rng.randrange(1, 1 << 40)), str(rng.randrange(256)), str(rng.randrange(1, 1 << 20)), "OUT"]


plan = []


def add(kind, prof, args, params):
    name = f"{len(plan):02d}_{kind}"
    (out / name).mkdir(parents=True, exist_ok=True)
    (out / name / "profiles.json").write_text(json.dumps(prof, indent=1, sort_keys=True))
    plan.append({"name": name, "kind": kind, "args": args, "params": params})


n_control, n_stock, n_step = 3, 3, max(3, count // 10)
n_d = max(len(LIFT_FOR_D) * 2, count // 4)
n_whir = max(0, count - n_control - n_stock - n_step - n_d)
ds = sorted(int(d) for d in LIFT_FOR_D)

for i in range(n_d):  # every d at least twice, then cycle
    d = ds[i % len(ds)]
    c = pick_node(d, FEATURES[i % len(FEATURES)] if i >= len(ds) else None)
    zk = rng.random() < 0.3
    n, args = xmss_args()
    add(f"xmss_d{d}", profile("demo_90_n3", c["node"], LIFT_FOR_D[str(d)], zk), ["xmss"] + args,
        {"d": d, "node": c["node"], "lift": LIFT_FOR_D[str(d)], "app_zk": zk, "signatures": n})
for i in range(n_whir):
    f = FEATURES[(i + n_d) % len(FEATURES)]
    c = pick_node(23, f)
    zk = rng.random() < 0.3
    logs = rng.choice([None, None, [12, 8, 10], [14, 9, 12], [13, 10, 11]])
    n, args = xmss_args()
    add("xmss_whir", profile("demo_90_n3", c["node"], None, zk, logs), ["xmss"] + args,
        {"d": 23, "feature": f, "node": c["node"], "app_zk": zk, "min_table_logs": logs, "signatures": n})
for name in rng.sample(STOCK[:3], 2) + [rng.choice(STOCK[3:])]:  # upstream: at most one (15 GiB, slow)
    n, args = xmss_args()
    add(f"stock_{name}", profile(name), ["xmss"] + args, {"profile": name, "signatures": n})
for i in range(n_step):
    c = pick_node(23, FEATURES[(i + 7) % len(FEATURES)])
    salts = rng.sample(range(1, 1000), 2)
    chains = [rng.randint(1, 3), rng.randint(1, 3)]
    stmt = rng.randrange(1, 1 << 20)
    # direct must mask (zk_piop) on the step path; lift and node as the 90-bit demo / random node.
    p = profile("upstream_100_zk", c["node"])
    p["lift"] = stock["demo_90_n3"]["lift"]
    add("step", p, ["step", "PROFILES", str(stmt), str(salts[0]), str(salts[1]), str(chains[0]), str(chains[1]), "OUT"],
        {"d": 23, "node": c["node"], "salts": salts, "chains": chains, "statement": stmt})
for i in range(n_control):  # witness-only variation at the shape of xmss_n1_demo90n3
    n, args = xmss_args(rng.choice([1, 2, 3]))
    add("control", profile("demo_90_n3"), ["xmss"] + args, {"profile": "demo_90_n3", "signatures": n})

with open(out / "plan.jsonl", "w") as f:
    for p in plan: f.write(json.dumps(p) + "\n")
with open(out / "plan.tsv", "w") as f:
    for p in plan: f.write(p["name"] + "\t" + " ".join(p["args"]) + "\n")
print(len(plan), "proofs planned")
