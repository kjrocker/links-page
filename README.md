# kehvyn-links

The links page behind [links.kehvyn.dev](https://links.kehvyn.dev), built on
[LittleLink](https://littlelink.io).

`site/` is the deployable root — exactly what the server serves. It is a folder
of static files: no framework, no bundler, no build step. Everything in
`scripts/` exists to make the non-hand steps repeatable, not to compile
anything.

## Layout

```
site/                    deployable root, exactly as served
├── index.html
├── contact.vcf          generated vCard, photo embedded
├── css/{reset,style,brands,brands-custom,site}.css
├── fonts/
└── images/
    ├── logo.svg, avatar.jpg, avatar@2x.jpg, favicon.png,
    │   apple-touch-icon.png, og.png, qr.svg
    ├── icons/           vendored
    └── icons-custom/    forgejo.svg, qr.svg, contact.svg
scripts/                 sync, generators, deploy
sources/me.jpg           full-size portrait, source of the avatar
sources/littlelink/      submodule, upstream v3.11.0
```

## Vendored vs. owned

This split is the thing to keep straight. Everything else follows from it.

**Vendored** — copied verbatim from `sources/littlelink`, **never hand-edited**:

```
site/css/reset.css
site/css/style.css
site/css/brands.css
site/fonts/
site/images/icons/
```

**Owned** — ours; upstream never overwrites these:

```
site/index.html                  the page itself
site/contact.vcf                 generated contact card
site/css/brands-custom.css       brand buttons upstream doesn't ship (Forgejo)
site/css/site.css                QR modal and any local overrides
site/images/logo.svg             Green Cove Digital mark
site/images/*.png                generated rasters
site/images/qr.svg               generated QR code
site/images/icons-custom/        forgejo.svg, qr.svg, contact.svg
```

Stylesheets load `reset → style → brands → brands-custom → site`, so ours
always wins.

**Local styling goes through the custom-property contract `brands.css` defines,
never by overriding its selectors:**

```css
.button-forgejo {
  --button-text:#ffffff;
  --button-background:#000000;
  --button-border:1px solid #ffffff;
}
```

That is what keeps `sync-littlelink.sh --check` a byte-comparison instead of a
merge. If you find yourself wanting to edit a vendored file, the change belongs
in `brands-custom.css` or `site.css` instead.

There is no `privacy.html`: static files, no analytics, no cookies, no forms,
no third-party requests, so there is nothing to disclose.

## Scripts

| Script | What it does |
|---|---|
| `scripts/sync-littlelink.sh` | Copy vendored files from the submodule into `site/` |
| `scripts/gen-qr.py` | Regenerate the QR code (`mise run gen:qr`) |
| `scripts/gen-images.sh` | Rasterize `logo.svg` into every PNG the page needs |
| `scripts/gen-vcard.sh` | Rebuild `site/contact.vcf` from the avatar |
| `scripts/deploy.sh` | rsync `site/` to the server |

### sync-littlelink.sh

```sh
scripts/sync-littlelink.sh            # copy submodule -> site/
scripts/sync-littlelink.sh --check    # exit 1 on drift, print a diff, write nothing
scripts/sync-littlelink.sh --update   # bump the submodule, then copy
```

`--check` is the one that earns its keep: it turns "did someone hand-edit
vendored CSS?" into a one-command answer. `deploy.sh` calls it and warns on
drift.

`index.html` is deliberately never carried. Upstream rewrites its markup between
releases, so auto-merging it would destroy our page; `--update` prints upstream's
`index.html` diff for hand-porting instead.

### gen-qr.py

```sh
mise run gen:qr
```

The QR destination is a constant, so the symbol is generated here and committed
rather than shipping a QR library to every visitor. The script writes
`site/images/qr.svg` **and** splices the same markup into `index.html` between
the `qr:begin` / `qr:end` markers, so there is only one copy to keep current.

`segno` is pinned inline in the script via PEP 723 metadata rather than in
`mise.toml` — `uv run` reads that header and builds a cached ephemeral
environment, so there is no venv to create or gitignore. If a second Python
dependency ever appears, promote this to a real uv project.

To change the URL, edit the `URL` constant and re-run. Then **rescan the code
with a phone** before deploying.

### gen-images.sh

```sh
scripts/gen-images.sh
```

Reads `site/images/logo.svg` and writes `favicon.png` (32),
`apple-touch-icon.png` (180), and `og.png` (1200×630, the logo centered on a
light field — the mark's own circle is `#15564a`, so a green card would swallow
it).

Reads `sources/me.jpg` and writes `avatar.jpg` (128) and `avatar@2x.jpg` (256):
one square crop — `PHOTO_SIDE` at `PHOTO_LEFT`,`PHOTO_TOP` — sized and placed to
sit the face high in the circular mask, so the bottom of the circle cuts off
collar rather than chin. Both sizes come from that one crop, so 1× and 2× frame
identically. JPEG, not PNG — it's a photograph, and PNG costs about ten times the
bytes in the one image above the fold. The three crop constants are tuned by eye
for this photo; re-tune them together if the photo is replaced.

Idempotent and safe to re-run. Outputs are committed, since the site has no
build step.

For the SVG side it probes `rsvg-convert` → `resvg` → `magick`. ImageMagick is
only as good as its rsvg delegate here, so the script warns if that delegate is
missing and points at `librsvg2-tools`. Whichever renderer runs, eyeball
`favicon.png` at 1× before committing: the two round-capped wave strokes and the
`opacity: 0.55` layer are where a bad rasterizer shows. The avatar and `og.png`
always go through ImageMagick, which is required either way.

### gen-vcard.sh

```sh
scripts/gen-vcard.sh
```

Writes `site/contact.vcf`, the file behind the "Add to contacts" button: name,
email, the canonical URL, the four labeled profile URLs, and the avatar embedded
as base64. Run it after `gen-images.sh`, which produces its input.

**Not CardDAV.** CardDAV (RFC 6352) is an authenticated *sync* protocol for your
own address book — every client expects credentials, and `/.well-known/carddav`
only redirects a client that already has them. There is no anonymous-read
convention a visitor could use, and it would mean running a server, which is the
one thing this site does not do. A static `.vcf` is what phones actually know
how to open.

Three details are load-bearing:

- **vCard 3.0, not 4.0.** 4.0 is current, but 3.0 (RFC 2426) is what Google
  Contacts and older Android importers take without complaint. Every field used
  here is spelled identically in both.
- **The photo is embedded, not linked.** Neither iOS nor Android fetches a
  remote `PHOTO` URI on import, so a linked photo yields a card with no picture.
  That is also why this is a script and not a hand-maintained file — 19 KB of
  base64 is not something to edit by hand.
- **Profile URLs use the `itemN.URL` + `itemN.X-ABLabel` grouping.**
  `X-SOCIALPROFILE` renders more prettily on iOS but is dropped entirely by
  Google Contacts; the labeled-URL form survives on both.

Physical lines fold at 75 octets with a leading space, and every line ends CRLF
(§2.4.2) — Outlook is the parser that cares. There is no `REV`, so re-running
with the same inputs is byte-identical. The output is committed, since the site
has no build step.

Serving detail: Caddy resolves `Content-Type` through Go's
`mime.TypeByExtension`, which on Linux reads `/etc/mime.types`. If the box has
the `media-types` package it sends `text/vcard` and iOS hands the file straight
to Contacts; if not it falls back to `application/octet-stream`, which still
downloads but may not hand off. One `curl -sI https://links.kehvyn.dev/contact.vcf`
after a deploy settles it; a `header /contact.vcf Content-Type text/vcard` line
in the Caddyfile fixes it if needed.

### deploy.sh

```sh
scripts/deploy.sh          # deploy
scripts/deploy.sh -n       # dry run — print what would change, write nothing
```

`--delete` is required: without it retired files linger, and the live box is
still an older build that would otherwise keep serving a stale `privacy.html`
and a `codeberg.svg` nothing references. It also means anything in
`/var/www/links` that isn't in `site/` is destroyed, so `-n` is there for when
you want to look first.

A drifted vendored tree (`sync-littlelink.sh --check`) prints a warning but no
longer blocks the deploy.

Dotfiles are excluded. This publishes to the open web, and "whatever happens to
be in `site/`" is not the same thing as "the site" — editor state, `.DS_Store`,
and tool config all turn up in working directories. Nothing the page needs
starts with a dot. If that ever changes (a `.well-known/` for ACME or
`security.txt` is the realistic case), add a matching `--include` *before* the
`--exclude`, since rsync takes the first matching rule.

## Upgrading LittleLink

1. `scripts/sync-littlelink.sh --update`
2. Read the printed `index.html` diff; hand-port anything worth having.
3. Diff `brands.css` for new brand classes that could replace something in
   `brands-custom.css` — if upstream ever ships Forgejo, drop ours.
4. Re-run `gen-images.sh` / `gen-qr.py` only if their inputs changed.
5. Open the page in light and dark, check the QR still scans, then commit the
   submodule bump and the synced files together.

## Credits

- [LittleLink](https://littlelink.io) by Seth Cottle — MIT. Credited in the
  page footer.
- Forgejo logo © Caesar Schinas, [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/),
  from [forgejo.org](https://forgejo.org). The mark ships two-color; ours is
  flattened to a single `#d40000` for button use, which makes it a derivative —
  hence the attribution here and in `site/css/brands-custom.css`.
