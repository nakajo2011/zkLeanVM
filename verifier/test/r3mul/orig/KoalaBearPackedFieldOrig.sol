// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;
import { R3OrigKoalaBearExt5 as KoalaBearExt5 } from "./KoalaBearExt5Orig.sol";

library R3OrigKoalaBearPackedField {
    uint256 internal constant ONE = uint256(1) << 224;

    function add(uint256 a, uint256 b) internal pure returns (uint256) {
        return KoalaBearExt5.add(a, b);
    }

    function sub(uint256 a, uint256 b) internal pure returns (uint256) {
        return KoalaBearExt5.sub(a, b);
    }

    function square(uint256 a) internal pure returns (uint256) {
        return mul(a, a);
    }

    function mul(uint256 a, uint256 b) internal pure returns (uint256) {
        return KoalaBearExt5.mul(a, b);
    }

    /// @dev 1 - a - b + 2ab, lane by lane canonical. The product uses the even/odd split of
    /// KoalaBearExt5._mulPacked (unreduced lanes m_i in [0, 2^67)). For canonical a and b,
    /// s = (a >> 96) + (b >> 96) holds a_i + b_i <= 2p - 2 < 2^32 in each 32-bit lane, so
    /// the packed sum has no carries between lanes (and the low 96 bits are ignored, as in
    /// the product); o_i = (2*m_i + 2p + [i == 0] - s_i) mod p is then
    /// the canonical value of 1 - a - b + 2ab and is nonnegative before the MOD.
    function eq(uint256 a, uint256 pointValue) internal pure returns (uint256 out) {
        assembly ("memory-safe") {
            let M := 0x7f000001
            let mask := 0xffffffff00000000ffffffff00000000ffffffff
            let ae := and(shr(96, a), mask)
            let ao := and(shr(128, a), mask)
            let be := and(shr(96, pointValue), mask)
            let bo := and(shr(128, pointValue), mask)
            let even := mul(ae, be)
            let odd := mul(ao, bo)
            let cross := add(mul(ae, bo), mul(ao, be))
            let c0 := mul(shr(224, a), shr(224, pointValue))
            let laneMask := 0xffffffffffffffff
            let c1 := shr(192, cross)
            let c2 := add(shr(192, even), shr(128, odd))
            let c3 := and(shr(128, cross), laneMask)
            let c4 := add(and(shr(128, even), laneMask), and(shr(64, odd), laneMask))
            let c5 := and(shr(64, cross), laneMask)
            let c6 := and(add(shr(64, even), odd), laneMask)
            let c7 := and(cross, laneMask)
            let c8 := and(even, laneMask)
            let bias := shl(35, M)
            let s := add(shr(96, a), shr(96, pointValue))
            let k := shl(1, M)
            let m := 0xffffffff
            out := or(
                or(
                    or(
                        shl(
                            224,
                            mod(
                                sub(add(shl(1, add(add(c0, c5), sub(bias, c8))), add(k, 1)), shr(128, s)),
                                M
                            )
                        ),
                        shl(192, mod(sub(add(shl(1, add(c1, c6)), k), and(shr(96, s), m)), M))
                    ),
                    or(
                        shl(
                            160,
                            mod(
                                sub(
                                    add(shl(1, add(add(add(c2, sub(bias, c5)), c7), c8)), k),
                                    and(shr(64, s), m)
                                ),
                                M
                            )
                        ),
                        shl(
                            128,
                            mod(
                                sub(add(shl(1, add(add(c3, sub(bias, c6)), c8)), k), and(shr(32, s), m)),
                                M
                            )
                        )
                    )
                ),
                shl(96, mod(sub(add(shl(1, add(c4, sub(bias, c7))), k), and(s, m)), M))
            )
        }
    }
}
