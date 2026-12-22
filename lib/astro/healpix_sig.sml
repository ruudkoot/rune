(* Complete Gorski et al. (2005) HEALPix spherical pixelization (`RING` and
   `NESTED` up to `Nside = 2^29` in exact 64-bit integer arithmetic), region
   queries, bilinear interpolation, FITS HEALPix map I/O, and pure-SML
   Spherical Harmonic Transforms (`map2alm`, `alm2map`, `anafast`, `smoothMap`,
   `synfast`).

   Area: Science and engineering *)
signature HEALPIX =
sig
  (* ---- Types ---- *)

  (* HEALPix pixel numbering scheme. *)
  datatype ordering = Ring | Nested

  (* Exact 64-bit HEALPix pixel index (`0 <= ipix < 12 * nside^2`, valid up to `order = 29`, `nside = 536870912`). *)
  type pix = Word64.word

  (* HEALPix UNIQ index encoding `(order, nestPix)` as `4 * 4^order + nestPix` (IVOA MOC standard). *)
  type uniq = Word64.word

  (* Resolution-combining rule for `udGrade`. *)
  datatype grade_mode =
      GradeMean (* Intensive quantity (temperature, surface brightness): preserve mean. *)
    | GradeSum  (* Extensive quantity (counts, flux per pixel): preserve integral sum. *)

  (* Sentinel value for unseen pixels in HEALPix maps (`-1.6375e30`). *)
  val unseen : real

  (* Maximum supported HEALPix order (`29`, `nside = 2^29`). *)
  val maxOrder : int

  (* ---- Resolution & Pixel Geometry ---- *)

  (* `orderToNside order` returns `2^order` for `0 <= order <= 29`. *)
  val orderToNside : int -> Int64.int

  (* `nsideToOrder nside` returns `SOME order` iff `nside` is a power of two in `[1 .. 2^29]`. *)
  val nsideToOrder : Int64.int -> int option

  (* `nsideToNpix nside` returns `12 * nside^2` as a `Word64.word`. *)
  val nsideToNpix : Int64.int -> Word64.word

  (* `nsideToPixAreaSr nside` returns the exact equal-area pixel solid angle `4*pi / (12 * nside^2)` in steradians. *)
  val nsideToPixAreaSr : Int64.int -> real

  (* `nsideToResolutionRad nside` returns the characteristic angular pixel width `sqrt(pixelArea)` in radians. *)
  val nsideToResolutionRad : Int64.int -> real

  (* ---- Coordinate <-> Pixel & Scheme Conversions ---- *)

  (* `ang2pix (ord, nside) {theta, phi}` maps colatitude `theta in [0, pi]` and longitude `phi` (radians) to pixel index. *)
  val ang2pix : ordering * Int64.int -> {theta : real, phi : real} -> pix

  (* `pix2ang (ord, nside) p` returns pixel center `{theta, phi}` in radians. *)
  val pix2ang : ordering * Int64.int -> pix -> {theta : real, phi : real}

  (* `lonLat2pix (ord, nside) {lon, lat}` maps astronomical `(lon, lat)` angles directly to pixel index. *)
  val lonLat2pix : ordering * Int64.int -> {lon : AstroConst.angle, lat : AstroConst.angle} -> pix

  (* `pix2lonLat (ord, nside) p` returns astronomical pixel center `{lon, lat}`. *)
  val pix2lonLat : ordering * Int64.int -> pix -> {lon : AstroConst.angle, lat : AstroConst.angle}

  (* `vec2pix (ord, nside) v` maps 3D Cartesian direction `v` directly to pixel index. *)
  val vec2pix : ordering * Int64.int -> AstroConst.vec3 -> pix

  (* `pix2vec (ord, nside) p` returns the unit 3D Cartesian vector at the center of pixel `p`. *)
  val pix2vec : ordering * Int64.int -> pix -> AstroConst.vec3

  (* `nest2ring nside p` converts a `Nested` pixel index to `Ring` (requires power-of-two `nside`). *)
  val nest2ring : Int64.int -> pix -> pix

  (* `ring2nest nside p` converts a `Ring` pixel index to `Nested` (requires power-of-two `nside`). *)
  val ring2nest : Int64.int -> pix -> pix

  (* `toUniq (order, nestPix)` encodes `(order, nestPix)` as an IVOA UNIQ integer. *)
  val toUniq : int * pix -> uniq

  (* `fromUniq u` decodes an IVOA UNIQ integer into `(order, nestPix)`. *)
  val fromUniq : uniq -> int * pix

  (* ---- Neighbors, Boundaries, Interpolation & Region Queries ---- *)

  (* `neighbors (ord, nside) p` returns the 8 compass neighbors `[SW, W, NW, N, NE, E, SE, S]` (`NONE` where only 7 exist at polar/equatorial corners). *)
  val neighbors : ordering * Int64.int -> pix -> pix option vector

  (* `boundaries (ord, nside) {pix, step}` returns `4 * step` unit vectors tracing the boundary of pixel `pix`. *)
  val boundaries : ordering * Int64.int -> {pix : pix, step : int} -> AstroConst.vec3 vector

  (* `getInterpWeights (ord, nside) {theta, phi}` returns the 4 surrounding pixel indices and bilinear interpolation weights summing to `1.0`. *)
  val getInterpWeights : ordering * Int64.int -> {theta : real, phi : real} -> (pix * real) vector

  (* `interpolate (ord, nside, map) {theta, phi}` evaluates bilinear interpolation of `map` at `(theta, phi)`. *)
  val interpolate : ordering * Int64.int * real vector -> {theta : real, phi : real} -> real

  (* `queryDisc (ord, nside) {center, radiusRad, inclusive}` returns all pixels whose centers (or overlap if `inclusive`) lie within `radiusRad` of unit vector `center`. *)
  val queryDisc : ordering * Int64.int -> {center : AstroConst.vec3, radiusRad : real, inclusive : bool} -> pix vector

  (* `queryPolygon (ord, nside) {vertices, inclusive}` returns all pixels inside the convex spherical polygon `vertices`. *)
  val queryPolygon : ordering * Int64.int -> {vertices : AstroConst.vec3 vector, inclusive : bool} -> pix vector

  (* `queryStrip (ord, nside) {theta1, theta2, inclusive}` returns all pixels in colatitude band `[theta1, theta2]`. *)
  val queryStrip : ordering * Int64.int -> {theta1 : real, theta2 : real, inclusive : bool} -> pix vector

  (* `udGrade {fromOrd, fromNside, toOrd, toNside, mode} map` upgrades or downgrades resolution and ordering of `map`. *)
  val udGrade : {
    fromOrd : ordering,
    fromNside : Int64.int,
    toOrd : ordering,
    toNside : Int64.int,
    mode : grade_mode
  } -> real vector -> real vector

  (* ---- FITS HEALPix Map I/O ---- *)

  (* Parsed FITS HEALPix map HDU containing one or more columns (e.g. intensity `I` or Stokes `I, Q, U`). *)
  type fits_map = {
    ordering : ordering,
    nside : Int64.int,
    coordsys : string option, (* `"G"` Galactic, `"C"` Celestial/ICRS, `"E"` Ecliptic. *)
    columns : (string * real vector) list
  }

  (* `readFitsMap hdu` decodes a standard FITS HEALPix `BINTABLE` HDU (`IMPLICIT` or `EXPLICIT` indexing). *)
  val readFitsMap : Fits.hdu -> fits_map

  (* `writeFitsMap m` encodes `m` as a standard FITS HEALPix `BINTABLE` HDU with `PIXTYPE=HEALPIX`, `ORDERING`, `NSIDE`, `COORDSYS`. *)
  val writeFitsMap : fits_map -> Fits.hdu

  (* ---- Pure-SML Spherical Harmonic Transforms (SHT) ---- *)

  (* Spherical harmonic coefficients `a_{l,m}` (`0 <= m <= l <= lmax`, triangular packed for real-valued scalar maps). *)
  type alm

  (* `almLmax a` returns the band-limit `lmax` of `a`. *)
  val almLmax : alm -> int

  (* `almGet (a, l, m)` reads complex harmonic coefficient `a_{l,m}` (`0 <= m <= l <= lmax`). *)
  val almGet : alm * int * int -> Complex.t

  (* `almFromFn {lmax} f` builds `alm` by evaluating `f (l, m)` for `0 <= m <= l <= lmax`. *)
  val almFromFn : {lmax : int} -> (int * int -> Complex.t) -> alm

  (* `map2alm {nside, lmax, iter} ringMap` computes spherical harmonic coefficients `a_{l,m}` of a `Ring`-ordered scalar map.

     Uses isolatitude 1D real FFT and associated Legendre recurrences (`iter` Jacobi refinement passes). *)
  val map2alm : {nside : Int64.int, lmax : int, iter : int} -> real vector -> alm

  (* `alm2map {nside} a` synthesizes a `Ring`-ordered HEALPix scalar map from `a`. *)
  val alm2map : {nside : Int64.int} -> alm -> real vector

  (* `alm2cl a` computes the auto angular power spectrum `C_l = (1 / (2l+1)) * sum_{m=-l}^l |a_{l,m}|^2` for `l = 0..lmax`. *)
  val alm2cl : alm -> real vector

  (* `alm2clCross (a, b)` computes the cross angular power spectrum `C_l^{AB}` between `a` and `b`. *)
  val alm2clCross : alm * alm -> real vector

  (* `anafast {nside, lmax, iter} ringMap` computes `C_l` directly from a `Ring`-ordered map. *)
  val anafast : {nside : Int64.int, lmax : int, iter : int} -> real vector -> real vector

  (* `smoothAlm {fwhmRad} a` multiplies each `a_{l,m}` by the Gaussian beam window `exp(-0.5 * l*(l+1) * sigma^2)`. *)
  val smoothAlm : {fwhmRad : real} -> alm -> alm

  (* `smoothMap {nside, lmax, fwhmRad, iter} ringMap` applies Gaussian beam smoothing on the sphere. *)
  val smoothMap : {nside : Int64.int, lmax : int, fwhmRad : real, iter : int} -> real vector -> real vector

  (* `synfast {nside, cl, fwhmRadOpt} rng` synthesizes an isotropic Gaussian random sky realization from power spectrum `cl` using `lib/random`. *)
  val synfast : {nside : Int64.int, cl : real vector, fwhmRadOpt : real option} -> Random.gen -> real vector * Random.gen
end
