# Resource Description Framework

Pure Standard ML '97 implementation of W3C RDF 1.1 and RDF 1.2 (Concepts,
N-Triples, N-Quads, Turtle, TriG, RDF/XML, JSON-LD 1.1 &amp; Framing 1.1, RDFa 1.1
Core, RDFC-1.0 Dataset Canonicalization, RDF Patch 1.0, RDF/RDFS/D-Entailment &amp;
OWL 2 RL reasoning, SHACL Core validation, and SPARQL 1.1/1.2 Query, Update,
and JSON/XML/CSV/TSV Results) built over `lib/xml`, `lib/uri`, `lib/xdm`,
`lib/xsd`, `lib/json`, `lib/regex`, `lib/digest`, and `lib/pretty`.

\#\# Modules

- [`RdfError`](str/RdfError.md), [`RdfLimits`](str/RdfLimits.md), [`RdfVocab`](str/RdfVocab.md) — structured diagnostics, adversarial DoS bounds, and standard W3C namespace/IRI vocabularies.
- [`RdfTerm`](str/RdfTerm.md), [`RdfGraph`](str/RdfGraph.md) — immutable RDF 1.1/1.2 terms (IRIs, blank nodes, literals, directional language strings, triple terms), XSD 1.1 datatype validation/value-equality, Skolemization, and indexed graphs &amp; datasets.
- [`RdfCanon`](str/RdfCanon.md) — W3C RDFC-1.0 (URDNA2015) SHA-256/SHA-384 dataset canonicalization and exact blank-node isomorphism.
- [`RdfNTriples`](str/RdfNTriples.md), [`RdfPatch`](str/RdfPatch.md) — constant-memory streaming N-Triples 1.1/1.2, N-Quads 1.1/1.2, and RDF Patch 1.0 codecs.
- [`RdfTurtle`](str/RdfTurtle.md) — Turtle 1.1/1.2 and TriG 1.1/1.2 parser and `lib/pretty` compact serializer.
- [`RdfXml`](str/RdfXml.md), [`RdfRdfa`](str/RdfRdfa.md) — W3C RDF/XML 1.1/1.2 (with Exclusive XML C14N `rdf:XMLLiteral`) and RDFa 1.1 Core over `lib/xml`.
- [`RdfJsonLd`](str/RdfJsonLd.md) — W3C JSON-LD 1.1 and Framing 1.1 processor over `lib/json` (with RFC 8785 JCS `rdf:JSON`).
- [`RdfReason`](str/RdfReason.md), [`RdfShacl`](str/RdfShacl.md) — W3C RDF/RDFS/D-entailment &amp; OWL 2 RL fixpoint reasoner and SHACL Core validator.
- [`RdfSparql`](str/RdfSparql.md), [`RdfFormat`](str/RdfFormat.md) — W3C SPARQL 1.1/1.2 Query, Update, JSON/XML/CSV/TSV result formats, and unified format detection facade.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [j](index/j.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [q](index/q.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md) [x](index/x.md)

## XML and Web

| Signature |  |
| --- | --- |
| [`RDF_CANON`](sig/RDF_CANON.md) | W3C RDF Dataset Canonicalization 1.0 (RDFC-1.0 / URDNA2015, W3C REC 2024) and exact blank-node graph/dataset isomorphism. |
| [`RDF_ERROR`](sig/RDF_ERROR.md) | Structured error kinds, source positions, and exception helpers for `lib/rdf`. |
| [`RDF_FORMAT`](sig/RDF_FORMAT.md) | Unified RDF serialization format enum, MIME type / file extension detection, and cross-format conversion facade across N-Triples, N-Quads, Turtle, TriG, RDF/XML, JSON-LD 1.1, and RDFa 1.1. |
| [`RDF_GRAPH`](sig/RDF_GRAPH.md) | Indexed immutable RDF graphs (SPO/POS/OSP) and RDF datasets (default graph plus named graphs), pattern matching, set algebra, collision-free blank-node merging, and RDF collection/container utilities. |
| [`RDF_JSONLD`](sig/RDF_JSONLD.md) | W3C JSON-LD 1.1 (`application/ld+json`) and JSON-LD Framing 1.1 processor built over `lib/json` (including RFC 8785 JCS `rdf:JSON`). |
| [`RDF_LIMITS`](sig/RDF_LIMITS.md) | Explicit adversarial DoS and memory bounds for RDF parsers, canonicalizers, query engines, reasoners, and SHACL validators. |
| [`RDF_NTRIPLES`](sig/RDF_NTRIPLES.md) | Constant-memory streaming W3C N-Triples 1.1/1.2 (`application/n-triples`) and N-Quads 1.1/1.2 (`application/n-quads`) parsers and serializers. |
| [`RDF_PATCH`](sig/RDF_PATCH.md) | RDF Patch 1.0 (`application/rdf-patch`) streaming changeset codec, graph/dataset structural diff, and transactional patch application. |
| [`RDF_RDFA`](sig/RDF_RDFA.md) | W3C RDFa 1.1 Core extractor over `Xml.document` (XHTML, SVG, and ODF `xhtml:*` metadata attributes). |
| [`RDF_REASON`](sig/RDF_REASON.md) | W3C RDF 1.1 Semantics (Simple, RDF, RDFS, D-Entailment over XSD 1.1) and W3C OWL 2 RL / RDF Rules (OWL 2 Profiles section 4.3) fixpoint reasoner. |
| [`RDF_SHACL`](sig/RDF_SHACL.md) | W3C SHACL Core (W3C REC 2017) validator covering all target declarations, full SHACL property paths, all 32 core constraint components, cycle-safe shape recursion, and normative `sh:ValidationReport` RDF graph emission. |
| [`RDF_SPARQL`](sig/RDF_SPARQL.md) | W3C SPARQL 1.1 and SPARQL 1.2 Query Language, Update Language, and JSON / XML / CSV / TSV Query Results Formats. |
| [`RDF_TERM`](sig/RDF_TERM.md) | Immutable W3C RDF 1.1 and RDF 1.2 terms, triples, quads, XSD 1.1 literal validation/value-equality over `XdmAtomic` &amp; `XsdDatatypes`, and `.well-known/genid/` Skolemization. |
| [`RDF_TURTLE`](sig/RDF_TURTLE.md) | W3C Turtle 1.1/1.2 (`text/turtle`) and TriG 1.1/1.2 (`application/trig`) parsers and compact `lib/pretty` serializers. |
| [`RDF_VOCAB`](sig/RDF_VOCAB.md) | Standard W3C Semantic Web, XML Schema, OWL 2, SHACL, W3C Test Manifest, EARL, XMP, and ODF RDF namespace prefixes and IRI constants. |
| [`RDF_XML`](sig/RDF_XML.md) | W3C RDF/XML 1.1 and RDF 1.2 (`application/rdf+xml`) parser and striped serializer built over `lib/xml` (`Xml`, `XmlBuild`, `Xml.canonicalNodes` Exclusive C14N 1.0 for `rdf:XMLLiteral`, `XmlName.isNCName`). |

---

<sub>Generated by runedoc; do not edit.</sub>
