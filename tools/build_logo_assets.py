"""Convert Quantium_logo69.png into optical-centered 32-bit ARGB BMPs for MQL5 #resource embedding.

Outputs:
  - docs/Quantium_logo69_white.png
  - MQL5/Include/QuantiumVeto/Assets/qvt_logo_color.bmp (64x64 32-bit BGRA BI_RGB)
  - MQL5/Include/QuantiumVeto/Assets/qvt_logo_white.bmp (64x64 32-bit BGRA BI_RGB)
"""

from __future__ import annotations

import os
import struct
from pathlib import Path

import numpy as np
from PIL import Image


def write_bmp32_bgra(path: Path, rgba: np.ndarray) -> None:
    """Write an uncompressed 32-bit BGRA BI_RGB bottom-up BMP preserving exact alpha."""
    h, w, c = rgba.shape
    if c != 4:
        raise ValueError(f"Expected RGBA array, got shape {rgba.shape}")

    # Convert top-down RGBA to bottom-up BGRA
    bgra = rgba[::-1, :, [2, 1, 0, 3]].astype(np.uint8)
    pixel_bytes = bgra.tobytes()
    file_size = 14 + 40 + len(pixel_bytes)

    # BITMAPFILEHEADER (14 bytes)
    bfh = struct.pack("<2sIHHI", b"BM", file_size, 0, 0, 54)
    # BITMAPINFOHEADER (40 bytes)
    bih = struct.pack(
        "<IIIHHIIIIII",
        40,  # biSize
        w,  # biWidth
        h,  # biHeight (positive = bottom-up)
        1,  # biPlanes
        32,  # biBitCount
        0,  # biCompression (BI_RGB)
        len(pixel_bytes),  # biSizeImage
        2835,  # biXPelsPerMeter (~72 DPI)
        2835,  # biYPelsPerMeter (~72 DPI)
        0,  # biClrUsed
        0,  # biClrImportant
    )

    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(bfh + bih + pixel_bytes)


def center_on_square(img: Image.Image, alpha_thresh: int = 8) -> Image.Image:
    """Crop tightly to optical non-transparent bounding box and center on a square canvas."""
    arr = np.array(img.convert("RGBA"))
    mask = arr[:, :, 3] > alpha_thresh
    if not np.any(mask):
        raise ValueError("Source logo image is completely transparent.")

    ys, xs = np.where(mask)
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    cropped = img.crop((x0, y0, x1, y1))
    cw, ch = cropped.size
    side = max(cw, ch)
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.paste(cropped, ((side - cw) // 2, (side - ch) // 2))
    print(f"Source bbox: x=[{x0},{x1}) y=[{y0},{y1}) -> cropped {cw}x{ch} -> square {side}x{side}")
    return square


def to_pure_white(img: Image.Image) -> Image.Image:
    """Turn orange logo pixels pure white (#FFFFFF), keeping white tail-tip & cutouts transparent."""
    arr = np.array(img.convert("RGBA"), dtype=np.uint8)
    # Detect opaque near-white pixels (e.g., tail tip [244,245,247,255]) and knock to transparent
    is_opaque_white = (arr[:, :, 0] > 205) & (arr[:, :, 1] > 205) & (arr[:, :, 2] > 205)
    # Compute smooth orange-ness / foreground alpha
    fg_alpha = np.where(is_opaque_white, 0, arr[:, :, 3]).astype(np.uint8)
    out = np.zeros_like(arr)
    out[:, :, 0] = 255
    out[:, :, 1] = 255
    out[:, :, 2] = 255
    out[:, :, 3] = fg_alpha
    return Image.fromarray(out, mode="RGBA")


def main() -> None:
    root = Path(__file__).resolve().parent.parent
    src_path = root / "docs" / "images" / "Quantium_logo69.png"
    if not src_path.exists():
        src_path = root / "Quantium_logo69.png"
    out_white_png = root / "docs" / "Quantium_logo69_white.png"
    assets_dir = root / "MQL5" / "Include" / "QuantiumVeto" / "Assets"
    out_color_bmp = assets_dir / "qvt_logo_color.bmp"
    out_white_bmp = assets_dir / "qvt_logo_white.bmp"

    src = Image.open(src_path).convert("RGBA")
    print(f"Loaded {src_path.name}: {src.size[0]}x{src.size[1]} mode={src.mode}")

    # 1. Optical-centered square master
    sq_color = center_on_square(src, alpha_thresh=8)

    # 2. Full-resolution pure-white PNG preserving original negative-space cutouts
    sq_white_full = to_pure_white(sq_color)
    out_white_png.parent.mkdir(parents=True, exist_ok=True)
    # Also save at clean 600x600 square with subtle breathing margin (or exact square fit)
    white_600 = sq_white_full.resize((600, 600), Image.Resampling.LANCZOS)
    white_600.save(out_white_png, format="PNG")
    print(f"Saved {out_white_png} ({os.path.getsize(out_white_png)} bytes)")

    # 3. Crisp 64x64 32-bit BGRA BMPs for MQL5 #resource embedding
    # Use premultiplied alpha resizing to prevent dark fringe halos around edges
    def resize_premult(im: Image.Image, size: int) -> np.ndarray:
        a_np = np.array(im.convert("RGBA"), dtype=np.float32)
        alpha = a_np[:, :, 3:4] / 255.0
        rgb_pm = a_np[:, :, :3] * alpha
        pm_arr = np.concatenate([rgb_pm, a_np[:, :, 3:4]], axis=2)
        # Resize each channel via PIL LANCZOS
        chs = [
            np.array(Image.fromarray(pm_arr[:, :, i]).resize((size, size), Image.Resampling.LANCZOS), dtype=np.float32)
            for i in range(4)
        ]
        res = np.stack(chs, axis=2)
        out_a = np.clip(res[:, :, 3:4], 0.0, 255.0)
        safe_a = np.where(out_a > 1.0, out_a / 255.0, 1.0)
        out_rgb = np.where(out_a > 1.0, np.clip(res[:, :, :3] / safe_a, 0.0, 255.0), 0.0)
        return np.concatenate([out_rgb, out_a], axis=2).astype(np.uint8)

    color_64 = resize_premult(sq_color, 64)
    white_64 = resize_premult(sq_white_full, 64)
    white_64[:, :, :3] = 255

    write_bmp32_bgra(out_color_bmp, color_64)
    write_bmp32_bgra(out_white_bmp, white_64)

    nz_color = int((color_64[:, :, 3] > 0).sum())
    nz_white = int((white_64[:, :, 3] > 0).sum())
    print(f"Saved {out_color_bmp} ({os.path.getsize(out_color_bmp)} bytes, opaque_px={nz_color}/4096)")
    print(f"Saved {out_white_bmp} ({os.path.getsize(out_white_bmp)} bytes, opaque_px={nz_white}/4096)")


if __name__ == "__main__":
    main()
