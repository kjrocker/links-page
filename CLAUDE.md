# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A single static links page (links.kehvyn.dev) built on LittleLink. `site/` is the
deployable root — exactly the bytes the server serves. No framework, no bundler,
no build step, no tests. Everything in `scripts/` exists to make the non-hand
steps repeatable, not to compile anything. Generated outputs are committed.

## Commands

```sh
scripts/sync-littlelink.sh            # copy vendored files: submodule -> site/
scripts/sync-littlelink.sh --check    # exit 1 on drift, print a diff, write nothing
scripts/sync-littlelink.sh --update   # bump the submodule, print upstream's index.html diff, then copy
mise run gen:qr                       # regenerate site/images/qr.svg AND splice it into index.html
scripts/gen-images.sh                 # rasterize logo.svg + sources/me.jpg into every PNG/JPG
scripts/gen-vcard.sh                  # rebuild site/contact.vcf from avatar@2x.jpg
scripts/deploy.sh                     # rsync site/ -> personal:/var/www/links/
scripts/deploy.sh -n                  # dry run
git submodule update --init           # first checkout; sources/littlelink is required by sync
```

`mise.toml` provides uv + Python 3.13 and one task. `segno` is pinned inline in
`scripts/gen-qr.py` via PEP 723 metadata, so there is no venv or requirements
file; `uv run` builds a cached ephemeral env. A second Python dependency should
turn this into a real uv project.

## The vendored/owned split

This is the load-bearing invariant; most rules follow from it.

**Vendored** — copied verbatim from `sources/littlelink` (submodule, upstream
v3.11.0), **never hand-edited**: `site/css/{reset,style,brands}.css`,
`site/fonts/`, `site/images/icons/`.

**Owned** — upstream never overwrites: `site/index.html`, `site/contact.vcf`,
`site/css/brands-custom.css`, `site/css/site.css`, `site/images/logo.svg`,
`site/images/*.png`, `site/images/qr.svg`, `site/images/icons-custom/`.

Local styling goes through the custom-property contract `brands.css` defines
(`--button-text` / `--button-background` / `--button-border`), never by
overriding upstream selectors. That is what keeps `--check` a byte-comparison
instead of a merge. Stylesheets load `reset → style → brands → brands-custom →
site`, so owned files always win. A change you want to make to a vendored file
belongs in `brands-custom.css` or `site.css` instead.

`sync-littlelink.sh` deliberately never carries `index.html` (upstream rewrites
its markup between releases) or `privacy.html` (no analytics, cookies, forms, or
third-party requests, so nothing to disclose). `--update` prints upstream's
`index.html` diff for hand-porting. The vendored list lives in
`VENDORED_FILES` / `VENDORED_DIRS` at the top of the script.

## Generator invariants

- **gen-qr.py** — `URL` is the single source of truth with the canonical URL in
  `index.html`. It writes `site/images/qr.svg` *and* splices the same SVG between
  the `<!-- qr:begin -->` / `<!-- qr:end -->` markers in `index.html`, so never
  hand-edit that block. It asserts a version-2 / 25×25-module symbol; a URL or
  error-level change that inflates the symbol fails loudly. Rescan with a phone
  before deploying.
- **gen-images.sh** — `PHOTO_SIDE` / `PHOTO_LEFT` / `PHOTO_TOP` are tuned by eye
  for `sources/me.jpg` and produce one crop that both `avatar.jpg` (128) and
  `avatar@2x.jpg` (256) derive from; re-tune all three together if the photo is
  replaced. Probes `rsvg-convert` → `resvg` → `magick` for SVG; ImageMagick is
  required regardless for the avatar and `og.png`. Idempotent.
- **gen-vcard.sh** — writes `site/contact.vcf`, the "Add to contacts" button's
  target. Not CardDAV: that is an authenticated sync protocol with no
  anonymous-read convention, so a static vCard is the only thing a visitor's
  phone can use. vCard **3.0** deliberately (Google Contacts and older Android
  importers are unreliable on 4.0), photo **embedded** as base64 (no client
  fetches a remote `PHOTO` URI), profile URLs as `itemN.URL` +
  `itemN.X-ABLabel` (`X-SOCIALPROFILE` is prettier on iOS but dropped by
  Google). Lines fold at 75 octets and end CRLF. No `REV`, so it stays
  idempotent — don't add one. Depends on `gen-images.sh` having run.
- **deploy.sh** — `--delete` means anything in `/var/www/links` not in `site/` is
  destroyed; use `-n` first when unsure. Dotfiles are excluded; a future
  `.well-known/` needs a matching `--include` *before* the `--exclude` (rsync
  takes the first matching rule). Drift is a warning, not a blocker.

## Page notes

`site/index.html` is hand-maintained. The QR modal uses the Invoker Commands API
(`commandfor` / `command`) with a small inline script that only adds a listener
fallback for iOS Safari < 26.2 plus backdrop click-to-dismiss — the dialog works
with JS disabled on current browsers. `#qr-dialog` intentionally has zero padding
so the `event.target === dialog` backdrop test stays accurate; padding lives on
`.qr-dialog__body`.

Theme is switched by the class on `<html>`: `theme-auto` / `theme-light` /
`theme-dark`.

Attribution is a real constraint, not decoration: the LittleLink footer credit
(MIT) and the Forgejo logo notice (CC BY-SA 4.0 — our copy is flattened to a
single `#d40000`, making it a derivative) in `brands-custom.css` and `README.md`
must survive edits.

## Upgrading LittleLink

`--update`, read the printed `index.html` diff and hand-port, diff `brands.css`
for a new brand class that could replace something in `brands-custom.css` (drop
ours if upstream ships Forgejo), re-run generators only if their inputs changed,
check light/dark and that the QR still scans, then commit the submodule bump and
synced files together.
