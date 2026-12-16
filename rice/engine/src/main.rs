//! `rice`: switch the whole desktop between themes.
//!
//!   rice list               themes you can switch to
//!   rice current            the active theme
//!   rice check <theme>      check a theme without changing anything
//!   rice apply <theme>      switch (add --dry-run to only show what would change)
//!   rice back               switch to the theme you had before

mod apply;
mod render;
mod theme;

use std::path::PathBuf;
use std::process::ExitCode;

fn paths() -> apply::Paths {
    let home = PathBuf::from(std::env::var("HOME").unwrap_or_default());
    let rice = std::env::var_os("RICE_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|| home.join("dotfiles/rice"));
    let state = std::env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| home.join(".local/state"))
        .join("rice");
    apply::Paths { rice, state }
}

fn themes(p: &apply::Paths) -> Vec<String> {
    let mut ids: Vec<String> = std::fs::read_dir(p.rice.join("themes"))
        .into_iter()
        .flatten()
        .flatten()
        .filter(|e| e.path().join("theme.toml").is_file())
        .filter_map(|e| e.file_name().into_string().ok())
        .collect();
    ids.sort();
    ids
}

fn read_state(p: &apply::Paths, file: &str) -> Option<String> {
    std::fs::read_to_string(p.state.join(file)).ok().map(|s| s.trim().to_string())
}

fn switch(p: &apply::Paths, id: &str, flags: &[String]) -> Result<(), String> {
    let opts = apply::Options {
        dry_run: flags.iter().any(|f| f == "--dry-run"),
        force: flags.iter().any(|f| f == "--force"),
    };
    println!("{} {id}", if opts.dry_run { "dry run:" } else { "applying" });
    apply::apply(p, id, &opts)?;
    if !opts.dry_run {
        println!("now using {id}");
    }
    Ok(())
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let p = paths();
    let result = match args.first().map(String::as_str) {
        Some("list") => {
            let current = read_state(&p, "current");
            for id in themes(&p) {
                let mark = if current.as_deref() == Some(&id) { "*" } else { " " };
                println!("{mark} {id}");
            }
            Ok(())
        }
        Some("current") => {
            println!("{}", read_state(&p, "current").unwrap_or_else(|| "none yet".into()));
            Ok(())
        }
        Some("check") if args.len() == 2 => switch(&p, &args[1], &["--dry-run".into()]),
        Some("apply") if args.len() >= 2 => switch(&p, &args[1], &args[2..]),
        Some("back") => match read_state(&p, "previous") {
            Some(prev) => switch(&p, &prev, &args[1..]),
            None => Err("no previous theme yet".into()),
        },
        _ => {
            eprintln!("usage: rice list | current | check <theme> | apply <theme> [--dry-run] [--force] | back");
            return ExitCode::from(2);
        }
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("error: {e}");
            ExitCode::FAILURE
        }
    }
}
