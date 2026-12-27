# OpenDocument Format Packaging

<!-- Area: Data formats -->

OASIS OpenDocument Format (ODF 1.2 / 1.3 / 1.4) package, namespace, unit,
metadata (`meta.xml`, `manifest.rdf`, RDFa), cryptographic container
(Blowfish-CFB, AES-256-CBC, AES-256-GCM + Argon2id), and XMLDSig/XAdES
signature layer, split out of `lib/odf` for clean separation from document
schemas and RELAX NG validation.
