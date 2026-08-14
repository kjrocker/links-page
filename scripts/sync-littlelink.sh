#!/usr/bin/env bash
#
# Copy the vendored LittleLink files from sources/littlelink into site/.
#
# "Vendored" means copied verbatim and never hand-edited — see README.md.
# Everything else under site/ is ours and upstream never touches it.
#
#   sync-littlelink.sh            copy submodule -> site/
#   sync-littlelink.sh --check    exit 1 on any drift, print a diff, write nothing
#   sync-littlelink.sh --update   bump the submodule, show upstream's index.html
#                                 diff, then copy
#
# index.html is deliberately never carried. Upstream rewrites its markup
# between releases (v3.11.0 alone rewrote the nav, dropped role="button", and
# added preloads), so auto-merging it would destroy our page. --update prints
# that diff instead, for hand-porting. privacy.html is not carried at all:
# static files, no analytics, no cookies, no forms, no third-party requests, so
# there is nothing to disclose.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$REPO_ROOT/sources/littlelink"
DEST="$REPO_ROOT/site"

# The vendored list, as "<path under SRC>" entries. Files are
# compared with cmp; directories are mirrored whole with rsync/diff -r.
VENDORED_FILES=(
	css/reset.css
	css/style.css
	css/brands.css
)
VENDORED_DIRS=(
	fonts
	images/icons
)

die() {
	printf 'sync-littlelink: %s\n' "$1" >&2
	exit 1
}

[ -d "$SRC" ] || die "sources/littlelink is missing. Run: git submodule update --init"
[ -e "$SRC/css/style.css" ] || die "sources/littlelink looks empty. Run: git submodule update --init"

mode="copy"
case "${1-}" in
"") ;;
--check) mode="check" ;;
--update) mode="update" ;;
*) die "unknown argument '$1' (expected --check or --update)" ;;
esac

do_copy() {
	local rel
	for rel in "${VENDORED_FILES[@]}"; do
		mkdir -p "$DEST/$(dirname "$rel")"
		cp -p "$SRC/$rel" "$DEST/$rel"
		printf '  %s\n' "$rel"
	done
	for rel in "${VENDORED_DIRS[@]}"; do
		mkdir -p "$DEST/$rel"
		# --delete so a file upstream removed does not linger in site/.
		# Scoped to the vendored directories only, never to site/ as a whole.
		rsync -a --delete "$SRC/$rel/" "$DEST/$rel/"
		printf '  %s/\n' "$rel"
	done
}

do_check() {
	local drift=0 rel
	for rel in "${VENDORED_FILES[@]}"; do
		if ! cmp -s "$SRC/$rel" "$DEST/$rel"; then
			printf '\ndrift: %s\n' "$rel"
			diff -u "$SRC/$rel" "$DEST/$rel" || true
			drift=1
		fi
	done
	for rel in "${VENDORED_DIRS[@]}"; do
		if ! diff -rq "$SRC/$rel" "$DEST/$rel" >/dev/null 2>&1; then
			printf '\ndrift: %s/\n' "$rel"
			diff -rq "$SRC/$rel" "$DEST/$rel" || true
			drift=1
		fi
	done
	return "$drift"
}

case "$mode" in
check)
	if do_check; then
		echo "sync-littlelink: vendored files match sources/littlelink."
	else
		cat >&2 <<-'EOF'

			sync-littlelink: vendored files have drifted from the submodule.

			Vendored files must stay byte-identical to upstream. Local styling
			belongs in site/css/brands-custom.css or site/css/site.css, through
			the custom-property contract brands.css defines.

			Run scripts/sync-littlelink.sh to restore them.
		EOF
		exit 1
	fi
	;;

update)
	# Capture the current SHA before the bump, so the index.html diff below has
	# something to compare against.
	old_sha="$(git -C "$SRC" rev-parse HEAD)"
	git -C "$REPO_ROOT" submodule update --remote sources/littlelink
	new_sha="$(git -C "$SRC" rev-parse HEAD)"

	if [ "$old_sha" = "$new_sha" ]; then
		echo "sync-littlelink: already at ${new_sha:0:7}, no upstream change."
	else
		echo "sync-littlelink: ${old_sha:0:7} -> ${new_sha:0:7}"
		echo
		echo "--- upstream index.html changes (hand-port anything worth having) ---"
		git -C "$SRC" diff "$old_sha" "$new_sha" -- index.html || true
		echo "--- end index.html diff ---"
		echo
		echo "Also worth a look: brands.css may have gained a brand class that"
		echo "replaces something in site/css/brands-custom.css."
		echo
	fi

	echo "sync-littlelink: copying vendored files..."
	do_copy
	;;

copy)
	echo "sync-littlelink: copying vendored files..."
	do_copy
	;;
esac
