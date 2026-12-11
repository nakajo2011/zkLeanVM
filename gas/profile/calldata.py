"""Calldata anatomy of verify(Program, Proof). usage: python3 -I calldata.py <calldata.bin> <struct_counts.txt> [verifies_in_probe_run]
struct_counts.txt is the output of probe_count.py with spec_struct.py (used to split transcript/openings)."""
import collections, re, sys
data = open(sys.argv[1], "rb").read()
per = int(sys.argv[3]) if len(sys.argv) > 3 else 1
S = collections.Counter()
for l in open(sys.argv[2]):
    m = re.match(r"\s*(\d+)\s+(.*?) \[(\d+)\]$", l)
    if m: S[(m.group(2), int(m.group(3)))] += int(m.group(1)) // per
W = lambda o: int.from_bytes(data[o:o + 32], "big")
sections = []  # (name, start, end)
def sec(name, a, b): sections.append((name, a, b))
sec("selector", 0, 4)
B = 4
sec("head offsets (Program, Proof)", B, B + 64)
prog = B + W(B); proof = B + W(B + 32)
# Program
sec("Program head offsets (root, fixed)", prog, prog + 64)
sec("Program.liftedCapacity[8]", prog + 64, prog + 320)
root = prog + W(prog); fixed = prog + W(prog + 32)
sec("Config scalars+capacity", root, root + 11 * 32); sec("Config off whir", root + 11 * 32, root + 12 * 32)
whir = root + W(root + 11 * 32)
cfg = [W(whir + 32 * i) for i in range(6)]
sec("Whir.Config scalars", whir, whir + 6 * 32); sec("Whir.Config off rounds", whir + 192, whir + 224)
sec("Whir.Config finalRound+codec", whir + 224, whir + 224 + 9 * 32)
rounds = whir + W(whir + 192); n = W(rounds)
rr = [[W(rounds + 32 + 256 * r + 32 * i) for i in range(8)] for r in range(n)]
fr = [W(whir + 224 + 32 * i) for i in range(8)]
sec("Whir rounds (len + 8 words each)", rounds, rounds + 32 + 256 * n)
sec("TwoCommitmentConfig", fixed, rounds if fixed < rounds else proof)  # rest of the program until proof (approximate)
# Proof
ph = proof
sec("Proof head (offsets, appRoot[8], values)", ph, ph + 15 * 32)
def dyn_bytes(off, name):
    o = ph + W(off); L = W(o); sec(name + " length word", o, o + 32); sec(name + " data", o + 32, o + 32 + L)
    pad = (-L) % 32; sec(name + " ABI tail padding", o + 32 + L, o + 32 + L + pad); return o + 32, L
def dyn_arr(off, name):
    o = ph + W(off); L = W(o); sec(name + " length word", o, o + 32); sec(name + " elements", o + 32, o + 32 + 32 * L)
t0, tl = dyn_bytes(ph, "transcript"); o0, ol = dyn_bytes(ph + 32, "openings")
dyn_arr(ph + 10 * 32, "sparkPoint"); dyn_arr(ph + 12 * 32, "liftPoint")
covered = bytearray(len(data))
rows = []
for name, a, b in sections:
    if name == "TwoCommitmentConfig": continue
    seg = data[a:b]; z = seg.count(0)
    for i in range(a, b): covered[i] = 1
    rows.append((name, b - a, z, b - a - z))
rest = [i for i in range(len(data)) if not covered[i]]
z = sum(1 for i in rest if data[i] == 0)
rows.append(("other Program parts (TwoCommitmentConfig etc.)", len(rest), z, len(rest) - z))
def gas(zz, nz): return 4 * zz + 16 * nz
print(f"total {len(data):,} bytes, zero {data.count(0):,}, nonzero {len(data) - data.count(0):,}, calldata gas {gas(data.count(0), len(data) - data.count(0)):,}")
print("\n| section | bytes | zero | nonzero | gas |\n|---|---:|---:|---:|---:|")
for name, L, zz, nz in rows: print(f"| {name} | {L:,} | {zz:,} | {nz:,} | {gas(zz, nz):,} |")
print("\nWHIR config: variables, firstFold, nextFold, commitmentOod, firstPow, finalRounds =", cfg)
for r in rr: print("  round variables fold domainSize generator queries ood queryPow foldingPow:", [hex(x) if x > 1 << 40 else x for x in r])
print("  final:", fr)
# transcript split: scalars actually read vs block padding
reads = [(k, c * (5 if lab.startswith("readExtension") else 1)) for (lab, k), c in S.items() if lab.startswith("read")]
sc = 0; padded = 0
for (lab, k), c in S.items():
    if lab.startswith("readBase"): nn = k
    elif lab.startswith("readExtension"): nn = 5 * k
    else: continue
    sc += c * nn; padded += c * (((nn + 7) // 8) * 8 - nn)
tr = data[t0:t0 + tl]
print(f"\ntranscript: {tl:,} bytes = {tl // 4:,} u32 slots; read via readBase/readExtension: {sc:,} scalars + {padded:,} block-padding slots = {4 * (sc + padded):,} bytes; zero bytes {tr.count(0):,}")
# within real scalars: the high byte of a 31-bit LE scalar (the 4th byte) is often small; count zero bytes by position
pos = collections.Counter(i % 4 for i in range(len(tr)) if tr[i] == 0)
print("  zero bytes by position within u32 (LE: 3 = most significant):", dict(sorted(pos.items())))
# openings split
three = [(S[("three unique", k)], k) for (lab, k) in S if lab == "three unique"]
op = data[o0:o0 + ol]; at = 0; lines = []
for lab_u, lab_s, lab_l, mult in (("three unique", "three siblings/tree", "three leafScalars", 3), ("batch unique", "batch siblings", "batch leafScalars", 1)):
    us = sorted(k for (l, k) in S if l == lab_u for _ in range(S[(l, k)]))
    ss = sorted(k for (l, k) in S if l == lab_s for _ in range(S[(l, k)]))
    ls = [k for (l, k) in S if l == lab_l][0]
    # pair by order: larger query sets have larger sibling sets (heights decrease with rounds)
    for u, s in zip(sorted(us, reverse=True), sorted(ss, reverse=True)):
        for t in range(mult):
            leaf = u * ls * 4; sib = s * 30
            lines.append((f"{lab_u.split()[0]} u={u} siblings={s} leafScalars={ls}", leaf, sib, op[at:at + leaf], op[at + leaf:at + leaf + sib])); at += leaf + sib
print(f"\nopenings: {ol:,} bytes; reconstructed from Merkle counts: {at:,} bytes (order assumed: three-batch first, then rounds)")
lz = sum(x[3].count(0) for x in lines); sz = sum(x[4].count(0) for x in lines)
LB = sum(x[1] for x in lines); SB = sum(x[2] for x in lines)
print(f"  leaf rows: {LB:,} bytes ({lz:,} zero); sibling digests: {SB:,} bytes = {SB // 30:,} x 30 ({sz:,} zero)")
for x in lines: print(f"  {x[0]}: leaves {x[1]:,} B ({x[3].count(0)} zero), siblings {x[2]:,} B ({x[4].count(0)} zero)")
