"""Runtime bytes of the 4 deployed contracts by source (file:function), and which of them ran.
usage (gas container, cwd verifier/): python3 -I ../gas/r2size/sizemap.py <out_dir> <project_root> <calldata.bin>...
Static: each instruction's bytes are charged to the source function of its source-map entry (a PUSH to its
consumer's location, as tools/verifier-gas/profile.py). Dynamic: a pc counts as executed if any of the
given calldata runs it in that contract (anvil step trace). Output: per contract, rows
bytes, executed bytes, file:function, sorted by never-executed bytes."""
import collections, json, re, socket, subprocess, sys, time, urllib.request
from pathlib import Path
out, root, calldatas = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:]
NAMES = ("LeanVmGroupedTerminalVerifier", "LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds")
arts = {n: json.loads((out / f"{n}.sol/{n}.json").read_text()) for n in NAMES}
cache = next(c for c in (json.loads(f.read_text()) for f in root.glob("*/solidity-files-cache.json")) if c["paths"]["artifacts"] == out.name)
build = {a["path"]: a["build_id"] for f in cache["files"].values() for versions in f["artifacts"].values() for profiles in versions.values() for a in profiles.values()}
spans = {}
def function_at(file, offset):
    if file not in spans:
        text = (root / file).read_text(); o = []
        for m in re.finditer(r"\b(function|modifier|constructor) ?(\w*)\(", text):
            i = text.find("{", m.end()); depth, j = 1, i + 1
            while depth and j < len(text): depth += (text[j] == "{") - (text[j] == "}"); j += 1
            o.append((m.start(), j, m.group(2) or m.group(1)))
        spans[file] = o
    inner = [s for s in spans[file] if s[0] <= offset < s[1]]
    return max(inner)[2] if inner else "<file scope>"
def load(name):
    art = arts[name]
    info = json.loads((out / f"build-info/{build[f'{name}.sol/{name}.json']}.json").read_text())
    paths = {int(k): v for k, v in info["source_id_to_path"].items()}
    code = bytes.fromhex(art["deployedBytecode"]["object"][2:])
    meta = int.from_bytes(code[-2:], "big") + 2
    ins, pc = [], 0
    while pc < len(code) - meta:
        op = code[pc]; n = op - 0x5f if 0x60 <= op <= 0x7f else 0
        ins.append((pc, op, 1 + n)); pc += 1 + n
    srcmap, cur = [], [0, 0, -1]
    for entry in art["deployedBytecode"]["sourceMap"].split(";"):
        for i, f in enumerate(entry.split(":")[:3]):
            if f: cur[i] = int(f)
        srcmap.append(tuple(cur))
    where = {}
    for k, (pc, op, size) in enumerate(ins):
        i = k
        while i + 1 < len(ins) and 0x5f <= ins[i][1] <= 0x7f: i += 1
        start, _, file = srcmap[i] if i < len(srcmap) else (0, 0, -1)
        key = (paths[file].split("/")[-1] + ":" + function_at(paths[file], start)) if file in paths else "<generated>"
        where[pc] = (key, size)
    return where, meta
maps = {n: load(n) for n in NAMES}
executed = {n: set() for n in NAMES}
if calldatas:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
    url = f"http://127.0.0.1:{port}"
    def rpc(method, params):
        req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(), {"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=3600) as r: o = json.load(r)
        if "error" in o: raise RuntimeError(o["error"])
        return o["result"]
    node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun", "--gas-limit", "1000000000", "--steps-tracing", "--disable-code-size-limit"])
    try:
        for _ in range(100):
            try: sender = rpc("eth_accounts", [])[0]; break
            except OSError: time.sleep(0.1)
        def send(tx):
            h = rpc("eth_sendTransaction", [dict(tx, **{"from": sender, "gas": hex(900_000_000)})])
            while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.05)
            return h, r
        def deploy(name, *args):
            h, r = send({"data": arts[name]["bytecode"]["object"] + "".join(x[2:].rjust(64, "0") for x in args)}); return r["contractAddress"]
        A = {n: deploy(n) for n in ("LeanVmConstraints", "LeanVmWhirRounds")}
        A["LeanVmExecutionClaims"] = deploy("LeanVmExecutionClaims", A["LeanVmConstraints"])
        A["LeanVmGroupedTerminalVerifier"] = deploy("LeanVmGroupedTerminalVerifier", A["LeanVmExecutionClaims"], A["LeanVmWhirRounds"])
        byaddr = {a.lower(): n for n, a in A.items()}
        for cdp in calldatas:
            h, r = send({"to": A["LeanVmGroupedTerminalVerifier"], "data": "0x" + Path(cdp).read_bytes().hex()})
            calls = rpc("debug_traceTransaction", [h, {"tracer": "callTracer"}])
            order = []
            def walk(c):
                order.append(byaddr.get(c["to"].lower(), "?"))
                for x in c.get("calls", []): walk(x)
            walk(calls); it = iter(order)
            logs = rpc("debug_traceTransaction", [h, {"disableStack": True, "disableStorage": True, "disableMemory": True}])["structLogs"]
            stack = [next(it)]; prev = logs[0]["depth"]
            for a in logs:
                d = a["depth"]
                if d > prev: stack.append(next(it))
                elif d < prev: stack.pop()
                prev = d
                executed[stack[-1]].add(a["pc"])
            print(f"# {cdp}: status {r['status']}, {len(logs):,} steps", file=sys.stderr)
    finally:
        node.terminate()
for n in NAMES:
    where, meta = maps[n]
    tot, ex = collections.Counter(), collections.Counter()
    for pc, (k, size) in where.items():
        tot[k] += size
        if pc in executed[n]: ex[k] += size
    print(f"== {n}: {sum(tot.values()) + meta} bytes ({meta} metadata), executed {sum(ex.values())}")
    for k in sorted(tot, key=lambda k: -(tot[k] - ex[k])):
        print(f"{tot[k]:7d} {ex[k]:7d}  {k}")
