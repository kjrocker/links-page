#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.13"
# dependencies = ["segno>=1.6"]
# ///
"""Regenerate the links page QR code.

Run it with:

    mise run gen:qr

The destination is a constant, so there is no reason to ship a QR library to
every visitor — the symbol is generated here and committed (SPEC.md §4).

segno is the repo's only Python dependency and this is the only script that
imports it, so it is pinned in the PEP 723 header above rather than in
mise.toml. `uv run` reads that header and builds a cached ephemeral
environment: no .venv, no requirements.txt, nothing to gitignore.

Two outputs, one command:

  1. site/images/qr.svg — the standalone asset.
  2. site/index.html    — the same markup spliced between the qr:begin and
                          qr:end markers, so the page needs no extra request
                          and the two copies cannot drift apart.
"""

import io
import re
import sys
from pathlib import Path

import segno

# Single source of truth with the canonical URL in index.html (SPEC.md §5).
URL = "https://links.kehvyn.dev"

# Error correction M (~15%). Higher levels grow the symbol for no benefit on a
# screen, where there is no print damage or curvature to recover from.
ERROR_LEVEL = "m"

# Verified locally: this URL at level M is a version-2 symbol — 25x25 modules
# of data, which is the 33x33 SPEC.md §4 quotes once the 4-module quiet zone is
# counted on each side. Asserted below so a change to URL or ERROR_LEVEL that
# inflates the symbol is noticed here rather than in a browser.
EXPECTED_VERSION = 2
EXPECTED_MODULES = 25
QUIET_ZONE = 4

REPO_ROOT = Path(__file__).resolve().parent.parent
SVG_PATH = REPO_ROOT / "site" / "images" / "qr.svg"
INDEX_PATH = REPO_ROOT / "site" / "index.html"

BEGIN_MARKER = "<!-- qr:begin -->"
END_MARKER = "<!-- qr:end -->"


def build_svg() -> str:
    qr = segno.make(URL, error=ERROR_LEVEL)

    width, height = qr.symbol_size(scale=1, border=0)
    if (qr.version, width, height) != (EXPECTED_VERSION, EXPECTED_MODULES, EXPECTED_MODULES):
        raise SystemExit(
            f"gen-qr: expected a version-{EXPECTED_VERSION} symbol of "
            f"{EXPECTED_MODULES}x{EXPECTED_MODULES} modules, got version "
            f"{qr.version} at {width}x{height}. If that is intended, update "
            f"EXPECTED_VERSION / EXPECTED_MODULES."
        )

    # segno's SVG writer emits bytes, not text.
    buf = io.BytesIO()
    qr.save(
        buf,
        kind="svg",
        # Keep segno's default 4-module quiet zone. Scanners need it.
        border=QUIET_ZONE,
        dark="#000000",
        # Explicitly white, never transparent. A transparent QR over a dark
        # background inverts and stops scanning; the quiet zone must be opaque
        # light (SPEC.md §4).
        light="#ffffff",
        # No XML declaration and no width/height, so the markup drops straight
        # into HTML and CSS owns the size. viewBox survives.
        xmldecl=False,
        omitsize=True,
    )
    return buf.getvalue().decode("utf-8").strip()


def write_if_changed(path: Path, content: str) -> bool:
    """Write only on change, so the script is idempotent and safe to re-run."""
    if path.exists() and path.read_text(encoding="utf-8") == content:
        return False
    path.write_text(content, encoding="utf-8")
    return True


def splice_into_index(svg: str) -> str:
    """Replace the markup between the qr markers in index.html.

    Returns a short status string. Missing markers are a warning, not an
    error — the markers arrive with the index.html rewrite, and this script
    still has a standalone asset to write before then.
    """
    if not INDEX_PATH.exists():
        return "skipped (site/index.html not found)"

    html = INDEX_PATH.read_text(encoding="utf-8")
    if BEGIN_MARKER not in html or END_MARKER not in html:
        return f"skipped (no {BEGIN_MARKER} / {END_MARKER} markers)"

    # Reuse the begin marker's own indentation for the spliced block.
    match = re.search(rf"^([ \t]*){re.escape(BEGIN_MARKER)}", html, flags=re.MULTILINE)
    indent = match.group(1) if match else ""

    block = f"{BEGIN_MARKER}\n{indent}{svg}\n{indent}{END_MARKER}"
    pattern = re.escape(BEGIN_MARKER) + r".*?" + re.escape(END_MARKER)
    updated, count = re.subn(pattern, lambda _: block, html, flags=re.DOTALL)

    if count != 1:
        raise SystemExit(
            f"gen-qr: expected exactly one qr:begin/qr:end block in "
            f"{INDEX_PATH.name}, found {count}."
        )

    return "updated" if write_if_changed(INDEX_PATH, updated) else "unchanged"


def main() -> None:
    svg = build_svg()

    SVG_PATH.parent.mkdir(parents=True, exist_ok=True)
    svg_status = "updated" if write_if_changed(SVG_PATH, svg + "\n") else "unchanged"

    framed = EXPECTED_MODULES + 2 * QUIET_ZONE
    print(f"gen-qr: {URL} -> version {EXPECTED_VERSION}, "
          f"{EXPECTED_MODULES}x{EXPECTED_MODULES} modules "
          f"({framed}x{framed} with the quiet zone), error level "
          f"{ERROR_LEVEL.upper()}", file=sys.stderr)
    print(f"gen-qr: {SVG_PATH.relative_to(REPO_ROOT)} {svg_status}", file=sys.stderr)
    print(f"gen-qr: {INDEX_PATH.relative_to(REPO_ROOT)} {splice_into_index(svg)}",
          file=sys.stderr)


if __name__ == "__main__":
    main()
