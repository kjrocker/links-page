#!/usr/bin/env bash
#
# Assemble the downloadable contact card.
#
#   scripts/gen-vcard.sh
#
# Reads site/images/avatar@2x.jpg and writes:
#
#   site/contact.vcf       vCard 3.0, photo embedded
#
# Why a vCard and not CardDAV: CardDAV (RFC 6352) is an authenticated *sync*
# protocol for your own address book, not a way to publish a card to visitors.
# A static .vcf is the thing every phone actually knows how to open.
#
# Why 3.0 and not 4.0: 4.0 is current, but 3.0 (RFC 2426) is what Google
# Contacts and older Android importers parse without complaint. Every field
# used here is spelled identically in both.
#
# The photo is embedded rather than referenced by URI because iOS and Android
# do not fetch remote PHOTO URIs on import — a linked photo silently yields a
# card with no picture.
#
# Idempotent: no REV timestamp, so re-running with the same inputs produces a
# byte-identical file. The output is committed, since the site has no build step.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PHOTO="$REPO_ROOT/site/images/avatar@2x.jpg"
OUT="$REPO_ROOT/site/contact.vcf"

die() {
	printf 'gen-vcard: %s\n' "$1" >&2
	exit 1
}

[ -f "$PHOTO" ] || die "missing $PHOTO — run scripts/gen-images.sh first"

# vCard is a CRLF format (RFC 2426 §2.4.2). Parsers are mostly forgiving about
# bare LF, but Outlook is not, so every line is emitted with an explicit \r.
emit() { printf '%s\r\n' "$1" >>"$OUT"; }

: >"$OUT"

emit 'BEGIN:VCARD'
emit 'VERSION:3.0'
# N is the structured name: family;given;additional;prefix;suffix. Required in
# 3.0 even though FN is what every client displays.
emit 'N:Rocker;Kevin;;;'
emit 'FN:Kevin Rocker'
emit 'EMAIL;TYPE=INTERNET,PREF:me@kevinrocker.com'
# Bare URL is the canonical links page — the one clients show as "homepage".
emit 'URL:https://links.kehvyn.dev'

# The itemN.URL + itemN.X-ABLabel grouping is Apple's, but it is the one labeled
# -URL convention Google Contacts also imports, so the labels survive on both
# platforms. X-SOCIALPROFILE would render more prettily on iOS and be dropped
# entirely on Android, which is the worse trade for a public card.
emit 'item1.URL:https://blog.kehvyn.dev'
emit 'item1.X-ABLabel:Blog'
emit 'item2.URL:https://git.kehvyn.dev/kevin'
emit 'item2.X-ABLabel:Forgejo'
emit 'item3.URL:https://github.com/kjrocker'
emit 'item3.X-ABLabel:GitHub'
emit 'item4.URL:https://www.linkedin.com/in/kevin-rocker/'
emit 'item4.X-ABLabel:LinkedIn'

# Long lines fold at 75 octets, with each continuation line starting with a
# single space that unfolding strips (RFC 2426 §2.6). Emitting the property
# name alone and putting every base64 chunk on a continuation line keeps the
# arithmetic trivial: 74 payload characters plus the leading space.
emit 'PHOTO;ENCODING=b;TYPE=JPEG:'
# awk, not sed, for the CRLF: `base64 -w0` emits no trailing newline, so a
# sed that appends \r leaves the final chunk unterminated and END:VCARD lands
# on the same physical line. awk terminates every record unconditionally.
base64 -w0 "$PHOTO" | fold -w 74 | awk '{ printf " %s\r\n", $0 }' >>"$OUT"

emit 'END:VCARD'

bytes="$(wc -c <"$OUT")"
printf 'gen-vcard: wrote %s (%s bytes)\n' "${OUT#"$REPO_ROOT/"}" "$bytes"
