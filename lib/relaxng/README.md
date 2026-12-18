# RELAX NG

<!-- Area: XML and Web -->

ISO/IEC 19757-2:2008 RELAX NG XML syntax, Annex C Compact Syntax (`.rnc`),
OASIS RELAX NG DTD Compatibility 1.0, and hash-consed memoized Brzozowski
derivative validation over `lib/xml`, `lib/xdm`, `lib/xsd`, `lib/uri`,
`lib/pretty`, and `lib/regex`.

`RelaxNg` compiles both XML (`.rng`) and Compact Syntax (`.rnc`) schemas
through the full 22-step normative simplification pipeline (sections 4.1-4.22)
and all four static restriction families (sections 7.1-7.4: prohibited paths,
`contentType` string-sequence lattice, attribute overlap / infinite name
classes / `xmlns` bans, and `<interleave>` element & `<text/>` overlap), with
default-deny external schema resolution and circular `<include>`/`<externalRef>`
detection. Validation runs James Clark's hash-consed memoized Brzozowski
derivative engine over `Xml.document`, `Xdm.node`, and single-pass
$O(\text{depth})$-memory `XmlStream.reader` inputs with comment/PI-transparent
text coalescing, zero-buffer `<text/>` streaming, expected-set error recovery,
W3C XML Schema Part 2 datatypes via `XsdDatatypes`, lossless bidirectional
`.rng <-> .rnc` conversion, and OASIS DTD Compatibility (`a:documentation`,
`a:defaultValue` augmentation via `XmlCursor`, and `ID`/`IDREF`/`IDREFS`
checking).
