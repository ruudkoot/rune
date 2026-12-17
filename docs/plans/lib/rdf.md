# Roadmap: Pure Standard ML Resource Description Framework (`lib/rdf`, `lib/rdf/http`, `lib/rdf/sqlite`) — W3C RDF 1.1/1.2, All Serializations, RDFC-1.0, SPARQL 1.1/1.2, RDFS/OWL 2 RL, and SHACL Core

**Status:** Promoted (`M0`, 2026-12-16; owner confirmed `D1` core `lib/rdf` + optional `lib/rdf/http` & `lib/rdf/sqlite`, `D2` full RDF 1.1 + RDF 1.2 & SPARQL 1.2, `D3` full Semantic Web stack, `D4` all cross-library refactors in `lib/xml`, `lib/uri` (`Bcp47` + `Uri.relativize`), `lib/css`, `lib/xdm`, `lib/odf`, and `lib/pdf`, and `D5` 4-tier `rdfconf` with live `rapper 2.0.16`, `rdfproc`, `python3-rdflib 6.1.1`, `lxml 5.2.1`, and official W3C manifest runner).

Rune already provides almost every low-level primitive required to build a complete, specification-faithful Semantic Web and Knowledge Graph stack in pure 7-bit ASCII Standard ML '97 without duplicating a single underlying codec:

- **`lib/xml`** provides strict XML 1.0/1.1 + Namespaces (`Xml`, `XmlStream`, `XmlBuild`, `XmlName.isNCName`), DTD/entity guards, and **W3C Canonical XML 1.0, 1.1, and Exclusive XML C14N 1.0 (`Xml.W3cExcC14n1_0`)** — the exact foundation for **RDF/XML 1.1/1.2**, **RDFa 1.1 Core**, **SPARQL Query Results XML Format**, and **`rdf:XMLLiteral`**.
- **`lib/uri`** provides strict **RFC 3986 URI** and **RFC 3987 IRI** parsing (`ucschar`, `iprivate`), RFC 3986 §5.2 relative reference resolution with dot-segment removal (`Uri.resolve`), `Uri.iriToUri`, and `Uri.encodeForUri` (SPARQL `ENCODE_FOR_URI`).
- **`lib/xdm` & `lib/xsd`** provide **all 46 XML Schema 1.1 Part 2 built-in atomic types** (`XdmAtomic`: exact `XdmDecimal`, arbitrary-precision `IntInf` integers, `float`/`double`, 7-property `dateTime`/`dateTimeStamp`/`date`/`time`/`duration`, `hexBinary`/`base64Binary`, `anyURI`, `boolean`, string subtypes), F&O 3.1 casting (`XdmAtomic.castBuiltin`), canonical lexical formatting (`canonicalString`), exact numeric comparison (`compareNumericExact`), date/duration arithmetic (`compareDates`, `addDurationToDateTime`), and `XsdDatatypes.validate`/`valueEqual`.
- **`lib/json`** provides strict RFC 8259 JSON (`Json`) and **RFC 8785 JSON Canonicalization Scheme (`Json.encodeCanonical`)** — directly powering **JSON-LD 1.1**, **JSON-LD Framing 1.1**, **`rdf:JSON`** canonicalization, and **SPARQL Query Results JSON Format**.
- **`lib/unicode`**, **`lib/regex`**, **`lib/digest`**, **`lib/pretty`**, **`lib/random`**, **`lib/calendar`**, and **`lib/collections`** provide UTF-8, NFC normalization (`Normalize`), case folding (`CaseFold`), XSD/SPARQL regular expressions (`Regex`), MD5/SHA-1/SHA-256/SHA-384/SHA-512 (`Digest` — for **W3C RDFC-1.0 Dataset Canonicalization** and SPARQL hash functions), Wadler–Lindig pretty-printing (`Pretty`), CSPRNG/UUID generation, UTC timestamps (`NOW()`), and deterministic ordered maps/sets/hash tables.
- **`lib/http`** and **`lib/sqlite`** provide production HTTP/1.1+2+3/HTTPS client/server/router and pure-SML ACID B-tree SQLite 3 storage, powering **`lib/rdf/http`** and **`lib/rdf/sqlite`**.
- **`lib/odf`** (`OdfMeta.parseManifestRdf`/`writeManifestRdf`) and **`lib/pdf`** (`PdfXmp.parseXmpPacket`/`buildXmpPacket`) currently contain hand-rolled RDF/XML walkers that unify onto `lib/rdf` in `M12`.

---

## Owner-Confirmed Architectural Decisions (`D1`–`D5`)

- **D1 (Package layering):** Core **`lib/rdf`** (`RuneOnly`, 16 demand-loaded sealed modules) depends only on pure data/XML/JSON/XDM/crypto libraries (zero `lib/http` or `lib/sqlite` dependency, keeping `lib/odf` and `lib/pdf` lean). Paired with two demand-loaded `RuneOnly` sub-libraries: **`lib/rdf/http`** (SPARQL 1.1/1.2 Protocol client/server, Graph Store Protocol, content negotiation, allowlisted JSON-LD HTTP `@context` loader, federated `SERVICE`) and **`lib/rdf/sqlite`** (ACID persistent B-tree quadstore over `lib/sqlite`).
- **D2 (RDF 1.1 + RDF 1.2):** Support both **RDF 1.1** and **RDF 1.2** (triple terms `<<( s p o )>>`, reified triples `<< s p o ~ :r >>`, annotations `{| p o |}`, `VERSION`, directional language strings `rdf:dirLangString` / `@ar--rtl` / `its:dir`, and SPARQL 1.2 functions), with an explicit `Rdf1_1 | Rdf1_2` strictness profile.
- **D3 (Full stack):** All 8 serializations (N-Triples, N-Quads, Turtle, TriG, RDF/XML, JSON-LD 1.1 + Framing, RDFa 1.1 Core, RDF Patch), W3C RDFC-1.0 Dataset Canonicalization & exact isomorphism, SPARQL 1.1/1.2 Query + Update + 4 Result Formats, RDF/RDFS/D-entailment/OWL 2 RL reasoner, and SHACL Core (all 32 constraint components + `sh:ValidationReport`).
- **D4 (Cross-library refactors):** Apply all `M1` (`lib/xml` `Xml.canonicalNodes` + `Xml.inScopeNamespaces`, `lib/uri` `Bcp47` + `Uri.relativize`, `lib/css` & `lib/xdm` delegation) and `M12` (`lib/odf` `OdfMeta`, `lib/pdf` `PdfXmp`) refactors. Placing `Bcp47` in `lib/uri` (required by `lib/xml`, `lib/css`, `lib/xdm`, and `lib/rdf`) keeps `rune.plan` / compiler bootstrap untouched.
- **D5 (Multi-engine conformance & W3C suites):** `bin/rune-external rdfconf` verifies offline W3C golden/negative KATs, live **`python3` `lxml 5.2.1`** Exclusive C14N, live **`rapper 2.0.16`** (Raptor2), live **`rdfproc`** (Redland), live **`python3-rdflib 6.1.1`** (RDF/XML, Turtle, TriG, N-Triples, N-Quads, JSON-LD, SPARQL 1.1 Query/Update + Results), pure-SML **W3C Manifest runner** (`--w3c-rdf-tests`, `--w3c-jsonld-tests`, `--w3c-rdfc-tests`, `--w3c-shacl-tests`, `--earl-out`), plus optional hooks for Apache Jena (`riot`/`arq`/`shacl`), Rasqal (`roqet`), Oxigraph, and Node.js `jsonld`/`rdf-canonize`.

---

## Status & Milestone DAG (`M0`–`M14`)

| Milestone | Scope | Depends on | State |
|---|---|---|---|
| **M0** | Promote roadmap to `docs/plans/lib/rdf.md` | Owner approval | Done |
| **M1** | **Foundational cross-library refactors (`lib/xml`, `lib/uri`, `lib/css`, `lib/xdm`):** add `Xml.canonicalNodes` & `Xml.inScopeNamespaces` in `lib/xml`; add `Bcp47` (RFC 5646 + RFC 4647) and `Uri.relativize` in `lib/uri`; delegate `CssSelect.matchLangRange` and `XdmAtomic.isValidLanguage` onto `Bcp47`; verify `xml`, `uri`, `css`, `xdm` suites | M0 | Done |
| **M2** | **Core RDF 1.1/1.2 Data Model, Limits, Vocabularies & Indexed Stores (`RdfError`, `RdfLimits`, `RdfVocab`, `RdfTerm`, `RdfGraph`)** | M1 | Done |
| **M3** | **W3C RDF Dataset Canonicalization 1.0 (`RdfCanon`, RDFC-1.0 / URDNA2015) & Exact Graph/Dataset Isomorphism** | M2 | Done |
| **M4** | **Streaming N-Triples 1.1/1.2, N-Quads 1.1/1.2 (`RdfNTriples`) & RDF Patch 1.0 (`RdfPatch`)** | M2, M3 | Done |
| **M5** | **Turtle 1.1/1.2 & TriG 1.1/1.2 (`RdfTurtle`) with `lib/pretty` Compact Serializer** | M2, M4 | Done |
| **M6** | **RDF/XML 1.1/1.2 (`RdfXml`) & RDFa 1.1 Core (`RdfRdfa`) over `lib/xml`** | M1, M2, M3 | Done |
| **M7** | **JSON-LD 1.1 & Framing 1.1 (`RdfJsonLd`) over `lib/json`** | M2, M3, M4 | Done |
| **M8** | **RDF / RDFS / D-Entailment & OWL 2 RL Reasoner (`RdfReason`)** | M2, M3 | Done |
| **M9** | **SHACL Core Validator (`RdfShacl`: all 32 constraint components + `sh:ValidationReport`)** | M2, M3, M8 | Done |
| **M10** | **SPARQL 1.1 & 1.2 Query, Update, 4 Result Formats (`RdfSparql`) & Unified Facade (`RdfFormat`)** | M2–M7 | Done |
| **M11** | **Sub-Libraries `lib/rdf/http` (`RdfHttp`: SPARQL Protocol, GSP, HTTP `@context`, `SERVICE`) & `lib/rdf/sqlite` (`RdfSqlite`: ACID B-tree Quadstore)** | M7, M10 | Done |
| **M12** | **Downstream Office & Document Unification (`lib/odf` `OdfMeta` & `lib/pdf` `PdfXmp`)** | M6 | Done |
| **M13** | **Unit, QuickCheck, Benchmark, 16 MiB Fixed-Heap Bomb Proof (`rdf/@bomb-bound`) & Multi-Engine Conformance Runner (`bin/rune-external rdfconf`)** | M3–M12 | Done |
| **M14** | **5 `RuneOnly` Examples under `examples/rdf/`, `runedoc`, CI/Repo Wiring (`Makefile`, `AGENTS.md`, `tests/runner/*`), `make docs && make check-docs` & Sign-Off** | M13 | Done |

```mermaid
flowchart TD
  M0["M0: Roadmap & audit"]
  M1["M1: lib/xml (canonicalNodes), lib/uri (Bcp47 + relativize), lib/css & lib/xdm delegation"]
  M2["M2: RdfError, RdfLimits, RdfVocab, RdfTerm, RdfGraph"]
  M3["M3: RdfCanon (RDFC-1.0) & Isomorphism"]
  M4["M4: RdfNTriples (NT/NQ 1.1+1.2) & RdfPatch"]
  M5["M5: RdfTurtle (Turtle/TriG 1.1+1.2 + pretty)"]
  M6["M6: RdfXml (RDF/XML 1.1+1.2) & RdfRdfa"]
  M7["M7: RdfJsonLd (JSON-LD 1.1 + Framing)"]
  M8["M8: RdfReason (RDF/RDFS/D/OWL 2 RL)"]
  M9["M9: RdfShacl (SHACL Core 32 constraints)"]
  M10["M10: RdfSparql (SPARQL 1.1+1.2 Query/Update/Results) & RdfFormat"]
  M11["M11: lib/rdf/http & lib/rdf/sqlite"]
  M12["M12: lib/odf (OdfMeta) & lib/pdf (PdfXmp) unification"]
  M13["M13: Unit, QuickCheck, 16 MiB @bomb-bound & rdfconf (rapper, rdflib, lxml, W3C manifests)"]
  M14["M14: Examples, runedoc, CI wiring & sign-off"]

  M0 --> M1 --> M2 --> M3
  M3 --> M4 --> M5
  M3 --> M6 --> M12
  M3 --> M7
  M3 --> M8 --> M9
  M5 --> M10
  M6 --> M10
  M7 --> M10
  M10 --> M11
  M9 --> M13
  M11 --> M13
  M12 --> M13
  M13 --> M14
```

---

## Cross-Library Refactoring Matrix (`M1` & `M12`)

| Target Library | Files | Refactor / Addition | Rationale |
|---|---|---|---|
| **`lib/xml`** (`M1`) | `xml_sig.sml`, `xml.sml` | Add `Xml.canonicalNodes : canonical_form * (string option * string) list -> node list -> string` and `Xml.inScopeNamespaces : (string option * string) list * element -> (string option * string) list`. | Normative Exclusive XML C14N 1.0 over property-element child node lists for `rdf:XMLLiteral` (`rdf:parseType="Literal"`). |
| **`lib/uri`** (`M1`) | `bcp47_sig.sml`, `bcp47.sml`, `uri_sig.sml`, `uri.sml`, `library.build` | Add `Bcp47` (RFC 5646 validation/canonicalization + RFC 4647 §3.3.1 Basic & §3.3.2 Extended filtering) and `Uri.relativize : {base : t, target : t} -> t`. | Shared language-tag engine for RDF 1.1/1.2, SPARQL `LANGMATCHES`, SHACL `sh:languageIn`, CSS `:lang()`, and XDM `xs:language`; compact relative IRI serialization for Turtle/TriG/RDF-XML/JSON-LD. |
| **`lib/css`** (`M1`) | `css_select.sml` | Delegate private `matchLangRange` to `Bcp47.matchExtended`. | Eliminates duplicated RFC 4647 matcher. |
| **`lib/xdm`** (`M1`) | `xdm_atomic.sml` | Share `Bcp47` subtag checks with `xs:language` validation. | Unifies language tag handling cleanly. |
| **`lib/odf`** (`M12`) | `odf_meta_sig.sml`, `odf_meta.sml`, `library.build` | Delegate `OdfMeta.parseManifestRdf`/`writeManifestRdf` onto `lib/rdf` (`RdfXml` + `RdfGraph`) and add `parseRdfMetadata`/`writeRdfMetadata`/`extractRdfa`. | Replaces ad-hoc RDF/XML walker with full ODF 1.2/1.3/1.4 Part 2/3 RDF & RDFa support. |
| **`lib/pdf`** (`M12`) | `pdf_xmp.sml`, `pdf_sig.sml`, `pdf.sml`, `library.build` | Delegate `PdfXmp` (`parseXmpPacket`/`buildXmpPacket`) onto `lib/rdf` (`RdfXml`) and expose `Pdf.xmpRdfGraph`/`withXmpRdfGraph`. | Replaces hand-rolled RDF/XML XMP parser and unlocks custom ISO 16684-1 XMP schemas. |

---

## Library Structure

- **`lib/rdf`** (16 sealed `RuneOnly` demand-loaded modules):
  `RdfError`, `RdfLimits`, `RdfVocab`, `RdfTerm`, `RdfGraph`, `RdfCanon`, `RdfNTriples`, `RdfPatch`, `RdfTurtle`, `RdfXml`, `RdfRdfa`, `RdfJsonLd`, `RdfReason`, `RdfShacl`, `RdfSparql`, `RdfFormat`.
- **`lib/rdf/http`** (1 sealed `RuneOnly` module): `RdfHttp` (`RDF_HTTP`).
- **`lib/rdf/sqlite`** (1 sealed `RuneOnly` module): `RdfSqlite` (`RDF_SQLITE`).

## Examples (`examples/rdf/`, `RuneOnly`)

1. `examples/rdf/parse_convert_and_canon.build` — Parse Turtle 1.2, TriG, and RDF/XML (`rdf:XMLLiteral`), convert formats, compute W3C RDFC-1.0 SHA-256 canonical N-Quads, and test isomorphism.
2. `examples/rdf/jsonld_framing_and_rdfa.build` — Expand, compact, flatten, and frame JSON-LD 1.1, convert to/from RDF, and extract RDFa 1.1 from XHTML.
3. `examples/rdf/sparql_shacl_and_owlrl.build` — Materialize RDFS + OWL 2 RL inferences, validate with SHACL Core (`sh:ValidationReport`), and run SPARQL 1.1/1.2 `SELECT`/`CONSTRUCT`/`UPDATE` with JSON/XML/CSV/TSV results.
4. `examples/rdf/http_endpoint_and_sqlite_store.build` — Persist quads in `RdfSqlite`, serve via `RdfHttp.sparqlRouter` over loopback HTTP, and query/update via `RdfHttp` client.
5. `examples/rdf/odf_and_pdf_xmp_bridge.build` — Round-trip ODF `manifest.rdf`/RDFa and PDF ISO 16684-1 XMP packets through `RdfGraph` and SPARQL.
