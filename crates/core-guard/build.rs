/// Names the program and its version, which code signing and Windows' own questions ask for.
fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    println!("cargo:rerun-if-env-changed=ZL_VERSION"); // only a release has one
    let windows = std::env::var("CARGO_CFG_TARGET_OS").is_ok_and(|os| os == "windows");
    if let (true, Ok(version)) = (windows, std::env::var("ZL_VERSION")) {
        winresource::WindowsResource::new()
            .set("ProductName", "Zero Link")
            .set(
                "FileDescription",
                "Zero Link: administrator questions and sign-in screen",
            )
            .set("ProductVersion", &version)
            .set("FileVersion", &version)
            .compile()
            .expect("the version resource");
    }
}
