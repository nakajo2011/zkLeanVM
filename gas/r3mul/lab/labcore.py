"""Compile a kernel body with solc 0.8.28 (via-IR, runs 2000; frozen or candidate optimizer details) and return
the opcode budget of the out-of-line kernel body (JUMPDEST entry .. JUMP exit around its MODs)."""
import json, subprocess, collections
SOLC = "/home/foundry/.svm/0.8.28/solc-0.8.28"
CALLS2 = "K(K(K(a, b), K(c, a)), K(K(b, c), K(K(a, c), K(b, a)))) ^ K(K(K(c, b), K(c, c)), K(K(b, b), K(K(a, a), K(b, c ^ a))))"
CALLS1 = "K(K(a) ^ K(b)) ^ K(K(c) ^ K(a ^ b)) ^ K(K(K(c ^ a)) ^ K(b ^ c))"
CALLS3 = "K(K(K(a, b, c), K(c, a, b), b), K(K(b, c, a), K(K(a, c, b), K(b, a, c), a), c), a) ^ K(K(c, b, a), K(c, c, b), K(b, b, a))"
STEPS = "dhfoDgvulfnTUtnIf[xa[r]EscLMVcul [j]Trpeulxa[r]cLgvifMCTUca[r]LSsTFOtfDnca[r]Iulc xa[r]EscLMcCTUtTOntnfDIulLculVcul]jmul[jul] VcTOcul jmul:fDnTOcmuO"
G = {"MUL": 5, "MOD": 5, "JUMP": 8, "JUMPDEST": 1, "JUMPI": 10, "MULMOD": 8, "ADDMOD": 8, "EXP": 10, "POP": 2, "PUSH0": 2}
NAMES = {0x01:"ADD",0x02:"MUL",0x03:"SUB",0x04:"DIV",0x06:"MOD",0x08:"ADDMOD",0x09:"MULMOD",0x0a:"EXP",0x10:"LT",0x11:"GT",0x14:"EQ",0x15:"ISZERO",0x16:"AND",0x17:"OR",0x18:"XOR",0x19:"NOT",0x1b:"SHL",0x1c:"SHR",0x1d:"SAR",0x50:"POP",0x51:"MLOAD",0x52:"MSTORE",0x56:"JUMP",0x57:"JUMPI",0x5b:"JUMPDEST",0x5f:"PUSH0",0xf3:"RETURN",0x00:"STOP",0xfd:"REVERT"}
def compile_(body, cfg="frozen", nargs=2, runs=2000):
    sig = "uint256 a" + (", uint256 b" if nargs >= 2 else "") + (", uint256 c" if nargs == 3 else "")
    src = ("// SPDX-License-Identifier: MIT\npragma solidity ^0.8.28;\ncontract Lab {\n"
           f"  function K({sig}) private pure returns (uint256 out) {{ assembly (\"memory-safe\") {{ {body} }} }}\n"
           f"  function f(uint256 a, uint256 b, uint256 c) external pure returns (uint256) {{ return {CALLS3 if nargs == 3 else CALLS2 if nargs == 2 else CALLS1}; }}\n}}")
    opt = {"enabled": True, "runs": runs}
    if cfg == "cand":
        opt["details"] = {"constantOptimizer": False, "yul": True, "yulDetails": {"stackAllocation": True, "optimizerSteps": STEPS}}
    inp = {"language": "Solidity", "sources": {"Lab.sol": {"content": src}}, "settings": {"viaIR": True, "optimizer": opt,
           "outputSelection": {"*": {"*": ["evm.deployedBytecode.object"]}}}}
    r = json.loads(subprocess.run([SOLC, "--standard-json"], input=json.dumps(inp), capture_output=True, text=True).stdout)
    errs = [e["formattedMessage"] for e in r.get("errors", []) if e["severity"] == "error"]
    if errs: return None, errs
    return bytes.fromhex(r["contracts"]["Lab.sol"]["Lab"]["evm"]["deployedBytecode"]["object"]), None
def disasm(code):
    ins, pc = [], 0
    while pc < len(code):
        op = code[pc]; n = op - 0x5f if 0x60 <= op <= 0x7f else 0
        name = f"PUSH{n}" if n else (f"DUP{op-0x7f}" if 0x80 <= op <= 0x8f else f"SWAP{op-0x8f}" if 0x90 <= op <= 0x9f else NAMES.get(op, hex(op)))
        ins.append((pc, name, code[pc + 1:pc + 1 + n].hex())); pc += 1 + n
        if op == 0xfe: break
    return ins
def budget(body, cfg="frozen", nargs=2, runs=2000):
    code, err = compile_(body, cfg, nargs, runs)
    if code is None: return {"error": err}
    ins = disasm(code)
    mods = [i for i, x in enumerate(ins) if x[1] == "MOD"]
    if not mods: return {"error": "no MOD"}
    s = mods[0]
    while ins[s][1] != "JUMPDEST": s -= 1
    e = mods[0]
    while ins[e][1] not in ("JUMP", "JUMPI", "RETURN", "STOP"): e += 1
    cls, gas = collections.Counter(), collections.Counter()
    for pc, name, im in ins[s:e + 1]:
        c = ("PUSH" if name.startswith("PUSH") else "DUP" if name.startswith("DUP") else "SWAP" if name.startswith("SWAP")
             else "POP" if name == "POP" else "JUMP" if "JUMP" in name else "MEM" if name in ("MLOAD", "MSTORE") else "ALU")
        cls[c] += 1; gas[c] += G.get(name, 3)
    return {"gas": sum(gas.values()), "steps": e - s + 1, "bytes": ins[e][0] - ins[s][0] + 1, "runtime": len(code),
            "mods_total": len(mods), "cls": dict(cls), "clsgas": dict(gas), "ins": ins[s:e + 1]}
