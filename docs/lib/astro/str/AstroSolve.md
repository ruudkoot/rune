# structure AstroSolve

[Astronomy and astrophysics](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **AstroSolve**

|  |  |
| --- | --- |
| Signature | [`ASTRO_SOLVE`](../sig/ASTRO_SOLVE.md) |
| Status | required |
| Members | 18 |
| Tests | not listed |
| Source | [lib/astro/astro\_solve.sml](../../../../lib/astro/astro_solve.sml) |

## Synopsis

```sml
structure AstroSolve :> ASTRO_SOLVE
```

Blind geometric-asterism astronomical plate solving: Lang et al. (2010)
4-star quad hash index builder &amp; FITS-BINTABLE codec, Groth (1986) 3-star
triangle similarity fallback, read-only upstream astrometry.net FITS index
loader (`index-41xx`/`index-52xx`), Bayesian log-odds verification, and
iterative `TAN` \+ `SIP` WCS fitting.

## Members

What each means is on [`ASTRO_SOLVE`](../sig/ASTRO_SOLVE.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`build_config`](../sig/ASTRO_SOLVE.md#type-build_config) | `{healpixNside : int, limits : {maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int}, maxQuadsPerCell : int, maxStarsPerCell : int, name : string, scaleHiArcmin : real, scaleLoArcmin : real}` |
| type | [`catalog_star`](../sig/ASTRO_SOLVE.md#type-catalog_star) | `{decDeg : real, id : Int64.int, mag : real, raDeg : real}` |
| type | [`image_star`](../sig/ASTRO_SOLVE.md#type-image_star) | `{flux : real, x : real, y : real}` |
| type | [`index_info`](../sig/ASTRO_SOLVE.md#type-index_info) | `{format : string, healpixNside : int, name : string, quadCount : int, scaleHiArcmin : real, scaleLoArcmin : real, starCount : int}` |
| type | [`quad_index`](../sig/ASTRO_SOLVE.md#type-quad_index) | *a type of its own* |
| type | [`solve_config`](../sig/ASTRO_SOLVE.md#type-solve_config) | `{centerHintOpt : {center : {distancePc : real option, frame : AstroFrame.frame, lat : AstroConst.angle, lon : AstroConst.angle}, radius : AstroConst.angle} option, enableTriangleFallback : bool, imageHeight : int, imageWidth : int, limits : {maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int}, logOddsThreshold : real, matchTolPix : real, maxImageStars : int, scaleHiArcsecPix : real option, scaleLoArcsecPix : real option, sipOrder : int option}` |
| type | [`solve_result`](../sig/ASTRO_SOLVE.md#type-solve_result) | `{logOdds : real, matchedStars : star_match vector, parityFlipped : bool, pixelScaleArcsec : real, rmsArcsec : real, wcs : Wcs.t}` |
| type | [`star_match`](../sig/ASTRO_SOLVE.md#type-star_match) | `{catalogStar : catalog_star, imageIdx : int, predictedX : real, predictedY : real, residPix : real}` |
| val | [`buildIndex`](../sig/ASTRO_SOLVE.md#val-buildindex) | `build_config -> catalog_star vector -> quad_index` |
| val | [`catalogFromFitsTable`](../sig/ASTRO_SOLVE.md#val-catalogfromfitstable) | `{decCol : string, idColOpt : string option, magCol : string, raCol : string, table : FitsTable.t} -> catalog_star vector` |
| val | [`defaultSolveConfig`](../sig/ASTRO_SOLVE.md#val-defaultsolveconfig) | `{imageHeight : int, imageWidth : int} -> solve_config` |
| val | [`indexInfo`](../sig/ASTRO_SOLVE.md#val-indexinfo) | `quad_index -> index_info` |
| val | [`readAstrometryNetIndex`](../sig/ASTRO_SOLVE.md#val-readastrometrynetindex) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> ByteSource.source -> quad_index` |
| val | [`readIndex`](../sig/ASTRO_SOLVE.md#val-readindex) | `{maxAxes : int, maxElements : IntInf.int, maxFileBytes : IntInf.int, maxHdus : int, maxHeaderCards : int, maxHeapBytes : IntInf.int, maxMocRanges : int, maxSources : int, maxSpkSegments : int, maxTableCols : int, maxTableRows : int, maxTileBytes : int, maxXmlDepth : int} -> ByteSource.source -> quad_index` |
| val | [`solve`](../sig/ASTRO_SOLVE.md#val-solve) | `solve_config -> {indexes : quad_index list, rng : Random.gen, stars : image_star vector} -> solve_result option * Random.gen` |
| val | [`solveFromPhotSources`](../sig/ASTRO_SOLVE.md#val-solvefromphotsources) | `solve_config -> {indexes : quad_index list, rng : Random.gen, sources : {flags : Word32.word, flux : real, fwhm : real, id : int, kronRadius : real, npix : int, peak : real, roundness : real, semiMajor : real, semiMinor : real, sharpness : real, thetaRad : real, x : real, y : real} vector} -> solve_result option * Random.gen` |
| val | [`solveTriangleInMemory`](../sig/ASTRO_SOLVE.md#val-solvetriangleinmemory) | `solve_config -> {catalog : catalog_star vector, stars : image_star vector} -> solve_result option` |
| val | [`writeIndex`](../sig/ASTRO_SOLVE.md#val-writeindex) | `quad_index * ByteSink.sink -> unit` |

---

<sub>Generated by runedoc from lib/astro/astro\_solve.sml; do not edit.</sub>
