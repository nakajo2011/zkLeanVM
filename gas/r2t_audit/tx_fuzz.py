"""Transcript-region differential fuzzer: original (baseline or HEAD~1 build) vs candidate.

usage (gas container, cwd verifier/):
  python3 -I ../gas/r2t_audit/tx_fuzz.py <orig_dir> <cand_dir> <abi_artifact.json> <seed> <n_per_fixture> <out.json> <calldata.bin>...

Reuses the ABI codec of gas/audit/shape_fuzz.py. Every case edits only bytes-typed proof fields whose
name contains "transcript" (in place, or length +-k): LE-u32 lanes set to boundary values
(p-1, p, p+1, 2^31-1, 2^31, 0xff000000, 0xff000001, 2^32-1, v+p), 1-3 lanes at once, random
bytes/bits, nonzero padding bytes, zero/ff 32-byte blocks, truncation / extension. Compares success,
returndata and revert data.
"""
import json, random, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

src = (Path(__file__).resolve().parent.parent / "audit" / "shape_fuzz.py").read_text()
codec = src[src.index("import json"):src.index("# ---------------------------------------------------------------- chain")]
chain = src[src.index("# ---------------------------------------------------------------- chain"):src.index("    rng = random.Random(seed)")]
ns = {"__name__": "shape"}
exec(codec, ns)
exec(chain.replace("try:\n    for _ in range(200)", "if True:\n    for _ in range(200)", 1), ns)
P, M = ns["P"], ns["M"]
seed, n_per, out_path = int(sys.argv[4]), int(sys.argv[5]), Path(sys.argv[6])
fixtures = [Path(p) for p in sys.argv[7:]]
call, A, B = ns["call"], ns["A"], ns["B"]
INPUTS, walk, get, put, name_at, encode_seq = ns["INPUTS"], ns["walk"], ns["get"], ns["put"], ns["name_at"], ns["encode_seq"]

def le(v): return (v % 2**32).to_bytes(4, "little")
VALS = [P - 1, P, P + 1, 2**31 - 1, 2**31, 0xff000000, 0xff000001, 2**32 - 1, 0]

def mutate(v, rng):
    b = bytearray(v); n = len(b); k = rng.randrange(10); lab = ""
    if n < 4: return b + b"\x01", "grow"
    if k <= 2:
        for _ in range(1 + (k == 2) + rng.randrange(2) * (k == 2)):
            o = rng.randrange(n // 4) * 4
            x = rng.choice(VALS + ["+p"])
            if x == "+p": x = int.from_bytes(b[o:o+4], "little") + P
            b[o:o+4] = le(x); lab += f"lane@{o}={x:#x} "
    elif k == 3:
        o = rng.randrange(n); b[o] = (b[o] + rng.randrange(1, 256)) % 256; lab = f"byte@{o}"
    elif k == 4:
        o = rng.randrange(n); b[o] ^= 1 << rng.randrange(8); lab = f"bit@{o}"
    elif k == 5:
        # a high byte of a lane (sets bits 24..31): the cheap rejection-test region
        o = rng.randrange(n // 4) * 4 + 3; b[o] = rng.choice([0x7f, 0x80, 0xff, 0x7e]); lab = f"hi@{o}={b[o]:#x}"
    elif k == 6:
        w = rng.randrange(max(1, n // 32)) * 32; b[w:w+32] = rng.choice([bytes(32), b"\xff" * 32]); lab = f"blk@{w}"
    elif k == 7:
        c = rng.randrange(1, 41); b = b[:-c]; lab = f"trunc{c}"
    elif k == 8:
        c = rng.randrange(1, 41); b = b + bytes([rng.choice([0, 1])]) * c; lab = f"ext{c}"
    else:
        # nonzero byte in what is zero now (likely padding)
        zs = [i for i in range(0, n, 1) if b[i] == 0]
        o = rng.choice(zs) if zs else 0; b[o] = rng.randrange(1, 256); lab = f"pad@{o}"
    return bytes(b), lab

rng = random.Random(seed)
result = {"seed": seed, "fixtures": {}, "divergences": []}
try:
    for fx in fixtures:
        data = fx.read_bytes(); sel = data[:4]
        rec = []; tree = ns["decode_seq"](INPUTS, data, 4, (), rec)
        paths = [p for p, t in walk(tree) if p and t["type"] == "bytes" and "transcript" in name_at(p).lower()]
        assert paths, "no transcript field"
        cases = []
        for i in range(n_per):
            p = rng.choice(paths); v = get(tree, p)
            nv, lab = mutate(v, rng)
            cases.append((f"{name_at(p)} {lab}", sel + encode_seq(INPUTS, put(tree, p, nv))))
        va, vb = call(A, data), call(B, data)
        def one(c): return c[0], c[1], call(A, c[1]), call(B, c[1])
        acc = div = 0; kinds = {}
        with ThreadPoolExecutor(8) as ex:
            for lab, cd, x, y in ex.map(one, cases):
                k = "accept" if x[0] else (x[1][:10] if isinstance(x[1], str) else "?")
                kinds[k] = kinds.get(k, 0) + 1; acc += x[0]
                if x != y:
                    div += 1
                    rp = out_path.parent / f"repro_tx_{fx.parent.name}_{div}.bin"; rp.write_bytes(cd)
                    result["divergences"].append({"fixture": fx.parent.name, "case": lab, "orig": x, "cand": y, "repro": str(rp)})
        name = fx.parent.name
        result["fixtures"][name] = {"valid_same": va == vb and va[0], "fields": [name_at(p) for p in paths],
                                    "cases": len(cases), "orig_accepts": acc, "divergences": div, "orig_outcomes": kinds}
        print(json.dumps({name: result["fixtures"][name]}), flush=True)
finally:
    ns["node"].terminate()
result["total_cases"] = sum(f["cases"] for f in result["fixtures"].values())
result["ok"] = not result["divergences"] and all(f["valid_same"] for f in result["fixtures"].values())
out_path.write_text(json.dumps(result, indent=1))
print(json.dumps({"total_cases": result["total_cases"], "ok": result["ok"], "divergences": len(result["divergences"])}))
