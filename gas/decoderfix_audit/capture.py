"""Captures the LeanVmConstraints.evaluate calldata that verify() sends, for each fixture, and checks
that verify() accepts. Run in the gas container, cwd verifier/, after a deploy build.
usage: python3 -I capture.py <out-deploy dir> <seed out dir> <calldata.bin>...
Writes <seed out dir>/<fixture>.hex (0x-prefixed evaluate calldata) and prints one JSON line per fixture."""
import json, socket, subprocess, sys, time, urllib.request
from pathlib import Path

out, seeds, fixtures = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:]
seeds.mkdir(parents=True, exist_ok=True)
art = {n: json.loads((out / f"{n}.sol/{n}.json").read_text()) for n in
       ("LeanVmGroupedTerminalVerifier", "LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds")}
with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"


def rpc(method, params):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(),
                                 {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as r:
        o = json.load(r)
    if "error" in o: raise RuntimeError(o["error"])
    return o["result"]


node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun",
                         "--gas-limit", "1000000000"])
try:
    for _ in range(100):
        try: sender = rpc("eth_accounts", [])[0]; break
        except OSError: time.sleep(0.1)

    def send(tx):
        h = rpc("eth_sendTransaction", [dict(tx, **{"from": sender, "gas": hex(900_000_000)})])
        while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.05)
        return h, r

    def deploy(n, *args):
        h, r = send({"data": art[n]["bytecode"]["object"] + "".join(x[2:].rjust(64, "0") for x in args)})
        assert int(r["status"], 16) == 1
        return r["contractAddress"]

    cons = deploy("LeanVmConstraints")
    addr = deploy("LeanVmGroupedTerminalVerifier", deploy("LeanVmExecutionClaims", cons), deploy("LeanVmWhirRounds"))
    for f in fixtures:
        data = Path(f).read_bytes()
        h, r = send({"to": addr, "data": "0x" + data.hex()})
        ct = rpc("debug_traceTransaction", [h, {"tracer": "callTracer"}])
        found = []

        def walk(c):
            if c.get("to", "").lower() == cons.lower(): found.append(c)
            for x in c.get("calls", []): walk(x)
        walk(ct)
        name = Path(f).parent.name
        assert len(found) == 1, (f, len(found))
        (seeds / f"{name}.hex").write_text(found[0]["input"] + "\n")
        print(json.dumps({"fixture": name, "status": int(r["status"], 16), "gas": int(r["gasUsed"], 16),
                          "evaluate_bytes": (len(found[0]["input"]) - 2) // 2, "evaluate_out": found[0].get("output"),
                          "evaluate_gas": int(found[0]["gasUsed"], 16)}))
finally:
    node.terminate()
