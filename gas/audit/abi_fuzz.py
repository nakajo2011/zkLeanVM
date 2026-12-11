"""ABI-encoding differential fuzzer for verify(Program, Proof): original vs candidate bytecode.

usage (gas container, cwd verifier/):
  python3 -I ../gas/audit/abi_fuzz.py <orig_dir> <cand_dir> <abi_artifact.json> <seed> <n_layouts> <out.json> <calldata.bin>...

The calldata of a valid proof is decoded into its value tree and re-encoded under randomised LAYOUTS
(not values), so most cases decode to the very same Program/Proof and must reach the full verification:
  layout : per node, random tail order, gaps (aligned, unaligned, garbage-filled), aliasing of tails with
           identical content (two arrays sharing bytes), `bytes` without padding (next tail starts in the
           padding) or with dirty padding, children placed BEFORE their parent (offsets wrap mod 2^256,
           i.e. backward pointers), trailing garbage.
  hostile: on a canonical and on a random layout, every offset / length word gets +2^64, +2^128, +2^255,
           2^256-k (negative), past calldatasize, size-31 / size-32 / size-1, lengths of 2^64-1, 2^59 and
           ones whose 32*len overflows, length 0; truncation of the calldata at the end of every tail and
           at random points.
Each case runs on both builds (one anvil); compares (success, returndata). On revert the revert data is
compared as well (reported separately: the deploy profile strips reason strings, so both are mostly empty).
"""
import json, random, socket, subprocess, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

orig_dir, cand_dir, abi_path = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
seed, n_layouts, out_path = int(sys.argv[4]), int(sys.argv[5]), Path(sys.argv[6])
fixtures = [Path(p) for p in sys.argv[7:]]
NAMES = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds", "LeanVmGroupedTerminalVerifier")
M = 2 ** 256

abi = json.loads(abi_path.read_text())["abi"]
INPUTS = [x for x in abi if x.get("name") == "verify"][0]["inputs"]

# ------------------------------------------------------------------ types
def elem(t):
    ty = t["type"]; e = dict(t); e["type"] = ty[:ty.rindex("[")]; return e
def fixed_n(t):
    ty = t["type"]; return int(ty[ty.rindex("[") + 1:-1])
def is_dyn(t):
    ty = t["type"]
    if ty == "bytes" or ty.endswith("[]"): return True
    if ty.endswith("]"): return is_dyn(elem(t))
    if ty == "tuple": return any(is_dyn(c) for c in t["components"])
    return False
def static_len(t):
    ty = t["type"]
    if ty.endswith("]") and not ty.endswith("[]"): return fixed_n(t) * static_len(elem(t))
    if ty == "tuple": return sum(static_len(c) for c in t["components"])
    return 32
def head_len(t): return 32 if is_dyn(t) else static_len(t)
def children(t, v):
    ty = t["type"]
    if ty == "tuple": return list(t["components"])
    return [elem(t)] * len(v)
def word(b, o): return int.from_bytes(b[o:o + 32], "big")

# ------------------------------------------------------------------ canonical decode
def dec(t, b, base, pos):
    if is_dyn(t): return dec_tail(t, b, (base + word(b, pos)) % M)
    return dec_tail(t, b, pos)
def dec_tail(t, b, s):
    ty = t["type"]
    if ty == "bytes": n = word(b, s); return bytes(b[s + 32:s + 32 + n])
    if ty.endswith("[]"): n = word(b, s); return dec_seq([elem(t)] * n, b, s + 32)
    if ty.endswith("]"): return dec_seq([elem(t)] * fixed_n(t), b, s)
    if ty == "tuple": return dec_seq(t["components"], b, s)
    return word(b, s)
def dec_seq(types, b, s):
    out = []; pos = s
    for t in types: out.append(dec(t, b, s, pos)); pos += head_len(t)
    return out

def canon(t, v):
    ty = t["type"]
    if ty == "bytes": return len(v).to_bytes(32, "big") + v + b"\0" * ((-len(v)) % 32)
    if ty.endswith("[]"): return len(v).to_bytes(32, "big") + canon_seq([elem(t)] * len(v), v)
    if ty.endswith("]"): return canon_seq([elem(t)] * len(v), v)
    if ty == "tuple": return canon_seq(t["components"], v)
    return (v % M).to_bytes(32, "big")
def canon_seq(types, vals):
    hl = sum(head_len(t) for t in types); heads = []; tails = b""
    for t, v in zip(types, vals):
        if is_dyn(t): heads.append((hl + len(tails)).to_bytes(32, "big")); tails += canon(t, v)
        else: heads.append(canon(t, v))
    return b"".join(heads) + tails

# ------------------------------------------------------------------ randomised layout encoder
class Layout:
    """Writes into a growing buffer (positions relative to calldata[4:]). Records every offset and length
    word as (kind, pos, path, base) for the hostile pass."""
    def __init__(self, rng, opt):
        self.rng, self.opt = rng, opt; self.buf = bytearray(); self.memo = {}; self.words = []; self.tails = []
    def alloc(self, size):
        r, o = self.rng, self.opt
        if r.random() < o["gap"]:
            g = r.choice([32, 64, 96, 32 * r.randrange(1, 20)] + ([r.randrange(1, 32)] if r.random() < o["unaligned"] else []))
            self.buf += bytes(r.randrange(256) for _ in range(g)) if r.random() < 0.5 else b"\0" * g
        p = len(self.buf); self.buf += b"\0" * size; return p
    def put_word(self, p, x): self.buf[p:p + 32] = (x % M).to_bytes(32, "big")
    def body_size(self, t, v):
        ty = t["type"]
        if ty == "bytes":
            pad = (-len(v)) % 32
            return 32 + len(v) + (0 if self.nopad else pad)
        if ty.endswith("[]"): return 32 + len(v) * head_len(elem(t))
        return sum(head_len(c) for c in children(t, v))
    def place(self, t, v, path):
        """Place the tail of dynamic t; return its position."""
        r, o = self.rng, self.opt
        key = (t["type"], json.dumps(t.get("components", "")), canon(t, v))
        if key in self.memo and r.random() < o["alias"]: return self.memo[key]
        ty = t["type"]
        self.nopad = r.random() < o["nopad"]
        backward = r.random() < o["backward"] and ty != "bytes" and path[:len(o.get("bwprefix", ()))] == o.get("bwprefix", ())
        if backward:  # children first, then the parent: its offsets point backwards (wrap mod 2^256)
            pre = {}
            kids = children(t, v)
            order = list(range(len(kids))); r.shuffle(order)
            for i in order:
                if is_dyn(kids[i]): pre[i] = self.place(kids[i], v[i], path + (i,))
            p = self.alloc(self.body_size(t, v)); self.write_body(t, v, p, path, pre)
        else:
            p = self.alloc(self.body_size(t, v)); self.write_body(t, v, p, path, {})
        self.memo[key] = p; self.tails.append((p, path))
        return p
    def write_body(self, t, v, p, path, pre):
        ty = t["type"]
        if ty == "bytes":
            self.put_word(p, len(v)); self.words.append(("length", p, path, None))
            self.buf[p + 32:p + 32 + len(v)] = v
            pad = (-len(v)) % 32
            if pad and not self.nopad and self.rng.random() < self.opt["dirty"]:
                self.buf[p + 32 + len(v):p + 32 + len(v) + pad] = bytes(self.rng.randrange(256) for _ in range(pad))
            return
        if ty.endswith("[]"):
            self.put_word(p, len(v)); self.words.append(("length", p, path, None)); p += 32
        self.write_seq(children(t, v), v, p, path, pre)
    def write_seq(self, types, vals, p, path, pre):
        pos = p; slots = []
        for i, t in enumerate(types):
            if is_dyn(t): slots.append((i, t, pos))
            else: self.buf[pos:pos + static_len(t)] = canon(t, vals[i]) if not is_dyn(t) else b""
            pos += head_len(t)
        self.rng.shuffle(slots)
        for i, t, hp in slots:
            q = pre[i] if i in pre else self.place(t, vals[i], path + (i,))
            self.put_word(hp, q - p); self.words.append(("offset", hp, path + (i,), p))

ROOT = {"type": "tuple", "components": INPUTS}
def encode_layout(tree, rng, opt):
    L = Layout(rng, opt); L.buf += b"\0" * 64
    L.nopad = False
    L.write_seq(INPUTS, tree, 0, (), {})
    if rng.random() < opt["trailing"]: L.buf += bytes(rng.randrange(256) for _ in range(rng.choice([1, 31, 32, 33, 64, 200])))
    return L

def name_at(path):
    t = ROOT; out = []
    for i in path:
        if t["type"] == "tuple": t = t["components"][i]; out.append(t["name"])
        else: t = elem(t); out.append(f"[{i}]")
    return ".".join(out).replace(".[", "[")

def hostile(sel, L, rng, tag):
    b = bytes(L.buf); size = len(b)
    for kind, pos, path, base in L.words:
        old = word(b, pos); nm = name_at(path)
        if kind == "offset":
            target = (base + old) % M
            vals = {old + 2 ** 64, old + 2 ** 128, old + 2 ** 255, (old - M) % M, M - 32, M - 1, 2 ** 64 - 1,
                    (size - base) % M, (size - 31 - base) % M, (size - 32 - base) % M, (size - 1 - base) % M,
                    (old + 1) % M, (old - 1) % M}
            # point at another tail (aliasing a different-typed or differently-valued tail)
            for q, _ in rng.sample(L.tails, min(4, len(L.tails))): vals.add((q - base) % M)
        else:
            vals = {0, old + 1, old - 1 if old else 1, 2 ** 64 - 1, 2 ** 64, 2 ** 59, 2 ** 251, (M - pos) // 32 + 1,
                    old + 2 ** 64, old + 2 ** 255, old + (size - pos) // 32 + 1}
        vals.discard(old)
        for x in sorted(vals):
            m = bytearray(b); m[pos:pos + 32] = (x % M).to_bytes(32, "big")
            yield f"{tag} {kind} {nm}@{pos}={x:#x}", sel + bytes(m)
    ends = sorted({q for q, _ in L.tails})
    for q in ends[:: max(1, len(ends) // 12)] + [size - 1, size - 31, size - 32, size - 33, 63, 64, 65]:
        if 0 < q < size: yield f"{tag} truncate@{q}", sel + b[:q]

# ------------------------------------------------------------------ chain (as gas/harness/diff.py)
def load(d, n):
    f = d / f"{n}.json"
    if not f.exists(): f = d / f"{n}.sol/{n}.json"
    a = json.loads(f.read_text()); bc = a["bytecode"]
    return bc["object"] if isinstance(bc, dict) else bc

with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"
def rpc(method, params):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as r: out = json.load(r)
    if "error" in out: raise RuntimeError(out["error"])
    return out["result"]

OPTS = [  # layout profiles: (name, options)
    ("reorder", dict(gap=0.0, unaligned=0, alias=0.0, nopad=0.0, dirty=0.0, backward=0.0, trailing=0.0)),
    ("gaps", dict(gap=0.6, unaligned=0.5, alias=0.0, nopad=0.0, dirty=1.0, backward=0.0, trailing=0.5)),
    ("alias", dict(gap=0.2, unaligned=0.0, alias=1.0, nopad=0.0, dirty=0.0, backward=0.0, trailing=0.0)),
    ("nopad", dict(gap=0.2, unaligned=0.3, alias=0.5, nopad=0.7, dirty=0.0, backward=0.0, trailing=0.3)),
    ("backward", dict(gap=0.3, unaligned=0.3, alias=0.3, nopad=0.2, dirty=0.5, backward=0.5, trailing=0.3)),
    ("bwproof", dict(gap=0.3, unaligned=0.3, alias=0.3, nopad=0.2, dirty=0.5, backward=0.7, trailing=0.3, bwprefix=(1,))),
    ("mixed", dict(gap=0.4, unaligned=0.4, alias=0.5, nopad=0.3, dirty=0.5, backward=0.2, trailing=0.5)),
]

node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun", "--gas-limit", "1000000000"])
result = {"seed": seed, "fixtures": {}, "accept_divergences": [], "revert_data_divergences": []}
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
            return (False, d if d else ("halt:" + err.get("message", "")[:60]))
    rng = random.Random(seed)
    for fx in fixtures:
        data = fx.read_bytes(); sel = data[:4]
        tree = dec_seq(INPUTS, data, 4)
        assert sel + canon_seq(INPUTS, tree) == data, f"fixture not canonical: {fx}"
        cases = []
        # canonical layout with recorded words: reorder profile with shuffle disabled = canonical order
        class Canon(Layout):
            def write_seq(self, types, vals, p, path, pre):
                pos = p; slots = []
                for i, t in enumerate(types):
                    if is_dyn(t): slots.append((i, t, pos))
                    else: self.buf[pos:pos + static_len(t)] = canon(t, vals[i])
                    pos += head_len(t)
                for i, t, hp in slots:
                    q = self.place(t, vals[i], path + (i,)); self.put_word(hp, q - p); self.words.append(("offset", hp, path + (i,), p))
        C = Canon(random.Random(0), OPTS[0][1]); C.buf += b"\0" * 64; C.nopad = False; C.write_seq(INPUTS, tree, 0, (), {})
        assert sel + bytes(C.buf) == data, "canonical layout encoder mismatch"
        cases += list(hostile(sel, C, rng, "hcanon"))
        n_host = len(cases)
        layouts = []
        for i in range(n_layouts):
            name, opt = OPTS[i % len(OPTS)]
            L = encode_layout(tree, rng, opt)
            assert dec_seq(INPUTS, bytes(L.buf), 0) == tree, f"layout encoder bug ({name} #{i})"
            layouts.append(L); cases.append((f"layout {name} #{i}", sel + bytes(L.buf)))
        # hostile edits on a few random layouts too (sampled, they are many per layout)
        for L in layouts[:: max(1, n_layouts // 3)][:3]:
            hs = list(hostile(sel, L, rng, "hlayout"))
            cases += rng.sample(hs, min(len(hs), 400))
        va, vb = call(A, data), call(B, data)
        stats = {"cases": len(cases), "hostile_canon": n_host, "layouts": n_layouts, "orig_accepts": 0, "orig_accepts_layout": 0,
                 "divergences": 0, "revert_data_divergences": 0, "valid_same": va[0] and va == vb}
        def one(c): return c[0], c[1], call(A, c[1]), call(B, c[1])
        with ThreadPoolExecutor(8) as ex:
            for label, cd, x, y in ex.map(one, cases):
                if x[0]:
                    stats["orig_accepts"] += 1
                    if label.startswith("layout "): stats["orig_accepts_layout"] += 1
                    else: stats.setdefault("accepted_hostile", []).append(label) if len(stats.get("accepted_hostile", [])) < 30 else None
                if label.startswith("layout "):
                    k = "profile_" + label.split()[1]; a, n = stats.get(k, (0, 0)); stats[k] = (a + x[0], n + 1)
                if x[0] != y[0] or (x[0] and x[1] != y[1]):
                    stats["divergences"] += 1
                    rp = out_path.parent / f"repro_{fx.parent.name}_{len(result['accept_divergences'])}.bin"; rp.write_bytes(cd)
                    result["accept_divergences"].append({"fixture": fx.parent.name, "case": label, "orig": x, "cand": y, "repro": str(rp)})
                elif not x[0] and x[1] != y[1]:
                    stats["revert_data_divergences"] += 1
                    if len(result["revert_data_divergences"]) < 200:
                        result["revert_data_divergences"].append({"fixture": fx.parent.name, "case": label, "orig": x[1], "cand": y[1]})
        key = fx.parent.name if fx.parent.name != "verifier" else fx.name
        result["fixtures"][key] = stats
        print(json.dumps({key: stats}), flush=True)
finally:
    node.terminate()
result["total_cases"] = sum(f["cases"] for f in result["fixtures"].values())
result["ok"] = not result["accept_divergences"]
out_path.write_text(json.dumps(result, indent=1))
print(json.dumps({"total_cases": result["total_cases"], "ok": result["ok"], "n_accept_div": len(result["accept_divergences"]),
                  "n_revdata_div": len(result["revert_data_divergences"])}))
sys.exit(0 if result["ok"] else 1)
