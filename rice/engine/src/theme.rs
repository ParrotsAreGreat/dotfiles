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

fn default_channel_opacity() -> f32 {
    0.7
}

/// Roles a theme may leave out, and the role each one copies when it does.
/// label: borders, panel labels, bars, channel names. signal: mention badges, hot
/// temperatures. active and on_active: the current workspace and its text. hover: buttons
/// under the mouse. light and light2: the two colours of the wave on the RGB lights in the PC,
/// stronger than on a screen. Leave light2 out for one steady colour.
const OPTIONAL_ROLES: [(&str, &str); 7] = [
    ("label", "accent"),
    ("signal", "accent"),
    ("active", "accent"),
    ("on_active", "text"),
    ("hover", "error"),
    ("light", "accent"),
    ("light2", "light"),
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
    pub fetch: Fetch,
    pub icons: Icons,
    #[serde(default)]
    pub bar: Bar,
}

/// Waybar bits that change per theme: the logo in the top left and the
/// workspace names. Leave [bar] out to get a plain bar with numbers.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields, default)]
pub struct Bar {
    /// One symbol (plain Unicode, no emoji).
    pub logo: String,
    pub logo_color: String,
    /// Names for workspaces 1 to 10.
    pub workspaces: Vec<String>,
}

impl Default for Bar {
    fn default() -> Self {
        Bar {
            logo: "◆".into(),
            logo_color: "#ffffff".into(),
            workspaces: (1..=10).map(|n| n.to_string()).collect(),
        }
    }
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Icons {
    /// Icon theme folder name, as in /usr/share/icons (e.g. "Papirus-Dark").
    pub theme: String,
}

/// The fastfetch logo: text art with $1 colour slots, or a real picture.
#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct Fetch {
    /// File name inside themes/<id>/fetch/, or a full/~ path.
    pub logo: String,
    /// fastfetch logo type: "file" for text art, "kitty-direct" for a PNG in kitty.
    #[serde(rename = "type")]
    pub kind: String,
    /// Colour for $1 in text art, and for the title line.
    pub color: String,
    /// Logo size in terminal cells. Pictures need both; text art can leave them out.
    pub width: Option<u32>,
    pub height: Option<u32>,
}

/// Logo types we know fastfetch accepts with a file as the source.
pub const FETCH_TYPES: [&str; 6] = ["file", "file-raw", "kitty", "kitty-direct", "sixel", "chafa"];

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
    /// CRT touches (scanlines, switch glitch) on our own Quickshell widgets.
    #[serde(default)]
    pub crt: bool,
    /// Falling kana at the bottom of the system panel.
    #[serde(default)]
    pub kana_rain: bool,
    /// Neon glow on text in Vesktop, in pixels. 0 = none.
    #[serde(default)]
    pub glow: u32,
    /// How bright read Discord channels and DMs are, 0.0 to 1.0 of the label colour.
    #[serde(default = "default_channel_opacity")]
    pub channel_opacity: f32,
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
            if !ROLES.contains(&key.as_str()) && !OPTIONAL_ROLES.iter().any(|(r, _)| r == key) {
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
        if !(0.0..=1.0).contains(&self.style.channel_opacity) {
            problems.push("style.channel_opacity must be between 0.0 and 1.0".into());
        }
        if self.style.terminal_font_size <= 0.0 {
            problems.push("style.terminal_font_size must be above 0".into());
        }
        let f = &self.fetch;
        if !FETCH_TYPES.contains(&f.kind.as_str()) {
            problems.push(format!("fetch.type = \"{}\" is not one of {}", f.kind, FETCH_TYPES.join(", ")));
        }
        if !is_hex(&f.color) {
            problems.push(format!("fetch.color = \"{}\" is not #rrggbb", f.color));
        }
        if f.kind.starts_with("kitty") && (f.width.is_none() || f.height.is_none()) {
            problems.push("fetch.width and fetch.height are needed for a picture logo".into());
        }
        for (role, _) in OPTIONAL_ROLES {
            if let Some(v) = self.palette.get(role).filter(|v| !is_hex(v)) {
                problems.push(format!("palette.{role} = \"{v}\" is not #rrggbb"));
            }
        }
        if self.bar.workspaces.len() != 10 {
            problems.push(format!("bar.workspaces needs 10 names, has {}", self.bar.workspaces.len()));
        }
        if !is_hex(&self.bar.logo_color) {
            problems.push(format!("bar.logo_color = \"{}\" is not #rrggbb", self.bar.logo_color));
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
        for (role, fallback) in OPTIONAL_ROLES {
            if !self.palette.contains_key(role) {
                // From v, not self.palette: light2 can copy a light that was itself copied.
                let colour = v.get(&format!("palette.{fallback}")).cloned().unwrap_or_default();
                v.insert(format!("palette.{role}"), colour);
            }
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
        v.insert("icons.theme".into(), self.icons.theme.clone());
        let st = &self.style;
        v.insert("style.terminal_opacity".into(), st.terminal_opacity.to_string());
        v.insert("style.terminal_font_size".into(), st.terminal_font_size.to_string());
        v.insert("style.app_opacity".into(), st.app_opacity.to_string());
        // Same value as a two-digit hex alpha, for "#rrggbbAA" colours: 0.45 -> "73".
        v.insert("style.app_alpha".into(), format!("{:02x}", (st.app_opacity.clamp(0.0, 1.0) * 255.0).round() as u8));
        v.insert("style.blur".into(), st.blur.to_string());
        v.insert("style.rounding".into(), st.rounding.to_string());
        v.insert("style.crt".into(), st.crt.to_string());
        v.insert("style.kana_rain".into(), st.kana_rain.to_string());
        v.insert("style.glow".into(), st.glow.to_string());
        v.insert("style.channel_opacity".into(), st.channel_opacity.to_string());
        // fetch.logo is filled in by apply, which knows where the theme folder is.
        let f = &self.fetch;
        v.insert("fetch.type".into(), f.kind.clone());
        v.insert("fetch.color".into(), f.color.clone());
        // JSON null means "work it out yourself" to fastfetch.
        let cells = |n: Option<u32>| n.map_or("null".to_string(), |n| n.to_string());
        v.insert("fetch.width".into(), cells(f.width));
        v.insert("fetch.height".into(), cells(f.height));
        // Bar text goes into JSON strings, so escape it the JSON way.
        let json = |t: &str| serde_json::to_string(t).unwrap_or_else(|_| "\"\"".into());
        v.insert("bar.logo".into(), json(&self.bar.logo));
        v.insert("bar.logo_color".into(), self.bar.logo_color.clone());
        for (i, w) in self.bar.workspaces.iter().enumerate() {
            v.insert(format!("bar.ws{}", i + 1), json(w));
        }
        v
    }
}
