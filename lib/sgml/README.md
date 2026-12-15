# SGML

<!-- Area: XML and Web -->

Full ISO 8879:1986 + Amendment 1 (1988) + Technical Corrigendum 1 (1996,
Annex J Extended Naming Rules) + Technical Corrigendum 2 (1999, Annex K
WebSGML Adaptations) Standard Generalized Markup Language library for Rune.
Provides programmable concrete syntax and SGML declarations (`SgmlDecl`),
OASIS TR 9401:1997 SGML Open Catalogs and Clause 10.2.2 Formal Public
Identifiers (`SgmlCatalog`), full DTD and Link Process Definition compilation
with Glushkov plus factorized `&` (AND-connector) automata, inherited
inclusions/exclusions, and all 11 optional ISO 8879 features (`OMITTAG`,
`SHORTTAG`, `RANK`, `DATATAG`, `SIMPLE`/`IMPLICIT`/`EXPLICIT LINK`, `CONCUR`,
`SUBDOC`, `FORMAL`) alongside core `SHORTREF`/`USEMAP` (`SgmlDtd`),
constant-memory pull and 1-byte-chunk-invariant push streaming (`SgmlStream`),
a grove-ready immutable ADT with OpenSP ESIS, ISO/IEC 13673 RAST, `lib/pretty`,
and bidirectional `lib/xml` bridges (`Sgml`), validating combinators
(`SgmlBuild`), structural paths (`SgmlPath`), a lossless minimal-diff CST
updater (`SgmlDoc`), and a pure Huet zipper cursor (`SgmlCursor`).
