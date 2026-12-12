//! Random valid calldata for gas/randproofs (never writes into verifier/testdata).
//!
//! usage:
//!   randproof explore <n_vars>
//!       the node WHIR profiles of a grid (security 80..120, grinding 0/16/20/24/28, every fold
//!       schedule and rate, a few final thresholds) that the prover accepts for a terminal node of `n_vars` stacked
//!       variables, one JSON line each, with the parameters the Solidity verifier then sees
//!   randproof xmss <signatures> <profiles.json> <key seed offset> <message seed> <slot> <out>
//!       as holdout_xmss (key seed of signer i = offset + i, message[i] = 31 i + message seed)
//!   randproof step <profiles.json> <statement seed> <salt a> <salt b> <chain a> <chain b> <out>
//!       as holdout_step, with two step programs salted `salt a` != `salt b`, chains of `chain a`
//!       and `chain b` steps (a base step, then each step over the previous one)
//! The proving commands end with one line `RANDPROOF {"seconds":..,"peak_rss_gib":..,"bytes":..}`.
use backend::{PrimeCharacteristicRing, RawProof, WhirConfig};
use lean_prover::WhirExecutionProfile;
use lean_prover::verify_execution::verify_execution_with_profile;
use lean_vm::{Bytecode, EF, F};
use rec_aggregation::*;
use terminal::{Profiles, report};
use xmss::{xmss_key_gen_from_seed, xmss_sign};
use xmss_aggregation::get_aggregation_bytecode;

// The calldata encoder of the terminal crate (a private module there), compiled in here as is.
#[allow(dead_code)]
#[path = "../../terminal/src/export.rs"]
mod export;

const RULE: &str = "
SALT = SALT_PLACEHOLDER


def step_statement(n_children, child_statements, max_children: Const, statement):
    hint_witness(\"stated\", statement)
    salt = Array(1)
    salt[0] = SALT
    return
";

fn explore(n_vars: usize) {
    for security_bits in [80, 90, 100, 110, 120] {
        for grinding_bits in [0, 16, 20, 24, 28] {
            for first_folding_factor in 3..=9 {
                for subsequent_folding_factor in 3..=9 {
                    for rs_domain_initial_reduction_factor in 1..=first_folding_factor {
                        for max_num_variables_to_send_coeffs in subsequent_folding_factor - 1..=10 {
                            for log_inv_rate in 1..=6 {
                                let profile = WhirExecutionProfile {
                                    security_bits,
                                    grinding_bits,
                                    first_folding_factor,
                                    subsequent_folding_factor,
                                    rs_domain_initial_reduction_factor,
                                    max_num_variables_to_send_coeffs,
                                    log_inv_rate,
                                    zk_whir: false,
                                    zk_piop: false,
                                };
                                let sub = subsequent_folding_factor;
                                if ![sub - 1, sub + 1, 6, 10].contains(&max_num_variables_to_send_coeffs)
                                    || profile.validate_for_n_vars(n_vars).is_err()
                                {
                                    continue;
                                }
                                let c = WhirConfig::<EF>::new(&profile.whir_config(), n_vars);
                                let round = |r: &backend::RoundConfig<EF>| {
                                    [r.num_variables, r.folding_factor, r.domain_size.ilog2() as usize, r.num_queries, r.ood_samples, r.query_pow_bits, r.folding_pow_bits]
                                };
                                let rounds: Vec<_> = c.round_parameters.iter().map(round).collect();
                                let fin = round(&c.final_round_config());
                                println!(
                                    "{}",
                                    serde_json::json!({
                                        "node": {
                                            "security_bits": security_bits, "grinding_bits": grinding_bits,
                                            "first_folding_factor": first_folding_factor,
                                            "subsequent_folding_factor": subsequent_folding_factor,
                                            "rs_domain_initial_reduction_factor": rs_domain_initial_reduction_factor,
                                            "max_num_variables_to_send_coeffs": max_num_variables_to_send_coeffs,
                                            "log_inv_rate": log_inv_rate,
                                        },
                                        "commitment_ood": c.commitment_ood_samples,
                                        "first_pow": c.starting_folding_pow_bits,
                                        "final_rounds": c.final_sumcheck_rounds,
                                        "rounds": rounds,
                                        "final": fin,
                                    })
                                );
                            }
                        }
                    }
                }
            }
        }
    }
}

fn load(path: &str) -> Profiles {
    serde_json::from_slice(&std::fs::read(path).unwrap()).unwrap()
}

fn xmss(args: &[String]) -> Vec<u8> {
    let count: usize = args[0].parse().unwrap();
    let profiles = load(&args[1]);
    let offset: u64 = args[2].parse().unwrap();
    let message_seed: u8 = args[3].parse().unwrap();
    let slot: u32 = args[4].parse().unwrap();
    lean_multisig::setup_prover_without_arena();
    let message: [u8; 32] = std::array::from_fn(|i| (i as u8).wrapping_mul(31).wrapping_add(message_seed));
    let signatures = (0..count as u64)
        .map(|i| {
            let mut seed = [0; 32];
            seed[..8].copy_from_slice(&(offset + i).to_le_bytes());
            let (public, secret) = xmss_key_gen_from_seed(seed, slot as u64, 1).unwrap();
            (public, xmss_sign(&secret, slot, &message).unwrap())
        })
        .collect();
    let log = |line: &str| println!("{line}");
    // xmss_terminal::prove, with the node of `node` below
    let aggregate = xmss_terminal::aggregate(signatures, message, slot, &profiles, &log);
    let Profiles { direct, lift, verifier_options: options, .. } = &profiles;
    let child = get_aggregation_bytecode();
    let input = aggregate.info.public_input();
    let (_, raw) = verify_execution_with_profile(child, &input, aggregate.proof.proof.clone(), direct).unwrap();
    let shape = RecursiveChildShape::from_verified_raw_proof(&raw).unwrap();
    let lift_code = compile_lifted_execution_bytecode_for_fixed_shape_with_options(child, direct, options, &shape);
    let lifted = lift_execution_proof_with_profiles(child, &lift_code, &input, &aggregate.proof, direct, lift, false).unwrap();
    let verified = verify_lifted_execution_proof_with_profiles(child, &lift_code, &lifted, direct, lift).unwrap();
    report("lift", &lift_code, &lifted.proof, &verified.raw_proof, 0.0, lift, &log);
    node(None, child, &lift_code, [&lifted, &lifted], &verified.raw_proof, &profiles, &log)
}

/// terminal::node, except that the fixed-program polynomial takes the node's own dimension when
/// the node's stacked polynomial outgrows the minimal one (the `ponytail` there): the dimensions
/// from the minimal one up are tried in turn, and the first that proves is kept.
fn node(
    halves: Option<[&Bytecode; 2]>,
    child: &Bytecode,
    lift_code: &Bytecode,
    lifted: [&LiftedExecutionProof; 2],
    lift_raw: &RawProof<F>,
    profiles: &Profiles,
    log: &dyn Fn(&str),
) -> Vec<u8> {
    let Profiles { direct, lift, node, verifier_options: options, .. } = profiles;
    let lift_shape = RecursiveChildShape::from_verified_raw_proof(lift_raw).unwrap();
    let node_code = match halves {
        Some(halves) => compile_terminal_statement_node_bytecode_for_fixed_shape_with_options(
            halves, direct, lift_code, lift, options, &lift_shape,
        ),
        None => compile_terminal_binary_node_bytecode_for_fixed_shape_with_options(child, lift_code, lift, options, &lift_shape),
    };
    let minimal = terminal_c1_fixed_programs(child, lift_code, &node_code, node).unwrap().num_variables;
    for dimension in minimal..=minimal + 5 {
        let fixed = match terminal_c1_fixed_programs_for_dimension(child, lift_code, &node_code, node, dimension) {
            Ok(fixed) => fixed,
            Err(_) => continue,
        };
        let secondary = fixed.preprocess_keccak240();
        let preprocessing = fixed.verifier_preprocessing_with_root(secondary.root);
        let t = std::time::Instant::now();
        let root = match halves {
            Some(halves) => prove_terminal_statement_node_grouped_logup_with_preprocessing(
                halves, child, lift_code, &node_code, lifted, direct, lift, node, fixed, secondary, false,
            ),
            None => prove_terminal_binary_node_grouped_logup_with_preprocessing(
                child, lift_code, &node_code, lifted, direct, lift, node, fixed, secondary, false,
            ),
        };
        let root = match root {
            Ok(root) => root,
            Err(e) => {
                log(&format!("node at dimension {dimension}: {e:?}"));
                continue;
            }
        };
        let verified = verify_terminal_binary_node_grouped_logup_with_preprocessing(
            child, lift_code, &node_code, &root, lift, node, &preprocessing,
        )
        .unwrap();
        let variables =
            report("terminal node", &node_code, &root.proof, &verified.raw_proof, t.elapsed().as_secs_f64(), node, log);
        assert_eq!(variables, dimension, "node stack");
        log(&format!("native verification passed at every layer (fixed-program dimension {dimension}, minimal {minimal})"));
        let config = WhirConfig::<EF>::new(&node.whir_config(), variables);
        return export::calldata([child, lift_code, &node_code], node, &preprocessing, &root, &verified, &config);
    }
    panic!("no fixed-program dimension proves");
}

fn step(args: &[String]) -> Vec<u8> {
    let profiles = load(&args[0]);
    let seed: usize = args[1].parse().unwrap();
    let salts: [usize; 2] = [args[2].parse().unwrap(), args[3].parse().unwrap()];
    let lengths: [usize; 2] = [args[4].parse().unwrap(), args[5].parse().unwrap()];
    assert!(salts[0] != salts[1] && lengths.iter().all(|&n| n >= 1));
    lean_multisig::setup_prover_without_arena();
    let shape = RecursiveChildShape { log_memory: 20, table_log_heights: [19, 18, 15] };
    let program = |salt: usize| {
        StepProgram::compile(
            profiles.direct,
            profiles.verifier_options,
            shape.clone(),
            2,
            "rule",
            Some(RULE),
            &[("SALT_PLACEHOLDER", salt)],
        )
    };
    let programs = salts.map(program);
    assert!(programs[0].shares_lift_with(&programs[1]));
    let statement: [F; 8] = std::array::from_fn(|i| F::from_usize(seed * 1000 + i));
    let hints = [("stated", vec![statement.to_vec()])];
    let lasts: Vec<_> = (0..2)
        .map(|c| {
            let mut last = programs[c].prove(&[], statement, &hints).unwrap();
            for _ in 1..lengths[c] {
                last = programs[c].prove(&[last], statement, &hints).unwrap();
            }
            last
        })
        .collect();
    println!("steps proved");
    let log = |line: &str| println!("{line}");
    // terminal::step_calldata, with the node of `node`
    let lift_code = programs[0].compile_lift(profiles.verifier_options);
    let lifts: Vec<_> = (0..2)
        .map(|c| {
            let lifted = programs[c].lift(&lift_code, &lasts[c], &profiles.lift).unwrap();
            let verified = verify_lifted_execution_proof_with_profiles(
                &programs[c].bytecode, &lift_code, &lifted, &profiles.direct, &profiles.lift,
            )
            .unwrap();
            report("lift", &lift_code, &lifted.proof, &verified.raw_proof, 0.0, &profiles.lift, &log);
            (lifted, verified.raw_proof)
        })
        .collect();
    let halves = [&programs[0].bytecode, &programs[1].bytecode];
    let pair = pair_bytecode(halves);
    node(Some(halves), &pair, &lift_code, [&lifts[0].0, &lifts[1].0], &lifts[0].1, &profiles, &log)
}

fn run() {
    let args: Vec<String> = std::env::args().collect();
    let t = std::time::Instant::now();
    let (calldata, out) = match args[1].as_str() {
        "explore" => return explore(args[2].parse().unwrap()),
        "xmss" => (xmss(&args[2..]), &args[7]),
        "step" => (step(&args[2..]), &args[8]),
        other => panic!("unknown command {other}"),
    };
    std::fs::write(out, &calldata).unwrap();
    println!(
        "RANDPROOF {}",
        serde_json::json!({
            "seconds": (t.elapsed().as_secs_f64() * 10.0).round() / 10.0,
            "peak_rss_gib": (system_info::peak_rss_bytes() as f64 / (1u64 << 30) as f64 * 100.0).round() / 100.0,
            "bytes": calldata.len(),
        })
    );
}

fn main() {
    std::thread::Builder::new().stack_size(512 << 20).spawn(run).unwrap().join().unwrap();
}
