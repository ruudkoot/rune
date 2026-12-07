# Raster Images

<!-- Area: Graphics -->

Pure Standard ML unboxed strided raster image containers (`Image`), scoped
mutable pixel buffers (`Image.Buffer`), discrete dihedral lattice symmetries,
and color-space and pixel-format conversions (`ImageConvert`).

`Image` stores contiguous unboxed pixel data in `Word8Vector.vector` with
explicit byte `offset` and row `pitch`, enabling O(1) zero-copy `subimage`
views and pitched surface interoperability. It separates 14 packed pixel
layouts (`Gray8`, `GrayAlpha8`, `Rgb8`, `Rgba8`, `Bgra8`, `Cmyk8`, `Indexed8`,
`Gray16`, `GrayAlpha16`, `Rgb16`, `Rgba16`, `Cmyk16`, `Float32x4`, `Float64x4`)
from 24 orthogonal color spaces and three alpha association modes (`Opaque`,
`Unassociated`, `Premultiplied`), and provides lossless dihedral D4 flips,
rotations, transpose, and Exif orientation normalization.

`ImageConvert` provides LUT-accelerated fast paths for common 8-bit, 16-bit,
and `SRgb`/`LinearSRgb` conversions, a full CIE XYZ D50 and `Icc` profile hub
covering wide-gamut RGB, HDR `Rec2100Pq`/`Rec2100Hlg`, `YCbCr`, `DeviceCmyk`,
`CieLabD50`, and `Oklab`, alpha association transitions, Bayer 4x4 and
Floyd-Steinberg dithering, Heckbert median-cut `Indexed8` palette quantization,
`Color.t` extraction, and `psnr`/`maxChannelDiff` quality metrics.
