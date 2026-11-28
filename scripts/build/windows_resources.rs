//! Shared by the Windows build scripts. Resource objects must match the Rust target,
//! including when the resource compiler itself runs on a different architecture.

use std::{env, path::PathBuf, process::Command};

pub fn embed(resource: &str, link_arg: &str) {
    if env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("windows") {
        return;
    }
    let arch = env::var("CARGO_CFG_TARGET_ARCH").unwrap();
    let windres_target = match arch.as_str() {
        "x86_64" => "pe-x86-64",
        "aarch64" => "aarch64-w64-mingw32",
        _ => panic!("unsupported Windows architecture {arch}"),
    };
    let source = PathBuf::from(env::var_os("CARGO_MANIFEST_DIR").unwrap()).join(resource);
    let dir = source.parent().unwrap();
    let rc = source.file_name().unwrap();
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap()).join("resources.o");
    let ver = env::var("CARGO_PKG_VERSION").unwrap();
    let defines = ["MAJOR", "MINOR", "PATCH"].map(|part| {
        format!(
            "DIANMO_VER_{part}={}",
            env::var(format!("CARGO_PKG_VERSION_{part}")).unwrap()
        )
    });
    let prefixed = format!("{arch}-w64-mingw32-windres");
    for tool in [prefixed.as_str(), "llvm-windres", "windres"] {
        let status = Command::new(tool)
            .current_dir(dir)
            .arg(format!("--target={windres_target}"))
            .args(defines.iter().map(|d| format!("-D{d}")))
            .arg(format!(r#"-DDIANMO_VER_STR=\"{ver}\""#))
            .args(["-O", "coff", "-i"])
            .arg(rc)
            .arg("-o")
            .arg(&out)
            .status();
        if status.is_ok_and(|s| s.success()) {
            println!("cargo:{link_arg}={}", out.display());
            return;
        }
    }
    for (tool, prefix) in [
        ("zig", &["rc"][..]),
        ("python3", &["-m", "ziglang", "rc"][..]),
    ] {
        let status = Command::new(tool)
            .current_dir(dir)
            .args(prefix)
            .args(["/:auto-includes", "none", "/c", "65001"])
            .args(defines.iter().flat_map(|d| ["/d", d.as_str()]))
            .args(["/d", &format!("DIANMO_VER_STR=\"{ver}\"")])
            .args(["/:output-format", "coff", "/:target", &arch, "/fo"])
            .arg(&out)
            .arg(rc)
            .status();
        if status.is_ok_and(|s| s.success()) {
            println!("cargo:{link_arg}={}", out.display());
            return;
        }
    }
    if env::var("PROFILE").as_deref() == Ok("release") {
        panic!(
            "failed to compile {resource} for {arch}; install llvm-mingw or Zig with rc support"
        );
    }
    println!("cargo:warning=skipping {resource} for {arch}: no working resource compiler");
}
