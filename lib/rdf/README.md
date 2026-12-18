# Resource Description Framework

<!-- Area: XML and Web -->

Pure Standard ML '97 implementation of W3C RDF 1.1 and RDF 1.2 (Concepts,
N-Triples, N-Quads, Turtle, TriG, RDF/XML, JSON-LD 1.1 & Framing 1.1, RDFa 1.1
Core, RDFC-1.0 Dataset Canonicalization, RDF Patch 1.0, RDF/RDFS/D-Entailment &
OWL 2 RL reasoning, SHACL Core validation, and SPARQL 1.1/1.2 Query, Update,
and JSON/XML/CSV/TSV Results) built over `lib/xml`, `lib/uri`, `lib/xdm`,
`lib/xsd`, `lib/json`, `lib/regex`, `lib/digest`, and `lib/pretty`.

## Modules

- `RdfError`, `RdfLimits`, `RdfVocab` — structured diagnostics, adversarial DoS bounds, and standard W3C namespace/IRI vocabularies.
- `RdfTerm`, `RdfGraph` — immutable RDF 1.1/1.2 terms (IRIs, blank nodes, literals, directional language strings, triple terms), XSD 1.1 datatype validation/value-equality, Skolemization, and indexed graphs & datasets.
- `RdfCanon` — W3C RDFC-1.0 (URDNA2015) SHA-256/SHA-384 dataset canonicalization and exact blank-node isomorphism.
- `RdfNTriples`, `RdfPatch` — constant-memory streaming N-Triples 1.1/1.2, N-Quads 1.1/1.2, and RDF Patch 1.0 codecs.
- `RdfTurtle` — Turtle 1.1/1.2 and TriG 1.1/1.2 parser and `lib/pretty` compact serializer.
- `RdfXml`, `RdfRdfa` — W3C RDF/XML 1.1/1.2 (with Exclusive XML C14N `rdf:XMLLiteral`) and RDFa 1.1 Core over `lib/xml`.
- `RdfJsonLd` — W3C JSON-LD 1.1 and Framing 1.1 processor over `lib/json` (with RFC 8785 JCS `rdf:JSON`).
- `RdfReason`, `RdfShacl` — W3C RDF/RDFS/D-entailment & OWL 2 RL fixpoint reasoner and SHACL Core validator.
- `RdfSparql`, `RdfFormat` — W3C SPARQL 1.1/1.2 Query, Update, JSON/XML/CSV/TSV result formats, and unified format detection facade.
