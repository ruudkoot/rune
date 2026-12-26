# signature ASTRO_PHOT

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_PHOT**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 23 of 23 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_phot\_sig.sml](../../../../lib/astro/astro_phot_sig.sml) |

## Synopsis

```sml
signature ASTRO_PHOT
structure AstroPhot :> ASTRO_PHOT
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroPhot`](../str/AstroPhot.md) | 2D astronomical image analysis: SEP/SExtractor bicubic mesh background &amp; RMS estimation, DAOStarFinder matched-filter &amp; deblended segmentation source detection, exact analytical circular/elliptical aperture photometry, and Gaussian/Moffat/empirical ePSF photometry via `lib/math` `Optimize`. | [lib/astro/astro\_phot.sml](../../../../lib/astro/astro_phot.sml) |

2D astronomical image analysis: SEP/SExtractor bicubic mesh background &amp; RMS
estimation, DAOStarFinder matched-filter &amp; deblended segmentation source
detection, exact analytical circular/elliptical aperture photometry, and
Gaussian/Moffat/empirical ePSF photometry via `lib/math` [`Optimize`](../../math/float/str/Optimize.md).

## Contents

[Pure 2D Image &amp; Segmentation Map Representations](#pure-2d-image--segmentation-map-representations) &middot;
[Background &amp; Noise Estimation](#background--noise-estimation) &middot;
[Source Detection &amp; Deblending](#source-detection--deblending) &middot;
[Exact Analytical &amp; Subpixel Aperture Photometry](#exact-analytical--subpixel-aperture-photometry) &middot;
[Analytical PSF &amp; Empirical ePSF Photometry](#analytical-psf--empirical-epsf-photometry)

## Interface

<pre>
signature ASTRO_PHOT =
sig
  type <a href="#type-image2d">image2d</a> = {
    <a href="#fld-image2d.width">width</a> : int,
    <a href="#fld-image2d.height">height</a> : int,
    <a href="#fld-image2d.data">data</a> : real vector
  }
  type <a href="#type-seg_map">seg_map</a> = {
    <a href="#fld-seg_map.width">width</a> : int,
    <a href="#fld-seg_map.height">height</a> : int,
    <a href="#fld-seg_map.data">data</a> : int vector
  }
  type <a href="#type-bg_config">bg_config</a> = {
    <a href="#fld-bg_config.boxwidth">boxWidth</a> : int,
    <a href="#fld-bg_config.boxheight">boxHeight</a> : int,
    <a href="#fld-bg_config.filterwidth">filterWidth</a> : int,
    <a href="#fld-bg_config.filterheight">filterHeight</a> : int,
    <a href="#fld-bg_config.sigmaclip">sigmaClip</a> : real,
    <a href="#fld-bg_config.maxiters">maxIters</a> : int
  }
  type <a href="#type-background">background</a> = {
    <a href="#fld-background.backmap">backMap</a> : image2d,
    <a href="#fld-background.rmsmap">rmsMap</a> : image2d,
    <a href="#fld-background.globalback">globalBack</a> : real,
    <a href="#fld-background.globalrms">globalRms</a> : real
  }
  val <a href="#val-defaultbgconfig">defaultBgConfig</a> : bg_config
  val <a href="#val-estimatebackground">estimateBackground</a> : bg_config -&gt; {
    <a href="#fld-estimatebackground.image">image</a> : image2d,
    <a href="#fld-estimatebackground.maskopt">maskOpt</a> : image2d option
  } -&gt; background
  val <a href="#val-subtractbackground">subtractBackground</a> : image2d * background -&gt; image2d
  type <a href="#type-source">source</a> = {
    <a href="#fld-source.id">id</a> : int,
    <a href="#fld-source.x">x</a> : real,
    <a href="#fld-source.y">y</a> : real,
    <a href="#fld-source.flux">flux</a> : real,
    <a href="#fld-source.peak">peak</a> : real,
    <a href="#fld-source.fwhm">fwhm</a> : real,
    <a href="#fld-source.semimajor">semiMajor</a> : real,
    <a href="#fld-source.semiminor">semiMinor</a> : real,
    <a href="#fld-source.thetarad">thetaRad</a> : real,
    <a href="#fld-source.kronradius">kronRadius</a> : real,
    <a href="#fld-source.sharpness">sharpness</a> : real,
    <a href="#fld-source.roundness">roundness</a> : real,
    <a href="#fld-source.npix">npix</a> : int,
    <a href="#fld-source.flags">flags</a> : Word32.word
  }
  type <a href="#type-dao_config">dao_config</a> = {
    <a href="#fld-dao_config.fwhm">fwhm</a> : real,
    <a href="#fld-dao_config.threshold">threshold</a> : real,
    <a href="#fld-dao_config.sharplo">sharpLo</a> : real,
    <a href="#fld-dao_config.sharphi">sharpHi</a> : real,
    <a href="#fld-dao_config.roundlo">roundLo</a> : real,
    <a href="#fld-dao_config.roundhi">roundHi</a> : real,
    <a href="#fld-dao_config.excludeborder">excludeBorder</a> : bool,
    <a href="#fld-dao_config.limits">limits</a> : AstroError.limits
  }
  type <a href="#type-seg_config">seg_config</a> = {
    <a href="#fld-seg_config.threshold">threshold</a> : real,
    <a href="#fld-seg_config.minarea">minArea</a> : int,
    <a href="#fld-seg_config.connectivity">connectivity</a> : int,
    <a href="#fld-seg_config.deblendlevels">deblendLevels</a> : int,
    <a href="#fld-seg_config.deblendcontrast">deblendContrast</a> : real,
    <a href="#fld-seg_config.limits">limits</a> : AstroError.limits
  }
  val <a href="#val-daostarfind">daoStarFind</a> : dao_config -&gt; {
    <a href="#fld-daostarfind.image">image</a> : image2d,
    <a href="#fld-daostarfind.maskopt">maskOpt</a> : image2d option
  } -&gt; source vector
  val <a href="#val-detectsources">detectSources</a> : seg_config -&gt; {
    <a href="#fld-detectsources.image">image</a> : image2d,
    <a href="#fld-detectsources.rmsopt">rmsOpt</a> : image2d option,
    <a href="#fld-detectsources.maskopt">maskOpt</a> : image2d option
  } -&gt; {sources : source vector, segMap : seg_map}
  datatype <a href="#type-overlap_mode">overlap_mode</a> =
      <a href="#con-exact">Exact</a>
    | <a href="#con-subpixel">Subpixel</a> of int
    | <a href="#con-center">Center</a>
  datatype <a href="#type-aperture">aperture</a> =
      <a href="#con-circleap">CircleAp</a> of {<a href="#fld-circleap.x">x</a> : real, <a href="#fld-circleap.y">y</a> : real, <a href="#fld-circleap.r">r</a> : real}
    | <a href="#con-ellipseap">EllipseAp</a> of {<a href="#fld-ellipseap.x">x</a> : real, <a href="#fld-ellipseap.y">y</a> : real, <a href="#fld-ellipseap.a">a</a> : real, <a href="#fld-ellipseap.b">b</a> : real, <a href="#fld-ellipseap.thetarad">thetaRad</a> : real}
    | <a href="#con-circularannulus">CircularAnnulus</a> of {<a href="#fld-circularannulus.x">x</a> : real, <a href="#fld-circularannulus.y">y</a> : real, <a href="#fld-circularannulus.rin">rIn</a> : real, <a href="#fld-circularannulus.rout">rOut</a> : real}
    | <a href="#con-ellipticalannulus">EllipticalAnnulus</a> of {<a href="#fld-ellipticalannulus.x">x</a> : real, <a href="#fld-ellipticalannulus.y">y</a> : real, <a href="#fld-ellipticalannulus.ain">aIn</a> : real, <a href="#fld-ellipticalannulus.aout">aOut</a> : real, <a href="#fld-ellipticalannulus.bout">bOut</a> : real, <a href="#fld-ellipticalannulus.thetarad">thetaRad</a> : real}
  type <a href="#type-aperture_result">aperture_result</a> = {
    <a href="#fld-aperture_result.flux">flux</a> : real,
    <a href="#fld-aperture_result.fluxerr">fluxErr</a> : real option,
    <a href="#fld-aperture_result.area">area</a> : real,
    <a href="#fld-aperture_result.localskyperpix">localSkyPerPix</a> : real option,
    <a href="#fld-aperture_result.hasmasked">hasMasked</a> : bool
  }
  val <a href="#val-aperturephotometry">aperturePhotometry</a> : {
    <a href="#fld-aperturephotometry.mode">mode</a> : overlap_mode,
    <a href="#fld-aperturephotometry.annulusopt">annulusOpt</a> : aperture option vector option
  } -&gt; {
    image : image2d,
    errorOpt : image2d option,
    maskOpt : image2d option,
    apertures : aperture vector
  } -&gt; aperture_result vector
  datatype <a href="#type-psf_model">psf_model</a> =
      <a href="#con-gaussian2d">Gaussian2d</a> of {<a href="#fld-gaussian2d.sigmax">sigmaX</a> : real, <a href="#fld-gaussian2d.sigmay">sigmaY</a> : real, <a href="#fld-gaussian2d.thetarad">thetaRad</a> : real}
    | <a href="#con-moffat2d">Moffat2d</a> of {<a href="#fld-moffat2d.alpha">alpha</a> : real, <a href="#fld-moffat2d.beta">beta</a> : real, <a href="#fld-moffat2d.ellip">ellip</a> : real, <a href="#fld-moffat2d.thetarad">thetaRad</a> : real}
  type <a href="#type-epsf">epsf</a>
  type <a href="#type-psf_fit">psf_fit</a> = {
    <a href="#fld-psf_fit.x">x</a> : real,
    <a href="#fld-psf_fit.y">y</a> : real,
    <a href="#fld-psf_fit.flux">flux</a> : real,
    <a href="#fld-psf_fit.fluxerr">fluxErr</a> : real,
    <a href="#fld-psf_fit.background">background</a> : real,
    <a href="#fld-psf_fit.chi2reduced">chi2Reduced</a> : real,
    <a href="#fld-psf_fit.converged">converged</a> : bool
  }
  val <a href="#val-fitpsfstar">fitPsfStar</a> : {
    <a href="#fld-fitpsfstar.model">model</a> : psf_model,
    <a href="#fld-fitpsfstar.fitboxsize">fitBoxSize</a> : int,
    <a href="#fld-fitpsfstar.gainopt">gainOpt</a> : real option
  } -&gt; {
    image : image2d,
    errorOpt : image2d option,
    initX : real,
    initY : real
  } -&gt; psf_fit
  val <a href="#val-buildepsf">buildEpsf</a> : {
    <a href="#fld-buildepsf.cutoutsize">cutoutSize</a> : int,
    <a href="#fld-buildepsf.oversample">oversample</a> : int,
    <a href="#fld-buildepsf.maxiters">maxIters</a> : int
  } -&gt; {
    image : image2d,
    stars : (real * real) vector
  } -&gt; epsf
  val <a href="#val-evalepsf">evalEpsf</a> : epsf * real * real -&gt; real
  val <a href="#val-fitepsfgroup">fitEpsfGroup</a> : {
    <a href="#fld-fitepsfgroup.epsf">epsf</a> : epsf,
    <a href="#fld-fitepsfgroup.fitradius">fitRadius</a> : real,
    <a href="#fld-fitepsfgroup.groupradius">groupRadius</a> : real
  } -&gt; {
    image : image2d,
    errorOpt : image2d option,
    stars : (real * real) vector
  } -&gt; psf_fit vector
end
</pre>

## Pure 2D Image &amp; Segmentation Map Representations

### <a name="type-image2d"></a>`image2d`

```sml
type image2d = {
  width : int,
  height : int,
  data : real vector
}
```

2D row-major floating-point image `{width, height, data}` (`Vector.length data = width * height`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-image2d.width"></a>`width` | `int` |  |
| <a name="fld-image2d.height"></a>`height` | `int` |  |
| <a name="fld-image2d.data"></a>`data` | `real vector` |  |

### <a name="type-seg_map"></a>`seg_map`

```sml
type seg_map = {
  width : int,
  height : int,
  data : int vector
}
```

2D row-major integer segmentation map `{width, height, data}` (`0` \= background, `>= 1` \= source ID).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-seg_map.width"></a>`width` | `int` |  |
| <a name="fld-seg_map.height"></a>`height` | `int` |  |
| <a name="fld-seg_map.data"></a>`data` | `int vector` |  |

## Background &amp; Noise Estimation

### <a name="type-bg_config"></a>`bg_config`

```sml
type bg_config = {
  boxWidth : int,
  boxHeight : int,
  filterWidth : int,
  filterHeight : int,
  sigmaClip : real,
  maxIters : int
}
```

Configuration for SEP/SExtractor-style 2D sigma-clipped mesh background modeling.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bg_config.boxwidth"></a>`boxWidth` | `int` | Mesh cell width in pixels (e.g. `64`). |
| <a name="fld-bg_config.boxheight"></a>`boxHeight` | `int` | Mesh cell height in pixels (e.g. `64`). |
| <a name="fld-bg_config.filterwidth"></a>`filterWidth` | `int` | Median filter kernel width over mesh cells (odd, e.g. `3`). |
| <a name="fld-bg_config.filterheight"></a>`filterHeight` | `int` | Median filter kernel height over mesh cells (odd, e.g. `3`). |
| <a name="fld-bg_config.sigmaclip"></a>`sigmaClip` | `real` | Iterative sigma-clipping threshold (e.g. `3.0`). |
| <a name="fld-bg_config.maxiters"></a>`maxIters` | `int` | Maximum sigma-clipping iterations (e.g. `5`). |

### <a name="type-background"></a>`background`

```sml
type background = {
  backMap : image2d,
  rmsMap : image2d,
  globalBack : real,
  globalRms : real
}
```

Estimated 2D smooth background and background-RMS maps alongside global scalars.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-background.backmap"></a>`backMap` | `image2d` | 2D smooth bicubic background image matching input shape. |
| <a name="fld-background.rmsmap"></a>`rmsMap` | `image2d` | 2D smooth background RMS noise map. |
| <a name="fld-background.globalback"></a>`globalBack` | `real` |  |
| <a name="fld-background.globalrms"></a>`globalRms` | `real` |  |

### <a name="val-defaultbgconfig"></a>`defaultBgConfig`

```sml
val defaultBgConfig : bg_config
```

Default SEP-like background config (`64x64` box, `3x3` median filter, `3.0 sigma`).

### <a name="val-estimatebackground"></a>`estimateBackground`

```sml
val estimateBackground : bg_config -> {
  image : image2d,
  maskOpt : image2d option
} -> background
```

`estimateBackground cfg {image, maskOpt}` estimates smooth 2D sky background and RMS maps (`maskOpt`: non-zero pixels masked out).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-estimatebackground.image"></a>`image` | `image2d` |  |
| <a name="fld-estimatebackground.maskopt"></a>`maskOpt` | `image2d option` |  |

### <a name="val-subtractbackground"></a>`subtractBackground`

```sml
val subtractBackground : image2d * background -> image2d
```

`subtractBackground (image, bg)` returns `image - #backMap bg` as a 2D [`image2d`](#type-image2d).

## Source Detection &amp; Deblending

### <a name="type-source"></a>`source`

```sml
type source = {
  id : int,
  x : real,
  y : real,
  flux : real,
  peak : real,
  fwhm : real,
  semiMajor : real,
  semiMinor : real,
  thetaRad : real,
  kronRadius : real,
  sharpness : real,
  roundness : real,
  npix : int,
  flags : Word32.word
}
```

Detected 2D astronomical source with centroid, shape moments, flux, and quality diagnostics.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-source.id"></a>`id` | `int` |  |
| <a name="fld-source.x"></a>`x` | `real` | 0-based centroid X coordinate. |
| <a name="fld-source.y"></a>`y` | `real` | 0-based centroid Y coordinate. |
| <a name="fld-source.flux"></a>`flux` | `real` | Integrated/isophotal source flux. |
| <a name="fld-source.peak"></a>`peak` | `real` | Peak background-subtracted pixel value. |
| <a name="fld-source.fwhm"></a>`fwhm` | `real` | Estimated circular FWHM in pixels. |
| <a name="fld-source.semimajor"></a>`semiMajor` | `real` | Second-moment semi-major axis `a` in pixels. |
| <a name="fld-source.semiminor"></a>`semiMinor` | `real` | Second-moment semi-minor axis `b` in pixels. |
| <a name="fld-source.thetarad"></a>`thetaRad` | `real` | Position angle in radians (CCW from `+X`). |
| <a name="fld-source.kronradius"></a>`kronRadius` | `real` | Kron first-moment radius in units of `(a, b)`. |
| <a name="fld-source.sharpness"></a>`sharpness` | `real` | DAO sharpness statistic (or `0.0` for segmentation). |
| <a name="fld-source.roundness"></a>`roundness` | `real` | Ellipticity / DAO roundness statistic. |
| <a name="fld-source.npix"></a>`npix` | `int` | Number of pixels in segment/footprint. |
| <a name="fld-source.flags"></a>`flags` | `Word32.word` | Bitmask: edge truncation, blended, saturated, masked pixel. |

### <a name="type-dao_config"></a>`dao_config`

```sml
type dao_config = {
  fwhm : real,
  threshold : real,
  sharpLo : real,
  sharpHi : real,
  roundLo : real,
  roundHi : real,
  excludeBorder : bool,
  limits : AstroError.limits
}
```

Configuration for DAOStarFinder 2D Gaussian matched-filter point-source detection.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-dao_config.fwhm"></a>`fwhm` | `real` |  |
| <a name="fld-dao_config.threshold"></a>`threshold` | `real` |  |
| <a name="fld-dao_config.sharplo"></a>`sharpLo` | `real` |  |
| <a name="fld-dao_config.sharphi"></a>`sharpHi` | `real` |  |
| <a name="fld-dao_config.roundlo"></a>`roundLo` | `real` |  |
| <a name="fld-dao_config.roundhi"></a>`roundHi` | `real` |  |
| <a name="fld-dao_config.excludeborder"></a>`excludeBorder` | `bool` |  |
| <a name="fld-dao_config.limits"></a>`limits` | `AstroError.limits` |  |

### <a name="type-seg_config"></a>`seg_config`

```sml
type seg_config = {
  threshold : real,
  minArea : int,
  connectivity : int,
  deblendLevels : int,
  deblendContrast : real,
  limits : AstroError.limits
}
```

Configuration for SExtractor-style segmentation and multi-threshold saddle deblending.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-seg_config.threshold"></a>`threshold` | `real` | Per-pixel detection threshold above background (or sigma if `rmsMap` supplied). |
| <a name="fld-seg_config.minarea"></a>`minArea` | `int` | Minimum connected pixel count (e.g. `5`). |
| <a name="fld-seg_config.connectivity"></a>`connectivity` | `int` | `4` or `8` pixel connectivity. |
| <a name="fld-seg_config.deblendlevels"></a>`deblendLevels` | `int` | Multi-threshold saddle levels (`0` disables deblending; default `32`). |
| <a name="fld-seg_config.deblendcontrast"></a>`deblendContrast` | `real` | Minimum flux fraction for split child source (e.g. `0.005`). |
| <a name="fld-seg_config.limits"></a>`limits` | `AstroError.limits` |  |

### <a name="val-daostarfind"></a>`daoStarFind`

```sml
val daoStarFind : dao_config -> {
  image : image2d,
  maskOpt : image2d option
} -> source vector
```

`daoStarFind cfg {image, maskOpt}` detects point sources in background-subtracted 2D `image` via matched Gaussian convolution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-daostarfind.image"></a>`image` | `image2d` |  |
| <a name="fld-daostarfind.maskopt"></a>`maskOpt` | `image2d option` |  |

### <a name="val-detectsources"></a>`detectSources`

```sml
val detectSources : seg_config -> {
  image : image2d,
  rmsOpt : image2d option,
  maskOpt : image2d option
} -> {sources : source vector, segMap : seg_map}
```

`detectSources cfg {image, rmsOpt, maskOpt}` extracts and deblends extended and point sources, returning `{sources, segMap}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-detectsources.image"></a>`image` | `image2d` |  |
| <a name="fld-detectsources.rmsopt"></a>`rmsOpt` | `image2d option` |  |
| <a name="fld-detectsources.maskopt"></a>`maskOpt` | `image2d option` |  |

## Exact Analytical &amp; Subpixel Aperture Photometry

### <a name="type-overlap_mode"></a>`overlap_mode`

```sml
datatype overlap_mode =
    Exact
  | Subpixel of int
  | Center
```

Pixel-aperture geometric overlap evaluation mode.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exact"></a>`Exact` |  | Exact analytical circle/ellipse-square polygon intersection (photutils/SEP exact). |
| <a name="con-subpixel"></a>`Subpixel` | `int` | `n x n` deterministic subpixel oversampling grid. |
| <a name="con-center"></a>`Center` |  | Fast binary pixel-center inclusion test. |

### <a name="type-aperture"></a>`aperture`

```sml
datatype aperture =
    CircleAp of {x : real, y : real, r : real}
  | EllipseAp of {x : real, y : real, a : real, b : real, thetaRad : real}
  | CircularAnnulus of {x : real, y : real, rIn : real, rOut : real}
  | EllipticalAnnulus of {x : real, y : real, aIn : real, aOut : real, bOut : real, thetaRad : real}
```

Aperture shape centered at 0-based `(x, y)`.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-circleap"></a>`CircleAp` | `{x : real, y : real, r : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-circleap.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-circleap.y"></a>`y` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-circleap.r"></a>`r` | `real` |  |
| <a name="con-ellipseap"></a>`EllipseAp` | `{x : real, y : real, a : real, b : real, thetaRad : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipseap.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipseap.y"></a>`y` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipseap.a"></a>`a` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipseap.b"></a>`b` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipseap.thetarad"></a>`thetaRad` | `real` |  |
| <a name="con-circularannulus"></a>`CircularAnnulus` | `{x : real, y : real, rIn : real, rOut : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-circularannulus.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-circularannulus.y"></a>`y` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-circularannulus.rin"></a>`rIn` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-circularannulus.rout"></a>`rOut` | `real` |  |
| <a name="con-ellipticalannulus"></a>`EllipticalAnnulus` | `{x : real, y : real, aIn : real, aOut : real, bOut : real, thetaRad : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipticalannulus.x"></a>`x` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipticalannulus.y"></a>`y` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipticalannulus.ain"></a>`aIn` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipticalannulus.aout"></a>`aOut` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipticalannulus.bout"></a>`bOut` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-ellipticalannulus.thetarad"></a>`thetaRad` | `real` |  |

### <a name="type-aperture_result"></a>`aperture_result`

```sml
type aperture_result = {
  flux : real,
  fluxErr : real option,
  area : real,
  localSkyPerPix : real option,
  hasMasked : bool
}
```

Single aperture photometry measurement with propagated uncertainty.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aperture_result.flux"></a>`flux` | `real` |  |
| <a name="fld-aperture_result.fluxerr"></a>`fluxErr` | `real option` |  |
| <a name="fld-aperture_result.area"></a>`area` | `real` |  |
| <a name="fld-aperture_result.localskyperpix"></a>`localSkyPerPix` | `real option` |  |
| <a name="fld-aperture_result.hasmasked"></a>`hasMasked` | `bool` |  |

### <a name="val-aperturephotometry"></a>`aperturePhotometry`

```sml
val aperturePhotometry : {
  mode : overlap_mode,
  annulusOpt : aperture option vector option
} -> {
  image : image2d,
  errorOpt : image2d option,
  maskOpt : image2d option,
  apertures : aperture vector
} -> aperture_result vector
```

`aperturePhotometry cfg {image, errorOpt, maskOpt, apertures}` measures flux across `apertures` (with optional Poisson/read-noise `errorOpt`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-aperturephotometry.mode"></a>`mode` | `overlap_mode` |  |
| <a name="fld-aperturephotometry.annulusopt"></a>`annulusOpt` | `aperture option vector option` | Optional paired local sky annulus per aperture. |

## Analytical PSF &amp; Empirical ePSF Photometry

### <a name="type-psf_model"></a>`psf_model`

```sml
datatype psf_model =
    Gaussian2d of {sigmaX : real, sigmaY : real, thetaRad : real}
  | Moffat2d of {alpha : real, beta : real, ellip : real, thetaRad : real}
```

Analytical 2D point-spread function profile family.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-gaussian2d"></a>`Gaussian2d` | `{sigmaX : real, sigmaY : real, thetaRad : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gaussian2d.sigmax"></a>`sigmaX` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gaussian2d.sigmay"></a>`sigmaY` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-gaussian2d.thetarad"></a>`thetaRad` | `real` |  |
| <a name="con-moffat2d"></a>`Moffat2d` | `{alpha : real, beta : real, ellip : real, thetaRad : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-moffat2d.alpha"></a>`alpha` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-moffat2d.beta"></a>`beta` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-moffat2d.ellip"></a>`ellip` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-moffat2d.thetarad"></a>`thetaRad` | `real` |  |

### <a name="type-epsf"></a>`epsf`

```sml
type epsf
```

Empirical oversampled 2D PSF model constructed from isolated bright stars.

### <a name="type-psf_fit"></a>`psf_fit`

```sml
type psf_fit = {
  x : real,
  y : real,
  flux : real,
  fluxErr : real,
  background : real,
  chi2Reduced : real,
  converged : bool
}
```

Fitted PSF photometry output for one star (including crowded-field group fits).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-psf_fit.x"></a>`x` | `real` |  |
| <a name="fld-psf_fit.y"></a>`y` | `real` |  |
| <a name="fld-psf_fit.flux"></a>`flux` | `real` |  |
| <a name="fld-psf_fit.fluxerr"></a>`fluxErr` | `real` |  |
| <a name="fld-psf_fit.background"></a>`background` | `real` |  |
| <a name="fld-psf_fit.chi2reduced"></a>`chi2Reduced` | `real` |  |
| <a name="fld-psf_fit.converged"></a>`converged` | `bool` |  |

### <a name="val-fitpsfstar"></a>`fitPsfStar`

```sml
val fitPsfStar : {
  model : psf_model,
  fitBoxSize : int,
  gainOpt : real option
} -> {
  image : image2d,
  errorOpt : image2d option,
  initX : real,
  initY : real
} -> psf_fit
```

`fitPsfStar {model, fitBoxSize, gainOpt} {image, errorOpt, initX, initY}` fits an analytical 2D Gaussian or Moffat PSF via Levenberg-Marquardt.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitpsfstar.model"></a>`model` | `psf_model` |  |
| <a name="fld-fitpsfstar.fitboxsize"></a>`fitBoxSize` | `int` |  |
| <a name="fld-fitpsfstar.gainopt"></a>`gainOpt` | `real option` |  |

### <a name="val-buildepsf"></a>`buildEpsf`

```sml
val buildEpsf : {
  cutoutSize : int,
  oversample : int,
  maxIters : int
} -> {
  image : image2d,
  stars : (real * real) vector
} -> epsf
```

`buildEpsf {cutoutSize, oversample, maxIters} {image, stars}` constructs a normalized empirical ePSF from isolated stars.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buildepsf.cutoutsize"></a>`cutoutSize` | `int` |  |
| <a name="fld-buildepsf.oversample"></a>`oversample` | `int` |  |
| <a name="fld-buildepsf.maxiters"></a>`maxIters` | `int` |  |

### <a name="val-evalepsf"></a>`evalEpsf`

```sml
val evalEpsf : epsf * real * real -> real
```

`evalEpsf (e, dx, dy)` evaluates empirical PSF `e` at offset `(dx, dy)` pixels from star center.

### <a name="val-fitepsfgroup"></a>`fitEpsfGroup`

```sml
val fitEpsfGroup : {
  epsf : epsf,
  fitRadius : real,
  groupRadius : real
} -> {
  image : image2d,
  errorOpt : image2d option,
  stars : (real * real) vector
} -> psf_fit vector
```

`fitEpsfGroup {epsf, fitRadius, groupRadius} {image, errorOpt, stars}` simultaneously fits overlapping stars in crowded fields.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fitepsfgroup.epsf"></a>`epsf` | `epsf` |  |
| <a name="fld-fitepsfgroup.fitradius"></a>`fitRadius` | `real` |  |
| <a name="fld-fitepsfgroup.groupradius"></a>`groupRadius` | `real` |  |

---

<sub>Generated by runedoc from lib/astro/astro\_phot\_sig.sml; do not edit.</sub>
