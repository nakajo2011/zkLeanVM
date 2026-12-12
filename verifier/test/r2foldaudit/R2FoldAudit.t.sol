// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
import { Test, console2 } from "forge-std/Test.sol";

import { LeanVmWhirFolding as NF } from "../../src/leanvm/LeanVmWhirFolding.sol";
import { LeanVmWhirArithmetic as NA } from "../../src/leanvm/LeanVmWhirArithmetic.sol";
// Pre-change sources; verified byte-identical to `git show gasopt:verifier/src/...`.
import { LeanVmWhirFolding as OF } from "../r2fold/orig/leanvm/LeanVmWhirFolding.sol";
import { LeanVmWhirArithmetic as OA } from "../r2fold/orig/leanvm/LeanVmWhirArithmetic.sol";

/// Independent audit of the r2-fold change (prepareTable16/32 + tableFold16/32, evaluateBaseEq).
/// Old side = production composition before the change (prepare, then fold16 / fold32 with
/// firstPoint = point[0]); new side = production composition after it (LeanVmWhir.foldLeaf).
contract AuditSides {
    function oldFold(bytes calldata row, uint256 offset, uint256[] calldata point, bool base, bool wide)
        external
        pure
        returns (uint256)
    {
        uint256[] memory p = point;
        if (wide) {
            uint256 w = OF.prepare32(p, base);
            return OF.fold32(row, offset, w, base, p[0]);
        }
        return OF.fold16(row, offset, OF.prepare16(p, base), base);
    }

    function newFold(bytes calldata row, uint256 offset, uint256[] calldata point, bool base, bool wide)
        external
        pure
        returns (uint256)
    {
        uint256[] memory p = point;
        if (wide) return NF.tableFold32(row, offset, NF.prepareTable32(p, base), base);
        return NF.tableFold16(row, offset, NF.prepareTable16(p, base), base);
    }

    function oldEq(uint256[] calldata cache, uint256 v, uint256 x) external pure returns (uint256) {
        return OA.evaluateBaseEq(cache, v, x);
    }

    function newEq(uint256[] calldata cache, uint256 v, uint256 x) external pure returns (uint256) {
        return NA.evaluateBaseEq(cache, v, x);
    }

    function prep(uint256[] calldata point, uint256 v) external pure returns (uint256[] memory) {
        return OA.prepareBaseEq(point, 0, v);
    }
}

contract AuditRunner {
    uint256 constant P = 2_130_706_433;
    AuditSides public immutable s;

    constructor() {
        s = new AuditSides();
    }

    struct Res {
        uint256 cases;
        uint256 diffs;
        uint256 bothRevert;
        uint256 oldOnlyRevert;
        uint256 newOnlyRevert;
        bytes firstDiff;
        uint256[4] shapeCases; // index: base16, base32, ext16, ext32
        uint256[4] shapeDiffs;
    }

    function rnd(uint256 seed, uint256 i) internal pure returns (uint256 r) {
        assembly ("memory-safe") {
            mstore(0, seed)
            mstore(32, i)
            r := keccak256(0, 64)
        }
    }

    /// 0 uniform canonical, 1 all p-1, 2 sparse, 3 canonical edges, 4 half non-canonical
    /// [p, 2^32), 5 all 2^32-1, 6 (points only) arbitrary 256-bit word.
    function lane(uint256 r, uint256 mode) internal pure returns (uint256) {
        if (mode == 0) return (r >> 8) % P;
        if (mode == 1) return P - 1;
        if (mode == 2) {
            uint256 k = r % 16;
            if (k < 13) return 0;
            if (k == 13) return 1;
            if (k == 14) return P - 1;
            return (r >> 8) % P;
        }
        if (mode == 3) {
            uint256 k = r % 7;
            if (k == 0) return 0;
            if (k == 1) return 1;
            if (k == 2) return P - 1;
            if (k == 3) return P - 2;
            if (k == 4) return 1 << 24;
            if (k == 5) return (1 << 31) - (1 << 24);
            return (r >> 8) % P;
        }
        if (mode == 4) return r & 1 == 0 ? P + (r >> 8) % ((1 << 32) - P) : (r >> 8) % P;
        return 0xffffffff;
    }

    function element(uint256 r, uint256 mode) internal pure returns (uint256 v) {
        if (mode == 6) return rnd(r, 6);
        for (uint256 k; k < 5; ++k) {
            v |= lane(rnd(r, k), mode) << (224 - 32 * k);
        }
    }

    function makeRow(uint256 r, uint256 pad, uint256 scalars, uint256 tail, uint256 mode)
        internal
        pure
        returns (bytes memory row)
    {
        uint256 len = pad + 4 * scalars + tail;
        row = new bytes(len);
        uint256 words = (len + 31) / 32;
        for (uint256 i; i < words; ++i) {
            uint256 w = rnd(r, 1000 + i);
            assembly ("memory-safe") { mstore(add(add(row, 32), shl(5, i)), w) }
        }
        for (uint256 i; i < scalars; ++i) {
            uint256 v = lane(rnd(r, 5000 + i), mode);
            assembly ("memory-safe") {
                let at := add(add(add(row, 32), pad), shl(2, i))
                mstore(at, or(and(mload(at), shr(32, not(0))), shl(224, v)))
            }
        }
        assembly ("memory-safe") { mstore(row, len) } // undo any spill past len (harmless)
    }

    function compare(bytes memory a, bytes memory b, Res memory res, bytes memory label) internal view {
        (bool so, bytes memory ro) = address(s).staticcall(a);
        (bool sn, bytes memory rn) = address(s).staticcall(b);
        res.cases += 1;
        if (!so && !sn) res.bothRevert += 1;
        else if (!so) res.oldOnlyRevert += 1;
        else if (!sn) res.newOnlyRevert += 1;
        if (so != sn || keccak256(ro) != keccak256(rn)) {
            res.diffs += 1;
            if (res.firstDiff.length == 0) res.firstDiff = abi.encode(label, so, ro, sn, rn);
        }
    }

    /// Valid shapes. pad = row offset 0..63 (every alignment), tail 0..40.
    function runFold(uint256 seed, uint256 n, uint256 rowMode, uint256 pointMode)
        external
        view
        returns (Res memory res)
    {
        for (uint256 i; i < n; ++i) {
            uint256 freePtr;
            assembly ("memory-safe") { freePtr := mload(0x40) }
            uint256 r = rnd(seed, i);
            bool base = r & 1 == 0;
            bool wide = r & 2 != 0;
            uint256 pad = i % 64;
            uint256 tail = (r >> 8) % 41;
            bytes memory row = makeRow(r, pad, (wide ? 32 : 16) * (base ? 1 : 5), tail, rowMode);
            uint256[] memory point = new uint256[](wide ? 5 : 4);
            for (uint256 j; j < point.length; ++j) {
                point[j] = element(rnd(r, 77 + j), pointMode);
            }
            uint256 before = res.diffs;
            compare(
                abi.encodeCall(AuditSides.oldFold, (row, pad, point, base, wide)),
                abi.encodeCall(AuditSides.newFold, (row, pad, point, base, wide)),
                res,
                abi.encode(r, rowMode, pointMode)
            );
            uint256 shape = (base ? 0 : 2) + (wide ? 1 : 0);
            res.shapeCases[shape] += 1;
            res.shapeDiffs[shape] += res.diffs - before;
            if (res.firstDiff.length == 0) {
                assembly ("memory-safe") { mstore(0x40, freePtr) }
            }
        }
    }

    /// Malformed lengths / offsets / point lengths. Row bytes <= 0x7e so every 4-byte window
    /// is canonical at any offset; compares success + return/revert data.
    function runFoldMalformed(uint256 seed, uint256 n) external view returns (Res memory res) {
        for (uint256 i; i < n; ++i) {
            uint256 freePtr;
            assembly ("memory-safe") { freePtr := mload(0x40) }
            uint256 r = rnd(seed, i);
            bool base = r & 1 == 0;
            bool wide = r & 2 != 0;
            uint256 need = uint256(wide ? 128 : 64) * (base ? 1 : 5);
            uint256 len = (r >> 8) % (need + 96);
            bytes memory row = new bytes(len);
            for (uint256 k; k < (len + 31) / 32; ++k) {
                uint256 w = rnd(r, 900 + k) & 0x7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e7e;
                assembly ("memory-safe") { mstore(add(add(row, 32), shl(5, k)), w) }
            }
            uint256 offset;
            uint256 sel = (r >> 32) % 8;
            if (sel == 0) offset = type(uint256).max - (r >> 40) % 700;
            else if (sel == 1) offset = len + 1 + (r >> 40) % 64;
            else if (sel == 2) offset = len >= need ? len - need : 0; // exact fit
            else if (sel == 3) offset = len >= need ? len - need + 1 : 1; // one short
            else if (sel == 4) offset = len + (r >> 40) % 3 == 0 ? 0 : len + (r >> 40) % 3 - 1; // len-1..len+1
            else if (sel == 5) offset = (len >= need / 2 ? len - need / 2 : 0); // only first half fits
            else offset = (r >> 40) % (len + 1);
            uint256 pl = (r >> 64) % 6 == 0 ? (r >> 72) % 8 : (wide ? 5 : 4);
            uint256[] memory point = new uint256[](pl);
            for (uint256 j; j < pl; ++j) {
                point[j] = element(rnd(r, 77 + j), 0);
            }
            compare(
                abi.encodeCall(AuditSides.oldFold, (row, offset, point, base, wide)),
                abi.encodeCall(AuditSides.newFold, (row, offset, point, base, wide)),
                res,
                abi.encode(r, offset, len)
            );
            if (res.firstDiff.length == 0) {
                assembly ("memory-safe") { mstore(0x40, freePtr) }
            }
        }
    }

    /// mode 0: canonical point -> prepareBaseEq cache, canonical x, v in 0..maxV.
    /// mode 1: arbitrary 256-bit cache words of the right length, canonical x.
    /// mode 2: malformed: wrong cache length, x >= p, huge v.
    /// mode 3: canonical-edge points (lanes 0,1,p-1,...), x in {0,1,p-1,p-2,uniform}.
    function runEq(uint256 seed, uint256 n, uint256 mode, uint256 maxV)
        external
        view
        returns (Res memory res)
    {
        for (uint256 i; i < n; ++i) {
            uint256 freePtr;
            assembly ("memory-safe") { freePtr := mload(0x40) }
            uint256 r = rnd(seed, i);
            uint256 v = i % (maxV + 1);
            uint256 x = (r >> 16) % P;
            uint256[] memory cache;
            if (mode == 0 || mode == 3) {
                uint256[] memory point = new uint256[](v);
                for (uint256 j; j < v; ++j) {
                    point[j] = element(rnd(r, 300 + j), mode == 0 ? 0 : 3);
                }
                if (mode == 3) {
                    uint256 k = (r >> 200) % 5;
                    x = k == 0 ? 0 : k == 1 ? 1 : k == 2 ? P - 1 : k == 3 ? P - 2 : x;
                }
                cache = s.prep(point, v);
            } else {
                uint256 len = 5 * (v / 2) + 1;
                if (mode == 2) {
                    uint256 sel = (r >> 100) % 6;
                    if (sel == 0) len = (r >> 110) % (len + 8);
                    else if (sel == 1) x = P + (r >> 120) % 1000;
                    else if (sel == 2) x = type(uint256).max - (r >> 120) % 3;
                    else if (sel == 3) v = type(uint256).max - (r >> 120) % 4;
                    else if (sel == 4) v = (type(uint256).max / 5) * 2 + (r >> 120) % 8; // 5*(v/2) near overflow
                    else v = v ^ 1; // parity mismatch
                }
                cache = new uint256[](len);
                for (uint256 j; j < len; ++j) {
                    cache[j] = rnd(r, 400 + j);
                }
            }
            compare(
                abi.encodeCall(AuditSides.oldEq, (cache, v, x)),
                abi.encodeCall(AuditSides.newEq, (cache, v, x)),
                res,
                abi.encode(r, v, x, mode)
            );
            if (res.firstDiff.length == 0) {
                assembly ("memory-safe") { mstore(0x40, freePtr) }
            }
        }
    }
}

contract R2FoldAuditTest is Test {
    AuditRunner internal runner;
    uint256 internal scale;

    function setUp() external {
        runner = new AuditRunner();
        scale = vm.envOr("AUDIT_SCALE", uint256(1));
    }

    function show(string memory name, AuditRunner.Res memory r) internal pure {
        console2.log(name);
        console2.log("  cases", r.cases, "diffs", r.diffs);
        console2.log("  bothRevert", r.bothRevert, "oldOnlyRevert", r.oldOnlyRevert);
        console2.log("  newOnlyRevert", r.newOnlyRevert);
        console2.log("  diffs base16/base32", r.shapeDiffs[0], r.shapeDiffs[1]);
        console2.log("  diffs ext16/ext32", r.shapeDiffs[2], r.shapeDiffs[3]);
        console2.log("  cases b16 b32 e16", r.shapeCases[0], r.shapeCases[1], r.shapeCases[2]);
    }

    /// Canonical rows x canonical points: must be identical. rowMode, pointMode in 0..3.
    function canonical(uint256 rowMode) internal {
        for (uint256 pm; pm < 4; ++pm) {
            AuditRunner.Res memory r = runner.runFold(uint256(keccak256(abi.encode("c", rowMode, pm))), 1000 * scale, rowMode, pm);
            show(string.concat("fold canonical row", vm.toString(rowMode), " point", vm.toString(pm)), r);
            assertEq(r.diffs, 0, "canonical fold differs");
            assertEq(r.bothRevert + r.oldOnlyRevert + r.newOnlyRevert, 0, "canonical fold reverted");
        }
    }

    function testCanonicalUniform() external { canonical(0); }
    function testCanonicalAllPm1() external { canonical(1); }
    function testCanonicalSparse() external { canonical(2); }
    function testCanonicalEdges() external { canonical(3); }

    /// Precondition boundary: reported, not asserted (except where noted).
    function nonCanonical(uint256 rowMode, uint256 pointMode) internal {
        AuditRunner.Res memory r = runner.runFold(uint256(keccak256(abi.encode("n", rowMode, pointMode))), 600 * scale, rowMode, pointMode);
        show(string.concat("fold NONCANONICAL row", vm.toString(rowMode), " point", vm.toString(pointMode)), r);
    }

    function testNonCanonicalRows() external {
        for (uint256 pm; pm < 2; ++pm) {
            nonCanonical(4, pm);
            nonCanonical(5, pm);
        }
    }

    function testNonCanonicalPoints() external {
        for (uint256 rm; rm < 2; ++rm) {
            nonCanonical(rm, 4);
            nonCanonical(rm, 5);
            nonCanonical(rm, 6);
        }
    }

    function testFoldMalformed() external {
        AuditRunner.Res memory r = runner.runFoldMalformed(uint256(keccak256("m")), 8000 * scale);
        show("fold malformed", r);
        assertEq(r.diffs, 0, "malformed fold differs");
        assertGt(r.bothRevert, 0);
        assertGt(r.cases - r.bothRevert, 0);
    }

    function testEqCanonical() external {
        AuditRunner.Res memory r = runner.runEq(uint256(keccak256("e0")), 3000 * scale, 0, 40);
        show("eq canonical", r);
        assertEq(r.diffs, 0);
        r = runner.runEq(uint256(keccak256("e3")), 3000 * scale, 3, 40);
        show("eq canonical edges", r);
        assertEq(r.diffs, 0);
    }

    function testEqRawAndMalformed() external {
        AuditRunner.Res memory r = runner.runEq(uint256(keccak256("e1")), 3000 * scale, 1, 40);
        show("eq raw 256-bit cache words", r);
        assertEq(r.diffs, 0);
        r = runner.runEq(uint256(keccak256("e2")), 3000 * scale, 2, 40);
        show("eq malformed", r);
        assertEq(r.diffs, 0);
        assertGt(r.bothRevert, 0);
    }
}
