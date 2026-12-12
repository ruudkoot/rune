# Roadmap: Multi-Dialect INI Streaming, Representation, Creation, Interpolation & Lossless Updating (`lib/ini`)

Rune has comprehensive, pure-SML data-format, text, encoding, and serialization
libraries covering JSON ([lib/json](../../../lib/json/README.md)), YAML
1.2.2/1.1 ([lib/yaml](../../../lib/yaml/README.md)), TOML 1.1.0/1.0.0
([lib/toml](../../../lib/toml/README.md)), ASN.1 X.680-X.697
([lib/asn1](../../../lib/asn1/README.md)), XML 1.0/1.1 and its W3C ecosystem
([lib/xml](../../../lib/xml/README.md) through
[lib/xproc](../../../lib/xproc/README.md)), Markdown
([lib/markdown](../../../lib/markdown/README.md)), Unicode 18.0.0
([lib/unicode](../../../lib/unicode/README.md)), character encodings
([lib/encoding](../../../lib/encoding/README.md)), portable collections
([lib/collections](../../../lib/collections/README.md)), and Wadler-Lindig
pretty printing ([lib/pretty](../../../lib/pretty/README.md)). Rune currently
has no INI configuration file library.

Building cleanly on those sealed foundations -- with zero changes to
`lib/collections`, `lib/unicode`, `lib/encoding`, `lib/pretty`, `lib/json`,
`lib/compiler`, `rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`,
`runeffi.plan`, or [libhosts.sml](../../../tests/runner/libhosts.sml) -- this
roadmap specifies **`lib/ini` (`Area: Data formats`)**, a from-scratch, pure
7-bit ASCII Standard ML '97, zero-`_prim`, **Rune-only** INI configuration
library covering reading, streaming, interpolation, creating, querying, and
**lossless minimal-diff updating** of real-world INI files:

- **Clean Portable INI Default + Seven Battle-Tested Real-World Dialects (`M1`-`M4`):**
  Unlike JSON, TOML, or YAML, INI has no single universal RFC -- real systems
  rely on distinct, well-documented dialects whose lexical and semantic details
  diverge sharply. `lib/ini` models every behavioral axis orthogonally inside
  an abstract `IniConfig.config` and ships nine curated presets out of the box:
  1. **`IniConfig.default` (`standard`):** clean portable UTF-8 INI (`#` and
     `;` full-line comments, `=` delimiter, root entries permitted, repeated
     sections merged, multi-valued keys preserved in order with last-wins
     single lookup, strict UTF-8 with optional BOM);
  2. **`IniConfig.strict`:** rejects duplicate sections, duplicate keys, bare
     valueless keys, and unquoted control characters;
  3. **`IniConfig.python` (Python 3 stdlib `configparser`):** `=` and `:`
     delimiters, `#` and `;` full-line comments, opt-in inline comments,
     RFC-822 indented multi-line continuations (with configurable
     `empty_lines_in_values`), `[DEFAULT]` section inheritance, case-sensitive
     sections with ASCII case-insensitive keys, opt-in `allow_no_value`, strict
     duplicate rejection, and **cycle-safe, depth- and byte-bounded
     `BasicInterpolation` (`%(key)s`) and `ExtendedInterpolation`
     (`${section:key}`)** (`IniInterp`);
  4. **`IniConfig.git` (Git `git-config(1)`):** `[section]` and
     `[section "subsection"]` (plus deprecated `[section.subsection]`),
     ASCII case-insensitive section and key names with **case-sensitive**
     subsection names (including `\"` and `\\` escapes inside subsections),
     quote-aware `#` and `;` full-line and inline comments, trailing `\` line
     continuations, partial/mixed double quoting (`a"b c"d`), Git escapes
     (`\\`, `\"`, `\n`, `\t`, `\b`), bare valueless keys meaning boolean
     `true`, merged sections, ordered multi-values (`--get-all`), Git boolean
     coercion, and `k`/`m`/`g` integer unit suffixes;
  5. **`IniConfig.freedesktop` (Freedesktop.org Desktop Entry Specification &
     GLib `GKeyFile`):** strict UTF-8, `#`-only comments (`;` is the list
     separator, never a comment!), strict ASCII printable `[Group Name]`
     headers with no root entries and no duplicate groups, localized keys
     `Key[lang_COUNTRY.ENCODING@MODIFIER]` with exact Desktop Entry section 5
     fallback matching, exact `\s`/`\n`/`\t`/`\r`/`\\` value escaping, and
     `;`-delimited list decoding with `\;` escape;
  6. **`IniConfig.systemd` (`systemd.syntax(7)` unit files):** `#` and `;`
     full-line-only comments (no inline comments), trailing `\` continuations
     permitting interleaved comment lines inside a continuation, ordered
     multi-valued directives (`ExecStart=`, `Environment=`, `Wants=`), and
     systemd's empty-assignment list-reset rule (`Key=` clears prior values);
  7. **`IniConfig.php` (PHP `parse_ini_string` / `php.ini`):** `;` full-line
     and quote-aware inline comments, multi-line double-quoted values, PHP
     array key syntax (`ext[] = foo` and `map[k] = v`), and both raw-string
     and typed scalar coercion (`true`/`on`/`yes`, `false`/`off`/`no`/`none`,
     `null`, numbers);
  8. **`IniConfig.windows` (Win32 `GetPrivateProfileString` / legacy `.ini`):**
     `;` full-line comments, ASCII case-insensitive sections and keys, outer
     matching `"`/`'` quote stripping, automatic BOM and legacy encoding
     support (**UTF-16LE/BE, UTF-8, ISO-8859-1, Windows-1252** via
     `lib/encoding`), and CRLF default emission;
  9. **`IniConfig.editorconfig` (EditorConfig `.editorconfig`):** `#` and `;`
     full-line-only comments, UTF-8 BOM support, glob `[pattern]` section
     headers closed at the **last** `]` on the line (preserving character
     classes like `[[a-z]*.sml]`), root preamble (`root = true`), and
     ASCII case-insensitive keys.
- **Four Composable Layers -- Streaming, Typed Model + Interpolation, Builders & Lossless CST (`M3`-`M8`):**
  1. **Streaming (`IniStream`):** constant-memory $O(\text{line})$ pull reader
     (`fromString`, `fromSubstring`, `fromBytes`, `fromBinStream`,
     `fromTextStream`, `fromChunks`, `next`, `fold`, `app`, `toList`), pure
     1-byte-chunk-invariant incremental push decoder (`pushDecoder`, `feed`,
     `finishPush`) over `lib/encoding` + `lib/unicode`, optional `Comment` and
     `BlankLine` events, and symmetric streaming writer (`writerToSink`,
     `writerToTextStream`, `writerToBinStream`, `writeEvent`).
  2. **Typed Data Model, Interpolation & Creation (`IniInterp`, `Ini`, `IniBuild`):**
     ordered section & multi-valued entry ADT (`Ini.document`), cycle-safe
     interpolation (`IniInterp`), dialect-aware lookups (`get`, `getAll`,
     `getOr`, `getBool`, `getInt`, `getIntInf`, `getReal`, `getGitInt`,
     `getList`, `getLocalized`), deterministic `Ini.equal`/`Ini.compare`,
     `merge`/`diff`, human-readable & dialect-aware emitters, `lib/pretty`
     syntax-annotated layout (`Ini.toDoc` / `Ini.pretty`), bidirectional
     `lib/json` bridge (`toJson`/`fromJson`), atomic POSIX `writeFile`, and
     validating SML '97 creation combinators (`IniBuild`).
  3. **Lossless Dual Physical/Logical CST Editor (`IniPath`, `IniDoc`, `IniCursor`):**
     byte-span-preserving Concrete Syntax Tree (`IniDoc`) inspired by Python's
     `ConfigUpdater`, Git's surgical config writer, and Rune's `TomlDoc` /
     `JsonDoc`, retaining every original byte of BOM, character encoding,
     CRLF/LF endings, comments (file banner, section header, inline, footer,
     and disabled/commented-out `# key = val` / `; key = val` lines), blank
     lines, indentation, delimiter (`=` vs `:`), alignment spacing
     (`key   = val`), quoting style, multi-line continuation layout, section
     order, and physically split sections. Zero-edit round-trips are verbatim
     (`IniDoc.toString (IniDoc.parse s) = s` and
     `IniDoc.toBytes (IniDoc.parseBytes cfg b) = b`), so editing one setting in
     a 1,000-line `php.ini`, `.gitconfig`, `setup.cfg`, `.desktop`, `.service`,
     or legacy UTF-16LE `.ini` file yields a **minimal 1-line diff**. Includes
     in-place `commentOutKey` / `uncommentKey` toggling, `diffStats`, atomic
     `writeFile`/`updateFile`, `IniPath` (native + RFC 6901 JSON Pointer), and
     a pure Huet zipper (`IniCursor`, mirroring `XmlCursor`, `YamlCursor`,
     `TomlCursor`, `JsonCursor`, `MarkdownCursor`, and `Asn1Cursor`).
- **Four-Layer Conformance, Multi-Engine Differential & Security Verification Bar (`M9`-`M13`):**
  1. **Well-Known External INI Test Suites & Five Pre-Installed Live Host
     Oracles (`bin/rune-external iniconf`):**
     - **Ben Hoyt's `benhoyt/inih`** official test corpus (`tests/*.ini` +
       expected baselines),
     - **Python CPython `test_configparser.py`** conformance vectors,
     - **Git `git/git` `t1300-config.sh`** syntax & lossless edit vectors,
     - **GLib / Freedesktop Desktop Entry `keyfile`** test vectors,
     - **`go-ini/ini` (`testdata/*.ini`)**, **`ndevilla/iniparser`**,
       **`editorconfig/editorconfig-core-test`** parser fixtures,
       **`systemd` `test-conf-parser.c`**, and **`pyscaffold/configupdater`**
       lossless-update fixtures,
     - **Five pre-installed live host oracles** (zero extra installs required!):
       **Python 3.12.3 stdlib `configparser`**, **Git 2.43.0 `git config`**,
       **GLib 2.80.0 `GKeyFile`** (via Python `gi 3.48.2`), **PHP 8.3.6
       `parse_ini_string`**, and **Python `iniconfig`** (pytest), plus optional
       auto-detected `systemd-analyze`/`desktop-file-validate`/`crudini`/
       `configupdater` and deterministic `--no-oracle` offline mode.
  2. **Embedded Offline Suites & QuickCheck Property Laws (`tests/lib/ini/`):**
     `dialects_suite.sml`, `interp_suite.sml`, `update_suite.sml`,
     `combinators.sml`, and `props.sml` (`lib/test/property` QuickCheck laws
     across parse/emit round-trips, 1-byte chunk push invariance, zero-edit CST
     identity, minimal-diff preservation, cursor equivalence, and cycle-safe
     interpolation).
  3. **16 MiB Fixed-Heap Bomb Proof & 256 MiB Streaming Proof:**
     `ini/@bomb-bound` (exponential `Basic`/`Extended` interpolation bombs,
     cyclic interpolation chains, giant line / section / key floods, malformed
     UTF-8/UTF-16 byte attacks, pathological continuations) and
     `ini/@stream-bound` (>= 256 MiB multi-section INI stream scanned inside a
     hard 16 MiB VM heap).
  4. **Benchmarks, Three Standalone `RuneOnly` Examples & Complete `runedoc` Docs:**
     `-O2 --count` benchmarks (`tests/lib/ini/bench.sml`), three standalone
     examples under `examples/ini/` (`inspect_and_convert`,
     `gitconfig_and_desktop_updater`, `stream_filter`), and full `docs/lib/ini/`
     reference pages.
- **Explicit Non-Goals (with Clean Future-Roadmap Handoffs):**
  Domain-specific semantic evaluators -- Git `[include]` / `[includeIf]`
  filesystem traversal and repository discovery, EditorConfig full glob
  file-tree resolution, systemd unit dependency-graph scheduling and `%`
  specifier runtime expansion, PHP runtime `zend_ini` directive evaluation,
  Java `.properties` Unicode-escape-only format, and Windows Registry `.reg`
  files -- are outside scope. `lib/ini` provides the pure, reusable multi-dialect
  INI parser, interpolator, serializer, and lossless CST editor so any
  domain-specific tool layers cleanly on top. Compilation on non-Rune SML '97
  host compilers (`MLton`, `SML/NJ`, `Poly/ML`, `MLKit`) is outside scope
  (`D9`).

Written on 2026-12-12 on top of `aa7bb4c222` (after XML Part 1 & 2, Calendar,
SQLite, RealInf, Scheme, YAML, TOML, Markdown, upgraded JSON, and ASN.1). All
three scope decisions (target path `docs/plans/lib/ini.md`, full multi-dialect
INI + interpolation + lossless CST, and Rune-only target policy) were confirmed
by the owner on 2026-12-12.

What it rests on:

- **The codebase.** Inspection of
  [lib/collections/library.build](../../../lib/collections/library.build),
  [lib/unicode/utf8_sig.sml](../../../lib/unicode/utf8_sig.sml),
  [lib/unicode/ascii_sig.sml](../../../lib/unicode/ascii_sig.sml),
  [lib/unicode/case_fold_sig.sml](../../../lib/unicode/case_fold_sig.sml),
  [lib/encoding/encoding_sig.sml](../../../lib/encoding/encoding_sig.sml),
  [lib/pretty/pretty_sig.sml](../../../lib/pretty/pretty_sig.sml),
  [lib/json/json_sig.sml](../../../lib/json/json_sig.sml),
  [docs/plans/lib/toml.md](toml.md), [docs/plans/lib/yaml.md](yaml.md),
  [docs/plans/lib/json.md](json.md), [docs/plans/lib/asn1.md](asn1.md),
  [docs/lib/README.md](../../lib/README.md),
  [tests/runner/tools.sml](../../../tests/runner/tools.sml),
  [tests/runner/external-main.sml](../../../tests/runner/external-main.sml),
  [tests/runner/exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [tests/runner/libhosts.sml](../../../tests/runner/libhosts.sml),
  [Makefile](../../../Makefile), [docs/doc-comments.md](../../doc-comments.md),
  and [AGENTS.md](../../../AGENTS.md).
- **The specifications & reference documentation.** Python 3.12 `configparser`
  specification (`docs.python.org/3/library/configparser.html`), Git
  `git-config(1)` syntax specification, Freedesktop.org Desktop Entry
  Specification (1.5) & GLib `GKeyFile` Reference Manual, `systemd.syntax(7)` &
  `systemd.unit(5)`, PHP `parse_ini_file` / `parse_ini_string` scanner rules,
  Microsoft Win32 `GetPrivateProfileString` / `WritePrivateProfileString`
  profile rules, EditorConfig File Format Specification (0.16+), RFC 6901
  (JSON Pointer), and RFC 8259 (JSON).
- **The literature, conformance suites & reference implementations.** Ben
  Hoyt's `benhoyt/inih` (`tests/`), CPython `Lib/test/test_configparser.py`,
  Git `t/t1300-config.sh`, GLib `glib/tests/keyfile.c`, `go-ini/ini`
  (`testdata/`), Nicolas Devillard's `iniparser`, Florian Wilhelm's Python
  `ConfigUpdater` (`pyscaffold/configupdater`), `editorconfig/editorconfig-core-test`,
  `systemd/src/test/test-conf-parser.c`, PHP `ext/standard/tests/file/parse_ini_*`,
  Rust `rust-ini` / `configparser`, pytest `iniconfig`, and Huet's Zipper
  (JFP 1997).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([ini.md](ini.md): Rune library & 5 live host oracle audit, 10 INI design traps, 9-preset dialect matrix, `D1`-`D12`, 9 complete SML '97 public signatures, dual physical/logical CST design, conformance & bomb-bound specs, `M0`-`M13` DAG) | `aa7bb4c222` | done 2026-12-12 |
| M1 | `lib/ini` scaffold (`library.build`, `README.md`), `IniPos` (`ini_pos{_sig,}.sml`), and `IniConfig` (`ini_config{_sig,}.sml`: all 9 dialect presets, orthogonal `with*` modifiers, `emit_config`, and resource `limits`) | M0 | done 2026-12-12 |
| M2 | Encoding/BOM & line-ending input adapter (`ini_input.sml` over `lib/encoding` & `lib/unicode`) + dialect-aware lexical scanner (`ini_lexer.sml`: sections, Git subsections, EditorConfig last-`]` globs, delimiters, comments, quoting/escapes, continuations, byte spans) | M1 | done 2026-12-12 |
| M3 | `IniStream` (`ini_parser.sml`, `ini_stream{_sig,}.sml`): $O(\text{line})$ pull reader (`fromString`/`fromSubstring`/`fromBytes`/`fromBinStream`/`fromTextStream`/`fromChunks`/`next`/`fold`/`app`/`toList`), pure 1-byte-chunk-invariant `pushDecoder`/`feed`/`finishPush`, optional `Comment`/`BlankLine` events, and symmetric streaming writer | M2 | done 2026-12-12 |
| M4 | `IniInterp` (`ini_interp{_sig,}.sml`: cycle-safe, depth/byte-bounded `BasicInterpolation` & `ExtendedInterpolation` + custom/env hooks) & `Ini` (`ini_sig.sml`, `ini.sml`: ordered section/multi-value ADT, dialect-aware lookups incl. Freedesktop section 5 locale fallback & systemd empty-reset, typed getters, `equal`/`compare`, `merge`/`diff`, `lib/json` bridge) | M3 | done 2026-12-12 |
| M5 | Dialect-aware emitter (`ini_emitter.sml`), `Ini.toString`/`toStringWith`/`toBytes`, atomic `Ini.writeFile`, `Ini.toDoc`/`pretty`/`prettyWith` over `lib/pretty` with semantic roles, and validating `IniBuild` (`ini_build{_sig,}.sml`) combinators | M4 | done 2026-12-12 |
| M6 | `IniDoc` lossless CST read layer (`ini_cst.sml`): dual physical-item sequence + logical section/key index capturing exact spans for BOM, encoding, CRLF/LF, comments (banner, section, inline, footer, disabled entries), alignment, delimiters, quoting, continuations, and split sections; exact zero-edit identities `toString (parse s) = s` & `toBytes (parseBytes cfg b) = b` | M3, M4 | done 2026-12-12 |
| M7 | `IniPath` (`ini_path{_sig,}.sml`: native section/subsection/key/index + RFC 6901 JSON Pointer) & `IniDoc` (`ini_doc{_sig,}.sml`) surgical minimal-diff updates (`set`, `setRaw`, `setAll`, `addEntry`, `modify`, `delete`, `deleteAll`, `insertBefore`/`After`, `renameKey`, `ensureSection`, `deleteSection`, `renameSection`, `setSectionComment`/`EntryComment`/`InlineComment`, `commentOutKey`/`uncommentKey`, `diffStats`, atomic `writeFile`/`updateFile`) | M5, M6 | done 2026-12-12 |
| M8 | `IniCursor` (`ini_cursor{_sig,}.sml`): pure functional Huet zipper over `IniDoc.doc` ($O(1)$ root/section/entry navigation, local lossless edits, comment edits, `toDoc`) | M7 | done 2026-12-12 |
| M9 | Core offline test suites & QuickCheck property laws (`tests/lib/ini/{dialects_suite,interp_suite,update_suite,combinators,props}.sml`): all 9 dialects, interpolation & cycle guards, real-world minimal-diff goldens (`.gitconfig`, `setup.cfg`, `php.ini`, `.desktop`, `.service`, `.editorconfig`, UTF-16LE Windows `.ini`), combinators/path/cursor/stream/JSON/Pretty, and `lib/test/property` laws | M5, M8 | done 2026-12-12 |
| M10 | External conformance & multi-engine runner `bin/rune-external iniconf` (`tests/runner/iniconf.sml` + `tests/runner/external-main.sml`): `benhoyt/inih`, CPython `test_configparser`, Git `t1300-config`, GLib `keyfile`, `go-ini/ini`, `editorconfig-core-test`, `systemd` & `ConfigUpdater` vectors + 5 live pre-installed host oracles (Python 3.12 `configparser`, Git 2.43 `git config`, GLib 2.80 `GKeyFile`, PHP 8.3 `parse_ini_string`, Python `iniconfig`) + `--no-oracle` offline mode | M9 | done 2026-12-12 |
| M11 | Adversarial security & bounded-memory proofs: `tests/runner/ini-bomb-bound.sml` (`ini/@bomb-bound` inside 16 MiB fixed VM heap) and `tests/runner/ini-stream-bound.sml` (`ini/@stream-bound`: >= 256 MiB multi-section INI stream inside 16 MiB fixed VM heap) | M3, M4, M7 | done 2026-12-12 |
| M12 | `-O2 --count` benchmarks (`tests/lib/ini/bench.sml`) & 3 standalone `RuneOnly` examples under `examples/ini/` (`inspect_and_convert`, `gitconfig_and_desktop_updater`, `stream_filter`) | M8, M10 | done 2026-12-12 |
| M13 | Full `runedoc` pages (`docs/lib/ini/`, refreshed `docs/lib/README.md`), repository wiring (`Makefile`, `tests/runner/tools.sml`, `tests/runner/exampleprojects.sml`, `tests/runner/external-main.sml`, `AGENTS.md`), and final verification sign-off (`make docs`, `make check-docs`, `lib/ini/*`, `lib/examples/ini/*`, `bin/rune-external iniconf`) | M10, M11, M12 | done 2026-12-12 |

```mermaid
flowchart TD
  M0["M0: Roadmap & 9 SML '97 signatures"]
  M1["M1: IniPos & IniConfig (9 presets + limits)"]
  M2["M2: Encoding/BOM adapter & dialect-aware lexer"]
  M3["M3: IniStream pull/push reader & streaming writer"]
  M4["M4: IniInterp & Ini ADT, lookups & Json bridge"]
  M5["M5: Emitters, Pretty.doc & IniBuild combinators"]
  M6["M6: IniDoc dual physical/logical lossless CST"]
  M7["M7: IniPath & IniDoc surgical minimal-diff edits"]
  M8["M8: IniCursor Huet zipper"]
  M9["M9: Dialect, interp, lossless-edit & QuickCheck suites"]
  M10["M10: iniconf (7 corpora + 5 live host oracles)"]
  M11["M11: 16 MiB bomb-bound & 256 MiB stream-bound"]
  M12["M12: Benchmarks & 3 RuneOnly examples/ini/*"]
  M13["M13: runedoc pages, repo wiring & verification"]

  M0 --> M1
  M1 --> M2
  M2 --> M3
  M3 --> M4
  M4 --> M5
  M3 --> M6
  M4 --> M6
  M5 --> M7
  M6 --> M7
  M7 --> M8
  M5 --> M9
  M8 --> M9
  M9 --> M10
  M3 --> M11
  M4 --> M11
  M7 --> M11
  M8 --> M12
  M10 --> M12
  M10 --> M13
  M11 --> M13
  M12 --> M13
```

Parallelism in the DAG:

- After `M4` completes `IniInterp` and `Ini`, **`M5` (emitters, `Pretty`, `IniBuild`)** and **`M6` (`IniDoc` lossless CST read layer)** run in parallel.
- Once `M7` completes `IniPath` and `IniDoc` updates, **`M11` (16 MiB bomb-bound & 256 MiB stream-bound)** runs in parallel with **`M8 -> M9 -> M10`**.
- After `M10` (`iniconf`) lands, **`M12` (benchmarks + examples)** finishes cleanly before `M13` documentation and final sign-off.

---

## Critical Audit of Requirements & Real-World INI Design Traps

The request asks for an INI configuration file library that can **read, create,
and update INI files**, is **tested against well-known INI test suites and
implementations**, and **fits cleanly with Rune's existing libraries under
`lib/`**. Ten non-obvious pitfalls of real-world INI dialects and tooling shape
the architecture up front:

1. **INI is not one standard -- it is nine orthogonal dialect axes (`D1`, `D2`).**
   Hard-coding one set of rules (for example, always treating `;` as an inline
   comment or always rejecting duplicate keys) breaks immediately on
   Freedesktop `.desktop` files, Git `.gitconfig`, systemd `.service` units,
   `.editorconfig`, or `php.ini`.
   *Resolution:* Model every lexical and semantic axis cleanly inside an
   abstract `IniConfig.config` (comment prefixes, inline-comment mode, key-value
   delimiters, quoting/escape mode, multi-line continuation mode, section/
   subsection syntax, case-folding policy per component, duplicate section/key
   policies, root-key policy, valueless-key policy, interpolation mode, and
   character encoding/BOM policy), and ship nine ready-to-use presets plus
   `with*` modifiers.

2. **Duplicate sections and multi-valued keys are first-class in real configs (`D3`).**
   In `.gitconfig`, `[remote "origin"]` commonly repeats `fetch = ...` and
   files often reopen `[core]` later; in systemd units, `ExecStart=`,
   `Environment=`, and `After=` repeat routinely (and an empty `ExecStart=`
   resets the accumulated list!); in `php.ini`, `extension=...` and
   `arr[] = ...` accumulate. Conversely, Python `strict=True` and Freedesktop
   `GKeyFile` forbid duplicate sections/keys.
   *Resolution:* `Ini.document` stores sections and entries in exact document
   order (supporting merged sections and ordered multi-values) alongside
   explicit `section_dup_policy` (`MergeSections` | `ErrorDuplicateSection` |
   `KeepLastSection` | `KeepFirstSection`) and `key_dup_policy`
   (`KeepAll` | `KeepLast` | `KeepFirst` | `ErrorDuplicateKey` |
   `SystemdResetOnEmpty`). Both `get` (effective single value) and `getAll`
   (ordered list of all values) are first-class.

3. **Inline comments collide with `#` hex colors, URL fragments, and `;` lists (`D2`).**
   A naive parser that strips `#` or `;` anywhere on a value line corrupts
   `color = #ff8800`, `url = https://example.com/#top`, Windows `path = C:\a;C:\b`,
   and Freedesktop `MimeType=text/plain;text/html;`.
   *Resolution:* Separate full-line comment prefixes (`commentPrefixes`) from
   inline comments (`inlineCommentMode`: `NoInlineComments`,
   `InlineAfterSpace`, or `InlineUnquoted`), always honoring active quoting
   rules so `#` and `;` inside quotes are never treated as comments.

4. **Section headers contain quoted subsections and glob character classes (`D2`).**
   - Git `[remote "my \"odd]\" remote"]` has an escaped quote and a literal `]`
     inside the double-quoted subsection, with ASCII case-insensitive section
     name (`remote`) and **case-sensitive** subsection name.
   - EditorConfig `[[a-z]*.{sml,mlb}]` has a literal `[...]` glob class inside
     the header, so closing the section at the *first* `]` truncates the
     header! EditorConfig specifies closing at the **last** `]` on the line.
   - Freedesktop `[Desktop Entry]` forbids `[`, `]`, and control chars inside
     group names, allows spaces, and forbids any key before the first group.
   *Resolution:* Model section headers explicitly via `section_syntax`
   (`SimpleSection`, `GitSubsection`, `EditorConfigGlob`, `FreedesktopGroup`)
   and represent every section key as `Root` or
   `Section of {name : string, subsection : string option}`.

5. **Multi-line value continuation rules differ across every major dialect (`D2`).**
   - **Python `configparser`:** RFC-822 indented continuation lines (`key = a\n  b\n  c`),
     with `empty_lines_in_values` controlling whether blank lines belong to the
     multi-line value (stripped on trailing blank lines!) or end it.
   - **Git `git-config(1)`:** trailing `\` joins the next physical line (both
     outside and inside `"..."`), and multi-line double-quoted strings preserve
     embedded newlines when not escaped.
   - **`systemd.syntax(7)`:** trailing `\` joins the next non-comment line
     with a single space, AND full-line `#` / `;` comments appearing *between*
     continued lines are ignored without breaking the continuation!
   - **PHP `parse_ini_string`:** double-quoted values may span multiple raw
     lines directly.
   *Resolution:* Parameterize `multiline_mode` cleanly in `ini_lexer.sml`
   (`NoMultiline`, `IndentContinuation of {allowEmptyLines : bool}`,
   `BackslashContinuation of {joinWith : string, skipComments : bool}`,
   `QuotedMultiline`) and test every mode against 1-byte chunk push invariance.

6. **Interpolation bombs are the INI equivalent of YAML's "Billion Laughs" (`D4`, `D10`).**
   Python's `BasicInterpolation` (`%(key)s`) and `ExtendedInterpolation`
   (`${section:key}`) allow both direct cycles (`a = %(b)s`, `b = %(a)s`) and
   exponential blowups (`k0 = aaaa`, `k1 = %(k0)s%(k0)s`, ..., `k30` -> > 4 GiB
   from < 1 KiB of INI text!).
   *Resolution:* `IniInterp` tracks the active key evaluation stack (raising
   `InterpolationCycle` immediately on any cycle), enforces
   `maxInterpolationDepth` (default 10, matching CPython's
   `MAX_INTERPOLATION_DEPTH`), AND enforces `maxExpandedBytes` cumulatively
   before concatenating strings, verified under a hard 16 MiB heap in
   `ini/@bomb-bound`.

7. **Freedesktop localized keys require exact section 5 precedence fallback (`D3`).**
   A `.desktop` file may contain `Name=Editor`, `Name[sr]=...`,
   `Name[sr@latin]=...`, `Name[sr_RS]=...`, `Name[sr_RS@latin]=...`. Looking up
   locale `"sr_RS.UTF-8@latin"` must strip `.UTF-8` and try in exact order:
   1. `sr_RS@latin`
   2. `sr_RS`
   3. `sr@latin`
   4. `sr`
   5. unlocalized `Name`.
   *Resolution:* Dedicated `Ini.getLocalized` implementing Desktop Entry
   Specification section 5 verbatim and differentially verified against live
   pre-installed **GLib 2.80.0 `GKeyFile`**.

8. **Legacy Windows `.ini` files are frequently UTF-16LE or Windows-1252 (`D2`, `D5`).**
   Tools that assume UTF-8-only fail on Windows UTF-16LE-with-BOM `.ini` files
   or Latin-1 / Windows-1252 legacy configs, or silently corrupt their encoding
   and CRLF line endings when updating a single key.
   *Resolution:* Reuse `lib/encoding` (`Encoding.sniffBom`,
   `Encoding.decodeBytes`, `Encoding.encodeString`) in `ini_input.sml` and
   record the detected `(scheme, hasBom, lineEnding)` inside `IniDoc.doc` so
   `IniDoc.toBytes (IniDoc.parseBytes cfg b) = b` holds byte-for-byte across
   UTF-8, UTF-8-BOM, UTF-16LE, UTF-16BE, ISO-8859-1, and Windows-1252.

9. **Updating INI files requires a lossless CST -- including disabled `# key = val` lines (`D5`, `D6`).**
   Real configuration files (`php.ini`, `/etc/systemd/system/*.service`,
   `.gitconfig`, `setup.cfg`, `my.cnf`) are heavily commented, often align `=`
   columns (`host     = 127.0.0.1`), mix `=` and `:`, repeat sections in
   multiple places, and ship default settings as commented-out lines
   (`; memory_limit = 128M`). Re-emitting a parsed map destroys all of that.
   *Resolution:* Implement `IniDoc` as a dual physical/logical lossless CST
   where untouched sections, entries, and trivia stay verbatim `Clean` byte
   slices into `source`, leaf updates patch only the value span (keeping key
   case, alignment, delimiter, quoting, and inline comment intact), and
   `commentOutKey` / `uncommentKey` cleanly toggle disabled lines in place!

10. **SML '97 `eqtype`, config extensibility, and atomic file persistence (`D1`, `D6`).**
    - `IniConfig.config` is abstract with `with*` modifiers so future dialect
      options never break SML '97 callers.
    - No `withtype` inside signatures; `IniPos.span`, `IniStream.event`, and
      `Ini.section_key` are pure `eqtype`s, and `Ini.equal` / `Ini.compare`
      provide deterministic total equivalence and ordering.
    - `Ini.writeFile`, `IniDoc.writeFile`, and `IniDoc.updateFile` persist
      atomically via sibling temporary file + `Posix.IO.fsync` +
      `OS.FileSys.rename` so crashes never truncate user config files.

---

## Where We Are: Rune Platform Inventory & Host Oracles

### Existing Rune libraries reused (zero modifications required)

| Rune Library | Used in `lib/ini` For |
|---|---|
| [lib/collections](../../../lib/collections/README.md) | `StringMap`, `StringTable` / `StringIntern`, `DynArray`, `CharBuf`, `ListSort` |
| [lib/unicode](../../../lib/unicode/README.md) | `Utf8` strict scalar decoding/encoding/validation, `Ascii` case/trim predicates, `UnicodeCaseFold` full Unicode case folding, `DisplayWidth` |
| [lib/encoding](../../../lib/encoding/README.md) | `Encoding.sniffBom`, `Encoding.decodeBytes`, `Encoding.decodeChunk`, `Encoding.encodeString` (UTF-8, UTF-16LE/BE, UTF-32, ISO-8859-1, Windows-1252) |
| [lib/pretty](../../../lib/pretty/README.md) | `Ini.toDoc : emit_config -> document -> role Pretty.doc` and `Ini.pretty` with semantic syntax-role annotations |
| [lib/json](../../../lib/json/README.md) | Bidirectional `Ini.toJson` / `Ini.fromJson` bridge and structured oracle diff interchange |
| [lib/basis](../../../lib/basis/README.md) | Rune's 63-bit immediate `int` (byte offsets up to 4.6 EiB), GMP-backed `IntInf.int`, `BinIO`/`TextIO`, `Posix.IO.fsync`, `OS.FileSys.rename` |

### Verified live host reference implementations & external test suites

Audit of the current Linux host environment confirms **five** major real-world
INI implementations are **already pre-installed** with zero extra packages
required:

| Oracle / Suite | Host Status | Role in `lib/ini` Verification |
|---|---|---|
| **Python 3.12.3 stdlib `configparser`** | **Pre-installed** (`python3 -c 'import configparser'`) | Live differential oracle for `IniConfig.python` (`ConfigParser`, `RawConfigParser`, `BasicInterpolation`, `ExtendedInterpolation`, `DEFAULT`, indented continuations, `allow_no_value`, strict duplicates) |
| **Git 2.43.0 `git config`** | **Pre-installed** (`/usr/bin/git`) | Live differential oracle for `IniConfig.git` (`--file ... --list --null`, `--get-all`, `--type=bool`, `--type=int`, `[sec "sub"]`, `\` continuations, quoting/escapes, AND live surgical edit diff comparison) |
| **GLib 2.80.0 `GKeyFile`** | **Pre-installed** (`python3` + `gi 3.48.2` `gi.repository.GLib.KeyFile`) | Live differential oracle for `IniConfig.freedesktop` (strict group validation, `#`-only comments, `\s\n\t\r\\` escapes, `;`-lists with `\;`, and exact Desktop Entry section 5 locale fallback) |
| **PHP 8.3.6 `parse_ini_string`** | **Pre-installed** (`/usr/bin/php`) | Live differential oracle for `IniConfig.php` (`INI_SCANNER_RAW`, `INI_SCANNER_NORMAL`, `INI_SCANNER_TYPED`, `;` inline comments, multi-line double quotes, `key[]` & `key[sub]` array syntax) |
| **Python `iniconfig`** (pytest) | **Pre-installed** (`python3 -c 'import iniconfig'`) | Live differential oracle for Python/pytest `pytest.ini` / `tox.ini` / `setup.cfg` conventions |
| **`benhoyt/inih` test suite** | External corpus (`bin/rune-external iniconf --inih DIR`) + embedded subset | Classic C INI parser baseline corpus (`tests/*.ini` + expected outputs: normal, BOM, multi-line, bad comments/sections/continuations) |
| **CPython `test_configparser.py`, Git `t1300-config.sh`, GLib `keyfile.c`, `go-ini/ini`, `editorconfig-core-test`, `systemd` `test-conf-parser.c`, `ConfigUpdater`** | External corpora (`--suite` flags) + embedded offline golden subset | Comprehensive multi-dialect conformance, invalid-input rejection, CST zero-edit byte identity, and 1-byte push invariance |
| **`systemd-analyze` (systemd 255)** / **`desktop-file-validate`** / **`crudini`** / **`configupdater`** | `systemd-analyze` pre-installed; others optional (auto-detected) | Optional extra validation/edit oracles skipped cleanly when absent |

---

## What the Specifications Say

### Nine-Preset Dialect Specification Matrix (`IniConfig`)

| Axis | `default` (`standard`) | `strict` | `python` | `git` | `freedesktop` | `systemd` | `php` | `windows` | `editorconfig` |
|---|---|---|---|---|---|---|---|---|---|
| Full-line comments | `#`, `;` | `#`, `;` | `#`, `;` | `#`, `;` | `#` only | `#`, `;` | `;` | `;` | `#`, `;` |
| Inline comments | None (opt-in) | None | None (opt-in) | Unquoted `#`/`;` | None | None | Unquoted `;` | None | None |
| Key-value delimiters | `=` | `=` | `=`, `:` | `=` | `=` | `=` | `=` | `=` | `=` |
| Root keys (pre-section) | Allowed | Allowed | Forbidden | Forbidden | Forbidden | Forbidden | Allowed | Allowed | Allowed (`root`) |
| Section header syntax | `[sec]` | `[sec]` | `[sec]` | `[sec]`, `[sec "sub"]`, `[sec.sub]` | `[Group Name]` | `[Section]` | `[sec]` | `[sec]` | `[glob]` (last `]`) |
| Section case folding | Sensitive | Sensitive | Sensitive | ASCII-CI (sub: Sensitive!) | Sensitive | Sensitive | Sensitive | ASCII-CI | Sensitive |
| Key case folding | Sensitive | Sensitive | ASCII-CI | ASCII-CI | Sensitive | Sensitive | Sensitive | ASCII-CI | ASCII-CI |
| Duplicate sections | Merge | Error | Error (`strict`) | Merge | Error | Merge | Merge | Merge | Merge |
| Duplicate keys | KeepAll (`get`=last) | Error | Error (`strict`) | KeepAll (`get`=last) | Error | SystemdResetOnEmpty | KeepLast / Array | KeepLast | KeepLast |
| Valueless bare keys | Forbidden (opt-in) | Forbidden | Opt-in (`allow_no_value`) | Allowed (`true`) | Forbidden | Forbidden | Forbidden | Forbidden | Forbidden |
| Value quoting / escapes | Opt-in / raw | Double/single | Raw (literal quotes) | Partial `"..."` + `\\ \" \n \t \b` | `\s \n \t \r \\` | Raw (shell helper) | Double/single | Strip outer `"`/`'` | Raw |
| Multi-line values | None | None | Indented (RFC-822) | Trailing `\` + `"..."` | None | Trailing `\` (skips comments) | Multi-line `"..."` | None | None |
| Interpolation | None | None | Basic (`%(k)s`) / Extended (`${s:k}`) | None | None | None | None | None | None |
| `[DEFAULT]` fallback | Off | Off | On | Off | Off | Off | Off | Off | Off |
| Default encoding / BOM | UTF-8 (BOM ok) | Strict UTF-8 (no BOM) | UTF-8 (BOM ok) | UTF-8 (BOM ok) | Strict UTF-8 | UTF-8 | UTF-8 | Auto BOM / Win-1252 | UTF-8 (BOM ok) |
| Default emit line ending | `\n` | `\n` | `\n` | `\n` | `\n` | `\n` | `\n` | `\r\n` | `\n` |

### Key Dialect Semantics Pinned Down Precisely

1. **Git `git-config(1)` Section, Quoting & Value Semantics:**
   - Section names allow `[A-Za-z0-9.-]`, folded to ASCII lowercase.
   - Modern subsection `[section "subsection"]` preserves exact case of
     `subsection`; inside `"..."`, `\"` -> `"`, `\\` -> `\`, other `\x` -> `x`,
     and literal newlines are forbidden. Legacy `[section.subsection]` splits
     on the first `.` and folds both parts to lowercase.
   - Outside quotes in a value, leading and trailing spaces/tabs are stripped
     and internal whitespace is preserved; `"..."` quotes protect leading/
     trailing whitespace and `#`/`;` characters, and quotes may appear in the
     middle of a value (`foo" bar #1 "baz` -> `foo bar #1 baz`).
   - Escape sequences in values: `\\` -> `\`, `\"` -> `"`, `\n` -> LF, `\t` ->
     TAB, `\b` -> BS; trailing `\` at end of line continues onto the next line.
   - A key without `=` sets implicit boolean `"true"`.
   - Integer suffixes (`Ini.getGitInt`): case-insensitive `k` (* 1024), `m`
     (* 1048576), `g` (* 1073741824) over arbitrary-precision `IntInf.int`.
2. **Python `configparser` Interpolation & `[DEFAULT]` Semantics:**
   - `DEFAULT` (configurable name, default `"DEFAULT"`) supplies fallback keys
     to every section and is searched during interpolation after the active
     section.
   - `BasicInterpolation`: `%(name)s` resolves `name` in the current section
     (then `DEFAULT`), recursively up to `maxInterpolationDepth`; `%%` produces
     literal `%`; lone `%` or malformed `%(...)` raises `InterpolationSyntax`.
   - `ExtendedInterpolation`: `${name}` resolves in the current section;
     `${section:name}` resolves `name` in `section` (then `DEFAULT`); `$$`
     produces literal `$`; unclosed `${` raises `InterpolationSyntax`.
   - Indented continuation lines (`' '` or `'\t'` at column 1) append to the
     preceding key's value separated by `"\n"`, stripping trailing blank lines
     when `empty_lines_in_values = true`.
3. **Freedesktop Desktop Entry / GLib `GKeyFile` Semantics:**
   - Comments begin with `#` only; blank lines and `#` lines may appear
     anywhere; inline comments are never stripped.
   - Group names `[name]` must be non-empty ASCII printable `0x20..0x7E`
     excluding `[` and `]`.
   - Keys match `[A-Za-z0-9-]+` with optional `[locale]` suffix; whitespace
     around `=` is ignored.
   - String value escapes: `\s` -> `' '`, `\n` -> LF, `\t` -> TAB, `\r` -> CR,
     `\\` -> `\`; list values split on unescaped `;` with `\;` -> `;` (optional
     trailing `;` terminated cleanly).
   - `Ini.getLocalized (doc, sec, key, locale)` executes section 5 fallback:
     `lang_COUNTRY@MODIFIER` -> `lang_COUNTRY` -> `lang@MODIFIER` -> `lang` ->
     base `key`.
4. **`systemd.syntax(7)` Semantics:**
   - Lines ending with `\` join with the next non-comment line using a single
     ASCII space; `#` and `;` full-line comments interspersed between continued
     lines are skipped cleanly without terminating the continuation.
   - Repeated keys accumulate values in order; an empty value (`Key=`) clears
     all previously accumulated values for `Key` in that section so subsequent
     `Key=new` assignments start fresh.
5. **PHP `parse_ini_string` Semantics:**
   - `;` starts comments (full-line and unquoted inline).
   - Keys ending in `[]` assign sequential array indices (`ArrayPush`); keys
     matching `name[sub]` assign associative subkeys (`ArrayAssoc sub`).
   - Typed value helpers coerce `"true"`/`"on"`/`"yes"` -> `true`,
     `"false"`/`"off"`/`"no"`/`"none"` -> `false`, `"null"` -> empty/null,
     and integer/float literals cleanly while `raw` mode keeps exact strings.

---

## Literature & Existing Implementations

- **Python `ConfigUpdater` (Florian Wilhelm, `pyscaffold/configupdater`):**
  The canonical lossless INI updater in the Python ecosystem, proving that
  updating real config files (`setup.cfg`, `tox.ini`) demands a physical CST
  preserving comments, section ordering, whitespace, alignment, and key casing
  rather than `ConfigParser.write`. Directly informs `IniDoc`.
- **Python 3 stdlib `configparser` (CPython):** The most widely used
  configurable INI reader, defining `RawConfigParser`, `BasicInterpolation`,
  `ExtendedInterpolation`, `[DEFAULT]` fallback, and RFC-822 indented
  continuations. Pre-installed on this host as a live oracle.
- **Git `config.c` (`git-config(1)`):** Battle-tested dual parser + surgical
  in-place file editor (`git config --file ... key val`) handling
  `[section "subsection"]`, mixed quoting, multi-values, and minimal-diff
  rewriting. Pre-installed on this host as a live oracle.
- **GLib `GKeyFile` (`glib/gkeyfile.c`) & Freedesktop Desktop Entry Spec 1.5:**
  Rigorous specification and reference implementation for `.desktop` and `.ini`
  files with strict group rules, `KEEP_COMMENTS`, `;`-lists, and locale
  fallback. Pre-installed on this host via `gi.repository.GLib.KeyFile`.
- **Ben Hoyt's `inih` (`benhoyt/inih`):** Minimal, widely embedded C streaming
  INI parser with a crisp, well-known regression test suite (`tests/*.ini`)
  covering BOMs, continuations, inline comments, and malformed inputs.
- **PHP `zend_ini_parser` (`parse_ini_string`) & `go-ini/ini` & `systemd`
  `conf-parser.c`:** Real-world production parsers defining PHP array keys,
  systemd comment-interleaved continuations + empty-reset semantics, and
  multi-dialect Go ergonomics.
- **Huet's Zipper (JFP 1997) & Wadler-Lindig Pretty Printing (2000/2003):**
  Established patterns across Rune (`XmlCursor`, `YamlCursor`, `TomlCursor`,
  `JsonCursor`, `MarkdownCursor`, `Asn1Cursor`, `Pretty`), adopted directly for
  `IniCursor` and `Ini.toDoc`.

---

## Architectural Decisions (`D1`-`D12`)

| Decision | Choice | Summary |
|---|---|---|
| **D1** | Abstract `IniConfig.config` & 63-bit `IniPos` | Forward-compatible `with*` modifiers (matching `TomlConfig`/`YamlConfig`/`JsonConfig`) + 63-bit immediate `int` byte offsets + caret source diagnostics |
| **D2** | Portable default + 8 named presets (`strict`, `python`, `git`, `freedesktop`, `systemd`, `php`, `windows`, `editorconfig`) | Orthogonal dialect axes (comments, inline comments, delimiters, quoting/escapes, continuations, section syntax, case policy, duplicates, encoding/BOM) inside one clean lexer/parser core |
| **D3** | Ordered sections + multi-valued entries + Freedesktop locale & systemd reset | `Ini.document` preserves section/entry order and multi-values (`get` vs `getAll`), supports `[section "subsection"]`, `getLocalized`, `getGitInt`, `getList`, and systemd empty-reset |
| **D4** | Cycle-safe, depth/byte-bounded `IniInterp` | Dedicated pure `IniInterp` supporting Python `BasicInterpolation` (`%(k)s`), `ExtendedInterpolation` (`${s:k}`), `[DEFAULT]` fallback, custom/env hooks, and strict cycle/size guards |
| **D5** | Dual physical/logical span-preserving lossless CST (`IniDoc`) + `lib/encoding` round-trip | Physical item stream (`Clean` byte slices vs `Dirty` nodes) + encoding/BOM/CRLF metadata; exact zero-edit identities `toString (parse s) = s` and `toBytes (parseBytes cfg b) = b` |
| **D6** | `IniPath` + `IniDoc` surgical edits (incl. `commentOutKey`/`uncommentKey`) + `IniCursor` + atomic file I/O | Native section/subsection/key/index paths + RFC 6901 JSON Pointer, minimal-diff edits preserving alignment/delimiters/comments/split sections, pure Huet zipper, atomic temp+`fsync`+`rename` |
| **D7** | Pull & push `IniStream` + dialect-aware emitters & `Pretty.doc` + `IniBuild` | $O(\text{line})$ pull/push streaming with 1-byte chunk invariance, streaming writer, syntax-annotated `lib/pretty` layout, and validating `IniBuild` combinators |
| **D8** | Bidirectional `lib/json` bridge | `Ini.toJson` (configurable multi-value & root-key policy) and `Ini.fromJson` over `lib/json` |
| **D9** | Rune-only target policy (`gate = RuneOnly`) | Consistent with `lib/yaml`, `lib/toml`, `lib/markdown`, and `lib/asn1`; 63-bit immediate offsets, GMP `IntInf`, zero changes to `libhosts.sml` or host build plans |
| **D10** | Configurable resource limits + 16 MiB bomb & 256 MiB stream proofs | Caps on input bytes, line length, sections, entries, values, continuation lines, interpolation depth, and expanded bytes (`ini/@bomb-bound`, `ini/@stream-bound`) |
| **D11** | Multi-suite & 5-oracle differential conformance (`bin/rune-external iniconf`) | `inih`, CPython `test_configparser`, Git `t1300-config`, GLib `keyfile`, `go-ini/ini`, `editorconfig`, `systemd`, `ConfigUpdater` + 5 pre-installed live host oracles + `--no-oracle` |
| **D12** | Benchmarks, 3 `RuneOnly` examples & complete `runedoc` docs | `-O2 --count` benchmarks, `examples/ini/{inspect_and_convert,gitconfig_and_desktop_updater,stream_filter}`, and full `docs/lib/ini/` |

### Detailed Rationale for `D5` & `D6` -- Dual Physical/Logical Lossless CST (`ini_cst.sml`)

Real-world INI files combine three properties that break naive map-based
rewriters: (a) a single logical `[section]` can be physically split across two
blocks in the file, (b) keys can appear multiple times or sit commented out as
disabled defaults (`; max_connections = 100`), and (c) hand-aligned ` = ` / `:`
spacing, quote styles, BOMs, character encodings (UTF-16LE/Win-1252), and
CRLF/LF endings carry real human and tool meaning. `IniDoc` handles all three
with a two-level CST:

1. **Physical Item Sequence (`source : string` + `encoding : Encoding.scheme` + `hasBom : bool` + `lineEnding : string` + `blocks`):**
   - `FileHeaderTrivia` (leading comments and blank lines before first entry or
     section);
   - `RootEntries` (optional root key-value entries before the first `[section]`,
     interleaved with their own trivia/disabled-entry lines);
   - Ordered list of `SectionBlock`s (multiple blocks may share the same logical
     `section_key` when a file splits a section across two places!), each storing
     header trivia, header byte span, optional header inline comment, ordered
     items (entries, comments, blank lines, and recognized disabled entry lines),
     and trailing blank lines;
   - `FileFooterTrivia` (trailing comments / blank lines at EOF);
   - Every section header, entry, key token, delimiter/alignment whitespace,
     value span, inline comment, and trivia block starts in state
     `Clean of {lo : int, hi : int}` slicing `source`, turning `Dirty` *only*
     along modified items.
2. **Logical Section/Key Index & Surgical Patch Semantics:**
   - **Leaf update (`set` / `modify`):** Patches *only* the targeted entry's
     value span in place! Original key spelling/casing, indentation, column
     alignment around `=` or `:`, quote style (when compatible), inline comment,
     and every sibling entry and section remain byte-for-byte verbatim.
   - **Insert into existing `[section]` (`set` of new key / `addEntry`):**
     Appends immediately after the last active entry in the last physical block
     of that section (before trailing blank lines preceding the next header),
     inheriting that block's indentation, delimiter (`=` vs `:`), spacing around
     the delimiter, and `\n`/`\r\n` line ending.
   - **Multi-valued updates (`setAll`, `addEntry`, `deleteAll`, `IniPath` index `[i]`):**
     Update a specific occurrence `[i]` in place, replace all occurrences
     cleanly, or append a new occurrence right after the last occurrence of that
     key.
   - **Disabled-entry toggling (`commentOutKey` / `uncommentKey`):**
     `commentOutKey` prefixes the active entry line with the dialect's comment
     marker while keeping its exact value and inline comment intact;
     `uncommentKey` finds a commented-out `# key = val` or `; key = val` line
     matching `key` in the section, strips only the comment marker, and
     optionally updates its value in place!
   - **Delete (`delete` / `deleteSection`):** Removes only the targeted entry
     line(s) or section block(s) without disturbing neighboring comments or
     unrelated sections.
3. **Zero-edit byte-exact identity:** For every valid INI document under `cfg`,
   `IniDoc.toString (IniDoc.parseWith cfg s) = s` and
   `IniDoc.toBytes (IniDoc.parseBytes cfg b) = b` byte-for-byte.

---

## Acyclic Library & Module Architecture

```mermaid
flowchart TD
  Deps["lib/{collections,unicode,encoding,pretty,json}"]
  Pos["IniPos (INI_POS)"]
  Cfg["IniConfig (INI_CONFIG)"]
  Str["IniStream (INI_STREAM)"]
  Intp["IniInterp (INI_INTERP)"]
  Val["Ini (INI)"]
  Bld["IniBuild (INI_BUILD)"]
  Path["IniPath (INI_PATH)"]
  Doc["IniDoc (INI_DOC)"]
  Cur["IniCursor (INI_CURSOR)"]

  Deps --> Pos
  Pos --> Cfg
  Deps --> Cfg
  Deps --> Str
  Pos --> Str
  Cfg --> Str
  Deps --> Intp
  Pos --> Intp
  Cfg --> Intp
  Deps --> Val
  Pos --> Val
  Cfg --> Val
  Str --> Val
  Intp --> Val
  Pos --> Bld
  Cfg --> Bld
  Val --> Bld
  Pos --> Path
  Val --> Path
  Pos --> Doc
  Cfg --> Doc
  Str --> Doc
  Val --> Doc
  Path --> Doc
  Pos --> Cur
  Val --> Cur
  Path --> Cur
  Doc --> Cur
```

### Planned `lib/ini/library.build`

```text
(* The INI library (docs/plans/lib/ini.md): multi-dialect INI streaming parser
   and writer (Standard, Strict, Python configparser, Git git-config,
   Freedesktop/GLib GKeyFile, systemd, PHP, Windows, EditorConfig), cycle-safe
   variable interpolation, typed Standard ML '97 data model with JSON and Pretty
   bridges, validating creation combinators, path expressions, lossless
   span-preserving CST minimal-diff document editor, and pure Huet zipper
   cursor. *)
requires collections unicode encoding pretty json end
exports (structure IniPos, signature INI_POS,
         structure IniConfig, signature INI_CONFIG,
         structure IniStream, signature INI_STREAM,
         structure IniInterp, signature INI_INTERP,
         structure Ini, signature INI,
         structure IniBuild, signature INI_BUILD,
         structure IniPath, signature INI_PATH,
         structure IniDoc, signature INI_DOC,
         structure IniCursor, signature INI_CURSOR)
annotate "demand" in
  ini_pos_sig.sml
  ini_pos.sml
  ini_config_sig.sml
  ini_config.sml
  ini_input.sml
  ini_lexer.sml
  ini_parser.sml
  ini_emitter.sml
  ini_stream_sig.sml
  ini_stream.sml
  ini_interp_sig.sml
  ini_interp.sml
  ini_sig.sml
  ini.sml
  ini_build_sig.sml
  ini_build.sml
  ini_path_sig.sml
  ini_path.sml
  ini_cst.sml
  ini_doc_sig.sml
  ini_doc.sml
  ini_cursor_sig.sml
  ini_cursor.sml
end
```

### Performance & Memory Invariants

- **ASCII fast path over strict UTF-8 & `lib/encoding`:** UTF-8 inputs scan
  ASCII bytes (`< 0x80`) directly via `String.sub` with single-pass validation;
  `Encoding.decodeChunk` handles UTF-16/UTF-32/ISO-8859-1/Windows-1252 streams
  incrementally without buffering the full file.
- **Constant streaming memory in `IniStream`:** Pull and push readers buffer
  only the current logical line (or active multi-line value capped by
  `maxValueBytes`), running in $O(\text{line})$ live heap over > 256 MiB
  streams.
- **Per-parser key interning:** Repeated section and key names are interned per
  parser instance via `StringIntern` (`lib/collections`).
- **63-bit immediate offsets:** Byte offsets use Rune's unboxed 63-bit `int`
  (up to 4.6 EiB without overflow or heap allocation).
- **Zero-copy untouched slices in `IniDoc`:** Unedited sections, entries, and
  comments emit `String.substring (source, lo, hi - lo)` verbatim in $O(1)$ per
  untouched block.

---

## Complete Public SML '97 Signatures (`lib/ini`)

All nine signatures below follow Rune's SML '97 conventions (7-bit ASCII only,
no `withtype` inside signatures, complete `runedoc` comments with usage heads,
`Raises:`, and `Example:` blocks, and strict acyclic dependencies).

### 1. `INI_POS` (`lib/ini/ini_pos_sig.sml`)

```sml
(* Source positions, spans, and structured diagnostics for INI lexing,
   parsing, encoding conversion, interpolation, path lookup, lossless editing,
   and emission.

   Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte INI inputs
   works without overflow or heap allocation. Line and column numbers are
   1-based, with columns counted in Unicode scalar values.

   Area: INI *)
signature INI_POS =
sig
  (* A point in an INI input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file or stream name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of an INI error. *)
  datatype error_category =
      Lexical
    | Syntax
    | Utf8
    | Encoding
    | DuplicateSection
    | DuplicateKey
    | MissingSectionHeader
    | InvalidSectionName
    | InvalidKeyName
    | InterpolationCycle
    | InterpolationSyntax
    | InterpolationMissing
    | TypeMismatch
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  (* A structured INI error carrying category, short machine code, human
     message, source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Raised by INI parsers, interpolators, editors, combinators, and emitters. *)
  exception IniError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line IniPos.start = 1 andalso #column IniPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `IniPos.formatPos IniPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `IniPos.formatError {category = IniPos.Syntax, code = "E001", message = "unclosed section header", span = {source = SOME "app.ini", startPos = IniPos.start, endPos = IniPos.start}, context = NONE} = "app.ini:1:1: [Syntax/E001] unclosed section header"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline pointing at `span`. *)
  val formatErrorWithSource : string * error -> string
end
```

### 2. `INI_CONFIG` (`lib/ini/ini_config_sig.sml`)

```sml
(* Forward-compatible dialect configuration, emission options, and resource
   bounds for multi-dialect INI parsing, streaming, interpolation, and
   serialization.

   `config` is abstract so future dialect options can be added without
   breaking SML '97 callers.

   Area: INI *)
signature INI_CONFIG =
sig
  (* Named dialect presets covering major real-world INI specifications. *)
  datatype dialect =
      Standard
    | Strict
    | Python
    | Git
    | Freedesktop
    | Systemd
    | Php
    | Windows
    | EditorConfig

  (* Case-comparison policy for section names, subsections, and keys. *)
  datatype case_mode =
      CaseSensitive
    | AsciiCaseInsensitive
    | UnicodeCaseFold

  (* Section header grammar variant. *)
  datatype section_syntax =
      SimpleSection     (* `[name]`, closing at first `]`. *)
    | GitSubsection     (* `[sec]`, `[sec "sub"]` (case-sensitive sub), `[sec.sub]`. *)
    | EditorConfigGlob  (* `[glob]`, closing at last `]` on the line. *)
    | FreedesktopGroup  (* Strict ASCII printable `0x20..0x7E` excluding `[` and `]`. *)

  (* Inline comment recognition inside key-value lines. *)
  datatype inline_comment_mode =
      NoInlineComments
    | InlineAfterSpace  (* Inline comment prefix must be preceded by space or tab. *)
    | InlineUnquoted    (* Inline comment prefix anywhere outside active quotes. *)

  (* Multi-line value continuation grammar. *)
  datatype multiline_mode =
      NoMultiline
    | IndentContinuation of {allowEmptyLines : bool}
    | BackslashContinuation of {joinWith : string, skipComments : bool}
    | QuotedMultiline

  (* Value quoting and escape decoding rules. *)
  datatype quote_mode =
      RawValue          (* No quote stripping or escape interpretation. *)
    | StripOuterQuotes  (* Strip matching outer `"..."` or `'...'` (Windows style). *)
    | StandardQuoted    (* `"..."` with `\\`, `\"`, `\n`, `\r`, `\t`, `\0`; `'...'` literal. *)
    | GitQuoted         (* Partial/mixed `"..."` + `\\`, `\"`, `\n`, `\t`, `\b`. *)
    | FreedesktopEscape (* Exact Desktop Entry `\s`, `\n`, `\t`, `\r`, `\\`. *)

  (* Policy when the same logical section header appears more than once. *)
  datatype section_dup_policy =
      MergeSections
    | ErrorDuplicateSection
    | KeepLastSection
    | KeepFirstSection

  (* Policy when the same logical key appears more than once in a section. *)
  datatype key_dup_policy =
      KeepAll             (* Preserve all occurrences in order (`get` returns last). *)
    | KeepLast            (* Overwrite with the latest occurrence. *)
    | KeepFirst           (* Ignore subsequent occurrences. *)
    | ErrorDuplicateKey   (* Raise `IniPos.IniError` (`DuplicateKey`). *)
    | SystemdResetOnEmpty (* Accumulate occurrences; empty value `Key=` clears list. *)

  (* Policy for keys appearing without a delimiter (`flag` instead of `flag = true`). *)
  datatype valueless_policy =
      RejectValueless
    | ValuelessAsNone     (* Python `allow_no_value`: `value = NONE`. *)
    | ValuelessAsTrue     (* Git implicit boolean: `value = SOME "true"`. *)
    | ValuelessAsEmpty    (* Treat bare key as `value = SOME ""`. *)

  (* Variable interpolation syntax mode. *)
  datatype interpolation_mode =
      NoInterpolation
    | BasicInterpolation    (* Python `%(key)s` with `%%` literal escape. *)
    | ExtendedInterpolation (* Python `${section:key}` / `${key}` with `$$` escape. *)

  (* Configurable DoS and memory-safety resource bounds. *)
  type limits = {
    maxInputBytes : int option,
    maxLineBytes : int option,
    maxValueBytes : int option,
    maxContinuationLines : int option,
    maxSections : int option,
    maxEntries : int option,
    maxInterpolationDepth : int option,
    maxExpandedBytes : int option
  }

  (* Formatting options for INI emission and serialization. *)
  type emit_config = {
    dialect : dialect,
    delimiter : char,
    spaceAroundDelimiter : bool,
    indent : string,
    commentPrefix : char,
    blankLineBetweenSections : bool,
    sortSections : bool,
    sortKeys : bool,
    quoteValues : bool,
    lineEnding : string,
    encoding : Encoding.scheme,
    emitBom : bool
  }

  (* Abstract parser, streaming, and CST configuration. *)
  type config

  (* ---- Built-in dialect presets ---- *)

  (* Default clean portable INI configuration (`standard`). *)
  val default : config

  (* Portable UTF-8 INI preset (`default`). *)
  val standard : config

  (* Strict UTF-8 INI preset rejecting duplicates, bare keys, and BOMs. *)
  val strict : config

  (* Python 3 stdlib `configparser` preset (`=`, `:`, `#`/`;`, indented
     continuations, `[DEFAULT]`, ASCII-CI keys, strict duplicates, `BasicInterpolation`). *)
  val python : config

  (* Git `git-config(1)` preset (`[sec "sub"]`, quote-aware `#`/`;` inline
     comments, `\` continuations, partial quoting, bare-key true, multi-values). *)
  val git : config

  (* Freedesktop.org Desktop Entry / GLib `GKeyFile` preset (`#`-only comments,
     strict groups, no root keys, no duplicate groups, `\s\n\t\r\\` escapes). *)
  val freedesktop : config

  (* `systemd.syntax(7)` preset (`#`/`;` full-line comments, `\` continuations
     with interleaved comments, multi-values, empty `Key=` reset). *)
  val systemd : config

  (* PHP `parse_ini_string` preset (`;` comments, multi-line double quotes,
     `key[]` and `key[sub]` array syntax). *)
  val php : config

  (* Windows Win32 legacy `.ini` preset (`;` comments, ASCII-CI sections/keys,
     outer quote stripping, auto-BOM/Windows-1252 decoding, CRLF emission). *)
  val windows : config

  (* EditorConfig `.editorconfig` preset (`#`/`;` full-line comments, last-`]`
     glob headers, root preamble, UTF-8 BOM allowed, ASCII-CI keys). *)
  val editorconfig : config

  (* `preset d` returns the canonical configuration for dialect `d`.

     Example: `IniConfig.dialectOf (IniConfig.preset IniConfig.Git) = IniConfig.Git` *)
  val preset : dialect -> config

  (* Safe default resource bounds preventing flood and interpolation DoS. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`IniStream`). *)
  val unlimited : limits

  (* Default emission configuration (`=`, spaces around `=`, LF, UTF-8). *)
  val defaultEmit : emit_config

  (* `emitFor d` returns idiomatic emission options for dialect `d`. *)
  val emitFor : dialect -> emit_config

  (* ---- Forward-compatible `with*` modifiers ---- *)

  (* `withCommentPrefixes cs cfg` sets full-line comment starter characters. *)
  val withCommentPrefixes : char list -> config -> config

  (* `withInlineCommentPrefixes cs cfg` sets inline comment starter characters. *)
  val withInlineCommentPrefixes : char list -> config -> config

  (* `withInlineCommentMode m cfg` sets the inline comment stripping rule. *)
  val withInlineCommentMode : inline_comment_mode -> config -> config

  (* `withDelimiters cs cfg` sets key-value delimiter characters (e.g. `[#"=", #":"]`). *)
  val withDelimiters : char list -> config -> config

  (* `withSectionSyntax s cfg` selects section header grammar `s`. *)
  val withSectionSyntax : section_syntax -> config -> config

  (* `withSectionCase m cfg` sets section name case-folding policy `m`. *)
  val withSectionCase : case_mode -> config -> config

  (* `withSubsectionCase m cfg` sets subsection name case-folding policy `m`. *)
  val withSubsectionCase : case_mode -> config -> config

  (* `withKeyCase m cfg` sets key name case-folding policy `m`. *)
  val withKeyCase : case_mode -> config -> config

  (* `withSectionDupPolicy p cfg` sets duplicate section handling `p`. *)
  val withSectionDupPolicy : section_dup_policy -> config -> config

  (* `withKeyDupPolicy p cfg` sets duplicate key handling `p`. *)
  val withKeyDupPolicy : key_dup_policy -> config -> config

  (* `withAllowRootKeys b cfg` permits or forbids entries before the first `[section]`. *)
  val withAllowRootKeys : bool -> config -> config

  (* `withValuelessPolicy p cfg` configures keys written without a delimiter. *)
  val withValuelessPolicy : valueless_policy -> config -> config

  (* `withQuoteMode m cfg` configures value quoting and escape interpretation. *)
  val withQuoteMode : quote_mode -> config -> config

  (* `withMultilineMode m cfg` configures multi-line value continuation syntax. *)
  val withMultilineMode : multiline_mode -> config -> config

  (* `withInterpolation m cfg` selects `NoInterpolation`, `BasicInterpolation`,
     or `ExtendedInterpolation`. *)
  val withInterpolation : interpolation_mode -> config -> config

  (* `withDefaultSection opt cfg` sets or disables the `[DEFAULT]` fallback
     section name (e.g. `SOME "DEFAULT"` in `python`). *)
  val withDefaultSection : string option -> config -> config

  (* `withArrayKeys b cfg` enables or disables PHP `key[]` / `key[sub]` syntax. *)
  val withArrayKeys : bool -> config -> config

  (* `withEncoding opt cfg` fixes the input `Encoding.scheme` (`NONE` = auto-sniff
     BOM, defaulting to UTF-8 or dialect fallback). *)
  val withEncoding : Encoding.scheme option -> config -> config

  (* `withAllowBom b cfg` allows or rejects a leading Unicode BOM. *)
  val withAllowBom : bool -> config -> config

  (* `withReportComments b cfg` controls whether `IniStream` emits `Comment`
     and `BlankLine` events. *)
  val withReportComments : bool -> config -> config

  (* `withSourceName name cfg` attaches a file or stream label to all spans. *)
  val withSourceName : string option -> config -> config

  (* `withLimits lim cfg` sets scanner, parser, and interpolation resource bounds. *)
  val withLimits : limits -> config -> config

  (* ---- Read-only configuration accessors ---- *)

  (* `dialectOf cfg` returns the base dialect preset of `cfg`. *)
  val dialectOf : config -> dialect

  (* `commentPrefixesOf cfg` returns active full-line comment prefixes. *)
  val commentPrefixesOf : config -> char list

  (* `inlineCommentPrefixesOf cfg` returns active inline comment prefixes. *)
  val inlineCommentPrefixesOf : config -> char list

  (* `inlineCommentModeOf cfg` returns the active inline comment rule. *)
  val inlineCommentModeOf : config -> inline_comment_mode

  (* `delimitersOf cfg` returns active key-value delimiter characters. *)
  val delimitersOf : config -> char list

  (* `sectionSyntaxOf cfg` returns the active section header grammar. *)
  val sectionSyntaxOf : config -> section_syntax

  (* `sectionCaseOf cfg` returns the section name case-folding policy. *)
  val sectionCaseOf : config -> case_mode

  (* `subsectionCaseOf cfg` returns the subsection name case-folding policy. *)
  val subsectionCaseOf : config -> case_mode

  (* `keyCaseOf cfg` returns the key name case-folding policy. *)
  val keyCaseOf : config -> case_mode

  (* `sectionDupPolicyOf cfg` returns the duplicate section policy. *)
  val sectionDupPolicyOf : config -> section_dup_policy

  (* `keyDupPolicyOf cfg` returns the duplicate key policy. *)
  val keyDupPolicyOf : config -> key_dup_policy

  (* `allowRootKeysOf cfg` is `true` iff entries before the first section are allowed. *)
  val allowRootKeysOf : config -> bool

  (* `valuelessPolicyOf cfg` returns the bare valueless-key policy. *)
  val valuelessPolicyOf : config -> valueless_policy

  (* `quoteModeOf cfg` returns the active value quoting/escape mode. *)
  val quoteModeOf : config -> quote_mode

  (* `multilineModeOf cfg` returns the active multi-line continuation mode. *)
  val multilineModeOf : config -> multiline_mode

  (* `interpolationOf cfg` returns the active variable interpolation mode. *)
  val interpolationOf : config -> interpolation_mode

  (* `defaultSectionOf cfg` returns the fallback `[DEFAULT]` section name, if enabled. *)
  val defaultSectionOf : config -> string option

  (* `arrayKeysOf cfg` is `true` iff PHP `key[]` / `key[sub]` syntax is enabled. *)
  val arrayKeysOf : config -> bool

  (* `encodingOf cfg` returns the explicit input encoding override, if set. *)
  val encodingOf : config -> Encoding.scheme option

  (* `allowBomOf cfg` is `true` iff leading BOMs are accepted. *)
  val allowBomOf : config -> bool

  (* `reportCommentsOf cfg` is `true` iff `IniStream` emits `Comment`/`BlankLine`. *)
  val reportCommentsOf : config -> bool

  (* `sourceNameOf cfg` returns the source label attached to spans, if any. *)
  val sourceNameOf : config -> string option

  (* `limitsOf cfg` returns the active resource bounds of `cfg`. *)
  val limitsOf : config -> limits
end
```

### 3. `INI_STREAM` (`lib/ini/ini_stream_sig.sml`)

```sml
(* Bounded-memory multi-dialect INI streaming event parser, pure 1-byte-chunk-
   invariant push decoder, and symmetric streaming event writer.

   Streams run in O(line) live heap over multi-hundred-megabyte INI files,
   transparently decoding UTF-8, UTF-16LE/BE, UTF-32, ISO-8859-1, and
   Windows-1252 via `lib/encoding`.

   Area: INI *)
signature INI_STREAM =
sig
  (* Optional PHP-style array key suffix parsed from `key[]` or `key[sub]`. *)
  datatype array_key =
      ArrayPush             (* `key[] = v` *)
    | ArrayAssoc of string  (* `key[sub] = v` *)

  (* A streaming INI event (pure `eqtype`). *)
  datatype event =
      StartDocument of {encoding : Encoding.scheme, hasBom : bool}
    | SectionHeader of {
        name : string,
        subsection : string option,
        rawHeader : string
      }
    | Entry of {
        key : string,
        arrayKey : array_key option,
        delimiter : char option,
        value : string option,
        rawValue : string option
      }
    | Comment of {prefix : char, text : string, inline : bool}
    | BlankLine
    | EndDocument

  (* ---- Pull reader (primary constant-memory streaming API) ---- *)

  (* A stateful pull reader yielding INI events one at a time. *)
  type reader

  (* `fromString cfg s` constructs a pull reader over UTF-8 string `s`. *)
  val fromString : IniConfig.config -> string -> reader

  (* `fromSubstring cfg ss` constructs a pull reader over substring `ss`. *)
  val fromSubstring : IniConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bytes` constructs a pull reader over encoded `bytes`. *)
  val fromBytes : IniConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromBinStream : IniConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromTextStream : IniConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` constructs a pull reader pulling raw byte slices
     from `refill ()` until `NONE`. *)
  val fromChunks : IniConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` after `EndDocument`.

     Raises: `IniPos.IniError` on lexical, syntax, encoding, or limit errors. *)
  val next : reader -> (event * IniPos.span) option

  (* `fold f init r` folds `f` left-to-right over every `(event, span)` in `r`. *)
  val fold : (event * IniPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f` to every `(event, span)` in `r`. *)
  val app : (event * IniPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining events from `r` into a list. *)
  val toList : reader -> (event * IniPos.span) list

  (* ---- Pure incremental push decoder ---- *)

  (* An immutable incremental INI event decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates a fresh incremental decoder under `cfg`. *)
  val pushDecoder : IniConfig.config -> push_decoder

  (* `feed (dec, slice)` processes `slice`, returning completed events and the
     updated decoder state.

     Invariant: splitting any valid input at 1-byte boundaries yields the exact
     same event and span sequence as whole-buffer parsing.

     Raises: `IniPos.IniError` on malformed input or limit violations. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * IniPos.span) list * push_decoder

  (* `finishPush dec` flushes any final unterminated line and `EndDocument`.

     Raises: `IniPos.IniError` on truncated quoted strings or encoding errors. *)
  val finishPush : push_decoder -> (event * IniPos.span) list

  (* ---- Symmetric bounded-memory streaming writer ---- *)

  (* A streaming INI event emitter. *)
  type writer

  (* `writerToSink opts sink` creates a streaming emitter writing text chunks to `sink`. *)
  val writerToSink : IniConfig.emit_config -> (string -> unit) -> writer

  (* `writerToTextStream opts outs` creates a streaming emitter writing to `outs`. *)
  val writerToTextStream : IniConfig.emit_config -> TextIO.outstream -> writer

  (* `writerToBinStream opts outs` creates a streaming emitter encoding bytes
     under `#encoding opts` (with optional BOM) to `outs`. *)
  val writerToBinStream : IniConfig.emit_config -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` emits `ev` to `w`.

     Raises: `IniPos.IniError` (`Serialization`) if `ev` violates INI grammar
     for `#dialect opts`. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates completion and flushes `w`. *)
  val finishWriter : writer -> unit
end
```

### 4. `INI_INTERP` (`lib/ini/ini_interp_sig.sml`)

```sml
(* Cycle-safe, depth- and byte-bounded variable interpolation for INI values.

   Supports Python `configparser` `BasicInterpolation` (`%(key)s`, `%%` escape)
   and `ExtendedInterpolation` (`${section:key}` / `${key}`, `$$` escape),
   with optional `[DEFAULT]` fallback and custom variable/environment hooks.

   Area: INI *)
signature INI_INTERP =
sig
  (* A lookup callback resolving `(sectionOpt, key)` to a raw string value.
     `sectionOpt = NONE` refers to the active section; `SOME s` refers to
     an explicitly named section in `ExtendedInterpolation`. *)
  type lookup = string option * string -> string option

  (* Interpolation options governing syntax mode and resource bounds. *)
  type options = {
    mode : IniConfig.interpolation_mode,
    maxDepth : int,
    maxExpandedBytes : int,
    fallback : lookup option
  }

  (* Default `BasicInterpolation` options (`maxDepth = 10`, `maxExpandedBytes = 1048576`). *)
  val basicOptions : options

  (* Default `ExtendedInterpolation` options (`maxDepth = 10`, `maxExpandedBytes = 1048576`). *)
  val extendedOptions : options

  (* `optionsFromConfig cfg` derives interpolation options from `cfg`. *)
  val optionsFromConfig : IniConfig.config -> options

  (* `expand opts lookup {section, key, raw}` expands interpolation expressions
     inside `raw` within context `(section, key)`, tracking active recursion
     cycles and enforcing `maxDepth` and `maxExpandedBytes`.

     Raises: `IniPos.IniError` (`InterpolationCycle`, `InterpolationSyntax`,
     `InterpolationMissing`, or `Limit`).

     Example: `IniInterp.expand IniInterp.basicOptions (fn (_, "dir") => SOME "/opt" | _ => NONE) {section = "app", key = "bin", raw = "%(dir)s/rune"} = "/opt/rune"` *)
  val expand : options -> lookup -> {section : string, key : string, raw : string} -> string

  (* `escapeBasic s` doubles every `%` in `s` so it survives `BasicInterpolation` literally.

     Example: `IniInterp.escapeBasic "100% ok" = "100%% ok"` *)
  val escapeBasic : string -> string

  (* `escapeExtended s` doubles every `$` in `s` so it survives `ExtendedInterpolation` literally.

     Example: `IniInterp.escapeExtended "$HOME/bin" = "$$HOME/bin"` *)
  val escapeExtended : string -> string
end
```

### 5. `INI` (`lib/ini/ini_sig.sml`)

```sml
(* High-level multi-dialect INI data model, parsing, dialect-aware lookups,
   interpolation, typed getters, `lib/pretty` layout, `lib/json` bridge,
   diff/merge, and atomic file persistence.

   Preserves section order and multi-valued key order while supporting
   dialect-specific case folding, `[section "subsection"]`, Freedesktop
   localized keys `Key[locale]`, systemd empty-reset, Git typed values, and
   Python `BasicInterpolation` / `ExtendedInterpolation`.

   Area: INI *)
signature INI =
sig
  (* A logical section identifier (`Root` for entries before the first `[section]`,
     or `Section` with optional Git-style `subsection`). Pure `eqtype`. *)
  datatype section_key =
      Root
    | Section of {name : string, subsection : string option}

  (* A single key-value entry preserving its original key spelling, optional
     PHP array key suffix, raw value, and decoded value (`NONE` for valueless
     keys under `ValuelessAsNone`). Pure `eqtype`. *)
  type entry = {
    key : string,
    arrayKey : IniStream.array_key option,
    value : string option,
    rawValue : string option
  }

  (* A section paired with its ordered entries. Pure `eqtype`. *)
  type section = {
    header : section_key,
    entries : entry list
  }

  (* Policy mapping an INI document into `Json.value`. *)
  datatype json_multi_policy =
      JsonLastValue    (* Map each key to its last string value (or `Json.Null` if valueless). *)
    | JsonArrayOnMulti (* Emit a JSON string for single values and a JSON array for multi-values. *)
    | JsonAlwaysArray  (* Always emit a JSON array of values for every key. *)

  (* Semantic syntax roles for `lib/pretty`-annotated INI rendering. *)
  datatype role =
      SectionRole
    | SubsectionRole
    | KeyRole
    | DelimiterRole
    | ValueRole
    | CommentRole
    | PunctRole

  (* A parsed INI document retaining its active `IniConfig.config` semantics,
     ordered sections, and ordered entries. *)
  type document

  (* ---- Parsing & empty construction ---- *)

  (* `empty cfg` creates an empty INI document governed by `cfg`. *)
  val empty : IniConfig.config -> document

  (* `parse s` parses a UTF-8 INI document from `s` under `IniConfig.default`.

     Raises: `IniPos.IniError` on lexical, syntax, UTF-8, duplicate, or limit errors.

     Example: `Ini.get (Ini.parse "[db]\nhost = localhost\n", Ini.sec "db", "host") = SOME "localhost"` *)
  val parse : string -> document

  (* `parseWith cfg s` parses an INI document from `s` under `cfg`. *)
  val parseWith : IniConfig.config -> string -> document

  (* `parseBytes cfg bytes` parses an INI document from encoded `bytes`
     (auto-detecting UTF-8/UTF-16/UTF-32 BOM or using `cfg`'s encoding). *)
  val parseBytes : IniConfig.config -> Word8Vector.vector -> document

  (* `parseFile cfg path` reads and parses an INI document from `path`. *)
  val parseFile : IniConfig.config -> string -> document

  (* `configOf d` returns the `IniConfig.config` governing `d`. *)
  val configOf : document -> IniConfig.config

  (* ---- Section key helpers ---- *)

  (* `sec name` constructs `Section {name = name, subsection = NONE}`. *)
  val sec : string -> section_key

  (* `subsec (name, sub)` constructs `Section {name = name, subsection = SOME sub}`. *)
  val subsec : string * string -> section_key

  (* ---- Dialect-aware inspection & lookup ---- *)

  (* `sections d` returns all section keys in document order. *)
  val sections : document -> section_key list

  (* `toList d` returns every section and its ordered entries. *)
  val toList : document -> section list

  (* `hasSection (d, s)` is `true` iff section `s` exists in `d` (honoring `d`'s case rules). *)
  val hasSection : document * section_key -> bool

  (* `entries (d, s)` returns the ordered entries of section `s` (or `[]` if absent). *)
  val entries : document * section_key -> entry list

  (* `keys (d, s)` returns the distinct key names in section `s` in first-seen order. *)
  val keys : document * section_key -> string list

  (* `hasKey (d, s, k)` is `true` iff key `k` exists in section `s` (or `[DEFAULT]` if enabled). *)
  val hasKey : document * section_key * string -> bool

  (* `get (d, s, k)` returns the effective string value of `(s, k)` (last
     occurrence for multi-valued keys, consulting `[DEFAULT]` when enabled,
     and applying `IniInterp` when interpolation is enabled in `d`'s config).

     Raises: `IniPos.IniError` on interpolation cycle/syntax/missing errors. *)
  val get : document * section_key * string -> string option

  (* `getRaw (d, s, k)` returns the raw uninterpolated entry value (`SOME NONE`
     for a valueless key, `SOME (SOME v)` for a valued key, `NONE` if absent). *)
  val getRaw : document * section_key * string -> string option option

  (* `getAll (d, s, k)` returns every value bound to `(s, k)` in document order. *)
  val getAll : document * section_key * string -> string list

  (* `getOr (d, s, k, fallback)` returns `v` if `get (d, s, k) = SOME v`, else `fallback`. *)
  val getOr : document * section_key * string * string -> string

  (* `resolveWith opts d` returns a new document with every entry interpolated
     eagerly under `opts` (useful for freezing Python `Basic`/`Extended` configs). *)
  val resolveWith : IniInterp.options -> document -> document

  (* ---- Typed value getters (dialect-aware) ---- *)

  (* `getBool (d, s, k)` parses a boolean at `(s, k)`:
     - Freedesktop: strictly `"true"` / `"false"`;
     - Python / Git / Standard / PHP / systemd: case-insensitive
       `"true"`/`"yes"`/`"on"`/`"1"` and `"false"`/`"no"`/`"off"`/`"0"`
       (plus PHP `"none"` and Git empty string = `false`).

     Raises: `IniPos.IniError` (`TypeMismatch`) if present but not a valid boolean. *)
  val getBool : document * section_key * string -> bool option

  (* `getInt (d, s, k)` parses a signed decimal/hex/octal `int` at `(s, k)`.

     Raises: `IniPos.IniError` (`TypeMismatch`) if present but unparseable or out of range. *)
  val getInt : document * section_key * string -> int option

  (* `getIntInf (d, s, k)` parses an arbitrary-precision signed `IntInf.int`. *)
  val getIntInf : document * section_key * string -> IntInf.int option

  (* `getGitInt (d, s, k)` parses a Git integer with optional `k`/`m`/`g`
     (1024^1 / 1024^2 / 1024^3) unit suffix as `IntInf.int`. *)
  val getGitInt : document * section_key * string -> IntInf.int option

  (* `getReal (d, s, k)` parses an IEEE-754 floating-point number at `(s, k)`. *)
  val getReal : document * section_key * string -> real option

  (* `getList sep (d, s, k)` splits the value at `(s, k)` by separator `sep`
     (honoring `\<sep>` escape in `Freedesktop` mode and trimming items). *)
  val getList : char -> document * section_key * string -> string list option

  (* `getLocalized (d, s, k, locale)` performs Freedesktop Desktop Entry
     section 5 locale fallback (`lang_COUNTRY@MOD` -> `lang_COUNTRY` ->
     `lang@MOD` -> `lang` -> unlocalized `k`, stripping `.ENCODING`). *)
  val getLocalized : document * section_key * string * string -> string option

  (* ---- Pure functional document updates, merge & diff ---- *)

  (* `set (d, s, k, v)` sets `(s, k)` to `SOME v` (replacing existing entries for `k`). *)
  val set : document * section_key * string * string -> document

  (* `setAll (d, s, k, vs)` replaces all entries for `(s, k)` with multi-values `vs`. *)
  val setAll : document * section_key * string * string list -> document

  (* `add (d, s, k, v)` appends an entry `(k, SOME v)` to section `s`. *)
  val add : document * section_key * string * string -> document

  (* `remove (d, s, k)` removes every entry for key `k` in section `s`. *)
  val remove : document * section_key * string -> document

  (* `removeSection (d, s)` removes section `s` entirely. *)
  val removeSection : document * section_key -> document

  (* `merge (base, overlay)` merges `overlay` onto `base` (overlay sections and
     keys override or append according to `base`'s config). *)
  val merge : document * document -> document

  (* `diff (oldDoc, newDoc)` lists structural differences between two documents. *)
  datatype diff_entry =
      AddedSection of section_key
    | RemovedSection of section_key
    | AddedKey of section_key * string * string list
    | RemovedKey of section_key * string * string list
    | ChangedKey of section_key * string * string list * string list

  val diff : document * document -> diff_entry list

  (* ---- Encoding, atomic file writing & Pretty layout ---- *)

  (* `toString d` encodes `d` using `IniConfig.emitFor (IniConfig.dialectOf (configOf d))`. *)
  val toString : document -> string

  (* `toStringWith opts d` encodes `d` under explicit emission options `opts`. *)
  val toStringWith : IniConfig.emit_config -> document -> string

  (* `toBytes opts d` encodes `d` into bytes under `#encoding opts` (with optional BOM). *)
  val toBytes : IniConfig.emit_config -> document -> Word8Vector.vector

  (* `writeFile opts path d` atomically writes `d` to `path` via sibling temp
     file, `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : IniConfig.emit_config -> string -> document -> unit

  (* `toDoc opts d` constructs a syntax-annotated `Pretty.doc` for `d`. *)
  val toDoc : IniConfig.emit_config -> document -> role Pretty.doc

  (* `pretty width d` renders `d` laid out at column width `width`. *)
  val pretty : int -> document -> string

  (* `prettyWith opts width d` renders `d` under `opts` at width `width`. *)
  val prettyWith : IniConfig.emit_config -> int -> document -> string

  (* ---- Bidirectional `lib/json` bridge ---- *)

  (* `toJson policy d` converts `d` to a `Json.value` object mapping section
     names (with `"section.subsection"` for Git subsections and `""` for root)
     to key-value objects under `policy`. *)
  val toJson : json_multi_policy -> document -> Json.value

  (* `fromJson cfg j` constructs an `Ini.document` governed by `cfg` from a
     two-level `Json.Object` (section -> key -> scalar or array of scalars).

     Raises: `IniPos.IniError` (`Serialization`) if `j` is not a valid INI shape. *)
  val fromJson : IniConfig.config -> Json.value -> document

  (* ---- Deterministic equality & total ordering ---- *)

  (* `equal (a, b)` tests semantic document equality honoring `a`'s case rules. *)
  val equal : document * document -> bool

  (* `compare (a, b)` defines a deterministic total order over INI documents. *)
  val compare : document * document -> order
end
```

### 6. `INI_BUILD` (`lib/ini/ini_build_sig.sml`)

```sml
(* Validating SML '97 combinators for constructing INI documents guaranteed to
   serialize cleanly under a chosen dialect.

   Every combinator validates UTF-8 strings, dialect section/key naming rules,
   and duplicate policies eagerly.

   Area: INI *)
signature INI_BUILD =
sig
  (* An entry item fragment inside a section or root block. *)
  type item

  (* A top-level section or root block fragment. *)
  type block

  (* ---- Entry combinators ---- *)

  (* `entry (k, v)` creates a valued entry `k = v`. *)
  val entry : string * string -> item

  (* `optEntry (k, vo)` creates `k = v` when `vo = SOME v`, or omits it on `NONE`. *)
  val optEntry : string * string option -> item list

  (* `flag k` creates a valueless bare key `k` (or `k = true` in Git mode). *)
  val flag : string -> item

  (* `boolEntry (k, b)` formats `b` as `"true"` / `"false"`. *)
  val boolEntry : string * bool -> item

  (* `intEntry (k, n)` formats `n` in ASCII decimal (never SML `~`). *)
  val intEntry : string * int -> item

  (* `intInfEntry (k, n)` formats `n` in ASCII decimal. *)
  val intInfEntry : string * IntInf.int -> item

  (* `realEntry (k, x)` formats finite `x` in ASCII decimal (never SML `~`). *)
  val realEntry : string * real -> item

  (* `listEntry sep (k, xs)` joins `xs` with separator `sep` (escaping `sep`
     in Freedesktop mode). *)
  val listEntry : char -> string * string list -> item

  (* `localizedEntry (k, locale, v)` builds a Freedesktop localized key `k[locale] = v`. *)
  val localizedEntry : string * string * string -> item

  (* `arrayPushEntry (k, v)` builds a PHP `k[] = v` entry. *)
  val arrayPushEntry : string * string -> item

  (* `arrayAssocEntry (k, sub, v)` builds a PHP `k[sub] = v` entry. *)
  val arrayAssocEntry : string * string * string -> item

  (* `comment text` attaches a standalone comment line (preserved by `toDoc`). *)
  val comment : string -> item

  (* `blank` inserts a blank separator line (preserved by `toDoc`). *)
  val blank : item

  (* ---- Block & document combinators ---- *)

  (* `root items` constructs root-level entries appearing before any `[section]`. *)
  val root : item list -> block

  (* `section (name, items)` constructs a `[name]` section block. *)
  val section : string * item list -> block

  (* `subsection (name, sub, items)` constructs a Git `[name "sub"]` section block. *)
  val subsection : string * string * item list -> block

  (* `sectionComment text` inserts a standalone top-level comment block. *)
  val sectionComment : string -> block

  (* `build cfg blocks` validates and compiles `blocks` into an `Ini.document`
     under `cfg`.

     Raises: `IniPos.IniError` on invalid section/key names, UTF-8 errors, or
     policy violations under `cfg`.

     Example: `Ini.get (IniBuild.build IniConfig.default [IniBuild.section ("app", [IniBuild.entry ("name", "rune"), IniBuild.intEntry ("port", 8080)])], Ini.sec "app", "port") = SOME "8080"` *)
  val build : IniConfig.config -> block list -> Ini.document

  (* `render opts blocks` validates and renders `blocks` directly as an INI
     string preserving `comment` and `blank` items. *)
  val render : IniConfig.emit_config -> block list -> string
end
```

### 7. `INI_PATH` (`lib/ini/ini_path_sig.sml`)

```sml
(* Structured path expressions for addressing root keys, sections, Git
   subsections, keys, and multi-valued entry occurrences in INI documents,
   with RFC 6901 JSON Pointer interoperability.

   Area: INI *)
signature INI_PATH =
sig
  (* A concrete or indexed target inside an INI document. Pure `eqtype`. *)
  datatype target =
      DocRoot
    | SectionTarget of Ini.section_key
    | KeyTarget of Ini.section_key * string
    | IndexTarget of Ini.section_key * string * int

  (* A compiled INI path. Pure `eqtype`. *)
  type path

  (* The document root path (`""`). *)
  val root : path

  (* `section s` targets section `s`. *)
  val section : Ini.section_key -> path

  (* `key (s, k)` targets key `k` in section `s`. *)
  val key : Ini.section_key * string -> path

  (* `index (s, k, i)` targets occurrence `i` (0-based, or negative from end)
     of multi-valued key `k` in section `s`. *)
  val index : Ini.section_key * string * int -> path

  (* `targetOf p` exposes the structured `target` of `p`. *)
  val targetOf : path -> target

  (* `equal (a, b)` tests structural path equality. *)
  val equal : path * path -> bool

  (* `parse s` parses native INI path syntax:
     - `""` -> `DocRoot`
     - `"[db]"` or `"db"` -> `SectionTarget (Section {name="db", subsection=NONE})`
     - `"[remote \"origin\"]"` -> `SectionTarget (Section {name="remote", subsection=SOME "origin"})`
     - `".root_key"` -> `KeyTarget (Root, "root_key")`
     - `"db.host"` -> `KeyTarget (Section {name="db", subsection=NONE}, "host")`
     - `"remote.\"origin\".fetch[0]"` -> `IndexTarget (..., "fetch", 0)`

     Raises: `IniPos.IniError` (`Path`) on malformed path syntax.

     Example: `IniPath.toString (IniPath.parse "db.host") = "db.host"` *)
  val parse : string -> path

  (* `toString p` renders `p` in canonical INI path syntax. *)
  val toString : path -> string

  (* `parseJsonPointer s` parses an RFC 6901 JSON Pointer (`""`, `"/db"`,
     `"/db/host"`, `"/remote.origin/fetch/0"`, `"/~1key"`).

     Raises: `IniPos.IniError` (`Path`) on malformed JSON Pointer. *)
  val parseJsonPointer : string -> path

  (* `toJsonPointer p` renders `p` as an RFC 6901 JSON Pointer. *)
  val toJsonPointer : path -> string

  (* `get (p, d)` evaluates `p` against `d`, returning the targeted string value
     (or `NONE` if `p` points to a section/root or is absent). *)
  val get : path * Ini.document -> string option

  (* `getAll (p, d)` returns all string values matched by `p` in `d`. *)
  val getAll : path * Ini.document -> string list

  (* `exists (p, d)` is `true` iff `p` resolves to an existing section, key, or
     occurrence in `d`. *)
  val exists : path * Ini.document -> bool
end
```

### 8. `INI_DOC` (`lib/ini/ini_doc_sig.sml`)

```sml
(* Lossless dual physical/logical span-preserving Concrete Syntax Tree (CST) for
   minimal-diff updates of real-world INI files across all supported dialects.

   Untouched sections, entries, comments (file banner, section header, inline,
   footer, and disabled `# key = val` / `; key = val` lines), blank lines,
   indentation, `=` vs `:` delimiters, column alignment, quote styles,
   multi-line continuations, split sections, BOMs, character encodings, and
   CRLF/LF line endings re-emit byte-for-byte verbatim:
   `IniDoc.toString (IniDoc.parse s) = s` and
   `IniDoc.toBytes (IniDoc.parseBytes cfg b) = b`.

   Area: INI *)
signature INI_DOC =
sig
  (* An immutable lossless CST for an INI document. *)
  type doc

  (* Diff summary reporting how much of the original source stayed verbatim. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenItems : int,
    insertedItems : int,
    deletedItems : int
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a lossless CST from UTF-8 string `s` under `IniConfig.default`.

     Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

     Raises: `IniPos.IniError` on lexical, syntax, UTF-8, duplicate, or limit errors.

     Example: `let val s = "; header\n[db]\nhost = localhost  ; local\n" in IniDoc.toString (IniDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a lossless CST from `s` under `cfg`. *)
  val parseWith : IniConfig.config -> string -> doc

  (* `parseBytes cfg bytes` parses a lossless CST from encoded `bytes`,
     recording the detected `Encoding.scheme` and BOM for lossless `toBytes`. *)
  val parseBytes : IniConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses a lossless CST from `path`. *)
  val parseFile : IniConfig.config -> string -> doc

  (* `fromDocument opts d` constructs a fresh `doc` formatted according to `opts`. *)
  val fromDocument : IniConfig.emit_config -> Ini.document -> doc

  (* ---- Projection & querying ---- *)

  (* `toDocument d` projects `d` into a resolved `Ini.document`. *)
  val toDocument : doc -> Ini.document

  (* `configOf d` returns the active `IniConfig.config` of `d`. *)
  val configOf : doc -> IniConfig.config

  (* `encodingOf d` returns the preserved `(scheme, hasBom)` metadata of `d`. *)
  val encodingOf : doc -> {scheme : Encoding.scheme, hasBom : bool}

  (* `lineEndingOf d` returns the detected dominant line ending (`"\n"` or `"\r\n"`). *)
  val lineEndingOf : doc -> string

  (* `get (d, p)` returns the resolved string value at `p`, or `NONE`. *)
  val get : doc * IniPath.path -> string option

  (* `getAll (d, p)` returns all values matched by `p` in document order. *)
  val getAll : doc * IniPath.path -> string list

  (* `exists (d, p)` is `true` iff `p` resolves to an existing section/key/index in `d`. *)
  val exists : doc * IniPath.path -> bool

  (* `sections d` returns logical section keys in first-seen physical order. *)
  val sections : doc -> Ini.section_key list

  (* `keys (d, s)` returns key names in section `s` in physical order. *)
  val keys : doc * Ini.section_key -> string list

  (* ---- Surgical minimal-diff updates ---- *)

  (* `set (d, s, k, v)` updates key `k` in section `s` to `v` in place
     (preserving key casing, delimiter, alignment spacing, compatible quoting,
     and inline comment), creating key `k` (and section `s` if absent) with
     matching local style when not present. *)
  val set : doc * Ini.section_key * string * string -> doc

  (* `setRaw (d, s, k, rawVal)` updates `(s, k)` with verbatim raw value text
     `rawVal` without re-quoting or re-escaping. *)
  val setRaw : doc * Ini.section_key * string * string -> doc

  (* `setAt (d, p, v)` updates the key or specific multi-valued occurrence at `p`. *)
  val setAt : doc * IniPath.path * string -> doc

  (* `modify (d, s, k, f)` replaces the existing value `v` of `(s, k)` with `f v`. *)
  val modify : doc * Ini.section_key * string * (string -> string) -> doc

  (* `setAll (d, s, k, vs)` sets multi-valued key `(s, k)` to `vs`, updating
     existing occurrences in place, appending extras, or removing surplus ones. *)
  val setAll : doc * Ini.section_key * string * string list -> doc

  (* `addEntry (d, s, k, v)` appends a new `k = v` entry to section `s`
     (ideal for Git multi-values and systemd directives). *)
  val addEntry : doc * Ini.section_key * string * string -> doc

  (* `delete (d, p)` deletes the targeted entry occurrence, key, or section at `p`. *)
  val delete : doc * IniPath.path -> doc

  (* `deleteAll (d, s, k)` deletes every occurrence of key `k` in section `s`. *)
  val deleteAll : doc * Ini.section_key * string -> doc

  (* `insertBefore (d, s, existingKey, newKey, v)` inserts `newKey = v` directly
     before `existingKey` inside section `s`. *)
  val insertBefore : doc * Ini.section_key * string * string * string -> doc

  (* `insertAfter (d, s, existingKey, newKey, v)` inserts `newKey = v` directly
     after `existingKey` inside section `s`. *)
  val insertAfter : doc * Ini.section_key * string * string * string -> doc

  (* `renameKey (d, s, oldKey, newKey)` renames `oldKey` to `newKey` in place
     without disturbing its delimiter, spacing, value, or comments. *)
  val renameKey : doc * Ini.section_key * string * string -> doc

  (* `ensureSection (d, s)` ensures section `s` exists, appending it cleanly at
     EOF if absent. *)
  val ensureSection : doc * Ini.section_key -> doc

  (* `deleteSection (d, s)` deletes all physical blocks of section `s`. *)
  val deleteSection : doc * Ini.section_key -> doc

  (* `renameSection (d, oldSec, newSec)` renames section header `oldSec` to
     `newSec` in place while keeping its body and comments verbatim. *)
  val renameSection : doc * Ini.section_key * Ini.section_key -> doc

  (* ---- Comment & disabled-entry (`# key = val`) updates ---- *)

  (* `headerComment (d, p)` returns the comment block immediately preceding `p`. *)
  val headerComment : doc * IniPath.path -> string option

  (* `setHeaderComment (d, p, c)` sets or removes the comment block above `p`. *)
  val setHeaderComment : doc * IniPath.path * string option -> doc

  (* `inlineComment (d, p)` returns the trailing inline comment on `p`'s line. *)
  val inlineComment : doc * IniPath.path -> string option

  (* `setInlineComment (d, p, c)` sets or removes the trailing inline comment on `p`. *)
  val setInlineComment : doc * IniPath.path * string option -> doc

  (* `footerComment d` returns the trailing file-footer comment block of `d`. *)
  val footerComment : doc -> string option

  (* `setFooterComment (d, c)` sets or removes the trailing file-footer comment. *)
  val setFooterComment : doc * string option -> doc

  (* `commentOutKey (d, s, k)` comments out active key `k` in section `s` in
     place using the dialect's comment prefix, preserving value and alignment. *)
  val commentOutKey : doc * Ini.section_key * string -> doc

  (* `uncommentKey (d, s, k, newValOpt)` locates a disabled commented-out entry
     for `k` (e.g. `; memory_limit = 128M`) in section `s`, uncomments it in
     place, and optionally updates its value to `v` if `newValOpt = SOME v`.
     Raises `IniPos.IniError` (`Patch`) if neither active nor commented `k` exists. *)
  val uncommentKey : doc * Ini.section_key * string * string option -> doc

  (* ---- Rendering & atomic file persistence ---- *)

  (* `toString d` renders `d` as UTF-8 text, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` in its preserved `Encoding.scheme` and BOM setting. *)
  val toBytes : doc -> Word8Vector.vector

  (* `diffStats d` reports preserved-vs-rewritten byte and item counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* `writeFile path d` atomically writes `toBytes d` to `path` via sibling
     temp file, `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` reads `path` via `parseFile cfg`, applies pure
     edit `f`, and atomically writes back only if modified. *)
  val updateFile : IniConfig.config -> string -> (doc -> doc) -> diff_stats
end
```

### 9. `INI_CURSOR` (`lib/ini/ini_cursor_sig.sml`)

```sml
(* Pure functional Huet zipper over `IniDoc.doc`.

   Provides O(1) parent, child, and sibling navigation across root, sections,
   and entries together with local lossless CST edits without mutable pointers,
   mirroring `XmlCursor`, `YamlCursor`, `TomlCursor`, `JsonCursor`,
   `MarkdownCursor`, and `Asn1Cursor`.

   Area: INI *)
signature INI_CURSOR =
sig
  (* What syntactic node a cursor is currently focused on. Pure `eqtype`. *)
  datatype focus =
      FocusDoc
    | FocusSection of Ini.section_key
    | FocusEntry of {
        section : Ini.section_key,
        key : string,
        occurrence : int,
        value : string option
      }

  (* A pure cursor focused on the document, a section, or an entry in `IniDoc.doc`. *)
  type cursor

  (* `fromDoc d` focuses on the document root of `d`. *)
  val fromDoc : IniDoc.doc -> cursor

  (* ---- Focus inspection ---- *)

  (* `currentFocus c` describes the focused document, section, or entry. *)
  val currentFocus : cursor -> focus

  (* `currentSection c` returns `SOME s` when focused on section `s` or an entry in `s`. *)
  val currentSection : cursor -> Ini.section_key option

  (* `currentKey c` returns `SOME k` when focused on an entry with key `k`. *)
  val currentKey : cursor -> string option

  (* `currentValue c` returns `SOME v` when focused on a valued entry. *)
  val currentValue : cursor -> string option

  (* `path c` returns the concrete `IniPath.path` from root to `c`. *)
  val path : cursor -> IniPath.path

  (* ---- O(1) navigation ---- *)

  (* `parent c` moves up from entry -> section -> document, or `NONE` at root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the document root. *)
  val root : cursor -> cursor

  (* `downSection (c, s)` moves from document root to section `s`. *)
  val downSection : cursor * Ini.section_key -> cursor option

  (* `downKey (c, k)` moves from a section to the first occurrence of key `k`. *)
  val downKey : cursor * string -> cursor option

  (* `downKeyAt (c, k, idx)` moves from a section to occurrence `idx` of key `k`. *)
  val downKeyAt : cursor * string * int -> cursor option

  (* `firstChild c` moves to the first section (from doc) or first entry (from section). *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last section (from doc) or last entry (from section). *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling section or entry. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling section or entry. *)
  val prevSibling : cursor -> cursor option

  (* `children c` lists cursors for every direct child of `c` in document order. *)
  val children : cursor -> cursor list

  (* ---- Local lossless CST edits & zip-back ---- *)

  (* `replaceValue v c` updates the focused entry's value to `v` in place,
     preserving delimiter, alignment, and inline comment. *)
  val replaceValue : string -> cursor -> cursor

  (* `modifyValue f c` applies `f` to the focused entry's string value. *)
  val modifyValue : (string -> string) -> cursor -> cursor

  (* `delete c` removes the focused entry or section and focuses on its parent
     (or `NONE` if deleting the document root). *)
  val delete : cursor -> cursor option

  (* `insertAfterEntry (k, v) c` inserts `k = v` immediately after the focused entry. *)
  val insertAfterEntry : string * string -> cursor -> cursor

  (* `insertBeforeEntry (k, v) c` inserts `k = v` immediately before the focused entry. *)
  val insertBeforeEntry : string * string -> cursor -> cursor

  (* `commentOut c` comments out the focused entry in place. *)
  val commentOut : cursor -> cursor

  (* `setHeaderComment opt c` sets or removes the header comment above `c`. *)
  val setHeaderComment : string option -> cursor -> cursor

  (* `setInlineComment opt c` sets or removes the inline comment on `c`. *)
  val setInlineComment : string option -> cursor -> cursor

  (* `toDoc c` zips `c` back to the root and returns the updated lossless `IniDoc.doc`. *)
  val toDoc : cursor -> IniDoc.doc
end
```

---

## Testing, Conformance, Differential Oracles & Security Hardening

Verification is structured in five layers integrated directly into Rune's test
runner (`bin/rune-test`, `make test-lib`, `bin/rune-external iniconf`, and
`make check`):

### 1. Embedded Offline Multi-Dialect, Interpolation & Lossless-Update Suites (`tests/lib/ini/`)

Built on `lib/test/unit` and registered in `tests/runner/tools.sml` (always
offline, zero network dependency):

- `tests/lib/ini/dialects_suite.sml`: complete matrix covering all nine
  `IniConfig` presets (`default`, `strict`, `python`, `git`, `freedesktop`,
  `systemd`, `php`, `windows`, `editorconfig`), Git `[sec "sub\"sub"]` +
  partial quoting + `k`/`m`/`g` integers, Freedesktop section 5 locale
  fallback (`lang_COUNTRY.ENC@MOD` -> base), `;`-lists with `\;`, systemd
  comment-interleaved `\` continuations + empty `Key=` resets, PHP `key[]`/
  `key[sub]` & typed booleans, Windows UTF-16LE/Windows-1252 BOM decoding, and
  EditorConfig `[[a-z]*.{sml,mlb}]` last-`]` glob headers.
- `tests/lib/ini/interp_suite.sml`: `BasicInterpolation` (`%(key)s`, `%%`),
  `ExtendedInterpolation` (`${sec:key}`, `${key}`, `$$`), `[DEFAULT]`
  fallback, custom fallback hooks, direct & indirect cycle rejection, syntax
  error diagnostics, depth cap, and expanded-byte cap.
- `tests/lib/ini/update_suite.sml`: real-world minimal-diff golden tests over
  realistic commented configuration files -- `.gitconfig` (split sections,
  `[remote "origin"]` multi-values, tab indentation, inline comments),
  `setup.cfg` (Python indented multi-line `install_requires`, `[options]`),
  `php.ini` (commented-out `; memory_limit = 128M` toggled via `uncommentKey`
  and `commentOutKey`!), `rune.desktop` (Freedesktop localized entries and
  `;`-lists), `rune.service` (systemd `ExecStart=` multi-values),
  `.editorconfig` (glob headers + UTF-8 BOM), and legacy **UTF-16LE CRLF
  Windows `.ini`** -- asserting exact byte diffs, `diffStats`, encoding/BOM
  preservation, `IniCursor` zipper edits, and atomic `IniDoc.updateFile`.
- `tests/lib/ini/combinators.sml`: `IniBuild` eager validation, `Ini.toDoc` /
  `Ini.pretty` semantic `role` annotations, `Ini.toJson` / `Ini.fromJson`
  across all `json_multi_policy` modes, `Ini.merge` / `Ini.diff`, `IniPath`
  native + RFC 6901 queries, `IniCursor` $O(1)$ navigation, and `IniStream`
  pull/push/writer parity.

### 2. Property-Based Laws (`tests/lib/ini/props.sml` over `lib/test/property`)

1. **Multi-Dialect Parse/Emit Round-Trip Law:** For randomly generated valid
   sections, keys, multi-values, and Unicode strings (including `#`, `;`, `=`,
   `:`, quotes, backslashes, leading/trailing spaces), `Ini.equal (Ini.parseWith
   cfg (Ini.toStringWith emitOpts d), d)` holds across `standard`, `python`,
   `git`, `freedesktop`, and `windows`.
2. **1-Byte Chunk-Boundary Push Invariance Law:** Splitting any valid UTF-8,
   UTF-8-BOM, UTF-16LE, or Windows-1252 INI input (including multi-line
   continuations, CRLF, and comments) at 1-byte, 2-byte, 3-byte, and random
   chunk boundaries through `IniStream.feed` yields the exact same
   `(event * span)` sequence as whole-buffer parsing.
3. **Lossless Zero-Edit Identity Law:** For every valid generated commented
   multi-section INI input `s` (and UTF-16LE/BOM byte vector `b`),
   `IniDoc.toString (IniDoc.parseWith cfg s) = s` and
   `IniDoc.toBytes (IniDoc.parseBytes cfg b) = b` byte-for-byte.
4. **Minimal-Diff Preservation Law:** Updating a single key in a generated
   multi-section commented INI file leaves every untouched section verbatim in
   `diffStats` AND re-parses to the exact updated `Ini.document`.
5. **Cursor-Doc Equivalence Law:**
   `IniDoc.toString (IniCursor.toDoc (IniCursor.replaceValue v c))` equals
   `IniDoc.toString (IniDoc.setAt (d, IniCursor.path c, v))`.
6. **Interpolation Escape & Cycle Safety Law:** For every string `s`,
   `IniInterp.expand basicOptions emptyLookup {raw = escapeBasic s, ...} = s`
   and `IniInterp.expand extendedOptions emptyLookup {raw = escapeExtended s, ...} = s`;
   generated cyclic graphs always terminate with `InterpolationCycle`.

### 3. External Conformance Suites & Five Live Host Oracles (`bin/rune-external iniconf`)

Implemented in pure SML in `tests/runner/iniconf.sml` and registered in
`tests/runner/external-main.sml` (matching `tomlconf`, `yamlconf`, `jsonconf`,
and `asn1conf`):

1. **External Corpora (`--inih DIR`, `--go-ini DIR`, `--editorconfig DIR`,
   `--configupdater DIR`, or auto-discovered under `/tmp/opencode/`):**
   - **`benhoyt/inih` (`tests/*.ini`):** parses every valid and invalid test
     file against upstream baselines, plus CST zero-edit identity and 1-byte
     push invariance;
   - **`go-ini/ini` (`testdata/*.ini`):** parses real-world multi-section,
     quoted, multi-line, and UTF-8 BOM fixtures;
   - **`editorconfig/editorconfig-core-test`:** verifies glob `[...]` header
     parsing, `#`/`;` comments, `root = true`, and BOM handling;
   - **Bundled upstream vectors** from CPython `test_configparser.py`, Git
     `t1300-config.sh`, GLib `glib/tests/keyfile.c`, `systemd`
     `test-conf-parser.c`, and `pyscaffold/configupdater` (run in both default
     and `--no-oracle` modes!).
2. **Five Live Pre-Installed Host Oracles (always active unless `--no-oracle`):**
   - **Python 3.12.3 `configparser`:** differential parse + `BasicInterpolation`
     + `ExtendedInterpolation` + `[DEFAULT]` + indented continuations +
     `allow_no_value` + strict invalid rejections;
   - **Git 2.43.0 `git config`:** differential `--list --null`, `--get-all`,
     `--type=bool`, `--type=int`, `[sec "sub"]`, partial quoting, `\`
     continuations, AND live surgical edit equivalence against `git config
     --file ... key val`;
   - **GLib 2.80.0 `GKeyFile` (via Python `gi`):** differential strict group
     validation, `\s\n\t\r\\` unescaping, `;`-separated list decoding, and
     localized `Key[locale]` fallback across complex locale tags;
   - **PHP 8.3.6 `parse_ini_string`:** differential `INI_SCANNER_RAW` &
     `INI_SCANNER_TYPED`, `;` inline comments, multi-line double quotes, and
     `key[]`/`key[sub]` arrays;
   - **Python `iniconfig`:** differential `pytest.ini` / `setup.cfg` parsing.
3. **Optional Auto-Detected Oracles (clean `SKIP` when absent):**
   `systemd-analyze verify`, `desktop-file-validate`, `crudini`, and Python
   `configupdater`.
4. **Deterministic `--no-oracle` Mode:** Runs all bundled multi-dialect
   vectors, CST zero-edit identity checks, 1-byte push invariance checks, and
   surgical diff goldens with zero external processes or network access.

### 4. Adversarial Security & Bounded-Memory Proofs (`M11`)

Wired into `tests/runner/tools.sml` under `make test-lib` with hard VM heap
caps (`--heap-size 16777216 --heap-limit 16777216`):

- **`ini/@bomb-bound` (`tests/runner/ini-bomb-bound.sml`):** Proves eight
  adversarial attack classes are cleanly rejected with `IniPos.IniError`
  (`Limit` / `InterpolationCycle` / `Utf8` / `Encoding` / `Syntax`) without OOM
  inside 16 MiB:
  1. **Exponential `BasicInterpolation` bomb** (`k0 = "AAAA..."`, `k1 = %(k0)s%(k0)s`, ..., `k25`),
  2. **Exponential `ExtendedInterpolation` bomb** (`${a:k0}${a:k0}` across sections),
  3. **Direct & indirect interpolation cycles** (`a -> b -> c -> a`),
  4. **Deep interpolation chain exceeding `maxInterpolationDepth`**,
  5. **Giant single-line / giant multi-line continuation bomb** exceeding `maxLineBytes` / `maxValueBytes` / `maxContinuationLines`,
  6. **Section & entry count flood** exceeding `maxSections` / `maxEntries`,
  7. **Malformed UTF-8, lone UTF-16 surrogates & truncated BOM attacks**,
  8. **Unclosed multi-line quoted string & oversized header DoS**.
- **`ini/@stream-bound` (`tests/runner/ini-stream-bound.sml`):** Streams
  >= 256 MiB of multi-section INI (> 4,000,000 events) through
  `IniStream.fromChunks` + `IniStream.fold` inside a hard 16 MiB VM heap,
  proving $O(\text{line})$ constant live memory and 63-bit byte offsets above
  256 MiB.

### 5. Benchmarks & Three Standalone `RuneOnly` Examples (`M12`)

- **Benchmarks (`tests/lib/ini/bench.sml`, `-O2 --count`):**
  Measures instructions, allocated bytes, allocated objects, and CST
  preservation ratio across four workloads: (a) streaming `IniStream.fold` on a
  5 MiB multi-section INI file, (b) `Ini.parseWith IniConfig.git` + `toString`
  on a 1 MiB `.gitconfig`-shaped file, (c) `Ini.resolveWith` interpolation
  throughput, and (d) `IniDoc` surgical 1-key update + `uncommentKey` on a
  10,000-line commented `php.ini`-shaped file (> 99% preserved bytes).
- **Three standalone examples under `examples/ini/`** (registered in
  `tests/runner/exampleprojects.sml` with `gate = RuneOnly`):
  1. **`examples/ini/inspect_and_convert.build` (`inspect_and_convert.sml`):**
     Parses Python (`ExtendedInterpolation`), Git (`[remote "origin"]`), and
     Freedesktop (`.desktop` localized keys + `;`-lists) configs, renders
     syntax-annotated `Pretty.doc` output (`Ini.toDoc`), and exports to
     `lib/json`.
  2. **`examples/ini/gitconfig_and_desktop_updater.build`
     (`gitconfig_and_desktop_updater.sml`):**
     Demonstrates real-world surgical lossless updates on commented `.gitconfig`,
     `php.ini` (including `uncommentKey` / `commentOutKey`), and `.desktop`
     files via `IniDoc`, `IniPath`, and `IniCursor`, printing `diffStats` and
     the minimal diff.
  3. **`examples/ini/stream_filter.build` (`stream_filter.sml`):**
     Constant-memory streaming section filter and dialect converter over a
     large INI stream using `IniStream.fromBinStream` and
     `IniStream.writerToTextStream`.

---

## Milestones & Completion Gates (`M1`-`M13`)

### M1: `lib/ini` Scaffold, `IniPos` & `IniConfig`

- **Scope:** Create `lib/ini/{README.md, library.build}`, `ini_pos{_sig,}.sml`,
  and `ini_config{_sig,}.sml` with all nine dialect presets (`default`,
  `standard`, `strict`, `python`, `git`, `freedesktop`, `systemd`, `php`,
  `windows`, `editorconfig`), all `with*` modifiers, accessors, `emit_config`,
  and `limits`.
- **Pitfalls:** Ensure `IniConfig.config` is genuinely opaque in `INI_CONFIG`,
  all preset defaults match the Dialect Specification Matrix exactly (notably
  Git's case-insensitive section/key + case-sensitive subsection, Freedesktop's
  `#`-only comments, and EditorConfig's last-`]` glob headers), and every
  signature stays pure 7-bit ASCII with complete `runedoc` comments.
- **Gate:** `bin/rune --library ini` compiles cleanly; `bin/runedoc --lint
  lib/ini/*.sml` passes.

### M2: Encoding/BOM Input Adapter (`ini_input.sml`) & Dialect-Aware Lexer (`ini_lexer.sml`)

- **Scope:** Implement `ini_input.sml` (streaming BOM sniffing + incremental
  decoding over `lib/encoding` `Encoding.decodeChunk` + strict UTF-8 fast path
  over `lib/unicode` `Utf8`, tracking 63-bit byte offsets, line/column, and
  detected CRLF vs LF) and `ini_lexer.sml` (section headers under all four
  `section_syntax` modes, key/delimiter/value scanning, full-line and
  quote-aware inline comments, all five `quote_mode` decoders, all four
  `multiline_mode` continuations, and PHP `key[]`/`key[sub]` splitting).
- **Pitfalls:**
  - EditorConfig `[[a-z]*.sml]` must scan to the **last** `]` before trailing
    whitespace, never the first `]`.
  - Git `[remote "a\"b]c"]` must respect `\"` and `\\` inside the subsection
    quotes and forbid raw newlines inside subsection names.
  - `systemd` `\` continuations must skip full-line `#`/`;` comments appearing
    between continued lines without ending the entry.
  - Python indented continuations with `allowEmptyLines = true` must trim
    trailing blank lines at the end of the value while preserving internal
    blank lines (`"\n\n"`).
  - Never strip `#` or `;` inside quoted values or when `inlineCommentMode =
    NoInlineComments` (critical for Freedesktop `;`-lists and `#rrggbb` colors).
- **Gate:** Lexer and encoding unit tests pass with zero warnings under
  `RUNE_LINT=2`.

### M3: `IniStream` Pull Reader, Pure 1-Byte Push Decoder & Streaming Writer

- **Scope:** Implement `ini_parser.sml` and `ini_stream{_sig,}.sml`: pull
  reader (`fromString`, `fromSubstring`, `fromBytes`, `fromBinStream`,
  `fromTextStream`, `fromChunks`, `next`, `fold`, `app`, `toList`), pure
  incremental `pushDecoder`/`feed`/`finishPush`, optional `Comment`/`BlankLine`
  events, and symmetric streaming writer (`writerToSink`, `writerToTextStream`,
  `writerToBinStream`, `writeEvent`, `finishWriter`).
- **Pitfalls:** Chunk boundaries splitting a 2/3/4-byte BOM, UTF-16 code units,
  multi-byte UTF-8 sequences, `\r\n`, `\` continuation + newline, or a multi-line
  indented/quoted value across 1-byte `feed` slices must produce byte-identical
  events and spans to whole-buffer parsing.
- **Gate:** Streaming pull/push/writer tests + 1-byte chunk invariance tests
  across UTF-8, UTF-8-BOM, UTF-16LE, and Windows-1252 pass.

### M4: `IniInterp` & `Ini` Core Data Model, Dialect Lookups & `lib/json` Bridge

- **Scope:** Implement `ini_interp{_sig,}.sml` (`BasicInterpolation`,
  `ExtendedInterpolation`, cycle stack, `maxDepth`, `maxExpandedBytes`,
  `escapeBasic`, `escapeExtended`) and the parsing/lookup/merge/diff/JSON halves
  of `ini{_sig,}.sml`: `empty`, `parse*`, `sections`, `entries`, `get`,
  `getRaw`, `getAll`, `getOr`, `resolveWith`, `getBool`, `getInt`, `getIntInf`,
  `getGitInt`, `getReal`, `getList`, `getLocalized` (Freedesktop section 5),
  `set`/`setAll`/`add`/`remove`/`removeSection`, `merge`, `diff`, `toJson`,
  `fromJson`, `equal`, and `compare`.
- **Pitfalls:**
  - Case normalization must match the configured `case_mode` separately for
    section name, subsection name, and key name (never folding Git subsections!).
  - Python `[DEFAULT]` fallback must supply defaults to every section without
    listing `DEFAULT` as a regular section in `get` ambiguity, and `DEFAULT`
    must participate in interpolation lookup.
  - Systemd `Key=` empty reset must clear prior values of `Key` in the current
    section while preserving later `Key=val` additions.
  - Freedesktop `getLocalized` must strip `.ENCODING` before trying
    `lang_COUNTRY@MOD` -> `lang_COUNTRY` -> `lang@MOD` -> `lang` -> unlocalized.
- **Gate:** `tests/lib/ini/dialects_suite.sml` and `tests/lib/ini/interp_suite.sml`
  pass.

### M5: Dialect-Aware Emitter, `Pretty.doc`, Atomic `writeFile` & `IniBuild`

- **Scope:** Implement `ini_emitter.sml`, `Ini.toString`/`toStringWith`/
  `toBytes`/`writeFile` (atomic sibling temp + `Posix.IO.fsync` +
  `OS.FileSys.rename`), `Ini.toDoc`/`pretty`/`prettyWith` over `lib/pretty`
  with semantic `role` annotations, and `ini_build{_sig,}.sml`.
- **Pitfalls:**
  - Emit root entries *before* the first `[section]` header; reject root entries
    when emitting `python`/`git`/`freedesktop`/`systemd` dialects where root
    keys are illegal.
  - Escape leading/trailing whitespace and newlines properly per dialect
    (e.g., Freedesktop `\s`/`\n`/`\t`/`\r`/`\\`, Git `"..."` + `\"`/`\\`,
    Python indented multi-line continuation).
  - Never emit SML `~` for negative numbers in `IniBuild.intEntry` /
    `intInfEntry` / `realEntry`.
- **Gate:** `tests/lib/ini/combinators.sml` and multi-dialect round-trip tests
  pass.

### M6: `IniDoc` Dual Physical/Logical Lossless CST Read Layer

- **Scope:** Implement `ini_cst.sml` and the parse/read/identity projection
  surface of `ini_doc{_sig,}.sml`. Capture exact byte spans for BOM, encoding,
  CRLF/LF, file banner/footer trivia, root entries, every physical section block
  (including physically split sections with the same logical key), header inline
  comments, key spans, delimiter & alignment whitespace spans, value spans
  (including multi-line continuations), entry inline comments, and recognized
  commented-out `# key = val` / `; key = val` lines.
- **Pitfalls:** Preserve original files with or without a final trailing newline
  at EOF, mixed `\r\n`/`\n` lines, UTF-16LE/Windows-1252 bytes, and split
  sections verbatim so `toString (parseWith cfg s) = s` and
  `toBytes (parseBytes cfg b) = b` hold unconditionally.
- **Gate:** Zero-edit byte identity verified across all nine dialects, legacy
  UTF-16LE/Windows-1252 files, CRLF files, and tricky comment layouts.

### M7: `IniPath` & `IniDoc` Surgical Minimal-Diff Updates + Atomic File I/O

- **Scope:** Implement `ini_path{_sig,}.sml` (native section/subsection/key/
  index syntax + RFC 6901 JSON Pointer) and complete `ini_doc.sml`: `set`,
  `setRaw`, `setAt`, `modify`, `setAll`, `addEntry`, `delete`, `deleteAll`,
  `insertBefore`, `insertAfter`, `renameKey`, `ensureSection`, `deleteSection`,
  `renameSection`, header/inline/footer comment getters & setters,
  `commentOutKey`, `uncommentKey`, `diffStats`, and atomic `writeFile` /
  `updateFile`.
- **Pitfalls:**
  - Inserting a new key into an existing `[section]` must place it directly
    after the last active entry of that section (before trailing blank lines
    preceding the next `[other]` header) and inherit the section's indentation,
    delimiter (`=` vs `:`), spacing around the delimiter, and line ending.
  - `uncommentKey` must match the dialect's comment prefix and case rules,
    preserve surrounding comments/alignment, and leave unrelated comments
    untouched.
  - Updating a multi-line value or a value with a trailing inline comment must
    preserve the inline comment and never corrupt alignment of untouched lines.
- **Gate:** `tests/lib/ini/update_suite.sml` golden byte-diff tests (including
  `.gitconfig`, `setup.cfg`, `php.ini`, `.desktop`, `.service`, `.editorconfig`,
  UTF-16LE Windows `.ini`) and atomic `updateFile` tests pass.

### M8: `IniCursor` Pure Huet Zipper

- **Scope:** Implement `ini_cursor{_sig,}.sml` with $O(1)$ Huet zipper
  navigation (`parent`, `root`, `downSection`, `downKey`, `downKeyAt`,
  `firstChild`, `lastChild`, `nextSibling`, `prevSibling`, `children`), `path`
  reconstruction, local lossless CST edits (`replaceValue`, `modifyValue`,
  `delete`, `insertAfterEntry`, `insertBeforeEntry`, `commentOut`,
  `setHeaderComment`, `setInlineComment`), and zip-back (`toDoc`).
- **Pitfalls:** Ensure `IniDoc.toString (IniCursor.toDoc (IniCursor.replaceValue
  v c))` produces identical minimal-diff bytes to
  `IniDoc.toString (IniDoc.setAt (d, IniCursor.path c, v))`.
- **Gate:** Cursor navigation and lossless-edit tests pass.

### M9: Full Offline Suites & `lib/test/property` QuickCheck Laws

- **Scope:** Complete `tests/lib/ini/{dialects_suite,interp_suite,update_suite,
  combinators,props}.sml` covering all nine dialects, all real-world golden
  diffs, and all six QuickCheck property laws.
- **Gate:** All `tests/lib/ini/*.sml` suites green under `bin/rune-test` with
  zero warnings under `RUNE_LINT=2`.

### M10: External Conformance & Five-Oracle Differential Runner (`bin/rune-external iniconf`)

- **Scope:** Implement `tests/runner/iniconf.sml` and wire `iniconf` into
  `tests/runner/external-main.sml` and `Makefile` (`EXTERNAL_SRCS`). Verify:
  - External corpora (`benhoyt/inih`, `go-ini/ini`, `editorconfig-core-test`,
    plus bundled CPython `test_configparser`, Git `t1300-config`, GLib
    `keyfile`, `systemd` `test-conf-parser`, and `ConfigUpdater` vectors);
  - All five live pre-installed host oracles (**Python 3.12 `configparser`**,
    **Git 2.43 `git config`**, **GLib 2.80 `GKeyFile`**, **PHP 8.3
    `parse_ini_string`**, and **Python `iniconfig`**);
  - Optional auto-detected `systemd-analyze`/`desktop-file-validate`/`crudini`/
    `configupdater`;
  - Deterministic `--no-oracle` offline mode.
  Fix every dialect edge case exposed by the external suites and live oracles.
- **Gate:** 100% pass on `bin/rune-external iniconf` and
  `bin/rune-external iniconf --no-oracle` (decoder, encoder round-trip, CST
  zero-edit identity, 1-byte push invariance, and all 5 live host oracles).

### M11: 16 MiB Fixed-Heap Bomb Proof & 256 MiB Streaming Proof

- **Scope:** Implement `tests/runner/ini-bomb-bound.sml` (`ini/@bomb-bound`)
  and `tests/runner/ini-stream-bound.sml` (`ini/@stream-bound`), wire both into
  `tests/runner/tools.sml` under `--heap-size 16777216 --heap-limit 16777216`.
- **Gate:** Both `lib/ini/@bomb-bound` and `lib/ini/@stream-bound` pass under
  `bin/rune-test` with peak live heap strictly <= 16 MiB.

### M12: `-O2 --count` Benchmarks & Three `RuneOnly` Examples

- **Scope:** Implement `tests/lib/ini/bench.sml` (`-O2 --count`) and three
  standalone examples under `examples/ini/` (`inspect_and_convert`,
  `gitconfig_and_desktop_updater`, `stream_filter`), each with its `.build`
  file registered in `tests/runner/exampleprojects.sml` (`gate = RuneOnly`).
- **Gate:** `ExampleProjects.audit ()` passes; all three examples build and run
  cleanly under `bin/rune-test`; benchmark numbers recorded in `## At the close`.

### M13: `runedoc` Pages, Repository Wiring & Final Verification Sign-Off

- **Scope:**
  - Complete 100% `runedoc` documentation across all 9 `lib/ini/*_sig.sml`
    files (usage heads, `Raises:`, executable `Example:` claims) and
    `lib/ini/README.md` (`<!-- Area: Data formats -->`).
  - Wire `ini` into:
    - [Makefile](../../../Makefile): `REPL_LIBS`, `DOCS_OVERVIEW`
      (`--library-page ini` and library cross-links), and `EXTERNAL_SRCS`,
    - [tests/runner/tools.sml](../../../tests/runner/tools.sml): `replLibs`,
      test library dependency map, `lib-ini-bomb-bound`, `lib-ini-stream-bound`,
    - [tests/runner/external-main.sml](../../../tests/runner/external-main.sml):
      `iniconf`,
    - [tests/runner/exampleprojects.sml](../../../tests/runner/exampleprojects.sml):
      the three `examples/ini/*.build` projects (`gate = RuneOnly`),
    - [AGENTS.md](../../../AGENTS.md): add `lib/ini` and `examples/ini/` to
      the Rune-only libraries list.
  - Run `make docs`, `make check-docs`,
    `bin/rune-test run 'lib/ini/*' 'lib/examples/ini/*' 'examples/inventory'`,
    `bin/rune-external iniconf`, and `bin/rune-external iniconf --no-oracle`.
  - Record final conformance counts, benchmark table, and verification summary
    in `## At the close`.
- **Gate:** `make docs`, `make check-docs`, `lib/ini/*` + `lib/examples/ini/*`
  + `examples/inventory` suites, and `bin/rune-external iniconf` pass with zero
  failures.

---

## At the close

All milestones `M0`-`M13` landed cleanly on 2026-12-12 in pure 7-bit ASCII
Standard ML '97 with zero changes to existing libraries (`lib/collections`,
`lib/unicode`, `lib/encoding`, `lib/pretty`, `lib/json`, `lib/compiler`), host
`.plan` files, or `tests/runner/libhosts.sml`:

- **Library (`lib/ini/`):** 9 sealed public signatures (`IniPos`, `IniConfig`,
  `IniStream`, `IniInterp`, `Ini`, `IniBuild`, `IniPath`, `IniDoc`,
  `IniCursor`) plus 5 unexported demand-loaded internal helpers
  (`ini_input.sml`, `ini_lexer.sml`, `ini_parser.sml`, `ini_emitter.sml`,
  `ini_cst.sml`).
- **External Conformance & Five Live Host Oracles
  (`bin/rune-external iniconf`):**
  - **Default (corpora + 5 live oracles):** **`42 / 42 PASS (0 failed)`**
    - **`benhoyt/inih` (`tests/*.ini`):** `9 / 9 PASS` (`normal.ini`, `bom.ini`,
      `multi_line.ini`, `duplicate_sections.ini`, `long_line.ini`,
      `long_section.ini`, `no_value.ini`, plus strict rejection of
      `bad_section.ini` and `bad_comment.ini`; exact `IniDoc.toBytes` identity
      and 1-byte chunk push invariance verified on every valid fixture).
    - **`go-ini/ini` (`testdata/*.ini`):** `6 / 6 PASS` (`UTF-8-BOM.ini`,
      `UTF-16-BE-BOM.ini`, `UTF-16-LE-BOM.ini`, `minimal.ini`, `multiline.ini`,
      `multiline_eof.ini`, with exact `toBytes` & 1-byte push invariance).
    - **`editorconfig/editorconfig-core-test` (`parser/*.in`):** `12 / 12 PASS`
      (every parser fixture incl. `bom.in`, `comments.in`, `crlf.in`,
      `limits.in`, `whitespace.in`, with exact `toBytes` & 1-byte push
      invariance).
    - **`pyscaffold/configupdater` (`tests/test_setup.cfg`):** `1 / 1 PASS`
      (zero-edit identity, 1-byte push invariance, and surgical 1-key edit
      preserving > 95% verbatim bytes and multiline `package_dir`).
    - **Embedded offline upstream vectors** (CPython `test_configparser`, Git
      `t1300-config`, GLib `keyfile`, systemd `test-conf-parser`,
      EditorConfig): `6 / 6 PASS`.
    - **Five live pre-installed host oracles (`8 / 8 PASS`):** Python 3.12.3
      stdlib `configparser` (`BasicInterpolation`, `ExtendedInterpolation`, and
      live cross-check on `test_setup.cfg`), Git 2.43.0 `git config`
      (`--list --null`, `--type=int`, `--type=bool`, and live surgical edit
      verification), GLib 2.80.0 `GKeyFile` (all 5 Desktop Entry section 5
      locale fallback tiers, `\s\n\t\r\\` escapes, `;`-lists), PHP 8.3.6
      `parse_ini_string` (`INI_SCANNER_TYPED`, multiline quotes, `arr[]`/
      `map[k]`), and Python `iniconfig`.
  - **Offline `--no-oracle` mode:** **`34 / 34 PASS (0 failed)`**.
- **Capped-Heap Security & Streaming Proofs (`M11`):**
  - `lib/ini/@bomb-bound`: **`15 / 15`** adversarial bomb classes cleanly
    rejected inside a hard `16 MiB` VM heap (`--heap-size 16777216
    --heap-limit 16777216`), including exponential `BasicInterpolation` and
    `ExtendedInterpolation` bombs, direct/cross-section cycles, deep chains,
    giant lines/continuations, section/entry floods, invalid UTF-8/UTF-16
    surrogates, forbidden BOM, and unclosed multiline quotes.
  - `lib/ini/@stream-bound`: **`268,441,600` bytes (> 256 MiB)**,
    `3,834,880` sections, `15,339,520` entries streamed in constant heap inside
    a hard `16 MiB` VM heap (`maxOffset = 268441600`).
- **Benchmarks (`tests/lib/ini/bench.sml`, `-O2 --count`):**
  `279,021,171` instructions, `229,188,248` bytes allocated, `9,436,465`
  objects across 1,500-section stream fold, 400-section Git parse/emit,
  200-entry `ExtendedInterpolation`, and 500-section surgical `set` +
  `uncommentKey` CST update (**`99.9%`** verbatim byte preservation:
  `54,526 / 54,558` bytes).
- **Rune Test Runner & Documentation Verification:**
  - `bin/rune-test run 'lib/ini/*' 'lib/examples/ini/*' 'examples/inventory'`:
    **`18 / 18 PASS`** (23.3 s wall), covering all 6 `tests/lib/ini/*.sml`
    suites, `ini/@check`, `ini/@examples`, `ini/@bomb-bound`,
    `ini/@stream-bound`, all 3 standalone `RuneOnly` examples under
    `examples/ini/`, and `examples/inventory`.
  - `make docs && make check-docs`: **`49` generated pages** in
    `docs/lib/ini/`, updated `docs/lib/README.md`, `lint-docs: OK`, and
    **`12 / 12 PASS`** on `docs-consistency`.
