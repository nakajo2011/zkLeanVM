"""Tx tracers for the r2-fold audit (gas container, cwd verifier/).
usage: trace.py <out_dir> <mode> <out.json> <calldata.bin>...
  mode stale : build from instrument.py 'trace'. Per call frame, every stirWithCodec rewind releases
               [scratch, freePtr) (EQ markers 0xA1/0xA2). Afterwards a read (MLOAD, MCOPY src, KECCAK256,
               RETURN/REVERT, CALL/STATICCALL args, LOG) of a released byte that was not written since its
               release is a stale read. Reports regions (scratch, freePtr, size), stale reads, and the
               highest released address read-after-write (sanity).
  mode keccak: the sequence of (depth, KECCAK256 input size, output) of the whole tx.
"""
import json, socket, subprocess, sys, time, urllib.request
from pathlib import Path
out_dir, mode, outp = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])
fixtures = [Path(p) for p in sys.argv[4:]]
NAMES = ("LeanVmConstraints", "LeanVmExecutionClaims", "LeanVmWhirRounds", "LeanVmGroupedTerminalVerifier")
def load(n): return json.loads((out_dir / f"{n}.sol/{n}.json").read_text())["bytecode"]["object"]
STALE = r"""{
 regs: [], cur: [], stale: [], info: [], nstale: 0, reads: 0,
 n: function(x) { return parseInt(x.toString(16), 16); },
 step: function(log, db) {
   var d = log.getDepth(); var op = log.op.toString(); var st = log.stack;
   while (this.regs.length < d) { this.regs.push([]); this.cur.push(0); }
   while (this.regs.length > d) { this.regs.pop(); this.cur.pop(); }
   var R = this.regs[d - 1];
   if (op == 'EQ') {
     var off = this.n(st.peek(0)); if (Math.floor(off / 1099511627776) < 0xA1 || Math.floor(off / 1099511627776) > 0xA2) off = this.n(st.peek(1)); var tag = Math.floor(off / 1099511627776); var val = off % 1099511627776;
     if (tag == 0xA1) { this.cur[d - 1] = val; return; }
     if (tag == 0xA2) { R.push({lo: this.cur[d - 1], hi: val, w: {}}); this.info.push([d, this.cur[d - 1], val, val - this.cur[d - 1]]); return; }
   }
   if (R.length == 0) return;
   var rlo = 0, rlen = 0, wlo = 0, wlen = 0;
   if (op == 'MLOAD') { rlo = this.n(st.peek(0)); rlen = 32; }
   else if (op == 'MSTORE') { wlo = this.n(st.peek(0)); wlen = 32; }
   else if (op == 'MSTORE8') { wlo = this.n(st.peek(0)); wlen = 1; }
   else if (op == 'MCOPY') { wlo = this.n(st.peek(0)); rlo = this.n(st.peek(1)); rlen = wlen = this.n(st.peek(2)); }
   else if (op == 'CALLDATACOPY' || op == 'CODECOPY' || op == 'RETURNDATACOPY') { wlo = this.n(st.peek(0)); wlen = this.n(st.peek(2)); }
   else if (op == 'KECCAK256' || op == 'SHA3' || op == 'RETURN' || op == 'REVERT') { rlo = this.n(st.peek(0)); rlen = this.n(st.peek(1)); }
   else if (op == 'STATICCALL' || op == 'DELEGATECALL') { rlo = this.n(st.peek(2)); rlen = this.n(st.peek(3)); wlo = this.n(st.peek(4)); wlen = this.n(st.peek(5)); }
   else if (op == 'CALL') { rlo = this.n(st.peek(3)); rlen = this.n(st.peek(4)); wlo = this.n(st.peek(5)); wlen = this.n(st.peek(6)); }
   else if (op.indexOf('LOG') == 0) { rlo = this.n(st.peek(0)); rlen = this.n(st.peek(1)); }
   else return;
   for (var i = 0; i < R.length; i++) {
     var r = R[i];
     if (rlen > 0) {
       var a = Math.max(rlo, r.lo), b = Math.min(rlo + rlen, r.hi);
       for (var x = a; x < b; x++) {
         this.reads++;
         if (!r.w[x]) { this.nstale++; if (this.stale.length < 20) this.stale.push([op, log.getPC(), d, rlo, x, r.lo, r.hi]); break; }
       }
     }
     if (wlen > 0) {
       var a2 = Math.max(wlo, r.lo), b2 = Math.min(wlo + wlen, r.hi);
       for (var y = a2; y < b2; y++) r.w[y] = 1;
     }
   }
 },
 fault: function(log, db) {},
 result: function(ctx, db) { return {regions: this.info, nstale: this.nstale, stale: this.stale, releasedReadsAfterWrite: this.reads}; }
}"""
KECCAK = r"""{
 seq: [], pend: -1,
 step: function(log, db) {
   if (this.pend >= 0) { this.seq.push([this.pend, log.stack.peek(0).toString(16)]); this.pend = -1; }
   var op = log.op.toString();
   if (op == 'KECCAK256' || op == 'SHA3') { this.pend = parseInt(log.stack.peek(1).toString(16), 16); }
 },
 fault: function(log, db) {},
 result: function(ctx, db) { return {n: this.seq.length, seq: this.seq}; }
}"""
with socket.socket() as s:
    s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]
url = f"http://127.0.0.1:{port}"
def rpc(m, p):
    req = urllib.request.Request(url, json.dumps({"jsonrpc": "2.0", "id": 1, "method": m, "params": p}).encode(), {"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=3600) as r: o = json.load(r)
    if "error" in o: raise RuntimeError(o["error"])
    return o["result"]
node = subprocess.Popen(["anvil", "--silent", "--host", "127.0.0.1", "--port", str(port), "--hardfork", "cancun",
                         "--gas-limit", "1000000000", "--disable-code-size-limit", "--steps-tracing"])
res = {}
try:
    for _ in range(200):
        try: sender = rpc("eth_accounts", [])[0]; break
        except OSError: time.sleep(0.1)
    def send(tx):
        h = rpc("eth_sendTransaction", [dict(tx, **{"from": sender, "gas": hex(900_000_000)})])
        while (r := rpc("eth_getTransactionReceipt", [h])) is None: time.sleep(0.02)
        return h, r
    def deploy(code, *args):
        return send({"data": code + "".join(x[2:].rjust(64, "0") for x in args)})[1]["contractAddress"]
    claims = deploy(load(NAMES[1]), deploy(load(NAMES[0])))
    V = deploy(load(NAMES[3]), claims, deploy(load(NAMES[2])))
    for fx in fixtures:
        data = fx.read_bytes()
        try: ret = rpc("eth_call", [{"from": sender, "to": V, "data": "0x" + data.hex(), "gas": hex(900_000_000)}, "latest"])
        except RuntimeError as e: ret = "REVERT " + str(e)[:120]
        h, r = send({"to": V, "data": "0x" + data.hex()})
        t = rpc("debug_traceTransaction", [h, {"tracer": STALE if mode == "stale" else KECCAK}])
        name = fx.parent.name if fx.name == "calldata.bin" else fx.name
        if fx.parent.name == "xmss_terminal": name = "xmss_terminal"
        res[name] = {"status": int(r["status"], 16), "gasUsed": int(r["gasUsed"], 16), "returndata": ret, **t}
        summ = {k: v for k, v in res[name].items() if k not in ("seq", "regions", "returndata")}
        if mode == "stale": summ["n_regions"] = len(t["regions"]); summ["regions_first3"] = t["regions"][:3]
        print(name, json.dumps(summ), flush=True)
finally:
    node.terminate()
outp.write_text(json.dumps(res))
