"""Baseline vs candidate over fixtures + gas/harness/diff.py mutations, with marker accounting.
usage (gas container, cwd verifier/): mut.py <baseline_dir> <cand_out_dir> <n_per_fixture> <seed> <out.json> <calldata.bin>...
Compares (success, returndata) and, on revert, the revert data (both deploy builds strip reason strings).
Counts reverts carrying the instrument.py marker (0xf01d5 << 236 | tag)."""
import collections, json, random, socket, subprocess, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
_src = (Path(__file__).resolve().parents[2] / 'harness/diff.py').read_text()
P = 2130706433
exec(_src[_src.index('def mutations'):_src.index('node = subprocess')])
base_dir, cand_dir, n_mut, seed, outp = Path(sys.argv[1]), Path(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4]), Path(sys.argv[5])
fixtures = [Path(p) for p in sys.argv[6:]]
NAMES = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds", "LeanVmGroupedTerminalVerifier")
def load(d, n):
    f = d / f"{n}.json"
    if not f.exists(): f = d / f"{n}.sol/{n}.json"
    b = json.loads(f.read_text())["bytecode"]; return b["object"] if isinstance(b, dict) else b
with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"
def rpc(m, p):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": m, "params": p}).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as r: return json.load(r)
node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun", "--gas-limit", "1000000000", "--disable-code-size-limit"])
res = {"fixtures": {}, "divergences": [], "markers": []}
try:
    for _ in range(200):
        try: sender = rpc("eth_accounts", [])["result"][0]; break
        except OSError: time.sleep(0.1)
    def deploy(code, *args):
        h = rpc("eth_sendTransaction", [{"from": sender, "gas": hex(900_000_000), "data": code + "".join(x[2:].rjust(64, "0") for x in args)}])["result"]
        while (r := rpc("eth_getTransactionReceipt", [h])["result"]) is None: time.sleep(0.02)
        assert int(r["status"], 16) == 1
        return r["contractAddress"]
    def deploy_all(d):
        claims = deploy(load(d, NAMES[1]), deploy(load(d, NAMES[0])))
        return deploy(load(d, NAMES[3]), claims, deploy(load(d, NAMES[2])))
    A, B = deploy_all(base_dir), deploy_all(cand_dir)
    def call(addr, data):
        o = rpc("eth_call", [{"from": sender, "to": addr, "data": "0x" + data.hex(), "gas": hex(900_000_000)}, "latest"])
        if "error" not in o: return ("ok", o["result"])
        return ("rev", str(o["error"].get("data", "")))
    for fx in fixtures:
        data = fx.read_bytes(); rng = random.Random(seed)
        name = fx.parent.name
        muts = [("valid", data)] + list(mutations(data, rng, n_mut))
        c = collections.Counter()
        def one(m): return m[0], call(A, m[1]), call(B, m[1])
        with ThreadPoolExecutor(8) as ex:
            for label, x, y in ex.map(one, muts):
                c[x[0]] += 1
                if "f01d5" in y[1][:12]: res["markers"].append((name, label, y[1][:140]))
                if x != y: res["divergences"].append((name, label, x[0], y[0], x[1][:80], y[1][:80]))
        res["fixtures"][name] = {"cases": len(muts), "baseline_outcomes": dict(c), "valid": call(B, data)[0]}
        print(name, json.dumps(res["fixtures"][name]), "div", len(res["divergences"]), "markers", len(res["markers"]), flush=True)
finally:
    node.terminate()
res["ok"] = not res["divergences"] and not res["markers"]
outp.write_text(json.dumps(res, indent=1))
print(json.dumps({"ok": res["ok"], "n_div": len(res["divergences"]), "n_markers": len(res["markers"]), "first": (res["divergences"] + res["markers"])[:5]}))
