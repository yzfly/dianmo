//! Optional worker. Only the explicit Qwen engine can spawn it. No shell, audio files or clipboard.
use std::io::{Read, Write};
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::time::{Duration, Instant};
use windows::Win32::UI::WindowsAndMessaging::GetForegroundWindow;

fn package() -> Option<PathBuf> {
    let dir = std::env::current_exe().ok()?.parent()?.join("qwen3-asr");
    [
        "dianmo-qwen.exe",
        "sherpa-onnx-c-api.dll",
        "onnxruntime.dll",
        "model/conv_frontend.onnx",
        "model/encoder.int8.onnx",
        "model/decoder.int8.onnx",
        "model/tokenizer/vocab.json",
        "model/tokenizer/merges.txt",
        "model/tokenizer/tokenizer_config.json",
    ]
    .iter()
    .all(|name| dir.join(name).is_file())
    .then_some(dir)
}

const MISSING: &str = "请将对应架构的 qwen3-asr 可选包放到点墨程序目录";
pub fn unavailable() -> Option<String> {
    package().is_none().then(|| MISSING.to_owned())
}

pub struct Session {
    worker: Child,
    window: usize,
    started: Instant,
}

impl Session {
    pub fn start() -> Result<Self, &'static str> {
        let dir = package().ok_or(MISSING)?;
        let window = unsafe { GetForegroundWindow() }.0 as usize;
        if window == 0 {
            return Err("请先点一下输入框");
        }
        let worker = Command::new(dir.join("dianmo-qwen.exe"))
            .current_dir(dir)
            .creation_flags(0x08000000) // CREATE_NO_WINDOW
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn()
            .map_err(|_| "无法启动离线听写，请检查语音包")?;
        Ok(Self {
            worker,
            window,
            started: Instant::now(),
        })
    }

    pub fn stop(&mut self) {
        if let Some(mut pipe) = self.worker.stdin.take() {
            let _ = pipe.write_all(b"S");
        }
    }

    pub fn recording_expired(&self) -> bool {
        self.started.elapsed() >= Duration::from_secs(30)
    }

    pub fn poll(&mut self) -> Result<Option<String>, &'static str> {
        if unsafe { GetForegroundWindow() }.0 as usize != self.window {
            return Err("窗口已切换，已取消听写");
        }
        if self.started.elapsed() >= Duration::from_secs(120) {
            return Err("离线听写超时");
        }
        let Some(status) = self.worker.try_wait().map_err(|_| "无法读取听写状态")? else {
            return Ok(None);
        };
        if !status.success() {
            return Err(match status.code() {
                Some(2) => "无法录音，请检查麦克风权限",
                _ => "未识别到语音，请重试或检查语音包",
            });
        }
        let mut text = String::new();
        self.worker
            .stdout
            .take()
            .ok_or("无听写结果")?
            .take(2049)
            .read_to_string(&mut text)
            .map_err(|_| "无法读取听写结果")?;
        if text.trim().is_empty() || text.len() > 2048 {
            return Err("未识别到语音");
        }
        Ok(Some(text))
    }
}

impl Drop for Session {
    fn drop(&mut self) {
        let _ = self.worker.kill();
        let _ = self.worker.wait();
    }
}
