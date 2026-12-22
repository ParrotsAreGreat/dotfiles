//! Per-theme wallpapers. Each theme remembers the last one you picked;
//! the theme's `wallpaper.default` is only used the first time.

use std::path::{Path, PathBuf};
use std::process::Command;

use crate::apply::{Paths, expand, on_path};
use crate::theme::Theme;

fn folder(p: &Paths, id: &str) -> PathBuf {
    p.rice.join("themes").join(id).join("wallpapers")
}

/// A bare file name means "in this theme's wallpapers folder".
fn locate(p: &Paths, id: &str, name: &str) -> PathBuf {
    if name.contains('/') { expand(name) } else { folder(p, id).join(name) }
}

fn memory(p: &Paths, id: &str) -> PathBuf {
    p.state.join(id).join("wallpaper")
}

/// The wallpaper this theme should show: the remembered one if it still exists, else the default.
pub fn chosen(p: &Paths, id: &str, theme: &Theme) -> PathBuf {
    if let Ok(name) = std::fs::read_to_string(memory(p, id)) {
        let path = locate(p, id, name.trim());
        if path.is_file() {
            return path;
        }
    }
    locate(p, id, &theme.wallpaper.default)
}

/// Every image in the theme's folder, sorted by name.
pub fn list(p: &Paths, id: &str) -> Vec<PathBuf> {
    let mut files: Vec<PathBuf> = std::fs::read_dir(folder(p, id))
        .into_iter()
        .flatten()
        .flatten()
        .map(|e| e.path())
        .filter(|f| {
            let ext = f.extension().and_then(|e| e.to_str()).unwrap_or("").to_lowercase();
            matches!(ext.as_str(), "jpg" | "jpeg" | "png" | "webp" | "gif")
        })
        .collect();
    files.sort();
    files
}

/// Remember `name` for this theme. Doesn't change the screen.
pub fn remember(p: &Paths, id: &str, name: &str) -> Result<PathBuf, String> {
    let path = locate(p, id, name);
    if !path.is_file() {
        return Err(format!("{} doesn't exist", path.display()));
    }
    let mem = memory(p, id);
    std::fs::create_dir_all(mem.parent().unwrap()).map_err(|e| e.to_string())?;
    std::fs::write(&mem, name).map_err(|e| e.to_string())?;
    Ok(path)
}

/// Put `path` on screen and point ~/.local/state/rice/wallpaper at it,
/// which is what Hyprland shows at login. Problems are warnings only:
/// a missing wallpaper should never block a theme switch.
pub fn show(p: &Paths, path: &Path) {
    if !path.is_file() {
        println!("  warning: wallpaper {} doesn't exist, keeping the current one", path.display());
        return;
    }
    let link = p.state.join("wallpaper");
    let _ = std::fs::remove_file(&link);
    if let Err(e) = std::os::unix::fs::symlink(path, &link) {
        println!("  warning: couldn't update {}: {e}", link.display());
    }
    copy_to_greeter(path);
    if !on_path("awww") {
        println!("  skip  wallpaper awww isn't installed");
        return;
    }
    let ok = Command::new("awww")
        .arg("img")
        .arg(path)
        .args(["--transition-type", "fade", "--transition-duration", "1"])
        .status()
        .is_ok_and(|s| s.success());
    if ok {
        println!("  ok    wallpaper {}", path.file_name().unwrap_or_default().to_string_lossy());
    } else {
        println!("  warning: awww couldn't show {} (is awww-daemon running?)", path.display());
    }
}

/// The login screen runs as the `greeter` user, who can't read ~/, so it gets
/// its own copy of the wallpaper in /var/lib/rice-greeter (made by
/// greeter/install.sh). No folder means no greeter yet: do nothing.
fn copy_to_greeter(path: &Path) {
    let dir = std::env::var_os("RICE_GREETER_DIR")
        .map(std::path::PathBuf::from)
        .unwrap_or_else(|| "/var/lib/rice-greeter".into());
    if !dir.is_dir() {
        return;
    }
    let tmp = dir.join(".wallpaper.tmp");
    let done = std::fs::copy(path, &tmp).and_then(|_| std::fs::rename(&tmp, dir.join("wallpaper")));
    match done {
        Ok(()) => println!("  ok    greeter wallpaper"),
        Err(e) => {
            let _ = std::fs::remove_file(&tmp);
            println!("  warning: couldn't copy the wallpaper to {}: {e}", dir.display());
        }
    }
}
