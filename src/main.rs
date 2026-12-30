use std::io::{ErrorKind, Write};
use std::process::ExitCode;

fn main() -> ExitCode {
    // `std::env::args` panics on an argument that is not Unicode, and a person can type one.
    let mut arguments: Vec<String> = Vec::new();
    for argument in std::env::args_os().skip(1) {
        match argument.into_string() {
            Ok(argument) => arguments.push(argument),
            Err(argument) => {
                eprintln!(
                    "error: invalid_arguments\nmessage: not valid Unicode: {}\n",
                    argument.display()
                );
                return ExitCode::FAILURE;
            }
        }
    }

    match invoicegen_rs::run_cli(arguments) {
        Ok(output) => print_output(&output),
        Err(error) => {
            eprintln!("{error}");
            ExitCode::FAILURE
        }
    }
}

fn print_output(output: &str) -> ExitCode {
    let mut stdout = std::io::stdout().lock();
    let result = stdout.write_all(output.as_bytes()).and_then(|()| stdout.flush());
    match result {
        Ok(()) => ExitCode::SUCCESS,
        // The reader has seen enough, as in `invoicegen-rs invoice list | head -1`. By now the
        // command has done its work, so this is no failure.
        Err(error) if error.kind() == ErrorKind::BrokenPipe => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("error: io_error\nmessage: failed to write the output: {error}\n");
            ExitCode::FAILURE
        }
    }
}
