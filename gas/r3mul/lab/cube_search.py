"""Order search for the cube kernel (square half + product half, k1/k2 shortcuts), like search.py."""
import random, sys, json, os
from multiprocessing import Pool
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); import labcore, yuleval
MASK = "0xffffffff00000000ffffffff00000000ffffffff"; LM = "0xffffffffffffffff"; B = "0x3f800000800000000"; M = "0x7f000001"
COMM = {"add", "mul", "and", "or"}
def R(e): return e if isinstance(e, str) else f"{e[0]}({', '.join(R(x) for x in e[1:])})"
def build(g):
    d = g.setdefault("d", {}); base = random.Random(g["seed"]); cnt = {}
    def V(key):
        n = cnt.get(key, 0); cnt[key] = n + 1; k = f"{key}#{n}"
        if k not in d: d[k] = base.random()
        return d[k]
    def V2(key):
        if key not in d: d[key] = base.random()
        return d[key]
    def C(op, x, y): return (op, y, x) if op in COMM and V("flip") < 0.5 else (op, x, y)
    def S(ts):  # random-order sum; tuples ("neg", x) become sub(B, x)
        ts = ts[:]; pr = [V("sh") for _ in ts]; ts = [t for _, t in sorted(zip(pr, ts), key=lambda z: z[0])]
        ts = [("sub", B, t[1]) if isinstance(t, tuple) and t[0] == "neg" else t for t in ts]
        acc = ts[0]
        for t in ts[1:]: acc = C("add", acc, t)
        return acc
    def ORS(xs):
        pr = [V("or") for _ in xs]; xs = [t for _, t in sorted(zip(pr, xs), key=lambda z: z[0])]
        acc = xs[0]
        for t in xs[1:]: acc = C("or", acc, t)
        return acc
    D = {}
    D["ae"] = C("and", ("shr", "96", "a"), MASK); D["ao"] = C("and", ("shr", "128", "a"), MASK); D["a0"] = ("shr", "224", "a")
    D["E1"] = C("mul", "ae", "ae"); D["O1"] = C("mul", "ao", "ao"); D["X1"] = ("shl", "1", C("mul", "ae", "ao"))
    D["c5a"] = C("and", ("shr", "64", "X1"), LM); D["W1"] = C("add", ("shr", "64", "E1"), "O1"); D["c6a"] = C("and", "W1", LM)
    D["c7a"] = C("and", "X1", LM); D["c8a"] = C("and", "E1", LM); D["c2a"] = C("add", ("shr", "192", "E1"), ("shr", "128", "O1"))
    D["s0"] = ("mod", S([C("mul", "a0", "a0"), "c5a", ("neg", "c8a")]), M)
    D["so"] = ORS([("shl", "64", ("mod", S([("shr", "192", "X1"), "c6a"]), M)),
                   ("mod", S([C("and", ("shr", "128", "X1"), LM), ("neg", "c6a"), "c8a"]), M)])
    D["se"] = ORS([("shl", "128", "s0"), ("shl", "64", ("mod", S(["c2a", ("neg", "c5a"), "c7a", "c8a"]), M)),
                   ("mod", S([("sub", ("shr", "64", "W1"), ("shl", "64", "c2a")), ("neg", "c7a")]), M)])
    D["E"] = C("mul", "se", "ae"); D["O"] = C("mul", "so", "ao"); D["X"] = C("add", C("mul", "se", "ao"), C("mul", "so", "ae"))
    D["c0"] = C("mul", "s0", "a0"); D["c5"] = C("and", ("shr", "64", "X"), LM); D["W"] = C("add", ("shr", "64", "E"), "O")
    D["c6"] = C("and", "W", LM); D["c7"] = C("and", "X", LM); D["c8"] = C("and", "E", LM); D["c2"] = C("add", ("shr", "192", "E"), ("shr", "128", "O"))
    out = ORS([("shl", "224", ("mod", S(["c0", "c5", ("neg", "c8")]), M)), ("shl", "192", ("mod", S([("shr", "192", "X"), "c6"]), M)),
               ("shl", "160", ("mod", S(["c2", ("neg", "c5"), "c7", "c8"]), M)),
               ("mod", C("add", C("and", "X", "0xffffffffffffffff00000000000000000000000000000000"), ("shl", "128", S([("neg", "c6"), "c8"]))), "0x7f00000100000000000000000000000000000000"),
               ("shl", "96", ("mod", S([("sub", ("shr", "64", "W"), ("shl", "64", "c2")), ("neg", "c7")]), M))])
    uses = {}
    def count(e):
        if isinstance(e, str): uses[e] = uses.get(e, 0) + 1; return
        for x in e[1:]: count(x)
    for v in D.values(): count(v)
    count(out)
    inline = {k for k in D if uses.get(k, 0) == 1 and V2("inl:" + k) < g["inl"]}
    def sub(e):
        if isinstance(e, str): return sub(D[e]) if e in inline else e
        return (e[0],) + tuple(sub(x) for x in e[1:])
    def deps(e, acc):
        if isinstance(e, str):
            if e in inline: deps(D[e], acc)
            elif e in D: acc.add(e)
            return acc
        for x in e[1:]: deps(x, acc)
        return acc
    rem = [k for k in D if k not in inline]; dep = {k: deps(D[k], set()) for k in rem}; done = set(); lets = []
    while rem:
        ready = [k for k in rem if dep[k] <= done]; k = min(ready, key=lambda k: V2("let:" + k)); rem.remove(k); done.add(k); lets.append(k)
    return "\n".join(f"let {k} := {R(sub(D[k]))}" for k in lets) + f"\nout := {R(sub(out))}"
def score(g):
    r = labcore.budget(build(g), "frozen", 1)
    if "error" in r or r["mods_total"] != 10: return (10**6, g, None)
    return (r["gas"], g, {k: r[k] for k in ("gas", "bytes", "cls")})
def rand_genome(r): return {"seed": r.randrange(1 << 30), "inl": r.choice([0, 0.5, 1])}
def mutate(g, r):
    g = json.loads(json.dumps(g)); ks = list(g["d"].keys())
    for _ in range(r.choice([1, 1, 2, 3])):
        if r.random() < 0.9: g["d"][r.choice(ks)] = r.random()
        else: g["inl"] = r.choice([0, 0.5, 1])
    return g
if __name__ == "__main__":
    n_gen, pop, seed = int(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3]); r = random.Random(seed)
    with Pool(14) as p:
        cur = sorted(p.map(score, [rand_genome(r) for _ in range(pop * 4)]), key=lambda x: x[0])[:pop]
        for gen in range(n_gen):
            res = p.map(score, [mutate(cur[r.randrange(len(cur))][1], r) for _ in range(pop * 3)])
            seen, nxt = set(), []
            for x in sorted(cur + res, key=lambda x: x[0]):
                k = json.dumps(x[1], sort_keys=True)
                if k not in seen: seen.add(k); nxt.append(x)
            cur = nxt[:pop]; print(gen, cur[0][0], cur[0][2], flush=True)
    json.dump([c[1] for c in cur[:10]], open(f"climb_cube_{seed}.json", "w"))
    print(build(cur[0][1]))
