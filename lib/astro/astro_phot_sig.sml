(* 2D astronomical image analysis: SEP/SExtractor bicubic mesh background & RMS
   estimation, DAOStarFinder matched-filter & deblended segmentation source
   detection, exact analytical circular/elliptical aperture photometry, and
   Gaussian/Moffat/empirical ePSF photometry via `lib/math` `Optimize`.

   Area: Science and engineering *)
signature ASTRO_PHOT =
sig
  (* ---- Pure 2D Image & Segmentation Map Representations ---- *)

  (* 2D row-major floating-point image `{width, height, data}` (`Vector.length data = width * height`). *)
  type image2d = {
    width : int,
    height : int,
    data : real vector
  }

  (* 2D row-major integer segmentation map `{width, height, data}` (`0` = background, `>= 1` = source ID). *)
  type seg_map = {
    width : int,
    height : int,
    data : int vector
  }

  (* ---- Background & Noise Estimation ---- *)

  (* Configuration for SEP/SExtractor-style 2D sigma-clipped mesh background modeling. *)
  type bg_config = {
    boxWidth : int,       (* Mesh cell width in pixels (e.g. `64`). *)
    boxHeight : int,      (* Mesh cell height in pixels (e.g. `64`). *)
    filterWidth : int,    (* Median filter kernel width over mesh cells (odd, e.g. `3`). *)
    filterHeight : int,   (* Median filter kernel height over mesh cells (odd, e.g. `3`). *)
    sigmaClip : real,     (* Iterative sigma-clipping threshold (e.g. `3.0`). *)
    maxIters : int        (* Maximum sigma-clipping iterations (e.g. `5`). *)
  }

  (* Estimated 2D smooth background and background-RMS maps alongside global scalars. *)
  type background = {
    backMap : image2d,    (* 2D smooth bicubic background image matching input shape. *)
    rmsMap : image2d,     (* 2D smooth background RMS noise map. *)
    globalBack : real,
    globalRms : real
  }

  (* Default SEP-like background config (`64x64` box, `3x3` median filter, `3.0 sigma`). *)
  val defaultBgConfig : bg_config

  (* `estimateBackground cfg {image, maskOpt}` estimates smooth 2D sky background and RMS maps (`maskOpt`: non-zero pixels masked out). *)
  val estimateBackground : bg_config -> {
    image : image2d,
    maskOpt : image2d option
  } -> background

  (* `subtractBackground (image, bg)` returns `image - #backMap bg` as a 2D `image2d`. *)
  val subtractBackground : image2d * background -> image2d

  (* ---- Source Detection & Deblending ---- *)

  (* Detected 2D astronomical source with centroid, shape moments, flux, and quality diagnostics. *)
  type source = {
    id : int,
    x : real,             (* 0-based centroid X coordinate. *)
    y : real,             (* 0-based centroid Y coordinate. *)
    flux : real,          (* Integrated/isophotal source flux. *)
    peak : real,          (* Peak background-subtracted pixel value. *)
    fwhm : real,          (* Estimated circular FWHM in pixels. *)
    semiMajor : real,     (* Second-moment semi-major axis `a` in pixels. *)
    semiMinor : real,     (* Second-moment semi-minor axis `b` in pixels. *)
    thetaRad : real,      (* Position angle in radians (CCW from `+X`). *)
    kronRadius : real,    (* Kron first-moment radius in units of `(a, b)`. *)
    sharpness : real,     (* DAO sharpness statistic (or `0.0` for segmentation). *)
    roundness : real,     (* Ellipticity / DAO roundness statistic. *)
    npix : int,           (* Number of pixels in segment/footprint. *)
    flags : Word32.word   (* Bitmask: edge truncation, blended, saturated, masked pixel. *)
  }

  (* Configuration for DAOStarFinder 2D Gaussian matched-filter point-source detection. *)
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

  (* Configuration for SExtractor-style segmentation and multi-threshold saddle deblending. *)
  type seg_config = {
    threshold : real,     (* Per-pixel detection threshold above background (or sigma if `rmsMap` supplied). *)
    minArea : int,        (* Minimum connected pixel count (e.g. `5`). *)
    connectivity : int,   (* `4` or `8` pixel connectivity. *)
    deblendLevels : int,  (* Multi-threshold saddle levels (`0` disables deblending; default `32`). *)
    deblendContrast : real, (* Minimum flux fraction for split child source (e.g. `0.005`). *)
    limits : AstroError.limits
  }

  (* `daoStarFind cfg {image, maskOpt}` detects point sources in background-subtracted 2D `image` via matched Gaussian convolution. *)
  val daoStarFind : dao_config -> {
    image : image2d,
    maskOpt : image2d option
  } -> source vector

  (* `detectSources cfg {image, rmsOpt, maskOpt}` extracts and deblends extended and point sources, returning `{sources, segMap}`. *)
  val detectSources : seg_config -> {
    image : image2d,
    rmsOpt : image2d option,
    maskOpt : image2d option
  } -> {sources : source vector, segMap : seg_map}

  (* ---- Exact Analytical & Subpixel Aperture Photometry ---- *)

  (* Pixel-aperture geometric overlap evaluation mode. *)
  datatype overlap_mode =
      Exact          (* Exact analytical circle/ellipse-square polygon intersection (photutils/SEP exact). *)
    | Subpixel of int (* `n x n` deterministic subpixel oversampling grid. *)
    | Center         (* Fast binary pixel-center inclusion test. *)

  (* Aperture shape centered at 0-based `(x, y)`. *)
  datatype aperture =
      CircleAp of {x : real, y : real, r : real}
    | EllipseAp of {x : real, y : real, a : real, b : real, thetaRad : real}
    | CircularAnnulus of {x : real, y : real, rIn : real, rOut : real}
    | EllipticalAnnulus of {x : real, y : real, aIn : real, aOut : real, bOut : real, thetaRad : real}

  (* Single aperture photometry measurement with propagated uncertainty. *)
  type aperture_result = {
    flux : real,
    fluxErr : real option,
    area : real,
    localSkyPerPix : real option,
    hasMasked : bool
  }

  (* `aperturePhotometry cfg {image, errorOpt, maskOpt, apertures}` measures flux across `apertures` (with optional Poisson/read-noise `errorOpt`). *)
  val aperturePhotometry : {
    mode : overlap_mode,
    annulusOpt : aperture option vector option (* Optional paired local sky annulus per aperture. *)
  } -> {
    image : image2d,
    errorOpt : image2d option,
    maskOpt : image2d option,
    apertures : aperture vector
  } -> aperture_result vector

  (* ---- Analytical PSF & Empirical ePSF Photometry ---- *)

  (* Analytical 2D point-spread function profile family. *)
  datatype psf_model =
      Gaussian2d of {sigmaX : real, sigmaY : real, thetaRad : real}
    | Moffat2d of {alpha : real, beta : real, ellip : real, thetaRad : real}

  (* Empirical oversampled 2D PSF model constructed from isolated bright stars. *)
  type epsf

  (* Fitted PSF photometry output for one star (including crowded-field group fits). *)
  type psf_fit = {
    x : real,
    y : real,
    flux : real,
    fluxErr : real,
    background : real,
    chi2Reduced : real,
    converged : bool
  }

  (* `fitPsfStar {model, fitBoxSize, gainOpt} {image, errorOpt, initX, initY}` fits an analytical 2D Gaussian or Moffat PSF via Levenberg-Marquardt. *)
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

  (* `buildEpsf {cutoutSize, oversample, maxIters} {image, stars}` constructs a normalized empirical ePSF from isolated stars. *)
  val buildEpsf : {
    cutoutSize : int,
    oversample : int,
    maxIters : int
  } -> {
    image : image2d,
    stars : (real * real) vector
  } -> epsf

  (* `evalEpsf (e, dx, dy)` evaluates empirical PSF `e` at offset `(dx, dy)` pixels from star center. *)
  val evalEpsf : epsf * real * real -> real

  (* `fitEpsfGroup {epsf, fitRadius, groupRadius} {image, errorOpt, stars}` simultaneously fits overlapping stars in crowded fields. *)
  val fitEpsfGroup : {
    epsf : epsf,
    fitRadius : real,
    groupRadius : real
  } -> {
    image : image2d,
    errorOpt : image2d option,
    stars : (real * real) vector
  } -> psf_fit vector
end
