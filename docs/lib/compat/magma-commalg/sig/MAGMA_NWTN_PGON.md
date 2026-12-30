# signature MAGMA_NWTN_PGON

[Magma Commutative Algebra Facade](../README.md) &rsaquo; Mathematics &rsaquo; **MAGMA_NWTN_PGON**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/compat/magma/commalg/magma\_nwtn\_pgon\_sig.sml](../../../../../lib/compat/magma/commalg/magma_nwtn_pgon_sig.sml) |

## Synopsis

```sml
signature MAGMA_NWTN_PGON
structure MagmaNwtnPgon :> MAGMA_NWTN_PGON
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MagmaNwtnPgon`](../str/MagmaNwtnPgon.md) | Typed Magma V2.30 Newton polygon facade (`H56`: `NwtnPgon`), dispatching directly to `NewtonPoly`. | [lib/compat/magma/commalg/magma\_nwtn\_pgon.sml](../../../../../lib/compat/magma/commalg/magma_nwtn_pgon.sml) |

Typed Magma V2.30 Newton polygon facade (`H56`: `NwtnPgon`), wrapping
[`NewtonPoly`](../../../math/poly/str/NewtonPoly.md) lower convex hulls, faces, slopes, face functions, `p`\-adic
Newton polygons, and plane-curve Puiseux expansions.

**Equivalents** Magma V2.30 Handbook Chapter H56 (`NwtnPgon`).

## Interface

<pre>
signature MAGMA_NWTN_PGON =
sig
  val <a href="#val-newtonpolygonpoints">NewtonPolygonPoints</a> : NewtonPoly.point list -&gt; NewtonPoly.polygon
  val <a href="#val-newtonpolygonprime">NewtonPolygonPrime</a> : IntPoly.t * IntInf.int -&gt; NewtonPoly.polygon
  val <a href="#val-newtonpolygonbivariate">NewtonPolygonBivariate</a> :
      'a RingCtx.ring_ctx * {<a href="#fld-newtonpolygonbivariate.poly">poly</a> : 'a MPoly.mpoly, <a href="#fld-newtonpolygonbivariate.xvar">xVar</a> : int, <a href="#fld-newtonpolygonbivariate.yvar">yVar</a> : int} -&gt; NewtonPoly.polygon
  val <a href="#val-vertices">Vertices</a> : NewtonPoly.polygon -&gt; NewtonPoly.point list
  val <a href="#val-faces">Faces</a> : NewtonPoly.polygon -&gt; NewtonPoly.face list
  val <a href="#val-lowerfaces">LowerFaces</a> : NewtonPoly.polygon -&gt; NewtonPoly.face list
  val <a href="#val-slopes">Slopes</a> : NewtonPoly.polygon -&gt; Rational.t list
  val <a href="#val-facefunction">FaceFunction</a> :
      'a RingCtx.ring_ctx * {<a href="#fld-facefunction.poly">poly</a> : 'a MPoly.mpoly, <a href="#fld-facefunction.xvar">xVar</a> : int, <a href="#fld-facefunction.yvar">yVar</a> : int, <a href="#fld-facefunction.face">face</a> : NewtonPoly.face}
      -&gt; 'a PolyCtx.poly
  val <a href="#val-puiseuxexpansion">PuiseuxExpansion</a> :
      'k AlgClosure.closure
      * {<a href="#fld-puiseuxexpansion.poly">poly</a> : 'k MPoly.mpoly, <a href="#fld-puiseuxexpansion.xvar">xVar</a> : int, <a href="#fld-puiseuxexpansion.yvar">yVar</a> : int, <a href="#fld-puiseuxexpansion.precterms">precTerms</a> : int, <a href="#fld-puiseuxexpansion.onlyorigin">onlyOrigin</a> : bool}
      -&gt; 'k AlgClosure.closure * 'k NewtonPoly.puiseux_branch list
  val <a href="#val-puiseuxplaces">PuiseuxPlaces</a> :
      'k AlgClosure.closure
      * {<a href="#fld-puiseuxplaces.poly">poly</a> : 'k MPoly.mpoly, <a href="#fld-puiseuxplaces.xvar">xVar</a> : int, <a href="#fld-puiseuxplaces.yvar">yVar</a> : int, <a href="#fld-puiseuxplaces.precterms">precTerms</a> : int, <a href="#fld-puiseuxplaces.onlyorigin">onlyOrigin</a> : bool}
      -&gt; 'k AlgClosure.closure * 'k NewtonPoly.puiseux_branch list
end
</pre>

### <a name="val-newtonpolygonpoints"></a>`NewtonPolygonPoints`

```sml
val NewtonPolygonPoints : NewtonPoly.point list -> NewtonPoly.polygon
```

`NewtonPolygonPoints pts` constructs the Newton polygon of rational points `pts`.

**Equivalents** Magma V2.30 `NewtonPolygon(pts)`.

### <a name="val-newtonpolygonprime"></a>`NewtonPolygonPrime`

```sml
val NewtonPolygonPrime : IntPoly.t * IntInf.int -> NewtonPoly.polygon
```

`NewtonPolygonPrime (f, p)` constructs the `p`\-adic Newton polygon of `f in Z[x]`.

**Equivalents** Magma V2.30 `NewtonPolygon(f, p)`.

### <a name="val-newtonpolygonbivariate"></a>`NewtonPolygonBivariate`

```sml
val NewtonPolygonBivariate :
    'a RingCtx.ring_ctx * {poly : 'a MPoly.mpoly, xVar : int, yVar : int} -> NewtonPoly.polygon
```

`NewtonPolygonBivariate (ctx, {poly, xVar, yVar})` constructs the Newton polygon of plane curve `poly(x, y)`.

**Equivalents** Magma V2.30 `NewtonPolygon(f)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-newtonpolygonbivariate.poly"></a>`poly` | `'a MPoly.mpoly` |  |
| <a name="fld-newtonpolygonbivariate.xvar"></a>`xVar` | `int` |  |
| <a name="fld-newtonpolygonbivariate.yvar"></a>`yVar` | `int` |  |

### <a name="val-vertices"></a>`Vertices`

```sml
val Vertices : NewtonPoly.polygon -> NewtonPoly.point list
```

`Vertices N` returns the strict lower-hull vertices of `N`.

**Equivalents** Magma V2.30 [`Vertices`](#val-vertices).

### <a name="val-faces"></a>`Faces`

```sml
val Faces : NewtonPoly.polygon -> NewtonPoly.face list
```

`Faces N` returns the faces of `N` ordered by ascending slope.

**Equivalents** Magma V2.30 [`Faces`](#val-faces).

### <a name="val-lowerfaces"></a>`LowerFaces`

```sml
val LowerFaces : NewtonPoly.polygon -> NewtonPoly.face list
```

`LowerFaces N` returns all negative-slope faces of `N`.

**Equivalents** Magma V2.30 [`LowerFaces`](#val-lowerfaces).

### <a name="val-slopes"></a>`Slopes`

```sml
val Slopes : NewtonPoly.polygon -> Rational.t list
```

`Slopes N` returns the ascending list of face slopes of `N`.

**Equivalents** Magma V2.30 [`Slopes`](#val-slopes).

### <a name="val-facefunction"></a>`FaceFunction`

```sml
val FaceFunction :
    'a RingCtx.ring_ctx * {poly : 'a MPoly.mpoly, xVar : int, yVar : int, face : NewtonPoly.face}
    -> 'a PolyCtx.poly
```

`FaceFunction (ctx, {poly, xVar, yVar, face})` computes the univariate face polynomial along `face`.

**Equivalents** Magma V2.30 [`FaceFunction`](#val-facefunction).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-facefunction.poly"></a>`poly` | `'a MPoly.mpoly` |  |
| <a name="fld-facefunction.xvar"></a>`xVar` | `int` |  |
| <a name="fld-facefunction.yvar"></a>`yVar` | `int` |  |
| <a name="fld-facefunction.face"></a>`face` | `NewtonPoly.face` |  |

### <a name="val-puiseuxexpansion"></a>`PuiseuxExpansion`

```sml
val PuiseuxExpansion :
    'k AlgClosure.closure
    * {poly : 'k MPoly.mpoly, xVar : int, yVar : int, precTerms : int, onlyOrigin : bool}
    -> 'k AlgClosure.closure * 'k NewtonPoly.puiseux_branch list
```

`PuiseuxExpansion (ac, {poly, xVar, yVar, precTerms, onlyOrigin})` computes all Puiseux branches of `poly(x, y) = 0`.

**Equivalents** Magma V2.30 [`PuiseuxExpansion`](#val-puiseuxexpansion).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-puiseuxexpansion.poly"></a>`poly` | `'k MPoly.mpoly` |  |
| <a name="fld-puiseuxexpansion.xvar"></a>`xVar` | `int` |  |
| <a name="fld-puiseuxexpansion.yvar"></a>`yVar` | `int` |  |
| <a name="fld-puiseuxexpansion.precterms"></a>`precTerms` | `int` |  |
| <a name="fld-puiseuxexpansion.onlyorigin"></a>`onlyOrigin` | `bool` |  |

### <a name="val-puiseuxplaces"></a>`PuiseuxPlaces`

```sml
val PuiseuxPlaces :
    'k AlgClosure.closure
    * {poly : 'k MPoly.mpoly, xVar : int, yVar : int, precTerms : int, onlyOrigin : bool}
    -> 'k AlgClosure.closure * 'k NewtonPoly.puiseux_branch list
```

`PuiseuxPlaces (ac, {poly, xVar, yVar, precTerms, onlyOrigin})` returns one representative branch per geometric place of `poly(x, y) = 0`.

**Equivalents** Magma V2.30 [`PuiseuxExpansion`](#val-puiseuxexpansion) (conjugacy representatives).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-puiseuxplaces.poly"></a>`poly` | `'k MPoly.mpoly` |  |
| <a name="fld-puiseuxplaces.xvar"></a>`xVar` | `int` |  |
| <a name="fld-puiseuxplaces.yvar"></a>`yVar` | `int` |  |
| <a name="fld-puiseuxplaces.precterms"></a>`precTerms` | `int` |  |
| <a name="fld-puiseuxplaces.onlyorigin"></a>`onlyOrigin` | `bool` |  |

---

<sub>Generated by runedoc from lib/compat/magma/commalg/magma\_nwtn\_pgon\_sig.sml; do not edit.</sub>
