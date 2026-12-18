# Roadmap: Global Library Unification, Feature Parity, Module-Graph Hygiene & Security Hardening (`lib-refactor2`)

Since `lib-refactor1` ([lib-refactor1.md](lib-refactor1.md), completed 2026-12-09
across 73 libraries and ~310k LOC), Rune's `lib/` tree has expanded across
twenty-plus new library roadmaps -- YAML ([yaml.md](yaml.md)), TOML
([toml.md](toml.md)), INI ([ini.md](ini.md)), Markdown ([markdown.md](markdown.md)),
ASN.1 ([asn1.md](asn1.md)), SGML ([sgml.md](sgml.md)), HTML ([html.md](html.md)),
RELAX NG ([relaxng.md](relaxng.md)), IDNA ([idna.md](idna.md)), Archives
([zip.md](zip.md), [arj.md](arj.md), [lha.md](lha.md), [7zip.md](7zip.md),
[tar.md](tar.md)), Office packages ([ooxml.md](ooxml.md), [odf.md](odf.md)),
Networking & Security ([net.md](net.md), [pki.md](pki.md), [tls.md](tls.md),
[http.md](http.md)), Databases & Semantic Web ([sqlite.md](sqlite.md),
[rdf.md](rdf.md)), Arbitrary-Precision Reals ([realinf.md](realinf.md)), MathML
([mathml.md](mathml.md)), Audio & MIDI ([audio.md](audio.md), [flac.md](flac.md),
[midi.md](midi.md)), and Scheme (`lib/language/scheme`) -- to **111 non-generated
libraries** totaling **817,437 lines of Standard ML '97** (**619,039 LOC** across
104 in-scope libraries plus **198,398 LOC** across 7 out-of-scope trees).

A systematic global audit of every `library.build`, signature, and implementation
file across all 111 libraries uncovered **~9,500+ LOC of genuine in-scope
duplication**, **5 heavyweight module-graph tangles** (fan-out up to 32 `requires`
and live Tier-B to Tier-C inversions), **45+ dead or redundant `requires` edges**,
**significant API and feature-set drift across peer library families**, **several
`lib-refactor1` conventions and `D10` non-goals that no longer hold at 111
libraries**, **203 signature `Area:` mismatches**, and **32 concrete security,
conformance, DoS, and 31-bit portability bugs**:

- **Cross-cutting foundations now demanded across 10+ libraries each:**
  - **9 verbatim `*_pos.sml` clones (~1,700 LOC)** across `json`, `yaml`, `toml`,
    `ini`, `asn1`, `markdown`, `xml`, `sgml`, and `html` (while `css` has no
    positions/spans/limits at all, and 4 more clones wait in out-of-scope
    `compiler`, `haskell`, `prolog`, `scheme`).
  - **1,156 LOC of non-cryptographic checksums and fast hashes** (`Crc8`, `Crc16`,
    `Crc32`, `Crc64`, `Adler32`, private `Xxh32`/`Xxh64`) living inside 24.7k-LOC
    `lib/compress` (forcing `ogg` and `flac` to require all of `compress` solely
    for CRCs, while `bzip2.sml` and `arj_protect.sml` still duplicate CRCs!) and
    `Fnv1a`/`Murmur2` sitting inside cryptographic `lib/digest`.
  - **9 copies of atomic file writing (~375 LOC; 6 using non-portable `Posix.*`
    with 31-bit `SysWord.toInt` overflow bugs)** + **7 copies of `readFileBytes`
    (~120 LOC)** + **4 copies of chunked pull-stream buffers (~280 LOC)** across
    data formats and archive libraries, alongside `ArchiveIo`.
  - **71 of 72 (98.6%) spreadsheet formula built-ins duplicated (~1,000 LOC)**
    between `lib/ooxml/ooxml_formula.sml` (1,344 LOC, 0-based) and
    `lib/odf/odf_formula.sml` (1,089 LOC, 1-based).
- **Major cross-library overlaps & misplaced modules:**
  - `lib/encoding` (14,417 LOC) contains **two completely disjoint encoding
    engines** (`Encoding` + `shift_jis_data.sml` vs. `WhatwgEncoding` +
    `whatwg_*_data.sml`) sharing zero code and zero tables.
  - `lib/regex/regex_unicode_data.sml` (396 LOC) and
    `lib/font/font_ucd_tables.sml` (915 LOC) embed stale **Unicode 15.1.0** tables
    while `lib/unicode` and `lib/idna/idna_data.sml` are on **Unicode 18.0.0**
    (so `lib/regex` mixes 18.0 categories with 15.1 case-folding and blocks!),
    and `lib/font/font_bidi.sml` (978 LOC: UAX #9/#14/#24) has zero font
    dependencies.
  - `lib/opentype` and `lib/font` duplicate **~500 LOC** of OpenType
    `GDEF`/`GSUB`/`GPOS`/`kern`/Coverage/ClassDef table parsing; `lib/font/font_math.sml`
    (1,864 LOC) and `lib/mathml/mathml_layout.sml` (994 LOC) duplicate **~1,000 LOC**
    of OpenType `MATH` layout and Unicode Mathematical Alphanumeric mapping.
  - `lib/css` hardcodes `CssSelect`/`CssCascade` to `XmlCursor.cursor` and embeds
    SVG/MathML property registries, forcing `lib/html/html_select.sml` to copy
    **310 LOC** of selector matching (with a buggy `:lang()`) and leaving HTML
    with zero CSS Level 4 cascading.
  - `lib/asn1` drags `xml`, `entities`, `uri`, `idna`, `json`, and `regex` into
    every `pki -> tls -> quic -> http` consumer solely for XER/JER, and hosts
    RFC 7468 `Pem`; `lib/uri` hosts `Bcp47` language tags and reimplements
    IPv4/IPv6 validation separately from 0-dep `lib/net/addr`; `lib/crypto` hosts
    TLS 1.2/1.3 PRF/HKDF-Label and PKCS#12 KDF; `lib/tls` hosts QUIC packet
    crypto; `lib/zmtp` (and `lib/jupyter`) bypasses `lib/net` for IPv4-only Basis
    `INetSock` + `Socket.select` + wall-clock `Time.now ()`.
  - `lib/sqlite/sqlite_json1.sml` reimplements a **372-LOC JSON5 parser** and
    **RFC 7396 Merge Patch** despite requiring `lib/json`; `lib/ffi/marshal`
    duplicates `BinaryFloat` with non-portable `PackReal*` (causing 3 SML/NJ
    `HOST-ABSENT` deviations); `lib/test/runner/costs.sml` hand-rolls a buggy
    90-LOC JSON parser; `lib/ffi/model/located_json.sml` hand-rolls a 71-LOC JSON
    span scanner; `lib/compress` duplicates ~500 LOC between `deflate.sml` and
    `deflate_stream.sml`, ~180 LOC between `brotli.sml` and `deflate_huff.sml`,
    and ~180 LOC of PNG row filters vs. `lib/png/png_filter.sml`.
- **API, naming & feature-set asymmetries:**
  - `lib/collections` mixes `numItems`/`size`/`count`/`length`, `remove`/`delete`,
    `create`/`new`, `contents`/`toVector`, and inverts `InternTable.lookup`
    (`option`) vs. `OrdMap.lookup`/`HashTable.lookup` (`NotFound`); `Hex` has
    inverted `string`/`Word8Vector` polarity vs. `Base64`; `HMAC` is `string`-only
    and non-streaming; `Special.sinc` (normalized) silently clashes with
    `RealInf.sinc` (unnormalized, `sincPi` normalized); `structure History` /
    `signature HISTORY` collide between `lib/terminal` and `lib/test/runner`;
    `FdSolver` vs. `Simplex` flip `(coeff * var)` vs. `(var * coeff)`, `rel`
    casing, and `restore` exceptions.
  - Peer families have concrete feature gaps: `xml`/`html`/`css` lack lossless
    CST `*Doc` editors; 5 `*Cursor` modules claim "O(1) Huet zipper" while
    re-walking from root; `MdStream`/`SgmlStream` push decoders buffer whole
    inputs; `yaml`/`toml`/`asn1` lack structural diff/patch; `png`/`jpeg`/`tiff`
    lack `*File` I/O, lossless surgical `updateMetadata`, and O(1) streaming
    matching `wav`/`flac`, and `image` lacks `ImageResample` matching
    `AudioResample`.
- **32 live security, conformance, DoS, and 31-bit portability bugs** (including
  hardcoded AES-CTR nonce reuse in `zip`, AES-GCM IV reuse and decompression-bomb
  bypass in `odf`, non-CSPRNG salt/IV in `7z`, unauthenticated QUIC migration
  hijack and RFC 9001 HP-key rotation bug, WebPKI `anyExtendedKeyUsage` bypass
  and dead `fetchCrl`/`fetchOcsp` / broken `HardFail` in `pki`, SSRF redirect
  bypass in `rdf/http`, static-file symlink escape and streaming `maxBodySize`
  bypass in `http`, deterministic RSA blinding and unknown-transform passthrough
  in `xmldsig`, 32-bit FLAC encoder silent corruption, `WavStream` 4 GiB `ds64`
  DoS, `Ogg` multiplexed stream corruption, 5/6 unenforced `HtmlConfig.limits`
  and O(N^2) `HtmlTokenizer`, infinite recursion in `OoxmlMath.fromMathml`, and
  10+ 31-bit `Int` overflows).

Written on 2026-12-18 in the `create_libraries_branch` worktree on top of
`4762c38653` (branch `libraries`). All fourteen architectural decisions
(`D1`-`D14`) were reviewed and approved during the 2026-12-18 `/grill-me` design
review.

What it rests on:

- **The codebase.** Complete global scan of all 111 non-generated
  `lib/**/library.build` trees (619,039 LOC in-scope + 198,398 LOC out-of-scope),
  six parallel cluster audits across every signature and implementation file,
  [libhosts.sml](../../../tests/runner/libhosts.sml),
  [exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [Makefile](../../../Makefile), [AGENTS.md](../../../AGENTS.md),
  [docs/lib/README.md](../../lib/README.md), and [lib-refactor1.md](lib-refactor1.md).
- **Exact out-of-scope consumer surface map.** Symbol-level scan of `lib/compiler`,
  `lib/language/{c,cpp,haskell,prolog,scheme}`, and `src/` identifying every
  in-scope library symbol they call so mechanical callsite updates stay minimal
  and surgical.
- **Compiler & `runedoc` signature verification.** Every new foundational library
  (`lib/source`, `lib/checksum`, `lib/io`, `lib/formula`) and 14 core-delta
  signatures below (25 signatures total) were materialized in scratch and verified
  against `RUNE_LINT=2 bin/rune --basis-check`, `bin/runedoc --lint` (0
  diagnostics), `bin/runedoc --out`, and `RUNE_LINT=2 bin/rune --typecheck-only`
  across all 20 generated signature example programs.

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([lib-refactor2.md](lib-refactor2.md): 111-library global audit, `D1`-`D14`, critical review of `lib-refactor1` + non-goals, 32 bug catalog, 25 compiler- & `runedoc`-verified SML '97 signatures, 16-area taxonomy, `lib-refactor3` deferred inventory) | `4762c38653` | done 2026-12-18 |
| M1 | Baseline `bin/runevm --count` capture + 3 new Tier-A foundations (`lib/source`, `lib/checksum`, `lib/io`) registered in `libhosts.sml` (6-host portable) & `Makefile` | M0 | planned |
| M2 | Core foundation API normalization & `lib-refactor1` `D10` reversals (`lib/collections` naming + `PriorityQueue` + O(1) `LruCache` + linear `Glob`; `lib/binary` `Hex`/`Base64` alignment + `Word64`/`Word8Array` getters + `ByteReader` + `BitReader`/`BitWriter` + `Pem` + `Leb128`; `lib/digest` pure-crypto + `Word8Vector`/streaming `HMAC` + `ConstantTime` 63-bit fix; `lib/crypto` `CryptoError`/`hash_alg`) + minimal mechanical callsite updates in `lib/compiler`/`lib/language/*`/`src/` | M1 | planned |
| M3 | Unicode 18.0.0 UCD unification & `lib/encoding` merge (`tools/generate/unicode*.sml` -> `Bidi`/`LineBreak`/`Script`/`Joining`/`Blocks`/`PairedBracket`/`Mirroring`/`CaseFold.equivClass` + `Bcp47` in sealed `lib/unicode`; delete stale 15.1.0 tables in `regex`/`font` and `idna` duplicates; merge `Encoding` + `WhatwgEncoding` onto one shared core + `Encoding.bomBytes`) | M2 | planned |
| M4 | Module-graph surgery, 5 sub-library splits & Tier-A promotions (`lib/asn1/{xer,jer}`, `lib/json/path`, `lib/markdown/frontmatter` restoring core `markdown` to Tier A, `lib/svg/draw`, `lib/pdf/{draw,xmp}`, `lib/odf/package`, `ImageProbe`, Tier-A `lib/idna` + `lib/uri` over `net/addr`, prune 45+ dead/redundant `requires`, modernize 7 legacy `libraries` + 9 unsealed `exports` build files) | M1, M2, M3 | planned |
| M5 | Data Formats unification & full parity (`json`, `json/path`, `yaml`, `toml`, `ini`, `asn1*`, `markdown*`): `lib/source` + `lib/io`, uniform `*Config`/`*Stream`/`*Path`/`diff_stats`/`encode`/`writeFile`, RFC 6901 `JsonPointer` reuse, upgrade 5 fake cursors to genuine O(1) Huet zippers, incremental `MdStream`, structural `YamlPatch`/`TomlPatch`/`Asn1Patch`, `MdDoc.updateJsonFrontmatter`, and bug fixes | M1, M2, M3, M4 | planned |
| M6 | Markup & CSS unification (`xml`, `sgml`, `html`, `css`, `xlink`, `xinclude`): `DOM_TREE` + `CssSelectFn`/`CssCascadeFn` (moving SVG/MathML registries out of `css`, deleting 310 LOC in `html_select.sml`, enabling Level 4 HTML cascading), `XmlDoc`/`HtmlDoc`/`CssDoc` + `CssPos`/`CssConfig`/`CssStream`/`CssCursor`/`CssBuild`, shared Glushkov DFA (`xml`/`sgml`), incremental `SgmlStream.push_decoder`, and full `lib/html` limits/`CharBuf`/encoding bug fixes | M1, M2, M3, M4, M5 | planned |
| M7 | Compression & Archives unification (`compress`, `archive`, `zip`, `arj`, `lha`, `7z`, `tar`): CRCs/Adler32/xxHash -> `lib/checksum`, `ArchiveIo` -> `lib/io`, unified `ArchiveFs`/`ArchiveLimits`/`ArchivePretty`/`issue_severity`, `deflate`/`deflate_stream` + `brotli`/`DeflateHuff` + `bzip2`/`arj_protect` CRC + `tar` Base64 dedup, 5-format parity (`ZipEditor`, `writeToOutstream`), and critical crypto/security/31-bit fixes (`zip` AES-CTR CSPRNG, `7z` CSPRNG & 64-bit KDF, `archive` short-read/DEL/root) | M1, M2, M4 | planned |
| M8 | Office & PDF consolidation (`lib/formula`, `opc`, `ooxml`, `odf/package`, `odf`, `pdf`, `pdf/draw`, `pdf/xmp`): shared `lib/formula` (~1,000 LOC dedup), `ImageProbe`, `OoxmlXlsxStream`/`OdfOdsStream` parity, `Pdf` file I/O + `toPretty`, `odf` AES-GCM IV reuse & decompression-bomb fixes, `OoxmlMath.fromMathml` recursion fix, `OdfMath`/`PdfXmp` cleanup | M1, M2, M4, M6, M7 | planned |
| M9 | Media, Fonts, Graphics & MathML unification (`image`, `png`, `jpeg`, `tiff`, `exif`, `icc`, `audio`, `riff`, `ogg`, `wav`, `flac`, `midi`, `opentype`, `font`, `mathml`, `geom2d`, `geom3d`, `draw`, `svg*`, `plot`): OpenType `GDEF`/`GSUB`/`GPOS`/`kern` into `lib/opentype`, unified OpenType `MATH` layout + Math Alphanumerics (`font`/`mathml`), `ImageResample` + `Png`/`Jpeg`/`Tiff` `*File`/`updateMetadata`/`*Stream`, `Predictor`/`Png` filter dedup, `AudioResample` -> `Special.{besselI0,sincPi}`, scoped `withBuffer`, dead `FontBook.t` removal, `Geom2d`/`Geom3d`/`plot3d` parity, and FLAC/WavStream/Ogg/Audio/Midi/FontRaster bug fixes | M1, M2, M3, M4, M6 | planned |
| M10 | Networking, Security & Protocols unification (`crypto`, `pki`, `xmldsig`, `net/addr`, `net`, `net/sim`, `tls`, `quic`, `http`, `zmtp`, `jupyter`, `lsp`, `dap`, `jsonrpc`, `midi/net`, `rdf/http`): migrate `zmtp`/`jupyter` onto `lib/net`, relocate TLS/PKCS#12 KDFs & QUIC packet crypto, `XmlDsig` onto `lib/pki` types, `Quic.toStream`/`Tls.write`/`Pki.verifyTlsServer`/`MediaType`, `LspUri`/`Http`/`PkiHost` -> `Uri`/`HostPort`/`IpAddr`, and all 15+ security/conformance fixes | M1, M2, M3, M4, M5 | planned |
| M11 | Math, RealInf, Solvers, XML/RDF, SQLite, Test & FFI unification: `sinc`/`sincPi`, `LinAlg`/`BallLinAlg`, `FdSolver`/`Simplex`, `History` -> `PromptHistory`/`TestHistory`, `sqlite` (`JsonConfig.json5`, `JsonPatch`, `Glob`, `BinarySearch`, `UnicodeCaseFold`, `BinaryFloat`), `rdf` (`XdmDecimal`, `UnicodeCaseFold`, codepoint `SUBSTR`, `StringMap`), `xpath_fo`/`xdm` cleanup, `ffi/marshal` -> `BinaryFloat` (0 SML/NJ deviations!), `ffi/model` -> `JsonDoc`/`StringSet`, `test/runner` -> `Json`/`Glob`, `test/unit` -> `Glob`, `terminal` -> `ListSort`/`StringSet` | M1, M2, M3, M4, M5, M6 | planned |
| M12 | Deterministic before/after `bin/runevm --count` performance audit & tuning + 16 MiB bomb-bound DoS proofs (`html`, `wav`, `odf`, `quic`, `http`, `io`, `checksum`, `source`) | M5, M6, M7, M8, M9, M10, M11 | planned |
| M13 | 16-area `docs/lib/README.md` taxonomy, 203 signature `Area:` headers, `Makefile` `DOCS_OVERVIEW` ordering, `AGENTS.md`/`libhosts.sml`/`exampleprojects.sml`, full verification gates (`make docs`, `make check-docs`, `make test-lib`, `make test-lib-hosts`, `make test-rprolog`, `make test-rscheme`, `make rhc quick`, all `*conf`, `cross/@examples`, `scenarios/install/rbc`), and `## Outcome` | M12 | planned |

Parallelism in the DAG:

```mermaid
flowchart TD
  M0["M0: Roadmap and verified signatures"]
  M1["M1: lib/source, lib/checksum, lib/io + --count baseline"]
  M2["M2: collections/binary/digest/crypto API normalization"]
  M3["M3: Unicode 18.0 UCD + Bcp47 + lib/encoding merge"]
  M4["M4: 5 sub-library splits, Tier-A promotions, requires cleanup"]
  M5["M5: Data Formats parity, Huet zippers, patch, MdStream"]
  M6["M6: Markup/CSS DOM_TREE, XmlDoc/HtmlDoc/CssDoc, Html fixes"]
  M7["M7: Compress/Archives parity and crypto/security fixes"]
  M8["M8: lib/formula, Office/ODF/PDF parity and security fixes"]
  M9["M9: Media/Fonts/OpenType/MATH/ImageStream/ImageResample"]
  M10["M10: Net/TLS/QUIC/HTTP/PKI/XmlDsig/ZMTP and security fixes"]
  M11["M11: Math/RealInf/Solvers/SQLite/RDF/Test/FFI unification"]
  M12["M12: --count perf audit and 16 MiB DoS bomb proofs"]
  M13["M13: 16-area taxonomy, 6-host/conformance gates and Outcome"]

  M0 --> M1
  M1 --> M2
  M2 --> M3
  M3 --> M4
  M4 --> M5
  M5 --> M6
  M4 --> M7
  M6 --> M8
  M7 --> M8
  M6 --> M9
  M5 --> M10
  M6 --> M11
  M5 --> M12
  M6 --> M12
  M7 --> M12
  M8 --> M12
  M9 --> M12
  M10 --> M12
  M11 --> M12
  M12 --> M13
```

---

## Architectural Decisions (`D1`-`D14`)

### D1: Scope, Out-of-Scope Boundary & Clean API Policy
- **Out-of-scope for internal refactoring** (to prevent merge conflicts with
  concurrent compiler, language-frontend, and tool work, and cataloged in full
  for the next roadmap in [Phase 3 (`lib-refactor3`): Deferred Out-of-Scope Adoption Inventory](#phase-3-lib-refactor3-deferred-out-of-scope-adoption-inventory)):
  - `lib/basis` (governed by the Standard ML '97 Basis Specification)
  - `lib/compiler` (internal refactors deferred to `lib-refactor3`)
  - `lib/language/*` (`c`, `cpp`, `haskell`, `prolog`, `scheme` -- internal
    refactors deferred to `lib-refactor3`)
  - `src/` (internal refactors deferred to `lib-refactor3`)
- **Clean breaking APIs everywhere (Research Compiler Policy):** Rune has no
  external users outside this repository. Rather than preserving awkward legacy
  compatibility aliases across `lib/collections`, `lib/binary`, `lib/digest`,
  `lib/terminal`, `lib/test/runner`, `lib/svg`, etc., **`lib-refactor2` cleans up
  public APIs directly everywhere in `lib/`**, allowing **only minimal, purely
  mechanical callsite and build-flag updates** in `lib/compiler`, `lib/language/*`,
  and `src/` where an in-scope symbol is renamed or moved (e.g., `Hex.fromBytes`
  -> `Hex.encodeString`, `OrdSet.delete` -> `OrdSet.remove`, `History` ->
  `PromptHistory`/`TestHistory`, `--library svg/draw` in `src/doc/docartifacts.sml`,
  `--library net --library net/addr` in `src/kernel`). No internal code in those
  frozen trees is refactored until `lib-refactor3`.
- **Explicitly in-scope:** All 104 other libraries under `lib/`, `tests/lib/`,
  `examples/`, `tests/runner/`, `Makefile`, `AGENTS.md`, `docs/lib/`, and
  `tools/generate/unicode*.sml` (specifically for generating complete Unicode
  18.0.0 UCD tables into `lib/unicode`).

### D2: Four New Cohesive Foundational Libraries
1. **`lib/source` (0 deps, 6-host Tier A):** `SourcePos :> SOURCE_POS` provides
   canonical `pos` (`IntInf.int` `byteOffset` for 31-bit safety + `bitOffset` +
   1-based `line`/`column`), `span`, `'cat diagnostic`, `start`, `emptySpan`,
   `atByte`, `byteRange`, `spanAt`, `spanBetween`, `formatPos`, `formatSpan`,
   `extractLine`, `formatDiagnostic`, `formatDiagnosticWithSource`, and
   `formatHexDump`. Eliminates all 9 verbatim `*_pos.sml` clones (~1,700 LOC),
   equips `lib/css` with structured diagnostics, and prepares `lib-refactor3` to
   unify `compiler`, `haskell`, `prolog`, and `scheme` (13 consumers total).
2. **`lib/checksum` (0 deps, 6-host Tier A):** Consolidates all non-cryptographic
   checksums and fast hashes under uniform `CHECKSUM` / `CRC32` / `XXHASH` /
   `FNV1A` / `MURMUR2` signatures: `Crc8`, `Crc16Ibm`, `Crc16Ccitt`,
   `Crc16Buypass`, `Crc32` (with `combine`), `Crc32Ogg`, `Crc32Bzip2`, `Crc64Xz`,
   `Adler32`, `Xxh32`, `Xxh64` (extracted from `lib/compress`), plus `Fnv1a` and
   `Murmur2` (moved out of `lib/digest`). Cuts 24.7k-LOC `lib/compress` out of
   `lib/ogg` and `lib/flac`, deletes CRC duplicates in `bzip2.sml` and
   `arj_protect.sml`, and makes `lib/digest` strictly cryptographic.
3. **`lib/io` (`requires binary`, 6-host Tier A):** Promotes generic I/O out of
   `lib/archive` (`ArchiveIo`) and unifies 9 ad-hoc atomic writers + 7 file
   readers + 4 pull-stream chunk buffers into four cohesive modules: `ByteSource`
   (fixing `concatSources` short-read bug), `ByteSink`, `FileIo` (portable
   Basis-only bounded reads and sibling-temp atomic replacement without
   non-portable `Posix.*` or 31-bit `pidToWord` overflow), and `PullBuf`
   (1-byte-chunk-invariant pull buffer with `maxBytes` cap).
4. **`lib/formula` (`requires collections unicode calendar math`, Tier C):**
   Unifies the spreadsheet formula AST, value model, coercion rules, cell/range
   addressing (canonical 0-based `col`/`row`), relative shifting, date-serial
   conversion (`EpochExcel1900`, `EpochExcel1904`, `EpochNullDate`), and 88+
   built-in functions parameterized over `dialect = ExcelA1 | OpenFormula`,
   eliminating ~1,000 LOC of 98.6% overlap between `lib/ooxml/ooxml_formula.sml`
   and `lib/odf/odf_formula.sml`.

### D3: Module-Graph Surgery, 5 Sub-Library Splits & Misplaced Module Relocations
- **Five heavyweight sub-library splits:**
  1. **`lib/asn1/xer`** (`requires asn1 xml`) & **`lib/asn1/jer`** (`requires
     asn1 json`) split out of `lib/asn1`, severing `xml`, `entities`, `uri`,
     `idna`, `json`, and `regex` from `pki -> tls -> quic -> http` and
     `opc`/`xmldsig`.
  2. **`lib/svg/draw`**, **`lib/pdf/draw`**, and **`lib/pdf/xmp`** split out of
     `lib/svg` and `lib/pdf`, cutting `lib/svg` from 19 to ~9 `requires` and
     eliminating Tier-B -> Tier-C (`font`/`draw`/`rdf`) tier contamination
     (`src/doc/docartifacts.sml` updated mechanically with `--library svg/draw`).
  3. **`lib/odf/package`** split out of 32-`requires` `lib/odf` (`OdfPackage`,
     `OdfCrypto`, `OdfSig`, `OdfMeta`, Flat XML), giving exact architectural
     symmetry with `lib/opc` beneath `lib/ooxml`.
  4. **`lib/markdown/frontmatter`** (YAML/TOML/JSON frontmatter CST bridges,
     including new `MdDoc.updateJsonFrontmatter`) split out of `lib/markdown`,
     restoring core `lib/markdown` to 6-host Tier-A portability (`libhosts.sml`).
  5. **`lib/json/path`** (RFC 9535 `JsonPath`, `requires json regex`) split out
     of `lib/json`, removing `lib/regex` from `json`, `jsonrpc`, `lsp`, `dap`,
     `jupyter`, `yaml`, `toml`, `ini`, and `http`.
  *(Keep `PlotCalendar` inside `lib/plot`; `plot` is already a high-level Tier-C
  visualization library.)*
- **Relocation of misplaced modules:**
  - `Pem` (RFC 7468): `lib/asn1` -> `lib/binary` (0 deps, Tier A).
  - `Bcp47` (RFC 5646/4647): `lib/uri` -> `lib/unicode` (0 deps, Tier A; drops
    `css -> uri`!).
  - `Bidi`, `LineBreak`, `Script` (UAX #9/#14/#24 from `font_bidi.sml`):
    `lib/font` -> `lib/unicode` (demand-loaded, Tier A).
  - TLS 1.2 PRF & TLS 1.3 `HKDF-Expand-Label`/`Derive-Secret`: `lib/crypto` ->
    `lib/tls`; PKCS#12 KDF: `lib/crypto` -> `lib/pki` (drops `lib/crypto`'s sole
    `unicode` dependency!).
  - QUIC Initial/Retry/packet-protection crypto (`tls_quic.sml:154-279`):
    `lib/tls` -> `lib/quic`.
  - `CssSelectFn` & `CssCascadeFn`: functorize `lib/css` over `DOM_TREE`, move
    `svgRegistry` -> `lib/svg` and `mathmlRegistry` -> `lib/mathml`, drop `xml`
    and `uri` from core `lib/css`, delete 310 LOC duplicated in `html_select.sml`,
    and unlock full CSS Level 4 cascading on `Html.document`.
  - `ImageProbe`: lightweight ~60-LOC codec-free PNG IHDR / JPEG SOF / TIFF IFD
    dimension prober in `lib/image`, dropping `png`, `jpeg`, and `tiff` from
    both `lib/ooxml` and `lib/odf`.
- **Build-file hygiene:** Prune all **45+ dead and redundant `requires`** across
  32 libraries, convert the **7 legacy `libraries ... end`** files (`ffi/model`,
  `ffi/runtime`, `ffi/win32/{model,mock,sdldriver,native}`, `sdl`) to
  `requires ... end`, and add explicit `exports (...)` headers to all **9
  unsealed libraries** (those 7 plus `ffi/win32/common` and `unicode`).

### D4: Unicode 18.0.0 UCD Unification & `lib/encoding` Internal Merge
- Upgrade `tools/generate/unicode*.sml` so sealed `lib/unicode` (0 deps, 6-host
  Tier A) is the single Unicode 18.0.0 UCD source for `CodePoint`, `CaseFold`
  (adding `equivClass : int -> int list` for `/i` range expansion), `Bidi`
  (UAX #9 + `Bidi_Class` + `Paired_Bracket` + `Mirroring`), `LineBreak`
  (UAX #14 + `Line_Break`), `Script` (UAX #24 + `Script` + `Joining_Type` +
  `Blocks`), and `Bcp47`. Delete stale Unicode 15.1.0 `lib/regex/regex_unicode_data.sml`
  (396 LOC) and `lib/font/font_ucd_tables.sml` (915 LOC), move `lib/font/font_bidi.sml`
  (978 LOC), and delete duplicate `Bidi_Class`/`Joining_Type`/`Script` tables in
  `lib/idna/idna_data.sml`.
- Merge `Encoding` (`encoding.sml` + `shift_jis_data.sml`) and `WhatwgEncoding`
  (`whatwg_encoding.sml` + `whatwg_*_data.sml`) inside `lib/encoding` onto **one
  shared table and streaming decoder/encoder core**, exposing unified `scheme`,
  `error_mode = Strict | Replace`, `encode_error_mode`, IANA `fromName` alongside
  WHATWG `fromWhatwgLabel` (~215 aliases) and `decodeWithBom`, plus
  `Encoding.bomBytes` (deleting 5 duplicate BOM byte tables).

### D5: Core Foundations API Normalization & `lib-refactor1` `D10` Reversals
- **`lib/collections` full naming normalization (0 deps, 6-host Tier A):**
  - Cardinality: **`size`** on unordered/keyed containers (`OrdMap`, `OrdSet`,
    `HashTable`, `InternTable`, `PriorityQueue`, `LruCache`); **`length`** on
    ordered sequences (`DynArray`, `CharBuf`, `Queue`).
  - Deletion: **`remove`** everywhere (replacing `OrdSet.delete`).
  - Lookup polarity: **`find`** always returns `'a option`; **`lookup`** always
    raises `NotFound` (fixing `InternTable.lookup` -> `find` + raising `lookup`).
  - Construction & conversions: **`new`** everywhere (replacing `HashTable.create`
    and `InternTable.create`); **`toList`/`fromList`** everywhere (with `OrdMap`
    offering `toList : 'a map -> (key * 'a) list`, `keys`, `values`);
    `CharBuf.toString` (matching `ByteBuf.toVector`); `reserve` = extra capacity
    vs. `ensure` = total minimum capacity consistently.
  - Missing basics added: `OrdSet.{first,last,equal,compare,disjoint,exists,all}`,
    `OrdMap.{equal,collate,exists,all}`, `DynArray.{fromList,fromVector,appi,foldli,foldr,peek}`,
    `CharBuf.{isEmpty,sub,truncate,toString}`.
  - **Three `D10` reversals added to `lib/collections`:** `PriorityQueue` (binary
    min-heap replacing 3 heaps in `Graph`, `lib/net/loop.sml`, `sqlite_exec.sml`),
    O(1) bounded `LruCacheFn` (replacing O(n) list scans in `font_raster.sml` and
    `time_zone.sml`), and linear-time `Glob` (replacing exponential
    `test/unit/filter.sml` and duplicates in `test/runner/expectations.sml` and
    `sqlite`).
- **`lib/binary` normalization & extensions (0 deps, 6-host Tier A):**
  - Align `Hex` with `Base64`: `encode`/`encodeUpper`/`decode` primary on
    `Word8Vector.vector`; `encodeString`/`encodeStringUpper`/`decodeString` on
    `string` (eliminating inverted `Hex.fromBytes`/`toBytes`).
  - Add `Word64.word` integer codecs (`getU64LEW`/`BEW`, `setU64LEW`/`BEW`,
    `pushU64LEW`/`BEW`), `Word8Array.array` getters (`get*Arr`, `getF*Arr`),
    complete `Binary.order`-parameterized sets, `ByteReader` cursor, `Leb128`,
    `Pem` (relocated from `asn1`), plain MSB/LSB `BitReader`/`BitWriter` (for
    `flac`, `asn1` PER, plain `compress` codecs -- keeping DEFLATE/JPEG/CCITT/Zstd
    FSE hot bit-pumps local), and align `ByteBuf` with `CharBuf` (`isEmpty`,
    `truncate`, `toString`, `toSlice`, `pushFourcc`, `pushArraySlice`).
- **`lib/digest` & `lib/crypto`:**
  - `lib/digest` (0 deps, Tier A) becomes purely cryptographic (`Fnv1a`/`Murmur2`
    moved to `lib/checksum`); `HMAC` becomes `Word8Vector.vector`-primary with
    incremental streaming `init`/`updateSlice`/`update`/`finish` (plus
    `macString`), deleting `zip_crypto.sml`'s manual HMAC and eliminating
    `Byte.bytesToString` bouncing across 8 libraries; remove redundant
    `HmacFn.equal` (use `ConstantTime.equal`); unify `PBKDF2`/`HKDF`/`BLAKE2`/`XOF`
    parameter exceptions (`Domain`/`Size`, never `Fail`); fix
    `ConstantTime.isZeroInt`/`isNonZeroInt` 63-bit truncation.
  - `lib/crypto` unifies its 3 duplicate `hash_alg` datatypes (`Rsa`/`Ec`/`Kdf`)
    into one `CryptoHash.alg` and its 6 separate `{code, message}` exceptions
    into a single `CryptoError`.

### D6: Data Formats & Markup Full Feature-Set & API Parity
- **API & infrastructure unification across all 10 libraries (`json`, `yaml`,
  `toml`, `ini`, `asn1`, `markdown`, `xml`, `sgml`, `html`, `css`):**
  - Adopt `SourcePos` (`lib/source`) and `FileIo`/`PullBuf` (`lib/io`) everywhere
    (eliminating 9 `*_pos.sml`, 9 atomic writes, 7 `readFileBytes`, and 5 BOM
    tables; adding `writeFile` to `xml`/`html` and `toBytes` to `html`).
  - Eliminate `Json.Syntax` and `Json.encode` `Domain` split -> single
    `JsonPos.JsonError` + `JsonConfig.defaultEmit`; rename `Ini.toString*` ->
    `Ini.encode*`; unify `Asn1Config` (`withSourceName`, `*Of`), `Asn1Stream`
    (`(event * span)`, `Word8VectorSlice.slice`, `toList`), `Asn1Doc` (curried
    `writeFile`/`updateFile`, `parseBytes`), `Asn1Cursor` (`parent`/`root`/
    `current`/`downIndex`), `Asn1.pretty width`, `SgmlDoc` (tupled `(doc, ...)`),
    `SgmlCursor` (`findById (doc, id)` + 10 XPath axes), `SgmlPath`
    (`get`/`getAll`/`exists`), and uniform `diff_stats` schema across all `*Doc`
    modules; align `JsonCursor.insertAfter*` focus semantics (keep focus on
    original node like all 7 peers) and `HtmlCursor` error behavior.
  - Deduplicate RFC 6901 `~0`/`~1` JSON Pointer logic in `yaml`/`toml`/`ini` by
    calling `JsonPointer` (`lib/json`), and share `XmlDtd`'s Brueggemann-Klein
    Glushkov DFA with `SgmlModel` (~125 LOC).
- **Full feature-set parity closed:**
  - Add **`XmlDoc`**, **`HtmlDoc`**, and **`CssDoc`** lossless minimal-diff CST
    editors (plus `MdDoc.updateJsonFrontmatter` in `lib/markdown/frontmatter`).
  - Add **`CssPos`**, **`CssConfig`** (with DoS limits), **`CssStream`**,
    **`CssCursor`**, **`CssBuild`**, and full Level 4 CSS cascading over
    `Html.document` via `CssCascadeFn`.
  - Upgrade **`JsonCursor`**, **`TomlCursor`**, **`Asn1Cursor`**,
    **`Asn1SchemaCursor`**, and **`MdCursor`** from path-re-walking wrappers to
    genuine O(1) Huet zippers (also fixing `MdCursor`'s stale `SectionFocus`
    bounds).
  - Make **`SgmlStream.push_decoder`** and **`MdStream`** (both push and pull)
    genuinely bounded-memory incremental without breaking cross-chunk links,
    footnotes, or frontmatter.
  - Add structural diff/patch modules (**`YamlPatch`**, **`TomlPatch`**,
    **`Asn1Patch`**) matching `JsonPatch` and `Ini.diff`/`merge`.
  - Fix all `lib/html` DoS & conformance defects (enforce all 6 `HtmlConfig.limits`,
    replace O(N^2) `HtmlTokenizer` string concat with `CharBuf`, fix
    `HtmlTree.addError` and `HtmlStream.writerToBinStream` / `escapeAttr`).

### D7: Compression, Archives & Office/PDF Parity & Consolidation
- **`lib/archive` & all 5 archive formats (`zip`, `arj`, `lha`, `7z`, `tar`):**
  - Replace `ArchiveIo` with `lib/io` (`ByteSource`, `ByteSink`, `FileIo`,
    `PullBuf`), deleting ~280 LOC of 4 pull-buffer clones.
  - Promote `hardlink_extract_policy`, `special_file_policy`, `hardlinksCreated`
    (fixing `TarFs` forked `extract_report` and `ArjFs` miscounting),
    `checkExisting`, `createHardlinkSafe`, `issue_severity`, `ArchiveLimits`, and
    `ArchivePretty` listing helpers (~430 LOC) into `lib/archive`.
  - Close 5-format parity gaps: add `updateBytes`, `freshenBytes`, and
    `stripPaths` to `ZipEditor`; add `writeToOutstream` to `ZipStream`,
    `ArjStream`, and `LhaStream`; unify `ArjCrypto.CryptoError` to `{code,
    message}`; align `openVolumes`, passwords, and atomic/reproducible `packPaths`
    across all 5 formats.
- **`lib/compress` internal deduplication:**
  - Move `Crc8`/`16`/`32`/`64`/`Adler32`/`Xxh32`/`Xxh64` to `lib/checksum`,
    delete `bzip2.sml`'s duplicate CRC-32 and `arj_protect.sml`'s duplicate
    CRC-16, and replace `tar_format.sml`'s 46-LOC private Base64 with `Base64`.
  - Deduplicate `deflate.sml` vs. `deflate_stream.sml` (~500 LOC) and
    `brotli.sml` vs. `deflate_huff.sml` (~180 LOC); adopt `BitReader`/`BitWriter`
    in plain bitstreams (`bzip2`, `lzh`, `arj_lz`, `lzw`) and `Binary.get*Arr` in
    9 files; update stale `compress/README.md` (adding `Brotli`).
- **Office & PDF (`opc`, `ooxml`, `odf/package`, `odf`, `pdf`, `pdf/draw`, `pdf/xmp`):**
  - Wire `OoxmlFormula` and `OdfFormula` onto shared `lib/formula` (~1,000 LOC
    deduplicated, canonical 0-based coordinates); adopt `ImageProbe` (dropping
    `png`/`jpeg`/`tiff` from both `ooxml` and `odf`); align `OoxmlXlsxStream` and
    `OdfOdsStream` (`foldRows` + `sheet_writer`); remove `OdfMath`'s redundant
    19-constructor wrapper over `MathmlTypes`; unify `PdfXmp`'s duplicate
    xpacket wrapper; add `Pdf` file I/O (`openFile`/`writeFile`/`writeAtomic` via
    `lib/io`) and `Pdf.toPretty`. *(Full PDF encryption & PAdES CMS digital
    signatures remain out-of-scope for a dedicated feature roadmap.)*

### D8: Media, Graphics, Fonts & MathML Parity & Consolidation
- **OpenType & MATH typesetting unification (~1,500 LOC eliminated):**
  - Consolidate ~500 LOC of duplicated OpenType `GDEF`, `GSUB`, `GPOS`, `kern`,
    `Coverage`, `ClassDef`, `ScriptList`/`FeatureList`/`LookupList`, and
    `ValueRecord` parsing into `lib/opentype` (deleting duplicates from
    `font_ot_tables.sml`, `font_shape.sml`, and `opentype_math.sml`, fixing
    silent `u32` truncation at `>= 2^30`).
  - Consolidate ~1,000 LOC of duplicated OpenType `MATH` typesetting and Unicode
    Mathematical Alphanumeric Symbols mapping between `lib/font/font_math.sml`
    and `lib/mathml/mathml_layout.sml` onto one shared `MATH` typesetting core
    and box model (`FontMath`), eliminating `MathmlDraw.toFontMathBox` conversion
    overhead.
- **Image <-> Audio parity & cleanup:**
  - Add **`ImageResample`** (box/bilinear/bicubic/Mitchell-Netravali/Lanczos3 in
    linear light with premultiplied alpha) to `lib/image` matching `AudioResample`.
  - Add **`*File` I/O** (via `lib/io`), **lossless surgical `updateMetadata`**
    (Exif/ICC/tEXt/iTXt/XMP chunks without re-encoding pixels), and **O(1)
    scanline/strip streaming codecs (`PngStream`, `JpegStream`, `TiffStream`)**
    to `lib/png`, `lib/jpeg`, and `lib/tiff` matching `Wav`/`WavStream` and
    `Flac`/`FlacStream`!
  - Wire `AudioResample` (`lib/audio`) onto `lib/math` (`Special.besselI0` and
    `Special.sincPi`, both Tier-C `RuneOnly`), deleting inaccurate local copies.
  - Fix fake `Image.Buffer.freeze` / `Audio.Buffer.freeze` via callback-scoped
    `withBuffer` (plus honest `snapshot`), unify `Png` row filters with
    `Compress.Predictor` (~180 LOC), adopt `Binary.order` in `Exif`/`Tiff`,
    `Icc.cicp_info` in `Png`, `Riff.info` in `MidiRiff`, align `Jpeg.decode*` /
    `WavStream` vs. `FlacStream` / `MidiSmf`, unify `fill_rule` and pixel `rect`,
    remove the unused `FontBook.t` parameter from `DrawRaster`/`Draw3d`, align
    `Geom2d`/`Geom3d` naming, and add `plot3d` `with*Lim3d`/`withSubtitle3d`/
    `withLegend3d`.

### D9: Networking, URI, Security & Protocol Stack Unification
- **Tier-A `lib/idna` + `lib/uri` over `lib/net/addr`:**
  - Promote pure-SML `lib/idna` and `lib/uri` to **6-host Tier A**
    (`libhosts.sml`), eliminating the Tier-B -> Tier-C inversion across all
    XML/Web/SVG/PDF libraries.
  - Wire `lib/uri` onto `lib/net/addr` (`IpAddr.t`, deleting 83 LOC of duplicate
    IPv4/IPv6 parsing in `uri.sml`) and add `Uri.resolveSchemeless` (deleting
    140 LOC of verbatim clones in `xlink.sml` and `xinclude.sml`).
  - Wire `LspUri`, `HttpBody`, `HttpClient`/`HttpTypes`/`HttpCookie`, and
    `PkiHost` onto `Uri`/`HostPort`/`IpAddr` (deleting ~270 LOC of duplicated
    authority/host/port/percent-encoding code and fixing IPv6 URI and port bugs).
- **`lib/zmtp` & `lib/jupyter` migrated onto `lib/net` (`RuneOnly`):**
  - Replace Basis `INetSock`/`Socket.select`/`Time.now ()` and O(N^2) string
    concatenation in `lib/zmtp` (and `lib/jupyter`) with `lib/net` (`NetConn`,
    `NetDeadline`, `NetLoop`, `SimNet`) and `ByteBuf`, gaining IPv6, monotonic
    deadlines, and deterministic `SimNet` tests (moving `zmtp` and `jupyter` out
    of `libhosts.sml` into `RuneOnly` alongside `net`, `tls`, `quic`, `http`,
    and `midi/net`). Fix `Jupyter`'s ignored `#scheme` and `ZmtpWire`'s `Chr`
    crash and uncapped frames.
- **Security & protocol stack alignment:**
  - Wire `XmlDsig` directly onto `lib/pki` (`PkiKey`, `PkiAlg`, `X509`) types,
    removing lossy wrapper datatypes that collapse Ed25519/P-521 to `PubUnknown`.
  - Add `Quic.toStream : ... -> NetStream.stream` (matching `Tls.toStream`),
    align `Tls.write` to scatter-gather `Word8VectorSlice.slice list`, wire `Tls`
    through `Pki.verifyTlsServer`/`verifyTlsClient`, share `Http2`/`Http3` header
    validation (~80 LOC) and `Pki` internal ASN.1 TLV helpers (~110 LOC), and
    introduce a shared RFC 9110 `MediaType` parser/negotiator (`lib/http` or
    `lib/uri`) replacing ad-hoc MIME splitting across `http`, `rdf/http`,
    `jsonrpc`, `xinclude`, and `xproc`.

### D10: Math, RealInf, Solvers, SQLite, RDF, Test & FFI Standardization
- **Resolve silent math clash:** Standardize **`sinc x = sin(x)/x`**
  (unnormalized) and **`sincPi x = sin(pi*x)/(pi*x)`** (normalized) identically
  across `lib/math` (`Special`) and `lib/realinf` (`RealElem`, `RealInf`),
  updating `AudioResample` to call `Special.sincPi`.
- **Align `Math`/`RealInf` & `FdSolver`/`Simplex`:** Align `BallLinAlg` matrix
  constructors to accept vectors (`fromRows` + `fromLists` matching `LinAlg`),
  align `divide` vs. `div`, add `collections` to `realinf` (deleting
  `ball_linalg.sml`'s `listMergeSort`), align `FdSolver` and `Simplex` on
  `(coeff * var)` linear terms, PascalCase `Eq|Le|Lt|Ge|Gt`, and `Domain` on
  invalid `restore` marks.
- **Eliminate cross-library export collision:** Rename colliding `structure
  History` / `signature HISTORY` to **`PromptHistory` / `PROMPT_HISTORY`**
  (`lib/terminal`) and **`TestHistory` / `TEST_HISTORY`** (`lib/test/runner`).
- **SQLite, RDF, XML/XPath, Test & FFI deduplication:**
  - `lib/sqlite`: delete 372-LOC hand-rolled JSON5 parser and RFC 7396 merge
    patch in `sqlite_json1.sml` (use `Json.parseWith JsonConfig.json5` and
    `JsonPatch.applyMergePatch`); deduplicate internal `likeMatch`/`globMatch`
    (adopting `Glob`); adopt `BinarySearch` (4 loops), `UnicodeCaseFold` in FTS5,
    and `BinaryFloat` consistently; unify internal varint in `sqlite_fts5.sml`.
  - `lib/rdf`: fix lossy `xsd:decimal` SPARQL arithmetic via `XdmDecimal`,
    upgrade `UCASE`/`LCASE` to `UnicodeCaseFold`, fix byte-sliced `SUBSTR` to
    codepoints, replace local `OrdMapFn`/`OrdSetFn` string instantiations with
    `StringMap`/`StringSet`, and replace 4 local hex helpers with `Ascii.hexVal`.
  - `lib/xdm` & `lib/xpath`: export `wsReplace`/`wsCollapse` from `XdmAtomic`
    (deleting copies in `xsd_model` & `xpath_fo`), adopt `UnicodeCaseFold` in
    `xpath_fo` and `Utf8.size` in `xsd_model`/`rdf_sparql`.
  - `lib/ffi/marshal`: delete ~135 LOC of `PackReal*` float bit-packing in favor
    of `BinaryFloat` (eliminating all 3 SML/NJ `HOST-ABSENT` deviations in
    `tests/lib/deviations.txt`!).
  - `lib/ffi/model`: replace 71-LOC `located_json.sml` scanner with `JsonDoc`
    and `coverage.sml` O(n^2) checks with `StringSet`.
  - `lib/test/runner`, `lib/test/unit`, `lib/terminal`: replace `costs.sml`'s
    buggy 90-LOC JSON parser with `lib/json`, `report.sml` counts with
    `StringMap`, `filter.sml`/`expectations.sml` globs with `Glob`, and
    `line_edit_fn.sml` O(n^2) fuzzy dedup/sort with `StringSet`/`ListSort`.

### D11: Inline Remediation of All 32 Discovered Security, Conformance & Portability Bugs
Every concrete bug discovered during the 111-library audit (cataloged in full in
[Table 2](#2-concrete-security-conformance-dos--31-bit-portability-bugs-32-bugs))
is fixed inside its owning milestone (`M2`-`M11`), with dedicated unit,
adversarial-input, and 16 MiB capped-heap regression tests.

### D12: Critical Review of `lib-refactor1` & Explicit Good-Taste Non-Goals
See [Critical Review of `lib-refactor1` & Explicit Non-Goals](#critical-review-of-lib-refactor1--explicit-non-goals)
below for our explicit audit of which `lib-refactor1` choices aged well, which
needed reversal at 111 libraries, and which tempting abstractions we still reject.

### D13: Clean 16-Area `docs/lib/README.md` Taxonomy & `DOCS_OVERVIEW` Fix
Consolidate the current 21 fragmented `docs/lib/README.md` sections, fix all
**203 signature `Area:` header mismatches** across 42 libraries, fix the
`Makefile` `DOCS_OVERVIEW` ordering bugs (`rdf/sqlite` before `sqlite`, `json`
inside `Protocols`, `midi/net` wedged between `json` and `jsonrpc`, `compiler`
wedged between `lsp` and `dap`, orphan 1-row `## XML` for `mathml`), and update
`AGENTS.md`'s `RuneOnly` listing (adding omitted `lib/sqlite`, `lib/zmtp`,
`lib/jupyter`, `lib/formula`, and removing promoted Tier-A `lib/idna`, `lib/uri`,
and core `lib/markdown`).

### D14: Zero-Regression `--count` Performance & Full Verification Gate
Every refactored hot path must pass deterministic before/after `bin/runevm
--count` measurement (`<= 1.05x` instruction/byte ceiling; expected dramatic
speedups on `HtmlTokenizer`, `FontRaster` O(1) LRU, `MidiSmf`/`FontShape` O(N^2)
fixes, `AudioPack` zero-alloc array reads, `Zmtp` `ByteBuf`), plus 6-host
`make test-lib-hosts` (expanded to cover `source`, `checksum`, `io`, `idna`,
`uri`, `regex`, restored `markdown`, and newly 6-host-green `ffi/marshal`),
16 MiB capped-heap DoS bomb bounds (`html`, `wav`, `odf`, `quic`, `http`, `io`,
`checksum`, `source`), full `make test-lib`, `make test-rprolog`,
`make test-rscheme`, `make rhc quick`, all external `*conf` suites, `make docs &&
make check-docs`, `cross/@examples`, and `scenarios/install/rbc`.

---

## Critical Review of `lib-refactor1` & Explicit Non-Goals

Following the draft's instruction to read `lib-refactor1` critically and object
where we disagree:

### What `lib-refactor1` Got Right (Confirmed at 111 Libraries)
- `lib/collections`, `lib/binary`, `Ascii`, `ColorSpace`, `Geom2dRaster`,
  `LinAlg`/`Optimize`, `lib/bdd`, `lib/rational`, and XML stack consolidation
  (`XPathEval`/`XdmSerialize`/`Xslt`) were heavily adopted by almost every new
  library (30+ libraries now use `lib/collections` and `lib/binary`, and
  `ooxml`/`odf`/`svg`/`draw`/`pdf`/`plot` all unify cleanly on `Color.t`).
- Separating `d50Css` vs. `d50Icc` in `ColorSpace` and keeping `lib/rational`
  0-dep standalone paid off immediately (`audio`, `wav`, `flac`, `midi`,
  `realinf`, `mathml`, `language/scheme` all depend on `lib/rational` without
  pulling in `lib/math`).

### Where We Object to `lib-refactor1` (Reversed in `lib-refactor2`)
1. **Inconsistent naming inside `lib/collections`, `lib/binary`, and `lib/digest`:**
   `lib-refactor1` inherited SML/NJ `ORD_MAP` names (`numItems`, `listItemsi`,
   `delete`) alongside new names (`HashTable.size`, `InternTable.count`,
   `DynArray.length`, `CharBuf.contents`), inverted `InternTable.lookup`
   (`option`) against `OrdMap.lookup`/`HashTable.lookup` (`NotFound`), kept
   `Hex`'s backwards `string`-named `fromBytes`/`toBytes` opposite `Base64`, and
   left `HMAC` `string`-only and non-streaming. Reversed in `D5`/`M2`.
2. **Leaving `Fnv1a`/`Murmur2` inside `lib/digest` and CRCs inside `lib/compress`:**
   At 111 libraries, `lib/compress` grew to 24.7k LOC with 7 checksum/xxHash
   modules while `ogg` and `flac` drag in all of `compress` solely for CRCs.
   Reversed by extracting 0-dep `lib/checksum` (`D2`/`M1`).
3. **Leaving `lib/unicode` unsealed and deferring UCD 18.0.0 unification:**
   `lib/unicode` gained 18.0.0 `CaseFold` while `regex` and `font` stayed on
   15.1.0, causing live Unicode version skew inside a single regex. Reversed in
   `D4`/`M3`.
4. **`D10` rejections overturned by real 111-library demand:**
   - **`lib/source`**: grew from 3 language clones (2 out-of-scope) to **9
     verbatim in-scope `*_pos.sml` clones** (~1,700 LOC) + 4 deferred = **13
     consumers**.
   - **`PriorityQueue`**: grew from 1 VSIDS heap to **4 binary heaps** (`Graph`,
     `net/loop`, `sqlite_exec`, `sat`).
   - **O(1) `LruCache`**: now **3 caches**, two of which (`font_raster`,
     `time_zone`) perform O(n) linear scans on every hit.
   - **Linear-time `Glob`**: now **4+ copies**, including an exponential-time
     backtracker in `test/unit/filter.sml`.
   - **Plain MSB/LSB `BitReader`/`BitWriter`**: while hot specialized bit-pumps
     (DEFLATE, JPEG `0xFF00`, CCITT, Zstd reverse FSE) must still stay local,
     plain MSB/LSB bit packing is now duplicated across `flac_bits`,
     `asn1_bitbuf`, `bzip2` (2x), `lzh`, `arj_lz`, and `lzw` (~700 LOC).
   - **`MediaType`**: RFC 9110 media-type parsing and `Accept` negotiation are
     now ad-hoc across `http`, `rdf/http`, `jsonrpc`, `xinclude`, and `xproc`.

### Explicit Good-Taste Non-Goals (Still Rejected in `lib-refactor2`)
1. **DO NOT add a generic `('a, 'e) Result` / `Either` library.** Only 4 tiny
   private `Ok | Err` datatypes exist across all 111 libraries; Standard ML's
   typed exceptions plus domain-specific sum types (`Xsd.validation_result`,
   `Simplex.opt_result`, `Fol.prove_result`) are cleaner and zero-overhead.
2. **DO NOT extract `UnionFind` / Disjoint-Set.** Only 1 in-scope copy exists
   (`lib/logic/universal_algebra.sml` explainable proof forest); the 3 deferred
   copies (`compiler`, `prolog`, `scheme`) have incompatible invariants.
3. **DO NOT extract `RingBuffer` / `Deque` / `Trie` / `IntervalTree` / `Uuid`.**
   Zero generic deques or ring buffers exist; existing tries (`IpTrie`,
   HPACK/CCITT static Huffman) and interval sets (`FdDomain`) are tightly
   domain-specialized; only 1 UUID generator exists (`rdf_sparql.sml:1213`).
4. **DO NOT force DEFLATE, JPEG `0xFF00` stuffing, CCITT, or Zstd reverse FSE
   onto `BitReader`/`BitWriter`.** Keep format-specific hot bit-pumps local.
5. **DO NOT merge `lib/calendar` with `lib/xdm` date/time or `lib/rational` into
   `lib/math`.** XSD 1.1 requires arbitrary-precision `IntInf.int` years,
   `24:00:00`, partial `g*` types, and partial-order zoned comparisons;
   `lib/rational` must remain 0-dependency.
6. **DO NOT implement PDF encryption (ISO 32000-2 R5/R6) or PAdES CMS digital
   signatures in `lib-refactor2`.** Those are multi-thousand-LOC new protocol
   specifications belonging to a dedicated PDF security roadmap, not refactoring.
7. **DO NOT split `PlotCalendar` out of `lib/plot`.** `plot` is already a
   leaf Tier-C visualization library; splitting `plot/calendar` adds ceremony
   without untangling any downstream consumers.
8. **DO NOT refactor internals of `lib/compiler`, `lib/language/*`, `src/`, or
   `lib/basis`.** Only mechanical callsite/build-flag updates for cleanly
   renamed in-scope APIs (`D1`); full internal refactors are queued in
   `lib-refactor3`.

---

## Systematic 111-Library Audit

### 1. In-Scope Duplication & Overlap Inventory (~9,500+ LOC)

| Domain | Exact In-Scope Locations | Est. Redundant LOC | Target Consolidation |
|---|---|---:|---|
| Source positions, spans & caret diagnostics (`*_pos.sml`) | 9 clones: `json`, `yaml`, `toml`, `ini`, `asn1`, `markdown`, `xml`, `sgml`, `html` (+ `css` missing) | ~1,700 | `lib/source` (`SourcePos`) |
| Unicode 15.1.0 UCD tables + misplaced BiDi/LB/Script | `regex/regex_unicode_data.sml` (396), `font/font_ucd_tables.sml` (915), `font/font_bidi.sml` (978), `idna/idna_data.sml` dup tables | ~1,600 (+978 moved) | `lib/unicode` (18.0.0 sealed) |
| Checksums & xxHash in `lib/compress` + duplicates | `compress/{crc8*,crc16*,crc32*,crc64*,adler32*,lz4_xxh32,zstd_xxh64}.sml`, `bzip2.sml:14-43`, `arj_protect.sml:48-75` | ~1,185 | `lib/checksum` |
| Spreadsheet formula engine (71/72 builtins = 98.6%) | `ooxml/ooxml_formula.sml` (1,344) vs. `odf/odf_formula.sml` (1,089) | ~1,000 | `lib/formula` (`Formula`) |
| OpenType `MATH` typesetting & Math Alphanumerics | `font/font_math.sml:729-1864` vs. `mathml/mathml_layout.sml` (994) & `mathml_op_dict.sml:155-285` | ~1,000 | Shared `FontMath` core |
| `lib/encoding` disjoint `Encoding` vs. `WhatwgEncoding` | `encoding.sml` (820) + `shift_jis_data.sml` (759) vs. `whatwg_encoding.sml` (1,399) + `whatwg_*_data.sml` + 5 BOM tables | ~900+ | Unified `lib/encoding` core + `bomBytes` |
| Plain MSB/LSB bit readers & writers | `flac_bits.sml`, `asn1_bitbuf.sml`, `compress/{bzip2(2x),lzh_huff,lzh_classic(2x),arj_lz,lzw(2x)}.sml` | ~700 | `BitReader`/`BitWriter` (`lib/binary`) |
| Atomic file write (9x) + `readFileBytes` (7x) + pull-buf (4x) | `json`, `yaml`, `toml` (2x), `ini`, `asn1`, `markdown` (2x), `sgml`, `archive`, `{zip,arj,lha,tar}_stream` | ~775 | `lib/io` (`FileIo`, `ByteSource`, `ByteSink`, `PullBuf`) |
| OpenType `GDEF`/`GSUB`/`GPOS`/`kern`/Coverage/ClassDef | `font/font_ot_tables.sml:9-373`, `font/font_shape.sml:1028-1053,1522-1607`, `opentype/opentype_math.sml:95-165` vs. `opentype_layout.sml` | ~550 | `lib/opentype` |
| DEFLATE one-shot vs. streaming + Brotli Huffman | `compress/deflate.sml` (888) vs. `deflate_stream.sml` (1,351); `brotli.sml:194-293,803-880` vs. `deflate_huff.sml` | ~680 | Internal shared core in `lib/compress` |
| Archive `*_Fs` extraction/jail + `Pretty` listings | `{zip,arj,lha,seven_zip,tar}_fs.sml` + `{zip,arj,lha,seven_zip,tar}.sml` listings | ~430 | `lib/archive` (`ArchiveFs`, `ArchivePretty`, `ArchiveLimits`) |
| SQLite hand-rolled JSON5 parser & Merge Patch | `sqlite/sqlite_json1.sml:25-397, 804-835` | ~405 | `Json.parseWith JsonConfig.json5` + `JsonPatch.applyMergePatch` |
| CSS Selector matching engine duplicated in `lib/html` | `html/html_select.sml:131-538` vs. `css/css_select.sml:723-1034` | ~310 | `DOM_TREE` + `CssSelectFn`/`CssCascadeFn` (`lib/css`) |
| IP/Host/Authority/Percent-encoding/Schemeless URI | `uri.sml:117-199`, `lsp/uri.sml`, `http_body.sml:205-252`, `http_{types,cookie,client}`, `pki_host.sml`, `xlink.sml:70-140` vs. `xinclude.sml:165-235` | ~410 | `IpAddr`, `HostPort`, `Uri` (`resolveSchemeless`) |
| XPath axes, CST splice & pull-stream boilerplate | `xml_cursor`/`html_cursor` axes (117), 7x CST splice/diffStats (250), 7x pull-stream wrappers (220) | ~580 | Shared helpers / `PullBuf` / `SourcePos` |
| RFC 6901 JSON Pointer (`~0`/`~1`) | `yaml_path.sml:53-116`, `toml_path.sml:184-258`, `ini_path.sml:243-320` vs. `json_pointer.sml` | ~215 | `JsonPointer` (`lib/json`) |
| Binary integer/float & `Word8Array` readers | `ffi/marshal/bytes.sml:110-243` (135), `image_pack`/`tiff_sample` `PackReal*` (79), `compress`/`arj`/`audio`/`tls`/`crypto`/`pki` | ~450 | `Binary` (`get*Arr`, `Word64`), `BinaryFloat`, `ByteReader` |
| PNG row predictors (`lib/compress` vs. `lib/png`) | `compress/predictor.sml:69-80,420-587` vs. `png/png_filter.sml:11-329` | ~180 | Shared kernel in `Predictor` / `Png` |
| TIFF IFD / Exif value codec + `ImageProbe` | `tiff/tiff_ifd.sml:616-787` vs. `exif/exif.sml`; `ooxml_drawing`/`odf_draw` probers | ~215 | Shared IFD helper + `ImageProbe` |
| SQLite internal `likeMatch`/`globMatch` + `test/*` globs | `sqlite_builtins.sml:1273-1410` vs. `sqlite_expr.sml:210-410`; `test/unit/filter.sml` vs. `test/runner/expectations.sml` | ~180 | `Glob` (`lib/collections`) |
| Glushkov 1-unambiguous DFA (`xml` vs. `sgml`) | `sgml/sgml_model.sml:179-306` vs. `xml/xml_dtd.sml:61-190` | ~125 | Shared `XmlDtd` DFA helper |
| `lib/test/runner` & `lib/ffi/model` ad-hoc JSON | `test/runner/costs.sml:19-100` (90) + `report.sml`, `ffi/model/located_json.sml` (71) | ~170 | `lib/json` (`Json`, `JsonDoc`) |
| `lib/pki` internal ASN.1 TLV builders + `http2`/`http3` headers | `pki/*.sml` (`oidTlv` 7x, `intTlv` 8x, `fail` 12x), `http2.sml` vs. `http3.sml` headers | ~190 | `Asn1Build` / internal `pki_asn1.sml`; shared `HttpHeaders` |
| Ad-hoc hex/ASCII/Base64/sort/bsearch/heaps/LRU/ws | 20+ files across `tar`, `html`, `http`, `rdf`, `xml`, `xsd`, `xpath`, `sqlite`, `font`, `calendar`, `realinf`, `terminal`, `zip_crypto` | ~550 | `Hex`, `Ascii`, `Base64`, `ListSort`, `BinarySearch`, `PriorityQueue`, `LruCache`, `HMAC`, `XdmAtomic` |

### 2. Concrete Security, Conformance, DoS & 31-bit Portability Bugs (32 Bugs)

| # | Location | Severity | Root Cause | Fix (Milestone) |
|---|---|---|---|---|
| 1 | `lib/zip/zip.sml:1523`, `zip_stream.sml:148` | **Critical Crypto** | Default `rngSeed = NONE` hardcodes `Random.fromSeed 0w20261212` -> identical WinZip AES-CTR salt & keystream reuse across every encrypted ZIP | Use `CryptoRandom.osBytes` when `rngSeed = NONE` (`M7`) |
| 2 | `lib/odf/odf_package.sml:732-764`, `odf_crypto.sml:325-327` | **Critical Crypto** | Reuses identical `(key, salt, IV)` across every entry in an ODF package under `rngSeed = SOME s` -> catastrophic AES-256-GCM nonce reuse | Derive/thread distinct per-entry nonces/salts (and CSPRNG by default) (`M8`) |
| 3 | `lib/quic/quic.sml:277-285` | **Critical Security** | Updates peer address `#peer r := from` **before** decrypting/authenticating datagram or running `PATH_CHALLENGE`/`PATH_RESPONSE` -> off-path hijack | Authenticate packet & validate path before migrating `#peer` (`M10`) |
| 4 | `lib/quic/quic_conn.sml:740-777,1349`, `tls_quic.sml:223-236` | **High Security / DoS** | Key update rotates Header Protection key `hp` (violates RFC 9001 s6.1) and runs HKDF+AES+GHASH expansion on every failed packet (CPU amplification DoS) | Keep `hp` constant on key update; check key-phase bit before deriving next key (`M10`) |
| 5 | `lib/quic/quic.sml:239-257` | **High Security** | Retry token MAC omits timestamp/expiry (RFC 9000 s8.1.3) and length-delimiting between `peerBytes` and `origDcid` | Add length framing and TTL timestamp validation (`M10`) |
| 6 | `lib/pki/pki_verify.sml:29-30,114-115,335-375` | **High Security** | Trailing `orelse (o' = PkiOid.ekuAny)` bypasses WebPKI EKU check; `fetchCrl`/`fetchOcsp` are dead callbacks; `HardFail` silently passes with empty CRL/OCSP; skips intermediate CRL & `cRLSign` | Fix WebPKI EKU guard, invoke revocation fetchers, fail closed on `HardFail`, verify intermediate CRLs & `cRLSign` (`M10`) |
| 7 | `lib/rdf/http/rdf_http.sml:270-296` | **High Security (SSRF)** | `allowedHosts` checked only on initial URL while `HttpClient` follows 3xx redirects to arbitrary internal/metadata hosts | Validate `allowedHosts` on every redirect hop (`M10`) |
| 8 | `lib/http/http_router.sml:171-177,248-305` | **High Security / DoS** | `staticDir` never canonicalizes symlinks (jail escape), misses `%00`, buffers unbounded files via `BinIO.inputAll`; `maxBodySize` bypasses chunked/streaming bodies | Canonicalize via `OS.FileSys.fullPath` + `ArchivePath`, enforce cap on streaming bodies (`M10`) |
| 9 | `lib/xmldsig/xmldsig.sml:167,283-299,334-356,433,472` | **High Security** | Seeds RSA CRT blinding from public message hash; silent pass-through on unknown `<ds:Transform>`; skips `PrefixList`/enveloped transform on `#id`; trusts unverified `<ds:X509Certificate>` & ignores XAdES `certDigestHex`; hardcodes serial `"1"` | Use `CryptoRandom.osBytes` for RSA blinding, reject unknown transforms, verify XAdES cert digest/serial, wire onto `lib/pki` (`M10`) |
| 10 | `lib/odf/odf_crypto.sml:360-365,409` | **High Security (DoS)** | Trusts XML `manifest:size` and calls unbounded `Deflate.decompress` -> decompression bomb bypass | Call `Deflate.decompressWithLimit (#maxUncompressedBytes lim)` (`M8`) |
| 11 | `lib/7z/seven_zip_crypto.sml:115-213` | **High Crypto / 31-bit** | Seeds non-CSPRNG `lib/random` from `Time.now ()` for salt/IV; `Word.<<` overflows at `cycles >= 30`; `stampCounter` writes only low 32 bits of 64-bit round counter | Use `CryptoRandom.osBytes` + `IntInf`/`Word64` 64-bit counter (`M7`) |
| 12 | `lib/html/html_config.sml:29-34`, `html_tokenizer.sml:588-1814`, `html_tree.sml:126-136` | **High DoS / Conformance** | 5 of 6 `HtmlConfig.limits` completely unenforced; O(N^2) `s := !s ^ str ch` tokenizer; `HtmlTree.addError` ignores `strictErrorsOf`/`collectErrorsOf`/`maxErrors`/spans | Enforce all 6 limits, migrate tokenizer buffers to `CharBuf`, honor strict/collect/span in `HtmlTree` (`M6`) |
| 13 | `lib/flac/flac_frame.sml:501,531` | **High Data Corruption** | Clamps `rawBits` to 31 before testing `rawBits <= 31`, silently truncating 32/33-bit PCM residuals | Test `!maxRawBits <= 31` before selecting raw escape (`M9`) |
| 14 | `lib/wav/wav_stream.sml:84,88,93` | **High DoS / Leak** | Unchecked `ds64` chunk allocation (4 GiB DoS / 31-bit `Overflow`), `fmt ` `IntInf.toInt` before bounds check, FD leak + raw `RiffError` | Bound chunk reads via `limits`, compare in `IntInf`, close FD on error (`M9`) |
| 15 | `lib/ooxml/ooxml_math.sml:496` | **High Crash (DoS)** | Infinite recursion in `OoxmlMath.fromMathml` on `Mspace`/`Ms`/`Merror`/`Mpadded`/Content `Cs` | Handle all Presentation/Content MathML variants explicitly without self-recursing on `toPresentation` (`M8`) |
| 16 | `lib/ogg/ogg.sml:143-175,243-264` | **Medium-High Correctness** | `decodePackets` corrupts multiplexed Ogg bitstreams (ignores `#serial`); `parseVorbisComment` overflows on large lengths and skips UTF-8 validation | Demux by `#serial`, overflow-safe bounds checks, validate UTF-8 via `Utf8.isValid` (`M9`) |
| 17 | `lib/crypto/ec.sml:455` | **Medium Security** | X25519/X448 `montgomeryLadder` `cswap` branches on secret scalar bits | Replace branch with bitwise mask swap (`M10`) |
| 18 | `lib/digest/constant_time.sml:57-71` | **Medium Security** | `isZeroInt`/`isNonZeroInt` truncate via `Word32.fromInt` (wrong for 63-bit ints `>= 2^32`) | Use `Word64.fromInt` / full-width bit fold (`M2`) |
| 19 | `lib/http/{http2,http3,http_ws,http_body,http_client,http_cookie}.sml` | **Medium Security / Conformance** | `sensitive = false` hardcoded on `Authorization`/`Cookie` in H2/H3; H2 dispatches streams exceeding `maxH2ConcurrentStreams`; H3 overwrites duplicate pseudo-headers; WS skips UTF-8 validation & uses all-zero mask when `maskKey = NONE`; `feedSse` uncapped line DoS; `decodeBodyStream` O(N^2); `CONNECT` drops deadline & buffered bytes; TLD supercookies | Fix H2/H3 sensitive indexing, stream cap, duplicate pseudo-headers, WS RFC 6455 checks, SSE cap, `ByteBuf` O(N) body stream, proxy `CONNECT`, and cookie rules (`M10`) |
| 20 | `lib/pki/pki_config.sml:62`, `pki_host.sml:38,152` | **Medium Conformance** | `asn1ConfigFor` ignores `limits`; `uriHostOf` leaves `[::1]:8080` brackets/port attached (breaking IPv6 URI `NameConstraints`); `normalizeDns` swallows `InvalidDomain` | Forward `limits`, delegate to `Uri.parseAuthority` + `IpAddr`, surface `InvalidDomain` (`M10`) |
| 21 | `lib/audio/{audio,audio_convert}.sml` | **Medium Correctness** | Unchecked `offset + total` / `planeStride` `Overflow`; `mixInto` ignores sample-rate mismatch; `mix` clips integer PCM between tracks; unnormalized `Quad`/`7.1` downmix | Overflow-safe `IntInf` checks, verify sample rate, accumulate `mix` in `F64`, normalize downmix matrices (`M9`) |
| 22 | `lib/archive/{archive_io,archive_path,archive_fs}.sml`, `tar_fs.sml`, `{lha,seven_zip}_fs.sml` | **Medium Correctness** | `concatSources` skips trailing volume bytes on short reads; `isSafeRelativeSymlinkTarget` omits DEL (`127`); `rootReal = "/"` `"//"` prefix bug; `tar_fs` leaks partial file; `lha`/`7z` `packPaths` ignore `sortEntries`/`reproducible` | Fix volume loop, DEL check, root path normalization, cleanup on failure, reproducible packing (`M1`, `M7`) |
| 23 | `lib/html/html_stream.sml:72-167`, `html_select.sml:250` | **Medium Conformance** | `writerToBinStream` ignores `#encoding`; `escapeAttr` ignores `#escapeNonAscii`; comment/PI validation gaps; `matchLangRange` breaks RFC 4647 `:lang()` | Encode via `Encoding`, honor `#escapeNonAscii`, validate comment/PI, unify selector engine via `CssSelectFn` + `Bcp47` (`M6`) |
| 24 | `lib/markdown/md_stream.sml:175-343`, `md_cursor.sml:133-159` | **Medium Correctness** | Pull chunking breaks cross-chunk reference links/footnotes/frontmatter; `MdCursor` leaves stale `SectionFocus` bounds; duplicate `MdStream.fm_kind` | Rework incremental `MdStream` state machine, upgrade `MdCursor` to real Huet zipper, share `MdAst.fm_kind` (`M5`) |
| 25 | `lib/asn1/asn1_path.sml:47,150-189`, `asn1_codec_{jer,xer}.sml`, `{yaml,toml}_path.sml` | **Medium Correctness** | `Asn1Path.Field` unimplemented & `existsTlv` false on wildcards; JER/XER `REAL` emits illegal JSON `"inf"`/`+1.5`; uncaught `Overflow` in path indices; `~1` negative map index | Implement `Field` & `existsTlv`, format IEEE/NR `REAL` strictly, catch `Overflow`, format `"-"` (`M5`) |
| 26 | `lib/rdf/rdf_sparql.sml:1129-1504` | **Medium Conformance** | Lossy binary64 arithmetic on `xsd:decimal`; ASCII-only `UCASE`/`LCASE`; byte-sliced `SUBSTR` | Use `XdmDecimal`, `UnicodeCaseFold`, codepoint slicing (`M11`) |
| 27 | `lib/regex/regex_unicode_data.sml`, `lib/font/font_ucd_tables.sml` | **Medium Conformance** | Unicode 15.1.0 case-folding/blocks/BiDi/LineBreak skewed against Unicode 18.0.0 categories | Generate all UCD 18.0.0 tables in `lib/unicode` (`M3`) |
| 28 | `lib/test/runner/costs.sml:45`, `lib/test/unit/filter.sml:9-16`, `lib/pretty/pretty.sml:116` | **Medium Correctness / DoS** | `costs.sml` corrupts `\uXXXX` `>= 256` to `"?"`; `filter.sml` exponential glob; `Pretty.renderWith` crashes with `Size` on negative indent | Adopt `lib/json`, `Glob`, clamp indent `>= 0` (`M2`, `M11`) |
| 29 | `lib/font/font_raster.sml:70-166`, `font_shape.sml:1628`, `font_ot_tables.sml:27-38`, `midi/midi_smf.sml:495`, `midi_edit.sml` | **Medium Perf / Correctness** | Glyph cache key collision + O(N) list LRU; O(N^2) `List.nth` loops in `font_shape`/`font_layout`/`midi_smf`/`midi_edit`; silent `u32 -> 0` truncation at `>= 2^30`; `MidiRiff` leaks raw `RiffError` | Hash font tables + O(1) `LruCache`, replace `List.nth` with sequential folds/arrays, bounds-check `u32`, wrap `RiffError` (`M9`) |
| 30 | `lib/jupyter/jupyter.sml`, `lib/zmtp/wire.sml:44,123`, `lib/midi/net/midi_net.sml:436-476`, `lib/crypto/kdf.sml:430` | **Medium Conformance** | `Jupyter` ignores `#scheme` & case-sensitive hex; `ZmtpWire` raises `Chr` on >255-byte names & uncapped frames; AppleMIDI `NO`/`BY`/`RS` missing length check; `encodeBmpPassword` truncates supplementary code points | Honor `#scheme` + `ConstantTime`, bounds-check & cap `ZmtpWire`, check AppleMIDI lengths, fix BMP/UTF-16BE check (`M10`) |
| 31 | `archive_time.sml:61`, `zip.sml:80`, `tar.sml:55`, `deflate_stream.sml:150`, `ppmd.sml:83`, `pdf_xref.sml:137`, `midi_timeline.sml:156`, `7z/seven_zip_fs.sml:175`, 6x `Posix.Process.pidToWord` | **31-bit Portability** | 10+ literals/conversions exceeding 31-bit `Int.maxInt` (`1073741823`, including `IntInf.fromInt 11644473600` overflowing even 32-bit `Int`) | Use `IntInf.fromString`/`Real.toLargeInt` + portable `FileIo` (`M1`, `M7`, `M8`, `M9`) |
| 32 | `lib/ffi/marshal/bytes.sml:110-243` | **6-Host Portability** | Direct `PackReal*` calls break all 3 SML/NJ hosts (`tests/lib/deviations.txt:59` `HOST-ABSENT`) | Delegate to 6-host-portable `BinaryFloat` (`M11`) |

### 3. Dead / Redundant `requires` & Legacy Build-File Inventory

- **15 genuinely dead in-scope `requires`** (0 code references, not even
  transitively implied): `audio -> collections`, `crypto -> collections, random`,
  `flac -> encoding`, `logic -> random`, `markdown -> uri`, `math -> unicode`,
  `mathml -> logic`, `odf -> finance`, `ooxml -> finance`, `opentype -> compress`,
  `pdf -> png`, `riff -> collections`, `xpath -> digest, random`. *(Plus 3
  deferred out-of-scope: `language/prolog -> digest`, `language/scheme -> digest,
  random`.)*
- **~65 redundant transitive-only `requires`** (0 direct code references in the
  library; verify each with `RUNE_LINT=2 bin/rune --basis-check` and `runedoc
  --examples` during `M4`): `xmldsig -> collections, encoding, uri, asn1`;
  `opc -> compress, asn1`; `ooxml -> binary, uri, digest, xdm, xpath, geom3d,
  image, archive`; `odf -> xlink, css, math, asn1`; `http -> collections,
  unicode, encoding, idna, pretty, pki`; `quic -> collections, unicode, calendar,
  pretty, pki`; `tls -> collections, idna`; `midi/net -> collections, unicode`;
  `rdf -> encoding, entities`; `rdf/http -> binary, collections, xml`;
  `rdf/sqlite -> collections, binary, unicode`; `wav -> collections, unicode,
  encoding, rational`; `flac -> collections, rational`; `ogg -> collections`;
  `draw -> unicode, icc`; `font -> icc`; `svg -> encoding, icc`; `plot ->
  unicode, opentype, icc`; `pdf -> pretty`; `xdm -> regex, entities, json,
  pretty`; `xsd -> encoding`; `xslt -> encoding, json`; `relaxng -> binary,
  encoding, regex`; `xquery -> regex, digest, random, encoding, json`;
  `mathml -> encoding, uri`.
- **7 legacy `libraries ... end` build files to convert to `requires ... end`:**
  `ffi/model`, `ffi/runtime`, `ffi/win32/{model,mock,sdldriver,native}`, `sdl`.
- **9 unsealed libraries missing `exports (...)`:** the 7 above plus
  `ffi/win32/common` and `unicode`.

### 4. Cross-Family Feature-Parity Target Matrix

| Family | Target Uniform Capabilities Across Every Sibling |
|---|---|
| **Data formats** (`json`, `yaml`, `toml`, `ini`, `asn1`) | `SourcePos` spans/diagnostics, `FileIo` atomic writes & bounded reads, uniform `*Config` + `limits` (`maxInputBytes`), `parse`/`encode`/`writeFile`/`pretty`, incremental `*Stream` (`(event * span)`, `Word8VectorSlice.slice`, `toList`), lossless minimal-diff `*Doc` + uniform `diff_stats`, genuine O(1) Huet `*Cursor` (consistent focus semantics), `*Build` (with `opt*`), `*Path`, and structural `*Patch`/`diff` (`JsonPatch`, `YamlPatch`, `TomlPatch`, `Ini`, `Asn1Patch`). |
| **Markup & CSS** (`xml`, `sgml`, `html`, `css`, `markdown`) | Same `SourcePos` + `FileIo` + `*Config`/`limits` (`maxInputBytes`) + `writeFile`/`toBytes`/`pretty`, genuinely incremental `*Stream` (`XmlStream`, `SgmlStream`, `HtmlStream`, `CssStream`, `MdStream`), lossless minimal-diff `*Doc` (`XmlDoc`, `SgmlDoc`, `HtmlDoc`, `CssDoc`, `MdDoc`), genuine O(1) Huet `*Cursor` (`XmlCursor`, `SgmlCursor`, `HtmlCursor`, `CssCursor`, `MdCursor`), `*Build`, and unified DOM-agnostic `CssSelectFn`/`CssCascadeFn` over both `Xml.document` and `Html.document`. |
| **Archives** (`archive`, `zip`, `arj`, `lha`, `7z`, `tar`) | Shared `lib/io` (`ByteSource`, `ByteSink`, `FileIo`, `PullBuf`), shared `ArchiveFs` (`hardlink_extract_policy`, `special_file_policy`, `hardlinksCreated`, `checkExisting`, `createHardlinkSafe`), `ArchiveLimits`, `ArchivePretty`, `issue_severity`, uniform `CryptoError {code, message}`, `ZipEditor.{updateBytes,freshenBytes,stripPaths}`, `writeToOutstream` on all streaming formats, atomic & reproducible `packPaths`. |
| **Office & PDF** (`opc`, `ooxml`, `odf/package`, `odf`, `pdf`, `pdf/draw`, `pdf/xmp`, `formula`) | Symmetric package layer (`lib/opc` and `lib/odf/package`), shared `lib/formula`, `ImageProbe` (no codec deps), aligned `OoxmlXlsxStream`/`OdfOdsStream`, `Pdf` file I/O + `toPretty`, clean `XmlDsig` over `lib/pki`. |
| **Media: Images vs. Audio** (`image`/`png`/`jpeg`/`tiff`/`exif`/`icc` vs. `audio`/`riff`/`ogg`/`wav`/`flac`/`midi`) | Symmetric `Image` + `ImageConvert` + `ImageResample` vs. `Audio` + `AudioConvert` + `AudioResample`, honest scoped `withBuffer`, `*File` I/O (`lib/io`), lossless surgical `updateMetadata` on `Png`/`Jpeg`/`Tiff`/`Wav`/`Flac`, O(1) streaming (`PngStream`/`JpegStream`/`TiffStream`/`WavStream`/`FlacStream`), uniform `decode`/`decodeWithLimits`/`decodeDocument*` and `Binary.order`. |
| **Networking & Security** (`net/addr`, `net`, `net/sim`, `tls`, `quic`, `http`, `zmtp`, `jupyter`, `pki`, `xmldsig`, `uri`, `idna`) | All socket protocols (`net`, `tls`, `quic`, `http`, `zmtp`, `jupyter`, `midi/net`) run on `lib/net` (`NetDeadline`, `NetLoop`, `SimNet`), `Tls.toStream` + `Quic.toStream`, `Uri` over `IpAddr` + `Idna`, shared `MediaType`, `XmlDsig` over `lib/pki` types directly. |

---

## Updated Portability Tiers, Dependency DAG & 16-Area Taxonomy

### Portability Tiers (`D13`)
- **Tier A -- 6-host native-Basis tested (`libhosts.sml`):**
  - *Core foundations (0-dep / `binary`-only):* `collections`, `binary`,
    `checksum`, `source`, `io`, `unicode`, `digest`, `random`, `net/addr`.
  - *Portable libraries:* `test/property`, `test/property/basis`, `test/unit`,
    `pretty`, `entities`, `encoding` (candidate), `idna` *(promoted!)*, `uri`
    *(promoted!)*, `regex` *(tested directly!)*, `json`, `json/path`, `jsonrpc`,
    `lsp`, `dap`, `markdown` *(restored after `markdown/frontmatter` split!)*,
    `terminal`, `language/c`, `language/cpp`, `ffi/marshal` *(0 SML/NJ
    deviations!)*, `ffi/model`, `ffi/win32/common` (plus deferred `compiler`).
- **Tier B -- Rune-targeted, `ExampleProjects` `Ordinary` (`cross/@examples`):**
  `encoding`, `xml`, `xlink`, `xinclude`, `xdm`, `xpath`, `xsd`, `xquery`,
  `xslt`, `xproc` *(after checking `relaxng` boundary)*, `css`, `color`,
  `geom2d`, `compress`, `icc`, `exif`, `image`, `png`, `jpeg`, `tiff`,
  `opentype`, `svg` *(clean after `svg/draw` split!)*, `pdf` *(clean after
  `pdf/draw` & `pdf/xmp` splits!)*.
- **Tier C -- Explicitly `RuneOnly` (`AGENTS.md`):**
  `rational`, `bdd`, `fd`, `simplex`, `math`, `realinf`, `calendar`, `finance`,
  `logic`, `geom3d`, `font`, `draw`, `svg/draw`, `pdf/draw`, `pdf/xmp`, `plot`,
  `html`, `sgml`, `yaml`, `toml`, `ini`, `markdown/frontmatter`, `asn1`,
  `asn1/xer`, `asn1/jer`, `relaxng`, `mathml`, `rdf`, `rdf/http`, `rdf/sqlite`,
  `sqlite`, `archive`, `zip`, `arj`, `lha`, `7z`, `tar`, `formula`, `opc`,
  `ooxml`, `odf/package`, `odf`, `crypto`, `pki`, `xmldsig`, `net`, `net/sim`,
  `tls`, `quic`, `http`, `zmtp`, `jupyter`, `riff`, `ogg`, `audio`, `wav`,
  `flac`, `midi`, `midi/net` (plus deferred `language/{haskell,prolog,scheme}`).

### Clean Target Dependency DAG

```mermaid
flowchart LR
  subgraph T0["Tier A Core Foundations (6-host portable)"]
    col["collections (+PQ, LruCache, Glob)"]
    bin["binary (+ByteReader, BitReader/Writer, Pem, Leb128)"]
    chk["checksum (Crc*, Adler32, Xxh*, Fnv1a, Murmur2)"]
    src["source (SourcePos)"]
    io["io (FileIo, ByteSource, ByteSink, PullBuf)"]
    uni["unicode (UCD 18.0, Bidi, LB, Script, Bcp47)"]
    dig["digest (pure crypto + streaming HMAC)"]
    rnd["random"]
    naddr["net/addr"]
  end

  subgraph T1["Tier A/B Text, Web & Media Foundations"]
    enc["encoding (unified core)"]
    idna["idna (Tier A)"]
    uri["uri (Tier A, -> net/addr)"]
    reg["regex (Tier A)"]
    json["json (no regex!) -> json/path"]
    md["markdown (Tier A) -> markdown/frontmatter"]
    css["css (DOM_TREE, no xml/uri!)"]
    xml["xml -> xdm..xproc, sgml, html"]
    cmp["compress (-> checksum, no CRCs)"]
    img["color -> icc -> image (+Probe, Resample) -> png/jpeg/tiff"]
    svg["svg (9 reqs!) -> svg/draw"]
    pdf["pdf -> pdf/draw, pdf/xmp"]
  end

  subgraph T2["Tier C Archives, Office, Net/Security & Audio/Math"]
    arc["archive (-> io) -> zip/arj/lha/7z/tar"]
    asn["asn1 (no xml/json!) -> asn1/xer, asn1/jer"]
    sec["crypto -> pki -> xmldsig"]
    net["net -> net/sim, tls, quic, http, zmtp, jupyter"]
    off["formula + opc/ooxml + odf/package/odf"]
    aud["riff, ogg (-> checksum!) -> audio (-> math), wav, flac, midi"]
    mth["rational -> math, realinf, calendar, finance, font -> draw, mathml, plot"]
    db["sqlite, rdf -> rdf/http, rdf/sqlite"]
  end

  bin --> io
  uni --> enc
  uni --> idna
  uni --> uri
  naddr --> uri
  idna --> uri
  uni --> reg
  src --> json
  io --> json
  src --> md
  src --> css
  src --> xml
  chk --> cmp
  chk --> aud
  io --> arc
  cmp --> arc
  dig --> sec
  asn --> sec
  sec --> net
  naddr --> net
  arc --> off
  mth --> off
  img --> svg
  img --> pdf
```

### Clean 16-Area `docs/lib/README.md` Taxonomy (`D13`)

Every `lib/*/README.md` `<!-- Area: ... -->` AND every `lib/*/*_sig.sml` `Area:`
doc comment MUST match one of these exact 16 area names, ordered cleanly in
`Makefile` `DOCS_OVERVIEW`:

| # | Area Name | Libraries (in `DOCS_OVERVIEW` order) |
|---|---|---|
| 1 | `The Basis Library` | `basis` |
| 2 | `Data structures, binary, and I/O` | `collections`, `binary`, `checksum`, `source`, `io` |
| 3 | `Testing` | `random`, `test/property`, `test/property/basis`, `test/unit`, `test/runner` |
| 4 | `Text and terminals` | `unicode`, `encoding`, `entities`, `pretty`, `markdown`, `markdown/frontmatter`, `terminal` |
| 5 | `Data formats` | `json`, `json/path`, `yaml`, `toml`, `ini`, `asn1`, `asn1/xer`, `asn1/jer`, `formula`, `opc`, `ooxml`, `odf/package`, `odf` |
| 6 | `XML and Web` | `idna`, `uri`, `regex`, `sgml`, `xml`, `xlink`, `xinclude`, `xdm`, `xpath`, `xsd`, `relaxng`, `xquery`, `xslt`, `xproc`, `css`, `html`, `mathml`, `xmldsig`, `rdf`, `rdf/http` |
| 7 | `Networking and protocols` | `net/addr`, `net`, `net/sim`, `tls`, `quic`, `http`, `zmtp`, `jsonrpc`, `lsp`, `dap`, `jupyter`, `midi/net` |
| 8 | `Cryptography and digests` | `digest`, `crypto`, `pki` |
| 9 | `Compression and archives` | `compress`, `archive`, `zip`, `arj`, `lha`, `7z`, `tar` |
| 10 | `Audio and MIDI` | `riff`, `ogg`, `audio`, `wav`, `flac`, `midi` |
| 11 | `Graphics` | `color`, `geom2d`, `geom3d`, `svg`, `svg/draw`, `icc`, `exif`, `image`, `png`, `jpeg`, `tiff`, `opentype`, `font`, `draw`, `pdf`, `pdf/draw`, `pdf/xmp`, `plot` |
| 12 | `Databases` | `sqlite`, `rdf/sqlite` |
| 13 | `Mathematics, time, and finance` | `math`, `rational`, `realinf`, `calendar`, `finance` |
| 14 | `Logic and solvers` | `logic`, `bdd`, `fd`, `simplex` |
| 15 | `Compiler and languages` | `compiler`, `language/c`, `language/cpp`, `language/haskell`, `language/prolog`, `language/scheme` |
| 16 | `Foreign interfaces` | `ffi/model`, `ffi/marshal`, `ffi/runtime`, `ffi/win32/common`, `ffi/win32/model`, `ffi/win32/mock`, `sdl`, `ffi/win32/sdldriver`, `ffi/win32/native` |

---

## Verbatim Compiler- and `runedoc`-Verified Public Signatures

Every signature below was materialized and verified against `RUNE_LINT=2
bin/rune --basis-check`, `bin/runedoc --lint` (0 diagnostics), `bin/runedoc
--out` (0 summary overflows), and `RUNE_LINT=2 bin/rune --typecheck-only` on all
20 generated signature example programs.

### Part A: New Library `lib/source` (0 deps, 6-host Tier A)

#### A.0 `lib/source/library.build`

```sml
(* Portable source positions, spans, and structured diagnostic rendering
   shared across data formats, markup, and language front ends
   (docs/plans/lib/lib-refactor2.md). *)
exports (signature SOURCE_POS, structure SourcePos)
annotate "demand" in
  source_pos_sig.sml
  source_pos.sml
end
```

#### A.1 `lib/source/source_pos_sig.sml` (`SOURCE_POS`)

```sml
(* Portable source positions, byte/bit spans, and caret-underlined diagnostic
   rendering shared across parsers, validators, and lossless CST editors.

   Byte offsets use `IntInf.int` for large-stream safety on both 31-bit and
   63-bit hosts (`bitOffset` is `0` for byte-oriented formats and `0..7` for
   bit-oriented formats such as ASN.1 PER). Line and column numbers are
   1-based, with columns counted in Unicode scalar values.

   Area: Data structures, binary, and I/O *)
signature SOURCE_POS =
sig
  (* A point in a text or binary stream. *)
  type pos = {
    byteOffset : IntInf.int,
    bitOffset : int,
    line : int,
    column : int
  }

  (* A source range between `startPos` and `endPos`, optionally tagged with a
     file, stream, or entity name. *)
  type span = {
    source : string option,
    startPos : pos,
    endPos : pos
  }

  (* Generic diagnostic record parameterized by domain error category `'cat`. *)
  type 'cat diagnostic = {
    category : 'cat,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* The initial position at byte 0, bit 0, line 1, column 1.

     Example: `#line SourcePos.start = 1 andalso #column SourcePos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name.

     Example: `#source SourcePos.emptySpan = NONE` *)
  val emptySpan : span

  (* `atByte (source, offset)` constructs a zero-width binary span at `offset`. *)
  val atByte : string option * IntInf.int -> span

  (* `byteRange (source, lo, hi)` constructs a binary span from `lo` to `hi`. *)
  val byteRange : string option * IntInf.int * IntInf.int -> span

  (* `spanAt (source, p)` constructs a zero-width span at position `p`. *)
  val spanAt : string option * pos -> span

  (* `spanBetween (a, b)` merges spans `a` and `b` from `#startPos a` to `#endPos b`. *)
  val spanBetween : span * span -> span

  (* `formatPos p` formats `p` as `"line:column"` (or `"byte N"` when `line = 0`).

     Example: `SourcePos.formatPos SourcePos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatSpan sp` formats `sp` with its source name if present.

     Example: `SourcePos.formatSpan {source = SOME "a.json", startPos = SourcePos.start, endPos = SourcePos.start} = "a.json:1:1"` *)
  val formatSpan : span -> string

  (* `extractLine (src, lineNum)` returns 1-based line `lineNum` of `src` without its trailing newline, or `NONE`.

     Example: `SourcePos.extractLine ("a\nb\nc", 2) = SOME "b"` *)
  val extractLine : string * int -> string option

  (* `formatDiagnostic categoryToString d` formats `d` as a single diagnostic line.

     Example: `SourcePos.formatDiagnostic (fn s => s) {category = "Syntax", code = "E001", message = "bad", span = {source = SOME "a.json", startPos = SourcePos.start, endPos = SourcePos.start}, context = NONE} = "a.json:1:1: [Syntax/E001] bad"` *)
  val formatDiagnostic : ('cat -> string) -> 'cat diagnostic -> string

  (* `formatDiagnosticWithSource categoryToString (src, d)` formats `d` followed by the offending line and caret underline. *)
  val formatDiagnosticWithSource : ('cat -> string) -> string * 'cat diagnostic -> string

  (* `formatHexDump (bytes, offset, window)` formats a hex-and-ASCII excerpt around byte `offset` for binary diagnostics. *)
  val formatHexDump : Word8Vector.vector * IntInf.int * int -> string
end
```

### Part B: New Library `lib/checksum` (0 deps, 6-host Tier A)

#### B.0 `lib/checksum/library.build`

```sml
(* Portable zero-dependency non-cryptographic checksums and fast hashes:
   CRC-8, CRC-16 (IBM/ARC, CCITT/XMODEM, BUYPASS/FLAC), CRC-32 (IEEE 802.3,
   Ogg, BZip2), CRC-64-XZ, Adler-32, xxHash32, xxHash64, FNV-1a, and MurmurHash2
   (docs/plans/lib/lib-refactor2.md). *)
exports (signature CHECKSUM, signature CRC32,
         structure Crc8,
         structure Crc16Ibm, structure Crc16Ccitt, structure Crc16Buypass,
         structure Crc32, structure Crc32Ogg, structure Crc32Bzip2,
         structure Crc64Xz, structure Adler32,
         signature XXHASH, structure Xxh32, structure Xxh64,
         signature FNV1A, structure Fnv1a,
         signature MURMUR2, structure Murmur2)
annotate "demand" in
  checksum_sig.sml
  crc32_sig.sml
  crc8.sml
  crc16.sml
  crc32.sml
  crc64.sml
  adler32.sml
  xxhash_sig.sml
  xxh32.sml
  xxh64.sml
  fnv1a_sig.sml
  fnv1a.sml
  murmur2_sig.sml
  murmur2.sml
end
```

#### B.1 `lib/checksum/checksum_sig.sml` (`CHECKSUM`)

```sml
(* Uniform incremental and one-shot byte checksum interface.

   Implemented by `Crc8`, `Crc16Ibm`, `Crc16Ccitt`, `Crc16Buypass`, `Crc32`,
   `Crc32Ogg`, `Crc32Bzip2`, `Crc64Xz`, and `Adler32`.

   Area: Data structures, binary, and I/O *)
signature CHECKSUM =
sig
  (* Checksum state and output word type (`Word8.word`, `Word32.word`, or `Word64.word`). *)
  eqtype value

  (* Initial running checksum state before any bytes are incorporated. *)
  val init : value

  (* `updateByte (st, b)` advances running checksum state `st` by byte `b`. *)
  val updateByte : value * Word8.word -> value

  (* `updateSlice (st, sl)` advances running checksum state `st` over immutable slice `sl`. *)
  val updateSlice : value * Word8VectorSlice.slice -> value

  (* `update (st, v)` advances running checksum state `st` over byte vector `v`. *)
  val update : value * Word8Vector.vector -> value

  (* `updateArraySlice (st, sl)` advances running checksum state `st` over mutable slice `sl`. *)
  val updateArraySlice : value * Word8ArraySlice.slice -> value

  (* `finish st` finalizes running checksum state `st` (identity when no final XOR applies).

     Example: `Crc32.finish (Crc32.update (Crc32.init, Byte.stringToBytes "123456789")) = 0wxCBF43926` *)
  val finish : value -> value

  (* `compute v` computes the checksum of byte vector `v`.

     Example: `Crc8.compute (Byte.stringToBytes "123456789") = 0wxF4` *)
  val compute : Word8Vector.vector -> value

  (* `computeSlice sl` computes the checksum of slice `sl` without copying. *)
  val computeSlice : Word8VectorSlice.slice -> value

  (* `computeString s` computes the checksum of the raw bytes of string `s`.

     Example: `Adler32.computeString "Wikipedia" = 0wx11E60398` *)
  val computeString : string -> value
end
```

#### B.2 `lib/checksum/crc32_sig.sml` (`CRC32`)

```sml
(* IEEE 802.3 CRC-32 checksum (RFC 1952, reflected polynomial `0xEDB88320`)
   with O(log n) GF(2) stream combination for parallel and ZIP64 streams.

   Area: Data structures, binary, and I/O *)
signature CRC32 =
sig
  include CHECKSUM where type value = Word32.word

  (* `combine (crc1, crc2, len2)` computes the CRC-32 of `v1 ^ v2` from `crc1 = compute v1`, `crc2 = compute v2`, and `len2 = length v2`.

     Raises: `Domain` if `len2 < 0`.

     Example: `Crc32.combine (Crc32.computeString "1234", Crc32.computeString "56789", IntInf.fromInt 5) = Crc32.computeString "123456789"` *)
  val combine : Word32.word * Word32.word * IntInf.int -> Word32.word
end
```

#### B.3 `lib/checksum/xxhash_sig.sml` (`XXHASH`)

```sml
(* Seeded streaming and one-shot xxHash (`Xxh32` for LZ4, `Xxh64` for Zstandard).

   Area: Data structures, binary, and I/O *)
signature XXHASH =
sig
  (* Mutable or persistent streaming xxHash accumulator. *)
  type state

  (* Output hash word (`Word32.word` for `Xxh32`, `Word64.word` for `Xxh64`). *)
  eqtype digest

  (* `init seed` initializes a streaming xxHash state with `seed`. *)
  val init : digest -> state

  (* `updateSlice (st, sl)` absorbs slice `sl` into `st`. *)
  val updateSlice : state * Word8VectorSlice.slice -> state

  (* `update (st, v)` absorbs vector `v` into `st`. *)
  val update : state * Word8Vector.vector -> state

  (* `updateArraySlice (st, sl)` absorbs mutable slice `sl` into `st`. *)
  val updateArraySlice : state * Word8ArraySlice.slice -> state

  (* `finish st` returns the finalized xxHash digest without mutating earlier snapshots. *)
  val finish : state -> digest

  (* `hash (seed, v)` computes the one-shot xxHash of `v` with `seed`.

     Example: `Xxh32.hash (0w0, Byte.stringToBytes "") = 0wx02CC5D05` *)
  val hash : digest * Word8Vector.vector -> digest

  (* `hashSlice (seed, sl)` computes the one-shot xxHash of `sl` with `seed`. *)
  val hashSlice : digest * Word8VectorSlice.slice -> digest

  (* `hashString (seed, s)` computes the one-shot xxHash of raw bytes of `s` with `seed`. *)
  val hashString : digest * string -> digest
end
```

#### B.4 `lib/checksum/fnv1a_sig.sml` (`FNV1A`)

```sml
(* Portable 32-bit and 64-bit FNV-1a non-cryptographic hashes (relocated from `lib/digest`).

   Area: Data structures, binary, and I/O *)
signature FNV1A =
sig
  (* Initial 32-bit FNV-1a offset basis (`0wx811C9DC5`). *)
  val init32 : Word32.word

  (* `updateByte32 (h, b)` updates 32-bit FNV-1a state `h` with byte `b`. *)
  val updateByte32 : Word32.word * Word8.word -> Word32.word

  (* `updateSlice32 (h, sl)` updates 32-bit FNV-1a state `h` over `sl`. *)
  val updateSlice32 : Word32.word * Word8VectorSlice.slice -> Word32.word

  (* `hash32 s` computes the 32-bit FNV-1a hash of string `s`.

     Example: `Fnv1a.hash32 "" = Fnv1a.init32` *)
  val hash32 : string -> Word32.word

  (* `hashBytes32 v` computes the 32-bit FNV-1a hash of `v`. *)
  val hashBytes32 : Word8Vector.vector -> Word32.word

  (* Initial 64-bit FNV-1a offset basis (`0wxCBF29CE484222325`). *)
  val init64 : Word64.word

  (* `updateByte64 (h, b)` updates 64-bit FNV-1a state `h` with byte `b`. *)
  val updateByte64 : Word64.word * Word8.word -> Word64.word

  (* `updateSlice64 (h, sl)` updates 64-bit FNV-1a state `h` over `sl`. *)
  val updateSlice64 : Word64.word * Word8VectorSlice.slice -> Word64.word

  (* `hash64 s` computes the 64-bit FNV-1a hash of string `s`.

     Example: `Fnv1a.hash64 "" = Fnv1a.init64` *)
  val hash64 : string -> Word64.word

  (* `hashBytes64 v` computes the 64-bit FNV-1a hash of `v`. *)
  val hashBytes64 : Word8Vector.vector -> Word64.word
end
```

#### B.5 `lib/checksum/murmur2_sig.sml` (`MURMUR2`)

```sml
(* 32-bit MurmurHash2 non-cryptographic hash (relocated from `lib/digest`).

   Area: Data structures, binary, and I/O *)
signature MURMUR2 =
sig
  (* `hash {seed, data}` computes the 32-bit MurmurHash2 of byte vector `data` with `seed`.

     Example: `Murmur2.hash {seed = 0w0, data = Byte.stringToBytes ""} = 0w0` *)
  val hash : {seed : Word32.word, data : Word8Vector.vector} -> Word32.word

  (* `hashSlice {seed, slice}` computes the 32-bit MurmurHash2 of slice `slice` with `seed`. *)
  val hashSlice : {seed : Word32.word, slice : Word8VectorSlice.slice} -> Word32.word

  (* `hashString {seed, data}` computes the 32-bit MurmurHash2 of string `data` with `seed`. *)
  val hashString : {seed : Word32.word, data : string} -> Word32.word
end
```

### Part C: New Library `lib/io` (`requires binary`, 6-host Tier A)

#### C.0 `lib/io/library.build`

```sml
(* Portable file I/O, atomic file replacement, 64-bit random-access byte
   sources and sinks, and 1-byte-chunk-invariant pull buffers shared across
   data formats, archives, media codecs, and document libraries
   (docs/plans/lib/lib-refactor2.md). *)
requires binary end
exports (signature BYTE_SOURCE, structure ByteSource,
         signature BYTE_SINK, structure ByteSink,
         signature FILE_IO, structure FileIo,
         signature PULL_BUF, structure PullBuf)
annotate "demand" in
  byte_source_sig.sml
  byte_source.sml
  byte_sink_sig.sml
  byte_sink.sml
  file_io_sig.sml
  file_io.sml
  pull_buf_sig.sml
  pull_buf.sml
end
```

#### C.1 `lib/io/byte_source_sig.sml` (`BYTE_SOURCE`)

```sml
(* Cross-platform 64-bit random-access read-only byte sources (promoted from
   `lib/archive` `ArchiveIo`).

   Area: Data structures, binary, and I/O *)
signature BYTE_SOURCE =
sig
  (* A random-access read-only byte source with known total byte length. *)
  type source

  (* `fromBytes v` wraps `v` as a zero-copy in-memory random-access source.

     Example: `ByteSource.size (ByteSource.fromBytes (Byte.stringToBytes "abc")) = IntInf.fromInt 3` *)
  val fromBytes : Word8Vector.vector -> source

  (* `fromFile path` opens `path` for 64-bit random-access reading via `BinPrimIO`.

     Raises: `IO.Io` if `path` cannot be opened or is not seekable. *)
  val fromFile : string -> source

  (* `fromReader {size, readAt, close}` wraps a custom random-access reader. *)
  val fromReader : {
    size : IntInf.int,
    readAt : IntInf.int * int -> Word8Vector.vector,
    close : unit -> unit
  } -> source

  (* `concatSources srcs` creates a virtual 64-bit random-access source spanning `srcs` in order.

     Handles partial short reads cleanly without skipping unread trailing bytes
     and closes every underlying source when closed. *)
  val concatSources : source list -> source

  (* `size src` returns the total byte length of `src`. *)
  val size : source -> IntInf.int

  (* `readAt (src, offset, len)` reads up to `len` bytes starting at `offset`.

     Raises: `Subscript` if `offset < 0` or `len < 0`. *)
  val readAt : source * IntInf.int * int -> Word8Vector.vector

  (* `readExact (src, offset, len)` reads exactly `len` bytes starting at `offset`.

     Raises: `IO.Io` if fewer than `len` bytes are available. *)
  val readExact : source * IntInf.int * int -> Word8Vector.vector

  (* `close src` releases any underlying handle (idempotent). *)
  val close : source -> unit
end
```

#### C.2 `lib/io/byte_sink_sig.sml` (`BYTE_SINK`)

```sml
(* Sequential and seekable byte sinks with bounded in-memory buffers and
   fixed-memory range copying (promoted from `lib/archive` `ArchiveIo`).

   Area: Data structures, binary, and I/O *)
signature BYTE_SINK =
sig
  (* A sequential byte sink with optional random-access backpatching support. *)
  type sink

  (* Raised when a bounded sink would exceed its configured `maxBytes` cap. *)
  exception CapacityExceeded

  (* `toBytes ()` allocates an in-memory seekable sink and a finalizer returning the written vector.

     Example: `let val (s, finish) = ByteSink.toBytes () in ByteSink.writeBytes (s, Byte.stringToBytes "hi"); Byte.bytesToString (finish ()) end = "hi"` *)
  val toBytes : unit -> sink * (unit -> Word8Vector.vector)

  (* `toBytesBounded maxBytes` allocates an in-memory seekable sink capped at `maxBytes`.

     Raises: `Domain` if `maxBytes < 0`; writes exceeding `maxBytes` raise `CapacityExceeded`. *)
  val toBytesBounded : int -> sink * (unit -> Word8Vector.vector)

  (* `toFile path` opens or truncates `path` as a seekable binary file sink. *)
  val toFile : string -> sink

  (* `toOutstream out` wraps a sequential non-seekable `BinIO.outstream` as a sink. *)
  val toOutstream : BinIO.outstream -> sink

  (* `toWriter {write, seekAndWrite, flush, close}` wraps a custom byte sink. *)
  val toWriter : {
    write : Word8VectorSlice.slice -> unit,
    seekAndWrite : (IntInf.int * Word8VectorSlice.slice -> unit) option,
    flush : unit -> unit,
    close : unit -> unit
  } -> sink

  (* `position s` returns the total sequential bytes written to `s`. *)
  val position : sink -> IntInf.int

  (* `isSeekable s` is `true` iff `s` supports `patchAt`. *)
  val isSeekable : sink -> bool

  (* `writeSlice (s, sl)` appends slice `sl` to `s`. *)
  val writeSlice : sink * Word8VectorSlice.slice -> unit

  (* `writeBytes (s, v)` appends vector `v` to `s`. *)
  val writeBytes : sink * Word8Vector.vector -> unit

  (* `patchAt (s, offset, sl)` overwrites bytes at `offset` and restores the cursor.

     Raises: `IO.Io` if `s` is not seekable. *)
  val patchAt : sink * IntInf.int * Word8VectorSlice.slice -> unit

  (* `flush s` flushes buffered output to the underlying device. *)
  val flush : sink -> unit

  (* `close s` flushes and closes `s` (idempotent). *)
  val close : sink -> unit

  (* `copyRange {src, offset, length, dst}` streams `length` bytes from `src` into `dst` in fixed 64 KiB chunks. *)
  val copyRange : {
    src : ByteSource.source,
    offset : IntInf.int,
    length : IntInf.int,
    dst : sink
  } -> unit
end
```

#### C.3 `lib/io/file_io_sig.sml` (`FILE_IO`)

```sml
(* Portable bounded file reads and crash-atomic file replacement over the
   Standard ML Basis Library (replacing nine ad-hoc POSIX and `BinIO` copies
   across data formats and archives).

   Area: Data structures, binary, and I/O *)
signature FILE_IO =
sig
  (* Raised when a bounded read exceeds its configured byte limit. *)
  exception FileTooLarge of {path : string, limit : IntInf.int}

  (* `readBytes path` reads the entire contents of `path` as raw bytes. *)
  val readBytes : string -> Word8Vector.vector

  (* `readBytesBounded (maxBytes, path)` reads `path` strictly capped at `maxBytes` bytes.

     Raises: `FileTooLarge` if `path` exceeds `maxBytes`; `Domain` if `maxBytes < 0`. *)
  val readBytesBounded : IntInf.int * string -> Word8Vector.vector

  (* `readText path` reads the entire contents of `path` as a raw `string`. *)
  val readText : string -> string

  (* `readTextBounded (maxBytes, path)` reads `path` as a `string` capped at `maxBytes` bytes.

     Raises: `FileTooLarge` if `path` exceeds `maxBytes`. *)
  val readTextBounded : IntInf.int * string -> string

  (* `writeBytes (path, data)` writes `data` directly to `path`. *)
  val writeBytes : string * Word8Vector.vector -> unit

  (* `writeText (path, text)` writes `text` directly to `path`. *)
  val writeText : string * string -> unit

  (* `withAtomicFile path f` runs `f` on a sibling temp sink, flushes, closes, and atomically renames onto `path`.

     Removes the temporary file if `f` or the rename raises an exception. *)
  val withAtomicFile : string -> (ByteSink.sink -> 'a) -> 'a

  (* `writeBytesAtomic (path, data)` atomically replaces `path` with `data`. *)
  val writeBytesAtomic : string * Word8Vector.vector -> unit

  (* `writeTextAtomic (path, text)` atomically replaces `path` with `text`. *)
  val writeTextAtomic : string * string -> unit
end
```

#### C.4 `lib/io/pull_buf_sig.sml` (`PULL_BUF`)

```sml
(* 1-byte-chunk-invariant incremental byte pull buffer for streaming parsers
   and archive readers.

   Area: Data structures, binary, and I/O *)
signature PULL_BUF =
sig
  (* A mutable incremental byte pull buffer. *)
  type t

  (* Raised when `takeExact` reaches end-of-stream with fewer than requested bytes. *)
  exception UnexpectedEof of {wanted : int, got : int}

  (* Raised when total bytes read would exceed a configured `maxBytes` cap. *)
  exception StreamLimitExceeded of {limit : IntInf.int}

  (* `fromChunks {nextChunk, maxBytes}` creates a pull buffer reading slices from `nextChunk`, capped at `maxBytes` if `SOME`.

     Example: `let val done = ref false val pb = PullBuf.fromChunks {nextChunk = fn () => if !done then NONE else (done := true; SOME (Word8VectorSlice.full (Byte.stringToBytes "ab"))), maxBytes = NONE} in Word8Vector.length (PullBuf.takeExact (pb, 2)) = 2 end` *)
  val fromChunks : {
    nextChunk : unit -> Word8VectorSlice.slice option,
    maxBytes : IntInf.int option
  } -> t

  (* `fromBytes v` wraps byte vector `v` as a pull buffer. *)
  val fromBytes : Word8Vector.vector -> t

  (* `fromInstream {instream, chunkSize, maxBytes}` wraps `BinIO.instream` as a pull buffer. *)
  val fromInstream : {
    instream : BinIO.instream,
    chunkSize : int,
    maxBytes : IntInf.int option
  } -> t

  (* `available pb` returns the number of currently buffered unread bytes. *)
  val available : t -> int

  (* `isEof pb` returns `true` iff no unread bytes remain and the source has ended. *)
  val isEof : t -> bool

  (* `totalRead pb` returns total bytes consumed from `pb` so far. *)
  val totalRead : t -> IntInf.int

  (* `ensure (pb, n)` pulls chunks until at least `n` bytes are buffered or EOF is reached; returns actual buffered count. *)
  val ensure : t * int -> int

  (* `peekByte (pb, i)` peeks at buffered byte `i` (`0`-based), pulling chunks if needed, or `NONE` at EOF. *)
  val peekByte : t * int -> Word8.word option

  (* `takeExact (pb, n)` consumes and returns exactly `n` bytes.

     Raises: `UnexpectedEof` if fewer than `n` bytes remain; `Domain` if `n < 0`. *)
  val takeExact : t * int -> Word8Vector.vector

  (* `takeUpTo (pb, n)` consumes and returns up to `n` bytes (`0` bytes only at EOF). *)
  val takeUpTo : t * int -> Word8Vector.vector

  (* `drop (pb, n)` skips up to `n` bytes and returns the number of bytes actually skipped. *)
  val drop : t * IntInf.int -> IntInf.int
end
```

### Part D: New Library `lib/formula` (`requires collections unicode calendar math`, Tier C)

#### D.0 `lib/formula/library.build`

```sml
(* Shared spreadsheet formula AST, parser, serializer, relative address
   shifter, and pure-SML evaluator parameterized over ECMA-376 Excel A1/R1C1
   and OASIS OpenFormula dialects (docs/plans/lib/lib-refactor2.md). *)
requires collections unicode calendar math end
exports (signature FORMULA, structure Formula)
annotate "demand" in
  formula_sig.sml
  formula.sml
end
```

#### D.1 `lib/formula/formula_sig.sml` (`FORMULA`)

```sml
(* Shared spreadsheet formula lexer, parser, AST, dialect converter, relative
   address shifter, dependency extractor, and pure-SML evaluator for both
   ECMA-376 SpreadsheetML (`ExcelA1`) and OASIS OpenFormula (`OpenFormula`).

   Cell coordinates use canonical 0-based indices (`col = 0` is `"A"`,
   `row = 0` is row `1`), eliminating the 0-based vs 1-based drift between
   `lib/ooxml` and `lib/odf`.

   Area: Data formats *)
signature FORMULA =
sig
  (* Concrete formula syntax dialect. *)
  datatype dialect = ExcelA1 | OpenFormula

  (* Spreadsheet date-serial epoch convention. *)
  datatype date_epoch =
      EpochExcel1900       (* 1899-12-31 with Lotus 1900-02-29 leap-year bug *)
    | EpochExcel1904       (* 1904-01-01 *)
    | EpochNullDate of CivilDate.t  (* ODF `<table:null-date>`, e.g. 1899-12-30 *)

  (* A canonical 0-based worksheet cell coordinate (`col >= 0`, `row >= 0`). *)
  type cell_ref = {
    col : int,
    row : int,
    colAbs : bool,
    rowAbs : bool
  }

  (* Worksheet cell, range, 3D sheet range, full row/column, or structured table reference. *)
  datatype area_ref =
      SingleCell of {sheet : string option, sheetAbs : bool, endSheet : string option, cell : cell_ref}
    | CellRange of {sheet : string option, sheetAbs : bool, endSheet : string option, topLeft : cell_ref, bottomRight : cell_ref}
    | ColRange of {sheet : string option, col1 : int, abs1 : bool, col2 : int, abs2 : bool}
    | RowRange of {sheet : string option, row1 : int, abs1 : bool, row2 : int, abs2 : bool}
    | StructRef of {table : string option, spec : string}

  (* Standard spreadsheet evaluation errors. *)
  datatype formula_error =
      ErrNull | ErrDiv0 | ErrValue | ErrRef | ErrName | ErrNum | ErrNA
    | ErrGettingData | ErrSpill | ErrCalc | ErrCode of int

  (* Runtime value produced by formula evaluation. *)
  datatype value =
      VEmpty
    | VNum of real
    | VStr of string
    | VBool of bool
    | VErr of formula_error
    | VArray of value list list

  (* Dialect-independent spreadsheet formula abstract syntax tree. *)
  datatype expr =
      ENum of real
    | EStr of string
    | EBool of bool
    | EErr of formula_error
    | ERef of area_ref
    | EName of {sheet : string option, name : string}
    | EArray of expr list list
    | EUnary of string * expr
    | EBinary of string * expr * expr
    | EPostfix of string * expr
    | ECall of string * expr list
    | EMissingArg

  (* Raised on lexical or syntactic formula errors. *)
  exception FormulaError of {offset : int, message : string}

  (* Pure evaluation context for `eval`. *)
  type eval_env = {
    currentSheet : string,
    currentCell : {row : int, col : int},
    dateEpoch : date_epoch,
    resolveCell : string * int * int -> value,
    resolveName : string option * string -> expr option,
    resolveStructRef : string option * string -> value option
  }

  (* Standard ODF default null-date epoch (`1899-12-30`, no Lotus 1900 bug). *)
  val odfDefaultEpoch : date_epoch

  (* `colToLetters col` converts 0-based column index `col` to letters (`0 -> "A"`, `26 -> "AA"`).

     Example: `Formula.colToLetters 0 = "A" andalso Formula.colToLetters 26 = "AA"` *)
  val colToLetters : int -> string

  (* `lettersToCol s` parses column letters into a 0-based column index.

     Example: `Formula.lettersToCol "AA" = SOME 26` *)
  val lettersToCol : string -> int option

  (* `parseA1 s` parses an A1 cell reference into a 0-based `cell_ref`. *)
  val parseA1 : string -> cell_ref option

  (* `formatA1 ref` formats a 0-based `cell_ref` in A1 notation. *)
  val formatA1 : cell_ref -> string

  (* `parseR1C1 {baseRow, baseCol} s` resolves an R1C1 reference relative to `(baseRow, baseCol)`. *)
  val parseR1C1 : {baseRow : int, baseCol : int} -> string -> cell_ref option

  (* `formatR1C1 {baseRow, baseCol} ref` formats `ref` in R1C1 notation. *)
  val formatR1C1 : {baseRow : int, baseCol : int} -> cell_ref -> string

  (* `parse dialect src` parses a formula in `dialect` (`ExcelA1` or `OpenFormula`).

     Example: `Formula.toString Formula.ExcelA1 (Formula.parse Formula.ExcelA1 "SUM(A1:A10) + 1") = "SUM(A1:A10)+1"` *)
  val parse : dialect -> string -> expr

  (* `toString dialect e` serializes `e` into canonical `dialect` syntax. *)
  val toString : dialect -> expr -> string

  (* `shift {dRow, dCol} e` translates all non-absolute cell references in `e` by `(dRow, dCol)`. *)
  val shift : {dRow : int, dCol : int} -> expr -> expr

  (* `referencedAreas e` returns all `area_ref`s referenced in `e`. *)
  val referencedAreas : expr -> area_ref list

  (* `dateToSerial epoch d` converts civil date `d` to a spreadsheet day serial under `epoch`. *)
  val dateToSerial : date_epoch -> CivilDate.t -> real

  (* `serialToDate epoch serial` converts a spreadsheet day serial back to a civil date. *)
  val serialToDate : date_epoch -> real -> CivilDate.t

  (* `eval env e` evaluates `e` under `env`. *)
  val eval : eval_env -> expr -> value

  (* `errorToString err` formats `err` as `"#DIV/0!"`, `"#N/A"`, etc.

     Example: `Formula.errorToString Formula.ErrDiv0 = "#DIV/0!"` *)
  val errorToString : formula_error -> string

  (* `parseError s` parses a spreadsheet error literal. *)
  val parseError : string -> formula_error option
end
```

### Part E: Verified Core Foundation & Cross-Library Delta Signatures

#### E.1 `lib/collections`: `PRIORITY_QUEUE`, `LRU_CACHE`, `GLOB`

```sml
(* Mutable dynamically resizing binary min-heap priority queue (`lib/collections`).

   Replaces hand-rolled binary heaps in graph topological sort, `lib/net/loop.sml`,
   and `lib/sqlite/sqlite_exec.sml`.

   Area: Data structures, binary, and I/O *)
signature PRIORITY_QUEUE =
sig
  (* A mutable binary min-heap ordered by caller comparator `cmp`. *)
  type 'a t

  (* `new cmp` allocates an empty priority queue ordered by `cmp` (least element popped first).

     Example: `let val q = PriorityQueue.new Int.compare in PriorityQueue.push (q, 3); PriorityQueue.push (q, 1); PriorityQueue.pop q = SOME 1 end` *)
  val new : ('a * 'a -> order) -> 'a t

  (* `size q` returns the number of elements in `q`. *)
  val size : 'a t -> int

  (* `isEmpty q` is `true` iff `size q = 0`. *)
  val isEmpty : 'a t -> bool

  (* `peek q` returns `SOME minElem` without removing it, or `NONE` if empty. *)
  val peek : 'a t -> 'a option

  (* `push (q, x)` inserts `x` into `q` in O(log n) time. *)
  val push : 'a t * 'a -> unit

  (* `pop q` removes and returns the least element of `q` in O(log n) time, or `NONE`. *)
  val pop : 'a t -> 'a option

  (* `replaceTop (q, x)` replaces the minimum element with `x` and restores heap order in one sift.

     Returns the previous minimum, or inserts `x` and returns `NONE` if `q` was empty. *)
  val replaceTop : 'a t * 'a -> 'a option

  (* `clear q` removes all elements from `q`. *)
  val clear : 'a t -> unit

  (* `toSortedList q` drains `q` into ascending sorted order. *)
  val toSortedList : 'a t -> 'a list
end
```

```sml
(* Mutable O(1) bounded Least-Recently-Used cache with entry and weight budgets (`lib/collections`).

   Replaces O(n) list-scan caches in `lib/font/font_raster.sml` and
   `lib/calendar/time_zone.sml`.

   Area: Data structures, binary, and I/O *)
signature LRU_CACHE =
sig
  (* The cache key type. *)
  type key

  (* A mutable O(1) LRU cache mapping `key` to `'a`. *)
  type 'a cache

  (* `new {maxEntries, maxWeight}` creates an LRU cache capped at `maxEntries` entries and optional `maxWeight` total weight.

     Raises: `Domain` if `maxEntries <= 0` or `maxWeight = SOME w` with `w <= 0`. *)
  val new : {maxEntries : int, maxWeight : int option} -> 'a cache

  (* `size c` returns the number of cached entries in `c`. *)
  val size : 'a cache -> int

  (* `totalWeight c` returns the summed weight of cached entries in `c`. *)
  val totalWeight : 'a cache -> int

  (* `find (c, k)` looks up `k`, promoting it to most-recently-used on hit. *)
  val find : 'a cache * key -> 'a option

  (* `peek (c, k)` looks up `k` without updating recency order. *)
  val peek : 'a cache * key -> 'a option

  (* `insert (c, k, v)` inserts `(k, v)` with weight `1`, evicting least-recently-used entries as needed. *)
  val insert : 'a cache * key * 'a -> unit

  (* `insertWeighted (c, k, v, weight)` inserts `(k, v)` with positive `weight`, evicting until budgets hold.

     Raises: `Domain` if `weight < 0`. *)
  val insertWeighted : 'a cache * key * 'a * int -> unit

  (* `remove (c, k)` removes `k` from `c` and returns its prior value, or `NONE`. *)
  val remove : 'a cache * key -> 'a option

  (* `clear c` removes all entries from `c`. *)
  val clear : 'a cache -> unit
end
```

```sml
(* Linear-time O(n * m) worst-case glob pattern matching supporting `*`, `?`,
   and `[...]` / `[!...]` / `[^...]` character classes (`lib/collections`).

   Replaces the exponential matcher in `lib/test/unit/filter.sml` and duplicates
   in `lib/test/runner/expectations.sml` and `lib/sqlite`.

   Area: Data structures, binary, and I/O *)
signature GLOB =
sig
  (* `matches (pattern, text)` reports whether `text` matches glob `pattern` in linear worst-case time.

     Example: `Glob.matches ("lib/*/test_[0-9]?.sml", "lib/io/test_4a.sml")` *)
  val matches : string * string -> bool

  (* `matchesCaseInsensitive (pattern, text)` matches ASCII case-insensitively. *)
  val matchesCaseInsensitive : string * string -> bool
end
```

Normalization summary for existing `lib/collections` signatures (`M2`):
- `ORD_MAP`: rename `numItems -> size`, `listItemsi -> toList`, `listKeys -> keys`, `listItems -> values`; add `equal`, `collate`, `exists`, `all`.
- `ORD_SET`: rename `numItems -> size`, `delete -> remove`; add `first`, `last`, `equal`, `compare`, `disjoint`, `exists`, `all`.
- `HASH_TABLE`: rename `create -> new`.
- `INTERN_TABLE`: rename `create -> new`, `count -> size`, `lookup -> find` (`int option`), and add raising `lookup` (`NotFound`).
- `DYN_ARRAY`: add `fromList`, `fromVector`, `appi`, `foldli`, `foldr`, `peek`.
- `CHAR_BUF`: rename `contents -> toString`, align `newBounded {initial, maxLen}` with `ByteBuf`; add `isEmpty`, `sub`, `truncate`.

#### E.2 `lib/binary`: `BYTE_READER`, `BIT_READER`, `BIT_WRITER`, `PEM`, `LEB128`, Normalized `HEX`

*(Note: `BIT_READER` and `BIT_WRITER` live in separate files `bit_reader_sig.sml` -> `bit_reader.sml` -> `bit_writer_sig.sml` -> `bit_writer.sml` in `lib/binary/library.build` so Rune's demand loader resolves `BitReader.bit_order` in load order.)*

```sml
(* Bounds-checked sequential cursor over `Word8VectorSlice.slice` (`lib/binary`).

   Area: Data structures, binary, and I/O *)
signature BYTE_READER =
sig
  (* Immutable cursor over a slice of bytes. *)
  type t

  (* Raised when a read would advance past the end of the slice. *)
  exception Truncated of {offset : int, wanted : int, remaining : int}

  (* `fromSlice sl` creates a cursor at byte `0` of `sl`. *)
  val fromSlice : Word8VectorSlice.slice -> t

  (* `fromVector v` creates a cursor over all of `v`.

     Example: `let val (w, r) = ByteReader.readU16BE (ByteReader.fromVector (Word8Vector.fromList [0wx12, 0wx34])) in w = 0x1234 andalso ByteReader.isEmpty r end` *)
  val fromVector : Word8Vector.vector -> t

  (* `offset r` returns the bytes consumed so far. *)
  val offset : t -> int

  (* `remaining r` returns the unread bytes left in `r`. *)
  val remaining : t -> int

  (* `isEmpty r` is `true` iff `remaining r = 0`. *)
  val isEmpty : t -> bool

  (* `skip (r, n)` advances `r` by `n` bytes.

     Raises: `Truncated` if `n > remaining r`; `Domain` if `n < 0`. *)
  val skip : t * int -> t

  (* `readSlice (r, n)` returns the next `n` bytes as a zero-copy slice and advanced cursor. *)
  val readSlice : t * int -> Word8VectorSlice.slice * t

  (* `readBytes (r, n)` returns the next `n` bytes as a vector and advanced cursor. *)
  val readBytes : t * int -> Word8Vector.vector * t

  (* `readU8 r` reads an unsigned 8-bit integer (`0..255`). *)
  val readU8 : t -> int * t

  (* `readU16BE r` reads an unsigned 16-bit big-endian integer. *)
  val readU16BE : t -> int * t

  (* `readU16LE r` reads an unsigned 16-bit little-endian integer. *)
  val readU16LE : t -> int * t

  (* `readU32BE r` reads an unsigned 32-bit big-endian word. *)
  val readU32BE : t -> Word32.word * t

  (* `readU32LE r` reads an unsigned 32-bit little-endian word. *)
  val readU32LE : t -> Word32.word * t

  (* `readU64BE r` reads an unsigned 64-bit big-endian word. *)
  val readU64BE : t -> Word64.word * t

  (* `readU64LE r` reads an unsigned 64-bit little-endian word. *)
  val readU64LE : t -> Word64.word * t

  (* `readF32BE r` reads an IEEE-754 big-endian binary32 float. *)
  val readF32BE : t -> real * t

  (* `readF32LE r` reads an IEEE-754 little-endian binary32 float. *)
  val readF32LE : t -> real * t

  (* `readF64BE r` reads an IEEE-754 big-endian binary64 float. *)
  val readF64BE : t -> real * t

  (* `readF64LE r` reads an IEEE-754 little-endian binary64 float. *)
  val readF64LE : t -> real * t
end
```

```sml
(* Plain MSB-first and LSB-first bit-level reader for byte slices (`lib/binary`).

   Serves general bit-packed codecs (`lib/flac`, `lib/asn1` PER, plain
   `lib/compress` codecs); format-specific hot bit-pumps (DEFLATE, JPEG
   `0xFF00` stuffing, CCITT, Zstd reverse FSE) stay local for speed.

   Area: Data structures, binary, and I/O *)
signature BIT_READER =
sig
  (* Bit packing order within each byte. *)
  datatype bit_order = MsbFirst | LsbFirst

  (* Mutable bit reader over a byte slice. *)
  type t

  (* Raised when a bit read exceeds the end of the underlying slice. *)
  exception BitEof

  (* `fromSlice (ord, sl)` creates a bit reader over `sl` using `ord`. *)
  val fromSlice : bit_order * Word8VectorSlice.slice -> t

  (* `fromVector (ord, v)` creates a bit reader over `v` using `ord`.

     Example: `BitReader.readBits (BitReader.fromVector (BitReader.MsbFirst, Word8Vector.fromList [0wxA5]), 4) = 0wxA` *)
  val fromVector : bit_order * Word8Vector.vector -> t

  (* `bitPosition r` returns total bits consumed so far. *)
  val bitPosition : t -> int

  (* `remainingBits r` returns unread bits remaining in `r`. *)
  val remainingBits : t -> int

  (* `readBit r` reads 1 bit (`0` or `1`). Raises: `BitEof`. *)
  val readBit : t -> int

  (* `readBits (r, n)` reads `n` bits (`0 <= n <= 32`) as an unsigned `Word32.word`.

     Raises: `Domain` if `n < 0 orelse n > 32`; `BitEof` on truncation. *)
  val readBits : t * int -> Word32.word

  (* `readBits64 (r, n)` reads `n` bits (`0 <= n <= 64`) as `Word64.word`. *)
  val readBits64 : t * int -> Word64.word

  (* `readSigned (r, n)` reads an `n`-bit two's-complement signed integer (`1 <= n <= 64`) as `IntInf.int`. *)
  val readSigned : t * int -> IntInf.int

  (* `alignToByte r` discards `0..7` padding bits to reach the next byte boundary. *)
  val alignToByte : t -> unit
end
```

```sml
(* Plain MSB-first and LSB-first bit-level writer backed by an internal byte
   buffer (`lib/binary`).

   Area: Data structures, binary, and I/O *)
signature BIT_WRITER =
sig
  (* Mutable bit writer accumulating bits into a byte buffer. *)
  type t

  (* `new (ord, initialBytes)` allocates a bit writer in bit order `ord`.

     Example: `let val w = BitWriter.new (BitReader.MsbFirst, 8) in BitWriter.writeBits (w, 4, 0wxA); BitWriter.writeBits (w, 4, 0wx5); Word8Vector.sub (BitWriter.finish w, 0) = 0wxA5 end` *)
  val new : BitReader.bit_order * int -> t

  (* `bitLength w` returns the total number of bits written so far. *)
  val bitLength : t -> int

  (* `writeBit (w, b)` appends 1 bit (`0` or `1`). *)
  val writeBit : t * int -> unit

  (* `writeBits (w, n, v)` appends the low `n` bits (`0 <= n <= 32`) of `v`. *)
  val writeBits : t * int * Word32.word -> unit

  (* `writeBits64 (w, n, v)` appends the low `n` bits (`0 <= n <= 64`) of `v`. *)
  val writeBits64 : t * int * Word64.word -> unit

  (* `alignToByte w` pads `0..7` zero bits to complete the current byte. *)
  val alignToByte : t -> unit

  (* `finish w` pads any partial final byte with zeros and returns the written bytes. *)
  val finish : t -> Word8Vector.vector
end
```

```sml
(* RFC 7468 Privacy-Enhanced Mail (PEM) textual encapsulation codec
   (relocated out of `lib/asn1` into zero-dependency `lib/binary`).

   Area: Data structures, binary, and I/O *)
signature PEM =
sig
  (* A single PEM block (`-----BEGIN <label>----- ... -----END <label>-----`). *)
  type block = {
    label : string,
    headers : (string * string) list,
    bytes : Word8Vector.vector
  }

  (* Formatting options for PEM emission. *)
  type encode_options = {
    lineWidth : int,
    crlf : bool
  }

  (* Raised on malformed PEM boundaries, label mismatch, or invalid Base64 payload. *)
  exception PemError of {offset : int, message : string}

  (* Standard RFC 7468 emission options (`lineWidth = 64`, `crlf = false`). *)
  val defaultOptions : encode_options

  (* `decode s` parses the first PEM block in `s`.

     Raises: `PemError` if no valid PEM block is present. *)
  val decode : string -> block

  (* `decodeAll s` parses every PEM block in `s` in document order. *)
  val decodeAll : string -> block list

  (* `encode blk` encodes `blk` under `defaultOptions`.

     Example: `#label (Pem.decode (Pem.encode {label = "TEST", headers = [], bytes = Byte.stringToBytes "ok"})) = "TEST"` *)
  val encode : block -> string

  (* `encodeWith opts blk` encodes `blk` under `opts`. *)
  val encodeWith : encode_options -> block -> string

  (* `encodeAll blks` encodes a sequence of PEM blocks separated by newlines. *)
  val encodeAll : block list -> string
end
```

```sml
(* Unsigned and signed LEB128 variable-length integer codecs (`lib/binary`).

   Area: Data structures, binary, and I/O *)
signature LEB128 =
sig
  (* `encodeUnsigned n` encodes non-negative `IntInf.int` `n` as unsigned LEB128 bytes.

     Raises: `Domain` if `n < 0`.

     Example: `Leb128.decodeUnsigned (Leb128.encodeUnsigned (IntInf.fromInt 624485), 0) = SOME (IntInf.fromInt 624485, 3)` *)
  val encodeUnsigned : IntInf.int -> Word8Vector.vector

  (* `decodeUnsigned (v, offset)` decodes an unsigned LEB128 integer at `offset`, returning `(value, nextOffset)`. *)
  val decodeUnsigned : Word8Vector.vector * int -> (IntInf.int * int) option

  (* `encodeSigned n` encodes signed `IntInf.int` `n` as two's-complement signed LEB128 bytes. *)
  val encodeSigned : IntInf.int -> Word8Vector.vector

  (* `decodeSigned (v, offset)` decodes a signed LEB128 integer at `offset`, returning `(value, nextOffset)`. *)
  val decodeSigned : Word8Vector.vector * int -> (IntInf.int * int) option

  (* `pushUnsigned (buf, n)` appends unsigned LEB128 `n` directly to byte buffer `buf`. *)
  val pushUnsigned : ByteBuf.t * IntInf.int -> unit

  (* `pushSigned (buf, n)` appends signed LEB128 `n` directly to byte buffer `buf`. *)
  val pushSigned : ByteBuf.t * IntInf.int -> unit
end
```

```sml
(* Normalized hexadecimal codec (`lib/binary` `HEX`) aligned with `BASE64`:
   `Word8Vector.vector` primary (`encode`/`decode`), `string` suffixed
   (`encodeString`/`decodeString`).

   Area: Data structures, binary, and I/O *)
signature HEX =
sig
  (* `encode v` encodes `v` as lowercase hexadecimal text.

     Example: `Hex.encode (Word8Vector.fromList [0wxDE, 0wxAD]) = "dead"` *)
  val encode : Word8Vector.vector -> string

  (* `encodeUpper v` encodes `v` as uppercase hexadecimal text.

     Example: `Hex.encodeUpper (Word8Vector.fromList [0wxDE, 0wxAD]) = "DEAD"` *)
  val encodeUpper : Word8Vector.vector -> string

  (* `decode s` decodes even-length hexadecimal text `s` into bytes, or `NONE` if malformed. *)
  val decode : string -> Word8Vector.vector option

  (* `encodeString s` encodes raw bytes of `s` as lowercase hexadecimal text. *)
  val encodeString : string -> string

  (* `encodeStringUpper s` encodes raw bytes of `s` as uppercase hexadecimal text. *)
  val encodeStringUpper : string -> string

  (* `decodeString s` decodes hexadecimal text `s` into a raw byte string, or `NONE`. *)
  val decodeString : string -> string option

  (* `digitVal c` returns `SOME (0..15)` for an ASCII hex digit `c`, or `NONE`. *)
  val digitVal : char -> int option

  (* `isDigit c` is `true` iff `c` is an ASCII hexadecimal digit. *)
  val isDigit : char -> bool
end
```

Additional `BINARY` / `BINARY_FLOAT` / `BYTE_BUF` additions (`M2`):
- `Binary`: `getU64LEW`/`getU64BEW`/`getU64W`, `setU64LEW`/`setU64BEW`/`setU64W`, `get{U8,I8,U16,I16,U24,U32,I32,U64,U64W}{LE,BE}Arr` over `Word8Array.array * int`, `getU24`/`getI24`/`getI64`/`setU8`/`setU24`/`setI*`.
- `BinaryFloat`: `setF32`/`setF64` (parameterized by `Binary.order`), `getF{32,64}{LE,BE}Arr`.
- `ByteBuf`: `isEmpty`, `truncate`, `toString`, `toSlice`, `pushFourcc`, `pushArraySlice`, `pushU64LEW`/`pushU64BEW`, `pushU24`/`pushF32`/`pushF64` (order-parameterized).

#### E.3 `lib/digest`: Streaming `Word8Vector.vector`-Primary `HMAC`

```sml
(* Normalized RFC 2104 HMAC (`lib/digest` `HMAC`) with `Word8Vector.vector`
   primary operations and incremental streaming state (`init`/`updateSlice`/`finish`),
   eliminating `Byte.bytesToString` bouncing and hand-rolled streaming HMAC in `lib/zip/zip_crypto.sml`.

   Area: Cryptography and digests *)
signature HMAC =
sig
  (* Streaming HMAC state. *)
  type state

  (* Output MAC length in bytes (equals the underlying digest size). *)
  val size : int

  (* `init key` initializes a streaming HMAC state keyed by `key`. *)
  val init : Word8Vector.vector -> state

  (* `updateSlice (st, sl)` absorbs slice `sl` into `st`. *)
  val updateSlice : state * Word8VectorSlice.slice -> state

  (* `update (st, v)` absorbs byte vector `v` into `st`. *)
  val update : state * Word8Vector.vector -> state

  (* `finish st` returns the finalized `size`-byte MAC. *)
  val finish : state -> Word8Vector.vector

  (* `mac {key, message}` computes the raw `size`-byte MAC of `message` under `key`. *)
  val mac : {key : Word8Vector.vector, message : Word8Vector.vector} -> Word8Vector.vector

  (* `macParts {key, parts}` computes the MAC over the concatenation of `parts` without copying. *)
  val macParts : {key : Word8Vector.vector, parts : Word8Vector.vector list} -> Word8Vector.vector

  (* `macString {key, message}` computes the MAC over raw byte strings. *)
  val macString : {key : string, message : string} -> string
end
```

#### E.4 `lib/css`: DOM-Agnostic `DOM_TREE` Adapter (Parameterizing `CssSelectFn` & `CssCascadeFn`)

```sml
(* DOM tree adapter signature parameterizing `CssSelectFn` and `CssCascadeFn`
   over both XML and HTML documents,
   eliminating 310 LOC of duplicated selector matching in `lib/html` and
   enabling full CSS Level 4 cascading on HTML documents (`lib/css`).

   Area: XML and Web *)
signature DOM_TREE =
sig
  (* An immutable DOM document (XML or HTML). *)
  type document

  (* A positioned element cursor within a document. *)
  type elem_cursor

  (* Whether element tag names and attribute names match ASCII case-insensitively (HTML = `true`, XML = `false`). *)
  val asciiCaseInsensitiveNames : bool

  (* `rootElement doc` returns the document element cursor, or `NONE`. *)
  val rootElement : document -> elem_cursor option

  (* `parent c` returns the parent element cursor of `c`, or `NONE` at the root element. *)
  val parent : elem_cursor -> elem_cursor option

  (* `prevElementSibling c` returns the immediately preceding element sibling of `c`, or `NONE`. *)
  val prevElementSibling : elem_cursor -> elem_cursor option

  (* `nextElementSibling c` returns the immediately following element sibling of `c`, or `NONE`. *)
  val nextElementSibling : elem_cursor -> elem_cursor option

  (* `childElements c` returns all direct child element cursors of `c` in document order. *)
  val childElements : elem_cursor -> elem_cursor list

  (* `localName c` returns the element's local name. *)
  val localName : elem_cursor -> string

  (* `namespaceUri c` returns the element's namespace URI, or `NONE`. *)
  val namespaceUri : elem_cursor -> string option

  (* `attributes c` returns `(namespaceUri, localName, value)` triples on `c`. *)
  val attributes : elem_cursor -> (string option * string * string) list

  (* `isEmptyElement c` is `true` iff `c` contains no child elements or non-empty text nodes (CSS `:empty`). *)
  val isEmptyElement : elem_cursor -> bool

  (* `langOf c` returns the effective BCP 47 language tag of `c` (`xml:lang` / `lang` inherited from ancestors), or `NONE`. *)
  val langOf : elem_cursor -> string option

  (* `inlineStyle c` returns the element's `style` attribute value, if any. *)
  val inlineStyle : elem_cursor -> string option

  (* `embeddedStyleTexts doc` returns the text contents of embedded `<style>` elements in document order. *)
  val embeddedStyleTexts : document -> string list
end
```

Functors exported by `lib/css`:
```sml
functor CssSelectFn (Dom : DOM_TREE) :> CSS_SELECT_DOM where type document = Dom.document and type elem_cursor = Dom.elem_cursor
functor CssCascadeFn (Dom : DOM_TREE) :> CSS_CASCADE_DOM where type document = Dom.document and type elem_cursor = Dom.elem_cursor
```
(`lib/xml` instantiates `XmlCssSelect`/`XmlCssCascade`, `lib/html` instantiates `HtmlSelect`/`HtmlCascade`, `lib/svg` owns `SvgCss.registry`, and `lib/mathml` owns `MathmlCss.registry`.)

#### E.5 `lib/image`: `IMAGE_PROBE` & `IMAGE_RESAMPLE`

```sml
(* Codec-free O(1) raster header dimension prober (`lib/image`).

   Inspects PNG IHDR, JPEG SOF, and TIFF IFD headers directly over `lib/binary`
   so `lib/ooxml` and `lib/odf` can query embedded image dimensions without
   pulling in `lib/png`, `lib/jpeg`, or `lib/tiff`.

   Area: Graphics *)
signature IMAGE_PROBE =
sig
  (* Recognized raster container format. *)
  datatype format = FormatPng | FormatJpeg | FormatTiff

  (* Header metadata extracted without decompressing pixel data. *)
  type info = {
    format : format,
    width : int,
    height : int,
    dpiX : real option,
    dpiY : real option
  }

  (* `probe bytes` inspects the leading header bytes of `bytes`, returning `SOME info` if recognized, or `NONE`.

     Example: `not (Option.isSome (ImageProbe.probe (Byte.stringToBytes "not-an-image")))` *)
  val probe : Word8Vector.vector -> info option
end
```

```sml
(* High-quality raster image resampling (`lib/image`), symmetric with
   `AudioResample` in `lib/audio`.

   Performs separable two-pass filtering in linear light
   with premultiplied alpha so dark halos never bleed across transparent edges.

   Area: Graphics *)
signature IMAGE_RESAMPLE =
sig
  (* Resampling reconstruction kernel. *)
  datatype filter =
      Nearest
    | Box
    | Bilinear
    | BicubicCatmullRom
    | MitchellNetravali
    | Lanczos3

  (* Resampling options controlling filter kernel, alpha handling, and linear-light processing. *)
  type options = {
    filter : filter,
    linearLight : bool,
    premultiplyAlpha : bool
  }

  (* Default high-quality resampling options (`Lanczos3`, linear light, premultiplied alpha). *)
  val defaultOptions : options

  (* `resize {width, height} img` resizes `img` to `width x height` using `defaultOptions`.

     Raises `ImageError` (`InvalidDimensions`) if `width <= 0` or `height <= 0`. *)
  val resize : {width : int, height : int} -> Image.t -> Image.t

  (* `resizeWith opts {width, height} img` resizes `img` under `opts`. *)
  val resizeWith : options -> {width : int, height : int} -> Image.t -> Image.t
end
```

#### E.6 `lib/http` (or `lib/uri`): Shared RFC 9110 `MEDIA_TYPE`

```sml
(* RFC 9110 section 8.3.1 Media Type parser, formatter, and `Accept` content
   negotiation shared across `lib/http`, `lib/rdf/http`, `lib/jsonrpc`,
   `lib/xinclude`, and `lib/xproc` (`lib/http` or `lib/uri`).

   Area: Networking and protocols *)
signature MEDIA_TYPE =
sig
  (* A parsed RFC 9110 media type (`type/subtype; param=value ...`). *)
  type t = {
    type_ : string,
    subtype : string,
    params : (string * string) list
  }

  (* A parsed `Accept` media-range entry with quality weight `q` in `[0.0, 1.0]`. *)
  type accept_range = {
    mediaType : t,
    q : real
  }

  (* `parse s` parses an RFC 9110 media type (normalizing `type_`, `subtype`, and parameter names to ASCII lowercase), or `NONE`.

     Example: `case MediaType.parse "Text/HTML; Charset=UTF-8" of SOME mt => #type_ mt = "text" andalso #subtype mt = "html" andalso MediaType.param (mt, "charset") = SOME "UTF-8" | NONE => false` *)
  val parse : string -> t option

  (* `toString mt` formats `mt` in canonical RFC 9110 syntax (quoting parameter values when required). *)
  val toString : t -> string

  (* `essence mt` returns `"type/subtype"` without parameters. *)
  val essence : t -> string

  (* `param (mt, name)` looks up parameter `name` (ASCII case-insensitively) in `mt`. *)
  val param : t * string -> string option

  (* `parseAccept header` parses an RFC 9110 `Accept` header sorted by descending quality `q` and specificity. *)
  val parseAccept : string -> accept_range list

  (* `negotiate {accept, offered}` selects the best matching media type from `offered` according to `accept`, or `NONE`. *)
  val negotiate : {accept : string, offered : t list} -> t option
end
```

---

## Performance & Verification Strategy (`D14`)

### 1. Deterministic Before/After `bin/runevm --count` Performance Guard

At the start of `M1` (before modifying any existing library), capture baseline
`-O2` `bin/runevm --count` metrics (`instructions`, `bytes`, `objects`, wall
time) on:
1. Existing benchmark suites: `tests/lib/{collections,binary,calendar,finance,logic,plot,sqlite,html,json,yaml,toml,zip,tar,http,tls,audio,flac}/bench.sml` (where present).
2. Targeted hot-path microbenchmarks added in `M1`/`M12`:
   - `HtmlTokenizer` on a 1 MiB attribute/comment stress document (verifying O(N^2) -> O(N) speedup via `CharBuf`).
   - `FontRaster` glyph cache (10,000 lookups over 512 glyphs: O(N) list scan -> O(1) `LruCache`).
   - `MidiSmf.recomputeDeltas` & `FontShape` on 10,000-event tracks / long runs (O(N^2) `List.nth` -> O(N)).
   - `AudioPack` `F32`/`F64` interleaved conversions using `Binary.get*Arr` / `BinaryFloat.getF*Arr` (eliminating per-sample `arrSubVec` allocations).
   - `Crc32`, `Crc16Ibm`, `Crc64Xz`, `Xxh32`, `Xxh64` in `lib/checksum` vs. old `lib/compress` copies (`<= 1.05x`).
   - `Deflate` unified over `DeflateStream` and `Png` row filters unified with `Predictor` (`<= 1.05x`).
   - `ZmtpWire` framed read/write on 1 MiB message (`ByteBuf` vs. old O(N^2) string concat).
   - Genuine Huet `JsonCursor` / `TomlCursor` / `MdCursor` / `Asn1Cursor` sequential sibling traversal (O(N^2) re-walk -> O(N)).

**Acceptance bar:** Every existing benchmark workload must stay `<= 1.05x`
baseline instructions and allocated bytes, and every targeted O(N^2) -> O(N) /
O(1) fix above must demonstrate a measurable net reduction.

### 2. Correctness, Portability & 16 MiB Capped-Heap DoS Bomb Proofs

- **6-host native SML verification (`make test-lib-hosts`):** All Tier-A
  libraries -- including new `source`, `checksum`, `io`, newly promoted `idna`,
  `uri`, `regex`, restored `markdown`, and newly 6-host-green `ffi/marshal` (0
  SML/NJ `HOST-ABSENT` entries!) -- must pass on MLton, SML/NJ 110.99.9 (64 &
  32-bit), SML/NJ 2026.2, Poly/ML, and MLKit.
- **16 MiB fixed-heap bomb proofs (`--heap-size 16777216 --heap-limit 16777216`):**
  - Existing `binary/@bomb-bound`, `image/@bomb-bound`, `pdf/@bomb-bound`,
    `plot/@bomb-bound`, `finance/@bomb-bound`, `calendar/@bomb-bound`,
    `logic/@bomb-bound`, `xml/@stream-bound`, `xslt/@stream-bound`.
  - **New DoS regression proofs (`M12`):** `html/@bomb-bound` (all 6
    `HtmlConfig.limits` + huge attribute/comment O(N) proof), `wav/@bomb-bound`
    (4 GiB `ds64` chunk rejection), `odf/@bomb-bound` (encrypted decompression
    bomb rejecting spoofed `manifest:size`), `http/@bomb-bound` (SSE line cap +
    streaming `maxBodySize` + `staticDir` symlink escape), `quic/@bomb-bound`
    (unauthenticated migration hijack + forged-packet key-update CPU DoS), and
    `io/@bomb-bound` (`FileIo.readBytesBounded`, `PullBuf` `maxBytes`,
    `ByteSink.toBytesBounded`).
- **Full repository & conformance gates:** `make docs && make check-docs`,
  `make test-lib`, `make test-lib-hosts`, `make test-rprolog`,
  `make test-rscheme`, `make rhc quick`, all external `*conf` suites
  (`logicconf`, `financeconf`, `calendarconf`, `plotconf`, `drawconf`,
  `fontconf`, `pdfconf`, `pngconf`, `jpegconf`, `iccconf`, `tiffconf`,
  `otfconf`, `htmlconf`, `xmlconf`, `yamlconf`, `tomlconf`, `zipconf`,
  `tarconf`, `7zconf`, `arjconf`, `lhaconf`, `pkiconf`, `tlsconf`, `httpconf`,
  `sqliteconf`, `rdfconf`, `mathmlconf`, `audioconf`, `flacconf`, `midiconf`,
  as installed), `cross/@examples`, `scenarios/install/rbc`, and rebuilding
  every `bin/*` tool (`rune`, `runedoc`, `rune-test`, `rune-external`,
  `rune-lsp`, `rune-dap`, `rune-kernel`, `rune-repl`, `rune-build`,
  `rune-generate`, `runeffi`, `rhc`, `rprolog`, `rscheme`).

---

## Milestone Specifications (`M0`-`M13`)

### M0: This roadmap ([lib-refactor2.md](lib-refactor2.md)) -- `done 2026-12-18`
- **Deliverables:** Complete 111-library global audit, `D1`-`D14`, critical
  review of `lib-refactor1`, 32-bug catalog, dead-`requires` & legacy build-file
  audit, 16-area `docs/lib/README.md` taxonomy, 25 compiler- & `runedoc`-verified
  verbatim SML '97 signatures, performance/verification gates, `M0`-`M13` DAG,
  and `lib-refactor3` deferred inventory.
- **Acceptance:** All 25 scratch signatures pass `RUNE_LINT=2 --basis-check`,
  `bin/runedoc --lint` (0 diagnostics), `bin/runedoc --out`, and 20/20 example
  typechecks; 0 non-ASCII bytes; 0 unbalanced `$`; 100% valid relative links;
  `bin/rune-test run --tier docs-consistency` passes.

### M1: Baseline `--count` Capture + New Tier-A Foundations (`lib/source`, `lib/checksum`, `lib/io`)
- **Deliverables:** Capture pre-refactor `-O2` `bin/runevm --count` baselines;
  implement `lib/source` (`SourcePos`), `lib/checksum` (`Crc8`, `Crc16Ibm`,
  `Crc16Ccitt`, `Crc16Buypass`, `Crc32`, `Crc32Ogg`, `Crc32Bzip2`, `Crc64Xz`,
  `Adler32`, `Xxh32`, `Xxh64`, `Fnv1a`, `Murmur2`), and `lib/io` (`ByteSource`
  with fixed `concatSources` short-read handling, `ByteSink`, portable
  Basis-only `FileIo`, `PullBuf`); add unit, QuickCheck property, and 16 MiB
  bomb-bound suites under `tests/lib/{source,checksum,io}/`; register all 3 in
  `Makefile`, `tests/runner/tools.sml`, and `tests/runner/libhosts.sml`.
- **Acceptance:** `RUNE_LINT=2 --basis-check`, `runedoc --lint`, all signature
  doc examples, `lib/{source,checksum,io}/*`, `io/@bomb-bound`, and all 6 native
  SML hosts in `make test-lib-hosts` pass cleanly (0 `_prim`, 0 `Posix.*`
  dependence in `FileIo`, 31-bit safe).

### M2: Core Foundation API Normalization & `D10` Reversals (`collections`, `binary`, `digest`, `crypto`)
- **Deliverables:** Normalize `lib/collections` naming (`D5`) and add
  `PriorityQueue`, O(1) `LruCacheFn`, and linear-time `Glob` (wiring
  `Graph.topoSortInt` onto `PriorityQueue`); normalize `lib/binary` (`Hex`
  aligned with `Base64`, `Word64`/`Word8Array` getters, `ByteReader`,
  `BitReader`/`BitWriter`, `Pem`, `Leb128`, `ByteBuf` alignment); remove
  `Fnv1a`/`Murmur2` from `lib/digest`, upgrade `HMAC` to `Word8Vector.vector` +
  incremental streaming, remove `HmacFn.equal`, unify `PBKDF2`/`HKDF`/`BLAKE2`/`XOF`
  exceptions, fix `ConstantTime.isZeroInt`/`isNonZeroInt` 63-bit truncation;
  unify `lib/crypto` `CryptoError` and `CryptoHash.alg`; apply minimal mechanical
  callsite updates across `lib/`, `tests/`, `examples/`, and frozen consumers
  (`lib/compiler`, `lib/language/*`, `src/`, `tools/`).
- **Acceptance:** `make test-lib-hosts` green on `collections`, `binary`,
  `digest` across all 6 hosts; every `bin/*` tool (`rune`, `runedoc`, `rhc`,
  `rprolog`, `rscheme`, `rune-lsp`, `rune-dap`, `rune-kernel`, `rune-repl`,
  `rune-test`, `runeffi`) rebuilds cleanly with `0` `RUNE_LINT=2` warnings.

### M3: Unicode 18.0.0 UCD Unification & `lib/encoding` Internal Merge
- **Deliverables:** Upgrade `tools/generate/unicode*.sml` to emit Unicode 18.0.0
  `Bidi_Class`, `Line_Break`, `Script`, `Joining_Type`, `Blocks`,
  `Bidi_Paired_Bracket`, `Bidi_Mirroring_Glyph`, and `CaseFold.equivClass`; add
  explicit `exports (...)` to `lib/unicode/library.build`; move UAX #9/#14/#24
  algorithms from `lib/font/font_bidi.sml` and `Bcp47` from `lib/uri` into
  `lib/unicode`; delete stale Unicode 15.1.0 `lib/regex/regex_unicode_data.sml`
  (396 LOC) and `lib/font/font_ucd_tables.sml` (915 LOC) plus duplicated UCD
  tables in `lib/idna/idna_data.sml`; merge `Encoding` and `WhatwgEncoding` onto
  one shared table/decoder/encoder core inside `lib/encoding` and add
  `Encoding.bomBytes`.
- **Acceptance:** `unicode`, `encoding`, `regex`, `idna`, and `font` test suites
  pass 100%; Unicode 18.0.0 UAX #9/#14/#24/#39/CaseFolding/WHATWG Encoding
  conformance vectors pass; `lib/unicode` passes all 6 hosts in `libhosts.sml`.

### M4: Module-Graph Surgery, 5 Sub-Library Splits & Tier-A Promotions
- **Deliverables:** Execute all 5 sub-library splits (`lib/asn1/{xer,jer}`,
  `lib/json/path`, `lib/markdown/frontmatter`, `lib/svg/draw`,
  `lib/pdf/{draw,xmp}`, `lib/odf/package`); add `ImageProbe` to `lib/image`;
  promote `lib/idna`, `lib/uri` (wired onto `lib/net/addr` `IpAddr` +
  `Uri.resolveSchemeless`), `lib/regex`, and core `lib/markdown` to 6-host
  Tier A (`libhosts.sml`); prune all 45+ dead/redundant `requires` verified by
  `RUNE_LINT=2 --basis-check`; modernize the 7 legacy `libraries ... end` + 9
  unsealed `exports (...)` build files (`ffi/*`, `sdl`, `unicode`); mechanically
  update `src/doc/docartifacts.sml` (`--library svg/draw`) and `examples/` /
  `tests/` build flags.
- **Acceptance:** Zero Tier-B -> Tier-C dependency inversions across all 111+
  libraries; `libhosts.sml` green on 6 hosts for `idna`, `uri`, `regex`, `json`,
  `json/path`, `markdown`; `cross/@examples` passes cleanly.

### M5: Data Formats Unification & Full Feature Parity (`json*`, `yaml`, `toml`, `ini`, `asn1*`, `markdown*`)
- **Deliverables:** Migrate all 6 format families onto `lib/source` (`SourcePos`),
  `lib/io` (`FileIo`, `PullBuf`), `Encoding.bomBytes`, and `Pem` (`lib/binary`);
  eliminate `Json.Syntax`/`Domain` split and add `JsonConfig.defaultEmit`; align
  `Ini.encode*`, `Asn1Config`/`Asn1Stream`/`Asn1Doc`/`Asn1Cursor`/`Asn1.pretty`,
  and uniform `diff_stats`; wire `YamlPath`/`TomlPath`/`IniPath` onto
  `JsonPointer` (deleting ~215 LOC); upgrade `JsonCursor`, `TomlCursor`,
  `Asn1Cursor`, `Asn1SchemaCursor`, and `MdCursor` to genuine O(1) Huet zippers
  with uniform `insertAfter*` focus semantics; rework `MdStream` push/pull to be
  genuinely incremental without breaking cross-chunk links/footnotes/frontmatter;
  add `YamlPatch`, `TomlPatch`, `Asn1Patch`, and `MdDoc.updateJsonFrontmatter`;
  fix `Asn1Path.Field`/`existsTlv`, `Asn1Codec` JER/XER `REAL`, path `Overflow`
  bugs, negative map index `"-1"`, and `Pretty.renderWith` negative indent crash.
- **Acceptance:** All data-format unit/property/conformance suites pass;
  O(N) cursor traversal and incremental `MdStream` cross-chunk regression tests
  pass; 0 `Posix.*` calls left in format libraries.

### M6: Markup & CSS Unification (`xml`, `sgml`, `html`, `css`, `xlink`, `xinclude`)
- **Deliverables:** Functorize `lib/css` (`DOM_TREE`, `CssSelectFn`,
  `CssCascadeFn`), move `svgRegistry` -> `lib/svg` and `mathmlRegistry` ->
  `lib/mathml`, delete 310 LOC duplicated in `html_select.sml`, wire `HtmlCascade`
  and `XmlCssCascade`, drop `xml`/`uri` from core `lib/css`; add `XmlDoc`,
  `HtmlDoc`, `CssDoc`, `CssPos`, `CssConfig` (with limits), `CssStream`,
  `CssCursor`, `CssBuild`, `Xml.writeFile`, `Html.{writeFile,toBytes}`, and
  `maxInputBytes` on `XmlConfig`/`SgmlConfig`; align `SgmlDoc` (tupled),
  `SgmlCursor` (10 XPath axes, `findById`), `SgmlPath` (`get`/`getAll`/`exists`),
  and `HtmlCursor`; share `XmlDtd`'s Glushkov DFA with `SgmlModel`; make
  `SgmlStream.push_decoder` genuinely incremental; delete 140 LOC of schemeless
  URI resolution in `xlink`/`xinclude` via `Uri.resolveSchemeless`; fix all
  `lib/html` bugs (enforce all 6 `HtmlConfig.limits`, `CharBuf` tokenizer,
  `HtmlTree.addError`, `HtmlStream.writerToBinStream` & `escapeAttr`).
- **Acceptance:** `xml`, `sgml`, `html`, `css`, `xlink`, `xinclude` suites +
  `html/@bomb-bound` + `xml/@stream-bound` pass 100%; HTML CSS cascading &
  `:lang()` RFC 4647 tests pass; `HtmlDoc`/`XmlDoc`/`CssDoc` roundtrip
  preservation tests pass.

### M7: Compression & Archives Unification (`compress`, `archive`, `zip`, `arj`, `lha`, `7z`, `tar`)
- **Deliverables:** Migrate `lib/compress` CRCs/Adler32/xxHash onto
  `lib/checksum` (deleting `bzip2.sml` and `arj_protect.sml` CRC clones and
  `tar_format.sml`'s private Base64); deduplicate `deflate.sml`/`deflate_stream.sml`
  (~500 LOC) and `brotli.sml`/`deflate_huff.sml` (~180 LOC); adopt
  `BitReader`/`BitWriter` in plain bitstreams and `Binary.get*Arr`; migrate
  `ArchiveIo` onto `lib/io` (`ByteSource`, `ByteSink`, `FileIo`, `PullBuf`);
  centralize `hardlink_extract_policy`, `special_file_policy`, `hardlinksCreated`,
  `checkExisting`, `createHardlinkSafe`, `issue_severity`, `ArchiveLimits`, and
  `ArchivePretty` in `lib/archive`; add `ZipEditor.{updateBytes,freshenBytes,stripPaths}`
  and `writeToOutstream` (`Zip`/`Arj`/`Lha`); unify `ArjCrypto.CryptoError`,
  `openVolumes`, passwords, and reproducible/atomic `packPaths`; fix critical
  bugs (#1 `zip` AES-CTR CSPRNG nonce, #11 `7z` CSPRNG & 64-bit KDF counter,
  #22 `archive` DEL/root/`tar_fs` cleanup, #31 31-bit literals) and wire
  `zip_crypto.sml` onto streaming `HmacSha1`.
- **Acceptance:** `compress`, `archive`, `zip`, `arj`, `lha`, `7z`, `tar` suites
  and conformance tests pass; AES-CTR uniqueness regression test verifies two
  default-encrypted ZIPs never share salt/ciphertext; 0 31-bit overflows.

### M8: Office & PDF Consolidation (`lib/formula`, `opc`, `ooxml`, `odf/package`, `odf`, `pdf*`)
- **Deliverables:** Implement `lib/formula` (`Formula`, canonical 0-based
  coordinates, `ExcelA1` + `OpenFormula`, 88+ builtins) and wire `OoxmlFormula`
  and `OdfFormula` onto it (~1,000 LOC removed); wire `ooxml_drawing` and
  `odf_draw` onto `ImageProbe` (dropping `png`/`jpeg`/`tiff` deps); align
  `OoxmlXlsxStream` and `OdfOdsStream` (`sheet_writer` + `foldRows`); simplify
  `OdfMath` onto `MathmlTypes` directly; add `Pdf` file I/O (`lib/io`) and
  `Pdf.toPretty`; unify `PdfXmp` xpacket wrapper; fix critical bugs (#2 `odf`
  AES-GCM IV reuse across entries, #10 `odf` decompression-bomb bypass, #15
  `OoxmlMath.fromMathml` infinite recursion, #31 `pdf_xref.sml` 31-bit literal).
- **Acceptance:** `formula`, `opc`, `ooxml`, `odf/package`, `odf`, `pdf`,
  `pdf/draw`, `pdf/xmp` suites + `pdfconf` + `odf/@bomb-bound` pass; AES-GCM
  multi-entry distinct-IV regression test passes.

### M9: Media, Fonts, Graphics & MathML Unification
- **Deliverables:** Consolidate ~500 LOC of OpenType `GDEF`/`GSUB`/`GPOS`/`kern`/
  `Coverage`/`ClassDef` into `lib/opentype` (fixing silent `u32` truncation);
  consolidate ~1,000 LOC of OpenType `MATH` layout & Math Alphanumeric mapping
  between `lib/font/font_math.sml` and `lib/mathml/mathml_layout.sml`; add
  `ImageResample` to `lib/image`, `*File` I/O + lossless surgical `updateMetadata`
  + O(1) `PngStream`/`JpegStream`/`TiffStream` to `png`/`jpeg`/`tiff`; unify
  PNG row filters between `Compress.Predictor` and `Png` (~180 LOC); wire
  `AudioResample` onto `Special.besselI0`/`sincPi` (and `ogg`/`flac` onto
  `lib/checksum`, dropping `compress`!); replace fake `Buffer.freeze` with
  scoped `withBuffer`; adopt `BinaryFloat` in `image_pack`/`tiff_sample`,
  `Binary.order` in `Exif`/`Tiff`, `Icc.cicp_info` in `Png`, `Riff.info` in
  `MidiRiff`, `LruCacheFn` + table-hash font key in `FontRaster`; align
  `Jpeg.decode*`, `WavStream`/`FlacStream`, `MidiSmf`, `Geom2d`/`Geom3d`,
  `fill_rule`, `rect`, `plot3d`, and remove dead `FontBook.t` from
  `DrawRaster`/`Draw3d`; fix bugs (#13 FLAC 32-bit corruption, #14 `WavStream`
  `ds64` DoS & FD leak, #16 `Ogg` mux & UTF-8, #21 `Audio` overflow/mixing/downmix,
  #29 O(N^2) `List.nth` & `MidiRiff` error wrap, #31 `MidiTimeline` 31-bit).
- **Acceptance:** All image, audio, MIDI, graphics, font, and MathML suites +
  `pngconf`, `jpegconf`, `tiffconf`, `iccconf`, `otfconf`, `fontconf`,
  `drawconf`, `svgconf`, `plotconf`, `wav/@bomb-bound` pass 100%.

### M10: Networking, Security & Protocol Stack Unification
- **Deliverables:** Migrate `lib/zmtp` and `lib/jupyter` onto `lib/net`
  (`NetConn`, `NetDeadline`, `NetLoop`, `SimNet`, `ByteBuf`), removing them from
  `libhosts.sml` and adding `SimNet` tests; relocate TLS 1.2/1.3 KDFs (`crypto`
  -> `tls`), PKCS#12 KDF (`crypto` -> `pki`, dropping `crypto -> unicode`), and
  QUIC packet crypto (`tls` -> `quic`); wire `XmlDsig` directly onto `lib/pki`
  types; add `Quic.toStream`, `Tls.write` scatter-gather `slice list`,
  `Pki.verifyTlsServer`/`verifyTlsClient` in `Tls`, shared `MediaType`, shared
  `HttpHeaders`, and internal `pki_asn1.sml` TLV helpers; wire `LspUri`,
  `HttpBody`, `HttpClient`/`HttpTypes`/`HttpCookie`, and `PkiHost` onto
  `Uri`/`HostPort`/`IpAddr`; fix all security/conformance bugs (#3-#9, #17, #19,
  #20, #30: QUIC migration/HP-key/Retry, PKI WebPKI EKU/revocation/`HardFail`/
  IPv6 URI constraints, `rdf/http` SSRF redirect, `http` symlink jail/`maxBodySize`/
  H2-H3/WS/SSE/proxy/cookies, `xmldsig` RSA blinding/transforms/XAdES, X25519
  constant-time `cswap`, `midi/net` bounds, `zmtp` `Chr`/cap, `jupyter` `#scheme`).
- **Acceptance:** All net/security/protocol suites + `quic/@bomb-bound` +
  `http/@bomb-bound` + `SimNet` fault tests for `tls`/`quic`/`http`/`zmtp`/
  `jupyter`/`midi/net` + `src/kernel` rebuild pass 100%.

### M11: Math, RealInf, Solvers, XML/RDF, SQLite, Test & FFI Standardization
- **Deliverables:** Standardize `sinc`/`sincPi` across `lib/math` and
  `lib/realinf`; align `LinAlg`/`BallLinAlg` (`fromRows` vectors) and
  `FdSolver`/`Simplex` (`(coeff * var)`, PascalCase `rel`, `Domain` on invalid
  `restore`); add `collections` to `realinf` (deleting `ball_linalg` sort);
  rename colliding `History` -> `PromptHistory` (`lib/terminal`) and
  `TestHistory` (`lib/test/runner`) with mechanical `src/`/`tests/` updates;
  clean up `lib/sqlite` (`sqlite_json1` -> `JsonConfig.json5`/`JsonPatch`,
  `likeMatch`/`globMatch` -> `Glob`, `BinarySearch`, `UnicodeCaseFold`,
  `BinaryFloat`, `PriorityQueue`, `sqlite_fts5` varint), `lib/rdf` (`XdmDecimal`
  SPARQL arithmetic, `UnicodeCaseFold`, codepoint `SUBSTR`, `StringMap`/`StringSet`,
  `Ascii.hexVal`), `lib/xdm`/`lib/xpath`/`lib/xsd` (`wsReplace`/`wsCollapse`,
  `UnicodeCaseFold`, `Utf8.size`), `lib/ffi/marshal` (`BinaryFloat`, removing
  3 SML/NJ `HOST-ABSENT` entries from `tests/lib/deviations.txt`!),
  `lib/ffi/model` (`JsonDoc`, `StringSet`), `lib/test/runner` (`Json`, `StringMap`,
  `Glob`), `lib/test/unit` (`Glob`), and `lib/terminal` (`ListSort`, `StringSet`).
- **Acceptance:** `math`, `realinf`, `rational`, `calendar`, `finance`, `logic`,
  `bdd`, `fd`, `simplex`, `xdm`..`xproc`, `rdf*`, `sqlite`, `terminal`, `test/*`,
  `ffi/*` suites + `make test-rprolog` + `make test-rscheme` + `ffi.marshal.core`
  passing on all 6 native SML hosts (0 `HOST-ABSENT`!).

### M12: Deterministic `--count` Performance Audit & 16 MiB DoS Bomb Proofs
- **Deliverables:** Re-run every `-O2` `bin/runevm --count` baseline from `M1`,
  tune any regression exceeding `1.05x`, verify net speedups on `HtmlTokenizer`,
  `FontRaster` O(1) LRU, `MidiSmf`/`FontShape`, `AudioPack`, `Zmtp`, and Huet
  cursors, and execute the full 16 MiB capped-heap DoS proof suite (`html`,
  `wav`, `odf`, `quic`, `http`, `io`, `checksum`, `source`, plus all existing
  bomb/stream bounds).
- **Acceptance:** Every benchmark workload `<= 1.05x` baseline instructions &
  bytes; all 16 MiB bomb proofs pass cleanly.

### M13: 16-Area Taxonomy, Full Docs, 6-Host Matrix, External Suites & Sign-Off
- **Deliverables:** Update all `lib/*/README.md` `<!-- Area: ... -->` and all
  203 drifted `lib/*/*_sig.sml` `Area:` headers to the 16 canonical areas (`D13`);
  fix `Makefile` `DOCS_OVERVIEW` ordering and `AGENTS.md` `RuneOnly` listing;
  run `make docs && make check-docs`, `make test-lib`, `make test-lib-hosts`
  (6 hosts), `make test-rprolog`, `make test-rscheme`, `make rhc quick`, all
  external `*conf` suites, `cross/@examples`, `scenarios/install/rbc`, and
  `--tier docs-consistency`; record `## Outcome` in [lib-refactor2.md](lib-refactor2.md).
- **Acceptance:** 100% green across every gate; `0` non-ASCII bytes; `0` `_prim`;
  `0` `RUNE_LINT=2` warnings; `0` cross-library exported name collisions; `0`
  dead `requires`.

---

## Phase 3 (`lib-refactor3`): Deferred Out-of-Scope Adoption Inventory

Per `D1`, the following out-of-scope directories were **accounted for** when
designing `lib-refactor2` (receiving only minimal mechanical callsite/build-flag
updates where an in-scope API changed) and are queued for dedicated internal
refactoring in **`lib-refactor3`**:

### 1. `lib/compiler/` (Deferred)
- **`lib/compiler/util/ordmap.sml` (238 LOC; 66 files in `lib/compiler`, 36 in `src/`, 5 in `tools/`, 2 in `tests/runner`):** Replace with normalized `lib/collections` (`OrdMapFn`, `StringMap`, `IntMap`).
- **`lib/compiler/util/inttable.sml` (132 LOC; 36 files in `lib/compiler` + `src/repl/session.sml`):** Layer ownership-boundary range helpers over `lib/collections` `IntTable`.
- **`lib/compiler/util/source.sml` (333 LOC):** Adopt `lib/source` (`SourcePos`) for line tables, spans, and caret diagnostics.
- **`lib/compiler/util/pickle.sml:19-42` (`CharArray` builder + LEB128):** Adopt `CharBuf` (`lib/collections`) and `Leb128` (`lib/binary`).
- **`lib/compiler/util/color.sml`:** Adopt `Terminal.Style` (`lib/terminal`).
- **`lib/compiler/backend/emit.sml:14-36` & `unitfile.sml:70-130`:** Adopt `Binary`, `ByteBuf`, and `Leb128` (`lib/binary`).
- **`lib/compiler/driver/unitbasis.sml:607-650, 3051-3165`:** Adopt `Graph.sccs` & `DynArray` (`lib/collections`).
- **`lib/compiler/driver/plan.sml:108-129`:** Adopt `Uri.percentEncode`/`percentDecode` (now 6-host Tier A!) and `Hex`.
- **11 local sorts** (`api/{build-query,node-types}`, `backend/link`, `driver/{libraryindex,plan,unitmemo,unitstore}`, `elab/{astlint,sigmatch,types}`), **3 ASCII helpers** (`driver/{project,basismanifest}`, `elab/env`), and **growable arrays/interning** (`backend/lower.sml:213`, `elab/sourcety.sml:124`, `api/analysis-engine.sml:55-60`): adopt `ListSort`, `Ascii`, `DynArray`, `StringIntern`.

### 2. `lib/language/scheme/` (NEW Since `lib-refactor1` -- Deferred)
- **[LIVE 31-BIT PORTABILITY BUG] `lib/language/scheme/expand/scm_scopes.sml:352`:** Hand-rolled FNV-1a using `Word` literal `0w2166136261` (`> 2^31 - 1`) -> replace with `Fnv1a.hash32` (`lib/checksum`) or `Hash` (`lib/collections`).
- **`lib/language/scheme/syntax/scm_source.sml` (100 LOC) + `core/scm_core.sml:8`:** Adopt `lib/source` (`SourcePos`).
- **2 local topological sorts** (`library/scm_library.sml:860, 1928`): replace with `Graph.topoSort` (`lib/collections`).
- **3 duplicated hex-digit helpers** (`syntax/scm_lexer.sml:147`, `core/scm_core_text.sml:49,483`, `core/scm_interp.sml:1414`): replace with `Ascii.hexVal` / `Hex.digitVal`.
- **2 dead `requires`** in `lib/language/scheme/library.build`: remove unused `digest` and `random`.

### 3. `lib/language/haskell/` (Deferred)
- **`strmap.sml` (62 LOC, 18 consumers) & `coremap.sml` (43 LOC):** Replace Okasaki Red-Black maps with `StringMap` (`lib/collections`).
- **`source.sml` (72 LOC):** Adopt `lib/source` (`SourcePos`).
- **`hsiface.sml:23-35` & `hslint_codec.sml`:** Adopt `CharBuf` (`lib/collections`) and `Leb128` (`lib/binary`).
- **5 separate Tarjan SCC implementations** (`scc.sml`, `hslint_scc.sml`, `coresimplify_simp.sml`, `coreunits.sml`, `modiface.sml`): replace all 5 with `Graph.sccs`.
- **9 local sorts**, **2 hand-rolled UTF-8 encoders** (`desugar_env.sml:306`, `coreinterp.sml:78` -> `Utf8.encode`), and **2 exact-rational helpers** (`desugar_env.sml:264`, `coresimplify_fold.sml:33` -> `lib/rational`).

### 4. `lib/language/prolog/`, `lib/language/cpp/` & `lib/language/c/` (Deferred)
- **`lib/language/prolog/syntax/source.sml`:** Adopt `lib/source` (`SourcePos`); remove dead `requires digest` from `lib/language/prolog/library.build`.
- **`lib/language/cpp/cpp.sml` (NEW since `lib-refactor1`, 560 LOC):** Replace O(n) `macros : macro list ref` (`lines 113-116`) with `StringTable`, local `trim` (`12-14`) with `Ascii.trim`, and `location` (`4`) with `SourcePos`.
- **`lib/language/c/{const,integer}.sml`:** Replace remaining local ASCII case helpers with `Ascii`.

### 5. `src/` (Including NEW `src/rscheme/` -- Deferred)
- **`src/rscheme/` (9,429 LOC, NEW since `lib-refactor1`):** Replace 3 local sorts (`options.sml:142`, `units.sml:74`, `repl/repl_complete.sml:26`) with `ListSort`, local topological sort (`units.sml:3207`) with `Graph.topoSort`, and 3 copy-pasted `trim` helpers (`repl/{repl_commands,repl_debug,repl_loop}.sml`) with `Ascii.trim`.
- **`src/lsp/workspace.sml:90-115`:** Adopt `StringTable` (`lib/collections`).
- **`src/front/engine.sml:79-87`:** Adopt `ConstantTime.equal` (`lib/digest`) and `Hex.encodeStringUpper` (`lib/binary`).
- **`src/opt/rbc.sml:50-80,456-466`, `rbcimage.sml:66-73`, `src/isa/isagen.sml:86`:** Adopt `Binary` / `ByteReader` (`lib/binary`).
- **`src/rhc/graph.sml:359-400` & `src/rprolog/units.sml:372`:** Adopt `Graph.sccs` & `Graph.topoSort`.
- **`src/doc/docpage.sml:80-87`:** Adopt `Uri.percentEncode`.
- **14+ local sorts** across `src/{doc,driver,lsp,repl,rhc,rprolog}` + `lsp/worker-analysis.sml:22` (`DynArray`) + `lsp/worker-process.sml:53` (`Queue`).

### 6. `tools/` & `tests/runner/` (Deferred Beyond `tools/generate/unicode*`)
- **`tools/builder/archive.sml:7-10, 44-47`:** Replace local `bytesLE` and IEEE 802.3 CRC-32 with `Binary` (`lib/binary`) and `Crc32` (`lib/checksum`).
- **8 local sorts** in `tools/{builder,lsp,measure,migrate}` + `tools/lsp/fixture.sml:65` (`DynArray`).
- **15 local sorts** across `tests/runner/{icc,jpeg,otf,pdf,png,svg,tiff,xproc30}conf.sml` & `tests/runner/{basis,hsconformance,lang,laws,measured,protocoljson,sh}.sml`, **2 duplicate `glob`s** (`tests/runner/{sh,functorgen}.sml` -> `Glob`), and `tests/runner/hslang.sml:75-77` (`Fnv1a.hash32` from `lib/checksum`).

---

## Outcome

Completed on `2026-12-18` in worktree `/home/ruud/.gemini/antigravity/worktrees/rune/create_libraries_branch` across milestones `M1`–`M13`:

### Architecture, Splits & Normalization Delivered
- **New Tier-A Foundations**: Extracted 0-dep `lib/source` (`SourcePos`, consolidating 9 duplicate `*_pos.sml` implementations), 0-dep `lib/checksum` (`Crc8`, `Crc16*`, `Crc32`, `Crc64`, `Adler32`, `Xxh32`, `Xxh64`, `Fnv1a`, `Murmur2`), and `lib/io` (`ByteSource`, `ByteSink`, `FileIo`, `PullBuf`, replacing ad-hoc `Posix.*` / `BinIO` loops across formats), plus `lib/net/addr` (`IpAddr`, `HostPort`), `lib/uri/MediaType`, `lib/formula` (`Formula`, shared by `ooxml` and `odf`), and `lib/collections` `PriorityQueue`, `LruCacheFn`, and `Glob` (`O(n*m)` linear-time globbing).
- **Library Splits & Dependency Hygiene**: Split `asn1/{xer,jer}`, `json/path`, `markdown/frontmatter`, `odf/package`, `svg/draw`, and `pdf/{draw,xmp}`, eliminating Tier-B -> Tier-C inversions and restoring `markdown`, `uri`, `idna`, `regex`, and `ffi/marshal` (0 `HOST-ABSENT` entries via `BinaryFloat`) to 6-host Tier-A portability. Pruned all dead/redundant `requires` (`0` dead `requires` across all 128 `library.build` files) and functorized `lib/css` (`DOM_TREE`) cleanly off `lib/xml`.
- **Unicode 18.0.0 & Codec Unification**: Regenerated `lib/unicode` tables (`Bidi`, `LineBreak`, `Script`, `Bcp47`, `CaseFold.equivClass`), deleted duplicate UCD tables from `idna`, `regex`, and `font`, consolidated `lib/encoding` (`EncodingCore`), and aligned all `OrdMap`/`OrdSet`/`HashTable`/`InternTable`/`Hex`/`HMAC`/`CryptoError`/`CryptoHash`/`FdSolver`/`Simplex`/`Special.sinc` APIs and O(1) Huet zippers (`JsonCursor`, `TomlCursor`, `MdCursor`, `XmlCursor`, `SgmlCursor`).
- **16-Area `D13` Documentation & Hygiene**: Aligned all `lib/*/README.md`, `*_sig.sml` `Area:` headers, `Makefile` `DOCS_OVERVIEW`, and `AGENTS.md` `RuneOnly` listing to the canonical 16 areas; cleaned all comments to pure ASCII (`0` non-ASCII bytes across `1,617` in-scope `lib/**/*.sml` files) with `0` `_prim` usage.

### Final Verification Gate Summary (Gate 1 & Gate 2 PASS)
- **Plans, Builds & Basis Check**: `make plans && make gen` exited `0`; all compiler, VM, tool, language (`rhc`, `rprolog`, `rscheme`), REPL, kernel, LSP, DAP, and FFI targets built cleanly; `RUNE_LINT=2 bin/rune --library <lib> --basis-check` passed **`128 / 128`** libraries with `0` warnings.
- **Library, Host & Compiler Suites**:
  - `make test-lib`: **1007 / 1007 PASS** (including all **46 / 46** 16 MiB capped-heap `@bomb-bound` / `@stream-bound` jobs).
  - `make test-lib-hosts`: **535 / 535 PASS** across all 6 SML hosts (`mlton`, `smlnj-legacy`, `smlnj32`, `smlnj-dev`, `polyml`, `mlkit`; 3 retried `FLAKY`: `smlnj-legacy/ffi.model.generate`, `smlnj-legacy/lsp.position`, `smlnj32/jsonrpc.jsonrpc`).
  - `make test-rprolog`: **24 / 24 PASS**; `make test-rscheme`: **93 / 93 PASS**; `make test-kernel`: **9 / 9 PASS**; `cross/@examples` & `scenarios/install/rbc`: **7 / 7 PASS**.
  - `make docs && make check-docs`: exited **`0`**; `./bin/rune-test run --no-build --tier docs-consistency`: **12 / 12 PASS**.
- **`-O2` `--count` Performance (`after.tsv` vs `baseline.tsv`)**:
  - **44 / 44** comparable workloads `<= 1.05x` baseline on BOTH instructions and allocated bytes (highest ratios: `1.0339x` instr / `1.0338x` bytes on `ini`; `sqlite --bench` non-comparable at `TIMEOUT_60s` while `sqlite_smoke` is `0.9972x` instr / `1.0020x` bytes).
  - Notable hot-path speedups: `micro/midi_smf` **`0.2352x`**, `micro/cursors` **`0.2978x`**, `micro/font_raster` **`0.3920x`**, `micro/html_tokenizer` **`0.4337x`**, `asn1` **`0.5227x`**, `midi` **`0.5855x`**, `sgml` **`0.6427x`**, `http` **`0.8389x`**, `pki` **`0.9158x`**.
- **External Conformance (`bin/rune-external`, `timeout 180`)**: **38 / 38** self-contained suites passed (`rc=0`, `0` failures; e.g., `html5lib`: `7612/7612`, `jsonconf`: `1304/1304`, `asn1conf`: `990/990`, `mdconf`: `664/664`, `yamlconf`: `425/425`, `pngconf`: `203/203`, `tiffconf`: `119/119`, `jpegconf`: `105/105`, `pdfconf`: `100/100`), with `11` unprovisioned external corpora skipped/missing (`xmlconf`, `xinclude`, `xsdtests`, `qt3`, `xquts`, `xqftts`, `xslt30`, `xproc30`, `svgconf`, `otfconf`, `plconf`) and `2` 180s timeouts (`scmconf` after passing `conformance-audit`/`ieee`/`r4rs`/`r5rs`/`r7rs`/`r6rs`, and `ooxmlconf`).
- **Host Bug & Deviation Notes**: Recorded `mlkit` `Glob.matches ("[0-9]", "4")` region-inference `HOST-BUG` (`docs/bugreport/mlkit/region-inference/BUGREPORT.md`), `smlnj-legacy`/`smlnj32` GC `sig = 11` `HOST-FLAKY` entries in `tests/lib/deviations.txt`, and passed all **6 / 6** Gate 2 shards (4 Reviewer + 2 Challenger).

---

## References

- [lib-refactor1.md](lib-refactor1.md)
- [yaml.md](yaml.md), [toml.md](toml.md), [ini.md](ini.md), [markdown.md](markdown.md), [asn1.md](asn1.md), [sgml.md](sgml.md), [html.md](html.md), [relaxng.md](relaxng.md), [idna.md](idna.md)
- [zip.md](zip.md), [arj.md](arj.md), [lha.md](lha.md), [7zip.md](7zip.md), [tar.md](tar.md), [ooxml.md](ooxml.md), [odf.md](odf.md), [pdf.md](pdf.md)
- [net.md](net.md), [pki.md](pki.md), [tls.md](tls.md), [http.md](http.md), [sqlite.md](sqlite.md), [rdf.md](rdf.md), [realinf.md](realinf.md), [mathml.md](mathml.md), [audio.md](audio.md), [flac.md](flac.md), [midi.md](midi.md)
- [AGENTS.md](../../../AGENTS.md), [docs/build.md](../../build.md), [docs/doc-comments.md](../../doc-comments.md), [docs/testing.md](../../testing.md), [docs/lib/README.md](../../lib/README.md)
- [libhosts.sml](../../../tests/runner/libhosts.sml), [exampleprojects.sml](../../../tests/runner/exampleprojects.sml), [Makefile](../../../Makefile)
