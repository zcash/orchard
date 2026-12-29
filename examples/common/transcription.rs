//! What the examples that transcribe a circuit to Lean share: the arguments, the
//! check against the committed files, and the errors.

use std::{
    env, error, fmt, fs, io,
    path::{Path, PathBuf},
    process::ExitCode,
};

use halo2_proofs::{
    dev::lean::{RenderError, Transcription},
    plonk,
};
use pasta_curves::pallas;

/// The directory the transcriptions are written to, relative to the crate root.
const OUTPUT_DIRECTORY: &str = "lean/Orchard/Circuit";

/// The Lean module that holds the transcriptions, and the prefix of their namespaces.
pub const LEAN_MODULE: &str = "Orchard.Circuit";

/// Why the transcriptions could not be generated or checked.
#[derive(Debug)]
pub enum Error {
    /// The arguments were not `[--check] [directory]`.
    Usage {
        example: &'static str,
        argument: String,
    },
    /// A circuit failed to synthesize.
    Synthesis {
        circuit: &'static str,
        source: plonk::Error,
    },
    /// A circuit cannot be transcribed, or its transcription cannot be rendered.
    Render {
        circuit: &'static str,
        source: Box<dyn error::Error>,
    },
    /// A file could not be read or written.
    Io { path: PathBuf, source: io::Error },
    /// `--check` found files that differ from what the circuits render to.
    Stale(Vec<PathBuf>),
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Error::Usage { example, argument } => write!(
                f,
                "unexpected argument `{argument}`; usage: {example} [--check] [directory]"
            ),
            Error::Synthesis { circuit, source } => {
                write!(f, "the {circuit} circuit failed to synthesize: {source}")
            }
            Error::Render { circuit, source } => {
                write!(f, "the {circuit} circuit cannot be transcribed: {source}")
            }
            Error::Io { path, source } => write!(f, "{}: {source}", path.display()),
            Error::Stale(paths) => {
                writeln!(f, "these files are not what the circuits render to:")?;
                for path in paths {
                    writeln!(f, "  {}", path.display())?;
                }
                write!(
                    f,
                    "regenerate them by running this example without `--check`"
                )
            }
        }
    }
}

/// Renders the transcription of the circuit `name` as the Lean module
/// `Orchard.Circuit.<name>`, whose `Prop` for the whole circuit is `definition`.
/// Returns the path of the file under `Orchard/Circuit`, with a directory for each
/// dot of `name`, and its contents, which start with `header`.
pub fn module(
    name: &'static str,
    definition: &str,
    header: &str,
    transcription: Result<Transcription<pallas::Base>, plonk::Error>,
) -> Result<(String, String), Error> {
    let module = transcription
        .map_err(|source| Error::Synthesis {
            circuit: name,
            source,
        })?
        .to_lean(&format!("{LEAN_MODULE}.{name}"), definition)
        .map_err(|source: RenderError| Error::Render {
            circuit: name,
            source: source.into(),
        })?;
    Ok((
        format!("{}.lean", name.replace('.', "/")),
        format!("{header}{module}"),
    ))
}

/// Writes the files that `render` gives, as their names and contents, or with
/// `--check` compares them with the committed ones.
fn write_or_check(
    example: &'static str,
    render: impl FnOnce() -> Result<Vec<(String, String)>, Error>,
) -> Result<(), Error> {
    let mut check = false;
    let mut directory = Path::new(env!("CARGO_MANIFEST_DIR")).join(OUTPUT_DIRECTORY);
    let mut arguments = env::args().skip(1).peekable();
    while let Some(argument) = arguments.next() {
        match argument.as_str() {
            "--check" => check = true,
            path if !path.starts_with('-') && arguments.peek().is_none() => {
                directory = PathBuf::from(path)
            }
            _ => return Err(Error::Usage { example, argument }),
        }
    }

    let io_error = |path: &Path| {
        let path = path.to_owned();
        move |source| Error::Io { path, source }
    };
    let files = render()?;
    if check {
        let mut stale = vec![];
        for (name, contents) in &files {
            let path = directory.join(name);
            match fs::read_to_string(&path) {
                Ok(committed) if committed == *contents => (),
                Ok(_) => stale.push(path),
                Err(source) if source.kind() == io::ErrorKind::NotFound => stale.push(path),
                Err(source) => return Err(io_error(&path)(source)),
            }
        }
        if stale.is_empty() {
            Ok(())
        } else {
            Err(Error::Stale(stale))
        }
    } else {
        for (name, contents) in &files {
            let path = directory.join(name);
            let parent = path.parent().unwrap_or(&directory);
            fs::create_dir_all(parent).map_err(io_error(parent))?;
            fs::write(&path, contents).map_err(io_error(&path))?;
            println!("wrote {}", path.display());
        }
        Ok(())
    }
}

/// Runs the example named `example`: see [`write_or_check`].
pub fn run(
    example: &'static str,
    render: impl FnOnce() -> Result<Vec<(String, String)>, Error>,
) -> ExitCode {
    match write_or_check(example, render) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("error: {error}");
            ExitCode::FAILURE
        }
    }
}
