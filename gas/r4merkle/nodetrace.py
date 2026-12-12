"""Executed opcode sequence of the ext5 kernels in the verification tx (measurement only).

usage (gas container, cwd verifier/): python3 -I ../gas/r3mul/kernel_trace.py <out-dir> <calldata.bin> <fn>[,<fn>...] [ctx_before] [ctx_after]
For every maximal run of consecutive steps whose pc maps to one of the named functions (KoalaBearExt5*.sol /
KoalaBearPackedField.sol / LeanVmAirLinear.sol), counts runs and gas per opcode class; prints the first run of
each contract with `ctx` steps of surrounding (caller) code.
"""
import collections, json, re, socket, subprocess, sys, time, urllib.request
from pathlib import Path
out = Path(sys.argv[1]); calldata = Path(sys.argv[2]).read_bytes(); WANT = set(sys.argv[3].split(","))
CB = int(sys.argv[4]) if len(sys.argv) > 4 else 12; CA = int(sys.argv[5]) if len(sys.argv) > 5 else 8
root = Path(".")
NAMES = ("LeanVmGroupedTerminalVerifier", "LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds")
arts = {n: json.loads((out / f"{n}.sol/{n}.json").read_text()) for n in NAMES}
cache = next(c for c in (json.loads(f.read_text()) for f in root.glob("*/solidity-files-cache.json")) if c["paths"]["artifacts"] == out.name)
build = {a["path"]: a["build_id"] for f in cache["files"].values() for v in f["artifacts"].values() for p in v.values() for a in p.values()}
spans = {}
def fn_at(file, off):
    if file not in spans:
        t = (root / file).read_text(); o = []
        for m in re.finditer(r"\bfunction (\w+)\(", t):
            i = t.find("{", m.end()); d, j = 1, i + 1
            while d and j < len(t): d += (t[j] == "{") - (t[j] == "}"); j += 1
            o.append((m.start(), j, m.group(1)))
        spans[file] = o
    inner = [s for s in spans[file] if s[0] <= off < s[1]]
    return max(inner)[2] if inner else "<file>"
def load(n):
    info = json.loads((out / f"build-info/{build[f'{n}.sol/{n}.json']}.json").read_text())
    paths = {int(k): v for k, v in info["source_id_to_path"].items()}
    code = bytes.fromhex(arts[n]["deployedBytecode"]["object"][2:])
    ins, pc = [], 0
    while pc < len(code):
        op = code[pc]; k = op - 0x5f if 0x60 <= op <= 0x7f else 0
        ins.append((pc, code[pc + 1:pc + 1 + k].hex())); pc += 1 + k
    cur, sm = [0, 0, -1], []
    for e in arts[n]["deployedBytecode"]["sourceMap"].split(";"):
        for i, f in enumerate(e.split(":")[:3]):
            if f: cur[i] = int(f)
        sm.append(tuple(cur))
    where, imm = {}, {}
    for i, (pc, im) in enumerate(ins):
        s, _, f = sm[i] if i < len(sm) else (0, 0, -1)
        where[pc] = (paths.get(f, "-").split("/")[-1], fn_at(paths[f], s) if f in paths else "<gen>"); imm[pc] = im
    return where, imm
maps = {n: load(n) for n in NAMES}
with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"
def rpc(m, p):
    r = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": m, "params": p}).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(r, timeout=1800) as x: o = json.load(x)
    if "error" in o: raise RuntimeError(o["error"])
    return o["result"]
node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun", "--gas-limit", "1000000000", "--steps-tracing"])
try:
    for _ in range(100):
        try: snd = rpc("eth_accounts", [])[0]; break
        except OSError: time.sleep(0.1)
    def send(tx):
        h = rpc("eth_sendTransaction", [dict(tx, **{"from": snd, "gas": hex(900_000_000)})])
        while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.05)
        assert int(r["status"], 16) == 1; return h, r
    def dep(n, *a): return send({"data": arts[n]["bytecode"]["object"] + "".join(x[2:].rjust(64, "0") for x in a)})[1]["contractAddress"]
    A = {n: dep(n) for n in ("LeanVmConstraints", "LeanVmWhirRounds")}
    A["LeanVmExecutionClaims"] = dep("LeanVmExecutionClaims", A["LeanVmConstraints"])
    A[NAMES[0]] = dep(NAMES[0], A["LeanVmExecutionClaims"], A["LeanVmWhirRounds"])
    h, _ = send({"to": A[NAMES[0]], "data": "0x" + calldata.hex()})
    logs = rpc("debug_traceTransaction", [h, {"disableStack": True, "disableStorage": True, "disableMemory": True}])["structLogs"]
    calls = rpc("debug_traceTransaction", [h, {"tracer": "callTracer"}])
finally:
    node.terminate()
byaddr = {v.lower(): k for k, v in A.items()}
order = []
def walk(c):
    order.append(byaddr[c["to"].lower()])
    for i in c.get("calls", []): walk(i)
walk(calls); it = iter(order); stack = [next(it)]
# ---- per-hash segments (between consecutive KECCAK256) inside the WANT functions of WhirRounds/any contract
segs = collections.defaultdict(collections.Counter); seggas = collections.defaultdict(collections.Counter)
cur = None; curg = 0; curfn = None; totals = collections.Counter(); ops_by = collections.defaultdict(collections.Counter)
for idx, a in enumerate(logs):
    if idx and a["depth"] > logs[idx - 1]["depth"]: stack.append(next(it))
    while len(stack) > a["depth"]: stack.pop()
    n = stack[-1]; where, imm = maps[n]; w = where.get(a["pc"], ("-", "-"))
    g = (a["gas"] - logs[idx + 1]["gas"]) if idx + 1 < len(logs) and logs[idx + 1]["depth"] == a["depth"] else a["gasCost"]
    if w[1] in WANT:
        totals[w[1]] += g; ops_by[w[1]][a["op"]] += 1
        if cur is None: cur = []; curg = 0; curfn = w[1]
        cur.append((a["pc"], a["op"])); curg += g
        if a["op"] == "KECCAK256":
            segs[curfn][tuple(cur)] += 1; seggas[curfn][tuple(cur)] = curg; cur = None
    else:
        if cur is not None and len(cur) > 0:
            segs[curfn + "~tail"][tuple(cur)] += 1; seggas[curfn + "~tail"][tuple(cur)] = curg
        cur = None
print("totals", dict(totals))
for fn in sorted(segs):
    tot = sum(segs[fn].values())
    print(f"===== {fn}: {tot} segments, {len(segs[fn])} shapes")
    for s, c in segs[fn].most_common(int(sys.argv[4]) if len(sys.argv) > 4 else 6):
        cc = collections.Counter("SWAP" if o.startswith("SWAP") else "DUP" if o.startswith("DUP") else "PUSH" if o.startswith("PUSH") else o for _, o in s)
        print(f"  x{c} len {len(s)} gas {seggas[fn][s]} pcs {s[0][0]}..{s[-1][0]} :: {dict(cc.most_common())}")
    if len(sys.argv) > 5:
        for s, c in segs[fn].most_common(int(sys.argv[5])):
            print("   --- x", c); print("   " + " ".join(f"{p}:{o}" for p, o in s))
