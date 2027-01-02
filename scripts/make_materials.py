#!/usr/bin/env python3
"""Turns scanned surfaces and plants into the files in app/assets/world.

Run only when one of them changes; the results are in the repository.
Needs Pillow, numpy and `basisu` (Basis Universal 1.50, Apache-2.0) on the PATH.

    scripts/make_materials.py            everything
    scripts/make_materials.py twig fern  only these

All scans are CC0 from polyhaven.com; see docs/LICENCES.md.
"""

import hashlib
import io
import json
import pathlib
import struct
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SOURCE = "https://dl.polyhaven.org/file/ph-assets"
TARGET = pathlib.Path(__file__).resolve().parent.parent / "app/assets/world"

# Our name: where the scan lives, then colour, normal and "arm" picture
# (occlusion in red, roughness in green, metal in blue), each with its sha256.
# Leaves also have an outline picture.
MATERIALS = {
    "meadow": (
        ("Textures/jpg/2k/forrest_ground_01/forrest_ground_01_diff_2k.jpg", "e4d557ff61a0b42712a58e8a2e91c6010738977d4e172b7af47abd7d406ae735"),
        ("Textures/png/2k/forrest_ground_01/forrest_ground_01_nor_gl_2k.png", "bfc3e06ea31c3de513c9421a8fbbb4a540ebe32fada1bbb545286c1abc96e313"),
        ("Textures/jpg/2k/forrest_ground_01/forrest_ground_01_arm_2k.jpg", "abc91717bc60c831f2cd86ad06a5c575ac0e5bd11870b1e7b6dcefc122fc64db"),
    ),
    "stone": (
        ("Textures/jpg/2k/rock_boulder_dry/rock_boulder_dry_diff_2k.jpg", "c66de7f7b48ef1ba542c17af780787ca6d43da2160a46ff3544dd9fcdf65ca30"),
        ("Textures/png/2k/rock_boulder_dry/rock_boulder_dry_nor_gl_2k.png", "bee644c2d15f0b0f031d5699fc83e05a19c969541baa72533e136641ad9e7318"),
        ("Textures/jpg/2k/rock_boulder_dry/rock_boulder_dry_arm_2k.jpg", "9ef398eebef2a9477daa6a260ebe85003de0790bb7d8f7e5fd0d80b6943ea70e"),
    ),
    "bark": (
        ("Models/jpg/1k/fir_tree_01/fir_tree_01_bark_diff_1k.jpg", "a5d25150ba1bee10008c039f98aa3c73b4477a404d6715c511ca9b5b0f4a9077"),
        ("Models/png/1k/fir_tree_01/fir_tree_01_bark_nor_gl_1k.png", "b889e7080d6efb0592f83e64cc5a5afa5fb7787b4b7d1ae13a65602689e793e8"),
        ("Models/jpg/1k/fir_tree_01/fir_tree_01_bark_arm_1k.jpg", "95d4e9e62cd309fbc38a175e2306379c76c062425b09c0fb72c5b7356a719123"),
    ),
    "twig": (
        ("Models/png/2k/fir_tree_01/fir_tree_01_twig_diff_2k.png", "b6d450d21b2ceddfcc78e2e2cc7c492f0a20df6d89c57281c6cd0ca525d01700"),
        ("Models/png/2k/fir_tree_01/fir_tree_01_twig_nor_gl_2k.png", "03f6a70cebfe684ba61d84a6abbfab078a6a252ec52f6bbe8fcdb87de62add0a"),
        ("Models/jpg/2k/fir_tree_01/fir_tree_01_twig_arm_2k.jpg", "16f785953e0c72931c478801064b8e552675e76c62a2880bedc7e8e90593ca14"),
        ("Models/png/2k/fir_tree_01/fir_tree_01_twig_alpha_2k.png", "6eecd1cf1e059488be2a41d15bb3c8cb3d844765ed11be8087e6e02acd58b181"),
    ),
    "grass": (
        ("Models/png/2k/grass_medium_01/grass_medium_01_diff_2k.png", "eecee74e1e8a0c200dd7cba2bbce767d9729f5cc25c234ac40a1e36fd2684c1d"),
        ("Models/png/2k/grass_medium_01/grass_medium_01_nor_gl_2k.png", "39ff5c78e0043ea847cf2b860652e7b9a7bbe89cdc01e85d3089781ca83fdb56"),
        ("Models/jpg/2k/grass_medium_01/grass_medium_01_arm_2k.jpg", "7b593b1c470c1817b937bb3ca00da7e4b27ca00120e98b06b43bb3a7d5810aa1"),
        ("Models/png/2k/grass_medium_01/grass_medium_01_alpha_2k.png", "4af2c3d5ebf167764ad3746f8c925dc4fbe28f0df023656599123cb593b793dd"),
    ),
    "fern": (
        ("Models/png/1k/fern_02/fern_02_diff_1k.png", "f8f504bce117647f1df386cd7bc99a79c664bb49f82d1dd6412c83a700c48e94"),
        ("Models/png/1k/fern_02/fern_02_nor_gl_1k.png", "438c065c60754ad410c5b4690df6547d06d9907b8d2c9c3a908cb135ffd52b97"),
        ("Models/jpg/1k/fern_02/fern_02_arm_1k.jpg", "ebfb5d76ce9cbdaec20bcd22dce9b755f0b1b8650ef29ca13555e3e6961025d7"),
        ("Models/png/1k/fern_02/fern_02_alpha_1k.png", "ea3c64284c7ebdeedf484d2d816eae92825ec526140c3bb83859ddc7a64001f9"),
    ),
}

# A point on the stem of four twigs in the scanned sheet. Each twig gets its
# own quarter of our picture, upright, with its stem in the middle below.
TWIG_STEMS = ((987, 1500), (1615, 1640), (1654, 700), (624, 580))

# Eight blades in the grass sheet, each traced from its tip to its root along
# the middle, and whole tufts as shares of the sheet's size. Our picture holds
# the blades side by side in its left half, without gaps, and the tufts below
# each other in its right half.
BLADES = (
    ((1493, 1160), (1493, 980), (1498, 800), (1505, 630), (1500, 490)),
    ((1537, 1080), (1547, 940), (1552, 780), (1557, 580), (1557, 440)),
    ((1610, 1080), (1607, 880), (1610, 680), (1614, 480)),
    ((1662, 1140), (1662, 980), (1657, 780), (1666, 580)),
    ((1710, 1080), (1708, 880), (1706, 680), (1702, 500)),
    ((1749, 1140), (1750, 940), (1752, 730), (1744, 510)),
    ((1849, 1100), (1842, 940), (1832, 760), (1812, 620)),
    ((1894, 1120), (1885, 980), (1872, 780), (1850, 610)),
)
BLADE_REACH = 4  # pixels to each side that are blade everywhere
TUFTS = ((0.215, 0.755, 0.470, 0.880), (0.605, 0.755, 0.790, 0.855), (0.250, 0.885, 0.490, 0.980), (0.600, 0.880, 0.760, 0.985))

# Plants whose scanned shape is light enough to use as it is: the two parts of
# the model with their sha256, and the shapes we take.
SHAPES = {
    "fern": (
        ("Models/gltf/1k/fern_02/fern_02_1k.gltf", "33974295ee19670af4877705fc7d91f33f42d6302f0d44a625e072271223031f"),
        ("Models/gltf/8k/fern_02/fern_02.bin", "fe1abb762bcbbc7ad9e86925c8080437a62add257d9280e9142fdc85c226e64c"),
        ["fern_02_a", "fern_02_d", "fern_02_b", "fern_02_c"],
    ),
}


def fetch(path: str, expected: str) -> bytes:
    url = f"{SOURCE}/{path}"
    command = ["curl", "-fsSL", "--retry", "3", "-A", "lokara-build", url]
    data = subprocess.run(command, check=True, capture_output=True).stdout
    found = hashlib.sha256(data).hexdigest()
    if found != expected:
        sys.exit(f"{url} is not the file we chose: {found}")
    return data


def picture(path: str, expected: str) -> np.ndarray:
    """0 to 1; the file may hold 8 or 16 bits."""
    a = np.array(Image.open(io.BytesIO(fetch(path, expected))))
    return a.astype(np.float32) / np.iinfo(a.dtype if a.dtype != np.int32 else np.uint16).max


def to_image(a: np.ndarray) -> Image.Image:
    return Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))


def spread(colour: np.ndarray, outline: np.ndarray) -> np.ndarray:
    """Continues leaf colours past their outline, for smaller copies of the
    picture, where a leaf and its surroundings become one pixel."""
    known = (outline > 0.6).astype(np.float32)[..., None]
    total, weight = colour * known, known
    result, filled = total.copy(), known.copy()
    size = colour.shape[0]
    while total.shape[0] > 1:
        half = total.shape[0] // 2
        total = total.reshape(half, 2, half, 2, 3).sum((1, 3))
        weight = weight.reshape(half, 2, half, 2, 1).sum((1, 3))
        steps = np.arange(size) * half // size
        big = (total / np.maximum(weight, 1e-6))[steps][:, steps]
        have = (weight > 0).astype(np.float32)[steps][:, steps]
        result += big * have * (1 - filled)
        filled = np.maximum(filled, have)
    return result


def pack_twigs(pictures: list[np.ndarray], outline: np.ndarray) -> tuple[list[np.ndarray], np.ndarray]:
    size = outline.shape[0]
    cell = size // 4  # the result is half as wide as the sheet: two cells
    near = to_image(outline).convert("L").filter(ImageFilter.MaxFilter(9)).point(lambda v: 255 * (v > 100))
    sheets = [np.zeros((cell * 2, cell * 2, 3), np.float32) for _ in pictures]
    cut = np.zeros((cell * 2, cell * 2), np.float32)
    for i, stem in enumerate(TWIG_STEMS):
        marked = near.copy()
        if marked.getpixel(stem) != 255:
            sys.exit(f"there is no twig at {stem}")
        ImageDraw.floodfill(marked, stem, 128)
        own = np.array(marked) == 128
        rows, columns = np.where(own.any(1))[0], np.where(own.any(0))[0]
        top, bottom = rows[0], rows[-1]
        middle = int(np.where(own[bottom - 30])[0].mean())
        reach = max(middle - columns[0], columns[-1] - middle, (bottom - top + 1) // 2) + 4
        box = (middle - reach, bottom + 2 - 2 * reach, middle + reach, bottom + 2)
        x, y = (i % 2) * cell, (i // 2) * cell

        def place(a: np.ndarray) -> np.ndarray:
            channels = [Image.fromarray(a[..., c]).crop(box).resize((cell, cell), Image.LANCZOS) for c in range(a.shape[2])]
            return np.stack([np.array(c) for c in channels], -1)

        for sheet, whole in zip(sheets, pictures):
            sheet[y : y + cell, x : x + cell] = place(whole)
        cut[y : y + cell, x : x + cell] = place((outline * own)[..., None].astype(np.float32))[..., 0]
    return sheets, np.clip(cut, 0, 1)


def resized(a: np.ndarray, box: tuple, width: int, height: int) -> np.ndarray:
    channels = [Image.fromarray(a[..., c]).resize((width, height), Image.LANCZOS, box) for c in range(a.shape[2])]
    return np.stack([np.array(c) for c in channels], -1)


def pack_grass(pictures: list[np.ndarray], outline: np.ndarray) -> tuple[list[np.ndarray], np.ndarray]:
    size = outline.shape[0]
    half, strip = size // 4, size // 4 // len(BLADES)
    sheets = [np.zeros((half * 2, half * 2, 3), np.float32) for _ in pictures]
    cut = np.zeros((half * 2, half * 2), np.float32)
    cut[:, :half] = 1
    for i, line in enumerate(BLADES):
        xs, ys = np.array(line, float).T
        down = np.linspace(ys[0], ys[-1], half * 2)
        middle = np.interp(-down, -ys, xs)
        for y, (row, x) in enumerate(zip(np.round(down).astype(int), middle)):
            at = np.round(np.linspace(x - BLADE_REACH, x + BLADE_REACH, strip)).astype(int)
            for sheet, whole in zip(sheets, pictures):
                sheet[y, i * strip : (i + 1) * strip] = whole[row, at]
    for i, tuft in enumerate(TUFTS):
        box, height = tuple(v * size for v in tuft), half * 2 // len(TUFTS)
        there = (slice(i * height, (i + 1) * height), slice(half, half * 2))
        for sheet, whole in zip(sheets, pictures):
            sheet[there] = resized(whole, box, half, height)
        cut[there] = resized(outline[..., None].astype(np.float32), box, half, height)[..., 0]
    return sheets, np.clip(cut, 0, 1)


def make_material(name: str) -> None:
    sources = [picture(*s) for s in MATERIALS[name]]
    pictures, outline = [s[..., :3] for s in sources[:3]], None
    if len(sources) == 4:
        outline = sources[3] if sources[3].ndim == 2 else sources[3][..., 0]
        pictures = [p if p.shape[0] == outline.shape[0] else None for p in pictures]
        if any(p is None for p in pictures):
            sys.exit(f"{name}: the pictures differ in size")
        pictures = [spread(p, outline) for p in pictures]
        if name == "twig":
            pictures, outline = pack_twigs(pictures, outline)
        if name == "grass":
            pictures, outline = pack_grass(pictures, outline)
    for kind, values in zip(("color", "normal", "orm"), pictures):
        if kind == "color" and outline is not None:
            values = np.dstack([values, outline])
        extra = {"color": [], "normal": ["-linear", "-renorm"], "orm": ["-linear"]}[kind]
        target = TARGET / f"{name}_{kind}.ktx2"
        with tempfile.NamedTemporaryFile(suffix=".png") as plain:
            to_image(values).save(plain.name)
            # UASTC keeps fine detail; smaller copies for the distance are
            # inside. Their edges wrap around, because the picture repeats.
            command = ["basisu", "-ktx2", "-uastc", "-uastc_level", "2"]
            command += ["-uastc_rdo_l", "1.0", "-mipmap", *extra]
            command += ["-file", plain.name, "-output_file", str(target)]
            subprocess.run(command, check=True, stdout=subprocess.DEVNULL)
        print(f"{target.name}: {target.stat().st_size / 1e6:.1f} MB", flush=True)


def make_shapes(name: str) -> None:
    """Writes the format that engine/world/src/shape_file.rs reads."""
    described, packed, wanted = SHAPES[name]
    model, data = json.loads(fetch(*described)), fetch(*packed)

    def numbers(index: int) -> np.ndarray:
        a = model["accessors"][index]
        view = model["bufferViews"][a["bufferView"]]
        kind = {5126: "<f4", 5125: "<u4", 5123: "<u2"}[a["componentType"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        item = np.dtype(kind).itemsize * width
        if view.get("byteStride", item) != item:
            sys.exit(f"{name}: interleaved models are not supported")
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(data, kind, a["count"] * width, start).reshape(-1, width)

    nodes = {n["name"]: n for n in model["nodes"] if "mesh" in n}
    file = bytearray(b"LKSHAPE1" + struct.pack("<I", len(wanted)))
    for shape in wanted:
        (part,) = model["meshes"][nodes[shape]["mesh"]]["primitives"]
        a = part["attributes"]
        points, normals, uvs = (numbers(a[k]) for k in ("POSITION", "NORMAL", "TEXCOORD_0"))
        corners = numbers(part["indices"]).astype("<u4")
        file += struct.pack("<II", len(points), len(corners) // 3)
        for values in (points, normals, uvs, corners):
            file += values.tobytes()
    target = TARGET / f"{name}.shapes"
    target.write_bytes(file)
    print(f"{target.name}: {len(file) / 1e6:.2f} MB")


def main() -> None:
    TARGET.mkdir(parents=True, exist_ok=True)
    wanted = sys.argv[1:] or list(MATERIALS)
    for name in wanted:
        make_material(name)
        if name in SHAPES:
            make_shapes(name)


if __name__ == "__main__":
    main()
