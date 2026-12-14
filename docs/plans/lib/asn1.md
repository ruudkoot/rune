# Roadmap: ASN.1 (ITU-T X.680-X.683 & X.690/X.691/X.693/X.696/X.697) Reading, Creation, Schema Compilation, Multi-Encoding Codecs & Lossless Updating (`lib/asn1`)

Rune has rich, pure-SML data-format, text, binary, calendar, and serialization
libraries covering JSON ([lib/json](../../../lib/json/README.md)), YAML 1.2.2/1.1
([lib/yaml](../../../lib/yaml/README.md)), TOML 1.1.0/1.0.0
([lib/toml](../../../lib/toml/README.md)), XML 1.0/1.1 and its W3C ecosystem
([lib/xml](../../../lib/xml/README.md) through
[lib/xproc](../../../lib/xproc/README.md)), Markdown
([lib/markdown](../../../lib/markdown/README.md)), binary/Base64/Hex/IEEE-754
codecs ([lib/binary](../../../lib/binary/README.md)), character encodings
([lib/encoding](../../../lib/encoding/README.md)), Unicode 18.0.0
([lib/unicode](../../../lib/unicode/README.md)), Wadler-Lindig pretty printing
([lib/pretty](../../../lib/pretty/README.md)), portable collections
([lib/collections](../../../lib/collections/README.md)), and civil dates/times
([lib/calendar](../../../lib/calendar/README.md)). Rune currently has no ASN.1
library.

Building cleanly on those sealed foundations -- with zero changes to
`lib/binary`, `lib/collections`, `lib/unicode`, `lib/encoding`, `lib/pretty`,
`lib/json`, `lib/xml`, `lib/calendar`, `lib/compiler`, `rune.plan`,
`runedoc.plan`, `runeopt.plan`, `runeisa.plan`, `runeffi.plan`, or
[libhosts.sml](../../../tests/runner/libhosts.sml) -- this roadmap specifies
**`lib/asn1` (`Area: Data formats`)**, a from-scratch, pure 7-bit ASCII Standard
ML '97, zero-`_prim`, **Rune-only** ASN.1 foundation library covering reading,
streaming, creating, compiling schemas, transcoding across all major ITU-T
transfer syntaxes, and **lossless minimal-diff updating** of both binary/PEM
ASN.1 files and `.asn` schema module files:

- **Complete ITU-T X.690 (`DER` Default, `BER`, `CER`) & RFC 7468 `PEM` (`M1`-`M3`):**
  - Strict, non-malleable **DER** (Distinguished Encoding Rules, ITU-T X.690
    02/2021) by default (`Asn1Config.der` / `Asn1Config.default`), defending
    against Bleichenbacher/Wycheproof-class malleability bugs (exact `0xFF`
    `BOOLEAN` true, minimal two's-complement `INTEGER`/`ENUMERATED`, minimal
    base-128 tag and OID VLQs, minimal definite lengths, forbidden indefinite
    lengths, primitive strings, zero trailing unused bits in `BIT STRING`,
    canonical `SET` tag ordering, canonical `SET OF` DER-byte ordering, omitted
    `DEFAULT` values, strict canonical `UTCTime`/`GeneralizedTime`).
  - Full **BER** (Basic Encoding Rules: definite and indefinite `0x80`/`00 00`
    EOC lengths, constructed `BIT STRING`/`OCTET STRING`/character strings,
    non-canonical lengths/booleans when permitted by config) and **CER**
    (Canonical Encoding Rules: mandatory indefinite length on constructed types
    and 1000-octet chunking for strings exceeding 1000 octets).
  - All 35 ITU-T X.680 universal types: arbitrary-precision `IntInf.int`
    `INTEGER` and `ENUMERATED`, exact binary/decimal/special `REAL` (with
    `lib/binary` `BinaryFloat` IEEE-754 bridge), `BIT STRING` (including named
    bit lists), `OCTET STRING`, `NULL`, `OBJECT IDENTIFIER` and `RELATIVE-OID`
    with arbitrary-precision `IntInf.int` arcs (handling `2.25.<128-bit UUID>`),
    all 11 restricted character strings (`UTF8String` via `lib/unicode`,
    `BMPString`/`UniversalString`/`IA5String` via `lib/encoding`, plus
    `NumericString`, `PrintableString`, `VisibleString`, `TeletexString`,
    `VideotexString`, `GraphicString`, `GeneralString`, `ObjectDescriptor`),
    and `UTCTime` / `GeneralizedTime` / X.680:2008+ `TIME` / `DATE` /
    `TIME-OF-DAY` / `DATE-TIME` / `DURATION` bridged directly to
    **`lib/calendar`** (`CivilDate.t`, `TimeOfDay.t`, `DateTime.plain`,
    `DateTime.instant`, `DateTime.duration`).
  - Full **RFC 7468 PEM** textual encapsulation over `lib/binary` `Base64`
    (strict RFC 7468 canonical 64-char lines and lenient real-world bundles,
    multi-block PEM files, pre-/post-encapsulation commentary).
  - Full **ITU-T X.680 ASN.1 Value Notation** parser and `lib/pretty`
    syntax-annotated pretty-printer (`Asn1.toDoc` / `Asn1.pretty`).
- **Complete ITU-T X.680-X.683 Schema Language Compiler & Validator (`M4`):**
  - Full `.asn` / `.asn1` module lexer (including ASN.1's classic same-line
    `-- ... --` comment termination rule and nested `/* ... */` block comments),
    parser, multi-module `IMPORTS`/`EXPORTS` linker, tag environment resolver
    (`EXPLICIT TAGS` default, `IMPLICIT TAGS`, `AUTOMATIC TAGS`, strictly
    enforcing X.680 section 31.2.7 always-explicit tagging on `CHOICE` and open
    types!), `EXTENSIBILITY IMPLIED`, `COMPONENTS OF`, extension markers `...`
    and version brackets `[[ ... ]]`, full subtype constraints (`SingleValue`,
    `ValueRange`, `Size`, `FROM` permitted alphabet, `ContainedSubtype`,
    `WITH COMPONENT`/`WITH COMPONENTS`, union `|`, intersection `^`, `EXCEPT`,
    and extensible constraints), **X.681 Information Object Classes** (`CLASS`,
    object sets, table and component-relation constraints `{@field}`, open
    types, plus legacy 1988 `DEFINED BY`), and **X.683 Parameterization**
    (`Type{Param}`).
  - Compiles real-world IETF and ITU-T modules (`PKIX1Explicit88` RFC 5280,
    RFC 5912, CMS RFC 5652, LDAPv3 RFC 4511, SNMPv2, ITU-T X.690/X.691 Annex A
    `PersonnelRecord`, IEEE 1609.2 / SAE J2735 V2X, 3GPP-style schemas),
    validates values against compiled types, and extracts effective PER/OER
    constraints.
- **All Ten ITU-T X.69x Schema-Driven Transfer Syntaxes & Transcoder (`M5`-`M7`):**
  - **X.690 (`DER` / `BER` / `CER`):** schema-guided `IMPLICIT`/`EXPLICIT`/
    `AUTOMATIC` tag resolution, `DEFAULT` injection/omission, `SET` canonical
    tag ordering, `SET OF` DER sorting, extension addition preservation, and
    open-type dispatch via X.681 table constraints.
  - **X.693 (`XER` & `CXER`) via `lib/xml`:** bidirectional mapping between
    schema-typed ASN.1 values and `Xml.document` (`lib/xml`).
  - **X.697 (`JER`) via `lib/json`:** bidirectional mapping between
    schema-typed ASN.1 values and `Json.value` (`lib/json`).
  - **X.696 (`OER` & `COER`):** schema-driven octet-aligned binary encoding
    (fixed 1/2/4/8-byte constrained signed/unsigned integers, length-prefixed
    arbitrary integers, short/long `ENUMERATED`, `SEQUENCE`/`SET` presence
    bitmaps, open-type extension additions, OER `CHOICE` tag prefixes).
  - **X.691 (`PER`: `UPER` / `CUPER` / `APER` / `CAPER`):** full bit-level
    unaligned and octet-aligned packed encoding engine with PER-visible
    constraint extraction (`INTEGER`, `SIZE`, known-multiplier `FROM` alphabet
    remapping), constrained/semi-constrained/unconstrained/normally-small whole
    numbers, 16K/32K/48K/64K length fragmentation, extension roots & open-type
    additions, and canonical `SET` tag reordering.
  - **One-call `Asn1Codec.transcode`:** lossless semantic transcoding between
    any pair of `DER`, `BER`, `CER`, `OER`, `COER`, `UPER`, `CUPER`, `APER`,
    `CAPER`, `XER`, `CXER`, `JER`, and Value Notation under a compiled schema.
- **Constant-Memory Streaming + Dual Lossless CST Editors & Huet Zippers (`M2`, `M8`-`M9`):**
  - **`Asn1Stream`:** $O(\text{depth})$ pull reader (`fromBytes`,
    `fromBinStream`, `fromChunks`), pure 1-byte-chunk-invariant push decoder
    (`pushDecoder`, `feed`, `finishPush`), streaming PEM framing, and symmetric
    streaming TLV + CER 1000-octet chunking writer.
  - **`Asn1Doc` & `Asn1Cursor` (Binary DER/BER/CER & PEM Lossless CST):**
    byte-span-preserving Concrete Syntax Tree retaining every original byte of
    untouched TLV nodes, tag/length encodings, indefinite-length frames, and
    PEM commentary/headers/line widths (`Asn1Doc.toBytes (Asn1Doc.parseBytes b)
    = b` and `Asn1Doc.toPem (Asn1Doc.parsePem s) = s` verbatim!). Surgical
    updates (`set`, `modify`, `delete`, `insertBefore`/`After`, `reencodeDerAt`,
    PEM block edits) rewrite ONLY modified nodes and recompute ONLY ancestor
    length headers, leaving untouched sibling subtrees (such as signed
    `tbsCertificate` bytes or untouched certificates in a CA bundle)
    byte-for-byte identical; paired with `Asn1Path`, `diffStats`, atomic
    `writeFile`/`updateFile`, and pure Huet zipper `Asn1Cursor`.
  - **`Asn1SchemaDoc` & `Asn1SchemaCursor` (`.asn` Schema Lossless CST):**
    byte-span-preserving Concrete Syntax Tree for `.asn`/`.asn1` source files
    retaining every original byte of `--` comments, nested `/* */` comments,
    blank lines, alignment, and untouched assignments (`Asn1SchemaDoc.toString
    (Asn1SchemaDoc.parse s) = s` verbatim!), enabling minimal-diff schema
    evolution (`setType`, `addType`, `removeType`, `setValue`, `addField`,
    `addExtensionField`, `removeField`, `addImport`, `setModuleTagging`),
    `diffStats`, atomic `writeFile`/`updateFile`, and pure Huet zipper
    `Asn1SchemaCursor`.
- **Four-Layer Conformance, Multi-Engine Differential & Security Verification Bar (`M10`-`M14`):**
  1. **Well-Known External Conformance Suites & Five Pre-Installed Live Host
     Oracles (`bin/rune-external asn1conf`):**
     - **Google Project Wycheproof** ASN.1 DER malleability torture vectors,
     - **C2SP `x509-limbo`** strict DER & PEM real-world/adversarial corpus,
     - **RustCrypto `formats`** (`der` / `pem-rfc7468`) and **`rusticata/asn1-rs`**
       X.690 BER/DER/CER/PEM/REAL/OID/time vectors,
     - **`vlm/asn1c`** (`tests-asn1c-compiler` -- 160+ real ITU-T X.680-X.683
       `.asn` compiler tests + RFC 5280/5912/5652/4511 modules),
     - **`eerimoq/asn1tools`** cross-encoding golden vectors across **BER, DER,
       CER, OER, COER, UPER, APER, XER, CXER, and JER** (including ITU-T
       `PersonnelRecord`, 3GPP, and V2X/J2735),
     - **Five live pre-installed host oracles** (zero extra installs required!):
       **OpenSSL 3.0.13**, **Python 3.12 `pyasn1 0.4.8`**, **Python 3.12
       `cryptography 41.0.7`** (Rust `rust-asn1` + OpenSSL), **Go 1.22
       `encoding/asn1` & `encoding/pem`**, and **Ruby 3.2 `OpenSSL::ASN1`**,
       plus optional auto-detected `asn1c` / `asn1tools` and deterministic
       `--no-oracle` offline mode!
  2. **Embedded Offline Suites & QuickCheck Property Laws (`tests/lib/asn1/`):**
     `x690_suite.sml`, `schema_suite.sml`, `packed_suite.sml`,
     `update_suite.sml`, `combinators.sml`, and `props.sml` (`lib/test/property`
     QuickCheck laws across all 10 encoding rules, 1-byte push invariance, DER
     idempotence, and CST/Cursor laws).
  3. **16 MiB Fixed-Heap Bomb Proof & 256 MiB Streaming Proof:**
     `asn1/@bomb-bound` (deep TLV nesting, 4 GiB length-claim OOM bombs, OID
     VLQ overflow, constructed-string segment floods, PER 64K fragmentation
     bombs, PEM floods, cyclic `.asn` schema expansion bombs) and
     `asn1/@stream-bound` (>= 256 MiB CER/BER/PEM stream processed inside a
     hard 16 MiB VM heap).
  4. **Benchmarks, Three Standalone `RuneOnly` Examples & Complete `runedoc` Docs:**
     `-O2 --count` benchmarks (`tests/lib/asn1/bench.sml`), three standalone
     examples under `examples/asn1/` (`cert_inspector_and_transcoder`,
     `pem_bundle_updater`, `telecom_per_oer_schema_updater`), and full
     `docs/lib/asn1/` reference pages.
- **Explicit Non-Goals (with Clean Future-Roadmap Handoffs):**
  Domain-specific cryptographic protocols and PKI semantics -- X.509 certificate
  chain/path validation, CRL/OCSP revocation checking, CMS/PKCS#7 cryptographic
  signing/verification, TLS 1.3 handshake state machines, LDAP/SNMP network
  transport, and C/SML code generation from `.asn` files -- are outside scope.
  `lib/asn1` provides the pure, reusable ASN.1 foundation (with X.509/PKCS#8/
  SPKI/LDAP/SNMP/V2X schemas used as conformance fixtures and examples) so
  future `lib/x509`, `lib/crypto`, or `lib/tls` libraries layer cleanly on top.
  ITU-T X.692 ECN (Encoding Control Notation) and X.694 (XSD-to-ASN.1 mapping)
  are also outside scope. Compilation on non-Rune SML '97 host compilers
  (`MLton`, `SML/NJ`, `Poly/ML`, `MLKit`) is outside scope (`D9`).

Written on 2026-12-12 on top of `4120450957` (after XML Part 1 & 2, Calendar,
SQLite, RealInf, Scheme, YAML, TOML, Markdown, and upgraded JSON). All four
owner scope decisions (target path `docs/plans/lib/asn1.md`, full X.680-X.683 +
BER/DER/CER/PEM/ValueNotation/XER/JER/OER/PER + dual lossless CSTs, Rune-only
policy with direct `lib/calendar` bridge, and pure ASN.1 foundation boundary
leaving X.509/PKCS#8 validation to future crypto libraries) were confirmed by
the owner on 2026-12-12.

What it rests on:

- **The codebase.** Inspection of [lib/binary/library.build](../../../lib/binary/library.build),
  [lib/binary/byte_buf_sig.sml](../../../lib/binary/byte_buf_sig.sml),
  [lib/binary/base64_sig.sml](../../../lib/binary/base64_sig.sml),
  [lib/binary/binary_float_sig.sml](../../../lib/binary/binary_float_sig.sml),
  [lib/encoding/encoding_sig.sml](../../../lib/encoding/encoding_sig.sml),
  [lib/unicode/library.build](../../../lib/unicode/library.build),
  [lib/collections/library.build](../../../lib/collections/library.build),
  [lib/pretty/pretty_sig.sml](../../../lib/pretty/pretty_sig.sml),
  [lib/json/json_sig.sml](../../../lib/json/json_sig.sml),
  [lib/xml/xml_sig.sml](../../../lib/xml/xml_sig.sml),
  [lib/calendar/civil_date_sig.sml](../../../lib/calendar/civil_date_sig.sml),
  [lib/calendar/time_of_day_sig.sml](../../../lib/calendar/time_of_day_sig.sml),
  [lib/calendar/date_time_sig.sml](../../../lib/calendar/date_time_sig.sml),
  [docs/plans/lib/yaml.md](yaml.md), [docs/plans/lib/toml.md](toml.md),
  [docs/plans/lib/markdown.md](markdown.md), [docs/plans/lib/json.md](json.md),
  [docs/lib/README.md](../../lib/README.md),
  [tests/runner/tools.sml](../../../tests/runner/tools.sml),
  [tests/runner/external-main.sml](../../../tests/runner/external-main.sml),
  [tests/runner/exampleprojects.sml](../../../tests/runner/exampleprojects.sml),
  [Makefile](../../../Makefile), and [AGENTS.md](../../../AGENTS.md).
- **The specifications.** ITU-T Recommendation X.680 (02/2021) | ISO/IEC 8824-1
  (ASN.1 Specification of Basic Notation), ITU-T X.681 (02/2021) (Information
  Object Specification), ITU-T X.682 (02/2021) (Constraint Specification),
  ITU-T X.683 (02/2021) (Parameterization of ASN.1 Specifications), ITU-T X.690
  (02/2021) | ISO/IEC 8825-1 (BER, CER, DER), ITU-T X.691 (02/2021) | ISO/IEC
  8825-2 (PER: Basic/Canonical, Aligned/Unaligned), ITU-T X.693 (02/2021) |
  ISO/IEC 8825-4 (XER & CXER), ITU-T X.696 (02/2021) | ISO/IEC 8825-7 (OER &
  COER), ITU-T X.697 (02/2021) | ISO/IEC 8825-8 (JER), IETF RFC 7468 (Textual
  Encodings of PKIX, PKCS, and CMS Structures / PEM), IETF RFC 5280 & RFC 5912
  (PKIX ASN.1 modules), and ISO 6093 (Decimal REAL representations).
- **The literature, conformance suites & reference implementations.**
  Olivier Dubuisson *ASN.1: Communication Between Heterogeneous Systems*
  (Morgan Kaufmann, 2000), John Larmouth *ASN.1 Complete* (1999), Burton
  Kaliski *A Layman's Guide to a Subset of ASN.1, BER, and DER* (RSA Labs),
  Haobin Ni et al. *ASN1*: Provably Correct, Non-malleable Parsing for ASN.1
  DER* (2023), Google Project Wycheproof (`google/wycheproof`), C2SP
  `x509-limbo` (`C2SP/x509-limbo`), `RustCrypto/formats` (`der`, `pem-rfc7468`),
  `rusticata/asn1-rs`, Lev Walkin's `vlm/asn1c`, Erik Moqvist's
  `eerimoq/asn1tools`, OpenSSL 3.0.13, Python `pyasn1 0.4.8` & `cryptography
  41.0.7`, Go `encoding/asn1`, Ruby `OpenSSL::ASN1`, and Huet's Zipper
  (JFP 1997).

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap ([asn1.md](asn1.md): Rune library & host oracle audit, 12 ASN.1 design traps, `D1`-`D12`, 15 complete SML '97 public signatures, X.680-X.683 + X.690/691/693/696/697 + RFC 7468 specs, dual lossless CST designs, conformance & bomb-bound specs, `M0`-`M14` DAG) | `4120450957` | done 2026-12-12 |
| M1 | Foundations & Primitive Types: `Asn1Pos` (`asn1_pos{_sig,}.sml`), `Asn1Config` (`asn1_config{_sig,}.sml`), `Asn1Tag` (`asn1_tag{_sig,}.sml`), `Asn1Oid` (`asn1_oid{_sig,}.sml` with arbitrary-precision `IntInf` arcs, VLQ codec & built-in registry), `Asn1Time` (`asn1_time{_sig,}.sml` bridged directly to `lib/calendar`), and `lib/asn1/library.build` (`requires binary collections unicode encoding pretty json xml calendar end`) | M0 | done 2026-12-12 |
| M2 | Constant-Memory Streaming Engine (`Asn1Stream`, `asn1_stream{_sig,}.sml`): $O(\text{depth})$ pull reader (`fromBytes`/`fromBinStream`/`fromChunks`), pure 1-byte-chunk-invariant push decoder (`pushDecoder`/`feed`/`finishPush`), BER/DER/CER tag/length/indefinite-length/EOC & CER 1000-octet chunk validation, streaming RFC 7468 PEM frame reader, and symmetric streaming TLV + CER writer | M1 | done 2026-12-12 |
| M3 | Core Data Model, X.690 Codecs, PEM, Value Notation & Builders (`Asn1`, `Asn1Build`, `asn1_real.sml`, `asn1_strings.sml`, `asn1_pem.sml`, `asn1_valnot.sml`): raw `tlv` & typed `value` ADTs (all 35 universal types, exact `REAL` + `BinaryFloat` bridge, all 11 restricted character strings via `lib/unicode` & `lib/encoding`), strict DER (default) / BER / CER codecs, RFC 7468 multi-block PEM via `lib/binary` `Base64`, X.680 Value Notation parser & `lib/pretty` syntax-annotated layout, deterministic `equal`/`compare`, atomic `writeFile`, and validating `Asn1Build` | M2 | done 2026-12-12 |
| M4 | Complete ITU-T X.680-X.683 Schema Frontend & Validator (`Asn1Schema`, `asn1_schema_lex.sml`, `asn1_schema_parse.sml`, `asn1_schema_resolve.sml`, `asn1_schema{_sig,}.sml`): `.asn`/`.asn1` lexer (`-- ... --` and nested `/* */`), parser, multi-module `IMPORTS`/`EXPORTS` linker, `EXPLICIT`/`IMPLICIT`/`AUTOMATIC TAGS` (enforcing X.680 section 31.2.7 always-explicit `CHOICE`/open-type tagging), `EXTENSIBILITY IMPLIED`, `COMPONENTS OF`, extension markers `...` / `[[ ... ]]`, full subtype constraints, X.681 `CLASS`/object sets/table constraints `{@field}` + legacy `DEFINED BY`, X.683 parameterization `Type{Param}`, value validator, and `lib/pretty` module emitter | M1, M3 | done 2026-12-12 |
| M5 | Schema-Driven X.690 (`DER`/`BER`/`CER`) + X.693 (`XER`/`CXER` via `lib/xml`) + X.697 (`JER` via `lib/json`) Engine (`Asn1Codec` Part 1: `asn1_codec_x690.sml`, `asn1_codec_xer.sml`, `asn1_codec_jer.sml`, `asn1_codec{_sig,}.sml`): schema-guided tagging, `DEFAULT` omission/injection, `SET`/`SET OF` DER sorting, X.681 open-type dispatch, `Xml.document` XER/CXER bridge, and `Json.value` JER bridge | M3, M4 | done 2026-12-12 |
| M6 | Schema-Driven X.696 (`OER`/`COER`) Engine (`Asn1Codec` Part 2: `asn1_codec_oer.sml`): fixed 1/2/4/8-byte constrained signed/unsigned integers, length-prefixed arbitrary integers, short/long `ENUMERATED`, `SEQUENCE`/`SET` preamble bitmaps, open-type extension additions, OER `CHOICE` tags, `REAL`, `BIT STRING`, `OCTET STRING`, and constrained strings/collections | M4, M5 | done 2026-12-12 |
| M7 | Schema-Driven X.691 (`PER`: `UPER`/`CUPER`/`APER`/`CAPER`) Bit-Level Engine & Cross-Syntax Transcoder (`Asn1Codec` Part 3: `asn1_bitbuf.sml`, `asn1_codec_per.sml`): bit reader/writer, PER-visible constraint extraction (`INTEGER`, `SIZE`, known-multiplier `FROM` alphabet remapping), constrained/semi-constrained/unconstrained/normally-small whole numbers, 16K/32K/48K/64K fragmentation, aligned vs unaligned octet padding, extensible roots & open-type additions, `SET` canonical reordering, and `Asn1Codec.transcode` across all transfer syntaxes | M4, M5 | done 2026-12-12 |
| M8 | Addressing & Lossless Binary/PEM Minimal-Diff Updater (`Asn1Path`, `Asn1Doc`, `Asn1Cursor`, `asn1_cst.sml`): untyped TLV & schema-named path expressions, byte-span-preserving DER/BER/CER & PEM CST with exact zero-edit identity (`toBytes (parseBytes b) = b`, `toPem (parsePem s) = s`), surgical updates recomputing only ancestor lengths while keeping untouched sibling raw bytes verbatim, `diffStats`, atomic `writeFile`/`updateFile`, and pure Huet zipper `Asn1Cursor` | M2, M3 | done 2026-12-12 |
| M9 | Lossless `.asn` Schema Source CST Updater (`Asn1SchemaDoc`, `Asn1SchemaCursor`, `asn1_schema_cst.sml`): byte-span-preserving `.asn` CST preserving `--` and nested `/* */` comments, layout, and untouched assignments (`toString (parse s) = s`), surgical type/value/field/extension/import updates, `diffStats`, atomic `writeFile`/`updateFile`, and pure Huet zipper `Asn1SchemaCursor` | M4 | done 2026-12-12 |
| M10 | Core Offline Test Suites & QuickCheck Property Laws (`tests/lib/asn1/{x690_suite,schema_suite,packed_suite,update_suite,combinators,props}.sml`): all 35 universal types, BER/DER/CER non-malleability matrix, PEM RFC 7468, Value Notation, RFC 5280/5912/5652/4511 & ITU-T Annex A schemas, OER/UPER/APER/XER/JER transcoding, lossless DER/PEM & `.asn` minimal-diff goldens, and `lib/test/property` QuickCheck laws | M6, M7, M8, M9 | done 2026-12-12 |
| M11 | External Conformance & Multi-Engine Differential Runner (`bin/rune-external asn1conf`, `tests/runner/asn1conf.sml`, `tests/runner/external-main.sml`): Google Wycheproof DER vectors, C2SP `x509-limbo`, RustCrypto `der`/`pem-rfc7468` & `rusticata/asn1-rs`, `vlm/asn1c` `.asn` compiler tests, `eerimoq/asn1tools` BER/DER/CER/OER/UPER/APER/XER/JER vectors, live pre-installed **OpenSSL 3.0.13**, **Python `pyasn1 0.4.8`**, **Python `cryptography 41.0.7`**, **Go 1.22 `encoding/asn1`**, and **Ruby 3.2 `OpenSSL::ASN1`**, plus optional `asn1c`/`asn1tools` and `--no-oracle` mode | M10 | done 2026-12-12 |
| M12 | Adversarial Security & Bounded-Memory Proofs: `tests/runner/asn1-bomb-bound.sml` (`asn1/@bomb-bound` inside 16 MiB fixed VM heap: deep TLV nesting, 4 GiB length-claim OOM bombs, OID VLQ overflow, constructed-string floods, PER fragmentation bombs, PEM floods, cyclic `.asn` schema loops) and `tests/runner/asn1-stream-bound.sml` (`asn1/@stream-bound`: >= 256 MiB CER/BER/PEM stream processed inside 16 MiB fixed VM heap) | M2, M7, M8, M9 | done 2026-12-12 |
| M13 | `-O2 --count` Benchmarks (`tests/lib/asn1/bench.sml`) & 3 Standalone `RuneOnly` Examples under `examples/asn1/` (`cert_inspector_and_transcoder`, `pem_bundle_updater`, `telecom_per_oer_schema_updater`) | M8, M9, M11 | done 2026-12-12 |
| M14 | Repository Wiring (`Makefile`, `tests/runner/{tools,exampleprojects,external-main}.sml`, `AGENTS.md`), full `runedoc` pages (`docs/lib/asn1/`, `docs/lib/README.md`), `make docs && make check-docs`, `bin/rune-test run 'lib/asn1/*' 'examples/inventory'`, `bin/rune-external asn1conf`, and closing sign-off | M11, M12, M13 | done 2026-12-12 |

```mermaid
flowchart TD
  M0["M0: Roadmap & 15 SML '97 signatures"]
  M1["M1: Asn1Pos, Asn1Config, Asn1Tag, Asn1Oid, Asn1Time"]
  M2["M2: Asn1Stream (pull/push BER/DER/CER & PEM)"]
  M3["M3: Asn1 (X.690, PEM, Value Notation) & Asn1Build"]
  M4["M4: Asn1Schema (ITU-T X.680-X.683 compiler & validator)"]
  M5["M5: Asn1Codec Pt 1 (DER/BER/CER, XER/lib/xml, JER/lib/json)"]
  M6["M6: Asn1Codec Pt 2 (X.696 OER/COER)"]
  M7["M7: Asn1Codec Pt 3 (X.691 UPER/APER & transcode)"]
  M8["M8: Asn1Path, Asn1Doc (binary/PEM CST) & Asn1Cursor"]
  M9["M9: Asn1SchemaDoc (.asn CST) & Asn1SchemaCursor"]
  M10["M10: Offline X.690/Schema/Packed/Update & QuickCheck suites"]
  M11["M11: asn1conf (Wycheproof, limbo, asn1c, asn1tools, OpenSSL/pyasn1/Go/Ruby)"]
  M12["M12: 16 MiB bomb-bound & 256 MiB stream-bound"]
  M13["M13: Benchmarks & 3 RuneOnly examples/asn1/*"]
  M14["M14: Wiring, runedoc, docs-check & verification"]

  M0 --> M1
  M1 --> M2
  M2 --> M3
  M1 --> M4
  M3 --> M4
  M3 --> M5
  M4 --> M5
  M4 --> M6
  M5 --> M6
  M4 --> M7
  M5 --> M7
  M2 --> M8
  M3 --> M8
  M4 --> M9
  M6 --> M10
  M7 --> M10
  M8 --> M10
  M9 --> M10
  M10 --> M11
  M2 --> M12
  M7 --> M12
  M8 --> M12
  M9 --> M12
  M8 --> M13
  M9 --> M13
  M11 --> M13
  M11 --> M14
  M12 --> M14
  M13 --> M14
```

Parallelism in the DAG:

- After `M4` lands `Asn1Schema` and `M5` lands `Asn1Codec` Part 1, **`M6` (OER/COER)**, **`M7` (UPER/APER)**, **`M8` (`Asn1Path`/`Asn1Doc`/`Asn1Cursor`)**, and **`M9` (`Asn1SchemaDoc`/`Asn1SchemaCursor`)** can all proceed in parallel.
- Once `M7`, `M8`, and `M9` land, **`M12` (16 MiB bomb-bound & 256 MiB stream-bound)** runs in parallel with **`M10` -> `M11`**.
- After `M11` (`asn1conf`) lands, **`M13` (benchmarks + 3 `RuneOnly` examples)** completes before `M14` final wiring and `runedoc` verification.

---

## Critical Audit: Twelve Subtle ASN.1 Specification & Security Traps

Real-world ASN.1 implementations (OpenSSL, NSS, BoringSSL, GnuTLS, Java, Python,
telecom decoders) have suffered decades of security CVEs and interoperability
failures from subtle ITU-T X.680/X.69x edge cases. `lib/asn1` addresses every
one structurally from day one:

1. **BER/DER Non-Malleability & Cryptographic Ambiguity (`D1`, `D2`).**
   CVE-class signature-forgery bugs (Bleichenbacher '06, BERserk, OpenSSL/NSS
   DER parser differentials, *ASN1* 2023*) arise when decoders accept multiple
   byte representations for the same logical ASN.1 value:
   - **`BOOLEAN` (X.690 section 8.2, 11.1):** BER treats any `0x01..0xFF` as
     `TRUE`; DER and CER require exact `0xFF` for `TRUE`, `0x00` for `FALSE`,
     always length `1`.
   - **`INTEGER` / `ENUMERATED` minimal two's-complement (X.690 section 8.3.2):**
     Length `0` is ALWAYS illegal. Two or more content octets whose first 9
     bits are all `0` (`0x00 0x00..0x7F`) or all `1` (`0xFF 0x80..0xFF`) are
     illegal in **both BER and DER**!
   - **Tag minimal base-128 (X.690 section 8.1.2.4):** Tag numbers `0..30` MUST
     use short form; long form (`0x1F` + base-128) MUST NOT encode `< 31` and
     MUST NOT have a leading `0x80` octet.
   - **Length encoding (X.690 section 8.1.3, 10.1):** Length octet `0xFF` is
     reserved and ALWAYS illegal. Indefinite length (`0x80` ... `00 00` EOC) is
     valid ONLY on constructed encodings in BER/CER (and mandatory on
     constructed encodings in CER), NEVER in DER and NEVER on primitive values.
     In DER/CER, definite lengths MUST use minimal octets (short form for
     `0..127`, no leading `0x00`).
   *Resolution:* `Asn1Config.der` (the default!) enforces every X.690 section
   10/11 rule strictly with zero ambiguity; `Asn1Config.ber` and
   `Asn1Config.cer` relax only what X.690 permits for those rules.

2. **`BIT STRING` Unused-Bits, Named Bit Lists & Constructed Chunking (`D2`).**
   - Empty content (length `0`) is illegal; the first octet `unusedBits` MUST
     be in `0..7`; if length is `1` (zero bit-octets), `unusedBits` MUST be
     `0`.
   - In DER/CER, all `unusedBits` trailing bits in the last octet MUST be zero.
   - When encoding a `BIT STRING` with a `NamedBitList` under DER/CER (X.690
     section 11.2.2), all trailing zero bits MUST be stripped (all-zero named
     bit lists encode as the single octet `0x00`).
   - Constructed `BIT STRING` (allowed in BER; required in CER if `> 1000`
     content octets) permits non-zero `unusedBits` ONLY on its final primitive
     segment; intermediate segments with non-zero `unusedBits` are malformed!

3. **`OBJECT IDENTIFIER` & `RELATIVE-OID` Arbitrary-Precision Arcs & VLQ Non-Malleability (`D2`).**
   - The first subidentifier encodes `40 * arc0 + arc1` where `arc0 in {0, 1, 2}`;
     when `arc0 in {0, 1}`, `arc1` MUST be in `0..39`; when `arc0 = 2`, `arc1`
     is unbounded (`IntInf.int`, e.g., ISO/ITU-T UUID OIDs `2.25.<128-bit>`!).
   - Every base-128 subidentifier MUST be minimally encoded (leading `0x80` is
     forbidden -- rejecting CVE-style VLQ padding attacks), and an `OID` MUST
     have at least two arcs (`>= 1` subidentifier).

4. **`REAL` Exact Representation Across Binary, Decimal & Special Forms (`D2`).**
   X.690 section 8.5 & 11.3 defines three distinct `REAL` wire forms:
   - Length `0` = `+0.0`;
   - Special real values: `0x40` = `+INF`, `0x41` = `-INF`, `0x42` = `NaN`,
     `0x43` = `-0.0` (X.690:2008+);
   - Binary encoding (bit 8 = `1`): sign `S`, base `B in {2, 8, 16}` (DER
     requires `B = 2`), scaling factor `F in 0..3` (DER requires `F = 0` and
     odd unsigned mantissa `N`!), minimal two's-complement exponent `E`;
   - Decimal encoding (bits 8..7 = `00`): ISO 6093 NR1/NR2/NR3 ASCII decimal
     (`0x01`, `0x02`, `0x03`; DER requires canonical NR3 with no leading `+`
     or redundant zeros).
   *Resolution:* `Asn1.real_val` preserves exact symbolic representation
   (`RealZero | RealNegZero | RealPosInf | RealNegInf | RealNaN | RealBinary of
   {mantissa : IntInf.int, base : int, exp : IntInf.int} | RealDecimal of
   string`) with exact conversion to/from IEEE-754 `real` via `lib/binary`
   `BinaryFloat`, so no precision is ever lost on round-trips.

5. **`SET` vs. `SET OF` Canonical DER/CER Ordering & `DEFAULT` Omission (`D2`, `D4`).**
   - `SET` components are ordered by **tag** (`Universal < Application <
     Context < Private`, then ascending tag number).
   - `SET OF` elements are ordered **lexicographically by their complete
     DER-encoded byte vectors** (X.690 section 11.6) -- NOT by logical value or
     tag! Strict DER decoding rejects out-of-order `SET` and `SET OF` payloads.
   - `DEFAULT` values in `SEQUENCE`/`SET` MUST be omitted in DER/CER encoding
     and rejected if explicitly encoded in strict DER decoding.

6. **Restricted Character Strings & Legacy Encodings (`D2`).**
   Each of ASN.1's 11 string types has exact character-set and encoding rules:
   - `NumericString` (`0..9`, space),
   - `PrintableString` (`A-Z`, `a-z`, `0-9`, space, `' ( ) + , - . / : = ?` --
     notably excluding `@`, `_`, `*`!),
   - `IA5String` (7-bit US-ASCII `0x00..0x7F` via `Encoding.Ascii`),
   - `VisibleString` / `ISO646String` (`0x20..0x7E`),
   - `UTF8String` (strict UTF-8 via `lib/unicode` `Utf8`),
   - `BMPString` (strict 2-byte big-endian UCS-2 without surrogates via
     `Encoding.Utf16BE` + surrogate rejection),
   - `UniversalString` (strict 4-byte big-endian UTF-32 via `Encoding.Utf32BE`),
   - `TeletexString` (`T61String`), `VideotexString`, `GraphicString`,
     `GeneralString`, `ObjectDescriptor` (preserved cleanly as raw/validated
     byte strings for real-world legacy X.509 certificates).

7. **`UTCTime`, `GeneralizedTime` & X.680:2008+ Temporal Bridge to `lib/calendar` (`D2`, `D9`).**
   - `UTCTime`: `YYMMDDhhmm[ss](Z|+hhmm|-hhmm)`. DER mandates seconds present,
     UTC `Z` only, and no fractional seconds. Two-digit year interpretation
     defaults to RFC 5280 section 4.1.2.5.1 (`50..99` -> `1950..1999`,
     `00..49` -> `2000..2049`), configurable via `Asn1Config.withUtcTimePivot`.
   - `GeneralizedTime`: `YYYYMMDDhh[mm[ss]][(.|,)f...](Z|+hhmm|-hhmm|local)`.
     DER mandates `YYYYMMDDhhmmss[.f...]Z` with UTC `Z`, mandatory seconds,
     `.` (never `,`), NO trailing fractional zeros (`...500Z` is illegal!), and
     NO dangling decimal point (`...00.Z` is illegal!).
   - X.680:2008+ `TIME`, `DATE`, `TIME-OF-DAY`, `DATE-TIME`, `DURATION` bridge
     directly to `lib/calendar` (`CivilDate.t`, `TimeOfDay.t`, `DateTime.plain`,
     `DateTime.instant`, `DateTime.duration`)!

8. **X.680 Section 31.2.7 Always-Explicit Tagging on `CHOICE` & Open Types (`D3`).**
   Even inside an `IMPLICIT TAGS` or `AUTOMATIC TAGS` module, a tag applied to
   a `CHOICE` type, an open type (`CLASS.&Type` / `ANY`), or a dummy parameter
   reference is **ALWAYS `EXPLICIT`** (otherwise the inner alternative tag
   would be overwritten and become ambiguous!). Furthermore, `AUTOMATIC TAGS`
   assigns `[0], [1], ...` ONLY to a `SEQUENCE`/`SET`/`CHOICE` whose root
   components contain *no* manual tags at all. `Asn1Schema` resolves tagging
   during schema compilation so every downstream codec (`DER`, `BER`, `CER`,
   `OER`, `PER`) sees exact resolved tags.

9. **ASN.1 Lexical Comment Quirks (`-- ... --` and Nested `/* ... */`) (`D3`, `D8`).**
   In X.680 section 12.6, a `--` comment ends at **either** end-of-line **or**
   another `--` on the same line (so `-- comment -- INTEGER` leaves `INTEGER`
   uncommented, and `----` is an empty comment!), while `/* ... */` comments
   nest arbitrarily deeply! Both `Asn1Schema`'s lexer and `Asn1SchemaDoc`'s
   lossless CST handle both rules identically.

10. **ITU-T X.691 PER (`UPER`/`APER`) Effective Constraints, Alignment & 16K..64K Fragmentation (`D5`).**
    - Only **PER-visible** constraints affect wire bit layout (`INTEGER`
      bounds, `SIZE`, `FROM` on known-multiplier strings `IA5String`,
      `VisibleString`, `PrintableString`, `NumericString`, `BMPString`,
      `UniversalString`, and `SingleValue`); `UTF8String` `FROM` is NOT
      PER-visible!
    - Constrained whole numbers `lb..ub` (`range = ub - lb + 1`): `range = 1`
      emits **0 bits**; UPER always emits `ceil(log2(range))` unaligned bits;
      APER emits unaligned bits for `range < 256`, 1 octet aligned for
      `range = 256`, 2 octets aligned for `257..65536`, and constrained-length
      prefix + aligned minimal unsigned octets for `range > 65536`.
    - Normally small non-negative whole numbers (`0` + 6-bit `0..63`, or `1` +
      semi-constrained `>= 64`) govern extension addition indices.
    - Unconstrained lengths `>= 16384` MUST fragment into `64K` (`0xC4`),
      `48K` (`0xC3`), `32K` (`0xC2`), `16K` (`0xC1`) blocks terminated by a
      final `< 16K` block (even `0` for exact multiples of 16K!).
    - Extensible `SEQUENCE`/`SET`/`CHOICE` wrap extension additions (and
      `[[ ... ]]` extension addition groups) in length-prefixed **open types**
      so older decoders skip unknown additions cleanly.

11. **ITU-T X.696 OER/COER Fixed-Width Bounds & Canonical Rules (`D5`).**
    OER chooses fixed-width `1, 2, 4, 8`-byte integers whenever the effective
    bounds `(lb, ub)` lie within unsigned `[0, 2^k - 1]` or signed
    `[-2^(k-1), 2^(k-1) - 1]` for `k in {8, 16, 32, 64}`, falling back to
    length-prefixed minimal unsigned/two's-complement otherwise. `COER`
    further enforces `BOOLEAN` `0xFF`, minimal length determinants, zero unused
    `BIT STRING` bits, and omitted `DEFAULT` components.

12. **Lossless Binary/PEM Updating Without Corrupting Cryptographic Signatures + Bounded-Memory Bombs (`D6`, `D7`, `D10`).**
    - Re-encoding an entire DER file or multi-certificate PEM bundle from an
      untyped AST destroys BER indefinite lengths, custom tags/padding, PEM
      comments/headers, and can alter raw signed payloads (`tbsCertificate`).
      `Asn1Doc` stores byte-exact slices for every untouched TLV and PEM
      framing segment (`Clean` vs `Dirty`), recomputing ONLY ancestor length
      headers along edited paths!
    - Adversarial inputs routinely send 4-byte length claims (`84 FF FF FF FF`
      claiming 4 GiB inside a 10-byte file!), 50,000-level nested `30 80 ...`
      sequences, giant OID base-128 runs, or cyclic `COMPONENTS OF` schema
      loops. Every decoder checks remaining input bounds *before* allocating
      and enforces configurable caps inside a hard 16 MiB VM heap (`@bomb-bound`
      and `@stream-bound`).

---

## Where We Are: Rune Platform Inventory & Pre-Installed Live Host Oracles

### Existing Rune libraries reused (zero changes to any existing library!)

| Rune Library | Used in `lib/asn1` For |
|---|---|
| [lib/binary](../../../lib/binary/README.md) | `ByteBuf` (bounded buffers & backpatching), `Binary`, `BinaryFloat` (IEEE-754 `REAL` conversion), `Base64` (strict RFC 7468 PEM), `Hex` (XER/JER/hex dumps) |
| [lib/collections](../../../lib/collections/README.md) | `CharBuf`, `DynArray`, `ListSort` (canonical DER `SET`/`SET OF` & PER sorting), `StringMap`, `IntMap` (schema symbol/tag/OID tables) |
| [lib/unicode](../../../lib/unicode/README.md) | `Utf8` (`UTF8String` & `.asn` source UTF-8), `Ascii`, `CodePoint` (character-set validation & PER `FROM` remapping) |
| [lib/encoding](../../../lib/encoding/README.md) | `Encoding.Utf16BE` (`BMPString`), `Encoding.Utf32BE` (`UniversalString`), `Encoding.Ascii` (`IA5String`) |
| [lib/calendar](../../../lib/calendar/README.md) | `CivilDate`, `TimeOfDay`, `DateTime` (`UTCTime`, `GeneralizedTime`, and X.680:2008+ `TIME`/`DATE`/`TIME-OF-DAY`/`DATE-TIME`/`DURATION`) |
| [lib/xml](../../../lib/xml/README.md) | Bidirectional ITU-T X.693 `XER` / `CXER` (`Xml.document`, `XmlBuild`) |
| [lib/json](../../../lib/json/README.md) | Bidirectional ITU-T X.697 `JER` (`Json.value`, `JsonBuild`) |
| [lib/pretty](../../../lib/pretty/README.md) | Syntax-annotated X.680 Value Notation and `.asn` module pretty-printing (`Pretty.doc`) |

### Verified pre-installed live host reference implementations & external suites

Audit of this Linux host confirms **five major ASN.1 implementations** are
already pre-installed with zero extra installs required:

| Oracle / Suite | Host Status | Role in `lib/asn1` Verification |
|---|---|---|
| **OpenSSL 3.0.13** (`/usr/bin/openssl`) | **Pre-installed** | Live differential oracle for `openssl asn1parse`, X.509/PKCS#8/CRL BER/DER/PEM parsing, and malformed DER rejection |
| **Python 3.12.3 `pyasn1 0.4.8`** | **Pre-installed** | Live differential **BER / CER / DER** decoder & encoder oracle across all universal types, tags, `SEQUENCE`, `SET`, `CHOICE`, `REAL`, `OID`, and time types |
| **Python 3.12.3 `cryptography 41.0.7`** (Rust `rust-asn1` + OpenSSL) | **Pre-installed** | Ultra-strict cryptographic DER & PEM acceptance/rejection oracle |
| **Go 1.22.2 `encoding/asn1` & `encoding/pem`** | **Pre-installed** | Independent Go runtime differential oracle for strict DER & RFC 7468 PEM |
| **Ruby 3.2.3 `OpenSSL::ASN1`** | **Pre-installed** | Independent BER/DER/indefinite-length/constructed-string differential oracle |
| **Google Project Wycheproof** (`google/wycheproof`) | External corpus (`bin/rune-external asn1conf --wycheproof DIR`) | Cryptographic DER non-malleability torture vectors (overlong lengths, non-minimal ints, bad padding, trailing garbage) |
| **C2SP `x509-limbo`** (`C2SP/x509-limbo`) | External corpus (`--limbo DIR`) | Modern real-world & adversarial PEM/DER X.509 certificate corpus |
| **RustCrypto `formats` (`der`/`pem-rfc7468`) & `rusticata/asn1-rs`** | External corpus (`--rustcrypto DIR`, `--asn1rs DIR`) | X.690 BER/DER/CER, PEM RFC 7468, `REAL`, `OID`, `UTCTime`, `GeneralizedTime`, constructed strings |
| **`vlm/asn1c`** (`tests/tests-asn1c-compiler/`) | External corpus (`--asn1c-tests DIR`, optional live binary) | 160+ real ITU-T X.680/X.681/X.683 `.asn` grammar/semantic tests + RFC 5280/5912/5652/4511 modules |
| **`eerimoq/asn1tools`** (`tests/files/`) | External corpus (`--asn1tools DIR`, optional live package) | Cross-encoding golden vectors across **BER, DER, CER, OER, COER, UPER, APER, XER, CXER, and JER** (incl. ITU-T `PersonnelRecord`, 3GPP, V2X/J2735) |

---

## What the Specifications Say

### Matrix of All Ten ITU-T X.69x Encoding Rules + PEM + Value Notation

| Transfer Syntax | Standard | Schema Required? | Canonical? | Wire Format & Key Rules |
|---|---|---|---|---|
| **DER** (Default) | ITU-T X.690 | Optional (self-describing TLV; schema resolves `IMPLICIT`/names/`DEFAULT`) | Yes | Strict TLV: definite minimal lengths, `BOOLEAN` `0xFF`, primitive strings, zero unused `BIT STRING` bits, sorted `SET`/`SET OF`, omitted `DEFAULT`, UTC `Z` times |
| **BER** | ITU-T X.690 | Optional | No | General TLV: definite or indefinite (`0x80`..`00 00`) lengths, constructed strings, non-minimal lengths, non-`0xFF` booleans, unsorted `SET` |
| **CER** | ITU-T X.690 | Optional | Yes | Streaming canonical TLV: mandatory indefinite length on constructed values, strings `> 1000` octets split into 1000-octet primitive chunks |
| **PEM** | IETF RFC 7468 | No (wraps DER/BER) | Optional | `-----BEGIN <LABEL>-----` + 64-char RFC 4648 Base64 + `-----END <LABEL>-----`; multi-block bundles with commentary |
| **OER / COER** | ITU-T X.696 | **Yes** (`Asn1Schema`) | COER: Yes | Octet-aligned tagless schema encoding: fixed 1/2/4/8-byte constrained ints, length-prefixed arbitrary ints, presence bitmaps, open-type extensions |
| **UPER / CUPER** | ITU-T X.691 | **Yes** (`Asn1Schema`) | CUPER: Yes | Bit-packed unaligned encoding: `ceil(log2(range))`-bit fields, PER-visible constraints (`SIZE`, `FROM`), normally-small ints, 16K..64K fragmentation |
| **APER / CAPER** | ITU-T X.691 | **Yes** (`Asn1Schema`) | CAPER: Yes | Bit-packed octet-aligned encoding: aligns fields `>= 256` values and octet/bit/character strings on byte boundaries; 16K..64K fragmentation |
| **XER / CXER** | ITU-T X.693 | **Yes** (`Asn1Schema`) | CXER: Yes | XML representation directly over `lib/xml` (`Xml.document`): `<TypeName>` elements, `<true/>`, hex `OCTET STRING`, CXER sorted `SET`/`SET OF` |
| **JER** | ITU-T X.697 | **Yes** (`Asn1Schema`) | No | JSON representation directly over `lib/json` (`Json.value`): `Bool`, `Number`, hex `String`, `{"value", "length"}` `BIT STRING`, `Object`, `Array` |
| **Value Notation** | ITU-T X.680 | Optional | No | Human-readable ASN.1 text (`{ name "John", age 42, flags '1011'B, key 'DEADBEEF'H }`) parsed & rendered via `lib/pretty` |

---

## Architectural Decisions (`D1`-`D12`)

| Decision | Choice | Summary |
|---|---|---|
| **D1** | Pure ASN.1 foundation in `lib/asn1` (`Area: Data formats`) | Covers generic ASN.1 completely; real X.509/PKCS#8/SPKI/LDAP/SNMP/V2X schemas & artifacts serve as conformance tests & examples, leaving full X.509/CMS/TLS crypto semantics to future libraries |
| **D2** | Strict non-malleable **DER** by default + full **BER**, **CER**, **RFC 7468 PEM**, **Value Notation** & `lib/calendar` bridge | Defends against all classic X.690 malleability CVEs by default; supports all 35 universal types, exact `IntInf` OIDs, exact symbolic `REAL` (+ `BinaryFloat`), all 11 restricted strings, and native `lib/calendar` times |
| **D3** | Complete **ITU-T X.680-X.683** schema compiler (`Asn1Schema`) | Full `.asn`/`.asn1` lexer (`-- ... --`, nested `/* */`), parser, multi-module linker, `EXPLICIT`/`IMPLICIT`/`AUTOMATIC TAGS` (incl. section 31.2.7 `CHOICE`/open-type always-explicit rule), constraints, X.681 `CLASS`/table constraints, X.683 parameterization, validator, and `Pretty` emitter |
| **D4** | Schema-driven **X.690 (`DER`/`BER`/`CER`)**, **X.693 (`XER`/`CXER` -> `lib/xml`)**, and **X.697 (`JER` -> `lib/json`)** | Unified `Asn1Codec` engine over one compiled `Asn1Schema.schema` and one labeled `Asn1.typed_value`, zero XML/JSON codec duplication |
| **D5** | Schema-driven **X.696 (`OER`/`COER`)** and **X.691 (`UPER`/`CUPER`/`APER`/`CAPER`)** + cross-syntax `transcode` | Full octet-aligned OER and bit-level PER engines with PER-visible constraints, `FROM` alphabet remapping, extension open types, 16K..64K fragmentation, and one-call transcoding across all 10 transfer syntaxes |
| **D6** | Constant-memory $O(\text{depth})$ streaming (`Asn1Stream`) | Pull reader, 1-byte-chunk-invariant pure push decoder, streaming PEM framing, and symmetric streaming TLV + CER 1000-octet chunking writer |
| **D7** | Lossless Binary/PEM CST (`Asn1Doc`, `Asn1Path`, `Asn1Cursor`) | Byte-span-preserving TLV & PEM CST with exact zero-edit identity (`toBytes (parseBytes b) = b`, `toPem (parsePem s) = s`); surgical updates recompute only ancestor lengths while keeping untouched sibling raw bytes (e.g. `tbsCertificate`) byte-identical; atomic POSIX persistence + Huet zipper |
| **D8** | Lossless `.asn` Schema Source CST (`Asn1SchemaDoc`, `Asn1SchemaCursor`) | Byte-span-preserving `.asn` CST retaining `--` and nested `/* */` comments, layout, and untouched assignments (`toString (parse s) = s`) with surgical minimal-diff schema editing, atomic persistence, and Huet zipper |
| **D9** | **Rune-only** library (`RuneOnly`) reusing `lib/calendar` + 7 core Rune libraries | `requires binary collections unicode encoding pretty json xml calendar end`; zero changes to `lib/compiler`, `rune.plan`, or `libhosts.sml`, matching `lib/yaml`, `lib/toml`, and `lib/markdown` |
| **D10** | Configurable DoS bounds + 16 MiB bomb & 256 MiB stream proofs | Strict pre-allocation length checks and configurable depth/length/children/OID/fragment/PEM/schema limits verified by `asn1/@bomb-bound` and `asn1/@stream-bound` inside a hard 16 MiB VM heap |
| **D11** | Multi-suite & 5-engine live differential verification (`bin/rune-external asn1conf`) | Wycheproof, `x509-limbo`, RustCrypto/`asn1-rs`, `vlm/asn1c`, `eerimoq/asn1tools`, plus pre-installed OpenSSL 3.0.13, Python `pyasn1 0.4.8` & `cryptography 41.0.7`, Go 1.22, Ruby 3.2, and `--no-oracle` mode |
| **D12** | `-O2 --count` benchmarks, 3 `RuneOnly` examples & full `runedoc` docs | `tests/lib/asn1/bench.sml`, `examples/asn1/{cert_inspector_and_transcoder,pem_bundle_updater,telecom_per_oer_schema_updater}`, and complete `docs/lib/asn1/` pages |

---

## Acyclic Library & Module Architecture

```mermaid
flowchart TD
  Bin["lib/binary"]
  Col["lib/collections"]
  Uni["lib/unicode"]
  Enc["lib/encoding"]
  Cal["lib/calendar"]
  Pre["lib/pretty"]
  Jsn["lib/json"]
  Xml["lib/xml"]

  Pos["Asn1Pos (ASN1_POS)"]
  Cfg["Asn1Config (ASN1_CONFIG)"]
  Tag["Asn1Tag (ASN1_TAG)"]
  Oid["Asn1Oid (ASN1_OID)"]
  Tim["Asn1Time (ASN1_TIME)"]
  Str["Asn1Stream (ASN1_STREAM)"]
  Main["Asn1 (ASN1, primary facade)"]
  Bld["Asn1Build (ASN1_BUILD)"]
  Sch["Asn1Schema (ASN1_SCHEMA)"]
  Cod["Asn1Codec (ASN1_CODEC)"]
  Pth["Asn1Path (ASN1_PATH)"]
  Doc["Asn1Doc (ASN1_DOC)"]
  Cur["Asn1Cursor (ASN1_CURSOR)"]
  SDoc["Asn1SchemaDoc (ASN1_SCHEMA_DOC)"]
  SCur["Asn1SchemaCursor (ASN1_SCHEMA_CURSOR)"]

  Bin --> Pos
  Uni --> Pos
  Pos --> Cfg
  Pos --> Tag
  Bin --> Oid
  Pos --> Oid
  Cal --> Tim
  Pos --> Tim
  Bin --> Str
  Col --> Str
  Pos --> Str
  Cfg --> Str
  Tag --> Str
  Bin --> Main
  Col --> Main
  Uni --> Main
  Enc --> Main
  Pre --> Main
  Pos --> Main
  Cfg --> Main
  Tag --> Main
  Oid --> Main
  Tim --> Main
  Str --> Main
  Pos --> Bld
  Tag --> Bld
  Oid --> Bld
  Tim --> Bld
  Main --> Bld
  Col --> Sch
  Uni --> Sch
  Pre --> Sch
  Pos --> Sch
  Cfg --> Sch
  Tag --> Sch
  Oid --> Sch
  Main --> Sch
  Bin --> Cod
  Col --> Cod
  Uni --> Cod
  Enc --> Cod
  Jsn --> Cod
  Xml --> Cod
  Pos --> Cod
  Cfg --> Cod
  Tag --> Cod
  Oid --> Cod
  Tim --> Cod
  Main --> Cod
  Sch --> Cod
  Pos --> Pth
  Tag --> Pth
  Main --> Pth
  Bin --> Doc
  Col --> Doc
  Pos --> Doc
  Cfg --> Doc
  Tag --> Doc
  Str --> Doc
  Main --> Doc
  Pth --> Doc
  Main --> Cur
  Pth --> Cur
  Doc --> Cur
  Col --> SDoc
  Pos --> SDoc
  Cfg --> SDoc
  Sch --> SDoc
  Sch --> SCur
  SDoc --> SCur
```

### Planned `lib/asn1/library.build`

```text
(* The ASN.1 library (docs/plans/lib/asn1.md): ITU-T X.680-X.683 schema
   compiler and validator, ITU-T X.690 (DER default, BER, CER), RFC 7468 PEM,
   X.680 Value Notation, ITU-T X.693 XER/CXER (lib/xml), ITU-T X.697 JER
   (lib/json), ITU-T X.696 OER/COER, ITU-T X.691 PER (UPER/APER), constant-
   memory streaming, lossless binary/PEM and .asn schema CST minimal-diff
   updaters, and pure Huet zipper cursors. *)
requires binary collections unicode encoding pretty json xml calendar end
exports (structure Asn1Pos, signature ASN1_POS,
         structure Asn1Config, signature ASN1_CONFIG,
         structure Asn1Tag, signature ASN1_TAG,
         structure Asn1Oid, signature ASN1_OID,
         structure Asn1Time, signature ASN1_TIME,
         structure Asn1Stream, signature ASN1_STREAM,
         structure Asn1, signature ASN1,
         structure Asn1Build, signature ASN1_BUILD,
         structure Asn1Schema, signature ASN1_SCHEMA,
         structure Asn1Codec, signature ASN1_CODEC,
         structure Asn1Path, signature ASN1_PATH,
         structure Asn1Doc, signature ASN1_DOC,
         structure Asn1Cursor, signature ASN1_CURSOR,
         structure Asn1SchemaDoc, signature ASN1_SCHEMA_DOC,
         structure Asn1SchemaCursor, signature ASN1_SCHEMA_CURSOR)
annotate "demand" in
  asn1_pos_sig.sml
  asn1_pos.sml
  asn1_config_sig.sml
  asn1_config.sml
  asn1_tag_sig.sml
  asn1_tag.sml
  asn1_oid_sig.sml
  asn1_oid.sml
  asn1_time_sig.sml
  asn1_time.sml
  asn1_util.sml
  asn1_stream_sig.sml
  asn1_stream.sml
  asn1_real.sml
  asn1_strings.sml
  asn1_pem.sml
  asn1_valnot.sml
  asn1_sig.sml
  asn1.sml
  asn1_build_sig.sml
  asn1_build.sml
  asn1_schema_lex.sml
  asn1_schema_parse.sml
  asn1_schema_resolve.sml
  asn1_schema_sig.sml
  asn1_schema.sml
  asn1_bitbuf.sml
  asn1_codec_x690.sml
  asn1_codec_xer.sml
  asn1_codec_jer.sml
  asn1_codec_oer.sml
  asn1_codec_per.sml
  asn1_codec_sig.sml
  asn1_codec.sml
  asn1_path_sig.sml
  asn1_path.sml
  asn1_cst.sml
  asn1_doc_sig.sml
  asn1_doc.sml
  asn1_cursor_sig.sml
  asn1_cursor.sml
  asn1_schema_cst.sml
  asn1_schema_doc_sig.sml
  asn1_schema_doc.sml
  asn1_schema_cursor_sig.sml
  asn1_schema_cursor.sml
end
```

---

## Complete Public SML '97 Signatures (All 15 Modules)

All 15 signatures below follow Rune's SML '97 and `runedoc` conventions (pure
7-bit ASCII, no `withtype` inside signatures, `Area: Data formats`, first
summary paragraph <= 160 chars, usage heads, `Raises:`, and executable
`Example:` claims).

### 1. `ASN1_POS` (`lib/asn1/asn1_pos_sig.sml`)

```sml
(* Source positions, byte/bit spans, and structured diagnostics for binary
   BER/DER/CER/OER/PER streams, PEM bundles, Value Notation, and .asn schemas.

   Text line and column numbers are 1-based; binary offsets are 0-based byte
   offsets with optional 0..7 intra-byte bit offsets for PER diagnostics.

   Area: Data formats *)
signature ASN1_POS =
sig
  (* A position in a binary or textual ASN.1 input stream. *)
  type pos = {
    byteOffset : int,
    bitOffset : int,
    line : int,
    column : int
  }

  (* A source range between `startPos` and `endPos`, optionally tagged with
     a file, PEM label, or module name. *)
  type span = {
    source : string option,
    startPos : pos,
    endPos : pos
  }

  (* Classification of an ASN.1 error. *)
  datatype error_category =
      Lexical
    | Tag
    | Length
    | Content
    | Canonical
    | Indefinite
    | Pem
    | Schema
    | Constraint
    | Per
    | Oer
    | Xer
    | Jer
    | Path
    | Limit
    | Serialization
    | Io

  (* A structured ASN.1 error carrying category, short machine code, human
     message, source span, and optional context note. *)
  type error = {
    category : error_category,
    code : string,
    message : string,
    span : span,
    context : string option
  }

  (* Raised by ASN.1 decoders, encoders, schema compilers, validators, and editors. *)
  exception Asn1Error of error

  (* The initial position at byte offset 0, bit offset 0, line 1, column 1.

     Example: `#byteOffset Asn1Pos.start = 0 andalso #line Asn1Pos.start = 1` *)
  val start : pos

  (* A synthetic empty span at `start` with no source name. *)
  val emptySpan : span

  (* `byteSpan (src, offset, len)` builds a binary span covering `[offset, offset + len)`. *)
  val byteSpan : string option * int * int -> span

  (* `bitSpan (src, byteOff, bitOff)` builds a single-bit span for PER diagnostics. *)
  val bitSpan : string option * int * int -> span

  (* `formatPos p` formats text positions as `"line:column"` or binary offsets
     as `"@0xHEX"` (with `":bit"` when `bitOffset > 0`).

     Example: `Asn1Pos.formatPos Asn1Pos.start = "1:1"` *)
  val formatPos : pos -> string

  (* `formatError e` formats `e` as a single human-readable diagnostic line. *)
  val formatError : error -> string

  (* `formatErrorWithSource (src, e)` formats `e` followed by the offending
     source line and a caret underline for textual `.asn`/PEM/Value Notation errors. *)
  val formatErrorWithSource : string * error -> string

  (* `formatHexDump (bytes, e)` formats `e` followed by a 16-byte-wide hex/ASCII
     window around `#byteOffset (#startPos (#span e))` with an offset caret. *)
  val formatHexDump : Word8Vector.vector * error -> string
end
```

### 2. `ASN1_CONFIG` (`lib/asn1/asn1_config_sig.sml`)

```sml
(* Forward-compatible configuration, ITU-T transfer-syntax presets, strictness
   policies, DoS resource bounds, and emission options for `lib/asn1`.

   Area: Data formats *)
signature ASN1_CONFIG =
sig
  (* ITU-T ASN.1 transfer syntax (encoding rule). *)
  datatype encoding_rule =
      Der   (* ITU-T X.690 Distinguished Encoding Rules (default, canonical). *)
    | Ber   (* ITU-T X.690 Basic Encoding Rules (general TLV). *)
    | Cer   (* ITU-T X.690 Canonical Encoding Rules (indefinite + 1000-byte chunks). *)
    | Oer   (* ITU-T X.696 Basic Octet Encoding Rules. *)
    | Coer  (* ITU-T X.696 Canonical Octet Encoding Rules. *)
    | Uper  (* ITU-T X.691 Basic Unaligned Packed Encoding Rules. *)
    | Cuper (* ITU-T X.691 Canonical Unaligned Packed Encoding Rules. *)
    | Aper  (* ITU-T X.691 Basic Aligned Packed Encoding Rules. *)
    | Caper (* ITU-T X.691 Canonical Aligned Packed Encoding Rules. *)
    | Xer   (* ITU-T X.693 Basic XML Encoding Rules. *)
    | Cxer  (* ITU-T X.693 Canonical XML Encoding Rules. *)
    | Jer   (* ITU-T X.697 JSON Encoding Rules. *)

  (* Policy when trailing bytes follow a complete top-level ASN.1 value. *)
  datatype trailing_policy =
      RejectTrailing (* Strict default: raise `Asn1Error` (`Content`). *)
    | AllowTrailing  (* Stop cleanly at end of first complete value. *)

  (* Policy for RFC 7468 PEM whitespace, headers, and line length. *)
  datatype pem_mode =
      PemStrict  (* Strict RFC 7468: exact 64-char Base64 lines, no Proc-Type headers. *)
    | PemLenient (* Accepts legacy OpenSSL PEM headers, varied wrapping, and surrounding text. *)

  (* Configurable DoS and memory-safety resource bounds. *)
  type limits = {
    maxDepth : int option,
    maxLengthBytes : int option,
    maxChildren : int option,
    maxOidArcs : int option,
    maxFragments : int option,
    maxPemBlocks : int option,
    maxInputBytes : int option,
    maxSchemaExpansion : int option
  }

  (* Formatting options for Value Notation, `.asn` schema, PEM, XER, and JER emission. *)
  type emit_config = {
    indent : int,
    width : int,
    pemLineWidth : int,
    hexUppercase : bool,
    resolveOidNames : bool,
    lineEnding : string
  }

  (* Abstract ASN.1 parser, codec, and validator configuration. *)
  type config

  (* Strict ITU-T X.690 DER preset with safe resource bounds (default). *)
  val der : config

  (* Default configuration (alias for `der`). *)
  val default : config

  (* General ITU-T X.690 BER preset (allows indefinite lengths & constructed strings). *)
  val ber : config

  (* ITU-T X.690 CER preset (enforces indefinite constructed & 1000-byte chunking). *)
  val cer : config

  (* Preset builder for any ITU-T `encoding_rule`. *)
  val forRule : encoding_rule -> config

  (* Safe default resource bounds preventing deep-nesting, length-claim, and flood DoS. *)
  val defaultLimits : limits

  (* Unbounded limits for trusted large streaming inputs (`Asn1Stream`). *)
  val unlimited : limits

  (* Default formatting options (2-space indent, width 80, 64-char PEM lines, LF). *)
  val defaultEmit : emit_config

  (* `withRule r cfg` selects transfer syntax `r`. *)
  val withRule : encoding_rule -> config -> config

  (* `withTrailing p cfg` sets the trailing-bytes policy. *)
  val withTrailing : trailing_policy -> config -> config

  (* `withPemMode m cfg` selects strict RFC 7468 or lenient PEM parsing. *)
  val withPemMode : pem_mode -> config -> config

  (* `withStrictStrings b cfg` controls strict restricted character-set validation. *)
  val withStrictStrings : bool -> config -> config

  (* `withUtcTimePivot year cfg` sets the 2-digit `UTCTime` pivot year (default `1950`,
     mapping `50..99` -> `1950..1999` and `00..49` -> `2000..2049` per RFC 5280). *)
  val withUtcTimePivot : int -> config -> config

  (* `withLimits lim cfg` installs resource bounds `lim`. *)
  val withLimits : limits -> config -> config

  (* `withSource name cfg` attaches an optional source filename or label for diagnostics. *)
  val withSource : string option -> config -> config

  (* Accessors for the fields of `config`. *)
  val rule : config -> encoding_rule
  val trailing : config -> trailing_policy
  val pemMode : config -> pem_mode
  val strictStrings : config -> bool
  val utcTimePivot : config -> int
  val limits : config -> limits
  val source : config -> string option
end
```

### 3. `ASN1_TAG` (`lib/asn1/asn1_tag_sig.sml`)

```sml
(* ASN.1 tag classes, universal tag constants (ITU-T X.680 Table 1), canonical
   DER/PER tag ordering, and ITU-T X.690 short/long tag wire encoding.

   Area: Data formats *)
signature ASN1_TAG =
sig
  (* The four ITU-T X.680 tag classes in canonical DER/PER order. *)
  datatype tag_class =
      Universal   (* Bits 8..7 = 00 *)
    | Application (* Bits 8..7 = 01 *)
    | Context     (* Bits 8..7 = 10 *)
    | Private     (* Bits 8..7 = 11 *)

  (* Tagging mode in ASN.1 type definitions. *)
  datatype tag_mode = Explicit | Implicit

  (* An ASN.1 tag identifying class, constructed bit, and arbitrary non-negative number. *)
  type tag = {
    tagClass : tag_class,
    constructed : bool,
    number : IntInf.int
  }

  (* `make (cls, constructed, n)` constructs a tag after verifying `n >= 0`.

     Raises: `Asn1Pos.Asn1Error` (`Tag`) if `n < 0`. *)
  val make : tag_class * bool * int -> tag

  (* `makeInf (cls, constructed, n)` constructs a tag with arbitrary-precision `n >= 0`.

     Raises: `Asn1Pos.Asn1Error` (`Tag`) if `n < 0`. *)
  val makeInf : tag_class * bool * IntInf.int -> tag

  (* `context (constructed, n)` builds a context-specific tag `[n]`. *)
  val context : bool * int -> tag

  (* `application (constructed, n)` builds an application tag `[APPLICATION n]`. *)
  val application : bool * int -> tag

  (* `privateTag (constructed, n)` builds a private tag `[PRIVATE n]`. *)
  val privateTag : bool * int -> tag

  (* ITU-T X.680 universal tag constants (tags 1..34). *)
  val boolTag : tag              (* UNIVERSAL 1, primitive *)
  val integerTag : tag           (* UNIVERSAL 2, primitive *)
  val bitStringTag : tag         (* UNIVERSAL 3, primitive *)
  val octetStringTag : tag       (* UNIVERSAL 4, primitive *)
  val nullTag : tag              (* UNIVERSAL 5, primitive *)
  val oidTag : tag               (* UNIVERSAL 6, primitive *)
  val objectDescriptorTag : tag  (* UNIVERSAL 7, primitive *)
  val externalTag : tag          (* UNIVERSAL 8, constructed *)
  val realTag : tag              (* UNIVERSAL 9, primitive *)
  val enumeratedTag : tag        (* UNIVERSAL 10, primitive *)
  val embeddedPdvTag : tag       (* UNIVERSAL 11, constructed *)
  val utf8StringTag : tag        (* UNIVERSAL 12, primitive *)
  val relOidTag : tag            (* UNIVERSAL 13, primitive *)
  val timeTag : tag              (* UNIVERSAL 14, primitive *)
  val sequenceTag : tag          (* UNIVERSAL 16, constructed *)
  val setTag : tag               (* UNIVERSAL 17, constructed *)
  val numericStringTag : tag     (* UNIVERSAL 18, primitive *)
  val printableStringTag : tag   (* UNIVERSAL 19, primitive *)
  val teletexStringTag : tag     (* UNIVERSAL 20, primitive *)
  val videotexStringTag : tag    (* UNIVERSAL 21, primitive *)
  val ia5StringTag : tag         (* UNIVERSAL 22, primitive *)
  val utcTimeTag : tag           (* UNIVERSAL 23, primitive *)
  val generalizedTimeTag : tag   (* UNIVERSAL 24, primitive *)
  val graphicStringTag : tag     (* UNIVERSAL 25, primitive *)
  val visibleStringTag : tag     (* UNIVERSAL 26, primitive *)
  val generalStringTag : tag     (* UNIVERSAL 27, primitive *)
  val universalStringTag : tag   (* UNIVERSAL 28, primitive *)
  val characterStringTag : tag   (* UNIVERSAL 29, constructed *)
  val bmpStringTag : tag         (* UNIVERSAL 30, primitive *)
  val dateTag : tag              (* UNIVERSAL 31, primitive *)
  val timeOfDayTag : tag         (* UNIVERSAL 32, primitive *)
  val dateTimeTag : tag          (* UNIVERSAL 33, primitive *)
  val durationTag : tag          (* UNIVERSAL 34, primitive *)

  (* `sameIdentity (a, b)` tests equality of `(tagClass, number)` ignoring `constructed`. *)
  val sameIdentity : tag * tag -> bool

  (* `equal (a, b)` tests exact equality of class, constructed bit, and number. *)
  val equal : tag * tag -> bool

  (* `compareCanonical (a, b)` orders tags per X.690 section 6.4 / 11.5:
     `Universal < Application < Context < Private`, then ascending `number`. *)
  val compareCanonical : tag * tag -> order

  (* `encodeTag t` encodes `t` in minimal ITU-T X.690 short or long form.

     Example: `Word8Vector.sub (Asn1Tag.encodeTag Asn1Tag.sequenceTag, 0) = 0wx30` *)
  val encodeTag : tag -> Word8Vector.vector

  (* `decodeTag (bytes, offset)` decodes an X.690 tag starting at `offset`,
     returning `(tag, nextOffset)`. Rejects non-minimal long forms and leading `0x80`.

     Raises: `Asn1Pos.Asn1Error` (`Tag`) on truncation or invalid tag octets. *)
  val decodeTag : Word8Vector.vector * int -> tag * int

  (* `toString t` formats `t` for diagnostics (for example `"UNIVERSAL 16 (SEQUENCE)"`
     or `"[0] CONSTRUCTED"`). *)
  val toString : tag -> string
end
```

### 4. `ASN1_OID` (`lib/asn1/asn1_oid_sig.sml`)

```sml
(* Validated ITU-T X.680 OBJECT IDENTIFIER and RELATIVE-OID values with
   arbitrary-precision `IntInf.int` arcs, strict minimal X.690 base-128 VLQ
   codecs, ASN.1 brace notation, and an extensible well-known OID name registry.

   Area: Data formats *)
signature ASN1_OID =
sig
  (* Validated `OBJECT IDENTIFIER` (`>= 2` arcs; `arc0 in 0..2`; `arc1 <= 39` when `arc0 < 2`). *)
  eqtype oid

  (* Validated `RELATIVE-OID` (`>= 1` non-negative `IntInf.int` arcs). *)
  eqtype rel_oid

  (* `fromInts arcs` constructs an `oid` from `int` arcs.

     Raises: `Asn1Pos.Asn1Error` (`Content`) if `arcs` violates ITU-T X.680 rules.

     Example: `Asn1Oid.toString (Asn1Oid.fromInts [1, 2, 840, 113549]) = "1.2.840.113549"` *)
  val fromInts : int list -> oid

  (* `fromIntInfs arcs` constructs an `oid` from arbitrary-precision `IntInf.int` arcs
     (supporting UUID OIDs `2.25.<128-bit>`).

     Raises: `Asn1Pos.Asn1Error` (`Content`) if invalid. *)
  val fromIntInfs : IntInf.int list -> oid

  (* `toArcs o` returns the arc sequence of `o` as `IntInf.int list`. *)
  val toArcs : oid -> IntInf.int list

  (* `parse s` parses dotted-decimal `"1.2.840.113549.1.1.11"` or ASN.1 brace
     notation `"{ iso(1) member-body(2) us(840) 113549 }"`.

     Raises: `Asn1Pos.Asn1Error` (`Content`) on invalid syntax or arc rules. *)
  val parse : string -> oid

  (* `toString o` renders `o` in canonical dotted-decimal notation. *)
  val toString : oid -> string

  (* `toBraceNotation o` renders `o` as `"{ 1 2 840 ... }"`. *)
  val toBraceNotation : oid -> string

  (* `encodeContent o` encodes `o` as X.690 section 8.19 content octets (without TL). *)
  val encodeContent : oid -> Word8Vector.vector

  (* `decodeContent bytes` decodes X.690 section 8.19 content octets into an `oid`,
     rejecting empty input, trailing truncated VLQs, and non-minimal leading `0x80`.

     Raises: `Asn1Pos.Asn1Error` (`Content` or `Limit`) on malformed octets. *)
  val decodeContent : Word8Vector.vector -> oid

  (* `decodeContentWith cfg bytes` decodes OID content octets enforcing `cfg` limits. *)
  val decodeContentWith : Asn1Config.config -> Word8Vector.vector -> oid

  (* `isPrefixOf (prefix, full)` is `true` iff `prefix` is a leading arc prefix of `full`. *)
  val isPrefixOf : oid * oid -> bool

  (* `appendRel (base, rel)` appends relative arcs `rel` onto `base`. *)
  val appendRel : oid * rel_oid -> oid

  (* `compare (a, b)` defines a lexicographic total order over `oid` arc sequences. *)
  val compare : oid * oid -> order

  (* ---- RELATIVE-OID ---- *)

  (* `relFromIntInfs arcs` constructs a validated `RELATIVE-OID` (`>= 1` non-negative arcs). *)
  val relFromIntInfs : IntInf.int list -> rel_oid

  (* `relToArcs r` returns the arc sequence of `r`. *)
  val relToArcs : rel_oid -> IntInf.int list

  (* `parseRel s` parses dotted `"840.113549"` or brace `"{ 840 113549 }"` `RELATIVE-OID`. *)
  val parseRel : string -> rel_oid

  (* `relToString r` formats `r` as dotted-decimal text. *)
  val relToString : rel_oid -> string

  (* `encodeRelContent r` encodes `r` as X.690 section 8.20 content octets. *)
  val encodeRelContent : rel_oid -> Word8Vector.vector

  (* `decodeRelContentWith cfg bytes` decodes X.690 section 8.20 `RELATIVE-OID` content. *)
  val decodeRelContentWith : Asn1Config.config -> Word8Vector.vector -> rel_oid

  (* `compareRel (a, b)` orders two `RELATIVE-OID`s lexicographically. *)
  val compareRel : rel_oid * rel_oid -> order

  (* ---- Extensible Well-Known OID Registry ---- *)

  (* Immutable map of well-known OIDs to short human names for diagnostics & pretty-printing. *)
  type registry

  (* Built-in compact registry of common ITU-T/ISO/IETF OIDs (X.500, PKIX, digest/key IDs). *)
  val standardRegistry : registry

  (* `register (reg, oid, name)` returns an updated registry binding `oid` to `name`. *)
  val register : registry * oid * string -> registry

  (* `lookupName (reg, o)` returns `SOME shortName` if `o` is registered, or `NONE`. *)
  val lookupName : registry * oid -> string option

  (* `lookupOid (reg, name)` looks up a registered OID by short name. *)
  val lookupOid : registry * string -> oid option
end
```

### 5. `ASN1_TIME` (`lib/asn1/asn1_time_sig.sml`)

```sml
(* Strict ITU-T X.690 `UTCTime`, `GeneralizedTime`, and ITU-T X.680:2008+
   `TIME`, `DATE`, `TIME-OF-DAY`, `DATE-TIME`, and `DURATION` codecs bridged
   directly to `lib/calendar`.

   Area: Data formats *)
signature ASN1_TIME =
sig
  (* Time zone offset representation preserved for BER round-tripping. *)
  datatype zone =
      Utc                 (* Trailing `Z` (required by DER/CER). *)
    | OffsetMinutes of int (* Explicit `+/-HHMM` offset in minutes (BER only). *)
    | Local               (* Floating local time with no zone designator (`GeneralizedTime` BER only). *)

  (* Decoded `UTCTime` bridged to `lib/calendar`. *)
  type utc_time = {
    date : CivilDate.t,
    time : TimeOfDay.t,
    hasSeconds : bool,
    zone : zone
  }

  (* Decoded `GeneralizedTime` bridged to `lib/calendar`. *)
  type generalized_time = {
    date : CivilDate.t,
    time : TimeOfDay.t,
    fracDigits : string option, (* Preserves exact fractional precision beyond ns if any. *)
    zone : zone
  }

  (* `parseUtcTime cfg s` parses a `UTCTime` string under `cfg` (enforcing DER
     seconds + `Z` when `rule = Der | Cer`, using `utcTimePivot` for 2-digit years).

     Raises: `Asn1Pos.Asn1Error` (`Content` or `Canonical`) on invalid syntax or date.

     Example: `CivilDate.toYmd (#date (Asn1Time.parseUtcTime Asn1Config.der "261212103000Z")) = {year = 2026, month = 12, day = 12}` *)
  val parseUtcTime : Asn1Config.config -> string -> utc_time

  (* `formatUtcTimeDer u` formats `u` in strict canonical DER `YYMMDDhhmmssZ` UTC form.

     Raises: `Asn1Pos.Asn1Error` (`Serialization`) if the UTC year falls outside 100-year window. *)
  val formatUtcTimeDer : utc_time -> string

  (* `formatUtcTimeBer u` formats `u` preserving `hasSeconds` and `zone`. *)
  val formatUtcTimeBer : utc_time -> string

  (* `utcTimeFromInstant inst` constructs a canonical UTC `utc_time` from a `DateTime.instant`. *)
  val utcTimeFromInstant : DateTime.instant -> utc_time

  (* `utcTimeToInstant u` converts `u` to an exact `lib/calendar` `DateTime.instant`. *)
  val utcTimeToInstant : utc_time -> DateTime.instant

  (* `parseGeneralizedTime cfg s` parses a `GeneralizedTime` string under `cfg`
     (enforcing DER `YYYYMMDDhhmmss[.f...]Z` with no trailing fractional zeros).

     Raises: `Asn1Pos.Asn1Error` (`Content` or `Canonical`) on invalid syntax or non-DER form. *)
  val parseGeneralizedTime : Asn1Config.config -> string -> generalized_time

  (* `formatGeneralizedTimeDer g` formats `g` in strict canonical DER `YYYYMMDDhhmmss[.f...]Z`.

     Raises: `Asn1Pos.Asn1Error` (`Serialization`) if `zone = Local` or year outside `0000..9999`. *)
  val formatGeneralizedTimeDer : generalized_time -> string

  (* `formatGeneralizedTimeBer g` formats `g` preserving `zone` and precision. *)
  val formatGeneralizedTimeBer : generalized_time -> string

  (* `generalizedTimeFromInstant inst` constructs a canonical UTC `generalized_time`. *)
  val generalizedTimeFromInstant : DateTime.instant -> generalized_time

  (* `generalizedTimeToInstant g` converts `g` to `SOME instant`, or `NONE` if `zone = Local`. *)
  val generalizedTimeToInstant : generalized_time -> DateTime.instant option

  (* `generalizedTimeToPlain g` projects the wall-clock `DateTime.plain` of `g`. *)
  val generalizedTimeToPlain : generalized_time -> DateTime.plain

  (* ---- ITU-T X.680:2008+ ISO 8601 Temporal Types (tags 14, 31-34) ---- *)

  (* `parseDate s` / `formatDate d`: X.680 `DATE` (`YYYY-MM-DD`) <-> `CivilDate.t`. *)
  val parseDate : string -> CivilDate.t
  val formatDate : CivilDate.t -> string

  (* `parseTimeOfDay s` / `formatTimeOfDay t`: X.680 `TIME-OF-DAY` (`HH:MM:SS`) <-> `TimeOfDay.t`. *)
  val parseTimeOfDay : string -> TimeOfDay.t
  val formatTimeOfDay : TimeOfDay.t -> string

  (* `parseDateTime s` / `formatDateTime p`: X.680 `DATE-TIME` (`YYYY-MM-DDTHH:MM:SS`) <-> `DateTime.plain`. *)
  val parseDateTime : string -> DateTime.plain
  val formatDateTime : DateTime.plain -> string

  (* `parseDuration s` / `formatDuration d`: X.680 `DURATION` (ISO 8601 `P...`) <-> `DateTime.duration`. *)
  val parseDuration : string -> DateTime.duration
  val formatDuration : DateTime.duration -> string

  (* Deterministic chronological / structural comparisons. *)
  val compareUtcTime : utc_time * utc_time -> order
  val compareGeneralizedTime : generalized_time * generalized_time -> order
end
```

### 6. `ASN1_STREAM` (`lib/asn1/asn1_stream_sig.sml`)

```sml
(* Constant-memory O(depth) streaming pull reader, pure 1-byte-chunk-invariant
   push decoder, streaming RFC 7468 PEM frame reader, and symmetric streaming
   TLV/CER writer for ITU-T X.690 BER, DER, and CER.

   Area: Data formats *)
signature ASN1_STREAM =
sig
  (* Length encoding form recorded on each TLV header event. *)
  datatype length_form =
      Definite of int
    | Indefinite

  (* A streaming X.690 TLV or PEM framing event. *)
  datatype event =
      StartConstructed of {tag : Asn1Tag.tag, length : length_form, span : Asn1Pos.span}
    | EndConstructed of {tag : Asn1Tag.tag, span : Asn1Pos.span}
    | Primitive of {tag : Asn1Tag.tag, bytes : Word8Vector.vector, span : Asn1Pos.span}
    | PrimitiveChunk of {tag : Asn1Tag.tag, bytes : Word8Vector.vector, final : bool, span : Asn1Pos.span}
    | PemStart of {label : string, headers : (string * string) list, span : Asn1Pos.span}
    | PemEnd of {label : string, span : Asn1Pos.span}

  (* Pull reader holding O(depth) open container frames and a rolling byte window. *)
  type reader

  (* Pure immutable incremental push decoder state. *)
  type push_decoder

  (* Symmetric streaming TLV / CER / PEM writer. *)
  type writer

  (* ---- Pull reader constructors ---- *)

  (* `fromBytes cfg bv` creates a streaming X.690 reader over `bv`. *)
  val fromBytes : Asn1Config.config -> Word8Vector.vector -> reader

  (* `fromBinStream cfg ins` creates a streaming reader over `BinIO.instream` (multi-value capable). *)
  val fromBinStream : Asn1Config.config -> BinIO.instream -> reader

  (* `fromChunks cfg nextChunk` creates a streaming reader pulling byte chunks until `NONE`. *)
  val fromChunks : Asn1Config.config -> (unit -> Word8Vector.vector option) -> reader

  (* `fromPemStream cfg ins` streams a multi-block RFC 7468 PEM file emitting `PemStart`,
     inner TLV events, and `PemEnd` in O(depth) memory without buffering entire blocks. *)
  val fromPemStream : Asn1Config.config -> TextIO.instream -> reader

  (* `next r` pulls the next event from `r`, or `NONE` at clean EOF.

     Raises: `Asn1Pos.Asn1Error` on malformed tag/length/EOC/PEM or limit breach. *)
  val next : reader -> event option

  (* `fold f init r` folds all events of `r` strictly in O(depth) heap space. *)
  val fold : (event * 'a -> 'a) -> 'a -> reader -> 'a

  (* `app f r` visits every event of `r` in order. *)
  val app : (event -> unit) -> reader -> unit

  (* ---- Pure incremental push decoder (1-byte chunk invariant) ---- *)

  (* `pushDecoder cfg` creates a fresh pure push decoder under `cfg`. *)
  val pushDecoder : Asn1Config.config -> push_decoder

  (* `feed (d, chunk)` consumes `chunk`, returning completed events and the next state. *)
  val feed : push_decoder * Word8VectorSlice.slice -> event list * push_decoder

  (* `finishPush d` signals EOF and validates all open containers are cleanly closed. *)
  val finishPush : push_decoder -> event list

  (* ---- Symmetric streaming writer (DER, BER, CER 1000-octet chunking) ---- *)

  (* `writerToSink cfg sink` creates a streaming writer emitting encoded byte chunks to `sink`.
     In `Cer` mode, automatically emits indefinite-length containers and 1000-octet string chunks! *)
  val writerToSink : Asn1Config.config -> (Word8Vector.vector -> unit) -> writer

  (* `writerToBinStream cfg outs` creates a streaming writer targeting `BinIO.outstream`. *)
  val writerToBinStream : Asn1Config.config -> BinIO.outstream -> writer

  (* `writeEvent (w, ev)` writes event `ev` to `w`. *)
  val writeEvent : writer * event -> unit

  (* `finishWriter w` validates balanced containers and flushes final output. *)
  val finishWriter : writer -> unit
end
```

### 7. `ASN1` (`lib/asn1/asn1_sig.sml`)

```sml
(* Primary ASN.1 facade: raw TLV and typed universal value models, strict ITU-T
   X.690 DER (default) / BER / CER codecs, RFC 7468 PEM multi-block codecs,
   ITU-T X.680 Value Notation parsing and `lib/pretty` rendering, deterministic
   equality/ordering, atomic file I/O, and typed decoding combinators.

   Area: Data formats *)
signature ASN1 =
sig
  (* Exact ITU-T X.690 `REAL` representation preserving full symbolic precision. *)
  datatype real_val =
      RealZero
    | RealNegZero
    | RealPosInf
    | RealNegInf
    | RealNaN
    | RealBinary of {mantissa : IntInf.int, base : int, exp : IntInf.int}
    | RealDecimal of string

  (* An ASN.1 `BIT STRING` with `0 <= unusedBits <= 7`. *)
  type bit_string = {
    bytes : Word8Vector.vector,
    unusedBits : int
  }

  (* Raw X.690 Tag-Length-Value tree (schema-independent). *)
  datatype tlv =
      TlvPrimitive of {tag : Asn1Tag.tag, bytes : Word8Vector.vector}
    | TlvConstructed of {tag : Asn1Tag.tag, children : tlv list}

  (* Typed universal & tagged ASN.1 value model (supports both schema-less and
     schema-resolved labeled values). *)
  datatype value =
      Bool of bool
    | Integer of IntInf.int
    | Enumerated of IntInf.int
    | BitString of bit_string
    | OctetString of Word8Vector.vector
    | Null
    | Oid of Asn1Oid.oid
    | RelOid of Asn1Oid.rel_oid
    | Real of real_val
    | Utf8String of string
    | NumericString of string
    | PrintableString of string
    | TeletexString of Word8Vector.vector
    | VideotexString of Word8Vector.vector
    | IA5String of string
    | GraphicString of Word8Vector.vector
    | VisibleString of string
    | GeneralString of Word8Vector.vector
    | UniversalString of string
    | BmpString of string
    | ObjectDescriptor of string
    | UtcTime of Asn1Time.utc_time
    | GeneralizedTime of Asn1Time.generalized_time
    | Time of string
    | Date of CivilDate.t
    | TimeOfDay of TimeOfDay.t
    | DateTime of DateTime.plain
    | Duration of DateTime.duration
    | Sequence of value list
    | Set of value list
    | Tagged of {tag : Asn1Tag.tag, explicit : bool, inner : value}
    | RawTlv of tlv

  (* A single RFC 7468 PEM block (`-----BEGIN <label>----- ... -----END <label>-----`). *)
  type pem_block = {
    label : string,
    headers : (string * string) list,
    bytes : Word8Vector.vector
  }

  (* Syntax-highlighting roles for `lib/pretty` rendering. *)
  datatype role =
      Keyword
    | TagRole
    | FieldName
    | NumberRole
    | StringRole
    | HexRole
    | OidRole
    | TimeRole
    | Punctuation
    | CommentRole

  (* ---- X.690 TLV Parsing & Encoding ---- *)

  (* `parseTlvDer bytes` strictly parses a DER TLV tree.

     Raises: `Asn1Pos.Asn1Error` on any non-DER encoding or trailing bytes. *)
  val parseTlvDer : Word8Vector.vector -> tlv

  (* `parseTlvBer bytes` parses a general BER TLV tree (definite or indefinite). *)
  val parseTlvBer : Word8Vector.vector -> tlv

  (* `parseTlvCer bytes` strictly parses a CER TLV tree. *)
  val parseTlvCer : Word8Vector.vector -> tlv

  (* `parseTlvWith cfg bytes` parses a TLV tree under `cfg`. *)
  val parseTlvWith : Asn1Config.config -> Word8Vector.vector -> tlv

  (* `encodeTlvDer t` encodes `t` in canonical DER. *)
  val encodeTlvDer : tlv -> Word8Vector.vector

  (* `encodeTlvWith cfg t` encodes `t` under `cfg` (`Der`, `Ber`, or `Cer`). *)
  val encodeTlvWith : Asn1Config.config -> tlv -> Word8Vector.vector

  (* ---- Typed Universal X.690 Parsing & Encoding ---- *)

  (* `parseDer bytes` parses strict DER into a typed `value`.

     Example: `Asn1.equal (Asn1.parseDer (Asn1.encodeDer (Asn1.Integer (IntInf.fromInt 42))), Asn1.Integer (IntInf.fromInt 42))` *)
  val parseDer : Word8Vector.vector -> value

  (* `parseBer bytes` parses BER into a typed `value`. *)
  val parseBer : Word8Vector.vector -> value

  (* `parseCer bytes` parses strict CER into a typed `value`. *)
  val parseCer : Word8Vector.vector -> value

  (* `parseWith cfg bytes` parses bytes under `cfg` into a typed `value`. *)
  val parseWith : Asn1Config.config -> Word8Vector.vector -> value

  (* `parseFile cfg path` reads and parses a binary DER/BER/CER file. *)
  val parseFile : Asn1Config.config -> string -> value

  (* `fromTlv cfg t` decodes a raw `tlv` into a typed universal `value`. *)
  val fromTlv : Asn1Config.config -> tlv -> value

  (* `toTlv cfg v` converts a typed `value` into a raw `tlv`. *)
  val toTlv : Asn1Config.config -> value -> tlv

  (* `encodeDer v` encodes `v` in strict canonical DER (sorting `Set` by tag). *)
  val encodeDer : value -> Word8Vector.vector

  (* `encodeBer v` encodes `v` in BER. *)
  val encodeBer : value -> Word8Vector.vector

  (* `encodeCer v` encodes `v` in strict canonical CER (indefinite + 1000-byte chunks). *)
  val encodeCer : value -> Word8Vector.vector

  (* `encodeWith cfg v` encodes `v` under `cfg` (`Der`, `Ber`, or `Cer`). *)
  val encodeWith : Asn1Config.config -> value -> Word8Vector.vector

  (* `writeFile (path, bytes)` writes `bytes` atomically via sibling temp + `fsync` + `rename`. *)
  val writeFile : string * Word8Vector.vector -> unit

  (* ---- RFC 7468 PEM Codecs ---- *)

  (* `parsePem text` parses a single strict RFC 7468 PEM block. *)
  val parsePem : string -> pem_block

  (* `parsePemWith cfg text` parses a single PEM block under `cfg`. *)
  val parsePemWith : Asn1Config.config -> string -> pem_block

  (* `parsePemAll cfg text` parses all PEM blocks in a multi-block PEM bundle. *)
  val parsePemAll : Asn1Config.config -> string -> pem_block list

  (* `parsePemFile cfg path` reads and parses all PEM blocks from `path`. *)
  val parsePemFile : Asn1Config.config -> string -> pem_block list

  (* `encodePem block` emits canonical RFC 7468 PEM (64-char lines, LF). *)
  val encodePem : pem_block -> string

  (* `encodePemWith emit block` emits PEM using `emit` (`pemLineWidth`, `lineEnding`). *)
  val encodePemWith : Asn1Config.emit_config -> pem_block -> string

  (* `encodePemAll emit blocks` emits a multi-block PEM bundle. *)
  val encodePemAll : Asn1Config.emit_config -> pem_block list -> string

  (* `writePemFile (path, emit, blocks)` writes a PEM bundle atomically to `path`. *)
  val writePemFile : string * Asn1Config.emit_config * pem_block list -> unit

  (* ---- ITU-T X.680 Value Notation & `lib/pretty` Rendering ---- *)

  (* `parseValueNotation text` parses ITU-T X.680 ASN.1 Value Notation into `value`. *)
  val parseValueNotation : string -> value

  (* `toDoc emit v` builds a syntax-annotated `role Pretty.doc` in ASN.1 Value Notation. *)
  val toDoc : Asn1Config.emit_config -> value -> role Pretty.doc

  (* `tlvToDoc emit t` builds a syntax-annotated diagnostic `role Pretty.doc` of raw `tlv`. *)
  val tlvToDoc : Asn1Config.emit_config -> tlv -> role Pretty.doc

  (* `pretty v` renders `v` in ASN.1 Value Notation at width 80. *)
  val pretty : value -> string

  (* `prettyWith emit v` renders `v` in ASN.1 Value Notation using `emit`. *)
  val prettyWith : Asn1Config.emit_config -> value -> string

  (* ---- REAL IEEE-754 Bridge, Equality, Ordering & Typed Accessors ---- *)

  (* `realFromIeee x` converts an IEEE-754 `real` into canonical base-2 `real_val`. *)
  val realFromIeee : real -> real_val

  (* `realToIeee r` converts `r` to nearest IEEE-754 `real`. *)
  val realToIeee : real_val -> real

  (* `bitLength bs` returns the exact number of significant bits in `bs`. *)
  val bitLength : bit_string -> int

  (* `getBit (bs, i)` returns the `i`-th MSB-first bit of `bs` (0-based). *)
  val getBit : bit_string * int -> bool

  (* `equalTlv (a, b)` and `compareTlv (a, b)`: total equality & order on raw TLVs. *)
  val equalTlv : tlv * tlv -> bool
  val compareTlv : tlv * tlv -> order

  (* `equal (a, b)` and `compare (a, b)`: deterministic total equality & order on `value`. *)
  val equal : value * value -> bool
  val compare : value * value -> order

  (* Typed projections returning `NONE` on tag/constructor mismatch. *)
  val toBool : value -> bool option
  val toInt : value -> int option
  val toIntInf : value -> IntInf.int option
  val toBitString : value -> bit_string option
  val toOctetString : value -> Word8Vector.vector option
  val toOid : value -> Asn1Oid.oid option
  val toStringVal : value -> string option
  val toSequence : value -> value list option
  val toSet : value -> value list option
end
```

### 8. `ASN1_BUILD` (`lib/asn1/asn1_build_sig.sml`)

```sml
(* Eagerly validating SML '97 combinators for constructing valid ASN.1 values,
   canonical DER collections, named bit strings, validated restricted character
   strings, tagged wrappers, and RFC 7468 PEM blocks.

   Area: Data formats *)
signature ASN1_BUILD =
sig
  (* Primitive scalar builders. *)
  val bool : bool -> Asn1.value
  val int : int -> Asn1.value
  val intInf : IntInf.int -> Asn1.value
  val enumerated : int -> Asn1.value
  val null : Asn1.value
  val octetString : Word8Vector.vector -> Asn1.value
  val octetStringFromAscii : string -> Asn1.value
  val real : real -> Asn1.value
  val oid : int list -> Asn1.value
  val oidFromString : string -> Asn1.value
  val relOid : int list -> Asn1.value

  (* `bitString (bytes, unusedBits)` validates `0 <= unusedBits <= 7`, non-empty
     when `unusedBits > 0`, and zeroed trailing unused bits. *)
  val bitString : Word8Vector.vector * int -> Asn1.value

  (* `bitStringFromBools bits` packs MSB-first boolean flags into a canonical `BitString`. *)
  val bitStringFromBools : bool list -> Asn1.value

  (* `namedBits bits` encodes a DER `NamedBitList`, stripping trailing false bits. *)
  val namedBits : bool list -> Asn1.value

  (* Validated restricted character-string builders (raise `Asn1Error` (`Content`)
     on illegal characters or invalid UTF-8). *)
  val utf8String : string -> Asn1.value
  val printableString : string -> Asn1.value
  val numericString : string -> Asn1.value
  val ia5String : string -> Asn1.value
  val visibleString : string -> Asn1.value
  val bmpString : string -> Asn1.value
  val universalString : string -> Asn1.value

  (* Calendar-backed temporal builders. *)
  val utcTime : DateTime.instant -> Asn1.value
  val generalizedTime : DateTime.instant -> Asn1.value
  val date : CivilDate.t -> Asn1.value
  val timeOfDay : TimeOfDay.t -> Asn1.value
  val dateTime : DateTime.plain -> Asn1.value
  val duration : DateTime.duration -> Asn1.value

  (* Container and tagging builders. *)
  val sequence : Asn1.value list -> Asn1.value
  val set : Asn1.value list -> Asn1.value
  val setOfDer : Asn1.value list -> Asn1.value (* Sorts elements by DER encoding. *)
  val explicit : Asn1Tag.tag_class * int * Asn1.value -> Asn1.value
  val implicit : Asn1Tag.tag_class * int * Asn1.value -> Asn1.value
  val contextExplicit : int * Asn1.value -> Asn1.value
  val contextImplicit : int * Asn1.value -> Asn1.value
  val opt : Asn1.value option -> Asn1.value list

  (* `pem {label, der}` validates RFC 7468 label characters and wraps `der`. *)
  val pem : {label : string, der : Word8Vector.vector} -> Asn1.pem_block
end
```

### 9. `ASN1_SCHEMA` (`lib/asn1/asn1_schema_sig.sml`)

```sml
(* Full ITU-T X.680 / X.681 / X.682 / X.683 ASN.1 module parser, multi-module
   linker, tag-environment resolver, subtype constraint evaluator, validator,
   and `lib/pretty` `.asn` module printer.

   Area: Data formats *)
signature ASN1_SCHEMA =
sig
  (* Module-level default tagging mode (`EXPLICIT TAGS` is the X.680 default). *)
  datatype default_tags =
      ExplicitTags
    | ImplicitTags
    | AutomaticTags

  (* Integer/value endpoint in a subtype range constraint. *)
  datatype endpoint =
      EpMin
    | EpMax
    | EpValue of Asn1.value

  (* Subtype constraint AST (ITU-T X.680 section 49-51 & X.682). *)
  datatype constraint =
      CSingleValue of Asn1.value
    | CValueRange of {low : endpoint, lowOpen : bool, high : endpoint, highOpen : bool}
    | CSize of constraint
    | CFrom of constraint
    | CContainedSubtype of string
    | CPattern of string
    | CInnerType of (string * component_presence * constraint option) list
    | CTable of {objectSet : string, relation : string list}
    | CUnion of constraint list
    | CIntersection of constraint list
    | CExcept of constraint * constraint
    | CExtensible of {root : constraint, extension : constraint option}

  and component_presence = Present | Absent | OptionalPresence

  (* Named integer, enumerated, or bit-string item. *)
  type named_num = {name : string, value : IntInf.int}

  (* Component specification parameterized by its type AST (SML '97 forbids
     `withtype` inside signatures; see `type component` below). *)
  type 't component_data = {
    name : string,
    typ : 't,
    optional : bool,
    defaultVal : Asn1.value option,
    extensionGroup : int option (* `NONE` = root; `SOME k` = k-th extension addition / `[[ ... ]]` group. *)
  }

  (* Choice alternative parameterized by its type AST (see `type choice_alt` below). *)
  type 't choice_alt_data = {
    name : string,
    typ : 't,
    extensionGroup : int option
  }

  (* Full ITU-T X.680-X.683 type expression AST. *)
  datatype asn_type =
      TBoolean
    | TInteger of {named : named_num list}
    | TEnumerated of {root : named_num list, extensible : bool, extensions : named_num list}
    | TBitString of {named : named_num list}
    | TOctetString
    | TNull
    | TOid
    | TRelOid
    | TReal
    | TString of Asn1Tag.tag (* Universal tag selecting the exact restricted string type. *)
    | TUtcTime
    | TGeneralizedTime
    | TTime
    | TDate
    | TTimeOfDay
    | TDateTime
    | TDuration
    | TAny of {definedBy : string option}
    | TOpenType of {className : string, fieldName : string}
    | TSequence of {components : asn_type component_data list, extensible : bool}
    | TSet of {components : asn_type component_data list, extensible : bool}
    | TSequenceOf of {elemName : string option, elemType : asn_type}
    | TSetOf of {elemName : string option, elemType : asn_type}
    | TChoice of {alternatives : asn_type choice_alt_data list, extensible : bool}
    | TTagged of {tagClass : Asn1Tag.tag_class, number : IntInf.int, mode : Asn1Tag.tag_mode option, inner : asn_type}
    | TConstrained of {base : asn_type, constraints : constraint list}
    | TRef of {moduleName : string option, typeName : string, actualParams : asn_type list}
    | TSelection of {fieldName : string, choiceType : asn_type}

  (* A `SEQUENCE` or `SET` component specification. *)
  type component = asn_type component_data

  (* A `CHOICE` alternative specification. *)
  type choice_alt = asn_type choice_alt_data

  (* Information Object Class field specification (ITU-T X.681). *)
  datatype class_field =
      TypeField of {name : string, optional : bool, defaultType : asn_type option}
    | FixedTypeValueField of {name : string, typ : asn_type, unique : bool, optional : bool}
    | VariableTypeValueField of {name : string, typeField : string, optional : bool}
    | ObjectSetField of {name : string, className : string, optional : bool}

  (* Top-level module assignment. *)
  datatype assignment =
      TypeAssign of {name : string, params : string list, typ : asn_type, span : Asn1Pos.span}
    | ValueAssign of {name : string, typ : asn_type, value : Asn1.value, span : Asn1Pos.span}
    | ClassAssign of {name : string, fields : class_field list, span : Asn1Pos.span}
    | ObjectAssign of {name : string, className : string, bindings : (string * object_entry) list, span : Asn1Pos.span}
    | ObjectSetAssign of {name : string, className : string, objects : string list, extensible : bool, span : Asn1Pos.span}

  and object_entry =
      ObjType of asn_type
    | ObjValue of Asn1.value

  (* Import clause `SYMBOLS FROM ModuleName [oid]`. *)
  type import_group = {
    symbols : string list,
    fromModule : string,
    fromOid : Asn1Oid.oid option
  }

  (* Parsed ASN.1 module AST. *)
  type module_ast = {
    name : string,
    oid : Asn1Oid.oid option,
    defaultTags : default_tags,
    extensibilityImplied : bool,
    exports : string list option, (* `NONE` = `EXPORTS ALL` or omitted. *)
    imports : import_group list,
    assignments : assignment list,
    span : Asn1Pos.span
  }

  (* Compiled, linked, tag-resolved, constraint-normalized schema environment. *)
  type schema

  (* Effective PER/OER numeric or size constraint bounds computed by the compiler. *)
  type effective_bounds = {
    lower : IntInf.int option,
    upper : IntInf.int option,
    extensible : bool
  }

  (* `parseModules cfg text` parses one or more `.asn` modules from `text`.

     Raises: `Asn1Pos.Asn1Error` (`Lexical`, `Schema`, or `Limit`). *)
  val parseModules : Asn1Config.config -> string -> module_ast list

  (* `parseFile cfg path` reads and parses a `.asn`/`.asn1` source file. *)
  val parseFile : Asn1Config.config -> string -> module_ast list

  (* `compile cfg modules` links `IMPORTS`/`EXPORTS`, expands `COMPONENTS OF`
     and X.683 parameterized instantiations, applies `EXPLICIT`/`IMPLICIT`/
     `AUTOMATIC TAGS` (enforcing X.680 section 31.2.7 on `CHOICE`/open types),
     resolves X.681 object sets, and detects cyclic type aliases.

     Raises: `Asn1Pos.Asn1Error` (`Schema`) on unresolved symbols or cycles. *)
  val compile : Asn1Config.config -> module_ast list -> schema

  (* `compileString cfg text` parses and compiles one or more modules in one step. *)
  val compileString : Asn1Config.config -> string -> schema

  (* `compileFiles cfg paths` parses and links multiple `.asn` files together. *)
  val compileFiles : Asn1Config.config -> string list -> schema

  (* `moduleNames s` returns all compiled module names in `s`. *)
  val moduleNames : schema -> string list

  (* `typeNames (s, modName)` returns all type assignment names in `modName`. *)
  val typeNames : schema * string -> string list

  (* `lookupType (s, name)` resolves `"TypeName"` or `"ModuleName.TypeName"`. *)
  val lookupType : schema * string -> asn_type option

  (* `lookupValue (s, name)` resolves a compiled value assignment. *)
  val lookupValue : schema * string -> Asn1.value option

  (* `resolveOpenType (s, objectSetName, keyVal)` resolves an X.681 open type in
     `objectSetName` matching `UNIQUE` key `keyVal`, or `NONE`. *)
  val resolveOpenType : schema * string * Asn1.value -> asn_type option

  (* `effectiveBounds (s, typ)` computes effective PER/OER integer or `SIZE` bounds. *)
  val effectiveBounds : schema * asn_type -> effective_bounds

  (* `validate {schema, typeName, value}` checks that `value` conforms to
     `typeName` and all its subtype constraints, returning diagnostic errors
     (empty list = valid). *)
  val validate : {schema : schema, typeName : string, value : Asn1.value} -> Asn1Pos.error list

  (* `moduleToDoc emit m` renders `m` as a syntax-annotated `Asn1.role Pretty.doc`. *)
  val moduleToDoc : Asn1Config.emit_config -> module_ast -> Asn1.role Pretty.doc

  (* `formatModule emit m` renders `m` back to formatted `.asn` source text. *)
  val formatModule : Asn1Config.emit_config -> module_ast -> string
end
```

### 10. `ASN1_CODEC` (`lib/asn1/asn1_codec_sig.sml`)

```sml
(* Schema-driven multi-transfer-syntax encoder, decoder, and transcoder
   implementing ITU-T X.690 (DER/BER/CER), X.696 (OER/COER), X.691
   (UPER/CUPER/APER/CAPER), X.693 (XER/CXER over `lib/xml`), and X.697
   (JER over `lib/json`) over a compiled `Asn1Schema.schema`.

   Area: Data formats *)
signature ASN1_CODEC =
sig
  (* Schema-resolved typed ASN.1 value carrying field names, chosen `CHOICE`
     alternative names, enum/bit names, and preserved unknown extensions. *)
  datatype typed_value =
      VBool of bool
    | VInt of IntInf.int
    | VEnum of {name : string option, value : IntInf.int}
    | VBitString of Asn1.bit_string
    | VOctetString of Word8Vector.vector
    | VNull
    | VOid of Asn1Oid.oid
    | VRelOid of Asn1Oid.rel_oid
    | VReal of Asn1.real_val
    | VString of string
    | VRawString of Word8Vector.vector
    | VUtcTime of Asn1Time.utc_time
    | VGeneralizedTime of Asn1Time.generalized_time
    | VDate of CivilDate.t
    | VTimeOfDay of TimeOfDay.t
    | VDateTime of DateTime.plain
    | VDuration of DateTime.duration
    | VSequence of {fields : (string * typed_value) list, unknownExtensions : Word8Vector.vector list}
    | VSet of {fields : (string * typed_value) list, unknownExtensions : Word8Vector.vector list}
    | VSequenceOf of typed_value list
    | VSetOf of typed_value list
    | VChoice of {alternative : string, value : typed_value}
    | VOpen of {resolved : typed_value option, raw : Word8Vector.vector}

  (* Target selector pairing a compiled schema with a root type name
     (`"TypeName"` or `"ModuleName.TypeName"`). *)
  type target = {
    schema : Asn1Schema.schema,
    typeName : string
  }

  (* ---- Generic Rule-Parameterized Decode / Encode ---- *)

  (* `decode cfg target bytes` decodes `bytes` using `#rule cfg` (DER, BER, CER,
     OER, COER, UPER, CUPER, APER, CAPER, XER, CXER, or JER) into `typed_value`. *)
  val decode : Asn1Config.config -> target -> Word8Vector.vector -> typed_value

  (* `encode cfg target v` encodes `v` under `#rule cfg`, validating constraints. *)
  val encode : Asn1Config.config -> target -> typed_value -> Word8Vector.vector

  (* ---- Explicit Transfer-Syntax Shortcuts ---- *)

  val decodeDer : target -> Word8Vector.vector -> typed_value
  val encodeDer : target -> typed_value -> Word8Vector.vector
  val decodeBer : target -> Word8Vector.vector -> typed_value
  val encodeBer : target -> typed_value -> Word8Vector.vector
  val decodeCer : target -> Word8Vector.vector -> typed_value
  val encodeCer : target -> typed_value -> Word8Vector.vector

  val decodeOer : target -> Word8Vector.vector -> typed_value
  val encodeOer : target -> typed_value -> Word8Vector.vector
  val decodeCoer : target -> Word8Vector.vector -> typed_value
  val encodeCoer : target -> typed_value -> Word8Vector.vector

  val decodeUper : target -> Word8Vector.vector -> typed_value
  val encodeUper : target -> typed_value -> Word8Vector.vector
  val decodeCuper : target -> Word8Vector.vector -> typed_value
  val encodeCuper : target -> typed_value -> Word8Vector.vector
  val decodeAper : target -> Word8Vector.vector -> typed_value
  val encodeAper : target -> typed_value -> Word8Vector.vector
  val decodeCaper : target -> Word8Vector.vector -> typed_value
  val encodeCaper : target -> typed_value -> Word8Vector.vector

  (* ---- ITU-T X.693 XER / CXER (`lib/xml` Bridge) ---- *)

  (* `toXml target v` encodes `v` into an ITU-T X.693 XER `Xml.document`. *)
  val toXml : target -> typed_value -> Xml.document

  (* `toCanonicalXml target v` encodes `v` into an ITU-T X.693 CXER `Xml.document`. *)
  val toCanonicalXml : target -> typed_value -> Xml.document

  (* `fromXml target doc` decodes an XER/CXER `Xml.document` into `typed_value`. *)
  val fromXml : target -> Xml.document -> typed_value

  (* ---- ITU-T X.697 JER (`lib/json` Bridge) ---- *)

  (* `toJson target v` encodes `v` into an ITU-T X.697 JER `Json.value`. *)
  val toJson : target -> typed_value -> Json.value

  (* `fromJson target j` decodes a JER `Json.value` into `typed_value`. *)
  val fromJson : target -> Json.value -> typed_value

  (* ---- Cross-Syntax Transcoding, Value Notation & Equality ---- *)

  (* `transcode {target, from, to, bytes}` decodes `bytes` under `from` and
     re-encodes under `to` (e.g., `Der` <-> `Uper` <-> `Coer` <-> `Cxer` <-> `Jer`). *)
  val transcode : {
    target : target,
    from : Asn1Config.config,
    to : Asn1Config.config,
    bytes : Word8Vector.vector
  } -> Word8Vector.vector

  (* `toValueNotation emit target v` renders `v` as labeled ITU-T X.680 Value Notation. *)
  val toValueNotation : Asn1Config.emit_config -> target -> typed_value -> string

  (* `parseValueNotation target text` parses labeled X.680 Value Notation using `target`. *)
  val parseValueNotation : target -> string -> typed_value

  (* `equal (a, b)` tests deterministic structural equality of `typed_value`. *)
  val equal : typed_value * typed_value -> bool
end
```

### 11. `ASN1_PATH` (`lib/asn1/asn1_path_sig.sml`)

```sml
(* Structural path expressions for addressing and updating both untyped TLV
   trees (`[0]/[3]/@ctx(1)`) and schema-resolved ASN.1 trees
   (`/tbsCertificate/validity/notAfter`).

   Area: Data formats *)
signature ASN1_PATH =
sig
  (* A single navigation step in an ASN.1 path. *)
  datatype segment =
      Index of int          (* 0-based (or negative from-end) child TLV/sequence index. *)
    | Field of string       (* Schema-resolved component or CHOICE alternative name. *)
    | ByTag of Asn1Tag.tag  (* First child matching `(tagClass, number)`. *)
    | PemIndex of int       (* 0-based PEM block index inside a multi-block PEM bundle. *)
    | Wildcard              (* `*`: all children at this level. *)
    | Recursive             (* `..`: recursive descent over descendant nodes. *)

  (* A compiled ASN.1 structural path. *)
  type path

  (* Empty root path. *)
  val root : path

  (* `fromSegments segs` builds a `path` from explicit segments. *)
  val fromSegments : segment list -> path

  (* `segments p` returns the segment list of `p`. *)
  val segments : path -> segment list

  (* `index (p, i)` appends `Index i` to `p`. *)
  val index : path * int -> path

  (* `field (p, name)` appends `Field name` to `p`. *)
  val field : path * string -> path

  (* `byTag (p, tag)` appends `ByTag tag` to `p`. *)
  val byTag : path * Asn1Tag.tag -> path

  (* `isConcrete p` is `true` iff `p` contains no `Wildcard` or `Recursive` steps. *)
  val isConcrete : path -> bool

  (* `parse s` parses path syntax (`""`, `"[0]/[1]"`, `"/tbsCertificate/serialNumber"`,
     `"@ctx(3)/[0]"`, `"#pem[1]/[0]/[2]"`).

     Raises: `Asn1Pos.Asn1Error` (`Path`) on invalid syntax.

     Example: `Asn1Path.toString (Asn1Path.parse "[0]/[2]") = "[0]/[2]"` *)
  val parse : string -> path

  (* `toString p` renders `p` in canonical path syntax. *)
  val toString : path -> string

  (* `getTlv (p, t)` resolves concrete path `p` against raw TLV tree `t`. *)
  val getTlv : path * Asn1.tlv -> Asn1.tlv option

  (* `getAllTlv (p, t)` evaluates general path `p` against `t` in document order. *)
  val getAllTlv : path * Asn1.tlv -> Asn1.tlv list

  (* `existsTlv (p, t)` is `true` iff `getTlv (p, t)` finds a node. *)
  val existsTlv : path * Asn1.tlv -> bool

  (* `equal (a, b)` tests structural path equality. *)
  val equal : path * path -> bool
end
```

### 12. `ASN1_DOC` (`lib/asn1/asn1_doc_sig.sml`)

```sml
(* Lossless byte-span-preserving Concrete Syntax Tree for surgical minimal-diff
   updating of binary DER/BER/CER files and multi-block RFC 7468 PEM bundles.

   Untouched TLV nodes and PEM framing segments retain their exact original
   bytes (`toBytes (parseBytes b) = b` and `toPem (parsePem s) = s`). Updating
   a descendant recomputes ONLY ancestor length octets along the modified spine
   and leaves all untouched sibling subtrees (such as raw signed `tbsCertificate`
   bytes or untouched PEM certificates and comments) byte-for-byte identical.

   Area: Data formats *)
signature ASN1_DOC =
sig
  (* Immutable lossless binary TLV or PEM bundle Concrete Syntax Tree. *)
  type doc

  (* Summary of byte preservation across surgical edits. *)
  type diff_stats = {
    originalBytes : int,
    emittedBytes : int,
    untouchedBytes : int,
    modifiedNodes : int,
    ancestorLengthsRecomputed : int
  }

  (* ---- Parsing ---- *)

  (* `parseDer bytes` parses strict DER into a lossless CST. *)
  val parseDer : Word8Vector.vector -> doc

  (* `parseBer bytes` parses general BER (preserving definite/indefinite lengths). *)
  val parseBer : Word8Vector.vector -> doc

  (* `parseBytesWith cfg bytes` parses binary DER/BER/CER under `cfg`. *)
  val parseBytesWith : Asn1Config.config -> Word8Vector.vector -> doc

  (* `parsePem text` parses a single or multi-block PEM bundle losslessly
     (preserving all pre-/inter-/post-block comments, headers, line widths, and CRLF/LF). *)
  val parsePem : string -> doc

  (* `parsePemWith cfg text` parses a PEM bundle under `cfg`. *)
  val parsePemWith : Asn1Config.config -> string -> doc

  (* `parseFile cfg path` parses a binary DER/BER/CER file into a lossless `doc`. *)
  val parseFile : Asn1Config.config -> string -> doc

  (* `parsePemFile cfg path` parses a PEM file into a lossless `doc`. *)
  val parsePemFile : Asn1Config.config -> string -> doc

  (* `fromTlv t` wraps a constructed `Asn1.tlv` as a fresh binary `doc`. *)
  val fromTlv : Asn1.tlv -> doc

  (* `fromPemBlocks blocks` wraps PEM blocks as a fresh PEM bundle `doc`. *)
  val fromPemBlocks : Asn1.pem_block list -> doc

  (* ---- Inspection & Lossless Emission ---- *)

  (* `isPem d` is `true` iff `d` is a PEM bundle document. *)
  val isPem : doc -> bool

  (* `toBytes d` emits the binary DER/BER/CER bytes (verbatim when unedited).

     Raises: `Asn1Pos.Asn1Error` (`Serialization`) if `d` is a multi-block PEM bundle. *)
  val toBytes : doc -> Word8Vector.vector

  (* `toPem d` emits the lossless PEM bundle text (verbatim when unedited).

     Raises: `Asn1Pos.Asn1Error` (`Serialization`) if `d` is not a PEM document. *)
  val toPem : doc -> string

  (* `toTlv d` projects the root `Asn1.tlv` of a binary or single-block PEM `doc`. *)
  val toTlv : doc -> Asn1.tlv

  (* `rawSlice (d, p)` returns the exact current raw encoded bytes of the TLV at `p`
     (useful for verifying signatures over untouched `tbsCertificate` bytes). *)
  val rawSlice : doc * Asn1Path.path -> Word8Vector.vector option

  (* `get (d, p)` retrieves the `Asn1.tlv` at concrete path `p`, or `NONE`. *)
  val get : doc * Asn1Path.path -> Asn1.tlv option

  (* `diffStats d` computes byte-preservation metrics relative to the parsed source. *)
  val diffStats : doc -> diff_stats

  (* ---- Surgical Minimal-Diff TLV & PEM Updates ---- *)

  (* `setTlv (d, p, t)` replaces the TLV at concrete path `p` with `t`, recomputing
     only ancestor length octets along `p` and leaving all other bytes untouched. *)
  val setTlv : doc * Asn1Path.path * Asn1.tlv -> doc

  (* `setValue (d, p, v)` replaces the TLV at `p` with DER-encoded `v`. *)
  val setValue : doc * Asn1Path.path * Asn1.value -> doc

  (* `modifyTlv (d, p, f)` transforms the TLV at `p` with `f`. *)
  val modifyTlv : doc * Asn1Path.path * (Asn1.tlv -> Asn1.tlv) -> doc

  (* `delete (d, p)` deletes the child TLV at `p` from its parent container. *)
  val delete : doc * Asn1Path.path -> doc

  (* `insertAt (d, parentPath, index, t)` inserts `t` into the constructed container
     at `parentPath` at 0-based `index`. *)
  val insertAt : doc * Asn1Path.path * int * Asn1.tlv -> doc

  (* `appendChild (d, parentPath, t)` appends `t` to the container at `parentPath`. *)
  val appendChild : doc * Asn1Path.path * Asn1.tlv -> doc

  (* `reencodeDerAt (d, p)` canonicalizes the subtree at `p` to strict DER while
     leaving all sibling bytes outside `p` untouched. *)
  val reencodeDerAt : doc * Asn1Path.path -> doc

  (* ---- Multi-Block PEM Bundle Updates ---- *)

  (* `pemBlockCount d` returns the number of PEM blocks in `d`. *)
  val pemBlockCount : doc -> int

  (* `getPemBlock (d, idx)` returns PEM block `idx` (0-based), or `NONE`. *)
  val getPemBlock : doc * int -> Asn1.pem_block option

  (* `setPemBlock (d, idx, blk)` replaces PEM block `idx` preserving surrounding text. *)
  val setPemBlock : doc * int * Asn1.pem_block -> doc

  (* `appendPemBlock (d, blk)` appends `blk` to the end of PEM bundle `d`. *)
  val appendPemBlock : doc * Asn1.pem_block -> doc

  (* `deletePemBlock (d, idx)` removes PEM block `idx` preserving surrounding blocks. *)
  val deletePemBlock : doc * int -> doc

  (* ---- Atomic File Persistence ---- *)

  (* `writeFile (path, d)` writes `d` (binary or PEM) atomically via temp + `fsync` + `rename`. *)
  val writeFile : string * doc -> unit

  (* `updateFile (cfg, path, f)` parses binary `path`, applies `f`, and atomically commits. *)
  val updateFile : Asn1Config.config * string * (doc -> doc) -> diff_stats

  (* `updatePemFile (cfg, path, f)` parses PEM `path`, applies `f`, and atomically commits. *)
  val updatePemFile : Asn1Config.config * string * (doc -> doc) -> diff_stats
end
```

### 13. `ASN1_CURSOR` (`lib/asn1/asn1_cursor_sig.sml`)

```sml
(* Pure functional Huet zipper over `Asn1Doc.doc` providing O(1) parent, child,
   and sibling navigation together with local lossless binary/PEM CST edits.

   Area: Data formats *)
signature ASN1_CURSOR =
sig
  (* Immutable zipper focused on a single TLV node (or PEM block) inside `Asn1Doc.doc`. *)
  type cursor

  (* `fromDoc d` focuses on the root TLV (or first PEM block's root TLV) of `d`. *)
  val fromDoc : Asn1Doc.doc -> cursor

  (* `fromPemBlock (d, idx)` focuses on the root TLV of PEM block `idx`. *)
  val fromPemBlock : Asn1Doc.doc * int -> cursor option

  (* `toDoc c` zips `c` back to the root and returns the updated `Asn1Doc.doc`. *)
  val toDoc : cursor -> Asn1Doc.doc

  (* `node c` returns the `Asn1.tlv` currently under focus. *)
  val node : cursor -> Asn1.tlv

  (* `tag c` returns the `Asn1Tag.tag` of the focused TLV. *)
  val tag : cursor -> Asn1Tag.tag

  (* `rawBytes c` returns the exact raw encoded bytes of the focused TLV. *)
  val rawBytes : cursor -> Word8Vector.vector

  (* `path c` returns the `Asn1Path.path` from root to the current focus. *)
  val path : cursor -> Asn1Path.path

  (* `depth c` returns the nesting depth of `c` (root = 0). *)
  val depth : cursor -> int

  (* Navigation (all O(1) except `findTag` / `goto`). *)
  val up : cursor -> cursor option
  val top : cursor -> cursor
  val firstChild : cursor -> cursor option
  val lastChild : cursor -> cursor option
  val nthChild : cursor * int -> cursor option
  val findTag : cursor * Asn1Tag.tag -> cursor option
  val nextSibling : cursor -> cursor option
  val prevSibling : cursor -> cursor option
  val goto : Asn1Doc.doc * Asn1Path.path -> cursor option

  (* Local lossless CST edits preserving untouched siblings verbatim. *)
  val replaceTlv : cursor * Asn1.tlv -> cursor
  val replaceValue : cursor * Asn1.value -> cursor
  val modifyTlv : cursor * (Asn1.tlv -> Asn1.tlv) -> cursor
  val insertBefore : cursor * Asn1.tlv -> cursor
  val insertAfter : cursor * Asn1.tlv -> cursor
  val appendChild : cursor * Asn1.tlv -> cursor
  val delete : cursor -> cursor option
  val reencodeDer : cursor -> cursor
end
```

### 14. `ASN1_SCHEMA_DOC` (`lib/asn1/asn1_schema_doc_sig.sml`)

```sml
(* Lossless byte-span-preserving Concrete Syntax Tree for surgical minimal-diff
   updating of `.asn` / `.asn1` ASN.1 module definition files.

   Preserves every byte of `-- ... --` single-line comments, nested `/* ... */`
   block comments, blank lines, alignment, and untouched assignments so
   `toString (parse s) = s` verbatim with zero edits.

   Area: Data formats *)
signature ASN1_SCHEMA_DOC =
sig
  (* Immutable lossless `.asn` source file Concrete Syntax Tree. *)
  type doc

  (* Summary of source preservation across surgical schema edits. *)
  type diff_stats = {
    originalBytes : int,
    emittedBytes : int,
    untouchedBytes : int,
    modifiedAssignments : int
  }

  (* `parse s` parses `.asn` source `s` into a lossless CST (`toString (parse s) = s`). *)
  val parse : string -> doc

  (* `parseWith cfg s` parses `.asn` source `s` under `cfg`. *)
  val parseWith : Asn1Config.config -> string -> doc

  (* `parseFile cfg path` parses `.asn` file `path` into a lossless CST. *)
  val parseFile : Asn1Config.config -> string -> doc

  (* `toString d` emits the `.asn` source text (byte-identical when unedited). *)
  val toString : doc -> string

  (* `modules d` projects the parsed `Asn1Schema.module_ast list` of `d`. *)
  val modules : doc -> Asn1Schema.module_ast list

  (* `compile cfg d` compiles `d` into a validated `Asn1Schema.schema`. *)
  val compile : Asn1Config.config -> doc -> Asn1Schema.schema

  (* `diffStats d` computes byte-preservation metrics relative to the parsed source. *)
  val diffStats : doc -> diff_stats

  (* ---- Surgical Minimal-Diff `.asn` Schema Updates ---- *)

  (* `setType (d, modName, typeName, newType)` replaces the RHS of `typeName`
     preserving its leading comments and surrounding assignments verbatim. *)
  val setType : doc * string * string * Asn1Schema.asn_type -> doc

  (* `addType (d, modName, typeName, typ, commentOpt)` appends a new type
     assignment inside `modName` matching surrounding indentation & line endings. *)
  val addType : doc * string * string * Asn1Schema.asn_type * string option -> doc

  (* `removeAssignment (d, modName, name)` removes type or value assignment `name`. *)
  val removeAssignment : doc * string * string -> doc

  (* `setValue (d, modName, valName, typ, v)` updates or adds a value assignment. *)
  val setValue : doc * string * string * Asn1Schema.asn_type * Asn1.value -> doc

  (* `addField (d, modName, typeName, comp)` appends a component to a `SEQUENCE`
     or `SET` type while keeping existing fields and their inline comments untouched. *)
  val addField : doc * string * string * Asn1Schema.component -> doc

  (* `addExtensionField (d, modName, typeName, comp)` appends an extension field
     after `...` (inserting `...` if absent) in an extensible `SEQUENCE`/`SET`. *)
  val addExtensionField : doc * string * string * Asn1Schema.component -> doc

  (* `removeField (d, modName, typeName, fieldName)` removes a `SEQUENCE`/`SET` field. *)
  val removeField : doc * string * string * string -> doc

  (* `addImport (d, modName, fromModule, symbol)` adds `symbol` to `IMPORTS` in `modName`. *)
  val addImport : doc * string * string * string -> doc

  (* `setModuleTagging (d, modName, mode)` updates the module header's default tagging mode. *)
  val setModuleTagging : doc * string * Asn1Schema.default_tags -> doc

  (* ---- Atomic File Persistence ---- *)

  (* `writeFile (path, d)` writes `d` atomically via sibling temp + `fsync` + `rename`. *)
  val writeFile : string * doc -> unit

  (* `updateFile (cfg, path, f)` parses `.asn` `path`, applies `f`, and atomically commits. *)
  val updateFile : Asn1Config.config * string * (doc -> doc) -> diff_stats
end
```

### 15. `ASN1_SCHEMA_CURSOR` (`lib/asn1/asn1_schema_cursor_sig.sml`)

```sml
(* Pure functional Huet zipper over `Asn1SchemaDoc.doc` providing O(1) module,
   assignment, and component navigation with local lossless `.asn` source edits.

   Area: Data formats *)
signature ASN1_SCHEMA_CURSOR =
sig
  (* Immutable zipper focused on a module, assignment, or component inside `Asn1SchemaDoc.doc`. *)
  type cursor

  (* Focused node kind. *)
  datatype focus =
      FocusModule of Asn1Schema.module_ast
    | FocusAssignment of Asn1Schema.assignment
    | FocusComponent of Asn1Schema.component
    | FocusChoiceAlt of Asn1Schema.choice_alt

  (* `fromDoc d` focuses on the first module of `d`. *)
  val fromDoc : Asn1SchemaDoc.doc -> cursor option

  (* `gotoModule (d, modName)` focuses on module `modName`. *)
  val gotoModule : Asn1SchemaDoc.doc * string -> cursor option

  (* `gotoAssignment (d, modName, name)` focuses on assignment `name` in `modName`. *)
  val gotoAssignment : Asn1SchemaDoc.doc * string * string -> cursor option

  (* `toDoc c` zips `c` back to the root and returns the updated `Asn1SchemaDoc.doc`. *)
  val toDoc : cursor -> Asn1SchemaDoc.doc

  (* `focus c` returns the AST view of the node currently under focus. *)
  val focus : cursor -> focus

  (* `rawText c` returns the exact current source slice of the focused node. *)
  val rawText : cursor -> string

  (* Navigation. *)
  val up : cursor -> cursor option
  val firstChild : cursor -> cursor option
  val nextSibling : cursor -> cursor option
  val prevSibling : cursor -> cursor option

  (* Local lossless `.asn` CST edits preserving untouched siblings and comments verbatim. *)
  val replaceType : cursor * Asn1Schema.asn_type -> cursor
  val insertComponentAfter : cursor * Asn1Schema.component -> cursor
  val insertComponentBefore : cursor * Asn1Schema.component -> cursor
  val delete : cursor -> cursor option
end
```

---

## Deep Technical Design Notes

### 1. X.690 Streaming Engine & 1-Byte Push Invariance (`M2`)

`Asn1Stream` uses an explicit finite state machine (`StartTag -> TagHighBytes -> StartLen -> LenLongBytes -> PrimBody | EnterConstructed | CheckEoc`) paired with an explicit `frame list` stack (`{tag, remaining : int option, constructed : bool, isCerString : bool}`). Memory usage is strictly $O(\text{depth})$ regardless of input size:
- For `Primitive` values larger than a configurable streaming chunk threshold (or CER constructed strings with 1000-octet segments), `Asn1Stream` emits `PrimitiveChunk` slices without ever buffering the entire payload in memory, allowing `asn1/@stream-bound` to stream **>= 256 MiB** inside a **16 MiB** fixed VM heap.
- Every definite length is checked against `maxLengthBytes` *and* enclosing parent `remaining` bytes *immediately* upon reading the length header (never waiting for EOF or pre-allocating a `Word8Array` of the claimed length!).
- Feeding input 1 byte at a time via `pushDecoder` / `feed` / `finishPush` produces the **exact** same event list as whole-buffer `fromBytes`.

### 2. X.680-X.683 Schema Compilation & Tag Resolution (`M4`)

`asn1_schema_resolve.sml` runs a deterministic 5-phase pipeline over parsed `module_ast list`:
1. **Symbol & Import Resolution:** Resolves `IMPORTS ... FROM Mod` (handling both explicit `EXPORTS` and default `EXPORTS ALL`) and checks for duplicate or dangling references.
2. **X.683 Parameterization Instantiation:** Monomorphizes parameterized type/value assignments (`SIGNED{ToBeSigned}`, `AttributeTypeAndValue{...}`) with cycle detection and `maxSchemaExpansion` guard.
3. **`COMPONENTS OF` & Extension Normalization:** Flattens `COMPONENTS OF` into enclosing `SEQUENCE`/`SET` root components, normalizes `[[ ... ]]` extension addition groups, and applies `EXTENSIBILITY IMPLIED` where declared.
4. **Tag Environment Resolution (X.680 section 31):**
   - Applies module `AUTOMATIC TAGS` (numbering `[0], [1], ...` ONLY when zero root components carry manual tags),
   - Resolves omitted `EXPLICIT`/`IMPLICIT` on `TTagged` using module default (`ExplicitTags` vs `ImplicitTags`),
   - **Enforces X.680 section 31.2.7:** whenever the underlying resolved type of a tag is `TChoice`, `TOpenType`, or `TAny`, forces `Explicit` even inside `IMPLICIT TAGS` or `AUTOMATIC TAGS` modules!
   - Validates tag uniqueness across `SET` components, `CHOICE` alternatives, and consecutive `OPTIONAL`/`DEFAULT` `SEQUENCE` components.
5. **Constraint & X.681 Object Set Normalization:** Evaluates constant value references inside constraints (`(0..maxLen)`), merges intersections/unions/extensibility into normalized effective bounds for `OER`/`PER`, and indexes X.681 `CLASS` object sets by `UNIQUE` key field (e.g., OID -> open type) for automatic open-type dispatch!

### 3. ITU-T X.693 XER (`lib/xml`) & ITU-T X.697 JER (`lib/json`) Exact Mappings (`M5`)

| ASN.1 Type | XER / CXER (`Xml.document`) | JER (`Json.value`) |
|---|---|---|
| `BOOLEAN` | `<true/>` / `<false/>` | `Json.Bool true` / `Json.Bool false` |
| `INTEGER` | `<T>42</T>` | `Json.Number "42"` |
| `ENUMERATED` | `<T><ident/></T>` | `Json.String "ident"` |
| `NULL` | `<T/>` | `Json.Null` |
| `OCTET STRING` | `<T>DEADBEEF</T>` (uppercase hex) | `Json.String "DEADBEEF"` |
| `BIT STRING` | `<T>10110</T>` (binary) or hex | Fixed size: `Json.String "B0"`; variable: `{"value":"B0","length":5}` |
| `OBJECT IDENTIFIER` | `<T>1.2.840.113549</T>` | `Json.String "1.2.840.113549"` |
| `REAL` | `<T>1.5E0</T>`, `<PLUS-INFINITY/>`, `<NOT-A-NUMBER/>` | `Json.Number` or `"INF"`/`"-INF"`/`"NaN"`/`"-0"` |
| Character Strings & Times | `<T>escaped text</T>` | `Json.String "..."` |
| `SEQUENCE` / `SET` | `<T><f1>...</f1><f2>...</f2></T>` (CXER sorts `SET` by tag) | `Json.Object [("f1", ...), ("f2", ...)]` |
| `SEQUENCE OF` / `SET OF` | `<T><Elem>...</Elem>...</T>` (CXER sorts `SET OF` lex-XML) | `Json.Array [...]` |
| `CHOICE` | `<T><altName>...</altName></T>` | `Json.Object [("altName", ...)]` |

### 4. ITU-T X.696 OER/COER & ITU-T X.691 UPER/APER Engines (`M6`, `M7`)

- **`asn1_bitbuf.sml`:** Pure-SML MSB-first bit reader and growable bounded bit writer over `lib/binary` `ByteBuf`, supporting arbitrary `IntInf.int` bit widths, `alignToOctet ()` (zero-padding on write; rejecting non-zero pad bits on canonical `CUPER`/`CAPER` read!), and bounded bit-length guards.
- **PER Fragmentation (X.691 section 11.9.3.8):** Implemented symmetrically for `OCTET STRING`, `BIT STRING`, character strings, `SEQUENCE OF`, `SET OF`, and open types: lengths `< 128` -> 1-bit `0` + 7 bits; `128..16383` -> `10` + 14 bits; `>= 16384` -> `11` + 6-bit multiplier `m in 1..4` (`16K..64K`) followed by `m * 16384` items, repeating until a final fragment `< 16384` (with `maxFragments` cap against fragmentation bombs!).
- **Known-Multiplier String Alphabet Remapping (X.691 section 30):** Computes the sorted effective character set from `FROM` constraints on `IA5String`/`VisibleString`/`PrintableString`/`NumericString`/`BMPString`/`UniversalString`, assigns compact `ceil(log2(|alphabet|))`-bit indices (rounded up to power-of-2 bits in APER!), and maps code points bijectively.

### 5. Dual Lossless CST Architecture (`M8`, `M9`)

- **Binary/PEM CST (`asn1_cst.sml` -> `Asn1Doc`, `Asn1Cursor`):**
  Every TLV node in the CST stores `{tag, rawSpan : (int * int) option, body : cst_body}` where `cst_body` is `CleanRaw` (verbatim slice into original `Word8Vector.vector`), `DirtyPrim of Word8Vector.vector`, or `DirtySeq of {indefinite : bool, children : cst_node list}`. On emission:
  - A `CleanRaw` node copies its exact original byte slice verbatim (zero re-encoding, preserving exact original BER lengths, tags, and cryptographic byte layout!).
  - When a child is edited, ONLY its ancestors become `DirtySeq`, re-emitting untouched children verbatim and recomputing only their own definite length headers (or keeping `0x80`/`00 00` if originally indefinite BER).
  - For PEM bundles, the CST stores `pem_doc = {source : string, items : pem_item list}` where each item is either `CleanTrivia (start, len)` (comments, headers, blank lines, trailing text) or `PemEntry {label, headers, rawSpan, tlvDoc, lineWidth, lineEnding}`. Editing block `k` leaves every other block and every surrounding comment byte-for-byte identical!
- **`.asn` Schema CST (`asn1_schema_cst.sml` -> `Asn1SchemaDoc`, `Asn1SchemaCursor`):**
  Every module, header, import group, assignment, and `SEQUENCE`/`SET`/`CHOICE` component records exact `(startOff, endOff)` byte slices into `source : string`, plus leading/trailing trivia spans (`-- ... --` and nested `/* ... */` comments, whitespace, blank lines). Untouched spans re-emit verbatim (`toString (parse s) = s`); surgical edits re-render ONLY the modified assignment/component matching surrounding indentation and line endings.
- **Atomic Persistence:** `Asn1.writeFile`, `Asn1.writePemFile`, `Asn1Doc.writeFile`/`updateFile`/`updatePemFile`, and `Asn1SchemaDoc.writeFile`/`updateFile` write to a sibling temporary file, flush, call `Posix.IO.fsync` (matching `lib/toml` and `lib/yaml`), and atomically swap via `OS.FileSys.rename`.

---

## Detailed Milestones & Acceptance Gates (`M1`-`M14`)

### M1: Foundations & Primitive Types (`Asn1Pos`, `Asn1Config`, `Asn1Tag`, `Asn1Oid`, `Asn1Time`)
- **Deliverables:** `lib/asn1/library.build`, `lib/asn1/README.md`, `asn1_pos{_sig,}.sml`, `asn1_config{_sig,}.sml`, `asn1_tag{_sig,}.sml`, `asn1_oid{_sig,}.sml`, `asn1_time{_sig,}.sml`, `asn1_util.sml`.
- **Gate:** All primitive tag, OID (`2.25.<128-bit>`, VLQ non-minimal rejection), and `lib/calendar`-bridged `UTCTime`/`GeneralizedTime`/X.680 temporal unit checks pass and `bin/runedoc --lint` is clean.

### M2: Constant-Memory Streaming Engine (`Asn1Stream`)
- **Deliverables:** `asn1_stream{_sig,}.sml` (pull reader, pure 1-byte push decoder, streaming RFC 7468 PEM framing, symmetric streaming TLV + CER 1000-octet chunking writer).
- **Gate:** 1-byte chunk push invariance verified on nested definite/indefinite BER, strict DER, CER 1000-byte chunked strings, and multi-block PEM streams.

### M3: Core Data Model, X.690 Codecs, PEM, Value Notation & Builders (`Asn1`, `Asn1Build`)
- **Deliverables:** `asn1_real.sml`, `asn1_strings.sml`, `asn1_pem.sml`, `asn1_valnot.sml`, `asn1{_sig,}.sml`, `asn1_build{_sig,}.sml`.
- **Gate:** Full round-trips across all 35 universal types, exact `REAL` (binary bases 2/8/16, decimal NR1/NR2/NR3, special values, IEEE-754 bridge), all 11 restricted strings, RFC 7468 PEM, X.680 Value Notation + `Pretty`, and strict DER non-malleability rejections.

### M4: Full ITU-T X.680-X.683 Schema Frontend & Validator (`Asn1Schema`)
- **Deliverables:** `asn1_schema_lex.sml`, `asn1_schema_parse.sml`, `asn1_schema_resolve.sml`, `asn1_schema{_sig,}.sml`.
- **Gate:** Parses, links, resolves tags (incl. section 31.2.7 `CHOICE`/open-type always-explicit), validates, and pretty-prints real-world `PKIX1Explicit88` (RFC 5280), RFC 5912, CMS, LDAPv3, SNMPv2, and ITU-T Annex A modules.

### M5: Schema-Driven X.690 (`DER`/`BER`/`CER`), X.693 (`XER`/`CXER`) & X.697 (`JER`) (`Asn1Codec` Pt 1)
- **Deliverables:** `asn1_codec_x690.sml`, `asn1_codec_xer.sml`, `asn1_codec_jer.sml`, `asn1_codec{_sig,}.sml`.
- **Gate:** Real DER X.509 certificate & PKCS#8 payloads decode against compiled RFC 5280/5912 schemas, re-encode byte-for-byte identically to original DER, and round-trip cleanly through `lib/xml` (XER/CXER) and `lib/json` (JER).

### M6: Schema-Driven X.696 (`OER`/`COER`) (`Asn1Codec` Pt 2)
- **Deliverables:** `asn1_codec_oer.sml` integrated into `Asn1Codec`.
- **Gate:** Byte-exact match against ITU-T X.696 examples and IEEE 1609.2 / `asn1tools` OER/COER test vectors across fixed-width integers, arbitrary integers, `ENUMERATED`, `SEQUENCE` bitmaps, `CHOICE`, and open-type extension additions.

### M7: Schema-Driven X.691 (`UPER`/`CUPER`/`APER`/`CAPER`) & `transcode` (`Asn1Codec` Pt 3)
- **Deliverables:** `asn1_bitbuf.sml`, `asn1_codec_per.sml`, and complete `Asn1Codec.transcode`.
- **Gate:** Byte-exact match against ITU-T X.691 Annex A `PersonnelRecord` (both Aligned and Unaligned!), 16K/32K/48K/64K fragmentation round-trips, `FROM` permitted-alphabet bit packing, extension groups `[[ ... ]]`, and 10-way cross-syntax `transcode` round-trips.

### M8: Addressing & Lossless Binary/PEM Minimal-Diff Updater (`Asn1Path`, `Asn1Doc`, `Asn1Cursor`)
- **Deliverables:** `asn1_path{_sig,}.sml`, `asn1_cst.sml`, `asn1_doc{_sig,}.sml`, `asn1_cursor{_sig,}.sml`.
- **Gate:** Exact zero-edit identity on real BER/DER/PEM bundles; surgical updates preserve untouched sibling raw bytes (e.g. `tbsCertificate`) and PEM comments verbatim while recomputing only ancestor lengths; atomic `writeFile`/`updateFile` and `Asn1Cursor` equivalence verified.

### M9: Lossless `.asn` Schema Source CST Updater (`Asn1SchemaDoc`, `Asn1SchemaCursor`)
- **Deliverables:** `asn1_schema_cst.sml`, `asn1_schema_doc{_sig,}.sml`, `asn1_schema_cursor{_sig,}.sml`.
- **Gate:** Exact zero-edit identity (`toString (parse s) = s`) across commented RFC 5280/5912 & ITU-T `.asn` modules; adding an extension field or modifying a type yields a minimal diff keeping all `--` and `/* */` comments untouched.

### M10: Core Offline Test Suites & QuickCheck Property Laws (`tests/lib/asn1/`)
- **Deliverables:** `tests/lib/asn1/{x690_suite,schema_suite,packed_suite,update_suite,combinators,props}.sml`.
- **Gate:** Every offline test suite and `lib/test/property` QuickCheck law passes 100% under `bin/rune-test run 'lib/asn1/*'`.

### M11: External Conformance & Multi-Engine Differential Runner (`bin/rune-external asn1conf`)
- **Deliverables:** `tests/runner/asn1conf.sml`, wired into `tests/runner/external-main.sml` and `Makefile` (`EXTERNAL_SRCS`).
- **Gate:** Passes 100% across Wycheproof DER vectors, `x509-limbo`, RustCrypto/`asn1-rs`, `vlm/asn1c` `.asn` corpus, `eerimoq/asn1tools` cross-encoding vectors (BER/DER/CER/OER/UPER/APER/XER/JER), and all 5 pre-installed live host oracles (OpenSSL 3.0.13, Python `pyasn1 0.4.8` & `cryptography 41.0.7`, Go 1.22, Ruby 3.2), plus `--no-oracle` deterministic offline mode.

### M12: Adversarial Security & Bounded-Memory Proofs (`asn1/@bomb-bound`, `asn1/@stream-bound`)
- **Deliverables:** `tests/runner/asn1-bomb-bound.sml`, `tests/runner/asn1-stream-bound.sml`, wired in `tests/runner/tools.sml`.
- **Gate:** Inside `--heap-size 16777216 --heap-limit 16777216` (16 MiB fixed VM heap):
  - `asn1/@bomb-bound` cleanly rejects all bomb classes with `Asn1Error` (`Limit`/`Length`/`Schema`) and zero OOM,
  - `asn1/@stream-bound` streams **>= 256 MiB** of CER/BER/PEM data cleanly in constant memory.

### M13: `-O2 --count` Benchmarks & 3 Standalone `RuneOnly` Examples
- **Deliverables:**
  - `tests/lib/asn1/bench.sml` (DER/BER decoding, schema-driven UPER/OER/XER/JER transcoding, 1,000-entry PEM/DER CST minimal-diff editing, `.asn` schema compilation),
  - `examples/asn1/cert_inspector_and_transcoder.{build,sml}`,
  - `examples/asn1/pem_bundle_updater.{build,sml}`,
  - `examples/asn1/telecom_per_oer_schema_updater.{build,sml}`.
- **Gate:** All 3 examples registered as `RuneOnly` in `tests/runner/exampleprojects.sml`, build and pass under `bin/rune-test run 'examples/inventory'` and `lib/asn1/*`.

### M14: Repository Wiring, Documentation & Final Verification
- **Deliverables:**
  - Wire `asn1` into `Makefile` (`REPL_LIBS`, `docs` `--library-docs` & `--library-page asn1`, `EXTERNAL_SRCS`), `tests/runner/tools.sml` (`deps`, `replLibs`, `lib-asn1-bomb-bound`, `lib-asn1-stream-bound`), `tests/runner/exampleprojects.sml`, `tests/runner/external-main.sml`, and `AGENTS.md` (`RuneOnly` list).
  - Run `make docs && make check-docs`, `bin/rune-test run 'lib/asn1/*' 'examples/inventory'`, and `bin/rune-external asn1conf`, recording final metrics in `## At the close`.
- **Gate:** All documentation, conformance, bomb-bound, stream-bound, example, and unit/property gates pass with zero failures.

---

## At the close

All fifteen milestones (`M0`-`M14`) landed on 2026-12-12 on top of `4120450957`:

- **Fifteen sealed pure-SML '97 `RuneOnly` modules (`M1`-`M9`, 48 files in `lib/asn1/`):**
  `requires binary collections unicode encoding pretty json xml calendar end`
  with zero changes to `lib/compiler`, `rune.plan`, `runedoc.plan`,
  `runeopt.plan`, `runeisa.plan`, `runeffi.plan`, or `tests/runner/libhosts.sml`:
  - `Asn1Pos`, `Asn1Config`, `Asn1Tag`, `Asn1Oid` (exact `IntInf` OIDs incl.
    `2.25.<128-bit UUID>`, minimal base-128 VLQ codec, brace notation, built-in
    registry), `Asn1Time` (`UTCTime`, `GeneralizedTime`, X.680:2008+ temporal
    types bridged directly to `lib/calendar`).
  - `Asn1Stream` ($O(\text{depth})$ pull reader, 1-byte-chunk-invariant pure
    push decoder, streaming RFC 7468 PEM framing, symmetric streaming TLV and
    CER 1000-octet chunking writer), `Asn1` (strict non-malleable DER default,
    BER, CER, all 35 universal types, exact `REAL` + `BinaryFloat`, all 11
    restricted strings via `lib/unicode` & `lib/encoding`, RFC 7468 multi-block
    PEM via `lib/binary` `Base64`, Value Notation + `lib/pretty`), and
    `Asn1Build`.
  - `Asn1Schema` (full ITU-T X.680-X.683 `.asn` lexer/parser/linker/tagger
    enforcing X.680 section 31.2.7 always-explicit `CHOICE`/open-type tagging,
    `COMPONENTS OF` cycle guard, X.681 `CLASS`/object sets/open-type dispatch,
    X.683 parameterization, serial/intersection constraint normalization,
    validator, `lib/pretty` formatter) and `Asn1Codec` (all 12 transfer
    syntaxes: `DER`/`BER`/`CER`, `OER`/`COER`, `UPER`/`CUPER`/`APER`/`CAPER`
    with bit engine & 16K..64K fragmentation, `XER`/`CXER` over `lib/xml`,
    `JER` over `lib/json`, and cross-syntax `transcode`).
  - `Asn1Path`, `Asn1Doc` + `Asn1Cursor` (lossless byte-span-preserving
    DER/BER/CER & multi-block PEM CST preserving untouched sibling raw bytes
    and PEM comments verbatim + atomic POSIX persistence + Huet zipper), and
    `Asn1SchemaDoc` + `Asn1SchemaCursor` (lossless `.asn` source CST retaining
    `-- ... --` and nested `/* */` comments + surgical schema edits + Huet zipper).
- **External Conformance & Five Live Host Oracles (`M11`):**
  `bin/rune-external asn1conf` passed **990 / 990 (100.0%)** (`--no-oracle`:
  **985 / 985 (100.0%)**):
  - Google/C2SP **Wycheproof** ECDSA P-256 & P-384 ASN.1 DER torture suite
    (strict DER acceptance on valid signatures + strict rejection on all
    malformed/BER/wrong-type signatures): **100% PASS**
  - C2SP **`x509-limbo`** real-world PEM/DER X.509 corpus (150 unique valid
    certificates, DER round-trip + lossless PEM CST identity): **150 / 150 PASS**
  - **RustCrypto `formats`** (`spki`, `pkcs1`, `pkcs8`, `pkcs8-enc`,
    `pkcs1_with_preceding_junk`): **5 / 5 PASS**
  - **`vlm/asn1c`** official X.680-X.683 compiler suite (`*-OK.asn1`, parse +
    `Asn1SchemaDoc` zero-edit CST identity): **127 / 127 (100.0%) PASS**
  - **`eerimoq/asn1tools`** official ITU-T X.691 / X.696 / X.693 / X.697 golden
    vectors (`x691_a1` APER/UPER/OER, `x691_a2` APER/UPER, `x691_a3` APER/UPER,
    `foo` APER/UPER/XER/JER): **11 / 11 bit-for-bit EXACT MATCH**
  - **Five live pre-installed host oracles** (**OpenSSL 3.0.13**, **Python 3.12
    `pyasn1 0.4.8`**, **Python 3.12 `cryptography 41.0.7`**, **Go 1.22
    `encoding/asn1`**, and **Ruby 3.2 `OpenSSL::ASN1`**): **5 / 5 PASS**
- **Bounded-Memory Security & Streaming Proofs (`M12`):**
  - `lib/asn1/@bomb-bound`: **12 / 12** adversarial bomb classes cleanly
    rejected inside a hard 16 MiB VM heap (`--heap-size 16777216 --heap-limit 16777216`).
  - `lib/asn1/@stream-bound`: streamed **268,440,480 bytes (> 256 MiB)**,
    213,048 CER records (426,096 containers, 1,065,240 primitives) cleanly
    inside a hard 16 MiB VM heap.
- **Benchmarks, Standalone Examples, Tests & Documentation (`M10`, `M13`, `M14`):**
  - `tests/lib/asn1/bench.sml` (`-O2 --count`): 16,875,323 instructions,
    18,797,456 bytes, 783,574 objects; 99.8% DER CST byte preservation
    (8,249/8,266 bytes) and 99.6% `.asn` CST preservation (271/272 bytes).
  - Three standalone `RuneOnly` examples under `examples/asn1/` registered in
    `tests/runner/exampleprojects.sml`.
  - `bin/rune-test run 'lib/asn1/*' 'lib/examples/asn1/*' 'examples/inventory'`:
    **19 / 19 PASS**.
  - Generated **62** `runedoc` pages in `docs/lib/asn1/`, updated
    `docs/lib/README.md`, and verified `make check-docs` **PASS**.

