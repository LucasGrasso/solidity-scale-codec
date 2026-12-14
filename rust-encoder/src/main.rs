mod limits;
mod random;
mod types;

/// Without arguments, prints the hand-picked samples (`output.txt`).
/// `random [seed]` prints the fixtures for the differential tests as JSON.
/// `limits` prints the decoding limits for the Solidity code generator as JSON.
fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    match args.as_slice() {
        [] => types::print_samples(),
        ["limits"] => limits::print(),
        ["random"] => print!("{}", random::fixtures(random::DEFAULT_SEED)),
        ["random", seed] => {
            let seed = seed.parse().expect("seed must be an unsigned integer");
            print!("{}", random::fixtures(seed));
        }
        _ => {
            eprintln!("usage: encoder [random [seed] | limits]");
            std::process::exit(2);
        }
    }
}
