"""Random/hill-climb search over Yul formulations of the ext5 product kernel (same DAG of operations, different
statement order / operand order / sum association / output tree), scored by the compiled body gas (labcore)."""
import random, sys, json, os
from multiprocessing import Pool
sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__))); import labcore
MASK = "0xffffffff00000000ffffffff00000000ffffffff"; LM = "0xffffffffffffffff"; B = "0x3f800000800000000"; M = "0x7f000001"
COMM = {"add", "mul", "and", "or"}
def R(e, rnd):  # render with random commutative order (decided by genome dict)
    if isinstance(e, str): return e
    op, *args = e
    return f"{op}({', '.join(R(x, rnd) for x in args)})"
def build(g, kind="mul"):
    """g: genome dict of choices. Returns Yul body."""
    d = g.setdefault("d", {}); base = random.Random(g["seed"]); cnt = {}
    def V(key):
        n = cnt.get(key, 0); cnt[key] = n + 1; k = f"{key}#{n}"
        if k not in d: d[k] = base.random()
        return d[k]
    class _R:
        def random(self): return V("r")
        def shuffle(self, xs):
            pr = [V("sh") for _ in xs]; xs[:] = [x for _, x in sorted(zip(pr, xs), key=lambda t: t[0])]
        def choice(self, xs):
            return min(xs, key=lambda k: V2("let:" + k))
    def V2(key):
        if key not in d: d[key] = base.random()
        return d[key]
    rng = _R()
    def C(op, x, y):  # commutative operand order
        return (op, y, x) if op in COMM and V("flip") < 0.5 else (op, x, y)
    defs = {}
    defs["ae"] = C("and", ("shr", "96", "a"), MASK); defs["ao"] = C("and", ("shr", "128", "a"), MASK)
    defs["be"] = C("and", ("shr", "96", "b"), MASK); defs["bo"] = C("and", ("shr", "128", "b"), MASK)
    defs["even"] = C("mul", "ae", "be"); defs["odd"] = C("mul", "ao", "bo")
    defs["cross"] = C("add", C("mul", "ae", "bo"), C("mul", "ao", "be"))
    defs["c0"] = C("mul", ("shr", "224", "a"), ("shr", "224", "b"))
    if kind == "muladd":
        defs["odd"] = C("add", defs["odd"], C("and", ("shr", "32", "c"), "0x000000000000000000000000ffffffff00000000ffffffff0000000000000000"))
        defs["cross"] = C("add", defs["cross"], C("and", "c", "0x00000000ffffffff00000000ffffffff00000000000000000000000000000000"))
        defs["c0"] = C("add", defs["c0"], ("shr", "224", "c"))
    if kind == "square":
        del defs["be"], defs["bo"]
        defs["even"] = ("mul", "ae", "ae"); defs["odd"] = ("mul", "ao", "ao")
        defs["cross"] = ("shl", "1", C("mul", "ae", "ao"))
        defs["a0"] = ("shr", "224", "a"); defs["c0"] = ("mul", "a0", "a0")
    if kind == "eq":
        defs["s"] = C("add", ("shr", "96", "a"), ("shr", "96", "b"))
    defs["c1"] = ("shr", "192", "cross"); defs["c2"] = C("add", ("shr", "192", "even"), ("shr", "128", "odd"))
    defs["c3"] = C("and", ("shr", "128", "cross"), LM)
    if g.get("k2"):
        defs["W"] = C("add", ("shr", "64", "even"), "odd")
        defs["c4"] = ("sub", ("shr", "64", "W"), ("shl", "64", "c2"))
    else:
        defs["c4"] = C("add", C("and", ("shr", "128", "even"), LM), C("and", ("shr", "64", "odd"), LM))
    defs["c5"] = C("and", ("shr", "64", "cross"), LM); defs["c6"] = C("and", "W", LM) if g.get("k2") else C("and", C("add", ("shr", "64", "even"), "odd"), LM)
    defs["c7"] = C("and", "cross", LM); defs["c8"] = C("and", "even", LM)
    BB = {i: B for i in range(5)}
    if kind == "eq" and g.get("k3"):  # fold 2p (+1 in lane 0) into the bias: 2*(B + p) = 2B + 2p, 2*(p+1)/2 = p + 1
        BB = {0: "0x3f8000008be800002", 2: "0x3f80000087f000001", 3: "0x3f80000087f000001", 4: "0x3f80000087f000001", 1: B}
    terms = {0: ["c0", "c5", ("sub", BB[0], "c8")], 1: ["c1", "c6"], 2: ["c2", ("sub", BB[2], "c5"), "c7", "c8"],
             3: ["c3", ("sub", BB[3], "c6"), "c8"], 4: ["c4", ("sub", BB[4], "c7")]}
    shifts = {0: "224", 1: "192", 2: "160", 3: "128", 4: "96"}
    lanes = {}
    for i, ts in terms.items():
        ts = ts[:]; rng.shuffle(ts)
        if g["subend"] and any(isinstance(t, tuple) for t in ts):  # x + B - y form
            neg = next(t for t in ts if isinstance(t, tuple)); ts.remove(neg); ts.append(("addB", neg[2], neg[1]))
        acc = ts[0]
        for t in ts[1:]:
            if isinstance(t, tuple) and t[0] == "addB": acc = ("sub", C("add", acc, t[2]), t[1])
            else: acc = C("add", acc, t)
        if i == 3 and g.get("k1"):
            ts2 = [t for t in ts if t != "c3"]
            acc = ts2[0]
            for t in ts2[1:]:
                if isinstance(t, tuple) and t[0] == "addB": acc = ("sub", C("add", acc, t[2]), t[1])
                else: acc = C("add", acc, t)
            X = C("add", C("and", "cross", "0xffffffffffffffff00000000000000000000000000000000"), ("shl", "128", acc))
            if kind == "eq":
                lanes[i] = ("mod", ("sub", ("shl", "1", X) if g.get("k3") else C("add", ("shl", "1", X), "0xfe00000200000000000000000000000000000000"), C("and", ("shl", "96", "s"), "0xffffffff00000000000000000000000000000000")), "0x7f00000100000000000000000000000000000000")
            else:
                lanes[i] = ("mod", X, "0x7f00000100000000000000000000000000000000")
            continue
        if kind == "eq":
            sl = {0: ("shr", "128", "s"), 1: C("and", ("shr", "96", "s"), "0xffffffff"), 2: C("and", ("shr", "64", "s"), "0xffffffff"), 3: C("and", ("shr", "32", "s"), "0xffffffff"), 4: C("and", "s", "0xffffffff")}[i]
            lanes[i] = ("shl", shifts[i], ("mod", ("sub", ("shl", "1", acc) if (g.get("k3") and i != 1) else C("add", ("shl", "1", acc), "0xfe000003" if i == 0 else "0xfe000002"), sl), M))
            continue
        lanes[i] = ("shl", shifts[i], ("mod", acc, M))
    order = list(range(5)); rng.shuffle(order)
    if g["tree"] == "left":
        out = lanes[order[0]]
        for i in order[1:]: out = C("or", out, lanes[i])
    else:
        out = C("or", C("or", lanes[order[0]], lanes[order[1]]), C("or", C("or", lanes[order[2]], lanes[order[3]]), lanes[order[4]]))
    # which single-use defs to inline
    uses = {}
    def count(e):
        if isinstance(e, str): uses[e] = uses.get(e, 0) + 1; return
        for x in e[1:]: count(x)
    for v in defs.values(): count(v)
    count(out)
    inline = {k for k in defs if uses.get(k, 0) == 1 and rng.random() < g["inl"]}
    def sub(e):
        if isinstance(e, str): return sub(defs[e]) if e in inline else e
        return (e[0],) + tuple(sub(x) for x in e[1:])
    # topological random order of remaining lets
    rem = [k for k in defs if k not in inline]; done = set(); lets = []
    def deps(e, acc):
        if isinstance(e, str):
            if e in inline: deps(defs[e], acc)
            elif e in defs: acc.add(e)
            return acc
        for x in e[1:]: deps(x, acc)
        return acc
    D = {k: deps(defs[k], set()) for k in rem}
    while rem:
        ready = [k for k in rem if D[k] <= done]
        # bias: prefer late placement of lets (closer to first use) with prob
        k = rng.choice(ready); rem.remove(k); done.add(k); lets.append(k)
    return "\n".join(f"let {k} := {R(sub(defs[k]), rng)}" for k in lets) + f"\nout := {R(sub(out), rng)}"
KIND = os.environ.get("KIND", "mul")
def score(g):
    body = build(g, KIND)
    r = labcore.budget(body, g.get("cfg", "frozen"), 3 if KIND == "muladd" else 1 if KIND == "square" else 2)
    if "error" in r or r["mods_total"] != 5: return (10**6, g, None)
    return (r["gas"], g, {k: r[k] for k in ("gas", "steps", "bytes", "cls")})
def rand_genome(rng):
    return {"seed": rng.randrange(1 << 30), "flip": 0, "subend": rng.random() < 0.5,
            "tree": rng.choice(["left", "bal"]), "inl": rng.choice([0, 0.5, 1]), "k1": rng.random() < 0.5, "k2": rng.random() < 0.5, "k3": True}
def mutate(g, r):
    g = json.loads(json.dumps(g)); ks = list(g["d"].keys())
    for _ in range(r.choice([1, 1, 2, 3])):
        if ks and r.random() < 0.85: g["d"][r.choice(ks)] = r.random()
        else:
            k = r.choice(["subend", "tree", "inl", "k1", "k2"])
            g[k] = {"subend": not g["subend"], "tree": "bal" if g["tree"] == "left" else "left", "inl": r.choice([0, 0.5, 1]), "k1": not g["k1"], "k2": not g["k2"]}[k]
    return g
def climb(n_gen, pop, seed, start=None):
    r = random.Random(seed)
    gs = start or [rand_genome(r) for _ in range(pop * 4)]
    with Pool(14) as p:
        cur = sorted(p.map(score, gs), key=lambda x: x[0])[:pop]
        for gen in range(n_gen):
            kids = [mutate(cur[r.randrange(len(cur))][1], r) for _ in range(pop * 3)]
            res = p.map(score, kids)
            allr = sorted(cur + res, key=lambda x: x[0]); seen, nxt = set(), []
            for x in allr:
                key = json.dumps(x[1], sort_keys=True)
                if key not in seen: seen.add(key); nxt.append(x)
            cur = nxt[:pop]
            print(gen, cur[0][0], cur[0][2], flush=True)
    return cur
if __name__ == "__main__" and sys.argv[1] == "climb":
    cur = climb(int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4]))
    json.dump([c[1] for c in cur[:10]], open(f"climb_{KIND}_{sys.argv[4]}.json", "w"))
    print(build(cur[0][1], KIND))
elif __name__ == "__main__":
    n = int(sys.argv[1]); rng = random.Random(int(sys.argv[2]) if len(sys.argv) > 2 else 1)
    gs = [rand_genome(rng) for _ in range(n)]
    with Pool(14) as p: res = p.map(score, gs)
    res.sort(key=lambda x: x[0])
    for s, g, info in res[:8]: print(s, json.dumps(g), info)
    import collections; print("hist", sorted(collections.Counter(r[0] for r in res).items())[:15])
    json.dump([r[1] for r in res[:20]], open("best_genomes.json", "w"))
