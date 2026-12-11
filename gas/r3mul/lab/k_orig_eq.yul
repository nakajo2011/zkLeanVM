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
            let c1 := shr(192, cross)
            let c2 := add(shr(192, even), shr(128, odd))
            let c3 := and(shr(128, cross), laneMask)
            let c4 := add(and(shr(128, even), laneMask), and(shr(64, odd), laneMask))
            let c5 := and(shr(64, cross), laneMask)
            let c6 := and(add(shr(64, even), odd), laneMask)
            let c7 := and(cross, laneMask)
            let c8 := and(even, laneMask)
            let bias := shl(35, M)
            let s := add(shr(96, a), shr(96, b))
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
