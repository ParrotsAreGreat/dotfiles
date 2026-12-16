//! `rice`: switch the whole desktop between themes.
//!
//!   rice list               themes you can switch to
//!   rice current            the active theme
//!   rice check <theme>      check a theme without changing anything
//!   rice apply <theme>      switch (add --dry-run to only show what would change)
//!   rice back               switch to the theme you had before
//!   rice wallpaper [file]   list this theme's wallpapers, or switch to one
//!
//! `list --json` and `wallpaper --json` print machine-readable output for the
//! Quickshell selectors, so they never have to parse theme files themselves.

mod apply;
mod render;
mod theme;
mod wallpaper;

use serde_json::json;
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

fn wallpaper_cmd(p: &apply::Paths, pick: Option<&String>) -> Result<(), String> {
    let id = read_state(p, "current").ok_or("no theme applied yet, run `rice apply <theme>` first")?;
    let theme = theme::load(&p.rice.join("themes").join(&id))?;
    match pick {
        Some(flag) if flag == "--json" => {
            let active = wallpaper::chosen(p, &id, &theme);
            let files: Vec<_> = wallpaper::list(p, &id)
                .into_iter()
                .map(|f| {
                    json!({
                        "name": f.file_name().unwrap_or_default().to_string_lossy(),
                        "path": f,
                        "active": f == active,
                    })
                })
                .collect();
            println!("{}", json!({ "theme": id, "wallpapers": files }));
            Ok(())
        }
        Some(name) => {
            let path = wallpaper::remember(p, &id, name)?;
            wallpaper::show(p, &path);
            Ok(())
        }
        None => {
            let active = wallpaper::chosen(p, &id, &theme);
            let files = wallpaper::list(p, &id);
            if files.is_empty() {
                println!("no wallpapers in themes/{id}/wallpapers/ yet");
            }
            for f in files {
                let mark = if f == active { "*" } else { " " };
                println!("{mark} {}", f.file_name().unwrap_or_default().to_string_lossy());
            }
            Ok(())
        }
    }
}

/// Everything a selector needs to draw a theme in its own style:
/// name, palette, fonts and the wallpaper it would show.
/// A broken theme is still listed (with its error) so the selector can grey it out.
fn list_json(p: &apply::Paths) -> Result<(), String> {
    let current = read_state(p, "current");
    let items: Vec<_> = themes(p)
        .into_iter()
        .map(|id| {
            let is_current = current.as_deref() == Some(&id);
            match theme::load(&p.rice.join("themes").join(&id)) {
                Ok(t) => json!({
                    "id": id,
                    "name": t.name,
                    "mode": t.mode,
                    "current": is_current,
                    "palette": t.palette,
                    "fonts": t.fonts,
                    "wallpaper": wallpaper::chosen(p, &id, &t),
                }),
                Err(e) => json!({ "id": id, "current": is_current, "error": e }),
            }
        })
        .collect();
    println!("{}", serde_json::Value::Array(items));
    Ok(())
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let p = paths();
    let result = match args.first().map(String::as_str) {
        Some("list") if args.get(1).is_some_and(|a| a == "--json") => list_json(&p),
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
        Some("wallpaper") => wallpaper_cmd(&p, args.get(1)),
        _ => {
            eprintln!("usage: rice list [--json] | current | check <theme> | apply <theme> [--dry-run] [--force] | back | wallpaper [file|--json]");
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
