// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
import { Test } from "forge-std/Test.sol";

import { LeanVmWhir as NWhir } from "../../src/leanvm/LeanVmWhir.sol";
import { LeanVmWhirWeight as NWeight } from "../../src/leanvm/LeanVmWhirWeight.sol";
import { LeanVmGroupedLogUp as NGrouped } from "../../src/leanvm/LeanVmGroupedLogUp.sol";
import { LeanVmAir as NAir } from "../../src/leanvm/LeanVmAir.sol";
import { LeanVmPackedPolynomial as NPacked } from "../../src/leanvm/LeanVmPackedPolynomial.sol";
import { LeanVmPolynomial as NPoly } from "../../src/leanvm/LeanVmPolynomial.sol";
import { LeanVmTranscript as NTranscript } from "../../src/leanvm/LeanVmTranscript.sol";
import { LeanVmTwoCommitmentExecution as NCore } from
    "../../src/leanvm/LeanVmTwoCommitmentExecution.sol";
import { LeanVmWhirFolding as NFolding } from "../../src/leanvm/LeanVmWhirFolding.sol";

// Byte-identical copies of the gasopt (pre-change) sources.
import { LeanVmWhir as OWhir } from "./orig/leanvm/LeanVmWhir.sol";
import { LeanVmWhirWeight as OWeight } from "./orig/leanvm/LeanVmWhirWeight.sol";
import { LeanVmGroupedLogUp as OGrouped } from "./orig/leanvm/LeanVmGroupedLogUp.sol";
import { LeanVmAir as OAir } from "./orig/leanvm/LeanVmAir.sol";
import { LeanVmPackedPolynomial as OPacked } from "./orig/leanvm/LeanVmPackedPolynomial.sol";
import { LeanVmPolynomial as OPoly } from "./orig/leanvm/LeanVmPolynomial.sol";
import { LeanVmTranscript as OTranscript } from "./orig/leanvm/LeanVmTranscript.sol";
import { LeanVmTwoCommitmentExecution as OCore } from
    "./orig/leanvm/LeanVmTwoCommitmentExecution.sol";
import { LeanVmWhirFolding as OFolding } from "./orig/leanvm/LeanVmWhirFolding.sol";

/// Shape specs shared by both harnesses (primitive types only, so each side builds its own structs).
struct StatementSpec {
    uint256 variables;
    uint256[] point;
    uint256[] selectors;
    uint256[] values;
    bool isNext;
    uint256 sharePoint; // 0: own point; k: reuse the point array of the statement k back (pointer equality)
}

abstract contract Gen {
    uint256 constant P = 2_130_706_433;

    function element(uint256 seed) internal pure returns (uint256 out) {
        for (uint256 i; i < 5; ++i) {
            out = (out << 32) | (uint256(keccak256(abi.encode(seed, i))) % P);
        }
        out <<= 96;
    }

    function elements(uint256 seed, uint256 n) internal pure returns (uint256[] memory out) {
        out = new uint256[](n);
        for (uint256 i; i < n; ++i) {
            out[i] = element(uint256(keccak256(abi.encode(seed, "e", i))));
        }
    }
}

/// The same external surface over the original (O) or the candidate (N) libraries.
interface IHarness {
    function selector(uint256 cacheDepth, uint256[] calldata point, uint256 index, uint256 count)
        external
        pure
        returns (uint256);
    function rangeSum(
        uint256 cacheDepth,
        uint256[] calldata point,
        uint256 first,
        uint256 count,
        uint256 depth,
        uint256 gamma
    ) external pure returns (uint256);
    function constraintWeights(
        StatementSpec[] calldata s,
        uint256[] calldata basePoints,
        uint256 gamma,
        uint256[] calldata point,
        bool continuation
    ) external pure returns (uint256);
    function continuationWeights(
        StatementSpec[] calldata s,
        uint256[] calldata basePoints,
        uint256 gamma,
        uint256[] calldata point
    ) external pure returns (uint256);
    function section(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata betaEq,
        uint256 gamma,
        uint256 alpha,
        uint256 alphaPower
    ) external pure returns (uint256, uint256, uint256);
    function air(uint256 which, uint256[] calldata flat, uint256[] calldata shift, uint256[] calldata beta)
        external
        pure
        returns (uint256[] memory);
    function eqTable(uint256[] calldata point, uint256 start, uint256 count)
        external
        pure
        returns (uint256[] memory);
    function hypercube(uint256[] calldata evaluations, uint256[] calldata point)
        external
        pure
        returns (uint256);
    function poly(uint256 which, uint256[] calldata x, uint256[] calldata y, uint256 a)
        external
        pure
        returns (uint256[] memory);
    function digest(uint256[] calldata limbs) external pure returns (bytes32);
    function prefixed(uint256[] calldata prefix, uint256 start, uint256 length, uint256[] calldata point)
        external
        pure
        returns (uint256[] memory);
    function fold16(bytes calldata row, uint256 offset, bool baseLeaf) external pure returns (uint256);
}

contract NHarness is IHarness, Gen {
    function build(StatementSpec[] calldata s) internal pure returns (NWhir.Statement[] memory out) {
        out = new NWhir.Statement[](s.length);
        for (uint256 i; i < s.length; ++i) {
            uint256[] memory point = s[i].sharePoint != 0 && s[i].sharePoint <= i
                ? out[i - s[i].sharePoint].point
                : s[i].point;
            out[i] = NWhir.Statement(s[i].variables, point, s[i].selectors, s[i].values, s[i].isNext);
        }
    }

    function selector(uint256 cacheDepth, uint256[] calldata point, uint256 index, uint256 count)
        external
        pure
        returns (uint256)
    {
        NWeight.Cache memory cache = NWeight.initialize(cacheDepth);
        uint256 a = NWeight.selector(cache, point, index, count);
        // second call reuses (and must read) the populated cache
        uint256 b = NWeight.selector(cache, point, index, count);
        require(a == b, "CACHE");
        return a;
    }

    function rangeSum(
        uint256 cacheDepth,
        uint256[] calldata point,
        uint256 first,
        uint256 count,
        uint256 depth,
        uint256 gamma
    ) external pure returns (uint256) {
        NWeight.Cache memory cache = NWeight.initialize(cacheDepth);
        uint256[8] memory g;
        g[0] = gamma;
        for (uint256 k = 1; k < 8; ++k) {
            g[k] = NPoly.expand(g[k - 1], 2)[1];
        }
        return NWeight.rangeSum(cache, point, first, count, depth, g);
    }

    function constraintWeights(
        StatementSpec[] calldata s,
        uint256[] calldata basePoints,
        uint256 gamma,
        uint256[] calldata point,
        bool continuation
    ) external pure returns (uint256) {
        NWhir.Constraints memory c = NWhir.Constraints(gamma, build(s), basePoints);
        return NWhir.evaluateConstraintWeights(c, point, continuation);
    }

    function continuationWeights(
        StatementSpec[] calldata s,
        uint256[] calldata basePoints,
        uint256 gamma,
        uint256[] calldata point
    ) external pure returns (uint256) {
        NWhir.Constraints memory c = NWhir.Constraints(gamma, build(s), basePoints);
        return NWhir.evaluateContinuationWeights(c, point);
    }

    function section(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata betaEq,
        uint256 gamma,
        uint256 alpha,
        uint256 alphaPower
    ) external pure returns (uint256, uint256, uint256) {
        NGrouped.Challenges memory c;
        c.gamma = gamma;
        c.betaEq = betaEq;
        c.alpha = alpha;
        return NGrouped.section(kind, height, point, values, c, alphaPower);
    }

    function air(uint256 which, uint256[] calldata flat, uint256[] calldata shift, uint256[] calldata beta)
        external
        pure
        returns (uint256[] memory)
    {
        if (which == 0) return NAir.executionConstraints(flat, shift, beta);
        if (which == 1) return NAir.extensionConstraints(flat, shift, beta);
        return NAir.poseidonConstraints(flat, beta);
    }

    function eqTable(uint256[] calldata point, uint256 start, uint256 count)
        external
        pure
        returns (uint256[] memory)
    {
        return NPacked.eqTable(point, start, count);
    }

    function hypercube(uint256[] calldata evaluations, uint256[] calldata point)
        external
        pure
        returns (uint256)
    {
        return NPacked.evaluateBaseHypercube(evaluations, point);
    }

    function poly(uint256 which, uint256[] calldata x, uint256[] calldata y, uint256 a)
        external
        pure
        returns (uint256[] memory out)
    {
        if (which == 0) return NPoly.reverse(x);
        if (which == 1) return NPoly.expand(a, y.length);
        (uint256 p, uint256 q) = NPoly.nextAndEq(x, y, a);
        out = new uint256[](2);
        out[0] = p;
        out[1] = q;
    }

    function digest(uint256[] calldata limbs) external pure returns (bytes32) {
        return NTranscript.digest(limbs);
    }

    function prefixed(uint256[] calldata prefix, uint256 start, uint256 length, uint256[] calldata point)
        external
        pure
        returns (uint256[] memory)
    {
        return NCore.prefixedPoint(prefix, start, length, point);
    }

    function fold16(bytes calldata row, uint256 offset, bool baseLeaf) external pure returns (uint256) {
        uint256[] memory weights = new uint256[](80);
        for (uint256 i; i < 80; ++i) {
            weights[i] = uint256(keccak256(abi.encode(i))) % P;
        }
        uint256 ptr;
        assembly ("memory-safe") { ptr := add(weights, 32) }
        return NFolding.fold16(row, offset, ptr, baseLeaf);
    }
}

contract OHarness is IHarness, Gen {
    function build(StatementSpec[] calldata s) internal pure returns (OWhir.Statement[] memory out) {
        out = new OWhir.Statement[](s.length);
        for (uint256 i; i < s.length; ++i) {
            uint256[] memory point = s[i].sharePoint != 0 && s[i].sharePoint <= i
                ? out[i - s[i].sharePoint].point
                : s[i].point;
            out[i] = OWhir.Statement(s[i].variables, point, s[i].selectors, s[i].values, s[i].isNext);
        }
    }

    function selector(uint256 cacheDepth, uint256[] calldata point, uint256 index, uint256 count)
        external
        pure
        returns (uint256)
    {
        OWeight.Cache memory cache = OWeight.initialize(cacheDepth);
        uint256 a = OWeight.selector(cache, point, index, count);
        uint256 b = OWeight.selector(cache, point, index, count);
        require(a == b, "CACHE");
        return a;
    }

    function rangeSum(
        uint256 cacheDepth,
        uint256[] calldata point,
        uint256 first,
        uint256 count,
        uint256 depth,
        uint256 gamma
    ) external pure returns (uint256) {
        OWeight.Cache memory cache = OWeight.initialize(cacheDepth);
        uint256[8] memory g;
        g[0] = gamma;
        for (uint256 k = 1; k < 8; ++k) {
            g[k] = OPoly.expand(g[k - 1], 2)[1];
        }
        return OWeight.rangeSum(cache, point, first, count, depth, g);
    }

    function constraintWeights(
        StatementSpec[] calldata s,
        uint256[] calldata basePoints,
        uint256 gamma,
        uint256[] calldata point,
        bool continuation
    ) external pure returns (uint256) {
        OWhir.Constraints memory c = OWhir.Constraints(gamma, build(s), basePoints);
        return OWhir.evaluateConstraintWeights(c, point, continuation);
    }

    function continuationWeights(
        StatementSpec[] calldata s,
        uint256[] calldata basePoints,
        uint256 gamma,
        uint256[] calldata point
    ) external pure returns (uint256) {
        OWhir.Constraints memory c = OWhir.Constraints(gamma, build(s), basePoints);
        return OWhir.evaluateContinuationWeights(c, point);
    }

    function section(
        uint256 kind,
        uint256 height,
        uint256[] calldata point,
        uint256[] calldata values,
        uint256[] calldata betaEq,
        uint256 gamma,
        uint256 alpha,
        uint256 alphaPower
    ) external pure returns (uint256, uint256, uint256) {
        OGrouped.Challenges memory c;
        c.gamma = gamma;
        c.betaEq = betaEq;
        c.alpha = alpha;
        return OGrouped.section(kind, height, point, values, c, alphaPower);
    }

    function air(uint256 which, uint256[] calldata flat, uint256[] calldata shift, uint256[] calldata beta)
        external
        pure
        returns (uint256[] memory)
    {
        if (which == 0) return OAir.executionConstraints(flat, shift, beta);
        if (which == 1) return OAir.extensionConstraints(flat, shift, beta);
        return OAir.poseidonConstraints(flat, beta);
    }

    function eqTable(uint256[] calldata point, uint256 start, uint256 count)
        external
        pure
        returns (uint256[] memory)
    {
        return OPacked.eqTable(point, start, count);
    }

    function hypercube(uint256[] calldata evaluations, uint256[] calldata point)
        external
        pure
        returns (uint256)
    {
        return OPacked.evaluateBaseHypercube(evaluations, point);
    }

    function poly(uint256 which, uint256[] calldata x, uint256[] calldata y, uint256 a)
        external
        pure
        returns (uint256[] memory out)
    {
        if (which == 0) return OPoly.reverse(x);
        if (which == 1) return OPoly.expand(a, y.length);
        (uint256 p, uint256 q) = OPoly.nextAndEq(x, y, a);
        out = new uint256[](2);
        out[0] = p;
        out[1] = q;
    }

    function digest(uint256[] calldata limbs) external pure returns (bytes32) {
        return OTranscript.digest(limbs);
    }

    function prefixed(uint256[] calldata prefix, uint256 start, uint256 length, uint256[] calldata point)
        external
        pure
        returns (uint256[] memory)
    {
        return OCore.prefixedPoint(prefix, start, length, point);
    }

    function fold16(bytes calldata row, uint256 offset, bool baseLeaf) external pure returns (uint256) {
        uint256[] memory weights = new uint256[](80);
        for (uint256 i; i < 80; ++i) {
            weights[i] = uint256(keccak256(abi.encode(i))) % P;
        }
        uint256 ptr;
        assembly ("memory-safe") { ptr := add(weights, 32) }
        return OFolding.fold16(row, offset, ptr, baseLeaf);
    }
}

/// Separate contract: inlining evaluateThreeGroupWeights into the big harness overflows the stack.
contract NThreeGroups {
    function threeGroups(bytes calldata blob) external pure returns (uint256) {
        (StatementSpec[] memory a, StatementSpec[] memory b, StatementSpec[] memory c, uint256 gamma,
            uint256 theta, uint256[] memory point) =
            abi.decode(blob, (StatementSpec[], StatementSpec[], StatementSpec[], uint256, uint256, uint256[]));
        NWhir.Statement[][3] memory groups;
        groups[0] = buildM(a);
        groups[1] = buildM(b);
        groups[2] = buildM(c);
        return run(groups, gamma, theta, point);
    }

    function run(NWhir.Statement[][3] memory groups, uint256 gamma, uint256 theta, uint256[] memory point)
        internal
        pure
        returns (uint256)
    {
        return NWhir.evaluateThreeGroupWeights(groups, gamma, theta, gamma ^ theta, point);
    }

    function buildM(StatementSpec[] memory s) internal pure returns (NWhir.Statement[] memory out) {
        out = new NWhir.Statement[](s.length);
        for (uint256 i; i < s.length; ++i) {
            uint256[] memory point = s[i].sharePoint != 0 && s[i].sharePoint <= i
                ? out[i - s[i].sharePoint].point
                : s[i].point;
            out[i] = NWhir.Statement(s[i].variables, point, s[i].selectors, s[i].values, s[i].isNext);
        }
    }

}

/// Separate contract: inlining evaluateThreeGroupWeights into the big harness overflows the stack.
contract OThreeGroups {
    function threeGroups(bytes calldata blob) external pure returns (uint256) {
        (StatementSpec[] memory a, StatementSpec[] memory b, StatementSpec[] memory c, uint256 gamma,
            uint256 theta, uint256[] memory point) =
            abi.decode(blob, (StatementSpec[], StatementSpec[], StatementSpec[], uint256, uint256, uint256[]));
        OWhir.Statement[][3] memory groups;
        groups[0] = buildM(a);
        groups[1] = buildM(b);
        groups[2] = buildM(c);
        return run(groups, gamma, theta, point);
    }

    function run(OWhir.Statement[][3] memory groups, uint256 gamma, uint256 theta, uint256[] memory point)
        internal
        pure
        returns (uint256)
    {
        return OWhir.evaluateThreeGroupWeights(groups, gamma, theta, gamma ^ theta, point);
    }

    function buildM(StatementSpec[] memory s) internal pure returns (OWhir.Statement[] memory out) {
        out = new OWhir.Statement[](s.length);
        for (uint256 i; i < s.length; ++i) {
            uint256[] memory point = s[i].sharePoint != 0 && s[i].sharePoint <= i
                ? out[i - s[i].sharePoint].point
                : s[i].point;
            out[i] = OWhir.Statement(s[i].variables, point, s[i].selectors, s[i].values, s[i].isNext);
        }
    }

}

/// Differential: every changed function, original vs candidate, over malformed shapes as well as
/// well-formed ones. (success, returndata or revert data) must be identical.
contract UncheckedDifferentialTest is Test, Gen {
    IHarness o;
    IHarness n;
    address o3;
    address n3;

    function setUp() external {
        o = new OHarness();
        n = new NHarness();
        o3 = address(new OThreeGroups());
        n3 = address(new NThreeGroups());
    }

    function same(bytes memory data) internal returns (bool ok) {
        return same2(address(o), address(n), data);
    }

    function same2(address a, address b, bytes memory data) internal returns (bool ok) {
        (bool so, bytes32 ho, uint256 lo) = callHash(a, data);
        (bool sn, bytes32 hn, uint256 ln) = callHash(b, data);
        assertEq(so, sn, "accept/reject differs");
        assertEq(lo, ln, "returndata / revert data length differs");
        assertEq(ho, hn, "returndata / revert data differs");
        return so;
    }

    /// Hashes the returndata in scratch memory past the free pointer, so large results do not
    /// accumulate in this frame across many calls.
    function callHash(address target, bytes memory data)
        internal
        returns (bool success, bytes32 h, uint256 len)
    {
        assembly ("memory-safe") {
            success := call(gas(), target, 0, add(data, 32), mload(data), 0, 0)
            len := returndatasize()
            let ptr := mload(0x40)
            returndatacopy(ptr, 0, len)
            h := keccak256(ptr, len)
        }
    }

    /// Bias a fuzzed word toward boundary values.
    function pick(uint256 r, uint256 small) internal pure returns (uint256) {
        uint256 m = r % 16;
        if (m < 9) return (r >> 8) % (small + 1);
        if (m == 9) return type(uint256).max - ((r >> 8) % 4);
        if (m == 10) { unchecked { return (uint256(1) << ((r >> 8) % 256)) - ((r >> 16) % 3); } }
        if (m == 11) return 255 + (r >> 8) % 3;
        if (m == 12) return small + 1 + (r >> 8) % 3;
        if (m == 13) return uint256(1) << 255;
        return (r >> 8) % (small + 1);
    }

    function testFuzzSelector(uint256 seed, uint8 cd, uint8 len, uint256 index, uint256 count) external {
        uint256[] memory point = elements(seed, len % 40);
        same(abi.encodeCall(IHarness.selector, (cd % 12, point, pick(index, 1 << 12), pick(count, 40))));
    }

    function testFuzzRangeSum(uint256 seed, uint8 cd, uint8 len, uint256 first, uint256 count, uint256 depth)
        external
    {
        uint256[] memory point = elements(seed, len % 20);
        same(
            abi.encodeCall(
                IHarness.rangeSum,
                (cd % 12, point, pick(first, 1 << 12), pick(count, 300), pick(depth, 24), element(seed ^ 3))
            )
        );
    }

    function spec(uint256 seed, uint256 pointLen, uint256 i) internal pure returns (StatementSpec memory s) {
        uint256 r = uint256(keccak256(abi.encode(seed, "s", i)));
        s.variables = r % 23 == 0 ? pointLen + 1 : pointLen;
        uint256 plen = (r >> 8) % (pointLen + 1);
        if ((r >> 16) % 29 == 0) plen = pointLen + 1;
        s.point = elements(r, plen);
        uint256 depth = pointLen >= plen ? pointLen - plen : 0;
        uint256 mode = (r >> 24) % 8;
        uint256 count = [uint256(0), 1, 2, 3, 4, 5, 8, 15, 16, 17, 31, 64, 255, 256, 257, 3][(r >> 32) % 16];
        s.selectors = new uint256[](count);
        uint256 limit = depth < 255 ? uint256(1) << depth : type(uint256).max;
        uint256 first = (r >> 40) % 4 == 0 ? (limit > count ? limit - count : 0)
            : ((r >> 40) % 4 == 1 ? type(uint256).max - (r >> 48) % 300 : (r >> 48) % (limit + 1));
        for (uint256 j; j < count; ++j) {
            uint256 rr = uint256(keccak256(abi.encode(r, j)));
            if (mode < 3) {
                unchecked { s.selectors[j] = first + j; } // consecutive (may wrap / exceed limit)
            } else if (mode == 3 && count == 16) {
                s.selectors[j] = (first & ~uint256(15)) + (j % 2 == 0 ? j / 2 : 8 + j / 2); // interleaved
            } else if (mode == 4) {
                s.selectors[j] = rr % (limit + 2);
            } else {
                s.selectors[j] = rr % (limit == 0 ? 1 : limit);
            }
        }
        uint256 vlen = (r >> 56) % 13 == 0 ? count + 1 : ((r >> 56) % 13 == 1 && count > 0 ? count - 1 : count);
        s.values = elements(r ^ 5, vlen);
        s.isNext = (r >> 64) % 5 == 0;
        s.sharePoint = (r >> 72) % 3 == 0 ? 1 + (r >> 80) % 3 : 0;
    }

    function specs(uint256 seed, uint256 pointLen, uint256 tag, uint256 n_) internal pure returns (StatementSpec[] memory s) {
        s = new StatementSpec[](n_);
        for (uint256 i; i < n_; ++i) {
            s[i] = spec(seed ^ tag, pointLen, i);
        }
    }

    function testFuzzThreeGroupWeights(uint256 seed, uint8 len, uint8 na, uint8 nb, uint8 nc) external {
        uint256 pointLen = len % 14;
        uint256[] memory point = elements(seed, pointLen);
        same2(
            o3,
            n3,
            abi.encodeCall(
                NThreeGroups.threeGroups,
                abi.encode(
                    specs(seed, pointLen, 1, na % 7),
                    specs(seed, pointLen, 2, nb % 5),
                    specs(seed, pointLen, 3, nc % 7),
                    element(seed ^ 9),
                    element(seed ^ 10),
                    point
                )
            )
        );
    }

    function testFuzzConstraintAndContinuationWeights(uint256 seed, uint8 len, uint8 ns, uint8 nb, bool cont)
        external
    {
        uint256 pointLen = len % 12;
        uint256[] memory point = elements(seed, pointLen);
        StatementSpec[] memory s = specs(seed, pointLen, 4, ns % 5);
        uint256[] memory base = new uint256[](nb % 6);
        for (uint256 i; i < base.length; ++i) {
            base[i] = uint256(keccak256(abi.encode(seed, i))) % (i == 3 ? 2 * P : P);
        }
        same(abi.encodeCall(IHarness.constraintWeights, (s, base, element(seed ^ 1), point, cont)));
        same(abi.encodeCall(IHarness.continuationWeights, (s, base, element(seed ^ 1), point)));
    }

    function testFuzzSection(uint256 seed, uint8 kind, uint8 height, uint8 plen, int8 dv, uint8 nbeta) external {
        uint256 k = kind % 7;
        uint256 claim = k < 2 ? 16 + 5 : (k == 2 ? 20 + 5 + 2 : (k == 3 ? 29 + 10 + 13 : 110 + 25));
        int256 vl = int256(claim) + int256(dv % 4);
        uint256[] memory values = elements(seed, vl < 0 ? 0 : uint256(vl));
        uint256[] memory beta = elements(seed ^ 2, nbeta % 9 == 0 ? 15 : 16);
        same(
            abi.encodeCall(
                IHarness.section,
                (k, height % 32, elements(seed ^ 1, plen % 24), values, beta, element(seed ^ 3), element(seed ^ 4), element(seed ^ 5))
            )
        );
    }

    function testFuzzAir(uint256 seed, uint8 which, int8 df, int8 ds) external {
        uint256 w = which % 3;
        int256 f = int256(uint256(w == 0 ? 20 : (w == 1 ? 29 : 110))) + int256(df % 3);
        int256 s = int256(uint256(w == 0 ? 2 : (w == 1 ? 13 : 0))) + int256(ds % 3);
        same(
            abi.encodeCall(
                IHarness.air,
                (w, elements(seed, f < 0 ? 0 : uint256(f)), elements(seed ^ 1, s < 0 ? 0 : uint256(s)), elements(seed ^ 2, 16))
            )
        );
    }

    function testFuzzEqTableHypercube(uint256 seed, uint8 len, uint256 start, uint256 count, uint8 elen) external {
        uint256[] memory point = elements(seed, len % 12);
        same(abi.encodeCall(IHarness.eqTable, (point, pick(start, 14), pick(count, 14))));
        uint256 e = elen % 4 == 0 ? (uint256(1) << point.length) : uint256(elen) * 3;
        uint256[] memory ev = new uint256[](e > 4096 ? 4096 : e);
        for (uint256 i; i < ev.length; ++i) {
            ev[i] = uint256(keccak256(abi.encode(seed, "h", i))) % (i == 5 ? 3 * P : P);
        }
        same(abi.encodeCall(IHarness.hypercube, (ev, point)));
    }

    function testFuzzPoly(uint256 seed, uint8 lx, uint8 ly, uint256 offset) external {
        uint256[] memory x = elements(seed, lx % 20);
        uint256[] memory y = elements(seed ^ 1, ly % 24);
        same(abi.encodeCall(IHarness.poly, (0, x, y, 0)));
        same(abi.encodeCall(IHarness.poly, (1, x, y, element(seed))));
        same(abi.encodeCall(IHarness.poly, (2, x, y, pick(offset, 8))));
    }

    function testFuzzDigestPrefixedFold(uint256 seed, uint8 nl, uint256 start, uint256 length, uint16 rl, uint256 off, bool base)
        external
    {
        uint256[] memory limbs = new uint256[](nl % 11);
        for (uint256 i; i < limbs.length; ++i) {
            limbs[i] = uint256(keccak256(abi.encode(seed, i))) % (i == 6 && seed % 5 == 0 ? 1 << 31 : 1 << 30);
        }
        same(abi.encodeCall(IHarness.digest, (limbs)));
        same(
            abi.encodeCall(
                IHarness.prefixed, (elements(seed, (seed >> 8) % 12), pick(start, 12), pick(length, 12), elements(seed ^ 1, (seed >> 16) % 6))
            )
        );
        bytes memory row = new bytes(rl % 700);
        for (uint256 i; i < row.length; ++i) {
            row[i] = bytes1(uint8(uint256(keccak256(abi.encode(seed, "r", i / 32))) >> (i % 32)));
        }
        same(abi.encodeCall(IHarness.fold16, (row, pick(off, 400), base)));
    }

    // ---- non-vacuity: the generators above reach both outcomes of every differential ----

    uint256[2] tally;

    function record(bool ok) internal {
        tally[ok ? 1 : 0] += 1;
    }

    function expectBoth(string memory what) internal {
        assertGt(tally[0], 0, string.concat(what, ": never reverted"));
        assertGt(tally[1], 0, string.concat(what, ": never succeeded"));
        tally[0] = 0;
        tally[1] = 0;
    }

    function freePtr() internal pure returns (uint256 p) {
        assembly ("memory-safe") { p := mload(0x40) }
    }

    /// Releases the iteration's allocations; nothing allocated after p is used afterwards.
    function setFreePtr(uint256 p) internal pure {
        assembly ("memory-safe") { mstore(0x40, p) }
    }

    function testNonVacuous() external {
        for (uint256 i; i < 120; ++i) {
            uint256 fmp = freePtr();
            uint256 r = uint256(keccak256(abi.encode("nv", i)));
            uint256 pointLen = 2 + r % 12;
            record(
                same2(
                    o3,
                    n3,
                    abi.encodeCall(
                        NThreeGroups.threeGroups,
                        abi.encode(
                            specs(r, pointLen, 1, 1 + r % 6),
                            specs(r, pointLen, 2, r % 4),
                            specs(r, pointLen, 3, r % 6),
                            element(r ^ 9),
                            element(r ^ 10),
                            elements(r, pointLen)
                        )
                    )
                )
            );
            setFreePtr(fmp);
        }
        expectBoth("threeGroups");
        for (uint256 i; i < 120; ++i) {
            uint256 fmp = freePtr();
            uint256 r = uint256(keccak256(abi.encode("nc", i)));
            uint256 pointLen = r % 12;
            uint256[] memory base = new uint256[](r % 4);
            StatementSpec[] memory s = specs(r, pointLen, 4, 1 + r % 4);
            record(same(abi.encodeCall(IHarness.constraintWeights, (s, base, element(r), elements(r, pointLen), r % 2 == 0))));
            record(same(abi.encodeCall(IHarness.continuationWeights, (s, base, element(r), elements(r, pointLen)))));
            setFreePtr(fmp);
        }
        expectBoth("constraint/continuation weights");
        for (uint256 i; i < 140; ++i) {
            uint256 fmp = freePtr();
            uint256 r = uint256(keccak256(abi.encode("ns", i)));
            uint256 k = r % 7;
            uint256 claim = k < 2 ? 21 : (k == 2 ? 27 : (k == 3 ? 52 : 135));
            uint256 vl = r % 5 == 0 ? claim - 1 : claim;
            record(
                same(
                    abi.encodeCall(
                        IHarness.section,
                        (k, r % 30, elements(r ^ 1, (r >> 8) % 24), elements(r, vl), elements(r ^ 2, 16), element(r ^ 3), element(r ^ 4), element(r ^ 5))
                    )
                )
            );
            setFreePtr(fmp);
        }
        expectBoth("section");
        for (uint256 i; i < 200; ++i) {
            uint256 fmp = freePtr();
            uint256 r = uint256(keccak256(abi.encode("nr", i)));
            record(same(abi.encodeCall(IHarness.rangeSum, (r % 8, elements(r, (r >> 8) % 20), pick(r >> 16, 1 << 12), pick(r >> 32, 300), pick(r >> 48, 24), element(r)))));
            record(same(abi.encodeCall(IHarness.selector, (r % 8, elements(r, (r >> 8) % 20), pick(r >> 16, 1 << 6), pick(r >> 32, 20)))));
            setFreePtr(fmp);
        }
        expectBoth("rangeSum/selector");
        for (uint256 i; i < 100; ++i) {
            uint256 fmp = freePtr();
            uint256 r = uint256(keccak256(abi.encode("ne", i)));
            record(same(abi.encodeCall(IHarness.eqTable, (elements(r, r % 12), pick(r >> 8, 14), pick(r >> 24, 14)))));
            record(same(abi.encodeCall(IHarness.prefixed, (elements(r, (r >> 40) % 12), pick(r >> 48, 12), pick(r >> 64, 12), elements(r ^ 1, (r >> 80) % 6)))));
            record(same(abi.encodeCall(IHarness.fold16, (new bytes((r >> 96) % 700), pick(r >> 112, 400), r % 2 == 0))));
            record(same(abi.encodeCall(IHarness.poly, (2, elements(r, (r >> 120) % 10), elements(r, (r >> 128) % 12), pick(r >> 136, 8)))));
            setFreePtr(fmp);
        }
        expectBoth("eqTable/prefixed/fold16/nextAndEq");
    }
}
