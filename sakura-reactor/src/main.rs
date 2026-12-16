use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::thread::sleep;
use std::time::Duration;

/// Find the /sys/class/hwmon/hwmonN folder whose `name` file says e.g. "k10temp".
/// The N can change between boots, the name never does.
fn find_hwmon(name: &str) -> Option<PathBuf> {
    let entries = fs::read_dir("/sys/class/hwmon").ok()?;
    for entry in entries.flatten() {
        let path = entry.path();
        let found = fs::read_to_string(path.join("name")).unwrap_or_default();
        if found.trim() == name {
            return Some(path);
        }
    }
    None
}

/// Read a millidegree file like temp1_input and turn it into °C.
fn read_celsius(dir: &Path, file: &str) -> Option<f64> {
    let raw = fs::read_to_string(dir.join(file)).ok()?;
    let milli: f64 = raw.trim().parse().ok()?;
    Some(milli / 1000.0)
}

fn gpu_temp() -> Option<f64> {
    let out = Command::new("nvidia-smi")
        .args(["--query-gpu=temperature.gpu", "--format=csv,noheader,nounits"])
        .output()
        .ok()?;
    String::from_utf8(out.stdout).ok()?.trim().parse().ok()
}

fn main() {
    let cpu_dir = find_hwmon("k10temp");
    loop {
        // -1.0 means "no reading" instead of crashing the whole widget.
        let cpu = cpu_dir
            .as_deref()
            .and_then(|dir| read_celsius(dir, "temp1_input"))
            .unwrap_or(-1.0);
        let gpu = gpu_temp().unwrap_or(-1.0);
        println!("{{\"cpu\":{cpu:.1},\"gpu\":{gpu:.1}}}");
        sleep(Duration::from_secs(1));
    }
}
