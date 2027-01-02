#!/usr/bin/env python3
"""Collects the licence texts of everything inside the engine library into
app/assets/licences/engine.txt, which the app's licence page shows.

Run it after changing a Rust dependency or the Filament version.
  collect_licences.py           writes the file
  collect_licences.py --check   fails if the saved list of parts is out of date
"""
import json
import pathlib
import re
import subprocess
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "app/assets/licences/engine.txt"
# The parts of Filament's download that we link; see engine/render_filament/build.rs.
FILAMENT_PARTS = {
    "Filament": "LICENSE",
    "Abseil": "third_party/abseil/LICENSE",
    "Basis Universal": "third_party/basisu/LICENSE",
    "robin-map": "third_party/robin-map/LICENSE",
    "SMOL-V": "third_party/smol-v/LICENSE",
    "Vulkan Memory Allocator": "third_party/vkmemalloc/LICENSE.txt",
    "SPIRV-Headers": "third_party/spirv-headers/LICENSE",
    "Zstandard": "third_party/zstd/LICENSE",
}


def filament_version() -> str:
    script = (ROOT / "scripts/fetch_filament.sh").read_text()
    return re.search(r"^VERSION=([\d.]+)$", script, re.M).group(1)


def crates() -> dict[str, pathlib.Path]:
    """Name and version of every linked crate, with its source folder."""
    cargo = ["cargo", "tree", "--locked", "-p", "lokara_bridge", "-e", "normal",
             "--target", "aarch64-linux-android", "--prefix", "none", "--format", "{p}"]
    lines = subprocess.run(cargo, cwd=ROOT / "engine", check=True, capture_output=True, text=True).stdout
    wanted = {tuple(line.split()[:2]) for line in lines.splitlines() if line and not line.startswith("lokara_")}
    meta = json.loads(subprocess.run(
        ["cargo", "metadata", "--locked", "--format-version", "1"],
        cwd=ROOT / "engine", check=True, capture_output=True, text=True).stdout)
    return {
        f"{p['name']} {p['version']}": pathlib.Path(p["manifest_path"]).parent
        for p in meta["packages"] if (p["name"], "v" + p["version"]) in wanted
    }


def crate_licence(folder: pathlib.Path) -> str:
    files = sorted(f for f in folder.iterdir()
                   if f.is_file() and re.match(r"(licen[sc]e|copying|unlicense)", f.name, re.I))
    # Where a crate offers a choice, we use it under MIT.
    files.sort(key=lambda f: "mit" not in f.name.lower())
    if not files:
        declared = re.search(r'^license\s*=\s*"([^"]+)"', (folder / "Cargo.toml").read_text(), re.M)
        if not declared:
            sys.exit(f"{folder.name}: no licence found. Check it by hand before using it.")
        return f"Licence as declared by its authors: {declared.group(1)}"
    return files[0].read_text(encoding="utf-8", errors="replace").strip()


def main() -> None:
    version = filament_version()
    parts = {f"{name} (Filament {version})": path for name, path in FILAMENT_PARTS.items()}
    found = crates()
    names = sorted([*parts, *found], key=str.lower)
    header = "Parts: " + "; ".join(names)
    if "--check" in sys.argv:
        if not OUT.exists() or OUT.read_text().splitlines()[0] != header:
            sys.exit("The licence list is out of date. Run scripts/collect_licences.py and commit.")
        print("Licence list is up to date.")
        return
    texts: dict[str, list[str]] = {}
    for name in names:
        if name in parts:
            url = f"https://raw.githubusercontent.com/google/filament/v{version}/{parts[name]}"
            with urllib.request.urlopen(url, timeout=30) as answer:
                text = answer.read().decode("utf-8").strip()
        else:
            text = crate_licence(found[name])
        texts.setdefault(text, []).append(name)
    # One block per text: its parts, a blank line, the text.
    blocks = ["\n".join(n) + "\n\n" + t for t, n in texts.items()]
    OUT.write_text(header + "\n" + "".join("\n=== PART ===\n" + b + "\n" for b in blocks))
    print(f"{len(names)} parts, {len(blocks)} different texts.")


main()
