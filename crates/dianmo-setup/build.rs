#[path = "../../scripts/build/windows_resources.rs"]
mod windows_resources;

fn main() {
    println!("cargo:rerun-if-changed=res/setup.rc");
    println!("cargo:rerun-if-changed=res/setup.manifest");
    println!("cargo:rerun-if-changed=../dianmo/res/dianmo.ico");
    windows_resources::embed("res/setup.rc", "rustc-link-arg-bin=dianmo-setup");
}
