# Color

<!-- Area: Graphics -->

CSS Color Level 3 and Level 4 color spaces, conversions, lexical parsing,
profile-aware formatting, WCAG 2.1 contrast metrics, and scientific palettes.

`Color` represents colors canonically in extended sRGB with alpha and converts
across `sRGB`, IEC 61966-2-1 `LinearRGB`, `HSL`, `HWB`, `CIE XYZ D65`,
`CIE Lab` and `LCH` (D50), `Oklab` and `Oklch`, and device `CMYK`. It includes
all 148 CSS Color 4 and SVG 1.1 named colors plus `"transparent"`, CSS Color 3
and 4 parsing and serialization, SVG 1.1 alpha-splitting downgrade, and WCAG
2.1 relative luminance and contrast ratios.

`ColorSpace` provides low-level scalar and 3x3 color-science transforms shared
across `color`, `icc`, `image`, `font`, and `draw`, explicitly separating CSS
Color 4 D50 (`d50Css`) from ICC.1:2022-05 D50 (`d50Icc`), along with Bradford
chromatic adaptation, fast sRGB 8-bit/12-bit LUTs (`srgb8ToLinear`,
`linearToSrgb8Fast`), CIE Lab, Oklab, and naive device CMYK.

`ColorPalette` provides perceptual color interpolation (`InterpOklab`,
`InterpOklch`, `InterpLinearRgb`, `InterpSrgb`), piecewise multi-stop ramps,
even sampling, and curated colorblind-safe and perceptually uniform palettes
(`okabeIto`, `tableau10`, `viridis`, `cividis`, `magma`, `plasma`, `coolwarm`).
