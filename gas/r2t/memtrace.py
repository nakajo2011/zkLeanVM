"""Opcode-class / memory / keccak / call profile of the verification tx (measurement only).

usage (in the gas container, cwd verifier/): python3 -I ../gas/profile/trace.py <artifact.json> <calldata.bin> <project_root> <out.json>
Deploys the 4 contracts like tools/verifier-gas/profile.py, sends the tx, and runs a JS tracer that aggregates
per (contract, pc): count, gas; KECCAK256 byte sizes; per-frame peak memory; CALL/STATICCALL argument sizes.
Then maps pc -> (file, function) the same way profile.py does and writes a JSON summary.
"""
import collections, json, re, socket, subprocess, sys, time, urllib.request
from pathlib import Path

artifact, calldata_path, root, outp = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]), Path(sys.argv[4])
PARTS = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds")
arts = {n: json.loads((artifact.parent.parent / f"{n}.sol/{n}.json").read_text()) for n in (artifact.stem,) + PARTS}
out = artifact.parent.parent
cache = next(c for c in (json.loads(f.read_text()) for f in root.glob("*/solidity-files-cache.json")) if c["paths"]["artifacts"] == out.name)
build = {a["path"]: a["build_id"] for f in cache["files"].values() for versions in f["artifacts"].values() for profiles in versions.values() for a in profiles.values()}
def source_paths(name):
    info = json.loads((out / f"build-info/{build[f'{name}.sol/{name}.json']}.json").read_text())
    return {int(k): v for k, v in info["source_id_to_path"].items()}
spans = {}
def function_at(file, offset):
    if file not in spans:
        text = (root / file).read_text(); o = []
        for m in re.finditer(r"\bfunction (\w+)\(", text):
            i = text.find("{", m.end()); depth, j = 1, i + 1
            while depth and j < len(text): depth += (text[j] == "{") - (text[j] == "}"); j += 1
            o.append((m.start(), j, m.group(1)))
        spans[file] = (text, o)
    text, o = spans[file]
    inner = [s for s in o if s[0] <= offset < s[1]]
    return (max(inner)[2] if inner else "<file scope>")

TRACER = r"""{
 grow: {}, prev: null, prevM: 0, prevD: 0, pcs: {}, kec: {}, pend: [], frames: [], peaks: [], calls: [], depthAddr: {}, lastDepth: 0,
 step: function(log, db) {
   var d = log.getDepth(); var addr = toHex(log.contract.getAddress());
   var op = log.op.toString(); var pc = log.getPC();
   var k = addr + ':' + pc + ':' + op;
   var e = this.pcs[k]; if (!e) { e = [0, 0]; this.pcs[k] = e; }
   var isCall = (op == 'CALL' || op == 'STATICCALL' || op == 'DELEGATECALL');
   e[0] += 1; if (!isCall) e[1] += log.getCost();
   var m = log.memory.length();
   if (op == 'MSTORE' && log.stack.peek(0).valueOf() == 64 && m >= 96) {
     var old = parseInt(toHex(log.memory.slice(64, 96)), 16); var nv = log.stack.peek(1).valueOf();
     if (nv > old) { var gk = addr + ':' + pc; this.grow[gk] = (this.grow[gk] || 0) + (nv - old); this.ev = this.ev || []; this.ev.push([gk, nv - old, old]); }
   }
   if (this.frames.length < d) { this.frames.push({a: addr, peak: 0, tot: 0}); }
   while (this.frames.length > d) {
     var ch = this.frames.pop(); this.peaks.push({a: ch.a, peak: ch.peak, tot: ch.tot});
     var pc0 = this.pend.pop(); var full = pc0.gasBefore - log.getGas(); var ov = full - ch.tot;
     pc0.full = full; pc0.child = ch.tot; pc0.overhead = ov;
     this.pcs[pc0.key][1] += ov; this.frames[this.frames.length - 1].tot += full;
   }
   var f = this.frames[d - 1]; if (m > f.peak) f.peak = m;
   if (!isCall) f.tot += log.getCost();
   if (op == 'KECCAK256' || op == 'SHA3') {
     var sz = log.stack.peek(1).valueOf();
     var kk = addr + ':' + pc + ':' + sz;
     this.kec[kk] = (this.kec[kk] || 0) + 1;
   }
   if (op == 'CALL' || op == 'STATICCALL' || op == 'DELEGATECALL') {
     var s = op == 'CALL' ? 1 : 0;
     var cr = {op: op, key: k, from: addr, to: toHex(toAddress(log.stack.peek(1).toString(16))), argsLen: log.stack.peek(3 + s).valueOf(), retLen: log.stack.peek(5 + s).valueOf(), gasBefore: log.getGas(), memBefore: m, depth: d};
     this.calls.push(cr); this.pend.push(cr);
   }
   if (op == 'CALLDATACOPY' || op == 'RETURNDATACOPY' || op == 'CODECOPY' || op == 'MCOPY') {
     var kk2 = addr + ':' + op;
     this.copy = this.copy || {};
     var c = this.copy[kk2] || [0, 0]; c[0] += 1; c[1] += log.stack.peek(2).valueOf(); this.copy[kk2] = c;
   }
   if (op == 'RETURN' || op == 'REVERT') {
     this.rets = this.rets || [];
     this.rets.push({a: addr, op: op, len: log.stack.peek(1).valueOf(), depth: d});
   }
 },
 fault: function(log, db) {},
 result: function(ctx, db) { while (this.frames.length) { var q = this.frames.pop(); this.peaks.push({a: q.a, peak: q.peak, tot: q.tot}); } return {ev: this.ev, grow: this.grow, pcs: this.pcs, kec: this.kec, peaks: this.peaks, calls: this.calls, copy: this.copy, rets: this.rets, gasUsed: ctx.gasUsed}; }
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
try:
    for _ in range(100):
        try: sender = rpc("eth_accounts", [])[0]; break
        except OSError: time.sleep(0.1)
    def send(tx):
        h = rpc("eth_sendTransaction", [dict(tx, **{"from": sender, "gas": hex(900_000_000)})])
        while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.05)
        assert int(r["status"], 16) == 1, "reverted"
        return h, r
    def deploy(name, *args):
        return send({"data": arts[name]["bytecode"]["object"] + "".join(x[2:].rjust(64, "0") for x in args)})[1]["contractAddress"]
    address = {n: deploy(n) for n in ("LeanVmConstraints", "LeanVmWhirRounds")}
    address["LeanVmExecutionClaims"] = deploy("LeanVmExecutionClaims", address["LeanVmConstraints"])
    address[artifact.stem] = deploy(artifact.stem, address["LeanVmExecutionClaims"], address["LeanVmWhirRounds"])
    h, rec = send({"to": address[artifact.stem], "data": "0x" + calldata_path.read_bytes().hex()})
    res = rpc("debug_traceTransaction", [h, {"tracer": TRACER}])
finally:
    node.terminate()

name_of = {a.lower(): n for n, a in address.items()}
def load(name, art):
    paths = source_paths(name)
    code = bytes.fromhex(art["deployedBytecode"]["object"][2:])
    pc_to_ins, ins, pc = {}, [], 0
    while pc < len(code):
        op = code[pc]; n = op - 0x5f if 0x60 <= op <= 0x7f else 0
        pc_to_ins[pc] = len(ins); ins.append((pc, op, int.from_bytes(code[pc + 1:pc + 1 + n], "big") if n else None)); pc += 1 + n
    srcmap, cur = [], [0, 0, -1]
    for entry in art["deployedBytecode"]["sourceMap"].split(";"):
        for i, field in enumerate(entry.split(":")[:3]):
            if field: cur[i] = int(field)
        srcmap.append(tuple(cur))
    def locate(i):
        while i + 1 < len(ins) and 0x5f <= ins[i][1] <= 0x7f: i += 1
        start, _, file = srcmap[i] if i < len(srcmap) else (0, 0, -1)
        fn = function_at(paths[file], start) if file in paths else "<generated>"
        return f"{paths.get(file, '-').split('/')[-1]}:{fn}"
    spill = {pc for pc, i in pc_to_ins.items() if ins[i][1] in (0x51, 0x52) and i and ins[i - 1][1] in (0x60, 0x61) and 0x80 <= ins[i - 1][2] < 0x4000}
    return {pc: locate(i) for pc, i in pc_to_ins.items()}, spill
maps = {address[n].lower(): load(n, a) for n, a in arts.items()}
rows = []
for k, (cnt, gas) in res["pcs"].items():
    a, pc, op = k.split(":"); a = a.lower(); pc = int(pc)
    where, spill = maps[a]
    rows.append({"contract": name_of[a], "pc": pc, "op": op, "fn": where.get(pc, "?"), "count": cnt, "gas": gas, "spill": pc in spill})
kec = []
for k, cnt in res["kec"].items():
    a, pc, sz = k.split(":"); a = a.lower()
    kec.append({"contract": name_of[a], "pc": int(pc), "fn": maps[a][0].get(int(pc), "?"), "size": int(sz), "count": cnt})
for c in res["calls"]: c["from"] = name_of.get(c["from"].lower(), c["from"]); c["to"] = name_of.get(c["to"].lower(), c["to"])
peaks = [{"contract": name_of.get(p["a"].lower(), p["a"]), "peak_bytes": p["peak"], "frame_gas": p["tot"]} for p in res["peaks"]]
copy = {f"{name_of.get(k.split(':')[0].lower())}:{k.split(':')[1]}": v for k, v in (res.get("copy") or {}).items()}
rets = [dict(r, a=name_of.get(r["a"].lower(), r["a"])) for r in (res.get("rets") or [])]
grow = collections.Counter()
for k, b in res["grow"].items():
    a, pc = k.split(":"); a = a.lower(); grow[(name_of[a], maps[a][0].get(int(pc), "?"))] += b
for (c, f), b in sorted(grow.items(), key=lambda x: -x[1]): print(f"{b:>9,} {c} {f}")
for k, b, old in res["ev"]:
    a, pc = k.split(":"); a = a.lower(); fn = maps[a][0].get(int(pc), "?")
    if "Challenger" in fn or "Transcript" in fn: print("ev", name_of[a], fn, b, old)
for c in res["calls"]: print("call", c["from"], "->", c["to"], "memBefore", c["memBefore"], "args", c["argsLen"])
outp.write_text(json.dumps({"gasUsed": int(rec["gasUsed"], 16), "rows": rows, "kec": kec, "calls": res["calls"], "peaks": peaks, "copy": copy, "rets": rets}))
print("ok", int(rec["gasUsed"], 16), len(rows), "pcs", sum(r["count"] for r in rows), "steps", sum(r["gas"] for r in rows), "gas(sum of costs)")
