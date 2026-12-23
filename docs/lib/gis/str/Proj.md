# structure Proj

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; [Structures](../structures.md) &rsaquo; **Proj**

|  |  |
| --- | --- |
| Signature | [`PROJ`](../sig/PROJ.md) |
| Status | required |
| Members | 29 |
| Tests | not listed |
| Source | [lib/gis/proj.sml](../../../../lib/gis/proj.sml) |

## Synopsis

```sml
structure Proj :> PROJ
```

Pure-SML PROJ engine: 40 forward/inverse map projections, 3/7/14-parameter
time-dependent Helmert and Molodensky datum transforms, NTv2 `.gsb` binary
shift-grid evaluation, composable pipelines, and Tissot distortion metrics
for `lib/gis` (docs/plans/lib/gis.md, M7).

## Members

What each means is on [`PROJ`](../sig/PROJ.md); the types are this structure's own.

|  | Member | Is |
| --- | --- | --- |
| type | [`grid_provider`](../sig/PROJ.md#type-grid_provider) | `string -> shift_grid option` |
| type | [`shift_grid`](../sig/PROJ.md#type-shift_grid) | *a type of its own* |
| datatype | [`step`](../sig/PROJ.md#type-step) | `AxisSwap` &#124; `UnitScale` &#124; `UnitScale3D` &#124; `PrimeMeridianShift` &#124; `GeodeticToGeocentric` &#124; `GeocentricToGeodetic` &#124; `Helmert3` &#124; `Helmert7` &#124; `Helmert7Inverse` &#124; `Helmert14` &#124; `Helmert14Inverse` &#124; `Molodensky` &#124; `GridShiftForward` &#124; `GridShiftInverse` &#124; `ProjForward` &#124; `ProjInverse` |
| type | [`t`](../sig/PROJ.md#type-t) | *a type of its own* |
| val | [`create`](../sig/PROJ.md#val-create) | `Crs.t * Crs.t -> t` |
| val | [`createWith`](../sig/PROJ.md#val-createwith) | `{epochYear : real option, gridProvider : grid_provider} -> Crs.t * Crs.t -> t` |
| val | [`createWithOptions`](../sig/PROJ.md#val-createwithoptions) | `{alwaysXy : bool, epochYear : real option, gridProvider : grid_provider} -> Crs.t * Crs.t -> t` |
| val | [`emptyGridProvider`](../sig/PROJ.md#val-emptygridprovider) | `grid_provider` |
| val | [`evalShiftGrid`](../sig/PROJ.md#val-evalshiftgrid) | `shift_grid -> real * real -> (real * real) option` |
| val | [`forward`](../sig/PROJ.md#val-forward) | `{a : real, invF : real, name : string} * Crs.proj_method * {aziDeg : real, heightMeters : real, k0 : real, lat0Deg : real, lat1Deg : real, lat2Deg : real, lon0Deg : real, noUoff : bool, rectifiedGridAngleDeg : real, south : bool, sweep : string option, x0 : real, y0 : real, zone : int option} -> real * real -> real * real` |
| val | [`gridProviderFromList`](../sig/PROJ.md#val-gridproviderfromlist) | `(string * shift_grid) list -> grid_provider` |
| val | [`inverse`](../sig/PROJ.md#val-inverse) | `t -> t` |
| val | [`inverseProj`](../sig/PROJ.md#val-inverseproj) | `{a : real, invF : real, name : string} * Crs.proj_method * {aziDeg : real, heightMeters : real, k0 : real, lat0Deg : real, lat1Deg : real, lat2Deg : real, lon0Deg : real, noUoff : bool, rectifiedGridAngleDeg : real, south : bool, sweep : string option, x0 : real, y0 : real, zone : int option} -> real * real -> real * real` |
| val | [`inverseTransform`](../sig/PROJ.md#val-inversetransform) | `t -> {m : real option, x : real, y : real, z : real option} vector -> {m : real option, x : real, y : real, z : real option} vector` |
| val | [`makeShiftGrid`](../sig/PROJ.md#val-makeshiftgrid) | `{cols : int, dLatArcSec : real vector, dLatDeg : real, dLonArcSec : real vector, dLonDeg : real, latMinDeg : real, lonMinDeg : real, rows : int} -> shift_grid` |
| val | [`makeShiftGridWithSubgrids`](../sig/PROJ.md#val-makeshiftgridwithsubgrids) | `{cols : int, dLatArcSec : real vector, dLatDeg : real, dLonArcSec : real vector, dLonDeg : real, latMinDeg : real, lonMinDeg : real, name : string, rows : int, subGrids : shift_grid list} -> shift_grid` |
| val | [`parseNtv2Gsb`](../sig/PROJ.md#val-parsentv2gsb) | `Word8Vector.vector -> shift_grid` |
| val | [`pipeline`](../sig/PROJ.md#val-pipeline) | `step list -> t` |
| val | [`pipelineWith`](../sig/PROJ.md#val-pipelinewith) | `{source : Crs.t option, steps : step list, target : Crs.t option} -> t` |
| val | [`scaleFactors`](../sig/PROJ.md#val-scalefactors) | `Crs.t -> real * real -> {angularDistortionRad : real, h : real, k : real, meridianConvergenceRad : real, s : real}` |
| val | [`shiftGridInfo`](../sig/PROJ.md#val-shiftgridinfo) | `shift_grid -> {cols : int, dLatDeg : real, dLonDeg : real, latMinDeg : real, lonMinDeg : real, name : string, rows : int, subGridCount : int}` |
| val | [`sourceCrs`](../sig/PROJ.md#val-sourcecrs) | `t -> Crs.t option` |
| val | [`steps`](../sig/PROJ.md#val-steps) | `t -> step list` |
| val | [`targetCrs`](../sig/PROJ.md#val-targetcrs) | `t -> Crs.t option` |
| val | [`tissotIndicatrix`](../sig/PROJ.md#val-tissotindicatrix) | `Crs.t -> real * real -> {areaScale : real, azimuthRad : real, maxAngularDistortionDeg : real, semiMajor : real, semiMinor : real}` |
| val | [`transform`](../sig/PROJ.md#val-transform) | `t -> {m : real option, x : real, y : real, z : real option} vector -> {m : real option, x : real, y : real, z : real option} vector` |
| val | [`transformCoord`](../sig/PROJ.md#val-transformcoord) | `t -> {m : real option, x : real, y : real, z : real option} -> {m : real option, x : real, y : real, z : real option}` |
| val | [`transformGeom`](../sig/PROJ.md#val-transformgeom) | `t -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |
| val | [`transformGeomWith`](../sig/PROJ.md#val-transformgeomwith) | `{densifyMaxErrorMeters : real option, maxSubdivisions : int} -> t -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option} -> {dim : GeoGeom.dim, geom : GeoGeom.geom, srid : int option}` |

---

<sub>Generated by runedoc from lib/gis/proj.sml; do not edit.</sub>
