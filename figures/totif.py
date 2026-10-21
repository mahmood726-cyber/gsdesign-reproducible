"""The only post-processing of the Edge captures: crop away the page below the shown panels (keep rows 0..H-1), save
the cropped PNG, convert to RGB TIFF (LZW) at 300 dpi, then re-open and verify.
usage: python figures/totif.py <in.png> <out base, no extension> <H> [...triples]   (needs Pillow)"""
import sys
from PIL import Image

args = sys.argv[1:]
assert args and len(args) % 3 == 0, __doc__
for src, base, h in zip(args[::3], args[1::3], args[2::3]):
    im = Image.open(src).convert("RGB")
    im = im.crop((0, 0, im.size[0], min(int(h), im.size[1])))
    im.save(base + ".png", format="PNG")
    dst = base + ".tif"
    im.save(dst, format="TIFF", compression="tiff_lzw", dpi=(300, 300))
    chk = Image.open(dst)
    dpi = chk.info.get("dpi")
    ok = chk.mode == "RGB" and chk.info.get("compression") == "tiff_lzw" and dpi and round(dpi[0]) >= 300 and round(dpi[1]) >= 300
    print(f"{dst}: {chk.size[0]}x{chk.size[1]} mode={chk.mode} compression={chk.info.get('compression')} dpi={dpi} "
          f"-> {'PASS' if ok else 'FAIL'}; width at 300 dpi = {chk.size[0] / 300:.2f} in")
    if not ok:
        sys.exit(1)
