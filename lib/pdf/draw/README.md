# PDF Vector Graphics Export

<!-- Area: Graphics -->

One-way vector `Draw.scene` -> PDF 2.0 / PDF 1.7 exporter (`PdfDraw`) with
subsetted OpenType Unicode font embedding and vector shading, split out of
`lib/pdf` so core PDF reading/writing stays Tier B without `font` or `draw`
dependencies.
