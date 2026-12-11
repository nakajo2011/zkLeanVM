//! Holdout calldata for the gas-optimization harness (gas/holdout) from the recursive-step path:
//! two step programs (`rec_aggregation::StepProgram`, the rule of
//! leanvm/crates/rec_aggregation/tests/statement_node.rs, salted 1 and 2) whose last proofs state
//! the same thing, wrapped by `terminal::step_calldata` (one lift each + a statement node).
//! The first chain is a base step then a step over it; the second is one base step.
//! usage: cargo run --release --example holdout_step -- <profiles.json (direct must mask)> <statement seed> <out calldata.bin>
use backend::PrimeCharacteristicRing;
use lean_vm::F;
use rec_aggregation::{RecursiveChildShape, StepProgram};
use terminal::Profiles;

const RULE: &str = "
SALT = SALT_PLACEHOLDER


def step_statement(n_children, child_statements, max_children: Const, statement):
    hint_witness(\"stated\", statement)
    salt = Array(1)
    salt[0] = SALT
    return
";

fn run() {
    let args: Vec<String> = std::env::args().collect();
    let profiles: Profiles = serde_json::from_slice(&std::fs::read(&args[1]).unwrap()).unwrap();
    let seed: usize = args[2].parse().unwrap();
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
    let (first, second) = (program(1), program(2));
    let statement: [F; 8] = std::array::from_fn(|i| F::from_usize(seed * 1000 + i));
    let hints = [("stated", vec![statement.to_vec()])];
    let base = first.prove(&[], statement, &hints).unwrap();
    let last_first = first.prove(&[base], statement, &hints).unwrap();
    let last_second = second.prove(&[], statement, &hints).unwrap();
    println!("steps proved");
    let log = |line: &str| println!("{line}");
    let calldata = terminal::step_calldata([(&first, &last_first), (&second, &last_second)], &profiles, &log);
    std::fs::write(&args[3], &calldata).unwrap();
    println!("wrote {} bytes of calldata to {}", calldata.len(), args[3]);
}

fn main() {
    std::thread::Builder::new().stack_size(512 << 20).spawn(run).unwrap().join().unwrap();
}
