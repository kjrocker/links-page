#!/usr/bin/env bash
#
# Rasterize the Green Cove Digital mark and the portrait into every image the
# page needs.
#
#   scripts/gen-images.sh
#
# Reads site/images/logo.svg and writes:
#
#   favicon.png            32x32     legacy favicon fallback
#   apple-touch-icon.png  180x180    iOS home screen
#   og.png               1200x630    social card
#
# Reads sources/me.jpg and writes:
#
#   avatar.jpg            128x128    avatar 1x
#   avatar@2x.jpg         256x256    avatar 2x
#
# The avatar is a photograph, so it ships as JPEG — the same crop as PNG is
# roughly ten times the bytes, in the one image that's above the fold.
#
# SVG is the primary format — the on-page avatar could be SVG and the favicon
# already is — but PNGs are unavoidable for Open Graph (no major platform
# renders SVG previews), apple-touch-icon, and legacy favicon fallback
# (SPEC.md §6).
#
# Idempotent and safe to re-run. The outputs are committed, since the site has
# no build step.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$REPO_ROOT/site/images/logo.svg"
PHOTO="$REPO_ROOT/sources/me.jpg"
OUT_DIR="$REPO_ROOT/site/images"

# The avatar is masked to a circle (border-radius: 50%), so the crop is a square
# placed to sit the face high in that circle — high enough that the chin and
# collar, not the face, are what the bottom of the circle cuts off.
#
# A square this size is 90% of the photo's width, so it crops in past the edges
# on both sides; the offsets center it horizontally and push it far enough down
# the frame to lift the face. All three are tuned by eye for this photo — re-tune
# them together if the photo is replaced.
PHOTO_SIDE=2309
PHOTO_LEFT=115
PHOTO_TOP=695
PHOTO_QUALITY=88

# The card is 1.91:1 and the logo is square, so the logo is centered at a fixed
# size on a solid field rather than stretched to fit.
OG_WIDTH=1200
OG_HEIGHT=630
OG_LOGO=420
# Light field, not the brand green: the mark's own outer circle is #15564a, so
# on a #15564a background the disc disappears and only the gold sun and mint
# waves are left floating. SPEC.md §6 offers either; this is the one that
# keeps the mark legible.
OG_BACKGROUND="#f3f7f5"

die() {
	printf 'gen-images: %s\n' "$1" >&2
	exit 1
}

[ -f "$SRC" ] || die "missing $SRC"
[ -f "$PHOTO" ] || die "missing $PHOTO"

# Renderer probe, best first. librsvg (rsvg-convert) and resvg are purpose-built
# SVG rasterizers; ImageMagick is only equivalent when it delegates to librsvg,
# which is checked below.
RENDERER=""
for candidate in rsvg-convert resvg magick; do
	if command -v "$candidate" >/dev/null 2>&1; then
		RENDERER="$candidate"
		break
	fi
done

[ -n "$RENDERER" ] || die "no SVG renderer found. Install one of: librsvg2-tools (rsvg-convert), resvg, ImageMagick"

if [ "$RENDERER" = "magick" ]; then
	if magick --version | grep -q '\brsvg\b'; then
		echo "gen-images: renderer: magick (delegating to librsvg)"
	else
		cat >&2 <<-'EOF'
			gen-images: WARNING — falling back to ImageMagick's internal MSVG renderer.

			This build of ImageMagick has no rsvg delegate, so it will rasterize the
			logo itself. That risks visible artifacts on the round-capped stroked wave
			paths and the opacity: 0.55 layer.

			Recommended fix: install librsvg2-tools, which provides rsvg-convert.

			Continuing anyway — inspect favicon.png at 1x before committing.
		EOF
	fi
else
	echo "gen-images: renderer: $RENDERER"
fi

# ImageMagick renders an SVG at its natural size and then resizes, which would
# upscale a 128px raster for the larger targets. Rendering one high-resolution
# master and downsampling from it keeps every output a downscale.
# 128 user units at density 576 = 1024px.
MAGICK_DENSITY=576

render_square() {
	local size="$1" out="$2"
	case "$RENDERER" in
	rsvg-convert)
		rsvg-convert -w "$size" -h "$size" -o "$out" "$SRC"
		;;
	resvg)
		resvg -w "$size" -h "$size" "$SRC" "$out"
		;;
	magick)
		magick -background none -density "$MAGICK_DENSITY" "$SRC" \
			-resize "${size}x${size}" -depth 8 -define png:bit-depth=8 -strip "$out"
		;;
	esac
}

for spec in "32:favicon.png" "180:apple-touch-icon.png"; do
	size="${spec%%:*}"
	name="${spec#*:}"
	render_square "$size" "$OUT_DIR/$name"
	printf '  %-22s %sx%s\n' "$name" "$size" "$size"
done

# The photo and the social card both need real compositing, not just SVG
# rasterization.
command -v magick >/dev/null 2>&1 || die "avatar and og.png need ImageMagick"

# Avatar: one square crop, downsampled to each target, so the 1x and 2x frames
# match exactly.
PHOTO_WIDTH="$(magick identify -format '%w' "$PHOTO")"
PHOTO_HEIGHT="$(magick identify -format '%h' "$PHOTO")"
[ "$((PHOTO_LEFT + PHOTO_SIDE))" -le "$PHOTO_WIDTH" ] ||
	die "crop runs off the right edge of $PHOTO — lower PHOTO_LEFT or PHOTO_SIDE"
[ "$((PHOTO_TOP + PHOTO_SIDE))" -le "$PHOTO_HEIGHT" ] ||
	die "crop runs off the bottom of $PHOTO — lower PHOTO_TOP or PHOTO_SIDE"

for spec in "128:avatar.jpg" "256:avatar@2x.jpg"; do
	size="${spec%%:*}"
	name="${spec#*:}"
	magick "$PHOTO" -auto-orient \
		-crop "${PHOTO_SIDE}x${PHOTO_SIDE}+${PHOTO_LEFT}+${PHOTO_TOP}" +repage \
		-resize "${size}x${size}" \
		-strip -quality "$PHOTO_QUALITY" -sampling-factor 4:2:0 \
		-interlace Plane "$OUT_DIR/$name"
	printf '  %-22s %sx%s\n' "$name" "$size" "$size"
done

OG_TMP="$(mktemp -d)"
trap 'rm -rf "$OG_TMP"' EXIT

render_square "$OG_LOGO" "$OG_TMP/logo.png"
magick -size "${OG_WIDTH}x${OG_HEIGHT}" "xc:$OG_BACKGROUND" \
	"$OG_TMP/logo.png" -gravity center -composite \
	-depth 8 -define png:bit-depth=8 -strip "$OUT_DIR/og.png"
printf '  %-22s %sx%s\n' "og.png" "$OG_WIDTH" "$OG_HEIGHT"

echo "gen-images: done. Eyeball favicon.png at 1x — the two round-capped wave"
echo "gen-images: strokes and the opacity: 0.55 layer are where a bad"
echo "gen-images: rasterizer shows. Check avatar.jpg against a circular mask:"
echo "gen-images: the page clips it to a circle, so the corners are thrown away."
