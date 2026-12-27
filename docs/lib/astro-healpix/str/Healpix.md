# structure Healpix

[Astronomy and astrophysics HEALPix &amp; SHT](../README.md) &rsaquo; Science and engineering &rsaquo; [Structures](../structures.md) &rsaquo; **Healpix**

|  |  |
| --- | --- |
| Signature | [`HEALPIX`](../sig/HEALPIX.md) |
| Status | required |
| Members | 44 |
| Tests | not listed |
| Source | [lib/astro/healpix/healpix.sml](../../../../lib/astro/healpix/healpix.sml) |

## Synopsis

```sml
structure Healpix :> HEALPIX
```

Complete Gorski et al. (2005) HEALPix spherical pixelization (`RING` and
`NESTED` up to `Nside = 2^29` in exact 64-bit integer arithmetic), region
queries, bilinear interpolation, FITS HEALPix map I/O, and pure-SML
Spherical Harmonic Transforms ([`map2alm`](../sig/HEALPIX.md#val-map2alm), [`alm2map`](../sig/HEALPIX.md#val-alm2map), [`anafast`](../sig/HEALPIX.md#val-anafast), [`smoothMap`](../sig/HEALPIX.md#val-smoothmap),
[`synfast`](../sig/HEALPIX.md#val-synfast)).

## Members

What each means is on [`HEALPIX`](../sig/HEALPIX.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`alm`](../sig/HEALPIX.md#type-alm) | *a type of its own* |
| type | [`fits_map`](../sig/HEALPIX.md#type-fits_map) | `{columns : (string * real vector) list, coordsys : string option, nside : Int64.int, ordering : ordering}` |
| datatype | [`grade_mode`](../sig/HEALPIX.md#type-grade_mode) | `GradeMean` &#124; `GradeSum` |
| datatype | [`ordering`](../sig/HEALPIX.md#type-ordering) | `Ring` &#124; `Nested` |
| type | [`pix`](../sig/HEALPIX.md#type-pix) | `Word64.word` |
| type | [`uniq`](../sig/HEALPIX.md#type-uniq) | `Word64.word` |
| val | [`alm2cl`](../sig/HEALPIX.md#val-alm2cl) | `alm -> real vector` |
| val | [`alm2clCross`](../sig/HEALPIX.md#val-alm2clcross) | `alm * alm -> real vector` |
| val | [`alm2map`](../sig/HEALPIX.md#val-alm2map) | `{nside : Int64.int} -> alm -> real vector` |
| val | [`almFromFn`](../sig/HEALPIX.md#val-almfromfn) | `{lmax : int} -> (int * int -> {im : real, re : real}) -> alm` |
| val | [`almGet`](../sig/HEALPIX.md#val-almget) | `alm * int * int -> {im : real, re : real}` |
| val | [`almLmax`](../sig/HEALPIX.md#val-almlmax) | `alm -> int` |
| val | [`anafast`](../sig/HEALPIX.md#val-anafast) | `{iter : int, lmax : int, nside : Int64.int} -> real vector -> real vector` |
| val | [`ang2pix`](../sig/HEALPIX.md#val-ang2pix) | `ordering * Int64.int -> {phi : real, theta : real} -> Word64.word` |
| val | [`boundaries`](../sig/HEALPIX.md#val-boundaries) | `ordering * Int64.int -> {pix : Word64.word, step : int} -> {x : real, y : real, z : real} vector` |
| val | [`fromUniq`](../sig/HEALPIX.md#val-fromuniq) | `Word64.word -> int * Word64.word` |
| val | [`getInterpWeights`](../sig/HEALPIX.md#val-getinterpweights) | `ordering * Int64.int -> {phi : real, theta : real} -> (Word64.word * real) vector` |
| val | [`interpolate`](../sig/HEALPIX.md#val-interpolate) | `ordering * Int64.int * real vector -> {phi : real, theta : real} -> real` |
| val | [`lonLat2pix`](../sig/HEALPIX.md#val-lonlat2pix) | `ordering * Int64.int -> {lat : AstroConst.angle, lon : AstroConst.angle} -> Word64.word` |
| val | [`map2alm`](../sig/HEALPIX.md#val-map2alm) | `{iter : int, lmax : int, nside : Int64.int} -> real vector -> alm` |
| val | [`maxOrder`](../sig/HEALPIX.md#val-maxorder) | `int` |
| val | [`neighbors`](../sig/HEALPIX.md#val-neighbors) | `ordering * Int64.int -> Word64.word -> Word64.word option vector` |
| val | [`nest2ring`](../sig/HEALPIX.md#val-nest2ring) | `Int64.int -> Word64.word -> Word64.word` |
| val | [`nsideToNpix`](../sig/HEALPIX.md#val-nsidetonpix) | `Int64.int -> Word64.word` |
| val | [`nsideToOrder`](../sig/HEALPIX.md#val-nsidetoorder) | `Int64.int -> int option` |
| val | [`nsideToPixAreaSr`](../sig/HEALPIX.md#val-nsidetopixareasr) | `Int64.int -> real` |
| val | [`nsideToResolutionRad`](../sig/HEALPIX.md#val-nsidetoresolutionrad) | `Int64.int -> real` |
| val | [`orderToNside`](../sig/HEALPIX.md#val-ordertonside) | `int -> Int64.int` |
| val | [`pix2ang`](../sig/HEALPIX.md#val-pix2ang) | `ordering * Int64.int -> Word64.word -> {phi : real, theta : real}` |
| val | [`pix2lonLat`](../sig/HEALPIX.md#val-pix2lonlat) | `ordering * Int64.int -> Word64.word -> {lat : AstroConst.angle, lon : AstroConst.angle}` |
| val | [`pix2vec`](../sig/HEALPIX.md#val-pix2vec) | `ordering * Int64.int -> Word64.word -> {x : real, y : real, z : real}` |
| val | [`queryDisc`](../sig/HEALPIX.md#val-querydisc) | `ordering * Int64.int -> {center : {x : real, y : real, z : real}, inclusive : bool, radiusRad : real} -> Word64.word vector` |
| val | [`queryPolygon`](../sig/HEALPIX.md#val-querypolygon) | `ordering * Int64.int -> {inclusive : bool, vertices : {x : real, y : real, z : real} vector} -> Word64.word vector` |
| val | [`queryStrip`](../sig/HEALPIX.md#val-querystrip) | `ordering * Int64.int -> {inclusive : bool, theta1 : real, theta2 : real} -> Word64.word vector` |
| val | [`readFitsMap`](../sig/HEALPIX.md#val-readfitsmap) | `{data : Fits.hdu_data, header : Fits.header, kind : Fits.hdu_kind} -> fits_map` |
| val | [`ring2nest`](../sig/HEALPIX.md#val-ring2nest) | `Int64.int -> Word64.word -> Word64.word` |
| val | [`smoothAlm`](../sig/HEALPIX.md#val-smoothalm) | `{fwhmRad : real} -> alm -> alm` |
| val | [`smoothMap`](../sig/HEALPIX.md#val-smoothmap) | `{fwhmRad : real, iter : int, lmax : int, nside : Int64.int} -> real vector -> real vector` |
| val | [`synfast`](../sig/HEALPIX.md#val-synfast) | `{cl : real vector, fwhmRadOpt : real option, nside : Int64.int} -> Random.gen -> real vector * Random.gen` |
| val | [`toUniq`](../sig/HEALPIX.md#val-touniq) | `int * Word64.word -> Word64.word` |
| val | [`udGrade`](../sig/HEALPIX.md#val-udgrade) | `{fromNside : Int64.int, fromOrd : ordering, mode : grade_mode, toNside : Int64.int, toOrd : ordering} -> real vector -> real vector` |
| val | [`unseen`](../sig/HEALPIX.md#val-unseen) | `real` |
| val | [`vec2pix`](../sig/HEALPIX.md#val-vec2pix) | `ordering * Int64.int -> {x : real, y : real, z : real} -> Word64.word` |
| val | [`writeFitsMap`](../sig/HEALPIX.md#val-writefitsmap) | `fits_map -> {data : Fits.hdu_data, header : Fits.header, kind : Fits.hdu_kind}` |

---

<sub>Generated by runedoc from lib/astro/healpix/healpix.sml; do not edit.</sub>
