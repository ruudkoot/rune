# TIFF 6.0 and BigTIFF

<!-- Area: Graphics -->

Pure-SML multi-page TIFF 6.0 (`0x002A`) and 64-bit BigTIFF (`0x002B`) image
reader, header inspector, writer, and tag-preserving codec over `lib/image`,
`lib/icc`, and `lib/exif`.

`Tiff` supports little-endian (`'II'`) and big-endian (`'MM'`) byte orders,
strips and tiles (including boundary tile padding and cropping), chunky and
planar configurations, `1`/`2`/`4`/`8`/`16`/`32`-bit unsigned and signed
integer samples, and `32`/`64`-bit IEEE-754 floating-point samples into
`Float32x4` and `Float64x4` layouts. It decodes and encodes
`WhiteIsZero`, `BlackIsZero`, `RGB`, `PaletteColor` (16-bit `ColorMap`),
`Separated` (CMYK), `YCbCr`, `CIELab`, and `ICCLab` photometrics, associated
and unassociated `ExtraSamples` alpha, `Uncompressed`, CCITT 1D/Group 3/Group 4
with `FillOrder`, LZW, PackBits, Deflate (ZLIB), and Adobe Tech Note #2 JPEG
(`Compression = 7`, with `JPEGTables`), horizontal (`2`) and floating-point
(`3`) predictors, ICC (`34675`), DPI (`282`/`283`/`296`), `Orientation` (`274`),
Exif/GPS sub-IFDs (`34665`/`34853`), lossless `rawTags` preservation, O(1)
bilevel Group 4 extraction (`extractRawBilevelG4`), and pre-allocation cycle
and resource-limit guards.
