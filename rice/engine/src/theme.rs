//! Loading and checking theme files (themes/<id>/theme.toml).

use serde::Deserialize;
use std::collections::BTreeMap;
use std::path::Path;

/// Palette roles every theme must define. Templates may only use these names,
/// so a new theme can never silently miss a colour that some app needs.
pub const ROLES: [&str; 12] = [
    "bg", "surface", "raised", "accent", "accent2", "highlight", "text", "muted", "info",
    "warn", "error", "ok",
];

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Theme {
    pub name: String,
    pub mode: String,
    pub palette: BTreeMap<String, String>,
    pub terminal: Terminal,
    pub fonts: BTreeMap<String, String>,
    pub cursor: Cursor,
    pub style: Style,
    pub wallpaper: Wallpaper,
}

/// Look-and-feel values that differ per theme but aren't colours.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Style {
    pub terminal_opacity: f32,
    pub terminal_font_size: f32,
    /// Background opacity for themed apps that support it (Zed so far), 0.0 to 1.0.
    pub app_opacity: f32,
    pub blur: bool,
    pub rounding: u32,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Wallpaper {
    /// File name inside themes/<id>/wallpapers/, or a full/~ path.
    pub default: String,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Terminal {
    pub foreground: String,
    pub background: String,
    pub cursor: String,
    pub selection_fg: String,
    pub selection_bg: String,
    pub url: String,
    pub ansi: Vec<String>,
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Cursor {
    pub theme: String,
    pub size: u32,
}

pub fn load(dir: &Path) -> Result<Theme, String> {
    let file = dir.join("theme.toml");
    let text = std::fs::read_to_string(&file)
        .map_err(|e| format!("can't read {}: {e}", file.display()))?;
    let theme: Theme =
        toml::from_str(&text).map_err(|e| format!("{} is not valid: {e}", file.display()))?;
    theme.check()?;
    Ok(theme)
}

fn is_hex(s: &str) -> bool {
    s.len() == 7 && s.starts_with('#') && s[1..].chars().all(|c| c.is_ascii_hexdigit())
}

impl Theme {
    /// Every problem in the file at once, so you can fix them in one go.
    fn check(&self) -> Result<(), String> {
        let mut problems = Vec::new();
        if self.mode != "dark" && self.mode != "light" {
            problems.push(format!("mode must be \"dark\" or \"light\", not \"{}\"", self.mode));
        }
        for role in ROLES {
            match self.palette.get(role) {
                None => problems.push(format!("palette.{role} is missing")),
                Some(v) if !is_hex(v) => problems.push(format!("palette.{role} = \"{v}\" is not #rrggbb")),
                _ => {}
            }
        }
        for key in self.palette.keys() {
            if !ROLES.contains(&key.as_str()) {
                problems.push(format!("palette.{key} is not a known role ({})", ROLES.join(", ")));
            }
        }
        let t = &self.terminal;
        for (k, v) in [
            ("foreground", &t.foreground),
            ("background", &t.background),
            ("cursor", &t.cursor),
            ("selection_fg", &t.selection_fg),
            ("selection_bg", &t.selection_bg),
            ("url", &t.url),
        ] {
            if !is_hex(v) {
                problems.push(format!("terminal.{k} = \"{v}\" is not #rrggbb"));
            }
        }
        if t.ansi.len() != 16 {
            problems.push(format!("terminal.ansi needs 16 colours, has {}", t.ansi.len()));
        }
        for (i, v) in t.ansi.iter().enumerate() {
            if !is_hex(v) {
                problems.push(format!("terminal.ansi[{i}] = \"{v}\" is not #rrggbb"));
            }
        }
        if !(0.0..=1.0).contains(&self.style.terminal_opacity) {
            problems.push("style.terminal_opacity must be between 0.0 and 1.0".into());
        }
        if !(0.0..=1.0).contains(&self.style.app_opacity) {
            problems.push("style.app_opacity must be between 0.0 and 1.0".into());
        }
        if self.style.terminal_font_size <= 0.0 {
            problems.push("style.terminal_font_size must be above 0".into());
        }
        if problems.is_empty() { Ok(()) } else { Err(problems.join("\n  ")) }
    }

    /// Flatten into the names templates use: palette.bg, ansi.3, fonts.mono, ...
    pub fn vars(&self, id: &str) -> BTreeMap<String, String> {
        let mut v = BTreeMap::new();
        v.insert("id".into(), id.into());
        v.insert("name".into(), self.name.clone());
        v.insert("mode".into(), self.mode.clone());
        for (k, c) in &self.palette {
            v.insert(format!("palette.{k}"), c.clone());
        }
        let t = &self.terminal;
        for (k, c) in [
            ("foreground", &t.foreground),
            ("background", &t.background),
            ("cursor", &t.cursor),
            ("selection_fg", &t.selection_fg),
            ("selection_bg", &t.selection_bg),
            ("url", &t.url),
        ] {
            v.insert(format!("terminal.{k}"), c.clone());
        }
        for (i, c) in t.ansi.iter().enumerate() {
            v.insert(format!("ansi.{i}"), c.clone());
        }
        for (k, f) in &self.fonts {
            v.insert(format!("fonts.{k}"), f.clone());
        }
        v.insert("cursor.theme".into(), self.cursor.theme.clone());
        v.insert("cursor.size".into(), self.cursor.size.to_string());
        let st = &self.style;
        v.insert("style.terminal_opacity".into(), st.terminal_opacity.to_string());
        v.insert("style.terminal_font_size".into(), st.terminal_font_size.to_string());
        v.insert("style.app_opacity".into(), st.app_opacity.to_string());
        // Same value as a two-digit hex alpha, for "#rrggbbAA" colours: 0.45 -> "73".
        v.insert("style.app_alpha".into(), format!("{:02x}", (st.app_opacity.clamp(0.0, 1.0) * 255.0).round() as u8));
        v.insert("style.blur".into(), st.blur.to_string());
        v.insert("style.rounding".into(), st.rounding.to_string());
        v
    }
}
