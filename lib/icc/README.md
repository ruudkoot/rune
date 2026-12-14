# ICC Color Management

<!-- Area: Graphics -->

Pure Standard ML ICC.1:2022-05 (profile version 4.4.0.0) and backward-compatible
ICC v2.4 color profile parsing, validation, Profile Connection Space (PCS)
transforms, and canonical v4.4 profile emitters.

`Icc` parses and validates 128-byte headers and tag tables (including shared
tag offsets and partial-overlap detection), decodes `XYZ `, `curv`, `para`
(function types 0 through 4), `sf32` (`chad`), `mluc`, `desc`, `text`, `cicp`,
and multidimensional LUT pipelines (`mft1`, `mft2` with v2 16-bit PCSLAB
scaling, `mAB `, and `mBA ` with v4 16-bit PCSLAB scaling). It evaluates
Matrix-TRC, Gray-TRC (both `XYZ ` and `Lab ` PCS), 6-simplex Sakamoto
tetrahedral 3D CLUTs, 4D multilinear CMYK CLUTs, and `DeviceLink`/`Abstract`
transforms, computes RFC 1321 MD5 Profile IDs, and builds deterministic ICC
v4.4 profiles for `sRGB`, `Linear sRGB`, `Display P3`, `Adobe RGB (1998)`, and
`sGray`.
