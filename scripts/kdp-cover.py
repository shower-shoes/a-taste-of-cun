#!/usr/bin/env python3
"""Render the 7 × 10 paperback cover and optionally stage its interior."""

import argparse
from decimal import Decimal
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


ROOT = Path(__file__).resolve().parent.parent
# KDP paperback spine calipers in inches and the page limits for 7 × 10 trim.
# https://kdp.amazon.com/en_US/help/topic/G201953020
# https://kdp.amazon.com/en_US/help/topic/GVBQ3CMEQW3W2VL6
PAPER = {
    "white": (Decimal("0.002252"), 24, 828),
    "cream": (Decimal("0.0025"), 24, 776),
    "standard-color": (Decimal("0.002252"), 72, 600),
    "premium-color": (Decimal("0.002347"), 24, 828),
}


def inspect(*command):
    env = dict(os.environ, LC_ALL="C")
    return subprocess.check_output(command, text=True, env=env)


def cover_dimensions(interior, paper):
    caliper, minimum, maximum = PAPER[paper]
    info = inspect("pdfinfo", "-f", "1", "-l", str(maximum), "-box", interior)
    pages = int(re.search(r"^Pages:\s*(\d+)", info, re.MULTILINE)[1])
    # KDP counts a blank last page for an odd-length interior.
    printed_pages = pages + pages % 2
    if not minimum <= printed_pages <= maximum:
        raise ValueError(f"{paper} accepts {minimum} to {maximum} pages at this trim")

    rotations = re.findall(r"^Page\s+\d+ rot:\s+(\d+)", info, re.MULTILINE)
    if rotations != ["0"] * pages:
        raise ValueError("the interior pages must have zero rotation")
    for box in ("MediaBox", "CropBox"):
        bounds = re.findall(rf"^Page\s+\d+ {box}:\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)",
                            info, re.MULTILINE)
        if len(bounds) != pages or any(tuple(map(float, corners)) != (0, 0, 504, 720) for corners in bounds):
            raise ValueError("this cover needs a 7 × 10 in, no-bleed interior")

    spine = printed_pages * caliper * 72
    width = 2 * (504 + 9) + spine  # Each trim panel plus 0.125 in of bleed.
    return width, spine, int(printed_pages >= 80)


def build_cover(interior, paper, output, book_release):
    width, spine, spine_text = cover_dimensions(interior, paper)
    output.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix=".cover-", dir=output.parent) as temp:
        work = Path(temp)
        source = (
            rf"\def\KdpCoverWidth{{{width}}}\def\KdpSpineWidth{{{spine}}}"
            rf"\def\KdpSpineText{{{spine_text}}}\input{{cover.tex}}"
        )
        env = dict(os.environ)
        if "TEXMFCACHE" not in env:
            (ROOT / "build").mkdir(exist_ok=True)
            env["TEXMFCACHE"] = "build"
        # TikZ records the page anchors on the first pass and uses them on the second.
        for _ in range(2):
            result = subprocess.run(
                ["lualatex", "-interaction=nonstopmode", "-halt-on-error", "-file-line-error",
                 f"-output-directory={work}", "-jobname=cover", source],
                cwd=ROOT, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
            )
            if result.returncode:
                raise ValueError(result.stdout)
        candidate = work / "cover-vectorized.pdf"
        subprocess.run([book_release, "vectorize", work / "cover.pdf", candidate], check=True)
        if inspect("pdfimages", "-list", candidate).splitlines()[2:]:
            raise ValueError("the outlined cover contains raster images")
        pages = inspect("pdfinfo", candidate)
        size = re.search(r"^Page size:\s+(\S+) x (\S+) pts", pages, re.MULTILINE)
        if not re.search(r"^Pages:\s*1\s*$", pages, re.MULTILINE) or not size:
            raise ValueError("expected a one-page paperback cover")
        if abs(float(size[1]) - float(width)) > 0.01 or abs(float(size[2]) - 738) > 0.01:
            raise ValueError("the cover dimensions changed during rendering")
        candidate.replace(output)
    print(f"Built {output} ({width / 72:.5f} × 10.25 in, {paper})")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("interior", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--paper", default="premium-color", choices=PAPER)
    parser.add_argument("--book-release", required=True)
    parser.add_argument("--interior-output", type=Path)
    args = parser.parse_args()

    try:
        source = args.interior.resolve(strict=True)
        output = args.output.resolve()
        if source == output:
            raise ValueError("choose a cover output path separate from the interior")
        build_cover(source, args.paper, output, args.book_release)
        if args.interior_output:
            # Preserve an already outlined release byte for byte.
            if inspect("pdffonts", source).splitlines()[2:]:
                subprocess.run(
                    [args.book_release, "vectorize", source, args.interior_output], check=True,
                )
            else:
                subprocess.run(["qpdf", "--check", source], check=True)
                shutil.copyfile(source, args.interior_output)
    except (OSError, subprocess.CalledProcessError, ValueError) as error:
        print(f"kdp-cover: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
