# Libraries

The libraries that come with Rune, grouped by what they are for. Each is a
directory of `lib/` with a library.build, documented from the signatures it is
built from. A program asks for one by name, `rune --library NAME`; the Basis
Library is what every program starts with.

## The Basis Library

| Library |  |
| --- | --- |
| [The Standard ML Basis Library](basis/README.md) `basis` | The library every Standard ML program starts with: lists and options, sequences, text, numbers, input and output, and the operating system. |

## Data structures and binary

| Library |  |
| --- | --- |
| [Collections](collections/README.md) `collections` | Portable pure-SML data structures, sorting, searching, and graph algorithms. |
| [Binary](binary/README.md) `binary` | Portable zero-dependency binary integer and IEEE-754 floating-point codecs, growable bounded byte buffers, RFC 4648 Base64, and fast hexadecimal codecs. |

## Testing

| Library |  |
| --- | --- |
| [Random numbers](random/README.md) `random` | Pseudo-random numbers: SplitMix64, a generator that can be split into two independent ones and read as a hash of a counter. |
| [Property testing](test/property/README.md) `test/property` | Property testing in the style of QuickCheck. Generators draw values, observers say what a generated function sees of its argument, printers show a counterexample, and an arbitrary holds those with the equality of a type. A property is what must hold for every value a generator draws, and it is run over many cases, each from its own seed. |
| [Property testing: the Basis Library's arbitraries](test/property-basis/README.md) `test/property/basis` | Arbitraries for the types of the Basis Library. There is one for each structure, and functors make an arbitrary from a structure of `INTEGER`, `WORD`, `REAL`, `CHAR`, `STRING` and the monomorphic sequences. |
| [Unit testing](test/unit/README.md) `test/unit` | Unit tests as values. A test is the unit of a verdict and the checks inside it are soft. Golden files hold what a test must produce. A suite names its tests, so a program can list them, filter them and run them as `main`. |
| [Running tests](test/runner/README.md) `test/runner` | Running tests that are commands. A scheduler decides which jobs to start and a supervisor runs them as children, ending one that ran too long or wrote too much. The history records what earlier runs found, and the command line says which tests to run. What a run cost, per suite and per tag, and which of its tests break the limits on a test's CPU, are read back from the events it wrote. The levels `milestone`, `campaign` and `nightly` select the tests by rule, the first within a budget of CPU. |

## Text and terminals

| Library |  |
| --- | --- |
| [Unicode](unicode/README.md) `unicode` | UTF-8, read and written strictly, the display width of a code point, grapheme clusters as Unicode Standard Annex \#29 defines them, the normalisation forms NFC and NFD of Annex \#15, the identifiers of Annex \#31 with the profile that Rune takes for Standard ML, the security mechanisms of Unicode Technical Standard \#39, the general category, the simple case mappings and the white space of a code point, and full Unicode case folding and special casing. |
| [Character encodings](encoding/README.md) `encoding` | Streaming and whole-buffer byte codecs for UTF-8, UTF-16 (BE and LE), UTF-32 (BE and LE), US-ASCII, ISO-8859-1, ISO-8859-15, Windows-1252, MacRoman, IBM437 (CP437), and Shift\_JIS (CP932), with strict error reporting, byte-order mark detection and IANA charset name lookup. |
| [Named character entities](entities/README.md) `entities` | W3C XML Entity Definitions for Characters (Third Edition, 2023): named character entity lookup across all 2,237 W3C / HTML5 / MathML / ISO entity names, modular `.ent` sets, and offline Public/System identifier catalog matching. Shared by `lib/markdown` and `lib/xml`. |
| [Pretty printing](pretty/README.md) `pretty` | Documents laid out at a width: Wadler's prettier printer, as Lindig wrote it, with annotations a renderer turns into styles and budgets that cut a deep or long value short. |
| [Markdown](markdown/README.md) `markdown` | CommonMark 0.31.2, full GitHub Flavored Markdown 0.29 (tables, strikethrough, task lists, extended autolinks, and disallowed raw-HTML tagfilter), and opt-in YAML/TOML/JSON frontmatter, footnotes, heading IDs, math, GitHub alerts, smart punctuation, and definition lists: bounded-memory streaming, context-safe Markdown emission, HTML/XML/JSON/`Pretty` rendering, validating builders, structural paths, lossless CST minimal-diff updating with native `YamlDoc` and `TomlDoc` frontmatter bridges, and a pure Huet zipper cursor. |
| [Terminal](terminal/README.md) `terminal` | A terminal as a line editor uses it. Colours and attributes, the keys a terminal sends, the device in raw mode, and an emulator for tests. The history of a prompt is kept in a file several sessions share, and the editor draws one line or many. |

## XML and Web

| Library |  |
| --- | --- |
| [Internationalized domain names](idna/README.md) `idna` | RFC 3492 Punycode (`Punycode`), Unicode 18.0.0 UTS \#46 Revision 36 compatibility processing, IETF IDNA2008 (RFC 5890-5894) lookup and registration validation, WHATWG URL Standard section 3.3 host processing (`Idna`), Unicode 18.0.0 IDNA property tables (`IdnaTable`), and UTS \#39 anti-spoofing display policy and confusable detection (`IdnaSecurity`) over `lib/unicode`. |
| [URIs and IRIs](uri/README.md) `uri` | RFC 3986 Uniform Resource Identifiers (URIs) and RFC 3987 Internationalized Resource Identifiers (IRIs): strict syntax parsing, component extraction, RFC 3986 §5.2 relative reference resolution with dot-segment removal, and IRI-to-URI percent-encoding conversion. |
| [Regular expressions](regex/README.md) `regex` | Unicode regular expressions implementing W3C XML Schema (XSD) 1.1 Appendix G, XPath/XQuery Functions and Operators 3.1 section 7.6, and RFC 9485 I-Regexp. |
| [SGML](sgml/README.md) `sgml` | Full ISO 8879:1986 + Amendment 1 (1988) + Technical Corrigendum 1 (1996, Annex J Extended Naming Rules) + Technical Corrigendum 2 (1999, Annex K WebSGML Adaptations) Standard Generalized Markup Language library for Rune. Provides programmable concrete syntax and SGML declarations (`SgmlDecl`), OASIS TR 9401:1997 SGML Open Catalogs and Clause 10.2.2 Formal Public Identifiers (`SgmlCatalog`), full DTD and Link Process Definition compilation with Glushkov plus factorized `&` (AND-connector) automata, inherited inclusions/exclusions, and all 11 optional ISO 8879 features (`OMITTAG`, `SHORTTAG`, `RANK`, `DATATAG`, `SIMPLE`/`IMPLICIT`/`EXPLICIT LINK`, `CONCUR`, `SUBDOC`, `FORMAL`) alongside core `SHORTREF`/`USEMAP` (`SgmlDtd`), constant-memory pull and 1-byte-chunk-invariant push streaming (`SgmlStream`), a grove-ready immutable ADT with OpenSP ESIS, ISO/IEC 13673 RAST, `lib/pretty`, and bidirectional `lib/xml` bridges (`Sgml`), validating combinators (`SgmlBuild`), structural paths (`SgmlPath`), a lossless minimal-diff CST updater (`SgmlDoc`), and a pure Huet zipper cursor (`SgmlCursor`). |
| [XML](xml/README.md) `xml` | Strict XML 1.0 (Fifth Edition) and XML 1.1 (Second Edition) streaming and tree-based parsing, Namespaces in XML 1.0 (Third Edition) and 1.1 (Second Edition), XML Information Set (Second Edition) with `xml:base` and `xml:id`, DTD validation via Brüggemann-Klein 1-unambiguous Glushkov automata, lossless and `Pretty` serialization, Canonical XML, validated SML '97 combinators, and a pure Huet zipper cursor (`XmlCursor`). |
| [XLink](xlink/README.md) `xlink` | W3C XML Linking Language (XLink) Version 1.1 link extraction and validation over `lib/xml` and `lib/uri`. Supports XLink 1.1 implicit simple links, extended links with locators, resources, arcs and titles, `xml:base` inheritance, and parity between tree and streaming extraction. |
| [XInclude](xinclude/README.md) `xinclude` | W3C XML Inclusions (XInclude) Version 1.1 and W3C XPointer Framework over `lib/encoding`, `lib/uri` and `lib/xml`. Supports XML and text inclusion, media-type `parse` values, `fragid` and `xpointer`, `set-xml-id`, local-attribute copying, `<xi:fallback>`, circular inclusion detection, `xml:base` and `xml:lang` fixup, and pluggable XPointer scheme handlers. |
| [XDM](xdm/README.md) `xdm` | XQuery and XPath Data Model (XDM) 3.1, XML Schema (XSD) 1.1 Part 2 built-in atomic types and exact decimal arithmetic, preorder-indexed `TinyTree` node storage, persistent maps and arrays, and XSLT and XQuery Serialization 3.1. |
| [XPath](xpath/README.md) `xpath` | XML Path Language (XPath) 3.1 parser, typed sequence evaluator, collations, shared expression evaluation core, and Functions and Operators (F&amp;O) 3.1 built-in function library over `lib/xdm`. |
| [XML Schema](xsd/README.md) `xsd` | XML Schema Definition Language (XSD) 1.1 Part 1 (Structures) and Part 2 (user-defined Datatypes, facets and assertions) compiler, Counting Automaton content-model engine, weakened UPA checker, identity-constraint evaluator, and PSVI annotator over `lib/xml`, `lib/xdm`, `lib/xpath`, and `lib/regex`. |
| [RELAX NG](relaxng/README.md) `relaxng` | ISO/IEC 19757-2:2008 RELAX NG XML syntax, Annex C Compact Syntax (`.rnc`), OASIS RELAX NG DTD Compatibility 1.0, and hash-consed memoized Brzozowski derivative validation over `lib/xml`, `lib/xdm`, `lib/xsd`, `lib/uri`, `lib/pretty`, and `lib/regex`. |
| [XQuery](xquery/README.md) `xquery` | XQuery 3.1 compiler and evaluator with direct bidirectional XQueryX 3.1 XML AST conversion, XQuery Update Facility 3.0 functional immutable updates, and XPath and XQuery Full Text 3.0 positional search over `lib/xdm`, `lib/xpath`, and `lib/xsd`. |
| [XSLT](xslt/README.md) `xslt` | XSL Transformations (XSLT) 3.0 compiler, package linker, and transformation engine over `lib/xml`, `lib/xdm`, and `lib/xpath`. |
| [XProc](xproc/README.md) `xproc` | XProc 3.0 XML Pipeline Language compiler, multi-content-type port scheduler, and Standard Step Library over `lib/xml`, `lib/xinclude`, `lib/xdm`, `lib/xpath`, `lib/xsd`, `lib/relaxng`, `lib/xquery`, and `lib/xslt`. |
| [CSS](css/README.md) `css` | Non-rendering W3C CSS parsing, value evaluation, selector matching, media query evaluation, structured stylesheets, and Level 4 cascading over `Xml.document`. |
| [HTML](html/README.md) `html` | WHATWG HTML Living Standard reading, DOM inspection, CSS selector matching, conformance validation, combinator construction, XSS sanitization, and serialization. |
| [XML Digital Signatures](xmldsig/README.md) `xmldsig` | W3C XML Digital Signatures 1.1 (`xmldsig-core1`), ETSI EN 319 132-1 XAdES-BES (`QualifyingProperties`), X.509 DER certificate inspection and generation (`lib/asn1`), Canonical XML 1.0 / 1.1 / Exclusive C14N 1.0 (`lib/xml`), SHA-1/256/384/512 (`lib/digest`), and pure Standard ML '97 RSA PKCS\#1 v1.5 and deterministic RFC 6979 ECDSA P-256/P-384 signing and verification. Shared by `lib/opc` and `lib/odf`. |
| [Resource Description Framework](rdf/README.md) `rdf` | Pure Standard ML '97 implementation of W3C RDF 1.1 and RDF 1.2 (Concepts, N-Triples, N-Quads, Turtle, TriG, RDF/XML, JSON-LD 1.1 &amp; Framing 1.1, RDFa 1.1 Core, RDFC-1.0 Dataset Canonicalization, RDF Patch 1.0, RDF/RDFS/D-Entailment &amp; OWL 2 RL reasoning, SHACL Core validation, and SPARQL 1.1/1.2 Query, Update, and JSON/XML/CSV/TSV Results) built over `lib/xml`, `lib/uri`, `lib/xdm`, `lib/xsd`, `lib/json`, `lib/regex`, `lib/digest`, and `lib/pretty`. |
| [RDF HTTP Protocol](rdf-http/README.md) `rdf/http` | W3C SPARQL 1.1/1.2 Protocol client and `HttpRouter` server, Graph Store HTTP Protocol, allowlist-guarded JSON-LD remote `@context` loader, and federated SPARQL `SERVICE` executor over `lib/http` and `lib/rdf`. |

## Protocols

| Library |  |
| --- | --- |
| [JSON](json/README.md) `json` | Strict RFC 8259 JSON with opt-in JSONC (`//` and `/* */` comments, trailing commas) and JSON5 1.0.0 dialects, constant-memory streaming (single-value, NDJSON, and RFC 7464 JSON Text Sequences), RFC 8785 JCS canonicalization, `lib/pretty` syntax-annotated layout, validating builders, RFC 6901 JSON Pointer, atomic RFC 6902 JSON Patch and diff, RFC 7396 Merge Patch, RFC 9535 JSONPath (powered by `lib/regex` RFC 9485 I-Regexp), lossless span-preserving CST minimal-diff updating (`JsonDoc`), and a pure Huet zipper cursor (`JsonCursor`). |
| [Network MIDI (RTP-MIDI &amp; Network MIDI 2.0)](midi-net/README.md) `midi/net` | Pure Standard ML '97 implementation of \*\*IETF RFC 6295 RTP-MIDI\*\* (command section + section 4 Recovery Journal for automatic packet-loss recovery), \*\*AppleMIDI\*\* (`IN`/`OK`/`NO`/`BY`/`CK`/`RS`) session control and clock synchronization, and \*\*MIDI 2.0 Network MIDI 2.0\*\* (UDP UMP Transport, MMA M2-124-UM) over `lib/net` and `lib/midi`. |
| [JSON-RPC](jsonrpc/README.md) `jsonrpc` | JSON-RPC 2.0. Requests, notifications and responses are values, read from JSON and written to it, and a framing cuts them out of a byte stream: a line each, or a `Content-Length` header, as the Language Server Protocol and the Debug Adapter Protocol frame theirs. |
| [Language Server Protocol](lsp/README.md) `lsp` | LSP 3.18 common wire values over `lib/jsonrpc`: one-message envelopes, portable signed/unsigned integer bounds, positions/ranges, UTF-8 text and capability-based position-encoding negotiation. Unknown extension fields remain permitted. Malformed responses are distinguished from invalid requests so callers do not answer a response with another response. |
| [Debug Adapter Protocol](dap/README.md) `dap` | The Debug Adapter Protocol's messages. Requests, responses and events are values, read from JSON and written to it, framed as the protocol frames them. |
| [ZMTP](zmtp/README.md) `zmtp` | ZeroMQ's sockets over ZMTP 3.1 with the NULL mechanism, on the Basis's TCP sockets, and the bytes of that protocol: the greeting, the frames and the commands. |
| [Jupyter](jupyter/README.md) `jupyter` | Jupyter's messaging protocol for a kernel: the connection file, the signed messages of the wire, and a kernel's loop on its five channels, the language's part given as handlers. |
| [Network addresses](net-addr/README.md) `net/addr` | Network addresses as values: IPv4 and IPv6 addresses with their strict text and the IANA special-purpose registries (`IpAddr`), CIDR prefixes (`IpPrefix`), longest-prefix-match tables (`IpTrie`) and sets of addresses (`IpSet`), the addresses of sockets (`SockAddr`), `host:port` text (`HostPort`) and IEEE 802 hardware addresses (`MacAddr`). |
| [Networking](net/README.md) `net` | Sockets of TCP, UDP and the file system, written in direct style: a call returns when it is done, or raises `NetError.Error` with the kind of the failure, the operation, the address and how many bytes moved. Every call that waits takes a deadline (`NetDeadline`), on a clock the driver owns, so that a program and its tests can bound every wait; a deadline that passes moves nothing. |
| [Simulated networks](net-sim/README.md) `net/sim` | A simulated network for tests (`SimNet`): hosts with addresses, links with latency, loss, reordering and bandwidth, partitions, a virtual clock and a seed, under the networking library's driver, so that the code of `Tcp`, `Udp`, `NetConn` and `NetLoop` runs in it unchanged and the same seed gives the same run, event for event. |
| [Transport Layer Security](tls/README.md) `tls` | Pure Standard ML '97 Transport Layer Security (TLS 1.3 RFC 8446, TLS 1.2 PFS+AEAD RFC 5246/7627/5746, and QUIC-TLS RFC 9001/9369) library built over `lib/crypto`, `lib/pki`, `lib/digest`, `lib/idna`, `lib/calendar`, `lib/net/addr`, and `lib/net` with zero C TLS FFI dependencies. |
| [QUIC](quic/README.md) `quic` | Pure Standard ML '97 implementation of the QUIC transport protocol (RFC 9000, RFC 9001, RFC 9002, RFC 9369 QUIC v2, and RFC 9221 Datagrams). |
| [HTTP](http/README.md) `http` | Pure Standard ML '97 unified HTTP/1.1 (RFC 9110 / RFC 9112), HTTP/2 (RFC 9113 / HPACK RFC 7541), HTTP/3 (RFC 9114 / QPACK RFC 9204), HTTPS (via `lib/tls`), WebSocket (RFC 6455 / RFC 8441), and Server-Sent Events client and server library. |

## Data formats

| Library |  |
| --- | --- |
| [YAML](yaml/README.md) `yaml` | Strict YAML 1.2.2 and opt-in YAML 1.1 streaming parser and writer, cycle-safe representation graph, typed Standard ML '97 data model with JSON and Calendar bridges, validating creation combinators, path expressions, lossless span-preserving CST minimal-diff document editor, and pure Huet zipper cursor. |
| [TOML](toml/README.md) `toml` | Strict TOML 1.1.0 and TOML 1.0.0 streaming parser and writer, native `lib/calendar` temporal types, typed Standard ML '97 data model with JSON and `toml-test` bridges, validating creation combinators, path expressions, lossless span-preserving CST minimal-diff document editor, and pure Huet zipper cursor. |
| [INI](ini/README.md) `ini` | Multi-dialect INI configuration file library covering portable Standard and Strict INI plus Python `configparser` (`BasicInterpolation`, `ExtendedInterpolation`, `[DEFAULT]`, indented continuations), Git `git-config(1)` (`[section "subsection"]`, partial quoting, `\` continuations, multi-values), Freedesktop.org Desktop Entry / GLib `GKeyFile` (strict groups, `#`\-only comments, `;`\-lists, section 5 locale fallback), `systemd.syntax(7)` (comment-interleaved `\` continuations, empty-assignment list reset), PHP `parse_ini_string` (`key[]`/`key[sub]` arrays, multi-line quotes), Windows Win32 (UTF-16LE/Windows-1252 BOMs via `lib/encoding`, CRLF), and EditorConfig (glob `[...]` headers), with constant-memory streaming (`IniStream`), cycle-safe variable interpolation (`IniInterp`), `lib/pretty` and `lib/json` bridges, validating builders (`IniBuild`), path expressions (`IniPath`), lossless span-preserving CST minimal-diff updating (`IniDoc`), and a pure Huet zipper cursor (`IniCursor`). |
| [ASN.1](asn1/README.md) `asn1` | Pure Standard ML '97 Abstract Syntax Notation One (ASN.1) library covering ITU-T X.680-X.683 schema compilation and validation, strict non-malleable ITU-T X.690 (`DER` default, `BER`, `CER`), RFC 7468 PEM bundles, ITU-T X.680 Value Notation (`lib/pretty`), ITU-T X.693 `XER`/`CXER` (`lib/xml`), ITU-T X.697 `JER` (`lib/json`), ITU-T X.696 `OER`/`COER`, ITU-T X.691 `PER` (`UPER`/`CUPER`/`APER`/`CAPER`), `lib/calendar` temporal codecs, constant-memory streaming (`Asn1Stream`), and lossless minimal-diff CST updaters with Huet zippers for both binary/PEM files (`Asn1Doc`, `Asn1Cursor`) and `.asn` schema source files (`Asn1SchemaDoc`, `Asn1SchemaCursor`). |
| [Open Packaging Conventions](opc/README.md) `opc` | Pure Standard ML '97 implementation of ISO/IEC 29500-2:2021 (Open Packaging Conventions), ISO/IEC 29500-3:2015 (Markup Compatibility and Extensibility), Microsoft `[MS-CFB]` OLE2 Compound File Binary (v3/v4), Microsoft `[MS-OFFCRYPTO]` Agile and Standard Office encryption, Flat OPC (`pkg:package`), and ISO/IEC 29500-2 section 13 XML Digital Signatures over `lib/zip`, `lib/xml`, `lib/asn1`, `lib/digest`, `lib/calendar`, and `lib/archive`. |
| [Office Open XML](ooxml/README.md) `ooxml` | Pure Standard ML '97 Office Open XML (ISO/IEC 29500-1 Strict, ISO/IEC 29500-4 Transitional, and Office 2010-365 extensions) library built over `lib/opc`, `lib/xml`, `lib/xsd`, `lib/zip`, `lib/color`, `lib/geom2d`, `lib/font`, `lib/calendar`, and `lib/math`. Provides reading, from-scratch creation, \$O(1)\$-memory worksheet streaming, ECMA-376 formula evaluation, three-tier validation (OPC + semantic + XSD via `lib/xsd`), and preservation-first lossless surgical updating for WordprocessingML (`.docx`/`.docm`), SpreadsheetML (`.xlsx`/`.xlsm`), PresentationML (`.pptx`/`.pptm`), DrawingML, OMML math, Charts, and VML. |
| [OpenDocument Format](odf/README.md) `odf` | Pure Standard ML '97 implementation of OASIS OpenDocument Format 1.2, 1.3 (ISO/IEC 26300:2025), and 1.4 across all four normative parts: Packages (ZIP with byte-offset-30 `mimetype`, `META-INF/manifest.xml`, embedded subdocuments, bidirectional Flat XML `.fodt`/`.fods`/`.fodp`/`.fodg`, per-entry Blowfish-CFB / AES-256-CBC W3C-pad / ODF 1.4 AES-256-GCM + RFC 9106 Argon2id encryption, XMLDSig + ETSI XAdES-BES over `lib/xmldsig`, and `manifest.rdf` metadata), Schema (styles cascade, `number:*` data styles, MathML \<-\> `lib/font` `FontMath`, Charts, Drawings over `lib/svg`/`lib/geom2d`/ `lib/geom3d`, Text `.odt`, Spreadsheets `.ods` \+ \$O(1)\$-memory `OdfOdsStream`, and Presentations/Drawings `.odp`/`.odg`), Part 4 OpenFormula (`of:=...`) evaluation, preservation-first lossless surgical editing, and three-tier validation including direct pure-SML OASIS RELAX NG validation via `lib/relaxng`. |
| [RIFF, RIFX, and RF64 Container Framing](riff/README.md) `riff` | Pure Standard ML '97 container codec for Microsoft \*\*RIFF\*\* (little-endian), \*\*RIFX\*\* (big-endian), and EBU Tech 3306 \*\*RF64 / BW64\*\* (`ds64` 64-bit size table) chunked binary containers, recursive `LIST` sub-chunks, and `LIST/INFO` metadata decoded via `lib/encoding`. Shared by `lib/wav` (`WAVE`) and `lib/midi` (`RMID`). |
| [RFC 3533 Ogg Container and Vorbis Comment Metadata](ogg/README.md) `ogg` | Pure Standard ML '97 implementation of \*\*IETF RFC 3533 Ogg\*\* page and logical bitstream packet framing (`OggS`, 64-bit granule position, segment lacing, unencoded Ogg CRC-32 `0x04C11DB7`) together with the shared \*\*Vorbis Comment\*\* UTF-8 tag codec used identically by FLAC (`VORBIS_COMMENT`), Ogg FLAC, and future Ogg Vorbis / Ogg Opus codecs. |
| [Musical Instrument Digital Interface](midi/README.md) `midi` | Pure Standard ML '97 implementation of the complete MIDI 1.0 and MIDI 2.0 specifications: MIDI 1.0 wire protocol, Standard MIDI Files (Formats 0, 1, and 2; PPQN and SMPTE), RIFF-RMID (`.rmi`), General MIDI 1 &amp; 2, Universal SysEx (Identity, GM/GS/XG, MTC, MMC, MTS microtonal tuning, MSC, SDS), stateful RPN/NRPN/MPE, exact `Rational.t` musical timelines, lossless surgical editing, fluent composition DSL, complete MIDI 2.0 (UMP 32/64/96/128-bit, MMA Appendix D scaling &amp; translation, MIDI-CI, `.midi2` Clip Files), and lossless `midicsv`, JSON, MMA MIDI-XML, and `Pretty` interchange. |

## XML

| Library |  |
| --- | --- |
| [Mathematical Markup Language](mathml/README.md) `mathml` | Pure Standard ML '97 implementation of W3C MathML 3.0 (2nd Edition), W3C MathML Core, and W3C MathML 4.0 (`intent` and `arg` accessibility) built over `lib/xml`, `lib/entities`, `lib/relaxng`, `lib/css`, `lib/opentype` (`OpenTypeMath`), `lib/font`, `lib/draw`, `lib/svg`, `lib/rational`, `lib/math`, `lib/realinf`, and `lib/logic`. |

## Databases

| Library |  |
| --- | --- |
| [RDF SQLite Quadstore](rdf-sqlite/README.md) `rdf/sqlite` | Persistent ACID B-tree RDF 1.1/1.2 quadstore backed by `lib/sqlite` with `SPO`/`POS`/`OSP`/`GSPO` indexes, transactions, dataset import/export, and direct SPARQL 1.1/1.2 query and update execution. |
| [SQLite 3 database engine](sqlite/README.md) `sqlite` | Pure native Standard ML SQLite 3 relational database engine with byte-exact on-disk, Rollback Journal, and cross-process WAL/SHM compatibility, built over `lib/collections`, `lib/binary`, `lib/unicode`, `lib/encoding`, `lib/json`, `lib/calendar`, `lib/random`, `lib/pretty`, `lib/regex`, and `Shm`, with zero dependency on C `libsqlite3`. |

## Audio

| Library |  |
| --- | --- |
| [In-Memory Audio Containers, Format Conversion, and Resampling](audio/README.md) `audio` | Pure Standard ML '97 audio counterpart to `lib/image`: immutable unboxed strided `Word8Vector.vector` audio clips (`Audio.t`), scoped mutable sample buffers (`Audio.Buffer`), orthogonal sample formats (`U8`, `S8`, `S16`, `S24`, `S24In32`, `S32`, `F32`, `F64`), interleaved and planar packing, arbitrary channel counts with Microsoft `WAVEFORMATEXTENSIBLE` speaker masks, exact `Rational.t` durations, peak/RMS/dBFS/SNR/PSNR metrics, sample-format conversion with deterministic RPDF/TPDF/noise-shaped dithering and ITU-R BS.775 channel remixing (`AudioConvert`), and polyphase Kaiser-windowed sinc sample-rate conversion (`AudioResample`). |
| [WAVE, WAVEFORMATEXTENSIBLE, RF64, and Broadcast Wave Codec](wav/README.md) `wav` | Pure Standard ML '97 audio file codec counterpart to `lib/png`, built over `lib/riff` and `lib/audio`. Supports standard RIFF `WAVE`, Microsoft `WAVEFORMATEXTENSIBLE` (speaker masks and non-byte-multiple valid bit depths), EBU Tech 3306 64-bit `RF64`/`BW64`, linear PCM (8/12/16/20/24/32-bit), IEEE-754 float (32/64-bit), ITU-T G.711 A-Law &amp; u-Law, IMA/DVI ADPCM, Microsoft ADPCM, EBU Tech 3285 Broadcast Wave (`bext` v0/v1/v2), `LIST/INFO`, `cue`\+`LIST/adtl` markers/regions, `smpl`/`inst` MIDI sampler chunks, `PEAK`, unknown chunk preservation, surgical metadata updates, and \$O(1)\$-memory streaming. |
| [RFC 9639 Free Lossless Audio Codec (FLAC &amp; Ogg FLAC)](flac/README.md) `flac` | Pure Standard ML '97 implementation of \*\*IETF RFC 9639 (FLAC)\*\* supporting both Native FLAC (`.flac`, `fLaC`) and RFC 9639 section 10 Ogg FLAC (`.oga`/`.ogg`) over `lib/audio`, `lib/ogg`, `lib/compress`, and `lib/digest`. |

## Compiler tools

| Library |  |
| --- | --- |
| [Compiler](compiler/README.md) `compiler` | The reusable Rune compiler implementation: source positions and diagnostics, lexical/syntactic analysis, elaboration, intermediate passes, bytecode generation, units, caches and build/dependency parsing. |

## Digests

| Library |  |
| --- | --- |
| [Digests](digest/README.md) `digest` | Streaming cryptographic digests (SHA-1, SHA-224, SHA-256, SHA-384, SHA-512 of FIPS 180-4; SHA3-224, SHA3-256, SHA3-384, SHA3-512, SHAKE128, and SHAKE256 of FIPS 202; BLAKE2b and BLAKE2s of RFC 7693; and MD5 of RFC 1321), HMAC (`HmacFn` and instantiations), PBKDF2 (`Pbkdf2Fn` and instantiations), HKDF (`HkdfFn`, `HkdfSha256`, `HkdfSha384`, `HkdfSha512`), constant-time byte comparison and selection (`ConstantTime`), portable 32/64-bit FNV-1a (`Fnv1a`), and MurmurHash2 (`Murmur2`). Hexadecimal encoding lives in `lib/binary`. |

## Cryptography

| Library |  |
| --- | --- |
| [Cryptographic Primitives](crypto/README.md) `crypto` | Pure Standard ML '97 cryptographic primitives built over `lib/digest`, `lib/binary`, and `Runtime.randomBytes`: fail-closed OS CSPRNG and NIST SP 800-90A `HMAC_DRBG` (`CryptoRandom`), accelerated FIPS 197 AES-128/192/256 with ECB/CBC/CTR/GCM/CCM/KW (`Aes`), RFC 8439 ChaCha20-Poly1305 and XChaCha20 (`ChaCha20`), the unified 5-suite TLS 1.3 AEAD facade (`CryptoAead`), key derivation functions for Argon2id/i/d, scrypt, PKCS\#12, TLS 1.2 PRF, and TLS 1.3 `HKDF-Expand-Label` (`Kdf`), quarantined legacy ciphers for historical PKCS\#12/ODF interop (`LegacyCipher`), arbitrary-precision modular arithmetic and primality (`BigIntCrypto`), RFC 8017 RSA keygen/PKCS\#1v1.5/PSS/OAEP (`Rsa`), and elliptic curves &amp; Diffie-Hellman (`Ec`: Jacobian P-256/P-384/ P-521/secp256k1 ECDSA &amp; ECDH, X25519/X448, Ed25519/Ed448, and RFC 7919 FFDHE). |
| [Public Key Infrastructure](pki/README.md) `pki` | Pure Standard ML '97 Public Key Infrastructure (PKI) library built over `lib/asn1`, `lib/crypto`, `lib/digest`, `lib/idna`, `lib/uri`, `lib/calendar`, and `lib/pretty`: X.509 v1/v2/v3 certificates and all standard extensions preserving verbatim wire `TBSCertificate` DER via `Asn1Doc.rawSlice`, PKCS\#8 / PKCS\#1 / SEC 1 / RFC 8410 keys (encrypted &amp; unencrypted), PKCS\#10 CSRs, RFC 9525 hostname/wildcard/IDN/IP verification and RFC 5280 `NameConstraints`, indexed `PkiTrustStore` with system CA discovery, dual \*\*RFC 5280 PKIX\*\* and \*\*CA/B Forum WebPKI\*\* multi-path DAG chain verification, X.509 v2 CRLs &amp; delta CRLs, RFC 6960 OCSP &amp; TLS stapling, RFC 6962 Certificate Transparency SCTs, declarative `X509Builder`, RFC 7292 PKCS\#12 keystores, RFC 5652 CMS / PKCS\#7, RFC 3161 timestamps, and TLS 1.3/1.2 verification entry points. |

## Compression

| Library |  |
| --- | --- |
| [Compression](compress/README.md) `compress` | Pure Standard ML compression, checksum, filter, facsimile, and row-predictor codecs for DEFLATE, Deflate64, ZLIB, GZIP, BZip2, LZMA1, LZMA2, XZ, LZ4, BCJ/BCJ2/Delta, PPMd7, Zstandard, ARJ Methods 1-4, LHA/LHarc/LArc/PMarc (`-lh1-`, `-lh4-`..`-lh7-`, `-lhx-`, `-lzs-`, `-lz5-`, `-pm2-`), Unix `compress` `.Z`, TIFF, and PDF streams. |
| [Archive foundations](archive/README.md) `archive` | Shared pure Standard ML archive primitives factored out for `lib/zip`, `lib/arj`, `lib/lha`, `lib/7z`, and future archive libraries (`lib/tar`). |
| [ZIP archives](zip/README.md) `zip` | Pure Standard ML ZIP archive reader, validator, constant-memory streamer, creator, surgical lossless updater, and safe filesystem extractor over `lib/compress`, `lib/encoding`, `lib/calendar`, and `lib/archive`. |
| [ARJ archives](arj/README.md) `arj` | Pure Standard ML ARJ archive reader, validator, constant-memory streamer, creator, surgical lossless updater, fault-tolerant recovery engine, and safe filesystem extractor over `lib/compress`, `lib/encoding`, `lib/calendar`, and `lib/archive`. |
| [LHA archives](lha/README.md) `lha` | Pure Standard ML LHA, LHarc, LArc, and PMarc archive reader, validator, constant-memory streamer, creator, surgical lossless updater, and safe filesystem extractor over `lib/compress`, `lib/encoding`, `lib/calendar`, and `lib/archive`. |
| [7z archives](7z/README.md) `7z` | Pure Standard ML 7z (`.7z`) archive reader, validator, single-pass solid-block extractor, streaming writer/reader, surgical lossless updater, and safe filesystem extractor over `lib/compress`, `lib/encoding`, `lib/digest`, `lib/random`, `lib/calendar`, and `lib/archive`. |
| [TAR Archives](tar/README.md) `tar` | Pure Standard ML TAR (`.tar`, `.tar.gz`/`.tgz`, `.tar.bz2`, `.tar.xz`/`.txz`, `.tar.zst`, `.tar.lz4`, `.tar.lzma`, `.tar.Z`) archive reader, constant-memory streaming reader &amp; writer, surgical updater, and PEP 706 hardened filesystem extractor built over `lib/compress`, `lib/calendar`, `lib/pretty`, and `lib/archive`. |

## Graphics

| Library |  |
| --- | --- |
| [Color](color/README.md) `color` | CSS Color Level 3 and Level 4 color spaces, conversions, lexical parsing, profile-aware formatting, WCAG 2.1 contrast metrics, and scientific palettes. |
| [2D geometry](geom2d/README.md) `geom2d` | Pure 2D points, vectors, monoidal bounding boxes, 3x3 affine matrices, SVG viewBox transforms, Bezier curves, and W3C SVG elliptical arcs. |
| [3D geometry](geom3d/README.md) `geom3d` | Pure 3D points, vectors, monoidal bounding boxes, unit quaternions, column-major 4x4 homogeneous transforms, cameras, frustum clipping, and 3D plane splitting. |
| [SVG](svg/README.md) `svg` | Pure Standard ML SVG 1.1 and SVG 2 library providing finite ASCII numeric formatting, W3C path data parsing and curve algebra, and 2D transform lists. |
| [ICC Color Management](icc/README.md) `icc` | Pure Standard ML ICC.1:2022-05 (profile version 4.4.0.0) and backward-compatible ICC v2.4 color profile parsing, validation, Profile Connection Space (PCS) transforms, and canonical v4.4 profile emitters. |
| [Exif Metadata](exif/README.md) `exif` | Pure-SML TIFF 6.0 and Exif 2.32 IFD metadata reader and writer shared by PNG-3 `eXIf` chunks and JPEG `APP1` segments. |
| [Raster Images](image/README.md) `image` | Pure Standard ML unboxed strided raster image containers (`Image`), scoped mutable pixel buffers (`Image.Buffer`), discrete dihedral lattice symmetries, and color-space and pixel-format conversions (`ImageConvert`). |
| [PNG Third Edition](png/README.md) `png` | Pure Standard ML W3C Portable Network Graphics (PNG) Third Edition (`png-3`) and Animated PNG (`APNG`) reader, O(1) header inspector, metadata codec, and writer built over `lib/compress`, `lib/icc`, `lib/exif`, and `lib/image`. |
| [JPEG Codec](jpeg/README.md) `jpeg` | Pure-SML ITU-T T.81 JPEG, JFIF 1.02, Exif `APP1`, multi-chunk ICC `APP2`, and Adobe `APP14` raster image codec. |
| [TIFF 6.0 and BigTIFF](tiff/README.md) `tiff` | Pure-SML multi-page TIFF 6.0 (`0x002A`) and 64-bit BigTIFF (`0x002B`) image reader, header inspector, writer, and tag-preserving codec over `lib/image`, `lib/icc`, and `lib/exif`. |
| [OpenType and TrueType Fonts](opentype/README.md) `opentype` | Pure Standard ML OpenType 1.9.1 and Apple TrueType font reader, outline extractor, font author, layout inspector, and subsetter. |
| [Font shaping, LaTeX math, and rasterization](font/README.md) `font` | Pure Standard ML font discovery, Unicode UAX \#9/14/24 segmentation, OpenType `GDEF`/`GSUB`/`GPOS` shaping, LaTeX math and OpenType `MATH` typesetting, Knuth-Plass paragraph layout, and analytical glyph rasterization. |
| [2D and 3D vector graphics](draw/README.md) `draw` | Pure native Standard ML 2D and 3D scalable vector graphics, Kurbo parallel Bezier stroke expansion, analytical scanline software rasterization to `Image.t`, and 3D BSP vector projection and Z-buffer rendering. |
| [PDF 1.7 and PDF 2.0](pdf/README.md) `pdf` | Pure Standard ML Portable Document Format (ISO 32000-2:2020) reader, author, structural editor, and PDF/A-4 validator. |
| [Mathematical and statistical plotting](plot/README.md) `plot` | Pure native Standard ML 2D and 3D mathematical function plotting, statistical graphics, and typed Grammar-of-Graphics faceting over `lib/math`, `lib/font`, and `lib/draw`. |

## Mathematics

| Library |  |
| --- | --- |
| [Numerical mathematics and statistics](math/README.md) `math` | Pure Standard ML numerical analysis, special mathematical functions, dense linear algebra, piecewise cubic and monotone splines, adaptive stiff and non-stiff ODE solvers, continuous probability distributions, and R-compatible statistical computing. |
| [Rational numbers](rational/README.md) `rational` | Arbitrary-precision exact rational numbers over `IntInf.int`, stored in canonical reduced form with positive denominators. |
| [Arbitrary-precision real and complex numbers](realinf/README.md) `realinf` | Pure Standard ML arbitrary-precision dyadic floating-point (`BigFloat`), rigorous midpoint-radius ball arithmetic (`Mag`, `RealBall`, `ComplexBall`), high-precision constants, elementary and special functions (including Jacobi theta and Weierstrass elliptic functions), truncated power series (`BallSeries`), arbitrary-precision linear algebra with LLL and PSLQ (`BallLinAlg`), certified numerical calculus (`BallCalc`), demand-driven exact real and complex numbers (`RealInf`, `ComplexInf`), and REPL pretty-printing (`RealInfRepl`). |

## Date and time

| Library |  |
| --- | --- |
| [Dates, times, and calendars](calendar/README.md) `calendar` | Pure Standard ML civil dates, wall-clock times, UTC instants, IANA time zones, discrete and continuous date ranges, twelve calendar systems, business-day calendars, RFC 5545 recurrences, format codecs, and temporal aggregations. |

## Finance

| Library |  |
| --- | --- |
| [Financial instruments, derivatives pricing, risk, and XVA](finance/README.md) `finance` | Pure native Standard ML quantitative finance, derivatives pricing, risk, and XVA library built over `lib/calendar`, `lib/math`, `lib/random`, `lib/digest`, and `lib/unicode`, with zero graphics dependencies and zero C FFI. |

## Logic and solvers

| Library |  |
| --- | --- |
| [Logic, universal algebra, term rewriting, unification, and Groebner bases](logic/README.md) `logic` | Pure native Standard ML computational logic, universal algebra, general mixfix parsing, unification modulo theories, term rewriting, completion, SAT/ROBDD, first-order superposition, modal tableaux, and Buchberger Groebner basis library built over `lib/collections`, `lib/binary`, `lib/unicode`, `lib/pretty`, `lib/random`, `lib/digest`, `lib/rational`, and `lib/bdd`, with zero graphics dependencies and zero C FFI. |
| [Binary decision diagrams](bdd/README.md) `bdd` | Reduced Ordered Binary Decision Diagrams (ROBDDs): canonical representation of boolean functions with hash-consed unique tables, ITE memoization, cardinality constraints, quantification, unit implication, exact model counting, weighted maximization, and Rudell dynamic variable sifting. |
| [Finite-domain constraint solver](fd/README.md) `fd` | Finite-domain constraint satisfaction and optimization over arbitrary-precision integers (`IntInf.int`), with canonical interval-set domains, trail-reversible backtracking, global propagators, and branch-and-bound search. |
| [Simplex linear solver](simplex/README.md) `simplex` | Incremental dual and primal Simplex linear constraint solver over ordered fields, with exact rational (`RationalSimplex`) and floating-point (`FloatSimplex`) instantiations. |

## Languages

| Library |  |
| --- | --- |
| [C declaration frontend](language/c/README.md) `language/c` | This library preprocesses and parses C interface descriptions in Standard ML. It has no dependency on a C compiler or an FFI runtime. Include loading is an explicit resolver, and target predefinitions and expression widths are caller-supplied. It does not infer SML names, ownership or errors. |
| [Traditional C preprocessing](language/cpp/README.md) `language/cpp` | The directives of a C preprocessor run over the text of another language, as `cpp -traditional` runs them: the language reads its own lines, and the preprocessor expands macros in what it calls code and leaves its strings and comments as they stand. Every line stays where it stood. |
| [Haskell front end](language/haskell/README.md) `language/haskell` | This library is the front end and the intermediate language of rhc, the compiler of Haskell 2010 and Haskell 98 of the haskell98 and haskell2010 roadmaps. Rune alone builds it (the haskell98 roadmap's D42): the other SML systems may compile it, and nothing holds them to it. |
| [Prolog front end and WAM-lite compiler](language/prolog/README.md) `language/prolog` | This library is the front end, WAM-lite intermediate representation, clause compiler, and runtime support layer of `rprolog`, the ISO Prolog compiler with SWI-Prolog extensions planned in `docs/plans/language/prolog.md`. Rune alone builds it (decision D17, matching `rhc` D42). |
| [Scheme front end, core IR, hygienic expander, and runtime support](language/scheme/README.md) `language/scheme` | This library is the front end, core intermediate representation, Flatt sets-of-scopes hygienic macro expander, and runtime support layer of `rscheme`, the multi-standard Scheme compiler and interpreter planned in `docs/plans/language/scheme.md`. Rune alone builds it (decision D17, matching `rhc` and `rprolog`). |

## Foreign interfaces

| Library |  |
| --- | --- |
| [Foreign binding model](ffi/model/README.md) `ffi/model` | This library separates original foreign declarations, target layout facts, and SML projection policy. It contains no native loader or compiler primitive. `ForeignModel` adapts C declarations, preserves source identities and aliases, and computes deterministic selection closures. Other source families require explicit backends; they never silently become C pointers. |
| [Foreign byte marshalling](ffi/marshal/README.md) `ffi/marshal` | Portable SML support for target integer, binary32 and binary64 representations, explicit byte/text encodings and deterministic cleanup scopes. Native addresses and VM operations belong to the runtime support library. |
| [Foreign runtime support](ffi/runtime/README.md) `ffi/runtime` | Ordinary SML support over the trusted `RuneForeign` bridge. No primitives are declared here. `ForeignMemory` owns or bounds native storage and supplies scoped copies of borrowed SML byte arrays. Overlapping arguments referring to the same array share backing storage and preserve native aliasing. |
| [Shared Win32 GUI contracts](ffi/win32/common/README.md) `ffi/win32/common` | The native Windows, SDL3 and deterministic mock implementations share `Win32Common.Types`. Their registries validate every identity and reject values belonging to another implementation or an ended lifetime. Provider support factories create unregistered tokens; they carry no native pointer or permission to use a native resource. |
| [Win32 GUI semantics](ffi/win32/model/README.md) `ffi/win32/model` | `Win32ModelFn` implements the agreed Win32 GUI subset over a thin drawing, window, event and clock driver. SDL3 and deterministic mocks use the same class registry, creation-time and nested procedure calls, message queue, filtering, message timers, invalidation, paint scopes and GDI ownership. All public identities come from `Win32Common.Types`. |
| [Deterministic Win32 GUI mock](ffi/win32/mock/README.md) `ffi/win32/mock` | `Win32Mock` implements `WIN32` through the same semantics as the SDL3 provider. Its in-memory driver advances a deterministic clock, creates no native resources, and records normalized API operations. Injection, time advancement and trace controls support reproducible contract tests. A blocked GetMessage with no queued event or active timer raises an explicit unsupported operation instead of waiting for an external source. |
| [SDL3](sdl/README.md) `sdl` | `SDLFn` implements Rune's core SDL3 signature over generated declarations and layout facts. It covers all 53 entries of `ffi/sdl/inventory.json`: startup, windows, copied events, keyboard and mouse input, text input, surfaces, 2D rendering, debug text, clipboard text, and clocks. The separately inventoried M9 support operations add native window positioning, renderer clipping and SDL hints. `SDL_free` is used internally for owned clipboard results. Audio, GPU APIs, application-entry integration, and callbacks from foreign threads remain outside this core. |
| [Win32 SDL GUI driver](ffi/win32/sdldriver/README.md) `ffi/win32/sdldriver` | `Win32SdlDriverFn` implements the thin `WIN32_GUI_DRIVER` contract using the sealed SDL3 projection. It owns SDL windows, a persistent ARGB8888 canvas and software renderer per window, a separate display renderer, and clipped drawing scopes. Shared Win32 class registration, creation callbacks, message dispatch, timers, paint regions and GDI object policy belong to the separate shared model. The driver never invokes a window procedure. |
| [Native Win32 GUI bindings](ffi/win32/native/README.md) `ffi/win32/native` | `Win32NativeFn` implements the shared `WIN32` GUI contract over generated original-header descriptors and typed C field adapters. Native pointers remain in `RuneForeign`; public tokens share `Win32Common.Types` identities. Use the Windows-width build entrypoint after regenerating the binding set and compiling its field adapter DLL. Close windows, classes and owned GDI objects before the provider's explicit `close` operation. |

---

<sub>Generated by runedoc; do not edit.</sub>
