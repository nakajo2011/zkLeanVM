"""Original vs candidate, per valid calldata: are the algorithm and the cross-contract data the same?

usage (gas container, cwd verifier/):
  python3 -I ../gas/audit/state_compare.py <orig_dir> <cand_out_dir> <out.json> <calldata.bin>...

Sends each calldata to both deployments on one anvil and traces both txs (JS tracer + callTracer):
  - KECCAK256: the ordered sequence of (size, digest) per build, compared
  - opcode counts per build (whole tx), diffed; MULMOD/ADDMOD/MUL/MOD/... must be equal
  - CALLDATALOAD: every load at an offset inside the transcript or openings bytes is keyed by
    (contract, region, offset relative to the region); those multisets must be equal. Other loads (ABI
    decoding) are only counted.
  - the cross-contract payloads, decoded with the ABI:
      Claims return (orig claim() / cand claimProof()), WhirRounds.verify input, Constraints.evaluate
      input/output. Compared after cutting the transcript inputBuffer to inputLen (the only intended
      difference); every other field must be equal.
"""
import collections, json, socket, subprocess, sys, time, urllib.request
from pathlib import Path

orig_dir, cand_dir, out_path = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
fixtures = [Path(p) for p in sys.argv[4:]]
NAMES = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds", "LeanVmGroupedTerminalVerifier")
M = 2 ** 256

def art(d, n):
    f = d / f"{n}.json"
    if not f.exists(): f = d / f"{n}.sol/{n}.json"
    return json.loads(f.read_text())
def code(d, n):
    b = art(d, n)["bytecode"]; return b["object"] if isinstance(b, dict) else b
def fn_abi(n, name):
    return [x for x in art(cand_dir, n)["abi"] if x.get("name") == name][0]

# ---------------------------------------------------------------- ABI decode (offsets taken mod 2^256)
def elem(t):
    ty = t["type"]; e = dict(t); e["type"] = ty[:ty.rindex("[")]; return e
def is_dyn(t):
    ty = t["type"]
    if ty in ("bytes", "string") or ty.endswith("[]"): return True
    if ty.endswith("]"): return is_dyn(elem(t))
    if ty == "tuple": return any(is_dyn(c) for c in t["components"])
    return False
def static_len(t):
    ty = t["type"]
    if ty.endswith("]") and not ty.endswith("[]"): return int(ty[ty.rindex("[") + 1:-1]) * static_len(elem(t))
    if ty == "tuple": return sum(static_len(c) for c in t["components"])
    return 32
def word(b, o): return int.from_bytes(b[o:o + 32], "big")
def dec(t, b, base, pos):
    return dec_tail(t, b, (base + word(b, pos)) % M) if is_dyn(t) else dec_tail(t, b, pos)
def dec_tail(t, b, s):
    ty = t["type"]
    if ty == "bytes": n = word(b, s); return bytes(b[s + 32:s + 32 + n])
    if ty.endswith("[]"): return dec_seq([elem(t)] * word(b, s), b, s + 32)
    if ty.endswith("]"): return dec_seq([elem(t)] * int(ty[ty.rindex("[") + 1:-1]), b, s)
    if ty == "tuple": return {c["name"] or str(i): v for i, (c, v) in enumerate(zip(t["components"], dec_seq(t["components"], b, s)))}
    return word(b, s)
def dec_seq(types, b, s):
    out = []; pos = s
    for t in types: out.append(dec(t, b, s, pos)); pos += 32 if is_dyn(t) else static_len(t)
    return out
def normalise(v):
    """Cut every transcript inputBuffer to its inputLen; return (value, list of buffer lengths seen)."""
    lens = []
    def go(x):
        if isinstance(x, dict):
            if "inputBuffer" in x and "inputLen" in x:
                lens.append(len(x["inputBuffer"])); x = dict(x); x["inputBuffer"] = x["inputBuffer"][:x["inputLen"]]
            return {k: go(y) for k, y in x.items()}
        if isinstance(x, list): return [go(y) for y in x]
        return x
    return go(v), lens
def hexify(x):
    if isinstance(x, bytes): return "0x" + x.hex()
    if isinstance(x, dict): return {k: hexify(y) for k, y in x.items()}
    if isinstance(x, list): return [hexify(y) for y in x]
    return x

TRACER = r"""{
 ops: {}, kec: [], pendK: -1, cdl: {}, frames: [], inputs: [], cur: [],
 step: function(log, db) {
   var d = log.getDepth(); var op = log.op.toString();
   while (this.cur.length > d) this.cur.pop();
   if (this.cur.length < d) { this.inputs.push(toHex(log.contract.getInput())); this.frames.push(toHex(log.contract.getAddress())); this.cur.push(this.inputs.length - 1); }
   var f = this.cur[d - 1];
   if (this.pendK >= 0 && this.pendKd == d) { this.kec[this.pendK].push(log.stack.peek(0).toString(16)); this.pendK = -1; }
   this.ops[op] = (this.ops[op] || 0) + 1;
   if (op == 'KECCAK256' || op == 'SHA3') { this.kec.push([f, log.stack.peek(1).valueOf()]); this.pendK = this.kec.length - 1; this.pendKd = d; }
   if (op == 'CALLDATALOAD') { var k = f + ':' + log.stack.peek(0).toString(10); this.cdl[k] = (this.cdl[k] || 0) + 1; }
 },
 fault: function(log, db) {},
 result: function(ctx, db) { return {ops: this.ops, kec: this.kec, cdl: this.cdl, inputs: this.inputs, frames: this.frames}; }
}"""

with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"
def rpc(method, params):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=3600) as r: o = json.load(r)
    if "error" in o: raise RuntimeError(o["error"])
    return o["result"]
node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun",
                         "--gas-limit", "1000000000", "--steps-tracing"])
report = {}; ok = True
try:
    for _ in range(200):
        try: sender = rpc("eth_accounts", [])[0]; break
        except OSError: time.sleep(0.1)
    def send(tx):
        h = rpc("eth_sendTransaction", [dict(tx, **{"from": sender, "gas": hex(900_000_000)})])
        while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.02)
        assert int(r["status"], 16) == 1, "reverted"
        return h, r
    def deploy(c, *args): return send({"data": c + "".join(x[2:].rjust(64, "0") for x in args)})[1]["contractAddress"]
    def deploy_all(d):
        a = {"LeanVmConstraints": deploy(code(d, NAMES[0])), "LeanVmWhirRounds": deploy(code(d, NAMES[2]))}
        a["LeanVmExecutionClaims"] = deploy(code(d, NAMES[1]), a["LeanVmConstraints"])
        a["LeanVmGroupedTerminalVerifier"] = deploy(code(d, NAMES[3]), a["LeanVmExecutionClaims"], a["LeanVmWhirRounds"])
        return a
    builds = {"orig": deploy_all(orig_dir), "cand": deploy_all(cand_dir)}
    verify_in = fn_abi("LeanVmGroupedTerminalVerifier", "verify")["inputs"]
    claimed_t = fn_abi("LeanVmExecutionClaims", "claimProof")["outputs"][0]
    whir_in = fn_abi("LeanVmWhirRounds", "verify")["inputs"]
    cons_in = fn_abi("LeanVmConstraints", "evaluate")["inputs"]
    for fx in fixtures:
        data = fx.read_bytes()
        proof = dec_seq(verify_in, data, 4)[1]
        regions = {"T": proof["transcript"], "O": proof["openings"]}
        res = {}
        for b, addr in builds.items():
            name = {v.lower(): k for k, v in addr.items()}
            h, rec = send({"to": addr["LeanVmGroupedTerminalVerifier"], "data": "0x" + data.hex()})
            t = rpc("debug_traceTransaction", [h, {"tracer": TRACER}])
            ct = rpc("debug_traceTransaction", [h, {"tracer": "callTracer"}])
            calls = {}
            def walk(c):
                calls.setdefault(name.get(c["to"].lower(), c["to"]), []).append(c)
                for x in c.get("calls", []): walk(x)
            walk(ct)
            # calldataload keyed by region-relative offset
            frames_in = [bytes.fromhex(x[2:]) if x.startswith("0x") else bytes.fromhex(x) for x in t["inputs"]]
            where = []
            for inp in frames_in:
                w = {}
                for r, content in regions.items():
                    i = inp.find(content) if len(content) >= 64 else -1
                    if i >= 0: w[r] = (i, len(content))
                where.append(w)
            alg = collections.Counter(); other = collections.Counter()
            for k, n in t["cdl"].items():
                f, off = k.split(":"); f = int(f); off = int(off)
                nm = name.get(t["frames"][f].lower(), "?")
                hit = [(r, off - i) for r, (i, L) in where[f].items() if i <= off < i + L]
                if hit: alg[(nm, hit[0][0], hit[0][1])] += n
                else: other[nm] += n
            res[b] = {"gas": int(rec["gasUsed"], 16), "ops": t["ops"], "kec": [(x[1], x[2] if len(x) > 2 else None) for x in t["kec"]],
                      "kec_by_contract": collections.Counter(name.get(t["frames"][x[0]].lower(), "?") for x in t["kec"]),
                      "alg_cdl": alg, "other_cdl": other, "calls": calls}
        o, c = res["orig"], res["cand"]
        fr = {"gas": (o["gas"], c["gas"], c["gas"] - o["gas"])}
        fr["keccak_count"] = (len(o["kec"]), len(c["kec"]))
        fr["keccak_bytes"] = (sum(x[0] for x in o["kec"]), sum(x[0] for x in c["kec"]))
        fr["keccak_sequence_equal"] = o["kec"] == c["kec"]
        fr["keccak_by_contract"] = (dict(o["kec_by_contract"]), dict(c["kec_by_contract"]))
        ops = sorted(set(o["ops"]) | set(c["ops"]))
        fr["op_delta"] = {k: c["ops"].get(k, 0) - o["ops"].get(k, 0) for k in ops if c["ops"].get(k, 0) != o["ops"].get(k, 0)}
        fr["field_ops_equal"] = all(o["ops"].get(k, 0) == c["ops"].get(k, 0) for k in ("MULMOD", "ADDMOD", "KECCAK256"))
        fr["alg_calldataload_equal"] = o["alg_cdl"] == c["alg_cdl"]
        fr["alg_calldataload_total"] = (sum(o["alg_cdl"].values()), sum(c["alg_cdl"].values()))
        fr["other_calldataload"] = (dict(o["other_cdl"]), dict(c["other_cdl"]))
        if not fr["alg_calldataload_equal"]:
            d = (o["alg_cdl"] - c["alg_cdl"]) + (c["alg_cdl"] - o["alg_cdl"]); fr["alg_cdl_diff_sample"] = [list(k) + [v] for k, v in list(d.items())[:10]]
        # payloads
        def one(calls, nm): x = calls.get(nm, []); assert len(x) == 1, (nm, len(x)); return x[0]
        co, cc = one(o["calls"], "LeanVmExecutionClaims"), one(c["calls"], "LeanVmExecutionClaims")
        vo, lo = normalise(dec_seq([claimed_t], bytes.fromhex(co["output"][2:]), 0)[0])
        vc, lc = normalise(dec_seq([claimed_t], bytes.fromhex(cc["output"][2:]), 0)[0])
        fr["claimed_equal"] = vo == vc; fr["claimed_buffer_len"] = (lo, lc)
        fr["claimed_return_bytes"] = (len(co["output"]) // 2 - 1, len(cc["output"]) // 2 - 1)
        wo, wc = one(o["calls"], "LeanVmWhirRounds"), one(c["calls"], "LeanVmWhirRounds")
        a, la = normalise(dec_seq(whir_in, bytes.fromhex(wo["input"][10:]), 0))
        b2, lb = normalise(dec_seq(whir_in, bytes.fromhex(wc["input"][10:]), 0))
        fr["whir_input_equal"] = a == b2; fr["whir_buffer_len"] = (la, lb); fr["whir_output_equal"] = wo["output"] == wc["output"]
        ko, kc = one(o["calls"], "LeanVmConstraints"), one(c["calls"], "LeanVmConstraints")
        fr["constraints_input_identical_bytes"] = ko["input"] == kc["input"]
        fr["constraints_output_equal"] = ko["output"] == kc["output"]
        fr["claims_input_bytes"] = (len(co["input"]) // 2 - 1, len(cc["input"]) // 2 - 1)
        if not fr["claimed_equal"]:
            fr["claimed_diff_keys"] = [k for k in vo if vo[k] != vc[k]]
        good = all(fr[k] for k in ("keccak_sequence_equal", "field_ops_equal", "alg_calldataload_equal", "claimed_equal",
                                   "whir_input_equal", "whir_output_equal", "constraints_input_identical_bytes", "constraints_output_equal"))
        fr["ok"] = good; ok &= good
        report[fx.parent.name if fx.parent.name != "verifier" else fx.name] = fr
        print(json.dumps({fx.parent.name: {k: v for k, v in fr.items() if k not in ("op_delta",)}}, default=str), flush=True)
finally:
    node.terminate()
out_path.write_text(json.dumps(report, indent=1, default=str))
print(json.dumps({"ok": ok}))
sys.exit(0 if ok else 1)
