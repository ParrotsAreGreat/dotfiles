//! sakura-reactor: prints one JSON line of system stats every second.
//! eww and the Quickshell system monitor read these lines; this program does
//! all the measuring, the widgets only draw.
//!
//! Every reading is optional. Something that can't be read (no NVIDIA card,
//! no fan sensor) becomes `null` in the JSON instead of crashing the panel.
//! `cpu` and `gpu` stay as plain numbers with -1.0 for "no reading", because
//! the old eww panel expects that.

use serde::Serialize;
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;
use std::thread::sleep;
use std::time::{Duration, Instant};

/// One line of output. serde turns this struct into JSON for us, so the field
/// names here are exactly the names the widgets use.
#[derive(Serialize)]
struct Report {
    /// CPU temperature in °C (-1.0 = no reading).
    cpu: f64,
    /// GPU temperature in °C (-1.0 = no reading).
    gpu: f64,
    /// Whole-CPU load in percent, averaged over the last second.
    cpu_load: Option<f64>,
    ram: Option<Usage>,
    swap: Option<Usage>,
    /// The root filesystem `/`.
    disk: Option<Usage>,
    gpu_stats: Option<GpuStats>,
    /// Bytes per second over all network interfaces except loopback.
    net_down: Option<f64>,
    net_up: Option<f64>,
    fans: Vec<Fan>,
    /// The 3 processes using the most CPU right now.
    top: Vec<Proc>,
}

/// Used and total, in bytes, plus the percentage for convenience.
#[derive(Serialize, Debug, PartialEq)]
struct Usage {
    used: u64,
    total: u64,
    percent: f64,
}

impl Usage {
    fn new(used: u64, total: u64) -> Option<Usage> {
        if total == 0 {
            return None;
        }
        Some(Usage {
            used,
            total,
            percent: used as f64 * 100.0 / total as f64,
        })
    }
}

#[derive(Serialize, Debug, PartialEq)]
struct GpuStats {
    load: f64,
    vram: Usage,
    /// Fan speed in percent (NVIDIA reports percent, not RPM).
    fan: Option<f64>,
}

#[derive(Serialize)]
struct Fan {
    label: String,
    rpm: u32,
}

#[derive(Serialize)]
struct Proc {
    name: String,
    /// Percent of one core, like `top` shows it, so it can go above 100.
    cpu: f64,
}

// ---------------------------------------------------------------- sensors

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

/// Every fanN_input in a hwmon folder that is spinning, with its label if the
/// driver gives one (fanN_label), otherwise "fanN".
fn read_fans(dir: &Path) -> Vec<Fan> {
    let mut fans = Vec::new();
    for n in 1..=10 {
        let Ok(raw) = fs::read_to_string(dir.join(format!("fan{n}_input"))) else {
            continue;
        };
        let rpm: u32 = raw.trim().parse().unwrap_or(0);
        if rpm == 0 {
            continue; // empty header on the board
        }
        let label = fs::read_to_string(dir.join(format!("fan{n}_label")))
            .map(|l| l.trim().to_string())
            .unwrap_or_else(|_| format!("fan{n}"));
        fans.push(Fan { label, rpm });
    }
    fans
}

/// Temperature, load, VRAM and fan of the first NVIDIA GPU, in one nvidia-smi call.
fn nvidia() -> Option<(f64, GpuStats)> {
    let out = Command::new("nvidia-smi")
        .args([
            "--query-gpu=temperature.gpu,utilization.gpu,memory.used,memory.total,fan.speed",
            "--format=csv,noheader,nounits",
        ])
        .output()
        .ok()?;
    parse_nvidia(&String::from_utf8(out.stdout).ok()?)
}

/// "43, 7, 1234, 16376, 30" -> temp 43, load 7 %, 1234 of 16376 MiB, fan 30 %.
fn parse_nvidia(line: &str) -> Option<(f64, GpuStats)> {
    let f: Vec<&str> = line.lines().next()?.split(',').map(str::trim).collect();
    let num = |i: usize| f.get(i).and_then(|v| v.parse::<f64>().ok());
    const MIB: f64 = 1024.0 * 1024.0;
    let vram = Usage::new((num(2)? * MIB) as u64, (num(3)? * MIB) as u64)?;
    Some((
        num(0)?,
        GpuStats {
            load: num(1)?,
            vram,
            fan: num(4),
        },
    ))
}

// ---------------------------------------------------------------- /proc

/// The first line of /proc/stat: total CPU ticks and idle ticks since boot.
fn cpu_ticks(stat: &str) -> Option<(u64, u64)> {
    let line = stat.lines().next()?;
    let nums: Vec<u64> = line
        .split_whitespace()
        .skip(1)
        .filter_map(|v| v.parse().ok())
        .collect();
    // user nice system idle iowait irq softirq steal ...; idle + iowait count as idle
    let idle = nums.get(3)? + nums.get(4).unwrap_or(&0);
    Some((nums.iter().sum(), idle))
}

/// RAM and swap from /proc/meminfo (values there are in KiB).
fn memory(meminfo: &str) -> (Option<Usage>, Option<Usage>) {
    let mut kib: HashMap<&str, u64> = HashMap::new();
    for line in meminfo.lines() {
        if let Some((key, rest)) = line.split_once(':')
            && let Some(v) = rest.split_whitespace().next().and_then(|v| v.parse().ok())
        {
            kib.insert(key, v);
        }
    }
    let get = |k: &str| kib.get(k).copied().unwrap_or(0) * 1024;
    let ram = Usage::new(
        get("MemTotal").saturating_sub(get("MemAvailable")),
        get("MemTotal"),
    );
    let swap = Usage::new(
        get("SwapTotal").saturating_sub(get("SwapFree")),
        get("SwapTotal"),
    );
    (ram, swap)
}

/// Received and sent bytes since boot, summed over every interface but `lo`.
fn net_bytes(netdev: &str) -> (u64, u64) {
    let mut rx = 0;
    let mut tx = 0;
    for line in netdev.lines().skip(2) {
        let Some((name, rest)) = line.split_once(':') else {
            continue;
        };
        if name.trim() == "lo" {
            continue;
        }
        let f: Vec<u64> = rest
            .split_whitespace()
            .filter_map(|v| v.parse().ok())
            .collect();
        rx += f.first().unwrap_or(&0);
        tx += f.get(8).unwrap_or(&0);
    }
    (rx, tx)
}

/// Used and total bytes of `/`, from `df`.
fn disk_root() -> Option<Usage> {
    let out = Command::new("df")
        .args(["-B1", "--output=used,size", "/"])
        .output()
        .ok()?;
    let text = String::from_utf8(out.stdout).ok()?;
    let mut nums = text
        .lines()
        .nth(1)?
        .split_whitespace()
        .filter_map(|v| v.parse().ok());
    Usage::new(nums.next()?, nums.next()?)
}

/// CPU ticks used so far by every process: pid -> (name, ticks).
fn process_ticks() -> HashMap<u32, (String, u64)> {
    let mut all = HashMap::new();
    let Ok(entries) = fs::read_dir("/proc") else {
        return all;
    };
    for entry in entries.flatten() {
        let Some(pid) = entry
            .file_name()
            .to_str()
            .and_then(|s| s.parse::<u32>().ok())
        else {
            continue; // not a process folder
        };
        if let Some(p) = fs::read_to_string(entry.path().join("stat"))
            .ok()
            .and_then(|s| parse_proc_stat(&s))
        {
            all.insert(pid, p);
        }
    }
    all
}

/// "1234 (fire fox) S 1 ... utime stime ..." -> ("fire fox", utime + stime).
/// The name sits in brackets and may contain spaces, so split at the LAST ')'.
fn parse_proc_stat(stat: &str) -> Option<(String, u64)> {
    let open = stat.find('(')?;
    let close = stat.rfind(')')?;
    let name = stat[open + 1..close].to_string();
    let rest: Vec<&str> = stat[close + 1..].split_whitespace().collect();
    // After the name: state is field 0 here, utime is 11, stime is 12.
    let utime: u64 = rest.get(11)?.parse().ok()?;
    let stime: u64 = rest.get(12)?.parse().ok()?;
    Some((name, utime + stime))
}

/// Linux counts process time in ticks of 1/100 s on every normal kernel.
const TICKS_PER_SEC: f64 = 100.0;

fn top_processes(
    before: &HashMap<u32, (String, u64)>,
    now: &HashMap<u32, (String, u64)>,
    secs: f64,
) -> Vec<Proc> {
    // Add up threads/instances by name, so 20 firefox processes show as one line.
    let mut by_name: HashMap<&str, u64> = HashMap::new();
    for (pid, (name, ticks)) in now {
        if let Some((_, old)) = before.get(pid) {
            *by_name.entry(name.as_str()).or_default() += ticks.saturating_sub(*old);
        }
    }
    let mut list: Vec<Proc> = by_name
        .into_iter()
        .filter(|(_, t)| *t > 0)
        .map(|(name, t)| Proc {
            name: name.to_string(),
            cpu: t as f64 / TICKS_PER_SEC / secs * 100.0,
        })
        .collect();
    list.sort_by(|a, b| b.cpu.total_cmp(&a.cpu));
    list.truncate(3);
    list
}

// ---------------------------------------------------------------- main loop

fn main() {
    let cpu_dir = find_hwmon("k10temp");
    // The MSI B650 board's fan chip. Other boards: add their chip name here.
    let fan_dir = find_hwmon("nct6683").or_else(|| find_hwmon("nct6687"));

    let read = |path: &str| fs::read_to_string(path).unwrap_or_default();
    let mut last_cpu = cpu_ticks(&read("/proc/stat"));
    let mut last_net = net_bytes(&read("/proc/net/dev"));
    let mut last_procs = process_ticks();
    let mut last_time = Instant::now();

    loop {
        sleep(Duration::from_secs(1));
        let secs = last_time.elapsed().as_secs_f64();
        last_time = Instant::now();

        // CPU load = share of ticks since last round that weren't idle.
        let cpu_now = cpu_ticks(&read("/proc/stat"));
        let cpu_load = match (last_cpu, cpu_now) {
            (Some((t0, i0)), Some((t1, i1))) if t1 > t0 => {
                Some((1.0 - (i1 - i0) as f64 / (t1 - t0) as f64) * 100.0)
            }
            _ => None,
        };
        last_cpu = cpu_now;

        let net_now = net_bytes(&read("/proc/net/dev"));
        let net_down = Some(net_now.0.saturating_sub(last_net.0) as f64 / secs);
        let net_up = Some(net_now.1.saturating_sub(last_net.1) as f64 / secs);
        last_net = net_now;

        let procs_now = process_ticks();
        let top = top_processes(&last_procs, &procs_now, secs);
        last_procs = procs_now;

        let (ram, swap) = memory(&read("/proc/meminfo"));
        let gpu = nvidia();

        let report = Report {
            // -1.0 means "no reading" instead of crashing the whole widget.
            cpu: cpu_dir
                .as_deref()
                .and_then(|d| read_celsius(d, "temp1_input"))
                .unwrap_or(-1.0),
            gpu: gpu.as_ref().map_or(-1.0, |(t, _)| *t),
            cpu_load,
            ram,
            swap,
            disk: disk_root(),
            gpu_stats: gpu.map(|(_, s)| s),
            net_down,
            net_up,
            fans: fan_dir.as_deref().map(read_fans).unwrap_or_default(),
            top,
        };
        match serde_json::to_string(&report) {
            Ok(line) => println!("{line}"),
            Err(e) => eprintln!("sakura-reactor: {e}"),
        }
    }
}

// ---------------------------------------------------------------- tests
// `cargo test` runs these. They check the parsing on fixed example text,
// so they work on any machine.

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn nvidia_line() {
        let (temp, s) = parse_nvidia("43, 7, 1024, 16384, 30\n").unwrap();
        assert_eq!(temp, 43.0);
        assert_eq!(s.load, 7.0);
        assert_eq!(s.vram.percent, 6.25);
        assert_eq!(s.fan, Some(30.0));
        // fan.speed is "[N/A]" on some cards: still a reading, just no fan
        assert_eq!(
            parse_nvidia("43, 7, 1024, 16384, [N/A]").unwrap().1.fan,
            None
        );
        assert!(parse_nvidia("").is_none());
    }

    #[test]
    fn proc_stat_with_spaces_in_name() {
        let line = "42 (Web Content) S 1 2 3 4 5 6 7 8 9 10 250 50 0 0";
        assert_eq!(parse_proc_stat(line), Some(("Web Content".into(), 300)));
    }

    #[test]
    fn meminfo() {
        let text = "MemTotal: 1000 kB\nMemAvailable: 250 kB\nSwapTotal: 0 kB\nSwapFree: 0 kB\n";
        let (ram, swap) = memory(text);
        assert_eq!(ram.unwrap().percent, 75.0);
        assert!(swap.is_none()); // no swap at all
    }

    #[test]
    fn cpu_and_net() {
        assert_eq!(
            cpu_ticks("cpu  10 0 10 70 10 0 0 0 0 0\ncpu0 1"),
            Some((100, 80))
        );
        let dev = "h1\nh2\n    lo: 999 0 0 0 0 0 0 0 999 0\n  eth0: 100 0 0 0 0 0 0 0 40 0\n";
        assert_eq!(net_bytes(dev), (100, 40));
    }
}
