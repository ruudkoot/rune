# signature GEO_VALID

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **GEO_VALID**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/gis/geo\_valid\_sig.sml](../../../../lib/gis/geo_valid_sig.sml) |

## Synopsis

```sml
signature GEO_VALID
structure GeoValid :> GEO_VALID
```

| Implementation |  | Source |
| --- | --- | --- |
| [`GeoValid`](../str/GeoValid.md) | OGC validity checking with witness diagnostics, geometry repair, polyline/polygon simplification, and segmentization (docs/plans/lib/gis.md, M4). | [lib/gis/geo\_valid.sml](../../../../lib/gis/geo_valid.sml) |

OGC validity checking with witness diagnostics, geometry repair,
polyline/polygon simplification, and segmentization for `lib/gis`.

## Contents

[Validity inspection and repair](#validity-inspection-and-repair) &middot;
[Simplification and densification](#simplification-and-densification)

## Interface

<pre>
signature GEO_VALID =
sig
  datatype <a href="#type-invalid_reason">invalid_reason</a> =
      <a href="#con-valid">Valid</a>
    | <a href="#con-nonfinitecoord">NonFiniteCoord</a>
    | <a href="#con-toofewpoints">TooFewPoints</a>
    | <a href="#con-unclosedring">UnclosedRing</a>
    | <a href="#con-repeatedpoint">RepeatedPoint</a>
    | <a href="#con-ringselfintersection">RingSelfIntersection</a>
    | <a href="#con-selfintersection">SelfIntersection</a>
    | <a href="#con-holeoutsideshell">HoleOutsideShell</a>
    | <a href="#con-nestedholes">NestedHoles</a>
    | <a href="#con-nestedshells">NestedShells</a>
    | <a href="#con-disconnectedinterior">DisconnectedInterior</a>
  type <a href="#type-validity">validity</a> = {
    <a href="#fld-validity.valid">valid</a> : bool,
    <a href="#fld-validity.reason">reason</a> : invalid_reason,
    <a href="#fld-validity.message">message</a> : string,
    <a href="#fld-validity.witness">witness</a> : GeoGeom.coord option
  }
  val <a href="#val-reasonname">reasonName</a> : invalid_reason -&gt; string
  val <a href="#val-isvalid">isValid</a> : GeoGeom.t -&gt; bool
  val <a href="#val-isvaliddetail">isValidDetail</a> : GeoGeom.t -&gt; validity
  val <a href="#val-makevalid">makeValid</a> : GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-simplifydouglaspeucker">simplifyDouglasPeucker</a> : real * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-simplifyvisvalingam">simplifyVisvalingam</a> : real * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-simplifypreservetopology">simplifyPreserveTopology</a> : real * GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-segmentize">segmentize</a> : real * GeoGeom.t -&gt; GeoGeom.t
end
</pre>

### <a name="type-invalid_reason"></a>`invalid_reason`

```sml
datatype invalid_reason =
    Valid
  | NonFiniteCoord
  | TooFewPoints
  | UnclosedRing
  | RepeatedPoint
  | RingSelfIntersection
  | SelfIntersection
  | HoleOutsideShell
  | NestedHoles
  | NestedShells
  | DisconnectedInterior
```

Detailed classification of OGC Simple Features validity status.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-valid"></a>`Valid` |  | Geometry satisfies all OGC Simple Features validity rules. |
| <a name="con-nonfinitecoord"></a>`NonFiniteCoord` |  | Contains `NaN` or infinite coordinate values. |
| <a name="con-toofewpoints"></a>`TooFewPoints` |  | Line or ring has too few coordinates. |
| <a name="con-unclosedring"></a>`UnclosedRing` |  | Polygon ring start and end coordinates differ. |
| <a name="con-repeatedpoint"></a>`RepeatedPoint` |  | Polygon ring collapses due to repeated vertices. |
| <a name="con-ringselfintersection"></a>`RingSelfIntersection` |  | A single polygon ring crosses or touches itself. |
| <a name="con-selfintersection"></a>`SelfIntersection` |  | Distinct rings or parts cross or overlap illegally. |
| <a name="con-holeoutsideshell"></a>`HoleOutsideShell` |  | Polygon hole extends outside its exterior ring. |
| <a name="con-nestedholes"></a>`NestedHoles` |  | One polygon hole lies inside another hole. |
| <a name="con-nestedshells"></a>`NestedShells` |  | One MultiPolygon shell lies inside another polygon interior. |
| <a name="con-disconnectedinterior"></a>`DisconnectedInterior` |  | Holes pinch a polygon interior into disconnected regions. |

### <a name="type-validity"></a>`validity`

```sml
type validity = {
  valid : bool,
  reason : invalid_reason,
  message : string,
  witness : GeoGeom.coord option
}
```

Structured validity report with diagnostic message and optional witness coordinate.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-validity.valid"></a>`valid` | `bool` |  |
| <a name="fld-validity.reason"></a>`reason` | `invalid_reason` |  |
| <a name="fld-validity.message"></a>`message` | `string` |  |
| <a name="fld-validity.witness"></a>`witness` | `GeoGeom.coord option` |  |

## Validity inspection and repair

### <a name="val-reasonname"></a>`reasonName`

```sml
val reasonName : invalid_reason -> string
```

`reasonName r` returns the canonical constructor name of `r`.

**Example** `reasonName Valid = "Valid"`

### <a name="val-isvalid"></a>`isValid`

```sml
val isValid : GeoGeom.t -> bool
```

`isValid g` returns `true` iff `g` is a valid OGC Simple Features geometry.

**Example** `isValid (Wkt.fromString "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0))")`

### <a name="val-isvaliddetail"></a>`isValidDetail`

```sml
val isValidDetail : GeoGeom.t -> validity
```

`isValidDetail g` validates `g` and returns `{valid, reason, message, witness}`.

**Example** `not (#valid (isValidDetail (Wkt.fromString "POLYGON ((0 0, 2 2, 2 0, 0 2, 0 0))")))`

### <a name="val-makevalid"></a>`makeValid`

```sml
val makeValid : GeoGeom.t -> GeoGeom.t
```

`makeValid g` repairs invalid geometry `g` into a valid [`GeoGeom.t`](../sig/GEO_GEOM.md#type-t) preserving SRID.

**Example** `isValid (makeValid (Wkt.fromString "POLYGON ((0 0, 2 2, 2 0, 0 2, 0 0))"))`

## Simplification and densification

### <a name="val-simplifydouglaspeucker"></a>`simplifyDouglasPeucker`

```sml
val simplifyDouglasPeucker : real * GeoGeom.t -> GeoGeom.t
```

`simplifyDouglasPeucker (tol, g)` simplifies `g` with perpendicular distance tolerance `tol`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `tol < 0.0` or non-finite.

**Example** `GeoGeom.coordCount (simplifyDouglasPeucker (0.5, Wkt.fromString "LINESTRING (0 0, 1 0.1, 2 0)")) = 2`

### <a name="val-simplifyvisvalingam"></a>`simplifyVisvalingam`

```sml
val simplifyVisvalingam : real * GeoGeom.t -> GeoGeom.t
```

`simplifyVisvalingam (minArea, g)` simplifies `g` by Visvalingam-Whyatt effective area `minArea`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `minArea < 0.0` or non-finite.

**Example** `GeoGeom.coordCount (simplifyVisvalingam (0.5, Wkt.fromString "LINESTRING (0 0, 1 0.2, 2 0)")) = 2`

### <a name="val-simplifypreservetopology"></a>`simplifyPreserveTopology`

```sml
val simplifyPreserveTopology : real * GeoGeom.t -> GeoGeom.t
```

`simplifyPreserveTopology (tol, g)` simplifies `g` within `tol` while preserving topology.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `tol < 0.0` or non-finite.

**Example** `isValid (simplifyPreserveTopology (0.5, Wkt.fromString "POLYGON ((0 0, 2 0.1, 4 0, 4 4, 0 4, 0 0))"))`

### <a name="val-segmentize"></a>`segmentize`

```sml
val segmentize : real * GeoGeom.t -> GeoGeom.t
```

`segmentize (maxSegLen, g)` subdivides every segment longer than `maxSegLen`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidGeometry` if `maxSegLen <= 0.0` or non-finite.

**Example** `GeoGeom.coordCount (segmentize (1.0, Wkt.fromString "LINESTRING (0 0, 3 0)")) = 4`

## See also

[`GEO_GEOM`](../sig/GEO_GEOM.md), [`GEO_TOPO`](../sig/GEO_TOPO.md), [`GEO_OVERLAY`](../sig/GEO_OVERLAY.md)

---

<sub>Generated by runedoc from lib/gis/geo\_valid\_sig.sml; do not edit.</sub>
