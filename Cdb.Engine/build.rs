//! Compiles DDS into the crate. The reasons behind the settings are in `docs/dds.md`.

use std::path::{Path, PathBuf};
use std::{env, fs, io};

const SOURCES: &str = "vendor/dds/library/src";

fn main() -> io::Result<()> {
    println!("cargo::rerun-if-changed=build.rs");
    println!("cargo::rerun-if-changed={SOURCES}");

    let mut files = Vec::new();
    collect(Path::new(SOURCES), &mut files).map_err(|error| {
        let hint = "run `git submodule update --init` to get the sources of DDS";
        io::Error::new(error.kind(), format!("{SOURCES}: {error}; {hint}"))
    })?;
    // It holds only what runs when a shared library is loaded.
    files.retain(|file| file != &Path::new(SOURCES).join("dds.cpp"));
    files.sort();

    let mut build = cc::Build::new();
    build.cpp(true).std("c++20").include(SOURCES).files(files);
    // An unoptimised solver is many times slower, so a debug build of the crate gets the fast one too.
    build.opt_level(3).define("NDEBUG", None).warnings(false);

    if env::var("CARGO_CFG_TARGET_ENV").is_ok_and(|env| env == "msvc") {
        build.flag("/EHsc");
    }
    if env::var("CARGO_CFG_TARGET_OS").is_ok_and(|os| os == "android") {
        build.cpp_link_stdlib("c++_static");
    }

    build.try_compile("dds").map_err(io::Error::other)?;

    if env::var("CARGO_CFG_TARGET_OS").is_ok_and(|os| os == "android") {
        println!("cargo::rustc-link-lib=c++abi");
    }
    Ok(())
}

fn collect(folder: &Path, files: &mut Vec<PathBuf>) -> io::Result<()> {
    for entry in fs::read_dir(folder)? {
        let path = entry?.path();
        if path.is_dir() {
            collect(&path, files)?;
        } else if path.extension().is_some_and(|extension| extension == "cpp") {
            files.push(path);
        }
    }
    Ok(())
}
