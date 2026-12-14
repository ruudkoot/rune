# OpenType and TrueType Fonts

<!-- Area: Graphics -->

Pure Standard ML OpenType 1.9.1 and Apple TrueType font reader, outline
extractor, font author, layout inspector, and subsetter.

Provides `OpenType` for sfnt and TTC/OTC container reading, table checksum
verification (`0xB1B0AFBA`), core metrics (`head`, `hhea`, `hmtx`, `vhea`,
`vmtx`, `maxp`, `OS/2`, `post`, `name`), and `cmap` formats 0, 4, 6, 12, and
14; `OpenTypeOutline` for TrueType `loca`/`glyf` (simple and recursive
`F2Dot14` composite) and `CFF `/`CFF2` Type 2 charstring outline extraction
plus from-scratch TrueType and CFF authoring; `OpenTypeLayout` for `kern`,
`GPOS` PairPos, `GDEF`, `GSUB` simple substitutions, and `fvar` variation axes;
and `OpenTypeSubset` for deterministic TrueType and CFF subsetting with
transitive composite closure.
