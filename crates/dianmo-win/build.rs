#[path = "../../scripts/build/windows_resources.rs"]
mod windows_resources;

fn main() {
    println!("cargo:rerun-if-changed=examples/res");
    println!("cargo:rerun-if-changed=../dianmo/res/dianmo.ico");
    windows_resources::embed("examples/res/examples.rc", "rustc-link-arg-examples");
}
