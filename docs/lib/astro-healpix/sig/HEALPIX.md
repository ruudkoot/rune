# signature HEALPIX

[Astronomy and astrophysics HEALPix &amp; SHT](../README.md) &rsaquo; Science and engineering &rsaquo; **HEALPIX**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 44 of 44 entries documented |
| Tests | not listed |
| Source | [lib/astro/healpix/healpix\_sig.sml](../../../../lib/astro/healpix/healpix_sig.sml) |

## Synopsis

```sml
signature HEALPIX
structure Healpix :> HEALPIX
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Healpix`](../str/Healpix.md) | Complete Gorski et al. (2005) HEALPix spherical pixelization (`RING` and `NESTED` up to `Nside = 2^29` in exact 64-bit integer arithmetic), region queries, bilinear interpolation, FITS HEALPix map I/O, and pure-SML Spherical Harmonic Transforms ([`map2alm`](#val-map2alm), [`alm2map`](#val-alm2map), [`anafast`](#val-anafast), [`smoothMap`](#val-smoothmap), [`synfast`](#val-synfast)). | [lib/astro/healpix/healpix.sml](../../../../lib/astro/healpix/healpix.sml) |

Complete Gorski et al. (2005) HEALPix spherical pixelization (`RING` and
`NESTED` up to `Nside = 2^29` in exact 64-bit integer arithmetic), region
queries, bilinear interpolation, FITS HEALPix map I/O, and pure-SML
Spherical Harmonic Transforms ([`map2alm`](#val-map2alm), [`alm2map`](#val-alm2map), [`anafast`](#val-anafast), [`smoothMap`](#val-smoothmap),
[`synfast`](#val-synfast)).

## Contents

[Types](#types) &middot;
[Resolution &amp; Pixel Geometry](#resolution--pixel-geometry) &middot;
[Coordinate \<-\> Pixel &amp; Scheme Conversions](#coordinate---pixel--scheme-conversions) &middot;
[Neighbors, Boundaries, Interpolation &amp; Region Queries](#neighbors-boundaries-interpolation--region-queries) &middot;
[FITS HEALPix Map I/O](#fits-healpix-map-io) &middot;
[Pure-SML Spherical Harmonic Transforms (SHT)](#pure-sml-spherical-harmonic-transforms-sht)

## Interface

<pre>
signature HEALPIX =
sig
  datatype <a href="#type-ordering">ordering</a> = <a href="#con-ring">Ring</a> | <a href="#con-nested">Nested</a>
  type <a href="#type-pix">pix</a> = Word64.word
  type <a href="#type-uniq">uniq</a> = Word64.word
  datatype <a href="#type-grade_mode">grade_mode</a> =
      <a href="#con-grademean">GradeMean</a>
    | <a href="#con-gradesum">GradeSum</a>
  val <a href="#val-unseen">unseen</a> : real
  val <a href="#val-maxorder">maxOrder</a> : int
  val <a href="#val-ordertonside">orderToNside</a> : int -&gt; Int64.int
  val <a href="#val-nsidetoorder">nsideToOrder</a> : Int64.int -&gt; int option
  val <a href="#val-nsidetonpix">nsideToNpix</a> : Int64.int -&gt; Word64.word
  val <a href="#val-nsidetopixareasr">nsideToPixAreaSr</a> : Int64.int -&gt; real
  val <a href="#val-nsidetoresolutionrad">nsideToResolutionRad</a> : Int64.int -&gt; real
  val <a href="#val-ang2pix">ang2pix</a> : ordering * Int64.int -&gt; {<a href="#fld-ang2pix.theta">theta</a> : real, <a href="#fld-ang2pix.phi">phi</a> : real} -&gt; pix
  val <a href="#val-pix2ang">pix2ang</a> : ordering * Int64.int -&gt; pix -&gt; {<a href="#fld-pix2ang.theta">theta</a> : real, <a href="#fld-pix2ang.phi">phi</a> : real}
  val <a href="#val-lonlat2pix">lonLat2pix</a> : ordering * Int64.int -&gt; {<a href="#fld-lonlat2pix.lon">lon</a> : AstroConst.angle, <a href="#fld-lonlat2pix.lat">lat</a> : AstroConst.angle} -&gt; pix
  val <a href="#val-pix2lonlat">pix2lonLat</a> : ordering * Int64.int -&gt; pix -&gt; {<a href="#fld-pix2lonlat.lon">lon</a> : AstroConst.angle, <a href="#fld-pix2lonlat.lat">lat</a> : AstroConst.angle}
  val <a href="#val-vec2pix">vec2pix</a> : ordering * Int64.int -&gt; AstroConst.vec3 -&gt; pix
  val <a href="#val-pix2vec">pix2vec</a> : ordering * Int64.int -&gt; pix -&gt; AstroConst.vec3
  val <a href="#val-nest2ring">nest2ring</a> : Int64.int -&gt; pix -&gt; pix
  val <a href="#val-ring2nest">ring2nest</a> : Int64.int -&gt; pix -&gt; pix
  val <a href="#val-touniq">toUniq</a> : int * pix -&gt; uniq
  val <a href="#val-fromuniq">fromUniq</a> : uniq -&gt; int * pix
  val <a href="#val-neighbors">neighbors</a> : ordering * Int64.int -&gt; pix -&gt; pix option vector
  val <a href="#val-boundaries">boundaries</a> : ordering * Int64.int -&gt; {<a href="#fld-boundaries.pix">pix</a> : pix, <a href="#fld-boundaries.step">step</a> : int} -&gt; AstroConst.vec3 vector
  val <a href="#val-getinterpweights">getInterpWeights</a> : ordering * Int64.int -&gt; {<a href="#fld-getinterpweights.theta">theta</a> : real, <a href="#fld-getinterpweights.phi">phi</a> : real} -&gt; (pix * real) vector
  val <a href="#val-interpolate">interpolate</a> : ordering * Int64.int * real vector -&gt; {<a href="#fld-interpolate.theta">theta</a> : real, <a href="#fld-interpolate.phi">phi</a> : real} -&gt; real
  val <a href="#val-querydisc">queryDisc</a> : ordering * Int64.int -&gt; {<a href="#fld-querydisc.center">center</a> : AstroConst.vec3, <a href="#fld-querydisc.radiusrad">radiusRad</a> : real, <a href="#fld-querydisc.inclusive">inclusive</a> : bool} -&gt; pix vector
  val <a href="#val-querypolygon">queryPolygon</a> : ordering * Int64.int -&gt; {<a href="#fld-querypolygon.vertices">vertices</a> : AstroConst.vec3 vector, <a href="#fld-querypolygon.inclusive">inclusive</a> : bool} -&gt; pix vector
  val <a href="#val-querystrip">queryStrip</a> : ordering * Int64.int -&gt; {<a href="#fld-querystrip.theta1">theta1</a> : real, <a href="#fld-querystrip.theta2">theta2</a> : real, <a href="#fld-querystrip.inclusive">inclusive</a> : bool} -&gt; pix vector
  val <a href="#val-udgrade">udGrade</a> : {
    <a href="#fld-udgrade.fromord">fromOrd</a> : ordering,
    <a href="#fld-udgrade.fromnside">fromNside</a> : Int64.int,
    <a href="#fld-udgrade.toord">toOrd</a> : ordering,
    <a href="#fld-udgrade.tonside">toNside</a> : Int64.int,
    <a href="#fld-udgrade.mode">mode</a> : grade_mode
  } -&gt; real vector -&gt; real vector
  type <a href="#type-fits_map">fits_map</a> = {
    <a href="#fld-fits_map.ordering">ordering</a> : ordering,
    <a href="#fld-fits_map.nside">nside</a> : Int64.int,
    <a href="#fld-fits_map.coordsys">coordsys</a> : string option,
    <a href="#fld-fits_map.columns">columns</a> : (string * real vector) list
  }
  val <a href="#val-readfitsmap">readFitsMap</a> : Fits.hdu -&gt; fits_map
  val <a href="#val-writefitsmap">writeFitsMap</a> : fits_map -&gt; Fits.hdu
  type <a href="#type-alm">alm</a>
  val <a href="#val-almlmax">almLmax</a> : alm -&gt; int
  val <a href="#val-almget">almGet</a> : alm * int * int -&gt; Complex.t
  val <a href="#val-almfromfn">almFromFn</a> : {<a href="#fld-almfromfn.lmax">lmax</a> : int} -&gt; (int * int -&gt; Complex.t) -&gt; alm
  val <a href="#val-map2alm">map2alm</a> : {<a href="#fld-map2alm.nside">nside</a> : Int64.int, <a href="#fld-map2alm.lmax">lmax</a> : int, <a href="#fld-map2alm.iter">iter</a> : int} -&gt; real vector -&gt; alm
  val <a href="#val-alm2map">alm2map</a> : {<a href="#fld-alm2map.nside">nside</a> : Int64.int} -&gt; alm -&gt; real vector
  val <a href="#val-alm2cl">alm2cl</a> : alm -&gt; real vector
  val <a href="#val-alm2clcross">alm2clCross</a> : alm * alm -&gt; real vector
  val <a href="#val-anafast">anafast</a> : {<a href="#fld-anafast.nside">nside</a> : Int64.int, <a href="#fld-anafast.lmax">lmax</a> : int, <a href="#fld-anafast.iter">iter</a> : int} -&gt; real vector -&gt; real vector
  val <a href="#val-smoothalm">smoothAlm</a> : {<a href="#fld-smoothalm.fwhmrad">fwhmRad</a> : real} -&gt; alm -&gt; alm
  val <a href="#val-smoothmap">smoothMap</a> : {<a href="#fld-smoothmap.nside">nside</a> : Int64.int, <a href="#fld-smoothmap.lmax">lmax</a> : int, <a href="#fld-smoothmap.fwhmrad">fwhmRad</a> : real, <a href="#fld-smoothmap.iter">iter</a> : int} -&gt; real vector -&gt; real vector
  val <a href="#val-synfast">synfast</a> : {<a href="#fld-synfast.nside">nside</a> : Int64.int, <a href="#fld-synfast.cl">cl</a> : real vector, <a href="#fld-synfast.fwhmradopt">fwhmRadOpt</a> : real option} -&gt; Random.gen -&gt; real vector * Random.gen
end
</pre>

## Types

### <a name="type-ordering"></a>`ordering`

```sml
datatype ordering = Ring | Nested
```

HEALPix pixel numbering scheme.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-ring"></a>`Ring` |  |  |
| <a name="con-nested"></a>`Nested` |  |  |

### <a name="type-pix"></a>`pix`

```sml
type pix = Word64.word
```

Exact 64-bit HEALPix pixel index (`0 <= ipix < 12 * nside^2`, valid up to `order = 29`, `nside = 536870912`).

### <a name="type-uniq"></a>`uniq`

```sml
type uniq = Word64.word
```

HEALPix UNIQ index encoding `(order, nestPix)` as `4 * 4^order + nestPix` (IVOA MOC standard).

### <a name="type-grade_mode"></a>`grade_mode`

```sml
datatype grade_mode =
    GradeMean
  | GradeSum
```

Resolution-combining rule for [`udGrade`](#val-udgrade).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-grademean"></a>`GradeMean` |  | Intensive quantity (temperature, surface brightness): preserve mean. |
| <a name="con-gradesum"></a>`GradeSum` |  | Extensive quantity (counts, flux per pixel): preserve integral sum. |

### <a name="val-unseen"></a>`unseen`

```sml
val unseen : real
```

Sentinel value for unseen pixels in HEALPix maps (`-1.6375e30`).

### <a name="val-maxorder"></a>`maxOrder`

```sml
val maxOrder : int
```

Maximum supported HEALPix order (`29`, `nside = 2^29`).

## Resolution &amp; Pixel Geometry

### <a name="val-ordertonside"></a>`orderToNside`

```sml
val orderToNside : int -> Int64.int
```

`orderToNside order` returns `2^order` for `0 <= order <= 29`.

### <a name="val-nsidetoorder"></a>`nsideToOrder`

```sml
val nsideToOrder : Int64.int -> int option
```

`nsideToOrder nside` returns `SOME order` iff `nside` is a power of two in `[1 .. 2^29]`.

### <a name="val-nsidetonpix"></a>`nsideToNpix`

```sml
val nsideToNpix : Int64.int -> Word64.word
```

`nsideToNpix nside` returns `12 * nside^2` as a [`Word64.word`](../../basis/sig/WORD.md#type-word).

### <a name="val-nsidetopixareasr"></a>`nsideToPixAreaSr`

```sml
val nsideToPixAreaSr : Int64.int -> real
```

`nsideToPixAreaSr nside` returns the exact equal-area pixel solid angle `4*pi / (12 * nside^2)` in steradians.

### <a name="val-nsidetoresolutionrad"></a>`nsideToResolutionRad`

```sml
val nsideToResolutionRad : Int64.int -> real
```

`nsideToResolutionRad nside` returns the characteristic angular pixel width `sqrt(pixelArea)` in radians.

## Coordinate \<-\> Pixel &amp; Scheme Conversions

### <a name="val-ang2pix"></a>`ang2pix`

```sml
val ang2pix : ordering * Int64.int -> {theta : real, phi : real} -> pix
```

`ang2pix (ord, nside) {theta, phi}` maps colatitude `theta in [0, pi]` and longitude `phi` (radians) to pixel index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-ang2pix.theta"></a>`theta` | `real` |  |
| <a name="fld-ang2pix.phi"></a>`phi` | `real` |  |

### <a name="val-pix2ang"></a>`pix2ang`

```sml
val pix2ang : ordering * Int64.int -> pix -> {theta : real, phi : real}
```

`pix2ang (ord, nside) p` returns pixel center `{theta, phi}` in radians.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pix2ang.theta"></a>`theta` | `real` |  |
| <a name="fld-pix2ang.phi"></a>`phi` | `real` |  |

### <a name="val-lonlat2pix"></a>`lonLat2pix`

```sml
val lonLat2pix : ordering * Int64.int -> {lon : AstroConst.angle, lat : AstroConst.angle} -> pix
```

`lonLat2pix (ord, nside) {lon, lat}` maps astronomical `(lon, lat)` angles directly to pixel index.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lonlat2pix.lon"></a>`lon` | `AstroConst.angle` |  |
| <a name="fld-lonlat2pix.lat"></a>`lat` | `AstroConst.angle` |  |

### <a name="val-pix2lonlat"></a>`pix2lonLat`

```sml
val pix2lonLat : ordering * Int64.int -> pix -> {lon : AstroConst.angle, lat : AstroConst.angle}
```

`pix2lonLat (ord, nside) p` returns astronomical pixel center `{lon, lat}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pix2lonlat.lon"></a>`lon` | `AstroConst.angle` |  |
| <a name="fld-pix2lonlat.lat"></a>`lat` | `AstroConst.angle` |  |

### <a name="val-vec2pix"></a>`vec2pix`

```sml
val vec2pix : ordering * Int64.int -> AstroConst.vec3 -> pix
```

`vec2pix (ord, nside) v` maps 3D Cartesian direction `v` directly to pixel index.

### <a name="val-pix2vec"></a>`pix2vec`

```sml
val pix2vec : ordering * Int64.int -> pix -> AstroConst.vec3
```

`pix2vec (ord, nside) p` returns the unit 3D Cartesian vector at the center of pixel `p`.

### <a name="val-nest2ring"></a>`nest2ring`

```sml
val nest2ring : Int64.int -> pix -> pix
```

`nest2ring nside p` converts a [`Nested`](#con-nested) pixel index to [`Ring`](#con-ring) (requires power-of-two `nside`).

### <a name="val-ring2nest"></a>`ring2nest`

```sml
val ring2nest : Int64.int -> pix -> pix
```

`ring2nest nside p` converts a [`Ring`](#con-ring) pixel index to [`Nested`](#con-nested) (requires power-of-two `nside`).

### <a name="val-touniq"></a>`toUniq`

```sml
val toUniq : int * pix -> uniq
```

`toUniq (order, nestPix)` encodes `(order, nestPix)` as an IVOA UNIQ integer.

### <a name="val-fromuniq"></a>`fromUniq`

```sml
val fromUniq : uniq -> int * pix
```

`fromUniq u` decodes an IVOA UNIQ integer into `(order, nestPix)`.

## Neighbors, Boundaries, Interpolation &amp; Region Queries

### <a name="val-neighbors"></a>`neighbors`

```sml
val neighbors : ordering * Int64.int -> pix -> pix option vector
```

`neighbors (ord, nside) p` returns the 8 compass neighbors `[SW, W, NW, N, NE, E, SE, S]` (`NONE` where only 7 exist at polar/equatorial corners).

### <a name="val-boundaries"></a>`boundaries`

```sml
val boundaries : ordering * Int64.int -> {pix : pix, step : int} -> AstroConst.vec3 vector
```

`boundaries (ord, nside) {pix, step}` returns `4 * step` unit vectors tracing the boundary of pixel `pix`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boundaries.pix"></a>`pix` | `pix` |  |
| <a name="fld-boundaries.step"></a>`step` | `int` |  |

### <a name="val-getinterpweights"></a>`getInterpWeights`

```sml
val getInterpWeights : ordering * Int64.int -> {theta : real, phi : real} -> (pix * real) vector
```

`getInterpWeights (ord, nside) {theta, phi}` returns the 4 surrounding pixel indices and bilinear interpolation weights summing to `1.0`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-getinterpweights.theta"></a>`theta` | `real` |  |
| <a name="fld-getinterpweights.phi"></a>`phi` | `real` |  |

### <a name="val-interpolate"></a>`interpolate`

```sml
val interpolate : ordering * Int64.int * real vector -> {theta : real, phi : real} -> real
```

`interpolate (ord, nside, map) {theta, phi}` evaluates bilinear interpolation of `map` at `(theta, phi)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-interpolate.theta"></a>`theta` | `real` |  |
| <a name="fld-interpolate.phi"></a>`phi` | `real` |  |

### <a name="val-querydisc"></a>`queryDisc`

```sml
val queryDisc : ordering * Int64.int -> {center : AstroConst.vec3, radiusRad : real, inclusive : bool} -> pix vector
```

`queryDisc (ord, nside) {center, radiusRad, inclusive}` returns all pixels whose centers (or overlap if `inclusive`) lie within `radiusRad` of unit vector `center`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-querydisc.center"></a>`center` | `AstroConst.vec3` |  |
| <a name="fld-querydisc.radiusrad"></a>`radiusRad` | `real` |  |
| <a name="fld-querydisc.inclusive"></a>`inclusive` | `bool` |  |

### <a name="val-querypolygon"></a>`queryPolygon`

```sml
val queryPolygon : ordering * Int64.int -> {vertices : AstroConst.vec3 vector, inclusive : bool} -> pix vector
```

`queryPolygon (ord, nside) {vertices, inclusive}` returns all pixels inside the convex spherical polygon `vertices`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-querypolygon.vertices"></a>`vertices` | `AstroConst.vec3 vector` |  |
| <a name="fld-querypolygon.inclusive"></a>`inclusive` | `bool` |  |

### <a name="val-querystrip"></a>`queryStrip`

```sml
val queryStrip : ordering * Int64.int -> {theta1 : real, theta2 : real, inclusive : bool} -> pix vector
```

`queryStrip (ord, nside) {theta1, theta2, inclusive}` returns all pixels in colatitude band `[theta1, theta2]`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-querystrip.theta1"></a>`theta1` | `real` |  |
| <a name="fld-querystrip.theta2"></a>`theta2` | `real` |  |
| <a name="fld-querystrip.inclusive"></a>`inclusive` | `bool` |  |

### <a name="val-udgrade"></a>`udGrade`

```sml
val udGrade : {
  fromOrd : ordering,
  fromNside : Int64.int,
  toOrd : ordering,
  toNside : Int64.int,
  mode : grade_mode
} -> real vector -> real vector
```

`udGrade {fromOrd, fromNside, toOrd, toNside, mode} map` upgrades or downgrades resolution and ordering of `map`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-udgrade.fromord"></a>`fromOrd` | `ordering` |  |
| <a name="fld-udgrade.fromnside"></a>`fromNside` | `Int64.int` |  |
| <a name="fld-udgrade.toord"></a>`toOrd` | `ordering` |  |
| <a name="fld-udgrade.tonside"></a>`toNside` | `Int64.int` |  |
| <a name="fld-udgrade.mode"></a>`mode` | `grade_mode` |  |

## FITS HEALPix Map I/O

### <a name="type-fits_map"></a>`fits_map`

```sml
type fits_map = {
  ordering : ordering,
  nside : Int64.int,
  coordsys : string option,
  columns : (string * real vector) list
}
```

Parsed FITS HEALPix map HDU containing one or more columns (e.g. intensity `I` or Stokes `I, Q, U`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fits_map.ordering"></a>`ordering` | `ordering` |  |
| <a name="fld-fits_map.nside"></a>`nside` | `Int64.int` |  |
| <a name="fld-fits_map.coordsys"></a>`coordsys` | `string option` | `"G"` Galactic, `"C"` Celestial/ICRS, `"E"` Ecliptic. |
| <a name="fld-fits_map.columns"></a>`columns` | `(string * real vector) list` |  |

### <a name="val-readfitsmap"></a>`readFitsMap`

```sml
val readFitsMap : Fits.hdu -> fits_map
```

`readFitsMap hdu` decodes a standard FITS HEALPix `BINTABLE` HDU (`IMPLICIT` or `EXPLICIT` indexing).

### <a name="val-writefitsmap"></a>`writeFitsMap`

```sml
val writeFitsMap : fits_map -> Fits.hdu
```

`writeFitsMap m` encodes `m` as a standard FITS HEALPix `BINTABLE` HDU with `PIXTYPE=HEALPIX`, `ORDERING`, `NSIDE`, `COORDSYS`.

## Pure-SML Spherical Harmonic Transforms (SHT)

### <a name="type-alm"></a>`alm`

```sml
type alm
```

Spherical harmonic coefficients `a_{l,m}` (`0 <= m <= l <= lmax`, triangular packed for real-valued scalar maps).

### <a name="val-almlmax"></a>`almLmax`

```sml
val almLmax : alm -> int
```

`almLmax a` returns the band-limit `lmax` of `a`.

### <a name="val-almget"></a>`almGet`

```sml
val almGet : alm * int * int -> Complex.t
```

`almGet (a, l, m)` reads complex harmonic coefficient `a_{l,m}` (`0 <= m <= l <= lmax`).

### <a name="val-almfromfn"></a>`almFromFn`

```sml
val almFromFn : {lmax : int} -> (int * int -> Complex.t) -> alm
```

`almFromFn {lmax} f` builds [`alm`](#type-alm) by evaluating `f (l, m)` for `0 <= m <= l <= lmax`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-almfromfn.lmax"></a>`lmax` | `int` |  |

### <a name="val-map2alm"></a>`map2alm`

```sml
val map2alm : {nside : Int64.int, lmax : int, iter : int} -> real vector -> alm
```

`map2alm {nside, lmax, iter} ringMap` computes spherical harmonic coefficients `a_{l,m}` of a [`Ring`](#con-ring)\-ordered scalar map.

Uses isolatitude 1D real FFT and associated Legendre recurrences (`iter` Jacobi refinement passes).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-map2alm.nside"></a>`nside` | `Int64.int` |  |
| <a name="fld-map2alm.lmax"></a>`lmax` | `int` |  |
| <a name="fld-map2alm.iter"></a>`iter` | `int` |  |

### <a name="val-alm2map"></a>`alm2map`

```sml
val alm2map : {nside : Int64.int} -> alm -> real vector
```

`alm2map {nside} a` synthesizes a [`Ring`](#con-ring)\-ordered HEALPix scalar map from `a`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-alm2map.nside"></a>`nside` | `Int64.int` |  |

### <a name="val-alm2cl"></a>`alm2cl`

```sml
val alm2cl : alm -> real vector
```

`alm2cl a` computes the auto angular power spectrum `C_l = (1 / (2l+1)) * sum_{m=-l}^l |a_{l,m}|^2` for `l = 0..lmax`.

### <a name="val-alm2clcross"></a>`alm2clCross`

```sml
val alm2clCross : alm * alm -> real vector
```

`alm2clCross (a, b)` computes the cross angular power spectrum `C_l^{AB}` between `a` and `b`.

### <a name="val-anafast"></a>`anafast`

```sml
val anafast : {nside : Int64.int, lmax : int, iter : int} -> real vector -> real vector
```

`anafast {nside, lmax, iter} ringMap` computes `C_l` directly from a [`Ring`](#con-ring)\-ordered map.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-anafast.nside"></a>`nside` | `Int64.int` |  |
| <a name="fld-anafast.lmax"></a>`lmax` | `int` |  |
| <a name="fld-anafast.iter"></a>`iter` | `int` |  |

### <a name="val-smoothalm"></a>`smoothAlm`

```sml
val smoothAlm : {fwhmRad : real} -> alm -> alm
```

`smoothAlm {fwhmRad} a` multiplies each `a_{l,m}` by the Gaussian beam window `exp(-0.5 * l*(l+1) * sigma^2)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothalm.fwhmrad"></a>`fwhmRad` | `real` |  |

### <a name="val-smoothmap"></a>`smoothMap`

```sml
val smoothMap : {nside : Int64.int, lmax : int, fwhmRad : real, iter : int} -> real vector -> real vector
```

`smoothMap {nside, lmax, fwhmRad, iter} ringMap` applies Gaussian beam smoothing on the sphere.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoothmap.nside"></a>`nside` | `Int64.int` |  |
| <a name="fld-smoothmap.lmax"></a>`lmax` | `int` |  |
| <a name="fld-smoothmap.fwhmrad"></a>`fwhmRad` | `real` |  |
| <a name="fld-smoothmap.iter"></a>`iter` | `int` |  |

### <a name="val-synfast"></a>`synfast`

```sml
val synfast : {nside : Int64.int, cl : real vector, fwhmRadOpt : real option} -> Random.gen -> real vector * Random.gen
```

`synfast {nside, cl, fwhmRadOpt} rng` synthesizes an isotropic Gaussian random sky realization from power spectrum `cl` using `lib/random`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-synfast.nside"></a>`nside` | `Int64.int` |  |
| <a name="fld-synfast.cl"></a>`cl` | `real vector` |  |
| <a name="fld-synfast.fwhmradopt"></a>`fwhmRadOpt` | `real option` |  |

---

<sub>Generated by runedoc from lib/astro/healpix/healpix\_sig.sml; do not edit.</sub>
