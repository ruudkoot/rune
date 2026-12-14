# Exif Metadata

<!-- Area: Graphics -->

Pure-SML TIFF 6.0 and Exif 2.32 IFD metadata reader and writer shared by
PNG-3 `eXIf` chunks and JPEG `APP1` segments.

`Exif` parses and serializes little-endian (`LittleEndian`, `'II'`) and
big-endian (`BigEndian`, `'MM'`) TIFF IFD hierarchies covering `Ifd0`, `Ifd1`,
`ExifIfd` (`0x8769`), `GpsIfd` (`0x8825`), and `InteropIfd` (`0xA005`) across
all ten TIFF 6.0 field types, with cycle and entry-limit guards plus
convenience helpers for camera orientation (`1..8`), DPI resolution,
`dateTimeOriginal`, `make`, `model`, and `software`.
