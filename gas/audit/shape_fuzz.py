"""Structure-aware differential fuzzer for verify(Program, Proof): original vs candidate bytecode.

usage (gas container, cwd verifier/):
  python3 -I ../gas/audit/shape_fuzz.py <orig_dir> <cand_dir> <abi_artifact.json> <seed> <n_random> <out.json> <calldata.bin>...

orig_dir / cand_dir hold <Name>.json or <Name>.sol/<Name>.json with the deploy bytecode (same layout as
gas/harness/diff.py, whose deploy/call approach is copied here; the harness itself is frozen).

The calldata is decoded with the verify() ABI into a tree. Cases:
  leaf   : every scalar field of Program and Proof (and up to 6 elements of every array) set to
           boundary values (0, 1, v+-1, 255, 256, 2^31, 2^32-1, P-1, P, 2^255, 2^256-1, ...), re-encoded
  shape  : every dynamic array / bytes: empty, drop first/last, duplicate last, append 0/P, double,
           truncate/extend bytes by 1/32/half; every tuple[] element dropped/duplicated
  raw    : every ABI head offset and length word of the ORIGINAL encoding rewritten in place
           (0, +-1, +-32, 2^32, 2^64, 2^255, 2^256-1, pointer to another dynamic member), i.e.
           non-canonical encodings the re-encoder cannot produce
  random : n_random combinations of 2-4 of the above leaf/shape edits
Compares (success, returndata) and, on revert, the revert data (Panic code / custom error), reporting
accept/reject divergences and revert-data divergences separately.
"""
import json, random, socket, subprocess, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

orig_dir, cand_dir, abi_path = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
seed, n_random, out_path = int(sys.argv[4]), int(sys.argv[5]), Path(sys.argv[6])
fixtures = [Path(p) for p in sys.argv[7:]]
NAMES = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds", "LeanVmGroupedTerminalVerifier")
P = 2130706433
M = 2 ** 256

# ---------------------------------------------------------------- ABI codec (subset used by verify)
abi = json.loads(abi_path.read_text())["abi"]
INPUTS = [x for x in abi if x.get("name") == "verify"][0]["inputs"]

def is_dynamic(t):
    ty = t["type"]
    if ty in ("bytes", "string") or ty.endswith("[]"): return True
    if ty.startswith("tuple") and ty.endswith("]"):
        return is_dynamic(elem(t))
    if ty == "tuple": return any(is_dynamic(c) for c in t["components"])
    return False

def elem(t):
    ty = t["type"]; base = ty[:ty.rindex("[")]
    e = dict(t); e["type"] = base
    return e

def static_len(t):
    ty = t["type"]
    if ty.endswith("]") and not ty.endswith("[]"):
        n = int(ty[ty.rindex("[") + 1:-1]); return n * static_len(elem(t))
    if ty == "tuple": return sum(static_len(c) for c in t["components"])
    return 32

def word(b, o):
    return int.from_bytes(b[o:o + 32], "big")

def decode(t, b, base, pos, path, rec):
    """Decode value of type t whose head is at absolute position pos (base = start of enclosing tuple)."""
    ty = t["type"]
    if is_dynamic(t):
        off = word(b, pos); rec.append(("offset", pos, path)); start = base + off
        return decode_tail(t, b, start, path, rec)
    return decode_tail(t, b, pos, path, rec)

def decode_tail(t, b, start, path, rec):
    ty = t["type"]
    if ty == "bytes":
        n = word(b, start); rec.append(("length", start, path)); return bytes(b[start + 32:start + 32 + n])
    if ty.endswith("[]"):
        n = word(b, start); rec.append(("length", start, path)); e = elem(t)
        return decode_seq([e] * n, b, start + 32, path, rec)
    if ty.endswith("]"):
        n = int(ty[ty.rindex("[") + 1:-1]); e = elem(t)
        return decode_seq([e] * n, b, start, path, rec)
    if ty == "tuple":
        return decode_seq(t["components"], b, start, path, rec)
    return word(b, start)

def decode_seq(types, b, start, path, rec):
    out = []; pos = start
    for i, t in enumerate(types):
        out.append(decode(t, b, start, pos, path + (i,), rec))
        pos += 32 if is_dynamic(t) else static_len(t)
    return out

def encode(t, v):
    ty = t["type"]
    if ty == "bytes":
        pad = (-len(v)) % 32; return len(v).to_bytes(32, "big") + v + b"\0" * pad
    if ty.endswith("[]"):
        return len(v).to_bytes(32, "big") + encode_seq([elem(t)] * len(v), v)
    if ty.endswith("]"):
        return encode_seq([elem(t)] * len(v), v)
    if ty == "tuple": return encode_seq(t["components"], v)
    return (v % M).to_bytes(32, "big")

def encode_seq(types, vals):
    heads = []; tails = b""
    hl = sum(32 if is_dynamic(t) else static_len(t) for t in types)
    for t, v in zip(types, vals):
        if is_dynamic(t):
            heads.append((hl + len(tails)).to_bytes(32, "big")); tails += encode(t, v)
        else:
            heads.append(encode(t, v))
    return b"".join(heads) + tails

ROOT = {"type": "tuple", "components": INPUTS}

def type_at(path):
    t = ROOT
    for i in path:
        ty = t["type"]
        t = t["components"][i] if ty == "tuple" else elem(t)
    return t

def name_at(path):
    t = ROOT; names = []
    for i in path:
        ty = t["type"]
        if ty == "tuple": t = t["components"][i]; names.append(t["name"])
        else: t = elem(t); names.append(f"[{i}]")
    return ".".join(names).replace(".[", "[")

def get(tree, path):
    for i in path: tree = tree[i]
    return tree

def put(tree, path, v):
    import copy
    tree = copy.deepcopy(tree)
    get(tree, path[:-1])[path[-1]] = v
    return tree

# ---------------------------------------------------------------- mutation generation
def leaf_values(v):
    s = {0, 1, 2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 255, 256, 257, 2 ** 31, 2 ** 32 - 1, 2 ** 32,
         P - 1, P, P + 1, 2 ** 64, 2 ** 128, 2 ** 255, M - 1, M - 2, (v + 1) % M, (v - 1) % M, (2 * v) % M,
         v ^ (1 << 224), v | 1}
    s.discard(v); return sorted(s)

def walk(tree, path=()):
    """Yield (path, type) for every node."""
    t = type_at(path) if path else ROOT
    yield path, t
    ty = t["type"]
    if ty in ("bytes",) or not (ty == "tuple" or ty.endswith("]")): return
    for i in range(len(tree)):
        if ty.endswith("]") and i >= 6 and i < len(tree) - 2: continue  # first 6 + last 2 elements
        yield from walk(tree[i], path + (i,))

def structured(tree):
    for path, t in walk(tree):
        if not path: continue
        ty = t["type"]; v = get(tree, path); nm = name_at(path)
        if ty == "uint256":
            for x in leaf_values(v): yield f"leaf {nm}={x:#x}", put(tree, path, x)
        elif ty == "bytes":
            n = len(v)
            for label, nv in (("empty", b""), ("-1", v[:-1]), ("-32", v[:-32]), ("+1", v + b"\0"),
                              ("+32", v + b"\0" * 32), ("+32nz", v + b"\x01" * 32), ("half", v[:n // 2]),
                              ("dropfirst32", v[32:]), ("x2", v + v)):
                yield f"bytes {nm} {label}", put(tree, path, nv)
        elif ty.endswith("[]"):
            e = elem(t); zero = encode_zero(e)
            opts = [("empty", []), ("+0", v + [zero]), ("x2", v + v)]
            if v:
                opts += [("droplast", v[:-1]), ("dropfirst", v[1:]), ("duplast", v + [v[-1]]), ("dupfirst", [v[0]] + v)]
            if e["type"] == "uint256":
                opts += [("+P", v + [P]), ("+1", v + [1]), ("+max", v + [M - 1])]
            for label, nv in opts:
                yield f"array {nm} {label} (len {len(v)}->{len(nv)})", put(tree, path, nv)

def encode_zero(t):
    ty = t["type"]
    if ty == "bytes": return b""
    if ty.endswith("[]"): return []
    if ty.endswith("]"): return [encode_zero(elem(t))] * int(ty[ty.rindex("[") + 1:-1])
    if ty == "tuple": return [encode_zero(c) for c in t["components"]]
    return 0

def raw(data, rec):
    dyn = sorted({p for k, p, _ in rec if k == "offset"})
    for kind, pos, path in rec:
        old = word(data, pos); nm = name_at(path)
        vals = {0, 1, 31, 32, 64, 2 ** 32, 2 ** 64, 2 ** 255, M - 1, M - 32, (old + 1) % M, (old - 1) % M,
                (old + 32) % M, (old - 32) % M, (old * 2) % M, len(data)}
        if kind == "length": vals |= {old + 2, old + 8, 2 ** 31, 2 ** 40, old // 2}
        if kind == "offset":  # redirect to the target of every other offset word (relative values differ)
            for q in dyn[:40]: vals.add(word(data, q))
        vals.discard(old)
        for x in sorted(vals):
            b = bytearray(data); b[pos:pos + 32] = (x % M).to_bytes(32, "big")
            yield f"raw {kind} {nm}@{pos}={x:#x}", bytes(b)

# ---------------------------------------------------------------- chain
def load(d, n):
    f = d / f"{n}.json"
    if not f.exists(): f = d / f"{n}.sol/{n}.json"
    a = json.loads(f.read_text()); b = a["bytecode"]
    return b["object"] if isinstance(b, dict) else b

with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"
def rpc(method, params):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as r: out = json.load(r)
    if "error" in out: raise RuntimeError(out["error"])
    return out["result"]

node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun", "--gas-limit", "1000000000"])
result = {"seed": seed, "fixtures": {}, "accept_divergences": [], "revert_data_divergences": [], "kinds": {}}
try:
    for _ in range(200):
        try: sender = rpc("eth_accounts", [])[0]; break
        except OSError: time.sleep(0.1)
    def send(tx):
        h = rpc("eth_sendTransaction", [dict(tx, **{"from": sender, "gas": hex(900_000_000)})])
        while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.02)
        assert int(r["status"], 16) == 1, "reverted"
        return r
    def deploy(code, *args):
        return send({"data": code + "".join(x[2:].rjust(64, "0") for x in args)})["contractAddress"]
    def deploy_all(d):
        claims = deploy(load(d, NAMES[1]), deploy(load(d, NAMES[0])))
        return deploy(load(d, NAMES[3]), claims, deploy(load(d, NAMES[2])))
    A, B = deploy_all(orig_dir), deploy_all(cand_dir)
    def call(addr, data):
        try:
            return (True, rpc("eth_call", [{"from": sender, "to": addr, "data": "0x" + data.hex(), "gas": hex(900_000_000)}, "latest"]))
        except RuntimeError as e:
            err = e.args[0] if e.args and isinstance(e.args[0], dict) else {"message": str(e)}
            d = err.get("data")
            if isinstance(d, dict): d = d.get("data") or json.dumps(d)
            msg = err.get("message", "")
            # out-of-gas / invalid-opcode / memory errors have no data; classify by message
            return (False, d if d else ("halt:" + msg[:60]))
    rng = random.Random(seed)
    for fx in fixtures:
        data = fx.read_bytes(); sel = data[:4]
        rec = []; tree = decode_seq(INPUTS, data, 4, (), rec)
        assert sel + encode_seq(INPUTS, tree) == data, "re-encoding is not canonical for " + str(fx)
        cases = [(l, sel + encode_seq(INPUTS, t)) for l, t in structured(tree)]
        n_struct = len(cases)
        cases += list(raw(data, rec)); n_raw = len(cases) - n_struct
        # random combinations of 2-4 tree edits (applied sequentially)
        edits = []
        for path, t in walk(tree):
            if path and t["type"] == "uint256": edits.append(("leaf", path))
            elif path and (t["type"] == "bytes" or t["type"].endswith("[]")): edits.append(("shape", path))
        for _ in range(n_random):
            tr = tree; labels = []
            for _k in range(rng.randrange(2, 5)):
                kind, path = rng.choice(edits)
                try: v = get(tr, path)
                except (IndexError, TypeError): continue
                if kind == "leaf":
                    x = rng.choice(leaf_values(v)); tr = put(tr, path, x); labels.append(f"{name_at(path)}={x:#x}")
                else:
                    t = type_at(path)
                    if t["type"] == "bytes":
                        n = rng.choice([0, len(v) - 1, len(v) + 1, len(v) - 32, len(v) + 32]); n = max(n, 0)
                        nv = (v + b"\0" * 64)[:n]
                    else:
                        n = rng.choice([0, max(len(v) - 1, 0), len(v) + 1, 2 * len(v) + 1])
                        z = encode_zero(elem(t)); nv = (v + [v[-1] if v else z] * (n + 1))[:n]
                    tr = put(tr, path, nv); labels.append(f"{name_at(path)} len->{n}")
            cases.append(("random " + "; ".join(labels), sel + encode_seq(INPUTS, tr)))
        va, vb = call(A, data), call(B, data)
        valid_ok = va[0] and va == vb
        def one(c):
            return c[0], c[1], call(A, c[1]), call(B, c[1])
        acc = 0; n_div = 0; kinds = {}
        with ThreadPoolExecutor(8) as ex:
            for label, cd, x, y in ex.map(one, cases):
                k = "accept" if x[0] else (x[1][:10] if isinstance(x[1], str) else "?")
                kinds[k] = kinds.get(k, 0) + 1
                if x[0]: acc += 1
                if x[0] != y[0] or (x[0] and x[1] != y[1]):
                    n_div += 1
                    rp = out_path.parent / f"repro_{fx.parent.name}_{len(result['accept_divergences'])}.bin"
                    rp.write_bytes(cd)
                    result["accept_divergences"].append({"fixture": fx.parent.name, "case": label, "orig": x, "cand": y, "repro": str(rp)})
                elif not x[0] and x[1] != y[1]:
                    n_div += 1
                    rp = out_path.parent / f"repro_revdata_{fx.parent.name}_{len(result['revert_data_divergences'])}.bin"
                    if len(result["revert_data_divergences"]) < 50: rp.write_bytes(cd)
                    result["revert_data_divergences"].append({"fixture": fx.parent.name, "case": label, "orig": x[1], "cand": y[1]})
        result["fixtures"][fx.parent.name if fx.parent.name != "verifier" else fx.name] = {
            "valid_same": valid_ok, "cases": len(cases), "structured": n_struct, "raw": n_raw,
            "random": n_random, "orig_accepts": acc, "divergences": n_div, "orig_outcomes": kinds}
        print(json.dumps({fx.parent.name: result["fixtures"][fx.parent.name if fx.parent.name != "verifier" else fx.name]}), flush=True)
finally:
    node.terminate()
result["total_cases"] = sum(f["cases"] for f in result["fixtures"].values())
result["ok"] = not result["accept_divergences"] and not result["revert_data_divergences"]
out_path.write_text(json.dumps(result, indent=1))
print(json.dumps({k: result[k] for k in ("total_cases", "ok")} | {"n_accept_div": len(result["accept_divergences"]), "n_revdata_div": len(result["revert_data_divergences"])}))
sys.exit(0 if result["ok"] else 1)
