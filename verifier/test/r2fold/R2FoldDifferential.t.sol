// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
import { Test } from "forge-std/Test.sol";

import { LeanVmWhirFolding as NF } from "../../src/leanvm/LeanVmWhirFolding.sol";
import { LeanVmWhirArithmetic as NA } from "../../src/leanvm/LeanVmWhirArithmetic.sol";
import { KoalaBearExt5Shared as Shared } from "../../src/field/KoalaBearExt5Shared.sol";
// Byte-identical copies of the pre-change sources (branch w/r2-fold at b29c922).
import { LeanVmWhirFolding as OF } from "./orig/leanvm/LeanVmWhirFolding.sol";
import { LeanVmWhirArithmetic as OA } from "./orig/leanvm/LeanVmWhirArithmetic.sol";

interface ISide {
    function fold(uint256[] calldata point, bytes calldata row, uint256 offset, bool base, bool wide)
        external
        pure
        returns (uint256);
    function foldWeights(uint256[] calldata weights, bytes calldata row, uint256 offset)
        external
        pure
        returns (uint256);
    function evalEq(uint256[] calldata point, uint256 cacheVariables, uint256 variables, uint256 x)
        external
        pure
        returns (uint256);
}

/// The production path: prepareTable16/32 then tableFold16/32, as LeanVmWhir.foldLeaf uses them.
contract NewSide is ISide {
    function fold(uint256[] calldata point, bytes calldata row, uint256 offset, bool base, bool wide)
        external
        pure
        returns (uint256)
    {
        uint256[] memory p = point;
        if (wide) return NF.tableFold32(row, offset, NF.prepareTable32(p, base), base);
        return NF.tableFold16(row, offset, NF.prepareTable16(p, base), base);
    }

    /// Arbitrary canonical weights (16 or 32), table built here from the documented layout,
    /// independently of _prepareTable: weight t, lane k sits in the word at
    /// 320 * (t / 8) + 64 * k + (t odd ? 0 : 32), 64-bit lane (t % 8) / 2.
    function foldWeights(uint256[] calldata weights, bytes calldata row, uint256 offset)
        external
        pure
        returns (uint256)
    {
        uint256[] memory table = new uint256[](weights.length * 10 / 8);
        for (uint256 t; t < weights.length; ++t) {
            for (uint256 k; k < 5; ++k) {
                uint256 lane = (weights[t] >> (224 - 32 * k)) & 0xffffffff;
                uint256 word = 10 * (t / 8) + 2 * k + (t % 2 == 1 ? 0 : 1);
                table[word] |= lane << (64 * ((t % 8) / 2));
            }
        }
        uint256 ptr;
        assembly ("memory-safe") { ptr := add(table, 32) }
        if (weights.length == 32) return NF.tableFold32(row, offset, ptr, true);
        return NF.tableFold16(row, offset, ptr, true);
    }

    function evalEq(uint256[] calldata point, uint256 cacheVariables, uint256 variables, uint256 x)
        external
        pure
        returns (uint256)
    {
        return NA.evaluateBaseEq(NA.prepareBaseEq(point, 0, cacheVariables), variables, x);
    }
}

/// The pre-change path: prepare16/32 then fold16/fold32(firstPoint = point[0]).
contract OldSide is ISide {
    function fold(uint256[] calldata point, bytes calldata row, uint256 offset, bool base, bool wide)
        external
        pure
        returns (uint256)
    {
        uint256[] memory p = point;
        if (wide) return OF.fold32(row, offset, OF.prepare32(p, base), base, p[0]);
        return OF.fold16(row, offset, OF.prepare16(p, base), base);
    }

    /// Reference: the old radix-80 kernel per half of 16, halves added.
    function foldWeights(uint256[] calldata weights, bytes calldata row, uint256 offset)
        external
        pure
        returns (uint256)
    {
        uint256[] memory w = weights;
        uint256 ptr;
        assembly ("memory-safe") { ptr := add(w, 32) }
        uint256 left = OF.fold16(row, offset, OF._prepareBaseRadix80(ptr), true);
        if (w.length == 16) return left;
        uint256 right = OF.fold16(row, offset + 64, OF._prepareBaseRadix80(ptr + 512), true);
        return Shared.add(left, right);
    }

    function evalEq(uint256[] calldata point, uint256 cacheVariables, uint256 variables, uint256 x)
        external
        pure
        returns (uint256)
    {
        return OA.evaluateBaseEq(OA.prepareBaseEq(point, 0, cacheVariables), variables, x);
    }
}

contract R2FoldDifferentialTest is Test {
    uint256 constant P = 2_130_706_433;
    ISide internal n;
    ISide internal o;
    uint256[2] internal tally;

    function setUp() external {
        n = new NewSide();
        o = new OldSide();
    }

    // ---- generators ----

    /// One canonical lane: 0, 1, p - 1, p - 2 or uniform, by `mode` (0..4) or mixed (5).
    function lane(uint256 seed, uint256 mode) internal pure returns (uint256) {
        uint256 r = uint256(keccak256(abi.encode(seed, "lane")));
        uint256 m = mode == 5 ? r % 5 : mode;
        if (m == 0) return 0;
        if (m == 1) return 1;
        if (m == 2) return P - 1;
        if (m == 3) return P - 2;
        return (r >> 8) % P;
    }

    function element(uint256 seed, uint256 mode) internal pure returns (uint256 v) {
        for (uint256 k; k < 5; ++k) {
            v |= lane(uint256(keccak256(abi.encode(seed, k))), mode) << (224 - 32 * k);
        }
    }

    function elements(uint256 seed, uint256 count, uint256 mode)
        internal
        pure
        returns (uint256[] memory out)
    {
        out = new uint256[](count);
        for (uint256 i; i < count; ++i) {
            out[i] = element(uint256(keccak256(abi.encode(seed, i))), mode);
        }
    }

    /// `pad` junk bytes, then `scalars` canonical BE-u32 scalars, then `tail` junk bytes.
    function rowBytes(uint256 seed, uint256 pad, uint256 scalars, uint256 tail, uint256 mode)
        internal
        pure
        returns (bytes memory row)
    {
        row = new bytes(pad + 4 * scalars + tail);
        for (uint256 i; i < pad; ++i) {
            row[i] = bytes1(uint8(uint256(keccak256(abi.encode(seed, "p", i)))));
        }
        for (uint256 i; i < scalars; ++i) {
            uint256 s = lane(uint256(keccak256(abi.encode(seed, "s", i))), mode);
            for (uint256 b; b < 4; ++b) {
                row[pad + 4 * i + b] = bytes1(uint8(s >> (24 - 8 * b)));
            }
        }
        for (uint256 i; i < tail; ++i) {
            row[pad + 4 * scalars + i] = 0xff;
        }
    }

    /// Bytes <= 0x7e: every 4-byte window, at any alignment, is a canonical scalar, as the
    /// Merkle decoders guarantee for every row the fold reads.
    function safeBytes(uint256 seed, uint256 len) internal pure returns (bytes memory row) {
        row = new bytes(len);
        for (uint256 i; i < len; ++i) {
            row[i] = bytes1(uint8(uint256(keccak256(abi.encode(seed, "b", i))) % 0x7f));
        }
    }

    // ---- comparison ----

    function same(bytes memory data) internal returns (bool) {
        (bool so, bytes memory ro) = address(o).staticcall(data);
        (bool sn, bytes memory rn) = address(n).staticcall(data);
        assertEq(so, sn, "accept/reject differs");
        assertEq(keccak256(ro), keccak256(rn), "returndata / revert data differs");
        assertEq(ro.length, rn.length, "returndata length differs");
        tally[so ? 1 : 0] += 1;
        return so;
    }

    function expectBoth(string memory what) internal {
        assertGt(tally[0], 0, string.concat(what, ": never reverted"));
        assertGt(tally[1], 0, string.concat(what, ": never succeeded"));
        tally[0] = 0;
        tally[1] = 0;
    }

    // ---- folding ----

    function foldCase(uint256 seed, bool base, bool wide, uint256 mode, uint256 pad, uint256 tail)
        internal
        returns (bool)
    {
        uint256 scalars = uint256(wide ? 32 : 16) * (base ? 1 : 5);
        bytes memory row = rowBytes(seed, pad, scalars, tail, mode);
        uint256[] memory point = elements(seed ^ 7, wide ? 5 : 4, mode == 5 ? 5 : (seed % 6));
        return same(abi.encodeCall(ISide.fold, (point, row, pad, base, wide)));
    }

    /// Valid rows and points, every lane distribution, both leaf kinds and widths.
    function testFoldValidGrid() external {
        for (uint256 mode; mode < 6; ++mode) {
            for (uint256 c; c < 4; ++c) {
                for (uint256 i; i < 6; ++i) {
                    uint256 seed = uint256(keccak256(abi.encode(mode, c, i)));
                    assertTrue(foldCase(seed, c & 1 == 0, c & 2 != 0, mode, i * 5 % 37, i % 3 * 7));
                }
            }
        }
    }

    function testFuzzFold(uint256 seed, uint8 kind, uint8 mode, uint8 pad, uint8 tail) external {
        foldCase(seed, kind & 1 == 0, kind & 2 != 0, mode % 6, pad, tail % 40);
    }

    /// Short rows, offsets past the end (including near 2^256), wrong point lengths.
    function testFoldMalformed() external {
        for (uint256 i; i < 160; ++i) {
            uint256 r = uint256(keccak256(abi.encode("bad", i)));
            bool base = r & 1 == 0;
            bool wide = r & 2 != 0;
            uint256 need = uint256(wide ? 128 : 64) * (base ? 1 : 5);
            uint256 len = (r >> 8) % (need + 80);
            bytes memory row = safeBytes(r, len);
            uint256 offset;
            uint256 sel = (r >> 32) % 6;
            if (sel == 0) offset = type(uint256).max - (r >> 40) % 400;
            else if (sel == 1) offset = len + 1 + (r >> 40) % 64;
            else offset = (r >> 40) % (len + 1);
            uint256 pl = (r >> 64) % 8 == 0 ? (r >> 72) % 7 : (wide ? 5 : 4);
            same(abi.encodeCall(ISide.fold, (elements(r, pl, 5), row, offset, base, wide)));
        }
        expectBoth("fold malformed");
    }

    /// The kernel with weights chosen freely, including every lane p - 1 (the bound case).
    function testFoldKernelExtremes() external {
        for (uint256 i; i < 60; ++i) {
            uint256 mode = i % 6;
            bool wide = i % 4 >= 2;
            uint256 count = wide ? 32 : 16;
            bytes memory row = rowBytes(i, i % 9, count, i % 5, i % 2 == 0 ? 2 : mode);
            assertTrue(
                same(abi.encodeCall(ISide.foldWeights, (elements(i ^ 99, count, mode), row, i % 9)))
            );
        }
    }

    function testFuzzFoldKernel(uint256 seed, bool wide, uint8 mode, uint8 rowMode, uint8 pad) external {
        uint256 count = wide ? 32 : 16;
        bytes memory row = rowBytes(seed, pad % 64, count, pad % 7, rowMode % 6);
        same(abi.encodeCall(ISide.foldWeights, (elements(seed, count, mode % 6), row, pad % 64)));
    }

    // ---- evaluateBaseEq ----

    function testEqGrid() external {
        uint256[6] memory xs = [uint256(0), 1, 2, P - 1, P - 2, 12_345_678];
        for (uint256 v; v <= 24; ++v) {
            for (uint256 mode; mode < 6; ++mode) {
                uint256[] memory point = elements(v * 7 + mode, v, mode);
                for (uint256 j; j < xs.length; ++j) {
                    assertTrue(same(abi.encodeCall(ISide.evalEq, (point, v, v, xs[j]))));
                }
            }
        }
    }

    function testFuzzEq(uint256 seed, uint8 len, uint8 mode, uint256 x) external {
        uint256 v = len % 26;
        same(abi.encodeCall(ISide.evalEq, (elements(seed, v, mode % 6), v, v, x % P)));
    }

    /// x out of range, cache built for another variable count (including v + 1 for even v,
    /// which passes the length check and reads the last pair word as the odd coordinate),
    /// points shorter than the cache.
    function testEqMalformed() external {
        for (uint256 i; i < 240; ++i) {
            uint256 r = uint256(keccak256(abi.encode("eq", i)));
            uint256 v = r % 22;
            uint256 sel = (r >> 8) % 6;
            uint256 cv = v;
            uint256 x = (r >> 16) % P;
            uint256 plen = v;
            if (sel == 0) x = P + (r >> 16) % 3;
            else if (sel == 1) x = type(uint256).max - (r >> 16) % 3;
            else if (sel == 2) cv = v % 2 == 0 ? v + 1 : v - 1;
            else if (sel == 3) cv = (r >> 40) % 22;
            else if (sel == 4) plen = v == 0 ? 0 : v - 1;
            uint256[] memory point = elements(r, sel == 2 && cv > v ? cv : plen, 5);
            same(abi.encodeCall(ISide.evalEq, (point, cv, v, x)));
        }
        expectBoth("eq malformed");
    }
}
