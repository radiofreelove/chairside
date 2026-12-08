#!/usr/bin/env python3
"""Generate discreet warm-palette Chairside app icons for iOS, Android, and Web.

Design:
  A calm geometric open-page & quiet-lamp editorial emblem rendered in
  Warm Paper (#EFE8DC) and Muted Sage (#8FA893) on Warm Charcoal (#1A1715).
  Zero medical crosses, zero ribbons, zero blue.
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Iterable, Tuple

from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parent.parent
APP_ROOT = REPO_ROOT / "app"

WARM_CHARCOAL = (0x1A, 0x17, 0x15)
WARM_PAPER = (0xEF, 0xE8, 0xDC)
MUTED_SAGE = (0x8F, 0xA8, 0x93)
MONOCHROME_WHITE = (0xFF, 0xFF, 0xFF)


def cubic_bezier(
    p0: Tuple[float, float],
    p1: Tuple[float, float],
    p2: Tuple[float, float],
    p3: Tuple[float, float],
    steps: int = 24,
) -> list[Tuple[float, float]]:
    pts: list[Tuple[float, float]] = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = (
            (mt**3) * p0[0]
            + 3 * (mt**2) * t * p1[0]
            + 3 * mt * (t**2) * p2[0]
            + (t**3) * p3[0]
        )
        y = (
            (mt**3) * p0[1]
            + 3 * (mt**2) * t * p1[1]
            + 3 * mt * (t**2) * p2[1]
            + (t**3) * p3[1]
        )
        pts.append((x, y))
    return pts


def _mirror_x(pts: Iterable[Tuple[float, float]]) -> list[Tuple[float, float]]:
    return [(1.0 - x, y) for (x, y) in pts]


def _scale_pt(
    pt: Tuple[float, float], size: int, content_scale: float
) -> Tuple[float, float]:
    # Center the emblem visually around (0.50, 0.50)
    cx, cy = 0.50, 0.515
    nx = 0.50 + (pt[0] - cx) * content_scale
    ny = 0.50 + (pt[1] - cy) * content_scale
    return (nx * size, ny * size)


def build_emblem_geometry() -> tuple[
    list[Tuple[float, float]],
    list[Tuple[float, float]],
    Tuple[float, float, float],
    Tuple[float, float, float, float],
]:
    """Return (left_page_poly, right_page_poly, lamp_orb_cx_cy_r, spine_cradle_arc)."""
    # Left open page (smooth curved folio wing rising gently from spine)
    left_top = cubic_bezier(
        (0.483, 0.515),
        (0.395, 0.435),
        (0.265, 0.435),
        (0.185, 0.468),
        steps=28,
    )
    left_outer = cubic_bezier(
        (0.185, 0.468),
        (0.178, 0.535),
        (0.185, 0.610),
        (0.200, 0.672),
        steps=18,
    )
    left_bottom = cubic_bezier(
        (0.200, 0.672),
        (0.280, 0.642),
        (0.395, 0.658),
        (0.483, 0.728),
        steps=28,
    )
    left_spine = cubic_bezier(
        (0.483, 0.728),
        (0.485, 0.658),
        (0.485, 0.585),
        (0.483, 0.515),
        steps=10,
    )
    left_page = left_top + left_outer[1:] + left_bottom[1:] + left_spine[1:-1]
    right_page = _mirror_x(left_page)

    # Quiet reading-lamp orb floating softly above the center spine
    lamp_orb = (0.500, 0.320, 0.082)

    # Subtle curved resting page base / reading cradle under the open book
    # Drawn as a gentle open U-bracket / thin shelf curve below the twin pages
    cradle = (0.240, 0.735, 0.760, 0.790)
    return left_page, right_page, lamp_orb, cradle


def render_emblem(
    target_size: int,
    *,
    background: Tuple[int, int, int] | None,
    page_color: Tuple[int, int, int],
    orb_color: Tuple[int, int, int],
    content_scale: float = 1.0,
) -> Image.Image:
    supersample = 4
    w = max(64, target_size * supersample)
    if background is None:
        canvas = Image.new("RGBA", (w, w), (0, 0, 0, 0))
    else:
        canvas = Image.new("RGBA", (w, w), (*background, 255))

    draw = ImageDraw.Draw(canvas)
    left_page, right_page, (ox, oy, orad), _ = build_emblem_geometry()

    left_px = [_scale_pt(pt, w, content_scale) for pt in left_page]
    right_px = [_scale_pt(pt, w, content_scale) for pt in right_page]
    draw.polygon(left_px, fill=(*page_color, 255))
    draw.polygon(right_px, fill=(*page_color, 255))

    # Subtle bottom folio support line bridging left and right pages calmly
    spine_left = _scale_pt((0.405, 0.742), w, content_scale)
    spine_mid = _scale_pt((0.500, 0.778), w, content_scale)
    spine_right = _scale_pt((0.595, 0.742), w, content_scale)
    cradle_pts = cubic_bezier(
        (0.245, 0.715),
        (0.365, 0.752),
        (0.455, 0.775),
        (0.500, 0.778),
        steps=20,
    ) + cubic_bezier(
        (0.500, 0.778),
        (0.545, 0.775),
        (0.635, 0.752),
        (0.755, 0.715),
        steps=20,
    )[1:]
    cradle_px = [_scale_pt(pt, w, content_scale) for pt in cradle_pts]
    stroke_w = max(2, int(round(w * 0.022 * content_scale)))
    draw.line(cradle_px, fill=(*page_color, 255), width=stroke_w, joint="curve")
    # Round endpoints for the subtle cradle stroke
    cap_r = stroke_w / 2.0
    for end_pt in (cradle_px[0], cradle_px[-1]):
        draw.ellipse(
            [end_pt[0] - cap_r, end_pt[1] - cap_r, end_pt[0] + cap_r, end_pt[1] + cap_r],
            fill=(*page_color, 255),
        )
    _ = (spine_left, spine_mid, spine_right)

    # Quiet reading lamp orb in Muted Sage (or solid white for Android monochrome)
    orb_center = _scale_pt((ox, oy), w, content_scale)
    orb_r = orad * w * content_scale
    draw.ellipse(
        [
            orb_center[0] - orb_r,
            orb_center[1] - orb_r,
            orb_center[0] + orb_r,
            orb_center[1] + orb_r,
        ],
        fill=(*orb_color, 255),
    )

    resized = canvas.resize((target_size, target_size), Image.Resampling.LANCZOS)
    if background is not None:
        return resized.convert("RGB")
    return resized


def generate_ios_icons() -> list[Path]:
    appiconset = (
        APP_ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
    )
    contents = json.loads((appiconset / "Contents.json").read_text(encoding="utf-8"))
    generated: list[Path] = []
    seen: set[str] = set()
    for entry in contents["images"]:
        filename = entry["filename"]
        if filename in seen:
            continue
        seen.add(filename)
        pt_size = float(entry["size"].split("x")[0])
        scale = int(entry["scale"].rstrip("x"))
        px = int(round(pt_size * scale))
        icon = render_emblem(
            px,
            background=WARM_CHARCOAL,
            page_color=WARM_PAPER,
            orb_color=MUTED_SAGE,
            content_scale=0.96,
        )
        out = appiconset / filename
        icon.save(out, format="PNG", optimize=True)
        generated.append(out)
    return generated


def generate_android_icons() -> list[Path]:
    res_dir = APP_ROOT / "android" / "app" / "src" / "main" / "res"
    densities = {
        "mdpi": (48, 108),
        "hdpi": (72, 162),
        "xhdpi": (96, 216),
        "xxhdpi": (144, 324),
        "xxxhdpi": (192, 432),
    }
    generated: list[Path] = []
    for density, (legacy_px, adaptive_px) in densities.items():
        mipmap_dir = res_dir / f"mipmap-{density}"
        mipmap_dir.mkdir(parents=True, exist_ok=True)

        # Legacy square launcher icon
        legacy_icon = render_emblem(
            legacy_px,
            background=WARM_CHARCOAL,
            page_color=WARM_PAPER,
            orb_color=MUTED_SAGE,
            content_scale=0.94,
        )
        legacy_out = mipmap_dir / "ic_launcher.png"
        legacy_icon.save(legacy_out, format="PNG", optimize=True)
        generated.append(legacy_out)

        # Adaptive foreground layer (transparent bg, emblem strictly inside 66/108 safe zone)
        fg_icon = render_emblem(
            adaptive_px,
            background=None,
            page_color=WARM_PAPER,
            orb_color=MUTED_SAGE,
            content_scale=0.66,
        )
        fg_out = mipmap_dir / "ic_launcher_foreground.png"
        fg_icon.save(fg_out, format="PNG", optimize=True)
        generated.append(fg_out)

        # Android 13+ themed monochrome layer
        mono_icon = render_emblem(
            adaptive_px,
            background=None,
            page_color=MONOCHROME_WHITE,
            orb_color=MONOCHROME_WHITE,
            content_scale=0.66,
        )
        mono_out = mipmap_dir / "ic_launcher_monochrome.png"
        mono_icon.save(mono_out, format="PNG", optimize=True)
        generated.append(mono_out)

    anydpi_dir = res_dir / "mipmap-anydpi-v26"
    anydpi_dir.mkdir(parents=True, exist_ok=True)
    adaptive_xml = anydpi_dir / "ic_launcher.xml"
    adaptive_xml.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n'
        "</adaptive-icon>\n",
        encoding="utf-8",
    )
    generated.append(adaptive_xml)
    return generated


def generate_web_icons() -> list[Path]:
    web_dir = APP_ROOT / "web"
    icons_dir = web_dir / "icons"
    icons_dir.mkdir(parents=True, exist_ok=True)

    targets = [
        (web_dir / "favicon.png", 32, 1.12),
        (icons_dir / "Icon-192.png", 192, 0.96),
        (icons_dir / "Icon-512.png", 512, 0.96),
        (icons_dir / "Icon-maskable-192.png", 192, 0.78),
        (icons_dir / "Icon-maskable-512.png", 512, 0.78),
    ]
    generated: list[Path] = []
    for out, size, scale in targets:
        icon = render_emblem(
            size,
            background=WARM_CHARCOAL,
            page_color=WARM_PAPER,
            orb_color=MUTED_SAGE,
            content_scale=scale,
        )
        icon.save(out, format="PNG", optimize=True)
        generated.append(out)
    return generated


def verify_ios_opaque_rgb(paths: Iterable[Path]) -> None:
    for path in paths:
        if path.suffix.lower() != ".png":
            continue
        with Image.open(path) as img:
            if img.mode != "RGB":
                raise AssertionError(
                    f"iOS icon {path.name} has mode {img.mode}; expected opaque RGB"
                )
            if "transparency" in img.info:
                raise AssertionError(
                    f"iOS icon {path.name} unexpectedly contains transparency metadata"
                )


def main() -> None:
    ios_files = generate_ios_icons()
    verify_ios_opaque_rgb(ios_files)
    android_files = generate_android_icons()
    web_files = generate_web_icons()
    print(
        f"Generated {len(ios_files)} opaque RGB iOS icons, "
        f"{len(android_files)} Android icon assets, and "
        f"{len(web_files)} Web icons."
    )


if __name__ == "__main__":
    main()
