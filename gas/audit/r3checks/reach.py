"""Run fixtures + mutated calldata against the instrumented build; count reverts carrying the
non-canonical-operand marker (0xa0d18 << 236 | tag).  usage: reach.py <out_dir> <n> <seed> <calldata>..."""
import json, random, socket, subprocess, sys, time, urllib.request, collections
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
P = 2130706433
_src = (Path(__file__).resolve().parents[2] / 'harness/diff.py').read_text()
exec(_src[_src.index('def mutations'):_src.index('node = subprocess')])  # diff.py's mutation generator
out_dir, n_mut, seed = Path(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3])
fixtures = [Path(p) for p in sys.argv[4:]]
NAMES = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds", "LeanVmGroupedTerminalVerifier")
def load(n): return json.loads((out_dir / f"{n}.sol/{n}.json").read_text())["bytecode"]["object"]
with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"
def rpc(m, p):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": m, "params": p}).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as r: return json.load(r)
node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun", "--gas-limit", "1000000000", "--disable-code-size-limit"])
res = {}
try:
    for _ in range(200):
        try: sender = rpc("eth_accounts", [])["result"][0]; break
        except OSError: time.sleep(0.1)
    def deploy(code, *args):
        h = rpc("eth_sendTransaction", [{"from": sender, "gas": hex(900_000_000), "data": code + "".join(x[2:].rjust(64, "0") for x in args)}])["result"]
        while (r := rpc("eth_getTransactionReceipt", [h])["result"]) is None: time.sleep(0.02)
        return r["contractAddress"]
    claims = deploy(load(NAMES[1]), deploy(load(NAMES[0])))
    V = deploy(load(NAMES[3]), claims, deploy(load(NAMES[2])))
    def call(data):
        o = rpc("eth_call", [{"from": sender, "to": V, "data": "0x" + data.hex(), "gas": hex(900_000_000)}, "latest"])
        if "error" not in o: return "accept"
        d = str(o["error"].get("data", ""))
        return ("MARKER:" + d[:80]) if "a0d18" in d[:20] else "reject"
    for fx in fixtures:
        data = fx.read_bytes(); rng = random.Random(seed)
        valid = call(data)
        muts = list(mutations(data, rng, n_mut))
        c = collections.Counter(); hits = []
        with ThreadPoolExecutor(8) as ex:
            for (label, _), r in zip(muts, ex.map(lambda m: call(m[1]), muts)):
                c[r.split(':')[0]] += 1
                if r.startswith("MARKER"): hits.append((label, r))
        res[str(fx)] = {"valid": valid, "mutations": len(muts), "counts": dict(c), "marker_hits": hits[:10]}
finally:
    node.terminate()
print(json.dumps(res, indent=1))
