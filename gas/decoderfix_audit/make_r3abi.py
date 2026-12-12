"""Writes a scratch copy of the frozen verifier/test/r3audit/R3AuditE2E.t.sol with a proposed
change applied (run in the gas container, cwd verifier/).
usage: python3 -I make_r3abi.py abi|fixdec <out.t.sol>
  abi     `orig` = pre-round-3 body behind solc's ABI decoder (test/decoderfix/OrigAbi.sol);
          CanonProbe decodes with the ABI decoder.
  fixdec  `orig` = pre-round-3 body behind the FIXED in-place decoder of src (generated
          test/decoderfix/OrigFixDec.sol); CanonProbe uses the fixed decoder.
Contracts are renamed so the copy compiles next to the original; R3*Range adds seed ranges."""
import sys
mode, out = sys.argv[1], sys.argv[2]
src = open("test/r3audit/R3AuditE2E.t.sol").read()
cons = open("src/leanvm/LeanVmConstraints.sol").read()
tag = {"abi": "Abi", "fixdec": "FixDec"}[mode]


def one(s, a, b):
    assert s.count(a) == 1, a
    return s.replace(a, b)


if mode == "abi":
    src = one(src, 'import { LeanVmConstraints as OrigC } from "../r3checks/orig/leanvm/LeanVmConstraints.sol";',
              'import { OrigBodyAbiDecoded as OrigC } from "./OrigAbi.sol";')
    probe = ("        G.Layout memory l = layout;\n        G.Claims memory c = claims;\n"
             "        G.Challenges memory h = challenges;\n        uint256[] memory p = point;\n")
else:
    o = one(cons, 'import { LeanVmGroupedLogUp as Grouped } from "./LeanVmGroupedLogUp.sol";',
            'import { LeanVmGroupedLogUp as Grouped } from "../r3checks/orig/leanvm/LeanVmGroupedLogUp.sol";')
    o = one(o, 'import { ILeanVmConstraints } from "./ILeanVmCallees.sol";\n', "")
    o = one(o, "contract LeanVmConstraints is ILeanVmConstraints {", "contract OrigBodyFixedDecoder {")
    open("test/decoderfix/OrigFixDec.sol", "w").write(o)
    src = one(src, 'import { LeanVmConstraints as OrigC } from "../r3checks/orig/leanvm/LeanVmConstraints.sol";',
              'import { OrigBodyFixedDecoder as OrigC } from "./OrigFixDec.sol";')
    a = cons.index("        Grouped.Layout memory l;")
    b = cons.index("        return Grouped.evaluate")
    probe = cons[a:b].replace("Grouped.", "G.")
src = src.replace("R3AuditE2ETest", f"R3{tag}E2ETest").replace("R3AuditDebug", f"R3{tag}Debug").replace("CanonProbe", f"CanonProbe{tag}")
i = src.index("        G.Layout memory l;", src.index(f"contract CanonProbe{tag}"))
j = src.index("        l;\n", i)
src = src[:i] + probe + src[j:]
src += f'''
contract R3{tag}Range is R3{tag}E2ETest {{
    function range(uint256 k) internal {{
        uint256 n = vm.envOr("R3_PER", uint256(250));
        for (uint256 s = k * n; s < (k + 1) * n; ++s) this.testFuzzE2E(s);
    }}
    function testKnownSeeds() external {{
        this.testFuzzE2E(1743);
        this.testFuzzE2E(5440638018232271337435742926321333304961747061970);
        this.testFuzzE2E(709027405950743450606735383613324382088399782302799);
        this.testFuzzE2E(1026873273224828587011386245390);
        this.testFuzzE2E(654);
    }}
'''
for k in range(8):
    src += f"    function testRange{k}() external {{ range({k}); }}\n"
src += "}\n"
open(out, "w").write(src)
