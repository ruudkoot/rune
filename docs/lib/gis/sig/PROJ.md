# signature PROJ

[Geospatial and GIS](../README.md) &rsaquo; Geospatial and GIS &rsaquo; **PROJ**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 29 of 29 entries documented |
| Tests | not listed |
| Source | [lib/gis/proj\_sig.sml](../../../../lib/gis/proj_sig.sml) |

## Synopsis

```sml
signature PROJ
structure Proj :> PROJ
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Proj`](../str/Proj.md) | Pure-SML PROJ engine: 40 forward/inverse map projections, 3/7/14-parameter time-dependent Helmert and Molodensky datum transforms, NTv2 `.gsb` binary shift-grid evaluation, composable pipelines, and Tissot distortion metrics for `lib/gis` (docs/plans/lib/gis.md, M7). | [lib/gis/proj.sml](../../../../lib/gis/proj.sml) |

Composable PROJ transformation pipelines, 3/7/14-parameter Helmert and
Molodensky datum shifts, NTv2 shift-grid evaluation, 40 map projections,
and Tissot distortion metrics for `lib/gis`.

## Contents

[Binary shift grids and pure grid providers](#binary-shift-grids-and-pure-grid-providers) &middot;
[Direct map projection kernels](#direct-map-projection-kernels) &middot;
[Composable transformation pipelines](#composable-transformation-pipelines) &middot;
[Differential distortion metrics](#differential-distortion-metrics)

## Interface

<pre>
signature PROJ =
sig
  type <a href="#type-shift_grid">shift_grid</a>
  type <a href="#type-grid_provider">grid_provider</a> = string -&gt; shift_grid option
  val <a href="#val-makeshiftgrid">makeShiftGrid</a> : {
    <a href="#fld-makeshiftgrid.lonmindeg">lonMinDeg</a> : real,
    <a href="#fld-makeshiftgrid.latmindeg">latMinDeg</a> : real,
    <a href="#fld-makeshiftgrid.dlondeg">dLonDeg</a> : real,
    <a href="#fld-makeshiftgrid.dlatdeg">dLatDeg</a> : real,
    <a href="#fld-makeshiftgrid.cols">cols</a> : int,
    <a href="#fld-makeshiftgrid.rows">rows</a> : int,
    <a href="#fld-makeshiftgrid.dlonarcsec">dLonArcSec</a> : real vector,
    <a href="#fld-makeshiftgrid.dlatarcsec">dLatArcSec</a> : real vector
  } -&gt; shift_grid
  val <a href="#val-makeshiftgridwithsubgrids">makeShiftGridWithSubgrids</a> : {
    <a href="#fld-makeshiftgridwithsubgrids.name">name</a> : string,
    <a href="#fld-makeshiftgridwithsubgrids.lonmindeg">lonMinDeg</a> : real,
    <a href="#fld-makeshiftgridwithsubgrids.latmindeg">latMinDeg</a> : real,
    <a href="#fld-makeshiftgridwithsubgrids.dlondeg">dLonDeg</a> : real,
    <a href="#fld-makeshiftgridwithsubgrids.dlatdeg">dLatDeg</a> : real,
    <a href="#fld-makeshiftgridwithsubgrids.cols">cols</a> : int,
    <a href="#fld-makeshiftgridwithsubgrids.rows">rows</a> : int,
    <a href="#fld-makeshiftgridwithsubgrids.dlonarcsec">dLonArcSec</a> : real vector,
    <a href="#fld-makeshiftgridwithsubgrids.dlatarcsec">dLatArcSec</a> : real vector,
    <a href="#fld-makeshiftgridwithsubgrids.subgrids">subGrids</a> : shift_grid list
  } -&gt; shift_grid
  val <a href="#val-parsentv2gsb">parseNtv2Gsb</a> : Word8Vector.vector -&gt; shift_grid
  val <a href="#val-evalshiftgrid">evalShiftGrid</a> : shift_grid -&gt; real * real -&gt; (real * real) option
  val <a href="#val-shiftgridinfo">shiftGridInfo</a> : shift_grid -&gt; {
    <a href="#fld-shiftgridinfo.name">name</a> : string,
    <a href="#fld-shiftgridinfo.lonmindeg">lonMinDeg</a> : real,
    <a href="#fld-shiftgridinfo.latmindeg">latMinDeg</a> : real,
    <a href="#fld-shiftgridinfo.dlondeg">dLonDeg</a> : real,
    <a href="#fld-shiftgridinfo.dlatdeg">dLatDeg</a> : real,
    <a href="#fld-shiftgridinfo.cols">cols</a> : int,
    <a href="#fld-shiftgridinfo.rows">rows</a> : int,
    <a href="#fld-shiftgridinfo.subgridcount">subGridCount</a> : int
  }
  val <a href="#val-emptygridprovider">emptyGridProvider</a> : grid_provider
  val <a href="#val-gridproviderfromlist">gridProviderFromList</a> : (string * shift_grid) list -&gt; grid_provider
  val <a href="#val-forward">forward</a> : Geodesy.ellipsoid * Crs.proj_method * Crs.proj_params -&gt; real * real -&gt; real * real
  val <a href="#val-inverseproj">inverseProj</a> : Geodesy.ellipsoid * Crs.proj_method * Crs.proj_params -&gt; real * real -&gt; real * real
  datatype <a href="#type-step">step</a> =
      <a href="#con-axisswap">AxisSwap</a>
    | <a href="#con-unitscale">UnitScale</a> of real
    | <a href="#con-unitscale3d">UnitScale3D</a> of real * real
    | <a href="#con-primemeridianshift">PrimeMeridianShift</a> of real
    | <a href="#con-geodetictogeocentric">GeodeticToGeocentric</a> of Geodesy.ellipsoid
    | <a href="#con-geocentrictogeodetic">GeocentricToGeodetic</a> of Geodesy.ellipsoid
    | <a href="#con-helmert3">Helmert3</a> of {<a href="#fld-helmert3.dx">dx</a> : real, <a href="#fld-helmert3.dy">dy</a> : real, <a href="#fld-helmert3.dz">dz</a> : real}
    | <a href="#con-helmert7">Helmert7</a> of {
        <a href="#fld-helmert7.dx">dx</a> : real, <a href="#fld-helmert7.dy">dy</a> : real, <a href="#fld-helmert7.dz">dz</a> : real,
        <a href="#fld-helmert7.rx">rx</a> : real, <a href="#fld-helmert7.ry">ry</a> : real, <a href="#fld-helmert7.rz">rz</a> : real,
        <a href="#fld-helmert7.ds">ds</a> : real
      }
    | <a href="#con-helmert7inverse">Helmert7Inverse</a> of {
        <a href="#fld-helmert7inverse.dx">dx</a> : real, <a href="#fld-helmert7inverse.dy">dy</a> : real, <a href="#fld-helmert7inverse.dz">dz</a> : real,
        <a href="#fld-helmert7inverse.rx">rx</a> : real, <a href="#fld-helmert7inverse.ry">ry</a> : real, <a href="#fld-helmert7inverse.rz">rz</a> : real,
        <a href="#fld-helmert7inverse.ds">ds</a> : real
      }
    | <a href="#con-helmert14">Helmert14</a> of {
        <a href="#fld-helmert14.dx">dx</a> : real, <a href="#fld-helmert14.dy">dy</a> : real, <a href="#fld-helmert14.dz">dz</a> : real,
        <a href="#fld-helmert14.rx">rx</a> : real, <a href="#fld-helmert14.ry">ry</a> : real, <a href="#fld-helmert14.rz">rz</a> : real,
        <a href="#fld-helmert14.ds">ds</a> : real,
        <a href="#fld-helmert14.ddx">ddx</a> : real, <a href="#fld-helmert14.ddy">ddy</a> : real, <a href="#fld-helmert14.ddz">ddz</a> : real,
        <a href="#fld-helmert14.drx">drx</a> : real, <a href="#fld-helmert14.dry">dry</a> : real, <a href="#fld-helmert14.drz">drz</a> : real,
        <a href="#fld-helmert14.dds">dds</a> : real,
        <a href="#fld-helmert14.epoch0">epoch0</a> : real,
        <a href="#fld-helmert14.targetepoch">targetEpoch</a> : real
      }
    | <a href="#con-helmert14inverse">Helmert14Inverse</a> of {
        <a href="#fld-helmert14inverse.dx">dx</a> : real, <a href="#fld-helmert14inverse.dy">dy</a> : real, <a href="#fld-helmert14inverse.dz">dz</a> : real,
        <a href="#fld-helmert14inverse.rx">rx</a> : real, <a href="#fld-helmert14inverse.ry">ry</a> : real, <a href="#fld-helmert14inverse.rz">rz</a> : real,
        <a href="#fld-helmert14inverse.ds">ds</a> : real,
        <a href="#fld-helmert14inverse.ddx">ddx</a> : real, <a href="#fld-helmert14inverse.ddy">ddy</a> : real, <a href="#fld-helmert14inverse.ddz">ddz</a> : real,
        <a href="#fld-helmert14inverse.drx">drx</a> : real, <a href="#fld-helmert14inverse.dry">dry</a> : real, <a href="#fld-helmert14inverse.drz">drz</a> : real,
        <a href="#fld-helmert14inverse.dds">dds</a> : real,
        <a href="#fld-helmert14inverse.epoch0">epoch0</a> : real,
        <a href="#fld-helmert14inverse.targetepoch">targetEpoch</a> : real
      }
    | <a href="#con-molodensky">Molodensky</a> of {
        <a href="#fld-molodensky.src">src</a> : Geodesy.ellipsoid,
        <a href="#fld-molodensky.dst">dst</a> : Geodesy.ellipsoid,
        <a href="#fld-molodensky.dx">dx</a> : real,
        <a href="#fld-molodensky.dy">dy</a> : real,
        <a href="#fld-molodensky.dz">dz</a> : real,
        <a href="#fld-molodensky.abridged">abridged</a> : bool
      }
    | <a href="#con-gridshiftforward">GridShiftForward</a> of shift_grid
    | <a href="#con-gridshiftinverse">GridShiftInverse</a> of shift_grid
    | <a href="#con-projforward">ProjForward</a> of {
        <a href="#fld-projforward.ellipsoid">ellipsoid</a> : Geodesy.ellipsoid,
        <a href="#fld-projforward.method">method</a> : Crs.proj_method,
        <a href="#fld-projforward.params">params</a> : Crs.proj_params
      }
    | <a href="#con-projinverse">ProjInverse</a> of {
        <a href="#fld-projinverse.ellipsoid">ellipsoid</a> : Geodesy.ellipsoid,
        <a href="#fld-projinverse.method">method</a> : Crs.proj_method,
        <a href="#fld-projinverse.params">params</a> : Crs.proj_params
      }
  type <a href="#type-t">t</a>
  val <a href="#val-create">create</a> : Crs.t * Crs.t -&gt; t
  val <a href="#val-createwith">createWith</a> : {
    <a href="#fld-createwith.gridprovider">gridProvider</a> : grid_provider,
    <a href="#fld-createwith.epochyear">epochYear</a> : real option
  } -&gt; Crs.t * Crs.t -&gt; t
  val <a href="#val-createwithoptions">createWithOptions</a> : {
    <a href="#fld-createwithoptions.gridprovider">gridProvider</a> : grid_provider,
    <a href="#fld-createwithoptions.epochyear">epochYear</a> : real option,
    <a href="#fld-createwithoptions.alwaysxy">alwaysXy</a> : bool
  } -&gt; Crs.t * Crs.t -&gt; t
  val <a href="#val-pipeline">pipeline</a> : step list -&gt; t
  val <a href="#val-pipelinewith">pipelineWith</a> : {
    <a href="#fld-pipelinewith.source">source</a> : Crs.t option,
    <a href="#fld-pipelinewith.target">target</a> : Crs.t option,
    <a href="#fld-pipelinewith.steps">steps</a> : step list
  } -&gt; t
  val <a href="#val-steps">steps</a> : t -&gt; step list
  val <a href="#val-sourcecrs">sourceCrs</a> : t -&gt; Crs.t option
  val <a href="#val-targetcrs">targetCrs</a> : t -&gt; Crs.t option
  val <a href="#val-inverse">inverse</a> : t -&gt; t
  val <a href="#val-transformcoord">transformCoord</a> : t -&gt; GeoGeom.coord -&gt; GeoGeom.coord
  val <a href="#val-transform">transform</a> : t -&gt; GeoGeom.coord vector -&gt; GeoGeom.coord vector
  val <a href="#val-inversetransform">inverseTransform</a> : t -&gt; GeoGeom.coord vector -&gt; GeoGeom.coord vector
  val <a href="#val-transformgeom">transformGeom</a> : t -&gt; GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-transformgeomwith">transformGeomWith</a> : {
    <a href="#fld-transformgeomwith.densifymaxerrormeters">densifyMaxErrorMeters</a> : real option,
    <a href="#fld-transformgeomwith.maxsubdivisions">maxSubdivisions</a> : int
  } -&gt; t -&gt; GeoGeom.t -&gt; GeoGeom.t
  val <a href="#val-scalefactors">scaleFactors</a> : Crs.t -&gt; real * real -&gt; {
    <a href="#fld-scalefactors.h">h</a> : real,
    <a href="#fld-scalefactors.k">k</a> : real,
    <a href="#fld-scalefactors.s">s</a> : real,
    <a href="#fld-scalefactors.angulardistortionrad">angularDistortionRad</a> : real,
    <a href="#fld-scalefactors.meridianconvergencerad">meridianConvergenceRad</a> : real
  }
  val <a href="#val-tissotindicatrix">tissotIndicatrix</a> : Crs.t -&gt; real * real -&gt; {
    <a href="#fld-tissotindicatrix.semimajor">semiMajor</a> : real,
    <a href="#fld-tissotindicatrix.semiminor">semiMinor</a> : real,
    <a href="#fld-tissotindicatrix.areascale">areaScale</a> : real,
    <a href="#fld-tissotindicatrix.maxangulardistortiondeg">maxAngularDistortionDeg</a> : real,
    <a href="#fld-tissotindicatrix.azimuthrad">azimuthRad</a> : real
  }
end
</pre>

## Binary shift grids and pure grid providers

### <a name="type-shift_grid"></a>`shift_grid`

```sml
type shift_grid
```

Regular latitude-longitude datum shift grid with optional nested child sub-grids.

### <a name="type-grid_provider"></a>`grid_provider`

```sml
type grid_provider = string -> shift_grid option
```

Pure callback resolving a grid identifier (e.g. `"OSTN15"`) to a loaded [`shift_grid`](#type-shift_grid).

### <a name="val-makeshiftgrid"></a>`makeShiftGrid`

```sml
val makeShiftGrid : {
  lonMinDeg : real,
  latMinDeg : real,
  dLonDeg : real,
  dLatDeg : real,
  cols : int,
  rows : int,
  dLonArcSec : real vector,
  dLatArcSec : real vector
} -> shift_grid
```

`makeShiftGrid spec` constructs a datum shift grid from row-major east/north arcsecond shifts.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `DatumUnsupported` or `LimitExceeded` if dimensions or vectors are invalid.

**Example** `let val g = Proj.makeShiftGrid {lonMinDeg = 0.0, latMinDeg = 0.0, dLonDeg = 1.0, dLatDeg = 1.0, cols = 2, rows = 2, dLonArcSec = Vector.fromList [1.0, 1.0, 1.0, 1.0], dLatArcSec = Vector.fromList [2.0, 2.0, 2.0, 2.0]} in isSome (Proj.evalShiftGrid g (0.5, 0.5)) end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeshiftgrid.lonmindeg"></a>`lonMinDeg` | `real` |  |
| <a name="fld-makeshiftgrid.latmindeg"></a>`latMinDeg` | `real` |  |
| <a name="fld-makeshiftgrid.dlondeg"></a>`dLonDeg` | `real` |  |
| <a name="fld-makeshiftgrid.dlatdeg"></a>`dLatDeg` | `real` |  |
| <a name="fld-makeshiftgrid.cols"></a>`cols` | `int` |  |
| <a name="fld-makeshiftgrid.rows"></a>`rows` | `int` |  |
| <a name="fld-makeshiftgrid.dlonarcsec"></a>`dLonArcSec` | `real vector` |  |
| <a name="fld-makeshiftgrid.dlatarcsec"></a>`dLatArcSec` | `real vector` |  |

### <a name="val-makeshiftgridwithsubgrids"></a>`makeShiftGridWithSubgrids`

```sml
val makeShiftGridWithSubgrids : {
  name : string,
  lonMinDeg : real,
  latMinDeg : real,
  dLonDeg : real,
  dLatDeg : real,
  cols : int,
  rows : int,
  dLonArcSec : real vector,
  dLatArcSec : real vector,
  subGrids : shift_grid list
} -> shift_grid
```

`makeShiftGridWithSubgrids spec` constructs a named shift grid carrying finer child sub-grids.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `DatumUnsupported` or `LimitExceeded` on invalid grid dimensions.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-makeshiftgridwithsubgrids.name"></a>`name` | `string` |  |
| <a name="fld-makeshiftgridwithsubgrids.lonmindeg"></a>`lonMinDeg` | `real` |  |
| <a name="fld-makeshiftgridwithsubgrids.latmindeg"></a>`latMinDeg` | `real` |  |
| <a name="fld-makeshiftgridwithsubgrids.dlondeg"></a>`dLonDeg` | `real` |  |
| <a name="fld-makeshiftgridwithsubgrids.dlatdeg"></a>`dLatDeg` | `real` |  |
| <a name="fld-makeshiftgridwithsubgrids.cols"></a>`cols` | `int` |  |
| <a name="fld-makeshiftgridwithsubgrids.rows"></a>`rows` | `int` |  |
| <a name="fld-makeshiftgridwithsubgrids.dlonarcsec"></a>`dLonArcSec` | `real vector` |  |
| <a name="fld-makeshiftgridwithsubgrids.dlatarcsec"></a>`dLatArcSec` | `real vector` |  |
| <a name="fld-makeshiftgridwithsubgrids.subgrids"></a>`subGrids` | `shift_grid list` |  |

### <a name="val-parsentv2gsb"></a>`parseNtv2Gsb`

```sml
val parseNtv2Gsb : Word8Vector.vector -> shift_grid
```

`parseNtv2Gsb bytes` parses an NTv2 `.gsb` binary shift-grid file (little- or big-endian).

Supports parent grids and finer child sub-grids with strict bounds checks.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `FormatError`, `DatumUnsupported`, or `LimitExceeded` on malformed input.

### <a name="val-evalshiftgrid"></a>`evalShiftGrid`

```sml
val evalShiftGrid : shift_grid -> real * real -> (real * real) option
```

`evalShiftGrid grid (lonDeg, latDeg)` bilinearly evaluates `(dLonArcSec, dLatArcSec)` at `(lonDeg, latDeg)`.

Prefers the finest matching child sub-grid when overlapping sub-grids are present.

### <a name="val-shiftgridinfo"></a>`shiftGridInfo`

```sml
val shiftGridInfo : shift_grid -> {
  name : string,
  lonMinDeg : real,
  latMinDeg : real,
  dLonDeg : real,
  dLatDeg : real,
  cols : int,
  rows : int,
  subGridCount : int
}
```

`shiftGridInfo grid` returns the header metadata and child sub-grid count of `grid`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-shiftgridinfo.name"></a>`name` | `string` |  |
| <a name="fld-shiftgridinfo.lonmindeg"></a>`lonMinDeg` | `real` |  |
| <a name="fld-shiftgridinfo.latmindeg"></a>`latMinDeg` | `real` |  |
| <a name="fld-shiftgridinfo.dlondeg"></a>`dLonDeg` | `real` |  |
| <a name="fld-shiftgridinfo.dlatdeg"></a>`dLatDeg` | `real` |  |
| <a name="fld-shiftgridinfo.cols"></a>`cols` | `int` |  |
| <a name="fld-shiftgridinfo.rows"></a>`rows` | `int` |  |
| <a name="fld-shiftgridinfo.subgridcount"></a>`subGridCount` | `int` |  |

### <a name="val-emptygridprovider"></a>`emptyGridProvider`

```sml
val emptyGridProvider : grid_provider
```

Default pure grid provider returning `NONE` for all grid names.

### <a name="val-gridproviderfromlist"></a>`gridProviderFromList`

```sml
val gridProviderFromList : (string * shift_grid) list -> grid_provider
```

`gridProviderFromList entries` builds a [`grid_provider`](#type-grid_provider) from `(name, shift_grid)` pairs.

## Direct map projection kernels

### <a name="val-forward"></a>`forward`

```sml
val forward : Geodesy.ellipsoid * Crs.proj_method * Crs.proj_params -> real * real -> real * real
```

`forward (ell, method, params) (lonDeg, latDeg)` projects geographic degrees to `(xMeters, yMeters)`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` outside the valid mathematical domain.

**Example** `let val (x, y) = Proj.forward (Geodesy.wgs84, Crs.WebMercator, Crs.defaultProjParams) (0.0, 0.0) in Real.abs x < 1.0e~9 andalso Real.abs y < 1.0e~9 end`

### <a name="val-inverseproj"></a>`inverseProj`

```sml
val inverseProj : Geodesy.ellipsoid * Crs.proj_method * Crs.proj_params -> real * real -> real * real
```

`inverseProj (ell, method, params) (xMeters, yMeters)` unprojects metres to `(lonDeg, latDeg)`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` if `(xMeters, yMeters)` is outside the inverse domain.

**Example** `let val (lon, lat) = Proj.inverseProj (Geodesy.wgs84, Crs.WebMercator, Crs.defaultProjParams) (0.0, 0.0) in Real.abs lon < 1.0e~9 andalso Real.abs lat < 1.0e~9 end`

## Composable transformation pipelines

### <a name="type-step"></a>`step`

```sml
datatype step =
    AxisSwap
  | UnitScale of real
  | UnitScale3D of real * real
  | PrimeMeridianShift of real
  | GeodeticToGeocentric of Geodesy.ellipsoid
  | GeocentricToGeodetic of Geodesy.ellipsoid
  | Helmert3 of {dx : real, dy : real, dz : real}
  | Helmert7 of {
      dx : real, dy : real, dz : real,
      rx : real, ry : real, rz : real,
      ds : real
    }
  | Helmert7Inverse of {
      dx : real, dy : real, dz : real,
      rx : real, ry : real, rz : real,
      ds : real
    }
  | Helmert14 of {
      dx : real, dy : real, dz : real,
      rx : real, ry : real, rz : real,
      ds : real,
      ddx : real, ddy : real, ddz : real,
      drx : real, dry : real, drz : real,
      dds : real,
      epoch0 : real,
      targetEpoch : real
    }
  | Helmert14Inverse of {
      dx : real, dy : real, dz : real,
      rx : real, ry : real, rz : real,
      ds : real,
      ddx : real, ddy : real, ddz : real,
      drx : real, dry : real, drz : real,
      dds : real,
      epoch0 : real,
      targetEpoch : real
    }
  | Molodensky of {
      src : Geodesy.ellipsoid,
      dst : Geodesy.ellipsoid,
      dx : real,
      dy : real,
      dz : real,
      abridged : bool
    }
  | GridShiftForward of shift_grid
  | GridShiftInverse of shift_grid
  | ProjForward of {
      ellipsoid : Geodesy.ellipsoid,
      method : Crs.proj_method,
      params : Crs.proj_params
    }
  | ProjInverse of {
      ellipsoid : Geodesy.ellipsoid,
      method : Crs.proj_method,
      params : Crs.proj_params
    }
```

Atomic coordinate transformation step inside a PROJ pipeline.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-axisswap"></a>`AxisSwap` |  |  |
| <a name="con-unitscale"></a>`UnitScale` | `real` |  |
| <a name="con-unitscale3d"></a>`UnitScale3D` | `real * real` |  |
| <a name="con-primemeridianshift"></a>`PrimeMeridianShift` | `real` |  |
| <a name="con-geodetictogeocentric"></a>`GeodeticToGeocentric` | `Geodesy.ellipsoid` |  |
| <a name="con-geocentrictogeodetic"></a>`GeocentricToGeodetic` | `Geodesy.ellipsoid` |  |
| <a name="con-helmert3"></a>`Helmert3` | `{dx : real, dy : real, dz : real}` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert3.dx"></a>`dx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert3.dy"></a>`dy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert3.dz"></a>`dz` | `real` |  |
| <a name="con-helmert7"></a>`Helmert7` | `{ dx : real, dy : real, dz : real, rx : real, ry : real, rz : real, ds : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.dx"></a>`dx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.dy"></a>`dy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.dz"></a>`dz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.rx"></a>`rx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.ry"></a>`ry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.rz"></a>`rz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7.ds"></a>`ds` | `real` |  |
| <a name="con-helmert7inverse"></a>`Helmert7Inverse` | `{ dx : real, dy : real, dz : real, rx : real, ry : real, rz : real, ds : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7inverse.dx"></a>`dx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7inverse.dy"></a>`dy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7inverse.dz"></a>`dz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7inverse.rx"></a>`rx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7inverse.ry"></a>`ry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7inverse.rz"></a>`rz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert7inverse.ds"></a>`ds` | `real` |  |
| <a name="con-helmert14"></a>`Helmert14` | `{ dx : real, dy : real, dz : real, rx : real, ry : real, rz : real, ds : real, ddx : real, ddy : real, ddz : real, drx : real, dry : real, drz : real, dds : real, epoch0 : real, targetEpoch : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.dx"></a>`dx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.dy"></a>`dy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.dz"></a>`dz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.rx"></a>`rx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.ry"></a>`ry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.rz"></a>`rz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.ds"></a>`ds` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.ddx"></a>`ddx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.ddy"></a>`ddy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.ddz"></a>`ddz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.drx"></a>`drx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.dry"></a>`dry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.drz"></a>`drz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.dds"></a>`dds` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.epoch0"></a>`epoch0` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14.targetepoch"></a>`targetEpoch` | `real` |  |
| <a name="con-helmert14inverse"></a>`Helmert14Inverse` | `{ dx : real, dy : real, dz : real, rx : real, ry : real, rz : real, ds : real, ddx : real, ddy : real, ddz : real, drx : real, dry : real, drz : real, dds : real, epoch0 : real, targetEpoch : real }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.dx"></a>`dx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.dy"></a>`dy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.dz"></a>`dz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.rx"></a>`rx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.ry"></a>`ry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.rz"></a>`rz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.ds"></a>`ds` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.ddx"></a>`ddx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.ddy"></a>`ddy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.ddz"></a>`ddz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.drx"></a>`drx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.dry"></a>`dry` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.drz"></a>`drz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.dds"></a>`dds` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.epoch0"></a>`epoch0` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-helmert14inverse.targetepoch"></a>`targetEpoch` | `real` |  |
| <a name="con-molodensky"></a>`Molodensky` | `{ src : Geodesy.ellipsoid, dst : Geodesy.ellipsoid, dx : real, dy : real, dz : real, abridged : bool }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-molodensky.src"></a>`src` | `Geodesy.ellipsoid` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-molodensky.dst"></a>`dst` | `Geodesy.ellipsoid` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-molodensky.dx"></a>`dx` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-molodensky.dy"></a>`dy` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-molodensky.dz"></a>`dz` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-molodensky.abridged"></a>`abridged` | `bool` |  |
| <a name="con-gridshiftforward"></a>`GridShiftForward` | `shift_grid` |  |
| <a name="con-gridshiftinverse"></a>`GridShiftInverse` | `shift_grid` |  |
| <a name="con-projforward"></a>`ProjForward` | `{ ellipsoid : Geodesy.ellipsoid, method : Crs.proj_method, params : Crs.proj_params }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-projforward.ellipsoid"></a>`ellipsoid` | `Geodesy.ellipsoid` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-projforward.method"></a>`method` | `Crs.proj_method` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-projforward.params"></a>`params` | `Crs.proj_params` |  |
| <a name="con-projinverse"></a>`ProjInverse` | `{ ellipsoid : Geodesy.ellipsoid, method : Crs.proj_method, params : Crs.proj_params }` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-projinverse.ellipsoid"></a>`ellipsoid` | `Geodesy.ellipsoid` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-projinverse.method"></a>`method` | `Crs.proj_method` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-projinverse.params"></a>`params` | `Crs.proj_params` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Compiled coordinate transformation pipeline.

### <a name="val-create"></a>`create`

```sml
val create : Crs.t * Crs.t -> t
```

`create (src, dst)` builds a coordinate pipeline between `src` and `dst` in GIS XY coordinate order.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `DatumUnsupported` if the CRSs are incompatible.

**Example** `let val tr = Proj.create (Crs.wgs84, Crs.webMercator) val p = Proj.transformCoord tr (GeoGeom.xy (0.0, 0.0)) in Real.abs (#x p) < 1.0e~9 end`

### <a name="val-createwith"></a>`createWith`

```sml
val createWith : {
  gridProvider : grid_provider,
  epochYear : real option
} -> Crs.t * Crs.t -> t
```

`createWith {gridProvider, epochYear} (src, dst)` builds a pipeline using `gridProvider` and optional epoch.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `DatumUnsupported` when required grids or transforms are missing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createwith.gridprovider"></a>`gridProvider` | `grid_provider` |  |
| <a name="fld-createwith.epochyear"></a>`epochYear` | `real option` |  |

### <a name="val-createwithoptions"></a>`createWithOptions`

```sml
val createWithOptions : {
  gridProvider : grid_provider,
  epochYear : real option,
  alwaysXy : bool
} -> Crs.t * Crs.t -> t
```

`createWithOptions {gridProvider, epochYear, alwaysXy} (src, dst)` builds a pipeline with configurable axis ordering.

When `alwaysXy = false`, coordinates follow each CRS's declared authority axis order.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `InvalidCrs` or `DatumUnsupported` if incompatible.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-createwithoptions.gridprovider"></a>`gridProvider` | `grid_provider` |  |
| <a name="fld-createwithoptions.epochyear"></a>`epochYear` | `real option` |  |
| <a name="fld-createwithoptions.alwaysxy"></a>`alwaysXy` | `bool` |  |

### <a name="val-pipeline"></a>`pipeline`

```sml
val pipeline : step list -> t
```

`pipeline steps` constructs a transformation pipeline directly from `steps`.

### <a name="val-pipelinewith"></a>`pipelineWith`

```sml
val pipelineWith : {
  source : Crs.t option,
  target : Crs.t option,
  steps : step list
} -> t
```

`pipelineWith {source, target, steps}` constructs a pipeline tagged with optional source and target CRSs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pipelinewith.source"></a>`source` | `Crs.t option` |  |
| <a name="fld-pipelinewith.target"></a>`target` | `Crs.t option` |  |
| <a name="fld-pipelinewith.steps"></a>`steps` | `step list` |  |

### <a name="val-steps"></a>`steps`

```sml
val steps : t -> step list
```

`steps tr` returns the ordered step list of `tr`.

### <a name="val-sourcecrs"></a>`sourceCrs`

```sml
val sourceCrs : t -> Crs.t option
```

`sourceCrs tr` returns the source CRS attached to `tr`, if any.

### <a name="val-targetcrs"></a>`targetCrs`

```sml
val targetCrs : t -> Crs.t option
```

`targetCrs tr` returns the target CRS attached to `tr`, if any.

### <a name="val-inverse"></a>`inverse`

```sml
val inverse : t -> t
```

`inverse tr` returns the exact reversed and inverted transformation pipeline of `tr`.

### <a name="val-transformcoord"></a>`transformCoord`

```sml
val transformCoord : t -> GeoGeom.coord -> GeoGeom.coord
```

`transformCoord tr c` applies pipeline `tr` to coordinate `c`, preserving unmapped `z`/`m` fields.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` or `DatumUnsupported` on domain failure.

### <a name="val-transform"></a>`transform`

```sml
val transform : t -> GeoGeom.coord vector -> GeoGeom.coord vector
```

`transform tr cs` applies pipeline `tr` to every coordinate in `cs`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` or `DatumUnsupported` on domain failure.

### <a name="val-inversetransform"></a>`inverseTransform`

```sml
val inverseTransform : t -> GeoGeom.coord vector -> GeoGeom.coord vector
```

`inverseTransform tr cs` applies the inverse of pipeline `tr` to every coordinate in `cs`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` or `DatumUnsupported` on domain failure.

### <a name="val-transformgeom"></a>`transformGeom`

```sml
val transformGeom : t -> GeoGeom.t -> GeoGeom.t
```

`transformGeom tr g` transforms every coordinate of geometry `g` and updates its SRID to the target CRS.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` or `DatumUnsupported` on domain failure.

### <a name="val-transformgeomwith"></a>`transformGeomWith`

```sml
val transformGeomWith : {
  densifyMaxErrorMeters : real option,
  maxSubdivisions : int
} -> t -> GeoGeom.t -> GeoGeom.t
```

`transformGeomWith {densifyMaxErrorMeters, maxSubdivisions} tr g` transforms `g` with adaptive segment densification.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain`, `DatumUnsupported`, or `LimitExceeded`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-transformgeomwith.densifymaxerrormeters"></a>`densifyMaxErrorMeters` | `real option` |  |
| <a name="fld-transformgeomwith.maxsubdivisions"></a>`maxSubdivisions` | `int` |  |

## Differential distortion metrics

### <a name="val-scalefactors"></a>`scaleFactors`

```sml
val scaleFactors : Crs.t -> real * real -> {
  h : real,
  k : real,
  s : real,
  angularDistortionRad : real,
  meridianConvergenceRad : real
}
```

`scaleFactors crs (lonDeg, latDeg)` computes local meridional/parallel/areal scales and meridian convergence.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` or `InvalidCrs` outside domain or on non-horizontal CRSs.

**Example** `let val sf = Proj.scaleFactors (Crs.fromEpsg 3395) (0.0, 0.0) in Real.abs (#s sf - 1.0) < 1.0e~6 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scalefactors.h"></a>`h` | `real` |  |
| <a name="fld-scalefactors.k"></a>`k` | `real` |  |
| <a name="fld-scalefactors.s"></a>`s` | `real` |  |
| <a name="fld-scalefactors.angulardistortionrad"></a>`angularDistortionRad` | `real` |  |
| <a name="fld-scalefactors.meridianconvergencerad"></a>`meridianConvergenceRad` | `real` |  |

### <a name="val-tissotindicatrix"></a>`tissotIndicatrix`

```sml
val tissotIndicatrix : Crs.t -> real * real -> {
  semiMajor : real,
  semiMinor : real,
  areaScale : real,
  maxAngularDistortionDeg : real,
  azimuthRad : real
}
```

`tissotIndicatrix crs (lonDeg, latDeg)` computes Tissot's indicatrix ellipse parameters at `(lonDeg, latDeg)`.

**Raises** [`GisError.GisError`](../sig/GIS_ERROR.md#exn-giserror) with `ProjectionDomain` or `InvalidCrs` outside domain or on non-horizontal CRSs.

**Example** `let val ti = Proj.tissotIndicatrix (Crs.fromEpsg 8857) (0.0, 0.0) in Real.abs (#areaScale ti - 1.0) < 1.0e~6 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tissotindicatrix.semimajor"></a>`semiMajor` | `real` |  |
| <a name="fld-tissotindicatrix.semiminor"></a>`semiMinor` | `real` |  |
| <a name="fld-tissotindicatrix.areascale"></a>`areaScale` | `real` |  |
| <a name="fld-tissotindicatrix.maxangulardistortiondeg"></a>`maxAngularDistortionDeg` | `real` |  |
| <a name="fld-tissotindicatrix.azimuthrad"></a>`azimuthRad` | `real` |  |

## See also

[`CRS`](../sig/CRS.md), [`GEODESY`](../sig/GEODESY.md), [`GEO_GEOM`](../sig/GEO_GEOM.md), [`GIS_ERROR`](../sig/GIS_ERROR.md)

---

<sub>Generated by runedoc from lib/gis/proj\_sig.sml; do not edit.</sub>
