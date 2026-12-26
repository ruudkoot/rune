(* Blind geometric-asterism astronomical plate solving: Lang et al. (2010)
   4-star quad hash index builder, Groth (1986) 3-star triangle similarity
   fallback, Bayesian log-odds verification, and iterative `TAN` + `SIP`
   WCS fitting. (FITS/index persistence codecs live in `AstroIo`.)

   Area: Science and engineering *)
signature ASTRO_SOLVE =
sig
  (* ---- Types ---- *)

  (* Reference star catalog entry used to build a quad/triangle asterism index. *)
  type catalog_star = {
    id : Int64.int,
    raDeg : real,
    decDeg : real,
    mag : real
  }

  (* Detected image star centroid and brightness used as plate-solve input. *)
  type image_star = {
    x : real,
    y : real,
    flux : real
  }

  (* Loaded multi-scale geometric-asterism star index (either Rune native FITS-BINTABLE quad index or upstream astrometry.net `index-*.fits`). *)
  type quad_index

  (* Metadata summary of an indexed star-quad database. *)
  type index_info = {
    name : string,
    format : string,        (* `"rune-quad-v1"` or `"astrometry.net"`. *)
    healpixNside : int,
    scaleLoArcmin : real,
    scaleHiArcmin : real,
    starCount : int,
    quadCount : int
  }

  (* Precomputed 4-star quad record stored in a `quad_index`. *)
  type raw_quad = {
    iA : int, iB : int, iC : int, iD : int,
    c0 : real, c1 : real, c2 : real, c3 : real,
    scaleRad : real,
    mx : real, my : real, mz : real
  }

  (* Configuration for building a Rune multi-scale HEALPix 4-star quad index from a star catalog. *)
  type build_config = {
    name : string,
    healpixNside : int,
    scaleLoArcmin : real,
    scaleHiArcmin : real,
    maxStarsPerCell : int,
    maxQuadsPerCell : int,
    limits : AstroError.limits
  }

  (* Configuration for blind plate solving (`solve`). *)
  type solve_config = {
    imageWidth : int,
    imageHeight : int,
    scaleLoArcsecPix : real option, (* Optional lower bound on pixel scale (arcsec/pixel). *)
    scaleHiArcsecPix : real option, (* Optional upper bound on pixel scale (arcsec/pixel). *)
    centerHintOpt : {center : AstroFrame.sky_coord, radius : AstroConst.angle} option,
    sipOrder : int option,          (* Fit `SIP` distortion of order `2..4` after initial `TAN` lock. *)
    matchTolPix : real,             (* Pixel match tolerance for verification (default `2.5`). *)
    logOddsThreshold : real,        (* Minimum Bayesian log-odds to accept solution (default `20.0`). *)
    maxImageStars : int,            (* Brightest detected stars considered (default `120`). *)
    enableTriangleFallback : bool,  (* Fall back to Groth (1986) 3-star triangles on sparse fields. *)
    limits : AstroError.limits
  }

  (* Matched pair of image star and reference catalog star from a verified plate solve. *)
  type star_match = {
    imageIdx : int,
    catalogStar : catalog_star,
    predictedX : real,
    predictedY : real,
    residPix : real
  }

  (* Verified blind plate-solve solution. *)
  type solve_result = {
    wcs : Wcs.t,
    logOdds : real,
    pixelScaleArcsec : real,
    parityFlipped : bool,
    rmsArcsec : real,
    matchedStars : star_match vector
  }

  (* ---- Index Building & Inspection ---- *)

  (* `buildIndex cfg stars` builds a HEALPix-tiled 4-star geometric-hash quad index from catalog `stars`. *)
  val buildIndex : build_config -> catalog_star vector -> quad_index

  (* `indexInfo idx` returns scale range, HEALPix resolution, star count, and quad count of `idx`. *)
  val indexInfo : quad_index -> index_info

  (* `indexStars idx` returns the reference catalog star vector stored in `idx`. *)
  val indexStars : quad_index -> catalog_star vector

  (* `indexQuads idx` returns the indexed 4-star quad records stored in `idx`. *)
  val indexQuads : quad_index -> raw_quad vector

  (* `fromRawIndex {info, stars, quads}` constructs a searchable `quad_index` (rebuilding internal spatial KD-trees) from decoded stars and quads. *)
  val fromRawIndex : {
    info : index_info,
    stars : catalog_star vector,
    quads : raw_quad vector
  } -> quad_index

  (* `makeSkyQuadCode {ux, uy, uz, s0, s1, s2, s3, scaleLoRad, scaleHiRad}` computes a canonical 4-star sky quad code if non-degenerate and within scale bounds. *)
  val makeSkyQuadCode : {
    ux : real vector,
    uy : real vector,
    uz : real vector,
    s0 : int, s1 : int, s2 : int, s3 : int,
    scaleLoRad : real,
    scaleHiRad : real
  } -> raw_quad option

  (* ---- Solving ---- *)

  (* `defaultSolveConfig {imageWidth, imageHeight}` returns the default blind plate-solve configuration for an image of size `(imageWidth, imageHeight)`. *)
  val defaultSolveConfig : {imageWidth : int, imageHeight : int} -> solve_config

  (* `solve cfg {indexes, stars, rng}` solves image star centroids against one or more multi-scale `indexes`, returning `SOME result` on verified lock. *)
  val solve : solve_config -> {
    indexes : quad_index list,
    stars : image_star vector,
    rng : Random.gen
  } -> solve_result option * Random.gen

  (* `solveFromPhotSources cfg {indexes, sources, rng}` solves directly from `AstroPhot.source vector` detections. *)
  val solveFromPhotSources : solve_config -> {
    indexes : quad_index list,
    sources : AstroPhot.source vector,
    rng : Random.gen
  } -> solve_result option * Random.gen

  (* `solveTriangleInMemory cfg {catalog, stars}` performs Groth (1986) 3-star triangle matching in memory.

     Matches `stars` directly against reference `catalog` without building a persistent quad index. *)
  val solveTriangleInMemory : solve_config -> {
    catalog : catalog_star vector,
    stars : image_star vector
  } -> solve_result option
end
