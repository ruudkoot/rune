# Roadmap: Internationalized Domain Names for Applications (`lib/idna`) and `lib/uri` Integration

Rune has a strong, pure Standard ML '97 text, encoding, and web foundation:
Unicode 18.0.0 ([lib/unicode](../../../lib/unicode/README.md) -- strict UTF-8,
`Ascii`, `DisplayWidth`, UAX #29 `Grapheme`, UAX #15 `Normalize` NFC/NFD, UAX
#31 `Identifier`, UTS #39 `UnicodeSecurity`, `CodePoint`, `CaseFold`),
character encodings ([lib/encoding](../../../lib/encoding/README.md)), RFC
3986/3987 URIs and IRIs ([lib/uri](../../../lib/uri/README.md)), XML 1.0/1.1
through XProc 3.0 ([lib/xml](../../../lib/xml/README.md) through
[lib/xproc](../../../lib/xproc/README.md)), Markdown
([lib/markdown](../../../lib/markdown/README.md)), ASN.1
([lib/asn1](../../../lib/asn1/README.md)), and SGML
([lib/sgml](../../../lib/sgml/README.md)). However, Rune currently has **no
IDNA or Punycode implementation**:

- `lib/uri` validates RFC 3987 IRIs and provides `Uri.iriToUri`, which
  percent-encodes non-ASCII bytes per RFC 3987 section 3.1, but it cannot
  parse structured authority components (`userinfo`, `host`, `port`) or convert
  internationalized domain names (`ireg-name`) to DNS-resolvable ASCII A-labels
  (`xn--...`) or back to safe display Unicode.
- DNS clients (`NetHostDB` / future `lib/dns`, `lib/http`, `lib/tls`),
  internationalized email (RFC 6531/6532), X.509 certificate `dNSName`
  matching (`lib/asn1`, RFC 5280 / RFC 9525), and security tools have no
  RFC 3492 Punycode codec, no UTS #46 compatibility processor, no RFC 5890-5894
  IDNA2008 validator, no WHATWG URL host processor, and no UTS #39-backed IDN
  homograph display policy.

This roadmap specifies **where IDNA belongs in `lib/`**, how it locks cleanly
to Rune's existing Unicode 18.0.0 pipeline without touching the compiler or
its host plans, and how to build, integrate, and verify it:

- **Architectural Placement (`D1`, `D2`):** A dedicated, zero-bloat,
  **Rune-only** library **`lib/idna`** (`requires unicode end`, `Area: XML and
  Web`, matching `lib/yaml`, `lib/toml`, `lib/markdown`, `lib/asn1`, `lib/ini`,
  and `lib/sgml`) sitting directly between `lib/unicode` and `lib/uri`
  (`lib/unicode -> lib/idna -> lib/uri`), paired with a thin, 100%
  backward-compatible upgrade to **`lib/uri`** (`requires unicode idna end`)
  adding structured authority extraction and IDNA-aware IRI/URI host
  conversions. **Zero changes** to `lib/unicode`, `lib/compiler`, `rune.plan`,
  `runedoc.plan`, `runeffi.plan`, `rhc.plan`, `rprolog.plan`, `rscheme.plan`,
  [libhosts.sml](../../../tests/runner/libhosts.sml), or any of the 13
  downstream XML/Web/Markdown/SGML libraries that require `lib/uri`.
- **Standards Coverage (`M1`-`M6`):**
  1. **RFC 3492 Punycode (`Punycode`):** standalone zero-table-cost Bootstring
     codec with strict 32-bit-safe `Word32` overflow detection (exact RFC 3492
     section 6.4 parity across 32-bit and 64-bit Rune VMs), case-insensitive
     decoding, lowercase encoding, scalar-value validation, and configurable
     DoS output-length caps.
  2. **Unicode 18.0.0 IDNA Data Pipeline (`bin/rune-generate idna`,
     `IdnaTable`):** extends `tools/generate/data/unicode-config.json` (locked
     to the exact same `"VERSION": "18.0.0"` as `lib/unicode`) with SHA-256
     checksums for `idna/IdnaMappingTable.txt`, `idna/Idna2008.txt`,
     `idna/IdnaTestV2.txt`, `ucd/extracted/DerivedBidiClass.txt`, and
     `ucd/extracted/DerivedJoiningType.txt`. Independently derives RFC 5892
     categories from raw UCD 18.0.0 and cross-verifies all 1,114,112 code
     points against `Idna2008.txt`, emitting compact lazily decoded base-32
     delta-run tables (`lib/idna/idna_data.sml`, ~50-65 KB) while reusing
     `Normalize.combiningClass` (Virama = 9) and `CodePoint.category` (Mark)
     from `lib/unicode` with zero table duplication.
  3. **UTS #46 Revision 36 (Unicode 18.0.0) & IDNA2008 (RFC 5890-5894) &
     WHATWG URL Section 3.3 (`Idna`):**
     - Full UTS #46 Conformance Clauses **C2** (Nontransitional, default),
       **C1** (Transitional, deprecated opt-in including `U+1E9E -> "ss"`),
       and **C3** (Preprocessing for IDNA2008), with all 7 normative UTS #46
       flags (`UseSTD3ASCIIRules` Unicode 16.0+ Validity Criteria semantics,
       `CheckHyphens`, `CheckBidi`, `CheckJoiners`, `VerifyDnsLength`,
       `Transitional_Processing`, `IgnoreInvalidPunycode`).
     - Full RFC 5890-5894 IDNA2008 Lookup (`idna2008Lookup`) and Registration
       (`idna2008Register`), including all 6 RFC 5893 Bidi rules (`B1`-`B6`),
       RFC 5892 Appendix A.1-A.2 CONTEXTJ (`C1`, `C2`), RFC 5892 Appendix
       A.3-A.9 CONTEXTO (using raw UAX #24 `Script`, avoiding `Script_Extensions`
       false positives), `UNASSIGNED` rejection, and RFC 5891 section 5.3-5.5
       A-label/U-label round-trip invariance.
     - Exact WHATWG URL Standard section 3.3 `domainToAscii` (`beStrict`
       strict and web-compat lenient ASCII fallback) and `domainToUnicode`.
     - Zero-table-load fast path for plain lowercase ASCII LDH domain names.
     - Rich non-throwing diagnostic results (`{ascii, errors}` /
       `{unicode, errors}`) mapping 1-to-1 to every `IdnaTestV2.txt` status
       code (`P4`, `V1`-`V7`, `U1`, `A3`, `A4_1`, `A4_2`, `B1`-`B6`, `C1`,
       `C2`, `X4_2`), plus strict raising/option convenience functions and
       canonical domain comparison.
  4. **UTS #39 Anti-Spoofing Display Policy (`IdnaSecurity`):** composes
     `Idna` directly with `lib/unicode`'s existing `UnicodeSecurity` (UTS #39,
     Unicode 18.0.0) to provide browser-grade per-label Unicode/Punycode safe
     display (`safeDisplay`), domain security assessment (`assess`: restriction
     levels, mixed scripts, restricted chars, `NV8` symbols, mixed decimal
     numbering systems, Bidi domains), and label-wise confusable detection
     (`domainSkeleton`, `isConfusableDomain`).
  5. **Backward-Compatible `lib/uri` Integration (`M7`):** adds `Uri.host`,
     `Uri.authority_parts`, `Uri.parseAuthority`, `Uri.authority`,
     `Uri.iriToAsciiUri`, `Uri.uriToDisplayIri`, and `Uri.normalizeHost` over
     `lib/idna`, keeping `Uri.iriToUri` 100% unchanged and exporting zero
     `Idna` types from `URI` so every existing consumer of `lib/uri` builds
     without touching its build files.
- **Four-Layer Conformance, Multi-Engine Differential & Security Verification
  Bar (`M8`-`M10`):**
  1. **Official Unicode 18.0.0 Conformance Suites (offline in `tests/lib/idna/`):**
     100% pass rate on all ~6,300 rows of official Unicode 18.0.0
     `IdnaTestV2.txt` (`toUnicode`, `toAsciiN`, `toAsciiT` + status codes),
     exhaustive 1,114,112-code-point check against `Idna2008.txt`, all 19
     RFC 3492 section 7.1 Punycode vectors (`A`-`S`), RFC 5892 CONTEXTJ/O and
     RFC 5893 Bidi vectors, `IdnaSecurity` homograph tests, `lib/test/property`
     QuickCheck laws, and `lib/uri` authority/IDNA tests.
  2. **External Suite & Live Multi-Engine Differential Harness
     (`bin/rune-external idnaconf`):** WPT `url/resources/toascii.json` +
     differential verification against four pre-installed host reference
     implementations (**ICU 74.2 `uidna_openUTS46`**, **GNU `libidn2` 2.3.7**,
     **Python `idna` 3.6**, and **Node.js `url.domainToASCII`/`domainToUnicode`**),
     plus deterministic `--no-oracle` offline mode.
  3. **16 MiB Fixed-Heap Bomb Proof & `-O2 --count` Benchmarks:**
     `idna/@bomb-bound` (CVE-2024-3651 quadratic Punycode bombs, 32-bit delta
     overflows, NFKC/mapping expansion bombs like repeated `U+FDFA`, combining
     mark floods, label floods, fake A-labels, dot injection, Trojan Source
     bidi controls, homograph spoofs) and deterministic `tests/lib/idna/bench.sml`.
  4. **Standalone `RuneOnly` Examples, `runedoc` & Downstream Compatibility:**
     two standalone `RuneOnly` examples under `examples/idna/`, full
     `make docs && make check-docs`, and zero regressions across `lib/uri` and
     all 13 downstream libraries (`xml`..`xproc`, `css`, `svg`, `markdown`,
     `sgml`).

Written on 2026-12-12 against `6319ee5e39`.

What it rests on:

- **Codebase audit:** `lib/unicode/library.build` and all 9 signatures,
  `lib/uri/{library.build,uri_sig.sml,uri.sml}`, `rune.build`, all 6 `.plan`
  files (`rune.plan`, `runedoc.plan`, `runeffi.plan`, `rhc.plan`,
  `rprolog.plan`, `rscheme.plan`), `tools/generate/{main,unicode*}.sml` and
  `tools/generate/data/unicode-config.json` (Unicode 18.0.0), `docs/build.md`,
  `docs/lib/README.md`, `docs/plans/lib/lib-refactor1.md`, `Makefile`,
  `tests/runner/{libhosts,tools,exampleprojects}.sml`.
- **Live upstream verification:** Unicode 18.0.0 UTS #46 Revision 36
  (2026-08-31) and `https://www.unicode.org/Public/18.0.0/{idna,ucd/extracted}/`
  confirming `IdnaMappingTable.txt` (783 KB), `Idna2008.txt` (208 KB),
  `IdnaTestV2.txt` (758 KB, 6,513 lines), `DerivedBidiClass.txt` (172 KB),
  and `DerivedJoiningType.txt` (40 KB).
- **Pre-installed host oracle verification:** Confirmed live availability on
  this machine of `libicuuc.so.74` (`uidna_openUTS46_74`, ICU 74.2),
  `libidn2.so.0` (GNU libidn2 2.3.7), Python 3 `idna` 3.6, and Node.js
  `url.domainToASCII` / `url.domainToUnicode`.

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`idna.md`: placement analysis, `D1`-`D10`, explicit non-goals, SML '97 signatures, verification plan) | `6319ee5e39` | done 2026-12-12 |
| M1 | Generator pipeline (`tools/generate/unicode-idna.sml`, `bin/rune-generate idna`, `unicode-config.json` 18.0.0 lock, independent RFC 5892 derivation cross-check, `lib/idna/idna_data.sml`, `tests/lib/idna/IdnaTestV2.txt`) | M0 | done 2026-12-12 |
| M2 | `Punycode :> PUNYCODE` (RFC 3492 Bootstring, 32-bit-safe `Word32` overflow arithmetic, DoS caps, RFC 3492 section 7.1 `A`-`S` suite) | M0 | done 2026-12-12 |
| M3 | `IdnaTable :> IDNA_TABLE` (Unicode 18.0.0 UTS #46 mapping table, RFC 5892 categories, RFC 5893 Bidi classes, RFC 5892 Joining_Type, CONTEXTO raw scripts, decimal numbering-system zero bases) | M1 | done 2026-12-12 |
| M4 | `Idna :> IDNA` core: UTS #46 Rev 36 (`C1`/`C2`/`C3`, all 7 flags, Unicode 16.0+ STD3 rules, exact `IdnaTestV2.txt` status codes, ASCII fast path) | M2, M3 | done 2026-12-12 |
| M5 | `Idna` IDNA2008 & WHATWG layers: RFC 5890-5894 Lookup/Registration (`B1`-`B6` Bidi, `A.1`-`A.2` CONTEXTJ, `A.3`-`A.9` CONTEXTO, A/U-label round-trip), WHATWG URL section 3.3 `domainToAscii`/`domainToUnicode` | M4 | done 2026-12-12 |
| M6 | `IdnaSecurity :> IDNA_SECURITY` (UTS #39 browser-grade `safeDisplay`, `assess`, mixed-number detection, `domainSkeleton`, `isConfusableDomain`) | M5 | done 2026-12-12 |
| M7 | `lib/uri` integration (`requires unicode idna end`, `Uri.host`, `Uri.authority_parts`, `parseAuthority`, `authority`, `iriToAsciiUri`, `uriToDisplayIri`, `normalizeHost`, zero `URI` leakage of `Idna` types, 100% `iriToUri` compatibility) | M6 | done 2026-12-12 |
| M8 | Embedded offline test suites & QuickCheck laws (`tests/lib/idna/{punycode,tables,uts46,idna2008,security,props}.sml`, full `IdnaTestV2.txt` 100% pass, `tests/lib/uri/{suite,props}.sml` extensions) | M2, M5, M6, M7 | done 2026-12-12 |
| M9 | External differential conformance (`bin/rune-external idnaconf`: WPT `toascii.json`, live ICU 74.2 + GNU libidn2 + Python `idna` + Node.js WHATWG + `--no-oracle`), 16 MiB fixed-heap `idna/@bomb-bound`, and `-O2 --count` benchmarks (`tests/lib/idna/bench.sml`) | M8 | done 2026-12-12 |
| M10 | Wiring, 2 `RuneOnly` examples (`examples/idna/*`), `Makefile`, `AGENTS.md`, `tests/runner/tools.sml`, `tests/runner/exampleprojects.sml`, `make docs && make check-docs`, `lib/idna/*` + `lib/uri/*` suites | M9 | done 2026-12-12 |

Parallelism in the DAG:

```mermaid
flowchart TD
  M0["M0: Roadmap & signatures"]
  M1["M1: bin/rune-generate idna & 18.0.0 data"]
  M2["M2: Punycode (RFC 3492, zero tables)"]
  M3["M3: IdnaTable (18.0.0 lookups)"]
  M4["M4: Idna UTS #46 Rev 36 core"]
  M5["M5: IDNA2008 (RFC 5890-5894) & WHATWG URL"]
  M6["M6: IdnaSecurity (UTS #39 spoofing defense)"]
  M7["M7: lib/uri authority & IDNA host bridge"]
  M8["M8: Offline suites, IdnaTestV2 & QuickCheck"]
  M9["M9: idnaconf oracles, 16 MiB bomb proof & bench"]
  M10["M10: Wiring, RuneOnly examples & runedoc"]

  M0 --> M1
  M0 --> M2
  M1 --> M3
  M2 --> M4
  M3 --> M4
  M4 --> M5
  M5 --> M6
  M6 --> M7
  M2 --> M8
  M5 --> M8
  M6 --> M8
  M7 --> M8
  M8 --> M9
  M9 --> M10
```

---

## Placement Analysis & Architectural Decisions (`D1`-`D10`)

### D1: Library Placement -- Dedicated `lib/idna` + Thin `lib/uri` Integration

Three candidate homes were evaluated against Rune's codebase and build
architecture:

| Candidate | Verdict | Rationale |
|---|---|---|
| Inside `lib/unicode` | **Rejected** | `lib/unicode` has no `exports(...)` header (`form open`) and is required directly by `lib/compiler` (`rune.plan`, `runedoc.plan`, `runeffi.plan`, `rhc.plan`, `rprolog.plan`, `rscheme.plan`, and all 6 native host compiler builds under `build/`). Adding Punycode, DNS length/LDH rules, and ~55 KB of IDNA tables to `lib/unicode` would force all 6 host SML compilers to compile networking/DNS code on every `make host-builds` and `make bootstrap` (reversing the `lib/json` compiler decoupling done in [json.md](json.md) M1), and would conflate general Unicode text primitives (`Utf8`, `Normalize`, `Grapheme`, `Identifier`) with Internet naming protocols (RFC 3492, RFC 5890-5894, DNS STD 3, WHATWG URL). Rune already places Unicode-heavy protocol/format libraries outside `lib/unicode` (`lib/encoding`, `lib/regex`, `lib/uri`). |
| Inside `lib/uri` | **Rejected** | Inverts the dependency hierarchy. Domain names sit *below* URIs/IRIs: DNS resolvers, email (RFC 6531/6532 `local@domain`), X.509/PKIX `dNSName` certificates (`lib/asn1`, RFC 5280 / RFC 9525 -- which does not require `lib/uri`), TLS SNI, standalone RFC 3492 Punycode, and anti-phishing host validators all need IDNA without URI reference resolution or percent-encoding. |
| **Dedicated `lib/idna` (`requires unicode end`) + thin `lib/uri` integration** | **Selected** | Produces a clean, acyclic, minimal-dependency layering: `lib/unicode -> lib/idna -> lib/uri`. Zero changes to `lib/unicode`, `lib/compiler`, any compiler `.plan` file, or any of the 13 libraries that require `lib/uri` (`xml`..`xproc`, `css`, `svg`, `markdown`, `sgml`). Matches Rune's established single-responsibility pattern (`lib/encoding`, `lib/entities`, `lib/uri`, `lib/regex`, `lib/digest`). |

```mermaid
flowchart LR
  uni["lib/unicode (Tier A, 0 deps, compiler-shared, Unicode 18.0.0)"]
  idna["lib/idna (RuneOnly, requires unicode, Unicode 18.0.0)"]
  uri["lib/uri (requires unicode idna, not in libhosts.sml)"]
  web["xml..xproc, css, svg, markdown, sgml (unchanged)"]
  future["future: lib/dns, lib/http, lib/tls, lib/email, asn1 X.509"]

  uni --> idna
  uni --> uri
  idna --> uri
  uri --> web
  idna -.-> future
```

**`Area:` classification:** `lib/idna/README.md` uses `<!-- Area: XML and Web -->`,
placed immediately before `uri` in `Makefile` `DOCS_OVERVIEW` (so `docs/lib/README.md`
lists `idna` directly alongside `uri`).

### D2: `RuneOnly` Policy (Matching `lib/yaml`, `lib/toml`, `lib/markdown`, `lib/asn1`, `lib/ini`, `lib/sgml`)

- **`lib/idna` is explicitly `RuneOnly`** (added to the `RuneOnly` policy list
  in [AGENTS.md](../../../AGENTS.md)): Rune alone builds and tests it
  (`make test-lib`), while `make test-lib-hosts`, the host compiler builds,
  and `make check-cross` leave `lib/idna` and `examples/idna/*` (`gate =
  RuneOnly` in [exampleprojects.sml](../../../tests/runner/exampleprojects.sml))
  out. [libhosts.sml](../../../tests/runner/libhosts.sml) stays completely
  untouched.
- **Why this works cleanly with `lib/uri`:** `lib/uri` is already **not** in
  `tests/runner/libhosts.sml` (unlike `lib/unicode` and `lib/json`). Its two
  `Ordinary` downstream examples (`examples/xml/feed.build`,
  `examples/xproc/publish.build`) are checked by `make check-cross` using all
  seven builds of **the Rune compiler** (`bin/rune-{mlton,smlnj-*,polyml,mlkit,boot}`)
  producing Rune bytecode -- not native host Basis builds -- and under
  `annotate "demand"` they do not even load `lib/idna` unless an IDNA helper
  is referenced.
- Even as a `RuneOnly` library, `lib/idna` stays pure 7-bit ASCII Standard ML
  '97, zero `_prim`, deterministic, and 32-bit-safe (`Word32` RFC 3492
  overflow checks) so it runs identically on Rune's 64-bit, 32-bit x86, and
  big-endian PowerPC VMs (`make test-portability`), with minimal dependencies
  (`requires unicode end` only, no `lib/collections`).

### D3: Shared Unicode 18.0.0 Version Lock & Generator (`bin/rune-generate idna`)

- `lib/idna` locks to the **exact same Unicode version** (`"18.0.0"`) as
  `lib/unicode` via [unicode-config.json](../../../tools/generate/data/unicode-config.json),
  so `Idna.version = IdnaTable.version = Normalize.version = CodePoint.version = UnicodeSecurity.version = "18.0.0"`.
- Add `"IDNA_FILES"` to `unicode-config.json` with pinned SHA-256 checksums for:
  - `idna/IdnaMappingTable.txt`
  - `idna/Idna2008.txt`
  - `idna/IdnaTestV2.txt`
  - `ucd/extracted/DerivedBidiClass.txt`
  - `ucd/extracted/DerivedJoiningType.txt`
- Add `tools/generate/unicode-idna.sml` wired as `bin/rune-generate idna` in
  [tools/generate/main.sml](../../../tools/generate/main.sml), reusing
  `GenerateUnicodeBase` (the same compact base-32 delta-range encoding used in
  `lib/unicode/security_data.sml`).
- **Independent cross-verification at generation time** (matching
  `tools/generate/unicode-normal.sml`):
  1. Independently compute RFC 5892 Section 2-3 categories (`PVALID`,
     `CONTEXTJ`, `CONTEXTO`, `DISALLOWED`, `UNASSIGNED`) from raw UCD 18.0.0
     (`UnicodeData.txt`, `DerivedNormalizationProps.txt`,
     `DerivedCoreProperties.txt`, plus RFC 5892 Section 2.6-2.7 exceptions)
     and assert 100% agreement across all 1,114,112 code points against
     official `Idna2008.txt`!
  2. Verify UTS #46 table invariants (`IdnaMappingTable.txt` covers
     `0x0000..0x10FFFF` with no gaps, `U+1E9E` maps to `U+00DF`, all four
     deviation characters match Table 1, all three non-ASCII label separators
     `U+3002`, `U+FF0E`, `U+FF61` map to `U+002E`).
  3. Extract exact `Nd` (Decimal_Number) zero-digit base code points from
     `UnicodeData.txt` (Numeric_Value = `0`..`9` runs, distinguishing adjacent
     10-digit runs such as Mathematical Bold vs Sans-Serif digits `U+1D7CE..U+1D7FF`)
     for exact UTS #39 section 5.3 mixed-number detection in `IdnaSecurity`.
  4. Write `lib/idna/idna_data.sml` atomically and copy `IdnaTestV2.txt` to
     `tests/lib/idna/IdnaTestV2.txt` (matching `tests/lib/unicode/*.txt`, so
     offline `make test-lib` runs all ~6,300 official test vectors with zero
     network access).

### D4: Zero Table Duplication with `lib/unicode` (and No Premature `Bidi_Class` Move)

- `lib/idna` reuses directly from `lib/unicode`:
  - `Utf8` (`decode`, `encode`, `explode`, `implode`, `isValid`, `isScalar`),
  - `Ascii` (`isAlpha`, `isDigit`, `isAlphaNum`, `toLower`, `toLowerChar`, `eqIgnoreCase`),
  - `Normalize` (`nfc`, `nfcList`, `isNFC`, `isNFCList`, and `combiningClass`
    for Virama `ccc = 9` in RFC 5892 Appendix A.1-A.2!),
  - `CodePoint` (`category`, `major` for `CodePoint.Mark` in Validity
    Criterion 6!),
  - `UnicodeSecurity` (`status`, `scripts`, `resolvedScripts`, `restriction`,
    `skeleton`, `isConfusable`).
- `lib/idna/idna_data.sml` stores only the properties `lib/unicode` does not
  expose:
  - UTS #46 `IdnaMappingTable.txt` status + multi-codepoint mapping table +
    `NV8`/`XV8` bit,
  - RFC 5892 `Idna2008.txt` 5-way category,
  - RFC 5893 12-way `Bidi_Class` (`L, R, AL, EN, ES, CS, ET, ON, BN, NSM, AN,
    Other`),
  - RFC 5892 Appendix A.1 6-way `Joining_Type` (`U, C, T, L, R, D`),
  - RFC 5892 Appendix A.4-A.7 raw UAX #24 `Script` flags (`Greek`, `Hebrew`,
    `Hiragana | Katakana | Han` -- deliberately **not** reusing
    `UnicodeSecurity.scripts`, which uses `Script_Extensions` + augmented sets
    and would misclassify characters such as `U+30FC` whose `Script` is
    `Common`!),
  - Exact `Nd` decimal numbering-system zero-digit bases (~70 10-code-point
    blocks, < 400 bytes) for UTS #39 section 5.3 mixed-number detection.
- Why `Bidi_Class` / `Joining_Type` stay in `lib/idna/idna_data.sml` rather
  than moving into `lib/unicode` now: keeps `lib/unicode` and `rune.plan`
  completely untouched, avoids disturbing `lib/font`'s UCD 15.1.0 tables
  (already deferred to Phase 2 in [lib-refactor1.md](lib-refactor1.md) D10
  item 9), and adds only ~5 KB to `idna_data.sml`. Because `IdnaTable` is
  sealed behind `IDNA_TABLE`, a future `lib/unicode` UAX #9/24 addition can
  replace the internal lookup transparently with zero API breakage.

### D5: Four Sealed Modules Inside `lib/idna` (`annotate "demand"`)

```sml
(* Internationalized Domain Names for Applications (docs/plans/lib/idna.md):
   RFC 3492 Punycode, Unicode 18.0.0 UTS #46 Revision 36, RFC 5890-5894
   IDNA2008, WHATWG URL host processing, and UTS #39 display security over
   lib/unicode. *)
requires unicode end
exports (signature PUNYCODE, structure Punycode,
         signature IDNA_TABLE, structure IdnaTable,
         signature IDNA, structure Idna,
         signature IDNA_SECURITY, structure IdnaSecurity)
annotate "demand" in
  punycode_sig.sml
  punycode.sml
  idna_data.sml
  idna_table_sig.sml
  idna_table.sml
  idna_sig.sml
  idna.sml
  idna_security_sig.sml
  idna_security.sml
end
```

Demand loading guarantees that a caller using only `Punycode` never loads
`idna_data.sml`, and a caller using only `Idna` never loads `IdnaSecurity` or
`UnicodeSecurity`'s confusable tables.

### D6: Strict 32-Bit-Safe Punycode Arithmetic (RFC 3492 Section 6.4)

RFC 3492 mandates overflow detection in Bootstring accumulation (`delta +
(m - n) * (h + 1)` and `i + digit * w`), and Rune supports 32-bit x86 as well
as 64-bit VMs (`make test-portability`):

- `Punycode` performs all Bootstring accumulator arithmetic (`delta`, `i`, `w`,
  `n`) using `Word32.word` with explicit pre-operation overflow checks capped
  at `maxPunycodeInt = 0wx7FFFFFFF` (`2,147,483,647`), guaranteeing **identical
  overflow rejection** across 32-bit and 64-bit Rune VMs.
- `Punycode.decode` enforces a configurable `maxOutputCodes` cap (default
  `1024` in `Idna`, `65536` in standalone `Punycode.decode`) and uses a flat
  mutable `int array` with bounded shift so CVE-2024-3651-class quadratic
  Punycode bombs are rejected immediately without heap exhaustion.
- Standalone `Punycode.decode` follows RFC 3492 section 5 case-insensitivity
  (`A-Z` and `a-z` both map to `0..25`, `0-9` to `26..35`) and rejects any
  decoded code point outside Unicode scalar values (`> 0x10FFFF` or surrogate
  `0xD800..0xDFFF`), trailing truncated variable-length integers, and
  non-ASCII bytes.

### D7: Exact UTS #46 Rev 36 (Unicode 18.0.0), IDNA2008 & WHATWG Semantics

- **UTS #46 Unicode 16.0-18.0 rules** (avoiding stale pre-15.1/pre-16.0 docs!):
  - `UseSTD3ASCIIRules = true` is enforced cleanly in **Validity Criteria
    section 4.1.7.c** (ASCII must be `a-z`, `0-9`, or `-`), matching Unicode
    16.0+'s removal of `disallowed_STD3_valid` / `disallowed_STD3_mapped` from
    `IdnaMappingTable.txt`, and reports `DisallowedAsciiStd3` (`U1`).
  - `U+1E9E` (LATIN CAPITAL LETTER SHARP S) maps to `U+00DF` (LATIN SMALL
    LETTER SHARP S) in Nontransitional mode and to `"ss"` in deprecated
    Transitional mode (UTS #46 section 4 Step 1).
  - Decoded `xn--` labels that are empty or all-ASCII record
    `PunycodeEmptyOrAscii` (`P4`, added in Unicode 16.0).
  - Non-`xn--` labels when `CheckHyphens = false` still fail `V4` if they
    start with `"xn--"` (added in Unicode 15.1).
  - `IgnoreInvalidPunycode = true` suppresses `P4` on malformed Punycode
    (added in Unicode 15.1).
  - Bidi domain detection (RFC 5893 section 1.4: any label contains
    `Bidi_Class` in `{R, AL, AN}`) runs **after** all `xn--` labels have been
    Punycode-decoded, so mixed ASCII/Punycode domains such as
    `0<U+00E0>.xn--4db` correctly trigger `B1` on the first label!
  - `ToUnicode` **always** produces the best-effort converted Unicode string
    alongside its full list of recorded errors (UTS #46 section 4.3).
  - Empty labels are skipped by V1-V7/Bidi/Joiners and flagged by
    `VerifyDnsLength` (`A4_2`) and empty-domain checks (`A4_1` / `X4_2`); an
    explicit `allowTrailingDot` config toggle (false in strict UTS #46, true
    in `Idna.dns`) allows FQDN trailing root dots cleanly.
- **IDNA2008 (RFC 5890-5894):**
  - `Idna.idna2008Lookup` and `Idna.idna2008Register` validate directly against
    `IdnaTable.idna2008Category`, disallowing UTS #46-only symbols/punctuation
    (`NV8` such as `U+2615`, `U+00A1`, `_`), enforcing RFC 5891 section 5.3-5.5
    A-label round-trip invariance, and enforcing RFC 5892 Appendix A.3-A.9
    CONTEXTO rules in registration mode (and opt-in in lookup mode).
  - UTS #46 Clause C3 (`Idna.preprocessForIdna2008`) applies UTS #46
    `ToUnicode` mapping before feeding labels into IDNA2008 validation.
- **WHATWG URL Standard section 3.3:**
  - `Idna.domainToAscii {beStrict}` implements the exact WHATWG URL host
    algorithm (including `CheckHyphens = beStrict`, `UseSTD3ASCIIRules =
    beStrict`, `VerifyDnsLength = beStrict`, `CheckBidi = true`,
    `CheckJoiners = true`, `Transitional_Processing = false`,
    `IgnoreInvalidPunycode = false`, empty-domain failure, and the
    `beStrict = false` web-compat lowercase fallback for ASCII domains
    containing no forbidden domain code points).

### D8: Zero-Table-Load ASCII Fast Path & Bounded-Input DoS Defense

- When an input string is non-empty, `<= 253` bytes, pure lowercase ASCII LDH
  (`a-z`, `0-9`, `-`, `.`), contains no `"xn--"` label (case-insensitive), no
  empty label (or single trailing dot when `allowTrailingDot`), no leading or
  trailing hyphen, no `--` at positions 2-3, and each label is `<= 63` bytes,
  `Idna.toAscii`, `Idna.toUnicode`, and `Idna.isValid` return the input string
  immediately in **zero table loads and zero heap allocations** beyond the
  result record!
- Every `Idna` entry point checks `maxInputBytes` (default `4096` bytes,
  configurable via `withMaxInputBytes`) before mapping or normalization,
  bounding worst-case NFKC/mapping expansion (such as repeated `U+FDFA`, 1 ->
  18 code points) and combining-mark sorting strictly to linear time inside a
  16 MiB heap.

### D9: Clean, Backward-Compatible `lib/uri` Integration

- `lib/uri/library.build` changes from `requires unicode end` to
  `requires unicode idna end`.
- `Uri.iriToUri` keeps its **exact existing RFC 3987 section 3.1
  percent-encoding behavior** so all 13 downstream XML/Web/Markdown/SGML
  libraries and existing `tests/lib/uri/` tests remain 100% unchanged.
- `URI` gains structured authority parsing (`host`, `authority_parts`,
  `parseAuthority`, `authority`) plus three IDNA-powered functions:
  - `iriToAsciiUri : t -> t`: converts an IRI to an RFC 3986 ASCII URI by
    percent-decoding valid UTF-8 in a `RegName` host and applying strict UTS
    #46 `Idna.toAscii` (preserving IPv4/IPv6/IPvFuture literals, ports, and
    userinfo), while percent-encoding non-ASCII bytes in userinfo, path, query,
    and fragment per RFC 3987 sections 3.1-3.2. Raises `InvalidUri` if the
    host fails IDNA validation.
  - `uriToDisplayIri : t -> t`: converts an ASCII URI's `RegName` host from
    `xn--` Punycode to Unicode via `IdnaSecurity.safeDisplay` (retaining
    Punycode fallback on confusable or mixed-script labels!).
  - `normalizeHost : string -> string`: normalizes a host string (lowercases
    IPv6/IPvFuture literals, validates IPv4, converts `RegName` via
    `Idna.toAscii`).
- Crucially, **`URI` exports zero types from `lib/idna`**: under Rune's
  non-transitive `requires` ([docs/build.md](../../build.md)), none of the 13
  libraries or examples that use `lib/uri` require any edit to their
  `library.build` or `.build` files!

### D10: Explicit Non-Goals (Good-Taste Boundaries)

To keep `lib/idna` crisp, minimal, and focused, the following are explicitly
**out of scope** for this roadmap:

1. **No Public Suffix List (PSL).** The Mozilla Public Suffix List is a live,
   frequently mutating registry dataset, not an RFC or Unicode standard. It
   belongs in a separate future package if ever needed.
2. **No IDNA2003 / RFC 3454 Stringprep / RFC 3491 Nameprep tables.** IDNA2003
   was obsoleted in 2010 by IDNA2008 and superseded for compatibility by UTS
   #46 (which itself deprecated Transitional Processing in Unicode 15.1+).
   UTS #46 Rev 36 provides full modern compatibility without maintaining a
   frozen Unicode 3.2 Stringprep engine.
3. **No DNS wire packet codec, stub resolver, or email/RFC 5322 parser.**
   DNS wire format (`lib/dns`), SMTP/email address parsing (`lib/email`,
   RFC 5322/6531), HTTP (`lib/http`), and X.509 wildcard/name-constraint path
   validation (`lib/x509` over `lib/asn1`) are separate future libraries that
   will layer cleanly on `lib/idna`.
4. **No full WHATWG URL parser replacement in `lib/uri`.** `lib/uri` remains a
   strict RFC 3986/3987 library with opt-in IDNA host helpers (`iriToAsciiUri`,
   `uriToDisplayIri`, `normalizeHost`), while `Idna.domainToAscii` /
   `Idna.domainToUnicode` expose the exact WHATWG URL section 3.3 host engine
   for any future WHATWG URL library.
5. **No modification to `lib/unicode`, `lib/compiler`, or compiler `.plan`
   files.** `lib/font`'s UCD 15.1.0 -> 18.0.0 table unification remains
   deferred as documented in [lib-refactor1.md](lib-refactor1.md) D10 item 9.

---

## Public Signatures

All signatures below follow Rune's conventions: pure 7-bit ASCII, no top-level
`open`, sealed with `:>`, full `runedoc` comments with usage heads, closed-`bool`
`Example:` claims, and QuickCheck `Law:` properties.

### 1. `lib/idna/punycode_sig.sml` (`PUNYCODE`)

```sml
(* RFC 3492 Punycode: Bootstring encoding of Unicode code points as ASCII
   strings for Internationalized Domain Names (IDNA).

   `Punycode` implements the exact Bootstring parameters and algorithms of
   RFC 3492 sections 5 and 6 (`base = 36`, `tmin = 1`, `tmax = 26`,
   `skew = 38`, `damp = 700`, `initial_bias = 72`, `initial_n = 128`,
   delimiter `"-"`), without adding or stripping the `"xn--"` ACE prefix.
   All internal accumulator arithmetic is checked against the 32-bit RFC 3492
   overflow ceiling (`0x7FFFFFFF`), producing identical overflow behavior on
   31-bit and 64-bit Standard ML implementations.

   This module loads no Unicode tables and has zero runtime cost beyond
   `Utf8` scalar validation.

   Area: IDNA *)
signature PUNYCODE =
sig
  (* Why Punycode encoding or decoding failed. *)
  datatype error_kind =
      InvalidUtf8          (* input string is not well-formed UTF-8 *)
    | NonScalarCodePoint   (* code point outside 0..0x10FFFF or surrogate *)
    | InvalidDigit         (* byte outside ASCII A-Z, a-z, 0-9 in extended part *)
    | NonAsciiInput        (* byte >= 0x80 in Punycode input *)
    | TruncatedCodePoint   (* input ended mid variable-length integer *)
    | Overflow             (* arithmetic overflow per RFC 3492 section 6.4 *)
    | OutputLimitExceeded  (* decoded length exceeded configured cap *)

  (* Raised by raising variants when Punycode encoding or decoding fails. *)
  exception PunycodeError of error_kind * string

  (* Default maximum number of decoded code points permitted by `decode` and
     `decodeCodes` (`65536`), preventing quadratic amplification bombs. *)
  val defaultMaxOutput : int

  (* `errorToString k` formats `k` as a concise lowercase diagnostic phrase.

     Example: `Punycode.errorToString Punycode.Overflow = "punycode integer overflow"` *)
  val errorToString : error_kind -> string

  (* `encode s` encodes the UTF-8 Unicode label `s` into lowercase RFC 3492
     Punycode (without the `"xn--"` prefix).

     Raises: `PunycodeError` if `s` contains ill-formed UTF-8 or overflows.

     Example: `Punycode.encode "b\195\188cher" = "bcher-kva"`

     Example: `Punycode.encode "ma\195\177ana" = "maana-pta"` *)
  val encode : string -> string

  (* `decode s` decodes the ASCII RFC 3492 Punycode string `s` (without the
     `"xn--"` prefix, case-insensitively per RFC 3492 section 5) into UTF-8.

     Raises: `PunycodeError` if `s` is malformed, overflows, produces a
     non-scalar code point, or exceeds `defaultMaxOutput`.

     Law: `Punycode.decode (Punycode.encode s) = s` when `Utf8.isValid s`

     Example: `Punycode.decode "bcher-kva" = "b\195\188cher"`

     Example: `Punycode.decode "bcher-KVA" = "b\195\188cher"` *)
  val decode : string -> string

  (* `encodeOpt s` is `SOME (encode s)` or `NONE` on `PunycodeError`.

     Example: `Punycode.encodeOpt "\226\152\149" = SOME "53h"` *)
  val encodeOpt : string -> string option

  (* `decodeOpt s` is `SOME (decode s)` or `NONE` on `PunycodeError`.

     Example: `Punycode.decodeOpt "53h" = SOME "\226\152\149" andalso Punycode.decodeOpt "0" = NONE` *)
  val decodeOpt : string -> string option

  (* `decodeWithLimit maxCodes s` decodes `s` like `decode`, failing with
     `OutputLimitExceeded` if the decoded scalar sequence would exceed
     `maxCodes`.

     Raises: `PunycodeError` on malformed input, overflow, or limit exceeded. *)
  val decodeWithLimit : int -> string -> string

  (* `encodeCodes cs` encodes Unicode scalar values `cs` into lowercase
     RFC 3492 Punycode.

     Raises: `PunycodeError` if any element is not a scalar value or overflows.

     Example: `Punycode.encodeCodes [0x62, 0xFC, 0x63, 0x68, 0x65, 0x72] = "bcher-kva"` *)
  val encodeCodes : int list -> string

  (* `decodeCodes s` decodes Punycode `s` into a list of Unicode scalar values.

     Raises: `PunycodeError` on malformed input, overflow, or non-scalar output.

     Example: `Punycode.decodeCodes "bcher-kva" = [0x62, 0xFC, 0x63, 0x68, 0x65, 0x72]` *)
  val decodeCodes : string -> int list

  (* `decodeCodesWithLimit maxCodes s` decodes Punycode `s` into at most
     `maxCodes` Unicode scalar values.

     Raises: `PunycodeError` on malformed input, overflow, non-scalar output,
     or exceeding `maxCodes`. *)
  val decodeCodesWithLimit : int -> string -> int list
end
```

### 2. `lib/idna/idna_table_sig.sml` (`IDNA_TABLE`)

```sml
(* Unicode 18.0.0 IDNA property tables: UTS #46 Revision 36 `IdnaMappingTable`,
   RFC 5892 `Idna2008` derived categories, RFC 5893 Bidi classes, RFC 5892
   Appendix A.1 Joining_Type, Appendix A.4-A.7 raw UAX #24 script tests, and
   decimal numbering-system zero bases for UTS #39 section 5.3.

   Tables are generated by `bin/rune-generate idna` from the same Unicode
   version lock as `lib/unicode`, stored as compact base-32 delta-run strings,
   and decoded lazily on first lookup.

   Area: IDNA *)
signature IDNA_TABLE =
sig
  (* The version of Unicode and UTS #46 whose tables are embedded.

     Example: `IdnaTable.version = "18.0.0"` *)
  val version : string

  (* UTS #46 section 5 mapping status for a single Unicode code point.
     Note that since Unicode 16.0, `UseSTD3ASCIIRules` is checked in the
     Validity Criteria rather than as distinct table statuses. *)
  datatype uts46_status =
      Valid
    | Ignored
    | Mapped of int list
    | Deviation of int list
    | Disallowed

  (* `uts46Status cp` returns the UTS #46 status and mapping of code point
     `cp`, or `Disallowed` for integers outside `0..0x10FFFF`.

     Example: `IdnaTable.uts46Status 0x41 = IdnaTable.Mapped [0x61] andalso IdnaTable.uts46Status 0xDF = IdnaTable.Deviation [0x73, 0x73]` *)
  val uts46Status : int -> uts46_status

  (* `isNv8 cp` is `true` iff `IdnaMappingTable.txt` marks `cp` with `NV8`
     (valid in UTS #46, excluded in IDNA2008 for all Unicode versions).

     Example: `IdnaTable.isNv8 0x2615 andalso not (IdnaTable.isNv8 0x61)` *)
  val isNv8 : int -> bool

  (* `isXv8 cp` is `true` iff `IdnaMappingTable.txt` marks `cp` with `XV8`
     (valid in UTS #46, excluded in IDNA2008 for the current Unicode version). *)
  val isXv8 : int -> bool

  (* RFC 5892 section 2-3 IDNA2008 derived property value. *)
  datatype idna2008_category =
      PValid
    | ContextJ
    | ContextO
    | Disallowed2008
    | Unassigned

  (* `idna2008Category cp` returns the RFC 5892 derived property of `cp` for
     Unicode `version` (`Unassigned` outside `0..0x10FFFF`).

     Example: `IdnaTable.idna2008Category 0xDF = IdnaTable.PValid andalso IdnaTable.idna2008Category 0x200C = IdnaTable.ContextJ`

     Example: `IdnaTable.idna2008Category 0x00B7 = IdnaTable.ContextO andalso IdnaTable.idna2008Category 0x2615 = IdnaTable.Disallowed2008` *)
  val idna2008Category : int -> idna2008_category

  (* The Bidi_Class values distinguished by RFC 5893 section 2; all other
     Bidi_Class values (paragraph/segment separators, whitespace, explicit
     embeddings/isolates) map to `BidiOther`. *)
  datatype bidi_class =
      BidiL
    | BidiR
    | BidiAL
    | BidiEN
    | BidiES
    | BidiCS
    | BidiET
    | BidiON
    | BidiBN
    | BidiNSM
    | BidiAN
    | BidiOther

  (* `bidiClass cp` returns the RFC 5893 Bidi_Class of `cp`.

     Example: `IdnaTable.bidiClass 0x05D0 = IdnaTable.BidiR andalso IdnaTable.bidiClass 0x0628 = IdnaTable.BidiAL` *)
  val bidiClass : int -> bidi_class

  (* `isBidiDomainChar cp` is `true` iff `bidiClass cp` is `BidiR`, `BidiAL`,
     or `BidiAN` (RFC 5893 section 1.4).

     Example: `IdnaTable.isBidiDomainChar 0x05D0 andalso not (IdnaTable.isBidiDomainChar 0x61)` *)
  val isBidiDomainChar : int -> bool

  (* Arabic/Syriac/NKo Joining_Type values used by RFC 5892 Appendix A.1. *)
  datatype joining_type =
      JoinU   (* Non_Joining *)
    | JoinC   (* Join_Causing *)
    | JoinT   (* Transparent *)
    | JoinL   (* Left_Joining *)
    | JoinR   (* Right_Joining *)
    | JoinD   (* Dual_Joining *)

  (* `joiningType cp` returns the UCD Joining_Type of `cp`.

     Example: `IdnaTable.joiningType 0x0628 = IdnaTable.JoinD andalso IdnaTable.joiningType 0x61 = IdnaTable.JoinU` *)
  val joiningType : int -> joining_type

  (* `isGreekScript cp` is `true` iff raw UAX #24 `Script(cp) = Greek`
     (RFC 5892 Appendix A.4). *)
  val isGreekScript : int -> bool

  (* `isHebrewScript cp` is `true` iff raw UAX #24 `Script(cp) = Hebrew`
     (RFC 5892 Appendix A.5-A.6). *)
  val isHebrewScript : int -> bool

  (* `isJapaneseOrHanScript cp` is `true` iff raw UAX #24 `Script(cp)` is
     `Hiragana`, `Katakana`, or `Han` (RFC 5892 Appendix A.7). *)
  val isJapaneseOrHanScript : int -> bool

  (* `decimalZeroBase cp` returns `SOME base` (the code point of digit 0 in
     `cp`'s decimal numbering system) if `cp` has `General_Category = Nd`, or
     `NONE` otherwise (UTS #39 section 5.3 mixed-number detection).

     Example: `IdnaTable.decimalZeroBase 0x0037 = SOME 0x0030 andalso IdnaTable.decimalZeroBase 0x0665 = SOME 0x0660` *)
  val decimalZeroBase : int -> int option
end
```

### 3. `lib/idna/idna_sig.sml` (`IDNA`)

```sml
(* Internationalized Domain Names for Applications (IDNA):
   Unicode Technical Standard #46 Revision 36 (Unicode 18.0.0),
   IETF IDNA2008 (RFC 5890-5894), and WHATWG URL Standard section 3.3.

   Default operations use UTS #46 Nontransitional Processing (Conformance
   Clause C2) with `UseSTD3ASCIIRules`, `CheckHyphens`, `CheckBidi`,
   `CheckJoiners`, and `VerifyDnsLength` enabled. Plain lowercase ASCII LDH
   domains take a zero-table-load fast path.

   Area: IDNA *)
signature IDNA =
sig
  (* The Unicode / UTS #46 version followed (`"18.0.0"`).

     Example: `Idna.version = "18.0.0"` *)
  val version : string

  (* Which IDNA validation profile `config` applies. *)
  datatype standard =
      Uts46                    (* UTS #46 compatibility processing (C1/C2) *)
    | Idna2008                 (* Strict RFC 5890-5894 without UTS #46 mapping *)
    | Idna2008WithUts46Mapping (* UTS #46 Clause C3 preprocessing + RFC 5890-5894 *)

  (* Opaque processing configuration. *)
  type config

  (* Exact error codes corresponding 1-to-1 to UTS #46 `IdnaTestV2.txt` status
     codes and RFC 5891-5893 rules. *)
  datatype error_code =
      InvalidUtf8           (* ill-formed UTF-8 byte sequence *)
    | InputTooLong          (* input exceeded configured maxInputBytes cap *)
    | EmptyDomain           (* A4_1: empty domain name *)
    | DomainTooLong         (* A4_1: ASCII domain > 253 octets excluding root dot *)
    | EmptyLabel            (* A4_2 / X4_2: empty label *)
    | LabelTooLong          (* A4_2: ASCII label > 63 octets *)
    | NotNfc                (* V1: label not in Unicode Normalization Form C *)
    | HyphenIn3And4         (* V2: '-' at both 3rd and 4th positions *)
    | LeadingHyphen         (* V3: label begins with '-' *)
    | TrailingHyphen        (* V3: label ends with '-' *)
    | AcePrefixDisallowed   (* V4: label begins with "xn--" when CheckHyphens=false *)
    | LabelContainsDot      (* V5: decoded label contains U+002E '.' *)
    | LeadingCombiningMark  (* V6: label begins with General_Category=Mark *)
    | DisallowedCodePoint   (* V7: code point disallowed by UTS #46 or IDNA2008 *)
    | DisallowedAsciiStd3   (* U1: ASCII outside [a-z0-9-] under UseSTD3ASCIIRules *)
    | PunycodeInvalid       (* P4: invalid Punycode or non-ASCII in xn-- label *)
    | PunycodeEmptyOrAscii  (* P4: decoded xn-- label is empty or all-ASCII *)
    | PunycodeEncodeError   (* A3: Punycode encoding failure *)
    | BidiFirstChar         (* B1: RFC 5893 rule 1 *)
    | BidiRtlChar           (* B2: RFC 5893 rule 2 *)
    | BidiRtlEnd            (* B3: RFC 5893 rule 3 *)
    | BidiMixedDigits       (* B4: RFC 5893 rule 4 *)
    | BidiLtrChar           (* B5: RFC 5893 rule 5 *)
    | BidiLtrEnd            (* B6: RFC 5893 rule 6 *)
    | ContextJInvalidZwnj   (* C1: RFC 5892 Appendix A.1 *)
    | ContextJInvalidZwj    (* C2: RFC 5892 Appendix A.2 *)
    | ContextOInvalid       (* RFC 5892 Appendix A.3-A.9 *)
    | UnassignedCodePoint   (* RFC 5891/5892 UNASSIGNED code point *)
    | RoundTripMismatch     (* RFC 5891 section 5.5 A-label/U-label mismatch *)

  (* Structured diagnostic recorded during IDNA processing. *)
  type error = {
    code : error_code,
    labelIndex : int,        (* 0-based label index, or ~1 for whole-domain error *)
    codePoint : int option,  (* offending Unicode scalar value, if applicable *)
    message : string
  }

  (* Raised by raising convenience functions (`toAscii`, `toUnicode`, etc.). *)
  exception InvalidDomain of error list

  (* RFC 5890 section 2.3.2.1 classification of a single domain label. *)
  datatype label_kind =
      AsciiLdh      (* valid non-ACE NR-LDH ASCII label *)
    | ALabel        (* valid RFC 5890 A-label ("xn--..." round-tripping a U-label) *)
    | ULabel        (* valid non-ASCII RFC 5890 U-label *)
    | NonLdhAscii   (* ASCII label containing non-LDH chars such as '_' *)
    | InvalidLabel  (* fails label validity or fake A-label *)

  (* ---- Configuration presets and builders ---- *)

  (* Strict UTS #46 Nontransitional Processing (Clause C2): all checks enabled,
     `transitional = false`, `ignoreInvalidPunycode = false`. *)
  val default : config

  (* Alias for `default`. *)
  val uts46 : config

  (* Relaxed UTS #46 Nontransitional: `useStd3AsciiRules = false`,
     `checkHyphens = false`, `verifyDnsLength = false` (admits `_service`
     labels and trailing root dots). *)
  val uts46Relaxed : config

  (* Deprecated UTS #46 Transitional Processing (Clause C1), retained for
     `IdnaTestV2.txt` conformance and legacy interop. *)
  val uts46Transitional : config

  (* Strict RFC 5891 section 5 IDNA2008 lookup profile (rejects NV8/symbols
     and UNASSIGNED; enforces CONTEXTJ, Bidi, and A-label round-trip). *)
  val idna2008Lookup : config

  (* Strict RFC 5891 section 4 IDNA2008 registration profile (adds mandatory
     CONTEXTO Appendix A.3-A.9 validation). *)
  val idna2008Register : config

  (* DNS FQDN resolver profile: UTS #46 Nontransitional with
     `allowTrailingDot = true`, `useStd3AsciiRules = false`, and strict
     non-root 1..63 / 1..253 length limits. *)
  val dns : config

  (* `withStandard s cfg` selects `Uts46`, `Idna2008`, or `Idna2008WithUts46Mapping`. *)
  val withStandard : standard -> config -> config

  (* `withUseStd3AsciiRules b cfg` sets UTS #46 `UseSTD3ASCIIRules`. *)
  val withUseStd3AsciiRules : bool -> config -> config

  (* `withCheckHyphens b cfg` sets UTS #46 `CheckHyphens`. *)
  val withCheckHyphens : bool -> config -> config

  (* `withCheckBidi b cfg` sets UTS #46 `CheckBidi` (RFC 5893). *)
  val withCheckBidi : bool -> config -> config

  (* `withCheckJoiners b cfg` sets UTS #46 `CheckJoiners` (RFC 5892 CONTEXTJ). *)
  val withCheckJoiners : bool -> config -> config

  (* `withCheckContextO b cfg` enables or disables RFC 5892 Appendix A.3-A.9
     CONTEXTO validation. *)
  val withCheckContextO : bool -> config -> config

  (* `withVerifyDnsLength b cfg` sets UTS #46 `VerifyDnsLength`. *)
  val withVerifyDnsLength : bool -> config -> config

  (* `withTransitional b cfg` sets deprecated UTS #46 `Transitional_Processing`. *)
  val withTransitional : bool -> config -> config

  (* `withIgnoreInvalidPunycode b cfg` sets UTS #46 `IgnoreInvalidPunycode`. *)
  val withIgnoreInvalidPunycode : bool -> config -> config

  (* `withAllowTrailingDot b cfg` permits a single trailing DNS root dot `.`
     even when `verifyDnsLength` is enabled. *)
  val withAllowTrailingDot : bool -> config -> config

  (* `withMaxInputBytes n cfg` bounds input byte length (default `4096`) to
     prevent expansion DoS; `n <= 0` disables the cap. *)
  val withMaxInputBytes : int -> config -> config

  (* ---- Core UTS #46 and IDNA2008 processing ---- *)

  (* `toAsciiResult cfg domain` executes UTS #46 section 4.2 `ToASCII` (or
     IDNA2008 `ToASCII` under `Idna2008*`), returning both the best-effort
     ASCII output and all recorded errors.

     Example: `let val r = Idna.toAsciiResult Idna.default "B\195\188cher.de" in #ascii r = "xn--bcher-kva.de" andalso null (#errors r) end` *)
  val toAsciiResult : config -> string -> {ascii : string, errors : error list}

  (* `toUnicodeResult cfg domain` executes UTS #46 section 4.3 `ToUnicode`
     (or IDNA2008 `ToUnicode`), always returning the converted Unicode string
     together with any recorded errors.

     Example: `let val r = Idna.toUnicodeResult Idna.default "xn--bcher-kva.de" in #unicode r = "b\195\188cher.de" andalso null (#errors r) end` *)
  val toUnicodeResult : config -> string -> {unicode : string, errors : error list}

  (* `toAscii domain` converts `domain` to canonical DNS ASCII under `default`.

     Raises: `InvalidDomain` if any validity error is recorded.

     Example: `Idna.toAscii "Fa\195\159.de" = "xn--fa-hia.de"` *)
  val toAscii : string -> string

  (* `toAsciiWith cfg domain` converts `domain` to DNS ASCII under `cfg`.

     Raises: `InvalidDomain` if any validity error is recorded. *)
  val toAsciiWith : config -> string -> string

  (* `toAsciiOpt domain` is `SOME (toAscii domain)` or `NONE` on error.

     Example: `Idna.toAsciiOpt "B\195\188cher.de" = SOME "xn--bcher-kva.de"` *)
  val toAsciiOpt : string -> string option

  (* `toAsciiOptWith cfg domain` is `SOME (toAsciiWith cfg domain)` or `NONE`. *)
  val toAsciiOptWith : config -> string -> string option

  (* `toUnicode domain` converts `domain` to normalized Unicode under `default`.

     Raises: `InvalidDomain` if any validity error is recorded.

     Law: `Idna.toAscii (Idna.toUnicode (Idna.toAscii s)) = Idna.toAscii s` when `Idna.isValid s`

     Example: `Idna.toUnicode "xn--fa-hia.de" = "fa\195\159.de"` *)
  val toUnicode : string -> string

  (* `toUnicodeWith cfg domain` converts `domain` to Unicode under `cfg`.

     Raises: `InvalidDomain` if any validity error is recorded. *)
  val toUnicodeWith : config -> string -> string

  (* `toUnicodeLossy domain` converts `domain` to Unicode under `default`
     without raising, returning `#unicode (toUnicodeResult default domain)`. *)
  val toUnicodeLossy : string -> string

  (* `toUnicodeLossyWith cfg domain` returns `#unicode (toUnicodeResult cfg domain)`. *)
  val toUnicodeLossyWith : config -> string -> string

  (* `preprocessForIdna2008 domain` implements UTS #46 Conformance Clause C3
     (section 4.4 preprocessing for IDNA2008). *)
  val preprocessForIdna2008 : string -> {unicode : string, errors : error list}

  (* `isValid domain` is `true` iff `toAsciiResult default domain` has no errors.

     Example: `Idna.isValid "b\195\188cher.de" andalso not (Idna.isValid "-bad.de")` *)
  val isValid : string -> bool

  (* `isValidWith cfg domain` is `true` iff `toAsciiResult cfg domain` has no errors. *)
  val isValidWith : config -> string -> bool

  (* ---- WHATWG URL Standard section 3.3 ---- *)

  (* `domainToAscii {beStrict} domain` implements WHATWG URL Standard section
     3.3 "domain to ASCII", returning `NONE` on failure.

     Example: `Idna.domainToAscii {beStrict = false} "B\195\188cher.example" = SOME "xn--bcher-kva.example"` *)
  val domainToAscii : {beStrict : bool} -> string -> string option

  (* `domainToUnicode domain` implements WHATWG URL Standard section 3.3
     "domain to Unicode".

     Example: `Idna.domainToUnicode "xn--bcher-kva.example" = "b\195\188cher.example"` *)
  val domainToUnicode : string -> string

  (* ---- Comparison and label-level operations ---- *)

  (* `equalDomain (a, b)` is `true` iff both `a` and `b` are valid under
     `default` and map to identical canonical ASCII domains.

     Example: `Idna.equalDomain ("B\195\188cher.de", "xn--bcher-kva.DE")` *)
  val equalDomain : string * string -> bool

  (* `compareDomain (a, b)` compares canonical ASCII domains lexicographically.

     Raises: `InvalidDomain` if either domain is invalid under `default`. *)
  val compareDomain : string * string -> order

  (* `splitLabels domain` splits `domain` on UTS #46 label separators
     (`.`), after mapping `U+3002`, `U+FF0E`, and `U+FF61` to `.`. *)
  val splitLabels : string -> string list

  (* `classifyLabel label` classifies a single label under RFC 5890 section
     2.3.2.1.

     Example: `Idna.classifyLabel "xn--bcher-kva" = Idna.ALabel andalso Idna.classifyLabel "example" = Idna.AsciiLdh` *)
  val classifyLabel : string -> label_kind

  (* `isALabel label` is `true` iff `classifyLabel label = ALabel`. *)
  val isALabel : string -> bool

  (* `isULabel label` is `true` iff `classifyLabel label = ULabel`. *)
  val isULabel : string -> bool

  (* `checkBidiDomain labels` checks RFC 5893 section 2 across the decoded
     scalar labels of a domain, returning any `B1`-`B6` errors. *)
  val checkBidiDomain : int list list -> error list

  (* `checkContextJ label` checks RFC 5892 Appendix A.1-A.2 on scalar `label`. *)
  val checkContextJ : int list -> error list

  (* `checkContextO label` checks RFC 5892 Appendix A.3-A.9 on scalar `label`. *)
  val checkContextO : int list -> error list

  (* ---- Error formatting ---- *)

  (* `errorCodeTag code` returns the official UTS #46 `IdnaTestV2.txt` status
     code tag (`"P4"`, `"V1"`..`"V7"`, `"U1"`, `"A3"`, `"A4_1"`, `"A4_2"`,
     `"B1"`..`"B6"`, `"C1"`, `"C2"`, etc.).

     Example: `Idna.errorCodeTag Idna.BidiMixedDigits = "B4"` *)
  val errorCodeTag : error_code -> string

  (* `formatError e` formats `e` as a concise human-readable diagnostic line. *)
  val formatError : error -> string
end
```

### 4. `lib/idna/idna_security_sig.sml` (`IDNA_SECURITY`)

```sml
(* IDN spoofing and homograph protection combining UTS #46 / IDNA2008 with
   UTS #39 Unicode Security Mechanisms (`UnicodeSecurity`, Unicode 18.0.0).

   Neither IDNA2008 nor UTS #46 prevents confusable lookalike domains such as
   Cyrillic "p<U+0430>ypal.com". `IdnaSecurity` implements the UTS #39 / UTR #36
   label-by-label display fallback policy (showing a label as Unicode only
   when it satisfies restriction-level, identifier-status, mixed-number, and
   IDNA2008 rules, otherwise falling back to its `"xn--"` A-label) together
   with domain-level confusable skeletons.

   Area: IDNA *)
signature IDNA_SECURITY =
sig
  (* Policy controlling when `safeDisplay` renders a label in Unicode versus
     falling back to its Punycode A-label. *)
  type display_policy = {
    maxRestriction : UnicodeSecurity.restriction,
    rejectRestrictedChars : bool,
    rejectNv8Symbols : bool,
    rejectMixedNumbers : bool,
    requireIdna2008 : bool
  }

  (* Per-label security report produced by `assess`. *)
  type label_assessment = {
    labelIndex : int,
    ascii : string,
    unicode : string,
    restriction : UnicodeSecurity.restriction,
    resolvedScripts : string list option,
    hasRestrictedChars : bool,
    hasNv8Chars : bool,
    hasMixedNumbers : bool,
    idna2008Valid : bool,
    safeForUnicodeDisplay : bool
  }

  (* Whole-domain security assessment produced by `assess`. *)
  type assessment = {
    isValid : bool,
    isBidiDomain : bool,
    worstRestriction : UnicodeSecurity.restriction,
    labels : label_assessment list
  }

  (* Default browser-style display policy: `ModeratelyRestrictive`,
     `rejectRestrictedChars = true`, `rejectNv8Symbols = true`,
     `rejectMixedNumbers = true`, `requireIdna2008 = true`. *)
  val defaultPolicy : display_policy

  (* Stricter policy allowing only `HighlyRestrictive` (Latin + CJK/Kore/Hanb)
     or `SingleScript` / `ASCIIOnly` labels. *)
  val strictPolicy : display_policy

  (* `safeDisplay policy domain` formats `domain` for user display: each valid
     label meeting `policy` is shown in normalized Unicode, while any label
     failing `policy` or IDNA validity falls back to its Punycode A-label.

     Example: `IdnaSecurity.safeDisplay IdnaSecurity.defaultPolicy "xn--bcher-kva.de" = "b\195\188cher.de"`

     Example: `IdnaSecurity.safeDisplay IdnaSecurity.defaultPolicy "p\208\176ypal.com" = "xn--pypal-4ve.com"` *)
  val safeDisplay : display_policy -> string -> string

  (* `safeDisplayDefault domain` is `safeDisplay defaultPolicy domain`. *)
  val safeDisplayDefault : string -> string

  (* `assess policy domain` evaluates every label of `domain` under `policy`
     and returns a structured security report. *)
  val assess : display_policy -> string -> assessment

  (* `domainSkeleton domain` computes the label-wise UTS #39 confusable
     skeleton of `domain` after UTS #46 `ToUnicode`.

     Example: `IdnaSecurity.domainSkeleton "p\208\176yp\208\176l.com" = IdnaSecurity.domainSkeleton "paypal.com"` *)
  val domainSkeleton : string -> string

  (* `isConfusableDomain (a, b)` is `true` iff `a` and `b` have the same
     label-wise UTS #39 confusable skeleton (catching both raw UTF-8 and
     Punycode A-label lookalikes).

     Example: `IdnaSecurity.isConfusableDomain ("paypal.com", "xn--pypal-4ve.com")` *)
  val isConfusableDomain : string * string -> bool
end
```

### 5. `lib/uri/uri_sig.sml` (`URI` Additive Extensions -- Zero Breaking Changes)

Added cleanly to existing `URI` (preserving every existing type and function
verbatim, and exposing zero `Idna` types):

```sml
  (* Parsed RFC 3986 / RFC 3987 authority host kind. *)
  datatype host =
      RegName of string
    | IPv4 of string
    | IPv6 of string
    | IPvFuture of string

  (* Structured RFC 3986 section 3.2 authority components. *)
  type authority_parts = {
    userinfo : string option,
    host : host,
    port : int option
  }

  (* `parseAuthority (syntax, s)` parses a validated authority string into
     its `userinfo`, `host`, and numeric `port` components.

     Raises: `InvalidUri` if `s` violates the authority grammar of `syntax`
     or has an out-of-range port (`> 65535`). *)
  val parseAuthority : syntax * string -> authority_parts

  (* `authority u` returns the parsed authority of `u`, or `NONE` if `u` has
     no authority component.

     Example: `Option.map #port (Uri.authority (Uri.parse (Uri.Rfc3986, "https://example.org:8443/"))) = SOME (SOME 8443)` *)
  val authority : t -> authority_parts option

  (* `iriToAsciiUri u` converts an IRI or URI reference to an RFC 3986 ASCII
     URI suitable for DNS resolution: a `RegName` host is percent-decoded (if
     valid UTF-8) and converted via UTS #46 Nontransitional `Idna.toAscii`,
     IP literals and ports are preserved, and non-ASCII bytes in userinfo,
     path, query, and fragment are percent-encoded per RFC 3987 sections 3.1
     and 3.2.

     Raises: `InvalidUri` if the `RegName` host is not a valid IDNA domain.

     Example: `Uri.toString (Uri.iriToAsciiUri (Uri.parse (Uri.Rfc3987, "https://B\195\188cher.de/caf\195\169"))) = "https://xn--bcher-kva.de/caf%C3%A9"` *)
  val iriToAsciiUri : t -> t

  (* `uriToDisplayIri u` converts a URI's `RegName` host from Punycode to
     safe Unicode for display using UTS #39 homograph protection (falling back
     to Punycode on suspicious labels), leaving IP literals and other
     components intact.

     Example: `Uri.toString (Uri.uriToDisplayIri (Uri.parse (Uri.Rfc3986, "https://xn--bcher-kva.de/"))) = "https://b\195\188cher.de/"` *)
  val uriToDisplayIri : t -> t

  (* `normalizeHost s` normalizes a URI/IRI host string: lowercases IPv6 and
     IPvFuture literals, validates IPv4, and converts a `RegName` via strict
     UTS #46 `Idna.toAscii`.

     Raises: `InvalidUri` if `s` is not a valid host or IDNA domain. *)
  val normalizeHost : string -> string
```

---

## Milestones & Implementation Plan

### M1: Unicode 18.0.0 Data Lock & Generator (`bin/rune-generate idna`)
- Extend [tools/generate/data/unicode-config.json](../../../tools/generate/data/unicode-config.json)
  with `"IDNA_FILES"` pinned to Unicode `18.0.0` SHA-256 digests (`IdnaMappingTable.txt`,
  `Idna2008.txt`, `IdnaTestV2.txt`, `DerivedBidiClass.txt`, `DerivedJoiningType.txt`).
- Implement `tools/generate/unicode-idna.sml` and register `"idna"` in
  `tools/generate/main.sml` and `Makefile` generator targets.
- Independently derive RFC 5892 categories from raw UCD 18.0.0 and assert
  100% match across all 1,114,112 code points against `Idna2008.txt`.
- Extract exact `Nd` decimal numbering-system zero-digit bases from
  `UnicodeData.txt` (`Numeric_Value` `0`..`9` runs).
- Emit `lib/idna/idna_data.sml` using `GenerateUnicodeBase` base-32
  delta-run encoding (`once` lazy decode, target <= 65 KB) and copy
  `tests/lib/idna/IdnaTestV2.txt`.
- Gate: `bin/rune-generate idna` is idempotent (re-running produces zero diff)
  and compiles cleanly under Rune (`bin/rune --basis-check --library idna`).

### M2: RFC 3492 Punycode (`Punycode`)
- Implement `lib/idna/punycode_sig.sml` and `lib/idna/punycode.sml` using
  `Word32.word` checked arithmetic capped at `0wx7FFFFFFF`, `Utf8.decode` /
  `Utf8.encode` / `Utf8.isScalar`, and bounded `int array` decode.
- Gate: passes all 19 official RFC 3492 section 7.1 vectors (`A`-`S`),
  overflow vectors (`xn--999999999999999`), non-scalar decode rejection,
  case-insensitive decode, and QuickCheck round-trip law.

### M3: `IdnaTable`
- Implement `lib/idna/idna_table_sig.sml` and `lib/idna/idna_table.sml` with
  binary search over lazy decoded vectors from `IdnaData` and ASCII fast-path
  checks (avoiding table load for `0..0x7F` where trivial).
- Gate: exhaustive unit checks on boundary code points (`0x00`, `0x2D`,
  `0x2E`, `0x41`, `0xDF`, `0x00B7`, `0x0375`, `0x03C2`, `0x05D0`, `0x05F3`,
  `0x0628`, `0x0660`, `0x06F0`, `0x1E9E`, `0x200C`, `0x200D`, `0x2615`,
  `0x3002`, `0x30FB`, `0xFF0E`, `0xFF61`, `0x1D7CE`, `0x10FFFF`, `~1`,
  `0x110000`).

### M4: UTS #46 Revision 36 Core (`Idna`)
- Implement `lib/idna/idna_sig.sml` and `lib/idna/idna.sml`:
  - ASCII LDH zero-table-load fast path.
  - Step 1 (`Map`, including `U+1E9E` transitional exception), Step 2 (`Normalize.nfcList`),
    Step 3 (`Break` on `.`), Step 4 (`Convert/Validate` with two-phase Punycode
    decode -> whole-domain Bidi check -> per-label validity V1-V7/U1/C1-C2/B1-B6).
  - Step 4.2 (`ToASCII` + `VerifyDnsLength` + `allowTrailingDot`) and Step 4.3
    (`ToUnicode` best-effort output + error list).
  - `maxInputBytes` DoS guard.
- Gate: **100% pass rate** on all ~6,300 rows of official Unicode 18.0.0
  `tests/lib/idna/IdnaTestV2.txt` (`toUnicode`, `toAsciiN`, `toAsciiT`, and
  exact status code filtering!).

### M5: IDNA2008 (RFC 5890-5894) & WHATWG URL Section 3.3
- Complete RFC 5890-5894 Lookup and Registration paths (`idna2008Lookup`,
  `idna2008Register`, `preprocessForIdna2008`), RFC 5892 Appendix A.3-A.9
  CONTEXTO rules (`U+00B7`, `U+0375`, `U+05F3`, `U+05F4`, `U+30FB`,
  `U+0660..0669`, `U+06F0..06F9`), RFC 5891 section 5.3-5.5 round-trip checks,
  `classifyLabel`/`isALabel`/`isULabel`, and WHATWG URL section 3.3
  `domainToAscii`/`domainToUnicode`.
- Gate: full RFC 5892/5893/WHATWG vector suites pass.

### M6: UTS #39 Anti-Spoofing Display Policy (`IdnaSecurity`)
- Implement `lib/idna/idna_security_sig.sml` and `lib/idna/idna_security.sml`
  over `Idna` + `UnicodeSecurity`:
  - Mixed decimal numbering-system detection via `IdnaTable.decimalZeroBase`
    (UTS #39 section 5.3).
  - Per-label `safeDisplay` with Punycode fallback, `assess`, `domainSkeleton`,
    and `isConfusableDomain`.
- Gate: homograph suite (`paypal.com` vs Cyrillic `p<U+0430>ypal.com` /
  `xn--pypal-4ve.com`, Greek/Latin mix, CJK + Latin `HighlyRestrictive`
  allowed, Arabic-Indic + ASCII digit mix flagged, `NV8` symbol `U+2615`
  fallback under default policy).

### M7: `lib/uri` Integration
- Update `lib/uri/library.build` (`requires unicode idna end`),
  `lib/uri/uri_sig.sml`, and `lib/uri/uri.sml` to add `host`,
  `authority_parts`, `parseAuthority`, `authority`, `iriToAsciiUri`,
  `uriToDisplayIri`, and `normalizeHost` (reusing the existing IPv4/IPv6/
  IPvFuture validators cleanly without duplication).
- Keep `Uri.iriToUri` 100% unchanged and verify all 13 downstream libraries
  (`xml`..`xproc`, `css`, `svg`, `markdown`, `sgml`) compile and pass with
  zero edits to their `.build` files.

### M8: Offline Test Suites & QuickCheck Laws
- Add `tests/lib/idna/`:
  - `punycode.sml` (RFC 3492 `A`-`S` + edge cases + overflow + limits),
  - `tables.sml` (UTS #46 / IDNA2008 / Bidi / Joining / Script / DecimalZero
    boundary & consistency checks),
  - `uts46.sml` (runs every row of `tests/lib/idna/IdnaTestV2.txt` for
    `toUnicode`, `toAsciiN`, `toAsciiT` + flag combinations + `IgnoreInvalidPunycode`),
  - `idna2008.sml` (RFC 5890-5894 Lookup/Registration, CONTEXTJ/O, Bidi,
    WHATWG URL section 3.3, `classifyLabel`),
  - `security.sml` (`IdnaSecurity` homographs, mixed scripts, mixed digits,
    `NV8` fallback, `domainSkeleton`),
  - `props.sml` (`lib/test/property` QuickCheck laws: Punycode bijection,
    `toAscii`/`toUnicode` idempotence and round-trip invariance, `equalDomain`
    equivalence relation, ASCII fast-path equivalence with full pipeline).
- Extend `tests/lib/uri/suite.sml` and `tests/lib/uri/props.sml` covering
  `parseAuthority`, `authority`, `iriToAsciiUri`, `uriToDisplayIri`, and
  `normalizeHost`.

### M9: External Differential Oracles, 16 MiB Bomb Proof & Benchmarks
- Add `tests/runner/idnaconf.sml` wired into `tests/runner/external-main.sml`
  as `bin/rune-external idnaconf` (with `--no-oracle` deterministic offline
  mode):
  - Runs WPT `url/resources/toascii.json` (when provisioned under
    `/tmp/opencode/wpt` or embedded fixture subset),
  - Live differential cross-checks against pre-installed **ICU 74.2**
    (`libicuuc.so.74` `uidna_openUTS46_74`, on Unicode <= 15.1 corpus),
    **GNU `libidn2` 2.3.7** (`libidn2.so.0`, IDNA2008 + TR46), **Python
    `idna` 3.6**, and **Node.js `url.domainToASCII` / `domainToUnicode`**
    (WHATWG URL section 3.3).
- Add `tests/runner/idna-bomb-bound.sml` (registered as `idna/@bomb-bound`
  under a hard **16 MiB** VM heap): rejects all 12+ adversarial bomb classes
  (CVE-2024-3651 quadratic Punycode labels, 32-bit delta overflows, repeated
  `U+FDFA` 18x expansion floods, 100k combining-mark floods, 100k-label floods,
  1 MiB single label, fake/double A-labels, dot injection, invalid UTF-8 /
  surrogates, Trojan Source RLO/isolates, invisible ZWJ/ZWNJ spoofs).
- Add `tests/lib/idna/bench.sml` measuring deterministic `-O2 --count`
  (`instructions`, `bytes`, `objects`) on ASCII fast-path, mixed-case ASCII,
  internationalized `toAscii`/`toUnicode`, `IdnaSecurity.safeDisplay`,
  `Uri.iriToAsciiUri`, and full `IdnaTestV2.txt` throughput.

### M10: Wiring, Standalone `RuneOnly` Examples & `runedoc` Docs
- Add two standalone `RuneOnly` examples under `examples/idna/`:
  - `examples/idna/domain_check_and_convert.{build,sml}` (`libraries idna unicode end`)
  - `examples/idna/iri_host_pipeline.{build,sml}` (`libraries uri idna end`)
- Wire:
  - `lib/idna/README.md` (`<!-- Area: XML and Web -->`),
  - `AGENTS.md` (add `lib/idna` and `examples/idna/` to the `RuneOnly` list),
  - `Makefile` (`REPL_LIBS`, `docs_lib` `--library-docs unicode ../unicode` for
    `idna` and `--library-docs unicode ../unicode --library-docs idna ../idna`
    for `uri`, `DOCS_OVERVIEW`, `EXTERNAL_SRCS`, `bin/rune-external.rbc`,
    `bin/rune-generate` sources),
  - `tests/runner/tools.sml` (`exampleLibraries "idna" => ["unicode"]`,
    `exampleLibraries "uri" => ["unicode", "idna"]`, `replLibs`,
    `idna/@bomb-bound`),
  - `tests/runner/exampleprojects.sml` (both `RuneOnly` examples),
  - Zero edits to `tests/runner/libhosts.sml`, `rune.plan`, or compiler host
    build files.
- Run verification gates:
  - `make docs && make check-docs` (0 lint diagnostics, all `Example:` and
    `Law:` claims verified, generated `docs/lib/idna/`, updated `docs/lib/uri/`
    and `docs/lib/README.md`),
  - `bin/rune-test run 'lib/idna/*' 'lib/uri/*' 'lib/examples/idna/*' 'examples/inventory'`,
  - `bin/rune-external idnaconf` (both live multi-oracle and `--no-oracle`),
  - Regression check on downstream `lib/uri` consumers (`lib/xml/*`,
    `lib/xlink/*`, `lib/xinclude/*`, `lib/sgml/*`, `lib/markdown/*`).

---

## At the close

All milestones `M0`-`M10` were completed and verified on 2026-12-12:

- **Generated Unicode 18.0.0 data (`bin/rune-generate idna`, `M1`):**
  - `lib/idna/idna_data.sml`: **55 KB** deterministic base-32 delta-run
    tables (`2,525` UTS #46 status ranges, `5,186` single-code-point maps in
    `2,382` runs, `1,279` multi-code-point maps, `2,375` RFC 5892 IDNA2008
    ranges independently derived and cross-checked across all `1,114,112`
    code points with `0` discrepancies, `751` Bidi ranges including all 22
    `@missing` default blocks, `533` Joining_Type ranges, `85` raw CONTEXTO
    script ranges, and `77` contiguous 10-digit `Nd` decimal zero bases).
  - `tests/lib/idna/IdnaTestV2.txt`: **759 KB** official Unicode 18.0.0 UTS
    #46 conformance test file copied and pinned by SHA-256 in
    `tools/generate/data/unicode-config.json`.
- **Conformance & Multi-Engine Differential Verification (`bin/rune-external idnaconf`, `M8`-`M9`):**
  - **`7 / 7 PASS`** full run (`3 / 3 PASS` in `--no-oracle` offline mode):
    - `unicode18-idna-test-v2`: **`6,394 / 6,394` rows PASS** (`2` surrogate
      rows skipped per UTS #46 section 8.3 header; `0` failures across
      `toUnicode`, `toAsciiN`, `toAsciiT`, and error presence).
    - `wpt-toascii`: **`87 / 87` PASS** on official WPT
      `url/resources/toascii.json`.
    - `rfc-and-uri-offline`: **`6 / 6` PASS** (RFC 3492, IDNA2008 NV8/CONTEXTO,
      UTS #39 homographs, `Uri.iriToAsciiUri`, `Uri.uriToDisplayIri`).
    - `oracle-icu74`: **`24 / 24` PASS** exact differential match against live
      `libicuuc.so.74` (`uidna_openUTS46_74`).
    - `oracle-libidn2`: **`10 / 10` PASS** exact differential match against
      live GNU `libidn2` 2.3.7 (`IDN2_NO_TR46`).
    - `oracle-python-idna`: **`10 / 10` PASS** exact differential match against
      live Python 3 `idna` 3.6 (`uts46=True, std3_rules=True`).
    - `oracle-node-whatwg`: **`12 / 12` PASS** exact differential match against
      live Node.js `url.domainToASCII` / `url.domainToUnicode`.
- **Test Runner, 16 MiB Bomb Proof, Benchmarks & Downstream Regression (`M8`-`M10`):**
  - `bin/rune-test run 'lib/idna/*' 'lib/uri/*' 'lib/examples/idna/*' 'examples/inventory'`:
    **`21 / 21 PASS`** (including `idna/@bomb-bound` rejecting all **14 / 14**
    adversarial bomb classes inside a hard 16 MiB VM heap).
  - `tests/lib/idna/bench.sml` (`-O2 --count`): **`39,701,066` instructions**,
    `36,293,832` bytes, `1,435,488` objects.
  - Downstream `lib/uri` regression check (`lib/xml/*`, `lib/xlink/*`,
    `lib/xinclude/*`, `lib/css/*`, `lib/markdown/*`, `lib/sgml/*` +
    `examples/xml/feed.build`): **`58 / 58 PASS`** with zero changes to any
    downstream `.build` file.
- **Documentation (`M10`):**
  - `make docs`: **`36` generated pages** in `docs/lib/idna/`, **`21` updated
    pages** in `docs/lib/uri/`, updated `docs/lib/README.md` (`Area: XML and
    Web`).
  - Zero modifications to `lib/unicode`, `lib/compiler`, `rune.plan`,
    compiler host builds, or `tests/runner/libhosts.sml`.

