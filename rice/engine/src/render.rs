//! A tiny template language: `{{palette.bg}}`, plus two filters:
//! `{{palette.bg|nohash}}` gives `050101`, `{{palette.bg|rgb}}` gives `5, 1, 1`,
//! `{{palette.bg|ansi}}` gives `38;2;5;1;1` (a true-colour terminal code).
//! An unknown name is an error, never an empty string.

use std::collections::BTreeMap;

pub fn render(template: &str, vars: &BTreeMap<String, String>) -> Result<String, String> {
    let mut out = String::with_capacity(template.len());
    let mut rest = template;
    let mut missing = Vec::new();
    while let Some(start) = rest.find("{{") {
        out.push_str(&rest[..start]);
        let after = &rest[start + 2..];
        let end = after.find("}}").ok_or("a {{ is never closed with }}")?;
        let expr = after[..end].trim();
        let (name, filter) = match expr.split_once('|') {
            Some((n, f)) => (n.trim(), Some(f.trim())),
            None => (expr, None),
        };
        match vars.get(name) {
            None => missing.push(name.to_string()),
            Some(value) => out.push_str(&apply_filter(value, filter)?),
        }
        rest = &after[end + 2..];
    }
    out.push_str(rest);
    if missing.is_empty() {
        Ok(out)
    } else {
        Err(format!("unknown names: {}", missing.join(", ")))
    }
}

fn apply_filter(value: &str, filter: Option<&str>) -> Result<String, String> {
    match filter {
        None => Ok(value.to_string()),
        Some("nohash") => Ok(value.trim_start_matches('#').to_string()),
        Some(f @ ("rgb" | "ansi")) => {
            let hex = value.trim_start_matches('#');
            let byte = |i: usize| hex.get(i..i + 2).and_then(|h| u8::from_str_radix(h, 16).ok());
            match (hex.len(), byte(0), byte(2), byte(4)) {
                (6, Some(r), Some(g), Some(b)) if f == "rgb" => Ok(format!("{r}, {g}, {b}")),
                (6, Some(r), Some(g), Some(b)) => Ok(format!("38;2;{r};{g};{b}")),
                _ => Err(format!("|{f} needs a #rrggbb colour, got \"{value}\"")),
            }
        }
        Some(other) => Err(format!("unknown filter |{other}")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn vars() -> BTreeMap<String, String> {
        BTreeMap::from([("palette.bg".to_string(), "#0a0b0c".to_string())])
    }

    #[test]
    fn plain_and_filters() {
        let v = vars();
        assert_eq!(render("x {{palette.bg}} y", &v).unwrap(), "x #0a0b0c y");
        assert_eq!(render("{{ palette.bg | nohash }}", &v).unwrap(), "0a0b0c");
        assert_eq!(render("{{palette.bg|rgb}}", &v).unwrap(), "10, 11, 12");
        assert_eq!(render("{{palette.bg|ansi}}", &v).unwrap(), "38;2;10;11;12");
    }

    #[test]
    fn unknown_name_is_an_error() {
        let err = render("{{palette.nope}} {{x}}", &vars()).unwrap_err();
        assert!(err.contains("palette.nope") && err.contains("x"));
    }

    #[test]
    fn unclosed_is_an_error() {
        assert!(render("{{palette.bg", &vars()).is_err());
    }
}
