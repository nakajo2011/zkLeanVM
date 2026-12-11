//! Holdout calldata for the gas-optimization harness (gas/holdout): XMSS aggregation -> lift ->
//! terminal node, as `src/main.rs`, but with the signers' key seeds, the message and the slot as
//! arguments, and the calldata written to a file of its own (never into verifier/testdata).
//! usage: cargo run --release --example holdout_xmss -- <signatures> <profiles.json> <key seed offset> <message seed> <slot> <out calldata.bin>
use terminal::Profiles;
use xmss::{xmss_key_gen_from_seed, xmss_sign};

fn run() {
    let args: Vec<String> = std::env::args().collect();
    let count: usize = args[1].parse().unwrap();
    let profiles: Profiles = serde_json::from_slice(&std::fs::read(&args[2]).unwrap()).unwrap();
    let offset: u64 = args[3].parse().unwrap();
    let message_seed: u8 = args[4].parse().unwrap();
    let slot: u32 = args[5].parse().unwrap();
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
    let calldata = xmss_terminal::prove(signatures, message, slot, &profiles, &log);
    std::fs::write(&args[6], &calldata).unwrap();
    println!("wrote {} bytes of calldata to {}", calldata.len(), args[6]);
}

fn main() {
    std::thread::Builder::new().stack_size(512 << 20).spawn(run).unwrap().join().unwrap();
}
