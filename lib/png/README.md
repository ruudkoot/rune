# PNG Third Edition

<!-- Area: Graphics -->

Pure Standard ML W3C Portable Network Graphics (PNG) Third Edition (`png-3`)
and Animated PNG (`APNG`) reader, O(1) header inspector, metadata codec, and
writer built over `lib/compress`, `lib/icc`, `lib/exif`, and `lib/image`.

`Png` supports all five PNG color types (`0`, `2`, `3`, `4`, `6`) across legal
bit depths (`1`, `2`, `4`, `8`, `16`), all five scanline filters (`None`,
`Sub`, `Up`, `Average`, `Paeth`) with adaptive minimum-SAD encoder selection,
Adam7 7-pass interlacing (decode and encode), pre-allocation security limits
and bounded ZLIB decompression (`Zlib.decompressWithLimit`), normative PNG-3
`cICP > iCCP > sRGB > cHRM+gAMA` color-space precedence, HDR/WCG metadata
(`cICP`, `mDCV`, `cLLI`), `iCCP`, `eXIf`, `tRNS`, `bKGD`, `pHYs`, `sBIT`,
`tIME`, `tEXt`/`zTXt`/`iTXt`, preserved unknown ancillary chunks, and full
APNG decoding, canvas coalescing (`coalesceAnimation`), and dirty-rectangle
encoding (`encodeAnimation`).
