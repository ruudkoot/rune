# Roadmap: Code-Generated Images in `runedoc` and the `lib/plot` Visual Gallery

**The owner decided this roadmap during the 2026-12-09/10 review session. `runedoc` moves to Rune-only (`runedoc.plan` in `RUNE_ONLY_PLANS` alongside `rhc.plan` and `rprolog.plan`, retiring its six non-Rune host builds) and gains an extensible, type-checked, batched artifact-generation architecture whose first artifact kind is SVG figures rendered from `lib/draw` (`Draw.scene`) expressions inside Standard ML doc comments (`Figure:` / `Figure (slug):`), with complete visual documentation of `lib/plot` across all five of its signatures as the first deliverable. `runedoc` itself stays lean, frontend-only, and isolated from arbitrary library execution: it parses and elaborates every figure expression statically (lazily loading `lib/draw` only for libraries that actually declare figures), emits a single batched SML renderer program per library compiled via `rune --units` and executed in one bounded `bin/runevm` process, consumes the resulting compact SVG 1.1 files (`fig/*.svg`) alongside a deterministic `Pickle.hash` manifest (`artifacts.tsv`), and emits GitHub Flavored Markdown (`![alt](...)`) with a collapsed `<details><summary>Code</summary>` block. `FontBook.default ()` (the memoized pure-SML `FontBuiltin` font) guarantees byte-identical SVGs across developer machines and CI; static SVG compaction in `lib/svg` (`SvgDraw`) shrinks plots by 5x-10x to avoid Git repository bloat; `runedoc --check` stays pure and millisecond-fast via `artifacts.tsv` while a scoped `docs-figures` runner job verifies byte-identical re-renders whenever graphics or docgen code changes.**

- **Dedicated `Figure:` / `Figure (slug):` syntax backed by a generic `DocArtifacts` registry (`D1`, `D2`).** Authors write a `Figure:` (or named `Figure (slug):`) reserved paragraph whose prose is the GFM alt text / caption, followed by a 4-space indented `DocText.CodeBlock` (or inline backticks for short one-liners) containing an SML expression of type `Draw.scene`. Internally, `DocIR` and `src/doc/docartifacts.sml` model every generated output through a typed `artifact_kind` registry—so future code-generated artifacts (`Table:`, `Output:`, `Image:`, `Math:`) reuse the exact same elaboration, batching, manifest, caching, and site-verification machinery with zero re-architecture.
- **GFM 0.29 + GitHub SVG-as-image compatibility enforced end to end (`D3`, `D4`).** Inline `<svg>` is stripped by GitHub's HTML sanitizer, so every figure is written as a standalone `.svg` file under `docs/lib/<name>/fig/` referenced via standard GFM image syntax `![alt](../fig/<id>.svg)` (§6.4) followed by a collapsed `<details><summary>Code</summary>` fenced SML block. Every emitted SVG targets SVG 1.1 (`Svg.Svg1_1`: `xlink:href`, split `fill-opacity`/`stroke-opacity`, explicit `xmlns`, `width`, `height`, `viewBox`), passes `SvgEdit.sanitize` and `SvgValidate.validate Svg.Svg1_1` with zero errors, embeds glyph outlines as vector paths (zero browser font dependency), permits `data:image/png;base64,` rasters while forbidding scripts/event handlers/external URIs, and requires opaque backgrounds for GitHub Light and Dark Mode legibility.
- **Compact static SVG export keeps Git lean (`D10`, `E1`).** Empirical M17 measurements in [plot.md](../lib/plot.md) recorded 839 KiB for a 4-panel `lib/plot` SVG (~210 KiB/panel) because `SvgDraw.fromDraw` retains interactive `Draw.Tagged` picking wrappers, duplicates every glyph outline inline, and defaults to `precision = 6` with `compactPaths = false`. Adding a static export mode (`SvgDraw.fromDrawWith` / `SvgDraw.staticOptions`) that strips `Draw.Tagged`, deduplicates repeated `(font, glyphId, sizePt)` outlines into `<defs>`/`<use>`, prunes unused `<defs>`, and serializes at `precision = 2` with `compactPaths = true` reduces plot SVGs by an expected 5x-10x (~15-40 KiB/plot), backed by a per-SVG byte budget in `runedoc`.
- **100% deterministic typography via `FontBook.default ()` (`D5`, `E3`).** GitHub Actions ([.github/workflows/check.yml](../../../.github/workflows/check.yml)) installs no TeX Live or Latin Modern fonts. Doc figures must use pure-SML `FontBook.default ()` (already memoized once per process in [font_builtin.sml](../../../lib/font/font_builtin.sml)), and static lint rejects host-font APIs (`FontBook.withSystemFonts`, `FontBook.addDirectory`, `Random.fromEntropy`). Experiment `E3` audits `FontBuiltin` legibility at plot title, axis, tick, and LaTeX math sizes before the `lib/plot` gallery waves begin.
- **Rune-only `runedoc`, single-process batching, and split freshness checks (`D6`, `D7`, `D8`).** `runedoc` drops its six non-Rune host builds (`M1`, moving `runedoc.plan` into `RUNE_ONLY_PLANS` like `rhc` and `rprolog`), letting it use Rune's Basis extensions (such as `Subprocess` for `--render`) and Rune-only libraries directly while keeping `runedoc.rbc` lean and isolated from arbitrary library execution. `runedoc --artifacts-program` emits one batched SML renderer per library (compiled once via `rune --units` against the warm `UnitStore` cache and run in a single bounded `bin/runevm` process sharing memoized `FontBook` and Tier-2 JIT code). `runedoc --check` verifies `artifacts.tsv` (`Pickle.hash` over canonical source + SVG bytes), file existence, byte budgets, and zero orphaned `.svg` files in milliseconds with zero VM execution—while a scoped `docs-figures` test job in `tests/runner` re-renders the batch and asserts byte-for-byte SVG identity whenever `lib/plot`, `lib/draw`, `lib/svg`, `lib/font`, or `src/doc` change.
- **Complete `lib/plot` visual gallery across all five signatures (`D13`, `D14`).** Waves 1-3 (`M8`-`M10`) add 70 self-contained, copy-pasteable `Figure:` examples covering every distinct plot family in `PLOT` (all 13 2D mathematical layers, all 7 3D layers, all 29 statistical layers, and multi-panel `grid`/`pairs`/`jointPlot`), `PLOT_STAT` (grouped combinators and `facetWrap`/`facetGrid`), `PLOT_CALENDAR` (civil-date, instant, business-day, step-hold, candlestick, OHLC, recession bands, and event markers), `PLOT_THEME` (all 6 curated themes), and `PLOT_SCALE` (all continuous scales and perceptual colormaps), while keeping `PLOT.md` well below `DocSite.pageLimit = 150000`.

This roadmap plans six tracks across five hard gates (`G0`-`G4`):

- **I — Comment Grammar, `DocIR` & Elaboration (`src/doc`):** `Figure:` / `Figure (slug):` parsing in `DocText`, extensible `DocIR` artifact nodes, `DocArtifacts` registry, lazy `lib/draw` elaboration, determinism lint, and `--dump-ir` / `--lint`.
- **S — Compact Static SVG & Typography (`lib/svg`, `lib/font`):** `SvgDraw` static export (tag stripping + `<defs>`/`<use>` glyph deduplication), SVG 1.1 compaction/sanitization/validation pipeline, and `E3` `FontBuiltin` outline audit.
- **R — Batched Execution & Incremental Caching (`src/doc`, `Makefile`, `scripts/install.sh`):** Single-program per-library batch codegen (`--artifacts-program`), `rune --units` warm compilation, incremental skip via `artifacts.tsv`, and optional `--render` driver for installed `runedoc`.
- **G — GFM Emission, `DocSite` Lifecycle & Safety (`src/doc`):** `DocMarkdown.image`, collapsed `<details><summary>Code</summary>`, `artifacts.tsv` (`Pickle.hash`), `.svg` orphan/staleness tracking in `DocSite.existing`, `DocSite.verify` asset-link verification, per-SVG byte budget, and `lib/markdown` GFM round-trip verification.
- **P — `lib/plot` Visual Documentation Gallery (`lib/plot`, `docs/lib/plot`):** Complete figure coverage across `PLOT`, `PLOT_STAT`, `PLOT_CALENDAR`, `PLOT_THEME`, and `PLOT_SCALE`.
- **T — Tests, Oracles, Documentation & Experiments (`tests/doc`, `tests/runner`, `docs/`):** `tests/doc` fixtures, `docs-figures` byte-identity freshness job, `perf-check` (`bin/rune-budget`), `E1`-`E3` measurements, and `docs/doc-comments.md` / `docs/lib/conventions.md` / `share/man/runedoc.1` updates.

Written on `2026-12-10` in the `image_roadmap_plan` worktree. All core architectural decisions (`D1`-`D8`) reflect the owner's 2026-12-09/10 review choices; empirical sizing and timing thresholds (`D10`, `D11`) are calibrated by experiments `E1`-`E3`.

What it rests on:

- **The codebase:** inspection of [runedoc.build](../../../runedoc.build), [src/doc/doctext.sml](../../../src/doc/doctext.sml), [src/doc/docir.sml](../../../src/doc/docir.sml), [src/doc/docanchor.sml](../../../src/doc/docanchor.sml), [src/doc/docmarkdown.sml](../../../src/doc/docmarkdown.sml), [src/doc/docexamples.sml](../../../src/doc/docexamples.sml), [src/doc/docelab.sml](../../../src/doc/docelab.sml), [src/doc/docpage.sml](../../../src/doc/docpage.sml), [src/doc/docsite.sml](../../../src/doc/docsite.sml), [src/doc/docmain.sml](../../../src/doc/docmain.sml), [lib/compiler/util/pickle.sml](../../../lib/compiler/util/pickle.sml), [lib/markdown/markdown_sig.sml](../../../lib/markdown/markdown_sig.sml), [lib/draw/draw_sig.sml](../../../lib/draw/draw_sig.sml), [lib/svg/svg_draw_sig.sml](../../../lib/svg/svg_draw_sig.sml), [lib/svg/svg_draw.sml](../../../lib/svg/svg_draw.sml), [lib/svg/svg.sml](../../../lib/svg/svg.sml), [lib/svg/svg_edit_sig.sml](../../../lib/svg/svg_edit_sig.sml), [lib/svg/svg_validate_sig.sml](../../../lib/svg/svg_validate_sig.sml), [lib/font/font_book_sig.sml](../../../lib/font/font_book_sig.sml), [lib/font/font_book.sml](../../../lib/font/font_book.sml), [lib/font/font_builtin.sml](../../../lib/font/font_builtin.sml), [lib/plot/plot_sig.sml](../../../lib/plot/plot_sig.sml), [lib/plot/plot_stat_sig.sml](../../../lib/plot/plot_stat_sig.sml), [lib/plot/plot_calendar_sig.sml](../../../lib/plot/plot_calendar_sig.sml), [lib/plot/plot_theme_sig.sml](../../../lib/plot/plot_theme_sig.sml), [lib/plot/plot_scale_sig.sml](../../../lib/plot/plot_scale_sig.sml), [lib/plot/plot.sml](../../../lib/plot/plot.sml), [Makefile](../../../Makefile), [tests/runner/main.sml](../../../tests/runner/main.sml), [tests/runner/docchecks.sml](../../../tests/runner/docchecks.sml), [tests/runner/tools.sml](../../../tests/runner/tools.sml), and [.github/workflows/check.yml](../../../.github/workflows/check.yml).
- **Related Rune plans & docs:** [docgen.md](../docgen.md), [quickcheck.md](../quickcheck.md), [lib/plot.md](../lib/plot.md), [lib/svg.md](../lib/svg.md), [docs/doc-comments.md](../../doc-comments.md), [docs/lib/conventions.md](../../lib/conventions.md), and [docs/architecture.md](../../architecture.md).
- **External specifications:** GitHub Flavored Markdown Spec 0.29 (<https://github.github.com/gfm/>), W3C SVG 1.1 Second Edition / SVG 2, and GitHub's Markdown/SVG-as-image sanitization and CSP model.

---

## Status

| Milestone | Track | Size | Depends on | Gate | Status |
|---|---|---|---|---|---|
| M0. Full roadmap (`docs/plans/docs/images.md`) | — | M | — | G0 | done 2026-12-10 |
| M1. Retire non-Rune host builds of `runedoc` (`runedoc.plan` -> `RUNE_ONLY_PLANS`) | R, T | S | M0 | — | done 2026-12-10 |
| M2. `Figure:` / `Figure (slug):` comment syntax, `DocIR` artifact nodes, `--lint` & `--dump-ir` | I | M | M1 | — | done 2026-12-10 |
| M3. `DocArtifacts` registry, lazy `lib/draw` elaboration, determinism lint & `--artifacts-program` codegen | I, R | L | M2 | G1 | done 2026-12-10 |
| M4. Compact static SVG 1.1 export (`SvgDraw` tag stripping + `<defs>`/`<use>` glyph dedup) & experiment `E1` | S | M | M0 | G1 | done 2026-12-10 |
| M5. Batched renderer integration (`make docs`, `rune --units` cache, `--render` driver via `Subprocess`) & experiment `E2` | R | M | M3, M4 | G2 | done 2026-12-10 |
| M6. GFM Markdown emission, `artifacts.tsv` (`Pickle.hash`), `DocSite` `.svg` lifecycle, `lib/markdown` GFM check & `tests/doc` | G, T | L | M3, M5 | G2 | done 2026-12-10 |
| M7. Scoped `docs-figures` freshness job, `doc-comments.md`/`conventions.md`/`runedoc.1`, and `E3` `FontBuiltin` audit | T, S | M | M6 | G3 | done 2026-12-10 |
| M8. `lib/plot` Gallery Wave 1: `PLOT` 2D & 3D mathematical layers (21 figures) | P | L | M7 | — | done 2026-12-10 |
| M9. `lib/plot` Gallery Wave 2: `PLOT` statistical layers & multi-panel composition (30 figures) | P | L | M7 | — | done 2026-12-10 |
| M10. `lib/plot` Gallery Wave 3: `PLOT_STAT`, `PLOT_CALENDAR`, `PLOT_THEME`, `PLOT_SCALE` (19 figures) | P | M | M7 | G4 | done 2026-12-10 |
| M11. Full verification sweep (`make check`, `perf-check`, `test-install`, byte-budget sign-off) | T | S | M8, M9, M10 | G4 | done 2026-12-10 |

**Parallelism in the DAG:**

- Immediately after `M0`, Track `I`/`R` (`M1` -> `M2` -> `M3`, inside `Makefile`/`src/doc`) and Track `S` (`M4`, inside `lib/svg`) have zero mutual dependencies and proceed in parallel up to Gate `G1`.
- Once `G3` (`M7`) passes—meaning the full Rune-only `runedoc` + batched renderer + GFM verification + `FontBuiltin` visual legibility gate is green—all three `lib/plot` gallery waves (`M8` math 2D/3D, `M9` statistical & multi-panel, `M10` `PLOT_STAT`/`PLOT_CALENDAR`/`PLOT_THEME`/`PLOT_SCALE`) touch disjoint sections/files of `lib/plot/` and can proceed in parallel before final sign-off in `M11`.

---

## The request, critical objections, and owner decisions

### The owner's draft brief (verbatim)

> - this is a draft roadmap to allow image generation in the runedoc generated documentation
>   - read critically and object where you disagree
> - the idea here is that comments can contain a piece of code that can generate an image using lib/draw. then runedoc renders it to an svg that is included in the generated documentation
> - performance is a concern: possibly runedoc will need to batch the image generation to avoid the time it takes to regenerate all documentation
> - ensure we are compatible with github flavored markdonw: https://github.github.com/gfm/
> - the first use case (part of this roadmap) is to enhance the lib/plot documentation to show examples of all the various kinds of plots it can create
> - in the future (so not part of this roadmap) we may allow more types of things to be generated by code in comments

### Critical objections raised during review (2026-12-09)

1. **`runedoc` is frontend-only and should not evaluate arbitrary library code in-process (even after becoming Rune-only).**
   [runedoc.build](../../../runedoc.build) currently embeds only `unicode`, `json`, and `lib/compiler/frontend.build`, and is compiled by all seven SML systems (`runedoc.plan`, `runedoc-host-builds`, `make check-cross`). Meanwhile `lib/font`, `lib/draw`, and `lib/plot` are Rune-only libraries ([AGENTS.md](../../../AGENTS.md), [plot.md](../lib/plot.md) `D9`), and `runedoc` must document arbitrary libraries—including future user libraries outside the Rune tree—that it cannot pre-link into `runedoc.rbc`. Linking `lib/draw`/`lib/svg`/graphics stacks into `runedoc.rbc` would also bloat `runedoc.rbc`, regress `bin/rune-budget` (`runedoc-ir`/`runedoc-page`), and expose `runedoc` to figure OOMs or hangs.
   **Resolution:** Per the owner's 2026-12-10 follow-up decision, drop the cross-host requirement for `runedoc` (`M1`, moving `runedoc.plan` into `RUNE_ONLY_PLANS` alongside `rhc.plan` and `rprolog.plan`), **and** keep figure evaluation in a batched, bounded `bin/rune --units` + `bin/runevm` child execution following `--examples` and `--laws` (`D6`, `D7`). Making `runedoc` Rune-only eliminates six host builds and `doc-cross`, lets `runedoc --render` invoke Rune's native `Subprocess` cleanly without 6-host Basis portability workarounds, and allows `runedoc` to depend on Rune-only libraries when helpful, while keeping `runedoc --check` pure, lean, and millisecond-fast.

2. **GFM specification compliance alone does not guarantee GitHub SVG rendering.**
   Raw inline `<svg>...</svg>` is syntactically valid GFM raw HTML (§4.6), yet GitHub's HTML sanitizer strips `<svg>` completely. Standalone `.svg` files linked via GFM image syntax `![alt](path.svg)` (§6.4) render via `<img src="...">` in non-interactive SVG-as-image mode under strict CSP (`default-src 'none'; style-src 'unsafe-inline'; sandbox`). Furthermore, transparent-background SVGs with dark axes/text become unreadable in GitHub Dark Mode.
   **Resolution:** Emit standalone `.svg` files under `docs/lib/<name>/fig/`, serialize under `Svg.Svg1_1` (`xlink:href`, split `fill-opacity`/`stroke-opacity`, explicit `xmlns`/`width`/`height`/`viewBox`), run `SvgEdit.sanitize` + `SvgValidate.validate Svg.Svg1_1`, disallow scripts/event handlers/external URIs while allowing `data:image/png;base64,` for rasterized layers like `Plot.complexDomain`, require opaque backgrounds by default (warning/failing on `background = NONE` unless opted out), and verify generated Markdown parses cleanly through Rune's own `lib/markdown` (`D3`, `D4`).

3. **Unoptimized `SvgDraw` output would add 10-14 MB of bloated SVGs to Git.**
   M17 benchmarks in [plot.md](../lib/plot.md) measured a 4-panel `lib/plot` SVG at **839 KiB** (~210 KiB/panel) because `SvgDraw.fromDraw` emits `<g id="tag-..." data-rune-tag-id="..." role="...">` around every interactive `Draw.Tagged` node (up to 2,000 per scatter layer in [plot.sml](../../../lib/plot/plot.sml)), duplicates full glyph `<path>` outlines on every single character, and `Svg.defaultWriteConfig` uses `precision = 6` with `compactPaths = false`.
   **Resolution:** Include `M4` in scope: add a compact static export mode to `SvgDraw` (`D10`) that strips `Draw.Tagged`, deduplicates repeated `(font, glyphId, sizePt)` outlines into `<defs>` + `<use xlink:href="#gN" x="..." y="..."/>`, runs `SvgEdit.pruneUnusedDefs`, and writes `Svg.Svg1_1` at `precision = 2` with `compactPaths = true`, targeting 5x-10x smaller SVGs (~15-40 KiB/plot) plus a hard per-SVG byte budget in `runedoc` (`D11`).

4. **Host fonts break byte-identical `make check-docs` between developer machines and CI.**
   [.github/workflows/check.yml](../../../.github/workflows/check.yml) does not install Latin Modern (`fonts-lmodern`) or TeX Live. Any figure calling `FontBook.withSystemFonts ()` would emit different `<path>` outlines locally versus in CI, breaking `make check-docs`.
   **Resolution:** Mandating `FontBook.default ()` (pure-SML `FontBuiltin`, already memoized once per process in [font_builtin.sml](../../../lib/font/font_builtin.sml)) ensures byte-identical SVGs across every Linux, macOS, Windows, and CI environment with zero committed `.otf` binaries (`D5`). Static lint rejects `FontBook.withSystemFonts`, `FontBook.addDirectory`, and `Random.fromEntropy` inside figure code, and experiment `E3` audits `FontBuiltin` legibility on real plots before authoring the full `lib/plot` gallery.

5. **Single-line backticks do not scale to multi-line plot code, and raw directives do not belong in `lib/*/README.md`.**
   Inline `` `...` `` in `DocText.inlines` collapses newlines into spaces (`DocText.codeLine`) and forbids blank lines—already cramped for one-line `Example:` claims and unworkable for 10-20 line plot recipes. Meanwhile, `lib/<name>/README.md` is rendered directly by GitHub when browsing source directories ([doc-comments.md](../../doc-comments.md)), so putting raw `Figure:` directives there would show raw unrendered syntax on GitHub.
   **Resolution:** Pair `Figure:` / `Figure (slug):` prose (the alt text / caption) with an immediately following 4-space indented `DocText.CodeBlock` (plus optional inline backticks for genuine one-liners), and restrict `Figure:` to `.sml` doc comments (signature overviews, section prose, entries, and structures; `D1`).

6. **`make check-docs` must stay fast on unrelated changes while still catching visual drift when `lib/plot`/`lib/draw`/`lib/svg` change.**
   Recompiling and re-rendering ~60 plots on every `make check-docs` would slow down every unrelated compiler or VM edit; conversely, checking only Markdown links would miss silent rendering regressions when `lib/plot/plot.sml` or `lib/svg/svg_draw.sml` changes.
   **Resolution:** Split freshness into two complementary layers (`D8`):
   - **Instant static check (`runedoc --check`, part of `check-docs-generated`):** compares a committed `artifacts.tsv` manifest (`Pickle.hash` of canonical figure source and SVG bytes) against sources and on-disk `fig/*.svg` files in milliseconds, catching any edited comment, missing SVG, corrupted SVG, or orphaned `.svg` file with zero VM execution.
   - **Scoped dynamic check (`docs-figures` in `tests/runner`):** covered by `covers:lib/plot/*`, `lib/draw/*`, `lib/svg/*`, `lib/font/*`, `src/doc/*` (and run in full `make check` / `--profile docs`), compiling the single batched program with `rune --units` and asserting byte-for-byte identity against committed `docs/lib/*/fig/*.svg`.

### Owner decisions recorded on 2026-12-09/10

- **A1 (Syntax & extensibility):** Dedicated `Figure:` / `Figure (slug):` + indented code block (matching `Law:` / `Law (name):`), backed internally by a generic `DocIR` / `DocArtifacts` registry so future generated kinds (`Table:`, `Output:`, `Image:`, `Math:`) share the exact same pipeline (`D1`, `D2`).
- **A2 (Code visibility on pages):** Render the GFM image followed by a collapsed `<details><summary>Code</summary>` block containing the fenced ```` ```sml ```` recipe, matching `runedoc`'s existing `Tests` and `Other implementations` blocks (`D3`).
- **A3 (Typography & font determinism):** Use `FontBook.default ()` only (100% deterministic across dev machines and CI with zero committed font binaries; audit and polish `FontBuiltin` outlines if visual review in `E3` finds rough spots; `D5`).
- **A4 (Orchestration & freshness):** Keep `runedoc`'s core pure and lean (`--artifacts-program` emits one batched SML program; `--check` verifies `artifacts.tsv` hashes + `.svg` files without spawning `rune`), orchestrate batched rendering in `make docs` (+ `--render` convenience driver via Rune's `Subprocess` for installed users) with `rune --units` caching, and verify byte-identical re-renders via a scoped `docs-figures` test in `tests/runner` (`D6`, `D7`, `D8`, `D12`).
- **A5 (Rune-only `runedoc`, 2026-12-10):** Drop the requirement for `runedoc` to be cross-host. Move `runedoc.plan` from `PLANS` to `RUNE_ONLY_PLANS` (`M1`), retiring all six non-Rune host builds (`runedoc-host-builds`, `doc-cross`, host entry points, and host install branches) following the `rhc` (`D42`) and `rprolog` (`D17`) precedent (`D6`).
- **Scope confirmation (2026-12-10):** Plan approved with `M4` compact static SVG export in `lib/svg` included in scope (`D10`).

---

## Where we are

Everything needed to build this pipeline cleanly already exists in Rune, with a few targeted gaps to close:

### `runedoc` (`runedoc.build`, `src/doc/`)

- **Build & current host wiring (to be simplified in `M1`):** [runedoc.build](../../../runedoc.build) currently depends on `libraries unicode json end`, `build/config.sml`, `lib/compiler/frontend.build`, and 20 modules under `src/doc/`. Today `runedoc.plan` sits in `PLANS` ([Makefile](../../../Makefile)) and builds across six non-Rune host compilers (`runedoc-host-builds`, `build/runedoc.{mlb,cm}`, `build/runedoc-polyml-build.sml`, `build/runedoc-mlkit.mlb`, `src/main/runedoc-{mlton,polyml,mlkit}-main.sml`, `scripts/gen-build-files.sh`, host branches in [scripts/install.sh](../../../scripts/install.sh), `docCross` in [tests/runner/oracles.sml](../../../tests/runner/oracles.sml), and the generator list in [tests/runner/tools.sml](../../../tests/runner/tools.sml)), whereas `rhc.plan` and `rprolog.plan` sit in `RUNE_ONLY_PLANS`. Moving `runedoc.plan` to `RUNE_ONLY_PLANS` in `M1` keeps `bin/runedoc.rbc` (register VM) and `bin/runedoc.stack.rbc` (stack VM, used by `bin/rune-budget --stack` and `tests/opt`) built by `bin/rune` alone while retiring all six host builds.
- **Deterministic hashing already linked:** `lib/compiler/frontend.build` includes `mid.build` -> `util.build`, which already provides `Pickle.hash : string -> string` ([pickle.sml](../../../lib/compiler/util/pickle.sml)): a fast, deterministic 128-bit `rx2fw` digest. `runedoc` needs zero new heavy dependencies to compute content hashes.
- **Comment parsing (`src/doc/doctext.sml`):** `DocText.block` parses 4-space indented paragraphs into `CodeBlock of string`, `- ` lists into `Bullets`, and `Keyword:` / `Keyword (modifier):` paragraphs into `Reserved {keyword, modifier, body}` against the closed set `DocText.keywords` (currently 15 keywords: `Raises`, `Example`, `Counterexample`, `Law`, `Complexity`, `See also`, `Area`, `Status`, `Implements`, `Pinned by`, and the 5 note kinds). `DocText.mergeCode` already joins adjacent `CodeBlock` paragraphs separated by blank lines into a single `CodeBlock`.
- **IR, elaboration, and program emission (`src/doc/docir.sml`, `docelab.sml`, `docexamples.sml`, `doclaws.sml`):**
  - `DocExamples` extracts `Example:` / `Counterexample:` snippets from signatures, resolves the canonical `open S` structure via `DocExamples.structureOf`, checks each via `DocElab.checkExample` (`val it : bool = ...`), and emits per-signature SML test harnesses under `runedoc --examples DIR`.
  - `DocElab.library (dir, prelude)` elaborates `basis`, `prelude.libraries`, and `dir` once per run into `{env : Env.env, fixity : Fixity.env}`. Libraries are elaborated under `LibraryScope.walk` matching the compiler driver.
- **Site generation, checks, and limits (`src/doc/docpage.sml`, `docmarkdown.sml`, `docsite.sml`):**
  - `DocMarkdown` has no `image` helper yet, and `DocPage.testsBlock` / `annotationsBlock` already emit `<details><summary>...</summary>\n\n...\n</details>\n\n`.
  - `DocSite.pageLimit = 150000` bytes is enforced on every generated `.md` page.
  - `DocSite.verify` checks every anchor for uniqueness and every internal page/anchor link recorded in `env.links` against the generated file list.
  - `DocSite.existing` currently scans only `.md`, `.tsv`, and `.sml` suffixes (`docsite.sml:2258`); it does not yet track `.svg` files for orphan removal or staleness detection.
  - `DocAnchor.anchor` maps every `(bound, path, name)` to a deterministic lowercase ASCII-safe anchor (`val-contour2d`, `type-continuous`, `val-op-at`).
- **GFM verification library already in-tree:** `lib/markdown` ([markdown_sig.sml](../../../lib/markdown/markdown_sig.sml)) parses CommonMark 0.31.2 + GitHub tables into typed blocks (`Paragraph`, `CodeBlock`, `HtmlBlock`, `Table`, ...) and inlines (`Image {source, title, alt}`, `Link`, `Code`, `Html`, ...), expressly built to read `runedoc` output.

### Graphics & Plotting Stack (`lib/font`, `lib/draw`, `lib/svg`, `lib/plot`)

- **`lib/font` ([font_book_sig.sml](../../../lib/font/font_book_sig.sml), [font_builtin.sml](../../../lib/font/font_builtin.sml)):**
  - `FontBook.default ()` returns a font book containing only the pure-SML embedded text + OpenType `MATH` fallback font (`FontBuiltin.defaultFont ()`), which is memoized in `val cachedFont : OpenType.font option ref = ref NONE` so repeated calls in one VM process pay synthesis cost once.
  - `FontBook.withSystemFonts ()` scans host `/usr/share/fonts` and TeX directories—non-deterministic across machines and missing Latin Modern on Ubuntu 24.04 CI runners ([.github/workflows/check.yml](../../../.github/workflows/check.yml)).
- **`lib/draw` ([draw_sig.sml](../../../lib/draw/draw_sig.sml), [library.build](../../../lib/draw/library.build)):**
  - `Draw.scene = {widthPt : real, heightPt : real, background : Color.t option, root : Draw.node}` is Rune's pure native 2D vector hub (with `Draw3d` projecting 3D scenes into `Draw.scene`). Zero XML/SVG/PNG dependencies.
- **`lib/svg` ([svg_draw_sig.sml](../../../lib/svg/svg_draw_sig.sml), [svg_draw.sml](../../../lib/svg/svg_draw.sml), [svg.sml](../../../lib/svg/svg.sml), [svg_edit_sig.sml](../../../lib/svg/svg_edit_sig.sml), [svg_validate_sig.sml](../../../lib/svg/svg_validate_sig.sml)):**
  - `SvgDraw.fromDraw : Draw.scene -> Svg.document` converts `Draw.scene` to SVG, setting `width`, `height`, and `viewBox`, turning `GlyphRun`/`Paragraph`/`Math` into filled `<path>` contours, embedding `Draw.Raster` as `<image href="data:image/png;base64,...">`, and wrapping every `Draw.Tagged` node in `<g id="tag-N" data-rune-tag-id="N" role="...">`.
  - `Svg.write` supports `profile = Svg.Svg1_1` (emitting `xlink:href` + `xmlns:xlink` via `mkHrefAttr` and splitting RGBA colors into SVG 1.1 `fill` + `fill-opacity` via `Color.toSvg1_1`), configurable `precision`, and `compactPaths : bool`.
  - `SvgEdit.pruneUnusedDefs` and `SvgEdit.sanitize SvgEdit.defaultSanitizeConfig` (stripping `<script>`, `on*`, `<foreignObject>`, external refs, and capping `<use>` expansion) plus `SvgValidate.validate Svg.Svg1_1` already exist and are tested.
- **`lib/plot` ([library.build](../../../lib/plot/library.build), [plot_sig.sml](../../../lib/plot/plot_sig.sml), [plot_stat_sig.sml](../../../lib/plot/plot_stat_sig.sml), [plot_calendar_sig.sml](../../../lib/plot/plot_calendar_sig.sml), [plot_theme_sig.sml](../../../lib/plot/plot_theme_sig.sml), [plot_scale_sig.sml](../../../lib/plot/plot_scale_sig.sml)):**
  - Requires `draw`, `font`, `math`, `random`, `calendar`, etc., and intentionally does **not** require `svg`.
  - All 6 curated themes in [plot_theme.sml](../../../lib/plot/plot_theme.sml) (`publication`, `classic`, `minimal`, `ggplotGray`, `dark`, `tufte`) default to `432 x 288 pt` with explicit opaque `background` colors (`Color.white` or dark `(18, 21, 28)`).
  - `Plot.complexDomain` emits a `Draw.Raster` ([plot.sml](../../../lib/plot/plot.sml)), while scatter layers wrap up to 2,000 points individually in `Draw.Tagged`.
  - Current generated `docs/lib/plot/sig/` page sizes: `PLOT.md` 59,104 bytes (1,502 lines; 90,896 bytes below `pageLimit`), `PLOT_CALENDAR.md` 15,953 bytes, `PLOT_STAT.md` 12,442 bytes, `PLOT_SCALE.md` 7,385 bytes, `PLOT_THEME.md` 5,910 bytes.
  - Current M17 `-O2` performance baseline ([plot.md](../lib/plot.md)): 4-panel `Plot.compile` + `toDraw` takes 209.1 ms + 150.5 ms; `SvgDraw` + serialize takes 589.4 ms and produces **839 KiB** uncompacted SVG.

### Build & Test Infrastructure (`Makefile`, `tests/runner/`)

- `make docs` runs `$(RUNEDOC)` sequentially across ~60 libraries (`DOCS_BASIS`, explicit entries, `DOC_LIBS`, `DOCS_OVERVIEW`, `--palette`).
- `make check-docs-generated` runs `--basis-check`, `$(RUNEDOC) --lint ...`, and `$(RUNEDOC) ... --check` on every library; `make check-docs` adds `$(RUNE_TEST) --tier docs-consistency`.
- `make test-doc` runs `tests/doc/*.sml` and `tests/doc/*.lib` via [tools.sml](../../../tests/runner/tools.sml).

---

## Specifications and compatibility contract

### 1. GitHub Flavored Markdown (GFM 0.29) and GitHub SVG Rendering Contract

Every generated Markdown file and every generated SVG asset must satisfy both the GFM 0.29 specification (<https://github.github.com/gfm/>) and GitHub's live rendering pipeline:

1. **Image embedding (GFM §6.4):**
   - Always emit standalone `.svg` files referenced by relative path: `![escaped alt text](relative/path.svg)` on its own paragraph (blank lines before and after). Never emit inline `<svg>` (GitHub's sanitizer strips it).
   - `DocMarkdown.image {alt, src}` escapes `[`, `]`, `\`, `*`, `_`, `<`, `>`, `` ` ``, `&`, `$`, `~`, `#`, `|` in `alt` (matching `DocMarkdown.escape` without breaking single-line GFM image descriptions; newlines collapsed to spaces) and guarantees `src` is a clean POSIX relative path (`../fig/...` from `sig/` and `str/`, `fig/...` from root) containing only `[A-Za-z0-9._/-]`, so URL parens/spaces never occur.
2. **Code disclosure block (GFM §4.6 HTML block + §4.5 fenced code):**
   - Immediately after the image paragraph, emit:
     ````markdown
     <details><summary>Code</summary>

     ```sml
     <source code>
     ```

     </details>
     ````
   - Blank lines inside `<details>` are mandatory under GFM §4.6 type 6 so the fenced `sml` code block is parsed as Markdown rather than raw HTML text (identical to `DocPage.testsBlock` and `DocPage.annotationsBlock`).
   - If the SML code itself ever contains triple backticks (e.g., inside a string literal), `DocMarkdown.fenced` selects a fence longer than any run of backticks in the body (GFM §4.5).
3. **Standalone SVG 1.1 compatibility for GitHub `<img>` / Camo:**
   - Root `<svg>` carries `xmlns="http://www.w3.org/2000/svg"`, `version="1.1"`, explicit numeric `width`, explicit numeric `height`, and `viewBox="0 0 W H"` (and `xmlns:xlink="http://www.w3.org/1999/xlink"` whenever `<use>` or `<image>` uses `xlink:href`).
   - Serialized under `Svg.Svg1_1` (`Color.toSvg1_1` splits RGBA alpha into `fill-opacity`/`stroke-opacity`; `mkHrefAttr` writes `xlink:href`), ensuring uniform rendering across GitHub Camo, Chromium, Firefox, Safari/WebKit, and `librsvg-2`.
   - Zero `<script>`, zero `on*` event handler attributes, zero `<foreignObject>`, zero `<style>@import`, and zero external URIs (`http://`, `https://`, `file://`, `//`). Data URIs are permitted **only** on `<image xlink:href="data:image/png;base64,...">` (required by `Plot.complexDomain` and `Draw.Raster`).
   - Zero reliance on browser system fonts: all `GlyphRun`, `Paragraph`, and `Math` nodes are emitted as vector `<path>` outlines (deduplicated via `<defs>` + `<use>`).
   - **Light & Dark Mode legibility:** `Draw.scene` must set `#background = SOME color` (all `PlotTheme` themes already set opaque backgrounds). A figure with `#background = NONE` is rejected by default with a clear diagnostic suggesting `SOME Color.white` (or an explicit `Figure (slug, transparent):` opt-in if a future non-plot diagram intentionally wants transparency—deferred unless needed, keeping the default strict).
4. **GFM structural validation:**
   - Every generated `.md` page containing figures is parsed in tests by `Markdown.parse` (`lib/markdown`) to verify that every `Figure:` produces an exact `Markdown.Image` node whose `source` matches the generated `fig/<id>.svg`, followed by a balanced `<details>` HTML block and `CodeBlock {info = "sml", ...}`.
   - Every `.md` page remains strictly under `DocSite.pageLimit = 150000` bytes; every `.svg` file remains strictly under `DocArtifacts.maxSvgBytes` (calibrated in `E1`, initial target `131072` bytes = 128 KiB, with a `4096`-pixel dimension cap and finite positive width/height check).

### 2. Doc-Comment Language Extension (`Figure:` and `Figure (slug):`)

Extending [docs/doc-comments.md](../../doc-comments.md) and `DocText`:

```sml
(* `contour2d (cfg, f)` draws Marching Squares contour lines, optional filled
   isobands, and inline labels for `f`.

   Figure (filled): Filled contours of `sin x * cos y` with inline level labels.

       let
         val f = fn (x, y) => Math.sin x * Math.cos y
         val layer =
           contour2d
             {xRange = (~3.14159, 3.14159), yRange = (~3.14159, 3.14159),
              grid = (40, 40), levels = 9, filled = true, showLabels = true} f
       in
         toDraw (FontBook.default ())
           (single (withSizePt (360.0, 240.0)
             (withTitle "Filled contours" (plot2d [layer]))))
       end *)
```

**Grammar and rules:**

1. **Reserved keyword:** `Figure` is added to `DocText.keywords`.
   - `Figure: <caption/alt text>` — unnamed figure on the enclosing item.
   - `Figure (<slug>): <caption/alt text>` — named figure; `<slug>` must be non-empty ASCII `[a-z0-9-]` (lowercase letters, digits, hyphens, matching `DocAnchor` style; uppercase or punctuation is a lint error so filenames never collide on case-insensitive filesystems).
   - If an item (or signature overview / structure) carries **two or more** `Figure:` blocks, **every** `Figure:` on that item must carry a distinct `<slug>` (prevents fragile positional renumbering in Git diffs and external links).
2. **Code body pairing (two supported forms, one canonical IR):**
   - **Block form (standard for plots):** A `Figure:` paragraph whose body contains no trailing code block is paired with the **immediately following** `DocText.CodeBlock` (4-space indented paragraph, with internal blank lines already preserved by `DocText.mergeCode`). The `Figure:` paragraph's text (with backticked code spans rendered as plain text for `alt`, and as linked inline text if shown as a visible caption) becomes the figure's alt text; the consumed `CodeBlock` becomes the figure's SML expression (and is **not** rendered a second time as a standalone code block).
   - **Inline form (convenience for true one-liners):** If the `Figure:` paragraph is **not** followed by a `CodeBlock`, it must contain exactly one inline `` `expr` `` span (the SML expression) plus non-empty surrounding prose (the alt text). Example: ``Figure: Sine curve on `[0, 2pi]`: `toDraw (FontBook.default ()) (single (plot2d [fun2d Math.sin]))` ``.
   - **Malformed cases (hard lint errors in `runedoc --lint` and `DocSite.build`):**
     - Empty alt text / caption (GFM accessibility requires non-empty `alt`).
     - Neither a following `CodeBlock` nor a single inline code span (or ambiguous multiple inline code spans without a following `CodeBlock`).
     - Invalid `<slug>` characters or duplicate `<slug>` on the same item.
3. **Permitted attachment sites:**
   - Allowed on: `signature` overview comments, signature section `Prose` comments, `val`/`type`/`eqtype`/`datatype`/`exception` entries, and `structure` comments.
   - Forbidden on: datatype constructor comments, record field comments (rendered inside narrow Markdown table cells by `DocPage.cellOf`), `include`/`sharing` specs, and raw `lib/<name>/README.md` files (because GitHub renders `lib/<name>/README.md` directly when browsing source directories). Any `Figure:` in a forbidden site is a clear diagnostic error.
4. **Lexical scope and typechecking:**
   - Mirrors `Example:` ([docexamples.sml](../../../src/doc/docexamples.sml)): on a signature `SIG` (or entry at substructure path `P` inside `SIG`), the expression is wrapped in `let open S S.P1 ... in (<expr>) : Draw.scene end` where `S = DocExamples.structureOf SIG` (shortest required implementing structure, e.g. `Plot` for `PLOT`, `PlotTheme` for `PLOT_THEME`). On a `structure S` comment, it is wrapped in `let open S in (<expr>) : Draw.scene end`.
   - Fixity is top-level fixity (same as `Example:` and `Law:`).
   - Static determinism lint walks the parsed AST of `<expr>` and reports an error at the comment span if it references `FontBook.withSystemFonts`, `FontBook.addDirectory`, `Random.fromEntropy`, `Time.now`, `Date.fromTimeLocal`, or `OS.Process.getEnv`.

### 3. Deterministic Asset Naming and `artifacts.tsv` Manifest

1. **Asset path & ID:**
   - Every artifact gets a deterministic, case-insensitive-unique ID and relative output path:
     - Signature overview: `SIG-overview[-slug]` -> `fig/SIG-overview[-slug].svg`
     - Signature section prose (k-th prose block): `SIG-prose-k[-slug]` -> `fig/SIG-prose-k[-slug].svg`
     - Signature entry with anchor `a` (`val-contour2d`, `type-continuous`): `SIG-<a>[-slug]` -> `fig/SIG-<a>[-slug].svg`
     - Structure `S`: `str-S[-slug]` -> `fig/str-S[-slug].svg`
   - All filenames are checked for case-insensitive collisions by `DocSite.build` (existing rule at `docsite.sml:2131`).
2. **`artifacts.tsv` (committed alongside `claims.tsv` and `notes.tsv`, emitted only when a library has at least one artifact):**
   - Header: `id	kind	page	anchor	source_hash	path	content_hash	bytes`
   - Rows sorted lexicographically by `id`.
   - `source_hash`: `Pickle.hash` over a version-tagged canonical serialization of `(format_version, kind, id, opens_list, canonical_code, render_profile_version)`. Any edit to the figure code, its scope, or the renderer profile version changes `source_hash` immediately.
   - `content_hash`: `Pickle.hash` over the exact bytes of the generated file at `path`.
   - `bytes`: decimal byte size of the generated file.
   - **Zero noise on libraries without artifacts:** Libraries with 0 artifacts emit neither `artifacts.tsv` nor a `fig/` directory, keeping the existing 59 libraries' `docs/lib/` trees completely unchanged.

### 4. Generic Extensible `DocArtifacts` Boundary (Future Artifact Kinds)

Although only `Figure:` (`DrawSvg`) is implemented in this roadmap, `src/doc/docir.sml` and `src/doc/docartifacts.sml` define a kind-parametric seam so future roadmaps can add new generated artifacts without changing the orchestration, manifest, or caching layers:

```sml
(* Conceptual interface in src/doc/docartifacts.sml *)
datatype kind = DrawSvg (* Future: ImagePng | MarkdownTable | EvalOutput | MathSvg *)

type spec = {
  kind : kind,
  kindName : string,          (* "draw-svg" in artifacts.tsv and DocIR.dump *)
  keyword : string,           (* "Figure" *)
  expectedType : string,      (* "Draw.scene" *)
  elabLibraries : string list,(* ["draw"] — lazily loaded if absent from library prelude *)
  runLibraries : string list, (* ["draw", "svg"] — required by batched renderer *)
  subdir : string,            (* "fig" *)
  extension : string,         (* ".svg" *)
  maxBytes : int,             (* 131072, calibrated by E1 *)
  renderProfileVersion : string (* bumped when static SVG serializer changes *)
}
```

Every stage of `runedoc` dispatches through `DocArtifacts.specOf kind`:

| Pipeline stage | Behavior driven by `DocArtifacts.spec` |
|---|---|
| `DocText` / `DocIR` | Pairs reserved `keyword` paragraph + `CodeBlock` (or inline code) into `DocIR.Artifact {kind, slug, caption, code, span}` |
| `DocElab` | Lazily loads `elabLibraries` (only when needed) and elaborates `val it : <expectedType> = <expr>` |
| `--artifacts-program` | Groups all artifacts of a library into one batched SML program linking `runLibraries` and calling each kind's emitter |
| `DocSite.build` / `--check` | Reads/hashes `subdir/<id><extension>`, runs the kind's static validator (SVG 1.1 / GFM checks for `DrawSvg`), checks `maxBytes` and `artifacts.tsv` |
| `DocPage` | Calls the kind's Markdown renderer (`![alt](...)` + collapsed `<details>` for `DrawSvg`) and registers asset links in `DocSite.verify` |

---

## Architecture and design decisions

```mermaid
flowchart TD
  subgraph Pure["Rune-Only runedoc (bin/runedoc.rbc on bin/runevm; lean frontend)"]
    A["lib/NAME/*.sml (Figure: comments)"] --> B["DocText + DocExtract -> DocIR.Artifact"]
    B --> C["DocElab (lazy lib/draw; checks Draw.scene + purity lint)"]
    C --> D["--artifacts-program FILE (1 batched SML program)"]
    G["--artifacts-dir DIR (or --out DIR on --check)"] --> H["DocArtifacts.verify (Pickle.hash, SVG 1.1 safety, byte budget, orphans)"]
    H --> I["DocPage + DocSite (.md + fig/*.svg + artifacts.tsv)"]
  end

  subgraph RuneExec["Batched Rune Execution (1 compile + 1 bounded VM process per library)"]
    D --> E["bin/rune --units (warm UnitStore cache)"]
    E --> F["bin/runevm: FontBook.default -> SvgDraw.fromDrawWith -> sanitize + validate -> Svg.write (Svg1_1, prec=2, compact)"]
    F --> G
  end

  subgraph Freshness["Split Freshness Verification"]
    I --> J["make check-docs: runedoc --check (ms, pure; comment/SVG/orphan drift)"]
    I --> K["tests/runner docs-figures (covers plot/draw/svg/font/doc; byte-exact re-render)"]
  end
```

### Decision log (`D1`-`D14`)

- **`D1` — Comment syntax: `Figure:` and `Figure (slug):` with indented `CodeBlock` (and inline fallback).**
  - *Choice:* Add `Figure` to `DocText.keywords` with optional lowercase ASCII slug `(slug)` (mirroring `Law:` / `Law (name):`). Prose on the `Figure:` paragraph is the alt text/caption; the immediately following 4-space indented `CodeBlock` is the SML expression (with single inline `` `expr` `` supported when no `CodeBlock` follows). Multiple figures on one item require distinct slugs. Forbidden in table cells (constructors/fields) and `lib/*/README.md`.
  - *Alternatives rejected:* Single-line inline backticks only (unreadable for multi-line plots); Markdown fenced blocks inside comments (breaks `DocText`'s indentation grammar); parameterized `Render (draw):` (wordier for authors when `Figure:` reads naturally alongside `Example:` and `Law:`, while internal extensibility is preserved by `D2`).
  - *Invariant:* `runedoc --lint` rejects empty captions, invalid/duplicate slugs, missing/ambiguous code, and forbidden attachment sites with exact comment spans.

- **`D2` — Extensible `DocIR` / `DocArtifacts` internal abstraction.**
  - *Choice:* Represent code-generated documentation items in `DocIR` as `Artifact of {kind : DocArtifacts.kind, slug : string option, caption : DocText.inline list, code : string, span : Source.span}` backed by a registry table in `src/doc/docartifacts.sml`.
  - *Invariant:* Adding a future artifact kind requires zero changes to `DocSite.write`, `DocSite.check`, `artifacts.tsv` schema, or the batching/caching harness structure.

- **`D3` — Page presentation: GFM image + collapsed `<details><summary>Code</summary>`.**
  - *Choice:* Render each `Figure:` as a standalone GFM image paragraph `![alt](relPath)` followed by `<details><summary>Code</summary>` containing a fenced ```` ```sml ```` block showing the exact figure code.
  - *Alternatives rejected:* Image-only (forces readers into source files to see how to reproduce a plot); always-expanded code blocks (doubles page height and pushes `PLOT.md` toward the 150 KiB GitHub page limit).
  - *Invariant:* Every generated page parses cleanly with `lib/markdown` (`Markdown.parse`) and stays below `DocSite.pageLimit = 150000`.

- **`D4` — Standalone SVG 1.1 assets with GFM/GitHub sanitization and dark-mode opaque backgrounds.**
  - *Choice:* Emit standalone `.svg` files under `docs/lib/<name>/fig/`, serialized with `Svg.Svg1_1`, sanitized via `SvgEdit.sanitize SvgEdit.defaultSanitizeConfig`, validated with `SvgValidate.validate Svg.Svg1_1` (0 errors), and re-verified statically inside `runedoc` (root `<svg>`, `xmlns`, `viewBox`, `width`, `height`, zero scripts/event handlers/`<foreignObject>`/external URIs, `data:image/png;base64,` allowed on `<image>`). Require `#background = SOME _` on `Draw.scene` so figures remain legible on both GitHub Light and Dark themes.
  - *Invariant:* Every committed `.svg` passes both `SvgValidate.isValid Svg.Svg1_1` and `librsvg-2` / browser SVG-as-image rendering with zero external requests.

- **`D5` — Typography determinism via pure-SML `FontBook.default ()` only.**
  - *Choice:* Figures must use `FontBook.default ()` (memoized `FontBuiltin.defaultFont ()`). Static lint in `DocArtifacts` rejects `FontBook.withSystemFonts`, `FontBook.addDirectory`, `Random.fromEntropy`, `Time.now`, `Date.fromTimeLocal`, and `OS.Process.getEnv`. Experiment `E3` visually reviews `FontBuiltin` rendering on real `lib/plot` figures and authorizes targeted `lib/font/font_builtin.sml` outline polish if needed (without adding external font files).
  - *Alternatives rejected:* Host font scanning (breaks `make check-docs` in CI where Latin Modern is absent); committing multi-megabyte `.otf` binaries to `share/`.
  - *Invariant:* Rendering the batch on two machines with different installed system fonts produces byte-for-byte identical `.svg` files.

- **`D6` — Rune-only `runedoc`, kept lean and decoupled from documented libraries' runtime stacks.**
  - *Choice:* Drop the cross-host requirement for `runedoc` (`M1`): move `runedoc.plan` from `PLANS` to `RUNE_ONLY_PLANS` alongside `rhc.plan` and `rprolog.plan` (`haskell98.md` `D42`, `prolog.md` `D17`), retiring `runedoc-host-builds`, `doc-cross`, `src/main/runedoc-{mlton,polyml,mlkit}-main.sml`, `build/runedoc*`, and host-`runedoc` install branches. Keep `bin/runedoc.rbc` (register VM) and `bin/runedoc.stack.rbc` (for `bin/rune-budget --stack` and `tests/opt`). Keep `runedoc.build` lean (avoiding linking `lib/draw`/`lib/svg`/`lib/plot` into `runedoc.rbc` so arbitrary libraries are handled uniformly, child rendering stays heap/timeout-isolated, and `bin/rune-budget` on `runedoc-ir`/`runedoc-page` does not regress), while using Rune's native Basis extensions (`Subprocess`) cleanly for `--render` and `Pickle.hash` (already linked via `util.build`) for manifest hashing. Expose pure CLI primitives: `--artifacts-program FILE`, `--artifacts-dir DIR`, `--check`, and `--render`.
  - *Note on `check-cross`:* `docCross` (which ran `bin/runedoc-{mlton,smlnj-*,polyml,mlkit}`) is retired in `M1`; `crossOne "runedoc"` / `"runedoc-stack"` (which test that the seven builds of the *compiler* `bin/rune-*` compile `runedoc.rbc` byte-identically against Rune's own Basis) may either be retained as a large compiler determinism check or retired if `runedoc` later adopts Rune-only library features outside `PLANS` (kept working unless `runedoc` uses a compiler-external build flow; `M1` verifies `make check-cross`).
  - *Invariant:* `runedoc` builds solely with Rune (`bin/rune` -> `bin/runedoc.rbc` and `bin/runedoc.stack.rbc`), has zero non-Rune host build maintenance burden, and shows zero measurable `bin/rune-budget` slowdown on libraries without figures.

- **`D7` — Per-library single-program batching with `rune --units` and incremental skip.**
  - *Choice:* `runedoc --library NAME --artifacts-program build/doc-artifacts/NAME.sml` emits **one** SML program containing all figures of `NAME` (plus a companion `.build` file listing `libraries ... draw svg end`). `Makefile` compiles it once with `bin/rune --units` (reusing `UnitStore`) and executes it in a single `bin/runevm` process so `FontBuiltin.defaultFont ()` is built once and Tier-2 JIT compiles `Plot`/`SvgDraw`/`Svg` once for all ~60 figures. When invoked with `--existing-manifest docs/lib/NAME/artifacts.tsv` and an unchanged dependency fingerprint (optional `--incremental` mode in `make docs`), unchanged figures can be skipped; a full batch run remains fast enough (< 10 s warm, measured in `E2`) to be the clean default for releases and `docs-figures`.
  - *Invariant:* No per-figure subprocess spawning; rendering a 60-figure library invokes `bin/rune` once and `bin/runevm` once.

- **`D8` — Split freshness verification (`runedoc --check` + scoped `docs-figures` runner job).**
  - *Choice:*
    1. `make check-docs-generated` runs pure `runedoc ... --check`: verifies every declared figure matches `artifacts.tsv`'s `source_hash`, every `.svg` file exists with matching `content_hash` and within `maxSvgBytes`, and zero orphaned `.svg` files remain in `fig/`.
    2. A dedicated `docs-figures` job in `tests/runner` (tagged `check`, `docs`, with `covers:lib/plot/*`, `covers:lib/draw/*`, `covers:lib/svg/*`, `covers:lib/font/*`, `covers:src/doc/*`) compiles and executes the batched figure program(s) into a temp directory and asserts byte-for-byte equality with every committed `docs/lib/*/fig/*.svg`.
  - *Invariant:* Editing a doc comment without running `make docs` fails `check-docs-generated` in < 1 s; editing `lib/plot`/`lib/draw`/`lib/svg`/`lib/font` in a way that changes rendered output without running `make docs` fails `docs-figures` in `make check` and `bin/rune-test run --affected`.

- **`D9` — Lazy `lib/draw` elaboration scope.**
  - *Choice:* When a library contains at least one `DrawSvg` artifact and `draw` is not already in its `prelude.libraries`, `DocElab` lazily elaborates `lib/draw` (and its transitive `requires`) on top of the library's elaboration environment **solely** for checking figure expressions—never exposing `lib/draw` to claim checking, signature resolution, or `depends.md`.
  - *Invariant:* Libraries without figures pay zero extra elaboration cost; libraries that do not `requires draw` (e.g. `lib/geom2d`, `lib/color`, `lib/math` in the future) can embed `Figure:` diagrams without polluting their own `library.build` dependency graph.

- **`D10` — Compact static SVG export in `lib/svg` (`SvgDraw`).**
  - *Choice:* Add a non-breaking `static_options` / `fromDrawWith : export_options -> Draw.scene -> Svg.document` API to `SVG_DRAW` (keeping `SvgDraw.fromDraw` 100% backward-compatible with its existing signature and behavior). Static doc mode enables:
    1. `includeTags = false` — omits `Draw.Tagged` `<g id="tag-..." data-rune-tag-id="..." role="...">` wrappers (transparently emitting children).
    2. `dedupGlyphs = true` — registers each distinct `(fontId, glyphId, quantizedSizePt)` contour path once in `<defs>` as `<path id="gN" d="..."/>` (normalized at `(0, 0)`) and emits `<use xlink:href="#gN" x="..." y="..."/>` for every occurrence across `GlyphRun`, `Paragraph`, and `Math` (while skipping `<use>` for glyphs occurring only once so tiny 1-use glyphs don't add `<defs>` overhead).
    3. Post-pass: `SvgEdit.pruneUnusedDefs`, `SvgEdit.sanitize SvgEdit.defaultSanitizeConfig`, `SvgValidate.validate Svg.Svg1_1`, and `Svg.write {profile = Svg.Svg1_1, precision = 2, compactPaths = true, writeXmlDecl = false, pretty = false, ...}`.
  - *Invariant:* Rendered pixels of compact static SVG match full `SvgDraw.fromDraw` via `SvgDraw.rasterize` with MAE $\le 1.0 / 255$ (`E1`), pass `SvgValidate.validate Svg.Svg1_1` with 0 diagnostics, and achieve $\ge 4\times$ size reduction on multi-panel and text-heavy plots.

- **`D11` — Resource, dimension, and byte budgets.**
  - *Choice:* Enforce hard safety caps at both render time and site-check time:
    - Render process runs under explicit VM heap cap (e.g., `--heap-size 134217728`) and runner timeout, rejecting non-finite or non-positive canvas dimensions and dimensions exceeding `4096 x 4096 pt`.
    - Per-SVG byte cap `DocArtifacts.maxSvgBytes = 131072` (128 KiB, calibrated in `E1`) enforced by `runedoc` (analogous to `DocSite.pageLimit = 150000`). Any figure exceeding it fails generation so oversized grids/rasters are caught immediately rather than committed to Git.
  - *Invariant:* No runaway figure can OOM `make docs`, hang CI, or silently commit megabyte SVGs.

- **`D12` — Installed `runedoc` workflow.**
  - *Choice:* `runedoc --help`, `share/man/runedoc.1`, and `scripts/install.sh` always install Rune-built `runedoc` (`bin/runedoc.rbc` + wrapper) and document both the explicit two-stage primitives (`--artifacts-program` -> `rune` + `runevm` -> `--artifacts-dir`) and the built-in `--render` convenience flag (implemented cleanly over Rune's `Subprocess`, locating sibling `rune`/`runevm` or `--rune`/`--runevm` overrides) so installed users can generate docs + figures in one command. `--check`, `--lint`, `--page`, `--dump-ir`, and `tests/doc` never spawn subprocesses.
  - *Invariant:* `--render` is strictly an opt-in wrapper over the exact same two-stage primitives; omitting it keeps `runedoc` 100% subprocess-free.

- **`D13` — Self-contained, copy-pasteable `lib/plot` figure recipes.**
  - *Choice:* Every `Figure:` snippet in `lib/plot` is valid, standalone SML under `open S` (with zero magic pre-bound helper variables not in `lib/plot` or its `requires`). Synthetic statistical data uses compact 3-5 line deterministic expressions (`Vector.tabulate` + `Random.fromSeed` / Box-Muller / trigonometric formulas) so every reader who expands `<details><summary>Code</summary>` can paste the code directly into a Rune program and reproduce the exact image.
  - *Invariant:* Zero hidden doc-only helper modules; every figure snippet is copy-pasteable and independently typechecked by `runedoc`.

- **`D14` — `lib/plot` coverage policy and `PLOT.md` byte-budget discipline.**
  - *Choice:* Every distinct plot family in `lib/plot` (`PLOT`, `PLOT_STAT`, `PLOT_CALENDAR`, `PLOT_THEME`, `PLOT_SCALE`) gets a clean, compact figure (`withSizePt (360.0, 240.0)` for standard single panels, `(440.0, 280.0)` for multi-panel/3D/calendar charts, modest contour/3D/complex grids such as `32x32`..`64x64` so SVGs stay crisp and small). Closely related reference-line/modifier helpers (`hline`/`vline`/`abline`/`textAnnot`) are showcased together in focused composite figures rather than redundant near-empty plots so `PLOT.md` stays comfortably below `DocSite.pageLimit = 150000` (projected ~95-110 KiB vs. 150 KiB limit).
  - *Invariant:* Every plot category advertised in `lib/plot/README.md` has a visible rendered SVG on its signature page; `PLOT.md` stays strictly below `pageLimit` with $\ge 25\%$ headroom.

---

## Complete `lib/plot` visual documentation inventory

The first consumer of `Figure:` is `lib/plot`, covering all five public signatures across Waves `M8`-`M10` (70 figures total: `21 + 30 + 19`):

### Wave 1 (`M8`): `PLOT` 2D & 3D Mathematical Layers (`lib/plot/plot_sig.sml`, 21 figures)

| # | Entry / Anchor | Slug | What the figure illustrates |
|---|---|---|---|
| 1 | `val fun2d` | — | Adaptive 1D curve `Math.sin` with default domain and theme |
| 2 | `val fun2dRange` | — | Pole/discontinuity splitting on `tan x` over `[~4.0, 4.0]` with `withYLim (~6.0, 6.0)` |
| 3 | `val funBand2d` | — | Shaded envelope band between `sin x - 0.3` and `sin x + 0.3` |
| 4 | `val parametric2d` | — | Lissajous curve `(sin (3 t), sin (2 t))` with equal aspect |
| 5 | `val polar2d` | — | 4-petal rose curve `r = cos (2 theta)` in polar coordinates |
| 6 | `val implicit2d` | — | Implicit zero-contour Cassini oval / lemniscate via Marching Squares |
| 7 | `val inequality2d` | — | Shaded feasible region `x^2 + y^2 <= 4 andalso y >= x^2 - 1` |
| 8 | `val contour2d` | `lines` | Unfilled Marching Squares contour lines with inline labels |
| 9 | `val contour2d` | `filled` | Filled isobands (`filled = true, showLabels = true`) of `sin x * cos y` |
| 10 | `val quiver2d` | — | Rotational 2D vector field `(~y, x)` on a `14 x 14` grid |
| 11 | `val stream2d` | — | Jobard-Lefer evenly spaced streamlines of a dipole / vortex field |
| 12 | `val odeDirectionField2d` | — | Scalar ODE slope field `y' = y - x^2 + 1` |
| 13 | `val odePhase2d` | — | Autonomous 2D ODE phase portrait (damped pendulum / Van der Pol via `Ode.solveIvp`) |
| 14 | `val complexDomain` | — | `Oklch` complex domain coloring of `(z^2 - 1) / (z + 2i)` with phase & modulus contours (`grid = (120, 120)`) |
| 15 | `val curve3d` | — | 3D helical / trefoil space curve |
| 16 | `val surface3d` | — | Sombrero surface `sin r / r` with wireframe and floor contour projection |
| 17 | `val parametricSurface3d` | — | Shaded 3D torus `(R + r cos v) cos u, ...` |
| 18 | `val complexSurface3d` | — | 3D Riemann height-modulus / `Oklch`-phase surface of `z^2 - 1` |
| 19 | `val scatter3d` | — | 3D spiral point cloud markers |
| 20 | `val quiver3d` | — | 3D vector field arrows over a 3D bounding box |
| 21 | `val odeTrajectory3d` | — | Lorenz attractor trajectory integrated via `Ode.solveIvp` |

### Wave 2 (`M9`): `PLOT` Statistical Layers & Multi-Panel Composition (`lib/plot/plot_sig.sml`, 30 figures)

| # | Entry / Anchor | What the figure illustrates |
|---|---|---|
| 1 | `val scatter` | Multi-series 2D scatter plot with custom markers and legend |
| 2 | `val bubble` | Area-scaled bubble chart `(x, y, size)` |
| 3 | `val line` | Multi-series connected polylines with finite-gap break |
| 4 | `val step` | Post-step staircase curve |
| 5 | `val ribbon` | Shaded vertical uncertainty band `[yLo, yHi]` over a curve |
| 6 | `val errorBars` | Observations with capped vertical `[yLo, yHi]` error bars |
| 7 | `val abline` | Composite reference annotations (`hline`, `vline`, `abline`, and `textAnnot` with inline LaTeX `$y = mx + b$`) |
| 8 | `val histogram` | Histogram (`FreedmanDiaconis`, `density = true`) |
| 9 | `val freqPoly` | Frequency polygon overlaid across bin midpoints |
| 10 | `val kde` | Filled 1D kernel density estimate (`SheatherJones` bandwidth) |
| 11 | `val kde2dContour` | Filled 2D bimodal KDE contours |
| 12 | `val hexbin` | Hexagonal-binned 2D point density |
| 13 | `val boxplot` | Grouped Tukey boxplots with 95% notches (`notched = true`) |
| 14 | `val violin` | Mirrored KDE violin plots with inner boxplots (`showBoxplot = true`) |
| 15 | `val ridgeline` | Vertically stacked overlapping density ridges |
| 16 | `val stripJitter` | Deterministic jittered strip points (`seed = 42`) |
| 17 | `val bar` | Categorical bar chart |
| 18 | `val groupedBar` | Side-by-side multi-series grouped bar chart with legend |
| 19 | `val stackedBar` | Vertically stacked multi-series bar chart with legend |
| 20 | `val ecdf` | Empirical CDF with 95% DKW simultaneous confidence band |
| 21 | `val qqNorm` | Normal Q-Q plot with quartile line and 95% envelope |
| 22 | `val qqDist` | Q-Q plot against an Exponential / Gamma `Dist.t` |
| 23 | `val smoothOls` | Ordinary least-squares regression line with 95% CI band |
| 24 | `val smoothPoly` | Cubic polynomial regression fit (`degree = 3`) with 95% CI band |
| 25 | `val smoothLoess` | Cleveland `LOESS` local regression curve with pointwise 95% CI band |
| 26 | `val heatmap` | Labeled 2D matrix heatmap with colorbar and numeric annotations |
| 27 | `val corrMatrix` | Pairwise Pearson correlation diverging `[-1, 1]` heatmap |
| 28 | `val grid` | `2 x 2` multi-panel figure layout (cross-referenced from `row` and `col`) |
| 29 | `val pairs` | `3 x 3` scatter and marginal density matrix |
| 30 | `val jointPlot` | Main 2D scatter-and-smooth panel with aligned top and right marginals |

### Wave 3 (`M10`): `PLOT_STAT`, `PLOT_CALENDAR`, `PLOT_THEME`, and `PLOT_SCALE` (19 figures)

| Signature | File | Figures | What is illustrated |
|---|---|---|---|
| `PLOT_STAT` | [plot_stat_sig.sml](../../../lib/plot/plot_stat_sig.sml) | 5 | `scatterBy` (grouped color + bubble size), `boxplotBy` / `violinBy`, `smoothLoessBy` (grouped regressions), `facetWrap` (2x2 small multiples with shared scales), `facetGrid` (2x2 row-by-col faceting) |
| `PLOT_CALENDAR` | [plot_calendar_sig.sml](../../../lib/plot/plot_calendar_sig.sml) | 5 | `timeSeries2d` + `applyDateXAxis` (hierarchical calendar ticks), `instantSeries2d` + `applyInstantXAxis` (zoned UTC/local ticks), `stepHold2d` + `eventBands2d` + `verticalEvents2d` (policy rate with NBER recession shading & event markers), `candlestick2d` + `applyBusinessDayXAxis` (gap-compressed candlesticks), `ohlcBars2d` (OHLC range bars) |
| `PLOT_THEME` | [plot_theme_sig.sml](../../../lib/plot/plot_theme_sig.sml) | 6 | One figure on each curated theme (`publication`, `classic`, `minimal`, `ggplotGray`, `dark`, `tufte`) rendering the exact same two-series plot so readers can visually compare all 6 themes directly |
| `PLOT_SCALE` | [plot_scale_sig.sml](../../../lib/plot/plot_scale_sig.sml) | 3 | `continuous` overview (`Linear` vs `Log10` vs `Symlog` vs `Sqrt` in a `2 x 2` `Plot.grid`), `Reverse` axis scale, and `color_scale` showcase (`Sequential`, `Diverging`, `Categorical` ramps) |

### Projected Size Budget (`lib/plot`)

| Metric | Current (`HEAD`) | Projected after `M8`-`M10` | Hard Limit |
|---|---:|---:|---:|
| `docs/lib/plot/sig/PLOT.md` | 59,104 bytes | ~90,000-105,000 bytes | `150,000` bytes (`DocSite.pageLimit`) |
| Other `docs/lib/plot/sig/*.md` | 5.9-16.0 KiB | 10-28 KiB each | `150,000` bytes |
| Individual `.svg` file (after `M4`) | ~210 KiB (raw) | ~15-45 KiB (median ~25 KiB) | `131,072` bytes (`DocArtifacts.maxSvgBytes`) |
| Total `docs/lib/plot/fig/*.svg` (70 files) | 0 | ~1.5-2.5 MiB | Target $\le 3.5$ MiB |

*(If `PLOT.md` unexpectedly approaches 130 KiB during `M9`, Wave 2 will keep helper recipes compact or combine closely related modifiers like `hline`/`vline`/`abline`/`textAnnot` into shared composite figures so `PLOT.md` retains $\ge 25\%$ headroom.)*

---

## Measurement and validation experiments (`E1`-`E3`)

### `E1` — Compact Static SVG Size & Visual Fidelity (`M4`)

- **Question:** How much do `Draw.Tagged` stripping, `<defs>`/`<use>` glyph deduplication, `SvgEdit.pruneUnusedDefs`, `precision = 2`, and `compactPaths = true` reduce SVG byte sizes across representative `lib/plot` figures without degrading visual output?
- **Corpus:** 6 representative plots from `examples/plot/` and `lib/plot`: (1) simple 2D sine/pole plot, (2) text-heavy multi-tick contour plot with inline labels, (3) 200-point grouped scatter + regression CI, (4) `Oklch` `complexDomain` (`120 x 120`), (5) 3D sombrero surface with wireframe + floor contours, and (6) `2 x 2` `math_gallery` multi-panel figure (baseline 839 KiB).
- **Measurements:**
  - Uncompacted vs. compacted bytes (and breakdown: tag stripping alone, precision+compactPaths, glyph `<defs>`/`<use>` dedup).
  - Pixel fidelity: `SvgDraw.rasterize` at 96 DPI comparing uncompacted vs. compacted SVG — target MAE $\le 1.0 / 255$ on all 6 figures.
  - Strict validation: `SvgValidate.validate Svg.Svg1_1` returns 0 errors and 0 warnings; `librsvg-2` (where installed, via `bin/rune-external drawconf`) renders every compacted SVG with 0 errors and MAE $\le 3.5 / 255$ against `SvgDraw.rasterize`.
- **Outcome:** Calibrates `DocArtifacts.maxSvgBytes` (default 128 KiB) and validates `D10` before `M5`.

### `E2` — Batched Compilation, Rendering & Freshness Timing (`M5`-`M7`)

- **Question:** What is the wall-clock cost of generating and checking all documentation with 70 `lib/plot` figures?
- **Measurements (on this host under `bin/rune` + `bin/runevm`):**
  1. Single-figure compilation vs. 1-program batched compilation (cold and warm `--units` `UnitStore`).
  2. Single-process batched VM render of 20 and 70 figures (confirming memoized `FontBuiltin.defaultFont ()` is built once).
  3. `make docs` full run (warm cache) vs. incremental comment-edit rerun.
  4. `runedoc --check` on `docs/lib/plot` (target < 1 s) and `bin/rune-budget` on `lib/basis` (target 0% regression on libraries without figures).
- **Target budgets:** Warm batched compile + render of all 70 `lib/plot` figures $\le 18$ s total; `runedoc --check` on `lib/plot` $\le 1$ s; `bin/rune-budget` unaffected.

### `E3` — `FontBuiltin` Visual Legibility & GitHub Light/Dark Rendering Audit (`M7`)

- **Question:** Are plot titles, axis labels, tick numbers, legend entries, and inline LaTeX math (`$10^{k}$`, `$\sin(x)$`) visually crisp and legible when rendered with `FontBook.default ()` (`FontBuiltin`) at `8.0-12.0 pt`, and do SVGs render cleanly on both light and dark page backgrounds?
- **Method:** Render a 6-plot visual proof sheet (publication theme, dark theme, Log10 LaTeX ticks, contour inline labels, 3D axis labels, calendar hierarchical ticks) to SVG, rasterize via `librsvg-2` (and inspect visually as PNGs on both `#ffffff` and `#0d1117` GitHub light/dark canvas backdrops).
- **Decision rule:** If `FontBuiltin` outlines show noticeable spacing, baseline, minus-sign, subscript, or stroke-weight blemishes at `8-12 pt`, perform a bounded, deterministic outline polish pass inside `lib/font/font_builtin.sml` (keeping all existing `font` unit/conformance tests green) **before** authoring Waves `M8`-`M10` so committed SVGs don't churn later.

---

## Detailed milestones (`M0`-`M11`) and hard gates (`G0`-`G4`)

### Gate `G0` — Roadmap Sign-Off (`M0`)

- **M0:** Write and audit `docs/plans/docs/images.md` incorporating all critical objections and owner decisions `A1`-`A5`.
- **Gate `G0` criteria:** `docs/plans/docs/images.md` committed with zero broken relative links, zero unverified file/symbol claims, and owner approval.

---

### Track `I`, Track `R` & Track `S` -> Gate `G1` (`M1`-`M4`)

#### M1 — Retire Non-Rune Host Builds of `runedoc` (`runedoc.plan` -> `RUNE_ONLY_PLANS`)

- **Files:**
  - Modify [Makefile](../../../Makefile): move `runedoc.plan` from `PLANS` to `RUNE_ONLY_PLANS`; remove `build/runedoc.{mlb,cm}`, `build/runedoc-polyml-build.sml`, `build/runedoc-mlkit.mlb` from `BUILDFILES`; remove `runedoc-host-builds` and `bin/runedoc-{mlton,smlnj-legacy,smlnj32,smlnj-dev,polyml,mlkit}` targets and references from `host-builds`, `CHECK_TOOLS`, `test-install`, and `install` (always building `bin/runedoc` via `bin/rune`).
  - Modify [scripts/gen-build-files.sh](../../../scripts/gen-build-files.sh): drop the `gen runedoc ...` invocation and update its printed summary list.
  - Modify [scripts/install.sh](../../../scripts/install.sh): remove `runedoc-$host` branches; always install `bin/runedoc.rbc` + wrapper (even when `--host` is passed for `rune`/`runeopt`).
  - Delete `src/main/runedoc-mlton-main.sml`, `src/main/runedoc-polyml-main.sml`, and `src/main/runedoc-mlkit-main.sml`.
  - Modify [tests/runner/oracles.sml](../../../tests/runner/oracles.sml), [tests/runner/tools.sml](../../../tests/runner/tools.sml), and [tests/runner/buildchecks.sml](../../../tests/runner/buildchecks.sml): remove `docCross` (`doc-cross`), remove `"runedoc"` from the host-buildfile generator test list in `tools.sml`, and keep `buildchecks.sml` verifying `runedoc.plan` under `RUNE_ONLY_PLANS` (matching `rhc.plan` and `rprolog.plan`).
  - Update [AGENTS.md](../../../AGENTS.md), [docs/building.md](../../building.md), [docs/doc-comments.md](../../doc-comments.md) (drop `bin/runedoc-mlton` reference), and [docs/architecture.md](../../architecture.md).
- **Acceptance:** `make host-builds`, `make runedoc`, `make test-doc`, `make check-docs`, `make check-cross`, `make test-install`, and `make perf-check` all pass cleanly with zero non-Rune `runedoc` host targets remaining.

#### M2 — `Figure:` Comment Grammar, `DocIR` Artifact Nodes & `--lint` / `--dump-ir`

- **Files:**
  - Modify [src/doc/doctext.sml](../../../src/doc/doctext.sml): add `"Figure"` to `keywords`; validate `Figure (slug):` modifier syntax (`[a-z0-9-]+`); validate non-empty caption text; add pairing pass turning `Reserved {keyword = "Figure", ...}` + immediately following `CodeBlock` (or single inline `Code`) into a structured artifact block (keeping `CodeBlock` unconsumed everywhere else).
  - Modify [src/doc/docir.sml](../../../src/doc/docir.sml): add extensible `DocIR.Artifact` representation and stable `DocIR.dump` text lines (`artifact draw-svg ...`).
  - Modify [src/doc/docextract.sml](../../../src/doc/docextract.sml): enforce permitted attachment sites (reject `Figure:` in constructor/field comments and `include`/`sharing`; check duplicate slugs per item).
  - Modify [src/doc/docsite.sml](../../../src/doc/docsite.sml): reject `Figure:` inside `lib/<name>/README.md`.
  - Add `tests/doc/figures.sml`, `tests/doc/figures.ir`, `tests/doc/figures-errors.sml`, `tests/doc/figures-errors.diag`, `tests/doc/figures-errors.ir`.
- **Acceptance:** `make test-doc` passes on new positive & negative fixtures; existing `tests/doc/*` outputs unchanged; `runedoc --lint` catches every malformed `Figure:` case with accurate spans.

#### M3 — Generic `DocArtifacts` Registry, Lazy `lib/draw` Elaboration & `--artifacts-program` Codegen

- **Files:**
  - Create `src/doc/docartifacts.sml`: define `kind`, `spec`, `specOf`, canonical ID/path builder (`fig/<SIG>-<anchor>[-<slug>].svg`), `Pickle.hash` canonical `sourceHash`, AST determinism/purity lint (rejecting `FontBook.withSystemFonts`, `FontBook.addDirectory`, `Random.fromEntropy`, `Time.now`, `Date.fromTimeLocal`, `OS.Process.getEnv`), and batched SML generator (`program` + `.build` emitter).
  - Modify [runedoc.build](../../../runedoc.build) and run `make plans` to update `runedoc.plan`.
  - Modify [src/doc/docelab.sml](../../../src/doc/docelab.sml): add lazy `extendForArtifacts` loader (loads `lib/draw` and transitive `requires` only when a library has `DrawSvg` artifacts and lacks `draw` in its prelude) and `checkArtifact` (`val it : Draw.scene = ...` under `open S`).
  - Modify [src/doc/docsite.sml](../../../src/doc/docsite.sml) and [src/doc/docmain.sml](../../../src/doc/docmain.sml): wire elaboration of all artifacts during `DocSite.build` and add `--artifacts-program FILE` CLI mode (writing nothing and succeeding cleanly when a library has 0 artifacts, or emitting the batched `.sml` + `.build` pair when it has $\ge 1$).
  - Add `tests/doc/figures.lib` and `tests/doc/figures-errors.lib` (covering ill-typed figure expressions, unbound identifiers, forbidden `FontBook.withSystemFonts`, and lazy `lib/draw` elaboration in a library that does not `requires draw`).
- **Acceptance:** `make runedoc`, `make test-doc`, and `runedoc --library plot --artifacts-program ...` pass with 0 diagnostics.

#### M4 — Compact Static SVG 1.1 Export in `lib/svg` & Experiment `E1`

- **Files:**
  - Modify [lib/svg/svg_draw_sig.sml](../../../lib/svg/svg_draw_sig.sml) and [lib/svg/svg_draw.sml](../../../lib/svg/svg_draw.sml):
    - Add `type export_options = {includeTags : bool, dedupGlyphs : bool, requireBackground : bool}` (with `val defaultExportOptions` preserving exact current `fromDraw` behavior and `val staticExportOptions = {includeTags = false, dedupGlyphs = true, requireBackground = false}`).
    - Add `val fromDrawWith : export_options -> Draw.scene -> Svg.document` and `val toStaticSvgString : Draw.scene -> string` (or keep serialization explicit via `Svg.write` + `SvgEdit.pruneUnusedDefs` + `SvgEdit.sanitize` + `SvgValidate.validate Svg.Svg1_1`).
    - Implement `(fontKey, glyphId, quantizedSizePt)` glyph path deduplication in `<defs>` + `<use>` (emitting `<defs>` entry only for glyphs used $\ge 2$ times, keeping 1-use glyphs inline; using deterministic monotonic `g0`, `g1`, ... IDs in traversal order).
    - Keep `SvgDraw.fromDraw` unchanged (`fromDraw = fromDrawWith defaultExportOptions`) so zero existing `svg` or `plot` tests regress.
  - Add unit + property + visual-equivalence tests in `tests/lib/svg/` verifying:
    - `SvgValidate.validate Svg.Svg1_1` returns 0 diagnostics.
    - `SvgDraw.rasterize` pixel MAE between `fromDraw` and `fromDrawWith staticExportOptions` is $\le 1.0 / 255$.
    - Deterministic byte-identical output across repeated runs.
  - Run Experiment `E1` and record exact before/after byte sizes and pixel MAE in the roadmap.
- **Gate `G1` criteria:** `M1`, `M2`, `M3`, and `M4` pass `make test-doc`, `make test-lib` (`svg` & `plot` suites), `make host-builds`, and `E1` confirms $\ge 4\times$ SVG size reduction with pixel MAE $\le 1.0 / 255$ and 0 `SvgValidate` diagnostics.

---

### Track `R` & Track `G` -> Gate `G2` (`M5`-`M6`)

#### M5 — Batched Rendering Orchestration (`make docs`, `--units`, `--render`) & Experiment `E2`

- **Files:**
  - Update [Makefile](../../../Makefile):
    - Add a clean helper macro/step for libraries with artifacts (initially `plot`, automatically generalizable via a lightweight detection or `ARTIFACT_LIBS` list) so `make docs` runs:
      1. `$(RUNEDOC) --lib lib --library $(1) --artifacts-program build/doc-artifacts/$(1)/render.sml`
      2. `$(RUNE) --units --store build/cache -o build/doc-artifacts/$(1)/render.rbc build/doc-artifacts/$(1)/render.build`
      3. `$(RUNEVM_REGISTER) --heap-size 134217728 build/doc-artifacts/$(1)/render.rbc --out build/doc-artifacts/$(1)/out [--existing-manifest docs/lib/$(1)/artifacts.tsv]`
      4. `$(RUNEDOC) $(call docs_lib,$(1)) --artifacts-dir build/doc-artifacts/$(1)/out`
    - Ensure `make clean` removes `build/doc-artifacts`.
  - Modify [src/doc/docmain.sml](../../../src/doc/docmain.sml) and [scripts/install.sh](../../../scripts/install.sh):
    - Add optional `--render` (plus `--rune PATH`, `--runevm PATH`) convenience mode built over Rune's `Subprocess` so installed users can run `runedoc --library mylib --out docs --render` in one command, while keeping default `runedoc` (without `--render`) 100% pure and subprocess-free.
  - Run Experiment `E2` on a 20-figure pilot batch and record cold vs. warm `--units` compile and VM render timings.
- **Acceptance:** Pilot batch compiles with `rune --units`, renders deterministically in one `runevm` invocation, and skips re-rendering unchanged figures cleanly when incremental manifest matches.

#### M6 — GFM Emission, `artifacts.tsv`, `DocSite` `.svg` Lifecycle & `lib/markdown` GFM Audit

- **Files:**
  - Modify [src/doc/docmarkdown.sml](../../../src/doc/docmarkdown.sml): add `DocMarkdown.image {alt, src}` with strict GFM §6.4 escaping and fence-length selection in `DocMarkdown.fenced` (GFM §4.5).
  - Modify [src/doc/docpage.sml](../../../src/doc/docpage.sml): render `DocIR.Artifact` blocks as `![alt](relPath)` + collapsed `<details><summary>Code</summary>\n\n```sml\n...\n```\n\n</details>\n\n` and record each asset path in `env.links` (or `env.assets`) so `DocSite.verify` guarantees zero broken image paths.
  - Modify [src/doc/docsite.sml](../../../src/doc/docsite.sml) and `src/doc/docartifacts.sml`:
    - Accept `--artifacts-dir DIR` in `DocSite.build` (when generating) or read existing `out/fig/*.svg` + `out/artifacts.tsv` (when `--check`ing).
    - Static SVG safety verifier inside `runedoc`: confirms root `<svg`, `xmlns="http://www.w3.org/2000/svg"`, `viewBox=`, `width=`, `height=`, zero `<script`, zero `on*=` attributes, zero `<foreignObject`, zero `http://`/`https://`/`file://`/`javascript:` references, and byte size $\le$ `DocArtifacts.maxSvgBytes`.
    - Emit `artifacts.tsv` (sorted rows with `Pickle.hash` `source_hash` and `content_hash`) and include every `fig/<id>.svg` in `DocSite.build`'s returned file list.
    - Add `".svg"` to `DocSite.existing` (`docsite.sml:2258`) so `DocSite.write` prunes removed/renamed `.svg` files and `DocSite.check` reports missing, out-of-date, hash-mismatched, or orphaned `.svg` files.
    - Ensure `DocSite.write` writes `.svg` files atomically without touching unchanged files.
  - Extend `tests/doc/` with fixture `.svg` + `artifacts.tsv` tests covering:
    - Full `--out` generation and `--check` pass.
    - Comment edit -> `source_hash` mismatch caught by `--check`.
    - Corrupted/modified `.svg` -> `content_hash` mismatch caught by `--check`.
    - Leftover orphan `fig/stale.svg` caught by `--check`.
    - Oversized or unsafe SVG (`<script>`, external URL, missing `viewBox`) rejected by `runedoc`.
    - GFM parse check using `lib/markdown` (`Markdown.parse`) asserting exact `Markdown.Image` + `<details>` + fenced `sml` structure.
- **Gate `G2` criteria:** `make test-doc` passes all new fixtures; `runedoc --check` catches all 5 staleness/safety fault modes; `lib/markdown` parses every generated page with exact `Image` nodes.

---

### Track `T` & Track `S` -> Gate `G3` (`M7`)

#### M7 — Scoped `docs-figures` Runner Job, Documentation Updates & `E3` `FontBuiltin` Audit

- **Files:**
  - Modify [tests/runner/docchecks.sml](../../../tests/runner/docchecks.sml) and [tests/runner/main.sml](../../../tests/runner/main.sml):
    - Add `docs-figures` job (tagged `["check", "docs"]`, covered by `covers:lib/plot/*`, `covers:lib/draw/*`, `covers:lib/svg/*`, `covers:lib/font/*`, `covers:src/doc/*`) that invokes `--artifacts-program`, compiles with `bin/rune --units`, renders into a private run directory, and asserts byte-for-byte identity against every committed `docs/lib/*/fig/*.svg` and `artifacts.tsv`.
    - Add planted-fault check verifying that mutating a committed `.svg` or `artifacts.tsv` fails `docs-figures` / `runedoc --check`.
  - Update documentation:
    - [docs/doc-comments.md](../../doc-comments.md): add `Figure:` / `Figure (slug):` section documenting syntax, captions, slugs, `Draw.scene` type, determinism rules, and GFM rendering.
    - [docs/lib/conventions.md](../../lib/conventions.md) (generated via `src/doc/docsite.sml`'s `conventions` generator): briefly explain rendered figures and their collapsible `Code` blocks.
    - [share/man/runedoc.1](../../../share/man/runedoc.1): document `--artifacts-program`, `--artifacts-dir`, and `--render`.
    - [docs/architecture.md](../../architecture.md): add `DocArtifacts` row to the `runedoc` module table.
  - Execute Experiment `E3`: render the 6-plot `FontBuiltin` visual proof sheet on light (`#ffffff`) and dark (`#0d1117`) backdrops via `librsvg-2` and inspect legibility. If `E3` reveals outline defects at `8-12 pt`, land a targeted, test-verified polish in `lib/font/font_builtin.sml`.
- **Gate `G3` criteria:** `make check-docs`, `bin/rune-test run 'doc/*' 'docs/*'`, and `E3` visual sign-off all pass cleanly before authoring Waves `M8`-`M10`.

---

### Track `P` & Track `T` -> Gate `G4` (`M8`-`M11`)

#### M8 — `lib/plot` Gallery Wave 1 (`PLOT` 2D & 3D Mathematical Layers)

- **Files:** [lib/plot/plot_sig.sml](../../../lib/plot/plot_sig.sml), `docs/lib/plot/`.
- **Deliverables:** Add the 21 mathematical 2D and 3D `Figure:` examples from the Wave 1 inventory (`fun2d`, `fun2dRange`, `funBand2d`, `parametric2d`, `polar2d`, `implicit2d`, `inequality2d`, `contour2d` lines & filled, `quiver2d`, `stream2d`, `odeDirectionField2d`, `odePhase2d`, `complexDomain`, `curve3d`, `surface3d`, `parametricSurface3d`, `complexSurface3d`, `scatter3d`, `quiver3d`, `odeTrajectory3d`), regenerate `docs/lib/plot/`, and visually inspect rendered SVGs.
- **Acceptance:** `make docs` succeeds, every Wave 1 SVG is $\le$ `maxSvgBytes`, `SvgValidate` reports 0 diagnostics, and `docs-figures` passes.

#### M9 — `lib/plot` Gallery Wave 2 (`PLOT` Statistical Layers & Multi-Panel Composition)

- **Files:** [lib/plot/plot_sig.sml](../../../lib/plot/plot_sig.sml), `docs/lib/plot/`.
- **Deliverables:** Add all 30 statistical and multi-panel `Figure:` examples from the Wave 2 inventory (`scatter`, `bubble`, `line`, `step`, `ribbon`, `errorBars`, reference annotations `hline`/`vline`/`abline`/`textAnnot`, `histogram`, `freqPoly`, `kde`, `kde2dContour`, `hexbin`, `boxplot`, `violin`, `ridgeline`, `stripJitter`, `bar`, `groupedBar`, `stackedBar`, `ecdf`, `qqNorm`, `qqDist`, `smoothOls`, `smoothPoly`, `smoothLoess`, `heatmap`, `corrMatrix`, `grid`, `pairs`, `jointPlot`).
- **Acceptance:** `docs/lib/plot/sig/PLOT.md` stays comfortably below `DocSite.pageLimit = 150000`; every Wave 2 SVG is $\le$ `maxSvgBytes`; `make check-docs` and `docs-figures` pass.

#### M10 — `lib/plot` Gallery Wave 3 (`PLOT_STAT`, `PLOT_CALENDAR`, `PLOT_THEME`, `PLOT_SCALE`)

- **Files:** [lib/plot/plot_stat_sig.sml](../../../lib/plot/plot_stat_sig.sml), [lib/plot/plot_calendar_sig.sml](../../../lib/plot/plot_calendar_sig.sml), [lib/plot/plot_theme_sig.sml](../../../lib/plot/plot_theme_sig.sml), [lib/plot/plot_scale_sig.sml](../../../lib/plot/plot_scale_sig.sml), `docs/lib/plot/`.
- **Deliverables:** Add all 19 Wave 3 `Figure:` examples covering typed Grammar-of-Graphics faceting (`PLOT_STAT`), financial/calendar axes & candlesticks (`PLOT_CALENDAR`), side-by-side comparison of all 6 curated themes (`PLOT_THEME`), and continuous/color scales (`PLOT_SCALE`).
- **Acceptance:** All 5 signature pages of `docs/lib/plot/sig/` render cleanly with valid SVGs, valid GFM (`lib/markdown`), and green `make check-docs` + `docs-figures`.

#### M11 — Full Verification Sweep & Sign-Off

- **Deliverables:** Record final `E1`, `E2`, `E3` numbers and byte budgets in the Outcome section of this roadmap; confirm zero regressions across the entire repository.
- **Gate `G4` acceptance commands:**
  - `make docs && make check-docs`
  - `make test-doc`
  - `bin/rune-test run 'docs/*'` (including `docs-figures`)
  - `make test-lib` (`svg`, `font`, `draw`, `plot`, `markdown`)
  - `make perf-check` (`bin/rune-budget` zero regression on non-figure libraries)
  - `make test-install` (`runedoc` + `share/man/runedoc.1` installed cleanly)
  - `make check` (full repository gate)

---

## Risks, failure modes, and mitigations

| Risk | Impact | Likelihood | Mitigation |
|---|---|---|---|
| Dense plots (`surface3d`, `contour2d`, `complexDomain`, `pairs`) exceed `maxSvgBytes` | Bloated Git history or failed `make docs` | Medium | `M4` glyph dedup + tag stripping + `precision = 2` + `compactPaths = true`; `E1` measures worst-case plots early; tune doc figure grid sizes (`32x32`..`64x64`, `120x120` raster) without losing visual clarity |
| `docs/lib/plot/sig/PLOT.md` approaches `DocSite.pageLimit = 150000` | `runedoc` fails page-size check | Medium | Collapsed `<details>` keeps code concise; composite figures for trivial modifiers (`hline`/`vline`/`abline`/`textAnnot`); continuously track `PLOT.md` byte count in `M8`-`M9` |
| `FontBuiltin` outlines look rough at small plot tick sizes (`8-8.5 pt`) | Unattractive plots in docs | Medium | `E3` visual audit happens at `M7` **before** Waves `M8`-`M10`, allowing a single bounded polish pass in `lib/font/font_builtin.sml` before generating 70 committed SVGs |
| Floating-point or hash drift across platforms breaks `artifacts.tsv` or SVG byte identity | `make check-docs` or `docs-figures` fails in CI or on other architectures | Low | `Pickle.hash` is deterministic across 32/64-bit platforms; `lib/svg` formats reals via pure-SML `SvgNum` with fixed decimal precision; all figures execute on Rune's IEEE-754 `real` VM; determinism lint forbids host fonts, entropy, and clocks |
| Windows path separators (`\`) leak into `artifacts.tsv` or Markdown `![alt](...)` paths | Broken links on GitHub or cross-platform `--check` failure | Low | Normalize all asset paths in `DocArtifacts` and `DocPage` to POSIX `/` (matching `DocPage.normalise` in [docpage.sml](../../../src/doc/docpage.sml)) |
| Broken or slow figure expression loops/OOMs during `make docs` | Hangs developer build or CI | Low | Render process runs under explicit `--heap-size` and timeout caps; `lib/plot` already enforces bomb-bound limits (`plot/@bomb-bound`) |
| `lib/draw` lazy elaboration slows down libraries without figures | Regression in `make check-docs` or `bin/rune-budget` | Low | `D9` triggers `lib/draw` loading strictly when a library's parsed IR contains $\ge 1$ `DrawSvg` artifact; `E2` verifies zero overhead on `lib/basis` and non-figure libraries |

---

## Outcomes

Measured on `2026-12-10` on the final committed `lib/plot` gallery (70 figures) and `docs/lib/plot/` output tree.

### `E1` — Compact Static SVG 1.1 Size & Visual Fidelity

Measured on the 6-plot `E1` corpus comparing `Svg.toString (SvgDraw.fromDraw sc)` against `Svg.write` (`Svg.Svg1_1`, `precision = 2`, `compactPaths = true`, `writeXmlDecl = false`, `pretty = false`) after `SvgDraw.fromDrawWith SvgDraw.staticExportOptions` -> `SvgEdit.pruneUnusedDefs` -> `SvgEdit.sanitize`:

| Corpus Plot | Raw (B) | No Tags (B) | Prec=2 + Compact (B) | Static + Glyph Dedup (B) | Reduction | `SvgValidate` (`Svg1_1`) | `SvgDraw.rasterize` Self-MAE (`/255`) | `librsvg-2.so.2` MAE (`/255`) |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `sine_pole` (`fun2d`, `fun2dRange`) | 47,021 | 46,753 | 34,961 | 16,269 | 2.89x | 0 diags | 0.0142 | 0.4805 |
| `contour_labels` (`40x40` filled + labels) | 861,482 | 861,428 | 519,127 | 84,980 | 10.14x | 0 diags | 0.0566 | 2.2625 |
| `scatter_ols` (200 pts + 95% CI) | 171,206 | 159,539 | 115,881 | 35,501 | 4.82x | 0 diags | 0.0228 | 0.9091 |
| `complex_domain` (`120x120` `Oklch` PNG raster) | 66,837 | 66,783 | 54,627 | 39,014 | 1.71x | 0 diags | 0.0166 | 0.6766 |
| `sombrero_3d` (`20x20` surface + wireframe + contours) | 1,520,542 | 1,154,133 | 968,905 | 341,085 | 4.46x | 0 diags | 0.0804 | 2.8835 |
| `math_gallery` (`2x2` `Plot.grid`) | 89,226 | 88,842 | 64,617 | 26,997 | 3.31x | 0 diags | 0.0178 | 0.7136 |
| **Aggregate (6 plots)** | **2,756,314** | **2,377,478** | **1,758,118** | **543,846** | **5.07x** | **0 diags** | **max 0.0804** | **max 2.8835** |

- Aggregate reduction is **5.07x** (exceeding the `>= 4x` target), with `SvgDraw.rasterize` self-MAE `<= 0.0804 / 255` (threshold `<= 1.0 / 255`) and `librsvg-2.so.2` differential MAE at 96 DPI `<= 2.8835 / 255` (threshold `<= 3.5 / 255`).
- In `docs/lib/plot/`, `PLOT-val-surface3d.svg` uses a `14x14` grid (`115,424` bytes) to stay below `DocArtifacts.maxSvgBytes = 131,072`.

### `E2` — Batched 70-Figure Compilation, Rendering & Freshness Timings

Measured end-to-end on the 70-figure `lib/plot` gallery (`--lib lib --library plot ...`):

| Phase | Cold Cache | Warm (`build/cache`) | Warm (populated fresh cache) | Notes |
|---|---:|---:|---:|---|
| `runedoc --artifacts-program` | 2.129 s | — | — | Elaborates `plot` + 70 figures, emits `render.sml` + `render.build` |
| `bin/rune --units --cache-dir ...` | 15.280 s | 3.700 s | 4.882 s | Single batched compile of all 70 figures |
| `bin/runevm --heap-size 134217728` | 3.282 s | — | 3.062 s | Single VM process for all 70 SVGs (~44–47 ms/figure; memoized `FontBook.default ()`) |
| `runedoc --artifacts-dir` (site emit) | 5.473 s | — | 7.175 s | Validates all 70 SVGs, builds Markdown pages, writes `docs/lib/plot/` |
| **Compile + Render subtotal** | **18.562 s** | **6.762 s** | **7.944 s** | Warm compile+render (`6.762–7.944 s`) is well within the `<= 18 s` target |
| **Full end-to-end (`prog + compile + render + site`)** | **26.164 s** | — | **17.248 s** | Even full warm end-to-end stays below `18 s` |

- **Incremental `--existing-manifest docs/lib/plot/artifacts.tsv` no-op rerun:**
  - `runedoc --artifacts-program --existing-manifest docs/lib/plot/artifacts.tsv`: **4.372 s** (detects all 70 hashes match, omits `render.build`, so `make docs` skips `rune` and `runevm` completely).
  - `bin/runevm render.rbc --out ... --existing-manifest docs/lib/plot/artifacts.tsv`: **0.409 s** (reuses all 70 `.svg` files with zero re-rendering).
  - `runedoc --artifacts-dir docs/lib/plot` site refresh: **7.040 s**.
- **`runedoc --check` on `docs/lib/plot`:** **7.631 s** (`--check` auto-loading `docs/lib/plot/artifacts.tsv`, or **7.815 s** with explicit `--artifacts-dir docs/lib/plot --check`). Note: while `runedoc --check` avoids spawning `rune` or `runevm` (zero figure execution), it still elaborates `basis` + `lib/plot`'s 13 required libraries, checks all 70 `Draw.scene` figure expressions, statically verifies all 70 SVGs, and regenerates/diffs all 111 output files in bytecode on `runevm`—which is why `lib/plot`'s `--check` takes ~7.6 s rather than the aspirational `<= 1 s` target from `M0`.
- **Budget regression check (`bin/rune-test run 'budgets/*/runedoc-*'`):** **9/9 PASS** (`runedoc-ir`, `runedoc-page` on both register and stack VMs; zero regression on non-figure libraries).

### `E3` — `FontBuiltin` Visual Legibility & Light/Dark Rendering Audit

- Proof-sheet SVGs and representative gallery figures (`PLOT-val-complexdomain.svg`, `PLOT-val-surface3d.svg`, `PLOT-val-grid.svg`, `PLOT_THEME-val-dark.svg`, `PLOT-val-contour2d-filled.svg`, `PLOT_CALENDAR-val-timeseries2d.svg`, `PLOT_SCALE-type-continuous.svg`) rendered via `librsvg-2.so.2` + `libcairo.so.2` at 96 DPI and inspected visually as PNGs.
- Character spacing, baseline alignment, minus signs (`-0.75`, `-10^0`), superscripts (`10^3`, `10^1`), fractions (`(z^2-1)/(z+2i)`), inline contour labels, hierarchical calendar ticks (`Q1 2024`, `Q2`, ..., `Q1 2025`), and contrast on both light (`#ffffff`) and dark (`PlotTheme.dark`) backgrounds passed inspection with zero missing `.notdef` glyphs and no outline edits needed in `lib/font/font_builtin.sml`.

### `docs/lib/plot/` Final Size & Byte Budgets

| Metric | Actual (`M11`) | Limit / Target |
|---|---:|---:|
| Committed `.svg` files (`docs/lib/plot/fig/*.svg`) | **70** (`21 + 30 + 19`) | 70 |
| Smallest `.svg` (`PLOT-val-implicit2d.svg`) | **10,999 B** | — |
| Median `.svg` size | **19,547.5 B** (~19.1 KiB) | ~25 KiB |
| Mean `.svg` size | **23,359.2 B** (~22.8 KiB) | — |
| Largest `.svg` (`PLOT-val-surface3d.svg`) | **115,424 B** (~112.7 KiB) | `<= 131,072 B` (`DocArtifacts.maxSvgBytes`) |
| Total `docs/lib/plot/fig/*.svg` | **1,635,146 B** (1,596.8 KiB / **1.56 MiB**) | `<= 3.5 MiB` |
| `docs/lib/plot/artifacts.tsv` | **11,148 B** (70 rows) | — |
| `docs/lib/plot/sig/PLOT.md` | **95,032 B** (36.6% headroom) | `<= 150,000 B` (`DocSite.pageLimit`) |
| `docs/lib/plot/sig/PLOT_STAT.md` | **18,130 B** | `<= 150,000 B` |
| `docs/lib/plot/sig/PLOT_CALENDAR.md` | **23,625 B** | `<= 150,000 B` |
| `docs/lib/plot/sig/PLOT_THEME.md` | **10,454 B** | `<= 150,000 B` |
| `docs/lib/plot/sig/PLOT_SCALE.md` | **11,374 B** | `<= 150,000 B` |

### Host & Container Environment Notes

- **`librsvg-2.so.2` vs `rsvg-convert`:** Standalone `rsvg-convert` and `pkg-config` CLI binaries are not installed in this container, whereas shared libraries `librsvg-2.so.2`, `libcairo.so.2`, and `libgobject-2.0.so.0` are installed and exercised via Python `ctypes` for both `E1` differential MAE checks and `E3` visual PNG spot-checks.
- **`~/.local/rune-hosts`:** Only read-only `mlton-20241230` is present in `~/.local/rune-hosts` (with `/usr/bin/mlton`); SML/NJ, Poly/ML, and MLKit host toolchains are not installed in this container, so builds and checks ran with `DOCTOR=no BOOTHOST=mlton MLTON=/usr/bin/mlton`.

---

## Future roadmap handoff (out of scope here)

To fulfill the owner's requirement to leave the door open for additional code-generated documentation constructs without over-building them now, the `DocArtifacts` registry (`D2`) provides a clean extension path for future roadmaps:

| Future directive | `DocArtifacts.kind` | Expected SML type | Output artifact / Markdown rendering |
|---|---|---|---|
| `Table:` / `Table (slug):` | `MarkdownTable` | `{header : string list, rows : string list list}` | Validated GFM table (`.md` fragment or embedded directly via `artifacts.tsv`) |
| `Output:` / `Output (slug):` | `EvalOutput` | `string` | Captured text/pretty-printed output rendered as fenced text block (e.g., `lib/pretty`, `lib/json`, `lib/xml`) |
| `Raster:` / `Raster (slug):` | `ImagePng` | `Image.t` | Deterministic lossless PNG via `lib/png` (`fig/<id>.png`) for pixel/colorimetry/raster docs (`lib/image`, `lib/color`, `lib/font`) |
| `Math:` / `Math (slug):` | `MathSvg` | `string` (LaTeX) | Pure-SML `FontMath` -> `Draw.Math` -> compact SVG (for `lib/math` formulas where GitHub MathJax falls short) |
| Light/dark `<picture>` pairing | `DrawSvgPair` | `{light : Draw.scene, dark : Draw.scene}` | GitHub `<picture>` `<source media="(prefers-color-scheme: dark)">` if transparent or theme-adaptive diagrams are ever desired beyond opaque-background plots |

Each future kind adds one entry to `DocArtifacts.specOf`, one emitter branch in the batched harness, and one Markdown renderer in `DocPage`—with zero changes to `DocSite` lifecycle, `artifacts.tsv`, `rune --units` batching, or `docs-figures` freshness verification.
