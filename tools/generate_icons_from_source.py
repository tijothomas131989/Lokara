#!/usr/bin/env python3
"""
Generates exact, unedited PNG/ICO launcher icons for all LOKARA targets
from the user-provided source artwork without modifying, cropping, or
altering the artwork itself.
"""

import shutil
from pathlib import Path
from PIL import Image

SOURCE = Path(
    "/data/user/0/com.agy/files/.gemini/antigravity-app/brain/"
    "f33d2a92-1ee2-4a97-8f98-b24de7867b34/.user_uploaded/media_1797548082892_d195422e.jpg"
)
ROOT = Path("/data/user/0/com.agy/files/workspace/lokara/lokara_ui")


def save_png(img: Image.Image, path: Path, size: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    resized = img.resize((size, size), Image.Resampling.LANCZOS)
    resized.save(path, format="PNG", optimize=True)


def main() -> None:
    if not SOURCE.exists():
        raise FileNotFoundError(f"Source icon missing: {SOURCE}")

    img = Image.open(SOURCE).convert("RGBA")

    # Preserve untouched source file inside repo
    src_copy = ROOT / "assets" / "icons" / "lokara_icon_source.jpg"
    src_copy.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(SOURCE, src_copy)

    # Flutter asset + Google Play Store 512x512 icon
    save_png(img, ROOT / "assets" / "icons" / "lokara_icon.png", 512)
    save_png(img, ROOT / "store_assets" / "play_store_icon_512x512.png", 512)

    # Android mipmap densities (both ic_launcher and ic_launcher_round)
    android_res = ROOT / "android" / "app" / "src" / "main" / "res"
    for density, px in [
        ("mipmap-mdpi", 48),
        ("mipmap-hdpi", 72),
        ("mipmap-xhdpi", 96),
        ("mipmap-xxhdpi", 144),
        ("mipmap-xxxhdpi", 192),
    ]:
        save_png(img, android_res / density / "ic_launcher.png", px)
        save_png(img, android_res / density / "ic_launcher_round.png", px)

    # Android TV / Google TV banner (320x180) placing the untouched icon centered on dark edge sample
    corner_px = img.getpixel((4, 4))
    banner = Image.new("RGBA", (320, 180), corner_px)
    icon_160 = img.resize((160, 160), Image.Resampling.LANCZOS)
    banner.paste(icon_160, ((320 - 160) // 2, (180 - 160) // 2), icon_160)
    tv_banner_path = android_res / "drawable-xhdpi" / "tv_banner.png"
    tv_banner_path.parent.mkdir(parents=True, exist_ok=True)
    banner.save(tv_banner_path, format="PNG", optimize=True)

    # iOS AppIcon.appiconset
    ios_dir = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
    for name, px in [
        ("Icon-App-20x20@2x.png", 40),
        ("Icon-App-20x20@3x.png", 60),
        ("Icon-App-29x29@2x.png", 58),
        ("Icon-App-29x29@3x.png", 87),
        ("Icon-App-40x40@2x.png", 80),
        ("Icon-App-40x40@3x.png", 120),
        ("Icon-App-60x60@2x.png", 120),
        ("Icon-App-60x60@3x.png", 180),
        ("Icon-App-76x76@2x.png", 152),
        ("Icon-App-83.5x83.5@2x.png", 167),
        ("Icon-App-1024x1024@1x.png", 1024),
    ]:
        save_png(img, ios_dir / name, px)

    # macOS AppIcon.appiconset
    mac_dir = ROOT / "macos" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
    for px in [16, 32, 64, 128, 256, 512, 1024]:
        save_png(img, mac_dir / f"app_icon_{px}.png", px)

    # Web PWA & favicon
    save_png(img, ROOT / "web" / "favicon.png", 64)
    save_png(img, ROOT / "web" / "icons" / "Icon-192.png", 192)
    save_png(img, ROOT / "web" / "icons" / "Icon-512.png", 512)

    # Windows multi-resolution .ico
    win_ico = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
    win_ico.parent.mkdir(parents=True, exist_ok=True)
    img.save(
        win_ico,
        format="ICO",
        sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )

    # Linux desktop icon
    save_png(img, ROOT / "linux" / "lokara_icon_256.png", 256)

    print("Generated all cross-platform LOKARA icons cleanly from untouched source.")


if __name__ == "__main__":
    main()
