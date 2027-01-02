//! Compiles the materials and the C++ shim, and links Filament.
//!
//! The materials are compiled by a tool that always runs on the build machine,
//! also when the result is for a phone.

use std::env;
use std::error::Error;
use std::fmt::Write as _;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

type Done<T> = Result<T, Box<dyn Error>>;

const MATERIALS: [&str; 6] = ["surface", "ground", "foliage", "sky", "average", "develop"];

fn main() {
    // Shown as plain text: a compiler's message is unreadable on one line.
    if let Err(e) = build() {
        eprintln!("{e}");
        std::process::exit(1);
    }
}

fn build() -> Done<()> {
    let here = PathBuf::from(env::var("CARGO_MANIFEST_DIR")?);
    let out = PathBuf::from(env::var("OUT_DIR")?);
    let target_os = env::var("CARGO_CFG_TARGET_OS")?;
    let target_arch = env::var("CARGO_CFG_TARGET_ARCH")?;
    println!("cargo:rerun-if-env-changed=LOKARA_FILAMENT_DIR");
    let root = env::var("LOKARA_FILAMENT_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|_| here.join("../../third_party/filament"));
    let host = root.join("linux");
    let android = target_os == "android";
    let filament = if android { root.join("android") } else { host.clone() };
    for dir in [&host, &filament] {
        println!("cargo:rerun-if-changed={}", dir.join(".sha256").display());
        if !dir.join("include/filament/Engine.h").exists() {
            return Err(format!(
                "Filament is missing at {}. Run scripts/fetch_filament.sh first.",
                dir.display()
            )
            .into());
        }
    }
    for dir in ["shim", "materials"] {
        println!("cargo:rerun-if-changed={dir}");
    }

    let compiler = build_material_compiler(&here, &host, &out)?;
    let embedded = compile_materials(&here, &compiler, &out, android)?;

    let mut shim = cc::Build::new();
    shim.cpp(true)
        .std("c++20")
        .include(filament.join("include"))
        .file(here.join("shim/lokara_filament.cpp"))
        .file(embedded)
        .flag_if_supported("-fvisibility=hidden")
        .flag_if_supported("-Wno-unused-parameter")
        .flag_if_supported("-Wno-missing-field-initializers");
    if android {
        shim.cpp_link_stdlib("c++_static");
    } else {
        shim.compiler("clang++").cpp_set_stdlib("c++").cpp_link_stdlib("c++");
    }
    shim.try_compile("lokara_filament_shim")?;

    let abi = match target_arch.as_str() {
        "aarch64" => "arm64-v8a",
        "x86_64" => "x86_64",
        other => return Err(format!("no Filament library for {other}").into()),
    };
    println!("cargo:rustc-link-search=native={}", filament.join("lib").join(abi).display());
    let mut libraries = vec![
        "filament-iblprefilter",
        "ktxreader",
        "filament",
        "backend",
        "basis_transcoder",
        "bluevk",
        "filabridge",
        "filaflat",
        "geometry",
        "smol-v",
        "ibl",
        "abseil",
        "zstd",
        "perfetto",
        "utils",
    ];
    if android {
        for lib in ["c++abi", "log", "android", "EGL", "GLESv3"] {
            println!("cargo:rustc-link-lib={lib}");
        }
        link_compiler_support(&shim)?;
    } else {
        libraries.extend(["bluegl", "webgpu_dawn"]);
        println!("cargo:rustc-link-lib=X11");
        println!("cargo:rustc-link-lib=c++abi");
    }
    for lib in libraries {
        println!("cargo:rustc-link-lib=static={lib}");
    }
    Ok(())
}

/// Filament asks "is this Android new enough?" through a function of clang's
/// support library, which Rust does not link by itself.
fn link_compiler_support(shim: &cc::Build) -> Done<()> {
    let answer = shim.try_get_compiler()?.to_command().arg("--print-libgcc-file-name").output()?;
    let library = PathBuf::from(String::from_utf8(answer.stdout)?.trim());
    let name = library.file_stem().and_then(|n| n.to_str()).and_then(|n| n.strip_prefix("lib"));
    match (library.parent(), name) {
        (Some(folder), Some(name)) if library.exists() => {
            println!("cargo:rustc-link-search=native={}", folder.display());
            println!("cargo:rustc-link-lib=static={name}");
            Ok(())
        }
        _ => Err(format!("clang's support library is missing: {}", library.display()).into()),
    }
}

fn run(command: &mut Command) -> Done<()> {
    let result = command.output()?;
    if result.status.success() {
        return Ok(());
    }
    Err(format!("{command:?}\n{}", String::from_utf8_lossy(&result.stderr)).into())
}

fn build_material_compiler(here: &Path, host: &Path, out: &Path) -> Done<PathBuf> {
    let tool = out.join("material_compiler");
    run(Command::new("clang++")
        .args(["-std=c++20", "-stdlib=libc++", "-O1", "-DNDEBUG"])
        .arg(format!("-I{}", host.join("include").display()))
        .arg(here.join("shim/material_compiler.cpp"))
        .arg("-o")
        .arg(&tool)
        .arg(format!("-L{}", host.join("lib/x86_64").display()))
        .args([
            "-Wl,--start-group",
            "-lfilament",
            "-lgeometry",
            "-libl",
            "-lmatp",
            "-lfilamat",
            "-lfilabridge",
            "-lshaders",
            "-lutils",
        ])
        .args(["-lsmol-v", "-labseil", "-lzstd", "-lperfetto", "-lbackend", "-lwebgpu_dawn"])
        .args([
            "-lbluevk",
            "-lbluegl",
            "-lfilaflat",
            "-Wl,--end-group",
            "-lpthread",
            "-ldl",
            "-lX11",
        ]))?;
    Ok(tool)
}

/// Code that several materials share stands in a file of its own.
fn with_includes(folder: &Path, name: &str) -> Done<String> {
    let text = fs::read_to_string(folder.join(name)).map_err(|e| format!("{name}: {e}"))?;
    let mut complete = String::with_capacity(text.len());
    for line in text.lines() {
        match line.trim().strip_prefix("#include \"").and_then(|l| l.strip_suffix('"')) {
            Some(shared) => complete += &with_includes(folder, shared)?,
            None => {
                complete += line;
                complete.push('\n');
            }
        }
    }
    Ok(complete)
}

fn compile_materials(here: &Path, tool: &Path, out: &Path, android: bool) -> Done<PathBuf> {
    let mut source = String::from("#include <cstddef>\n#include <cstdint>\nextern \"C\" {\n");
    for name in MATERIALS {
        let compiled = out.join(format!("{name}.filamat"));
        let complete = out.join(format!("{name}.mat"));
        fs::write(&complete, with_includes(&here.join("materials"), &format!("{name}.mat"))?)?;
        run(Command::new(tool)
            .arg(if android { "android" } else { "desktop" })
            .arg(&complete)
            .arg(&compiled))?;
        let bytes = fs::read(&compiled)?;
        let symbol = format!("LK_MAT_{}", name.to_uppercase());
        writeln!(source, "extern const size_t {symbol}_LEN = {};", bytes.len())?;
        write!(source, "extern const uint8_t {symbol}[] = {{")?;
        for b in &bytes {
            write!(source, "{b},")?;
        }
        source.push_str("};\n");
    }
    source.push_str("}\n");
    let file = out.join("materials.cpp");
    fs::write(&file, source)?;
    Ok(file)
}
