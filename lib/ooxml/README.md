# Office Open XML

<!-- Area: Data formats -->

Pure Standard ML '97 Office Open XML (ISO/IEC 29500-1 Strict, ISO/IEC 29500-4
Transitional, and Office 2010-365 extensions) library built over `lib/opc`,
`lib/xml`, `lib/xsd`, `lib/zip`, `lib/color`, `lib/geom2d`, `lib/image`,
`lib/mathml`, `lib/formula`, and `lib/calendar`. Provides reading, from-scratch creation,
$O(1)$-memory worksheet streaming, ECMA-376 formula evaluation, three-tier
validation (OPC + semantic + XSD via `lib/xsd`), and preservation-first
lossless surgical updating for WordprocessingML (`.docx`/`.docm`),
SpreadsheetML (`.xlsx`/`.xlsm`), PresentationML (`.pptx`/`.pptm`), DrawingML,
OMML math, Charts, and VML.
