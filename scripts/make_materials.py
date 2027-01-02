#!/usr/bin/env python3
"""Turns scanned materials into the files in app/assets/materials.

Run only when a material changes; the results are in the repository.
Needs Pillow and `basisu` (Basis Universal 1.50, Apache-2.0) on the PATH.

All scans are CC0 from polyhaven.com; see docs/LICENCES.md.
"""

import hashlib
import io
import pathlib
import subprocess
import sys
import tempfile

from PIL import Image

SOURCE = "https://dl.polyhaven.org/file/ph-assets/Textures"
SIZE = 2048
# Our name: the scan's name and the sha256 of colour, normal and "arm" picture
# (occlusion in red, roughness in green, metal in blue).
MATERIALS = {
    "soil": ("forest_ground_04", "24b8aaf4c8547305d80b0e029ec365219ab1b90748d4ca5651bdc9e75bfde5e6", "c0a6d53d29a88a1afb31964d08a32e228db615ebef0f90ff7af0d69d1f46a06c", "a6086cb5611fabcc3dd4c9ac74bcf6cf8ed5d07e136ebe51255a5a3bea9e42c6"),
    "stone": ("rock_boulder_dry", "c66de7f7b48ef1ba542c17af780787ca6d43da2160a46ff3544dd9fcdf65ca30", "bee644c2d15f0b0f031d5699fc83e05a19c969541baa72533e136641ad9e7318", "9ef398eebef2a9477daa6a260ebe85003de0790bb7d8f7e5fd0d80b6943ea70e"),
}
# Kind in our file name, kind and format at the source, extra settings.
PICTURES = (
    ("color", "diff", "jpg", []),
    ("normal", "nor_gl", "png", ["-linear", "-renorm"]),
    ("orm", "arm", "jpg", ["-linear"]),
)
TARGET = pathlib.Path(__file__).resolve().parent.parent / "app/assets/materials"


def fetch(scan: str, kind: str, form: str, expected: str) -> bytes:
    url = f"{SOURCE}/{form}/2k/{scan}/{scan}_{kind}_2k.{form}"
    command = ["curl", "-fsSL", "--retry", "3", "-A", "lokara-build", url]
    data = subprocess.run(command, check=True, capture_output=True).stdout
    found = hashlib.sha256(data).hexdigest()
    if found != expected:
        sys.exit(f"{url} is not the picture we chose: {found}")
    return data


def main() -> None:
    TARGET.mkdir(parents=True, exist_ok=True)
    for name, (scan, *sums) in MATERIALS.items():
        for (ours, theirs, form, extra), expected in zip(PICTURES, sums):
            picture = Image.open(io.BytesIO(fetch(scan, theirs, form, expected)))
            if picture.size != (SIZE, SIZE):
                sys.exit(f"{scan} {theirs} has the size {picture.size}")
            with tempfile.NamedTemporaryFile(suffix=".png") as plain:
                picture.convert("RGB").save(plain.name)
                target = TARGET / f"{name}_{ours}.ktx2"
                # UASTC keeps fine detail; smaller copies for the distance are
                # inside. Their edges wrap around, because the picture repeats.
                command = ["basisu", "-ktx2", "-uastc", "-uastc_level", "2"]
                command += ["-uastc_rdo_l", "1.0", "-mipmap", *extra]
                command += ["-file", plain.name, "-output_file", str(target)]
                subprocess.run(command, check=True, stdout=subprocess.DEVNULL)
            print(f"{target.name}: {target.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
