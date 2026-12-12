"""Verifier-visible shape of a `verify(Program, Proof)` calldata (no dependencies; run in the gas container).

usage: python3 -I describe.py <calldata.bin>...   -> one JSON object per line

Decodes the ABI by hand (layout: terminal/src/export.rs) and derives what the Solidity verifier's control flow
depends on: WHIR variables, fold schedule, per-round queries / OOD / PoW, Merkle tree heights, leaf widths,
transcript / openings sizes, program dimensions, bytecode-claim point lengths and an estimate of the Merkle
hashes (leaves + distinct internal nodes over the sampled rows, the multiproof the decoder walks).
"""
import json, sys

W = 32


def u(d, o):
    return int.from_bytes(d[o:o + W], "big")


def round_at(d, o):
    k = ("variables", "fold", "domainSize", "generator", "queries", "ood", "queryPow", "foldingPow")
    return {k[i]: u(d, o + W * i) for i in range(8)}


def describe(data):
    a = data[4:]
    prog, proof = u(a, 0), u(a, W)
    p = a[prog:]
    ex, fx = u(p, 0), u(p, W)
    e = p[ex:]
    bytecode_log, ending_pc, rate = u(e, 0), u(e, W), u(e, 2 * W)
    wo = u(e, 11 * W)
    w = e[wo:]
    cfg = {k: u(w, i * W) for i, k in enumerate(("variables", "firstFold", "nextFold", "commitmentOod", "firstPow", "finalRounds"))}
    ro = u(w, 6 * W)
    nr = u(w, ro)
    rounds = [round_at(w, ro + W + i * 8 * W) for i in range(nr)]
    final = round_at(w, 7 * W)
    codec = u(w, 15 * W)
    f = p[fx:]
    mode_tag, batching_pow = u(f, 0), u(f, W)
    dims = [u(f, (2 + i) * W) for i in range(3)]
    actual_len = u(f, 5 * W)
    prefix_lens = [u(f, (8 + i) * W) for i in range(2)]
    pre_o = u(f, 10 * W); exe_o = u(f, 11 * W)
    n_prefix = u(f, pre_o); n_exe_prefix = u(f, exe_o)
    q = a[proof:]
    to, oo = u(q, 0), u(q, W)
    tlen, olen = u(q, to), u(q, oo)
    tr = q[to + W:to + W + tlen]
    # The node's first transcript reads: rate, log memory, then the log heights of the three tables
    # (execution, extension op, Poseidon); LeanVmGroupedLogUp.layout derives the sumcheck lengths from them.
    tdims = [int.from_bytes(tr[4 * i:4 * i + 4], "little") for i in range(5)]
    heights = [tdims[1] - 3, bytecode_log - 3] + tdims[2:]
    spark_n = u(q, u(q, 10 * W)); lift_n = u(q, u(q, 12 * W))

    # Openings: groups are the three initial commitments (base rows, fold = firstFold), then one per
    # later round, then the final round (extension rows). The leaf widths follow export.rs.
    groups = []
    first = rounds[0] if rounds else final
    h0 = (first["domainSize"] >> first["fold"]).bit_length() - 1
    for _ in range(3):
        groups.append({"height": h0, "width": 1 << first["fold"], "queries": first["queries"]})
    seq = rounds[1:] + [final]
    for r in seq:
        groups.append({"height": (r["domainSize"] >> r["fold"]).bit_length() - 1, "width": 5 << r["fold"], "queries": r["queries"]})
    # Merkle hashes for a multiproof of q uniformly random rows in a tree of height h: expected distinct
    # nodes per level ~ 2^l (1 - (1 - 2^-l)^q). Reported as an estimate (indices are transcript-derived).
    est = 0
    for g in groups:
        h, qq = g["height"], g["queries"]
        est += min(qq, 1 << h)  # leaf hashes
        for lvl in range(h):  # internal nodes at level lvl (lvl=0 just above leaves)
            n = 1 << (h - lvl - 1)
            est += n * (1 - (1 - 1 / n) ** qq)
    return {
        "bytes": len(data), "transcript_bytes": tlen, "openings_bytes": olen,
        "bytecode_log": bytecode_log, "ending_pc": ending_pc, "rate": rate,
        "node_log_memory": tdims[1], "node_table_logs": tdims[2:], "grouped_heights": heights,
        "grouped_sumcheck_rounds": max(heights),
        "whir_rounds": nr, "whir": cfg, "codec": codec,
        "schedule": [first["fold"]] + [r["fold"] for r in seq] if rounds else [final["fold"]],
        "rounds": [(r["variables"], r["fold"], r["domainSize"].bit_length() - 1, r["queries"], r["ood"], r["queryPow"], r["foldingPow"]) for r in rounds],
        "final": (final["variables"], final["fold"], final["domainSize"].bit_length() - 1, final["queries"], final["ood"], final["queryPow"], final["foldingPow"]),
        "tree_heights": [g["height"] for g in groups], "leaf_widths": [g["width"] for g in groups],
        "merkle_hashes_est": round(est),
        "program_dims": dims, "actual_data_len": actual_len, "mode_tag": mode_tag, "batching_pow": batching_pow,
        "prefix_lens": prefix_lens, "n_prefix": n_prefix, "n_exe_prefix": n_exe_prefix,
        "spark_point_len": spark_n, "lift_point_len": lift_n,
    }


def signature(d):
    """The verifier-visible parameter combination (everything but sizes that follow from it)."""
    return json.dumps([d["node_log_memory"], d["node_table_logs"], d["whir"], d["rounds"], d["final"], d["rate"], d["program_dims"], d["bytecode_log"],
                       d["spark_point_len"], d["lift_point_len"], d["prefix_lens"]], sort_keys=True)


if __name__ == "__main__":
    for path in sys.argv[1:]:
        d = describe(open(path, "rb").read()); d["path"] = path; d["signature"] = signature(d)
        print(json.dumps(d))
