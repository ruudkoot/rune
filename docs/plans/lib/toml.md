# Roadmap: TOML 1.1.0 & 1.0.0 Streaming, Representation, Creation & Lossless Updating (`lib/toml`)

Rune has strict data-format and text libraries for JSON (`lib/json`), YAML
1.2.2/1.1 (`lib/yaml`), XML 1.0/1.1 and its W3C ecosystem (`lib/xml` through
`lib/xproc`), Markdown (`lib/markdown`), Unicode (`lib/unicode`), portable
collections (`lib/collections`), Wadler-Lindig pretty printing (`lib/pretty`),
and civil dates/times (`lib/calendar`), as well as the SQLite 3 database engine
(`lib/sqlite`) and arbitrary-precision real/complex numbers (`lib/realinf`).
Rune currently has no TOML library.

Building cleanly on those sealed foundations -- with zero changes to
`lib/collections`, `lib/unicode`, `lib/json`, `lib/pretty`, `lib/calendar`,
`rune.plan`, `runedoc.plan`, `runeopt.plan`, `runeisa.plan`, or
[libhosts.sml](../../../tests/runner/libhosts.sml) -- this roadmap specifies
**`lib/toml` (`Area: Data formats`)**, a from-scratch, pure 7-bit ASCII Standard
ML '97, zero-`_prim`, **Rune-only** TOML library covering reading, streaming,
creating, and **lossless minimal-diff updating** of TOML files:

- **TOML v1.1.0 (18 December 2025) by Default + Strict TOML v1.0.0 (`M1`-`M5`):**
  Complete implementation of the TOML v1.1.0 ABNF grammar and semantics by
  default (`TomlConfig.default` / `TomlConfig.v1_1`), plus strict TOML v1.0.0
  compatibility (`TomlConfig.v1_0`):
  - Strict UTF-8 validation over `lib/unicode` (`Utf8`), disallowing bare CR
    (`\r` without `\n`) and illegal control characters everywhere (comments,
    single-line strings, and multi-line strings);
  - All four string styles (basic `"..."`, multi-line basic `"""..."""` with
    leading newline trim, line-ending backslash trimming, and 4/5-quote ending
    rules, literal `'...'`, and multi-line literal `'''...'''`), full Unicode
    scalar escapes (`\uHHHH`, `\UHHHHHHHH`), and version-gated TOML 1.1.0
    escapes (`\e` for `U+001B` and `\xHH` for `U+0000..U+00FF` Unicode scalars);
  - Bare, quoted, and dotted keys; decimal, hexadecimal (`0x`), octal (`0o`),
    and binary (`0b`) integers with strict underscore and leading-zero checks
    (arbitrary-precision `IntInf.int` with opt-in strict signed 64-bit bounds);
    IEEE-754 floats (`-0.0`, `inf`, `+inf`, `-inf`, `nan`, `+nan`, `-nan`);
  - All four native TOML temporal types (**Offset Date-Time**, **Local
    Date-Time**, **Local Date**, **Local Time**) bridged directly to
    `lib/calendar` (`CivilDate.t`, `TimeOfDay.t`, `DateTime.plain`,
    `DateTime.instant`), with nanosecond resolution, strict sub-nanosecond
    truncation (never rounding), proleptic years `0000..9999`, RFC 3339
    `-00:00` offset preservation, and version-gated TOML 1.1.0 optional seconds;
  - Standard `[table]` headers, `[[array.of.tables]]` headers, inline tables
    (including TOML 1.1.0 multi-line inline tables with comments and trailing
    commas, strictly rejected in `v1_0`), and an airtight **five-origin Table
    Provenance State Machine** enforcing all TOML 1.0/1.1 (`#859`) redefinition,
    super-table, dotted-key, and inline-table immutability rules.
- **Four Composable Layers -- Stream, Value/DateTime, Builder & Lossless CST Editor (`M3`-`M8`):**
  1. **Streaming (`TomlStream`):** constant-memory $O(\text{depth})$ pull reader
     (`fromString`, `fromBytes`, `fromBinStream`, `fromTextStream`, `fromChunks`,
     `next`, `fold`, `app`), pure incremental push decoder (`pushDecoder`,
     `feed`, `finishPush`), optional `Comment` events, and symmetric streaming
     writer (`writerToSink`, `writerToTextStream`, `writerToBinStream`,
     `writeEvent`).
  2. **Typed Data Model, Temporal Bridge & Creation (`TomlDateTime`, `Toml`, `TomlBuild`):**
     typed SML '97 `Toml.value` ADT preserving table key insertion order,
     arbitrary-precision `IntInf.int`, IEEE-754 `real`, all four `lib/calendar`
     temporal types, deterministic total `Toml.equal`/`Toml.compare`, human-
     readable & canonical emitters, `lib/pretty` syntax-annotated layout
     (`Toml.toDoc` / `Toml.pretty`), bidirectional `lib/json` bridge (with
     explicit `null_policy` since TOML has no `null`), native `toml-test`
     tagged-JSON codec (`toTaggedJson`/`fromTaggedJson`), and validating
     SML '97 combinators (`TomlBuild`).
  3. **Lossless Dual Physical/Logical CST Editor (`TomlDoc`, `TomlPath`, `TomlCursor`):**
     byte-span-preserving Concrete Syntax Tree (`TomlDoc`) inspired by Rust's
     `toml_edit`, Python's `tomlkit`, and `taplo`, retaining every original byte
     of comments (file header, section header, inline, standalone, array-item,
     multiline-inline-table, and EOF footer), blank lines, section order, split
     subtable layout, dotted-key syntax, key quoting, string style, integer
     radix/underscores, and line endings (`\n` vs `\r\n`). Untouched entries and
     sections re-emit verbatim (`TomlDoc.toString (TomlDoc.parse s) = s`), so
     bumping a version or adding a dependency in a 2,000-line `Cargo.toml` or
     `pyproject.toml` yields a **minimal 1-line diff**. Paired with `TomlPath`
     (TOML dotted-key + index syntax and RFC 6901 JSON Pointer), atomic
     `writeFile`/`updateFile` (sibling temp + `Posix.IO.fsync` +
     `OS.FileSys.rename`), and a pure Huet zipper (`TomlCursor`, mirroring
     `XmlCursor` and `YamlCursor`).
- **Four-Layer Conformance, Differential & Security Verification Bar (`M9`-`M13`):**
  1. **Official `toml-lang/toml-test` v2 & Live Multi-Implementation Oracles
     (`bin/rune-external tomlconf`):** full `toml-test` v2.2.0 corpus for **both**
     TOML 1.1.0 (`tests/files-toml-1.1.0`) and TOML 1.0.0
     (`tests/files-toml-1.0.0`) -- checking decoder tagged-JSON equivalence,
     encoder semantic round-trips, CST zero-edit byte identity, 1-byte chunk
     push invariance, and strict rejection of every invalid case; live host
     differential testing against pre-installed **Python 3.12 stdlib `tomllib`**
     (PEP 680 / `tomli`, 100% `toml-test` 1.0.0 conformant); optional
     auto-detected live oracles (**`toml-test`** Go v2 binary driving our
     decoder & encoder adapters directly, **`tomlkit`**, **`taplo`**,
     **`dasel`** / **`yq`**); plus deterministic `--no-oracle` offline mode.
  2. **Embedded Spec Examples, Temporal & Property Laws (`tests/lib/toml/`):**
     all TOML 1.0.0 and 1.1.0 specification examples, 1.0-vs-1.1 delta suite,
     five-origin table provenance matrix, real-world lossless-update goldens
     (`Cargo.toml`, `pyproject.toml`, `mise.toml`, `hugo.toml`), and
     `lib/test/property` QuickCheck laws.
  3. **16 MiB Fixed-Heap Bomb Proof & 256 MiB Streaming Proof:**
     `toml/@bomb-bound` (deep array/inline-table nesting, huge dotted-key
     chains, giant number/exponent DoS, key/table/string floods, malformed
     UTF-8/control-char attacks) and `toml/@stream-bound` (>= 256 MiB
     multi-table TOML stream scanned inside a hard 16 MiB VM heap).
  4. **Benchmarks, Standalone `RuneOnly` Examples & Complete `runedoc` Docs:**
     `-O2 --count` benchmarks (`tests/lib/toml/bench.sml`), three standalone
     examples under `examples/toml/`, and full `docs/lib/toml/` reference pages.
- **Explicit Non-Goals (with Clean Future-Roadmap Handoffs):**
  JSON Schema / Taplo schema validation engines, Cargo/PEP 621 domain-specific
  manifest semantics, and full `jq`/`dasel` Turing-complete query languages are
  outside scope; `lib/toml` hands off cleanly via `Toml`, `TomlPath`,
  `Toml.toJson`, and `TomlDoc`. Compilation on non-Rune SML '97 host compilers
  (`MLton`, `SML/NJ`, `Poly/ML`, `MLKit`) is outside scope (`D9`).

Written on 2026-12-11 on top of `584a16d635` (after XML Part 1 & 2, Calendar,
SQLite, RealInf, Scheme, and YAML). All four scope decisions (target path
`docs/plans/lib/toml.md`, TOML 1.1.0 default + strict TOML 1.0.0, lossless
span-preserving CST + `TomlPath` + `TomlCursor`, and Rune-only target policy
reusing `lib/calendar`) were confirmed by the owner on 2026-12-11.

What it rests on:

- **The codebase.** Inspection of [lib/yaml](../../../lib/yaml/library.build),
  [yaml.md](yaml.md), [lib/json](../../../lib/json/json_sig.sml),
  [lib/calendar](../../../lib/calendar/library.build),
  [civil_date_sig.sml](../../../lib/calendar/civil_date_sig.sml),
  [time_of_day_sig.sml](../../../lib/calendar/time_of_day_sig.sml),
  [date_time_sig.sml](../../../lib/calendar/date_time_sig.sml),
  [calendar_format_sig.sml](../../../lib/calendar/calendar_format_sig.sml),
  [lib/collections](../../../lib/collections/library.build),
  [lib/unicode](../../../lib/unicode/utf8_sig.sml),
  [lib/pretty](../../../lib/pretty/pretty_sig.sml),
  [tests/runner/yamlconf.sml](../../../tests/runner/yamlconf.sml),
  [tests/runner/external-main.sml](../../../tests/runner/external-main.sml),
  [tests/runner/exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [tests/runner/tools.sml](../../../tests/runner/tools.sml),
  [tests/runner/libhosts.sml](../../../tests/runner/libhosts.sml),
  [Makefile](../../../Makefile), [docs/doc-comments.md](../../doc-comments.md),
  and [AGENTS.md](../../../AGENTS.md).
- **The specifications.** TOML v1.1.0 (18 December 2025, `toml.io/en/v1.1.0`),
  TOML v1.0.0 (11 January 2021, `toml.io/en/v1.0.0`), TOML ABNF (`toml.abnf`),
  RFC 3339 (Date and Time on the Internet), RFC 8259 (JSON), and RFC 6901
  (JSON Pointer).
- **The literature, conformance suites & reference implementations.** Official
  `toml-lang/toml-test` v2.2.0 (`tests/files-toml-1.1.0` &
  `tests/files-toml-1.0.0`, decoder & encoder protocol), Python 3.12 stdlib
  `tomllib` (PEP 680 / Taneli Hukkinen's `tomli`), `BurntSushi/toml` (Go),
  `pelletier/go-toml/v2`, Rust `toml_edit` (Ed Page / Andronik Ordian), Python
  `tomlkit` (Sebastien Eustace), Rust `taplo` (Tamas Fejer), C++ `toml++`
  (Mark Gillard), and Huet's Zipper (JFP 1997).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([toml.md](toml.md): critical audit, `D1`-`D12`, 5-origin table provenance machine, 9 complete SML '97 public signatures, dual physical/logical CST design, conformance & bomb-bound specs, `M0`-`M13` DAG) | `584a16d635` | done 2026-12-11 |
| M1 | `lib/toml` scaffold (`library.build`, `README.md`), `TomlPos`, `TomlConfig` (`v1_1` default + `v1_0` + `int_range` + limits), and `TomlDateTime` (all 4 temporal types bridged to `lib/calendar`, nanosecond truncation, year `0000..9999`, `-00:00`, optional 1.1 seconds) | M0 | done 2026-12-11 |
| M2 | Strict UTF-8 lexical scanner (`toml_lexer.sml`: bare/quoted keys, 4 string styles, `\e`/`\xHH`/`\u`/`\U`, control-char & bare-CR checks, 4 integer radices, IEEE-754 floats, comments, byte spans) & 5-origin Table Provenance State Machine (`toml_table_state.sml`) | M1 | done 2026-12-11 |
| M3 | `TomlStream` (`toml_parser.sml`, `toml_stream.sml`): bounded-memory pull reader (`fromString`/`fromBytes`/`fromBinStream`/`fromTextStream`/`fromChunks`/`next`/`fold`/`app`), pure incremental `pushDecoder`/`feed`/`finishPush`, optional `Comment` events, and symmetric streaming writer | M2 | done 2026-12-11 |
| M4 | `Toml` Data ADT (`toml.sml`): full TOML 1.1.0 & strict 1.0.0 table construction, deterministic `equal`/`compare`, typed accessors, `lib/json` bridge (`toJson`/`toJsonStrict`/`fromJson`/`fromJsonStrict`), and native `toml-test` tagged-JSON codec (`toTaggedJson`/`fromTaggedJson`) | M3 | done 2026-12-11 |
| M5 | Human-readable & canonical emitter (`toml_emitter.sml`), atomic `Toml.writeFile`, `Toml.toDoc`/`pretty`/`prettyWith` over `lib/pretty` with semantic roles, and validating `TomlBuild` combinators | M4 | done 2026-12-11 |
| M6 | `TomlDoc` lossless CST read layer (`toml_cst.sml`): dual physical-item sequence + logical-table index capturing exact spans for comments, blank lines, section order, split subtables, dotted keys, inline tables, arrays, string/int formatting, and CRLF/LF; exact zero-edit identity `toString (parse s) = s` | M3, M4 | done 2026-12-11 |
| M7 | `TomlPath` (TOML dotted-key/index + RFC 6901 JSON Pointer) & `TomlDoc` surgical minimal-diff updates (`set`, `modify`, `delete`, `insertBefore`/`After`, `renameKey`, `mergeTable`, `ensureTable`, `appendArray`/`prependArray`/`insertArrayAt`, `appendTable`/`deleteTableAt`, comment/style/radix/table-form edits, `diffStats`, atomic `writeFile`/`updateFile`) | M5, M6 | done 2026-12-11 |
| M8 | `TomlCursor`: pure functional Huet zipper over `TomlDoc.doc` ($O(1)$ parent/child/sibling navigation, local lossless edits, comment edits, `toDoc`) | M7 | done 2026-12-11 |
| M9 | Core offline test suite (`tests/lib/toml/`): TOML 1.0.0 & 1.1.0 spec examples & deltas (`spec.sml`), 4 temporal types (`datetime.sml`), JSON & tagged-JSON bridge (`json_bridge.sml`), real-world lossless-update goldens (`update.sml`: `Cargo.toml`, `pyproject.toml`, `mise.toml`, `hugo.toml`), combinators/path/cursor/stream (`combinators.sml`), and `lib/test/property` QuickCheck laws (`props.sml`) | M5, M8 | done 2026-12-11 |
| M10 | External conformance & multi-engine runner `bin/rune-external tomlconf` (`tests/runner/tomlconf.sml` + `tests/runner/external-main.sml`): full `toml-lang/toml-test` v2.2.0 (`files-toml-1.1.0` & `files-toml-1.0.0`, decoder + encoder + CST identity + 1-byte push invariance), live pre-installed Python 3.12 `tomllib` differential checks, optional `toml-test`/`tomlkit`/`taplo`/`dasel` adapters, and `--no-oracle` offline mode | M9 | done 2026-12-11 |
| M11 | Adversarial security & bounded-memory proofs: `tests/runner/toml-bomb-bound.sml` (`toml/@bomb-bound` under 16 MiB fixed VM heap) and `tests/runner/toml-stream-bound.sml` (`toml/@stream-bound`: >= 256 MiB multi-table stream under 16 MiB fixed VM heap) | M3, M4, M7 | done 2026-12-11 |
| M12 | `-O2 --count` benchmarks (`tests/lib/toml/bench.sml`) & 3 standalone `RuneOnly` examples under `examples/toml/` (`inspect_and_convert`, `cargo_updater`, `stream_filter`) | M8, M10 | done 2026-12-11 |
| M13 | Full `runedoc` pages (`docs/lib/toml/`, refreshed `docs/lib/README.md`), repository wiring (`Makefile`, `tests/runner/tools.sml`, `tests/runner/exampleprojects.sml`, `AGENTS.md`), and final verification sign-off (`make docs`, `make check-docs`, `make test-lib`, `make test-install`, `make check`) | M10, M11, M12 | done 2026-12-11 |

```mermaid
flowchart TD
  M0["M0: Roadmap & 9 SML '97 signatures"]
  M1["M1: TomlPos, TomlConfig & TomlDateTime"]
  M2["M2: Strict UTF-8 lexer & 5-origin table state machine"]
  M3["M3: TomlStream pull/push reader & streaming writer"]
  M4["M4: Toml ADT, 1.1/1.0 tables, Json & toml-test codec"]
  M5["M5: Emitters, Pretty.doc & TomlBuild combinators"]
  M6["M6: TomlDoc dual physical/logical lossless CST"]
  M7["M7: TomlPath & TomlDoc surgical minimal-diff edits"]
  M8["M8: TomlCursor Huet zipper"]
  M9["M9: Spec, temporal, lossless-edit & QuickCheck suites"]
  M10["M10: tomlconf (toml-test v2 1.1/1.0, tomllib, oracles)"]
  M11["M11: 16 MiB bomb-bound & 256 MiB stream-bound"]
  M12["M12: Benchmarks & 3 RuneOnly examples/toml/*"]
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

- After `M4` completes `Toml`, **`M5` (emitters, `Pretty`, `TomlBuild`)** and **`M6` (`TomlDoc` lossless CST read layer)** run in parallel.
- Once `M7` completes `TomlPath` and `TomlDoc` updates, **`M11` (16 MiB bomb-bound & 256 MiB stream-bound)** runs in parallel with **`M8 -> M9 -> M10`**.
- After `M10` (`tomlconf`) lands, **`M12` (benchmarks + examples)** finishes cleanly before `M13` documentation and final sign-off.

---

## Critical Audit of Requirements & TOML Design Traps

The request asks for a TOML library that can **read, create, and update TOML
files**, is **tested against well-known TOML test suites and implementations**,
and **fits cleanly with Rune's existing libraries under `lib/`**. Eight
non-obvious pitfalls of the TOML 1.0.0/1.1.0 specifications and real-world TOML
tooling shape the architecture up front:

1. **TOML's table redefinition, dotted-key, and inline-table rules are the #1
   source of `toml-test` failures (`D2`).**
   A naive parser that simply auto-vivifies nested maps accepts dozens of
   illegal TOML documents and rejects valid super-table definitions. For
   example:
   - `[a.b.c] \n [a] \n b.y = 2` is **valid** (`b` was only an implicit
     super-table), whereas `[a.b.c] \n [a] \n b.y = 2 \n [a.b]` is **invalid**
     (dotted key promoted `b`, so `[a.b]` may not reopen it) and
     `[a.b.c] \n [a] \n b.c.t = 1` is **invalid** (`c` was an explicit header).
   - `[fruit] \n apple.color = "red" \n [fruit.apple]` is **invalid** (TOML
     1.1.0 `#859`), whereas `[fruit] \n apple.color = "red" \n [fruit.apple.texture]`
     is **valid** (defining a new child sub-table inside a dotted-key table).
   - `a = { b = 1 } \n [a.c]` and `t = { a = { b = 1 }, a.c = 2 }` are both
     **invalid** (inline tables are completely frozen once `}` closes), whereas
     `t = { a.b = 1, a.c = 2 }` is **valid** (same inline-table scope).
   - `a = [] \n [[a]]` is **invalid** (static array values cannot be extended by
     `[[a]]` array-of-tables headers).
   *Resolution:* Model every table with an explicit **five-origin Table
   Provenance State Machine** (`RootScope`, `ExplicitHeader of scopeId`,
   `ImplicitSuper`, `DottedInScope of scopeId`, `InlineFrozen`) and every array
   as `ArrayOfTables` vs. `StaticArray` (`toml_table_state.sml`).

2. **TOML 1.1.0 (Dec 2025) introduces four syntax relaxations that TOML 1.0.0
   forbids (`D2`).**
   `toml-test` v2 tests both `files-toml-1.1.0` (now default) and
   `files-toml-1.0.0` (matching Python 3.12 `tomllib` and legacy tools). The
   exact syntactic delta between 1.0.0 and 1.1.0 is:
   1. Newlines, comments, and trailing commas inside inline tables (`#904`);
   2. `\e` escape sequence for `U+001B` (`#790`);
   3. `\xHH` escape sequence for Unicode scalar values `U+0000..U+00FF` encoded
      as UTF-8, *not* raw bytes (`#796`);
   4. Optional seconds in Offset Date-Time, Local Date-Time, and Local Time
      (`14:15` meaning `14:15:00`, `#894`).
   *Resolution:* Default `TomlConfig.default` to `V1_1` (`TomlConfig.v1_1`) and
   gate all four features cleanly behind `version`, so `TomlConfig.v1_0`
   enforces strict TOML 1.0.0 and emits strictly TOML 1.0.0-compatible output
   when configured.

3. **Strict UTF-8, forbidden control characters, bare CR, and multi-line quote
   edge cases (`D2`).**
   Unlike YAML, TOML is strictly UTF-8 only, forbids bare CR (`\r` not followed
   by `\n`) everywhere -- including inside comments, literal strings, and
   multi-line strings -- and forbids control characters `U+0000..U+0008`,
   `U+000B`, `U+000C`, `U+000E..U+001F`, and `U+007F` (DEL) raw anywhere in the
   file (allowing only `U+0009` TAB in single-line strings/comments, plus LF and
   CRLF in multi-line strings). Multi-line strings also allow 1 or 2 closing
   quote characters inside the string immediately adjacent to the closing triple
   quote (`""""` = `"` + close, `"""""` = `""` + close, `""""""` = error!).
   *Resolution:* Dedicated strict UTF-8 lexer (`toml_lexer.sml`) over
   `lib/unicode`'s `Utf8` handling every ABNF character class and delimiter rule
   exactly.

4. **Four native temporal types with nanosecond truncation and proleptic year
   `0000` (`D3`).**
   TOML distinguishes four temporal types that must never be conflated:
   `OffsetDateTime`, `LocalDateTime`, `LocalDate`, and `LocalTime`. RFC 3339 /
   TOML allows proleptic year `0000` (`0000-02-29` is valid; Python `datetime`
   rejects year `0`, whereas Rune's `lib/calendar` `CivilDate.t` supports
   `~1000000000..1000000000` natively!), distinguishes RFC 3339 `-00:00`
   (unknown local offset) from `Z`/`+00:00`, allows `T`/`t`/single ASCII space
   (not tab) between date and time, rejects `:60` in `toml-test`, and mandates
   that fractional digits beyond supported precision be **truncated, never
   rounded**.
   *Resolution:* `TomlDateTime` bridges all four directly to `lib/calendar`
   (`DateTime.instant` + `offset_style`, `DateTime.plain`, `CivilDate.t`,
   `TimeOfDay.t`) at full 9-digit nanosecond precision, strictly truncating any
   10th+ fractional digit.

5. **Integer widths, radices, underscores, and IEEE-754 float emission traps
   (`D3`, `D4`).**
   Decimal integers forbid leading zeros (`01`, `+01`, `-01`), while `0x`/`0o`/
   `0b` forbid signs and uppercase prefixes (`0X`) yet permit leading zeros
   after the prefix (`0x00ff`). Underscores must be flanked by digits on both
   sides. Floats require digits on both sides of `.` (`.5`, `5.`, `5.e1` are
   invalid), strictly lowercase `inf`/`nan`, and signed zero `-0.0`. Crucially,
   SML's `Real.toString` emits `~` instead of `-` and `1` without `.0` in some
   formats -- emitting `1` instead of `1.0` would silently turn a `Float` into
   an `Int` on re-parse!
   *Resolution:* Store exact `IntInf.int` in `Toml.Int` (with configurable
   `Int64` range enforcement in `TomlConfig` for strict 64-bit consumers), and
   use a dedicated TOML number formatter that always emits ASCII `-`, lowercase
   `inf`/`-inf`/`nan`, and `.0` (or exponent) for every finite float.

6. **TOML has no `null` value and its root is always a table (`D8`).**
   Unlike JSON and YAML, TOML has no `null`, and a TOML document cannot have a
   top-level array or scalar.
   *Resolution:* `Toml.fromJsonStrict` rejects `Json.Null` and non-object roots;
   `Toml.fromJson` accepts an explicit `null_policy` (`RejectNull` |
   `OmitNullFields` | `NullAsEmptyString`); and `Toml.toTaggedJson` /
   `Toml.fromTaggedJson` implements the exact `toml-test` tagged-JSON format
   losslessly over `lib/json`.

7. **Updating TOML files cannot be done by re-printing a plain table ADT --
   and TOML tables can be physically split across a file (`D5`, `D6`).**
   Real-world TOML files (`Cargo.toml`, `pyproject.toml`, `rustfmt.toml`,
   `mise.toml`, `hugo.toml`) rely heavily on section order, header/inline/footer
   comments, aligned ` = ` spacing, blank-line grouping, key quoting, integer
   radix (`0o755`), inline vs `[table]` form, and split subtable layouts
   (`[package]` followed by `[dependencies]` followed by `[package.metadata]`).
   Re-serializing a plain `Toml.value` destroys comments and reorders sections.
   *Resolution:* Implement `TomlDoc` as a **dual physical/logical lossless CST**
   (`toml_cst.sml`, inspired by Rust's `toml_edit` and `taplo`): untouched bytes
   remain verbatim `Clean` slices into `source` (`toString (parse s) = s`),
   while logical `TomlPath` edits patch only the targeted physical site in
   place.

8. **SML '97 `eqtype`, config extensibility & atomic file persistence (`D1`, `D6`).**
   - `TomlConfig.config` is abstract with `with*` modifiers so future options
     never break SML '97 callers (matching `XmlConfig` and `YamlConfig`).
   - No `withtype` inside signatures; `TomlStream.event` and `TomlDateTime.*`
     are pure `eqtype`s, while `Toml.value` (carrying `real`) provides total
     deterministic `Toml.equal` and `Toml.compare`.
   - `Toml.writeFile`, `TomlDoc.writeFile`, and `TomlDoc.updateFile` persist
     atomically via sibling temporary file + `Posix.IO.fsync` +
     `OS.FileSys.rename` so crashes never truncate user config files.

---

## Where We Are: Rune Platform Inventory & Host Oracles

### Existing Rune libraries reused (zero modifications required)

| Rune Library | Used in `lib/toml` For |
|---|---|
| [lib/collections](../../../lib/collections/README.md) | `StringMap`, `StringTable` / `StringIntern`, `IntMap`, `DynArray`, `CharBuf`, `ListSort` |
| [lib/unicode](../../../lib/unicode/README.md) | `Utf8` strict scalar decoding, encoding & UTF-8 validation, `Ascii` predicates, `DisplayWidth` |
| [lib/json](../../../lib/json/README.md) | Bidirectional `Toml.toJson`/`fromJson` bridge AND first-class `toml-test` `toTaggedJson`/`fromTaggedJson` codec |
| [lib/pretty](../../../lib/pretty/README.md) | `Toml.toDoc : emit_config -> value -> role Pretty.doc` and `Toml.pretty` with semantic syntax-role annotations |
| [lib/calendar](../../../lib/calendar/README.md) | All four native TOML temporal types over `CivilDate.t`, `TimeOfDay.t`, `DateTime.plain`, and `DateTime.instant` |
| [lib/basis](../../../lib/basis/README.md) | Rune's 63-bit immediate `int` (byte offsets up to 4.6 EiB), GMP-backed `IntInf.int`, `BinIO`/`TextIO`, `Posix.IO.fsync`, `OS.FileSys.rename` |

### Verified live host reference implementations & optional oracles

Audit of the current Linux host environment confirms **Python 3.12.3 stdlib
`tomllib`** and **Go 1.22.2** are already pre-installed:

| Oracle / Suite | Host Status | Role in `lib/toml` Verification |
|---|---|---|
| **`toml-lang/toml-test` v2.2.0** (`files-toml-1.1.0` & `files-toml-1.0.0`) | External corpus (`bin/rune-external tomlconf --suite DIR`) | Gold-standard ~600+ case TOML 1.1.0 & 1.0.0 conformance corpus (`valid/*.toml` + `.json`, `invalid/*.toml`) verifying decoder, encoder round-trip, CST identity, and 1-byte chunk push invariance |
| **TOML 1.0.0 & 1.1.0 Spec Examples & Provenance Matrix** | Embedded in `tests/lib/toml/spec.sml` | Always-offline regression gate in `make test-lib` / `make check` |
| **Python 3.12.3 stdlib `tomllib`** (PEP 680 / `tomli`) | **Pre-installed** (`python3 -c 'import tomllib'`) | Always-available live differential oracle (100% `toml-test` 1.0.0 conformant) on TOML 1.0.0 valid/invalid corpora and generated property tests |
| **`toml-test` Go v2 CLI binary** | Optional (auto-detected on `PATH`; Go 1.22.2 pre-installed) | Drives Rune decoder & encoder adapters directly via `toml-test test -toml=1.0` and `-toml=1.1` |
| **`tomlkit`** (Python) | Optional (auto-detected) | Reference style- and comment-preserving lossless TOML update oracle |
| **`taplo`** (Rust) | Optional (auto-detected) | Reference TOML 1.0/1.1 lossless CST formatter and validator oracle |
| **`dasel` / `yq`** (Go) | Optional (auto-detected) | Reference path-query and in-place TOML update oracle |

---

## What the Specifications Say

### TOML 1.0.0 vs. TOML 1.1.0 & JSON (RFC 8259)

| Feature | JSON (RFC 8259) | TOML v1.0.0 (`TomlConfig.v1_0`) | TOML v1.1.0 (`TomlConfig.default`) | Handling in `lib/toml` |
|---|---|---|---|---|
| Encoding | UTF-8 | Strict UTF-8 (no bare CR) | Strict UTF-8 (no bare CR) | `lib/unicode` `Utf8` strict validation; optional `withAllowBom` (`false` default) |
| Top-level root | Any value | Table only | Table only | `Toml.parse` returns `Toml.value` (`Table _`) or `Toml.table` |
| Null value | `null` | None | None | Explicit `null_policy` in `Toml.fromJson` |
| Comments | Forbidden | `# ...` (no raw control chars except TAB) | Same (`#950`: never affect tables) | Preserved in `TomlDoc` CST & optional `TomlStream.Comment` events |
| Strings | Basic `"..."` | Basic, multiline basic `"""`, literal `'`, multiline literal `'''` | Same + `\e` (`U+001B`) + `\xHH` (`U+0000..U+00FF` Unicode scalar) | Version-gated in `toml_lexer.sml` |
| Keys | Quoted strings | Bare `[A-Za-z0-9_-]+`, single-line quoted (`""`/`''`), dotted `a.b` | Same (clarified `#859`) | Bare/quoted/dotted preserved in `TomlDoc` CST |
| Integers | Decimal only | Signed decimal, `0x`/`0o`/`0b`, digit underscores, no leading zeros | Same (`#1058`: arbitrary size permitted, >= int64 recommended) | `IntInf.int` + configurable `int_range` (`Arbitrary` \| `Int64`) |
| Floats | Finite decimal | Decimal + exp + underscores + `-0.0` + lowercase `inf`/`nan` | Same | IEEE-754 `real`; lossless `.0` / `-` / `inf` / `nan` emission |
| Date & Time | None | Offset Date-Time, Local Date-Time, Local Date, Local Time (`HH:MM:SS` required) | Same + **optional seconds** (`HH:MM` -> `:00`, `#894`) | `TomlDateTime` over `lib/calendar` (9-digit ns, truncation never rounding) |
| Arrays | `[...]` | Multi-line, comments, trailing commas, heterogeneous values | Same | `Toml.Array` + layout-preserving CST |
| Inline tables | `{...}` | Single-line ONLY, **no trailing comma**, immutable once closed | **Multi-line, comments, and trailing commas allowed (`#904`)**, immutable once closed | Version-gated in `toml_parser.sml` & `toml_emitter.sml` |
| Tables & AoT | Objects only | `[a.b]` headers, `[[a.b]]` arrays of tables, dotted keys | Same (`#859` clarified) | 5-origin Table Provenance State Machine (`toml_table_state.sml`) |

### Five-Origin Table Provenance Transition Matrix (`toml_table_state.sml`)

Every table node carries a provenance tag `origin`, and every array node carries
`array_kind` (`ArrayOfTables` vs. `StaticArray`). Each `[header]`, `[[header]]`,
root block, and `{ inline }` block gets a unique monotonic `scopeId : int`
(with `0` for root):

| Existing Node Kind | Header prefix `p` in `[p.x]`/`[[p.x]]` | Final segment `k` in `[...k]` | Final segment `k` in `[[...k]]` | Dotted prefix `d` in `d.x = v` (in `curScope`) | Final key `k` in `...k = v` |
|---|---|---|---|---|---|
| *(absent)* | Create `ImplicitSuper`, descend | Create `ExplicitHeader newScope` | Create `ArrayOfTables [ExplicitHeader newScope]` | Create `DottedInScope curScope`, descend | Bind value (`InlineFrozen` if `{...}`, `StaticArray` if `[...]`) |
| `ImplicitSuper` | Descend | Promote to `ExplicitHeader newScope` | **Error (`TableRedefinition`)** | Promote to `DottedInScope curScope`, descend | **Error (`DuplicateKey`)** |
| `ExplicitHeader s` | Descend | **Error (`TableRedefinition`)** | **Error (`TableRedefinition`)** | **Error (`TableRedefinition`)** | **Error (`DuplicateKey`)** |
| `DottedInScope s` | Descend (allows `[a.b.c]` after `a.b.x = 1`) | **Error (`TableRedefinition`)** | **Error (`TableRedefinition`)** | Descend iff `s = curScope`, else **Error** | **Error (`DuplicateKey`)** |
| `InlineFrozen` | **Error (`ImmutableInlineTable`)** | **Error (`ImmutableInlineTable`)** | **Error (`ImmutableInlineTable`)** | **Error (`ImmutableInlineTable`)** | **Error (`DuplicateKey`)** |
| `ArrayOfTables (t::ts)` | Descend into latest element `t` | **Error (`TableRedefinition`)** | Append `ExplicitHeader newScope` | **Error (`TableRedefinition`)** | **Error (`DuplicateKey`)** |
| `StaticArray` / Scalar | **Error (`TableRedefinition`)** | **Error (`TableRedefinition`)** | **Error (`TableRedefinition`)** | **Error (`TableRedefinition`)** | **Error (`DuplicateKey`)** |

When an inline table `{ ... }` closes at `}`, every `DottedInScope inlineScope`
table created inside it recursively freezes to `InlineFrozen`. Every tricky
redefinition case in `toml-test` v2 (`1.0.0` and `1.1.0`) follows directly from
this single table with zero ad-hoc patches.

### Official `toml-test` v2 Tagged-JSON Protocol (`Toml.toTaggedJson` / `fromTaggedJson`)

`toml-test` v2 verifies both decoders (TOML on stdin -> tagged JSON on stdout)
and encoders (tagged JSON on stdin -> TOML on stdout) using one canonical JSON
encoding where tables are JSON objects, arrays are JSON arrays, and every leaf
value is `{"type": T, "value": S}`:

| TOML Value | `type` Tag | `value` String Example |
|---|---|---|
| `Toml.String s` | `"string"` | `"hello\nworld"` |
| `Toml.Int n` | `"integer"` | `"42"`, `"-9223372036854775808"` |
| `Toml.Float x` | `"float"` | `"3.14"`, `"inf"`, `"-inf"`, `"nan"` |
| `Toml.Bool b` | `"bool"` | `"true"`, `"false"` |
| `Toml.OffsetDateTime dt` | `"datetime"` | `"1979-05-27T07:32:00Z"`, `"1979-05-27T00:32:00.999999-07:00"` |
| `Toml.LocalDateTime dt` | `"datetime-local"` | `"1979-05-27T07:32:00"` |
| `Toml.LocalDate d` | `"date-local"` | `"1979-05-27"` |
| `Toml.LocalTime t` | `"time-local"` | `"07:32:00.5"` |

Supporting `toTaggedJson` and `fromTaggedJson` natively in `Toml` (over
`lib/json`) makes both `bin/rune-external tomlconf` and standalone `toml-test`
CLI decoder/encoder adapters concise, 100% pure SML, and directly testable.

---

## Literature & Existing Implementations

- **`toml_edit` (Rust, Ed Page & Andronik Ordian):** Cargo's canonical lossless
  TOML updater. Pioneered separating raw lexical decor/trivia and physical item
  layout from logical table navigation so `cargo add` produces surgical 1-line
  diffs on arbitrarily formatted `Cargo.toml` files. Directly informs `TomlDoc`.
- **`tomlkit` (Python, Sebastien Eustace):** Poetry's style-preserving TOML
  library demonstrating full preservation of comments, blank lines, quote
  styles, indentation, and dotted/table forms across interactive edits.
- **`taplo` (Rust, Tamas Fejer):** Lossless green/red CST TOML parser,
  formatter, and linter validating both TOML 1.0 and 1.1 ergonomics.
- **Python PEP 680 `tomllib` / `tomli` (Taneli Hukkinen):** Clean, strict,
  100% `toml-test`-conformant recursive-descent TOML 1.0 parser with explicit
  namespace/provenance tracking (`NestedDict` / `Flags`). Pre-installed on this
  host as a live differential oracle.
- **`BurntSushi/toml` & `toml-lang/toml-test` v2 (Andrew Gallant & Martin
  Tournoij):** The language-agnostic TOML conformance suite testing both
  decoders and encoders across TOML 1.0.0 and 1.1.0.
- **`pelletier/go-toml/v2` & `toml++` (C++):** High-throughput scanners and
  clean strict RFC 3339 date-time implementations.
- **Huet's Zipper (JFP 1997) & Wadler-Lindig Pretty Printing (2000/2003):**
  Established patterns across Rune (`XmlCursor`, `YamlCursor`, `Pretty`),
  adopted directly for `TomlCursor` and `Toml.toDoc`.

---

## Architectural Decisions (`D1`-`D12`)

| Decision | Choice | Summary |
|---|---|---|
| **D1** | Abstract `TomlConfig.config` & 63-bit `TomlPos` | Forward-compatible `with*` modifiers (matching `XmlConfig`/`YamlConfig`) + 63-bit `int` byte offsets + caret source diagnostics |
| **D2** | TOML 1.1.0 default + strict TOML 1.0.0 + 5-origin table provenance | Full TOML 1.1.0 (`default`/`v1_1`) and strict TOML 1.0.0 (`v1_0`), strict UTF-8 & control-char checks, airtight 5-origin table provenance state machine |
| **D3** | Native `lib/calendar` temporal bridge (`TomlDateTime`) + `IntInf` / opt-in `Int64` | All 4 TOML temporal types over `CivilDate.t`, `TimeOfDay.t`, `DateTime.plain`, `DateTime.instant` with ns truncation, year `0000`, `-00:00`; `IntInf.int` with optional `Int64` bounds |
| **D4** | Pull & push `TomlStream` + human/canonical emitters & `Pretty.doc` | $O(\text{depth})$ pull/push streaming, streaming writer, safe float/string emission, and `lib/pretty` syntax-annotated output |
| **D5** | Dual physical/logical span-preserving lossless CST (`TomlDoc`) | Physical item sequence (`Clean` byte slices vs `Dirty` patched nodes) + logical table index; byte-exact zero-edit identity `toString (parse s) = s` |
| **D6** | `TomlPath` + `TomlDoc` surgical edits + `TomlCursor` + atomic file I/O | Native TOML dotted/index paths + RFC 6901 JSON Pointer, minimal-diff edits across split tables/dotted keys/inline tables/`[[aot]]`, pure Huet zipper, atomic temp+`fsync`+`rename` |
| **D7** | Validating `TomlBuild` combinators | Ergonomic SML '97 builders for both `Toml.value` and styled `TomlDoc.doc` trees |
| **D8** | `lib/json` bridge + first-class `toml-test` tagged-JSON codec | `toJson`/`toJsonStrict`/`fromJson` (explicit `null_policy`)/`fromJsonStrict` plus native `toTaggedJson`/`fromTaggedJson` |
| **D9** | Rune-only target policy (`gate = RuneOnly`) | Direct `lib/calendar` integration, 63-bit `int` + GMP `IntInf`, zero non-Rune host overhead; `libhosts.sml` untouched |
| **D10** | Configurable resource limits + 16 MiB bomb & 256 MiB stream proofs | Caps on nesting depth, key segments, keys, tables, array items, string bytes, number digits, input bytes (`toml/@bomb-bound`, `toml/@stream-bound`) |
| **D11** | Multi-suite & multi-engine conformance (`bin/rune-external tomlconf`) | Official `toml-lang/toml-test` v2 (`1.1.0` & `1.0.0`), live Python 3.12 `tomllib`, optional `toml-test`/`tomlkit`/`taplo`/`dasel`, plus `--no-oracle` offline mode |
| **D12** | Benchmarks, 3 `RuneOnly` examples & complete `runedoc` docs | `-O2 --count` benchmarks, `examples/toml/{inspect_and_convert,cargo_updater,stream_filter}`, and full `docs/lib/toml/` |

### Detailed Rationale for `D5` & `D6` -- Dual Physical/Logical Lossless CST (`toml_cst.sml`)

Unlike JSON or YAML where every mapping occupies one contiguous syntactic block,
a logical TOML table can be physically distributed across multiple locations in
a single file (for example, `[package]`, then `[dependencies]`, then
`[package.metadata]`, or dotted root keys `a.b.c = 1` combined with a later
`[a.b.d]` header). `TomlDoc` handles this cleanly with a two-level CST:

1. **Physical Item Sequence (`source : string` + detected `lineEnding` + `items`):**
   - `FileHeaderTrivia` (leading comments, blank lines, optional BOM)
   - `RootEntries` (key-value pairs before the first `[table]`/`[[aot]]` header)
   - Ordered list of `Section` blocks, each either `[table.path]` or
     `[[aot.path]]`, with its own header trivia, header byte span, trailing
     header inline comment, entries list, and inter-section blank lines
   - `FileFooterTrivia` (trailing comments / blank lines at EOF)
   - Every section, entry, dotted-key assignment, inline table, array, and leaf
     value starts in state `Clean of {outerSpan : int * int, valueSpan : int * int}`
     referencing exact slices of `source`, switching to `Dirty` *only* along
     the modified path.
2. **Logical Table Index:**
   Maps any concrete `TomlPath` (`package.version`, `bin[1].name`,
   `dependencies.serde.features[0]`) to its physical site:
   - **Leaf update (`set` / `modify`):** Patches only `valueSpan` in place!
     Key quoting, ` = ` alignment whitespace, inline `# comment`, and all
     sibling entries/sections stay byte-for-byte verbatim.
   - **Insert into existing `[section]`:** Appends right after the last entry
     in that `[section]` block (before trailing blank lines preceding the next
     header), inheriting the section's indentation and `\n`/`\r\n` ending.
   - **Insert into inline table `{ a = 1 }`:** Inserts inside `{ ... }`,
     respecting single-line vs. TOML 1.1 multi-line + trailing-comma style.
   - **Insert into `[[aot]]` (`appendTable`):** Appends a new `[[aot]]` block
     immediately after the last existing `[[aot]]` entry (and any child
     subtables belonging to that element!).
   - **Delete (`delete`):** Removes the targeted line (or inline-table member
     with comma fixup, or `[section]` block) without disturbing neighboring
     comments or unrelated sections.
3. **Zero-edit byte-exact identity:** For every valid TOML 1.0/1.1 document `s`,
   `TomlDoc.toString (TomlDoc.parse s) = s` byte-for-byte.

---

## Acyclic Library & Module Architecture

```mermaid
flowchart TD
  Deps["lib/{collections,unicode,json,pretty,calendar}"]
  Pos["TomlPos (TOML_POS)"]
  Cfg["TomlConfig (TOML_CONFIG)"]
  DT["TomlDateTime (TOML_DATE_TIME)"]
  Str["TomlStream (TOML_STREAM)"]
  Val["Toml (TOML)"]
  Bld["TomlBuild (TOML_BUILD)"]
  Path["TomlPath (TOML_PATH)"]
  Doc["TomlDoc (TOML_DOC)"]
  Cur["TomlCursor (TOML_CURSOR)"]

  Deps --> Pos
  Pos --> Cfg
  Deps --> DT
  Pos --> DT
  Cfg --> DT
  Deps --> Str
  Pos --> Str
  Cfg --> Str
  DT --> Str
  Deps --> Val
  Pos --> Val
  Cfg --> Val
  DT --> Val
  Str --> Val
  Pos --> Bld
  DT --> Bld
  Val --> Bld
  Pos --> Path
  Val --> Path
  Pos --> Doc
  Cfg --> Doc
  DT --> Doc
  Str --> Doc
  Val --> Doc
  Path --> Doc
  Pos --> Cur
  Val --> Cur
  Doc --> Cur
```

### Planned `lib/toml/library.build`

```text
(* The TOML library (docs/plans/lib/toml.md): TOML 1.1.0 and strict TOML 1.0.0
   streaming parser and writer, native lib/calendar temporal types, typed
   Standard ML '97 data model with JSON and toml-test bridges, validating
   creation combinators, path expressions, lossless span-preserving CST
   minimal-diff document editor, and pure Huet zipper cursor. *)
requires collections unicode json pretty calendar end
exports (structure TomlPos, signature TOML_POS,
         structure TomlConfig, signature TOML_CONFIG,
         structure TomlDateTime, signature TOML_DATE_TIME,
         structure TomlStream, signature TOML_STREAM,
         structure Toml, signature TOML,
         structure TomlBuild, signature TOML_BUILD,
         structure TomlPath, signature TOML_PATH,
         structure TomlDoc, signature TOML_DOC,
         structure TomlCursor, signature TOML_CURSOR)
annotate "demand" in
  toml_pos_sig.sml
  toml_pos.sml
  toml_config_sig.sml
  toml_config.sml
  toml_datetime_sig.sml
  toml_datetime.sml
  toml_lexer.sml
  toml_table_state.sml
  toml_parser.sml
  toml_emitter.sml
  toml_stream_sig.sml
  toml_stream.sml
  toml_sig.sml
  toml.sml
  toml_build_sig.sml
  toml_build.sml
  toml_path_sig.sml
  toml_path.sml
  toml_cst.sml
  toml_doc_sig.sml
  toml_doc.sml
  toml_cursor_sig.sml
  toml_cursor.sml
end
```

### Performance & Memory Invariants

- **ASCII fast path over strict UTF-8:** Bytes `< 0x80` scan directly via
  `String.sub` with single-pass control-char validation; `Utf8.decode` runs
  only for bytes `>= 0x80`.
- **Constant streaming memory in `TomlStream`:** Streaming pull and push
  readers maintain only the active nesting stack (inline arrays/tables) and
  current token buffer, running in $O(\text{depth})$ live heap over > 256 MiB
  streams.
- **Per-parser key interning:** Repeated table keys are interned per parser
  instance via `StringIntern` (`lib/collections`).
- **63-bit immediate offsets:** Byte offsets use Rune's unboxed 63-bit `int`
  (up to 4.6 EiB without overflow or heap allocation, matching `XmlPos` and
  `YamlPos`).
- **Zero-copy untouched slices in `TomlDoc`:** Unedited sections and entries
  emit `String.substring (source, lo, hi - lo)` verbatim with $O(1)$ work per
  untouched section.

---

## Complete Public SML '97 Signatures (`lib/toml`)

All nine signatures below follow Rune's SML '97 conventions (7-bit ASCII only,
no `withtype` inside signatures, complete `runedoc` comments with usage heads,
`Raises:`, and `Example:` blocks, and strict acyclic dependencies).

### 1. `TOML_POS` (`lib/toml/toml_pos_sig.sml`)

```sml
(* Source positions, spans, and structured diagnostics for TOML lexing,
   parsing, table provenance checks, date-time validation, path lookup,
   lossless editing, and emission.

   Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte TOML
   inputs works without overflow or heap allocation. Line and column numbers
   are 1-based, with columns counted in Unicode scalar values.

   Area: TOML *)
signature TOML_POS =
sig
  (* A point in a TOML input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file or stream name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of a TOML error. *)
  datatype error_category =
      Lexical
    | Syntax
    | Utf8
    | ControlChar
    | DuplicateKey
    | TableRedefinition
    | ImmutableInlineTable
    | VersionError
    | IntegerOverflow
    | DateTimeError
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  (* A structured TOML error carrying category, short machine code, human
     message, source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Raised by TOML parsers, date-time codecs, editors, combinators, and
     emitters. *)
  exception TomlError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line TomlPos.start = 1 andalso #column TomlPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `TomlPos.formatPos TomlPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `TomlPos.formatError {category = TomlPos.Syntax, code = "E001", message = "expected value", span = {source = SOME "Cargo.toml", startPos = TomlPos.start, endPos = TomlPos.start}, context = NONE} = "Cargo.toml:1:1: [Syntax/E001] expected value"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline pointing at `span`. *)
  val formatErrorWithSource : string * error -> string
end
```

### 2. `TOML_CONFIG` (`lib/toml/toml_config_sig.sml`)

```sml
(* Forward-compatible configuration and resource bounds for TOML 1.1.0 and
   strict TOML 1.0.0 parsing, streaming, and emission.

   `config` is abstract so future options (such as custom diagnostic hooks or
   future TOML revisions) can be added without breaking SML '97 callers.

   Area: TOML *)
signature TOML_CONFIG =
sig
  (* Target TOML specification version. *)
  datatype version =
      V1_1 (* TOML v1.1.0 (default): multiline/trailing-comma inline tables, `\e`, `\xHH`, optional seconds. *)
    | V1_0 (* Strict TOML v1.0.0: rejects all 1.1.0 syntax additions. *)

  (* Integer range enforcement policy. *)
  datatype int_range =
      Arbitrary (* Arbitrary-precision `IntInf.int` (permitted by TOML 1.1.0). *)
    | Int64     (* Strict signed 64-bit bounds `[-2^63, 2^63 - 1]`. *)

  (* Configurable DoS and memory-safety resource bounds. *)
  type limits = {
    maxDepth : int option,
    maxKeySegments : int option,
    maxKeys : int option,
    maxTables : int option,
    maxArrayItems : int option,
    maxStringBytes : int option,
    maxNumberDigits : int option,
    maxInputBytes : int option
  }

  (* Formatting options for TOML emission and serialization. *)
  type emit_config = {
    version : version,
    indent : int,
    width : int,
    sortKeys : bool,
    preferInlineTables : bool,
    inlineTableMaxKeys : int,
    multilineStrings : bool,
    trailingComma : bool,
    lineEnding : string
  }

  (* Abstract parser and streaming configuration. *)
  type config

  (* Default TOML v1.1.0 configuration with safe default resource bounds. *)
  val default : config

  (* Explicit TOML v1.1.0 preset (`default`). *)
  val v1_1 : config

  (* Strict TOML v1.0.0 preset rejecting all TOML 1.1.0 syntax extensions. *)
  val v1_0 : config

  (* Safe default resource bounds preventing deep nesting and flood DoS. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`TomlStream`). *)
  val unlimited : limits

  (* Default human-readable TOML v1.1.0 emission options (`indent = 2`,
     `width = 80`, LF line endings). *)
  val defaultEmit : emit_config

  (* Strict TOML v1.0.0-compatible emission options (single-line inline tables,
     no `\e`/`\xHH`, always emits seconds in times/datetimes). *)
  val emitV1_0 : emit_config

  (* `withVersion v cfg` selects TOML version `v` (`V1_1` or `V1_0`). *)
  val withVersion : version -> config -> config

  (* `withIntRange r cfg` selects arbitrary-precision or strict 64-bit integer bounds. *)
  val withIntRange : int_range -> config -> config

  (* `withAllowBom b cfg` allows or rejects a leading UTF-8 BOM (`0xEF 0xBB 0xBF`;
     default `false`). *)
  val withAllowBom : bool -> config -> config

  (* `withReportComments b cfg` controls whether `TomlStream` emits `Comment` events. *)
  val withReportComments : bool -> config -> config

  (* `withSourceName name cfg` attaches a file or stream name to all spans. *)
  val withSourceName : string option -> config -> config

  (* `withLimits lim cfg` sets parser and scanner resource bounds. *)
  val withLimits : limits -> config -> config

  (* ---- Read-only configuration accessors ---- *)

  (* `versionOf cfg` returns the active TOML specification version of `cfg`.

     Example: `TomlConfig.versionOf TomlConfig.default = TomlConfig.V1_1` *)
  val versionOf : config -> version

  (* `intRangeOf cfg` returns the integer range policy of `cfg`. *)
  val intRangeOf : config -> int_range

  (* `allowBomOf cfg` is `true` iff a leading UTF-8 BOM is accepted. *)
  val allowBomOf : config -> bool

  (* `reportCommentsOf cfg` is `true` iff `TomlStream` emits `Comment` events. *)
  val reportCommentsOf : config -> bool

  (* `sourceNameOf cfg` returns the source label attached to spans, if any. *)
  val sourceNameOf : config -> string option

  (* `limitsOf cfg` returns the active resource limits of `cfg`. *)
  val limitsOf : config -> limits
end
```

### 3. `TOML_DATE_TIME` (`lib/toml/toml_datetime_sig.sml`)

```sml
(* TOML's four native temporal types bridged directly to `lib/calendar`:
   Offset Date-Time, Local Date-Time, Local Date, and Local Time.

   Supports proleptic Gregorian years `0000..9999`, full nanosecond precision
   (9 fractional digits) with strict truncation (never rounding) of excess
   digits per TOML 1.0/1.1, RFC 3339 `-00:00` unknown-local-offset distinction,
   and version-gated TOML 1.1.0 optional seconds.

   Area: TOML *)
signature TOML_DATE_TIME =
sig
  (* Timezone offset presentation on a TOML Offset Date-Time. *)
  datatype offset_style =
      UtcZ               (* UTC written with `Z` (offset `0` minutes). *)
    | UnknownLocal       (* RFC 3339 `-00:00`: UTC instant with unknown local offset. *)
    | FixedOffset of int (* Explicit signed east-of-UTC offset in minutes (`~1439..1439`). *)

  (* A TOML Offset Date-Time (RFC 3339 instant paired with its original offset). *)
  type offset_datetime = {
    instant : DateTime.instant,
    offset : offset_style
  }

  (* A TOML Local Date-Time (unzoned wall-clock date and time). *)
  type local_datetime = DateTime.plain

  (* A TOML Local Date (proleptic Gregorian civil date in `0000..9999`). *)
  type local_date = CivilDate.t

  (* A TOML Local Time (wall-clock time of day in `00:00:00..23:59:59.999999999`). *)
  type local_time = TimeOfDay.t

  (* Unified discriminated sum of all four TOML temporal values (pure `eqtype`). *)
  datatype temporal =
      OffsetDateTime of offset_datetime
    | LocalDateTime of local_datetime
    | LocalDate of local_date
    | LocalTime of local_time

  (* ---- Constructors & projections ---- *)

  (* `makeOffsetDateTime {date, time, offset}` constructs a validated
     `offset_datetime` from wall-clock `date`, `time`, and `offset`.

     Raises: `TomlPos.TomlError` (`DateTimeError`) if `date` year is outside
     `0000..9999` or `FixedOffset` minutes lie outside `~1439..1439`. *)
  val makeOffsetDateTime : {
    date : CivilDate.t,
    time : TimeOfDay.t,
    offset : offset_style
  } -> offset_datetime

  (* `offsetMinutes off` returns the signed east-of-UTC offset in minutes
     (`0` for both `UtcZ` and `UnknownLocal`).

     Example: `TomlDateTime.offsetMinutes (TomlDateTime.FixedOffset ~420) = ~420` *)
  val offsetMinutes : offset_style -> int

  (* `offsetToLocalPlain dt` projects `dt` to its wall-clock civil date and time
     at its recorded offset. *)
  val offsetToLocalPlain : offset_datetime -> DateTime.plain

  (* ---- Strict TOML 1.1.0 & 1.0.0 parsing ---- *)

  (* `parseTemporal ver s` parses any of the four TOML temporal literals under
     specification version `ver` (allowing omitted seconds iff `ver = V1_1`).

     Raises: `TomlPos.TomlError` (`DateTimeError` or `VersionError`) on invalid
     syntax, invalid calendar date, leap second `:60`, or out-of-range fields.

     Example: `case TomlDateTime.parseTemporal TomlConfig.V1_1 "1979-05-27" of TomlDateTime.LocalDate d => CivilDate.toYmd d = {year = 1979, month = 5, day = 27} | _ => false` *)
  val parseTemporal : TomlConfig.version -> string -> temporal

  (* `parseOffsetDateTime ver s` parses a TOML Offset Date-Time literal. *)
  val parseOffsetDateTime : TomlConfig.version -> string -> offset_datetime

  (* `parseLocalDateTime ver s` parses a TOML Local Date-Time literal. *)
  val parseLocalDateTime : TomlConfig.version -> string -> local_datetime

  (* `parseLocalDate s` parses a TOML Local Date (`YYYY-MM-DD`). *)
  val parseLocalDate : string -> local_date

  (* `parseLocalTime ver s` parses a TOML Local Time (`HH:MM[:SS[.frac]]`). *)
  val parseLocalTime : TomlConfig.version -> string -> local_time

  (* ---- Canonical RFC 3339 / TOML formatting ---- *)

  (* `formatOffsetDateTime dt` formats `dt` in canonical RFC 3339 form.

     Emits `YYYY-MM-DDTHH:MM:SS[.fff](Z|-00:00|+/-HH:MM)`, omitting trailing
     fractional zeros while preserving precision up to nanoseconds. *)
  val formatOffsetDateTime : offset_datetime -> string

  (* `formatLocalDateTime dt` formats `dt` as `YYYY-MM-DDTHH:MM:SS[.fff]`. *)
  val formatLocalDateTime : local_datetime -> string

  (* `formatLocalDate d` formats `d` as `YYYY-MM-DD`.

     Raises: `TomlPos.TomlError` (`DateTimeError`) if year is outside `0000..9999`. *)
  val formatLocalDate : local_date -> string

  (* `formatLocalTime t` formats `t` as `HH:MM:SS[.fff]`. *)
  val formatLocalTime : local_time -> string

  (* `formatTemporal t` formats any of the four TOML temporal values. *)
  val formatTemporal : temporal -> string

  (* ---- Equality & total ordering ---- *)

  (* `equalOffset (a, b)` tests exact equality of two `offset_datetime` values
     (comparing both UTC instant and `offset_style`). *)
  val equalOffset : offset_datetime * offset_datetime -> bool

  (* `equalInstant (a, b)` is `true` iff `a` and `b` denote the same UTC instant
     regardless of offset spelling (used by `toml-test` datetime comparison). *)
  val equalInstant : offset_datetime * offset_datetime -> bool

  (* `compareTemporal (a, b)` defines a strict total order across all four
     TOML temporal types. *)
  val compareTemporal : temporal * temporal -> order
end
```

### 4. `TOML_STREAM` (`lib/toml/toml_stream_sig.sml`)

```sml
(* Bounded-memory TOML 1.1.0 / 1.0.0 streaming event parser, pure incremental
   push decoder, and symmetric streaming event writer.

   Events carry lexical representations and pure `eqtype` payloads so streaming
   runs in O(depth) live heap over multi-hundred-megabyte TOML inputs.

   Area: TOML *)
signature TOML_STREAM =
sig
  (* Presentation style of a TOML string literal. *)
  datatype string_style =
      Basic
    | MultilineBasic
    | Literal
    | MultilineLiteral

  (* Radix presentation of a TOML integer literal. *)
  datatype int_radix =
      Decimal
    | Hex
    | Octal
    | Binary

  (* Key presentation style for a single key segment. *)
  datatype key_style =
      BareKey
    | BasicKey
    | LiteralKey

  (* A key segment paired with its source presentation style. *)
  type key_part = {name : string, style : key_style}

  (* A streaming TOML event (pure `eqtype`). *)
  datatype event =
      DocumentStart
    | DocumentEnd
    | TableHeader of key_part list
    | ArrayTableHeader of key_part list
    | Key of key_part list
    | BoolVal of bool
    | IntVal of {value : IntInf.int, raw : string, radix : int_radix}
    | FloatVal of {raw : string}
    | StringVal of {value : string, style : string_style}
    | TemporalVal of TomlDateTime.temporal
    | ArrayStart
    | ArrayEnd
    | InlineTableStart
    | InlineTableEnd
    | Comment of {text : string, inline : bool}

  (* ---- Pull reader (primary constant-memory streaming API) ---- *)

  (* A stateful pull reader yielding TOML events one at a time. *)
  type reader

  (* `fromString cfg s` constructs a pull reader over UTF-8 string `s`. *)
  val fromString : TomlConfig.config -> string -> reader

  (* `fromSubstring cfg ss` constructs a pull reader over substring `ss`. *)
  val fromSubstring : TomlConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bytes` constructs a pull reader over UTF-8 `bytes`. *)
  val fromBytes : TomlConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromBinStream : TomlConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromTextStream : TomlConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` constructs a pull reader pulling raw UTF-8 byte
     chunks from `refill ()` until `NONE`. *)
  val fromChunks : TomlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` after `DocumentEnd`.

     Raises: `TomlPos.TomlError` on lexical, syntax, UTF-8, version, or limit errors. *)
  val next : reader -> (event * TomlPos.span) option

  (* `fold f init r` folds `f` left-to-right over every `(event, span)` in `r`. *)
  val fold : (event * TomlPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f` to every `(event, span)` in `r`. *)
  val app : (event * TomlPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining events from `r` into a list. *)
  val toList : reader -> (event * TomlPos.span) list

  (* ---- Pure incremental push decoder ---- *)

  (* An immutable incremental TOML event decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates a fresh incremental decoder under `cfg`. *)
  val pushDecoder : TomlConfig.config -> push_decoder

  (* `feed (dec, slice)` processes `slice`, returning completed events and the
     updated decoder state.

     Raises: `TomlPos.TomlError` on malformed input or limit violations. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * TomlPos.span) list * push_decoder

  (* `finishPush dec` flushes end-of-document events from `dec`.

     Raises: `TomlPos.TomlError` on truncated input or unclosed collections. *)
  val finishPush : push_decoder -> (event * TomlPos.span) list

  (* ---- Symmetric bounded-memory streaming writer ---- *)

  (* A streaming TOML event emitter. *)
  type writer

  (* `writerToSink opts sink` creates a streaming emitter writing UTF-8 chunks to `sink`. *)
  val writerToSink : TomlConfig.emit_config -> (string -> unit) -> writer

  (* `writerToTextStream opts outs` creates a streaming emitter writing to `outs`. *)
  val writerToTextStream : TomlConfig.emit_config -> TextIO.outstream -> writer

  (* `writerToBinStream opts outs` creates a streaming emitter writing UTF-8 bytes to `outs`. *)
  val writerToBinStream : TomlConfig.emit_config -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` emits `ev` to `w`.

     Raises: `TomlPos.TomlError` (`Serialization`) if `ev` violates TOML event grammar. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates document completion and flushes `w`. *)
  val finishWriter : writer -> unit
end
```

### 5. `TOML` (`lib/toml/toml_sig.sml`)

```sml
(* High-level TOML 1.1.0 / 1.0.0 data values, parsing, encoding, `lib/pretty`
   syntax-annotated layout, `lib/json` interoperability, and native `toml-test`
   tagged-JSON codecs.

   Tables preserve key insertion order, integers are arbitrary-precision
   `IntInf.int`, floats are IEEE-754 `real`, and all four TOML temporal types
   bridge directly to `lib/calendar` via `TomlDateTime`. Because `value`
   contains `real`, deterministic total `equal` and `compare` functions are
   provided explicitly.

   Area: TOML *)
signature TOML =
sig
  (* A resolved TOML data value. *)
  datatype value =
      Bool of bool
    | Int of IntInf.int
    | Float of real
    | String of string
    | OffsetDateTime of TomlDateTime.offset_datetime
    | LocalDateTime of TomlDateTime.local_datetime
    | LocalDate of TomlDateTime.local_date
    | LocalTime of TomlDateTime.local_time
    | Array of value list
    | Table of (string * value) list

  (* Alias for a TOML table's ordered key-value entries. *)
  type table = (string * value) list

  (* Policy governing `Json.Null` when converting from `lib/json` to TOML. *)
  datatype null_policy =
      RejectNull        (* Raise `TomlPos.TomlError` (`Serialization`) on any `Json.Null`. *)
    | OmitNullFields    (* Omit object fields whose value is `Json.Null`; reject null array items. *)
    | NullAsEmptyString (* Convert `Json.Null` to `Toml.String ""`. *)

  (* Semantic syntax roles for `lib/pretty`-annotated TOML rendering. *)
  datatype role =
      TableHeaderRole
    | KeyRole
    | StringRole
    | NumberRole
    | BoolRole
    | DateTimeRole
    | CommentRole
    | PunctRole

  (* ---- Parsing ---- *)

  (* `parse s` parses a TOML 1.1.0 document from `s` under `TomlConfig.default`,
     returning the root `Table` value.

     Raises: `TomlPos.TomlError` on syntax, UTF-8, provenance, date-time, or
     limit errors.

     Example: `Toml.equal (Toml.parse "port = 8080\n", Toml.Table [("port", Toml.Int (IntInf.fromInt 8080))])` *)
  val parse : string -> value

  (* `parseWith cfg s` parses a TOML document from `s` under `cfg`. *)
  val parseWith : TomlConfig.config -> string -> value

  (* `parseTable cfg s` parses a TOML document under `cfg` and returns its root
     table entries directly. *)
  val parseTable : TomlConfig.config -> string -> table

  (* `parseBytes cfg bytes` parses a TOML document from UTF-8 `bytes`. *)
  val parseBytes : TomlConfig.config -> Word8Vector.vector -> value

  (* `parseFile cfg path` reads and parses a TOML document from `path`. *)
  val parseFile : TomlConfig.config -> string -> value

  (* ---- Encoding, atomic file writing, and Pretty layout ---- *)

  (* `encode v` encodes a root `Table` value `v` as a UTF-8 TOML 1.1.0 string
     using `TomlConfig.defaultEmit`.

     Raises: `TomlPos.TomlError` (`Serialization`) if `v` is not a `Table` or
     contains ill-formed UTF-8 strings or duplicate keys.

     Example: `Toml.equal (Toml.parse (Toml.encode (Toml.Table [("a", Toml.Bool true)])), Toml.Table [("a", Toml.Bool true)])` *)
  val encode : value -> string

  (* `encodeWith opts v` encodes `v` under explicit emission options `opts`. *)
  val encodeWith : TomlConfig.emit_config -> value -> string

  (* `encodeTable opts tbl` encodes top-level table entries `tbl` under `opts`. *)
  val encodeTable : TomlConfig.emit_config -> table -> string

  (* `writeFile opts path v` atomically writes `v` to `path` via sibling temp
     file, `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : TomlConfig.emit_config -> string -> value -> unit

  (* `toDoc opts v` builds a syntax-annotated `Pretty.doc` for `v`. *)
  val toDoc : TomlConfig.emit_config -> value -> role Pretty.doc

  (* `pretty width v` renders `v` laid out cleanly at column width `width`. *)
  val pretty : int -> value -> string

  (* `prettyWith opts width v` renders `v` under `opts` at column width `width`. *)
  val prettyWith : TomlConfig.emit_config -> int -> value -> string

  (* ---- JSON (RFC 8259) and official toml-test tagged-JSON bridges ---- *)

  (* `toJson v` converts `v` into a plain `Json.value` (ISO-formatting temporal
     values as strings and mapping non-finite floats to `Json.Null`). *)
  val toJson : value -> Json.value

  (* `toJsonStrict v` converts `v` into a `Json.value`, raising
     `TomlPos.TomlError` (`Serialization`) on non-finite floats or temporal
     values that have no native JSON type. *)
  val toJsonStrict : value -> Json.value

  (* `fromJson policy j` converts a `Json.value` into a `Toml.value` under
     `policy` (preserving integer vs. float distinction from `Json.Number`). *)
  val fromJson : null_policy -> Json.value -> value

  (* `fromJsonStrict j` converts a root `Json.Object` with no `Json.Null`
     descendants into a `Toml.value`.

     Raises: `TomlPos.TomlError` (`Serialization`) if `j` is not a `Json.Object`
     or contains any `Json.Null`. *)
  val fromJsonStrict : Json.value -> value

  (* `toTaggedJson v` converts `v` into the official `toml-test` v2 tagged JSON
     representation (`{"type": "...", "value": "..."}` leaves). *)
  val toTaggedJson : value -> Json.value

  (* `fromTaggedJson j` decodes an official `toml-test` v2 tagged JSON document
     into a `Toml.value`.

     Raises: `TomlPos.TomlError` (`Syntax` or `DateTimeError`) on invalid
     tagged-JSON structure or values. *)
  val fromTaggedJson : Json.value -> value

  (* ---- Total equality, ordering, and typed accessors ---- *)

  (* `equal (a, b)` tests deterministic structural TOML value equality.

     Treats `NaN = NaN`, distinguishes `Int` from `Float`, compares temporal
     kinds and offset styles strictly, and ignores table key order. *)
  val equal : value * value -> bool

  (* `equalSemantic (a, b)` tests `toml-test` semantic value equivalence.

     Compares `OffsetDateTime` by UTC instant, treats `NaN = NaN` and
     `-0.0 = +0.0`, and ignores table key order. *)
  val equalSemantic : value * value -> bool

  (* `compare (a, b)` defines a strict total order over all TOML values. *)
  val compare : value * value -> order

  (* `toBool v` returns `SOME b` if `v` is `Bool b`, or `NONE`. *)
  val toBool : value -> bool option

  (* `toInt v` returns `SOME n` if `v` is `Int i` fitting in `int`, or `NONE`. *)
  val toInt : value -> int option

  (* `toIntInf v` returns `SOME i` if `v` is `Int i`, or `NONE`. *)
  val toIntInf : value -> IntInf.int option

  (* `toReal v` returns `SOME x` if `v` is `Float x`, or `NONE`. *)
  val toReal : value -> real option

  (* `toStringVal v` returns `SOME s` if `v` is `String s`, or `NONE`. *)
  val toStringVal : value -> string option

  (* `toOffsetDateTime v` returns `SOME dt` if `v` is `OffsetDateTime dt`, or `NONE`. *)
  val toOffsetDateTime : value -> TomlDateTime.offset_datetime option

  (* `toLocalDateTime v` returns `SOME dt` if `v` is `LocalDateTime dt`, or `NONE`. *)
  val toLocalDateTime : value -> TomlDateTime.local_datetime option

  (* `toLocalDate v` returns `SOME d` if `v` is `LocalDate d`, or `NONE`. *)
  val toLocalDate : value -> TomlDateTime.local_date option

  (* `toLocalTime v` returns `SOME t` if `v` is `LocalTime t`, or `NONE`. *)
  val toLocalTime : value -> TomlDateTime.local_time option

  (* `toArray v` returns `SOME xs` if `v` is `Array xs`, or `NONE`. *)
  val toArray : value -> value list option

  (* `toTable v` returns `SOME kvs` if `v` is `Table kvs`, or `NONE`. *)
  val toTable : value -> table option

  (* `getField (k, v)` looks up key `k` in table `v`, or `NONE`. *)
  val getField : string * value -> value option

  (* `getIndex (i, v)` returns element `i` (0-based) of array `v`, or `NONE`. *)
  val getIndex : int * value -> value option

  (* `getIn (ks, v)` walks nested table keys `ks` inside `v`. *)
  val getIn : string list * value -> value option

  (* `keys v` returns the key names in insertion order if `v` is a `Table`, or `[]`. *)
  val keys : value -> string list
end
```

### 6. `TOML_BUILD` (`lib/toml/toml_build_sig.sml`)

```sml
(* Validating SML '97 combinators for constructing TOML values and styled
   tables/documents guaranteed to serialize as valid TOML 1.1.0 / 1.0.0.

   Every combinator validates UTF-8 strings, duplicate table keys, and temporal
   year bounds eagerly.

   Area: TOML *)
signature TOML_BUILD =
sig
  (* ---- Toml.value combinators ---- *)

  (* `bool b` constructs `Toml.Bool b`. *)
  val bool : bool -> Toml.value

  (* `int n` constructs `Toml.Int (IntInf.fromInt n)`. *)
  val int : int -> Toml.value

  (* `intInf n` constructs `Toml.Int n`. *)
  val intInf : IntInf.int -> Toml.value

  (* `real x` constructs `Toml.Float x`. *)
  val real : real -> Toml.value

  (* `str s` constructs a validated UTF-8 `Toml.String s`.

     Raises: `TomlPos.TomlError` (`Utf8`) if `s` is ill-formed UTF-8. *)
  val str : string -> Toml.value

  (* `offsetDateTime dt` constructs `Toml.OffsetDateTime dt`. *)
  val offsetDateTime : TomlDateTime.offset_datetime -> Toml.value

  (* `localDateTime dt` constructs `Toml.LocalDateTime dt`. *)
  val localDateTime : TomlDateTime.local_datetime -> Toml.value

  (* `localDate d` constructs `Toml.LocalDate d` after checking `0000..9999`. *)
  val localDate : TomlDateTime.local_date -> Toml.value

  (* `localTime t` constructs `Toml.LocalTime t`. *)
  val localTime : TomlDateTime.local_time -> Toml.value

  (* `array vs` constructs `Toml.Array vs`. *)
  val array : Toml.value list -> Toml.value

  (* `field (k, v)` creates a validated single-entry table fragment `[(k, v)]`.

     Raises: `TomlPos.TomlError` (`Utf8`) if `k` is ill-formed UTF-8. *)
  val field : string * Toml.value -> Toml.table

  (* `optField (k, vo)` creates `[(k, v)]` when `vo = SOME v`, or `[]`. *)
  val optField : string * Toml.value option -> Toml.table

  (* `table fragments` builds a `Toml.Table` by concatenating fragments and
     rejecting duplicate keys.

     Raises: `TomlPos.TomlError` (`DuplicateKey`) on repeated keys.

     Example: `case Toml.getField ("name", TomlBuild.table [TomlBuild.field ("name", TomlBuild.str "rune")]) of SOME v => Toml.equal (v, Toml.String "rune") | NONE => false` *)
  val table : Toml.table list -> Toml.value

  (* `arrayOfTables tables` constructs a `Toml.Array` of table values. *)
  val arrayOfTables : Toml.table list list -> Toml.value

  (* ---- Key & quoting helpers ---- *)

  (* `isBareKey s` is `true` iff `s` is non-empty and consists solely of ASCII
     letters, digits, `_`, and `-`.

     Example: `TomlBuild.isBareKey "serde_json-2" andalso not (TomlBuild.isBareKey "a.b")` *)
  val isBareKey : string -> bool

  (* `formatKey s` emits `s` as a bare key when legal, else as a properly
     escaped basic quoted key.

     Example: `TomlBuild.formatKey "a.b" = "\"a.b\""` *)
  val formatKey : string -> string

  (* `formatDottedKey ks` joins key segments `ks` with `.` using `formatKey`. *)
  val formatDottedKey : string list -> string
end
```

### 7. `TOML_PATH` (`lib/toml/toml_path_sig.sml`)

```sml
(* Typed TOML path expressions supporting native TOML dotted-key + index syntax
   and RFC 6901 JSON Pointer for querying and surgically updating TOML documents.

   Area: TOML *)
signature TOML_PATH =
sig
  (* A single navigation step in a TOML path. *)
  datatype segment =
      Key of string (* Table key segment, e.g. `package` or `"serde.json"`. *)
    | Index of int  (* 0-based (or negative from-end) array / array-of-tables index. *)
    | Append        (* Append-to-array (`-` in RFC 6901) target. *)
    | Wildcard      (* `[]` or `.*`: all array elements or all table values. *)
    | Recursive     (* `..`: recursive descent over all descendant values. *)

  (* A compiled path sequence from document root to target node(s). *)
  type path

  (* The root path (zero segments, targeting the root table). *)
  val root : path

  (* `fromSegments segs` builds a `path` from explicit segments. *)
  val fromSegments : segment list -> path

  (* `segments p` returns the segment list of `p`. *)
  val segments : path -> segment list

  (* `child (p, k)` appends `Key k` to `p`. *)
  val child : path * string -> path

  (* `index (p, i)` appends `Index i` to `p`. *)
  val index : path * int -> path

  (* `append p` appends the `Append` segment to `p`. *)
  val append : path -> path

  (* `concat (p1, p2)` concatenates `p1` followed by `p2`. *)
  val concat : path * path -> path

  (* `isConcrete p` is `true` iff `p` contains no `Wildcard` or `Recursive`
     segments (valid as a single-target update path). *)
  val isConcrete : path -> bool

  (* `equal (p1, p2)` tests structural path equality. *)
  val equal : path * path -> bool

  (* `parse s` parses a native TOML path (`""`, `"package.version"`,
     `"dependencies.\"serde-json\".features[0]"`, `"bin[-1].name"`,
     `"products[].price"`).

     Raises: `TomlPos.TomlError` (`Path`) on invalid syntax.

     Example: `TomlPath.toString (TomlPath.parse "package.version") = "package.version"` *)
  val parse : string -> path

  (* `toString p` renders `p` in canonical TOML path syntax. *)
  val toString : path -> string

  (* `parseJsonPointer s` parses an RFC 6901 JSON Pointer (`""`, `"/package/name"`,
     `"/bin/0/name"`, `"/a~1b/c~0d/-"`).

     Raises: `TomlPos.TomlError` (`Path`) on missing leading `/` or bad `~` escape. *)
  val parseJsonPointer : string -> path

  (* `toJsonPointer p` renders a concrete path as RFC 6901 JSON Pointer.

     Raises: `TomlPos.TomlError` (`Path`) if `p` contains wildcards or recursion. *)
  val toJsonPointer : path -> string

  (* `get (p, v)` evaluates concrete path `p` against `v`, returning `SOME target`
     or `NONE`. *)
  val get : path * Toml.value -> Toml.value option

  (* `getAll (p, v)` evaluates general path `p` (including wildcards and
     recursive descent) against `v`, returning all matched values in document order. *)
  val getAll : path * Toml.value -> Toml.value list

  (* `exists (p, v)` is `true` iff `p` matches at least one value in `v`. *)
  val exists : path * Toml.value -> bool
end
```

### 8. `TOML_DOC` (`lib/toml/toml_doc_sig.sml`)

```sml
(* Lossless dual physical/logical span-preserving Concrete Syntax Tree (CST) for
   minimal-diff updates of TOML 1.1.0 and 1.0.0 files.

   Untouched sections, entries, comments (header, section, inline, array-item,
   multiline-inline-table, footer), blank lines, key quoting, string styles,
   integer radices/underscores, and CRLF/LF line endings re-emit byte-for-byte
   verbatim (`TomlDoc.toString (TomlDoc.parse s) = s`). Modified values and
   inserted items match surrounding formatting cleanly.

   Area: TOML *)
signature TOML_DOC =
sig
  (* An immutable lossless CST for a TOML document. *)
  type doc

  (* Physical presentation form of a table inside a TOML document. *)
  datatype table_form =
      StandardHeader       (* `[a.b]` section block. *)
    | DottedKeys           (* `a.b.k = v` dotted-key entries in enclosing table. *)
    | InlineTable          (* `{ k = v, ... }` single-line inline table. *)
    | MultilineInlineTable (* TOML 1.1.0 multiline `{ \n  k = v,\n }` inline table. *)

  (* Physical presentation layout of an array literal. *)
  datatype array_layout =
      SingleLine (* `[1, 2, 3]` *)
    | MultiLine  (* One element per indented line with trailing comma. *)

  (* Diff summary reporting how much of the original source stayed verbatim. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenItems : int,
    insertedItems : int,
    deletedItems : int
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a lossless CST from `s` under `TomlConfig.default`.

     Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

     Raises: `TomlPos.TomlError` on syntax, UTF-8, provenance, or limit errors.

     Example: `let val s = "# header\n[pkg]\nname = \"rune\"  # inline\n" in TomlDoc.toString (TomlDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a lossless CST from `s` under `cfg`. *)
  val parseWith : TomlConfig.config -> string -> doc

  (* `parseBytes cfg bytes` parses a lossless CST from UTF-8 `bytes`. *)
  val parseBytes : TomlConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses a lossless CST from `path`. *)
  val parseFile : TomlConfig.config -> string -> doc

  (* `fromValue opts v` constructs a fresh `doc` formatted according to `opts`. *)
  val fromValue : TomlConfig.emit_config -> Toml.value -> doc

  (* ---- Projection & querying ---- *)

  (* `toValue d` resolves `d` into a `Toml.value` (`Table _`). *)
  val toValue : doc -> Toml.value

  (* `get (d, p)` returns the resolved `Toml.value` at concrete path `p`, or `NONE`. *)
  val get : doc * TomlPath.path -> Toml.value option

  (* `exists (d, p)` is `true` iff `p` resolves to a node in `d`. *)
  val exists : doc * TomlPath.path -> bool

  (* `keys (d, p)` returns the table keys at `p` in physical source order. *)
  val keys : doc * TomlPath.path -> string list

  (* ---- Surgical minimal-diff value & structure updates ---- *)

  (* `set (d, p, v)` updates or inserts `v` at concrete path `p`, preserving
     untouched sections, key quoting, `=` spacing, and any inline comment.

     Raises: `TomlPos.TomlError` (`Path` or `Patch`) if an ancestor is not a
     table/array or `p` is non-concrete. *)
  val set : doc * TomlPath.path * Toml.value -> doc

  (* `modify (d, p, f)` replaces the existing value `v` at `p` with `f v`. *)
  val modify : doc * TomlPath.path * (Toml.value -> Toml.value) -> doc

  (* `delete (d, p)` deletes the key, table section, or array element at `p`. *)
  val delete : doc * TomlPath.path -> doc

  (* `insertBefore (d, tblPath, existingKey, newKey, v)` inserts `(newKey, v)`
     directly before `existingKey` inside the table at `tblPath`. *)
  val insertBefore : doc * TomlPath.path * string * string * Toml.value -> doc

  (* `insertAfter (d, tblPath, existingKey, newKey, v)` inserts `(newKey, v)`
     directly after `existingKey` inside the table at `tblPath`. *)
  val insertAfter : doc * TomlPath.path * string * string * Toml.value -> doc

  (* `renameKey (d, tblPath, oldKey, newKey)` renames `oldKey` to `newKey` in
     place without disturbing its value, indentation, or comments. *)
  val renameKey : doc * TomlPath.path * string * string -> doc

  (* `mergeTable (d, tblPath, entries)` updates existing keys in place and
     appends new keys at the end of the table at `tblPath`. *)
  val mergeTable : doc * TomlPath.path * Toml.table -> doc

  (* `ensureTable (d, tblPath, form)` ensures a table exists at `tblPath`,
     creating it in presentation `form` if absent. *)
  val ensureTable : doc * TomlPath.path * table_form -> doc

  (* `appendArray (d, arrPath, v)` appends `v` to the array at `arrPath`. *)
  val appendArray : doc * TomlPath.path * Toml.value -> doc

  (* `prependArray (d, arrPath, v)` prepends `v` to the array at `arrPath`. *)
  val prependArray : doc * TomlPath.path * Toml.value -> doc

  (* `insertArrayAt (d, arrPath, idx, v)` inserts `v` at index `idx` of `arrPath`. *)
  val insertArrayAt : doc * TomlPath.path * int * Toml.value -> doc

  (* `appendTable (d, aotPath, tbl)` appends a new `[[aotPath]]` table section
     right after the existing array-of-tables block (or creates it if absent). *)
  val appendTable : doc * TomlPath.path * Toml.table -> doc

  (* `deleteTableAt (d, aotPath, idx)` deletes element `idx` of an array of tables. *)
  val deleteTableAt : doc * TomlPath.path * int -> doc

  (* ---- Comment & presentation style updates ---- *)

  (* `headerComment (d, p)` returns the comment block immediately preceding `p`. *)
  val headerComment : doc * TomlPath.path -> string option

  (* `setHeaderComment (d, p, c)` sets or removes the header comment above `p`. *)
  val setHeaderComment : doc * TomlPath.path * string option -> doc

  (* `inlineComment (d, p)` returns the trailing `# ...` comment on the line of `p`. *)
  val inlineComment : doc * TomlPath.path -> string option

  (* `setInlineComment (d, p, c)` sets or removes the inline comment at `p`. *)
  val setInlineComment : doc * TomlPath.path * string option -> doc

  (* `footerComment d` returns the trailing file-footer comment block of `d`. *)
  val footerComment : doc -> string option

  (* `setFooterComment (d, c)` sets or removes the trailing file-footer comment. *)
  val setFooterComment : doc * string option -> doc

  (* `setStringStyle (d, p, style)` changes the string presentation style at `p`. *)
  val setStringStyle : doc * TomlPath.path * TomlStream.string_style -> doc

  (* `setIntRadix (d, p, radix)` changes the integer radix formatting at `p`. *)
  val setIntRadix : doc * TomlPath.path * TomlStream.int_radix -> doc

  (* `setTableForm (d, p, form)` converts the table at `p` to `form`. *)
  val setTableForm : doc * TomlPath.path * table_form -> doc

  (* `setArrayLayout (d, p, layout)` switches the array at `p` between
     `SingleLine` and `MultiLine` layout. *)
  val setArrayLayout : doc * TomlPath.path * array_layout -> doc

  (* ---- Rendering & atomic file persistence ---- *)

  (* `toString d` renders `d` as UTF-8 TOML, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` as UTF-8 bytes (preserving leading BOM if parsed with one). *)
  val toBytes : doc -> Word8Vector.vector

  (* `diffStats d` reports preserved-vs-rewritten byte and item counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* `writeFile path d` atomically writes `d` to `path` via sibling temp file,
     `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
     and atomically writes back only if modified. *)
  val updateFile : TomlConfig.config -> string -> (doc -> doc) -> diff_stats
end
```

### 9. `TOML_CURSOR` (`lib/toml/toml_cursor_sig.sml`)

```sml
(* Pure functional Huet zipper over `TomlDoc.doc`.

   Provides O(1) parent, child, and sibling navigation together with local
   lossless CST edits without mutable pointers, mirroring `XmlCursor` and
   `YamlCursor`.

   Area: TOML *)
signature TOML_CURSOR =
sig
  (* A pure cursor focused on a table, array, or leaf value inside a `TomlDoc.doc`. *)
  type cursor

  (* `fromDoc d` focuses on the root table of `d`. *)
  val fromDoc : TomlDoc.doc -> cursor

  (* ---- Focus inspection ---- *)

  (* `currentValue c` returns the resolved `Toml.value` focused by `c`. *)
  val currentValue : cursor -> Toml.value

  (* `currentKey c` returns `SOME k` when focused on a table entry's value. *)
  val currentKey : cursor -> string option

  (* `currentIndex c` returns `SOME i` when focused on element `i` of an array. *)
  val currentIndex : cursor -> int option

  (* `path c` returns the concrete `TomlPath.path` from the document root to `c`. *)
  val path : cursor -> TomlPath.path

  (* ---- O(1) navigation ---- *)

  (* `parent c` moves up to the enclosing table or array, or `NONE` at root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the document root table. *)
  val root : cursor -> cursor

  (* `downKey (c, k)` moves from a table to the value bound to key `k`. *)
  val downKey : cursor * string -> cursor option

  (* `downIndex (c, i)` moves from an array to element `i` (0-based). *)
  val downIndex : cursor * int -> cursor option

  (* `firstChild c` moves to the first array element or first table entry. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last array element or last table entry. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling entry or item. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling entry or item. *)
  val prevSibling : cursor -> cursor option

  (* `children c` lists cursors for every direct child of `c` in document order. *)
  val children : cursor -> cursor list

  (* ---- Local lossless CST edits & zip-back ---- *)

  (* `replaceValue v c` replaces the focused value with `v`, preserving
     surrounding formatting and inline comment. *)
  val replaceValue : Toml.value -> cursor -> cursor

  (* `modifyValue f c` applies `f` to the focused `Toml.value`. *)
  val modifyValue : (Toml.value -> Toml.value) -> cursor -> cursor

  (* `delete c` removes the focused entry or element and returns a cursor
     focused on its parent (or `NONE` if deleting the document root). *)
  val delete : cursor -> cursor option

  (* `insertAfterArray v c` inserts `v` immediately after the focused array item. *)
  val insertAfterArray : Toml.value -> cursor -> cursor

  (* `insertAfterKey (k, v) c` inserts `(k, v)` immediately after the focused
     table entry. *)
  val insertAfterKey : string * Toml.value -> cursor -> cursor

  (* `setHeaderComment opt c` sets or clears the header comment of the focused item. *)
  val setHeaderComment : string option -> cursor -> cursor

  (* `setInlineComment opt c` sets or clears the inline comment of the focused item. *)
  val setInlineComment : string option -> cursor -> cursor

  (* `toDoc c` zips `c` back to the root and returns the updated lossless `TomlDoc.doc`. *)
  val toDoc : cursor -> TomlDoc.doc
end
```

---

## Testing, Conformance, Differential Oracles & Security Hardening

Verification is structured in five layers integrated directly into Rune's test
runner (`bin/rune-test`, `make test-lib`, `bin/rune-external tomlconf`, and
`make check`):

### 1. Embedded Specification, Temporal & Lossless-Update Suites (`tests/lib/toml/`)

Built on `lib/test/unit` and registered in `tests/runner/tools.sml` (always
offline, zero network dependency):

- `tests/lib/toml/spec.sml`: all official TOML 1.0.0 and 1.1.0 specification
  examples; the complete five-origin Table Provenance Matrix (`[a.b.c]` + `[a]`
  + `b.y = 2`, `[fruit]` + `apple.color = "red"` + `[fruit.apple]` vs
  `[fruit.apple.texture]`, inline table immutability, static array vs `[[aot]]`);
  TOML 1.0-vs-1.1 delta suite (multiline inline tables, trailing commas, `\e`,
  `\xHH`, optional seconds); strict UTF-8, bare-CR, control-char, and 4/5/6-quote
  multi-line string boundary cases.
- `tests/lib/toml/datetime.sml`: all four temporal types bridged to
  `lib/calendar`, proleptic year `0000` (`0000-02-29` valid, `1900-02-29`
  invalid), `-00:00` vs `Z` vs `+/-HH:MM`, 10+ fractional digit truncation
  (never rounding), `:60` rejection, `T`/`t`/space separator rules, and
  optional seconds gated on `V1_1` vs `V1_0`.
- `tests/lib/toml/json_bridge.sml`: `toJson`, `toJsonStrict`, `fromJson` under
  all three `null_policy` modes, `fromJsonStrict`, and `toTaggedJson` /
  `fromTaggedJson` round-trips across all 8 `toml-test` leaf tags and nested
  tables/arrays.
- `tests/lib/toml/update.sml`: golden minimal-diff tests over realistic
  commented configs (`Cargo.toml` with split `[package]` / `[dependencies]` /
  `[package.metadata]` and `[[bin]]` sections, `pyproject.toml` with PEP 621
  tables and inline tables, `mise.toml`, `hugo.toml`, CRLF Windows configs,
  dotted-key blocks, octal `0o755` permissions, multiline arrays with
  per-element comments), verifying exact expected byte diffs, `diffStats`,
  `TomlCursor` zipper edits, and atomic `TomlDoc.updateFile`.
- `tests/lib/toml/combinators.sml`: `TomlBuild` eager validation, `Toml.toDoc`
  / `Toml.pretty` semantic `role` annotations and width-wrapping, `TomlPath`
  native + RFC 6901 queries, and `TomlStream` pull/push/writer parity.

### 2. Property-Based Laws (`tests/lib/toml/props.sml` over `lib/test/property`)

1. **Adversarial Value Round-Trip Law:** For randomly generated `Toml.value`
   tables (arbitrary Unicode keys including `""`, `"a.b"`, `"\"'"`, control
   characters, 4-quote runs, `IntInf` / `Int64`, `-0.0` / `inf` / `nan`, all 4
   temporal types, nested arrays, inline tables, and arrays of tables),
   `Toml.equalSemantic (Toml.parse (Toml.encode v), v)` holds under both `V1_1`
   and `V1_0` (`emitV1_0`).
2. **Tagged-JSON Round-Trip Law:** `Toml.equal (Toml.fromTaggedJson (Toml.toTaggedJson v), v)`.
3. **Streaming Chunk-Boundary Invariance Law:** Splitting any valid UTF-8 TOML
   input at 1-byte, 2-byte, 3-byte, 7-byte, and random chunk boundaries through
   `TomlStream.feed` produces the exact same `(event * span)` sequence as
   whole-buffer parsing.
4. **Lossless Zero-Edit Identity Law:** For every valid generated commented
   multi-section TOML input `s`, `TomlDoc.toString (TomlDoc.parse s) = s`
   byte-for-byte.
5. **Minimal-Diff Preservation Law:** Editing a single leaf key in a generated
   multi-section commented TOML file leaves every untouched section verbatim in
   `diffStats` AND re-parses to the exact updated `Toml.value`.
6. **Cursor-Doc Equivalence Law:** `TomlDoc.toString (TomlCursor.toDoc (TomlCursor.replaceValue v c))`
   equals `TomlDoc.toString (TomlDoc.set (d, TomlCursor.path c, v))`.

### 3. Official `toml-lang/toml-test` v2 & Multi-Engine Runner (`bin/rune-external tomlconf`)

Implemented in pure SML in `tests/runner/tomlconf.sml` and registered in
`tests/runner/external-main.sml` (matching `xmlconf`, `sqliteconf`, and
`yamlconf`):

1. **Official `toml-lang/toml-test` v2.2.0 (`--suite DIR`):**
   Reads both `tests/files-toml-1.1.0` (under `TomlConfig.v1_1`) and
   `tests/files-toml-1.0.0` (under `TomlConfig.v1_0`) and verifies every case:
   - `invalid/*.toml` -> MUST raise `TomlPos.TomlError` (never succeed, never
     crash with `Subscript`/`Overflow`/non-`TomlError`).
   - `valid/*.toml` + `valid/*.json`:
     1. **Decoder check:** `Toml.equalSemantic (Toml.parseWith cfg tomlText, Toml.fromTaggedJson (Json.decode jsonText))`;
     2. **Encoder round-trip:** `Toml.equalSemantic (Toml.parseWith cfg (Toml.encodeWith emitOpts expected), expected)`;
     3. **Lossless CST identity:** `TomlDoc.toString (TomlDoc.parseWith cfg tomlText) = tomlText`;
     4. **1-byte chunk push invariance:** 1-byte `TomlStream.feed` produces identical events to `TomlStream.fromString`.
2. **Live Pre-Installed Python 3.12 stdlib `tomllib` Differential Oracle:**
   Cross-checks `lib/toml` (`TomlConfig.v1_0`) against Python 3.12's `tomllib`
   across a seeded differential corpus (valid round-trips, invalid rejections,
   1.0-vs-1.1 divergence pinning, and generated property cases; explicitly
   noting Python `datetime`'s year-`0000` limitation where TOML/RFC 3339 allows
   it).
3. **Optional Auto-Detected Live Host Oracles (skipped cleanly when absent):**
   - **`toml-test` v2 Go CLI:** invokes `toml-test test -toml=1.0` and
     `toml-test test -toml=1.1` against Rune's `-decoder` and `-encoder`
     subcommands built into `tomlconf`.
   - **`tomlkit` (Python) & `taplo` (Rust):** cross-checks lossless CST edits
     and TOML 1.0/1.1 formatting/validation on real-world manifests.
   - **`dasel` / `yq` (Go):** cross-checks dotted-path queries and updates.
4. **Offline `--no-oracle` Mode:**
   Runs bundled hard `toml-test` 1.0/1.1 vectors, provenance edge cases, and
   surgical diff checks with zero external processes or network access.

### 4. Adversarial Security & Bounded-Memory Proofs (`M11`)

Wired into `tests/runner/tools.sml` under `make test-lib` with hard VM heap
caps (`--heap-size 16777216 --heap-limit 16777216`):

- **`toml/@bomb-bound` (`tests/runner/toml-bomb-bound.sml`):** Proves six
  adversarial attack classes are cleanly rejected with `TomlPos.TomlError`
  (`Limit` / `Syntax` / `Utf8` / `ControlChar`) without OOM inside 16 MiB:
  1. **Deep array nesting bomb** (`a = [[[[...` 50,000 levels deep),
  2. **Deep inline-table nesting bomb** (`a = {a = {a = ...` 50,000 levels deep),
  3. **Giant dotted-key chain** (`a.a.a.a.... = 1` with 20,000 segments),
  4. **Huge integer / float exponent DoS** (10 MiB integer literal and `1e999999999`),
  5. **Key / table / array-element count flood** exceeding `maxKeys`/`maxTables`/`maxArrayItems`,
  6. **Malformed UTF-8, lone surrogates, bare CR & control-char fuzz inputs**.
- **`toml/@stream-bound` (`tests/runner/toml-stream-bound.sml`):** Streams
  >= 256 MiB of multi-table TOML (> 2,000,000 events) through
  `TomlStream.fromChunks` + `TomlStream.fold` inside a hard 16 MiB VM heap
  (mirroring `xml/@stream-bound` and `yaml/@stream-bound`), proving
  $O(\text{depth})$ constant live memory and 63-bit byte offsets above 256 MiB.

### 5. Benchmarks & Standalone `RuneOnly` Examples (`M12`)

- **Benchmarks (`tests/lib/toml/bench.sml`, `-O2 --count`):**
  Measures instructions, allocated bytes, allocated objects, and throughput
  (MiB/s) across four workloads: (a) streaming `TomlStream.fold` on a 5 MiB
  multi-table TOML file, (b) `Toml.parse` on a 1 MiB `Cargo.lock`-shaped
  manifest, (c) `Toml.encode` throughput, and (d) `TomlDoc` surgical 1-key
  update on a 10,000-line commented TOML file vs. full `Toml.parse` +
  `Toml.encode`.
- **Three standalone examples under `examples/toml/`** (registered in
  `tests/runner/exampleprojects.sml` with `gate = RuneOnly`):
  1. **`examples/toml/inspect_and_convert.build` (`inspect_and_convert.sml`):**
     Parses a TOML 1.1.0 project config with all 4 temporal types and multiline
     inline tables, renders syntax-annotated `Pretty.doc` output (`Toml.toDoc`),
     and converts to both plain `lib/json` and `toml-test` tagged JSON.
  2. **`examples/toml/cargo_updater.build` (`cargo_updater.sml`):**
     Demonstrates real-world surgical lossless updates on commented `Cargo.toml`
     and `pyproject.toml` files via `TomlDoc`, `TomlPath`, and `TomlCursor` --
     bumping versions, updating inline-table dependencies, adding comments,
     appending a `[[bin]]` section, and printing `TomlDoc.diffStats` and the
     minimal diff.
  3. **`examples/toml/stream_filter.build` (`stream_filter.sml`):**
     Constant-memory streaming filter/projector over a large `Cargo.lock`-style
     `[[package]]` stream using `TomlStream.fromBinStream` and
     `TomlStream.writerToTextStream`.

---

## Milestones & Completion Gates (`M1`-`M13`)

### M1: `lib/toml` Scaffold, `TomlPos`, `TomlConfig` & `TomlDateTime`

- **Scope:** Create `lib/toml/{README.md, library.build}`, `toml_pos{_sig,}.sml`,
  `toml_config{_sig,}.sml`, and `toml_datetime{_sig,}.sml`. Implement all four
  temporal types over `lib/calendar`, strict RFC 3339 + TOML 1.1.0 optional
  seconds parsing, 9-digit nanosecond precision with strict truncation of 10th+
  digits, proleptic year `0000..9999` validation, `-00:00` vs `Z` vs `+/-HH:MM`,
  and canonical formatting.
- **Pitfalls:** Reject `:60`, reject tab between date and time (only `'T'`,
  `'t'`, or `' '` `0x20`), reject trailing `.` without fractional digits
  (`12:00:00.`), reject offset hours `>= 24` or minutes `>= 60`, and enforce
  strictly 4-digit years and 2-digit months/days/hours/minutes/seconds.
- **Gate:** `tests/lib/toml/datetime.sml` green under `bin/rune-test`;
  `bin/runedoc --lint lib/toml/*.sml` passes.

### M2: Strict UTF-8 Lexer (`toml_lexer.sml`) & Five-Origin Table State Machine (`toml_table_state.sml`)

- **Scope:** Implement `toml_lexer.sml` (strict UTF-8 via `Utf8`, bare-CR and
  control-char rejection everywhere, bare/quoted keys, all 4 string styles with
  leading newline trimming, line-ending backslash trimming, 4/5-quote ending
  rules, `\e` and `\xHH` gated on `V1_1`, `\u`/`\U` scalar validation, 4 integer
  radices + underscore/leading-zero rules + `Int64` check, IEEE-754 floats,
  comments, 63-bit byte spans) and `toml_table_state.sml` implementing the full
  5-origin Table Provenance Transition Matrix.
- **Pitfalls:** `\xHH` in TOML 1.1.0 encodes Unicode scalar `U+00HH` as UTF-8
  (so `\xE9` yields the 2-byte UTF-8 sequence `0xC3 0xA9`, *not* raw byte
  `0xE9`!); bare keys like `1234`, `true`, `inf`, `1979-05-27` are valid string
  keys (never parsed as numbers/dates when left of `=` or inside `[...]`);
  multi-line strings are forbidden as keys; spaces before the initial newline
  after `"""` or `'''` must *not* be trimmed.
- **Gate:** Lexer and table-provenance unit tests pass with zero warnings under
  `RUNE_LINT=2`.

### M3: `TomlStream` Pull Reader, Pure Push Decoder & Streaming Writer

- **Scope:** Implement `toml_parser.sml` and `toml_stream{_sig,}.sml`: pull
  reader (`fromString`, `fromSubstring`, `fromBytes`, `fromBinStream`,
  `fromTextStream`, `fromChunks`, `next`, `fold`, `app`, `toList`), pure
  incremental `pushDecoder`/`feed`/`finishPush`, optional `Comment` events, and
  streaming event writer (`writerToSink`, `writerToTextStream`,
  `writerToBinStream`, `writeEvent`, `finishWriter`).
- **Pitfalls:** Chunk boundaries splitting multi-byte UTF-8 sequences, `\r\n`,
  `"""` / `'''`, `[[` / `]]`, or date-time space separators (`1979-05-27 07:32`)
  across 1-byte `feed` slices; multiline inline tables with comments and
  trailing commas accepted in `V1_1` and strictly rejected in `V1_0`; missing
  newline between two key-value pairs on the same line (`a = 1 b = 2`) rejected.
- **Gate:** Streaming unit tests + 1-byte chunk-boundary invariance tests pass.

### M4: `Toml` Data ADT, JSON Bridge & `toml-test` Tagged-JSON Codec

- **Scope:** Implement `toml_sig.sml` and the parsing/data/JSON halves of
  `toml.sml`: full TOML 1.1.0 & 1.0.0 table construction using
  `toml_table_state.sml`, `equal`/`equalSemantic`/`compare`, all typed
  accessors, `toJson`/`toJsonStrict`/`fromJson`/`fromJsonStrict`, and native
  `toTaggedJson`/`fromTaggedJson`.
- **Pitfalls:** In `fromTaggedJson`, distinguish a genuine TOML table whose
  keys happen to be `"type"` and `"value"` (whose values are themselves tagged
  objects `{"type": "string", "value": ...}`) from a `toml-test` leaf object
  (whose `"type"` and `"value"` fields are raw JSON strings!). Preserve `-0.0`
  vs `+0.0` and distinguish `Int` from `Float` cleanly.
- **Gate:** `tests/lib/toml/json_bridge.sml` and core parsing tests pass.

### M5: Human-Readable & Canonical Emitter, `Pretty.doc` & `TomlBuild`

- **Scope:** Implement `toml_emitter.sml`, `Toml.encode`/`encodeWith`/
  `encodeTable`/`writeFile` (atomic temp + `fsync` + `rename`),
  `Toml.toDoc`/`pretty`/`prettyWith` over `lib/pretty` with semantic `role`
  annotations, and `toml_build{_sig,}.sml`.
- **Pitfalls:** Emit scalar/array/inline-table keys of a table *before* its
  sub-table `[section]` and `[[aot]]` headers (otherwise scalar keys emitted
  after a `[sub]` header would belong to `[sub]` instead of the parent table!);
  always emit ASCII `-` (never SML `~`), lowercase `inf`/`-inf`/`nan`, and `.0`
  on integral floats; never emit TOML 1.1.0 syntax (`\e`, `\xHH`, multiline
  inline tables, omitted seconds) when `#version opts = V1_0`; escape control
  chars (`\b`, `\t`, `\n`, `\f`, `\r`, `\u00XX`) cleanly in basic strings.
- **Gate:** `tests/lib/toml/combinators.sml` and encode/decode round-trip tests
  pass under both `V1_1` and `V1_0`.

### M6: `TomlDoc` Dual Physical/Logical Lossless CST Read Layer

- **Scope:** Implement `toml_cst.sml` and the parse/read/identity projection
  surface of `toml_doc{_sig,}.sml`. Capture exact byte spans for leading/
  trailing file trivia, every root entry, every `[table]` and `[[aot]]` section
  (header span, inline comment, entries, inter-section blank lines), dotted-key
  entries, inline tables, arrays (with per-item comments and trailing commas),
  key styles, string styles, integer radices/underscores, and CRLF/LF endings.
- **Pitfalls:** Out-of-order and split subtables (`[a.b]` followed by `[c]`
  followed by `[a.d]`), implicit super-tables later opened by `[a]`, dotted keys
  sharing prefixes (`a.b = 1` then `a.c = 2`), and arrays of tables with nested
  child sections (`[[fruit]]`, `[fruit.physical]`, `[[fruit.varieties]]`,
  `[[fruit]]`).
- **Gate:** `TomlDoc.toString (TomlDoc.parse s) = s` verified across all TOML
  1.0/1.1 spec examples, real-world manifests, CRLF files, and tricky comment
  layouts.

### M7: `TomlPath` & `TomlDoc` Surgical Minimal-Diff Updates + Atomic File I/O

- **Scope:** Implement `toml_path{_sig,}.sml` (native TOML dotted/index syntax
  + RFC 6901 JSON Pointer) and complete `toml_doc.sml`: `set`, `modify`,
  `delete`, `insertBefore`, `insertAfter`, `renameKey`, `mergeTable`,
  `ensureTable`, `appendArray`, `prependArray`, `insertArrayAt`, `appendTable`,
  `deleteTableAt`, comment/style/radix/table-form/array-layout setters,
  `diffStats`, and atomic `writeFile`/`updateFile`.
- **Pitfalls:**
  - Updating a value inside a dotted key (`a.b.c = 1`) must patch only `1`
    without rewriting `a.b.c = ` or its inline comment.
  - Inserting a new key into an existing `[table]` block must place it before
    the blank lines separating that block from the next `[other]` header.
  - Editing inside a single-line vs. TOML 1.1.0 multiline inline table must
    preserve comma/newline conventions and stay valid under the active version.
  - `appendTable` on `[[products]]` must insert after the last `[[products]]`
    block *and* any child `[products.sub]` / `[[products.sub]]` sections tied
    to that last element, never splitting a previous element from its subtables!
- **Gate:** `tests/lib/toml/update.sml` golden byte-diff tests and atomic
  `updateFile` tests pass.

### M8: `TomlCursor` Pure Huet Zipper

- **Scope:** Implement `toml_cursor{_sig,}.sml` with $O(1)$ Huet zipper
  navigation (`parent`, `root`, `downKey`, `downIndex`, `firstChild`,
  `lastChild`, `nextSibling`, `prevSibling`, `children`), `path` reconstruction,
  local lossless CST edits (`replaceValue`, `modifyValue`, `delete`,
  `insertAfterArray`, `insertAfterKey`, `setHeaderComment`, `setInlineComment`),
  and zip-back (`toDoc`).
- **Pitfalls:** Ensure `TomlDoc.toString (TomlCursor.toDoc (TomlCursor.replaceValue v c))`
  produces identical minimal-diff bytes to `TomlDoc.toString (TomlDoc.set (d, TomlCursor.path c, v))`.
- **Gate:** Cursor navigation and lossless-edit tests pass.

### M9: Full Embedded Spec Suite & `lib/test/property` QuickCheck Laws

- **Scope:** Complete `tests/lib/toml/{spec,datetime,json_bridge,update,combinators,props}.sml`
  covering all TOML 1.0.0 & 1.1.0 spec examples, 1.0-vs-1.1 deltas, golden
  manifest updates, and all six QuickCheck property laws.
- **Gate:** All `tests/lib/toml/*.sml` suites green under `bin/rune-test` with
  zero warnings under `RUNE_LINT=2`.

### M10: External Conformance & Differential Runner (`bin/rune-external tomlconf`)

- **Scope:** Implement `tests/runner/tomlconf.sml` and wire `tomlconf` into
  `tests/runner/external-main.sml` and `Makefile` (`EXTERNAL_SRCS`). Support:
  - `bin/rune-external tomlconf --suite DIR` against a `toml-lang/toml-test`
    v2.2.0 checkout (`tests/files-toml-1.1.0` AND `tests/files-toml-1.0.0`),
  - `--decoder-v11`, `--decoder-v10`, `--encoder-v11`, `--encoder-v10` stdio
    subcommands so the official `toml-test` Go CLI binary can also drive Rune
    directly,
  - live differential suites against host-installed **Python 3.12 stdlib
    `tomllib`**,
  - optional auto-detected adapters for **`toml-test`**, **`tomlkit`**,
    **`taplo`**, and **`dasel`/`yq`**,
  - deterministic `--no-oracle` offline mode.
  Fix every TOML 1.0.0 and 1.1.0 edge case exposed by `toml-test` v2.
- **Gate:** 100% pass on `toml-lang/toml-test` v2.2.0 for **both**
  `files-toml-1.1.0` and `files-toml-1.0.0` (decoder + encoder round-trip +
  CST zero-edit identity + 1-byte chunk push invariance), 100% pass on live
  Python 3.12 `tomllib` differential checks, and 100% pass on `--no-oracle`.

### M11: 16 MiB Fixed-Heap Bomb Proof & 256 MiB Streaming Proof

- **Scope:** Implement `tests/runner/toml-bomb-bound.sml` (`toml/@bomb-bound`)
  and `tests/runner/toml-stream-bound.sml` (`toml/@stream-bound`), wire both
  into `tests/runner/tools.sml` under `--heap-size 16777216 --heap-limit 16777216`.
- **Gate:** Both `lib/toml/@bomb-bound` and `lib/toml/@stream-bound` pass under
  `bin/rune-test` with peak live heap strictly <= 16 MiB.

### M12: `-O2 --count` Benchmarks & Three `RuneOnly` Examples

- **Scope:** Implement `tests/lib/toml/bench.sml` (`-O2 --count`) and three
  standalone examples under `examples/toml/` (`inspect_and_convert`,
  `cargo_updater`, `stream_filter`), each with its `.build` file registered in
  `tests/runner/exampleprojects.sml` (`gate = RuneOnly`).
- **Gate:** `ExampleProjects.audit ()` passes; all three examples build and run
  cleanly under `bin/rune-test`; benchmark numbers recorded in `## At the close`.

### M13: `runedoc` Pages, Repository Wiring & Final Verification Sign-Off

- **Scope:**
  - Complete 100% `runedoc` documentation across all 9 `lib/toml/*_sig.sml`
    files (usage heads, `Raises:`, executable `Example:` claims) and
    `lib/toml/README.md` (`<!-- Area: Data formats -->`).
  - Wire `toml` into:
    - [Makefile](../../../Makefile): `REPL_LIBS`, `DOCS_OVERVIEW`
      (`--library-page toml` and library cross-links), and `EXTERNAL_SRCS`,
    - [tests/runner/tools.sml](../../../tests/runner/tools.sml): `replLibs`,
      test library dependency map, `lib-toml-bomb-bound`,
      `lib-toml-stream-bound`,
    - [tests/runner/external-main.sml](../../../tests/runner/external-main.sml):
      `tomlconf`,
    - [tests/runner/exampleprojects.sml](../../../tests/runner/exampleprojects.sml):
      the three `examples/toml/*.build` projects (`gate = RuneOnly`),
    - [AGENTS.md](../../../AGENTS.md): add `lib/toml` and `examples/toml/` to
      the Rune-only libraries list.
  - Run `make docs`, `make check-docs`,
    `bin/rune-test run 'lib/toml/*' 'lib/examples/toml/*'`,
    `bin/rune-external tomlconf`, and full `make check` when requested.
  - Record final conformance counts, benchmark table, and verification summary
    in `## At the close`.
- **Gate:** `make docs`, `make check-docs`, `lib/toml/*` + `lib/examples/toml/*`
  suites, and `bin/rune-external tomlconf` pass with zero failures.

---

## At the close

All milestones `M0`-`M13` landed cleanly on 2026-12-11 with zero changes to
existing libraries (`lib/collections`, `lib/unicode`, `lib/json`, `lib/pretty`,
`lib/calendar`) or `tests/runner/libhosts.sml`:

- **Library (`lib/toml/`):** 9 sealed public signatures (`TomlPos`,
  `TomlConfig`, `TomlDateTime`, `TomlStream`, `Toml`, `TomlBuild`, `TomlPath`,
  `TomlDoc`, `TomlCursor`) plus 5 unexported demand-loaded helpers
  (`toml_lexer.sml`, `toml_table_state.sml`, `toml_parser.sml`,
  `toml_emitter.sml`, `toml_cst.sml`).
- **Official `toml-lang/toml-test` v2.2.0 & Live Oracle Conformance
  (`bin/rune-external tomlconf --suite /tmp/opencode/toml-test`):**
  **`1,377 PASS, 0 FAIL`**:
  - **`toml-test-1.1.0` (`files-toml-1.1.0`):** `681 / 681` PASS (every
    `invalid/` rejected; every `valid/` verified on decoder tagged-JSON
    equivalence, encoder round-trip, `TomlDoc` byte-exact zero-edit identity,
    and 1-byte chunk `TomlStream.feed` invariance).
  - **`toml-test-1.0.0` (`files-toml-1.0.0`):** `679 / 679` PASS (strict
    TOML 1.0.0 mode verified across all decoder, encoder, CST, and 1-byte push
    invariance checks).
  - **Live Python 3.12.3 stdlib `tomllib` differential oracle:** `12 / 12` PASS
    (bidirectional parse/re-encode agreement + 1.0-vs-1.1 rejection pinning).
  - **Offline `--no-oracle` goldens:** `5 / 5` PASS; optional `taplo` and
    `tomlkit` cleanly reported as `SKIP` (not installed).
- **Capped-Heap Security & Streaming Proofs (`M11`):**
  - `lib/toml/@bomb-bound`: `14 / 14` adversarial bomb checks rejected cleanly
    inside a hard `16 MiB` VM heap (`--heap-size 16777216 --heap-limit 16777216`).
  - `lib/toml/@stream-bound`: `268,447,200` bytes (`256 MiB`, `2,825,760`
    `[[package]]` tables, `11,303,040` keys) streamed in constant heap inside a
    hard `16 MiB` VM heap.
- **Benchmarks (`tests/lib/toml/bench.sml`, `-O2 --count`):**
  `58,004,353` instructions, `49,333,184` bytes allocated, `1,975,554` objects
  across 1,000-section stream fold, 400-section parse/encode, and 500-section
  surgical 1-key `TomlDoc` update (> 99% preserved bytes, 1 rewritten item).
- **Rune Test Runner & Documentation Verification:**
  - `bin/rune-test run 'lib/toml/*' 'lib/examples/toml/*' 'examples/inventory'`:
    **`19 / 19 PASS`** (12.0 s wall), covering all 7 `tests/lib/toml/*.sml`
    suites, `toml/@check`, `toml/@examples`, `toml/@bomb-bound`,
    `toml/@stream-bound`, all 3 standalone `RuneOnly` examples under
    `examples/toml/`, and `examples/inventory`.
  - `make docs && make check-docs`: **`47` generated pages** in
    `docs/lib/toml/`, updated `docs/lib/README.md`, and **`12 / 12 PASS`** on
    `docs-consistency`.

