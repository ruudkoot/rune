# signature ASTRO_MOC

[Astronomy and astrophysics](../README.md) &rsaquo; Science and engineering &rsaquo; **ASTRO_MOC**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 38 of 38 entries documented |
| Tests | not listed |
| Source | [lib/astro/astro\_moc\_sig.sml](../../../../lib/astro/astro_moc_sig.sml) |

## Synopsis

```sml
signature ASTRO_MOC
structure AstroMoc :> ASTRO_MOC
```

| Implementation |  | Source |
| --- | --- | --- |
| [`AstroMoc`](../str/AstroMoc.md) | IVOA MOC 2.0 (Multi-Order Coverage) spatial (`SMOC`), temporal (`TMOC`), and space-time (`STMOC`) sky/time coverage maps with O(n+m) set algebra and lossless ASCII, JSON (`lib/json`), and FITS `NUNIQ` ([`Fits`](../str/Fits.md)) codecs. | [lib/astro/astro\_moc.sml](../../../../lib/astro/astro_moc.sml) |

IVOA MOC 2.0 (Multi-Order Coverage) spatial (`SMOC`), temporal (`TMOC`), and
space-time (`STMOC`) sky/time coverage maps with O(n+m) set algebra and
lossless ASCII, JSON (`lib/json`), and FITS `NUNIQ` ([`Fits`](../str/Fits.md)) codecs.

## Contents

[Types](#types) &middot;
[Spatial MOC (SMOC) Construction &amp; Set Algebra](#spatial-moc-smoc-construction--set-algebra) &middot;
[Temporal MOC (TMOC) &amp; Space-Time MOC (STMOC)](#temporal-moc-tmoc--space-time-moc-stmoc) &middot;
[IVOA MOC 2.0 Codecs (ASCII, JSON, FITS)](#ivoa-moc-20-codecs-ascii-json-fits)

## Interface

<pre>
signature ASTRO_MOC =
sig
  type <a href="#type-smoc">smoc</a>
  type <a href="#type-tmoc">tmoc</a>
  type <a href="#type-stmoc">stmoc</a>
  val <a href="#val-emptysmoc">emptySmoc</a> : smoc
  val <a href="#val-fullskysmoc">fullSkySmoc</a> : smoc
  val <a href="#val-smocfromcells">smocFromCells</a> : {<a href="#fld-smocfromcells.maxorder">maxOrder</a> : int, <a href="#fld-smocfromcells.cells">cells</a> : (int * Healpix.pix) vector} -&gt; smoc
  val <a href="#val-smocfromuniqs">smocFromUniqs</a> : AstroError.limits -&gt; Healpix.uniq vector -&gt; smoc
  val <a href="#val-smocfromcone">smocFromCone</a> : {<a href="#fld-smocfromcone.order">order</a> : int, <a href="#fld-smocfromcone.lon">lon</a> : AstroConst.angle, <a href="#fld-smocfromcone.lat">lat</a> : AstroConst.angle, <a href="#fld-smocfromcone.radius">radius</a> : AstroConst.angle} -&gt; smoc
  val <a href="#val-smocfrompolygon">smocFromPolygon</a> : {<a href="#fld-smocfrompolygon.order">order</a> : int, <a href="#fld-smocfrompolygon.vertices">vertices</a> : AstroConst.vec3 vector} -&gt; smoc
  val <a href="#val-smocmaxorder">smocMaxOrder</a> : smoc -&gt; int
  val <a href="#val-smocskyfraction">smocSkyFraction</a> : smoc -&gt; real
  val <a href="#val-smoccontains">smocContains</a> : smoc * {<a href="#fld-smoccontains.lon">lon</a> : AstroConst.angle, <a href="#fld-smoccontains.lat">lat</a> : AstroConst.angle} -&gt; bool
  val <a href="#val-smocunion">smocUnion</a> : smoc * smoc -&gt; smoc
  val <a href="#val-smocintersection">smocIntersection</a> : smoc * smoc -&gt; smoc
  val <a href="#val-smocdifference">smocDifference</a> : smoc * smoc -&gt; smoc
  val <a href="#val-smocsymmetricdiff">smocSymmetricDiff</a> : smoc * smoc -&gt; smoc
  val <a href="#val-smoccomplement">smocComplement</a> : smoc -&gt; smoc
  val <a href="#val-smocdegrade">smocDegrade</a> : int * smoc -&gt; smoc
  val <a href="#val-smoctouniqs">smocToUniqs</a> : smoc -&gt; Healpix.uniq vector
  val <a href="#val-emptytmoc">emptyTmoc</a> : tmoc
  val <a href="#val-tmocfromintervals">tmocFromIntervals</a> : {<a href="#fld-tmocfromintervals.order">order</a> : int, <a href="#fld-tmocfromintervals.intervals">intervals</a> : (AstroTime.t * AstroTime.t) list} -&gt; tmoc
  val <a href="#val-tmoccontains">tmocContains</a> : tmoc * AstroTime.t -&gt; bool
  val <a href="#val-tmocunion">tmocUnion</a> : tmoc * tmoc -&gt; tmoc
  val <a href="#val-tmocintersection">tmocIntersection</a> : tmoc * tmoc -&gt; tmoc
  val <a href="#val-tmocdifference">tmocDifference</a> : tmoc * tmoc -&gt; tmoc
  val <a href="#val-stmocfrompairs">stmocFromPairs</a> : (tmoc * smoc) list -&gt; stmoc
  val <a href="#val-stmocqueryspace">stmocQuerySpace</a> : stmoc * AstroTime.t -&gt; smoc
  val <a href="#val-stmocquerytime">stmocQueryTime</a> : stmoc * {<a href="#fld-stmocquerytime.lon">lon</a> : AstroConst.angle, <a href="#fld-stmocquerytime.lat">lat</a> : AstroConst.angle} -&gt; tmoc
  val <a href="#val-stmocunion">stmocUnion</a> : stmoc * stmoc -&gt; stmoc
  val <a href="#val-stmocintersection">stmocIntersection</a> : stmoc * stmoc -&gt; stmoc
  val <a href="#val-smocfromascii">smocFromAscii</a> : AstroError.limits -&gt; string -&gt; smoc
  val <a href="#val-smoctoascii">smocToAscii</a> : smoc -&gt; string
  val <a href="#val-smocfromjson">smocFromJson</a> : AstroError.limits -&gt; Json.value -&gt; smoc
  val <a href="#val-smoctojson">smocToJson</a> : smoc -&gt; Json.value
  val <a href="#val-smocfromfits">smocFromFits</a> : Fits.hdu -&gt; smoc
  val <a href="#val-smoctofits">smocToFits</a> : smoc -&gt; Fits.hdu
  val <a href="#val-tmocfromascii">tmocFromAscii</a> : AstroError.limits -&gt; string -&gt; tmoc
  val <a href="#val-tmoctoascii">tmocToAscii</a> : tmoc -&gt; string
end
</pre>

## Types

### <a name="type-smoc"></a>`smoc`

```sml
type smoc
```

Canonical Spatial MOC (`SMOC`) stored as sorted disjoint half-open order-29 HEALPix `NESTED` intervals `[lo, hi)`.

### <a name="type-tmoc"></a>`tmoc`

```sml
type tmoc
```

Canonical Temporal MOC (`TMOC`) stored as sorted disjoint half-open order-61 microsecond-JD intervals `[lo, hi)`.

### <a name="type-stmoc"></a>`stmoc`

```sml
type stmoc
```

Canonical 2D Space-Time MOC (`STMOC`) pairing temporal coverage ranges with spatial `SMOC` footprints.

## Spatial MOC (SMOC) Construction &amp; Set Algebra

### <a name="val-emptysmoc"></a>`emptySmoc`

```sml
val emptySmoc : smoc
```

Empty SMOC at order `0`.

### <a name="val-fullskysmoc"></a>`fullSkySmoc`

```sml
val fullSkySmoc : smoc
```

Full-sky SMOC covering `4*pi` steradians.

### <a name="val-smocfromcells"></a>`smocFromCells`

```sml
val smocFromCells : {maxOrder : int, cells : (int * Healpix.pix) vector} -> smoc
```

`smocFromCells {maxOrder, cells}` builds a normalized SMOC from `(order, nestPix)` cell pairs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smocfromcells.maxorder"></a>`maxOrder` | `int` |  |
| <a name="fld-smocfromcells.cells"></a>`cells` | `(int * Healpix.pix) vector` |  |

### <a name="val-smocfromuniqs"></a>`smocFromUniqs`

```sml
val smocFromUniqs : AstroError.limits -> Healpix.uniq vector -> smoc
```

`smocFromUniqs lim uniqs` builds a normalized SMOC from IVOA UNIQ cell identifiers.

### <a name="val-smocfromcone"></a>`smocFromCone`

```sml
val smocFromCone : {order : int, lon : AstroConst.angle, lat : AstroConst.angle, radius : AstroConst.angle} -> smoc
```

`smocFromCone {order, lon, lat, radius}` covers the spherical disc around `(lon, lat)` at resolution `order`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smocfromcone.order"></a>`order` | `int` |  |
| <a name="fld-smocfromcone.lon"></a>`lon` | `AstroConst.angle` |  |
| <a name="fld-smocfromcone.lat"></a>`lat` | `AstroConst.angle` |  |
| <a name="fld-smocfromcone.radius"></a>`radius` | `AstroConst.angle` |  |

### <a name="val-smocfrompolygon"></a>`smocFromPolygon`

```sml
val smocFromPolygon : {order : int, vertices : AstroConst.vec3 vector} -> smoc
```

`smocFromPolygon {order, vertices}` covers the convex spherical polygon `vertices` at resolution `order`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smocfrompolygon.order"></a>`order` | `int` |  |
| <a name="fld-smocfrompolygon.vertices"></a>`vertices` | `AstroConst.vec3 vector` |  |

### <a name="val-smocmaxorder"></a>`smocMaxOrder`

```sml
val smocMaxOrder : smoc -> int
```

`smocMaxOrder m` returns the deepest HEALPix order represented in `m`.

### <a name="val-smocskyfraction"></a>`smocSkyFraction`

```sml
val smocSkyFraction : smoc -> real
```

`smocSkyFraction m` returns the covered fraction of the full sphere in `[0.0, 1.0]`.

### <a name="val-smoccontains"></a>`smocContains`

```sml
val smocContains : smoc * {lon : AstroConst.angle, lat : AstroConst.angle} -> bool
```

`smocContains (m, {lon, lat})` tests point membership in `O(log n)` binary search.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-smoccontains.lon"></a>`lon` | `AstroConst.angle` |  |
| <a name="fld-smoccontains.lat"></a>`lat` | `AstroConst.angle` |  |

### <a name="val-smocunion"></a>`smocUnion`

```sml
val smocUnion : smoc * smoc -> smoc
```

`smocUnion (a, b)` returns the exact set union `a U b` in `O(n + m)`.

### <a name="val-smocintersection"></a>`smocIntersection`

```sml
val smocIntersection : smoc * smoc -> smoc
```

`smocIntersection (a, b)` returns the exact set intersection of `a` and `b` in `O(n + m)`.

### <a name="val-smocdifference"></a>`smocDifference`

```sml
val smocDifference : smoc * smoc -> smoc
```

`smocDifference (a, b)` returns the exact set difference `a \ b` in `O(n + m)`.

### <a name="val-smocsymmetricdiff"></a>`smocSymmetricDiff`

```sml
val smocSymmetricDiff : smoc * smoc -> smoc
```

`smocSymmetricDiff (a, b)` returns `(a \ b) U (b \ a)`.

### <a name="val-smoccomplement"></a>`smocComplement`

```sml
val smocComplement : smoc -> smoc
```

`smocComplement m` returns the full-sky complement of `m`.

### <a name="val-smocdegrade"></a>`smocDegrade`

```sml
val smocDegrade : int * smoc -> smoc
```

`smocDegrade (newOrder, m)` degrades `m` to coarser maximum order `newOrder` (superset coverage).

### <a name="val-smoctouniqs"></a>`smocToUniqs`

```sml
val smocToUniqs : smoc -> Healpix.uniq vector
```

`smocToUniqs m` decomposes `m` into its minimal canonical sorted vector of IVOA UNIQ cells.

## Temporal MOC (TMOC) &amp; Space-Time MOC (STMOC)

### <a name="val-emptytmoc"></a>`emptyTmoc`

```sml
val emptyTmoc : tmoc
```

Empty TMOC.

### <a name="val-tmocfromintervals"></a>`tmocFromIntervals`

```sml
val tmocFromIntervals : {order : int, intervals : (AstroTime.t * AstroTime.t) list} -> tmoc
```

`tmocFromIntervals {order, intervals}` constructs a TMOC from `(start, stop)` TCB/JD intervals at order `0..61`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tmocfromintervals.order"></a>`order` | `int` |  |
| <a name="fld-tmocfromintervals.intervals"></a>`intervals` | `(AstroTime.t * AstroTime.t) list` |  |

### <a name="val-tmoccontains"></a>`tmocContains`

```sml
val tmocContains : tmoc * AstroTime.t -> bool
```

`tmocContains (m, tm)` tests whether instant `tm` lies in `m`.

### <a name="val-tmocunion"></a>`tmocUnion`

```sml
val tmocUnion : tmoc * tmoc -> tmoc
```

`tmocUnion (a, b)` returns `a U b`.

### <a name="val-tmocintersection"></a>`tmocIntersection`

```sml
val tmocIntersection : tmoc * tmoc -> tmoc
```

`tmocIntersection (a, b)` returns the set intersection of `a` and `b`.

### <a name="val-tmocdifference"></a>`tmocDifference`

```sml
val tmocDifference : tmoc * tmoc -> tmoc
```

`tmocDifference (a, b)` returns `a \ b`.

### <a name="val-stmocfrompairs"></a>`stmocFromPairs`

```sml
val stmocFromPairs : (tmoc * smoc) list -> stmoc
```

`stmocFromPairs pairs` constructs an STMOC from `(tmoc, smoc)` space-time coverage pairs.

### <a name="val-stmocqueryspace"></a>`stmocQuerySpace`

```sml
val stmocQuerySpace : stmoc * AstroTime.t -> smoc
```

`stmocQuerySpace (st, tm)` returns the union of all spatial [`smoc`](#type-smoc) footprints active at time `tm`.

### <a name="val-stmocquerytime"></a>`stmocQueryTime`

```sml
val stmocQueryTime : stmoc * {lon : AstroConst.angle, lat : AstroConst.angle} -> tmoc
```

`stmocQueryTime (st, pt)` returns the union of all temporal [`tmoc`](#type-tmoc) intervals covering sky point `pt`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stmocquerytime.lon"></a>`lon` | `AstroConst.angle` |  |
| <a name="fld-stmocquerytime.lat"></a>`lat` | `AstroConst.angle` |  |

### <a name="val-stmocunion"></a>`stmocUnion`

```sml
val stmocUnion : stmoc * stmoc -> stmoc
```

`stmocUnion (a, b)` returns the space-time union of `a` and `b`.

### <a name="val-stmocintersection"></a>`stmocIntersection`

```sml
val stmocIntersection : stmoc * stmoc -> stmoc
```

`stmocIntersection (a, b)` returns the space-time intersection of `a` and `b`.

## IVOA MOC 2.0 Codecs (ASCII, JSON, FITS)

### <a name="val-smocfromascii"></a>`smocFromAscii`

```sml
val smocFromAscii : AstroError.limits -> string -> smoc
```

`smocFromAscii lim text` parses an IVOA MOC 2.0 ASCII SMOC string (e.g. `"1/1-2 4 2/12-14"`).

### <a name="val-smoctoascii"></a>`smocToAscii`

```sml
val smocToAscii : smoc -> string
```

`smocToAscii m` serializes `m` as canonical IVOA MOC 2.0 ASCII.

### <a name="val-smocfromjson"></a>`smocFromJson`

```sml
val smocFromJson : AstroError.limits -> Json.value -> smoc
```

`smocFromJson lim v` parses an IVOA MOC 2.0 JSON object via `lib/json`.

### <a name="val-smoctojson"></a>`smocToJson`

```sml
val smocToJson : smoc -> Json.value
```

`smocToJson m` serializes `m` as an IVOA MOC 2.0 [`Json.value`](../../json/sig/JSON.md#type-value).

### <a name="val-smocfromfits"></a>`smocFromFits`

```sml
val smocFromFits : Fits.hdu -> smoc
```

`smocFromFits hdu` decodes an IVOA MOC 2.0 FITS `BINTABLE` (`NUNIQ` column).

### <a name="val-smoctofits"></a>`smocToFits`

```sml
val smocToFits : smoc -> Fits.hdu
```

`smocToFits m` encodes `m` as an IVOA MOC 2.0 FITS `BINTABLE` HDU.

### <a name="val-tmocfromascii"></a>`tmocFromAscii`

```sml
val tmocFromAscii : AstroError.limits -> string -> tmoc
```

`tmocFromAscii lim text` parses an IVOA MOC 2.0 ASCII TMOC (`"t..."`).

### <a name="val-tmoctoascii"></a>`tmocToAscii`

```sml
val tmocToAscii : tmoc -> string
```

`tmocToAscii m` serializes `m` as IVOA MOC 2.0 ASCII TMOC.

---

<sub>Generated by runedoc from lib/astro/astro\_moc\_sig.sml; do not edit.</sub>
