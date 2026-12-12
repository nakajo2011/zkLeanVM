"""Locate executed solc safety checks (panic 0x32 bounds, 0x11 overflow, ...) by source site (measurement only).

usage (in the gas container, cwd verifier/): python3 -I ../gas/profile/bounds.py <artifact.json> <calldata.bin> <project_root>
Records every JUMP/JUMPI (pc, destination); a JUMPI into a panic block is a guard. Guards inside a shared helper
(bounds-checked index function) are attributed to each JUMP into the helper, i.e. the caller's source location.
Deploys the 4 contracts like tools/verifier-gas/profile.py, sends the tx, and runs a JS tracer that aggregates
per (contract, pc): count, gas; KECCAK256 byte sizes; per-frame peak memory; CALL/STATICCALL argument sizes.
Then maps pc -> (file, function) the same way profile.py does and writes a JSON summary.
"""
import collections, json, re, socket, subprocess, sys, time, urllib.request
from pathlib import Path

artifact, calldata_path, root, outp = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]), None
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
 j: {},
 step: function(log, db) {
   var op = log.op.toString();
   if (op == 'JUMP' || op == 'JUMPI') {
     var k = toHex(log.contract.getAddress()) + ':' + log.getPC() + ':' + log.stack.peek(0).valueOf();
     this.j[k] = (this.j[k] || 0) + 1;
   }
 },
 fault: function(log, db) {},
 result: function(ctx, db) { return {j: this.j, gasUsed: ctx.gasUsed}; }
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
def lines_of(file):
    t = (root / file).read_text(); return t
PANIC = {0x32: "bounds", 0x11: "overflow", 0x12: "div0", 0x41: "alloc", 0x01: "assert", 0x21: "enum", 0x51: "fnptr"}
report = []
for n, art in arts.items():
    paths = source_paths(n)
    code = bytes.fromhex(art["deployedBytecode"]["object"][2:])
    ins, pc_i, pc = [], {}, 0
    while pc < len(code):
        op = code[pc]; k = op - 0x5f if 0x60 <= op <= 0x7f else 0
        pc_i[pc] = len(ins); ins.append((pc, op, int.from_bytes(code[pc+1:pc+1+k], "big") if k else None)); pc += 1 + k
    srcmap, cur = [], [0, 0, -1]
    for entry in art["deployedBytecode"]["sourceMap"].split(";"):
        for i, f in enumerate(entry.split(":")[:3]):
            if f: cur[i] = int(f)
        srcmap.append(tuple(cur))
    def where(pc):
        i = pc_i[pc]
        s, l, f = srcmap[i] if i < len(srcmap) else (0, 0, -1)
        if f not in paths: return "<generated>"
        t = (root / paths[f]).read_text()
        ln = t.count("\n", 0, s) + 1
        snippet = t[s:s+min(l, 60)].replace("\n", " ")
        return f"{paths[f].split('/')[-1]}:{ln} `{snippet}`"
    def ctx(pc):
        i = pc_i[pc]; out = []
        for j in list(range(i - 1, max(i - 60, 0), -1)) + list(range(i + 1, min(i + 60, len(ins)))):
            s, l, f = srcmap[j] if j < len(srcmap) else (0, 0, -1)
            if f in paths and "LeanVmWhirRounds.sol" not in paths[f] and "Terminal" not in paths[f] and "ExecutionClaims.sol" not in paths[f]:
                w = where(ins[j][0])
                if w not in out: out.append(w)
                if len(out) >= 2: break
        return "pc%d near %s" % (pc, " / ".join(out))
    # panic blocks: JUMPDEST whose next <=8 ins contain PUSH1 code, PUSH1 4, MSTORE
    panic = {}
    for i, (p, op, a) in enumerate(ins):
        if op != 0x5b: continue
        w = ins[i+1:i+10]
        for q in range(len(w) - 2):
            if w[q][1] == 0x60 and w[q][2] in PANIC and w[q+1][1] == 0x60 and w[q+1][2] == 4 and w[q+2][1] == 0x52:
                panic[p] = PANIC[w[q][2]]; break
    addr = address[n].lower()
    J = {}
    for k, c in res["j"].items():
        a, p, d = k.split(":")
        if a.lower() != addr: continue
        J[(int(p), int(d))] = c
    into = {}
    for (p, d), c in J.items(): into.setdefault(d, {})[p] = into.setdefault(d, {}).get(p, 0) + c
    for (p, d), c in J.items():
        if d not in panic: continue
        # guard JUMPI at p; find enclosing block start
        i = pc_i[p]
        while i > 0 and ins[i][1] != 0x5b: i -= 1
        entry = ins[i][0]; size = pc_i[p] - i
        callers = into.get(entry, {})
        jcallers = {cp: cc for cp, cc in callers.items() if code[cp] == 0x56}
        if len(jcallers) > 1 and size < 12:
            for cp, cc in jcallers.items():
                report.append((cc, n, panic[d], "helper@%d" % entry, where(cp)))
        else:
            report.append((c, n, panic[d], "inline", where(p) + ("  [" + ctx(p) + "]" if "contract" in where(p) else "")))
report.sort(key=lambda r: -r[0])
tot = {}
for r in report: tot[(r[1], r[2], r[3] != "inline")] = tot.get((r[1], r[2], r[3] != "inline"), 0) + r[0]
for k, v in sorted(tot.items()): print("TOTAL", k, v)
for r in report: print(f"{r[0]:6d} {r[1].replace('LeanVm','')[:14]:14s} {r[2]:8s} {r[3]:12s} {r[4]}")
