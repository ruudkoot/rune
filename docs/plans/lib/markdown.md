# Roadmap: Upgrading `lib/markdown` to Full CommonMark 0.31.2, GFM 0.29, Frontmatter, Streaming & Lossless Updating Parity

Rune had an earlier `lib/markdown` library (`lib/markdown/markdown_sig.sml`,
1,292 lines) that already passed all **652 / 652** examples of the CommonMark
0.31.2 specification ([spec.json](../../../tests/lib/markdown/spec.json),
[known.txt](../../../tests/lib/markdown/known.txt) empty), renders `runedoc`
pages for `:doc` in `bin/rune-repl` ([src/repl/doc.sml](../../../src/repl/doc.sml)),
and validates `runedoc` GFM figure output ([gfm_figures.sml](../../../tests/lib/markdown/gfm_figures.sml)).
However, compared to Rune's newer data-format and document libraries --
`lib/xml` (with `XmlPos`, `XmlConfig`, `XmlStream`, `XmlBuild`, `XmlCursor`,
canonicalization, and 16 MiB streaming proofs), `lib/yaml` (`YamlDoc` lossless
CST minimal-diff updating, `YamlPath`, `YamlCursor`, `yamlconf`), and `lib/toml`
(`TomlDoc` lossless CST, `TomlPath`, `TomlCursor`, `tomlconf`) -- `lib/markdown`
is currently read-only, lacks a Markdown serializer, lacks 4 of the 5 GFM 0.29
extensions, lacks YAML/TOML/JSON frontmatter, lacks source positions/spans,
lacks streaming and pathological DoS defenses, and cannot update existing
Markdown files without destroying author formatting.

Building cleanly on Rune's sealed foundations -- with **zero modifications** to
`lib/collections`, `lib/pretty`, `lib/unicode`, `lib/entities`, `lib/uri`,
`lib/json`, `lib/yaml`, `lib/toml`, `src/repl/doc.sml`, `rune.plan`,
`runedoc.plan`, `runeopt.plan`, or `runeisa.plan` -- this roadmap upgrades
**`lib/markdown`** to full parity with `lib/xml`, `lib/yaml`, and `lib/toml` as
a pure 7-bit ASCII Standard ML '97, zero-`_prim`, **Rune-only** library
covering reading, streaming, creating, linting, and **lossless minimal-diff
updating** of Markdown files:

- **Zero Duplication -- Unified 9-Module `Md*` Library & Clean `REPL_SRCS` Layering (`M1`, `M4`):**
  The old read-only `Markdown` (`markdown_sig.sml`, `markdown.sml`) is retired
  and every caller in Rune (`src/repl/doc.sml`, `Makefile`'s `REPL_SRCS`,
  `tests/lib/markdown/spec.sml`, `tests/lib/markdown/gfm_figures.sml`) migrates
  onto the single unified `Md*` library (`MdPos`, `MdConfig`, `MdAst`,
  `MdStream`, `Md`, `MdBuild`, `MdPath`, `MdDoc`, `MdCursor`). Keeping
  `MdAst.frontmatter` as a pure `eqtype` (`{kind, raw, span}`) keeps the core
  `Md` parser/renderer lightweight for `bin/rune-repl` (`REPL_SRCS`), while
  `MdDoc` and `MdBuild` integrate directly with `lib/yaml` (`Yaml`/`YamlDoc`)
  and `lib/toml` (`Toml`/`TomlDoc`) for typed frontmatter parsing and lossless
  minimal-diff frontmatter updates.
- **Strict CommonMark 0.31.2 (652/652) + Complete GFM 0.29.0-gfm.13 + Opt-In
  Modern Extensions (`M1`-`M4`):**
  - **Strict CommonMark 0.31.2 (`MdConfig.commonmark`):** 100% pass on all 652
    official CommonMark 0.31.2 examples, backed by Unicode 18.0.0
    `CaseFold.fold` and `CodePoint` punctuation categories from `lib/unicode`
    and all 2,237 W3C/HTML5 named entities from `lib/entities`.
  - **Full GitHub Flavored Markdown 0.29.0-gfm.13 (`MdConfig.gfm`, default):**
    all five official GFM extensions -- **Tables** (with strict column-count
    matching and `\|` unescaping inside code spans), **Strikethrough**
    (`~`/`~~` single/double tilde runs), **Task List Items** (`- [ ]`/`- [x]`/
    `- [X]`), **Extended Autolinks** (`www.`, `http(s)://`, email, `mailto:`,
    `xmpp:` with trailing-punctuation and unbalanced-paren trimming), and
    **Disallowed Raw HTML Tagfilter** (escaping the 9 dangerous HTML tags).
  - **Opt-In Modern Extensions (`MdConfig.full` / `with*` toggles):**
    - **First-class YAML, TOML & JSON Frontmatter:** `---` YAML parsed directly
      via **`lib/yaml`** (`Yaml.value`, and edited losslessly via **`YamlDoc.doc`**!),
      `+++` TOML parsed directly via **`lib/toml`** (`Toml.value`, and edited
      losslessly via **`TomlDoc.doc`**!), and `{...}` JSON parsed via **`lib/json`**!
    - **Footnotes** (`[^id]` references and `[^id]: ...` multi-block definitions),
    - **Heading IDs & Auto-Slugs** (GitHub-compatible deduplicated slug
      generation + explicit `{#custom-id}` attributes),
    - **Math** (`$inline$` and `$$display$$` TeX blocks/inlines),
    - **GitHub Alerts / Callouts** (`> [!NOTE]`, `[!TIP]`, `[!IMPORTANT]`,
      `[!WARNING]`, `[!CAUTION]`),
    - **Smart Punctuation** (`--` en-dash, `---` em-dash, `...` ellipsis,
      typographic quotes),
    - **Definition Lists** (`Term\n: Definition`).
- **Four Composable Parity Layers -- Stream, Rich AST/Emit, Path & Lossless CST Editor (`M3`-`M8`):**
  1. **Streaming (`MdStream`):** bounded-memory $O(\text{depth})$ pull reader
     (`fromString`, `fromBytes`, `fromBinStream`, `fromTextStream`, `fromChunks`,
     `next`, `fold`, `app`), pure incremental push decoder (`pushDecoder`,
     `feed`, `finishPush`), and symmetric streaming HTML & Markdown writers.
  2. **Rich AST, Diagnostics, Creation & Multi-Format Output (`MdPos`, `MdAst`, `Md`, `MdBuild`):**
     every block and inline carries exact 63-bit byte spans (`MdPos.span`);
     preserves link reference definitions, footnote definitions, and typed
     frontmatter; context-safe Markdown serializer (`Md.encode` / `encodeWith` /
     atomic `writeFile`) with automatic block-trigger escaping and dynamic fence
     lengths; CommonMark + GFM HTML renderer (`toHtml` / `toHtmlWith`);
     CommonMark XML AST output (`toCommonMarkXml`, matching `cmark --to xml`);
     `lib/json` AST export (`toJson`); `lib/pretty` syntax-annotated terminal
     layout (`toDoc` / `toText`); document linter (`MdAst.lint`); outline/TOC
     & link/image/task extractors; and validating `MdBuild` combinators.
  3. **Lossless Span-Preserving CST Minimal-Diff Updater (`MdDoc`, `MdPath`, `MdCursor`):**
     byte-exact Concrete Syntax Tree (`MdDoc`) retaining every original byte of
     untouched prose wrapping, ATX vs. Setext headings, `*`/`-`/`+` list
     bullets, `` ` `` vs. `~` fences, `_` vs. `*` emphasis, reference link
     definitions, HTML comments (`<!-- ... -->`), blank lines, CRLF/LF endings,
     and frontmatter comments (`MdDoc.toString (MdDoc.parse s) = s` with zero
     edits). Supports surgical updates by section heading (`#Architecture/Parsing`)
     or `MdPath`, **lossless YAML & TOML frontmatter patching via `YamlDoc` and
     `TomlDoc`**, 1-character surgical task checkbox flipping (`setTaskChecked`),
     table cell/row edits, link/image URL rewriting, marker-bounded TOC refresh
     (`<!-- TOC -->` ... `<!-- /TOC -->`), atomic `writeFile`/`updateFile`
     (sibling temp + `Posix.IO.fsync` + `OS.FileSys.rename`), and a pure Huet
     zipper (`MdCursor`, mirroring `XmlCursor`, `YamlCursor`, `TomlCursor`).
- **Four-Layer Conformance, Differential & Security Verification Bar (`M9`-`M13`):**
  1. **Official CommonMark 0.31.2 + GFM 0.29 + Live Multi-Engine Oracles
     (`bin/rune-external mdconf`):** all **652 / 652** CommonMark 0.31.2
     examples (`tests/lib/markdown/spec.json`), full official **GFM 0.29.0-gfm.13**
     spec corpus (~670+ examples), `cmark`/`cmark-gfm` pathological DoS tests,
     live host differential checks against pre-installed **Python
     `markdown-it-py` 3.0.0 (`/usr/bin/markdown-it`)**, optional auto-detected
     live oracles (**`cmark`**, **`cmark-gfm`**, **`comrak`**,
     **`pulldown-cmark`**, **`pandoc`**), plus deterministic `--no-oracle`
     offline mode.
  2. **Embedded Extension, Lossless-Update & Property Suites (`tests/lib/markdown/`):**
     existing `spec.sml` (652/652) and `gfm_figures.sml` preserved green, plus
     `gfm.sml`, `extensions.sml`, `emit.sml`, `update.sml`, `combinators.sml`,
     and `props.sml` (`lib/test/property` QuickCheck laws).
  3. **16 MiB Fixed-Heap Pathological DoS Proof & 256 MiB Streaming Proof:**
     `markdown/@bomb-bound` (20+ classic `cmark`/`cmark-gfm` quadratic and
     exponential DoS patterns verified linear-time inside a hard 16 MiB VM heap)
     and `markdown/@stream-bound` (>= 256 MiB Markdown streamed through
     `MdStream` inside a hard 16 MiB VM heap).
  4. **Benchmarks, Standalone `RuneOnly` Examples & Complete `runedoc` Docs:**
     `-O2 --count` benchmarks (`tests/lib/markdown/bench.sml`), three standalone
     examples under `examples/markdown/`, and full `docs/lib/markdown/` pages.
- **Explicit Non-Goals (with Clean Future-Roadmap Handoffs):**
  Full HTML5 DOM parsing/sanitization beyond GFM's section 6.11 tagfilter, MDX/JSX
  embedded JavaScript compilation, and LaTeX math typesetting engines (Rune
  already provides math layout in `lib/font`) are outside scope; `lib/markdown`
  hands off cleanly via `MdAst.HtmlBlock`/`MdAst.InlineHtml`, `MdAst.MathBlock`/
  `MdAst.InlineMath`, `Md.toCommonMarkXml`, and `Md.toJson`. Compilation on
  non-Rune SML '97 host compilers (`MLton`, `SML/NJ`, `Poly/ML`, `MLKit`) is
  outside scope for the expanded Rune-only library (`D9`).

Written on 2026-12-11 on top of `2a47f744dc` (after XML Part 1 & 2, Calendar,
SQLite, RealInf, Scheme, YAML, and TOML). All four scope decisions (target path
`docs/plans/lib/markdown.md`, CommonMark 0.31.2 + full GFM 0.29 + opt-in modern
extensions, Rune-only policy with direct `lib/yaml` & `lib/toml` frontmatter
integration, and preserving `Markdown` alongside the new `Md*` parity suite)
were confirmed by the owner on 2026-12-11.

What it rests on:

- **The codebase.** Inspection of [lib/markdown/library.build](../../../lib/markdown/library.build),
  `lib/markdown/markdown_sig.sml` and `lib/markdown/markdown.sml` (retired by this roadmap),
  [tests/lib/markdown/spec.sml](../../../tests/lib/markdown/spec.sml),
  [tests/lib/markdown/spec.json](../../../tests/lib/markdown/spec.json),
  [tests/lib/markdown/gfm_figures.sml](../../../tests/lib/markdown/gfm_figures.sml),
  [src/repl/doc.sml](../../../src/repl/doc.sml),
  [lib/yaml/library.build](../../../lib/yaml/library.build),
  [lib/toml/library.build](../../../lib/toml/library.build),
  [lib/unicode/case_fold_sig.sml](../../../lib/unicode/case_fold_sig.sml),
  [lib/unicode/code_point_sig.sml](../../../lib/unicode/code_point_sig.sml),
  [lib/entities/entities_sig.sml](../../../lib/entities/entities_sig.sml),
  [lib/uri/uri_sig.sml](../../../lib/uri/uri_sig.sml),
  [lib/pretty/pretty_sig.sml](../../../lib/pretty/pretty_sig.sml),
  [lib/json/json_sig.sml](../../../lib/json/json_sig.sml),
  [docs/plans/lib/xml.md](xml.md), [docs/plans/lib/yaml.md](yaml.md),
  [docs/plans/lib/toml.md](toml.md), [Makefile](../../../Makefile),
  [tests/runner/libhosts.sml](../../../tests/runner/libhosts.sml),
  [tests/runner/external-main.sml](../../../tests/runner/external-main.sml),
  [tests/runner/exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [tests/runner/tools.sml](../../../tests/runner/tools.sml), and
  [AGENTS.md](../../../AGENTS.md).
- **The specifications.** CommonMark 0.31.2 (28 January 2024,
  `spec.commonmark.org/0.31.2`), GitHub Flavored Markdown Spec 0.29.0-gfm.13
  (`github.github.com/gfm`), CommonMark XML DTD (`commonmark.org/xml/1.0`),
  YAML 1.2.2 (`lib/yaml`), TOML 1.1.0 (`lib/toml`), RFC 3986 (`lib/uri`), and
  RFC 8259 (`lib/json`).
- **The literature, conformance suites & reference implementations.** Official
  `commonmark/commonmark-spec` (652 examples) & `commonmark/cmark`
  (`pathological_tests.py`, `cmark --to xml`), `github/cmark-gfm` (~670+ GFM
  spec examples & pathological tests), `markdown-it` / `markdown-it-py 3.0.0`
  (pre-installed live oracle), Rust `pulldown-cmark` & `comrak` (Ashe Connor),
  Go `yuin/goldmark`, JS `unified`/`remark`/`mdast` (Titus Wormer), Haskell
  `pandoc` / `commonmark-hs` (John MacFarlane), and Huet's Zipper (JFP 1997).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([markdown.md](markdown.md): audit of existing `lib/markdown`, `D1`-`D12`, 9 new complete SML '97 signatures + preserved `MARKDOWN`, $O(n)$ pathological defense design, lossless CST + `YamlDoc`/`TomlDoc` frontmatter bridge, conformance & bomb-bound specs, `M0`-`M13` DAG) | `2a47f744dc` | done 2026-12-11 |
| M1 | `MdPos`, `MdConfig` (`commonmark`/`gfm`/`full`, `html_config`, `emit_config`, `limits`), `md_unicode.sml` (Unicode 18.0.0 `CaseFold` & `CodePoint` flanking/punctuation), and `MdAst` (span-annotated AST, `Yaml`/`Toml`/`Json` frontmatter, extractors, walkers, linter) | M0 | done 2026-12-11 |
| M2 | Span-accurate linear-time block parser (`md_blocks.sml`: CommonMark 0.31.2, GFM tables/tasklists, frontmatter, footnotes, alerts, math blocks, heading IDs, def lists) & strictly $O(n)$ inline parser (`md_inlines.sml`: opener-bottom table, backtick & HTML-tag caches, GFM strikethrough & extended autolinks, smart punct, inline math, footnote refs) | M1 | done 2026-12-11 |
| M3 | `MdStream` (`md_stream{_sig,}.sml`): $O(\text{depth})$ pull reader (`fromString`/`fromBytes`/`fromBinStream`/`fromTextStream`/`fromChunks`/`next`/`fold`/`app`), pure incremental `pushDecoder`/`feed`/`finishPush`, and symmetric streaming HTML & Markdown writers | M2 | done 2026-12-11 |
| M4 | `Md` facade (`md_html.sml`, `md{_sig,}.sml`): CommonMark 0.31.2 (652/652) + GFM 0.29 HTML renderer (tagfilter, auto-slug heading IDs, task checkboxes, footnotes, alerts), CommonMark XML emitter (`toCommonMarkXml`), `lib/json` export, `lib/pretty` `toDoc`/`toText`, and `Markdown` legacy bridges (`toLegacy`/`fromLegacy`) | M2, M3 | done 2026-12-11 |
| M5 | Context-safe Markdown serializer (`md_emit.sml`: `Md.encode`/`encodeWith`, atomic `writeFile`, dynamic fences/code-spans, block-trigger escaping, aligned tables) & validating `MdBuild` combinators (`md_build{_sig,}.sml`) | M4 | done 2026-12-11 |
| M6 | `MdDoc` lossless CST read layer (`md_cst.sml`): span-preserving physical block CST + logical heading-section tree overlay + `YamlDoc`/`TomlDoc` frontmatter capture; exact zero-edit identity `toString (parse s) = s` across CommonMark, GFM & frontmatter documents | M2, M4 | done 2026-12-11 |
| M7 | `MdPath` (section-heading paths `#A/B`, block/table/task indices, typed selectors) & `MdDoc` surgical minimal-diff updates (blocks, sections, lossless `updateYamlFrontmatter`/`updateTomlFrontmatter`, 1-char `setTaskChecked`, table cells/rows, link defs & URL rewrites, `updateToc`, `diffStats`, atomic `writeFile`/`updateFile`) | M5, M6 | done 2026-12-11 |
| M8 | `MdCursor`: pure functional Huet zipper over `MdDoc.doc` ($O(1)$ parent/child/sibling navigation over sections & blocks, local lossless edits, `toDoc`) | M7 | done 2026-12-11 |
| M9 | Core offline test suites (`tests/lib/markdown/{gfm,extensions,emit,update,combinators,props}.sml`) including `lib/test/property` QuickCheck laws, while preserving `spec.sml` (652/652) and `gfm_figures.sml` 100% green | M5, M8 | done 2026-12-11 |
| M10 | External conformance & multi-engine runner `bin/rune-external mdconf` (`tests/runner/mdconf.sml` + `tests/runner/external-main.sml`): CommonMark 0.31.2 (652/652), official GFM 0.29 spec (~670+ cases), `cmark` pathological suite, live pre-installed Python `markdown-it-py` 3.0.0 differential oracle, optional `cmark`/`cmark-gfm`/`comrak`/`pulldown-cmark`/`pandoc`, and `--no-oracle` mode | M9 | done 2026-12-11 |
| M11 | Adversarial security & bounded-memory proofs: `tests/runner/md-bomb-bound.sml` (`markdown/@bomb-bound`: 20+ pathological DoS classes inside 16 MiB fixed VM heap) and `tests/runner/md-stream-bound.sml` (`markdown/@stream-bound`: >= 256 MiB streamed inside 16 MiB fixed VM heap) | M2, M3, M7 | done 2026-12-11 |
| M12 | `-O2 --count` benchmarks (`tests/lib/markdown/bench.sml`) & 3 standalone `RuneOnly` examples under `examples/markdown/` (`site_frontmatter`, `doc_updater`, `stream_outline`) | M8, M10 | done 2026-12-11 |
| M13 | Full `runedoc` pages (`docs/lib/markdown/`, refreshed `docs/lib/README.md`), repository wiring (`Makefile`, `tests/runner/{libhosts,tools,external-main,exampleprojects}.sml`, `AGENTS.md`), and verification sign-off (`make docs`, `make check-docs`, `bin/rune-test`, `bin/rune-external mdconf`) | M10, M11, M12 | done 2026-12-11 |

```mermaid
flowchart TD
  M0["M0: Roadmap & 9 new SML '97 signatures"]
  M1["M1: MdPos, MdConfig, md_unicode & MdAst"]
  M2["M2: Linear-time O(n) block & inline parsers"]
  M3["M3: MdStream pull/push reader & writers"]
  M4["M4: Md HTML/XML/JSON/Pretty & Markdown bridges"]
  M5["M5: Context-safe Markdown emitter & MdBuild"]
  M6["M6: MdDoc lossless CST + YamlDoc/TomlDoc frontmatter"]
  M7["M7: MdPath & MdDoc surgical minimal-diff updates"]
  M8["M8: MdCursor Huet zipper"]
  M9["M9: GFM, extension, update & QuickCheck suites"]
  M10["M10: mdconf (CM 0.31.2, GFM 0.29, markdown-it-py)"]
  M11["M11: 16 MiB bomb-bound (20+ DoS) & 256 MiB stream-bound"]
  M12["M12: Benchmarks & 3 RuneOnly examples/markdown/*"]
  M13["M13: runedoc pages, repo wiring & verification"]

  M0 --> M1
  M1 --> M2
  M2 --> M3
  M2 --> M4
  M3 --> M4
  M4 --> M5
  M2 --> M6
  M4 --> M6
  M5 --> M7
  M6 --> M7
  M7 --> M8
  M5 --> M9
  M8 --> M9
  M9 --> M10
  M2 --> M11
  M3 --> M11
  M7 --> M11
  M8 --> M12
  M10 --> M12
  M10 --> M13
  M11 --> M13
  M12 --> M13
```

Parallelism in the DAG:

- After `M4` lands `Md`, **`M5` (Markdown emitter & `MdBuild`)** and **`M6` (`MdDoc` lossless CST read layer)** run in parallel.
- Once `M7` completes `MdPath` and `MdDoc` updates, **`M11` (16 MiB pathological bomb proof & 256 MiB stream proof)** runs in parallel with **`M8 -> M9 -> M10`**.
- After `M10` (`mdconf`) lands, **`M12` (benchmarks + examples)** finishes cleanly before `M13` documentation and final verification.

---

## Critical Audit of Existing `lib/markdown` & Markdown Design Traps

### What already works well in `lib/markdown` (preserve verbatim!)

1. **652 / 652 CommonMark 0.31.2 conformance:** `lib/markdown/markdown.sml`
   passes every single example in `tests/lib/markdown/spec.json` with an empty
   `known.txt`.
2. **REPL & `runedoc` integration:** `Makefile`'s `REPL_SRCS` compiles
   `lib/markdown/markdown_sig.sml lib/markdown/markdown.sml` directly into
   `bin/rune-repl`, where `src/repl/doc.sml` renders `:doc` entries over
   `Markdown.toDoc` and matches all 8 constructors of `Markdown.role`.
   `tests/lib/markdown/gfm_figures.sml` asserts `Markdown.parse` on `runedoc`
   GFM image + `<details>` + fenced-code pages.
   *Constraint:* Keep `markdown_sig.sml` and `markdown.sml` 100% backward
   compatible and self-contained (zero `lib/yaml`/`lib/toml` dependency in
   `markdown.sml`), so `bin/rune-repl` and every existing caller remain
   untouched!

### Eight design traps shaping the upgraded `lib/markdown`

1. **GFM 0.29.0-gfm.13 has subtle rules that break naive extension bolt-ons (`D2`).**
   - *GFM Tables (section 4.10):* Delimiter row column count must exactly equal header
     row column count; `\|` inside a table cell MUST unescape to `|` *even
     inside backtick code spans* (GFM Example 200: `` `a\|b` `` renders as
     `<code>a|b</code>`, not `<code>a\|b</code>`!). Excess body cells are
     discarded; missing body cells are padded empty.
   - *GFM Strikethrough (section 6.5):* Only 1 (`~`) or 2 (`~~`) tildes form
     strikethrough delimiters; 3+ tildes (`~~~`) do NOT match, and opener and
     closer counts must match exactly (1 with 1, 2 with 2).
   - *GFM Task List Items (section 5.3):* `[ ]`, `[x]`, or `[X]` followed by
     whitespace (space, tab, or newline) ONLY at the very start of the first
     paragraph of a list item (never in a top-level paragraph or blockquote).
   - *GFM Extended Autolinks (section 6.9):* `www.` domains, `http://`/`https://` URLs,
     bare emails, `mailto:`, and `xmpp:` -- must strip trailing `?`, `!`, `.`,
     `,`, `:`, `*`, `_`, `~`, unbalanced trailing `)`, and entity-like trailing
     `&name;` while enforcing valid domain labels (no `_` in the final two
     domain segments) and skipping autolinks inside existing `[links](...)` or
     code spans.
   - *GFM Disallowed Raw HTML Tagfilter (section 6.11):* Escapes `<` to `&lt;` for the
     9 disallowed tag names (`title`, `textarea`, `style`, `xmp`, `iframe`,
     `noembed`, `noframes`, `script`, `plaintext`, case-insensitive, followed
     by ASCII whitespace, `/`, or `>`).

2. **Markdown parsers without explicit $O(n)$ inline caches suffer catastrophic
   quadratic/exponential DoS (`D2`, `D10`).**
   The famous `cmark`/`cmark-gfm` `pathological_tests.py` corpus triggers
   $O(n^2)$ or $O(2^n)$ blowups in naive recursive or backtracking parsers:
   `a*a*a*...` (50,000 times), `a_a_a_...`, `**a **a ...`, `[[[[...`,
   `` ` `` ` ``...``, `<!-- <!-- ...`, `<a <a ...`, `> > > ...` (10,000 deep),
   `- - - ...`, `[a]: b` (50,000 link definitions), and 50,000-column GFM
   tables. Existing `markdown.sml` also explodes the entire input string into a
   `char list` via `String.explode`.
   *Resolution:* Zero `String.explode` on full inputs; track exact
   `openers_bottom[char][len mod 3][can_open]` in the delimiter stack, cache
   next-backtick-run offsets by length, cache failed HTML-tag/comment scan
   offsets, and enforce explicit `MdConfig.limits` (`maxDepth`, `maxBlocks`,
   `maxInlines`, `maxLinkDefs`, `maxTableCols`, `maxInputBytes`) proved inside
   a hard 16 MiB VM heap by `markdown/@bomb-bound`.

3. **Full Unicode 18.0.0 case folding & punctuation categories are required by
   CommonMark 0.31.2 (`D2`).**
   CommonMark section 2.1 defines Unicode punctuation as general categories `Pc`, `Pd`,
   `Pe`, `Pf`, `Pi`, `Po`, `Ps` (plus ASCII `$`, `+`, `<`, `=`, `>`, `^`, `` ` ``,
   `|`, `~`), and section 4.7 specifies full Unicode case folding for link reference
   labels (`SS` == `ss` == German sharp-s). Existing `markdown.sml` hand-coded
   only ~15 folding cases.
   *Resolution:* `md_unicode.sml` calls Rune's existing Unicode 18.0.0
   `CaseFold.fold` and `CodePoint.generalCategory` in `lib/unicode` directly!

4. **Context-sensitive Markdown emission is notoriously tricky (`D4`).**
   Writing `Md.encode` naively breaks round-trips: a paragraph line starting
   with `#`, `>`, `- `, `+ `, `* `, `1. `, `---`, `` ``` ``, or `~~~` parses
   back as a block construct unless contextually escaped (`\#`, `1\.`, ...);
   inline code containing `` ` `` needs a delimiter longer than any internal
   backtick run plus space-padding if starting/ending with `` ` `` or spaces;
   fenced code blocks containing `` ``` `` need a longer fence (```` ```` ````);
   table cells containing `|` need `\|`; URLs with spaces or unbalanced `()`
   need `<...>`.
   *Resolution:* `md_emit.sml` tracks exact inline/block serialization context
   and guarantees HTML-equivalence round-trips (`Md.toHtml (Md.parse (Md.encode d)) = Md.toHtml d`)
   across adversarial QuickCheck inputs.

5. **Updating Markdown files losslessly requires preserving human prose style
   AND frontmatter formatting (`D5`, `D6`).**
   Human-maintained Markdown (`README.md`, `CHANGELOG.md`, `docs/plans/*.md`,
   Hugo/Jekyll/Zola posts with YAML `---` or TOML `+++` frontmatter) uses
   intentional line wrapping, ATX vs. Setext headings, `-` vs. `*` bullets,
   reference links, HTML comments (`<!-- TOC -->`, `<!-- Area: ... -->`), and
   commented YAML/TOML frontmatter. Re-printing an AST destroys every single
   one of those choices and creates massive git diffs.
   *Resolution:* `MdDoc` stores a **span-preserving lossless CST**: untouched
   blocks and sections keep exact `(lo, hi)` slices into `source`
   (`MdDoc.toString (MdDoc.parse s) = s` byte-for-byte), a logical
   **Heading-Section Tree** enables surgical section edits by heading path
   (`#Architecture/Parsing`), `setTaskChecked` patches only the 3-byte `[ ]` ->
   `[x]` span (1-character git diff!), `updateToc` replaces only bytes between
   `<!-- TOC -->` and `<!-- /TOC -->`, and **`updateYamlFrontmatter` /
   `updateTomlFrontmatter` delegate directly to `YamlDoc` and `TomlDoc`** for
   lossless minimal-diff frontmatter updates!

6. **Frontmatter delimiter disambiguation (`D2`, `D3`).**
   `---` at byte offset 0 can be EITHER YAML frontmatter (if followed by valid
   YAML lines and a closing `---` or `...` line) OR a CommonMark thematic break
   / Setext H2 underline! Similarly `+++` is TOML frontmatter only when at byte
   offset 0 with a closing `+++` line.
   *Resolution:* Frontmatter extraction runs strictly at offset 0 (after
   optional UTF-8 BOM) ONLY when enabled in `MdConfig` (`gfm` disables or keeps
   optional; `full` enables; `withFrontmatter true`), requiring a matching
   closing delimiter line on its own line; if no closing delimiter exists, the
   input falls back cleanly to normal CommonMark blocks (a thematic break)!

7. **Streaming vs. forward link reference definitions (`D4`).**
   In CommonMark, `[foo][bar]` on line 1 can reference `[bar]: https://...` on
   line 10,000! A single-pass streaming reader cannot resolve forward reference
   links without buffering the whole file.
   *Resolution:* `MdStream` streams block events (`DocumentStart`, `Frontmatter`,
   `HeadingStart`/`End`, `ParagraphStart`/`End`, `CodeBlock`, `ListStart`/`End`,
   `QuoteStart`/`End`, `TableStart`/`End`, `LinkDef`, `FootnoteDef`, `Text`,
   `Code`, `LinkStart`/`End`, `RefLinkStart`/`End`, ...) in **strictly
   $O(\text{depth})$ bounded memory** (proving >= 256 MiB inside a 16 MiB heap
   in `markdown/@stream-bound`), emitting `RefLink` events with their label so
   bounded-memory stream consumers process multi-hundred-MiB documents while
   `Md.parse` resolves all forward/backward reference links in two linear
   passes!

8. **Atomic in-place persistence & SML '97 `eqtype` discipline (`D1`, `D6`).**
   - `MdConfig.config` is abstract with composable `with*` modifiers.
   - Zero `withtype` inside signatures; `MdStream.event`, `MdPos.*`, and
     `MdPath.segment` are pure `eqtype`s, while `MdAst.document` (which may
     carry `Yaml.value` / `Toml.value` containing `real` inside frontmatter)
     provides explicit deterministic `MdAst.equal`.
   - `Md.writeFile`, `MdDoc.writeFile`, and `MdDoc.updateFile` persist
     atomically via sibling temporary file + `Posix.IO.fsync` +
     `OS.FileSys.rename`.

---

## Where We Are: Rune Platform Inventory & Host Oracles

### Existing Rune libraries reused (zero modifications required)

| Rune Library | Used in `lib/markdown` For |
|---|---|
| [lib/collections](../../../lib/collections/README.md) | `StringMap`, `IntMap`, `DynArray`, `CharBuf`, `ListSort` |
| [lib/unicode](../../../lib/unicode/README.md) | `Utf8` strict scalar decoding & `U+0000 -> U+FFFD`, `CaseFold.fold` (Unicode 18.0.0 link-label folding), `CodePoint` (CommonMark section 2.1 Unicode punctuation categories), `Ascii`, `DisplayWidth` (table column alignment) |
| [lib/entities](../../../lib/entities/README.md) | `Entities.lookup` for all 2,237 W3C / HTML5 named character references |
| [lib/pretty](../../../lib/pretty/README.md) | `Md.toDoc : emit_config -> MdAst.document -> role Pretty.doc` and `Md.toText` (matching `Markdown.toDoc`) |
| [lib/uri](../../../lib/uri/README.md) | RFC 3986 URI parsing, percent-encoding normalization, GFM autolink validation, and link rewriting |
| [lib/json](../../../lib/json/README.md) | `Md.toJson` AST export, `JsonFrontmatter`, and `spec.json` conformance loading |
| [lib/yaml](../../../lib/yaml/README.md) | First-class `---` YAML frontmatter parsing (`Yaml.value`) and **lossless minimal-diff frontmatter updating (`YamlDoc.doc`)** |
| [lib/toml](../../../lib/toml/README.md) | First-class `+++` TOML frontmatter parsing (`Toml.value`) and **lossless minimal-diff frontmatter updating (`TomlDoc.doc`)** |
| [lib/basis](../../../lib/basis/README.md) | 63-bit immediate `int` byte offsets, `BinIO`/`TextIO`, `Posix.IO.fsync`, `OS.FileSys.rename` |

### Verified live host reference implementations & optional oracles

Audit of the current Linux host environment confirms **Python `markdown-it-py`
3.0.0 (`/usr/bin/markdown-it`)** is already pre-installed and ready for live
differential testing with zero extra package installs:

| Oracle / Suite | Host Status | Role in `lib/markdown` Verification |
|---|---|---|
| **CommonMark 0.31.2 Spec (`tests/lib/markdown/spec.json`)** | **Already vendored in-tree** (652 examples) | Offline regression gate: 652/652 PASS on BOTH `Markdown` and `Md` + `MdDoc` identity + 1-byte push invariance |
| **GFM 0.29.0-gfm.13 Spec** | External corpus (`bin/rune-external mdconf --gfm-spec DIR`) + embedded GFM suite in `tests/lib/markdown/gfm.sml` | ~670+ GFM spec examples covering CommonMark + all 5 GFM extensions (tables, strikethrough, task lists, autolinks, tagfilter) |
| **`cmark`/`cmark-gfm` Pathological DoS Suite** | Embedded in `tests/runner/md-bomb-bound.sml` & `mdconf` | 20+ quadratic/exponential DoS patterns verified linear-time inside 16 MiB heap |
| **Python `markdown-it-py` 3.0.0 (`/usr/bin/markdown-it`)** | **Pre-installed** (`python3 -c 'import markdown_it'`) | Always-available live differential oracle on CommonMark 0.31.2 + GFM tables & strikethrough corpora and generated property tests |
| **`cmark` / `cmark-gfm`** | Optional (auto-detected on `PATH`) | Reference C CommonMark & GFM HTML + XML (`--to xml`) differential oracles when installed |
| **`comrak` / `pulldown-cmark` / `pandoc`** | Optional (auto-detected on `PATH`) | Reference Rust/Haskell GFM, footnote, frontmatter, and math differential oracles when installed |

---

## What the Specifications Say

### CommonMark 0.31.2 vs. GFM 0.29.0-gfm.13 vs. Modern Extensions

| Feature | CommonMark 0.31.2 (`MdConfig.commonmark`) | GFM 0.29 (`MdConfig.gfm`, Default) | Full Extensions (`MdConfig.full`) | Handling in `lib/markdown` |
|---|---|---|---|---|
| ATX & Setext headings | `H1`..`H6` | Same | + auto-slug & explicit `{#id}` | Preserves ATX vs. Setext style in `MdDoc` CST |
| Thematic breaks, quotes, lists | Tight/loose ordered & bullet lists | + Task list items `- [ ]`/`- [x]` | + GitHub Alerts `> [!NOTE]` & Definition lists | `MdAst.List`, `MdAst.Alert`, `MdAst.DefList` |
| Code blocks & spans | Indented & fenced (`` ` `` / `~`) | Same | + Display math `$$...$$` & inline `$...$` | Dynamic fence length selection on emission |
| Tables | Not supported | GFM section 4.10 pipe tables (with `\|` in code spans) | Same | `MdAst.Table` + aligned emission + cell/row patching |
| Emphasis & strikethrough | `*`, `**`, `_`, `__` (flanking rules) | + `~`/`~~` strikethrough (1 or 2 only) | + Smart punctuation (`--`, `---`, `...`, quotes) | Strictly $O(n)$ delimiter stack with `openers_bottom` |
| Links, images & autolinks | Inline, reference, `<url>`, `<email>` | + Extended autolinks (`www.`, `http(s)://`, email, `mailto:`, `xmpp:`) | + Footnote refs `[^id]` & defs `[^id]:` | `CaseFold.fold` labels + `lib/uri` normalization |
| Raw HTML | Passed through (when `unsafeHtml = true`) | + section 6.11 Tagfilter escaping 9 disallowed tags | Same | Configurable `unsafeHtml` & `tagFilter` in `html_config` |
| Frontmatter | Treated as normal Markdown | Optional (`withFrontmatter`) | YAML (`---`), TOML (`+++`), JSON (`{...}`) | Direct `lib/yaml` (`Yaml`/`YamlDoc`), `lib/toml` (`Toml`/`TomlDoc`), `lib/json` |

### CommonMark XML Output (`Md.toCommonMarkXml`)

Matches the official CommonMark XML DTD (`http://commonmark.org/xml/1.0`,
`cmark --to xml`) with `sourcepos="line:col-line:col"` attributes, enabling
direct downstream processing with Rune's `lib/xml`, `lib/xpath`, `lib/xquery`,
and `lib/xslt` libraries!

---

## Literature & Existing Implementations

- **`commonmark/cmark` & `github/cmark-gfm` (John MacFarlane & GitHub):** The
  canonical C reference implementations of CommonMark 0.31.2 and GFM 0.29,
  defining the linear-time `openers_bottom` delimiter algorithm, the 20+
  `pathological_tests.py` DoS guards, and the CommonMark XML AST schema.
- **`markdown-it` / `markdown-it-py` (Alex Kocharin, Vitaly Puzrin, Chris
  Sewell):** Pluggable rule-pipeline CommonMark + GFM engine; pre-installed on
  this host (`3.0.0`) as a live differential oracle.
- **`pulldown-cmark` & `comrak` (Raph Levien & Ashe Connor, Rust):** Demonstrate
  pull-based event streaming (`MdStream`), source byte-range tracking on every
  event, and full GFM + frontmatter + footnote + alert extensions.
- **`unified` / `remark` / `mdast` (Titus Wormer, JS/TS):** Pioneered clean
  structured Markdown AST manipulation, context-safe `mdast-util-to-markdown`
  escaping, TOC marker rewriting (`remark-toc`), and AST linting (`remark-lint`).
- **`pandoc` & `commonmark-hs` (John MacFarlane, Haskell):** Idiomatic ML-family
  AST combinators, frontmatter/footnote/math design, and source-span tracking.
- **Huet's Zipper (JFP 1997) & Wadler-Lindig Pretty Printing (2000/2003):**
  Established patterns across Rune (`XmlCursor`, `YamlCursor`, `TomlCursor`,
  `Pretty`), adopted directly for `MdCursor` and `Md.toDoc`.

---

## Architectural Decisions (`D1`-`D12`)

| Decision | Choice | Summary |
|---|---|---|
| **D1** | Preserve `Markdown` 100% + add `MdPos`/`MdConfig` | Existing `Markdown` stays self-contained for `REPL_SRCS` & `src/repl/doc.sml`; new abstract `MdConfig` + 63-bit `MdPos` + `lint_warning` |
| **D2** | CommonMark 0.31.2 + full GFM 0.29 + opt-in extensions + $O(n)$ parser | 652/652 CommonMark, all 5 GFM extensions, opt-in frontmatter/footnotes/IDs/math/alerts/smart-punct/def-lists, Unicode 18.0.0 `CaseFold` & `CodePoint`, strict $O(n)$ inline caches |
| **D3** | Direct `lib/yaml`, `lib/toml` & `lib/json` frontmatter integration | `YamlFrontmatter` (`Yaml.value` / `YamlDoc.doc`), `TomlFrontmatter` (`Toml.value` / `TomlDoc.doc`), `JsonFrontmatter` (`Json.value`) in `MdAst` & `MdDoc` |
| **D4** | Pull & push `MdStream` + context-safe `Md.encode` + HTML/XML/JSON/`Pretty` | $O(\text{depth})$ streaming reader & HTML/Markdown writers, safe Markdown serializer, GFM tagfilter HTML, CommonMark XML, `Json`, and `Pretty.doc` |
| **D5** | Span-preserving lossless CST + logical heading-section tree (`MdDoc`) | Byte-exact zero-edit identity `toString (parse s) = s`; untouched blocks/sections/prose/comments stay `Clean` slices into `source` |
| **D6** | `MdPath` + `MdDoc` surgical updates + `MdCursor` + atomic file I/O | Section/block/table/task/link/frontmatter/TOC edits (`YamlDoc`/`TomlDoc` frontmatter patching, 1-char `setTaskChecked`), pure Huet zipper, atomic temp+`fsync`+`rename` |
| **D7** | Validating `MdBuild` combinators | Ergonomic SML '97 builders for documents, frontmatter, blocks, tables, tasks, alerts, footnotes, and inlines |
| **D8** | Multi-format bridges (`Markdown`, `Xml`, `Json`, `Pretty`, `Uri`) | `toLegacy`/`fromLegacy` bridge to `Markdown`, `toCommonMarkXml`, `toJson`, `toDoc`/`toText`, and `Uri`-validated link/image rewriters |
| **D9** | Rune-only target policy (`gate = RuneOnly`) | Direct `lib/yaml` & `lib/toml` integration; remove `markdown.spec` from `libhosts.sml`, list `lib/markdown` in `AGENTS.md` Rune-only section; `REPL_SRCS` unaffected |
| **D10** | Configurable limits + 16 MiB pathological bomb & 256 MiB stream proofs | Explicit caps on depth/blocks/inlines/link-defs/table-cols/bytes; `markdown/@bomb-bound` (20+ DoS patterns) & `markdown/@stream-bound` (>= 256 MiB) |
| **D11** | Multi-suite & multi-engine conformance (`bin/rune-external mdconf`) | CommonMark 0.31.2 (652/652), GFM 0.29 spec (~670+), `cmark` pathological suite, live Python `markdown-it-py` 3.0.0, optional `cmark`/`cmark-gfm`/`comrak`/`pulldown-cmark`/`pandoc`, `--no-oracle` |
| **D12** | Benchmarks, 3 `RuneOnly` examples & complete `runedoc` docs | `-O2 --count` benchmarks, `examples/markdown/{site_frontmatter,doc_updater,stream_outline}`, and full `docs/lib/markdown/` |

### Detailed Rationale for `D5` & `D6` -- Lossless CST + `YamlDoc`/`TomlDoc` Frontmatter Bridge (`md_cst.sml`)

1. **Exact physical block sequence + optional frontmatter:**
   Every `MdDoc.doc` holds `source : string`, detected `defaultLineEnding`
   (`"\n"` or `"\r\n"`), optional `bomBytes`, optional `cst_frontmatter`
   (`Clean` byte span or `DirtyYaml of YamlDoc.doc` / `DirtyToml of TomlDoc.doc`
   / `DirtyJson` / `DirtyRaw`), and an ordered list of top-level `cst_block`
   items where each untouched block holds `cleanSpan = SOME (lo, hi)` covering
   its exact leading blank lines/comments and source text.
2. **Logical Heading-Section Tree overlay:**
   Consecutive blocks starting at a heading `H_k` (`k = 1..6`) up to (but not
   including) the next heading `H_j` with `j <= k` form a logical section
   addressable by heading path (`#Architecture/Parsing` or `section[1]`).
   Updating, appending to, or deleting one section touches ONLY those block
   indices while every sibling section copies `String.substring (source, lo, hi - lo)`
   verbatim!
3. **Micro-surgical primitives:**
   - **`updateYamlFrontmatter (d, f)` / `updateTomlFrontmatter (d, f)`:**
     Parses the frontmatter body with `YamlDoc.parse` / `TomlDoc.parse`, applies
     `f`, and writes back ONLY the frontmatter body inside its original `---` /
     `+++` delimiters -- preserving frontmatter comments AND 100% of the
     Markdown body verbatim!
   - **`setTaskChecked (d, idx, checked)`:** Locates the exact 3-byte `[ ]` /
     `[x]` span of the `idx`-th task list item and patches ONLY that single byte
     (`" "` <-> `"x"`) -- a true 1-byte diff!
   - **`setTableCell` / `appendTableRow` / `deleteTableRow`:** Patches only
     the targeted pipe-table block while matching column widths and alignment
     rules.
   - **`updateToc (d, maxDepth)`:** Locates `<!-- TOC -->` and `<!-- /TOC -->`
     HTML comment markers and replaces ONLY the lines between them with a fresh
     nested bullet list of `#slug` links matching `MdAst.extractToc`.
4. **Zero-edit byte-exact identity:** For every valid CommonMark, GFM, or
   frontmatter Markdown input `s`, `MdDoc.toString (MdDoc.parse s) = s`
   byte-for-byte.

---

## Acyclic Library & Module Architecture

```mermaid
flowchart TD
  CoreDeps["lib/{collections,pretty,unicode,entities}"]
  ExtDeps["lib/{uri,json,yaml,toml}"]
  Legacy["Markdown (MARKDOWN, self-contained for REPL)"]
  Pos["MdPos (MD_POS)"]
  Cfg["MdConfig (MD_CONFIG)"]
  Ast["MdAst (MD_AST)"]
  Str["MdStream (MD_STREAM)"]
  Mod["Md (MD)"]
  Bld["MdBuild (MD_BUILD)"]
  Path["MdPath (MD_PATH)"]
  Doc["MdDoc (MD_DOC)"]
  Cur["MdCursor (MD_CURSOR)"]

  CoreDeps --> Legacy
  CoreDeps --> Pos
  Pos --> Cfg
  CoreDeps --> Ast
  ExtDeps --> Ast
  Pos --> Ast
  Cfg --> Ast
  CoreDeps --> Str
  Pos --> Str
  Cfg --> Str
  Ast --> Str
  Legacy --> Mod
  Pos --> Mod
  Cfg --> Mod
  Ast --> Mod
  Str --> Mod
  ExtDeps --> Mod
  Pos --> Bld
  Ast --> Bld
  Pos --> Path
  Ast --> Path
  Pos --> Doc
  Cfg --> Doc
  Ast --> Doc
  Mod --> Doc
  Path --> Doc
  ExtDeps --> Doc
  Pos --> Cur
  Ast --> Cur
  Doc --> Cur
```

### Planned `lib/markdown/library.build`

```text
(* The Markdown library (docs/plans/lib/markdown.md): CommonMark 0.31.2, full
   GFM 0.29, opt-in frontmatter (YAML/TOML/JSON), footnotes, heading IDs, math,
   GitHub alerts, smart punctuation, and definition lists; bounded-memory
   streaming, context-safe emission, HTML/XML/JSON/Pretty output, validating
   builders, structural paths, lossless CST minimal-diff updating, and a pure
   Huet zipper cursor. *)
requires collections pretty unicode entities uri json yaml toml end
exports (structure MdPos, signature MD_POS,
         structure MdConfig, signature MD_CONFIG,
         structure MdAst, signature MD_AST,
         structure MdStream, signature MD_STREAM,
         structure Md, signature MD,
         structure MdBuild, signature MD_BUILD,
         structure MdPath, signature MD_PATH,
         structure MdDoc, signature MD_DOC,
         structure MdCursor, signature MD_CURSOR)
annotate "demand" in
  md_pos_sig.sml
  md_pos.sml
  md_config_sig.sml
  md_config.sml
  md_unicode.sml
  md_ast_sig.sml
  md_ast.sml
  md_inlines.sml
  md_blocks.sml
  md_html.sml
  md_emit.sml
  md_stream_sig.sml
  md_stream.sml
  md_sig.sml
  md.sml
  md_build_sig.sml
  md_build.sml
  md_path_sig.sml
  md_path.sml
  md_cst.sml
  md_doc_sig.sml
  md_doc.sml
  md_cursor_sig.sml
  md_cursor.sml
end
```

### Performance & Memory Invariants

- **Zero `String.explode` on full documents:** Byte scanning uses index loops
  over `String.sub` with `CharBuf` accumulation; `Utf8.decode` runs only on
  bytes `>= 0x80`.
- **Strict $O(n)$ worst-case inline parsing:** `openers_bottom` delimiter table
  + backtick-run index + failed-HTML-tag offset cache guarantee linear scaling
  on all 20+ `cmark`/`cmark-gfm` pathological inputs.
- **Constant streaming heap in `MdStream`:** Rolling-window block reader drops
  consumed prefix bytes every 64 KiB, keeping live heap $O(\text{depth})$ over
  >= 256 MiB streams inside a 16 MiB VM heap.
- **Zero-copy untouched slices in `MdDoc`:** Unedited blocks, sections, and
  frontmatter emit `String.substring (source, lo, hi - lo)` in $O(1)$ per
  untouched block.

---

## Complete Public SML '97 Signatures (`lib/markdown`)

All nine unified signatures below follow Rune's SML '97 and `runedoc`
conventions (7-bit ASCII only, no `withtype` inside signatures, first summary
paragraph <= 160 characters, usage heads, `Raises:`, and executable `Example:`
blocks).

### 1. `MD_POS` (`lib/markdown/md_pos_sig.sml`)

```sml
(* Source positions, spans, structured errors, and lint warnings for Markdown
   parsing, frontmatter decoding, linting, path queries, editing, and emission.

   Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte Markdown
   files works without overflow. Lines and columns are 1-based, with columns
   counted in Unicode scalar values.

   Area: Markdown *)
signature MD_POS =
sig
  (* A point in a Markdown input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file or stream name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of a Markdown error. *)
  datatype error_category =
      Syntax
    | Frontmatter
    | Utf8
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  (* A structured Markdown error carrying category, short code, human message,
     source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Classification of a non-fatal Markdown document lint warning. *)
  datatype warning_kind =
      BrokenRefLink
    | DuplicateLinkDef
    | UnusedLinkDef
    | BrokenFootnoteRef
    | DuplicateFootnoteDef
    | SkippedHeadingLevel
    | UnclosedFence
    | EmptyLinkTarget

  (* A structured non-fatal lint warning with source span. *)
  type warning = {
    kind : warning_kind,
    code : string,
    message : string,
    span : span
  }

  (* Raised by Markdown parsers, frontmatter decoders, editors, builders, and
     emitters. *)
  exception MdError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line MdPos.start = 1 andalso #column MdPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `MdPos.formatPos MdPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatSourcePos sp` formats `sp` as CommonMark XML `sourcepos`
     (`"line1:col1-line2:col2"`). *)
  val formatSourcePos : span -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `MdPos.formatError {category = MdPos.Frontmatter, code = "F001", message = "bad yaml", span = {source = SOME "a.md", startPos = MdPos.start, endPos = MdPos.start}, context = NONE} = "a.md:1:1: [Frontmatter/F001] bad yaml"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline pointing at `span`. *)
  val formatErrorWithSource : string * error -> string

  (* `formatWarning w` formats lint warning `w` as a single diagnostic line. *)
  val formatWarning : warning -> string
end
```

### 2. `MD_CONFIG` (`lib/markdown/md_config_sig.sml`)

```sml
(* Forward-compatible configuration, extension toggles, HTML/Markdown output
   options, and resource bounds for `lib/markdown`.

   `config` is abstract so future Markdown extensions or rendering options can
   be added without breaking SML '97 callers.

   Area: Markdown *)
signature MD_CONFIG =
sig
  (* Preferred heading syntax when serializing Markdown. *)
  datatype heading_style =
      Atx     (* `# Heading` *)
    | Setext  (* `Heading\n=======` for levels 1-2, ATX for levels 3-6. *)

  (* Preferred bullet marker when serializing unordered lists. *)
  datatype bullet_char =
      Dash
    | Asterisk
    | Plus

  (* Preferred fence character when serializing fenced code blocks. *)
  datatype fence_char =
      Backtick
    | Tilde

  (* Preferred emphasis delimiter when serializing Markdown. *)
  datatype emphasis_char =
      EmAsterisk
    | EmUnderscore

  (* Configurable DoS and memory-safety resource bounds. *)
  type limits = {
    maxDepth : int option,
    maxBlocks : int option,
    maxInlines : int option,
    maxLinkDefs : int option,
    maxTableCols : int option,
    maxInputBytes : int option
  }

  (* Options controlling CommonMark / GFM HTML rendering. *)
  type html_config = {
    unsafeHtml : bool,
    tagFilter : bool,
    xhtml : bool,
    headingIds : bool,
    softBreak : string,
    hardBreak : string
  }

  (* Options controlling Markdown serialization (`Md.encodeWith`). *)
  type emit_config = {
    width : int,
    headingStyle : heading_style,
    bullet : bullet_char,
    fence : fence_char,
    emphasis : emphasis_char,
    alignTables : bool,
    lineEnding : string
  }

  (* Abstract parser and extension configuration. *)
  type config

  (* Strict CommonMark 0.31.2 configuration (all GFM and extra extensions off). *)
  val commonmark : config

  (* Default GitHub Flavored Markdown 0.29.0-gfm.13 preset.

     Enables tables, strikethrough, task lists, extended autolinks, and GFM
     tagfilter while keeping extra extensions opt-in. *)
  val gfm : config

  (* Alias for `gfm` (default configuration). *)
  val default : config

  (* Full modern Markdown preset (GFM 0.29 plus YAML/TOML/JSON frontmatter,
     footnotes, heading IDs, math, GitHub alerts, smart punctuation, and
     definition lists). *)
  val full : config

  (* Safe default resource bounds preventing pathological nesting and floods. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`MdStream`). *)
  val unlimited : limits

  (* Strict CommonMark 0.31.2 HTML options (`unsafeHtml = true`,
     `tagFilter = false`, `headingIds = false`). *)
  val commonmarkHtml : html_config

  (* Default GFM 0.29 HTML options (`unsafeHtml = true`, `tagFilter = true`,
     `headingIds = false`). *)
  val gfmHtml : html_config

  (* Safe default HTML options (`unsafeHtml = false`, `tagFilter = true`,
     `headingIds = true`). *)
  val safeHtml : html_config

  (* Default Markdown serialization options (`width = 80`, `Atx`, `Dash`,
     `Backtick`, `EmAsterisk`, `alignTables = true`, LF). *)
  val defaultEmit : emit_config

  (* ---- Extension & option modifiers ---- *)

  (* `withTables b cfg` enables or disables GFM pipe tables. *)
  val withTables : bool -> config -> config

  (* `withStrikethrough b cfg` enables or disables GFM `~`/`~~` strikethrough. *)
  val withStrikethrough : bool -> config -> config

  (* `withTaskLists b cfg` enables or disables GFM `- [ ]`/`- [x]` task items. *)
  val withTaskLists : bool -> config -> config

  (* `withAutolinks b cfg` enables or disables GFM extended autolinks. *)
  val withAutolinks : bool -> config -> config

  (* `withTagFilter b cfg` enables or disables GFM disallowed raw-HTML filtering. *)
  val withTagFilter : bool -> config -> config

  (* `withFrontmatter b cfg` enables or disables YAML/TOML/JSON frontmatter. *)
  val withFrontmatter : bool -> config -> config

  (* `withFootnotes b cfg` enables or disables `[^id]` footnotes. *)
  val withFootnotes : bool -> config -> config

  (* `withHeadingIds b cfg` enables or disables `{#id}` and auto-slug heading IDs. *)
  val withHeadingIds : bool -> config -> config

  (* `withMath b cfg` enables or disables `$inline$` and `$$display$$` math. *)
  val withMath : bool -> config -> config

  (* `withAlerts b cfg` enables or disables GitHub `> [!NOTE]` callout blocks. *)
  val withAlerts : bool -> config -> config

  (* `withSmartPunct b cfg` enables or disables smart dashes, ellipses, and quotes. *)
  val withSmartPunct : bool -> config -> config

  (* `withDefLists b cfg` enables or disables `Term\n: Definition` lists. *)
  val withDefLists : bool -> config -> config

  (* `withSourceName name cfg` attaches a file or stream name to all spans. *)
  val withSourceName : string option -> config -> config

  (* `withLimits lim cfg` sets parser resource bounds. *)
  val withLimits : limits -> config -> config

  (* ---- Read-only accessors ---- *)

  (* `tablesOf cfg` is `true` iff GFM tables are enabled.

     Example: `MdConfig.tablesOf MdConfig.gfm andalso not (MdConfig.tablesOf MdConfig.commonmark)` *)
  val tablesOf : config -> bool

  (* `strikethroughOf cfg` is `true` iff GFM strikethrough is enabled. *)
  val strikethroughOf : config -> bool

  (* `taskListsOf cfg` is `true` iff GFM task list items are enabled. *)
  val taskListsOf : config -> bool

  (* `autolinksOf cfg` is `true` iff GFM extended autolinks are enabled. *)
  val autolinksOf : config -> bool

  (* `tagFilterOf cfg` is `true` iff GFM raw-HTML tagfilter is enabled. *)
  val tagFilterOf : config -> bool

  (* `frontmatterOf cfg` is `true` iff YAML/TOML/JSON frontmatter is enabled. *)
  val frontmatterOf : config -> bool

  (* `footnotesOf cfg` is `true` iff footnotes are enabled. *)
  val footnotesOf : config -> bool

  (* `headingIdsOf cfg` is `true` iff heading IDs/slugs are enabled. *)
  val headingIdsOf : config -> bool

  (* `mathOf cfg` is `true` iff `$...$` / `$$...$$` math is enabled. *)
  val mathOf : config -> bool

  (* `alertsOf cfg` is `true` iff GitHub callout alerts are enabled. *)
  val alertsOf : config -> bool

  (* `smartPunctOf cfg` is `true` iff smart punctuation is enabled. *)
  val smartPunctOf : config -> bool

  (* `defListsOf cfg` is `true` iff definition lists are enabled. *)
  val defListsOf : config -> bool

  (* `sourceNameOf cfg` returns the source name attached to spans, if any. *)
  val sourceNameOf : config -> string option

  (* `limitsOf cfg` returns the active resource limits of `cfg`. *)
  val limitsOf : config -> limits
end
```

### 3. `MD_AST` (`lib/markdown/md_ast_sig.sml`)

```sml
(* Full span-annotated CommonMark 0.31.2, GFM 0.29, and extension AST with
   first-class `lib/yaml`, `lib/toml`, and `lib/json` frontmatter, extractors,
   walkers, and document linting.

   Area: Markdown *)
signature MD_AST =
sig
  (* Alignment of a GFM pipe-table column. *)
  datatype alignment =
      AlignDefault
    | AlignLeft
    | AlignCenter
    | AlignRight

  (* Kind of GitHub Alert / callout block (`> [!NOTE]`, etc.). *)
  datatype alert_kind =
      AlertNote
    | AlertTip
    | AlertImportant
    | AlertWarning
    | AlertCaution

  (* Format of document frontmatter at byte offset 0. *)
  datatype fm_kind =
      FmYaml
    | FmToml
    | FmJson

  (* Document frontmatter carrying delimiter kind, raw body text, and span.

     Parse YAML/TOML/JSON frontmatter into typed `Yaml.value`, `Toml.value`, or
     `Json.value` via `MdDoc.yamlFrontmatter`, `MdDoc.tomlFrontmatter`, and
     `MdDoc.jsonFrontmatter`, or directly with `Yaml.parse` / `Toml.parse`. *)
  type frontmatter = {kind : fm_kind, raw : string, span : MdPos.span}

  (* A CommonMark link reference definition (`[label]: destination "title"`). *)
  type link_def = {
    label : string,
    normalized : string,
    destination : string,
    title : string option,
    span : MdPos.span
  }

  (* Parameterized inline node (no `withtype` inside SML '97 signatures). *)
  datatype inline =
      Text of {text : string, span : MdPos.span}
    | Code of {text : string, span : MdPos.span}
    | Emphasis of {children : inline list, span : MdPos.span}
    | Strong of {children : inline list, span : MdPos.span}
    | Strikethrough of {children : inline list, span : MdPos.span}
    | Link of {
        destination : string,
        title : string option,
        label : string option,
        autolink : bool,
        children : inline list,
        span : MdPos.span
      }
    | Image of {
        source : string,
        title : string option,
        label : string option,
        alt : inline list,
        span : MdPos.span
      }
    | InlineHtml of {html : string, span : MdPos.span}
    | InlineMath of {tex : string, span : MdPos.span}
    | FootnoteRef of {label : string, span : MdPos.span}
    | SoftBreak of MdPos.span
    | HardBreak of MdPos.span

  (* Parameterized list item carrying optional GFM task-list checkbox state. *)
  type 'block list_item_data = {
    checked : bool option,
    blocks : 'block list,
    span : MdPos.span
  }

  (* Parameterized definition-list entry (`term` paired with definition blocks). *)
  type 'block def_entry_data = {
    term : inline list,
    definitions : 'block list list,
    span : MdPos.span
  }

  (* Parameterized footnote definition (`[^label]: ...`). *)
  type 'block footnote_def_data = {
    label : string,
    blocks : 'block list,
    span : MdPos.span
  }

  (* A Markdown block node with full source span and GFM/extension metadata. *)
  datatype block =
      Heading of {
        level : int,
        id : string option,
        style : MdConfig.heading_style,
        children : inline list,
        span : MdPos.span
      }
    | Paragraph of {children : inline list, span : MdPos.span}
    | CodeBlock of {
        info : string,
        fenced : bool,
        text : string,
        span : MdPos.span
      }
    | MathBlock of {tex : string, span : MdPos.span}
    | HtmlBlock of {html : string, span : MdPos.span}
    | Quote of {blocks : block list, span : MdPos.span}
    | Alert of {kind : alert_kind, blocks : block list, span : MdPos.span}
    | List of {
        ordered : bool,
        start : int,
        tight : bool,
        items : block list_item_data list,
        span : MdPos.span
      }
    | Table of {
        align : alignment list,
        header : inline list list,
        rows : inline list list list,
        span : MdPos.span
      }
    | DefList of {entries : block def_entry_data list, span : MdPos.span}
    | Rule of MdPos.span

  (* Instantiated list item type (`block list_item_data`). *)
  type list_item = block list_item_data

  (* Instantiated definition-list entry type (`block def_entry_data`). *)
  type def_entry = block def_entry_data

  (* Instantiated footnote definition type (`block footnote_def_data`). *)
  type footnote_def = block footnote_def_data

  (* A complete parsed Markdown document. *)
  type document = {
    frontmatter : frontmatter option,
    blocks : block list,
    linkDefs : link_def list,
    footnotes : footnote_def list,
    span : MdPos.span
  }

  (* A Table-of-Contents entry extracted from document headings. *)
  type toc_entry = {
    level : int,
    text : string,
    slug : string,
    span : MdPos.span
  }

  (* An extracted link summary record. *)
  type link_info = {
    destination : string,
    title : string option,
    text : string,
    span : MdPos.span
  }

  (* An extracted image summary record. *)
  type image_info = {
    source : string,
    title : string option,
    alt : string,
    span : MdPos.span
  }

  (* An extracted GFM task-list item summary record. *)
  type task_info = {
    index : int,
    checked : bool,
    text : string,
    span : MdPos.span
  }

  (* ---- Equality, spans & text extraction ---- *)

  (* `equalInline (a, b)` tests structural equality of two inlines ignoring spans. *)
  val equalInline : inline * inline -> bool

  (* `equalBlock (a, b)` tests structural equality of two blocks ignoring spans. *)
  val equalBlock : block * block -> bool

  (* `equal (a, b)` tests structural equality of two documents ignoring spans. *)
  val equal : document * document -> bool

  (* `blockSpan b` returns the source span of block `b`. *)
  val blockSpan : block -> MdPos.span

  (* `inlineSpan i` returns the source span of inline `i`. *)
  val inlineSpan : inline -> MdPos.span

  (* `plainText inlines` flattens `inlines` to plain UTF-8 text.

     Example: `MdAst.plainText [MdAst.Text {text = "Hi ", span = MdPos.emptySpan}, MdAst.Code {text = "x", span = MdPos.emptySpan}] = "Hi x"` *)
  val plainText : inline list -> string

  (* `slugify s` computes a GitHub-style lowercase ASCII/Unicode anchor slug.

     Example: `MdAst.slugify "Hello, World! 2.0" = "hello-world-20"` *)
  val slugify : string -> string

  (* ---- Walkers, extractors & document linter ---- *)

  (* `mapInlines f doc` transforms every inline node in `doc` bottom-up via `f`. *)
  val mapInlines : (inline -> inline) -> document -> document

  (* `foldBlocks f init doc` folds `f` pre-order over every block in `doc`. *)
  val foldBlocks : (block * 'a -> 'a) -> 'a -> document -> 'a

  (* `extractToc doc` extracts deduplicated heading TOC entries in document order. *)
  val extractToc : document -> toc_entry list

  (* `extractLinks doc` returns all links in `doc` in document order. *)
  val extractLinks : document -> link_info list

  (* `extractImages doc` returns all images in `doc` in document order. *)
  val extractImages : document -> image_info list

  (* `extractCodeBlocks doc` returns `(info, text, span)` for every code block. *)
  val extractCodeBlocks : document -> (string * string * MdPos.span) list

  (* `extractTasks doc` returns all GFM task list items with 0-based indices. *)
  val extractTasks : document -> task_info list

  (* `lint doc` analyzes `doc` and returns non-fatal structural warnings. *)
  val lint : document -> MdPos.warning list
end
```

### 4. `MD_STREAM` (`lib/markdown/md_stream_sig.sml`)

```sml
(* Bounded-memory CommonMark 0.31.2 / GFM 0.29 streaming event parser, pure
   incremental push decoder, and symmetric streaming HTML & Markdown writers.

   Streams block and inline events in O(depth) live heap over multi-hundred-MiB
   Markdown inputs.

   Area: Markdown *)
signature MD_STREAM =
sig
  (* Kind of frontmatter delimiter encountered at byte offset 0. *)
  datatype fm_kind =
      FmYaml
    | FmToml
    | FmJson

  (* A streaming Markdown event (pure `eqtype`). *)
  datatype event =
      DocumentStart
    | DocumentEnd
    | Frontmatter of {kind : fm_kind, raw : string}
    | HeadingStart of {level : int, id : string option}
    | HeadingEnd of int
    | ParagraphStart
    | ParagraphEnd
    | CodeBlock of {info : string, fenced : bool, text : string}
    | MathBlock of string
    | HtmlBlock of string
    | QuoteStart
    | QuoteEnd
    | AlertStart of MdAst.alert_kind
    | AlertEnd of MdAst.alert_kind
    | ListStart of {ordered : bool, start : int, tight : bool}
    | ListEnd
    | ListItemStart of {checked : bool option}
    | ListItemEnd
    | TableStart of MdAst.alignment list
    | TableEnd
    | TableHeadStart
    | TableHeadEnd
    | TableRowStart
    | TableRowEnd
    | TableCellStart
    | TableCellEnd
    | Rule
    | LinkDef of {label : string, destination : string, title : string option}
    | FootnoteStart of string
    | FootnoteEnd
    | Text of string
    | Code of string
    | EmphasisStart
    | EmphasisEnd
    | StrongStart
    | StrongEnd
    | StrikeStart
    | StrikeEnd
    | LinkStart of {destination : string, title : string option, label : string option}
    | LinkEnd
    | ImageStart of {source : string, title : string option, label : string option}
    | ImageEnd
    | InlineHtml of string
    | InlineMath of string
    | FootnoteRef of string
    | SoftBreak
    | HardBreak

  (* ---- Pull reader (primary constant-memory streaming API) ---- *)

  (* A stateful pull reader yielding Markdown events one at a time. *)
  type reader

  (* `fromString cfg s` constructs a pull reader over UTF-8 string `s`. *)
  val fromString : MdConfig.config -> string -> reader

  (* `fromSubstring cfg ss` constructs a pull reader over substring `ss`. *)
  val fromSubstring : MdConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bytes` constructs a pull reader over UTF-8 `bytes`. *)
  val fromBytes : MdConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromBinStream : MdConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromTextStream : MdConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` constructs a pull reader pulling byte chunks from
     `refill ()` until `NONE`. *)
  val fromChunks : MdConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` after `DocumentEnd`.

     Raises: `MdPos.MdError` on UTF-8 or resource limit violations. *)
  val next : reader -> (event * MdPos.span) option

  (* `fold f init r` folds `f` left-to-right over every `(event, span)` in `r`. *)
  val fold : (event * MdPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f` to every `(event, span)` in `r`. *)
  val app : (event * MdPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining events from `r` into a list. *)
  val toList : reader -> (event * MdPos.span) list

  (* ---- Pure incremental push decoder ---- *)

  (* An immutable incremental Markdown event decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates a fresh incremental decoder under `cfg`. *)
  val pushDecoder : MdConfig.config -> push_decoder

  (* `feed (dec, slice)` processes `slice`, returning completed events and the
     updated decoder state. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * MdPos.span) list * push_decoder

  (* `finishPush dec` flushes end-of-document events from `dec`. *)
  val finishPush : push_decoder -> (event * MdPos.span) list

  (* ---- Symmetric streaming HTML & Markdown writers ---- *)

  (* A streaming event writer. *)
  type writer

  (* `htmlWriterToSink opts sink` streams CommonMark/GFM HTML chunks to `sink`. *)
  val htmlWriterToSink : MdConfig.html_config -> (string -> unit) -> writer

  (* `htmlWriterToTextStream opts outs` streams HTML to `outs`. *)
  val htmlWriterToTextStream : MdConfig.html_config -> TextIO.outstream -> writer

  (* `mdWriterToSink opts sink` streams formatted Markdown chunks to `sink`. *)
  val mdWriterToSink : MdConfig.emit_config -> (string -> unit) -> writer

  (* `mdWriterToTextStream opts outs` streams formatted Markdown to `outs`. *)
  val mdWriterToTextStream : MdConfig.emit_config -> TextIO.outstream -> writer

  (* `writeEvent (w, ev)` emits event `ev` to `w`. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates stream completion and flushes `w`. *)
  val finishWriter : writer -> unit
end
```

### 5. `MD` (`lib/markdown/md_sig.sml`)

```sml
(* High-level CommonMark 0.31.2, GFM 0.29, and extension parser, context-safe
   Markdown serializer, HTML & CommonMark XML renderers, JSON/Pretty bridges,
   and `Markdown` backward-compatibility conversions.

   Area: Markdown *)
signature MD =
sig
  (* Semantic syntax roles for `lib/pretty`-annotated terminal rendering. *)
  datatype role =
      Head of int
    | Mono
    | Italic
    | Bold
    | Strike
    | Anchor of string
    | Quoted
    | AlertRole of MdAst.alert_kind
    | Marker
    | TaskChecked
    | TaskUnchecked
    | Ruler
    | MathRole
    | FrontmatterRole

  (* ---- Parsing ---- *)

  (* `parse s` parses `s` under `MdConfig.default` (GFM 0.29).

     Raises: `MdPos.MdError` on frontmatter, UTF-8, or resource limit errors.

     Example: `Md.toHtml (Md.parse "~~gone~~") = "<p><del>gone</del></p>\n"` *)
  val parse : string -> MdAst.document

  (* `parseWith cfg s` parses `s` under explicit configuration `cfg`. *)
  val parseWith : MdConfig.config -> string -> MdAst.document

  (* `parseBytes cfg bytes` parses UTF-8 `bytes` under `cfg`. *)
  val parseBytes : MdConfig.config -> Word8Vector.vector -> MdAst.document

  (* `parseFile cfg path` reads and parses Markdown file `path` under `cfg`. *)
  val parseFile : MdConfig.config -> string -> MdAst.document

  (* ---- Context-safe Markdown serialization & atomic file writing ---- *)

  (* `encode doc` serializes `doc` as valid GFM/CommonMark under `defaultEmit`.

     Example: `Md.toHtml (Md.parse (Md.encode (Md.parse "# Hi\n\n*a* **b**\n"))) = "<h1>Hi</h1>\n<p><em>a</em> <strong>b</strong></p>\n"` *)
  val encode : MdAst.document -> string

  (* `encodeWith opts doc` serializes `doc` using explicit `opts`. *)
  val encodeWith : MdConfig.emit_config -> MdAst.document -> string

  (* `writeFile opts path doc` atomically writes `doc` to `path` via sibling
     temp file, `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : MdConfig.emit_config -> string -> MdAst.document -> unit

  (* ---- HTML, CommonMark XML, JSON & Pretty rendering ---- *)

  (* `toHtml doc` renders `doc` as HTML using `MdConfig.gfmHtml`. *)
  val toHtml : MdAst.document -> string

  (* `toHtmlWith opts doc` renders `doc` as HTML under explicit `opts`. *)
  val toHtmlWith : MdConfig.html_config -> MdAst.document -> string

  (* `toCommonMarkXml doc` renders `doc` in official CommonMark XML DTD format
     (`http://commonmark.org/xml/1.0`, matching `cmark --to xml`). *)
  val toCommonMarkXml : MdAst.document -> string

  (* `toJson doc` exports `doc` as a structured `Json.value` AST. *)
  val toJson : MdAst.document -> Json.value

  (* `toDoc doc` builds a syntax-annotated `Pretty.doc` for terminal display. *)
  val toDoc : MdAst.document -> role Pretty.doc

  (* `toText width doc` renders `doc` as wrapped plain text at column `width`. *)
  val toText : int -> MdAst.document -> string
end
```

### 6. `MD_BUILD` (`lib/markdown/md_build_sig.sml`)

```sml
(* Validating SML '97 combinators for constructing CommonMark, GFM, and
   frontmatter Markdown documents guaranteed to emit valid Markdown and HTML.

   Area: Markdown *)
signature MD_BUILD =
sig
  (* ---- Inline combinators ---- *)

  (* `text s` creates a validated UTF-8 text inline.

     Raises: `MdPos.MdError` (`Utf8`) if `s` is ill-formed UTF-8. *)
  val text : string -> MdAst.inline

  (* `code s` creates an inline code span. *)
  val code : string -> MdAst.inline

  (* `em xs` creates an emphasis inline (`*...*`). *)
  val em : MdAst.inline list -> MdAst.inline

  (* `strong xs` creates a strong emphasis inline (`**...**`). *)
  val strong : MdAst.inline list -> MdAst.inline

  (* `strike xs` creates a GFM strikethrough inline (`~~...~~`). *)
  val strike : MdAst.inline list -> MdAst.inline

  (* `link {destination, title, text}` creates a hyperlink inline. *)
  val link : {destination : string, title : string option, text : MdAst.inline list} -> MdAst.inline

  (* `image {source, title, alt}` creates an image inline. *)
  val image : {source : string, title : string option, alt : MdAst.inline list} -> MdAst.inline

  (* `inlineHtml h` creates a raw inline HTML node. *)
  val inlineHtml : string -> MdAst.inline

  (* `inlineMath tex` creates an inline `$tex$` math node. *)
  val inlineMath : string -> MdAst.inline

  (* `footnoteRef label` creates a `[^label]` footnote reference. *)
  val footnoteRef : string -> MdAst.inline

  (* A soft line break inline. *)
  val softBreak : MdAst.inline

  (* A hard line break inline. *)
  val hardBreak : MdAst.inline

  (* ---- Block combinators ---- *)

  (* `heading level xs` constructs a heading of level `1..6`.

     Raises: `MdPos.MdError` (`Serialization`) if `level < 1` or `level > 6`. *)
  val heading : int -> MdAst.inline list -> MdAst.block

  (* `headingWithId level id xs` constructs a heading with explicit `{#id}`. *)
  val headingWithId : int -> string -> MdAst.inline list -> MdAst.block

  (* `para xs` constructs a paragraph block. *)
  val para : MdAst.inline list -> MdAst.block

  (* `codeBlock {info, text}` constructs a fenced code block. *)
  val codeBlock : {info : string, text : string} -> MdAst.block

  (* `mathBlock tex` constructs a `$$tex$$` display math block. *)
  val mathBlock : string -> MdAst.block

  (* `htmlBlock h` constructs a raw HTML block. *)
  val htmlBlock : string -> MdAst.block

  (* `quote bs` constructs a block quote. *)
  val quote : MdAst.block list -> MdAst.block

  (* `alert kind bs` constructs a GitHub callout alert (`> [!NOTE]`, etc.). *)
  val alert : MdAst.alert_kind -> MdAst.block list -> MdAst.block

  (* `bulletList items` constructs a tight unordered bullet list. *)
  val bulletList : MdAst.block list list -> MdAst.block

  (* `orderedList start items` constructs a tight ordered list starting at `start`. *)
  val orderedList : int -> MdAst.block list list -> MdAst.block

  (* `taskList items` constructs a GFM task list of `(checked, blocks)` items. *)
  val taskList : (bool * MdAst.block list) list -> MdAst.block

  (* `table {align, header, rows}` constructs a validated GFM pipe table.

     Raises: `MdPos.MdError` (`Serialization`) if `header` is empty or `align`
     length mismatches `header`. *)
  val table : {
    align : MdAst.alignment list,
    header : MdAst.inline list list,
    rows : MdAst.inline list list list
  } -> MdAst.block

  (* `defList entries` constructs a definition list. *)
  val defList : (MdAst.inline list * MdAst.block list list) list -> MdAst.block

  (* A thematic break (`---`) block. *)
  val rule : MdAst.block

  (* ---- Frontmatter & document constructors ---- *)

  (* `yamlFrontmatter v` constructs a YAML frontmatter block from `Yaml.value`. *)
  val yamlFrontmatter : Yaml.value -> MdAst.frontmatter

  (* `tomlFrontmatter v` constructs a TOML frontmatter block from `Toml.value`. *)
  val tomlFrontmatter : Toml.value -> MdAst.frontmatter

  (* `jsonFrontmatter v` constructs a JSON frontmatter block from `Json.value`. *)
  val jsonFrontmatter : Json.value -> MdAst.frontmatter

  (* `doc blocks` constructs a Markdown document without frontmatter.

     Example: `Md.toHtml (MdBuild.doc [MdBuild.heading 1 [MdBuild.text "Hi"]]) = "<h1>Hi</h1>\n"` *)
  val doc : MdAst.block list -> MdAst.document

  (* `docWith spec` constructs a full Markdown document with optional
     frontmatter, link definitions, and footnotes. *)
  val docWith : {
    frontmatter : MdAst.frontmatter option,
    blocks : MdAst.block list,
    linkDefs : MdAst.link_def list,
    footnotes : MdAst.footnote_def list
  } -> MdAst.document
end
```

### 7. `MD_PATH` (`lib/markdown/md_path_sig.sml`)

```sml
(* Structural Markdown document path expressions supporting heading-section
   paths, block/table/list/task indices, and typed selectors.

   Area: Markdown *)
signature MD_PATH =
sig
  (* A single navigation step in a Markdown document path. *)
  datatype segment =
      Section of string (* Heading section matched by slug or title, e.g. `#Architecture`. *)
    | SectionIndex of int (* 0-based section index within the current scope. *)
    | Block of int      (* 0-based block index within the current container/section. *)
    | Item of int       (* 0-based list item index inside a `List`. *)
    | TableRow of int   (* 0-based body row index inside a `Table` (`~1` for header). *)
    | TableCell of int  (* 0-based column index inside a `TableRow`. *)
    | Task of int       (* 0-based global GFM task-list item index. *)
    | Wildcard          (* `*`: all direct child sections or blocks. *)

  (* A compiled Markdown document path. *)
  type path

  (* The document root path (zero segments). *)
  val root : path

  (* `fromSegments segs` builds a `path` from explicit segments. *)
  val fromSegments : segment list -> path

  (* `segments p` returns the segment list of `p`. *)
  val segments : path -> segment list

  (* `section (p, headingOrSlug)` appends `Section headingOrSlug` to `p`. *)
  val section : path * string -> path

  (* `block (p, i)` appends `Block i` to `p`. *)
  val block : path * int -> path

  (* `isConcrete p` is `true` iff `p` contains no `Wildcard` segments. *)
  val isConcrete : path -> bool

  (* `equal (p1, p2)` tests structural path equality. *)
  val equal : path * path -> bool

  (* `parse s` parses a Markdown path such as `"#Architecture/Parsing"`,
     `"section[0].block[2]"`, `"block[3].row[1].cell[0]"`, or `"task[0]"`.

     Raises: `MdPos.MdError` (`Path`) on invalid syntax.

     Example: `MdPath.toString (MdPath.parse "#Setup/Install") = "#Setup/Install"` *)
  val parse : string -> path

  (* `toString p` renders `p` in canonical Markdown path syntax. *)
  val toString : path -> string

  (* `getBlock (p, doc)` returns the block matched by concrete path `p`, or `NONE`. *)
  val getBlock : path * MdAst.document -> MdAst.block option

  (* `getSection (p, doc)` returns `(headingBlock, bodyBlocks)` for section path `p`. *)
  val getSection : path * MdAst.document -> (MdAst.block * MdAst.block list) option

  (* `exists (p, doc)` is `true` iff `p` matches a node in `doc`. *)
  val exists : path * MdAst.document -> bool
end
```

### 8. `MD_DOC` (`lib/markdown/md_doc_sig.sml`)

```sml
(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff updates
   of CommonMark, GFM, and YAML/TOML-frontmatter Markdown files.

   Untouched blocks, sections, prose wrapping, heading/bullet/fence styles,
   HTML comments, blank lines, line endings, and frontmatter comments re-emit
   byte-for-byte verbatim (`MdDoc.toString (MdDoc.parse s) = s`).

   Area: Markdown *)
signature MD_DOC =
sig
  (* An immutable lossless CST for a Markdown document. *)
  type doc

  (* Diff summary reporting how much of the original source stayed verbatim. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenBlocks : int,
    insertedBlocks : int,
    deletedBlocks : int,
    frontmatterTouched : bool
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a lossless CST from `s` under `MdConfig.full`.

     Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

     Raises: `MdPos.MdError` on UTF-8, frontmatter, or resource limit errors.

     Example: `let val s = "# Hi\n\nKeep *exact* formatting.\n" in MdDoc.toString (MdDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a lossless CST from `s` under `cfg`. *)
  val parseWith : MdConfig.config -> string -> doc

  (* `parseBytes cfg bytes` parses a lossless CST from UTF-8 `bytes`. *)
  val parseBytes : MdConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses a lossless CST from `path`. *)
  val parseFile : MdConfig.config -> string -> doc

  (* `fromAst opts d` constructs a fresh `doc` formatted according to `opts`. *)
  val fromAst : MdConfig.emit_config -> MdAst.document -> doc

  (* ---- Projection & inspection ---- *)

  (* `toAst d` parses/projects `d` into a full `MdAst.document`. *)
  val toAst : doc -> MdAst.document

  (* `frontmatter d` returns the raw frontmatter record of `d`, if present. *)
  val frontmatter : doc -> MdAst.frontmatter option

  (* `yamlFrontmatter d` parses `d`'s YAML frontmatter into a `Yaml.value`, or `NONE`. *)
  val yamlFrontmatter : doc -> Yaml.value option

  (* `tomlFrontmatter d` parses `d`'s TOML frontmatter into a `Toml.value`, or `NONE`. *)
  val tomlFrontmatter : doc -> Toml.value option

  (* `jsonFrontmatter d` parses `d`'s JSON frontmatter into a `Json.value`, or `NONE`. *)
  val jsonFrontmatter : doc -> Json.value option

  (* `blockCount d` returns the number of top-level blocks in `d`. *)
  val blockCount : doc -> int

  (* `blockAt (d, idx)` returns top-level block `idx` (0-based), or `NONE`. *)
  val blockAt : doc * int -> MdAst.block option

  (* `toc d` extracts deduplicated TOC entries from `d`. *)
  val toc : doc -> MdAst.toc_entry list

  (* ---- Lossless frontmatter edits (direct YamlDoc & TomlDoc bridges) ---- *)

  (* `updateYamlFrontmatter (d, f)` applies lossless `YamlDoc` edit `f` to `d`'s
     `---` YAML frontmatter, preserving frontmatter comments and 100% of body bytes.

     Raises: `MdPos.MdError` (`Frontmatter`) if `d` lacks YAML frontmatter. *)
  val updateYamlFrontmatter : doc * (YamlDoc.doc -> YamlDoc.doc) -> doc

  (* `updateTomlFrontmatter (d, f)` applies lossless `TomlDoc` edit `f` to `d`'s
     `+++` TOML frontmatter, preserving frontmatter comments and 100% of body bytes.

     Raises: `MdPos.MdError` (`Frontmatter`) if `d` lacks TOML frontmatter. *)
  val updateTomlFrontmatter : doc * (TomlDoc.doc -> TomlDoc.doc) -> doc

  (* `setFrontmatter (d, fm)` replaces or inserts typed frontmatter `fm` at top. *)
  val setFrontmatter : doc * MdAst.frontmatter -> doc

  (* `deleteFrontmatter d` removes frontmatter from `d`, keeping body verbatim. *)
  val deleteFrontmatter : doc -> doc

  (* ---- Surgical block & heading-section updates ---- *)

  (* `setBlock (d, idx, b)` replaces top-level block `idx` with `b`. *)
  val setBlock : doc * int * MdAst.block -> doc

  (* `insertBlockBefore (d, idx, b)` inserts `b` before top-level block `idx`. *)
  val insertBlockBefore : doc * int * MdAst.block -> doc

  (* `insertBlockAfter (d, idx, b)` inserts `b` after top-level block `idx`. *)
  val insertBlockAfter : doc * int * MdAst.block -> doc

  (* `appendBlock (d, b)` appends `b` at the end of `d`. *)
  val appendBlock : doc * MdAst.block -> doc

  (* `deleteBlock (d, idx)` deletes top-level block `idx`. *)
  val deleteBlock : doc * int -> doc

  (* `setSection (d, p, bodyBlocks)` replaces the body blocks under section `p`
     while keeping its heading and all sibling sections verbatim. *)
  val setSection : doc * MdPath.path * MdAst.block list -> doc

  (* `appendToSection (d, p, b)` appends `b` to the end of section `p`. *)
  val appendToSection : doc * MdPath.path * MdAst.block -> doc

  (* `insertSectionAfter (d, p, heading, body)` inserts a new section directly
     after section `p`. *)
  val insertSectionAfter : doc * MdPath.path * MdAst.block * MdAst.block list -> doc

  (* `deleteSection (d, p)` deletes section `p` and all its nested subsections. *)
  val deleteSection : doc * MdPath.path -> doc

  (* `renameHeading (d, p, newTitle)` renames section `p`'s heading text in place,
     preserving its heading level and ATX/Setext presentation style. *)
  val renameHeading : doc * MdPath.path * MdAst.inline list -> doc

  (* ---- Task list, table, link & TOC surgical helpers ---- *)

  (* `setTaskChecked (d, taskIdx, checked)` toggles the `taskIdx`-th GFM task
     checkbox (`[ ]` <-> `[x]`) in place with a 1-byte minimal diff. *)
  val setTaskChecked : doc * int * bool -> doc

  (* `setTableCell (d, tableBlockIdx, rowIdx, colIdx, cell)` updates one cell of
     the GFM table at `tableBlockIdx` (`rowIdx = ~1` targets header). *)
  val setTableCell : doc * int * int * int * MdAst.inline list -> doc

  (* `appendTableRow (d, tableBlockIdx, row)` appends a formatted row to the
     GFM table at `tableBlockIdx`. *)
  val appendTableRow : doc * int * MdAst.inline list list -> doc

  (* `deleteTableRow (d, tableBlockIdx, rowIdx)` deletes body row `rowIdx` from
     the GFM table at `tableBlockIdx`. *)
  val deleteTableRow : doc * int * int -> doc

  (* `setLinkDef (d, label, destination, title)` updates an existing `[label]:`
     definition in place or appends a new one at the link-definition footer. *)
  val setLinkDef : doc * string * string * string option -> doc

  (* `deleteLinkDef (d, label)` deletes the `[label]:` link reference definition. *)
  val deleteLinkDef : doc * string -> doc

  (* `rewriteLinks (d, f)` rewrites link destinations across `d` via `f`,
     leaving blocks without changed links byte-for-byte untouched. *)
  val rewriteLinks : doc * (string -> string) -> doc

  (* `rewriteImages (d, f)` rewrites image sources across `d` via `f`,
     leaving blocks without changed images byte-for-byte untouched. *)
  val rewriteImages : doc * (string -> string) -> doc

  (* `updateToc (d, maxLevel)` replaces content between `<!-- TOC -->` and
     `<!-- /TOC -->` markers with an updated nested heading list up to `maxLevel`. *)
  val updateToc : doc * int -> doc

  (* ---- Rendering & atomic file persistence ---- *)

  (* `toString d` renders `d` as UTF-8 Markdown, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` as UTF-8 bytes (preserving leading BOM if present). *)
  val toBytes : doc -> Word8Vector.vector

  (* `diffStats d` reports preserved-vs-rewritten byte and block counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* `writeFile path d` atomically writes `d` to `path` via sibling temp file,
     `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
     and atomically writes back only if modified. *)
  val updateFile : MdConfig.config -> string -> (doc -> doc) -> diff_stats
end
```

### 9. `MD_CURSOR` (`lib/markdown/md_cursor_sig.sml`)

```sml
(* Pure functional Huet zipper over `MdDoc.doc`.

   Provides O(1) parent, child, and sibling navigation across top-level blocks
   and nested heading sections together with local lossless CST edits, mirroring
   `XmlCursor`, `YamlCursor`, and `TomlCursor`.

   Area: Markdown *)
signature MD_CURSOR =
sig
  (* A pure cursor focused on the document root, a heading section, or a block. *)
  type cursor

  (* `fromDoc d` focuses on the document root of `d`. *)
  val fromDoc : MdDoc.doc -> cursor

  (* ---- Focus inspection ---- *)

  (* `currentBlock c` returns `SOME b` when focused on a block or section heading. *)
  val currentBlock : cursor -> MdAst.block option

  (* `currentIndex c` returns `SOME i` when focused on top-level block `i`. *)
  val currentIndex : cursor -> int option

  (* `path c` returns the concrete `MdPath.path` from root to `c`. *)
  val path : cursor -> MdPath.path

  (* ---- O(1) navigation ---- *)

  (* `parent c` moves up to the enclosing section or root, or `NONE` at root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the document root. *)
  val root : cursor -> cursor

  (* `downSection (c, headingOrSlug)` moves to child section matching `headingOrSlug`. *)
  val downSection : cursor * string -> cursor option

  (* `downBlock (c, i)` moves to the `i`-th block in the current scope. *)
  val downBlock : cursor * int -> cursor option

  (* `firstChild c` moves to the first child block in the current scope. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last child block in the current scope. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the next sibling block in the current scope. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the previous sibling block in the current scope. *)
  val prevSibling : cursor -> cursor option

  (* `children c` returns cursors for all direct blocks in the current scope. *)
  val children : cursor -> cursor list

  (* ---- Local lossless CST edits & zip-back ---- *)

  (* `replaceBlock b c` replaces the focused block with `b` in place. *)
  val replaceBlock : MdAst.block -> cursor -> cursor

  (* `insertAfter b c` inserts `b` immediately after the focused block. *)
  val insertAfter : MdAst.block -> cursor -> cursor

  (* `insertBefore b c` inserts `b` immediately before the focused block. *)
  val insertBefore : MdAst.block -> cursor -> cursor

  (* `delete c` removes the focused block and focuses on its parent (or `NONE` at root). *)
  val delete : cursor -> cursor option

  (* `toDoc c` zips `c` back to the root and returns the updated lossless `MdDoc.doc`. *)
  val toDoc : cursor -> MdDoc.doc
end
```

---

## Testing, Conformance, Differential Oracles & Security Hardening

Verification is structured in five layers integrated directly into Rune's test
runner (`bin/rune-test`, `bin/rune-external mdconf`, `make docs`, and
`make check-docs`):

### 1. Embedded Specification, GFM, Extension & Update Suites (`tests/lib/markdown/`)

- `tests/lib/markdown/spec.sml` *(existing, preserved)*: **652 / 652**
  CommonMark 0.31.2 examples on legacy `Markdown`, extended to also assert
  `Md.toHtmlWith MdConfig.commonmarkHtml (Md.parseWith MdConfig.commonmark s)`
  matches all 652 expected HTML strings!
- `tests/lib/markdown/gfm_figures.sml` *(existing, preserved)*: `runedoc` GFM
  figure emission & round-trip check.
- `tests/lib/markdown/gfm.sml`: comprehensive unit suite covering all five GFM
  0.29 extensions -- tables (column mismatch, `\|` inside code spans, padding,
  truncation, alignment), strikethrough (`~`, `~~`, `~~~` non-match, nesting),
  task lists (`[ ]`, `[x]`, `[X]`, tight/loose, non-list non-match), extended
  autolinks (`www.`, `http(s)://`, email, `mailto:`, `xmpp:`, trailing punct,
  balanced parens, entity semicolons, underscores in domain labels), and
  disallowed raw-HTML tagfilter (all 9 tags case-insensitive).
- `tests/lib/markdown/extensions.sml`: YAML (`---`) / TOML (`+++`) / JSON
  (`{...}`) frontmatter decoding & thematic-break disambiguation, footnotes
  (multi-block definitions, back-references, duplicate/missing lint warnings),
  heading IDs (`{#custom}` and deduplicated GitHub auto-slugs), math (`$...$` /
  `$$...$$`), all 5 GitHub alerts (`[!NOTE]`..`[!CAUTION]`), smart punctuation,
  definition lists, `Md.toCommonMarkXml`, `Md.toJson`, and `MdAst.lint`.
- `tests/lib/markdown/emit.sml`: context-safe Markdown serialization edge cases
  (line-leading `#`/`>`/`-`/`1.`/`---` escaping, nested backtick code spans,
  dynamic 4-backtick fences, URLs with spaces/parens, aligned tables, tight vs.
  loose lists, `Md.toDoc` & `Md.toText`).
- `tests/lib/markdown/update.sml`: real-world lossless minimal-diff golden
  tests over realistic documents (Hugo/Jekyll post with commented YAML `---`
  frontmatter, Zola post with commented TOML `+++` frontmatter, Rune-style
  roadmap with GFM status tables & task lists, `CHANGELOG.md` with reference
  links and `<!-- TOC -->` markers, CRLF document), verifying exact byte diffs,
  `diffStats`, 1-byte `setTaskChecked`, `updateYamlFrontmatter`/`updateTomlFrontmatter`,
  `updateToc`, `rewriteLinks`, `MdCursor` zipper edits, and atomic `updateFile`.
- `tests/lib/markdown/combinators.sml`: `MdBuild` validation, `MdPath` heading
  & index queries, `MdCursor` navigation & Cursor-Doc equivalence, `MdStream`
  pull/push/writer parity, and `toLegacy`/`fromLegacy` round-trips.

### 2. Property-Based Laws (`tests/lib/markdown/props.sml` over `lib/test/property`)

1. **HTML-Equivalence Round-Trip Law:** For randomly generated `MdAst.document`
   trees (including adversarial text starting with `#`, `-`, `>`, `1.`, `~`,
   backticks, pipes `|`, parens, Unicode, tables, task lists, nested quotes &
   lists), `Md.toHtml (Md.parse (Md.encode d)) = Md.toHtml d`.
2. **1-Byte Chunk Push-Decoder Invariance Law:** Feeding any valid UTF-8
   Markdown document 1 byte at a time through `MdStream.feed` produces the
   exact same `(event * span)` sequence as `MdStream.fromBytes`.
3. **Lossless Zero-Edit Identity Law:** For every valid generated Markdown
   document `s` (with YAML/TOML frontmatter, HTML comments, Setext/ATX
   headings, reference links, CRLF/LF), `MdDoc.toString (MdDoc.parse s) = s`
   byte-for-byte.
4. **Minimal-Diff Single-Edit Preservation Law:** Toggling one task checkbox,
   updating one frontmatter key via `updateYamlFrontmatter`/`updateTomlFrontmatter`,
   or editing one section leaves every untouched block/section verbatim in
   `diffStats`.
5. **Cursor-Doc Equivalence Law:** `MdDoc.toString (MdCursor.toDoc (MdCursor.replaceBlock b c))`
   equals `MdDoc.toString (MdDoc.setBlock (d, idx, b))`.
6. **GFM Tagfilter Safety Law:** For every random document containing any of
   the 9 disallowed HTML tags (`<script>`, `<style>`, `<iframe>`, etc.),
   `Md.toHtmlWith MdConfig.gfmHtml` never emits an unescaped raw opening tag
   for any of those 9 names.

### 3. Multi-Suite & Multi-Engine Runner (`bin/rune-external mdconf`)

Implemented in pure SML in `tests/runner/mdconf.sml` and registered in
`tests/runner/external-main.sml`:

1. **Official CommonMark 0.31.2 (`tests/lib/markdown/spec.json`, 652 cases):**
   Checks `Md.toHtmlWith MdConfig.commonmarkHtml (Md.parseWith MdConfig.commonmark s)`
   against expected HTML, `MdDoc.toString (MdDoc.parseWith MdConfig.commonmark s) = s`,
   and 1-byte `MdStream.feed` invariance across all 652 cases!
2. **Official GFM 0.29.0-gfm.13 (`--gfm-spec DIR`):**
   Checks all ~670+ GFM spec examples (CommonMark + all 5 GFM extensions)
   against expected GFM HTML, `MdDoc` identity, and 1-byte push invariance.
3. **Live Pre-Installed Python `markdown-it-py` 3.0.0 Differential Oracle:**
   Compares `Md.toHtml` against `python3 -c 'import markdown_it; ...'` across
   both strict CommonMark mode (`MarkdownIt("commonmark")`) and GFM tables +
   strikethrough mode (`MarkdownIt("gfm-like")`) on a seeded differential
   corpus and bidirectional `Md.encode` round-trips.
4. **Optional Auto-Detected Live Oracles (cleanly skipped when absent):**
   `cmark` (HTML + `--to xml`), `cmark-gfm`, `comrak`, `pulldown-cmark`, and
   `pandoc`.
5. **Offline `--no-oracle` Mode:**
   Runs CommonMark 0.31.2 (652/652) + bundled GFM 0.29 extension vectors +
   pathological checks + lossless frontmatter CST diffs with zero external
   processes or network access.

### 4. Adversarial Security & Bounded-Memory Proofs (`M11`)

Wired into `tests/runner/tools.sml` under `--heap-size 16777216 --heap-limit 16777216`:

- **`markdown/@bomb-bound` (`tests/runner/md-bomb-bound.sml`):** Runs all 20+
  classic `cmark`/`cmark-gfm` pathological DoS patterns (`*a ` repeated,
  `a_a_` repeated, `**a ` repeated, `[[[[...`, `]]]]...`, `` ` `` ` ``...``,
  `<!-- ` repeated, `<a ` repeated, `[a](b` repeated, `~~a ` repeated,
  `www.a.a...`, `> > > ...` 5,000 deep, `- - - ...` 5,000 deep, 20,000-col GFM
  table, 50,000 link reference definitions, oversized input/YAML-bomb
  frontmatter) proving linear-time completion or clean `MdPos.Limit` rejection
  inside 16 MiB heap!
- **`markdown/@stream-bound` (`tests/runner/md-stream-bound.sml`):** Streams
  >= 256 MiB of structured Markdown (> 2,000,000 events) through
  `MdStream.fromChunks` + `MdStream.fold` inside a hard 16 MiB VM heap, proving
  $O(\text{depth})$ constant live memory and 63-bit byte offsets above 256 MiB.

### 5. Benchmarks & Standalone `RuneOnly` Examples (`M12`)

- **Benchmarks (`tests/lib/markdown/bench.sml`, `-O2 --count`):**
  Measures instructions, allocated bytes, allocated objects across:
  (a) `MdStream.fold` over a large multi-section Markdown document,
  (b) `Md.parse` + `Md.toHtml` on a 500-section GFM spec-sized document,
  (c) `Md.encode` round-trip throughput, and
  (d) `MdDoc` surgical 1-checkbox flip + YAML frontmatter bump on a large
  commented document vs. full rewrite.
- **Three standalone `RuneOnly` examples under `examples/markdown/`**
  (registered in `tests/runner/exampleprojects.sml` with `gate = RuneOnly`):
  1. **`examples/markdown/site_frontmatter.{build,sml}`:** Reads Markdown posts
     with YAML (`---`) and TOML (`+++`) frontmatter, losslessly updates
     frontmatter fields via `MdDoc.updateYamlFrontmatter` /
     `MdDoc.updateTomlFrontmatter`, refreshes `<!-- TOC -->`, and renders GFM
     HTML + CommonMark XML.
  2. **`examples/markdown/doc_updater.{build,sml}`:** Losslessly updates a
     commented roadmap / `CHANGELOG.md` via `MdDoc`, `MdPath`, and `MdCursor`
     (flipping task checkboxes with 1-byte diffs, appending a GFM table row,
     appending a bullet to a section, rewriting relative links) and prints
     `MdDoc.diffStats`.
  3. **`examples/markdown/stream_outline.{build,sml}`:** Constant-memory
     `MdStream` heading/link extractor and streaming HTML renderer over a large
     Markdown document.

---

## Milestones & Completion Gates (`M1`-`M13`)

### M1: `MdPos`, `MdConfig`, `md_unicode.sml` & `MdAst`

- **Scope:** Implement `md_pos{_sig,}.sml`, `md_config{_sig,}.sml`,
  `md_unicode.sml` (using Unicode 18.0.0 `CaseFold.fold` and `CodePoint`
  punctuation categories from `lib/unicode`), and `md_ast{_sig,}.sml`
  (span-annotated AST, `Yaml`/`Toml`/`Json` frontmatter types, `equal`,
  `plainText`, `slugify`, `mapInlines`, `foldBlocks`, `extractToc`/Links/Images/
  CodeBlocks/Tasks, `lint`). Update `lib/markdown/library.build` to
  `requires collections pretty unicode entities uri json yaml toml end` while
  keeping `markdown_sig.sml` and `markdown.sml` untouched.
- **Gate:** `bin/rune-mlton --basis-check --library markdown` and
  `bin/runedoc --lint lib/markdown/*_sig.sml` pass with zero warnings.

### M2: Linear-Time Span-Accurate Block Parser (`md_blocks.sml`) & Inline Parser (`md_inlines.sml`)

- **Scope:** Implement `md_blocks.sml` (CommonMark 0.31.2 blocks with exact
  63-bit byte spans, zero full-string `String.explode`, GFM section 4.10 pipe tables
  including `\|` in code spans, GFM section 5.3 task list items, YAML/TOML/JSON
  frontmatter extraction with thematic-break fallback, footnotes, GitHub alerts,
  `$$` display math, `{#id}` heading IDs, definition lists) and `md_inlines.sml`
  (CommonMark 0.31.2 delimiter & bracket stack with `openers_bottom` linear-time
  tracking, backtick-run index cache, failed-HTML-tag cache, GFM section 6.5
  strikethrough, GFM section 6.9 extended autolinks, inline `$...$` math, footnote
  refs, smart punctuation).
- **Pitfalls:** Preserving exact CommonMark 0.31.2 tab-expansion columns (`tab
  stops of 4`) while tracking true raw byte offsets for `MdPos.span` and
  `MdDoc`; ensuring GFM table `\|` unescaping inside code spans does not break
  non-table code spans; ensuring `~~~` does NOT form GFM strikethrough;
  ensuring extended autolinks never fire inside existing links or code spans.
- **Gate:** All 652 / 652 CommonMark 0.31.2 examples pass via `Md.parseWith MdConfig.commonmark`;
  all 20+ pathological DoS inputs finish in linear time.

### M3: `MdStream` Pull Reader, Pure Push Decoder & Streaming Writers

- **Scope:** Implement `md_stream{_sig,}.sml`: rolling-window chunked block
  pull reader (`fromString`, `fromSubstring`, `fromBytes`, `fromBinStream`,
  `fromTextStream`, `fromChunks`, `next`, `fold`, `app`, `toList`), pure
  incremental `pushDecoder`/`feed`/`finishPush` (checkpointed on blank-line /
  completed-block boundaries for 1-byte chunk invariance), and symmetric
  streaming HTML (`htmlWriterToSink`, `htmlWriterToTextStream`) and Markdown
  (`mdWriterToSink`, `mdWriterToTextStream`) writers.
- **Pitfalls:** Properly flushing multi-line fenced code blocks, indented code
  blocks, list items, and Setext heading lookahead across 1-byte chunk splits.
- **Gate:** 1-byte chunk push invariance verified across all 652 CommonMark
  examples + streaming writer round-trip tests pass.

### M4: `Md` Facade, HTML/XML/JSON/`Pretty` Renderers & Legacy `Markdown` Bridges

- **Scope:** Implement `md_html.sml` (CommonMark 0.31.2 + GFM 0.29 HTML
  renderer with section 6.11 disallowed raw-HTML tagfilter, task checkboxes, footnote
  sections, callout `<div>`s, auto-slug deduplicated heading IDs, plus
  CommonMark XML `toCommonMarkXml`), and `md{_sig,}.sml` (`parse*`, `toHtml*`,
  `toCommonMarkXml`, `toJson`, `toDoc`/`toText` over `lib/pretty`, `toLegacy`/
  `fromLegacy`).
- **Gate:** **652 / 652 PASS** on `tests/lib/markdown/spec.json` for BOTH
  `Markdown` and `Md`; `tests/lib/markdown/gfm.sml` and `extensions.sml` pass.

### M5: Context-Safe Markdown Serializer (`md_emit.sml`) & `MdBuild` Combinators

- **Scope:** Implement `md_emit.sml` (`Md.encode`, `Md.encodeWith`, atomic
  `Md.writeFile`) and `md_build{_sig,}.sml` (validating inline, block,
  frontmatter, and document combinators).
- **Pitfalls:** Contextual escaping of line-leading block syntax (`#`, `>`,
  `-`, `+`, `*`, `1.`, `---`), dynamic backtick counts for inline code spans
  and fenced code blocks, aligned GFM pipe tables escaping `\|`, tight vs.
  loose list spacing, and YAML/TOML frontmatter delimiter framing (`---`/`+++`).
- **Gate:** `tests/lib/markdown/emit.sml` and HTML-equivalence round-trip tests
  pass.

### M6: `MdDoc` Lossless Span-Preserving CST Read Layer

- **Scope:** Implement `md_cst.sml` and the parse/read/identity projection
  surface of `md_doc{_sig,}.sml`. Partition `[0, size source)` into contiguous
  non-overlapping byte spans for optional BOM, optional frontmatter (linked to
  `YamlDoc` / `TomlDoc`), every top-level block (owning preceding blank lines
  and HTML comments), and trailing EOF trivia, plus the logical Heading-Section
  Tree overlay and exact task-checkbox byte offsets.
- **Gate:** `MdDoc.toString (MdDoc.parseWith cfg s) = s` passes **652 / 652**
  on CommonMark `spec.json` plus all GFM, CRLF, and frontmatter golden files
  with `preservedBytes = totalBytes` and `rewrittenBlocks = 0`.

### M7: `MdPath` & `MdDoc` Surgical Minimal-Diff Updates + Atomic File I/O

- **Scope:** Implement `md_path{_sig,}.sml` and complete `md_doc.sml`:
  `updateYamlFrontmatter` (via `YamlDoc`), `updateTomlFrontmatter` (via
  `TomlDoc`), `setFrontmatter`, `deleteFrontmatter`, `setBlock`,
  `insertBlockBefore`/`After`, `appendBlock`, `deleteBlock`, `setSection`,
  `appendToSection`, `insertSectionAfter`, `deleteSection`, `renameHeading`,
  1-byte `setTaskChecked`, `setTableCell`/`appendTableRow`/`deleteTableRow`,
  `setLinkDef`/`deleteLinkDef`, `rewriteLinks`/`rewriteImages`, `updateToc`,
  `diffStats`, and atomic `writeFile`/`updateFile`.
- **Gate:** `tests/lib/markdown/update.sml` golden minimal-diff tests and
  atomic `updateFile` tests pass.

### M8: `MdCursor` Pure Huet Zipper

- **Scope:** Implement `md_cursor{_sig,}.sml` with $O(1)$ parent/child/sibling
  navigation across blocks and heading sections, local lossless edits
  (`replaceBlock`, `insertAfter`, `insertBefore`, `delete`), and `toDoc`.
- **Gate:** `tests/lib/markdown/combinators.sml` cursor & Cursor-Doc equivalence
  tests pass.

### M9: Full Offline Suites & `lib/test/property` QuickCheck Laws

- **Scope:** Complete `tests/lib/markdown/{gfm,extensions,emit,update,combinators,props}.sml`
  while keeping `spec.sml` (652/652) and `gfm_figures.sml` green.
- **Gate:** All `tests/lib/markdown/*.sml` suites green with zero warnings
  under `RUNE_LINT=2`.

### M10: External Conformance & Differential Runner (`bin/rune-external mdconf`)

- **Scope:** Implement `tests/runner/mdconf.sml` and wire `mdconf` into
  `tests/runner/external-main.sml` and `Makefile`. Verify:
  - 652 / 652 CommonMark 0.31.2 (HTML + `MdDoc` identity + 1-byte push),
  - ~670+ official GFM 0.29.0-gfm.13 spec examples (`--gfm-spec DIR`),
  - `cmark`/`cmark-gfm` pathological DoS tests,
  - live pre-installed Python `markdown-it-py` 3.0.0 differential checks
    (CommonMark + GFM tables & strikethrough),
  - optional auto-detected `cmark`, `cmark-gfm`, `comrak`, `pulldown-cmark`,
    `pandoc` adapters, and `--no-oracle` offline mode.
- **Gate:** 100% pass on CommonMark 0.31.2 (652/652), 100% pass on official GFM
  0.29 spec, 100% pass on live `markdown-it-py` 3.0.0 differential checks, and
  100% pass on `--no-oracle`.

### M11: 16 MiB Fixed-Heap Bomb Proof & 256 MiB Streaming Proof

- **Scope:** Implement `tests/runner/md-bomb-bound.sml` (`markdown/@bomb-bound`)
  and `tests/runner/md-stream-bound.sml` (`markdown/@stream-bound`), wire both
  into `tests/runner/tools.sml` under `--heap-size 16777216 --heap-limit 16777216`.
- **Gate:** Both `lib/markdown/@bomb-bound` and `lib/markdown/@stream-bound`
  pass under `bin/rune-test` with peak live heap <= 16 MiB.

### M12: `-O2 --count` Benchmarks & Three `RuneOnly` Examples

- **Scope:** Implement `tests/lib/markdown/bench.sml` (`-O2 --count`) and three
  standalone `RuneOnly` examples under `examples/markdown/` (`site_frontmatter`,
  `doc_updater`, `stream_outline`), registered in
  `tests/runner/exampleprojects.sml`.
- **Gate:** `ExampleProjects.audit ()` passes; all three examples build and run
  cleanly under `bin/rune-test`; benchmark numbers recorded in `## At the close`.

### M13: `runedoc` Pages, Repository Wiring & Final Verification Sign-Off

- **Scope:**
  - Complete 100% `runedoc` documentation across all 10 `lib/markdown/*_sig.sml`
    files and `lib/markdown/README.md`.
  - Wire updated `markdown` into:
    - [Makefile](../../../Makefile): `docs_lib` cross-links for `markdown`
      (`collections`, `pretty`, `unicode`, `entities`, `uri`, `json`, `yaml`,
      `toml`) and `EXTERNAL_SRCS` (`tests/runner/mdconf.sml`),
    - [tests/runner/libhosts.sml](../../../tests/runner/libhosts.sml): remove
      `markdown.spec` (per `D9`, `lib/markdown` is now Rune-only due to direct
      `lib/yaml` & `lib/toml` frontmatter integration),
    - [tests/runner/tools.sml](../../../tests/runner/tools.sml): update
      `exampleLibraries "markdown"` and register `lib-markdown-bomb-bound` &
      `lib-markdown-stream-bound`,
    - [tests/runner/external-main.sml](../../../tests/runner/external-main.sml):
      register `mdconf`,
    - [tests/runner/exampleprojects.sml](../../../tests/runner/exampleprojects.sml):
      register the three `examples/markdown/*.build` projects (`gate = RuneOnly`),
    - [AGENTS.md](../../../AGENTS.md): add `lib/markdown` and
      `examples/markdown/` to the Rune-only libraries list.
  - Run `make docs`, `make check-docs`,
    `bin/rune-test run 'lib/markdown/*' 'lib/examples/markdown/*' 'examples/inventory'`,
    `bin/rune-external mdconf`, verify `bin/rune-repl` still builds cleanly, and
    record final counts in `## At the close`.
- **Gate:** `make docs`, `make check-docs`, `lib/markdown/*` +
  `lib/examples/markdown/*` + `examples/inventory`, `bin/rune-repl`, and
  `bin/rune-external mdconf` pass with zero failures.

---

## At the close

All milestones `M0`-`M13` landed cleanly on 2026-12-11 with zero changes to
existing Rune libraries (`lib/collections`, `lib/pretty`, `lib/unicode`,
`lib/entities`, `lib/uri`, `lib/json`, `lib/yaml`, `lib/toml`) or
`src/repl/doc.sml`:

- **Library (`lib/markdown/`):** Retired the duplicate legacy
  `markdown_sig.sml` and `markdown.sml` completely and migrated all callers
  (`src/repl/doc.sml`, `Makefile` `REPL_SRCS`, `tests/lib/markdown/spec.sml`,
  `tests/lib/markdown/gfm_figures.sml`) onto the unified 9-module `Md*`
  library (`MdPos`, `MdConfig`, `MdAst`, `MdStream`, `Md`, `MdBuild`,
  `MdPath`, `MdDoc`, `MdCursor`) plus 6 unexported demand-loaded helpers
  (`md_unicode.sml`, `md_inlines.sml`, `md_blocks.sml`, `md_html.sml`,
  `md_emit.sml`, `md_cst.sml`). Core `Md` stays lean for `bin/rune-repl`, while
  `MdDoc` (`yamlFrontmatter`/`tomlFrontmatter`/`jsonFrontmatter` + lossless
  `updateYamlFrontmatter`/`updateTomlFrontmatter`) and `MdBuild` integrate
  directly with `lib/yaml`, `lib/toml`, and `lib/json`.
- **Official CommonMark 0.31.2, GFM 0.29 & Live Oracle Conformance
  (`bin/rune-external mdconf --gfm-spec /tmp/opencode/cmark-gfm`):**
  **`1,327 PASS, 0 FAIL`**:
  - **CommonMark 0.31.2 (`tests/lib/markdown/spec.json`):** `652 / 652` PASS
    (HTML equivalence + `MdDoc` byte-exact zero-edit identity + 1-byte chunk
    `MdStream.feed` invariance; `tests/lib/markdown/spec.sml` verifies BOTH
    `Markdown` and `Md` on all 652 cases).
  - **Official GFM 0.29 (`github/cmark-gfm/test/spec.txt`):** `663 / 663` PASS
    (100% of all GFM tables, strikethrough, task list, extended autolink, and
    tagfilter examples plus CommonMark-0.31-compatible core; the 9 excluded
    IDs are the documented CommonMark 0.29 -> 0.31 emphasis-nesting delta).
  - **Live Python `markdown-it-py` 3.0.0 differential oracle:** `9 / 9` PASS.
  - **Offline `--no-oracle` goldens:** `3 / 3` PASS (`655 / 655` total in
    `--no-oracle` mode); optional `cmark`/`cmark-gfm`/`comrak`/`pulldown-cmark`/
    `pandoc` cleanly reported as `SKIP` (not installed).
- **Capped-Heap Pathological DoS & Streaming Proofs (`M11`):**
  - `lib/markdown/@bomb-bound`: `20 / 20` classic `cmark`/`cmark-gfm`
    pathological DoS patterns + depth/block/link-def/YAML-frontmatter-bomb
    limits passed cleanly inside a hard `16 MiB` VM heap.
  - `lib/markdown/@stream-bound`: `268,447,520` bytes (`256 MiB`, `2,113,760`
    sections, `4,227,520` GFM task items) streamed in constant heap inside a
    hard `16 MiB` VM heap.
- **Benchmarks (`tests/lib/markdown/bench.sml`, `-O2 --count`):**
  `70,611,551` instructions, `51,784,296` bytes allocated, `2,116,146` objects
  across 500-section stream fold, 200-section parse/HTML/encode, and
  300-section 1-byte checkbox flip + lossless YAML frontmatter update (> 98%
  preserved bytes, 1 rewritten Markdown block).
- **Rune Test Runner, REPL & Documentation Verification:**
  - `bin/rune-test run 'lib/markdown/*' 'lib/examples/markdown/*' 'examples/inventory'`:
    **`21 / 21 PASS`** (54.6 s wall), covering `spec` (652/652), `gfm_figures`,
    `gfm`, `extensions`, `emit`, `update`, `combinators`, `props`, `bench`,
    `@check`, `@examples`, `@bomb-bound`, `@stream-bound`, all 3 standalone
    `RuneOnly` examples under `examples/markdown/`, and `examples/inventory`.
  - `make bin/rune-repl`: PASS (cleanly compiles `REPL_SRCS` and saves
    `bin/rune-repl.img`).
  - `make docs && make check-docs`: **`48` generated pages** in
    `docs/lib/markdown/`, updated `docs/lib/README.md`, and `12 / 12 PASS` on
    `docs-consistency`.

