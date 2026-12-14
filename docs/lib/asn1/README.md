# ASN.1

Pure Standard ML '97 Abstract Syntax Notation One (ASN.1) library covering
ITU-T X.680-X.683 schema compilation and validation, strict non-malleable
ITU-T X.690 (`DER` default, `BER`, `CER`), RFC 7468 PEM bundles, ITU-T X.680
Value Notation (`lib/pretty`), ITU-T X.693 `XER`/`CXER` (`lib/xml`), ITU-T
X.697 `JER` (`lib/json`), ITU-T X.696 `OER`/`COER`, ITU-T X.691 `PER`
(`UPER`/`CUPER`/`APER`/`CAPER`), `lib/calendar` temporal codecs, constant-memory
streaming ([`Asn1Stream`](str/Asn1Stream.md)), and lossless minimal-diff CST updaters with Huet
zippers for both binary/PEM files ([`Asn1Doc`](str/Asn1Doc.md), [`Asn1Cursor`](str/Asn1Cursor.md)) and `.asn` schema
source files ([`Asn1SchemaDoc`](str/Asn1SchemaDoc.md), [`Asn1SchemaCursor`](str/Asn1SchemaCursor.md)).

\#\# Modules

- [`Asn1Pos`](str/Asn1Pos.md): binary byte/bit and text line/column spans, structured diagnostics,
  source caret formatting, and hex-dump diagnostics.
- [`Asn1Config`](str/Asn1Config.md): transfer-syntax presets (`Der` default, `Ber`, `Cer`, `Oer`,
  `Coer`, `Uper`, `Cuper`, `Aper`, `Caper`, `Xer`, `Cxer`, `Jer`), strictness
  policies, DoS resource bounds, and emission options.
- [`Asn1Tag`](str/Asn1Tag.md): tag classes, ITU-T X.680 universal tag constants, canonical tag
  ordering, and minimal X.690 short/long tag wire codecs.
- [`Asn1Oid`](str/Asn1Oid.md): arbitrary-precision `IntInf.int` `OBJECT IDENTIFIER` and
  `RELATIVE-OID` values, base-128 VLQ codecs, brace notation, and an extensible
  well-known OID name registry.
- [`Asn1Time`](str/Asn1Time.md): strict `UTCTime`, `GeneralizedTime`, and X.680:2008+ temporal
  codecs bridged directly to `lib/calendar`.
- [`Asn1Stream`](str/Asn1Stream.md): constant-memory pull reader, 1-byte-chunk-invariant pure push
  decoder, streaming PEM framing, and symmetric TLV/CER writer.
- [`Asn1`](str/Asn1.md): unified primary facade for raw TLVs, typed universal values, DER/BER/
  CER, multi-block PEM, Value Notation, `Pretty` layout, equality, and atomic I/O.
- [`Asn1Build`](str/Asn1Build.md): eagerly validating SML '97 creation combinators.
- [`Asn1Schema`](str/Asn1Schema.md): full ITU-T X.680-X.683 `.asn` schema parser, linker, tagger,
  constraint normalizer, validator, and `Pretty` formatter.
- [`Asn1Codec`](str/Asn1Codec.md): schema-driven DER/BER/CER, OER/COER, UPER/CUPER/APER/CAPER,
  XER/CXER (`lib/xml`), JER (`lib/json`), and cross-syntax `transcode`.
- [`Asn1Path`](str/Asn1Path.md): untyped TLV and schema-resolved structural path expressions.
- [`Asn1Doc`](str/Asn1Doc.md) and [`Asn1Cursor`](str/Asn1Cursor.md): lossless byte-span-preserving binary/PEM CST and
  Huet zipper cursor.
- [`Asn1SchemaDoc`](str/Asn1SchemaDoc.md) and [`Asn1SchemaCursor`](str/Asn1SchemaCursor.md): lossless byte-span-preserving `.asn`
  schema source CST and Huet zipper cursor.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [j](index/j.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md) [x](index/x.md) [z](index/z.md)

## Data formats

| Signature |  |
| --- | --- |
| [`ASN1`](sig/ASN1.md) | Primary ASN.1 facade: raw TLV and typed universal value models, strict ITU-T X.690 DER (default) / BER / CER codecs, RFC 7468 PEM multi-block codecs, ITU-T X.680 Value Notation parsing and `lib/pretty` rendering, deterministic equality/ordering, atomic file I/O, and typed decoding combinators. |
| [`ASN1_BUILD`](sig/ASN1_BUILD.md) | Eagerly validating SML '97 combinators for constructing valid ASN.1 values, canonical DER collections, named bit strings, validated restricted character strings, tagged wrappers, and RFC 7468 PEM blocks. |
| [`ASN1_CODEC`](sig/ASN1_CODEC.md) | Schema-driven multi-transfer-syntax encoder, decoder, and transcoder implementing ITU-T X.690 (DER/BER/CER), X.696 (OER/COER), X.691 (UPER/CUPER/APER/CAPER), X.693 (XER/CXER over `lib/xml`), and X.697 (JER over `lib/json`) over a compiled [`Asn1Schema.schema`](sig/ASN1_SCHEMA.md#type-schema). |
| [`ASN1_CONFIG`](sig/ASN1_CONFIG.md) | Forward-compatible configuration, ITU-T transfer-syntax presets, strictness policies, DoS resource bounds, and emission options for `lib/asn1`. |
| [`ASN1_CURSOR`](sig/ASN1_CURSOR.md) | Pure functional Huet zipper over [`Asn1Doc.doc`](sig/ASN1_DOC.md#type-doc) providing O(1) parent, child, and sibling navigation together with local lossless binary/PEM CST edits. |
| [`ASN1_DOC`](sig/ASN1_DOC.md) | Lossless byte-span-preserving Concrete Syntax Tree for surgical minimal-diff updating of binary DER/BER/CER files and multi-block RFC 7468 PEM bundles. |
| [`ASN1_OID`](sig/ASN1_OID.md) | Validated ITU-T X.680 OBJECT IDENTIFIER and RELATIVE-OID values with arbitrary-precision `IntInf.int` arcs, strict minimal X.690 base-128 VLQ codecs, ASN.1 brace notation, and an extensible well-known OID name registry. |
| [`ASN1_PATH`](sig/ASN1_PATH.md) | Structural path expressions for addressing and updating both untyped TLV trees (`[0]/[3]/@ctx(1)`) and schema-resolved ASN.1 trees (`/tbsCertificate/validity/notAfter`). |
| [`ASN1_POS`](sig/ASN1_POS.md) | Source positions, byte/bit spans, and structured diagnostics for binary BER/DER/CER/OER/PER streams, PEM bundles, Value Notation, and .asn schemas. |
| [`ASN1_SCHEMA`](sig/ASN1_SCHEMA.md) | Full ITU-T X.680 / X.681 / X.682 / X.683 ASN.1 module parser, multi-module linker, tag-environment resolver, subtype constraint evaluator, validator, and `lib/pretty` `.asn` module printer. |
| [`ASN1_SCHEMA_CURSOR`](sig/ASN1_SCHEMA_CURSOR.md) | Pure functional Huet zipper over [`Asn1SchemaDoc.doc`](sig/ASN1_SCHEMA_DOC.md#type-doc) providing O(1) module, assignment, and component navigation with local lossless `.asn` source edits. |
| [`ASN1_SCHEMA_DOC`](sig/ASN1_SCHEMA_DOC.md) | Lossless byte-span-preserving Concrete Syntax Tree for surgical minimal-diff updating of `.asn` / `.asn1` ASN.1 module definition files. |
| [`ASN1_STREAM`](sig/ASN1_STREAM.md) | Constant-memory O(depth) streaming pull reader, pure 1-byte-chunk-invariant push decoder, streaming RFC 7468 PEM frame reader, and symmetric streaming TLV/CER writer for ITU-T X.690 BER, DER, and CER. |
| [`ASN1_TAG`](sig/ASN1_TAG.md) | ASN.1 tag classes, universal tag constants (ITU-T X.680 Table 1), canonical DER/PER tag ordering, and ITU-T X.690 short/long tag wire encoding. |
| [`ASN1_TIME`](sig/ASN1_TIME.md) | Strict ITU-T X.690 `UTCTime`, `GeneralizedTime`, and ITU-T X.680:2008+ `TIME`, `DATE`, `TIME-OF-DAY`, `DATE-TIME`, and `DURATION` codecs bridged directly to `lib/calendar`. |

---

<sub>Generated by runedoc; do not edit.</sub>
