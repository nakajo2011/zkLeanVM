// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/// Audit-only: the Yul cube helper of src/leanvm/LeanVmAirLinear.sol (fullRoundPair) and the
/// gasopt mulE it replaced, extracted verbatim by script so they can be differentially tested.
library CubeKernels {
    function cubeNew(uint256 x) internal pure returns (uint256 r) {
        assembly {
            function cubeE(a) -> out {
                let M := 0x7f000001
                let laneMask := 0xffffffffffffffff
                let bias := shl(35, M)
                let mask := 0xffffffff00000000ffffffff00000000ffffffff
                let ae := and(shr(96, a), mask)
                let ao := and(shr(128, a), mask)
                let a0 := shr(224, a)
                let se
                let so
                let s0
                {
                    let even := mul(ae, ae)
                    let odd := mul(ao, ao)
                    let cross := shl(1, mul(ae, ao))
                    let c5 := and(shr(64, cross), laneMask)
                    let c6 := and(add(shr(64, even), odd), laneMask)
                    let c7 := and(cross, laneMask)
                    let c8 := and(even, laneMask)
                    s0 := mod(add(add(mul(a0, a0), c5), sub(bias, c8)), M)
                    so := or(
                        shl(64, mod(add(shr(192, cross), c6), M)),
                        mod(add(add(and(shr(128, cross), laneMask), sub(bias, c6)), c8), M)
                    )
                    se := or(
                        or(
                            shl(128, s0),
                            shl(
                                64,
                                mod(
                                    add(
                                        add(
                                            add(add(shr(192, even), shr(128, odd)), sub(bias, c5)),
                                            c7
                                        ),
                                        c8
                                    ),
                                    M
                                )
                            )
                        ),
                        mod(
                            add(
                                add(and(shr(128, even), laneMask), and(shr(64, odd), laneMask)),
                                sub(bias, c7)
                            ),
                            M
                        )
                    )
                }
                let even := mul(se, ae)
                let odd := mul(so, ao)
                let cross := add(mul(se, ao), mul(so, ae))
                let c0 := mul(s0, a0)
                let c5 := and(shr(64, cross), laneMask)
                let c6 := and(add(shr(64, even), odd), laneMask)
                let c7 := and(cross, laneMask)
                let c8 := and(even, laneMask)
                out := or(
                    or(
                        or(
                            shl(224, mod(add(add(c0, c5), sub(bias, c8)), M)),
                            shl(192, mod(add(shr(192, cross), c6), M))
                        ),
                        or(
                            shl(
                                160,
                                mod(
                                    add(
                                        add(
                                            add(add(shr(192, even), shr(128, odd)), sub(bias, c5)),
                                            c7
                                        ),
                                        c8
                                    ),
                                    M
                                )
                            ),
                            shl(
                                128,
                                mod(add(add(and(shr(128, cross), laneMask), sub(bias, c6)), c8), M)
                            )
                        )
                    ),
                    shl(
                        96,
                        mod(
                            add(
                                add(and(shr(128, even), laneMask), and(shr(64, odd), laneMask)),
                                sub(bias, c7)
                            ),
                            M
                        )
                    )
                )
            }
            r := cubeE(x)
        }
    }

    function cubeOld(uint256 x) internal pure returns (uint256 r) {
        assembly {
            function mulE(a, b) -> out {
                let M := 0x7f000001
                let mask := 0xffffffff00000000ffffffff00000000ffffffff
                let ae := and(shr(96, a), mask)
                let ao := and(shr(128, a), mask)
                let be := and(shr(96, b), mask)
                let bo := and(shr(128, b), mask)
                let even := mul(ae, be)
                let odd := mul(ao, bo)
                let cross := add(mul(ae, bo), mul(ao, be))
                let c0 := mul(shr(224, a), shr(224, b))
                let laneMask := 0xffffffffffffffff
                let c5 := and(shr(64, cross), laneMask)
                let c6 := add(and(shr(64, even), laneMask), and(odd, laneMask))
                let c7 := and(cross, laneMask)
                let c8 := and(even, laneMask)
                let bias := shl(35, M)
                out := or(
                    or(
                        or(
                            shl(224, mod(add(add(c0, c5), sub(bias, c8)), M)),
                            shl(192, mod(add(shr(192, cross), c6), M))
                        ),
                        or(
                            shl(
                                160,
                                mod(
                                    add(
                                        add(
                                            add(add(shr(192, even), shr(128, odd)), sub(bias, c5)),
                                            c7
                                        ),
                                        c8
                                    ),
                                    M
                                )
                            ),
                            shl(
                                128,
                                mod(add(add(and(shr(128, cross), laneMask), sub(bias, c6)), c8), M)
                            )
                        )
                    ),
                    shl(
                        96,
                        mod(
                            add(
                                add(and(shr(128, even), laneMask), and(shr(64, odd), laneMask)),
                                sub(bias, c7)
                            ),
                            M
                        )
                    )
                )
            }
            r := mulE(mulE(x, x), x)
        }
    }
}
