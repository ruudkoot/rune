# ASN.1

<!-- Area: Data formats -->

Pure Standard ML '97 Abstract Syntax Notation One (ASN.1) library covering
ITU-T X.680-X.683 schema compilation and validation, strict non-malleable
ITU-T X.690 (`DER` default, `BER`, `CER`), RFC 7468 PEM bundles, ITU-T X.680
Value Notation (`lib/pretty`), ITU-T X.693 `XER`/`CXER` (`lib/xml`), ITU-T
X.697 `JER` (`lib/json`), ITU-T X.696 `OER`/`COER`, ITU-T X.691 `PER`
(`UPER`/`CUPER`/`APER`/`CAPER`), `lib/calendar` temporal codecs, constant-memory
streaming (`Asn1Stream`), and lossless minimal-diff CST updaters with Huet
zippers for both binary/PEM files (`Asn1Doc`, `Asn1Cursor`) and `.asn` schema
source files (`Asn1SchemaDoc`, `Asn1SchemaCursor`).

## Modules

- `Asn1Pos`: binary byte/bit and text line/column spans, structured diagnostics,
  source caret formatting, and hex-dump diagnostics.
- `Asn1Config`: transfer-syntax presets (`Der` default, `Ber`, `Cer`, `Oer`,
  `Coer`, `Uper`, `Cuper`, `Aper`, `Caper`, `Xer`, `Cxer`, `Jer`), strictness
  policies, DoS resource bounds, and emission options.
- `Asn1Tag`: tag classes, ITU-T X.680 universal tag constants, canonical tag
  ordering, and minimal X.690 short/long tag wire codecs.
- `Asn1Oid`: arbitrary-precision `IntInf.int` `OBJECT IDENTIFIER` and
  `RELATIVE-OID` values, base-128 VLQ codecs, brace notation, and an extensible
  well-known OID name registry.
- `Asn1Time`: strict `UTCTime`, `GeneralizedTime`, and X.680:2008+ temporal
  codecs bridged directly to `lib/calendar`.
- `Asn1Stream`: constant-memory pull reader, 1-byte-chunk-invariant pure push
  decoder, streaming PEM framing, and symmetric TLV/CER writer.
- `Asn1`: unified primary facade for raw TLVs, typed universal values, DER/BER/
  CER, multi-block PEM, Value Notation, `Pretty` layout, equality, and atomic I/O.
- `Asn1Build`: eagerly validating SML '97 creation combinators.
- `Asn1Schema`: full ITU-T X.680-X.683 `.asn` schema parser, linker, tagger,
  constraint normalizer, validator, and `Pretty` formatter.
- `Asn1Codec`: schema-driven DER/BER/CER, OER/COER, UPER/CUPER/APER/CAPER,
  XER/CXER (`lib/xml`), JER (`lib/json`), and cross-syntax `transcode`.
- `Asn1Path`: untyped TLV and schema-resolved structural path expressions.
- `Asn1Doc` and `Asn1Cursor`: lossless byte-span-preserving binary/PEM CST and
  Huet zipper cursor.
- `Asn1SchemaDoc` and `Asn1SchemaCursor`: lossless byte-span-preserving `.asn`
  schema source CST and Huet zipper cursor.
