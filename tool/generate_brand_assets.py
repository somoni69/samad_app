"""Generate Samad mobile app brand assets, Android launcher icons, and iOS AppIcons.

Sources (read-only):
  C:\\Users\\Farzod\\Samad\\frontend\\public\\brand\\samad-icon.svg
  C:\\Users\\Farzod\\Samad\\frontend\\public\\brand\\samad-logo.webp

Rasterizer:
  Microsoft Edge headless renders the canonical SVG vector masters at 1024x1024
  with exact linear gradients and alpha transparency; Pillow (Lanczos) produces
  all target densities and guarantees opaque RGB PNGs for iOS AppIcon.appiconset.
"""

from __future__ import annotations

import json
import os
import shutil
import struct
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
SAMAD_BRAND_DIR = Path(r"C:\Users\Farzod\Samad\frontend\public\brand")
SOURCE_SVG = SAMAD_BRAND_DIR / "samad-icon.svg"
SOURCE_LOGO_WEBP = SAMAD_BRAND_DIR / "samad-logo.webp"

ASSETS_BRAND_DIR = REPO_ROOT / "assets" / "brand"
ANDROID_RES_DIR = REPO_ROOT / "android" / "app" / "src" / "main" / "res"
IOS_ASSETS_DIR = REPO_ROOT / "ios" / "Runner" / "Assets.xcassets"

EDGE_CANDIDATES = [
    Path(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"),
    Path(r"C:\Program Files\Microsoft\Edge\Application\msedge.exe"),
    Path(r"C:\Program Files\Google\Chrome\Application\chrome.exe"),
]

# Official Samad S-mark paths from samad-icon.svg (viewBox 0 0 512 512).
PATH_UPPER = (
    "M 160.00 106.00 L 394.00 106.00 L 328.00 172.00 L 184.00 172.00 "
    "L 184.00 223.00 L 268.00 223.00 L 202.00 289.00 L 160.00 289.00 "
    "L 118.00 247.00 L 118.00 148.00 Z"
)
PATH_LOWER = (
    "M 352.00 406.00 L 118.00 406.00 L 184.00 340.00 L 328.00 340.00 "
    "L 328.00 289.00 L 244.00 289.00 L 310.00 223.00 L 352.00 223.00 "
    "L 394.00 265.00 L 394.00 364.00 Z"
)

GRADIENT_DEFS = """
  <defs>
    <linearGradient id="grad-obsidian" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#182032" />
      <stop offset="48%" stop-color="#0D121D" />
      <stop offset="100%" stop-color="#06080D" />
    </linearGradient>
    <linearGradient id="grad-white" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFFFFF" />
      <stop offset="100%" stop-color="#E2E8F0" />
    </linearGradient>
    <linearGradient id="grad-emerald" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#34D399" />
      <stop offset="45%" stop-color="#10B981" />
      <stop offset="100%" stop-color="#059669" />
    </linearGradient>
  </defs>
"""

FULL_BLEED_SVG = f"""<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
  {GRADIENT_DEFS}
  <rect x="0" y="0" width="512" height="512" fill="url(#grad-obsidian)" />
  <path d="{PATH_UPPER}" fill="url(#grad-white)" />
  <path d="{PATH_LOWER}" fill="url(#grad-emerald)" />
</svg>
"""

# Scale 0.73 keeps farthest vertex (dist 203.82px) at 148.8px from center,
# strictly inside Android adaptive icon's 66dp safe circle (156.44px on 512 canvas).
ADAPTIVE_FG_SVG = f"""<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
  {GRADIENT_DEFS}
  <g transform="translate(256 256) scale(0.73) translate(-256 -256)">
    <path d="{PATH_UPPER}" fill="url(#grad-white)" />
    <path d="{PATH_LOWER}" fill="url(#grad-emerald)" />
  </g>
</svg>
"""

BARE_MARK_SVG = f"""<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">
  {GRADIENT_DEFS}
  <g transform="translate(256 256) scale(1.18) translate(-256 -256)">
    <path d="{PATH_UPPER}" fill="url(#grad-white)" />
    <path d="{PATH_LOWER}" fill="url(#grad-emerald)" />
  </g>
</svg>
"""


def find_browser() -> Path:
    for candidate in EDGE_CANDIDATES:
        if candidate.exists():
            return candidate
    raise RuntimeError("No headless Chromium/Edge browser found for SVG rasterization.")


def render_svg_to_png(browser: Path, svg_text: str, out_path: Path, size: int = 1024, transparent: bool = True) -> None:
    with tempfile.TemporaryDirectory(prefix="samad_svg_") as tmp_dir:
        tmp = Path(tmp_dir)
        svg_file = tmp / "input.svg"
        html_file = tmp / "render.html"
        profile_dir = tmp / "profile"
        raw_png = tmp / "out.png"

        svg_file.write_text(svg_text, encoding="utf-8")
        bg = "transparent" if transparent else "#0D121D"
        html_file.write_text(
            f"""<!doctype html>
<html>
<head>
<meta charset="utf-8">
<style>
  html, body {{
    margin: 0;
    padding: 0;
    width: {size}px;
    height: {size}px;
    background: {bg};
    overflow: hidden;
  }}
  img {{
    display: block;
    width: {size}px;
    height: {size}px;
  }}
</style>
</head>
<body><img src="input.svg" alt=""></body>
</html>""",
            encoding="utf-8",
        )

        cmd = [
            str(browser),
            "--headless=new",
            "--disable-gpu",
            "--hide-scrollbars",
            "--force-device-scale-factor=1",
            "--no-first-run",
            "--no-default-browser-check",
            "--disable-extensions",
            f"--user-data-dir={profile_dir}",
            f"--window-size={size},{size}",
            "--default-background-color=00000000" if transparent else "--default-background-color=ff0d121d",
            f"--screenshot={raw_png}",
            html_file.as_uri(),
        ]
        result = subprocess.run(cmd, capture_output=True, text=True, timeout=60, check=False)
        if not raw_png.exists() or raw_png.stat().st_size == 0:
            raise RuntimeError(
                f"Headless render failed (code {result.returncode}): {result.stderr[:400]}"
            )

        with Image.open(raw_png) as img:
            if img.size != (size, size):
                img = img.crop((0, 0, size, size))
            out_path.parent.mkdir(parents=True, exist_ok=True)
            img.convert("RGBA").save(out_path, format="PNG", optimize=True)


def save_resized_rgba(src: Image.Image, size: int, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    resized = src.resize((size, size), Image.Resampling.LANCZOS)
    resized.convert("RGBA").save(dest, format="PNG", optimize=True)


def save_resized_rgb(src: Image.Image, size: int, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    bg = Image.new("RGBA", src.size, (13, 18, 29, 255))
    flattened = Image.alpha_composite(bg, src.convert("RGBA")).convert("RGB")
    resized = flattened.resize((size, size), Image.Resampling.LANCZOS)
    resized.save(dest, format="PNG", optimize=True)


def parse_png_header(path: Path) -> tuple[int, int, int]:
    """Return (width, height, color_type) from PNG IHDR chunk."""
    with path.open("rb") as f:
        sig = f.read(8)
        if sig != b"\x89PNG\r\n\x1a\n":
            raise ValueError(f"Invalid PNG signature: {path}")
        _length = f.read(4)
        chunk_type = f.read(4)
        if chunk_type != b"IHDR":
            raise ValueError(f"Missing IHDR chunk: {path}")
        ihdr = f.read(13)
        width, height, _bit_depth, color_type = struct.unpack(">IIBB", ihdr[:10])
        return width, height, color_type


def main() -> None:
    if not SOURCE_SVG.exists():
        raise FileNotFoundError(f"Missing source SVG: {SOURCE_SVG}")
    if not SOURCE_LOGO_WEBP.exists():
        raise FileNotFoundError(f"Missing source logo: {SOURCE_LOGO_WEBP}")

    browser = find_browser()
    print(f"Using rasterizer: {browser}")

    with tempfile.TemporaryDirectory(prefix="samad_masters_") as masters_dir:
        masters = Path(masters_dir)
        tile_master_path = masters / "tile_1024.png"
        full_master_path = masters / "full_1024.png"
        fg_master_path = masters / "adaptive_fg_1024.png"
        bare_master_path = masters / "bare_1024.png"

        render_svg_to_png(browser, SOURCE_SVG.read_text(encoding="utf-8"), tile_master_path, 1024, transparent=True)
        render_svg_to_png(browser, FULL_BLEED_SVG, full_master_path, 1024, transparent=False)
        render_svg_to_png(browser, ADAPTIVE_FG_SVG, fg_master_path, 1024, transparent=True)
        render_svg_to_png(browser, BARE_MARK_SVG, bare_master_path, 1024, transparent=True)

        tile_master = Image.open(tile_master_path).convert("RGBA")
        full_master = Image.open(full_master_path).convert("RGBA")
        fg_master = Image.open(fg_master_path).convert("RGBA")
        bare_master = Image.open(bare_master_path).convert("RGBA")

        # 1. Flutter brand assets (assets/brand/)
        ASSETS_BRAND_DIR.mkdir(parents=True, exist_ok=True)
        shutil.copy2(SOURCE_SVG, ASSETS_BRAND_DIR / "samad_icon.svg")
        save_resized_rgba(tile_master, 512, ASSETS_BRAND_DIR / "samad_icon.png")
        save_resized_rgba(bare_master, 512, ASSETS_BRAND_DIR / "samad_mark_on_dark.png")
        with Image.open(SOURCE_LOGO_WEBP) as logo:
            logo_rgba = logo.convert("RGBA")
            logo_resized = logo_rgba.resize((1000, 325), Image.Resampling.LANCZOS)
            logo_resized.save(ASSETS_BRAND_DIR / "samad_logo_light.png", format="PNG", optimize=True)

        # 2. Android launcher icons & launch mark
        android_legacy_sizes = {
            "mipmap-mdpi": 48,
            "mipmap-hdpi": 72,
            "mipmap-xhdpi": 96,
            "mipmap-xxhdpi": 144,
            "mipmap-xxxhdpi": 192,
        }
        android_adaptive_sizes = {
            "mipmap-mdpi": 108,
            "mipmap-hdpi": 162,
            "mipmap-xhdpi": 216,
            "mipmap-xxhdpi": 324,
            "mipmap-xxxhdpi": 432,
        }
        android_launch_sizes = {
            "drawable-mdpi": 96,
            "drawable-hdpi": 144,
            "drawable-xhdpi": 192,
            "drawable-xxhdpi": 288,
            "drawable-xxxhdpi": 384,
        }
        for folder, size in android_legacy_sizes.items():
            save_resized_rgba(tile_master, size, ANDROID_RES_DIR / folder / "ic_launcher.png")
        for folder, size in android_adaptive_sizes.items():
            save_resized_rgba(fg_master, size, ANDROID_RES_DIR / folder / "ic_launcher_foreground.png")
        for folder, size in android_launch_sizes.items():
            save_resized_rgba(tile_master, size, ANDROID_RES_DIR / folder / "samad_launch_mark.png")

        # 3. iOS AppIcon.appiconset (strictly opaque RGB — zero alpha channel)
        appicon_dir = IOS_ASSETS_DIR / "AppIcon.appiconset"
        contents = json.loads((appicon_dir / "Contents.json").read_text(encoding="utf-8"))
        generated_ios: dict[str, int] = {}
        for entry in contents["images"]:
            filename = entry["filename"]
            pt_w, _pt_h = (float(v) for v in entry["size"].split("x"))
            scale = int(entry["scale"].rstrip("x"))
            px = round(pt_w * scale)
            if filename in generated_ios:
                assert generated_ios[filename] == px
                continue
            save_resized_rgb(full_master, px, appicon_dir / filename)
            generated_ios[filename] = px

        # 4. iOS LaunchImage.imageset (centered icon mark in LaunchScreen.storyboard)
        launch_dir = IOS_ASSETS_DIR / "LaunchImage.imageset"
        save_resized_rgba(tile_master, 96, launch_dir / "LaunchImage.png")
        save_resized_rgba(tile_master, 192, launch_dir / "LaunchImage@2x.png")
        save_resized_rgba(tile_master, 288, launch_dir / "LaunchImage@3x.png")

    # 5. Verification pass: headers, dimensions, and no-alpha rule on iOS AppIcon.
    errors: list[str] = []
    checks: list[tuple[Path, int, int, bool]] = [
        (ASSETS_BRAND_DIR / "samad_icon.png", 512, 512, False),
        (ASSETS_BRAND_DIR / "samad_mark_on_dark.png", 512, 512, False),
        (ASSETS_BRAND_DIR / "samad_logo_light.png", 1000, 325, False),
        (launch_dir / "LaunchImage.png", 96, 96, False),
        (launch_dir / "LaunchImage@2x.png", 192, 192, False),
        (launch_dir / "LaunchImage@3x.png", 288, 288, False),
    ]
    for folder, size in android_legacy_sizes.items():
        checks.append((ANDROID_RES_DIR / folder / "ic_launcher.png", size, size, False))
    for folder, size in android_adaptive_sizes.items():
        checks.append((ANDROID_RES_DIR / folder / "ic_launcher_foreground.png", size, size, False))
    for folder, size in android_launch_sizes.items():
        checks.append((ANDROID_RES_DIR / folder / "samad_launch_mark.png", size, size, False))
    for filename, size in generated_ios.items():
        checks.append((appicon_dir / filename, size, size, True))

    for path, exp_w, exp_h, forbid_alpha in checks:
        w, h, color_type = parse_png_header(path)
        has_alpha = color_type in (4, 6)
        if (w, h) != (exp_w, exp_h):
            errors.append(f"Size mismatch {path}: got {w}x{h}, expected {exp_w}x{exp_h}")
        if forbid_alpha and has_alpha:
            errors.append(f"Alpha channel forbidden on iOS AppIcon: {path} (color_type={color_type})")
        if os.path.getsize(path) < 100:
            errors.append(f"Unexpectedly tiny PNG: {path}")

    if errors:
        raise RuntimeError("Asset verification failed:\n" + "\n".join(errors))

    print(f"Verified {len(checks)} PNG assets cleanly (0 errors). All iOS AppIcons are opaque RGB.")
    # Save a quick preview composite inside scratch? Not inside repo to keep workspace clean.


if __name__ == "__main__":
    main()
