"""(Copied from branch v/merkle; only change: anvil --disable-code-size-limit for instrumented builds.)
Openings-focused end-to-end differential fuzzer for verify(Program, Proof): original vs candidate.

Audit of v/merkle (LeanVmMerkle rewrite). Mutations concentrate on proof.openings, the bytes the
Merkle openings read (leaf rows, 30-byte siblings), plus Program fields that drive tree shapes:
  flip   : xor one byte at a random position (and a sweep at a fixed stride over the whole region)
  lane   : a 4-byte window at any alignment set to p-1, p, p+1, 2^31-1, 2^31, 2^32-1
  len    : truncate by 1..31/30/60, extend by 1..31 zero / non-zero bytes, append 30 bytes
  chunk  : delete / insert 30 bytes at a random position, swap two 30-byte windows
  prog   : a Program uint256 leaf set to a boundary value, combined with one openings edit
Compares (success, returndata) and the revert data. Deploy layout as gas/audit/shape_fuzz.py.

usage (gas container, cwd verifier/):
  python3 -I ../gas/audit/openings_fuzz.py <orig_dir> <cand_dir> <abi_artifact.json> <seed> <n_per_fixture> <out.json> <calldata.bin>...
"""
import json, random, socket, subprocess, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

orig_dir, cand_dir, abi_path = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
seed, n_cases, out_path = int(sys.argv[4]), int(sys.argv[5]), Path(sys.argv[6])
fixtures = [Path(p) for p in sys.argv[7:]]
NAMES = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds", "LeanVmGroupedTerminalVerifier")
P = 2130706433
M = 2 ** 256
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


def leaf_values(v):
    s = {0, 1, 2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 24, 25, 30, 31, 32, 33, 63, 64, 255, 256, 2 ** 31, 2 ** 32 - 1,
         P - 1, P, P + 1, 2 ** 64, 2 ** 255, M - 1, (v + 1) % M, (v - 1) % M, (2 * v) % M}
    s.discard(v); return sorted(s)

def find_paths(tree, path=()):
    t = type_at(path) if path else ROOT
    out = []
    if path: out.append((path, t))
    ty = t["type"]
    if ty == "bytes" or not (ty == "tuple" or ty.endswith("]")): return out
    for i in range(len(tree)):
        if ty.endswith("]") and i >= 6 and i < len(tree) - 2: continue
        out += find_paths(tree[i], path + (i,))
    return out

LANES = [P - 1, P, P + 1, 2 ** 31 - 1, 2 ** 31, 2 ** 32 - 1]

def edit_openings(rng, v, kind):
    n = len(v); b = bytearray(v)
    if kind == "flip" and n:
        i = rng.randrange(n); b[i] ^= rng.randrange(1, 256); return f"flip@{i}", bytes(b)
    if kind == "lane" and n >= 4:
        i = rng.randrange(n - 3); x = rng.choice(LANES); b[i:i + 4] = x.to_bytes(4, "big"); return f"lane@{i}={x:#x}", bytes(b)
    if kind == "len":
        r = rng.randrange(5)
        if r == 0: k = rng.randrange(1, 32); return f"trunc{k}", bytes(b[:max(n - k, 0)])
        if r == 1: k = rng.choice([30, 60]); return f"trunc{k}", bytes(b[:max(n - k, 0)])
        if r == 2: k = rng.randrange(1, 32); return f"ext0x{k}", bytes(b) + b"\0" * k
        if r == 3: k = rng.randrange(1, 32); return f"extnz{k}", bytes(b) + bytes(rng.randrange(1, 256) for _ in range(k))
        return "app30", bytes(b) + bytes(rng.randrange(256) for _ in range(30))
    if kind == "chunk" and n > 60:
        r = rng.randrange(3); i = rng.randrange(n - 30)
        if r == 0: return f"del30@{i}", bytes(b[:i] + b[i + 30:])
        if r == 1: return f"ins30@{i}", bytes(b[:i]) + bytes(rng.randrange(256) for _ in range(30)) + bytes(b[i:])
        j = rng.randrange(n - 30)
        if abs(i - j) >= 30:
            b[i:i + 30], b[j:j + 30] = v[j:j + 30], v[i:i + 30]
        return f"swap30@{i},{j}", bytes(b)
    return "noop", bytes(b)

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

node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun", "--gas-limit", "1000000000", "--disable-code-size-limit"])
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
        paths = find_paths(tree)
        op = [p for p, t in paths if t["type"] == "bytes" and name_at(p).endswith("openings")]
        assert len(op) == 1, [name_at(p) for p, t in paths if t["type"] == "bytes"]
        op = op[0]; openings = get(tree, op)
        prog = [p for p, t in paths if t["type"] == "uint256" and name_at(p).startswith("program")]
        cases = []
        stride = max(1, len(openings) // 400)
        for i in range(0, len(openings), stride):  # sweep
            b = bytearray(openings); b[i] ^= 0x01
            cases.append((f"sweep@{i}", sel + encode_seq(INPUTS, put(tree, op, bytes(b)))))
        for _ in range(n_cases):
            kind = rng.choice(["flip", "lane", "lane", "len", "chunk", "prog"])
            if kind == "prog" and prog:
                p = rng.choice(prog); x = rng.choice(leaf_values(get(tree, p)))
                tr = put(tree, p, x); lab, nv = edit_openings(rng, openings, rng.choice(["noop", "len", "flip"]))
                cases.append((f"prog {name_at(p)}={x:#x}; {lab}", sel + encode_seq(INPUTS, put(tr, op, nv))))
            else:
                lab, nv = edit_openings(rng, openings, kind)
                if rng.randrange(5) == 0:
                    l2, nv = edit_openings(rng, nv, rng.choice(["flip", "lane", "len", "chunk"])); lab += "; " + l2
                cases.append((lab, sel + encode_seq(INPUTS, put(tree, op, nv))))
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
                    rp = out_path.parent / f"repro_open_{fx.parent.name}_{len(result['accept_divergences'])}.bin"
                    rp.write_bytes(cd)
                    result["accept_divergences"].append({"fixture": fx.parent.name, "case": label, "orig": x, "cand": y, "repro": str(rp)})
                elif not x[0] and x[1] != y[1]:
                    n_div += 1
                    result["revert_data_divergences"].append({"fixture": fx.parent.name, "case": label, "orig": x[1], "cand": y[1]})
        name = fx.parent.name if fx.parent.name != "verifier" else fx.name
        result["fixtures"][name] = {"valid_same": valid_ok, "cases": len(cases), "openings_len": len(openings),
                                    "orig_accepts": acc, "divergences": n_div, "orig_outcomes": kinds}
        print(json.dumps({name: result["fixtures"][name]}), flush=True)
finally:
    node.terminate()
result["total_cases"] = sum(f["cases"] for f in result["fixtures"].values())
result["ok"] = not result["accept_divergences"] and not result["revert_data_divergences"] and all(f["valid_same"] for f in result["fixtures"].values())
out_path.write_text(json.dumps(result, indent=1))
print(json.dumps({k: result[k] for k in ("total_cases", "ok")} | {"n_accept_div": len(result["accept_divergences"]), "n_revdata_div": len(result["revert_data_divergences"])}))
sys.exit(0 if result["ok"] else 1)
