"""Differential oracle: baseline build vs candidate build on one anvil.

Every mutated calldata must give the same accept/reject, and the same returndata on accept.
Also reports tx gas of the valid calldata on both builds. Exit code 1 on any divergence.

usage: diff.py <baseline_dir> <candidate_out_dir> <n_per_fixture> <seed> <calldata.bin>...
  baseline_dir: holds <Name>.json with {"bytecode": "0x.."}; candidate_out_dir: forge out dir.
"""
import json, random, socket, subprocess, sys, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

base_dir, cand_dir, n_mut, seed = Path(sys.argv[1]), Path(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
fixtures = [Path(p) for p in sys.argv[5:]]
NAMES = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds", "LeanVmGroupedTerminalVerifier")
P = 2130706433  # KoalaBear

def load(d, n):
    f = d / f"{n}.json"
    if not f.exists(): f = d / f"{n}.sol/{n}.json"
    a = json.loads(f.read_text()); b = a["bytecode"]
    return b["object"] if isinstance(b, dict) else b

with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"
def rpc(method, params):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as r: out = json.load(r)
    if "error" in out: raise RuntimeError(out["error"])
    return out["result"]

def mutations(data, rng, n):
    """Yield (label, bytes). Structured + random; deterministic for a seed."""
    L = len(data)
    yield "truncate1", data[:-1]
    yield "truncate32", data[:-32]
    yield "extend1", data + b"\x00"
    yield "extend32", data + b"\x00" * 32
    yield "extend32nz", data + b"\x01" * 32
    yield "selector", bytes([data[0] ^ 1]) + data[1:]
    kinds = ("bit", "byte", "addp", "zero32", "swap32", "copy32", "inc", "ff32")
    for i in range(n):
        k = kinds[i % len(kinds)]; b = bytearray(data)
        # stratify offsets over the whole calldata so every region is hit
        off = 4 + (i * (L - 4) // n + rng.randrange(max(1, (L - 4) // n))) % (L - 4)
        if k == "bit": b[off] ^= 1 << rng.randrange(8)
        elif k == "byte": b[off] = (b[off] + rng.randrange(1, 256)) % 256
        elif k == "inc":
            b[off] = (b[off] + 1) % 256
        elif k == "addp":  # non-canonical encoding of the same field element, on a 4-byte lane
            off = min(off, L - 4)
            for o in (off, off - off % 4, 4 + (off - 4) - (off - 4) % 4):
                v = int.from_bytes(b[o:o + 4], "big")
                if v + P < 2 ** 32: b[o:o + 4] = (v + P).to_bytes(4, "big"); off = o; break
            else: b[off] ^= 0x80
        else:
            w = 4 + ((off - 4) // 32) * 32
            if w + 32 > L: w = L - 32
            if k == "zero32": b[w:w + 32] = bytes(32)
            elif k == "ff32": b[w:w + 32] = b"\xff" * 32
            else:
                w2 = 4 + rng.randrange((L - 36) // 32) * 32
                if k == "swap32": b[w:w + 32], b[w2:w2 + 32] = b[w2:w2 + 32], b[w:w + 32]
                else: b[w:w + 32] = b[w2:w2 + 32]
        if bytes(b) != data: yield f"{k}@{off}", bytes(b)

node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun", "--gas-limit", "1000000000"])
bad = []; report = {}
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
    A, B = deploy_all(base_dir), deploy_all(cand_dir)
    def call(addr, data):
        try: return (True, rpc("eth_call", [{"from": sender, "to": addr, "data": "0x" + data.hex(), "gas": hex(900_000_000)}, "latest"]))
        except RuntimeError: return (False, None)
    for fx in fixtures:
        data = fx.read_bytes(); rng = random.Random(seed)
        ra, rb = call(A, data), call(B, data)
        if not (ra[0] and rb[0] and ra == rb): bad.append((fx.name, "VALID", ra[0], rb[0]))
        ga = int(send({"to": A, "data": "0x" + data.hex()})["gasUsed"], 16)
        gb = int(send({"to": B, "data": "0x" + data.hex()})["gasUsed"], 16)
        muts = list(mutations(data, rng, n_mut)); acc = []
        def one(m):
            x, y = call(A, m[1]), call(B, m[1]); return m[0], x, y
        with ThreadPoolExecutor(8) as ex:
            for label, x, y in ex.map(one, muts):
                if x[0]: acc.append(label)
                if x != y: bad.append((fx.parent.name, label, x[0], y[0]))
        report[fx.parent.name] = {"baseline_tx_gas": ga, "candidate_tx_gas": gb, "delta": gb - ga, "mutations": len(muts), "baseline_accepts_mutated": len(acc), "accepted_labels": acc[:12]}
finally:
    node.terminate()
print(json.dumps({"seed": seed, "fixtures": report, "divergences": bad[:20], "n_divergences": len(bad), "ok": not bad}))
sys.exit(1 if bad else 0)
