#!/usr/bin/env bash
#
# Deploy site/ to the server Caddy serves links.kehvyn.dev from.
#
#   scripts/deploy.sh          dry run — print what would change, write nothing
#   scripts/deploy.sh --go     actually deploy
#
# Dry-run by default, because --delete makes this irreversible. One habit-
# forming safeguard on a command that otherwise has no undo (SPEC.md §8).

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$REPO_ROOT/site/"

# Trailing slash on BOTH sides, and it matters on both:
#   site/  copies the *contents* of site/ into the destination.
#   site   would create /var/www/link/site/ and break the whole deploy.
DEST="personal:/var/www/link/"

die() {
	printf 'deploy: %s\n' "$1" >&2
	exit 1
}

go=0
case "${1-}" in
"") ;;
--go | -y) go=1 ;;
*) die "unknown argument '$1' (expected --go)" ;;
esac

[ -d "$SRC" ] || die "missing $SRC"
[ -f "${SRC}index.html" ] || die "${SRC}index.html is missing — refusing to deploy an empty tree"

# Gate on vendored drift. A tree with hand-edited vendored CSS must not reach
# the server: it would be silently un-reproducible from the submodule.
echo "deploy: checking vendored files..."
"$REPO_ROOT/scripts/sync-littlelink.sh" --check || die "vendored files have drifted (see above). Refusing to deploy."

# --delete is required: without it, retired files linger. The live box is an
# older build, so after this rebuild it would keep serving a stale
# privacy.html and a codeberg.svg that nothing references any more. Removing
# those is the point of the flag.
#
# Dotfiles are excluded because this publishes to the open web and "whatever
# happens to be in site/" is not the same thing as "the site". Editor state,
# .DS_Store, and tool config (.claude/, .mcp.json) all turn up in working
# directories, and none of it belongs on a web server. Nothing the page needs
# starts with a dot. If that ever changes — a .well-known/ for ACME or
# security.txt is the realistic case — add a matching --include *before* this
# --exclude, since rsync takes the first matching rule.
#
# Note that --delete does not remove excluded files on the receiver, so this
# cannot reach out and delete a .well-known/ that is already there.
RSYNC_OPTS=(-avz --delete --exclude='.*')

if [ "$go" -eq 0 ]; then
	echo "deploy: DRY RUN — nothing will be written."
	echo "deploy: $SRC -> $DEST"
	echo
	rsync "${RSYNC_OPTS[@]}" --dry-run "$SRC" "$DEST"
	cat <<-EOF

		deploy: that was a dry run. Nothing changed.

		Re-run with --go to deploy for real.
	EOF
	exit 0
fi

cat <<-EOF

	deploy: ABOUT TO WRITE TO $DEST WITH --delete.

	  Anything in /var/www/link that is not in site/ will be DESTROYED.

	  That is intentional — it is how the old build's privacy.html and
	  codeberg.svg finally go away — but it is also why the directory has to be
	  eyeballed before the first run. If Caddy config, certificates, or
	  anything else shares that path, this will wipe it.

	  If you have not yet listed that directory, stop now and do that first.

EOF

printf 'deploy: type "deploy" to continue: '
read -r confirmation
[ "$confirmation" = "deploy" ] || die "aborted."

echo
echo "deploy: $SRC -> $DEST"
rsync "${RSYNC_OPTS[@]}" "$SRC" "$DEST"
echo
echo "deploy: done. /var/www/link now contains exactly the contents of site/."
