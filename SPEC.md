# kehvyn-links — Spec

Next-generation links page for `links.kehvyn.dev`, built on [LittleLink](https://littlelink.io).

## 1. Where things stand

**This repo (as of the only commit, `101d197`):**

- `sources/littlelink` — submodule pinned to `3c9162c` (v3.11.0)
- `sources/littlelink-extended` — submodule pinned to `d7034f8` (v3.2.0)
- `site/` — a **verbatim, unmodified** copy of upstream. Verified byte-identical:
  `index.html`, `css/reset.css`, `css/style.css`, `css/brands.css`, `fonts/`,
  `images/icons/` (123 SVGs) from littlelink, plus `css/brands-extended.css` and
  `images/icons-extended/` (76 SVGs) from littlelink-extended.
- No git remote, no CI, no build step, no deploy script.

So `site/` is still the upstream demo page — placeholder title, placeholder
avatar, and ~120 example buttons all pointing at `#`.

**The live site (`links.kehvyn.dev`) is not in this repo.** It is an older,
hand-customized LittleLink build, `Last-Modified: 2026-01-29`, served as static
files by Caddy on Kevin's own server (same header profile as `git.kehvyn.dev`,
which reports `via: 1.1 Caddy`). Its current content:

| | |
|---|---|
| `<title>` | Kehvyn |
| `<h1>` | Kehvyn's Stuff |
| tagline | All the places I am. |
| avatar | `images/avatar.png` |
| footer | *(none)* |

Its eight buttons:

| Label | URL | Icon |
|---|---|---|
| Email me | `mailto:me@kehvyn.dev` | `generic-email.svg` |
| Codeberg | `https://codeberg.org/kehvyn` | `codeberg.svg` *(extended)* |
| GitHub | `https://github.com/kjrocker` | `github.svg` |
| LinkedIn | `https://www.linkedin.com/in/kevin-rocker/` | `linkedin.svg` |
| WhatsApp | `https://wa.me/qr/2XXKAQOPZCMMN1` | `whatsapp.svg` |
| Discord | `https://discord.com/users/368207077274943509` | `discord.svg` |
| Read my blog | `https://blog.kehvyn.dev` | `generic-blog.svg` |
| Subscribe to RSS | `https://blog.kehvyn.dev/rss/` | `generic-rss.svg` |

**Implication:** this is a rebuild, not an edit. The live page's content has to
be re-applied on top of the fresh v3.11.0 base (which is worth doing — v3.11.0
brought real accessibility and performance fixes: `<main>`, `<nav aria-label>`,
dropped `role="button"`, font preloads, sized avatar, `theme-color`). Nothing
from the live server is a source of truth beyond the table above.

## 2. Goals

1. A QR code modal pointing at the links page's own domain.
2. Links updated to Kevin's current setup, including Forgejo at `git.kehvyn.dev`.
3. Brand the page with the Green Cove Digital logo, with a script to generate
   PNG rasters from the SVG.
4. A repeatable way to pull upstream LittleLink changes (mostly CSS) without
   clobbering local work.

**Non-goals:** no framework, no bundler, no runtime JS beyond a few lines of
progressive enhancement. The deliverable stays a folder of static files that
Caddy can serve directly.

## 3. Architecture decision: vendored vs. owned files

Everything below depends on this one split, so it comes first.

**Vendored — copied verbatim from the submodules, never hand-edited:**

```
site/css/reset.css              ← sources/littlelink/css/reset.css
site/css/style.css              ← sources/littlelink/css/style.css
site/css/brands.css             ← sources/littlelink/css/brands.css
site/fonts/                     ← sources/littlelink/fonts/
site/images/icons/              ← sources/littlelink/images/icons/
```

littlelink-extended is **dropped** — see §5.0; nothing on the page uses it once
Codeberg is retired.

**Owned — ours, upstream never overwrites:**

```
site/index.html                 the page itself
site/css/brands-custom.css      brand buttons upstream doesn't ship (Forgejo)
site/css/site.css               QR modal + any local overrides
site/images/logo.svg            Green Cove Digital mark
site/images/avatar.png,@2x.png  generated rasters
site/images/qr.svg              generated QR code
site/images/icons-custom/       forgejo.svg, qr.svg
```

The load order in `<head>` becomes: `reset` → `style` → `brands` →
`brands-custom` → `site`. Ours last, so it always wins.

No `privacy.html` — see §5.3.

Local styling **must** go through the custom-property contract `brands.css`
already defines, rather than by overriding selectors:

```css
.button-forgejo {
  --button-text: #ffffff;
  --button-background: #d40000;
  --button-border: 1px solid #d40000;   /* optional */
}
```

This is what makes §7 (sync) a byte-comparison instead of a merge.

## 4. QR code modal

**Purpose:** Kevin opens the links page on his phone, taps the QR button, and
someone else scans it — no app, no third party.

**Decision: the QR is a static, pre-generated asset.** The destination is a
constant (`https://links.kehvyn.dev`), so there is no reason to ship a QR
library to every visitor. Generated locally, committed to the repo.

**Generator:** Python [`segno`](https://segno.readthedocs.io/) — pure Python,
zero dependencies, native SVG output, MIT. Currently 1.6.6.

Toolchain is `mise.toml` (`uv` + `python 3.13`), matching the setup in
`pgml-api` / `personal-cloud`. Run it with:

```sh
mise run gen:qr
```

segno is **not** declared in `mise.toml`. It's the repo's only Python
dependency and only one script imports it, so it's pinned inline in that script
via PEP 723 metadata — `uv run` reads the header and builds a cached ephemeral
environment. No `.venv`, no `requirements.txt`, no `pyproject.toml`, nothing to
gitignore, and the version sits in the file that actually uses it:

```python
# /// script
# requires-python = ">=3.13"
# dependencies = ["segno>=1.6"]
# ///
```

If a second Python dependency ever appears, promote this to a real uv project
and switch on `[settings] python.uv_venv_auto`.

Verified locally: `https://links.kehvyn.dev` at error-correction level M is a
**version-2 symbol, 33×33 modules**. That is small enough that the emitted SVG
is a couple of KB and can be **inlined directly into `index.html`** — no extra
request, no flash, works with images disabled.

**Deliverable:** `scripts/gen-qr.py`

- URL as a constant at the top of the file (single source of truth with §5).
- Writes `site/images/qr.svg` — path-based, no XML declaration, no fixed
  `width`/`height` (let CSS size it), `viewBox` only.
- Dark modules `currentColor` where possible, or an explicit dark hex; light
  modules explicitly filled **white, not transparent**. A transparent QR over a
  dark background inverts and stops scanning — the quiet zone must be opaque
  light. Keep the 4-module quiet zone segno emits by default.
- Error correction **M** (~15%). Higher levels grow the symbol for no benefit
  on a screen.

**Markup:** native `<dialog>`, no JS in the happy path. The Invoker Commands API
([`command` / `commandfor`](https://developer.mozilla.org/en-US/docs/Web/API/Invoker_Commands_API))
reached Baseline on 2025-12-12 (Chrome/Edge 135, Firefox 144, Safari 26.2):

```html
<button class="button button-default" commandfor="qr-dialog" command="show-modal">
  <img class="icon" aria-hidden="true" src="images/icons-custom/qr.svg" alt="">
  Show QR code
</button>

<dialog id="qr-dialog" aria-labelledby="qr-title">
  <h2 id="qr-title">links.kehvyn.dev</h2>
  <!-- contents of site/images/qr.svg, inlined -->
  <button commandfor="qr-dialog" command="close" aria-label="Close">Close</button>
</dialog>
```

Baseline "newly available" means iOS Safari older than 26.2 is still in real-world
circulation — exactly the phones this feature is for. Ship a **~6-line fallback**
that binds `showModal()`/`close()` when `!('commandForElement' in HTMLButtonElement.prototype)`,
inline at the end of `<body>`. No file, no request.

**Styling** (`site/css/site.css`), since upstream styles no `dialog`:

- `dialog::backdrop` dimmed; `dialog` centered, padded, rounded, opaque
  background in both themes.
- QR sized `min(70vmin, 20rem)`, `height: auto`, `image-rendering` left alone
  (it's vector).
- Light-on-dark inversion is the failure mode to watch: keep the symbol's own
  white background regardless of `theme-dark` / `theme-auto`.
- Dismissal must work three ways: the close button, `Esc` (free with
  `showModal()`), and click-on-backdrop (needs a few lines of JS — optional,
  decide during implementation).

**Acceptance:** on a real phone, at default brightness, from ~30 cm, a second
phone's camera resolves the code in under two seconds in both light and dark
theme.

## 5. Links

Final list = everything live today, **plus Forgejo**. Order groups by kind
(contact → writing → code → social), which is a change from the live page's
current order:

| # | Label | URL | Icon | Button class |
|---|---|---|---|---|
| 1 | Email me | `mailto:me@kehvyn.dev` | `icons/generic-email.svg` | `button-default` |
| 2 | Read my blog | `https://blog.kehvyn.dev` | `icons/generic-blog.svg` | `button-default` |
| 3 | Subscribe to RSS | `https://blog.kehvyn.dev/rss/` | `icons/generic-rss.svg` | `button-default` |
| 4 | **Forgejo** | `https://git.kehvyn.dev` | `icons-custom/forgejo.svg` **(supplied, needs prep)** | `button-forgejo` **(new)** |
| 5 | GitHub | `https://github.com/kjrocker` | `icons/github.svg` | `button-github` |
| 6 | LinkedIn | `https://www.linkedin.com/in/kevin-rocker/` | `icons/linkedin.svg` | `button-linked` |
| 7 | Discord | `https://discord.com/users/368207077274943509` | `icons/discord.svg` | `button-discord` |
| 8 | WhatsApp | `https://wa.me/qr/2XXKAQOPZCMMN1` | `icons/whatsapp.svg` | `button-whatsapp` |
| — | *QR code* | *(dialog trigger, §4)* | `icons-custom/qr.svg` **(new)** | `button-default` |

**Codeberg is retired** — self-hosted Forgejo replaces it. Everything else from
the upstream demo gets deleted from `index.html`.

### 5.0 Consequence: littlelink-extended becomes unused

Codeberg was the *only* button drawing on littlelink-extended. With it gone,
nothing on the page references `brands-extended.css` or `images/icons-extended/`
— verified: all seven remaining upstream icons (`generic-email`, `generic-blog`,
`generic-rss`, `github`, `linkedin`, `discord`, `whatsapp`) live in core
`icons/`, and the two new ones are ours.

That makes a whole submodule, a stylesheet, and 76 SVGs dead weight. Two options:

- **Drop it** — remove the `sources/littlelink-extended` submodule,
  `site/css/brands-extended.css`, and `site/images/icons-extended/`. Simplifies
  §7 sync to a single upstream, and cuts the deployed tree substantially.
- **Keep it vendored** — costs nothing at runtime (the stylesheet just isn't
  linked) and leaves 76 niche brands one line away if a future link needs one.

**Recommendation: drop it.** It can be re-added with one `git submodule add` if
ever needed, and carrying an unused submodule is exactly the kind of drift §7
exists to prevent. The rest of this spec assumes it's dropped; where it still
mentions `icons-extended`, that's the fallback path.

### 5.1 Forgejo assets

Forgejo is absent from both submodules — neither `icons/` nor `icons-extended/`
ships a `forgejo` (or `gitea`) icon, and `brands-extended.css` has no
`.button-forgejo`. The logo has now been supplied at **`logo.svg` in the repo
root**; it is the official mark — five stroked shapes, `viewBox="0 0 212 212"`,
two brand colors in an embedded `<style>` block:

| Class | Hex |
|---|---|
| `.orange` | `#f60` (`#ff6600`) |
| `.red` | `#d40000` |

**Button colors — decided: black background, white text, red logo.**

> **Revised.** This section first specified a red `#d40000` field with white
> text. Shipped, it read as eye-searing — 300px of saturated red is a very
> different thing from the same red in a swatch. The reasoning below is the
> replacement; §11 records the supersession.

Measured WCAG contrast for the candidate pairings:

| Background | Text | Ratio | AA (4.5) | AAA (7) |
|---|---|---|---|---|
| `#d40000` | `#ffffff` | 5.53:1 | pass | fail |
| `#d40000` | `#000000` | 3.80:1 | fail | fail |
| `#f60` | `#000000` | 7.15:1 | pass | pass |
| `#f60` | `#ffffff` | 2.94:1 | fail | fail |
| **`#000000`** | **`#ffffff`** | **21:1** | **pass** | **pass** |

**The original rationale was wrong on its facts.** It rejected black text
because "every LittleLink icon is flat white," generalizing from a two-file
check (`github.svg`, `discord.svg`). `brands.css` in fact ships white-field,
black-text buttons for Amazon, Slack, Notion, Dribbble, Bluesky Alt and
Discogs — all with a `1px solid #212121` or `#000000` border — and `amazon.svg`
is a full-color icon carrying `#000` and `#f90` fills. A non-white icon is an
established upstream pattern, not a one-off. That removed the constraint the
whole decision rested on.

Six candidates were built as parallel classes and compared in the live stack:
red field (the original), white/black-text with a red logo, white/black-text
with the two-color logo, an orange field with a black logo, white with a red
border, and black with a red logo. **Black won.**

It puts the brand red entirely in the mark, where a color that loud reads as an
accent rather than a wall. It deliberately reuses `.button-github`'s exact
black/white/white shell, so the two code-forge buttons read as a matched pair
and the red logo is the only thing distinguishing them. And the text pairing is
21:1, the strongest on the page.

The icon is `#d40000` on black, **3.80:1** — under the 4.5:1 text threshold, but
the icon is `aria-hidden` beside a "Forgejo" text label, so the applicable bar is
the 3:1 non-text minimum, which it clears.

```css
/* site/css/brands-custom.css */
.button-forgejo {
  --button-text: #ffffff;
  --button-background: #000000;
  --button-border: 1px solid #ffffff;
}
```

**Icon prep — the file cannot be used as-is.** It renders its strokes in brand
orange and red; `#f60` in particular is only 2.94:1 against a light field and
washes out at 20px.

- [x] Moved from the repo root (`logo.svg`, the name it was copied off the
      server with) to **`site/images/icons-custom/forgejo.svg`** — a separate
      directory, so the sync script can keep `icons/` a pure mirror.
- [x] **Recolor every stroke to a flat `#d40000`.** Flattened the `<style>`
      block into `stroke` presentation attributes — embedded `<style>` inside an
      `<img>`-referenced SVG works, but attributes are what upstream icons use
      and they survive inlining.
- [x] Drop `width="32" height="32"`; keep `viewBox` only, so `.icon`
      (`1.25rem` square) controls the size.
- [x] The untouched two-color original is one `git show 4dc35ac^:` away, so no
      full-color copy is kept in the tree.

**Optical size — check, don't assume.** The mark's ink spans roughly x 38.5–173.5
by y 0.5–211.5 inside the 212×212 viewBox: centered on both axes, but distinctly
*tall and narrow* (about 135×211). Since `.icon` is a 1.25rem square and the
default `preserveAspectRatio` letterboxes, Forgejo will render full height and
about 64% width — noticeably slimmer than GitHub's near-square glyph. That is
the mark's true proportion, so it is probably correct; just eyeball it in the
stack before locking it in.

**Provenance and attribution — resolved.** The file was taken from Kevin's own
Forgejo instance, i.e. it is the asset the software ships (`assets/logo.svg`),
not a third-party redraw. Spot-checked against the upstream repo: same
geometry, same circles at (142,20)/(142,88)/(58,180), same 15/25 stroke widths.

That settles *which* asset it is, but not the licence — self-hosting the
software doesn't relicense its logo. The Forgejo logo is **CC BY-SA 4.0 by
Caesar Schinas**.

In practice this is low-stakes: using a project's logo on a button that links to
that project is ordinary nominative use, and it's exactly what LittleLink already
does for ~120 brands without per-logo attribution. Two things nudge toward doing
it properly anyway — flattening the two-color mark to a single `#d40000` makes
ours a *derivative*, which is what BY-SA's share-alike clause is about, and
compliance costs one line. So:

```css
/* Forgejo logo © Caesar Schinas, CC BY-SA 4.0. https://forgejo.org
   The mark ships two-color (#f60 outer branch + top circle, #d40000 inner
   branch + lower circles). Recolored to a flat #d40000 for button use, which
   makes our copy a derivative — hence this notice and the README credit. */
```

A comment in `brands-custom.css` plus a line in the README is enough — the
footer stays LittleLink-only (§5.3). With Codeberg retired, Forgejo is the only
asset on the page carrying any condition.

**Also update in `index.html`:** `<title>`, `<h1>`, tagline, `meta description`,
`meta author`, `link rel=canonical` → `https://links.kehvyn.dev`, and uncomment
the Open Graph / Twitter block (v3.11.0 ships it commented out). `og:url` and
`og:image` must be absolute URLs.

Keep the live page's voice — "Kehvyn's Stuff" / "All the places I am." — unless
Kevin wants a rewrite.

### 5.2 QR button icon

No QR glyph exists in either submodule (checked). The nearest core icons are
`generic-phone.svg` and `generic-computer.svg`, neither of which reads as
"QR code". Hand-author a small `site/images/icons-custom/qr.svg` — three finder
squares plus a scatter of modules, flat `#fff` to match convention, square
`viewBox`. It sits on a `button-default` button, so white-on-dark works in both
themes.

### 5.3 Footer, and no privacy page

**No privacy page.** The site is static files on Caddy with no analytics, no
cookies, no forms, and no third-party requests — there is nothing to disclose.
Delete upstream's `privacy.html` and don't link it. (If a privacy policy is ever
needed, that means something changed and the policy should be written to match
whatever that is.)

**Footer: credit LittleLink.** Upstream's default is:

```html
<footer>
  <a href="privacy.html">Privacy Policy</a> | Build your own by forking
  <a href="https://littlelink.io" target="_blank" rel="noopener">LittleLink</a>
</footer>
```

Drop the privacy link, keep the credit — **and nothing else**. The LittleLink
attribution is the footer's entire contents. In particular the Forgejo CC BY-SA
attribution (§5.1) does *not* go here; it lives in a CSS comment and the README.

**Theme: keep `theme-auto`.** The `<html class="theme-auto">` default stays. Both
the brand palette (§6) and the QR modal (§4) must therefore be checked in light
*and* dark.

## 6. Logo & image generation

**Source:** `/home/kevin/repos/starburst-digital/public/favicon.svg` — 128×128
viewBox, four shapes, no fonts, no filters, no external refs, so it rasterizes
cleanly at any size. Palette:

| Role | Hex |
|---|---|
| Circle / deep green | `#15564a` |
| Sun / gold | `#f0b13c` |
| Waves / mint | `#9fe8cf` |

Matching Astro tokens in that repo: `--color-primary: hsl(168 60% 21%)`,
`--color-secondary: hsl(40 90% 55%)`, `--color-light: hsl(150 20% 96%)`,
`--color-dark: hsl(172 15% 18%)`.

*(Naming: the business is **Green Cove Digital**. `starburst-digital` is just a
stale repo directory name — use "Green Cove Digital" in alt text, `og:site_name`,
and anywhere else the brand is spelled out.)*

**"Can we just use the SVG?" — partly.** `<img src="logo.svg">` and
`<link rel="icon" type="image/svg+xml">` both work in every current browser, so
the on-page avatar and the favicon can be pure SVG. PNGs are still required for:

- **Open Graph / Twitter cards** — no major platform renders SVG previews.
- **`apple-touch-icon`** — needs a 180×180 PNG.
- Legacy-browser favicon fallback (cheap insurance, one 32×32 PNG).

So: **SVG primary, PNGs generated as fallbacks.** Keep LittleLink's existing
`avatar.png` + `avatar@2x.png` srcset pair — the v3.11.0 markup already declares
`width="128" height="128"` and `srcset="…@2x.png 2x"`, and a PNG avatar sidesteps
any SVG-scaling quirk in the one image that's guaranteed above the fold.

**Deliverable:** `scripts/gen-images.sh` — reads `site/images/logo.svg`, writes:

| Output | Size | Purpose |
|---|---|---|
| `site/images/avatar.png` | 128×128 | avatar 1× |
| `site/images/avatar@2x.png` | 256×256 | avatar 2× |
| `site/images/favicon.png` | 32×32 | legacy favicon |
| `site/images/apple-touch-icon.png` | 180×180 | iOS home screen |
| `site/images/og.png` | 1200×630 | social card |

`og.png` is the odd one out: the logo is square, the card is 1.91:1. Render the
logo centered on a solid `#15564a` (or `#f3f7f5`) field rather than stretching it.

**Renderer — a real constraint.** On this machine `rsvg-convert`, `inkscape`,
and `resvg` are all **absent**; only ImageMagick 7 (`magick`) is installed.
ImageMagick falls back to its own weak internal MSVG renderer unless librsvg is
delegated, which risks visible artifacts on this logo's round-capped stroked
wave paths. The script should probe in order —
`rsvg-convert` → `resvg` → `magick` — and **warn loudly** when it lands on
`magick`. Installing `librsvg2-tools` (one package) is the recommended fix.
Whichever runs, eyeball `avatar.png` at 1× before committing: the two wave
strokes and the `opacity: 0.55` layer are where a bad rasterizer shows.

The script must be idempotent and safe to re-run; PNGs are committed, since the
site has no build step.

**Also update:** the two `<meta name="theme-color">` tags (currently
`#ffffff` / `#121212`) to brand values, and the avatar's `alt` text.

## 7. Keeping in sync with LittleLink

**Deliverable:** `scripts/sync-littlelink.sh`

```
sync-littlelink.sh            copy vendored files from submodules → site/
sync-littlelink.sh --check    exit 1 on any drift; print a diff. No writes.
sync-littlelink.sh --update   git submodule update --remote first, then copy
```

Copy exactly the vendored list in §3 and nothing else. `--check` is what makes
this trustworthy: it turns "did someone hand-edit vendored CSS?" into a
one-command answer, and it can gate a pre-commit hook or CI job later.

**`index.html` is deliberately excluded.** Upstream changes its markup between
releases (v3.11.0 alone rewrote the nav, dropped `role="button"`, added preloads
and `theme-color`). Auto-merging that would destroy our page. Instead, on
`--update` the script should **print** `git diff` of upstream's `index.html`
between the old and new submodule SHAs, so markup improvements can be
hand-ported. (`privacy.html` is simply not carried — §5.3.)

**Upgrade workflow:**

1. `scripts/sync-littlelink.sh --update`
2. Read the printed `index.html` diff; hand-port anything worth having.
3. Diff `brands.css` for new brand classes that could replace something in
   `brands-custom.css` (e.g. if upstream ever ships Forgejo — drop ours if so).
4. Re-run `gen-images.sh` / `gen-qr.py` only if their inputs changed.
5. Open the page in light and dark, check the QR still scans, commit the
   submodule bump and the synced files together.

**Optional:** the page uses 7 of the 123 vendored icons. A `--prune` mode could
copy only referenced icons, cutting the deployed tree substantially. Nice to
have; not required, and it complicates `--check`. Decide later — dropping
littlelink-extended (§5.0) already removes 76 of them.

## 8. Deployment

**Today:** `rsync` of `site/` to `personal:/var/www/links`, run by hand. Caddy
serves that directory as static files. No script, nothing written down.

**Deliverable:** `scripts/deploy.sh` — the same thing, made repeatable.

```sh
DEST="personal:/var/www/links/"
rsync -avz --delete          site/ "$DEST"    # default: deploy
rsync -avz --delete --dry-run site/ "$DEST"   # with -n: show what would change
```

Three details that matter:

- **Trailing slash on `site/`** — `site/` copies the *contents*; `site` would
  create `/var/www/links/site/`. Easy to get wrong, breaks the whole deploy.
- **`--delete` is required but sharp.** Without it, retired files linger — the
  live box currently holds an older build, and after this rebuild it would keep
  serving a stale `privacy.html` and a `codeberg.svg` that nothing references.
  With it, anything in `/var/www/links` that isn't in `site/` is destroyed.
  **Confirm nothing else lives in that directory before the first `--delete`
  run** — it's a shared-looking path, and Caddy config or certs sitting there
  would be wiped.
- **`-n` for a dry run.** Deploying is the common case and should be one
  command; the preview stays available behind a flag for when the diff matters.

Worth adding: a `sync-littlelink.sh --check` call at the top of `deploy.sh`, so
hand-edited vendored CSS gets flagged (a warning, not a block) before it goes
live.

## 9. Repo layout when done

```
kehvyn-links/
├── SPEC.md
├── README.md                    ← to write: how to build & deploy
├── mise.toml                    uv + python; `mise run gen:qr`
├── .gitmodules
├── scripts/
│   ├── sync-littlelink.sh
│   ├── gen-images.sh
│   ├── gen-qr.py
│   └── deploy.sh
├── sources/
│   └── littlelink/              (submodule, v3.11.0)
└── site/                        ← deployable root, exactly as served
    ├── index.html
    ├── css/{reset,style,brands,brands-custom,site}.css
    ├── fonts/
    └── images/
        ├── logo.svg, avatar.png, avatar@2x.png, favicon.png,
        │   apple-touch-icon.png, og.png, qr.svg
        ├── icons/               (vendored)
        └── icons-custom/        forgejo.svg, qr.svg
```

`site/images/logo.svg` is the *Green Cove Digital* mark (§6);
`site/images/icons-custom/forgejo.svg` is the Forgejo one (§5.1). Keeping those
names distinct is why the Forgejo file was renamed out of the root rather than
left as `logo.svg`.

## 10. Acceptance criteria

- [ ] Page shows exactly the eight links in §5 plus the QR button, every `href`
      resolving (no `#`). No Codeberg.
- [ ] QR button opens a native `<dialog>`; the code scans to
      `https://links.kehvyn.dev` in light **and** dark theme.
- [ ] QR modal closes via button and `Esc`; works with JS disabled on a
      Baseline browser; works via fallback on pre-26.2 iOS Safari.
- [ ] Avatar, favicon, apple-touch-icon, and OG image all use the Green Cove
      logo; `gen-images.sh` reproduces every raster from the SVG.
- [ ] `sync-littlelink.sh --check` exits 0 on a clean tree.
- [ ] All vendored CSS is byte-identical to the submodules; every local style
      lives in `brands-custom.css` or `site.css`.
- [ ] Forgejo button is `#000000` / white text (21:1, AAA) with a `#d40000` icon
      that reads clearly at 20px next to the GitHub button — the two share a
      shell on purpose, so confirm the red logo separates them at a glance.
- [ ] Footer contains the LittleLink credit and nothing else; no `privacy.html`
      anywhere in the tree or on the server.
- [ ] `deploy.sh` leaves `/var/www/links` containing exactly the contents of
      `site/`; `-n` previews the same run without writing.
- [ ] No console errors; no external network requests at runtime (fonts,
      icons, and QR are all local).
- [ ] Lighthouse accessibility 100; page weight not worse than the current live
      site.

## 11. Decisions log

Everything previously open is now settled:

| Question | Decision |
|---|---|
| Deploy | `rsync site/ personal:/var/www/links/`, scripted (§8) |
| Brand name | **Green Cove Digital** (`starburst-digital` is a stale dir name) |
| Privacy page | **Drop it** — static files, no data collected (§5.3) |
| Footer | LittleLink credit only, nothing else (§5.3) |
| Theme | Keep `theme-auto` (§5.3) |
| Codeberg | **Retired** — Forgejo replaces it (§5) |
| Forgejo colors | `#000000` bg / white text (21:1) + `#d40000` logo (§5.1). **Supersedes** the original `#d40000` bg / white text, which shipped too loud and rested on a mis-verified claim about icon conventions |
| Forgejo licence | CC BY-SA 4.0, Caesar Schinas; CSS comment + README (§5.1) |
| littlelink-extended | **Drop the submodule** — nothing uses it now (§5.0) |

The one judgement call deliberately deferred: whether `sync-littlelink.sh` gets
a `--prune` mode (§7). Not needed to ship.
