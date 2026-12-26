# signature ASTRO_SOLVE

[Astronomy and astrophysics (core)](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_SOLVE**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 19 of 19 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_solve\_sig.sml](../../../../lib/astro/astro_solve_sig.sml) |

## Synopsis

```sml
signature ASTRO_SOLVE
structure AstroSolve :> ASTRO_SOLVE
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroSolve`](../str/AstroSolve.md) | Blind geometric-asterism astronomical plate solving: Lang et al. (2010) 4-star quad hash index builder &amp; FITS-BINTABLE codec, Groth (1986) 3-star triangle similarity fallback, read-only upstream astrometry.net FITS index loader (`index-41xx`/`index-52xx`), Bayesian log-odds verification, and iterative `TAN` \+ `SIP` WCS fitting. | [lib/astro/astro\_solve.sml](../../../../lib/astro/astro_solve.sml) |

Blind geometric-asterism astronomical plate solving: Lang et al. (2010)
4-star quad hash index builder, Groth (1986) 3-star triangle similarity
fallback, Bayesian log-odds verification, and iterative `TAN` \+ `SIP`
WCS fitting. (FITS/index persistence codecs live in `AstroIo`.)

## Contents

[Types](#types) &middot;
[Index Building &amp; Inspection](#index-building--inspection) &middot;
[Solving](#solving)

## Interface

<pre>
signature ASTRO_SOLVE =
sig
  type <a href="#type-catalog_star">catalog_star</a> = {
    <a href="#fld-catalog_star.id">id</a> : Int64.int,
    <a href="#fld-catalog_star.radeg">raDeg</a> : real,
    <a href="#fld-catalog_star.decdeg">decDeg</a> : real,
    <a href="#fld-catalog_star.mag">mag</a> : real
  }
  type <a href="#type-image_star">image_star</a> = {
    <a href="#fld-image_star.x">x</a> : real,
    <a href="#fld-image_star.y">y</a> : real,
    <a href="#fld-image_star.flux">flux</a> : real
  }
  type <a href="#type-quad_index">quad_index</a>
  type <a href="#type-index_info">index_info</a> = {
    <a href="#fld-index_info.name">name</a> : string,
    <a href="#fld-index_info.format">format</a> : string,
    <a href="#fld-index_info.healpixnside">healpixNside</a> : int,
    <a href="#fld-index_info.scaleloarcmin">scaleLoArcmin</a> : real,
    <a href="#fld-index_info.scalehiarcmin">scaleHiArcmin</a> : real,
    <a href="#fld-index_info.starcount">starCount</a> : int,
    <a href="#fld-index_info.quadcount">quadCount</a> : int
  }
  type <a href="#type-raw_quad">raw_quad</a> = {
    <a href="#fld-raw_quad.ia">iA</a> : int, <a href="#fld-raw_quad.ib">iB</a> : int, <a href="#fld-raw_quad.ic">iC</a> : int, <a href="#fld-raw_quad.id">iD</a> : int,
    <a href="#fld-raw_quad.c0">c0</a> : real, <a href="#fld-raw_quad.c1">c1</a> : real, <a href="#fld-raw_quad.c2">c2</a> : real, <a href="#fld-raw_quad.c3">c3</a> : real,
    <a href="#fld-raw_quad.scalerad">scaleRad</a> : real,
    <a href="#fld-raw_quad.mx">mx</a> : real, <a href="#fld-raw_quad.my">my</a> : real, <a href="#fld-raw_quad.mz">mz</a> : real
  }
  type <a href="#type-build_config">build_config</a> = {
    <a href="#fld-build_config.name">name</a> : string,
    <a href="#fld-build_config.healpixnside">healpixNside</a> : int,
    <a href="#fld-build_config.scaleloarcmin">scaleLoArcmin</a> : real,
    <a href="#fld-build_config.scalehiarcmin">scaleHiArcmin</a> : real,
    <a href="#fld-build_config.maxstarspercell">maxStarsPerCell</a> : int,
    <a href="#fld-build_config.maxquadspercell">maxQuadsPerCell</a> : int,
    <a href="#fld-build_config.limits">limits</a> : AstroError.limits
  }
  type <a href="#type-solve_config">solve_config</a> = {
    <a href="#fld-solve_config.imagewidth">imageWidth</a> : int,
    <a href="#fld-solve_config.imageheight">imageHeight</a> : int,
    <a href="#fld-solve_config.scaleloarcsecpix">scaleLoArcsecPix</a> : real option,
    <a href="#fld-solve_config.scalehiarcsecpix">scaleHiArcsecPix</a> : real option,
    <a href="#fld-solve_config.centerhintopt">centerHintOpt</a> : {center : AstroFrame.sky_coord, radius : AstroConst.angle} option,
    <a href="#fld-solve_config.siporder">sipOrder</a> : int option,
    <a href="#fld-solve_config.matchtolpix">matchTolPix</a> : real,
    <a href="#fld-solve_config.logoddsthreshold">logOddsThreshold</a> : real,
    <a href="#fld-solve_config.maximagestars">maxImageStars</a> : int,
    <a href="#fld-solve_config.enabletrianglefallback">enableTriangleFallback</a> : bool,
    <a href="#fld-solve_config.limits">limits</a> : AstroError.limits
  }
  type <a href="#type-star_match">star_match</a> = {
    <a href="#fld-star_match.imageidx">imageIdx</a> : int,
    <a href="#fld-star_match.catalogstar">catalogStar</a> : catalog_star,
    <a href="#fld-star_match.predictedx">predictedX</a> : real,
    <a href="#fld-star_match.predictedy">predictedY</a> : real,
    <a href="#fld-star_match.residpix">residPix</a> : real
  }
  type <a href="#type-solve_result">solve_result</a> = {
    <a href="#fld-solve_result.wcs">wcs</a> : Wcs.t,
    <a href="#fld-solve_result.logodds">logOdds</a> : real,
    <a href="#fld-solve_result.pixelscalearcsec">pixelScaleArcsec</a> : real,
    <a href="#fld-solve_result.parityflipped">parityFlipped</a> : bool,
    <a href="#fld-solve_result.rmsarcsec">rmsArcsec</a> : real,
    <a href="#fld-solve_result.matchedstars">matchedStars</a> : star_match vector
  }
  val <a href="#val-buildindex">buildIndex</a> : build_config -&gt; catalog_star vector -&gt; quad_index
  val <a href="#val-indexinfo">indexInfo</a> : quad_index -&gt; index_info
  val <a href="#val-indexstars">indexStars</a> : quad_index -&gt; catalog_star vector
  val <a href="#val-indexquads">indexQuads</a> : quad_index -&gt; raw_quad vector
  val <a href="#val-fromrawindex">fromRawIndex</a> : {
    <a href="#fld-fromrawindex.info">info</a> : index_info,
    <a href="#fld-fromrawindex.stars">stars</a> : catalog_star vector,
    <a href="#fld-fromrawindex.quads">quads</a> : raw_quad vector
  } -&gt; quad_index
  val <a href="#val-makeskyquadcode">makeSkyQuadCode</a> : {
    <a href="#fld-makeskyquadcode.ux">ux</a> : real vector,
    <a href="#fld-makeskyquadcode.uy">uy</a> : real vector,
    <a href="#fld-makeskyquadcode.uz">uz</a> : real vector,
    <a href="#fld-makeskyquadcode.s0">s0</a> : int, <a href="#fld-makeskyquadcode.s1">s1</a> : int, <a href="#fld-makeskyquadcode.s2">s2</a> : int, <a href="#fld-makeskyquadcode.s3">s3</a> : int,
    <a href="#fld-makeskyquadcode.scalelorad">scaleLoRad</a> : real,
    <a href="#fld-makeskyquadcode.scalehirad">scaleHiRad</a> : real
  } -&gt; raw_quad option
  val <a href="#val-defaultsolveconfig">defaultSolveConfig</a> : {<a href="#fld-defaultsolveconfig.imagewidth">imageWidth</a> : int, <a href="#fld-defaultsolveconfig.imageheight">imageHeight</a> : int} -&gt; solve_config
  val <a href="#val-solve">solve</a> : solve_config -&gt; {
    <a href="#fld-solve.indexes">indexes</a> : quad_index list,
    <a href="#fld-solve.stars">stars</a> : image_star vector,
    <a href="#fld-solve.rng">rng</a> : Random.gen
  } -&gt; solve_result option * Random.gen
  val <a href="#val-solvefromphotsources">solveFromPhotSources</a> : solve_config -&gt; {
    <a href="#fld-solvefromphotsources.indexes">indexes</a> : quad_index list,
    <a href="#fld-solvefromphotsources.sources">sources</a> : AstroPhot.source vector,
    <a href="#fld-solvefromphotsources.rng">rng</a> : Random.gen
  } -&gt; solve_result option * Random.gen
  val <a href="#val-solvetriangleinmemory">solveTriangleInMemory</a> : solve_config -&gt; {
    <a href="#fld-solvetriangleinmemory.catalog">catalog</a> : catalog_star vector,
    <a href="#fld-solvetriangleinmemory.stars">stars</a> : image_star vector
  } -&gt; solve_result option
end
</pre>

## Types

### <a name="type-catalog_star"></a>`catalog_star`

```sml
type catalog_star = {
  id : Int64.int,
  raDeg : real,
  decDeg : real,
  mag : real
}
```

Reference star catalog entry used to build a quad/triangle asterism index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-catalog_star.id"></a>`id` | `Int64.int` |  |
| <a name="fld-catalog_star.radeg"></a>`raDeg` | `real` |  |
| <a name="fld-catalog_star.decdeg"></a>`decDeg` | `real` |  |
| <a name="fld-catalog_star.mag"></a>`mag` | `real` |  |

### <a name="type-image_star"></a>`image_star`

```sml
type image_star = {
  x : real,
  y : real,
  flux : real
}
```

Detected image star centroid and brightness used as plate-solve input.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-image_star.x"></a>`x` | `real` |  |
| <a name="fld-image_star.y"></a>`y` | `real` |  |
| <a name="fld-image_star.flux"></a>`flux` | `real` |  |

### <a name="type-quad_index"></a>`quad_index`

```sml
type quad_index
```

Loaded multi-scale geometric-asterism star index (either Rune native FITS-BINTABLE quad index or upstream astrometry.net `index-*.fits`).

### <a name="type-index_info"></a>`index_info`

```sml
type index_info = {
  name : string,
  format : string,
  healpixNside : int,
  scaleLoArcmin : real,
  scaleHiArcmin : real,
  starCount : int,
  quadCount : int
}
```

Metadata summary of an indexed star-quad database.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-index_info.name"></a>`name` | `string` |  |
| <a name="fld-index_info.format"></a>`format` | `string` | `"rune-quad-v1"` or `"astrometry.net"`. |
| <a name="fld-index_info.healpixnside"></a>`healpixNside` | `int` |  |
| <a name="fld-index_info.scaleloarcmin"></a>`scaleLoArcmin` | `real` |  |
| <a name="fld-index_info.scalehiarcmin"></a>`scaleHiArcmin` | `real` |  |
| <a name="fld-index_info.starcount"></a>`starCount` | `int` |  |
| <a name="fld-index_info.quadcount"></a>`quadCount` | `int` |  |

### <a name="type-raw_quad"></a>`raw_quad`

```sml
type raw_quad = {
  iA : int, iB : int, iC : int, iD : int,
  c0 : real, c1 : real, c2 : real, c3 : real,
  scaleRad : real,
  mx : real, my : real, mz : real
}
```

Precomputed 4-star quad record stored in a [`quad_index`](#type-quad_index).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_quad.ia"></a>`iA` | `int` |  |
| <a name="fld-raw_quad.ib"></a>`iB` | `int` |  |
| <a name="fld-raw_quad.ic"></a>`iC` | `int` |  |
| <a name="fld-raw_quad.id"></a>`iD` | `int` |  |
| <a name="fld-raw_quad.c0"></a>`c0` | `real` |  |
| <a name="fld-raw_quad.c1"></a>`c1` | `real` |  |
| <a name="fld-raw_quad.c2"></a>`c2` | `real` |  |
| <a name="fld-raw_quad.c3"></a>`c3` | `real` |  |
| <a name="fld-raw_quad.scalerad"></a>`scaleRad` | `real` |  |
| <a name="fld-raw_quad.mx"></a>`mx` | `real` |  |
| <a name="fld-raw_quad.my"></a>`my` | `real` |  |
| <a name="fld-raw_quad.mz"></a>`mz` | `real` |  |

### <a name="type-build_config"></a>`build_config`

```sml
type build_config = {
  name : string,
  healpixNside : int,
  scaleLoArcmin : real,
  scaleHiArcmin : real,
  maxStarsPerCell : int,
  maxQuadsPerCell : int,
  limits : AstroError.limits
}
```

Configuration for building a Rune multi-scale HEALPix 4-star quad index from a star catalog.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-build_config.name"></a>`name` | `string` |  |
| <a name="fld-build_config.healpixnside"></a>`healpixNside` | `int` |  |
| <a name="fld-build_config.scaleloarcmin"></a>`scaleLoArcmin` | `real` |  |
| <a name="fld-build_config.scalehiarcmin"></a>`scaleHiArcmin` | `real` |  |
| <a name="fld-build_config.maxstarspercell"></a>`maxStarsPerCell` | `int` |  |
| <a name="fld-build_config.maxquadspercell"></a>`maxQuadsPerCell` | `int` |  |
| <a name="fld-build_config.limits"></a>`limits` | `AstroError.limits` |  |

### <a name="type-solve_config"></a>`solve_config`

```sml
type solve_config = {
  imageWidth : int,
  imageHeight : int,
  scaleLoArcsecPix : real option,
  scaleHiArcsecPix : real option,
  centerHintOpt : {center : AstroFrame.sky_coord, radius : AstroConst.angle} option,
  sipOrder : int option,
  matchTolPix : real,
  logOddsThreshold : real,
  maxImageStars : int,
  enableTriangleFallback : bool,
  limits : AstroError.limits
}
```

Configuration for blind plate solving ([`solve`](#val-solve)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solve_config.imagewidth"></a>`imageWidth` | `int` |  |
| <a name="fld-solve_config.imageheight"></a>`imageHeight` | `int` |  |
| <a name="fld-solve_config.scaleloarcsecpix"></a>`scaleLoArcsecPix` | `real option` | Optional lower bound on pixel scale (arcsec/pixel). |
| <a name="fld-solve_config.scalehiarcsecpix"></a>`scaleHiArcsecPix` | `real option` | Optional upper bound on pixel scale (arcsec/pixel). |
| <a name="fld-solve_config.centerhintopt"></a>`centerHintOpt` | `{center : AstroFrame.sky_coord, radius : AstroConst.angle} option` |  |
| <a name="fld-solve_config.siporder"></a>`sipOrder` | `int option` | Fit `SIP` distortion of order `2..4` after initial `TAN` lock. |
| <a name="fld-solve_config.matchtolpix"></a>`matchTolPix` | `real` | Pixel match tolerance for verification (default `2.5`). |
| <a name="fld-solve_config.logoddsthreshold"></a>`logOddsThreshold` | `real` | Minimum Bayesian log-odds to accept solution (default `20.0`). |
| <a name="fld-solve_config.maximagestars"></a>`maxImageStars` | `int` | Brightest detected stars considered (default `120`). |
| <a name="fld-solve_config.enabletrianglefallback"></a>`enableTriangleFallback` | `bool` | Fall back to Groth (1986) 3-star triangles on sparse fields. |
| <a name="fld-solve_config.limits"></a>`limits` | `AstroError.limits` |  |

### <a name="type-star_match"></a>`star_match`

```sml
type star_match = {
  imageIdx : int,
  catalogStar : catalog_star,
  predictedX : real,
  predictedY : real,
  residPix : real
}
```

Matched pair of image star and reference catalog star from a verified plate solve.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-star_match.imageidx"></a>`imageIdx` | `int` |  |
| <a name="fld-star_match.catalogstar"></a>`catalogStar` | `catalog_star` |  |
| <a name="fld-star_match.predictedx"></a>`predictedX` | `real` |  |
| <a name="fld-star_match.predictedy"></a>`predictedY` | `real` |  |
| <a name="fld-star_match.residpix"></a>`residPix` | `real` |  |

### <a name="type-solve_result"></a>`solve_result`

```sml
type solve_result = {
  wcs : Wcs.t,
  logOdds : real,
  pixelScaleArcsec : real,
  parityFlipped : bool,
  rmsArcsec : real,
  matchedStars : star_match vector
}
```

Verified blind plate-solve solution.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solve_result.wcs"></a>`wcs` | `Wcs.t` |  |
| <a name="fld-solve_result.logodds"></a>`logOdds` | `real` |  |
| <a name="fld-solve_result.pixelscalearcsec"></a>`pixelScaleArcsec` | `real` |  |
| <a name="fld-solve_result.parityflipped"></a>`parityFlipped` | `bool` |  |
| <a name="fld-solve_result.rmsarcsec"></a>`rmsArcsec` | `real` |  |
| <a name="fld-solve_result.matchedstars"></a>`matchedStars` | `star_match vector` |  |

## Index Building &amp; Inspection

### <a name="val-buildindex"></a>`buildIndex`

```sml
val buildIndex : build_config -> catalog_star vector -> quad_index
```

`buildIndex cfg stars` builds a HEALPix-tiled 4-star geometric-hash quad index from catalog `stars`.

### <a name="val-indexinfo"></a>`indexInfo`

```sml
val indexInfo : quad_index -> index_info
```

`indexInfo idx` returns scale range, HEALPix resolution, star count, and quad count of `idx`.

### <a name="val-indexstars"></a>`indexStars`

```sml
val indexStars : quad_index -> catalog_star vector
```

`indexStars idx` returns the reference catalog star vector stored in `idx`.

### <a name="val-indexquads"></a>`indexQuads`

```sml
val indexQuads : quad_index -> raw_quad vector
```

`indexQuads idx` returns the indexed 4-star quad records stored in `idx`.

### <a name="val-fromrawindex"></a>`fromRawIndex`

```sml
val fromRawIndex : {
  info : index_info,
  stars : catalog_star vector,
  quads : raw_quad vector
} -> quad_index
```

`fromRawIndex {info, stars, quads}` constructs a searchable [`quad_index`](#type-quad_index) (rebuilding internal spatial KD-trees) from decoded stars and quads.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrawindex.info"></a>`info` | `index_info` |  |
| <a name="fld-fromrawindex.stars"></a>`stars` | `catalog_star vector` |  |
| <a name="fld-fromrawindex.quads"></a>`quads` | `raw_quad vector` |  |

### <a name="val-makeskyquadcode"></a>`makeSkyQuadCode`

```sml
val makeSkyQuadCode : {
  ux : real vector,
  uy : real vector,
  uz : real vector,
  s0 : int, s1 : int, s2 : int, s3 : int,
  scaleLoRad : real,
  scaleHiRad : real
} -> raw_quad option
```

`makeSkyQuadCode {ux, uy, uz, s0, s1, s2, s3, scaleLoRad, scaleHiRad}` computes a canonical 4-star sky quad code if non-degenerate and within scale bounds.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeskyquadcode.ux"></a>`ux` | `real vector` |  |
| <a name="fld-makeskyquadcode.uy"></a>`uy` | `real vector` |  |
| <a name="fld-makeskyquadcode.uz"></a>`uz` | `real vector` |  |
| <a name="fld-makeskyquadcode.s0"></a>`s0` | `int` |  |
| <a name="fld-makeskyquadcode.s1"></a>`s1` | `int` |  |
| <a name="fld-makeskyquadcode.s2"></a>`s2` | `int` |  |
| <a name="fld-makeskyquadcode.s3"></a>`s3` | `int` |  |
| <a name="fld-makeskyquadcode.scalelorad"></a>`scaleLoRad` | `real` |  |
| <a name="fld-makeskyquadcode.scalehirad"></a>`scaleHiRad` | `real` |  |

## Solving

### <a name="val-defaultsolveconfig"></a>`defaultSolveConfig`

```sml
val defaultSolveConfig : {imageWidth : int, imageHeight : int} -> solve_config
```

`defaultSolveConfig {imageWidth, imageHeight}` returns the default blind plate-solve configuration for an image of size `(imageWidth, imageHeight)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-defaultsolveconfig.imagewidth"></a>`imageWidth` | `int` |  |
| <a name="fld-defaultsolveconfig.imageheight"></a>`imageHeight` | `int` |  |

### <a name="val-solve"></a>`solve`

```sml
val solve : solve_config -> {
  indexes : quad_index list,
  stars : image_star vector,
  rng : Random.gen
} -> solve_result option * Random.gen
```

`solve cfg {indexes, stars, rng}` solves image star centroids against one or more multi-scale `indexes`, returning `SOME result` on verified lock.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solve.indexes"></a>`indexes` | `quad_index list` |  |
| <a name="fld-solve.stars"></a>`stars` | `image_star vector` |  |
| <a name="fld-solve.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-solvefromphotsources"></a>`solveFromPhotSources`

```sml
val solveFromPhotSources : solve_config -> {
  indexes : quad_index list,
  sources : AstroPhot.source vector,
  rng : Random.gen
} -> solve_result option * Random.gen
```

`solveFromPhotSources cfg {indexes, sources, rng}` solves directly from `AstroPhot.source vector` detections.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvefromphotsources.indexes"></a>`indexes` | `quad_index list` |  |
| <a name="fld-solvefromphotsources.sources"></a>`sources` | `AstroPhot.source vector` |  |
| <a name="fld-solvefromphotsources.rng"></a>`rng` | `Random.gen` |  |

### <a name="val-solvetriangleinmemory"></a>`solveTriangleInMemory`

```sml
val solveTriangleInMemory : solve_config -> {
  catalog : catalog_star vector,
  stars : image_star vector
} -> solve_result option
```

`solveTriangleInMemory cfg {catalog, stars}` performs Groth (1986) 3-star triangle matching in memory.

Matches `stars` directly against reference `catalog` without building a persistent quad index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-solvetriangleinmemory.catalog"></a>`catalog` | `catalog_star vector` |  |
| <a name="fld-solvetriangleinmemory.stars"></a>`stars` | `image_star vector` |  |

---

<sub>Generated by runedoc from lib/astro/astro\_solve\_sig.sml; do not edit.</sub>
