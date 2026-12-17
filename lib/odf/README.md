# OpenDocument Format

<!-- Area: Data formats -->

Pure Standard ML '97 implementation of OASIS OpenDocument Format 1.2, 1.3
(ISO/IEC 26300:2025), and 1.4 across all four normative parts: Packages
(ZIP with byte-offset-30 `mimetype`, `META-INF/manifest.xml`, embedded
subdocuments, bidirectional Flat XML `.fodt`/`.fods`/`.fodp`/`.fodg`,
per-entry Blowfish-CFB / AES-256-CBC W3C-pad / ODF 1.4 AES-256-GCM + RFC 9106
Argon2id encryption, XMLDSig + ETSI XAdES-BES over `lib/xmldsig`, and
`manifest.rdf` metadata), Schema (styles cascade, `number:*` data styles,
MathML <-> `lib/font` `FontMath`, Charts, Drawings over `lib/svg`/`lib/geom2d`/
`lib/geom3d`, Text `.odt`, Spreadsheets `.ods` + $O(1)$-memory `OdfOdsStream`,
and Presentations/Drawings `.odp`/`.odg`), Part 4 OpenFormula (`of:=...`)
evaluation, preservation-first lossless surgical editing, and three-tier
validation including direct pure-SML OASIS RELAX NG validation via
`lib/relaxng`.
