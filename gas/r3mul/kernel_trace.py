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
def cls(op):
    if op.startswith("PUSH"): return "PUSH"
    if op.startswith("DUP") or op.startswith("SWAP") or op == "POP": return "DUP/SWAP/POP"
    if op in ("JUMP", "JUMPI", "JUMPDEST"): return "JUMP"
    if op in ("MLOAD", "MSTORE"): return "MEM"
    return "ALU"
runs = collections.Counter(); rungas = collections.Counter(); classg = collections.defaultdict(collections.Counter)
seqs = collections.defaultdict(collections.Counter); shown = set(); cur = None
for idx, a in enumerate(logs):
    if idx and a["depth"] > logs[idx - 1]["depth"]: stack.append(next(it))
    while len(stack) > a["depth"]: stack.pop()
    n = stack[-1]; where, imm = maps[n]; w = where.get(a["pc"], ("-", "-"))
    g = (a["gas"] - logs[idx + 1]["gas"]) if idx + 1 < len(logs) and logs[idx + 1]["depth"] == a["depth"] else a["gasCost"]
    hit = w[1] in WANT
    if hit:
        key = (n, w[1])
        if cur is None or cur[0] != key:
            if cur: seqs[cur[0]][tuple(cur[2])] += 1
            cur = (key, idx, []); runs[key] += 1
        rungas[key] += g; classg[key][cls(a["op"])] += g; cur[2].append(a["pc"])
        if key not in shown:
            shown.add(key); j = idx
            print(f"===== first run of {w[1]} in {n} (steps from {idx - CB})")
            for b in logs[max(0, idx - CB):idx]:
                print(f"   ctx  pc {b['pc']:5} {b['op']:<8} {imm.get(b['pc'],'')[:16]:<16} {b['gasCost']:>3}  {where.get(b['pc'])}")
            k = idx
            while k < len(logs) and where.get(logs[k]["pc"], ("", ""))[1] in WANT and logs[k]["depth"] == a["depth"]:
                b = logs[k]; print(f"   K    pc {b['pc']:5} {b['op']:<8} {imm.get(b['pc'],'')[:16]:<16} {b['gasCost']:>3}"); k += 1
            for b in logs[k:k + CA]:
                print(f"   ctx  pc {b['pc']:5} {b['op']:<8} {imm.get(b['pc'],'')[:16]:<16} {b['gasCost']:>3}  {where.get(b['pc'])}")
    elif cur:
        seqs[cur[0]][tuple(cur[2])] += 1; cur = None
print("===== summary: contract, function, runs, gas, gas/run, class gas/run, distinct run shapes")
for key in sorted(runs):
    r = runs[key]
    print(key, r, rungas[key], round(rungas[key] / r, 1), {c: round(v / r, 1) for c, v in classg[key].items()}, "shapes", len(seqs[key]), "lens", sorted({len(s) for s in seqs[key]})[:6])
