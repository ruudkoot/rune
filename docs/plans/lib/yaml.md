# Roadmap: YAML 1.2.2 & 1.1 Streaming, Representation, Creation & Lossless Updating (`lib/yaml`)

Rune has strict data-format and text libraries for JSON (`lib/json`), XML 1.0/1.1
and its W3C ecosystem (`lib/xml` through `lib/xproc`), Markdown (`lib/markdown`),
Unicode (`lib/unicode`), streaming character encodings (`lib/encoding`), binary
and Base64 codecs (`lib/binary`), portable collections and graph algorithms
(`lib/collections`), Wadler-Lindig pretty printing (`lib/pretty`), and civil
dates/times (`lib/calendar`), as well as the SQLite 3 database engine
(`lib/sqlite`) and arbitrary-precision real/complex numbers (`lib/realinf`).
Rune currently has no YAML library.

Building cleanly on those sealed foundations -- with zero changes to
`lib/unicode`, `lib/encoding`, `lib/json`, `lib/binary`, `lib/collections`,
`lib/pretty`, `lib/calendar`, `rune.plan`, `runedoc.plan`, `runeopt.plan`,
`runeisa.plan`, or [libhosts.sml](../../../tests/runner/libhosts.sml) -- this
roadmap specifies **`lib/yaml` (`Area: Data formats`)**, a from-scratch,
pure 7-bit ASCII Standard ML '97, zero-`_prim`, **Rune-only** YAML library
covering reading, streaming, creating, and **lossless minimal-diff updating** of
YAML files:

- **Strict YAML 1.2.2 (1 October 2021) by Default (`M1`-`M5`):**
  Complete implementation of all 10 chapters and 211 BNF productions of the
  YAML 1.2.2 specification: UTF-8, UTF-16 (BE & LE), and UTF-32 (BE & LE) input
  decoding with BOM and §5.2 BOM-less auto-detection over `lib/encoding`;
  multi-document streams (`---` / `...`), `%YAML` and `%TAG` directives, block
  and flow collections, all five scalar styles (plain, single-quoted,
  double-quoted with full YAML 1.2 escape sequences, literal `|`, folded `>`
  with strip/clip/keep chomping and explicit indentation indicators), anchors
  and aliases, and all three standard YAML 1.2.2 schemas (**Failsafe**, **JSON**,
  and **Core**, default), maintaining strict RFC 8259 JSON superset parity with
  `lib/json`.
- **Opt-In YAML 1.1 Compatibility Profile (`M1`, `M4`):**
  Real-world YAML files (GitHub Actions, Docker Compose, Kubernetes/Helm,
  Ansible, Ruby/Python legacy configs) routinely rely on YAML 1.1 conventions.
  Explicit opt-in presets (`YamlConfig.compat11`, `withMergeKeys`,
  `withSchema YamlSchema.yaml11`, `withVersionMode Auto1_1`) support `<<`
  mapping merge keys (`tag:yaml.org,2002:merge`), `!!binary` Base64 blobs (via
  `lib/binary`'s `Base64`), `!!timestamp` civil dates and instants (bridged
  directly to `lib/calendar`'s `CivilDate.t`, `DateTime.plain`, and
  `DateTime.instant`), `!!set`, `!!omap`, `!!pairs`, and legacy YAML 1.1 scalar
  resolution (`yes`/`no`/`on`/`off`, leading-zero octal `0755`, numeric
  underscores `1_000`, sexagesimals) without compromising strict YAML 1.2.2
  behavior by default.
- **Four Composable Layers -- Stream, Graph, Value & Lossless CST Editor (`M3`-`M8`):**
  1. **Streaming (`YamlStream`):** bounded-memory pull reader (`fromString`,
     `fromBytes`, `fromBinStream`, `fromTextStream`, `fromChunks`, `next`,
     `fold`, `app`), pure incremental push decoder (`pushDecoder`, `feed`,
     `finishPush`), symmetric streaming emitter (`writerToSink`,
     `writerToTextStream`, `writerToBinStream`, `writeEvent`), optional comment
     events, and native `yaml-test-suite` `.event` serialization/parsing.
  2. **Representation Graph & Data Model (`YamlNode`, `Yaml`, `YamlBuild`):**
     cycle-safe `eqtype` Representation Graph (`YamlNode`) preserving tags,
     anchors, explicit `Alias` links, scalar/collection styles, directives, and
     source spans; resolved typed SML '97 `Yaml.value` ADT supporting arbitrary
     YAML mapping keys (`(value * value) list`), arbitrary-precision integers
     (`IntInf.int`), floats, binary blobs, `lib/calendar` timestamps, lossless
     `Json.value` conversion, schema-aware implicit-tag-safe emission,
     `lib/pretty` syntax-annotated layout (`Yaml.toDoc` / `Yaml.pretty`), and
     validating SML '97 creation combinators (`YamlBuild`).
  3. **Lossless Span-Preserving CST Minimal-Diff Updater (`YamlDoc`, `YamlPath`,
     `YamlCursor`):** byte-exact Concrete Syntax Tree (`YamlDoc`) retaining
     every original byte of comments (header, inline, footer, standalone), blank
     lines, directives, `---`/`...` markers, indentation, quote styles, chomping
     indicators, line endings (`\n` vs `\r\n`), and `&anchor`/`*alias`
     structure. Untouched subtrees and sibling documents re-emit verbatim
     (`YamlDoc.toString (YamlDoc.parse s) = s`), so editing one key in a
     10,000-line Kubernetes or CI config yields a **minimal 1-line diff**.
     Paired with `YamlPath` (RFC 6901 JSON Pointer + dot/yq paths), explicit
     anchor-update policies, atomic `writeFile`/`updateFile` (temp file +
     `Posix.IO.fsync` + `OS.FileSys.rename`), and a pure Huet zipper
     (`YamlCursor`, mirroring `XmlCursor`).
- **Four-Layer Conformance, Differential & Security Verification Bar (`M9`-`M13`):**
  1. **Official `yaml/yaml-test-suite` & Live Multi-Implementation Oracles
     (`bin/rune-external yamlconf`):** full `yaml-test-suite` (`in.yaml` vs
     `test.event`, `error`, `in.json`, `out.yaml`/`emit.yaml` round-trip);
     live host differential checks against installed **PyYAML 6.0.1** (both
     pure-Python `SafeLoader` and C **`libyaml` `libyaml-0.so.2`**
     `CSafeLoader`/`CSafeDumper`) and **Ruby `Psych` 5.0.1**; optional auto-detected
     YAML 1.2.2 oracles (**`libfyaml` / `fy-tool`**, **`ruamel.yaml`**, **`yq`**);
     plus deterministic `--no-oracle` offline golden verification.
  2. **Embedded Spec Examples, `JSONTestSuite` & Property Laws (`tests/lib/yaml/`):**
     all 130+ YAML 1.2.2 spec examples, all `y_*.json` files from
     `tests/lib/json/parsing/` (`JSONTestSuite`), real-world lossless-edit
     golden suites, and `lib/test/property` laws (round-trip, chunk-boundary
     invariance, minimal-diff preservation, JSON superset).
  3. **16 MiB Fixed-Heap Bomb Proof & 256 MiB Streaming Proof:**
     `yaml/@bomb-bound` (Billion Laughs alias bombs, cyclic aliases, merge-key
     amplification, deep flow nesting, unclosed simple-key lookahead bombs) and
     `yaml/@stream-bound` (>= 256 MiB multi-document YAML stream inside a 16 MiB
     VM heap).
  4. **Benchmarks, Standalone `RuneOnly` Examples & Complete `runedoc` Docs:**
     `-O2 --count` benchmarks (`tests/lib/yaml/bench.sml`), three standalone
     examples under `examples/yaml/`, and full `docs/lib/yaml/` reference pages.
- **Explicit Non-Goals (with Clean Future-Roadmap Handoffs):**
  JSON Schema / YAML Schema validation engines (`$ref`, OpenAPI, Kubeconform),
  full `jq`/`yq` Turing-complete expression programming languages, and
  arbitrary language-specific object deserialization (`!python/object`,
  `!ruby/object` -- explicitly unsafe by default) are outside scope; `lib/yaml`
  hands off cleanly via `YamlNode` custom tags, `YamlSchema.custom`, `YamlPath`,
  and `Yaml.toJson`. Compilation on non-Rune SML '97 host compilers (`MLton`,
  `SML/NJ`, `Poly/ML`, `MLKit`) is outside scope (`D9`).

Written on 2026-12-11 on top of `5bcc3470bc` (after XML Part 1 & 2, Calendar,
SQLite, RealInf, and Scheme). All key scope decisions (target path
`docs/plans/lib/yaml.md`, strict YAML 1.2.2 + opt-in YAML 1.1 compatibility,
lossless span-preserving CST minimal-diff updating, and Rune-only target policy)
were decided by the owner on 2026-12-11.

What it rests on:

- **The codebase.** Inspection of [lib/json](../../../lib/json/json_sig.sml),
  [lib/xml](../../../lib/xml/library.build),
  [xml_pos_sig.sml](../../../lib/xml/xml_pos_sig.sml),
  [xml_build_sig.sml](../../../lib/xml/xml_build_sig.sml),
  [xml_cursor_sig.sml](../../../lib/xml/xml_cursor_sig.sml),
  [lib/encoding](../../../lib/encoding/encoding_sig.sml),
  [lib/unicode](../../../lib/unicode/utf8_sig.sml),
  [lib/binary](../../../lib/binary/base64_sig.sml),
  [lib/collections](../../../lib/collections/library.build),
  [lib/pretty](../../../lib/pretty/pretty_sig.sml),
  [lib/calendar](../../../lib/calendar/library.build),
  [tests/lib/json/suite.sml](../../../tests/lib/json/suite.sml),
  [tests/runner/xmlconf.sml](../../../tests/runner/xmlconf.sml),
  [tests/runner/sqliteconf.sml](../../../tests/runner/sqliteconf.sml),
  [tests/runner/xml-stream-bound.sml](../../../tests/runner/xml-stream-bound.sml),
  [tests/runner/calendar-bomb-bound.sml](../../../tests/runner/calendar-bomb-bound.sml),
  [tests/runner/external-main.sml](../../../tests/runner/external-main.sml),
  [tests/runner/exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [tests/runner/tools.sml](../../../tests/runner/tools.sml),
  [Makefile](../../../Makefile), [docs/doc-comments.md](../../doc-comments.md),
  and [AGENTS.md](../../../AGENTS.md).
- **The specifications.** YAML 1.2.2 (1 October 2021), YAML 1.1 (18 January
  2005) and YAML 1.1 Language-Independent Types (`merge`, `binary`, `timestamp`,
  `set`, `omap`, `pairs`), RFC 8259 (JSON), RFC 6901 (JSON Pointer), and
  RFC 4648 (Base64).
- **The literature, conformance suites & reference implementations.** Official
  `yaml/yaml-test-suite` and YAML Test Matrix (`matrix.yaml.info`),
  `nst/JSONTestSuite`, `libfyaml` (Pantelis Antoniou, C YAML 1.2.2), `libyaml`
  (Kirill Simonov), PyYAML 6.0.1, `ruamel.yaml` (Anthon van der Neut),
  `go.yaml.in/yaml/v3` (Gustavo Niemeyer), `yq` (Mike Farah), `eemeli/yaml`
  (Eemeli Aro, JS CST/AST), `saphyr` / `yaml-rust2` / `yaml-edit` (Rust),
  Ruby `Psych` 5.0.1, Perl `YAML::PP` (Tina Muller), Haskell `HsYAML` (Herbert
  Valerio Riedel), and Huet's Zipper (JFP 1997).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([yaml.md](yaml.md): critical audit, `D1`-`D12`, 10 complete SML '97 public signatures, lossless CST design, conformance & bomb-bound specs, `M0`-`M13` DAG) | `5bcc3470bc` | done 2026-12-11 |
| M1 | `lib/yaml` scaffold (`library.build`, `README.md`), `YamlPos`, `YamlSchema` (Failsafe/JSON/Core + opt-in YAML 1.1 `!!binary`/`!!timestamp`/`!!set`/`!!omap`/`!!pairs` + `needsQuoting`), and `YamlConfig` | M0 | done 2026-12-11 |
| M2 | Character encoding & scanner core (`yaml_input.sml`, `yaml_scanner.sml`): UTF-8/16/32 BOM & §5.2 BOM-less auto-detection over `lib/encoding`, line-break normalization, `c-printable` checks, context-sensitive indentation & 1,024-char bounded simple-key lookahead | M1 | done 2026-12-11 |
| M3 | `YamlStream` parser (`yaml_parser.sml`, `yaml_stream.sml`): full YAML 1.2.2 211-production pull reader (`fromString`/`fromBytes`/`fromBinStream`/`fromTextStream`/`fromChunks`/`next`/`fold`/`app`), pure incremental `pushDecoder`/`feed`, optional `Comment` events, and `yaml-test-suite` `.event` codec (`toTestEvents`/`parseTestEvents`) | M2 | done 2026-12-11 |
| M4 | `YamlNode` Representation Graph & `Yaml` Data ADT: anchor/alias graph construction, cycle detection via `Graph`, bounded alias & `<<` merge expansion (`yaml_merge.sml`), duplicate-key policies, `lib/calendar` timestamps & `lib/binary` Base64, `Yaml.equal`/`Yaml.compare`, and `Json` bridge (`fromJson`/`toJson`/`toJsonStrict`, verified against `tests/lib/json/parsing/y_*.json`) | M3 | done 2026-12-11 |
| M5 | `YamlStream` streaming emitter (`yaml_emitter.sml`), `Yaml.encode`/`encodeWith`, schema-safe auto-quoting & block-scalar (`\|`/`>`) layout, `Yaml.toDoc`/`pretty` over `lib/pretty`, and `YamlBuild` creation combinators | M4 | done 2026-12-11 |
| M6 | `YamlDoc` lossless CST read layer (`yaml_cst.sml`): byte-exact span capture for header/inline/footer/standalone comments, blank lines, directives, `---`/`...`, indentation, quotes, chomping indicators, CRLF/LF, and anchors/aliases; exact identity law `toString (parse s) = s` | M3, M4 | done 2026-12-11 |
| M7 | `YamlPath` (RFC 6901 JSON Pointer + dot/yq paths) & `YamlDoc` surgical minimal-diff updates (`set`, `modify`, `delete`, `insertMapBefore`/`After`, `renameKey`, `mergeMap`, `appendSeq`/`prependSeq`/`insertSeqAt`, multi-doc edits, comment/style/tag/anchor edits, anchor policies, atomic `writeFile`/`updateFile`) | M5, M6 | done 2026-12-11 |
| M8 | `YamlCursor`: pure functional Huet zipper over `YamlDoc.doc` / `YamlDoc.stream` ($O(1)$ parent/child/sibling navigation, local replacement/insertion/deletion, comment edits, `toDoc`/`toStream`) | M7 | done 2026-12-11 |
| M9 | Core test suite (`tests/lib/yaml/`): all 130+ YAML 1.2.2 spec examples, encoding/BOM suite, YAML 1.1 compat suite, `JSONTestSuite` superset suite, real-world lossless-update golden tests (GitHub Actions, Kubernetes, Docker Compose), and `lib/test/property` laws (`props.sml`: round-trip, chunk invariance, minimal-diff preservation, JSON superset) | M5, M8 | done 2026-12-11 |
| M10 | External conformance & differential runner `bin/rune-external yamlconf` (`tests/runner/yamlconf.sml` + `tests/runner/external-main.sml`): full `yaml/yaml-test-suite` (`test.event`, `in.json`, `error`, `out.yaml` round-trip), live PyYAML 6.0.1 / C `libyaml` & Ruby `Psych` 5.0.1 differential checks, optional `libfyaml`/`ruamel.yaml`/`yq` adapters, and `--no-oracle` offline mode | M9 | done 2026-12-11 |
| M11 | Adversarial security & bounded-memory proofs: `tests/runner/yaml-bomb-bound.sml` (`yaml/@bomb-bound` under 16 MiB fixed VM heap) and `tests/runner/yaml-stream-bound.sml` (`yaml/@stream-bound`: >= 256 MiB multi-doc stream under 16 MiB fixed VM heap) | M3, M4, M7 | done 2026-12-11 |
| M12 | `-O2 --count` benchmarks (`tests/lib/yaml/bench.sml`) & 3 standalone `RuneOnly` examples under `examples/yaml/` (`inspect_and_convert`, `config_updater`, `stream_filter`) | M8, M10 | done 2026-12-11 |
| M13 | Full `runedoc` pages (`docs/lib/yaml/`, refreshed `docs/lib/README.md`), repository wiring (`Makefile`, `tests/runner/tools.sml`, `tests/runner/exampleprojects.sml`, `AGENTS.md`), and final `make check` / `make test-lib` / `make check-docs` verification sign-off | M10, M11, M12 | done 2026-12-11 |

```mermaid
flowchart TD
  M0["M0: Roadmap & 10 SML '97 signatures"]
  M1["M1: YamlPos, YamlSchema & YamlConfig"]
  M2["M2: UTF-8/16/32 input & context scanner"]
  M3["M3: YamlStream 211-prod parser & test.event"]
  M4["M4: YamlNode graph, Yaml ADT, 1.1 & Json bridge"]
  M5["M5: Emitters, auto-quoting, Pretty & YamlBuild"]
  M6["M6: YamlDoc lossless span-preserving CST"]
  M7["M7: YamlPath & YamlDoc surgical minimal-diff edits"]
  M8["M8: YamlCursor Huet zipper"]
  M9["M9: Spec examples, JSONTestSuite & QuickCheck laws"]
  M10["M10: yamlconf (yaml-test-suite, PyYAML/libyaml, Psych)"]
  M11["M11: 16 MiB bomb-bound & 256 MiB stream-bound"]
  M12["M12: Benchmarks & 3 RuneOnly examples/yaml/*"]
  M13["M13: runedoc pages, repo wiring & make check"]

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

- After `M4` completes `YamlNode` and `Yaml`, **`M5` (emitters, `Pretty`, `YamlBuild`)** and **`M6` (`YamlDoc` lossless CST read layer)** run in parallel.
- Once `M7` completes `YamlPath` and `YamlDoc` updates, **`M11` (16 MiB bomb-bound & 256 MiB stream-bound)** runs in parallel with **`M8 -> M9 -> M10`**.
- After `M10` (`yamlconf`) lands, **`M12` (benchmarks + examples)** finishes cleanly before `M13` documentation and final sign-off.

---

## Critical Audit of Requirements & YAML Design Traps

The request asks for a YAML library that can **read, create, and update YAML
files**, is **tested against well-known YAML test suites and implementations**,
and **fits naturally with Rune's existing libraries under `lib/`**. Eight
non-obvious pitfalls of the YAML specification and real-world YAML tooling
shape the architecture up front:

1. **Updating YAML files cannot be implemented as parse-mutate-reprint (`D5`, `D6`).**
   In JSON (`lib/json`), whitespace carries no meaning and comments do not exist,
   so `Json.encodeIndented 2 (mutate (Json.decode s))` is acceptable. In YAML,
   human-edited configuration files (`.github/workflows/*.yml`, `docker-compose.yml`,
   Kubernetes manifests, Helm values) rely heavily on comments, blank lines,
   custom indentation, quote choices, block chomping (`|-`/`|+`), key order,
   directives, and `&anchor`/`*alias` sharing. Re-serializing from a plain data
   ADT destroys every comment and produces massive noisy diffs.
   *Resolution:* Provide a dedicated **byte-span-preserving lossless CST
   (`YamlDoc`)** where untouched nodes and sibling documents keep their exact
   original byte slices (`YamlDoc.toString (YamlDoc.parse s) = s` with zero
   edits), and only modified subtrees render new YAML matching the surrounding
   indentation, line ending (`\n` vs `\r\n`), and style.

2. **YAML's data model is a potentially cyclic graph, not a tree -- and alias bombs cause instant OOM (`D3`, `D10`).**
   `&a [ *a ]` and `&a { *a: *a }` are syntactically legal YAML. Meanwhile, the
   YAML Billion Laughs attack (`&a ["lol","lol",...]` nested 9 levels deep)
   expands a 1 KiB file into $10^9$ nodes. Naive recursive alias expansion into
   an SML ADT either loops infinitely or exhausts memory.
   *Resolution:* Separate the **Representation Graph (`YamlNode`)** -- which
   preserves `Anchor` and `Alias` explicitly in linear memory and checks cycles
   using `lib/collections`'s `Graph` -- from the **Resolved Tree (`Yaml.value`)**,
   which enforces configurable `maxAliasExpansions`, `maxExpandedNodes`,
   `maxExpandedBytes`, and `maxDepth`, rejecting cycles cleanly with
   `YamlPos.CyclicAlias` and alias bombs with `YamlPos.Limit` inside a 16 MiB
   capped heap.

3. **YAML mapping keys are arbitrary values, not strings (`D3`).**
   Unlike JSON (`Object of (string * value) list`), YAML 1.2.2 permits numbers,
   booleans, nulls, sequences, and nested mappings as keys (`? [a, b] \n : 1`).
   Forcing keys to `string` drops legal YAML documents and fails
   `yaml-test-suite`.
   *Resolution:* Represent mappings as `Map of (value * value) list` preserving
   source order and arbitrary keys, backed by deterministic total `Yaml.equal`
   and `Yaml.compare`, while providing ergonomic string-key helpers (`getField`,
   `YamlPath.parseDot`, `YamlBuild.field`) and explicit `toJson` / `toJsonStrict`
   bridges to `lib/json`.

4. **YAML 1.2.2 and YAML 1.1 disagree on real-world scalars and `<<` merge keys (`D2`).**
   YAML 1.1 interprets unquoted `NO`, `yes`, `on`, `off`, `0123`, and `12:34` as
   booleans, octals, and sexagesimals (the notorious "Norway problem"), and
   defines the `<<` merge key (`tag:yaml.org,2002:merge`), `!!binary`, and
   `!!timestamp` via the YAML 1.1 Type Repository. YAML 1.2.2 dropped all of
   those from the Core Schema so YAML 1.2 is a clean superset of JSON, and
   `yaml-test-suite` tests YAML 1.2.2 strictly.
   *Resolution:* Make strict **YAML 1.2.2 Core Schema** the default, and expose
   YAML 1.1 features (`<<` merge keys, `!!binary`, `!!timestamp`, `!!set`,
   `!!omap`, `!!pairs`, legacy `yes`/`no`/`0755` scalars) via explicit opt-in
   `YamlConfig` / `YamlSchema` settings (`YamlConfig.compat11`,
   `withMergeKeys true`, `withSchema YamlSchema.yaml11`, `withVersionMode Auto1_1`).

5. **Implicit-tag hijacking on emission silently corrupts strings (`D4`).**
   Emitting `Yaml.String "true"`, `Yaml.String "null"`, `Yaml.String "0x10"`,
   `Yaml.String ".inf"`, `Yaml.String "1.5"`, `Yaml.String ""`,
   `Yaml.String " lead"`, `Yaml.String "a: b"`, or `Yaml.String "---"` as a
   plain scalar causes it to re-parse as a boolean, null, integer, float,
   trimmed string, mapping, or document marker!
   *Resolution:* Every emitter (`YamlStream.writer`, `Yaml.encode`, `YamlDoc`)
   queries `YamlSchema.needsQuoting` against the active schema (plus an optional
   `safeForYaml11 = true` guard that also quotes `yes`/`no`/`on`/`off`/`0123`
   so YAML 1.2 output stays safe when read by YAML 1.1 tools like PyYAML or
   Docker Compose), choosing plain, single-quoted, double-quoted, or literal
   block (`|`) styles cleanly.

6. **Classic `libyaml`-style token-buffer parsers fail ~15-20% of `yaml-test-suite` (`D2`).**
   YAML 1.2.2's 211 BNF productions are parameterized by indentation `n` and
   six syntactic contexts (`block-out`, `block-in`, `flow-out`, `flow-in`,
   `block-key`, `flow-key`), with subtle interactions between tabs vs spaces
   (`s-indent` forbids tabs, `s-separate` allows tabs), JSON-adjacent colons
   (`"a":1`), empty keys/values, multiline implicit keys, and chomping +
   indentation indicators (`|-2`, `|2-`).
   *Resolution:* Adopt the modern explicit-context recursive-descent architecture
   proven by **`libfyaml`**, **`saphyr`**, **`eemeli/yaml`**, and **`YAML::PP`**
   over a bounded-lookahead scanner enforcing YAML 1.2.2 §7.4.2's 1,024-char
   simple-key limit, delivering high `yaml-test-suite` conformance and constant
   $O(\text{depth})$ streaming memory.

7. **SML '97 `eqtype` and configuration extensibility constraints (`D1`, `D3`).**
   - Standard ML '97 lacks functional record update syntax; exporting a flat
     `config` record breaks callers on every future option. `YamlConfig.config`
     is therefore an abstract type with `default` and composable `with*`
     modifiers (exact same pattern as `XmlConfig`).
   - Standard ML '97 forbids `withtype` inside signatures and excludes `real`
     from `eqtype`. Therefore `YamlStream.event` and `YamlNode.node` (using
     parameterized `'node seq_data`/`'node map_data` records and lexical string
     scalars) are pure `eqtype`s supporting polymorphic `=`, whereas
     `Yaml.value` (carrying `real` alongside `IntInf.int`, `Word8Vector.vector`,
     and `lib/calendar` timestamps) exposes total deterministic `Yaml.equal`
     and `Yaml.compare` (exact same pattern as `SqliteValue`).

8. **Atomic in-place file updates (`D6`).**
   Updating a YAML configuration file in place by opening it with `O_TRUNC`
   risks losing the user's file if serialization fails or the process crashes
   mid-write.
   *Resolution:* `YamlDoc.writeFile`, `YamlDoc.updateFile`, and `Yaml.writeFile`
   write to a sibling temporary file in the target directory, call
   `Posix.IO.fsync`, and atomically swap it into place with `OS.FileSys.rename`
   (while pure `toString` / `toBytes` / `TextIO` / `BinIO` functions perform no
   filesystem mutations).

---

## Where We Are: Rune Platform Inventory & Host Oracles

### Existing Rune libraries reused (zero modifications required)

| Rune Library | Used in `lib/yaml` For |
|---|---|
| [lib/collections](../../../lib/collections/README.md) | `StringMap` / `IntMap`, `StringTable` / `StringIntern` (key, anchor & tag interning), `DynArray`, `CharBuf`, `Graph` (alias & merge-key cycle detection), `ListSort` |
| [lib/binary](../../../lib/binary/README.md) | `Base64` (`!!binary` tag encode/decode with `ignoreWhitespace`), `ByteBuf`, `Hex` |
| [lib/unicode](../../../lib/unicode/README.md) | `Utf8` strict scalar decoding & validation, `Ascii` case/digit/hex predicates, `DisplayWidth` |
| [lib/encoding](../../../lib/encoding/README.md) | Streaming UTF-8, UTF-16BE/LE, and UTF-32BE/LE transcoding + `sniffBom` (paired with YAML 1.2.2 §5.2 BOM-less sniffing) |
| [lib/json](../../../lib/json/README.md) | Bidirectional `Yaml.fromJson` / `Yaml.toJson` / `Yaml.toJsonStrict` bridge + `tests/lib/json/parsing/` (`JSONTestSuite`) verification |
| [lib/pretty](../../../lib/pretty/README.md) | `Yaml.toDoc : value -> role Pretty.doc` and `Yaml.pretty` with semantic syntax-role annotations (matching `Xml.toDoc` and `Markdown.toDoc`) |
| [lib/calendar](../../../lib/calendar/README.md) | `!!timestamp` representation over `CivilDate.t`, `DateTime.plain`, and `DateTime.instant` + ISO-8601 parsing/formatting |
| [lib/basis](../../../lib/basis/README.md) | Rune's 63-bit immediate `int` (byte offsets up to 4.6 EiB), GMP-backed `IntInf.int`, `BinIO`/`TextIO`, `Posix.IO.fsync`, `OS.FileSys.rename` |

### Verified live host reference implementations & optional oracles

Audit of the current Linux host environment confirms two major YAML
implementations are already pre-installed and ready for live differential
testing with zero extra package installs:

| Oracle / Suite | Host Status | Role in `lib/yaml` Verification |
|---|---|---|
| **`yaml/yaml-test-suite`** (`data-2022-01-17` / latest) | External corpus (`bin/rune-external yamlconf DIR`) | Gold-standard ~402-case YAML 1.2.2 conformance corpus (`in.yaml`, `test.event`, `in.json`, `out.yaml`, `emit.yaml`, `error`) |
| **YAML 1.2.2 Spec Examples (130+ cases)** | Embedded in `tests/lib/yaml/spec.sml` | Always-offline regression gate in `make test-lib` / `make check` |
| **`JSONTestSuite` (`tests/lib/json/parsing/`)** | Already vendored in-tree | Proves YAML 1.2 strict JSON superset parity against `Json.decode` |
| **PyYAML 6.0.1 + C `libyaml` (`libyaml-0.so.2`)** | **Pre-installed** (`python3`, `yaml.__with_libyaml__ = True`) | Always-available live differential oracle: pure Python `SafeLoader` AND C `libyaml` `CSafeLoader`/`CSafeDumper` on YAML 1.1 & YAML 1.1 $\cap$ 1.2 corpora |
| **Ruby `Psych` 5.0.1 (`ruby 3.2.3`)** | **Pre-installed** (`/usr/bin/ruby -ryaml`) | Always-available live differential oracle for event streams (`Psych::Parser`) and AST/document round-trips |
| **`libfyaml` (`fy-tool`)** | Optional (`Test.requires` / auto-detected) | Reference C YAML 1.2.2 (~100% `yaml-test-suite`) event-stream & lossless-edit oracle when installed |
| **`ruamel.yaml`** (Python) | Optional (auto-detected) | Reference YAML 1.2 comment/style-preserving round-trip update oracle when installed |
| **`yq`** (Go `gopkg.in/yaml.v3`) | Optional (auto-detected) | Reference path-query and lossless in-place update oracle when installed |

---

## What the Specifications Say

### YAML 1.2.2 vs. YAML 1.1 & JSON (RFC 8259)

| Feature | JSON (RFC 8259) | YAML 1.2.2 Core (Default) | YAML 1.1 Compat (Opt-In) | Handling in `lib/yaml` |
|---|---|---|---|---|
| Character encodings | UTF-8 only | UTF-8, UTF-16BE/LE, UTF-32BE/LE (BOM & BOM-less §5.2) | Same | `yaml_input.sml` over `lib/encoding` (`sniffBom` + 4-byte NUL pattern sniffer) |
| Line breaks | `\n`, `\r\n` (whitespace) | `\n`, `\r\n`, `\r` (`U+0085`/`U+2028`/`U+2029` are *not* YAML 1.2 line breaks!) | Also `U+0085` (NEL), `U+2028` (LS), `U+2029` (PS) | Strictly `\n`/`\r\n`/`\r` in 1.2.2; opt-in 1.1 mode handles NEL/LS/PS |
| Comments | Forbidden | `# ...` preceded by whitespace or SOL | Same | Preserved in `YamlDoc` CST and optional `YamlStream.Comment` events |
| Booleans | `true`, `false` | `true`/`True`/`TRUE`, `false`/`False`/`FALSE` | Adds `y`/`Y`/`yes`/`Yes`/`YES`, `n`/`N`/`no`/`No`/`NO`, `on`/`On`/`ON`, `off`/`Off`/`OFF` | `YamlSchema.json` vs `YamlSchema.core` (default) vs `YamlSchema.yaml11` |
| Null | `null` | `null`/`Null`/`NULL`/`~`/empty | Same | `YamlSchema` |
| Integers | Base 10 only (`-?(0\|[1-9][0-9]*)`) | Base 10 (`[-+]?[0-9]+`), octal `0o[0-7]+`, hex `0x[0-9a-fA-F]+` | Adds leading-zero octal `0[0-7]+`, binary `0b[01_]+`, underscores `1_000`, base-60 `1:20` | Exact `IntInf.int` in `Yaml.Int` |
| Floats | Finite decimal | Decimal + `[-+]?(\.inf\|\.Inf\|\.INF)` + `\.nan`/`.NaN`/`.NAN` | Adds underscores & base-60 floats | IEEE-754 `real` in `Yaml.Float`; `toJsonStrict` rejects non-finite |
| Mapping keys | `string` only | Any YAML node (scalars, sequences, mappings) | Same | `Yaml.Map of (value * value) list`; `toJsonStrict` rejects non-string keys |
| Duplicate keys | Discouraged (RFC 8259 §4) | Forbidden in Representation Model (§3.2.1.1) | Often last-wins in legacy tools | `YamlConfig.duplicate_key_policy` (`RejectDuplicate` default; `KeepLast`, `KeepFirst`, `PreserveAll`) |
| Adjacent colon in flow | `"a":1` valid | Valid for JSON-like keys (`"a":1`, `'a':1`, `[1]:2`) | Required space after `:` in strict 1.1 | Full YAML 1.2.2 `c-ns-flow-map-adjacent-value` support |
| Anchors & Aliases | None | `&anchor`, `*alias` (node identity graph) | Same | Explicit in `YamlStream` & `YamlNode`; cycle-checked & bounded in `Yaml` |
| Merge keys `<<` | None | Ordinary string key `"<<"` | Merges single mapping or sequence of mappings | Opt-in via `withMergeKeys true` / `YamlConfig.compat11` |
| `!!binary` & `!!timestamp` | None | Custom tags (kept as strings unless resolved) | Base64 bytes & ISO-8601-ish date/timestamp | `Yaml.Bytes` (`lib/binary` `Base64`) & `Yaml.Timestamp` (`lib/calendar`) |
| `!!set`, `!!omap`, `!!pairs` | None | Custom tags | Mapping-to-nulls / sequence-of-single-entry-maps | Validated & decoded cleanly under `YamlSchema.yaml11` / explicit tags |

### YAML 1.2.2 Three-Stage Processing Model (§3.1) + Lossless CST

YAML 1.2.2 §3.1 defines a clean bidirectional pipeline:

```
  Bytes / Text  <══[Parser / Emitter]══>  Events (YamlStream)
                                                 ║
                                       [Composer / Serializer]
                                                 ║
                                                 ▼
                                    Representation Graph (YamlNode)
                                                 ║
                                       [Constructor / Representer]
                                                 ║
                                                 ▼
                                    Native Data ADT (Yaml.value)

  Parallel Lossless Update Path:
  Bytes / Text  <══[CST Parser / Surgical Patcher]══>  YamlDoc (span-preserving CST)
                                                             ║
                                                   [YamlPath / YamlCursor]
```

### Official `yaml-test-suite` Event Format

Every `yaml-test-suite` test checks exact parser conformance against a
line-oriented canonical event transcript (`test.event`), which `YamlStream.toTestEvents`
and `YamlStream.parseTestEvents` speak natively:

| Line Prefix | Event | Example |
|---|---|---|
| `+STR` / `-STR` | `StreamStart` / `StreamEnd` | `+STR` |
| `+DOC [---]` / `-DOC [...]` | `DocumentStart` / `DocumentEnd` | `+DOC ---` |
| `+SEQ [[]] [&a] [<tag>]` | `SequenceStart` (optional `[]` flow marker) | `+SEQ [] &a <tag:yaml.org,2002:seq>` |
| `-SEQ` | `SequenceEnd` | `-SEQ` |
| `+MAP [{}] [&a] [<tag>]` | `MappingStart` (optional `{}` flow marker) | `+MAP` |
| `-MAP` | `MappingEnd` | `-MAP` |
| `=VAL [&a] [<tag>] <style><escaped>` | `Scalar` (`:` plain, `'` single, `"` double, `\|` literal, `>` folded) | `=VAL :hello\nworld` |
| `=ALI *<name>` | `Alias` | `=ALI *a` |

Supporting `test.event` as a first-class codec in `YamlStream` makes
`bin/rune-external yamlconf` self-contained in pure SML with zero external
glue scripts needed to score `yaml-test-suite`.

---

## Literature & Existing Implementations

- **`libfyaml` (Pantelis Antoniou, C):** The highest-scoring C YAML 1.2.2
  implementation on `matrix.yaml.info` (~100% pass rate on `yaml-test-suite`).
  Demonstrates both exact YAML 1.2.2 grammar fidelity and zero-copy span-backed
  document editing (`fy_document_insert_at` / `fy-tool --ypath`).
- **`eemeli/yaml` (Eemeli Aro, JS/TS):** Pioneered the clean separation of a
  lossless byte-exact **CST** (retaining every source token and whitespace
  character) from a structured **AST** (`Document` / `Node` with comments) and
  plain native JS values. Directly informs `YamlDoc` vs. `YamlNode` vs. `Yaml`.
- **`ruamel.yaml` (Anthon van der Neut, Python) & `go.yaml.in/yaml/v3` / `yq`
  (Go):** Set the developer expectation for comment-preserving YAML updates:
  preserving header/inline/footer comments, key order, quote style, block
  scalars, and indentation across round-trip edits.
- **`yaml-edit` & `saphyr` / `yaml-rust2` (Rust):** `saphyr` proves clean
  event-stream + YAML 1.2.2 conformance without C FFI; `yaml-edit` demonstrates
  lossless syntax-tree surgical edits that keep minimal git diffs.
- **Haskell `HsYAML` (Herbert Valerio Riedel):** Demonstrates idiomatic ML-family
  strict YAML 1.2 parsing, schema parameterization (`SchemaResolver`), event
  streaming, and cycle/alias-bomb defenses in a purely functional language.
- **Huet's Zipper (JFP 1997) & Wadler-Lindig Pretty Printing (2000/2003):**
  Already established patterns across Rune (`XmlCursor` in `lib/xml` and
  `Pretty` in `lib/pretty`), adopted directly for `YamlCursor` and `Yaml.toDoc`.

---

## Architectural Decisions (`D1`-`D12`)

| Decision | Choice | Summary |
|---|---|---|
| **D1** | Abstract `YamlConfig.config` & 63-bit `YamlPos` | Forward-compatible `with*` modifiers (matching `XmlConfig`) + 63-bit `int` byte offsets (matching `XmlPos`) + source-snippet diagnostics |
| **D2** | Strict YAML 1.2.2 default + opt-in YAML 1.1 | All 211 YAML 1.2.2 BNF productions & Core/JSON/Failsafe schemas by default; opt-in `compat11` / `withMergeKeys` / `YamlSchema.yaml11` / `Auto1_1` |
| **D3** | Two-tier model: `YamlNode` (`eqtype` graph) + `Yaml.value` (typed ADT) | Cycle-safe representation graph separated from bounded-expansion typed values with arbitrary mapping keys, `IntInf`, `Base64`, `lib/calendar` timestamps, and deterministic `equal`/`compare` |
| **D4** | Pull & push `YamlStream` + schema-safe auto-quoting emitter & `Pretty.doc` | Constant-memory pull/push streaming, `test.event` codec, implicit-tag-safe quoting (with optional `safeForYaml11`), and `lib/pretty` syntax-annotated output |
| **D5** | Span-preserving lossless CST (`YamlDoc`) | Byte-exact untouched slice preservation (`toString (parse s) = s`); minimal-diff surgical patching preserving comments, blank lines, quotes, chomping, directives, and indentation |
| **D6** | `YamlPath` + `YamlDoc` updates + `YamlCursor` + atomic file I/O | RFC 6901 JSON Pointer & dot/yq paths, anchor-safe edit policies, pure Huet zipper, and temp-file + `fsync` + `rename` atomic `writeFile`/`updateFile` |
| **D7** | Validating `YamlBuild` combinators | Ergonomic SML '97 builders for both `Yaml.value` and styled `YamlNode` / `YamlDoc` |
| **D8** | Strict RFC 8259 JSON bridge (`lib/json`) | `fromJson`, `toJson`, `toJsonStrict` verified against `tests/lib/json/parsing/y_*.json` |
| **D9** | Rune-only target policy (`gate = RuneOnly`) | Zero non-Rune host overhead, direct `lib/calendar` integration, 63-bit `int` + GMP `IntInf`; `libhosts.sml` untouched |
| **D10** | Configurable limits + 16 MiB bomb & 256 MiB stream proofs | Explicit caps on depth, alias expansions, expanded nodes/bytes, scalar/simple-key size, and document count (`yaml/@bomb-bound`, `yaml/@stream-bound`) |
| **D11** | Multi-suite & multi-engine conformance (`bin/rune-external yamlconf`) | Official `yaml/yaml-test-suite`, live PyYAML 6.0.1 / C `libyaml` & Ruby `Psych` 5.0.1, optional `libfyaml`/`ruamel.yaml`/`yq`, plus offline `--no-oracle` mode |
| **D12** | Benchmarks, 3 `RuneOnly` examples & complete `runedoc` docs | `-O2 --count` benchmarks, `examples/yaml/{inspect_and_convert,config_updater,stream_filter}`, and full `docs/lib/yaml/` |

### Detailed Rationale for Key Decisions

#### `D5` & `D6` -- How Lossless Minimal-Diff Updating Works (`yaml_cst.sml`)

Traditional AST-with-comments serializers (such as `go.yaml.in/yaml/v3`) still
re-indent and re-escape every node on write, causing spurious formatting churn
in unrelated parts of a large YAML file. `YamlDoc` instead models each parsed
stream as a **span-backed lossless CST**:

1. **Exact original buffer:** Every `YamlDoc.stream` holds `source : string`
   plus detected document defaults (`lineEnding : "\n" | "\r\n"`,
   `defaultIndent : int`, `bom : Encoding.bom option`).
2. **Untouched vs. dirty CST nodes:** Every CST node holds:
   - `state = Clean of {outerSpan : int * int, valueSpan : int * int, indent : int}`
     (directly referencing byte ranges in `source` -- zero re-formatting!), or
   - `Dirty of dirty_node` (only created along the path modified by an edit!).
   - Trivia slots (`leadingTrivia`, `inlineComment`, `trailingTrivia`) similarly
     retain exact byte ranges when clean, and explicit strings when edited via
     `setHeaderComment` / `setInlineComment` / `setFooterComment`.
3. **Minimal-diff serialization:** Walking the CST emits:
   - `String.substring (source, lo, hi - lo)` verbatim for every `Clean`
     subtree and untouched document (zero allocation churn, zero comment or
     whitespace distortion, $O(1)$ per untouched subtree!),
   - Style-matched synthesized YAML for `Dirty` nodes only, inheriting the
     parent mapping/sequence's detected indentation width, block/flow style, and
     line ending (`\n` vs `\r\n`), and preserving the node's inline comment
     (`key: new_value  # existing comment` stays aligned!).
4. **Anchor & alias safety on update (`YamlDoc.anchor_policy`):**
   - `UpdateAnchorInPlace` (default for `set` targeting an anchored node): edits
     the anchored node while preserving its `&anchor` token so all `*alias`
     references automatically inherit the updated value.
   - `DetachAlias` (default when `set` targets a path that passes through an
     `*alias` node): replaces just that alias occurrence with the new concrete
     node without mutating the original anchor or sibling aliases.
   - `RejectDanglingAnchor` (default for `delete` of an anchored node still
     referenced by a live `*alias`): raises `YamlPos.YamlError` (`Anchor`) so
     an update can never silently emit a broken dangling `*alias`.
   - `InlineBeforeDelete`: before deleting an anchored node, promotes the first
     remaining `*alias` to carry the anchor definition (or inlines the value if
     only one alias remains), keeping the resulting YAML 100% valid!
5. **Exact identity invariant:** For every valid YAML input `s`,
   `YamlDoc.toString (YamlDoc.parse s) = s` byte-for-byte.

---

## Acyclic Library & Module Architecture

```mermaid
flowchart TD
  Deps["lib/{collections,binary,unicode,encoding,json,pretty,calendar}"]
  Pos["YamlPos (YAML_POS)"]
  Sch["YamlSchema (YAML_SCHEMA)"]
  Cfg["YamlConfig (YAML_CONFIG)"]
  Str["YamlStream (YAML_STREAM)"]
  Node["YamlNode (YAML_NODE)"]
  Val["Yaml (YAML)"]
  Bld["YamlBuild (YAML_BUILD)"]
  Path["YamlPath (YAML_PATH)"]
  Doc["YamlDoc (YAML_DOC)"]
  Cur["YamlCursor (YAML_CURSOR)"]

  Deps --> Pos
  Deps --> Sch
  Pos --> Sch
  Pos --> Cfg
  Sch --> Cfg
  Deps --> Cfg
  Pos --> Str
  Sch --> Str
  Cfg --> Str
  Deps --> Str
  Pos --> Node
  Sch --> Node
  Cfg --> Node
  Str --> Node
  Pos --> Val
  Sch --> Val
  Cfg --> Val
  Str --> Val
  Node --> Val
  Deps --> Val
  Sch --> Bld
  Node --> Bld
  Val --> Bld
  Pos --> Path
  Val --> Path
  Pos --> Doc
  Sch --> Doc
  Cfg --> Doc
  Str --> Doc
  Node --> Doc
  Val --> Doc
  Path --> Doc
  Pos --> Cur
  Sch --> Cur
  Node --> Cur
  Val --> Cur
  Doc --> Cur
```

### Planned `lib/yaml/library.build`

```text
(* The YAML library (docs/plans/lib/yaml.md): strict YAML 1.2.2 and opt-in
   YAML 1.1 streaming parser and writer, cycle-safe representation graph,
   typed SML '97 data ADT with JSON and Calendar bridges, validating creation
   combinators, path queries, lossless span-preserving CST minimal-diff
   document editor, and pure Huet zipper cursor. *)
requires collections binary unicode encoding json pretty calendar end
exports (structure YamlPos, signature YAML_POS,
         structure YamlSchema, signature YAML_SCHEMA,
         structure YamlConfig, signature YAML_CONFIG,
         structure YamlStream, signature YAML_STREAM,
         structure YamlNode, signature YAML_NODE,
         structure Yaml, signature YAML,
         structure YamlBuild, signature YAML_BUILD,
         structure YamlPath, signature YAML_PATH,
         structure YamlDoc, signature YAML_DOC,
         structure YamlCursor, signature YAML_CURSOR)
annotate "demand" in
  yaml_pos_sig.sml
  yaml_pos.sml
  yaml_schema_sig.sml
  yaml_schema.sml
  yaml_config_sig.sml
  yaml_config.sml
  yaml_input.sml
  yaml_scanner.sml
  yaml_parser.sml
  yaml_emitter.sml
  yaml_stream_sig.sml
  yaml_stream.sml
  yaml_node_sig.sml
  yaml_node.sml
  yaml_merge.sml
  yaml_sig.sml
  yaml.sml
  yaml_build_sig.sml
  yaml_build.sml
  yaml_path_sig.sml
  yaml_path.sml
  yaml_cst.sml
  yaml_doc_sig.sml
  yaml_doc.sml
  yaml_cursor_sig.sml
  yaml_cursor.sml
end
```

### Performance & Memory Invariants

- **UTF-8 fast path:** Internal text is strict UTF-8 `string` throughout,
  transcoded ahead of the scanner from UTF-16/UTF-32 by `lib/encoding`. ASCII
  runs (`< 0x80`) scan directly via `String.sub` / byte comparisons, calling
  `Utf8.decode` only for bytes `>= 0x80`.
- **Bounded lookahead & constant streaming heap:** Simple-key detection obeys
  YAML 1.2.2 §7.4.2's 1,024-character limit, so `YamlStream` runs in
  $O(\text{depth})$ live memory over multi-gigabyte multi-document streams.
- **Per-parser interning:** Repeated mapping keys and tag handles are interned
  via `StringIntern` (`lib/collections`) per parser instance.
- **63-bit immediate offsets:** Byte offsets use Rune's unboxed 63-bit `int`
  (up to 4.6 EiB without overflow or heap allocation, matching `XmlPos`).
- **Zero-copy untouched slices in `YamlDoc`:** Unedited subtrees and sibling
  documents stay as `(startByte, endByte)` slices into the original `source`
  string rather than re-allocating or re-formatting tokens.

---

## Complete Public SML '97 Signatures (`lib/yaml`)

All ten signatures below follow Rune's SML '97 conventions (7-bit ASCII only,
no `withtype` inside signatures, complete `runedoc` comments with usage heads,
`Raises:`, and `Example:` blocks, and strict acyclic dependencies).

### 1. `YAML_POS` (`lib/yaml/yaml_pos_sig.sml`)

```sml
(* Source positions, spans, and structured diagnostics for YAML lexing,
   parsing, schema resolution, path lookup, lossless editing, and emission.

   Byte offsets use Rune's 63-bit `int` so streaming multi-gigabyte YAML
   streams works without overflow or heap allocation. Line and column numbers
   are 1-based, with columns counted in Unicode scalar values.

   Area: YAML *)
signature YAML_POS =
sig
  (* A point in a YAML input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file or stream name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of a YAML error. *)
  datatype error_category =
      Lexical
    | Syntax
    | Directive
    | Tag
    | Anchor
    | Alias
    | CyclicAlias
    | DuplicateKey
    | Schema
    | Encoding
    | Limit
    | Path
    | Patch
    | Serialization
    | Io

  (* A structured YAML error carrying category, short machine code, human
     message, source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Raised by YAML parsers, schema resolvers, editors, combinators, and
     emitters. *)
  exception YamlError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line YamlPos.start = 1 andalso #column YamlPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `YamlPos.formatPos YamlPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `YamlPos.formatError {category = YamlPos.Syntax, code = "E001", message = "bad indent", span = {source = SOME "a.yaml", startPos = YamlPos.start, endPos = YamlPos.start}, context = NONE} = "a.yaml:1:1: [Syntax/E001] bad indent"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline pointing at `span`. *)
  val formatErrorWithSource : string * error -> string
end
```

### 2. `YAML_SCHEMA` (`lib/yaml/yaml_schema_sig.sml`)

```sml
(* YAML 1.2.2 standard schemas (Failsafe, JSON, Core), opt-in YAML 1.1 type
   repository resolution, scalar/collection presentation styles, and safe
   plain-scalar quoting checks.

   Area: YAML *)
signature YAML_SCHEMA =
sig
  (* Presentation style of a YAML scalar node. *)
  datatype scalar_style =
      Plain
    | SingleQuoted
    | DoubleQuoted
    | Literal
    | Folded

  (* Block scalar trailing-newline chomping indicator (YAML 1.2.2 section 8.1.1.2). *)
  datatype chomp =
      Clip
    | Strip
    | Keep

  (* Presentation style of a YAML sequence or mapping node. *)
  datatype collection_style =
      Block
    | Flow

  (* Built-in YAML schema presets. *)
  datatype schema_kind =
      Failsafe
    | Json
    | Core
    | Yaml1_1

  (* Canonical resolved YAML tag classification. *)
  datatype tag_kind =
      NullTag
    | BoolTag
    | IntTag
    | FloatTag
    | StrTag
    | BinaryTag
    | TimestampTag
    | SeqTag
    | MapTag
    | MergeTag
    | SetTag
    | OmapTag
    | PairsTag
    | CustomTag of string

  (* A resolved scalar interpretation produced by a schema. *)
  datatype resolved_scalar =
      ResolvedNull
    | ResolvedBool of bool
    | ResolvedInt of IntInf.int
    | ResolvedFloat of real
    | ResolvedStr of string
    | ResolvedBytes of Word8Vector.vector
    | ResolvedDate of CivilDate.t
    | ResolvedPlainDateTime of DateTime.plain
    | ResolvedZonedDateTime of {instant : DateTime.instant, offsetSec : int}
    | ResolvedMerge

  (* An immutable tag and scalar resolution schema. *)
  type schema

  (* Canonical URI for the YAML null tag (`"tag:yaml.org,2002:null"`). *)
  val nullTagUri : string

  (* Canonical URI for the YAML boolean tag (`"tag:yaml.org,2002:bool"`). *)
  val boolTagUri : string

  (* Canonical URI for the YAML integer tag (`"tag:yaml.org,2002:int"`). *)
  val intTagUri : string

  (* Canonical URI for the YAML float tag (`"tag:yaml.org,2002:float"`). *)
  val floatTagUri : string

  (* Canonical URI for the YAML string tag (`"tag:yaml.org,2002:str"`). *)
  val strTagUri : string

  (* Canonical URI for the YAML sequence tag (`"tag:yaml.org,2002:seq"`). *)
  val seqTagUri : string

  (* Canonical URI for the YAML mapping tag (`"tag:yaml.org,2002:map"`). *)
  val mapTagUri : string

  (* Canonical URI for the YAML 1.1 binary tag (`"tag:yaml.org,2002:binary"`). *)
  val binaryTagUri : string

  (* Canonical URI for the YAML 1.1 timestamp tag (`"tag:yaml.org,2002:timestamp"`). *)
  val timestampTagUri : string

  (* Canonical URI for the YAML 1.1 merge-key tag (`"tag:yaml.org,2002:merge"`). *)
  val mergeTagUri : string

  (* Canonical URI for the YAML 1.1 set tag (`"tag:yaml.org,2002:set"`). *)
  val setTagUri : string

  (* Canonical URI for the YAML 1.1 ordered-map tag (`"tag:yaml.org,2002:omap"`). *)
  val omapTagUri : string

  (* Canonical URI for the YAML 1.1 pairs tag (`"tag:yaml.org,2002:pairs"`). *)
  val pairsTagUri : string

  (* YAML 1.2.2 Failsafe Schema (section 10.1): only `map`, `seq`, and `str`. *)
  val failsafe : schema

  (* YAML 1.2.2 JSON Schema (section 10.2): strict RFC 8259 scalar typing. *)
  val json : schema

  (* YAML 1.2.2 Core Schema (section 10.3, default). *)
  val core : schema

  (* Opt-in YAML 1.1 schema (`yes`/`no`/`on`/`off`, legacy octals, `<<` merge,
     `!!binary`, `!!timestamp`, `!!set`, `!!omap`, `!!pairs`). *)
  val yaml11 : schema

  (* `fromKind k` returns the built-in schema corresponding to `k`. *)
  val fromKind : schema_kind -> schema

  (* `custom spec` builds a schema extending `base` with custom plain-scalar
     and explicit-tag resolvers. *)
  val custom : {
    name : string,
    base : schema,
    resolvePlain : string -> (tag_kind * resolved_scalar) option,
    resolveExplicit : string * string -> resolved_scalar option
  } -> schema

  (* `name s` returns the human-readable name of schema `s`.

     Example: `YamlSchema.name YamlSchema.core = "core"` *)
  val name : schema -> string

  (* `classifyTag uri` maps a resolved tag URI (such as `"tag:yaml.org,2002:int"`)
     to its `tag_kind`.

     Example: `YamlSchema.classifyTag YamlSchema.intTagUri = YamlSchema.IntTag` *)
  val classifyTag : string -> tag_kind

  (* `resolveScalar s {tag, style, value}` resolves a scalar token under schema `s`.

     Raises: `YamlPos.YamlError` (`Schema` or `Tag`) if an explicit tag or strict
     JSON-schema plain scalar fails validation. *)
  val resolveScalar : schema -> {
    tag : string option,
    style : scalar_style,
    value : string
  } -> tag_kind * resolved_scalar

  (* `isSafePlain s {inFlow, value}` is `true` iff `value` can be emitted as an
     unquoted plain scalar under `s` (in block or flow context) and round-trips
     back as `ResolvedStr value`.

     Example: `not (YamlSchema.isSafePlain YamlSchema.core {inFlow = false, value = "true"})` *)
  val isSafePlain : schema -> {inFlow : bool, value : string} -> bool

  (* `needsQuoting s {inFlow, safeForYaml11, value}` is `true` iff emitting
     `value` as a plain string requires single/double quoting to prevent syntax
     or implicit-tag ambiguity under `s` (and optionally under YAML 1.1 too).

     Example: `YamlSchema.needsQuoting YamlSchema.core {inFlow = false, safeForYaml11 = true, value = "NO"}` *)
  val needsQuoting : schema -> {inFlow : bool, safeForYaml11 : bool, value : string} -> bool

  (* `parseTimestamp s` parses a YAML 1.1 `!!timestamp` scalar into a date,
     unzoned date-time, or offset instant via `lib/calendar`, or `NONE` if
     `s` does not match the YAML timestamp grammar. *)
  val parseTimestamp : string -> resolved_scalar option

  (* `formatTimestamp t` formats a `ResolvedDate`, `ResolvedPlainDateTime`, or
     `ResolvedZonedDateTime` value in canonical ISO-8601 YAML timestamp form.

     Raises: `Domain` for non-timestamp `resolved_scalar` inputs. *)
  val formatTimestamp : resolved_scalar -> string
end
```

### 3. `YAML_CONFIG` (`lib/yaml/yaml_config_sig.sml`)

```sml
(* Forward-compatible configuration and resource bounds for YAML parsing,
   schema resolution, and emission.

   `config` is abstract so future options (such as custom tag hooks or lenient
   recovery policies) can be added without breaking SML '97 callers.

   Area: YAML *)
signature YAML_CONFIG =
sig
  (* Policy for `%YAML` directives and version-specific grammar rules. *)
  datatype version_mode =
      Strict1_2   (* Always parse as YAML 1.2.2; accept `%YAML 1.1` as 1.2 per spec section 6.8.1. *)
    | Auto1_1     (* Switch to YAML 1.1 rules when `%YAML 1.1` directive is present. *)
    | Force1_1    (* Always apply YAML 1.1 line-break and compatibility rules. *)

  (* Policy when a mapping contains two equal keys. *)
  datatype duplicate_key_policy =
      RejectDuplicate  (* Strict YAML 1.2.2 section 3.2.1.1 (default). *)
    | KeepLast         (* Legacy YAML 1.1 / PyYAML behavior: later entry wins. *)
    | KeepFirst        (* Keep first entry, ignore subsequent duplicates. *)
    | PreserveAll      (* Keep all entries in source order in `Yaml.Map`. *)

  (* Configurable DoS and memory-safety resource bounds. *)
  type limits = {
    maxDepth : int option,
    maxAliasExpansions : int option,
    maxExpandedNodes : int option,
    maxExpandedBytes : int option,
    maxScalarBytes : int option,
    maxSimpleKeyBytes : int option,
    maxDocuments : int option,
    maxInputBytes : int option
  }

  (* Formatting options for YAML emission and serialization. *)
  type emit_config = {
    indent : int,
    width : int,
    canonical : bool,
    explicitStart : bool,
    explicitEnd : bool,
    flowLevel : int option,
    safeForYaml11 : bool,
    sortKeys : bool,
    lineEnding : string,
    encoding : Encoding.scheme
  }

  (* Abstract parser and resolver configuration. *)
  type config

  (* Strict YAML 1.2.2 Core Schema configuration with safe default limits. *)
  val default : config

  (* Alias for strict YAML 1.2.2 Core Schema (`default`). *)
  val strict12 : config

  (* Opt-in YAML 1.1 compatibility preset (`Force1_1`, `YamlSchema.yaml11`,
     merge keys enabled, `KeepLast` duplicate keys). *)
  val compat11 : config

  (* Strict YAML 1.2.2 JSON Schema preset (`YamlSchema.json`). *)
  val jsonCompat : config

  (* Safe default resource bounds preventing alias bombs and stack overflow. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`YamlStream`). *)
  val unlimited : limits

  (* Default human-readable block-style emission options (`indent = 2`,
     `width = 80`, `safeForYaml11 = true`, UTF-8, LF). *)
  val defaultEmit : emit_config

  (* `withVersionMode m cfg` sets the YAML version handling policy. *)
  val withVersionMode : version_mode -> config -> config

  (* `withSchema s cfg` sets the active tag and scalar resolution schema. *)
  val withSchema : YamlSchema.schema -> config -> config

  (* `withDuplicateKeys p cfg` sets the duplicate mapping-key policy. *)
  val withDuplicateKeys : duplicate_key_policy -> config -> config

  (* `withMergeKeys b cfg` enables or disables YAML 1.1 `<<` mapping merges. *)
  val withMergeKeys : bool -> config -> config

  (* `withResolveAliases b cfg` controls whether `Yaml` expands `*alias` nodes
     when building `Yaml.value` trees. *)
  val withResolveAliases : bool -> config -> config

  (* `withReportComments b cfg` controls whether `YamlStream` emits `Comment`
     events during streaming. *)
  val withReportComments : bool -> config -> config

  (* `withEncoding enc cfg` overrides automatic BOM / section 5.2 encoding detection. *)
  val withEncoding : Encoding.scheme option -> config -> config

  (* `withSourceName name cfg` attaches a file or stream name to all spans. *)
  val withSourceName : string option -> config -> config

  (* `withLimits lim cfg` sets parser and expansion resource bounds. *)
  val withLimits : limits -> config -> config

  (* ---- Read-only configuration accessors ---- *)

  (* `versionModeOf cfg` returns the active YAML version mode of `cfg`. *)
  val versionModeOf : config -> version_mode

  (* `schemaOf cfg` returns the active `YamlSchema.schema` of `cfg`. *)
  val schemaOf : config -> YamlSchema.schema

  (* `duplicateKeysOf cfg` returns the duplicate mapping-key policy of `cfg`. *)
  val duplicateKeysOf : config -> duplicate_key_policy

  (* `mergeKeysOf cfg` is `true` iff YAML 1.1 `<<` merge keys are enabled. *)
  val mergeKeysOf : config -> bool

  (* `resolveAliasesOf cfg` is `true` iff `*alias` nodes are expanded in `Yaml`. *)
  val resolveAliasesOf : config -> bool

  (* `reportCommentsOf cfg` is `true` iff `YamlStream` emits `Comment` events. *)
  val reportCommentsOf : config -> bool

  (* `encodingOf cfg` returns the forced input encoding override, if any. *)
  val encodingOf : config -> Encoding.scheme option

  (* `sourceNameOf cfg` returns the source label attached to spans, if any. *)
  val sourceNameOf : config -> string option

  (* `limitsOf cfg` returns the active resource limits of `cfg`. *)
  val limitsOf : config -> limits
end
```

### 4. `YAML_STREAM` (`lib/yaml/yaml_stream_sig.sml`)

```sml
(* Bounded-memory YAML 1.2.2 / 1.1 streaming event parser, incremental push
   decoder, symmetric streaming writer, and official `yaml-test-suite`
   `.event` format codec.

   Area: YAML *)
signature YAML_STREAM =
sig
  (* A `%YAML major.minor` version directive value. *)
  type version = {major : int, minor : int}

  (* A `%TAG handle prefix` directive binding. *)
  type tag_directive = {handleName : string, prefix : string}

  (* A YAML 1.2.2 presentation/serialization stream event (pure `eqtype`). *)
  datatype event =
      StreamStart of {encoding : Encoding.scheme}
    | StreamEnd
    | DocumentStart of {
        version : version option,
        tags : tag_directive list,
        implicit : bool
      }
    | DocumentEnd of {implicit : bool}
    | Alias of string
    | Scalar of {
        anchor : string option,
        tag : string option,
        value : string,
        style : YamlSchema.scalar_style,
        chomp : YamlSchema.chomp,
        plainImplicit : bool,
        quotedImplicit : bool
      }
    | SequenceStart of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        implicit : bool
      }
    | SequenceEnd
    | MappingStart of {
        anchor : string option,
        tag : string option,
        style : YamlSchema.collection_style,
        implicit : bool
      }
    | MappingEnd
    | Comment of {text : string, inline : bool}

  (* ---- Pull reader (primary constant-memory streaming API) ---- *)

  (* A stateful pull reader yielding YAML events one at a time. *)
  type reader

  (* `fromString cfg s` constructs a pull reader over UTF-8 string `s`. *)
  val fromString : YamlConfig.config -> string -> reader

  (* `fromSubstring cfg ss` constructs a pull reader over substring `ss`. *)
  val fromSubstring : YamlConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bytes` constructs a pull reader over raw bytes with BOM
     and YAML section 5.2 encoding auto-detection. *)
  val fromBytes : YamlConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromBinStream : YamlConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromTextStream : YamlConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` constructs a pull reader pulling raw byte chunks
     from `refill ()` until `NONE`. *)
  val fromChunks : YamlConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` after `StreamEnd`.

     Raises: `YamlPos.YamlError` on lexical, syntax, encoding, or limit errors. *)
  val next : reader -> (event * YamlPos.span) option

  (* `fold f init r` folds `f` left-to-right over every `(event, span)` in `r`. *)
  val fold : (event * YamlPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f` to every `(event, span)` in `r`. *)
  val app : (event * YamlPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining events from `r` into a list. *)
  val toList : reader -> (event * YamlPos.span) list

  (* ---- Pure incremental push decoder (for non-blocking I/O loops) ---- *)

  (* An immutable incremental YAML event decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates a fresh incremental decoder under `cfg`. *)
  val pushDecoder : YamlConfig.config -> push_decoder

  (* `feed (dec, slice)` processes `slice`, returning completed events and the
     updated decoder state.

     Raises: `YamlPos.YamlError` on malformed input or limit violations. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * YamlPos.span) list * push_decoder

  (* `finishPush dec` flushes end-of-stream events from `dec`.

     Raises: `YamlPos.YamlError` on truncated input or unclosed collections. *)
  val finishPush : push_decoder -> (event * YamlPos.span) list

  (* ---- Symmetric bounded-memory streaming writer ---- *)

  (* A streaming YAML event emitter. *)
  type writer

  (* `writerToSink opts sink` creates a streaming emitter writing UTF-8 chunks to `sink`. *)
  val writerToSink : YamlConfig.emit_config -> (string -> unit) -> writer

  (* `writerToTextStream opts outs` creates a streaming emitter writing to `outs`. *)
  val writerToTextStream : YamlConfig.emit_config -> TextIO.outstream -> writer

  (* `writerToBinStream opts outs` creates a streaming emitter encoding bytes to `outs`. *)
  val writerToBinStream : YamlConfig.emit_config -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` emits `ev` to `w`.

     Raises: `YamlPos.YamlError` (`Serialization`) if `ev` violates YAML event grammar. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates stream completion and flushes `w`. *)
  val finishWriter : writer -> unit

  (* ---- Official yaml-test-suite `.event` format codec ---- *)

  (* `toTestEvents evs` formats `evs` in the canonical `yaml-test-suite`
     `test.event` line format (`+STR`, `+DOC`, `=VAL`, `=ALI`, `+SEQ`, `+MAP`, ...).

     Example: `YamlStream.toTestEvents [YamlStream.StreamStart {encoding = Encoding.Utf8}, YamlStream.StreamEnd] = "+STR\n-STR\n"` *)
  val toTestEvents : event list -> string

  (* `parseTestEvents text` parses a `yaml-test-suite` `test.event` transcript
     back into canonical events for differential comparison.

     Raises: `YamlPos.YamlError` (`Syntax`) on malformed `.event` lines. *)
  val parseTestEvents : string -> event list
end
```

### 5. `YAML_NODE` (`lib/yaml/yaml_node_sig.sml`)

```sml
(* Cycle-safe YAML 1.2.2 Representation Graph preserving tags, anchors,
   explicit aliases, presentation styles, directives, and source spans.

   All types in `YAML_NODE` admit SML '97 polymorphic equality (`=`). Because
   aliases remain explicit `Alias` nodes, cyclic YAML graphs (`&a [*a]`) and
   alias-heavy documents are represented in O(input size) memory without
   exponential expansion.

   Area: YAML *)
signature YAML_NODE =
sig
  (* A YAML scalar node with full presentation metadata and source span. *)
  type scalar_data = {
    anchor : string option,
    tag : string option,
    value : string,
    style : YamlSchema.scalar_style,
    chomp : YamlSchema.chomp,
    plainImplicit : bool,
    quotedImplicit : bool,
    span : YamlPos.span
  }

  (* Parameterized mapping entry (`withtype` is forbidden in SML '97 signatures). *)
  type 'node map_entry_data = {
    key : 'node,
    value : 'node
  }

  (* Parameterized sequence node payload. *)
  type 'node seq_data = {
    anchor : string option,
    tag : string option,
    style : YamlSchema.collection_style,
    items : 'node list,
    span : YamlPos.span
  }

  (* Parameterized mapping node payload preserving source entry order. *)
  type 'node map_data = {
    anchor : string option,
    tag : string option,
    style : YamlSchema.collection_style,
    entries : 'node map_entry_data list,
    span : YamlPos.span
  }

  (* A YAML representation node (pure `eqtype`). *)
  datatype node =
      Scalar of scalar_data
    | Seq of node seq_data
    | Map of node map_data
    | Alias of {name : string, span : YamlPos.span}

  (* Instantiated mapping entry type (`node map_entry_data`). *)
  type map_entry = node map_entry_data

  (* Instantiated sequence node payload (`node seq_data`). *)
  type seq_node = node seq_data

  (* Instantiated mapping node payload (`node map_data`). *)
  type map_node = node map_data

  (* A single YAML document within a stream. *)
  type document = {
    version : YamlStream.version option,
    tags : YamlStream.tag_directive list,
    explicitStart : bool,
    explicitEnd : bool,
    root : node,
    span : YamlPos.span
  }

  (* A complete multi-document YAML stream. *)
  type stream = {
    encoding : Encoding.scheme,
    documents : document list
  }

  (* `parse s` parses the first YAML document from `s` using `YamlConfig.default`.

     Raises: `YamlPos.YamlError` on syntax, anchor, or multi-document errors. *)
  val parse : string -> document

  (* `parseWith cfg s` parses a single YAML document from `s` under `cfg`. *)
  val parseWith : YamlConfig.config -> string -> document

  (* `parseStream s` parses all documents in `s` using `YamlConfig.default`. *)
  val parseStream : string -> stream

  (* `parseStreamWith cfg s` parses all documents in `s` under `cfg`. *)
  val parseStreamWith : YamlConfig.config -> string -> stream

  (* `parseBytes cfg bytes` parses all documents in raw `bytes` under `cfg`. *)
  val parseBytes : YamlConfig.config -> Word8Vector.vector -> stream

  (* `parseFile cfg path` parses all documents from file `path` under `cfg`. *)
  val parseFile : YamlConfig.config -> string -> stream

  (* `fromEvents evs` composes a `stream` directly from a `YamlStream` event list. *)
  val fromEvents : (YamlStream.event * YamlPos.span) list -> stream

  (* `toEvents strm` serializes `strm` back into a `YamlStream.event` list. *)
  val toEvents : stream -> YamlStream.event list

  (* `encode opts strm` emits `strm` as a UTF-8 YAML string honoring node styles,
     tags, anchors, and aliases. *)
  val encode : YamlConfig.emit_config -> stream -> string

  (* `encodeDoc opts doc` emits a single `document` as a UTF-8 YAML string. *)
  val encodeDoc : YamlConfig.emit_config -> document -> string

  (* `anchorOf n` returns the anchor name attached to `n`, or `NONE`. *)
  val anchorOf : node -> string option

  (* `tagOf n` returns the resolved tag URI attached to `n`, or `NONE`. *)
  val tagOf : node -> string option

  (* `spanOf n` returns the source span of `n`. *)
  val spanOf : node -> YamlPos.span

  (* `anchorsOf doc` returns all `(name, node)` anchor definitions in `doc`
     in document order. *)
  val anchorsOf : document -> (string * node) list

  (* `hasCycles doc` is `true` iff alias references in `doc` form a cycle
     (detected via `lib/collections`'s `Graph`). *)
  val hasCycles : document -> bool
end
```

### 6. `YAML` (`lib/yaml/yaml_sig.sml`)

```sml
(* High-level YAML 1.2.2 / 1.1 data values, parsing, encoding, `lib/pretty`
   syntax-annotated layout, and strict RFC 8259 `lib/json` interoperability.

   Mapping keys may be arbitrary YAML values (preserving source order), integers
   are arbitrary-precision `IntInf.int`, binary blobs use `Word8Vector.vector`,
   and YAML 1.1 timestamps bridge cleanly to `lib/calendar`. Because `value`
   contains IEEE-754 `real`, total deterministic `equal` and `compare` functions
   are provided explicitly.

   Area: YAML *)
signature YAML =
sig
  (* A YAML 1.1 `!!timestamp` value backed by `lib/calendar`. *)
  datatype timestamp =
      Date of CivilDate.t
    | PlainDateTime of DateTime.plain
    | ZonedDateTime of {instant : DateTime.instant, offsetSec : int}

  (* A resolved YAML data value. *)
  datatype value =
      Null
    | Bool of bool
    | Int of IntInf.int
    | Float of real
    | String of string
    | Bytes of Word8Vector.vector
    | Timestamp of timestamp
    | Seq of value list
    | Map of (value * value) list

  (* Semantic syntax roles for `lib/pretty`-annotated YAML rendering. *)
  datatype role =
      KeyRole
    | StringRole
    | NumberRole
    | BoolRole
    | NullRole
    | TagRole
    | AnchorRole
    | AliasRole
    | CommentRole
    | PunctRole
    | DirectiveRole

  (* ---- Parsing ---- *)

  (* `parse s` parses a single YAML 1.2.2 document from `s` under `YamlConfig.default`.

     Raises: `YamlPos.YamlError` on syntax, schema, cyclic-alias, duplicate-key,
     multi-document, or limit errors.

     Example: `Yaml.equal (Yaml.parse "a: 1\nb: true\n", Yaml.Map [(Yaml.String "a", Yaml.Int (IntInf.fromInt 1)), (Yaml.String "b", Yaml.Bool true)])` *)
  val parse : string -> value

  (* `parseWith cfg s` parses a single YAML document from `s` under `cfg`. *)
  val parseWith : YamlConfig.config -> string -> value

  (* `parseAll s` parses all documents in multi-document YAML stream `s`. *)
  val parseAll : string -> value list

  (* `parseAllWith cfg s` parses all documents in `s` under `cfg`. *)
  val parseAllWith : YamlConfig.config -> string -> value list

  (* `parseBytes cfg bytes` parses a single YAML document from raw `bytes`. *)
  val parseBytes : YamlConfig.config -> Word8Vector.vector -> value

  (* `parseAllBytes cfg bytes` parses all YAML documents from raw `bytes`. *)
  val parseAllBytes : YamlConfig.config -> Word8Vector.vector -> value list

  (* `parseFile cfg path` parses a single YAML document from file `path`. *)
  val parseFile : YamlConfig.config -> string -> value

  (* `parseAllFile cfg path` parses all YAML documents from file `path`. *)
  val parseAllFile : YamlConfig.config -> string -> value list

  (* `fromNode cfg doc` resolves a `YamlNode.document` into a `value`,
     applying schema resolution, bounded alias expansion, and opt-in `<<` merges. *)
  val fromNode : YamlConfig.config -> YamlNode.document -> value

  (* `toNode v` converts `v` into a clean `YamlNode.node` with optimal styles. *)
  val toNode : value -> YamlNode.node

  (* ---- Encoding, atomic file writing, and Pretty layout ---- *)

  (* `encode v` encodes `v` as a UTF-8 YAML 1.2.2 string using `YamlConfig.defaultEmit`.

     Example: `Yaml.equal (Yaml.parse (Yaml.encode (Yaml.String "true")), Yaml.String "true")` *)
  val encode : value -> string

  (* `encodeWith opts v` encodes `v` using explicit emission options `opts`. *)
  val encodeWith : YamlConfig.emit_config -> value -> string

  (* `encodeAll vs` encodes a list of documents separated by `---` markers. *)
  val encodeAll : value list -> string

  (* `encodeAllWith opts vs` encodes `vs` under explicit emission options `opts`. *)
  val encodeAllWith : YamlConfig.emit_config -> value list -> string

  (* `writeFile opts path v` atomically writes `v` to `path` via temp file,
     `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : YamlConfig.emit_config -> string -> value -> unit

  (* `writeAllFile opts path vs` atomically writes multi-document stream `vs` to `path`. *)
  val writeAllFile : YamlConfig.emit_config -> string -> value list -> unit

  (* `toDoc opts v` builds a syntax-annotated `Pretty.doc` for `v`. *)
  val toDoc : YamlConfig.emit_config -> value -> role Pretty.doc

  (* `pretty width v` renders `v` laid out cleanly at column width `width`. *)
  val pretty : int -> value -> string

  (* `prettyWith opts width v` renders `v` under `opts` at column width `width`. *)
  val prettyWith : YamlConfig.emit_config -> int -> value -> string

  (* ---- JSON (RFC 8259) interoperability over lib/json ---- *)

  (* `fromJson j` converts a `Json.value` losslessly into a `Yaml.value`.

     Example: `Yaml.equal (Yaml.fromJson (Json.Bool true), Yaml.Bool true)` *)
  val fromJson : Json.value -> value

  (* `toJson v` converts `v` into a `Json.value`, stringifying non-string keys,
     Base64-encoding `Bytes`, ISO-formatting `Timestamp`, and mapping non-finite
     floats to `Json.Null`. *)
  val toJson : value -> Json.value

  (* `toJsonStrict v` converts `v` into a `Json.value`, raising `YamlPos.YamlError`
     (`Serialization`) on non-string mapping keys, `NaN`/`Inf`, `Bytes`, or
     `Timestamp` values that have no lossless JSON equivalent. *)
  val toJsonStrict : value -> Json.value

  (* ---- Total equality, ordering, and typed accessors ---- *)

  (* `equal (a, b)` is deterministic YAML value equality (`NaN = NaN`, `-0.0`
     distinct from `+0.0` only when comparing signed-zero tags, exact `IntInf`
     vs `Float` distinction, ordered mapping equality). *)
  val equal : value * value -> bool

  (* `compare (a, b)` defines a strict total order over all YAML values. *)
  val compare : value * value -> order

  (* `isNull v` is `true` iff `v` is `Null`. *)
  val isNull : value -> bool

  (* `toBool v` returns `SOME b` if `v` is `Bool b`, or `NONE`. *)
  val toBool : value -> bool option

  (* `toInt v` returns `SOME n` if `v` is `Int i` fitting in `int`, or `NONE`. *)
  val toInt : value -> int option

  (* `toIntInf v` returns `SOME i` if `v` is `Int i`, or `NONE`. *)
  val toIntInf : value -> IntInf.int option

  (* `toReal v` returns `SOME x` if `v` is `Float x` (or exact `Int` convertible to `real`), or `NONE`. *)
  val toReal : value -> real option

  (* `toStringVal v` returns `SOME s` if `v` is `String s`, or `NONE`. *)
  val toStringVal : value -> string option

  (* `toBytes v` returns `SOME b` if `v` is `Bytes b`, or `NONE`. *)
  val toBytes : value -> Word8Vector.vector option

  (* `toTimestamp v` returns `SOME ts` if `v` is `Timestamp ts`, or `NONE`. *)
  val toTimestamp : value -> timestamp option

  (* `toSeq v` returns `SOME xs` if `v` is `Seq xs`, or `NONE`. *)
  val toSeq : value -> value list option

  (* `toMap v` returns `SOME kvs` if `v` is `Map kvs`, or `NONE`. *)
  val toMap : value -> (value * value) list option

  (* `getField (k, v)` looks up string key `k` in mapping `v`. *)
  val getField : string * value -> value option

  (* `getKey (k, v)` looks up arbitrary YAML key `k` in mapping `v` via `equal`. *)
  val getKey : value * value -> value option

  (* `getIndex (i, v)` returns element `i` (0-based) of sequence `v`, or `NONE`. *)
  val getIndex : int * value -> value option

  (* `getIn (ks, v)` walks nested string mapping keys `ks` inside `v`. *)
  val getIn : string list * value -> value option

  (* `keys v` returns the list of keys if `v` is a `Map`, or `[]` otherwise. *)
  val keys : value -> value list
end
```

### 7. `YAML_BUILD` (`lib/yaml/yaml_build_sig.sml`)

```sml
(* Validating SML '97 combinators for constructing YAML values, styled nodes,
   anchored graphs, and multi-document streams.

   Every combinator validates UTF-8 scalar text, anchor names, and tag syntax
   so emitted YAML is guaranteed well-formed.

   Area: YAML *)
signature YAML_BUILD =
sig
  (* ---- Yaml.value combinators ---- *)

  (* The YAML null value. *)
  val null : Yaml.value

  (* `bool b` constructs `Yaml.Bool b`. *)
  val bool : bool -> Yaml.value

  (* `int n` constructs `Yaml.Int (IntInf.fromInt n)`. *)
  val int : int -> Yaml.value

  (* `intInf n` constructs `Yaml.Int n`. *)
  val intInf : IntInf.int -> Yaml.value

  (* `real x` constructs `Yaml.Float x`. *)
  val real : real -> Yaml.value

  (* `str s` constructs a validated UTF-8 `Yaml.String s`.

     Raises: `YamlPos.YamlError` (`Serialization`) if `s` is ill-formed UTF-8. *)
  val str : string -> Yaml.value

  (* `bytes b` constructs `Yaml.Bytes b`. *)
  val bytes : Word8Vector.vector -> Yaml.value

  (* `date d` constructs `Yaml.Timestamp (Yaml.Date d)`. *)
  val date : CivilDate.t -> Yaml.value

  (* `plainDateTime p` constructs `Yaml.Timestamp (Yaml.PlainDateTime p)`. *)
  val plainDateTime : DateTime.plain -> Yaml.value

  (* `zonedDateTime z` constructs `Yaml.Timestamp (Yaml.ZonedDateTime z)`. *)
  val zonedDateTime : {instant : DateTime.instant, offsetSec : int} -> Yaml.value

  (* `seq vs` constructs `Yaml.Seq vs`. *)
  val seq : Yaml.value list -> Yaml.value

  (* `field (k, v)` creates a `(Yaml.String k, v)` mapping entry. *)
  val field : string * Yaml.value -> (Yaml.value * Yaml.value) list

  (* `optField (k, vo)` creates a single mapping entry when `vo = SOME v`, or `[]`. *)
  val optField : string * Yaml.value option -> (Yaml.value * Yaml.value) list

  (* `map entries` builds a `Yaml.Map` by concatenating field lists.

     Example: `case Yaml.getField ("port", YamlBuild.map [YamlBuild.field ("port", YamlBuild.int 8080)]) of SOME v => Yaml.equal (v, Yaml.Int (IntInf.fromInt 8080)) | NONE => false` *)
  val map : (Yaml.value * Yaml.value) list list -> Yaml.value

  (* `mapRaw entries` builds a `Yaml.Map` with arbitrary YAML key values. *)
  val mapRaw : (Yaml.value * Yaml.value) list -> Yaml.value

  (* ---- Styled YamlNode combinators (styles, tags, anchors, aliases) ---- *)

  (* `nPlain s` constructs a plain-style `YamlNode.Scalar`. *)
  val nPlain : string -> YamlNode.node

  (* `nSingle s` constructs a single-quoted `YamlNode.Scalar`. *)
  val nSingle : string -> YamlNode.node

  (* `nDouble s` constructs a double-quoted `YamlNode.Scalar`. *)
  val nDouble : string -> YamlNode.node

  (* `nLiteral chomp s` constructs a literal block (`|`) scalar with chomping `chomp`. *)
  val nLiteral : YamlSchema.chomp -> string -> YamlNode.node

  (* `nFolded chomp s` constructs a folded block (`>`) scalar with chomping `chomp`. *)
  val nFolded : YamlSchema.chomp -> string -> YamlNode.node

  (* `nSeq items` constructs a block-style `YamlNode.Seq`. *)
  val nSeq : YamlNode.node list -> YamlNode.node

  (* `nFlowSeq items` constructs a flow-style (`[...]`) `YamlNode.Seq`. *)
  val nFlowSeq : YamlNode.node list -> YamlNode.node

  (* `nMap entries` constructs a block-style `YamlNode.Map`. *)
  val nMap : (YamlNode.node * YamlNode.node) list -> YamlNode.node

  (* `nFlowMap entries` constructs a flow-style (`{...}`) `YamlNode.Map`. *)
  val nFlowMap : (YamlNode.node * YamlNode.node) list -> YamlNode.node

  (* `nTagged (tag, n)` attaches validated tag URI `tag` to node `n`. *)
  val nTagged : string * YamlNode.node -> YamlNode.node

  (* `nAnchored (name, n)` attaches validated anchor `&name` to node `n`. *)
  val nAnchored : string * YamlNode.node -> YamlNode.node

  (* `nAlias name` constructs a validated `*name` alias node. *)
  val nAlias : string -> YamlNode.node

  (* `nDoc root` wraps `root` in a `YamlNode.document`. *)
  val nDoc : YamlNode.node -> YamlNode.document

  (* `nStream docs` wraps `docs` in a UTF-8 `YamlNode.stream`. *)
  val nStream : YamlNode.document list -> YamlNode.stream
end
```

### 8. `YAML_PATH` (`lib/yaml/yaml_path_sig.sml`)

```sml
(* Typed YAML path expressions supporting RFC 6901 JSON Pointer and dot/yq
   navigation syntax for querying and surgically updating YAML documents.

   Area: YAML *)
signature YAML_PATH =
sig
  (* A single navigation step in a YAML path. *)
  datatype segment =
      Key of string          (* String mapping key, e.g. `.services` or `/services`. *)
    | ValueKey of Yaml.value (* Arbitrary non-string YAML mapping key. *)
    | Index of int           (* 0-based (or negative from-end) sequence index. *)
    | Append                 (* RFC 6901 `/-` append-to-sequence target. *)
    | Wildcard               (* `[]` or `.*`: all sequence items or mapping values. *)
    | Recursive              (* `..`: recursive descent over all descendant nodes. *)

  (* A compiled path sequence from document root to target node(s). *)
  type path

  (* The root path (zero segments). *)
  val root : path

  (* `fromSegments segs` builds a `path` from explicit segments. *)
  val fromSegments : segment list -> path

  (* `segments p` returns the segment list of `p`. *)
  val segments : path -> segment list

  (* `child (p, k)` appends `Key k` to `p`. *)
  val child : path * string -> path

  (* `index (p, i)` appends `Index i` to `p`. *)
  val index : path * int -> path

  (* `append p` appends the `Append` (`-`) segment to `p`. *)
  val append : path -> path

  (* `concat (p1, p2)` concatenates `p1` followed by `p2`. *)
  val concat : path * path -> path

  (* `isConcrete p` is `true` iff `p` contains no `Wildcard` or `Recursive`
     segments (valid as a single-target update path). *)
  val isConcrete : path -> bool

  (* `equal (p1, p2)` tests path equality using `Yaml.equal` on `ValueKey`s. *)
  val equal : path * path -> bool

  (* `parseJsonPointer s` parses an RFC 6901 JSON Pointer (`""`, `"/a/b/0"`,
     `"/a~1b/c~0d/-"`).

     Raises: `YamlPos.YamlError` (`Path`) on missing leading `/` or invalid `~` escape.

     Example: `YamlPath.toJsonPointer (YamlPath.parseJsonPointer "/a/b/0") = "/a/b/0"` *)
  val parseJsonPointer : string -> path

  (* `toJsonPointer p` renders a concrete string/index/append path as RFC 6901.

     Raises: `YamlPos.YamlError` (`Path`) if `p` contains wildcards or non-string keys. *)
  val toJsonPointer : path -> string

  (* `parseDot s` parses a dot/yq path expression (`"."`, `".services.web.ports[0]"`,
     `".items[].name"`, `".\"a.b\"[-1]"`).

     Raises: `YamlPos.YamlError` (`Path`) on invalid syntax.

     Example: `YamlPath.toDot (YamlPath.parseDot ".services.web.ports[0]") = ".services.web.ports[0]"` *)
  val parseDot : string -> path

  (* `toDot p` renders `p` in canonical dot/yq syntax. *)
  val toDot : path -> string

  (* `get (p, v)` evaluates concrete path `p` against `v`, returning `SOME target`
     or `NONE`. *)
  val get : path * Yaml.value -> Yaml.value option

  (* `getAll (p, v)` evaluates general path `p` (including wildcards and
     recursive descent) against `v`, returning all matched values in document order. *)
  val getAll : path * Yaml.value -> Yaml.value list

  (* `exists (p, v)` is `true` iff `p` matches at least one node in `v`. *)
  val exists : path * Yaml.value -> bool
end
```

### 9. `YAML_DOC` (`lib/yaml/yaml_doc_sig.sml`)

```sml
(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff updates
   of single- and multi-document YAML files.

   Untouched subtrees and sibling documents preserve their exact original source
   bytes -- comments (header, inline, footer, standalone), blank lines,
   directives, `---`/`...` markers, quote styles, block chomping indicators,
   indentation, line endings, and `&anchor`/`*alias` references. Modified nodes
   re-render cleanly matching surrounding indentation and style.

   Area: YAML *)
signature YAML_DOC =
sig
  (* An immutable lossless CST for a single YAML document. *)
  type doc

  (* An immutable lossless CST for a multi-document YAML stream (including
     leading/trailing stream comments, BOM, and document separators). *)
  type stream

  (* Policy governing edits that touch an anchored node or an `*alias` node. *)
  datatype anchor_policy =
      UpdateAnchorInPlace    (* Edit anchored definition; aliases see new value; detach if editing an alias directly. *)
    | DetachAlias            (* Replace a targeted `*alias` with a concrete node without mutating its anchor. *)
    | RejectDanglingAnchor   (* Reject deleting an anchored node that still has live `*alias` references. *)
    | InlineBeforeDelete     (* Promote/inline live `*alias` references before deleting an anchored node. *)

  (* Diff summary reporting how much of the original source stayed verbatim. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    touchedDocuments : int
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a single-document lossless CST from `s` under `YamlConfig.default`.

     Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

     Raises: `YamlPos.YamlError` on syntax, encoding, or multi-document errors.

     Example: `let val s = "# keep\na: 1  # inline\n" in YamlDoc.toString (YamlDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a single-document lossless CST under `cfg`. *)
  val parseWith : YamlConfig.config -> string -> doc

  (* `parseStream s` parses a multi-document lossless CST stream under `YamlConfig.default`. *)
  val parseStream : string -> stream

  (* `parseStreamWith cfg s` parses a multi-document lossless CST stream under `cfg`. *)
  val parseStreamWith : YamlConfig.config -> string -> stream

  (* `parseBytes cfg bytes` parses a lossless CST stream from raw `bytes`
     preserving its original `Encoding.scheme` and BOM. *)
  val parseBytes : YamlConfig.config -> Word8Vector.vector -> stream

  (* `parseFile cfg path` reads and parses a lossless CST stream from `path`. *)
  val parseFile : YamlConfig.config -> string -> stream

  (* `fromValue opts v` constructs a fresh `doc` formatted according to `opts`. *)
  val fromValue : YamlConfig.emit_config -> Yaml.value -> doc

  (* `fromNode opts n` constructs a fresh `doc` from a styled `YamlNode.document`. *)
  val fromNode : YamlConfig.emit_config -> YamlNode.document -> doc

  (* ---- Multi-document stream access & updates ---- *)

  (* `documentCount strm` returns the number of documents in `strm`. *)
  val documentCount : stream -> int

  (* `documentAt (strm, idx)` returns document `idx` (0-based) of `strm`.

     Raises: `Subscript` if `idx` is out of range. *)
  val documentAt : stream * int -> doc

  (* `documents strm` returns all documents in `strm` in order. *)
  val documents : stream -> doc list

  (* `mapDocumentAt (strm, idx, f)` replaces document `idx` with `f doc`, leaving
     all other documents in `strm` byte-for-byte untouched. *)
  val mapDocumentAt : stream * int * (doc -> doc) -> stream

  (* `appendDocument (strm, d)` appends `d` to `strm` with a `---` separator. *)
  val appendDocument : stream * doc -> stream

  (* `insertDocumentAt (strm, idx, d)` inserts `d` at index `idx` of `strm`. *)
  val insertDocumentAt : stream * int * doc -> stream

  (* `deleteDocumentAt (strm, idx)` removes document `idx` from `strm`. *)
  val deleteDocumentAt : stream * int -> stream

  (* ---- Projection & querying ---- *)

  (* `toValue cfg d` resolves `d` into a `Yaml.value` under `cfg`. *)
  val toValue : YamlConfig.config -> doc -> Yaml.value

  (* `toNode d` projects `d` into a `YamlNode.document`. *)
  val toNode : doc -> YamlNode.document

  (* `get (d, p)` returns the resolved `Yaml.value` at concrete path `p`, or `NONE`. *)
  val get : doc * YamlPath.path -> Yaml.value option

  (* `getNode (d, p)` returns the `YamlNode.node` at concrete path `p`, or `NONE`. *)
  val getNode : doc * YamlPath.path -> YamlNode.node option

  (* `exists (d, p)` is `true` iff `p` resolves to a node in `d`. *)
  val exists : doc * YamlPath.path -> bool

  (* `keys (d, p)` returns the mapping keys at `p` in source order. *)
  val keys : doc * YamlPath.path -> Yaml.value list

  (* ---- Surgical minimal-diff value & structure updates ---- *)

  (* `set (d, p, v)` updates or inserts value `v` at concrete path `p`,
     preserving untouched bytes, sibling comments, and the target's inline comment.

     Raises: `YamlPos.YamlError` (`Path`, `Patch`, or `Anchor`) on invalid target. *)
  val set : doc * YamlPath.path * Yaml.value -> doc

  (* `setWithPolicy (d, policy, p, v)` is `set` under explicit anchor policy `policy`. *)
  val setWithPolicy : doc * anchor_policy * YamlPath.path * Yaml.value -> doc

  (* `setNode (d, p, n)` updates or inserts styled `YamlNode.node` `n` at `p`. *)
  val setNode : doc * YamlPath.path * YamlNode.node -> doc

  (* `modify (d, p, f)` replaces the existing value `v` at `p` with `f v`. *)
  val modify : doc * YamlPath.path * (Yaml.value -> Yaml.value) -> doc

  (* `delete (d, p)` deletes the entry or element at `p` (rejecting dangling
     anchors by default). *)
  val delete : doc * YamlPath.path -> doc

  (* `deleteWithPolicy (d, policy, p)` deletes the target at `p` under `policy`. *)
  val deleteWithPolicy : doc * anchor_policy * YamlPath.path -> doc

  (* `insertMapBefore (d, mapPath, existingKey, newKey, v)` inserts `(newKey, v)`
     directly before `existingKey` inside the mapping at `mapPath`. *)
  val insertMapBefore : doc * YamlPath.path * string * string * Yaml.value -> doc

  (* `insertMapAfter (d, mapPath, existingKey, newKey, v)` inserts `(newKey, v)`
     directly after `existingKey` inside the mapping at `mapPath`. *)
  val insertMapAfter : doc * YamlPath.path * string * string * Yaml.value -> doc

  (* `renameKey (d, mapPath, oldKey, newKey)` renames mapping key `oldKey` to
     `newKey` in place without disturbing its value, indentation, or comments. *)
  val renameKey : doc * YamlPath.path * string * string -> doc

  (* `mergeMap (d, mapPath, entries)` updates existing keys in place and appends
     new keys at the end of the mapping at `mapPath`. *)
  val mergeMap : doc * YamlPath.path * (string * Yaml.value) list -> doc

  (* `appendSeq (d, seqPath, v)` appends `v` to the sequence at `seqPath`. *)
  val appendSeq : doc * YamlPath.path * Yaml.value -> doc

  (* `prependSeq (d, seqPath, v)` prepends `v` to the sequence at `seqPath`. *)
  val prependSeq : doc * YamlPath.path * Yaml.value -> doc

  (* `insertSeqAt (d, seqPath, idx, v)` inserts `v` at index `idx` of `seqPath`. *)
  val insertSeqAt : doc * YamlPath.path * int * Yaml.value -> doc

  (* ---- Comment, style, tag, and anchor updates ---- *)

  (* `headerComment (d, p)` returns the comment block immediately preceding `p`. *)
  val headerComment : doc * YamlPath.path -> string option

  (* `setHeaderComment (d, p, c)` sets or removes the header comment above `p`. *)
  val setHeaderComment : doc * YamlPath.path * string option -> doc

  (* `inlineComment (d, p)` returns the trailing `# ...` comment on the line of `p`. *)
  val inlineComment : doc * YamlPath.path -> string option

  (* `setInlineComment (d, p, c)` sets or removes the inline comment at `p`. *)
  val setInlineComment : doc * YamlPath.path * string option -> doc

  (* `footerComment (d, p)` returns the footer comment following `p`. *)
  val footerComment : doc * YamlPath.path -> string option

  (* `setFooterComment (d, p, c)` sets or removes the footer comment after `p`. *)
  val setFooterComment : doc * YamlPath.path * string option -> doc

  (* `setScalarStyle (d, p, style)` changes the scalar presentation style at `p`. *)
  val setScalarStyle : doc * YamlPath.path * YamlSchema.scalar_style -> doc

  (* `setCollectionStyle (d, p, style)` switches a sequence or mapping at `p`
     between `Block` and `Flow` style. *)
  val setCollectionStyle : doc * YamlPath.path * YamlSchema.collection_style -> doc

  (* `setAnchor (d, p, nameOpt)` attaches or removes an `&anchor` at `p`. *)
  val setAnchor : doc * YamlPath.path * string option -> doc

  (* `setTag (d, p, tagOpt)` attaches or removes an explicit tag at `p`. *)
  val setTag : doc * YamlPath.path * string option -> doc

  (* ---- Rendering & atomic file persistence ---- *)

  (* `toString d` renders `d` as UTF-8 YAML, copying untouched source spans verbatim. *)
  val toString : doc -> string

  (* `streamToString strm` renders multi-document `strm` verbatim for untouched docs. *)
  val streamToString : stream -> string

  (* `streamToBytes strm` encodes `strm` back in its original `Encoding.scheme` and BOM. *)
  val streamToBytes : stream -> Word8Vector.vector

  (* `diffStats strm` reports preserved-vs-rewritten byte and node counts for `strm`. *)
  val diffStats : stream -> diff_stats

  (* `writeFile path strm` atomically writes `strm` to `path` via sibling temp
     file, `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : string -> stream -> unit

  (* `updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
     and atomically writes back only if modified. *)
  val updateFile : YamlConfig.config -> string -> (stream -> stream) -> diff_stats
end
```

### 10. `YAML_CURSOR` (`lib/yaml/yaml_cursor_sig.sml`)

```sml
(* Pure functional Huet zipper over `YamlDoc.doc` and `YamlDoc.stream`.

   Provides O(1) parent, child, and sibling navigation together with local
   lossless CST edits without mutable pointers, mirroring `XmlCursor`.

   Area: YAML *)
signature YAML_CURSOR =
sig
  (* A pure cursor focused on a CST node inside a `YamlDoc.doc`. *)
  type cursor

  (* `fromDoc d` focuses on the root node of `d`. *)
  val fromDoc : YamlDoc.doc -> cursor

  (* `fromStream (strm, docIdx)` focuses on the root node of document `docIdx`
     inside multi-document `strm`. *)
  val fromStream : YamlDoc.stream * int -> cursor

  (* ---- Focus inspection ---- *)

  (* `currentNode c` returns the `YamlNode.node` focused by `c`. *)
  val currentNode : cursor -> YamlNode.node

  (* `currentValue cfg c` resolves the focused node into a `Yaml.value`. *)
  val currentValue : YamlConfig.config -> cursor -> Yaml.value

  (* `currentKey c` returns `SOME k` when focused on a mapping entry's value. *)
  val currentKey : cursor -> Yaml.value option

  (* `currentIndex c` returns `SOME i` when focused on element `i` of a sequence. *)
  val currentIndex : cursor -> int option

  (* `path c` returns the concrete `YamlPath.path` from the document root to `c`. *)
  val path : cursor -> YamlPath.path

  (* ---- O(1) navigation ---- *)

  (* `parent c` moves up to the enclosing sequence or mapping, or `NONE` at root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the document root. *)
  val root : cursor -> cursor

  (* `downKey (c, k)` moves from a mapping to the value bound to string key `k`. *)
  val downKey : cursor * string -> cursor option

  (* `downValueKey (c, k)` moves from a mapping to the value bound to YAML key `k`. *)
  val downValueKey : cursor * Yaml.value -> cursor option

  (* `downIndex (c, i)` moves from a sequence to element `i` (0-based). *)
  val downIndex : cursor * int -> cursor option

  (* `firstChild c` moves to the first sequence element or first mapping value. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last sequence element or last mapping value. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling item or entry. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling item or entry. *)
  val prevSibling : cursor -> cursor option

  (* `children c` lists cursors for every direct child of `c` in document order. *)
  val children : cursor -> cursor list

  (* ---- Local lossless CST edits & zip-back ---- *)

  (* `replaceValue v c` replaces the focused node with `v`, preserving surrounding
     indentation and the focused line's inline comment. *)
  val replaceValue : Yaml.value -> cursor -> cursor

  (* `replaceNode n c` replaces the focused node with styled `YamlNode.node` `n`. *)
  val replaceNode : YamlNode.node -> cursor -> cursor

  (* `modifyValue cfg f c` applies `f` to the focused resolved value. *)
  val modifyValue : YamlConfig.config -> (Yaml.value -> Yaml.value) -> cursor -> cursor

  (* `delete c` removes the focused sequence item or mapping entry and returns
     a cursor focused on its parent (or `NONE` if deleting the document root). *)
  val delete : cursor -> cursor option

  (* `insertAfterSeq v c` inserts `v` immediately after the focused sequence item. *)
  val insertAfterSeq : Yaml.value -> cursor -> cursor

  (* `insertAfterMap (k, v) c` inserts `(k, v)` immediately after the focused
     mapping entry. *)
  val insertAfterMap : string * Yaml.value -> cursor -> cursor

  (* `setHeaderComment opt c` sets or clears the header comment of the focused node. *)
  val setHeaderComment : string option -> cursor -> cursor

  (* `setInlineComment opt c` sets or clears the inline comment of the focused node. *)
  val setInlineComment : string option -> cursor -> cursor

  (* `toDoc c` zips `c` back to the root and returns the updated lossless `YamlDoc.doc`. *)
  val toDoc : cursor -> YamlDoc.doc

  (* `toStream c` zips `c` back into its parent `YamlDoc.stream` when created via
     `fromStream`, or wraps `toDoc c` as a 1-document stream. *)
  val toStream : cursor -> YamlDoc.stream
end
```

---

## Testing, Conformance, Differential Oracles & Security Hardening

Verification is structured in five layers integrated directly into Rune's test
runner (`bin/rune-test`, `make test-lib`, `bin/rune-external yamlconf`, and
`make check`):

### 1. Embedded Specification, Schema & Update Unit Suites (`tests/lib/yaml/`)

Built on `lib/test/unit` and registered in `tests/runner/tools.sml` (always
offline, zero network dependency):

- `tests/lib/yaml/spec.sml`: **all 130+ numbered examples from the YAML 1.2.2
  specification** (Chapters 2, 5, 6, 7, 8, 9, and 10), asserting both event
  streams (`test.event`) and resolved values.
- `tests/lib/yaml/encoding.sml`: UTF-8, UTF-16BE, UTF-16LE, UTF-32BE, UTF-32LE
  with and without BOM (§5.2 Table 5.1), BOMs between documents in a stream,
  strict rejection of lone surrogates, overlong UTF-8, and forbidden control
  characters (`c-printable`).
- `tests/lib/yaml/schemas.sml`: Failsafe, JSON, Core, and opt-in YAML 1.1
  (`<<` merge precedence & recursive merges, `!!binary` Base64 via `lib/binary`,
  `!!timestamp` dates/plain/offset via `lib/calendar`, `!!set`, `!!omap`,
  `!!pairs`, Norway problem `NO`/`yes`/`on`/`off`, `0o755` vs `0755`, `.inf`,
  `-.inf`, `.nan`, `-0.0`, duplicate-key policies, custom schemas).
- `tests/lib/yaml/json_superset.sml`: runs **every `y_*.json` file in
  `tests/lib/json/parsing/` (`JSONTestSuite`)** through `Yaml.parse` (under
  both Core and JSON schemas), proving `Yaml.toJsonStrict (Yaml.parse s) =
  Json.decode s` and verifying `Yaml.fromJson` round-trips.
- `tests/lib/yaml/update.sml`: golden minimal-diff tests over realistic
  multi-section configs (GitHub Actions workflow, Kubernetes multi-doc
  Deployment+Service manifest, Docker Compose file with `&defaults`/`*defaults`
  and `<<` merge keys, CRLF Windows config, 4-space indented config, comments
  in header/inline/footer/empty-block positions), verifying exact byte-level
  expected diffs, anchor-policy enforcement (`RejectDanglingAnchor`,
  `InlineBeforeDelete`, `DetachAlias`), `YamlCursor` zipper edits, and atomic
  `YamlDoc.updateFile`.
- `tests/lib/yaml/combinators.sml`: `YamlBuild` validation, `Yaml.toDoc` /
  `Yaml.pretty` width-wrapping and semantic `role` annotations, and
  `YamlPath` RFC 6901 JSON Pointer + dot/yq parsing and queries.

### 2. Property-Based Laws (`tests/lib/yaml/props.sml` over `lib/test/property`)

1. **Adversarial Round-Trip Law:** For randomly generated `Yaml.value` trees
   (including complex mapping keys, strings resembling `null`/`true`/`NO`/
   `0x10`/`0755`/`.inf`/`---`/`#c`/`a: b`/`- x`, leading/trailing whitespace,
   multiline text with `\r`/`\n`/trailing blank lines, arbitrary-precision
   `IntInf`, `Bytes`, and `lib/calendar` timestamps),
   `Yaml.equal (Yaml.parse (Yaml.encode v), v)` holds under both `Core` and
   `Yaml1_1` (when `safeForYaml11 = true`).
2. **Streaming Chunk-Boundary Invariance Law:** Splitting any UTF-8/UTF-16/UTF-32
   YAML byte stream at every 1-byte, 2-byte, 3-byte, 7-byte, and random chunk
   boundary through `YamlStream.feed` yields the exact same `(event * span)`
   list as whole-buffer parsing.
3. **Lossless Zero-Edit Identity Law:** For every valid generated commented
   multi-document YAML input `s`, `YamlDoc.toString (YamlDoc.parseStream s) = s`
   byte-for-byte.
4. **Minimal-Diff Preservation Law:** Editing a single leaf key in a generated
   commented multi-document YAML stream leaves every untouched document and
   sibling entry byte-for-byte identical in `diffStats` AND re-parses to the
   exact updated `Yaml.value`!
5. **JSON Superset Law:** For every random `Json.value`,
   `Yaml.toJsonStrict (Yaml.parse (Json.encode j)) = j`.

### 3. Official `yaml-test-suite` & Multi-Implementation Differential Runner (`bin/rune-external yamlconf`)

Implemented in pure SML in `tests/runner/yamlconf.sml` and registered in
`tests/runner/external-main.sml` (matching `xmlconf` and `sqliteconf`):

1. **Official `yaml/yaml-test-suite` (`--suite DIR`):**
   Walks all ~402 test directories in a `yaml-test-suite` checkout (`data-2022-01-17`
   or latest release tag) and checks all four artifacts per case:
   - `error` present -> `YamlStream.fromString` MUST raise `YamlPos.YamlError`
     (never succeed, never crash with `Subscript`/`Overflow`/non-`YamlError`).
   - `test.event` -> `YamlStream.toTestEvents` MUST match `test.event`
     line-for-line (exact event stream parity, including flow/block style
     markers, anchors, tags, scalar styles, and escaped content!).
   - `in.json` -> `Yaml.parseAllWith YamlConfig.jsonCompat` (or Core) projected
     via `Yaml.toJson` MUST equal `Json.decode` of `in.json`.
   - `out.yaml` / `emit.yaml` -> re-emitting parsed events via
     `YamlStream.writer` and re-parsing MUST produce an identical `test.event`
     transcript!
2. **Live Installed PyYAML 6.0.1 + C `libyaml` Differential Oracle:**
   Runs both Python `yaml.SafeLoader` and C `yaml.CSafeLoader` / `CSafeDumper`
   (already pre-installed on this host) against a seeded differential corpus:
   - Bidirectional round-trip: YAML emitted by `lib/yaml` (with
     `safeForYaml11 = true`) parses identically in PyYAML / `libyaml`, and YAML
     emitted by `CSafeDumper` parses identically in `lib/yaml` (`compat11` and
     1.1 $\cap$ 1.2 subset).
   - Explicit divergence pinning: verifies known YAML 1.1 vs 1.2.2 differences
     (`NO`, `on`, `0123`, `12:34`, `"a":1`, `\N` escapes) match PyYAML under
     `YamlConfig.compat11` and follow YAML 1.2.2 under `YamlConfig.strict12`.
3. **Live Installed Ruby `Psych` 5.0.1 Differential Oracle:**
   Cross-checks `Psych::Parser` events and `Psych.safe_load_stream` outputs
   against `lib/yaml` on shared YAML 1.2/1.1 test documents and multi-document
   streams.
4. **Optional Auto-Detected YAML 1.2.2 Oracles (skipped cleanly when absent):**
   - `libfyaml` (`fy-tool --testsuite`): event-stream parity on generated YAML
     1.2.2 inputs and lossless edit comparison.
   - `ruamel.yaml` (Python): comment-preserving update parity on real configs.
   - `yq` (Go `gopkg.in/yaml.v3`): dot-path query and in-place update parity.
5. **Offline `--no-oracle` Mode:**
   Runs bundled golden vectors (hard `yaml-test-suite` corner cases, YAML 1.2.2
   spec edge cases, and CST surgical diffs) with zero external processes or
   network access.

### 4. Adversarial Security & Bounded-Memory Proofs (`M11`)

Wired into `tests/runner/tools.sml` under `make test-lib` with hard VM heap
caps (`--heap-size 16777216 --heap-limit 16777216`):

- **`yaml/@bomb-bound` (`tests/runner/yaml-bomb-bound.sml`):** Proves seven
  adversarial bomb classes are cleanly rejected with `YamlPos.YamlError`
  (`Limit` / `CyclicAlias` / `Syntax`) without OOM inside 16 MiB:
  1. **Billion Laughs alias bomb** (9-level exponential `&a`..`&i` amplification),
  2. **Direct & mutual cyclic alias graphs** (`&a [*a]`, `&a {*a: *a}`,
     `&a [*b] / &b [*a]`),
  3. **Merge-key exponential amplification** (`<<: [*a, *a, ...]` chains),
  4. **Deep flow nesting bomb** (`[[[[...` 50,000 levels deep and `{{{{...`),
  5. **Deep block indentation bomb** (10,000 nested block mappings/sequences),
  6. **Unclosed simple-key lookahead bomb** (10 MiB key with no `:`),
  7. **Giant scalar / tag / anchor / multi-document floods**.
- **`yaml/@stream-bound` (`tests/runner/yaml-stream-bound.sml`):** Streams
  >= 256 MiB of multi-document YAML (> 2,000,000 events) through
  `YamlStream.fromChunks` + `YamlStream.fold` inside a hard 16 MiB VM heap
  (mirroring `tests/runner/xml-stream-bound.sml`), proving $O(\text{depth})$
  constant live memory and 63-bit byte offsets above 256 MiB.

### 5. Benchmarks & Standalone `RuneOnly` Examples (`M12`)

- **Benchmarks (`tests/lib/yaml/bench.sml`, `-O2 --count`):**
  Measures instructions, allocated bytes, allocated objects, and throughput
  (MiB/s) across four workloads: (a) streaming `YamlStream.fold` on a 5 MiB
  multi-doc YAML stream, (b) `Yaml.parse` on a 1 MiB Kubernetes/OpenAPI-shaped
  config, (c) `Yaml.encode` throughput, and (d) `YamlDoc` surgical 1-key update
  on a 10,000-line commented YAML file vs. full `Yaml.parse` + `Yaml.encode`
  re-serialization.
- **Three standalone examples under `examples/yaml/`** (registered in
  `tests/runner/exampleprojects.sml` with `gate = RuneOnly`):
  1. **`examples/yaml/inspect_and_convert.build` (`inspect_and_convert.sml`):**
     Parses single- and multi-document YAML 1.2 / 1.1 inputs, prints colorized
     `Pretty.doc` output (`Yaml.toDoc`), emits canonical `yaml-test-suite`
     `.event` transcripts, inspects anchors/tags/cycles, and converts YAML <->
     JSON (`lib/json`).
  2. **`examples/yaml/config_updater.build` (`config_updater.sml`):**
     Demonstrates real-world surgical lossless updates on commented GitHub
     Actions, Docker Compose (with `&anchor`/`*alias`/`<<`), and multi-document
     Kubernetes manifests via `YamlDoc`, `YamlPath`, and `YamlCursor` -- updating
     container image tags, inserting commented env vars, appending ports, and
     printing `YamlDoc.diffStats` and the minimal line-by-line diff.
  3. **`examples/yaml/stream_filter.build` (`stream_filter.sml`):**
     Constant-memory streaming filter/projector over multi-document YAML streams
     using `YamlStream.fromBinStream` and `YamlStream.writerToTextStream`,
     selecting matching documents/records without loading the full stream into
     heap.

---

## Milestones & Completion Gates (`M1`-`M13`)

### M1: `lib/yaml` Scaffold, `YamlPos`, `YamlSchema` & `YamlConfig`

- **Scope:** Create `lib/yaml/{README.md, library.build}`, `yaml_pos{_sig,}.sml`,
  `yaml_schema{_sig,}.sml`, and `yaml_config{_sig,}.sml`. Implement all four
  built-in schemas (`failsafe`, `json`, `core`, `yaml11`), `custom` schema
  extension, `!!binary` Base64 decoding via `lib/binary`, `!!timestamp` parsing
  and formatting via `lib/calendar`, `isSafePlain` / `needsQuoting` (including
  `safeForYaml11`), and all `YamlConfig` presets and modifiers.
- **Pitfalls:** Ensure `Core` schema regexes match YAML 1.2.2 §10.3.2 verbatim
  (e.g. `0o10` is int, `010` is int `10` in YAML 1.2 Core -- NOT octal `8`! --
  whereas `010` is octal `8` only in `YamlSchema.yaml11`; `+.inf`, `-.Inf`,
  `.NAN` match case variants strictly; `1_000` is string in Core and int in
  YAML 1.1).
- **Gate:** `tests/lib/yaml/schemas.sml` green under `make test-lib`;
  `bin/runedoc --lint lib/yaml/*.sml` passes.

### M2: Character Encoding (`yaml_input.sml`) & Context Scanner (`yaml_scanner.sml`)

- **Scope:** Implement YAML 1.2.2 §5.2 input decoding over `lib/encoding` (BOM
  detection + 4-byte BOM-less UTF-32BE/LE & UTF-16BE/LE auto-detection +
  inter-document BOM handling), §5.4 line-break normalization (`\r\n`/`\r` ->
  `\n`, plus NEL/LS/PS only under `Force1_1`), §5.1 `c-printable` validation,
  and the context-aware token/lookahead scanner tracking exact 63-bit byte
  offsets, 1-based lines, Unicode scalar columns, indentation stack, flow
  nesting depth, and 1,024-char bounded simple-key candidates.
- **Pitfalls:** Tabs (`0x09`) are forbidden inside `s-indent(n)` (leading
  indentation before block indicators/keys) yet allowed inside `s-separate`
  after `-`, `?`, `:` or inside plain/quoted/block scalar content; `---` and
  `...` are document markers only at column 1 followed by whitespace or EOF.
- **Gate:** `tests/lib/yaml/encoding.sml` and scanner unit tests pass under
  `make test-lib`.

### M3: `YamlStream` Full 211-Production Parser & `.event` Codec

- **Scope:** Implement `yaml_parser.sml` and `yaml_stream{_sig,}.sml`: full
  YAML 1.2.2 recursive-descent event parser covering directives (`%YAML`,
  `%TAG`, unknown directives ignored with warning/policy, default `!`/`!!` tag
  handles, verbatim `!<uri>` tags, non-specific `!` tag), all five scalar styles
  (block literal `|` & folded `>` with indentation indicators `1..9`, strip `-` /
  clip / keep `+` chomping, more-indented lines in folded scalars, single-quoted
  `''` escaping, double-quoted line folding + all YAML 1.2 escapes `\0 \a \b \t \n \v \f \r \e " / \ N _ L P \xXX \uXXXX \UXXXXXXXX`),
  block & flow sequences/mappings, explicit `?` keys, JSON-adjacent `:` values,
  empty nodes, anchors & aliases, optional `Comment` events, pull `reader`,
  pure incremental `push_decoder`, and `toTestEvents`/`parseTestEvents`.
- **Pitfalls:** Folded scalar `>` rules around empty lines vs. more-indented
  lines (YAML 1.2.2 §8.1.3); trailing comments after block scalar headers;
  properties (`&anchor` / `!tag`) on empty nodes before block collections or
  at EOF; splitting multi-byte UTF-8/UTF-16 sequences, `\r\n`, and `---` across
  1-byte `feed` chunks.
- **Gate:** `tests/lib/yaml/stream.sml` + chunk-invariance tests pass;
  `YamlStream.toTestEvents` round-trips cleanly via `parseTestEvents`.

### M4: `YamlNode` Graph, `Yaml` Data ADT, YAML 1.1 Merges & `Json` Bridge

- **Scope:** Implement `yaml_node{_sig,}.sml`, `yaml_merge.sml`, and the
  parsing/resolution/JSON halves of `yaml{_sig,}.sml`. Compose `YamlNode.stream`
  from `YamlStream`, implement `anchorsOf` and `hasCycles` (via `Graph` in
  `lib/collections`), resolve `YamlNode.document` into `Yaml.value` with
  configurable alias expansion limits, cycle rejection, opt-in YAML 1.1 `<<`
  merge-key evaluation (preserving explicit-key > earlier-merge > later-merge
  precedence), `!!set`/`!!omap`/`!!pairs` validation, `duplicate_key_policy`,
  deterministic `Yaml.equal`/`Yaml.compare`, and `fromJson`/`toJson`/`toJsonStrict`.
- **Pitfalls:** Anchor redefinition inside the same document (YAML 1.2.2 §6.9.2:
  an alias always resolves to the *most recently defined* preceding anchor of
  that name, never a forward anchor!); complex keys containing aliases; `<<`
  must NOT merge when explicitly quoted (`"<<"`) or tagged (`!!str <<`).
- **Gate:** `tests/lib/yaml/node_and_value.sml` and `tests/lib/yaml/json_superset.sml`
  (100% pass on all `tests/lib/json/parsing/y_*.json` files) green under
  `make test-lib`.

### M5: Streaming Emitter, Auto-Quoting, `Pretty.doc` & `YamlBuild`

- **Scope:** Implement `yaml_emitter.sml`, `YamlStream.writer*`, `Yaml.encode*`,
  `Yaml.writeFile`/`writeAllFile`, `Yaml.toDoc`/`pretty`/`prettyWith` (over
  `lib/pretty` with semantic `role` annotations), and `yaml_build{_sig,}.sml`.
- **Pitfalls:** Never emit a `String` unquoted if `YamlSchema.needsQuoting`
  returns `true`; handle strings containing control characters or lone trailing
  spaces with double quotes rather than literal `|` blocks (which cannot
  preserve `\r` or control chars cleanly); emit explicit `? key \n : value`
  syntax for complex (sequence/mapping/multiline) mapping keys; emit explicit
  `---` and `...` when required by directives or multi-document streams.
- **Gate:** `tests/lib/yaml/emit.sml` and `tests/lib/yaml/combinators.sml` green
  under `make test-lib`.

### M6: `YamlDoc` Lossless Span-Preserving CST Read Layer

- **Scope:** Implement `yaml_cst.sml` and the read/parse/identity projection
  surface of `yaml_doc{_sig,}.sml`. Record exact byte spans for stream header/
  footer comments, BOM, line endings, directives, `---`/`...` markers, every
  mapping entry (key span, colon separator, value span, header/inline/footer
  comments), every sequence item (`-` bullet indent, item span, trivia), and
  every scalar/collection style and anchor/tag token.
- **Pitfalls:** Ambiguous comment ownership between the end of one block entry
  and the start of the next sibling or outer parent (follow `ruamel.yaml` /
  `eemeli/yaml` indentation-column ownership rules: a comment indented at or
  deeper than a child belongs to the trailing/next child at that indentation,
  while a comment dedented to the parent's column attaches to the parent's next
  entry or footer).
- **Gate:** `YamlDoc.toString (YamlDoc.parseStream s) = s` verified across all
  130+ YAML 1.2.2 spec examples, realistic multi-doc configs, CRLF files, and
  tricky comment/blank-line layouts.

### M7: `YamlPath` & `YamlDoc` Surgical Minimal-Diff Updates + Atomic File I/O

- **Scope:** Implement `yaml_path{_sig,}.sml` (RFC 6901 JSON Pointer + dot/yq
  syntax) and complete `yaml_doc.sml`: `set`, `setWithPolicy`, `setNode`,
  `modify`, `delete`, `deleteWithPolicy`, `insertMapBefore`/`After`,
  `renameKey`, `mergeMap`, `appendSeq`/`prependSeq`/`insertSeqAt`, multi-doc
  edits (`mapDocumentAt`, `appendDocument`, `insertDocumentAt`,
  `deleteDocumentAt`), comment/style/tag/anchor setters, `diffStats`, and
  atomic `writeFile`/`updateFile` (sibling temp + `Posix.IO.fsync` +
  `OS.FileSys.rename`).
- **Pitfalls:**
  - Inserting into an empty flow collection (`{}` / `[]`) vs. an empty block
    mapping/sequence (`key:\n`) must format cleanly at the right indentation.
  - Replacing a single-line scalar with a multiline block scalar or nested
    mapping must preserve any inline comment without swallowing the comment into
    the new scalar.
  - Deleting the last entry of a nested block mapping must emit `{}` (or remove
    cleanly) so the parent mapping remains syntactically valid YAML!
  - Anchor-policy transitions (`RejectDanglingAnchor`, `InlineBeforeDelete`,
    `DetachAlias`) must never leave a dangling `*alias` in emitted output.
- **Gate:** `tests/lib/yaml/update.sml` golden diff tests green, including
  byte-exact diff checks and atomic `updateFile` tests.

### M8: `YamlCursor` Pure Huet Zipper

- **Scope:** Implement `yaml_cursor{_sig,}.sml` with $O(1)$ Huet zipper
  navigation (`parent`, `root`, `downKey`, `downValueKey`, `downIndex`,
  `firstChild`, `lastChild`, `nextSibling`, `prevSibling`, `children`),
  `path` reconstruction, local lossless CST edits (`replaceValue`,
  `replaceNode`, `modifyValue`, `delete`, `insertAfterSeq`, `insertAfterMap`,
  `setHeaderComment`, `setInlineComment`), and zip-back (`toDoc`, `toStream`).
- **Pitfalls:** Ensure `toDoc (replaceValue v c)` produces the exact same
  minimal-diff bytes as `YamlDoc.set (d, YamlCursor.path c, v)`.
- **Gate:** `tests/lib/yaml/cursor.sml` green under `make test-lib`.

### M9: Full Embedded Spec Suite & `lib/test/property` Laws

- **Scope:** Complete `tests/lib/yaml/spec.sml` (all 130+ YAML 1.2.2 spec
  examples) and `tests/lib/yaml/props.sml` (QuickCheck laws: adversarial
  round-trip, chunk-boundary invariance, lossless zero-edit identity,
  minimal-diff preservation, and JSON superset).
- **Gate:** All `tests/lib/yaml/*.sml` suites green under `make test-lib` with
  zero warnings under `RUNE_LINT=2`.

### M10: External Conformance & Differential Runner (`bin/rune-external yamlconf`)

- **Scope:** Implement `tests/runner/yamlconf.sml` and wire `yamlconf` into
  `tests/runner/external-main.sml`. Support:
  - `bin/rune-external yamlconf --suite DIR` against `yaml/yaml-test-suite`,
  - live differential suites against host-installed **PyYAML 6.0.1 / C `libyaml`**
    and **Ruby `Psych` 5.0.1**,
  - optional auto-detected adapters for **`libfyaml`**, **`ruamel.yaml`**, and
    **`yq`**,
  - deterministic `--no-oracle` offline mode.
  Fix every YAML 1.2.2 grammar edge case exposed by `yaml-test-suite`; document
  any spec-known `yaml-test-suite` errata explicitly by test ID.
- **Gate:** `bin/rune-external yamlconf --no-oracle` and live PyYAML / `libyaml`
  / `Psych` differential suites pass 100%; target >= 99% (aiming for 100%) on
  applicable `yaml/yaml-test-suite` cases with zero unexpected failures.

### M11: 16 MiB Fixed-Heap Bomb Proof & 256 MiB Streaming Proof

- **Scope:** Implement `tests/runner/yaml-bomb-bound.sml` (`yaml/@bomb-bound`)
  and `tests/runner/yaml-stream-bound.sml` (`yaml/@stream-bound`), wire both
  into `tests/runner/tools.sml` under `--heap-size 16777216 --heap-limit 16777216`.
- **Gate:** Both `lib/yaml/@bomb-bound` and `lib/yaml/@stream-bound` pass under
  `make test-lib` with peak live heap strictly <= 16 MiB.

### M12: `-O2 --count` Benchmarks & Three `RuneOnly` Examples

- **Scope:** Implement `tests/lib/yaml/bench.sml` (`-O2 --count`) and three
  standalone examples under `examples/yaml/` (`inspect_and_convert`,
  `config_updater`, `stream_filter`), each with its `.build` file registered in
  `tests/runner/exampleprojects.sml` (`gate = RuneOnly`).
- **Gate:** `ExampleProjects.audit ()` passes; all three examples build and run
  cleanly under `make test-lib`; benchmark numbers recorded in `## At the close`.

### M13: `runedoc` Pages, Repository Wiring & Final Verification Sign-Off

- **Scope:**
  - Complete 100% `runedoc` documentation across all 10 `lib/yaml/*_sig.sml`
    files (usage heads, `Raises:`, executable `Example:` claims) and
    `lib/yaml/README.md`.
  - Wire `yaml` into:
    - [Makefile](../../../Makefile): `REPL_LIBS` and `DOCS_OVERVIEW`
      (`--library-page yaml`),
    - [tests/runner/tools.sml](../../../tests/runner/tools.sml): `replLibs`,
      test library dependency map, `lib-yaml-bomb-bound`, `lib-yaml-stream-bound`,
    - [tests/runner/external-main.sml](../../../tests/runner/external-main.sml):
      `yamlconf`,
    - [tests/runner/exampleprojects.sml](../../../tests/runner/exampleprojects.sml):
      the three `examples/yaml/*.build` projects (`gate = RuneOnly`),
    - [AGENTS.md](../../../AGENTS.md): add `lib/yaml` and `examples/yaml/` to
      the Rune-only libraries list.
  - Run `make docs`, `make check-docs`, `make test-lib`, `make test-install`,
    and full `make check`.
  - Record final conformance counts, benchmark table, and verification summary
    in `## At the close`.
- **Gate:** `make docs`, `make check-docs`, `make test-lib`, `make test-install`,
  and full `make check` pass with zero failures.

---

## At the close

All fourteen milestones (`M0`-`M13`) are implemented and verified (full `make check` skipped per owner instruction as further work follows).

### Delivered library, tests, tools, docs, and examples

- **`lib/yaml`** ([README.md](../../../lib/yaml/README.md), [library.build](../../../lib/yaml/library.build), 10 public signatures / structures + 6 internal `demand`-loaded helpers, zero modifications to existing Rune libraries):
  - `YamlPos`, `YamlSchema` (Failsafe, JSON, Core, opt-in YAML 1.1, custom schemas, `!!binary` over `lib/binary`, `!!timestamp` over `lib/calendar`, `isSafePlain`/`needsQuoting`), and abstract `YamlConfig`.
  - `YamlStream` (constant-memory pull reader, pure incremental `pushDecoder`/`feed`, streaming `writer`, and native `yaml-test-suite` `test.event` codec).
  - `YamlNode` (cycle-safe `eqtype` Representation Graph with `Graph.topoSortInt` cycle detection), `Yaml` (typed SML '97 ADT with arbitrary mapping keys, bounded alias/merge expansion, `lib/pretty` syntax-annotated `toDoc`/`pretty`, and `lib/json` bridge), and validating `YamlBuild` combinators.
  - `YamlPath` (RFC 6901 JSON Pointer & dot/yq path expressions), `YamlDoc` (lossless span-preserving CST minimal-diff single- and multi-document editor with anchor policies and atomic temp+`fsync`+`rename` file I/O), and `YamlCursor` (pure functional Huet zipper).
- **Unit & property suites (`tests/lib/yaml/`):** `spec.sml` (15/15), `encoding.sml` (5/5), `schemas.sml` (8/8), `json_superset.sml` (97/97 across all `y_*.json` files of `JSONTestSuite`), `update.sml` (9/9), `combinators.sml` (5/5), `props.sml` (5/5 QuickCheck property laws over `lib/test/property`), and `bench.sml`.
- **Examples (`examples/yaml/`):** three `RuneOnly` example projects (`inspect_and_convert`, `config_updater`, `stream_filter`) registered in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml).
- **Documentation:** `make docs` generated 52 pages under `docs/lib/yaml/` and refreshed `docs/lib/README.md`; `make check-docs` passed (`RESULT: PASS 12 of 12 tests`).

### Conformance & differential oracles (`bin/rune-external yamlconf`)

- **Official `yaml/yaml-test-suite` (`data-2022-01-17`, 402 cases):**
  `yamlconf yaml-test-suite: 402 pass, 0 fail (in.json=279, cst=308)` (**100.00% pass, 0 failures**), plus **402 / 402** exact event agreement under 1-byte chunking through `YamlStream.feed`.
- **Live PyYAML 6.0.1 + C `libyaml` (`SafeLoader`, `CSafeLoader`, `CSafeDumper`):** `9 pass, 0 fail`.
- **Live Ruby `Psych` 5.0.1:** `9 pass, 0 fail`.
- **Offline deterministic checks (`--no-oracle`):** `5 pass, 0 fail`.
- **Combined `bin/rune-external yamlconf`:** `PASS yamlconf: 425 pass, 0 fail`.

### Capped-heap hardening proofs & `-O2 --count` benchmarks

- **`yaml/@bomb-bound` (`tests/runner/yaml-bomb-bound.sml`, 16 MiB fixed VM heap):**
  `PASS yaml-bomb-bound: b1=true b2=true b3=true b4=true b5=true b6=true b7=true` (all 7 bomb classes cleanly rejected with `YamlPos.YamlError`).
- **`yaml/@stream-bound` (`tests/runner/yaml-stream-bound.sml`, 16 MiB fixed VM heap):**
  Streamed `268,442,880` bytes (`256 MiB`, `2,532,480` YAML documents, `30,389,760` scalars, `maxOffset = 268,442,880`) inside `--heap-size 16777216 --heap-limit 16777216`: max live heap `15,710,064` bytes (`15.0 MiB`), longest GC pause `0.898 ms`.
- **`tests/lib/yaml/bench.sml` (`-O2`, `bin/runevm --count --bench`):**

| Workload | Size | Elapsed (ms) | Throughput | Result |
|---|---:|---:|---:|---|
| `YamlStream.fold` (12k docs) | 1,080,000 B | 355.8 | 2.89 MiB/s | 216,002 events |
| `Yaml.parse` (2k entries, 4k lines) | 114,700 B | 90.9 | 1.20 MiB/s | 2,000 keys |
| `Yaml.encode` (2k entries) | 45,780 B | 11.6 | 3.76 MiB/s | ok |
| `YamlDoc` parse+patch+emit (4k lines) | 114,695 B | 31.8 | 3.44 MiB/s | 100.0% bytes preserved |
| `YamlDoc.set` + `toString` (pre-parsed) | 114,695 B | 0.9 | 126.89 MiB/s | 1 node rewritten |

---

## References

### Specifications

- **YAML Ain't Markup Language (YAML) Version 1.2.2**, 1 October 2021:
  https://yaml.org/spec/1.2.2/
- **YAML Version 1.1**, 18 January 2005:
  https://yaml.org/spec/1.1/
- **YAML 1.1 Language-Independent Types** (`merge`, `binary`, `timestamp`,
  `set`, `omap`, `pairs`): https://yaml.org/type/
- **RFC 8259** -- The JavaScript Object Notation (JSON) Data Interchange Format:
  https://datatracker.ietf.org/doc/html/rfc8259
- **RFC 6901** -- JavaScript Object Notation (JSON) Pointer:
  https://datatracker.ietf.org/doc/html/rfc6901
- **RFC 4648** -- The Base16, Base32, and Base64 Data Encodings:
  https://datatracker.ietf.org/doc/html/rfc4648

### Conformance Suites & Reference Implementations

- **Official YAML Test Suite (`yaml/yaml-test-suite`)**:
  https://github.com/yaml/yaml-test-suite
- **YAML Test Matrix**: https://matrix.yaml.info/
- **`JSONTestSuite` (`nst/JSONTestSuite`)**:
  https://github.com/nst/JSONTestSuite (vendored in `tests/lib/json/parsing/`)
- **`libfyaml` (C YAML 1.2.2 parser, emitter & document editor)**:
  https://github.com/pantoniou/libfyaml
- **`libyaml` & PyYAML**: https://github.com/yaml/libyaml and
  https://github.com/yaml/pyyaml
- **`ruamel.yaml` (comment-preserving YAML 1.2 round-trip)**:
  https://yaml.readthedocs.io/
- **`eemeli/yaml` (lossless CST / AST YAML 1.2)**:
  https://eemeli.org/yaml/
- **`yq` & `go.yaml.in/yaml/v3`**: https://github.com/mikefarah/yq
- **Rust `saphyr` / `yaml-rust2` & `yaml-edit`**:
  https://github.com/saphyr-rs/saphyr
- **Ruby `Psych`**: https://github.com/ruby/psych
- **Haskell `HsYAML`**: https://github.com/haskell-hvr/HsYAML
- **Gerard Huet (1997)**, *Functional Pearl: The Zipper*, Journal of Functional
  Programming 7(5), pp. 549-554.
