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
out := cubeE(a)
