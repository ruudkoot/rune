# Roadmap: Upgrading `lib/json` to Full RFC 8259, JSONC/JSON5, Streaming, RFC 6901/6902/7396/8785/9535 & Lossless CST Parity

Rune has a strict, battle-tested RFC 8259 `lib/json` library
([json_sig.sml](../../../lib/json/json_sig.sml), 252 lines) that already passes
all **320** parsing tests of `nst/JSONTestSuite`
([tests/lib/json/suite.sml](../../../tests/lib/json/suite.sml),
[tests/lib/json/parsing/](../../../tests/lib/json/parsing/)) and 3,000 random
round-trips ([roundtrip.sml](../../../tests/lib/json/roundtrip.sml)), runs across
all six SML host compilers ([libhosts.sml](../../../tests/runner/libhosts.sml)),
and underpins `lib/jsonrpc`, `lib/lsp`, `lib/dap`, `lib/jupyter`, `lib/xdm`,
`lib/yaml`, `lib/toml`, `lib/markdown`, `lib/sqlite`, `lib/ffi/model`,
`bin/rune-repl`, `bin/runedoc`, and `bin/rune-build`.

However, compared to Rune's newer data-format libraries -- `lib/xml`, `lib/yaml`,
`lib/toml`, and upgraded `lib/markdown` -- `lib/json` currently offers only
whole-string `Json.decode`, compact/indented `Json.encode`/`encodeIndented`,
and single-key `Json.member`. It lacks source line/column spans and caret
diagnostics, streaming pull/push parsing and NDJSON / RFC 7464 support,
JSONC/JSON5 human config dialects (`tsconfig.json`, `settings.json`,
`devcontainer.json`), RFC 6901 JSON Pointer, RFC 6902 JSON Patch & diff,
RFC 7396 Merge Patch, RFC 8785 JCS canonicalization, RFC 9535 JSONPath queries,
`lib/pretty` syntax-annotated rendering, validating creation combinators,
lossless span-preserving minimal-diff CST updating (`JsonDoc`), a Huet zipper
(`JsonCursor`), and 16 MiB capped-heap bomb & 256 MiB streaming proofs.

Even more importantly, auditing the compiler revealed why `lib/json` had been
stuck as a bare 2-file module: **`lib/compiler` itself had a legacy dependency
on `lib/json`** solely for ~35 lines of JSON serialization in two files
([diagnostic.sml](../../../lib/compiler/util/diagnostic.sml) for
`--diagnostics-json` and [color.sml](../../../lib/compiler/util/color.sml) for
`palette.json`, never calling `Json.decode`). That accidental coupling dragged
`lib/json` into `rune.plan`, `rhc.plan`, `rprolog.plan`, and `rscheme.plan`,
and prevented `lib/json` from depending on `lib/collections`, `lib/pretty`, or
`lib/regex` without colliding against `lib/compiler/util/ordmap.sml` in flat
host compiler builds.

This roadmap removes that coupling cleanly first (`M1`), then upgrades
`lib/json` with **zero compromises** -- **one unified `Json` facade** (no
artificial `Json`/`JsonCodec` split!), **zero duplicate regex or collection
implementations** (`requires collections unicode pretty regex end`), **100%
backward compatibility** with every existing `Json.*` caller, and **100% 6-host
SML portability** (`MLton`, `SML/NJ 110.99.9` 64- and 32-bit, `SML/NJ 2026.2`,
`Poly/ML`, `MLKit`, and `Rune`):

- **Clean Decoupling of `lib/compiler` from `lib/json` (`M1`):**
  Replace the two ~20-line JSON output helpers in `lib/compiler/util/diagnostic.sml`
  and `lib/compiler/util/color.sml` with a tiny private internal serializer
  `lib/compiler/util/jsonemit.sml` (~30 lines, emission-only, never exported),
  give `Diagnostic.itemRecord` a clean typed SML record (updating its single
  external caller `src/repl/engine.sml`), and remove `json` from
  `lib/compiler/library.build`, `rune.build`, `rhc.build`, `rprolog.build`, and
  `rscheme.build`. The Rune compiler itself (`bin/rune`, `rune.plan`, and all
  host compiler build files) no longer pulls in `lib/json` at all!
- **Zero Duplication Across Rune's Libraries (`M1`, `M6`):**
  `lib/json/library.build` cleanly declares `requires collections unicode pretty regex end`
  (all four libraries are 100% 6-host portable!).
  - Reuses `CharBuf`, `DynArray`, and `ListSort` from `lib/collections`
    (deliberately avoiding `OrdMap`/`IntTable` in `Json`'s core so flat
    `REPL_SRCS` stays 100% collision-free with `lib/compiler/util/ordmap.sml`!),
  - Reuses `Utf8` and `Ascii` from `lib/unicode`,
  - Reuses `Pretty` from `lib/pretty` for syntax-annotated `Json.toDoc` /
    `Json.pretty`,
  - Adds first-class **RFC 9485 I-Regexp** (`Regex.IRegexp` +
    `Regex.IRegexpSearch`, ~50 lines over the existing linear-time
    Thompson/Pike NFA!) directly to `lib/regex` so `JsonPath`'s `match()` and
    `search()` functions are ReDoS-free and duplicate zero regex code!
- **Ten Clean Sealed Modules -- Matching `lib/yaml`, `lib/toml`, and `lib/markdown`:**
  `JsonPos`, `JsonConfig`, `JsonStream`, **`Json`** (unified primary facade
  preserving 100% of existing `JSON` plus `parse*`/`encodeWith`/`encodeCanonical`/
  `toDoc`/`pretty`/`equal`/`compare`/typed accessors!), `JsonBuild`,
  `JsonPointer`, `JsonPatch`, `JsonPath`, `JsonDoc`, and `JsonCursor` -- all
  operating directly on the single `Json.value` type with zero duplication.
- **Strict RFC 8259 Default + Full IETF JSON RFC Suite + Opt-In JSONC & JSON5 (`M2`-`M6`):**
  - **Strict RFC 8259 (default):** 320/320 `nst/JSONTestSuite` compliant,
    exact decimal-preserving `Json.Number of string`, configurable duplicate-key
    policy (`PreserveAll`, `RejectDuplicate`, `KeepLast`, `KeepFirst`), and
    exact arbitrary-precision decimal numeric equality (`1.00 = 1e0 = 1`,
    `-0.0 = 0`, zero float precision loss!).
  - **Opt-In JSONC & JSON5 (`JsonConfig.jsonc`, `JsonConfig.json5`):**
    `//` single-line comments, `/* ... */` block comments, and trailing commas
    for real-world config files (`tsconfig.json`, `settings.json`,
    `launch.json`, `devcontainer.json`), plus full JSON5 1.0.0 (single-quoted
    strings, unquoted ES5 identifier keys, `0x` hex ints, `Infinity`/`NaN`,
    leading/trailing `.`, explicit `+`, `\\xHH`, line continuations).
  - **Streaming JSON, NDJSON & RFC 7464 (`JsonStream`):** constant-memory
    $O(\text{depth})$ pull reader (`fromString`, `fromBytes`, `fromBinStream`,
    `fromTextStream`, `fromChunks`, `fromChunksMode`, `next`, `fold`, `app`),
    pure incremental push decoder (`pushDecoder`, `feed`, `finishPush`), NDJSON
    / JSON Lines and RFC 7464 (`0x1E` RS) multi-value streams, optional
    JSONC/JSON5 `Comment` events, and symmetric streaming writer.
  - **RFC 8785 JCS Canonicalization (`Json.encodeCanonical`):**
    UTF-16 code-unit object key sorting (RFC 8785 section 3.2.3) + exact ES6
    IEEE-754 binary64 shortest-decimal number serialization (RFC 8785 section
    3.2.2.3), verified differentially against official RFC 8785 vectors and
    live Node.js v18 `JSON.stringify`!
  - **RFC 6901 JSON Pointer (`JsonPointer`):** strict pointer parsing
    (rejecting leading-zero array indices like `/01`), `~0`/`~1` escaping, URI
    fragment `#/...` codec, and `get`/`exists`/`set`/`remove`.
  - **RFC 6902 JSON Patch + Diff & RFC 7396 Merge Patch (`JsonPatch`):**
    atomic all-or-nothing `add`/`remove`/`replace`/`move`/`copy`/`test` (with
    self-ancestor `move` rejection and bounded `copy` bomb defense!), minimal
    structural `diff (a, b)`, and RFC 7396 `applyMergePatch` / `diffMergePatch`.
  - **RFC 9535 JSONPath (`JsonPath`, Feb 2024):** full standardized query
    engine (`$`, `@`, `.name`, `['name']`, `[i]`, `[start:end:step]`, `*`,
    `..`, unions, filter expressions with strict ValueType/LogicalType/NodesType
    semantics, and RFC 9535 built-in functions `length`/`count`/`match`/
    `search`/`value` powered by `lib/regex` RFC 9485 I-Regexp!), returning both
    matched values and RFC 9535 normalized paths!
- **Lossless Span-Preserving CST Minimal-Diff Updater (`JsonDoc`, `JsonCursor`) (`M7`-`M8`):**
  Byte-exact Concrete Syntax Tree (`JsonDoc`) retaining every original byte of
  untouched whitespace, indentation, alignment, key order, original number
  spelling (`1.00`, `1e3`), string escape sequences, CRLF/LF endings, trailing
  commas, and JSONC/JSON5 `//` and `/* */` comments (`JsonDoc.toString
  (JsonDoc.parse s) = s` with zero edits!). Supports surgical minimal-diff
  updates (`set`, `modify`, `delete`, `insertBefore`/`After`, `renameKey`,
  `mergeObject`, `appendArray`/`prependArray`/`insertArrayAt`), **lossless
  RFC 6902 `applyPatch` & RFC 7396 `applyMergePatch` directly on the CST**,
  JSONC header/inline comment getters and setters, `diffStats`, atomic
  `writeFile`/`updateFile` (sibling temp + `Posix.IO.fsync` +
  `OS.FileSys.rename`), and a pure functional Huet zipper (`JsonCursor`).
- **Four-Layer Conformance, Differential & Security Verification Bar (`M9`-`M13`):**
  1. **Official External Conformance Suites & Pre-Installed Multi-Engine
     Oracles (`bin/rune-external jsonconf`):**
     - `nst/JSONTestSuite` (320 cases, already in-tree) across `Json.decode`,
       `Json.parse`, `JsonStream` (1-byte push invariance), and `JsonDoc` CST
       identity,
     - Official **`jsonpath-compliance-test-suite` (CTS)** (~500+ RFC 9535
       cases),
     - Official **`json-patch-tests`** (RFC 6902) + **RFC 8785 JCS** vectors +
       **JSON5** official tests,
     - **Live pre-installed host oracles** (zero extra installs required!):
       **`jq 1.7`**, **Python 3.12.3 stdlib `json`**, **Python `jsonpatch
       1.32`** (RFC 6901/6902 oracle!), **Node.js v18.19.1** (RFC 8785 ES6
       number & UTF-16 sorting oracle!), **Ruby 3.2.3 `JSON`**, and **Go 1.22.2
       `encoding/json`**, plus deterministic `--no-oracle` offline mode!
  2. **Embedded Offline Suites & QuickCheck Property Laws (`tests/lib/json/`):**
     existing `suite.sml` (320 tests) and `roundtrip.sml` preserved green, plus
     `dialects.sml`, `rfc_suite.sml` (Pointer/Patch/MergePatch/JCS/JSONPath),
     `update.sml` (real-world `package.json`, `tsconfig.json`, `settings.json`
     lossless diffs), `combinators.sml`, and `props.sml` (`lib/test/property`
     QuickCheck laws), plus RFC 9485 I-Regexp tests in `tests/lib/regex/suite.sml`.
  3. **16 MiB Fixed-Heap Bomb Proof & 256 MiB Streaming Proof:**
     `json/@bomb-bound` (deep nesting, giant strings/numbers, member/item
     floods, RFC 6902 exponential `copy` bombs, JSONPath recursive-descent
     bombs, malformed UTF-8 / lone surrogates) and `json/@stream-bound`
     (>= 256 MiB NDJSON / JSON array streamed inside a hard 16 MiB VM heap).
  4. **6-Host Matrix, Benchmarks, 3 Standalone Examples & Complete `runedoc` Docs:**
     `make test-lib-hosts` across all 6 SML hosts (`json.*` and `regex.*`),
     `-O2 --count` benchmarks (`tests/lib/json/bench.sml`), three standalone
     `Ordinary` (6-host portable!) examples under `examples/json/`, and full
     `docs/lib/json/` and updated `docs/lib/regex/` reference pages.
- **Explicit Non-Goals (with Clean Future-Roadmap Handoffs):**
  Full JSON Schema Draft 2020-12 / OpenAPI validation (which needs ECMA-262
  regexes, `lib/uri` remote `$id`/`$ref` resolution, and format vocabularies)
  belongs in a dedicated future `lib/jsonschema` library layered cleanly on
  `lib/json` (`Json`, `JsonPointer`), `lib/regex`, and `lib/uri` (and testable
  against pre-installed Python `jsonschema 4.10.3`). Binary JSON encodings
  (CBOR/MessagePack/BSON) belong in separate `lib/binary`-backed libraries.

Written on 2026-12-12 on top of `3a1bd653e3` (after XML Part 1 & 2, Calendar,
SQLite, RealInf, Scheme, YAML, TOML, and Markdown). All scope and architecture
decisions (target path `docs/plans/lib/json.md`, RFC 8259 + JSONC/JSON5 + full
IETF RFC suite, decoupling `lib/compiler` from `lib/json`, unifying `Json` with
zero `JsonCodec` split, reusing `lib/collections`/`lib/pretty`/`lib/regex`,
6-host portability, and lossless CST `JsonDoc` + `JsonCursor`) were confirmed
by the owner on 2026-12-12.

What it rests on:

- **The codebase.** Inspection of [lib/json/library.build](../../../lib/json/library.build),
  [lib/json/json_sig.sml](../../../lib/json/json_sig.sml),
  [lib/json/json.sml](../../../lib/json/json.sml),
  [lib/compiler/library.build](../../../lib/compiler/library.build),
  [lib/compiler/util/diagnostic.sml](../../../lib/compiler/util/diagnostic.sml),
  [lib/compiler/util/color.sml](../../../lib/compiler/util/color.sml),
  [lib/compiler/util/ordmap.sml](../../../lib/compiler/util/ordmap.sml),
  [lib/compiler/util/inttable.sml](../../../lib/compiler/util/inttable.sml),
  [src/repl/engine.sml](../../../src/repl/engine.sml),
  [rune.build](../../../rune.build), [rune.plan](../../../rune.plan),
  [runeffi.build](../../../runeffi.build), [runeffi.plan](../../../runeffi.plan),
  [runedoc.build](../../../runedoc.build), [runelsp.build](../../../runelsp.build),
  [tools/builder/native.mlb](../../../tools/builder/native.mlb),
  [lib/collections/library.build](../../../lib/collections/library.build),
  [lib/pretty/library.build](../../../lib/pretty/library.build),
  [lib/regex/regex_sig.sml](../../../lib/regex/regex_sig.sml),
  [lib/regex/regex_ast.sml](../../../lib/regex/regex_ast.sml),
  [lib/regex/regex.sml](../../../lib/regex/regex.sml),
  [tests/lib/json/suite.sml](../../../tests/lib/json/suite.sml),
  [tests/lib/json/roundtrip.sml](../../../tests/lib/json/roundtrip.sml),
  [docs/plans/lib/yaml.md](yaml.md), [docs/plans/lib/toml.md](toml.md),
  [docs/plans/lib/markdown.md](markdown.md),
  [tests/runner/libhosts.sml](../../../tests/runner/libhosts.sml),
  [tests/runner/external-main.sml](../../../tests/runner/external-main.sml),
  [tests/runner/exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [tests/runner/tools.sml](../../../tests/runner/tools.sml),
  [Makefile](../../../Makefile), and [AGENTS.md](../../../AGENTS.md).
- **The specifications.** RFC 8259 (JSON), RFC 6901 (JSON Pointer), RFC 6902
  (JSON Patch), RFC 7396 (JSON Merge Patch), RFC 7464 (JSON Text Sequences),
  RFC 8785 (JSON Canonicalization Scheme -- JCS), RFC 9485 (I-Regexp), RFC 9535
  (JSONPath, February 2024), NDJSON (Newline Delimited JSON), VS Code JSONC
  (`jsonc-parser`), and JSON5 1.0.0.
- **The literature, conformance suites & reference implementations.**
  `nst/JSONTestSuite` (320 tests, already vendored in `tests/lib/json/parsing/`),
  `jsonpath-compliance-test-suite/jsonpath-compliance-test-suite` (official
  RFC 9535 CTS), `json-patch/json-patch-tests` (official RFC 6902 suite),
  `cyberphone/json-canonicalization` (official RFC 8785 JCS test vectors),
  `json5/json5-tests`, `jq 1.7`, Python `json` & `jsonpatch 1.32`, Node.js V8
  `JSON`, Microsoft `node-jsonc-parser` (CST edits), Rust `serde_json` /
  `json-edit`, Go `encoding/json/v2`, and Huet's Zipper (JFP 1997).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([json.md](json.md): compiler-decoupling & host audit, `D1`-`D12`, 10 complete SML '97 public signatures with unified `JSON` + `lib/regex` RFC 9485 `IRegexp`, exact decimal arithmetic, RFC 8785 UTF-16/ES6 rules, RFC 9535 JSONPath, lossless JSON/JSONC/JSON5 CST design, conformance & bomb-bound specs, `M0`-`M13` DAG) | `3a1bd653e3` | done 2026-12-12 |
| M1 | **Decouple `lib/compiler` from `lib/json` + RFC 9485 I-Regexp in `lib/regex` + `JsonPos`/`JsonConfig`/`json_util.sml`:** add ~30-line internal `lib/compiler/util/jsonemit.sml`, update `diagnostic.sml` (`itemRecord`), `color.sml`, `src/repl/engine.sml`, drop `json` from `lib/compiler/library.build`, `rune.build`, `rhc.build`, `rprolog.build`, `rscheme.build`, refresh plans; add `Regex.IRegexp` & `Regex.IRegexpSearch` to `lib/regex`; implement `json_pos{_sig,}.sml`, `json_config{_sig,}.sml`, `json_util.sml` (exact decimal comparator, pure `IntInf` decimal-to-binary64 + Dragon4 RFC 8785 formatter, UTF-16 comparator, portable atomic file writer), and update `lib/json/library.build` (`requires collections unicode pretty regex end`) | M0 | done 2026-12-12 |
| M2 | Rolling-window strict RFC 8259 + opt-in JSONC/JSON5 lexer (`json_lexer.sml`) & `JsonStream` (`json_stream{_sig,}.sml`): $O(\text{depth})$ pull reader (`fromString`/`fromBytes`/`fromBinStream`/`fromTextStream`/`fromChunks`), NDJSON & RFC 7464 multi-value streaming, pure incremental `pushDecoder`/`feed`/`finishPush`, optional `Comment` events, and symmetric streaming writer | M1 | done 2026-12-12 |
| M3 | Unified `Json` (`json_sig.sml`, `json.sml`) & `JsonBuild` (`json_build{_sig,}.sml`): preserve 100% existing `JSON` (`value`, `Syntax`, `maxDepth`, `decode`, `encode`, `encodeIndented`, `int`, `intInf`, `toInt`, `toIntInf`, `member`) and add `parse*`, `parseLines`/`parseSeq`, `encodeWith`, **RFC 8785 JCS `encodeCanonical`**, `encodeLines`/`encodeSeq`, atomic `writeFile`, `lib/pretty` syntax-annotated `toDoc`/`pretty`/`prettyWith`, exact decimal `equalNumber`/`compareNumber`/`equal`/`compare`, typed accessors, and validating `JsonBuild`; update `Makefile` (`REPL_SRCS`, `BUILDER_LIB_SRCS`) & `tools/builder/native.mlb` | M2 | done 2026-12-12 |
| M4 | `JsonPointer` (`json_pointer{_sig,}.sml`): full RFC 6901 JSON Pointer (`parse`, `parseUriFragment`, `toString`, `toUriFragment`, strict no-leading-zero array indices, `~0`/`~1`, `get`, `exists`, `set`, `remove`) | M3 | done 2026-12-12 |
| M5 | `JsonPatch` (`json_patch{_sig,}.sml`): atomic RFC 6902 JSON Patch (`Add`/`Remove`/`Replace`/`Move`/`Copy`/`Test`, `fromJson`/`toJson`, `apply` with self-ancestor move rejection & copy-bomb bounds, minimal `diff`) + RFC 7396 Merge Patch (`applyMergePatch`, `diffMergePatch`) | M4 | done 2026-12-12 |
| M6 | `JsonPath` (`json_path{_sig,}.sml`): full RFC 9535 JSONPath parser & evaluator (`$`, `@`, child, index, slices with negative step, wildcards, unions, `..`, filter expressions with ValueType/LogicalType/NodesType typing, built-in functions `length`/`count`/`match`/`search`/`value` via `lib/regex` `IRegexp`/`IRegexpSearch`, and RFC 9535 normalized paths) | M1, M3, M4 | done 2026-12-12 |
| M7 | `JsonDoc` lossless CST (`json_cst.sml`, `json_doc{_sig,}.sml`): byte-span-preserving JSON/JSONC/JSON5 CST with exact zero-edit identity `toString (parse s) = s`; surgical updates (`set`, `modify`, `delete`, `insertBefore`/`After`, `renameKey`, `mergeObject`, `appendArray`/`prependArray`/`insertArrayAt`), lossless RFC 6902 `applyPatch` & RFC 7396 `applyMergePatch`, JSONC comment setters, `diffStats`, and atomic `writeFile`/`updateFile` | M2, M3, M5 | done 2026-12-12 |
| M8 | `JsonCursor`: pure functional Huet zipper over `JsonDoc.doc` ($O(1)$ parent/child/sibling navigation, local lossless CST edits, comment edits, `toDoc`) | M7 | done 2026-12-12 |
| M9 | Core offline test suites (`tests/lib/json/{dialects,rfc_suite,update,combinators,props}.sml`) including `lib/test/property` QuickCheck laws and RFC 9485 tests in `tests/lib/regex/suite.sml`, while keeping `suite.sml` (320 tests) and `roundtrip.sml` 100% green | M6, M8 | done 2026-12-12 |
| M10 | External conformance & multi-engine runner `bin/rune-external jsonconf` (`tests/runner/jsonconf.sml`, `tests/runner/external-main.sml`): `nst/JSONTestSuite` (318 files), official RFC 9535 JSONPath CTS (753 cases), official RFC 6902 `json-patch-tests` (108 active cases), RFC 8785 JCS testdata (6 files), official JSON5 1.0.0 suite (112 files), live pre-installed **`jq 1.7`**, **Python `json` & `jsonpatch 1.32`**, **Node.js v18**, **Ruby 3.2**, **Go 1.22**, and `--no-oracle` mode | M9 | done 2026-12-12 |
| M11 | Adversarial security & bounded-memory proofs: `tests/runner/json-bomb-bound.sml` (`json/@bomb-bound` inside 16 MiB fixed VM heap, incl. RFC 6902 copy bombs) and `tests/runner/json-stream-bound.sml` (`json/@stream-bound`: >= 256 MiB NDJSON streamed inside 16 MiB fixed VM heap) | M2, M5, M6, M7 | done 2026-12-12 |
| M12 | `-O2 --count` benchmarks (`tests/lib/json/bench.sml`) & 3 standalone **6-host portable (`Ordinary`)** examples under `examples/json/` (`query_and_canonicalize`, `tsconfig_updater`, `ndjson_filter`) | M8, M10 | done 2026-12-12 |
| M13 | Final `make plans` check (confirming `rune.plan` is `lib/json`-free and `runeffi.plan` builds cleanly across hosts), full `runedoc` pages (`docs/lib/json/`, `docs/lib/regex/`, `docs/lib/README.md`), repository wiring (`Makefile`, `tests/runner/{libhosts,tools,external-main,exampleprojects}.sml`, `tests/lib/deviations.txt`), 6-host matrix verification (`MLton`, `SML/NJ 110.99.9` 64 & 32-bit, `SML/NJ 2026.2`, `Poly/ML`, `MLKit`), and final sign-off | M10, M11, M12 | done 2026-12-12 |

```mermaid
flowchart TD
  M0["M0: Roadmap & 10 unified SML '97 signatures"]
  M1["M1: Decouple lib/compiler, lib/regex IRegexp, JsonPos & JsonConfig"]
  M2["M2: RFC 8259/JSONC/JSON5 lexer & JsonStream (NDJSON/7464)"]
  M3["M3: Unified Json (JCS, Pretty, equal) & JsonBuild"]
  M4["M4: JsonPointer (RFC 6901)"]
  M5["M5: JsonPatch (RFC 6902 + diff & RFC 7396)"]
  M6["M6: JsonPath (RFC 9535 via lib/regex IRegexp)"]
  M7["M7: JsonDoc lossless JSON/JSONC/JSON5 CST"]
  M8["M8: JsonCursor Huet zipper"]
  M9["M9: Dialects, RFCs, lossless-update & QuickCheck suites"]
  M10["M10: jsonconf (JSONTestSuite, CTS, jq, jsonpatch, Node)"]
  M11["M11: 16 MiB bomb-bound & 256 MiB stream-bound"]
  M12["M12: Benchmarks & 3 Ordinary 6-host examples/json/*"]
  M13["M13: make plans, runedoc, 6-host matrix & verification"]

  M0 --> M1
  M1 --> M2
  M2 --> M3
  M3 --> M4
  M4 --> M5
  M1 --> M6
  M3 --> M6
  M4 --> M6
  M2 --> M7
  M3 --> M7
  M5 --> M7
  M7 --> M8
  M6 --> M9
  M8 --> M9
  M9 --> M10
  M2 --> M11
  M5 --> M11
  M6 --> M11
  M7 --> M11
  M8 --> M12
  M10 --> M12
  M10 --> M13
  M11 --> M13
  M12 --> M13
```

Parallelism in the DAG:

- After `M4` lands `JsonPointer`, **`M5` (`JsonPatch`)** and **`M6` (`JsonPath` RFC 9535)** run in parallel.
- Once `M7` completes `JsonDoc`, **`M11` (16 MiB bomb-bound & 256 MiB stream-bound)** runs in parallel with **`M8 -> M9 -> M10`**.
- After `M10` (`jsonconf`) lands, **`M12` (benchmarks + 3 `Ordinary` examples)** finishes cleanly before `M13` plans/docs/6-host verification.

---

## Critical Audit of Existing `lib/json`, Compiler Decoupling & JSON Design Traps

### Compiler decoupling & build-graph audit (why removing `lib/json` from `lib/compiler` unlocks everything)

An exhaustive audit of every reference to `lib/json` across `lib/compiler`,
`Makefile`, `*.build`, `*.plan`, `tools/builder`, and `src/` reveals:

1. **`lib/compiler` only emits ~35 lines of JSON -- it never decodes JSON:**
   - [lib/compiler/util/diagnostic.sml](../../../lib/compiler/util/diagnostic.sml)
     (lines 169-201): `Diagnostic.item` and `Diagnostic.finish` emit
     `--diagnostics-json` output. Its ONLY external caller is
     [src/repl/engine.sml](../../../src/repl/engine.sml) (line 117), which
     already lives in the REPL alongside `lib/json`!
   - [lib/compiler/util/color.sml](../../../lib/compiler/util/color.sml)
     (lines 323-344): `Color.editorTheme ()` emits `palette.json` (only called
     by `src/doc/docmain.sml`!).
   - Replacing those two small encoders with a ~30-line internal
     `lib/compiler/util/jsonemit.sml` (RFC 8259 string escaping + `null`/`bool`/
     `int`/`str`/`array`/`obj` formatting) and exposing a clean typed
     `Diagnostic.itemRecord` completely removes `lib/json` from:
     - `lib/compiler/library.build` (`requires unicode end`),
     - `rune.build` (`libraries unicode digest binary end`),
     - `rhc.build`, `rprolog.build`, `rscheme.build` (none of which ever called
       `Json` themselves!).
2. **All four host-built `.plan` files stay 100% collision-free across all 6 SML hosts:**
   - `rune.plan`, `runeopt.plan`, `runeisa.plan`: ZERO dependency on `lib/json`
     or `lib/collections`!
   - `runeffi.plan`: ALREADY includes `lib/collections` and `lib/unicode`, and
     NEVER links `lib/compiler`, so adding `pretty` and `regex` to `lib/json`'s
     `requires` produces clean, collision-free host build files
     (`build/runeffi.{mlb,cm,polyml-build.sml,runeffi-mlkit.mlb}`) via
     `make plans`!
   - `runedoc.plan`, `runelsp.build`, `bin/rune-kernel`, `bin/rune-dap`: built
     by Rune's scoped library loader (`RUNE_ONLY_PLANS`), which isolates
     `lib/json`'s `requires collections unicode pretty regex end` from
     `lib/compiler/util/ordmap.sml` automatically (just as `rprolog.plan` and
     `rscheme.plan` already do!).
3. **Flat `REPL_SRCS` (`Makefile`) and `BUILDER_LIB_SRCS` / `tools/builder/native.mlb`:**
   - `REPL_SRCS` compiles `$(SOURCES)` (which includes `lib/compiler/util/ordmap.sml`
     and `inttable.sml`) together with `$(REPL_COLLECTIONS)` (`ListSort`,
     `DynArray`, `CharBuf`), `lib/pretty`, `lib/markdown`, and `lib/jsonrpc`.
     Because `Json` core (`json_pos`, `json_config`, `json_util`, `json_lexer`,
     `json_stream`, `json`) uses ONLY `CharBuf`, `DynArray`, and `ListSort`
     from `lib/collections` (NEVER `OrdMap`/`StringMap`/`IntMap`/`IntTable`!),
     `REPL_SRCS` adds `$(REPL_JSON)` cleanly with zero name collisions!
   - `tools/builder/` (`BUILDER_LIB_SRCS` and `tools/builder/native.mlb`) has
     no `lib/compiler` at all and links cleanly with `lib/collections/{char_buf,
     dyn_array,list_sort}`, `lib/pretty`, and `lib/json` core.
4. **31-bit SML/NJ 32-bit `int` safety:**
   Every default resource bound (`maxDepth = 512`, `maxInputBytes = 64 MiB`,
   `maxStringBytes = 16 MiB`, etc.) and every integer literal in `lib/json`
   fits cleanly in 31-bit signed `int` (`~1073741824..1073741823`), using
   `IntInf.int` wherever arbitrary precision is required.

### Eight subtle JSON specification & engineering traps

1. **Exact decimal equality vs. IEEE-754 float precision loss (`D3`).**
   `Json.Number of string` preserves arbitrary-precision decimal lexemes
   (`"9007199254740993"`, `"1.00"`, `"1e0"`, `"-0.0"`, `"1e10000"`). Comparing
   by `String.=` falsely treats `"1.0"` and `"1"` as unequal (breaking RFC 6902
   `test` and RFC 9535 `==`), while comparing by `Real.fromString` falsely
   treats `"9007199254740992"` and `"9007199254740993"` as equal and overflows
   on `"1e1000"`!
   *Resolution:* `json_util.sml` normalizes every JSON number lexeme to exact
   canonical scientific form `(neg : bool, digits : string, exp10 : IntInf.int)`
   (with zero normalized to `(false, "0", 0)`), giving exact $O(n)$ total order
   and equality across arbitrary exponents and precisions!

2. **RFC 8785 (JCS) UTF-16 key ordering & ES6 number formatting (`D4`).**
   - RFC 8785 section 3.2.3 sorts object property names by **UTF-16 code units**,
     NOT UTF-8 bytes or Unicode scalar values! Because supplementary scalars
     `U+10000..U+10FFFF` encode as surrogate pairs `0xD800..0xDFFF`, they sort
     **before** BMP scalars `U+E000..U+FFFF` (so `"\uD83D\uDE00"` `U+1F600`
     sorts before `"\uFB33"`!).
   - RFC 8785 section 3.2.2.3 mandates ECMAScript `Number.prototype.toString()`
     formatting (`-0` -> `"0"`, `1e20` -> `"100000000000000000000"`, `1e21` ->
     `"1e+21"`, `0.000001` -> `"0.000001"`, `0.0000001` -> `"1e-7"`, rejecting
     `NaN`/`Infinity` with `JsonPos.Canonical`).
   *Resolution:* Implement explicit `compareUtf16` over `Utf8.decode` and exact
   ECMAScript binary64 formatting verified differentially against pre-installed
   **Node.js v18 `JSON.stringify`** and RFC 8785 official test vectors!

3. **JSONC & JSON5 must never weaken strict RFC 8259 defaults (`D2`).**
   `Json.decode` and `Json.parse` (`JsonConfig.rfc8259`) MUST continue to
   reject comments, trailing commas, single quotes, unquoted keys, hex ints,
   `+1`, `.5`, `5.`, `NaN`/`Infinity`, BOM, and lone surrogates (`320/320`
   `nst/JSONTestSuite`). JSONC (`JsonConfig.jsonc`) and JSON5
   (`JsonConfig.json5`) are strictly opt-in presets!

4. **RFC 6901 JSON Pointer strictness (`D5`).**
   RFC 6901 section 4 forbids leading zeros on array indices (`"/arr/01"` is
   invalid for arrays, while `"/obj/01"` is a valid object key!), requires
   `~1` -> `/` and `~0` -> `~` decoding in exact order (`~01` -> `~1`, NEVER
   `/`!), and reserves `"-"` as the append-past-end index.

5. **RFC 6902 JSON Patch atomicity, self-move & exponential `copy` bombs (`D5`, `D10`).**
   - RFC 6902 section 5 requires atomic all-or-nothing application.
   - Section 4.4 forbids `move` where `from` is a proper prefix of `path`.
   - A 20-operation RFC 6902 patch chaining `{"op":"copy","from":"/a","path":"/b"}`
     doubles document size per step ($2^{20}$ blowup = JSON's Billion Laughs!).
     `JsonPatch.applyWithLimits` bounds total copied/materialized nodes inside
     16 MiB heap (`json/@bomb-bound`)!

6. **RFC 9535 JSONPath filter type system, normalized paths & RFC 9485 I-Regexp (`D6`).**
   - RFC 9535 (February 2024) strictly separates `ValueType`, `LogicalType`, and
     `NodesType` in filter expressions: `@.a` as a test-expr is true iff the
     nodelist is non-empty (even when its value is `false`, `0`, or `null`!),
     whereas `@.a == false` compares values! Negative slice steps (`[5:1:-2]`)
     follow exact RFC 9535 section 2.3.4.2.2 clamping, and normalized paths use
     single-quoted bracket notation (`$['a'][0]['b']`).
   - Built-in `match()` and `search()` use **RFC 9485 I-Regexp**, which is a
     strict subset of `lib/regex`'s existing `Xsd1_1` dialect (`.` excluding
     `\n`/`\r`, `\p{...}` Unicode general categories, no `\d`/`\s`/`\w`/`\i`/`\c`,
     no `\p{Is...}` blocks, no character-class subtraction, no backreferences).
     Adding `Regex.IRegexp` (anchored) and `Regex.IRegexpSearch` (unanchored)
     directly to `lib/regex` gives ReDoS-free linear-time NFA matching with zero
     duplicated regex code!

7. **Lossless updating of JSON and JSONC/JSON5 config files (`D7`, `D8`).**
   Human-edited JSON/JSONC configs (`package.json`, `tsconfig.json`,
   `settings.json`, `devcontainer.json`, `biome.json`) rely on custom
   indentation (2-space, 4-space, tabs), aligned colons, key order, compact
   single-line sub-arrays (`["a", "b"]`), trailing commas, original numeric
   spellings, and `//` / `/* */` comments. Re-encoding from `Json.value`
   destroys comments and creates noisy git diffs.
   *Resolution:* `JsonDoc` stores a span-preserving lossless CST where untouched
   values, members, elements, trivia, and comments hold `Clean` byte slices into
   `source` (`JsonDoc.toString (JsonDoc.parse s) = s` verbatim!), while surgical
   `set`/`delete`/`insertBefore`/`applyPatch` re-renders ONLY modified nodes
   matching parent indentation, quote/comma style, and line ending!

8. **Atomic in-place persistence across POSIX (`D8`).**
   `Json.writeFile`, `JsonDoc.writeFile`, and `JsonDoc.updateFile` write
   to a sibling temp file, call `Posix.IO.fsync`, and atomically swap with
   `OS.FileSys.rename` so a crash never truncates a config file.

---

## Where We Are: Rune Platform Inventory & Host Oracles

### Existing Rune libraries reused (plus additive `IRegexp` in `lib/regex`)

| Rune Library | Used in `lib/json` For |
|---|---|
| [lib/collections](../../../lib/collections/README.md) | `CharBuf` (O(n) string building), `DynArray` (streaming buffers / CST lists), `ListSort` (deterministic UTF-16 & key sorting) |
| [lib/unicode](../../../lib/unicode/README.md) | `Utf8` strict scalar decoding/encoding/validation, `Ascii` predicates & hex values |
| [lib/pretty](../../../lib/pretty/README.md) | `Json.toDoc : emit_config -> Json.value -> role Pretty.doc` and `Json.pretty` with semantic syntax-role annotations |
| [lib/regex](../../../lib/regex/README.md) | RFC 9485 `Regex.IRegexp` & `Regex.IRegexpSearch` (linear-time NFA) for RFC 9535 `JsonPath` `match()` and `search()` |
| [lib/basis](../../../lib/basis/README.md) | 6-host portable SML '97 Basis (`IntInf`, `Real`, `Word8Vector`, `BinIO`/`TextIO`, `Posix.IO.fsync`, `OS.FileSys.rename`) |

### Verified pre-installed live host reference implementations & suites

Audit of the current Linux host environment confirms **six major JSON engines**
are already pre-installed with zero extra package installs:

| Oracle / Suite | Host Status | Role in `lib/json` Verification |
|---|---|---|
| **`nst/JSONTestSuite`** (`tests/lib/json/parsing/`) | **Already vendored in-tree** (320 files) | Offline gate: `y_*` accepted, `n_*` rejected, `i_*` clean across `Json.decode`, `Json.parse`, `JsonStream` (1-byte push), and `JsonDoc` CST identity |
| **`jsonpath-compliance-test-suite` (CTS)** | External corpus (`bin/rune-external jsonconf --cts DIR`) | Official ~500+ case RFC 9535 JSONPath compliance corpus (`cts.json`) |
| **RFC 6902 `json-patch-tests` & RFC 8785 JCS & JSON5 tests** | Embedded goldens + optional `--patch-suite DIR` | Official RFC 6902 Patch, RFC 7396 Merge Patch, RFC 8785 JCS, and JSON5 compliance checks |
| **`jq 1.7`** (`/usr/bin/jq`) | **Pre-installed** | Live differential oracle for JSON parsing, streaming NDJSON, canonical sorting (`jq -S -c`), and queries |
| **Python 3.12.3 `json` & `jsonpatch 1.32`** | **Pre-installed** (`python3 -c 'import json, jsonpatch'`) | Always-available live differential oracle for strict RFC 8259 AND **RFC 6901 JSON Pointer + RFC 6902 JSON Patch + diff**! |
| **Node.js v18.19.1** (`/usr/bin/node`) | **Pre-installed** | Live ECMAScript V8 reference oracle for **RFC 8785 JCS ES6 number serialization** & **UTF-16 code-unit key sorting**! |
| **Ruby 3.2.3 `JSON` & Go 1.22.2 `encoding/json`** | **Pre-installed** | Additional cross-runtime differential oracles on tricky Unicode/surrogate/number edge cases |

---

## What the Specifications Say

### RFC 8259 vs. JSONC vs. JSON5 vs. Streaming & Patch/Query RFCs

| Feature | Strict RFC 8259 (`JsonConfig.rfc8259`, Default) | JSONC (`JsonConfig.jsonc`) | JSON5 (`JsonConfig.json5`) | Handling in `lib/json` |
|---|---|---|---|---|
| Comments (`//`, `/* */`) | Forbidden | Allowed | Allowed | Preserved in `JsonDoc` CST & optional `JsonStream.Comment` events |
| Trailing commas | Forbidden | Allowed | Allowed | Dialect-gated in `json_lexer.sml` & preserved in `JsonDoc` |
| String quotes & escapes | Double quotes only, strict escapes | Same | Single/double quotes, `\xHH`, line continuations | Dialect-gated; valid UTF-8 & surrogate pairs decoded strictly |
| Object keys | Quoted strings only | Quoted strings | Quoted or ES5 unquoted identifiers | Original key quoting preserved in `JsonDoc` |
| Numbers | Exact RFC 8259 grammar | Same | Adds `0x` hex, `+`, `.5`, `5.`, `Infinity`, `NaN` | Exact lexical spelling in `Json.Number`; exact decimal comparison |
| Multi-value streams | Single top-level value | Single value | Single value | `JsonStream.from*Mode` (`Ndjson` & `Rfc7464Seq` `0x1E`) |
| Duplicate object keys | Allowed (`PreserveAll` default) | Configurable | Configurable | `PreserveAll`, `RejectDuplicate`, `KeepLast`, `KeepFirst` |
| Canonical form | N/A | N/A | N/A | **RFC 8785 JCS** (`Json.encodeCanonical`): UTF-16 key sort + ES6 numbers |
| Addressing & patching | N/A | N/A | N/A | **RFC 6901** `JsonPointer`, **RFC 6902** `JsonPatch`, **RFC 7396** Merge Patch, **RFC 9535** `JsonPath` + **RFC 9485** `Regex.IRegexp` |

---

## Literature & Existing Implementations

- **`nst/JSONTestSuite` (Nicolas Seriot):** The canonical 320-case JSON parser
  torture test exposing subtle RFC 8259 edge cases across 30+ parsers.
- **RFC 8785 JCS (`cyberphone/json-canonicalization`, Anders Rundgren):**
  Defines cryptographic-grade canonical JSON with UTF-16 key ordering and
  ECMAScript shortest-decimal number serialization.
- **RFC 9535 JSONPath (Stefan Goessner, Glyn Normington, Carsten Bormann,
  February 2024), RFC 9485 I-Regexp (Carsten Bormann, Tim Bray, March 2024),
  and `jsonpath-compliance-test-suite`:** The formal IETF JSONPath and
  interoperable regex standards resolving divergent dialects with a strict
  filter type system and normalized path grammar.
- **Microsoft `node-jsonc-parser` & Rust `serde_json` / `json-edit`:**
  Demonstrate span-backed JSON/JSONC editing that preserves developer comments,
  indentation, and trailing commas in VS Code configs (`tsconfig.json`,
  `settings.json`).
- **`jq` (Stephen Dolan) & Python `jsonpatch` (Stefan Koegl):** Canonical query,
  streaming NDJSON, and RFC 6902 JSON Patch/diff reference engines (both
  pre-installed on this host).
- **Huet's Zipper (JFP 1997) & Wadler-Lindig Pretty Printing (2000/2003):**
  Established patterns across Rune (`XmlCursor`, `YamlCursor`, `TomlCursor`,
  `MdCursor`, `Pretty`), adopted directly for `JsonCursor` and `Json.toDoc`.

---

## Architectural Decisions (`D1`-`D12`)

| Decision | Choice | Summary |
|---|---|---|
| **D1** | Decouple `lib/compiler` from `lib/json` + ONE unified `Json` facade | Tiny ~30-line `lib/compiler/util/jsonemit.sml` removes `lib/json` from `rune.plan` completely; `structure Json :> JSON` keeps 100% existing compatibility AND owns all core parsing/encoding/JCS/Pretty/equality/accessors (zero `JsonCodec` split!) |
| **D2** | Strict RFC 8259 default + opt-in JSONC & JSON5 + NDJSON / RFC 7464 | Full 320/320 `JSONTestSuite` compliance by default; opt-in `JsonConfig.jsonc`, `JsonConfig.json5`, duplicate-key policies, and streaming NDJSON/7464 |
| **D3** | Exact decimal comparison + `JsonBuild` combinators | Arbitrary-precision decimal normalization `(sign, digits, exp10)` without float precision loss; validating SML '97 builders over `Json.value` |
| **D4** | Pull & push `JsonStream` + RFC 8785 JCS + `Pretty.doc` on `Json` | $O(\text{depth})$ streaming reader & writer, UTF-16/ES6 RFC 8785 JCS `Json.encodeCanonical`, and `lib/pretty` syntax-annotated `Json.toDoc`/`pretty` |
| **D5** | Dedicated `JsonPointer` (RFC 6901) & `JsonPatch` (RFC 6902 + 7396) | Strict RFC 6901 pointers (incl. URI fragments), atomic RFC 6902 patches + minimal `diff`, copy-bomb limits, and RFC 7396 Merge Patch |
| **D6** | Full RFC 9535 `JsonPath` + RFC 9485 `Regex.IRegexp` in `lib/regex` | Standardized JSONPath queries, slices, typed filters (ValueType/LogicalType/NodesType), normalized paths, and ReDoS-free `match`/`search` reusing `lib/regex` with zero duplicated regex engine |
| **D7** | Span-preserving lossless JSON/JSONC/JSON5 CST (`JsonDoc`) | Byte-exact zero-edit identity `toString (parse s) = s`; untouched formatting, escapes, numbers, trailing commas & comments preserved verbatim |
| **D8** | Surgical `JsonDoc` updates + lossless RFC 6902/7396 + `JsonCursor` + atomic I/O | In-place minimal-diff edits & patches on `JsonDoc`, JSONC comment setters, pure Huet zipper `JsonCursor`, and atomic temp+`fsync`+`rename` `writeFile`/`updateFile` |
| **D9** | **100% 6-host portable** (`requires collections unicode pretty regex end`) | Runs across MLton, SML/NJ (64 & 32-bit), Poly/ML, MLKit & Rune (`libhosts.sml`), 31-bit `int`-safe, zero duplicated buffers/sorts/regex, collision-free with `REPL_SRCS` & `runeffi.plan` |
| **D10** | Configurable limits + 16 MiB bomb & 256 MiB stream proofs | Caps on depth, strings, numbers, array items, object members, bytes, and RFC 6902 copy expansion (`json/@bomb-bound`, `json/@stream-bound`) |
| **D11** | Multi-suite & multi-engine conformance (`bin/rune-external jsonconf`) | `JSONTestSuite`, RFC 9535 CTS, RFC 6902 tests, RFC 8785 JCS, live `jq 1.7`, Python `json` + `jsonpatch 1.32`, Node.js v18, Ruby 3.2, Go 1.22, `--no-oracle` |
| **D12** | Benchmarks, 3 `Ordinary` 6-host examples & complete `runedoc` docs | `-O2 --count` benchmarks, `examples/json/{query_and_canonicalize,tsconfig_updater,ndjson_filter}`, and full `docs/lib/json/` + `docs/lib/regex/` |

---

## Acyclic Library & Module Architecture

```mermaid
flowchart TD
  Col["lib/collections"]
  Uni["lib/unicode"]
  Pre["lib/pretty"]
  Reg["lib/regex (incl. RFC 9485 IRegexp)"]
  Pos["JsonPos (JSON_POS)"]
  Cfg["JsonConfig (JSON_CONFIG)"]
  Str["JsonStream (JSON_STREAM)"]
  Main["Json (JSON, unified primary facade)"]
  Bld["JsonBuild (JSON_BUILD)"]
  Ptr["JsonPointer (JSON_POINTER)"]
  Pat["JsonPatch (JSON_PATCH)"]
  Pth["JsonPath (JSON_PATH)"]
  Doc["JsonDoc (JSON_DOC)"]
  Cur["JsonCursor (JSON_CURSOR)"]

  Uni --> Pos
  Pos --> Cfg
  Col --> Str
  Uni --> Str
  Pos --> Str
  Cfg --> Str
  Col --> Main
  Uni --> Main
  Pre --> Main
  Pos --> Main
  Cfg --> Main
  Str --> Main
  Uni --> Bld
  Pos --> Bld
  Main --> Bld
  Pos --> Ptr
  Main --> Ptr
  Pos --> Pat
  Cfg --> Pat
  Main --> Pat
  Ptr --> Pat
  Reg --> Pth
  Pos --> Pth
  Main --> Pth
  Col --> Doc
  Pos --> Doc
  Cfg --> Doc
  Str --> Doc
  Main --> Doc
  Ptr --> Doc
  Pat --> Doc
  Main --> Cur
  Ptr --> Cur
  Doc --> Cur
```

### Planned `lib/json/library.build`

```text
(* The JSON library (docs/plans/lib/json.md): strict RFC 8259 default plus
   opt-in JSONC and JSON5 dialects, NDJSON and RFC 7464 streaming, RFC 8785 JCS
   canonicalization, lib/pretty layout, validating builders, RFC 6901 JSON
   Pointer, RFC 6902 JSON Patch and diff, RFC 7396 Merge Patch, RFC 9535
   JSONPath (powered by lib/regex RFC 9485 I-Regexp), lossless span-preserving
   CST minimal-diff updating, and a pure Huet zipper cursor. Fully 6-host
   portable. *)
requires collections unicode pretty regex end
exports (structure JsonPos, signature JSON_POS,
         structure JsonConfig, signature JSON_CONFIG,
         structure JsonStream, signature JSON_STREAM,
         structure Json, signature JSON,
         structure JsonBuild, signature JSON_BUILD,
         structure JsonPointer, signature JSON_POINTER,
         structure JsonPatch, signature JSON_PATCH,
         structure JsonPath, signature JSON_PATH,
         structure JsonDoc, signature JSON_DOC,
         structure JsonCursor, signature JSON_CURSOR)
annotate "demand" in
  json_pos_sig.sml
  json_pos.sml
  json_config_sig.sml
  json_config.sml
  json_util.sml
  json_lexer.sml
  json_stream_sig.sml
  json_stream.sml
  json_sig.sml
  json.sml
  json_build_sig.sml
  json_build.sml
  json_pointer_sig.sml
  json_pointer.sml
  json_patch_sig.sml
  json_patch.sml
  json_path_sig.sml
  json_path.sml
  json_cst.sml
  json_doc_sig.sml
  json_doc.sml
  json_cursor_sig.sml
  json_cursor.sml
end
```

---

## Complete Public SML '97 Signatures (`lib/json` + `lib/regex` addition)

All ten `lib/json` signatures below follow Rune's SML '97, 6-host portability,
and `runedoc` conventions (7-bit ASCII only, no `withtype` inside signatures,
`Area: Data formats`, summary first paragraph <= 160 chars, usage heads,
`Raises:`, and executable `Example:` claims).

### 0. Additive RFC 9485 I-Regexp Dialect in `lib/regex` (`lib/regex/regex_sig.sml`)

```sml
  (* The regular expression dialect selecting syntax and anchoring rules. *)
  datatype dialect =
      Xsd1_1        (* Implicit full-string anchor; no ^/$, no reluctant, no backrefs *)
    | XPath3_1      (* Unanchored; ^/$, reluctant quantifiers, captures, backrefs \1..\99 *)
    | IRegexp       (* RFC 9485 I-Regexp, implicitly anchored (RFC 9535 match()) *)
    | IRegexpSearch (* RFC 9485 I-Regexp, unanchored substring (RFC 9535 search()) *)
```

Notes on `IRegexp` / `IRegexpSearch` in `lib/regex/regex_ast.sml` and
`lib/regex/regex_vm.sml`:
- Shares 100% of the linear-time Thompson/Pike NFA (`RegexVm`) and Unicode
  general category table (`RegexClass.lookupCategory`), immune to ReDoS!
- Enforces RFC 9485 syntax strictly: rejects flags, `^`/`$` anchors (treats
  them as literals outside character classes), reluctant quantifiers,
  backreferences, non-capturing `(?:...)`, `\d`/`\D`/`\s`/`\S`/`\w`/`\W`/
  `\i`/`\I`/`\c`/`\C`, `\p{Is...}` Unicode blocks, and character-class
  subtraction `[a-z-[b]]`.
- `.` matches every Unicode scalar except `\n` (`U+000A`) and `\r` (`U+000D`)
  (`RegexClass.DotNoNewline`).
- `IRegexp` uses `anchored = true` (full-string match for RFC 9535 `match()`);
  `IRegexpSearch` uses `anchored = false` (substring match for RFC 9535
  `search()`).

### 1. `JSON_POS` (`lib/json/json_pos_sig.sml`)

```sml
(* Source positions, spans, and structured diagnostics for JSON, JSONC, JSON5,
   JSON Pointer, JSON Patch, JSONPath, canonicalization, and lossless editing.

   Line and column numbers are 1-based, with columns counted in Unicode scalar
   values.

   Area: Data formats *)
signature JSON_POS =
sig
  (* A point in a JSON input stream: 0-based byte offset and 1-based line
     and column. *)
  type pos = {byteOffset : int, line : int, column : int}

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file or stream name. *)
  type span = {source : string option, startPos : pos, endPos : pos}

  (* Classification of a JSON error. *)
  datatype error_category =
      Lexical
    | Syntax
    | Utf8
    | DuplicateKey
    | DialectError
    | Limit
    | Pointer
    | Patch
    | PatchTestFailed
    | Path
    | Canonical
    | Serialization
    | Io

  (* A structured JSON error carrying category, short machine code, human
     message, source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Raised by JSON parsers, pointers, patches, paths, canonicalizer, and editors. *)
  exception JsonError of error

  (* The initial position at byte offset 0, line 1, column 1.

     Example: `#line JsonPos.start = 1 andalso #column JsonPos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `formatPos p` formats `p` as `"line:column"`.

     Example: `JsonPos.formatPos JsonPos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line.

     Example: `JsonPos.formatError {category = JsonPos.Syntax, code = "E001", message = "unexpected token", span = {source = SOME "a.json", startPos = JsonPos.start, endPos = JsonPos.start}, context = NONE} = "a.json:1:1: [Syntax/E001] unexpected token"` *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline pointing at `span`. *)
  val formatErrorWithSource : string * error -> string
end
```

### 2. `JSON_CONFIG` (`lib/json/json_config_sig.sml`)

```sml
(* Forward-compatible configuration, dialect presets (RFC 8259, JSONC, JSON5),
   duplicate-key policies, emission options, and resource bounds for `lib/json`.

   Area: Data formats *)
signature JSON_CONFIG =
sig
  (* JSON lexical grammar dialect. *)
  datatype dialect =
      Rfc8259 (* Strict RFC 8259 (default): no comments, no trailing commas. *)
    | Jsonc   (* RFC 8259 plus `//` & `/* */` comments and trailing commas. *)
    | Json5   (* JSON5 1.0.0: JSONC plus single quotes, unquoted keys, hex, NaN/Inf. *)

  (* Policy when a JSON object contains duplicate member names. *)
  datatype duplicate_key_policy =
      PreserveAll     (* Keep every member in source order (matches `Json.decode`). *)
    | RejectDuplicate (* Raise `JsonPos.JsonError` (`DuplicateKey`) on duplicates. *)
    | KeepLast        (* Keep the last binding for each key. *)
    | KeepFirst       (* Keep the first binding for each key. *)

  (* Configurable DoS and memory-safety resource bounds (31-bit int safe). *)
  type limits = {
    maxDepth : int option,
    maxStringBytes : int option,
    maxNumberBytes : int option,
    maxArrayItems : int option,
    maxObjectMembers : int option,
    maxInputBytes : int option,
    maxPatchCopyNodes : int option
  }

  (* Formatting options for JSON serialization and Pretty layout. *)
  type emit_config = {
    indent : int option,
    width : int,
    sortKeys : bool,
    asciiOnly : bool,
    canonical : bool,
    trailingComma : bool,
    lineEnding : string
  }

  (* Abstract parser and streaming configuration. *)
  type config

  (* Strict RFC 8259 configuration with safe default bounds. *)
  val rfc8259 : config

  (* Default configuration (alias for `rfc8259`). *)
  val default : config

  (* Opt-in JSONC preset (`//` and `/* */` comments, trailing commas). *)
  val jsonc : config

  (* Opt-in JSON5 1.0.0 preset. *)
  val json5 : config

  (* Safe default resource bounds preventing deep nesting and flood DoS. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`JsonStream`). *)
  val unlimited : limits

  (* Compact RFC 8259 emission options (`indent = NONE`). *)
  val compactEmit : emit_config

  (* Indented 2-space human-readable emission options. *)
  val prettyEmit : emit_config

  (* RFC 8785 JCS canonical emission options (`canonical = true`, `sortKeys = true`). *)
  val canonicalEmit : emit_config

  (* `withDialect d cfg` selects lexical dialect `d`. *)
  val withDialect : dialect -> config -> config

  (* `withDuplicateKeys p cfg` sets the duplicate object-key policy. *)
  val withDuplicateKeys : duplicate_key_policy -> config -> config

  (* `withAllowBom b cfg` allows or rejects a leading UTF-8 BOM (default `false`). *)
  val withAllowBom : bool -> config -> config

  (* `withReportComments b cfg` controls whether `JsonStream` emits `Comment` events. *)
  val withReportComments : bool -> config -> config

  (* `withSourceName name cfg` attaches a file or stream name to all spans. *)
  val withSourceName : string option -> config -> config

  (* `withLimits lim cfg` sets parser and patch resource bounds. *)
  val withLimits : limits -> config -> config

  (* `dialectOf cfg` returns the active dialect of `cfg`.

     Example: `JsonConfig.dialectOf JsonConfig.default = JsonConfig.Rfc8259` *)
  val dialectOf : config -> dialect

  (* `duplicateKeysOf cfg` returns the duplicate-key policy of `cfg`. *)
  val duplicateKeysOf : config -> duplicate_key_policy

  (* `allowBomOf cfg` is `true` iff a leading UTF-8 BOM is permitted. *)
  val allowBomOf : config -> bool

  (* `reportCommentsOf cfg` is `true` iff `JsonStream` emits `Comment` events. *)
  val reportCommentsOf : config -> bool

  (* `sourceNameOf cfg` returns the source label attached to spans, if any. *)
  val sourceNameOf : config -> string option

  (* `limitsOf cfg` returns the active resource limits of `cfg`. *)
  val limitsOf : config -> limits
end
```

### 3. `JSON_STREAM` (`lib/json/json_stream_sig.sml`)

```sml
(* Bounded-memory RFC 8259 / JSONC / JSON5 streaming event parser, NDJSON and
   RFC 7464 JSON Text Sequence reader, pure incremental push decoder, and
   symmetric streaming writer.

   Area: Data formats *)
signature JSON_STREAM =
sig
  (* Style of a JSONC / JSON5 comment event. *)
  datatype comment_kind =
      LineComment  (* `// ...` *)
    | BlockComment (* `/* ... */` *)

  (* Framing mode for multi-value JSON streams. *)
  datatype stream_mode =
      SingleValue  (* Exactly one RFC 8259/JSONC/JSON5 root value. *)
    | Ndjson       (* Zero or more newline-delimited JSON values (JSON Lines). *)
    | Rfc7464Seq   (* RFC 7464 `0x1E` RS-delimited JSON Text Sequences. *)

  (* A streaming JSON event (pure `eqtype`). *)
  datatype event =
      NullVal
    | BoolVal of bool
    | NumberVal of string
    | StringVal of string
    | ArrayStart
    | ArrayEnd
    | ObjectStart
    | ObjectKey of string
    | ObjectEnd
    | Comment of {kind : comment_kind, text : string}

  (* ---- Pull reader (primary constant-memory streaming API) ---- *)

  (* A stateful pull reader yielding JSON events one at a time. *)
  type reader

  (* `fromString cfg s` constructs a single-value pull reader over `s`. *)
  val fromString : JsonConfig.config -> string -> reader

  (* `fromSubstring cfg ss` constructs a pull reader over `ss`. *)
  val fromSubstring : JsonConfig.config -> Substring.substring -> reader

  (* `fromBytes cfg bytes` constructs a pull reader over UTF-8 `bytes`. *)
  val fromBytes : JsonConfig.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromBinStream : JsonConfig.config -> BinIO.instream -> reader

  (* `fromTextStream cfg ins` constructs a pull reader streaming chunks from `ins`. *)
  val fromTextStream : JsonConfig.config -> TextIO.instream -> reader

  (* `fromChunks cfg refill` constructs a pull reader pulling byte chunks from
     `refill ()` until `NONE`. *)
  val fromChunks : JsonConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `fromChunksMode mode cfg refill` constructs a pull reader in `SingleValue`,
     `Ndjson`, or `Rfc7464Seq` framing mode. *)
  val fromChunksMode : stream_mode -> JsonConfig.config -> (unit -> Word8VectorSlice.slice option) -> reader

  (* `fromStringMode mode cfg s` constructs a pull reader over `s` in `mode`. *)
  val fromStringMode : stream_mode -> JsonConfig.config -> string -> reader

  (* `next r` returns the next `(event, span)` from `r`, or `NONE` at EOF.

     Raises: `JsonPos.JsonError` on syntax, UTF-8, dialect, or limit errors. *)
  val next : reader -> (event * JsonPos.span) option

  (* `fold f init r` folds `f` left-to-right over every `(event, span)` in `r`. *)
  val fold : (event * JsonPos.span * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` applies `f` to every `(event, span)` in `r`. *)
  val app : (event * JsonPos.span -> unit) -> reader -> unit

  (* `toList r` drains all remaining events from `r` into a list. *)
  val toList : reader -> (event * JsonPos.span) list

  (* ---- Pure incremental push decoder ---- *)

  (* An immutable incremental JSON event decoder. *)
  type push_decoder

  (* `pushDecoder cfg` creates a fresh single-value incremental decoder. *)
  val pushDecoder : JsonConfig.config -> push_decoder

  (* `pushDecoderMode mode cfg` creates a fresh incremental decoder in `mode`. *)
  val pushDecoderMode : stream_mode -> JsonConfig.config -> push_decoder

  (* `feed (dec, slice)` processes `slice`, returning completed events and the
     updated decoder state. *)
  val feed : push_decoder * Word8VectorSlice.slice -> (event * JsonPos.span) list * push_decoder

  (* `finishPush dec` flushes end-of-stream events and validates completion. *)
  val finishPush : push_decoder -> (event * JsonPos.span) list

  (* ---- Symmetric bounded-memory streaming writer ---- *)

  (* A streaming JSON event writer. *)
  type writer

  (* `writerToSink opts sink` creates a streaming JSON writer writing to `sink`. *)
  val writerToSink : JsonConfig.emit_config -> (string -> unit) -> writer

  (* `writerToTextStream opts outs` writes streaming JSON to `outs`. *)
  val writerToTextStream : JsonConfig.emit_config -> TextIO.outstream -> writer

  (* `writerToBinStream opts outs` writes streaming UTF-8 JSON to `outs`. *)
  val writerToBinStream : JsonConfig.emit_config -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` emits `ev` to `w`.

     Raises: `JsonPos.JsonError` (`Serialization`) on invalid event sequence. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates stream completion and flushes `w`. *)
  val finishWriter : writer -> unit
end
```

### 4. Unified `JSON` (`lib/json/json_sig.sml`)

Preserves 100% of every existing declaration in `JSON` (`value`, `Syntax`,
`maxDepth`, `decode`, `encode`, `encodeIndented`, `int`, `intInf`, `toInt`,
`toIntInf`, `member`) AND unifies all extended parsing, NDJSON/RFC 7464,
RFC 8785 JCS canonicalization, `lib/pretty` rendering, exact decimal equality,
atomic file writing, and typed accessors directly on `Json`:

```sml
(* JSON (RFC 8259) with opt-in JSONC and JSON5 dialects, NDJSON and RFC 7464
   sequences, RFC 8785 JCS canonicalization, `lib/pretty` layout, exact decimal
   semantic equality, and typed accessors.

   Default reading (`decode` and `parse`) is strict RFC 8259 in UTF-8: no
   comments, no trailing commas, no single quotes, no NaN, and no lone
   surrogates. Numbers preserve their exact lexical spelling in `Number of
   string`, and objects preserve source member order.

   Area: Data formats *)
signature JSON =
sig
  (* A JSON value. *)
  datatype value =
      Null
    | Bool of bool
    | Number of string             (* as written: `-? int frac? exp?` of the RFC's grammar *)
    | String of string             (* UTF-8 *)
    | Array of value list
    | Object of (string * value) list

  (* Semantic syntax roles for `lib/pretty`-annotated JSON rendering. *)
  datatype role =
      KeyRole
    | StringRole
    | NumberRole
    | BoolRole
    | NullRole
    | CommentRole
    | PunctRole

  (* What `decode` raises: the byte offset where the text stops being JSON,
     and what is wrong there. *)
  exception Syntax of int * string

  (* How deeply arrays and objects may nest in a text `decode` reads.

     Example: `Json.maxDepth = 512` *)
  val maxDepth : int

  (* ---- Core RFC 8259 decoding & encoding (existing API, 100% preserved) ---- *)

  (* `decode s` is the value the JSON text `s` is.

     Raises: `Syntax` if `s` is not one JSON value with only blanks around
     it, or nests deeper than `maxDepth`.

     Example: `Json.decode " [1, \"two\", null] " = Json.Array [Json.Number "1", Json.String "two", Json.Null]` *)
  val decode : string -> value

  (* `encode v` is `v` written as compact JSON text: no blank between
     tokens, `"`, `\` and the control characters escaped, the rest of the
     UTF-8 of strings left as it is.

     Raises: `Domain` if a `Number` is not a number of the RFC's grammar.

     Example: `Json.encode (Json.Object [("a", Json.Array [Json.Bool true, Json.String "\n"])]) = "{\"a\":[true,\"\\n\"]}"`

     Example: `Json.encode (Json.String "caf\233") = "\"caf\\u00E9\""` *)
  val encode : value -> string

  (* `encodeIndented n v` is `v` written as JSON text with each element and
     member on a line of its own, indented by `n` blanks a level.

     Raises: `Domain` where `encode` would.

     Example: `Json.encodeIndented 2 (Json.Array [Json.Null]) = "[\n  null\n]"` *)
  val encodeIndented : int -> value -> string

  (* `int i` is the number `i`.

     Example: `Json.int ~3 = Json.Number "-3"` *)
  val int : int -> value

  (* `intInf i` is the integer `i`, without a host-width restriction.

     Example: `Json.intInf (IntInf.fromInt ~3) = Json.Number "-3"` *)
  val intInf : IntInf.int -> value

  (* `toInt v` is the integer `v` is, when it is a `Number` with no
     fraction or exponent that fits an `int`; `NONE` otherwise.

     Example: `Json.toInt (Json.Number "-42") = SOME ~42 andalso Json.toInt (Json.Number "4.2") = NONE` *)
  val toInt : value -> int option

  (* `toIntInf v` is the integer of a number with no fraction or exponent.

     Example: `Json.toIntInf (Json.Number "2147483647") = IntInf.fromString "2147483647"` *)
  val toIntInf : value -> IntInf.int option

  (* `member (name, v)` is the value of the first member called `name` of
     the object `v`, or `NONE` when `v` is not an object or has none.

     Example: `Json.member ("b", Json.Object [("a", Json.Null), ("b", Json.Bool false)]) = SOME (Json.Bool false)` *)
  val member : string * value -> value option

  (* ---- Extended parsing (rich `JsonPos` errors, JSONC/JSON5, NDJSON/7464) ---- *)

  (* `parse s` parses a single strict RFC 8259 JSON value with rich `JsonPos` errors.

     Raises: `JsonPos.JsonError` on syntax, UTF-8, or limit errors.

     Example: `Json.equal (Json.parse "{\"a\":1.0}", Json.Object [("a", Json.Number "1")])` *)
  val parse : string -> value

  (* `parseWith cfg s` parses a single value from `s` under `cfg` (RFC 8259, JSONC, or JSON5). *)
  val parseWith : JsonConfig.config -> string -> value

  (* `parseBytes cfg bytes` parses a single value from UTF-8 `bytes` under `cfg`. *)
  val parseBytes : JsonConfig.config -> Word8Vector.vector -> value

  (* `parseFile cfg path` reads and parses a JSON/JSONC/JSON5 file from `path`. *)
  val parseFile : JsonConfig.config -> string -> value

  (* `parseLines cfg s` parses an NDJSON / JSON Lines string into a value list. *)
  val parseLines : JsonConfig.config -> string -> value list

  (* `parseSeq cfg s` parses an RFC 7464 JSON Text Sequence (`0x1E` RS-delimited). *)
  val parseSeq : JsonConfig.config -> string -> value list

  (* ---- Extended encoding, RFC 8785 JCS, `lib/pretty` & atomic file writing ---- *)

  (* `encodeWith opts v` encodes `v` under explicit emission options `opts`. *)
  val encodeWith : JsonConfig.emit_config -> value -> string

  (* `encodeCanonical v` encodes `v` per RFC 8785 (JSON Canonicalization Scheme).

     Sorts object keys by UTF-16 code units and formats numbers per ECMAScript
     shortest-decimal rules. Raises `JsonPos.JsonError` (`Canonical`) on
     non-finite JSON5 numbers.

     Example: `Json.encodeCanonical (Json.Object [("b", Json.Number "1.00"), ("a", Json.Number "-0.0")]) = "{\"a\":0,\"b\":1}"` *)
  val encodeCanonical : value -> string

  (* `encodeLines vs` encodes `vs` as newline-delimited NDJSON. *)
  val encodeLines : value list -> string

  (* `encodeSeq vs` encodes `vs` as an RFC 7464 `0x1E` JSON Text Sequence. *)
  val encodeSeq : value list -> string

  (* `writeFile opts path v` atomically writes `v` to `path` via sibling temp
     file, `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : JsonConfig.emit_config -> string -> value -> unit

  (* `toDoc opts v` builds a syntax-annotated `Pretty.doc` for `v`. *)
  val toDoc : JsonConfig.emit_config -> value -> role Pretty.doc

  (* `pretty width v` renders `v` laid out cleanly at column width `width`. *)
  val pretty : int -> value -> string

  (* `prettyWith opts width v` renders `v` under `opts` at column width `width`. *)
  val prettyWith : JsonConfig.emit_config -> int -> value -> string

  (* ---- Exact decimal semantic equality, ordering & typed accessors ---- *)

  (* `equalNumber (a, b)` compares two JSON numeric lexemes exactly in decimal.

     Example: `Json.equalNumber ("1.00", "1e0") andalso Json.equalNumber ("-0.0", "0")` *)
  val equalNumber : string * string -> bool

  (* `compareNumber (a, b)` orders two JSON numeric lexemes exactly in decimal. *)
  val compareNumber : string * string -> order

  (* `equal (a, b)` tests semantic JSON equality (exact decimal number equality
     and key-order-independent object equality). *)
  val equal : value * value -> bool

  (* `compare (a, b)` defines a strict total semantic order over `value`. *)
  val compare : value * value -> order

  (* `isNull v` is `true` iff `v` is `Null`. *)
  val isNull : value -> bool

  (* `toBool v` returns `SOME b` if `v` is `Bool b`, or `NONE`. *)
  val toBool : value -> bool option

  (* `toReal v` parses `Number s` as IEEE-754 `real`, or `NONE`. *)
  val toReal : value -> real option

  (* `toStringVal v` returns `SOME s` if `v` is `String s`, or `NONE`. *)
  val toStringVal : value -> string option

  (* `toArray v` returns `SOME xs` if `v` is `Array xs`, or `NONE`. *)
  val toArray : value -> value list option

  (* `toObject v` returns `SOME ms` if `v` is `Object ms`, or `NONE`. *)
  val toObject : value -> (string * value) list option

  (* `getField (k, v)` looks up member `k` in object `v`, or `NONE`. *)
  val getField : string * value -> value option

  (* `getIndex (i, v)` returns element `i` (0-based) of array `v`, or `NONE`. *)
  val getIndex : int * value -> value option

  (* `getIn (ks, v)` walks nested object keys `ks` inside `v`. *)
  val getIn : string list * value -> value option

  (* `keys v` returns member names in source order if `v` is `Object`, else `[]`. *)
  val keys : value -> string list
end
```

### 5. `JSON_BUILD` (`lib/json/json_build_sig.sml`)

```sml
(* Validating SML '97 creation combinators over `Json.value`.

   Validates UTF-8 strings, finite numbers, RFC 8259 numeric grammar, and
   duplicate object keys eagerly.

   Area: Data formats *)
signature JSON_BUILD =
sig
  (* The JSON `null` value. *)
  val null : Json.value

  (* `bool b` constructs `Json.Bool b`. *)
  val bool : bool -> Json.value

  (* `int n` constructs `Json.int n`. *)
  val int : int -> Json.value

  (* `intInf n` constructs `Json.intInf n`. *)
  val intInf : IntInf.int -> Json.value

  (* `real x` formats finite IEEE-754 `x` as `Json.Number`.

     Raises: `JsonPos.JsonError` (`Serialization`) if `x` is `NaN` or infinite. *)
  val real : real -> Json.value

  (* `number s` validates `s` against RFC 8259 number grammar and returns `Json.Number s`. *)
  val number : string -> Json.value

  (* `str s` constructs a validated UTF-8 `Json.String s`.

     Raises: `JsonPos.JsonError` (`Utf8`) if `s` is ill-formed UTF-8. *)
  val str : string -> Json.value

  (* `array vs` constructs `Json.Array vs`. *)
  val array : Json.value list -> Json.value

  (* `field (k, v)` creates a validated single-member object fragment `[(k, v)]`. *)
  val field : string * Json.value -> (string * Json.value) list

  (* `optField (k, vo)` creates `[(k, v)]` when `vo = SOME v`, or `[]`. *)
  val optField : string * Json.value option -> (string * Json.value) list

  (* `object fragments` builds a `Json.Object` rejecting duplicate keys.

     Raises: `JsonPos.JsonError` (`DuplicateKey`) on repeated keys.

     Example: `Json.member ("ok", JsonBuild.object [JsonBuild.field ("ok", JsonBuild.bool true)]) = SOME (Json.Bool true)` *)
  val object : (string * Json.value) list list -> Json.value

  (* `objectRaw entries` builds a `Json.Object` preserving raw entry order. *)
  val objectRaw : (string * Json.value) list -> Json.value
end
```

### 6. `JSON_POINTER` (`lib/json/json_pointer_sig.sml`)

```sml
(* RFC 6901 JSON Pointer parsing, URI fragment encoding, lookup, and pure
   functional updates over `Json.value`.

   Area: Data formats *)
signature JSON_POINTER =
sig
  (* A compiled RFC 6901 JSON Pointer (pure `eqtype`). *)
  eqtype pointer

  (* The root pointer `""`. *)
  val root : pointer

  (* `fromTokens ts` builds a pointer from unescaped reference tokens `ts`. *)
  val fromTokens : string list -> pointer

  (* `tokens p` returns the unescaped reference tokens of `p`. *)
  val tokens : pointer -> string list

  (* `child (p, k)` appends object member token `k` to `p`. *)
  val child : pointer * string -> pointer

  (* `index (p, i)` appends non-negative array index `i` to `p`.

     Raises: `JsonPos.JsonError` (`Pointer`) if `i < 0`. *)
  val index : pointer * int -> pointer

  (* `append p` appends the RFC 6901 `"-"` end-of-array token to `p`. *)
  val append : pointer -> pointer

  (* `concat (p1, p2)` concatenates `p1` followed by `p2`. *)
  val concat : pointer * pointer -> pointer

  (* `isProperPrefix (a, b)` is `true` iff `a` is a strict ancestor of `b`. *)
  val isProperPrefix : pointer * pointer -> bool

  (* `parse s` parses an RFC 6901 JSON Pointer (`""`, `"/a/b/0"`, `"/a~1b/c~0d"`).

     Raises: `JsonPos.JsonError` (`Pointer`) on missing leading `/` or invalid `~` escape.

     Example: `JsonPointer.toString (JsonPointer.parse "/a~1b/0") = "/a~1b/0"` *)
  val parse : string -> pointer

  (* `toString p` renders `p` in RFC 6901 syntax (`~` -> `~0`, `/` -> `~1`). *)
  val toString : pointer -> string

  (* `parseUriFragment s` parses an RFC 6901 section 6 URI fragment (`"#"`, `"#/a%20b/0"`). *)
  val parseUriFragment : string -> pointer

  (* `toUriFragment p` renders `p` as an RFC 6901 section 6 URI fragment. *)
  val toUriFragment : pointer -> string

  (* `get (p, v)` resolves `p` against `v`, enforcing RFC 6901 no-leading-zero array indices. *)
  val get : pointer * Json.value -> Json.value option

  (* `exists (p, v)` is `true` iff `p` resolves to a value in `v`. *)
  val exists : pointer * Json.value -> bool

  (* `set (p, newVal, doc)` inserts or replaces `newVal` at `p` in `doc`. *)
  val set : pointer * Json.value * Json.value -> Json.value

  (* `remove (p, doc)` removes the value at `p` from `doc`. *)
  val remove : pointer * Json.value -> Json.value
end
```

### 7. `JSON_PATCH` (`lib/json/json_patch_sig.sml`)

```sml
(* RFC 6902 JSON Patch (atomic apply and minimal structural diff) and RFC 7396
   JSON Merge Patch over `Json.value`.

   Area: Data formats *)
signature JSON_PATCH =
sig
  (* A single RFC 6902 JSON Patch operation. *)
  datatype operation =
      Add of {path : JsonPointer.pointer, value : Json.value}
    | Remove of {path : JsonPointer.pointer}
    | Replace of {path : JsonPointer.pointer, value : Json.value}
    | Move of {from : JsonPointer.pointer, path : JsonPointer.pointer}
    | Copy of {from : JsonPointer.pointer, path : JsonPointer.pointer}
    | Test of {path : JsonPointer.pointer, value : Json.value}

  (* An ordered RFC 6902 patch document. *)
  type patch = operation list

  (* `fromJson j` decodes an RFC 6902 JSON Patch array into `patch`.

     Raises: `JsonPos.JsonError` (`Patch` or `Pointer`) on malformed operations. *)
  val fromJson : Json.value -> patch

  (* `toJson p` encodes `p` as a standard RFC 6902 JSON array. *)
  val toJson : patch -> Json.value

  (* `apply (p, doc)` atomically applies RFC 6902 patch `p` to `doc`.

     Raises: `JsonPos.JsonError` (`Patch`, `PatchTestFailed`, or `Limit`) on error.

     Example: `Json.equal (JsonPatch.apply ([JsonPatch.Add {path = JsonPointer.parse "/b", value = Json.int 2}], Json.Object [("a", Json.int 1)]), Json.Object [("a", Json.int 1), ("b", Json.int 2)])` *)
  val apply : patch * Json.value -> Json.value

  (* `applyWithLimits lim (p, doc)` applies `p` enforcing `maxPatchCopyNodes`. *)
  val applyWithLimits : JsonConfig.limits -> patch * Json.value -> Json.value

  (* `diff (beforeDoc, afterDoc)` computes a minimal RFC 6902 patch such that
     `Json.equal (apply (diff (a, b), a), b)` holds for all `a`, `b`. *)
  val diff : Json.value * Json.value -> patch

  (* ---- RFC 7396 JSON Merge Patch ---- *)

  (* `applyMergePatch (mergePatch, target)` applies RFC 7396 Merge Patch to `target`. *)
  val applyMergePatch : Json.value * Json.value -> Json.value

  (* `diffMergePatch (beforeDoc, afterDoc)` computes an RFC 7396 merge patch
     transforming `beforeDoc` into `afterDoc` (when `afterDoc` contains no nulls
     that must be kept inside objects). *)
  val diffMergePatch : Json.value * Json.value -> Json.value
end
```

### 8. `JSON_PATH` (`lib/json/json_path_sig.sml`)

```sml
(* RFC 9535 JSONPath (February 2024) query compiler and evaluator supporting
   child/index/slice/wildcard/union/recursive-descent selectors, typed filter
   expressions, RFC 9485 I-Regexp `match`/`search` via `lib/regex`, built-in
   functions, and RFC 9535 normalized paths.

   Area: Data formats *)
signature JSON_PATH =
sig
  (* A compiled RFC 9535 JSONPath query. *)
  type query

  (* A matched node paired with its RFC 9535 section 2.7 normalized path. *)
  type node = {normalizedPath : string, value : Json.value}

  (* `parse s` compiles an RFC 9535 JSONPath query string (must begin with `$`).

     Raises: `JsonPos.JsonError` (`Path`) on syntax or filter type errors.

     Example: `JsonPath.query (JsonPath.parse "$.a[1]", Json.Object [("a", Json.Array [Json.int 10, Json.int 20])]) = [Json.int 20]` *)
  val parse : string -> query

  (* `toString q` returns the canonical source form of `q`. *)
  val toString : query -> string

  (* `query (q, doc)` evaluates `q` against `doc` and returns matched values. *)
  val query : query * Json.value -> Json.value list

  (* `queryNodes (q, doc)` evaluates `q` against `doc` and returns matched nodes
     with their RFC 9535 normalized paths (`$['a'][1]`). *)
  val queryNodes : query * Json.value -> node list

  (* `queryFirst (q, doc)` returns the first matched value, or `NONE`. *)
  val queryFirst : query * Json.value -> Json.value option

  (* `exists (q, doc)` is `true` iff `q` matches at least one node in `doc`. *)
  val exists : query * Json.value -> bool
end
```

### 9. `JSON_DOC` (`lib/json/json_doc_sig.sml`)

```sml
(* Lossless span-preserving Concrete Syntax Tree (CST) for minimal-diff updates
   of RFC 8259 JSON, JSONC (`tsconfig.json`, `settings.json`), and JSON5 files.

   Untouched values, whitespace, indentation, key order, numeric spellings,
   unicode escapes, trailing commas, CRLF/LF endings, and `//`/`/* */` comments
   re-emit verbatim (`JsonDoc.toString (JsonDoc.parse s) = s`).

   Area: Data formats *)
signature JSON_DOC =
sig
  (* An immutable lossless CST for a JSON / JSONC / JSON5 document. *)
  type doc

  (* Diff summary reporting how much of the original source stayed verbatim. *)
  type diff_stats = {
    totalBytes : int,
    preservedBytes : int,
    rewrittenNodes : int,
    insertedNodes : int,
    deletedNodes : int
  }

  (* ---- Parsing & construction ---- *)

  (* `parse s` parses a lossless CST from `s` under `JsonConfig.rfc8259`.

     Satisfies the exact round-trip identity `toString (parse s) = s` on zero edits.

     Example: `let val s = "{\n  \"a\": 1.00,\n  \"b\": [1, 2]\n}\n" in JsonDoc.toString (JsonDoc.parse s) = s end` *)
  val parse : string -> doc

  (* `parseWith cfg s` parses a lossless CST under `cfg` (`rfc8259`, `jsonc`, or `json5`). *)
  val parseWith : JsonConfig.config -> string -> doc

  (* `parseBytes cfg bytes` parses a lossless CST from UTF-8 `bytes`. *)
  val parseBytes : JsonConfig.config -> Word8Vector.vector -> doc

  (* `parseFile cfg path` reads and parses a lossless CST from `path`. *)
  val parseFile : JsonConfig.config -> string -> doc

  (* `fromValue opts v` constructs a fresh `doc` formatted according to `opts`. *)
  val fromValue : JsonConfig.emit_config -> Json.value -> doc

  (* ---- Projection & querying ---- *)

  (* `toValue d` projects `d` into a `Json.value`. *)
  val toValue : doc -> Json.value

  (* `get (d, p)` resolves RFC 6901 pointer `p` in `d`, returning `SOME v` or `NONE`. *)
  val get : doc * JsonPointer.pointer -> Json.value option

  (* `exists (d, p)` is `true` iff pointer `p` exists in `d`. *)
  val exists : doc * JsonPointer.pointer -> bool

  (* `keys (d, p)` returns the object keys at `p` in source order. *)
  val keys : doc * JsonPointer.pointer -> string list

  (* ---- Surgical minimal-diff updates & lossless RFC 6902/7396 patching ---- *)

  (* `set (d, p, v)` updates or inserts `v` at pointer `p`, preserving untouched
     siblings, indentation, inline comments, and trailing comma conventions. *)
  val set : doc * JsonPointer.pointer * Json.value -> doc

  (* `modify (d, p, f)` replaces the existing value `v` at `p` with `f v`. *)
  val modify : doc * JsonPointer.pointer * (Json.value -> Json.value) -> doc

  (* `delete (d, p)` removes the member or array element at `p` with clean comma fixup. *)
  val delete : doc * JsonPointer.pointer -> doc

  (* `insertBefore (d, objPtr, existingKey, newKey, v)` inserts `(newKey, v)`
     directly before `existingKey` inside the object at `objPtr`. *)
  val insertBefore : doc * JsonPointer.pointer * string * string * Json.value -> doc

  (* `insertAfter (d, objPtr, existingKey, newKey, v)` inserts `(newKey, v)`
     directly after `existingKey` inside the object at `objPtr`. *)
  val insertAfter : doc * JsonPointer.pointer * string * string * Json.value -> doc

  (* `renameKey (d, objPtr, oldKey, newKey)` renames `oldKey` to `newKey` in place
     without disturbing its value, indentation, or comments. *)
  val renameKey : doc * JsonPointer.pointer * string * string -> doc

  (* `mergeObject (d, objPtr, entries)` updates existing keys in place and
     appends new keys at the end of the object at `objPtr`. *)
  val mergeObject : doc * JsonPointer.pointer * (string * Json.value) list -> doc

  (* `appendArray (d, arrPtr, v)` appends `v` to the array at `arrPtr`. *)
  val appendArray : doc * JsonPointer.pointer * Json.value -> doc

  (* `prependArray (d, arrPtr, v)` prepends `v` to the array at `arrPtr`. *)
  val prependArray : doc * JsonPointer.pointer * Json.value -> doc

  (* `insertArrayAt (d, arrPtr, idx, v)` inserts `v` at index `idx` of `arrPtr`. *)
  val insertArrayAt : doc * JsonPointer.pointer * int * Json.value -> doc

  (* `applyPatch (d, patch)` atomically applies an RFC 6902 JSON Patch directly
     to `d`, preserving formatting and comments of every untouched node. *)
  val applyPatch : doc * JsonPatch.patch -> doc

  (* `applyMergePatch (d, mergePatch)` applies an RFC 7396 Merge Patch directly
     to `d` while preserving untouched members and comments verbatim. *)
  val applyMergePatch : doc * Json.value -> doc

  (* ---- JSONC / JSON5 comment helpers ---- *)

  (* `headerComment (d, p)` returns the comment block immediately preceding `p`. *)
  val headerComment : doc * JsonPointer.pointer -> string option

  (* `setHeaderComment (d, p, c)` sets or removes a `//` header comment above `p`
     (requires JSONC or JSON5 config). *)
  val setHeaderComment : doc * JsonPointer.pointer * string option -> doc

  (* `inlineComment (d, p)` returns the trailing `//` comment on the line of `p`. *)
  val inlineComment : doc * JsonPointer.pointer -> string option

  (* `setInlineComment (d, p, c)` sets or removes a trailing `//` comment at `p`
     (requires JSONC or JSON5 config). *)
  val setInlineComment : doc * JsonPointer.pointer * string option -> doc

  (* ---- Rendering & atomic file persistence ---- *)

  (* `toString d` renders `d` as UTF-8 text, copying untouched spans verbatim. *)
  val toString : doc -> string

  (* `toBytes d` renders `d` as UTF-8 bytes (preserving leading BOM if present). *)
  val toBytes : doc -> Word8Vector.vector

  (* `diffStats d` reports preserved-vs-rewritten byte and node counts for `d`. *)
  val diffStats : doc -> diff_stats

  (* `writeFile path d` atomically writes `d` to `path` via sibling temp file,
     `Posix.IO.fsync`, and `OS.FileSys.rename`. *)
  val writeFile : string -> doc -> unit

  (* `updateFile cfg path f` parses `path` under `cfg`, applies pure edit `f`,
     and atomically writes back only if modified. *)
  val updateFile : JsonConfig.config -> string -> (doc -> doc) -> diff_stats
end
```

### 10. `JSON_CURSOR` (`lib/json/json_cursor_sig.sml`)

```sml
(* Pure functional Huet zipper over `JsonDoc.doc`.

   Provides O(1) parent, child, and sibling navigation together with local
   lossless CST edits without mutable pointers, mirroring `XmlCursor`,
   `YamlCursor`, `TomlCursor`, and `MdCursor`.

   Area: Data formats *)
signature JSON_CURSOR =
sig
  (* A pure cursor focused on a value inside a `JsonDoc.doc`. *)
  type cursor

  (* `fromDoc d` focuses on the root value of `d`. *)
  val fromDoc : JsonDoc.doc -> cursor

  (* ---- Focus inspection ---- *)

  (* `currentValue c` returns the `Json.value` focused by `c`. *)
  val currentValue : cursor -> Json.value

  (* `currentKey c` returns `SOME k` when focused on an object member's value. *)
  val currentKey : cursor -> string option

  (* `currentIndex c` returns `SOME i` when focused on element `i` of an array. *)
  val currentIndex : cursor -> int option

  (* `pointer c` returns the RFC 6901 `JsonPointer.pointer` from root to `c`. *)
  val pointer : cursor -> JsonPointer.pointer

  (* ---- O(1) navigation ---- *)

  (* `parent c` moves up to the enclosing object or array, or `NONE` at root. *)
  val parent : cursor -> cursor option

  (* `root c` moves back to the document root. *)
  val root : cursor -> cursor

  (* `downKey (c, k)` moves from an object to the value bound to key `k`. *)
  val downKey : cursor * string -> cursor option

  (* `downIndex (c, i)` moves from an array to element `i` (0-based). *)
  val downIndex : cursor * int -> cursor option

  (* `firstChild c` moves to the first array element or object member value. *)
  val firstChild : cursor -> cursor option

  (* `lastChild c` moves to the last array element or object member value. *)
  val lastChild : cursor -> cursor option

  (* `nextSibling c` moves to the immediately following sibling item or member. *)
  val nextSibling : cursor -> cursor option

  (* `prevSibling c` moves to the immediately preceding sibling item or member. *)
  val prevSibling : cursor -> cursor option

  (* `children c` lists cursors for every direct child of `c` in document order. *)
  val children : cursor -> cursor list

  (* ---- Local lossless CST edits & zip-back ---- *)

  (* `replaceValue v c` replaces the focused value with `v`, preserving
     surrounding formatting and inline comments. *)
  val replaceValue : Json.value -> cursor -> cursor

  (* `modifyValue f c` applies `f` to the focused `Json.value`. *)
  val modifyValue : (Json.value -> Json.value) -> cursor -> cursor

  (* `delete c` removes the focused member or element and returns a cursor
     focused on its parent (or `NONE` if deleting the document root). *)
  val delete : cursor -> cursor option

  (* `insertAfterArray v c` inserts `v` immediately after the focused array element. *)
  val insertAfterArray : Json.value -> cursor -> cursor

  (* `insertAfterKey (k, v) c` inserts `(k, v)` immediately after the focused
     object member. *)
  val insertAfterKey : string * Json.value -> cursor -> cursor

  (* `setHeaderComment opt c` sets or clears the header comment of the focused node. *)
  val setHeaderComment : string option -> cursor -> cursor

  (* `setInlineComment opt c` sets or clears the inline comment of the focused node. *)
  val setInlineComment : string option -> cursor -> cursor

  (* `toDoc c` zips `c` back to the root and returns the updated lossless `JsonDoc.doc`. *)
  val toDoc : cursor -> JsonDoc.doc
end
```

---

## Testing, Conformance, Differential Oracles & Security Hardening

Verification is structured in five layers integrated directly into Rune's test
runner (`bin/rune-test`, `make test-lib-hosts`, `bin/rune-external jsonconf`,
and `make check-docs`):

### 1. Embedded Offline Suites (`tests/lib/json/` + `tests/lib/regex/`)

- `tests/lib/json/suite.sml` *(existing, preserved)*: all 320 `nst/JSONTestSuite`
  cases on `Json.decode`, extended to also assert `Json.parse` parity!
- `tests/lib/json/roundtrip.sml` *(existing, preserved)*: 3,000 random
  round-trips, UTF-8/Latin-1 escaping, and edge-of-`int` / `IntInf` tests.
- `tests/lib/json/dialects.sml`: JSONC (`//`, `/* */`, trailing commas), JSON5
  (single quotes, unquoted ES5 keys, hex ints, `Infinity`/`NaN`, `.5`, `5.`,
  `+1`, multiline `\` strings, `\xHH`), NDJSON / JSON Lines, RFC 7464 JSON Text
  Sequences (`0x1E`), duplicate-key policies, BOM handling, and caret
  diagnostics (`formatErrorWithSource`).
- `tests/lib/json/rfc_suite.sml`:
  - **RFC 6901 JSON Pointer:** all spec examples (`""`, `"/foo"`, `"/foo/0"`,
    `"/"`, `"/a~1b"`, `"/c%d"`, `"/e^f"`, `"/g|h"`, `"/i\\j"`, `"/k\"l"`,
    `"/ "`, `"/m~0n"`), URI fragments, strict leading-zero rejection (`/01`).
  - **RFC 6902 JSON Patch & RFC 7396 Merge Patch:** all Appendix A examples,
    atomic rollback on failed `test`, self-ancestor `move` rejection, `diff`
    minimality & round-trips, and all RFC 7396 Appendix A examples.
  - **RFC 8785 JCS:** official RFC 8785 section 3.2.2.3 ES6 number vectors and
    section 3.2.3 UTF-16 key-ordering vectors (`U+1F600` before `U+FB33`!).
  - **RFC 9535 JSONPath:** selectors, negative slices/steps, recursive descent,
    filter ValueType/LogicalType/NodesType edge cases, built-in functions
    (`length`, `count`, `match`, `search`, `value`), and normalized paths.
- `tests/lib/json/update.sml`: golden minimal-diff tests over realistic configs
  (`package.json`, commented VS Code `tsconfig.json` with `//` + `/* */` +
  trailing commas, `settings.json`, CRLF file, compact single-line subarrays),
  verifying zero-edit identity, 1-line surgical diffs, lossless `JsonDoc.applyPatch`
  (RFC 6902) & `applyMergePatch` (RFC 7396), `renameKey`, `insertBefore`/
  `insertAfter`, JSONC comment setters, `diffStats`, `JsonCursor` zipper edits,
  and atomic `updateFile`.
- `tests/lib/json/combinators.sml`: `JsonBuild` eager validation,
  `Json.toDoc` / `pretty` semantic `role` annotations, `JsonStream`
  pull/push/writer parity across single-value/NDJSON/RFC 7464, and `JsonCursor`.
- `tests/lib/regex/suite.sml`: RFC 9485 `Regex.IRegexp` & `Regex.IRegexpSearch`
  positive and rejection tests (`.` vs `\r`/`\n`, `\p{Lu}`, rejecting `\d`,
  `\p{IsBasicLatin}`, `[a-z-[b]]`, `^`/`$` as literals, linear-time ReDoS check).

### 2. Property-Based Laws (`tests/lib/json/props.sml` over `lib/test/property`)

1. **Semantic Round-Trip & JCS Idempotence Law:** For randomly generated
   `Json.value` trees, `Json.equal (Json.parse (Json.encodeWith opts v), v)`
   AND `Json.encodeCanonical (Json.parse (Json.encodeCanonical v)) = Json.encodeCanonical v`.
2. **RFC 6902 Diff/Apply Round-Trip Law:** For any pair `(a, b)`,
   `Json.equal (JsonPatch.apply (JsonPatch.diff (a, b), a), b)` holds!
3. **1-Byte Chunk Push-Decoder Invariance Law:** Feeding any valid JSON/JSONC/
   NDJSON byte stream 1 byte at a time through `JsonStream.feed` produces the
   exact same `(event * span)` sequence as `JsonStream.fromBytes`.
4. **Lossless Zero-Edit Identity Law:** For every valid generated JSON/JSONC
   document `s`, `JsonDoc.toString (JsonDoc.parseWith cfg s) = s` byte-for-byte.
5. **Minimal-Diff Preservation & Cursor-Doc Equivalence Law:** Updating one
   leaf via `JsonDoc.set` or `JsonCursor.replaceValue` produces identical bytes,
   keeps untouched siblings & comments verbatim in `diffStats`, and re-parses
   to the exact updated value!
6. **RFC 8785 UTF-16 Ordering Law:** Every object encoded by `Json.encodeCanonical`
   has keys in strictly ascending UTF-16 code-unit order.

### 3. Official Suites & Live Multi-Engine Runner (`bin/rune-external jsonconf`)

Implemented in pure SML in `tests/runner/jsonconf.sml` and registered in
`tests/runner/external-main.sml`:

1. **`nst/JSONTestSuite` (`tests/lib/json/parsing/`, 320 files):** checks
   `Json.decode`, `Json.parse`, `JsonDoc` zero-edit identity, and 1-byte
   `JsonStream.feed` invariance on every `y_*.json` and strict rejection on
   every `n_*.json`.
2. **Official RFC 9535 `jsonpath-compliance-test-suite` (`--cts DIR`):**
   runs every valid and invalid query in `cts.json` checking both matched
   values AND normalized paths!
3. **Official RFC 6902 `json-patch-tests` (`--patch-suite DIR`):** runs every
   test in `spec_tests.json` and `tests.json` against both `JsonPatch.apply`
   AND lossless `JsonDoc.applyPatch`!
4. **Live Pre-Installed Multi-Engine Differential Oracles:**
   - **`jq 1.7`:** strict RFC 8259 parsing, NDJSON streaming, canonical key
     sorting (`jq -S -c`).
   - **Python 3.12.3 `json` & `jsonpatch 1.32`:** bidirectional RFC 8259
     round-trips + live RFC 6902 `apply_patch` & `make_patch` differential
     checks!
   - **Node.js v18.19.1 (`JSON.stringify`):** live differential verification of
     **RFC 8785 JCS ES6 number serialization** and **UTF-16 key ordering**!
   - **Ruby 3.2.3 `JSON` & Go 1.22.2 `encoding/json`:** cross-runtime Unicode &
     surrogate-pair agreement!
5. **Offline `--no-oracle` Mode:** runs `JSONTestSuite` (320) + bundled RFC
   6901/6902/7396/8785/9535/JSONC/JSON5 goldens with zero external processes.

### 4. Adversarial Security & Bounded-Memory Proofs (`M11`)

Wired into `tests/runner/tools.sml` under `--heap-size 16777216 --heap-limit 16777216`:

- **`json/@bomb-bound` (`tests/runner/json-bomb-bound.sml`):** Proves seven
  adversarial bomb classes are cleanly rejected inside 16 MiB heap:
  1. Deep array nesting (`[[[[...` 50,000 levels),
  2. Deep object nesting (`{"a":{"a":...` 5,000 levels),
  3. Giant string / number literal DoS (exceeding `maxStringBytes`/`maxNumberBytes`),
  4. Object-member & array-item floods (`maxObjectMembers`/`maxArrayItems`),
  5. **RFC 6902 exponential `copy` bomb** (25 chained `copy` ops amplifying 100
     bytes to > $3 \times 10^7$ nodes -- rejected cleanly by `maxPatchCopyNodes`!),
  6. Unclosed block comment / malformed UTF-8 / lone surrogate fuzz inputs,
  7. Deep JSONPath recursive-descent & ReDoS `match`/`search` (`(a+)+b` via
     `lib/regex` linear-time NFA) bounds.
- **`json/@stream-bound` (`tests/runner/json-stream-bound.sml`):** Streams
  >= 256 MiB of NDJSON (> 2,000,000 JSON records) through
  `JsonStream.fromChunksMode JsonStream.Ndjson` + `JsonStream.fold` inside a
  hard 16 MiB VM heap, proving $O(\text{depth})$ constant live memory.

### 5. Benchmarks, 6-Host Portability & Standalone `Ordinary` Examples (`M12`)

- **Benchmarks (`tests/lib/json/bench.sml`, `-O2 --count`):**
  Measures instructions, allocated bytes, and objects across: (a) `JsonStream`
  NDJSON fold over 10,000 records, (b) `Json.parse` + `Json.encodeCanonical`
  (RFC 8785 JCS) on a 500-entry object graph, (c) `JsonPatch.diff` + `apply`
  and `JsonPath.query`, and (d) `JsonDoc` 1-key surgical edit on a 1,000-entry
  commented JSONC config vs. full re-encode.
- **Three standalone 6-host portable (`gate = Ordinary`) examples under
  `examples/json/`** (registered in `tests/runner/exampleprojects.sml`):
  1. **`examples/json/query_and_canonicalize.{build,sml}`:** Queries a catalog
     with RFC 9535 `JsonPath`, computes RFC 6902 `JsonPatch.diff`, emits
     RFC 8785 JCS canonical JSON, and renders syntax-annotated `Pretty` JSON.
  2. **`examples/json/tsconfig_updater.{build,sml}`:** Losslessly updates a
     commented JSONC `tsconfig.json` via `JsonDoc`, `JsonPointer`,
     `JsonDoc.applyPatch`, and `JsonCursor` -- preserving `//` and `/* */`
     comments, trailing commas, and untouched formatting verbatim -- and prints
     `JsonDoc.diffStats`.
  3. **`examples/json/ndjson_filter.{build,sml}`:** Constant-memory streaming
     filter over an NDJSON log stream using `JsonStream.fromStringMode
     JsonStream.Ndjson` and `JsonStream.writerToSink`.

---

## Milestones & Completion Gates (`M1`-`M13`)

### M1: Decouple `lib/compiler` from `lib/json`, Add RFC 9485 `IRegexp` to `lib/regex`, and Land `JsonPos` / `JsonConfig` / `json_util.sml`

- **Scope:**
  1. Add internal ~30-line `lib/compiler/util/jsonemit.sml` (added to
     `lib/compiler/mid.build`), update `lib/compiler/util/diagnostic.sml`
     (typed `itemRecord`, emit `--diagnostics-json` via `JsonEmit`), update
     `lib/compiler/util/color.sml` (`editorTheme ()` via `JsonEmit`), and
     update `src/repl/engine.sml` to map `Diagnostic.itemRecord` -> `Json.value`.
  2. Remove `json` from `lib/compiler/library.build`, `rune.build`,
     `rhc.build`, `rprolog.build`, and `rscheme.build`; run `make plans` and
     verify `bin/rune`, `bin/rune-mlton`, `bin/rune-repl`, `test-diagnostics`,
     and `palette.json` are byte-identical.
  3. Add `Regex.IRegexp` and `Regex.IRegexpSearch` (RFC 9485) to
     `lib/regex/{regex_sig,regex_ast,regex_vm,regex}.sml` with unit tests in
     `tests/lib/regex/suite.sml`.
  4. Implement `json_pos{_sig,}.sml`, `json_config{_sig,}.sml`, and
     `json_util.sml` (exact decimal normalization & comparison, RFC 8785 UTF-16
     code-unit comparator, ES6 binary64 shortest-decimal formatter, and atomic
     temp+`fsync`+`rename` file writer, using `CharBuf`/`ListSort` from
     `lib/collections`). Update `lib/json/library.build` to
     `requires collections unicode pretty regex end`.
- **Gate:** `rune.plan` has zero `lib/json` lines; `bin/rune-mlton --basis-check
  --library json` and `--library regex` pass; `test-diagnostics` and
  `tests/lib/regex/suite.sml` pass with zero warnings.

### M2: Rolling-Window RFC 8259 / JSONC / JSON5 Lexer & `JsonStream`

- **Scope:** Implement `json_lexer.sml` (rolling-window byte buffer dropping
  consumed prefix every 64 KiB, strict RFC 8259 + opt-in JSONC `//`/`/* */` &
  trailing commas + opt-in JSON5 single quotes/unquoted keys/hex/`NaN`/`Inf`/
  line-continuations, strict UTF-8 & surrogate-pair validation, `NeedMore`
  checkpointing) and `json_stream{_sig,}.sml` (pull reader, NDJSON & RFC 7464
  `0x1E` streaming modes, pure incremental `pushDecoder`/`feed`/`finishPush`,
  and symmetric streaming writer).
- **Pitfalls:** Chunk boundaries splitting UTF-8 sequences, `\uD83D\uDE00`
  12-byte surrogate pairs, `/* ... */` block comments, numbers without trailing
  delimiters, or RFC 7464 `0x1E` RS bytes across 1-byte `feed` chunks.
- **Gate:** 320/320 `JSONTestSuite` cases pass `JsonStream` including 1-byte
  push invariance on every `y_*.json` file!

### M3: Unified `Json` (RFC 8785 JCS, `Pretty.doc`, Exact Equality) & `JsonBuild`

- **Scope:** Upgrade `lib/json/json_sig.sml` and `lib/json/json.sml` into the
  single unified `Json` facade (100% backward compatible with existing `decode`,
  `encode`, `encodeIndented`, `int`, `intInf`, `toInt`, `toIntInf`, `member`,
  `Syntax`, `maxDepth` + `parse*`, `parseLines`, `parseSeq`, `encodeWith`,
  `encodeCanonical`, `encodeLines`, `encodeSeq`, atomic `writeFile`,
  `toDoc`/`pretty`/`prettyWith` over `lib/pretty`, exact `equalNumber`/
  `compareNumber`/`equal`/`compare`, and typed accessors) and implement
  `json_build{_sig,}.sml`. Update `Makefile` (`REPL_SRCS` adding `$(REPL_JSON)`,
  `BUILDER_LIB_SRCS`) and `tools/builder/native.mlb`.
- **Pitfalls:** RFC 8785 ES6 number formatting around `1e-6` vs `1e-7`, `1e20`
  vs `1e21`, `-0.0` -> `"0"`, shortest decimal representation for IEEE-754
  doubles, UTF-16 surrogate ordering `U+1F600 < U+FB33`, and ensuring `Json`
  core uses only `CharBuf`/`DynArray`/`ListSort` (never `OrdMap`/`IntTable`)
  for clean `REPL_SRCS` compilation.
- **Gate:** Existing `suite.sml` (320 tests) + `roundtrip.sml`, `dialects.sml`,
  JCS differential checks against Node.js v18 `JSON.stringify`,
  `combinators.sml`, `bin/rune-repl`, and `bin/rune-build` all pass.

### M4: `JsonPointer` (RFC 6901)

- **Scope:** Implement `json_pointer{_sig,}.sml`: `parse`, `parseUriFragment`,
  `toString`, `toUriFragment`, strict no-leading-zero array index check,
  `isProperPrefix`, `get`, `exists`, `set`, `remove`.
- **Gate:** All RFC 6901 section 5 & section 6 examples pass.

### M5: `JsonPatch` (RFC 6902 + Diff & RFC 7396 Merge Patch)

- **Scope:** Implement `json_patch{_sig,}.sml`: `fromJson`, `toJson`, atomic
  `apply` & `applyWithLimits` (enforcing `maxPatchCopyNodes` against
  exponential copy bombs, rejecting self-ancestor `move`, using exact decimal
  `Json.equal` for `test`), minimal structural `diff`, and RFC 7396
  `applyMergePatch` / `diffMergePatch`.
- **Gate:** All RFC 6902 & RFC 7396 spec examples and differential checks
  against pre-installed Python `jsonpatch 1.32` pass 100%.

### M6: `JsonPath` (RFC 9535 via `lib/regex` `IRegexp`)

- **Scope:** Implement `json_path{_sig,}.sml`: complete RFC 9535 grammar
  (`$`, `@`, dot/bracket child, negative index, array slices `[start:end:step]`,
  wildcards, unions, recursive descent `..`, boolean/comparison filter
  expressions with exact ValueType/LogicalType/NodesType type checking,
  RFC 9535 functions `length`/`count`/`value` plus `match` via `Regex.IRegexp`
  and `search` via `Regex.IRegexpSearch`, and section 2.7 normalized path
  generation).
- **Pitfalls:** Exact RFC 9535 single-quote escaping in normalized paths,
  exact slice clamping with negative steps, and `NodesType` truthiness (`@.a`
  true even when value is `false` or `null`!).
- **Gate:** 100% pass on official `jsonpath-compliance-test-suite` (`cts.json`)!

### M7: `JsonDoc` Lossless JSON / JSONC / JSON5 CST & Surgical Updates

- **Scope:** Implement `json_cst.sml` and `json_doc{_sig,}.sml`: span-backed
  CST capturing untouched slices, formatting, indentation, trailing commas,
  original number spellings & escapes, and JSONC/JSON5 comments; zero-edit
  identity `toString (parse s) = s`; surgical updates (`set`, `modify`,
  `delete`, `insertBefore`/`After`, `renameKey`, `mergeObject`, `appendArray`/
  `prependArray`/`insertArrayAt`), lossless `applyPatch` & `applyMergePatch`,
  header/inline comment setters, `diffStats`, and atomic `writeFile`/`updateFile`.
- **Gate:** `JsonDoc.toString (JsonDoc.parse s) = s` passes on all `y_*.json`
  files in `tests/lib/json/parsing/` plus commented JSONC/JSON5 golden tests;
  `tests/lib/json/update.sml` passes.

### M8: `JsonCursor` Pure Huet Zipper

- **Scope:** Implement `json_cursor{_sig,}.sml` with $O(1)$ parent/child/sibling
  navigation, `pointer`, local lossless edits, comment edits, and `toDoc`.
- **Gate:** Cursor navigation and Cursor-Doc byte equivalence tests pass.

### M9: Full Offline Suites & `lib/test/property` QuickCheck Laws

- **Scope:** Complete `tests/lib/json/{dialects,rfc_suite,update,combinators,props}.sml`
  while keeping `suite.sml` (320 tests) and `roundtrip.sml` green.
- **Gate:** All `tests/lib/json/*.sml` suites green with zero warnings under
  `RUNE_LINT=2`.

### M10: External Conformance & Multi-Engine Runner (`bin/rune-external jsonconf`)

- **Scope:** Implement `tests/runner/jsonconf.sml` and wire `jsonconf` into
  `tests/runner/external-main.sml` and `Makefile`. Run:
  - `nst/JSONTestSuite` (320 files),
  - official RFC 9535 `jsonpath-compliance-test-suite` (`--cts DIR`),
  - official RFC 6902 `json-patch-tests` (`--patch-suite DIR`),
  - live pre-installed **`jq 1.7`**, **Python 3.12 `json` & `jsonpatch 1.32`**,
    **Node.js v18** (RFC 8785 JCS), **Ruby 3.2**, **Go 1.22**,
  - offline `--no-oracle` mode.
- **Gate:** 100% pass across `JSONTestSuite`, RFC 6902, RFC 8785 JCS, live
  `jq` / `jsonpatch` / Node.js / Ruby / Go differential checks, and RFC 9535
  CTS!

### M11: 16 MiB Fixed-Heap Bomb Proof & 256 MiB Streaming Proof

- **Scope:** Implement `tests/runner/json-bomb-bound.sml` (`json/@bomb-bound`)
  and `tests/runner/json-stream-bound.sml` (`json/@stream-bound`), wire both
  into `tests/runner/tools.sml` under `--heap-size 16777216 --heap-limit 16777216`.
- **Gate:** Both `lib/json/@bomb-bound` and `lib/json/@stream-bound` pass under
  `bin/rune-test` inside 16 MiB heap.

### M12: `-O2 --count` Benchmarks & Three 6-Host Portable (`Ordinary`) Examples

- **Scope:** Implement `tests/lib/json/bench.sml` (`-O2 --count`) and three
  standalone `Ordinary` examples under `examples/json/` (`query_and_canonicalize`,
  `tsconfig_updater`, `ndjson_filter`), registered in
  `tests/runner/exampleprojects.sml`.
- **Gate:** `ExampleProjects.audit ()` passes; all three examples build and run
  cleanly across Rune and host compilers.

### M13: `make plans`, `runedoc` Pages, 6-Host Matrix & Final Sign-Off

- **Scope:**
  - Run `make plans` and commit updated plans (verifying `rune.plan` is
    completely free of `lib/json` and `runeffi.plan` builds cleanly across all
    6 SML hosts!).
  - Complete 100% `runedoc` documentation across all 10 `lib/json/*_sig.sml`
    files, `lib/json/README.md`, and updated `lib/regex/regex_sig.sml`.
  - Wire updated `json` into `Makefile` (`docs_lib` cross-links for `json`
    adding `collections`, `unicode`, `pretty`, `regex`, `EXTERNAL_SRCS` adding
    `jsonconf.sml`), `tests/runner/tools.sml` (`exampleLibraries "json"`,
    `lib-json-bomb-bound`, `lib-json-stream-bound`),
    `tests/runner/libhosts.sml` (add new portable `json.*` suites!),
    `tests/runner/external-main.sml`, and `tests/runner/exampleprojects.sml`.
  - Run `make docs && make check-docs`,
    `bin/rune-test run 'lib/json/*' 'lib/regex/*' 'examples/inventory'`,
    `bin/rune-external jsonconf`, and 6-host verification (`make test-lib-hosts`
    for `json.*` and `regex.*`), recording final results in `## At the close`.
- **Gate:** All gates pass with zero failures across Rune and all 6 SML hosts.

---

## At the close

All fourteen milestones (`M0`-`M13`) landed on 2026-12-12 on top of `3a1bd653e3`:

- **Compiler decoupling (`M1`):** `lib/compiler/util/jsonemit.sml` replaced
  the two ~20-line JSON emitters in `diagnostic.sml` and `color.sml`;
  `Diagnostic.itemRecord` cleanly decoupled `src/repl/engine.sml`; `rune.plan`,
  `rhc.plan`, `rprolog.plan`, and `rscheme.plan` have **0** `lib/json` lines;
  `bin/runedoc --palette docs/lib/palette --check` and `diagnostics/*` +
  `lib/compiler/*` (22/22) pass byte-for-byte.
- **RFC 9485 I-Regexp in `lib/regex` (`M1`, `M6`):** Added `Regex.IRegexp`
  (anchored) and `Regex.IRegexpSearch` (unanchored) directly onto `lib/regex`'s
  linear-time Thompson/Pike NFA (`lib/regex/*` 9/9 PASS; zero duplicated regex
  engine in `lib/json`).
- **Ten unified 6-host portable sealed `lib/json` modules (`M1`-`M8`):**
  `JsonPos`, `JsonConfig`, `JsonStream`, unified `Json` (100% backward
  compatible + `parse*`, `encodeWith`, `encodeCanonical` RFC 8785 JCS via pure
  `IntInf` `decimalToBinary64` + Burger-Dybvig Dragon4, `toDoc`/`pretty` over
  `lib/pretty`, exact decimal `equal`/`compare`, typed accessors), `JsonBuild`,
  `JsonPointer` (RFC 6901), `JsonPatch` (RFC 6902 + diff + copy-bomb bounds +
  RFC 7396 Merge Patch), `JsonPath` (RFC 9535), `JsonDoc` (lossless CST +
  lossless RFC 6902/7396 patching + JSONC comments + `diffStats` + atomic I/O),
  and `JsonCursor` (pure Huet zipper).
- **External Conformance & Multi-Engine Verification (`M10`):**
  `bin/rune-external jsonconf` passed **1,304 / 1,304 (100.0%)** and
  `--no-oracle` passed **1,297 / 1,297 (100.0%)**:
  - `nst/JSONTestSuite`: **318 / 318**
  - Official RFC 9535 `jsonpath-compliance-test-suite` (`cts.json`): **753 / 753**
  - Official RFC 6902 `json-patch-tests` (`spec_tests.json` + `tests.json`, both `JsonPatch.apply` & lossless `JsonDoc.applyPatch`): **108 / 108**
  - Official RFC 8785 JCS `testdata` (`arrays`, `french`, `structures`, `unicode`, `values`, `weird`): **6 / 6** byte-for-byte exact
  - Official JSON5 1.0.0 `json5-tests`: **112 / 112**
  - Live pre-installed host oracles (`jq 1.7`, Python 3.12 `json` & `jsonpatch 1.32`, Node.js v18 ES6 numbers/UTF-16, Ruby 3.2 `JSON`, Go 1.22 `encoding/json`): **7 / 7**
- **Bounded-Memory Security & Streaming Proofs (`M11`):**
  - `lib/json/@bomb-bound`: all 14 adversarial bomb classes (incl. 50,000-level
    nesting, RFC 6902 exponential copy bomb on both `JsonPatch.apply` and
    `JsonDoc.applyPatch`, and ReDoS JSONPath `match`) cleanly rejected inside a
    hard 16 MiB VM heap.
  - `lib/json/@stream-bound`: streamed **268,443,840 bytes (> 256 MiB)**,
    3,121,440 NDJSON records, 15,607,200 keys cleanly inside a hard 16 MiB VM
    heap (`--heap-size 16777216 --heap-limit 16777216`).
- **Benchmarks & 3 Standalone `Ordinary` Examples (`M12`):**
  - `tests/lib/json/bench.sml` (`-O2 --count`): 57,818,124 instructions,
    94,002,976 bytes, 2,355,981 objects across all 4 workloads (>99% byte
    preservation on 1,000-entry commented JSONC surgical edit).
  - `examples/json/{query_and_canonicalize,tsconfig_updater,ndjson_filter}.{build,sml}`
    registered as `Ordinary` (`examples/inventory` PASS).
- **6-Host Matrix, Downstream Libraries & Docs (`M13`):**
  - `bin/rune-test run 'lib/json/*' 'lib/regex/*' 'examples/inventory'`: **21 / 21 PASS**.
  - Downstream smoke check (`lib/jsonrpc/*`, `lib/lsp/*`, `lib/dap/*`,
    `lib/yaml/suite`, `lib/toml/suite`, `lib/markdown/suite`, `repl/basic`): **16 / 16 PASS**.
  - Native host builds: `bin/rune-build.bin` (MLton), `bin/rune-build.polyml.bin`
    (Poly/ML), and `bin/runeffi-mlton` (MLton `build/runeffi.mlb`) all build cleanly.
  - 6-host `lib-hosts` matrix (`json.*`, `jsonrpc.*`, `compiler.*`): 100% PASS on
    `mlton`, `polyml`, `smlnj-legacy`, `smlnj32`, and `smlnj-dev`; on `mlkit`,
    6/8 JSON suites pass with default region inference (including `json.roundtrip`,
    whose stale `HOST-BUG` entry was removed), while `json.update` and `json.props`
    pass 100% with `-no_ri` and are recorded in `tests/lib/deviations.txt` under
    `docs/bugreport/mlkit/region-inference`.
  - Documentation: 51 `runedoc` pages in `docs/lib/json/`, 21 pages in
    `docs/lib/regex/`, updated `docs/lib/README.md`, and `make check-docs`
    (all 60+ libraries + 12 `docs-consistency` tests) PASS.

