# structure AstroPhot

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **AstroPhot**

|  |  |
| --- | --- |
| Signature | [`ASTRO_PHOT`](../sig/ASTRO_PHOT.md) |
| Status | required |
| Members | 23 |
| Tests | not listed |
| Source | [lib/astro/astro\_phot.sml](../../../../lib/astro/astro_phot.sml) |

## Synopsis

```sml
structure AstroPhot :> ASTRO_PHOT
```

2D astronomical image analysis: SEP/SExtractor bicubic mesh background &amp; RMS
estimation, DAOStarFinder matched-filter &amp; deblended segmentation source
detection, exact analytical circular/elliptical aperture photometry, and
Gaussian/Moffat/empirical ePSF photometry via `lib/math` [`Optimize`](../../math/float/str/Optimize.md).

## Members

What each means is on [`ASTRO_PHOT`](../sig/ASTRO_PHOT.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| datatype | [`aperture`](../sig/ASTRO_PHOT.md#type-aperture) | `CircleAp` &#124; `EllipseAp` &#124; `CircularAnnulus` &#124; `EllipticalAnnulus` |
| type | [`aperture_result`](../sig/ASTRO_PHOT.md#type-aperture_result) | `{area : real, flux : real, fluxErr : real option, hasMasked : bool, localSkyPerPix : real option}` |
| type | [`background`](../sig/ASTRO_PHOT.md#type-background) | `{backMap : image2d, globalBack : real, globalRms : real, rmsMap : image2d}` |
| type | [`bg_config`](../sig/ASTRO_PHOT.md#type-bg_config) | `{boxHeight : int, boxWidth : int, filterHeight : int, filterWidth : int, maxIters : int, sigmaClip : real}` |
| type | [`dao_config`](../sig/ASTRO_PHOT.md#type-dao_config) | `{excludeBorder : bool, fwhm : real, limits : {maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int}, roundHi : real, roundLo : real, sharpHi : real, sharpLo : real, threshold : real}` |
| type | [`epsf`](../sig/ASTRO_PHOT.md#type-epsf) | *a type of its own* |
| type | [`image2d`](../sig/ASTRO_PHOT.md#type-image2d) | `{data : real vector, height : int, width : int}` |
| datatype | [`overlap_mode`](../sig/ASTRO_PHOT.md#type-overlap_mode) | `Exact` &#124; `Subpixel` &#124; `Center` |
| type | [`psf_fit`](../sig/ASTRO_PHOT.md#type-psf_fit) | `{background : real, chi2Reduced : real, converged : bool, flux : real, fluxErr : real, x : real, y : real}` |
| datatype | [`psf_model`](../sig/ASTRO_PHOT.md#type-psf_model) | `Gaussian2d` &#124; `Moffat2d` |
| type | [`seg_config`](../sig/ASTRO_PHOT.md#type-seg_config) | `{connectivity : int, deblendContrast : real, deblendLevels : int, limits : {maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int}, minArea : int, threshold : real}` |
| type | [`seg_map`](../sig/ASTRO_PHOT.md#type-seg_map) | `{data : int vector, height : int, width : int}` |
| type | [`source`](../sig/ASTRO_PHOT.md#type-source) | `{flags : Word32.word, flux : real, fwhm : real, id : int, kronRadius : real, npix : int, peak : real, roundness : real, semiMajor : real, semiMinor : real, sharpness : real, thetaRad : real, x : real, y : real}` |
| val | [`aperturePhotometry`](../sig/ASTRO_PHOT.md#val-aperturephotometry) | `{annulusOpt : aperture option vector option, mode : overlap_mode} -> {apertures : aperture vector, errorOpt : image2d option, image : image2d, maskOpt : image2d option} -> aperture_result vector` |
| val | [`buildEpsf`](../sig/ASTRO_PHOT.md#val-buildepsf) | `{cutoutSize : int, maxIters : int, oversample : int} -> {image : image2d, stars : (real * real) vector} -> epsf` |
| val | [`daoStarFind`](../sig/ASTRO_PHOT.md#val-daostarfind) | `dao_config -> {image : image2d, maskOpt : image2d option} -> source vector` |
| val | [`defaultBgConfig`](../sig/ASTRO_PHOT.md#val-defaultbgconfig) | `bg_config` |
| val | [`detectSources`](../sig/ASTRO_PHOT.md#val-detectsources) | `seg_config -> {image : image2d, maskOpt : image2d option, rmsOpt : image2d option} -> {segMap : seg_map, sources : source vector}` |
| val | [`estimateBackground`](../sig/ASTRO_PHOT.md#val-estimatebackground) | `bg_config -> {image : image2d, maskOpt : image2d option} -> background` |
| val | [`evalEpsf`](../sig/ASTRO_PHOT.md#val-evalepsf) | `epsf * real * real -> real` |
| val | [`fitEpsfGroup`](../sig/ASTRO_PHOT.md#val-fitepsfgroup) | `{epsf : epsf, fitRadius : real, groupRadius : real} -> {errorOpt : image2d option, image : image2d, stars : (real * real) vector} -> psf_fit vector` |
| val | [`fitPsfStar`](../sig/ASTRO_PHOT.md#val-fitpsfstar) | `{fitBoxSize : int, gainOpt : real option, model : psf_model} -> {errorOpt : image2d option, image : image2d, initX : real, initY : real} -> psf_fit` |
| val | [`subtractBackground`](../sig/ASTRO_PHOT.md#val-subtractbackground) | `image2d * background -> image2d` |

---

<sub>Generated by runedoc from lib/astro/astro\_phot.sml; do not edit.</sub>
