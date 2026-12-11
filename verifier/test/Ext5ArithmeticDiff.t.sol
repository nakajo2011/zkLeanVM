// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
import { Test } from "forge-std/Test.sol";
import { KoalaBearExt5 as EF } from "../src/field/KoalaBearExt5.sol";
import { KoalaBearPackedField as Packed } from "../src/field/KoalaBearPackedField.sol";
import { KoalaBearExt5Shared as Shared } from "../src/field/KoalaBearExt5Shared.sol";
import { KoalaBearExt5 as RefEF } from "./ref/src/field/KoalaBearExt5.sol";
import { KoalaBearPackedField as RefPacked } from "./ref/src/field/KoalaBearPackedField.sol";
import { LeanVmAirLinear as Linear } from "../src/leanvm/LeanVmAirLinear.sol";
import { BaseLeanVmAirLinear as BaseLinear } from "./ext5/BaseLeanVmAirLinear.sol";
import { LeanVmPoseidonAirConstants as C } from "../src/leanvm/LeanVmPoseidonAirConstants.sol";

/// Differential checks of the quintic-extension arithmetic against test/ref and against the
/// pre-change code: add, sub, KoalaBearExt5Shared.add/sub, mul, square, mulAdd, eq, and the fused
/// cube of the Poseidon round kernels.
contract Ext5ArithmeticDiffTest is Test {
    uint256 constant P = 2_130_706_433;
    uint256 constant LOW_96 = (uint256(1) << 96) - 1;

    /// Lanes 0, 1, p-1 with probability 1/8 each, otherwise uniform below `bound`.
    function element(uint256 seed, uint256 bound) private pure returns (uint256 out) {
        for (uint256 i; i < 5; ++i) {
            uint256 r = uint256(keccak256(abi.encode(seed, i)));
            uint256 pick = r & 7;
            uint256 lane = pick == 0 ? 0 : pick == 1 ? 1 : pick == 2 ? P - 1 : (r >> 3) % bound;
            out = (out << 32) | lane;
        }
        out <<= 96;
    }

    function edge(uint256 index) private pure returns (uint256 out) {
        for (uint256 i; i < 5; ++i) {
            uint256 digit = index % 3;
            index /= 3;
            out = (out << 32) | (digit == 0 ? 0 : digit == 1 ? 1 : P - 1);
        }
        out <<= 96;
    }

    // The add and sub of the deployed code before this change (out of line, early exit).
    function baseAdd(uint256 x, uint256 y) private pure returns (uint256 z) {
        assembly {
            let sum := add(x, y)
            let highBits :=
                and(
                    add(sum, 0x00ffffff00ffffff00ffffff00ffffff00ffffff000000000000000000000000),
                    0x8000000080000000800000008000000080000000000000000000000000000000
                )
            z := and(sum, 0xffffffffffffffffffffffffffffffffffffffff000000000000000000000000)
            if highBits {
                z := and(
                    sub(sum, mul(shr(31, highBits), 0x7f000001)),
                    0xffffffffffffffffffffffffffffffffffffffff000000000000000000000000
                )
            }
        }
    }

    function baseSub(uint256 x, uint256 y) private pure returns (uint256 z) {
        assembly {
            let tmp :=
                sub(add(x, 0x7f0000017f0000017f0000017f0000017f000001000000000000000000000000), y)
            let highBits :=
                and(
                    add(tmp, 0x00ffffff00ffffff00ffffff00ffffff00ffffff000000000000000000000000),
                    0x8000000080000000800000008000000080000000000000000000000000000000
                )
            z := and(tmp, 0xffffffffffffffffffffffffffffffffffffffff000000000000000000000000)
            if highBits {
                z := and(
                    sub(tmp, mul(shr(31, highBits), 0x7f000001)),
                    0xffffffffffffffffffffffffffffffffffffffff000000000000000000000000
                )
            }
        }
    }

    /// Canonical lanes: every changed function against test/ref (and the schoolbook product).
    function checkCanonical(uint256 a, uint256 b, uint256 c) private pure {
        uint256 product = RefEF.mul(a, b);
        assertEq(product, RefEF.mulReference(a, b));
        assertEq(EF.add(a, b), RefEF.add(a, b));
        assertEq(EF.sub(a, b), RefEF.sub(a, b));
        assertEq(Shared.add(a, b), RefEF.add(a, b));
        assertEq(Shared.sub(a, b), RefEF.sub(a, b));
        assertEq(EF.mul(a, b), product);
        assertEq(Packed.mul(a, b), product);
        assertEq(EF.square(a), RefEF.mul(a, a));
        assertEq(Packed.square(a), RefEF.mul(a, a));
        assertEq(EF.mulAdd(a, b, c), RefEF.add(c, product));
        assertEq(Packed.eq(a, b), RefPacked.eq(a, b));
    }

    function testFuzzCanonical(uint256 seed) external pure {
        uint256 a = element(uint256(keccak256(abi.encode(seed, "a"))), P);
        uint256 b = element(uint256(keccak256(abi.encode(seed, "b"))), P);
        uint256 c = element(uint256(keccak256(abi.encode(seed, "c"))), P);
        checkCanonical(a, b, c);
        // The low 96 bits are ignored by every function, as before.
        uint256 noise = uint256(keccak256(abi.encode(seed, "n")));
        checkCanonical(a | (noise & LOW_96), b | ((noise >> 96) & LOW_96), c | (noise >> 192));
    }

    /// add and sub (both copies) equal the previous code for every 256-bit input.
    function testFuzzAddSubAnyInput(uint256 a, uint256 b) external pure {
        assertEq(EF.add(a, b), baseAdd(a, b));
        assertEq(Shared.add(a, b), baseAdd(a, b));
        assertEq(EF.sub(a, b), baseSub(a, b));
        assertEq(Shared.sub(a, b), baseSub(a, b));
    }

    /// The product and square stay identical for lanes up to 2^31, where the previous code
    /// had no overflow either (non-canonical lanes do not reach these functions in the verifier).
    function testFuzzMulWideLanes(uint256 seed) external pure {
        uint256 a = element(uint256(keccak256(abi.encode(seed, "a"))), uint256(1) << 31);
        uint256 b = element(uint256(keccak256(abi.encode(seed, "b"))), uint256(1) << 31);
        assertEq(EF.mul(a, b), RefEF.mul(a, b));
        assertEq(EF.square(a), RefEF.square(a));
        assertEq(EF.square(a), RefEF.mul(a, a));
        uint256 c = element(uint256(keccak256(abi.encode(seed, "c"))), P);
        assertEq(EF.mulAdd(a, b, c), RefEF.add(c, RefEF.mul(a, b)));
    }

    /// Every combination of 0, 1, p-1 in the five lanes of both operands (3^5 x 3^5 pairs).
    function edgeBlock(uint256 from, uint256 to) private pure {
        for (uint256 i = from; i < to; ++i) {
            uint256 a = edge(i);
            for (uint256 j; j < 243; ++j) {
                checkCanonical(a, edge(j), edge((i * 7 + j * 13) % 243));
            }
        }
    }

    function testEdgeLanes0() external pure {
        edgeBlock(0, 61);
    }

    function testEdgeLanes1() external pure {
        edgeBlock(61, 122);
    }

    function testEdgeLanes2() external pure {
        edgeBlock(122, 183);
    }

    function testEdgeLanes3() external pure {
        edgeBlock(183, 243);
    }

    function copy16(uint256[16] memory input) private pure returns (uint256[16] memory out) {
        for (uint256 i; i < 16; ++i) {
            out[i] = input[i];
        }
    }

    function state16(uint256 seed) private pure returns (uint256[16] memory state) {
        for (uint256 i; i < 16; ++i) {
            state[i] = element(uint256(keccak256(abi.encode(seed, "s", i))), P);
        }
    }

    /// Fused cube in fullRoundPair against the previous mul(mul(v, v), v).
    function testFuzzFullRoundPairCube(uint256 seed) external pure {
        bytes memory constants = C.values();
        uint256[16] memory state = state16(seed);
        uint256[16] memory expected = copy16(state);
        uint256 offset = seed & 1 == 0 ? C.INITIAL + 32 * ((seed >> 1) & 1) : C.FINAL + 32 * ((seed >> 1) & 1);
        Linear.fullRoundPair(state, constants, offset);
        BaseLinear.fullRoundPair(expected, constants, offset);
        for (uint256 i; i < 16; ++i) {
            assertEq(state[i], expected[i]);
        }
    }

    function testFullRoundPairCubeEdgeLanes() external pure {
        bytes memory constants = C.values();
        for (uint256 k; k < 243; k += 16) {
            uint256[16] memory state;
            for (uint256 i; i < 16; ++i) {
                state[i] = edge((k + i) % 243);
            }
            uint256[16] memory expected = copy16(state);
            Linear.fullRoundPair(state, constants, C.FINAL);
            BaseLinear.fullRoundPair(expected, constants, C.FINAL);
            for (uint256 i; i < 16; ++i) {
                assertEq(state[i], expected[i]);
            }
        }
    }

    /// Fused cube in partialRounds (the cubes array and the final state).
    function testFuzzPartialRoundsCube(uint256 seed, bool edges) external pure {
        bytes memory constants = C.values();
        uint256[16] memory state = state16(seed);
        uint256[] memory flat = new uint256[](78);
        for (uint256 i; i < flat.length; ++i) {
            flat[i] = edges
                ? edge(uint256(keccak256(abi.encode(seed, "e", i))) % 243)
                : element(uint256(keccak256(abi.encode(seed, "f", i))), P);
        }
        if (edges) state[0] = edge(seed % 243);
        uint256[16] memory expected = copy16(state);
        uint256[20] memory cubes = Linear.partialRounds(
            state, flat, 58, constants, C.SPARSE_SCALAR_RC, C.SPARSE_FIRST_ROW, C.SPARSE_V
        );
        uint256[20] memory expectedCubes = BaseLinear.partialRounds(
            expected, flat, 58, constants, C.SPARSE_SCALAR_RC, C.SPARSE_FIRST_ROW, C.SPARSE_V
        );
        for (uint256 r; r < 20; ++r) {
            assertEq(cubes[r], expectedCubes[r]);
        }
        for (uint256 i; i < 16; ++i) {
            assertEq(state[i], expected[i]);
        }
    }
}
