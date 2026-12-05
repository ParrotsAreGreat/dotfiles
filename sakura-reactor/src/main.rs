fn main() {
    loop {
        let cpu = cpu_temp();
        let gpu = gpu_temp();
        println!("{{\"cpu\":{cpu:.1},\"gpu\":{gpu:.1}}}");

        std::thread::sleep(std::time::Duration::from_secs(1));
    }
}
fn cpu_temp() -> f64 {
    let raw = std::fs::read_to_string("/sys/class/hwmon/hwmon2/temp1_input").unwrap();
    let milli: f64 = raw.trim().parse().unwrap();
    let celsius = milli / 1000.0;
    celsius
}
fn gpu_temp() -> f64 {
    let out = std::process::Command::new("nvidia-smi")
        .args([
            "--query-gpu=temperature.gpu",
            "--format=csv,noheader,nounits",
        ])
        .output()
        .unwrap();
    let text = String::from_utf8(out.stdout).unwrap();
    let milli_gpu: f64 = text.trim().parse().unwrap();
    milli_gpu
}
