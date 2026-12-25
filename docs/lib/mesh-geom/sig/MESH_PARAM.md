# signature MESH_PARAM

[3D Geometry Processing, Parameterization, and Point Clouds](../README.md) &rsaquo; Graphics &rsaquo; **MESH_PARAM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 10 of 10 entries documented |
| Tests | not listed |
| Source | [lib/mesh/geom/mesh\_param\_sig.sml](../../../../lib/mesh/geom/mesh_param_sig.sml) |

## Synopsis

```sml
signature MESH_PARAM
structure MeshParam :> MESH_PARAM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshParam`](../str/MeshParam.md) |  | [lib/mesh/geom/mesh\_param.sml](../../../../lib/mesh/geom/mesh_param.sml) |

UV parameterization and atlas generation: Tutte barycentric/cotangent disk
embedding, Levy et al. Least-Squares Conformal Maps (LSCM), automatic chart
segmentation and seam cutting, skyline rectangle atlas packing, and conformal
and area stretch distortion diagnostics.

## Contents

[Types](#types) &middot;
[Parameterization and chart packing](#parameterization-and-chart-packing)

## Interface

<pre>
signature MESH_PARAM =
sig
  datatype <a href="#type-tutte_weight">tutte_weight</a> =
      <a href="#con-tutteuniform">TutteUniform</a>
    | <a href="#con-tuttecotangent">TutteCotangent</a>
  type <a href="#type-uv_chart">uv_chart</a> = {
    <a href="#fld-uv_chart.chartid">chartId</a> : int,
    <a href="#fld-uv_chart.triindices">triIndices</a> : int vector,
    <a href="#fld-uv_chart.mesh">mesh</a> : Mesh.t
  }
  type <a href="#type-unwrap_options">unwrap_options</a> = {
    <a href="#fld-unwrap_options.anglethresholdrad">angleThresholdRad</a> : real,
    <a href="#fld-unwrap_options.maxcharts">maxCharts</a> : int option,
    <a href="#fld-unwrap_options.paddingpx">paddingPx</a> : int,
    <a href="#fld-unwrap_options.resolutionpx">resolutionPx</a> : int,
    <a href="#fld-unwrap_options.allowrotate90">allowRotate90</a> : bool
  }
  type <a href="#type-distortion_report">distortion_report</a> = {
    <a href="#fld-distortion_report.flippedtriangles">flippedTriangles</a> : int,
    <a href="#fld-distortion_report.zeroareauvtriangles">zeroAreaUvTriangles</a> : int,
    <a href="#fld-distortion_report.meanconformalerror">meanConformalError</a> : real,
    <a href="#fld-distortion_report.maxconformalerror">maxConformalError</a> : real,
    <a href="#fld-distortion_report.meanareastretch">meanAreaStretch</a> : real,
    <a href="#fld-distortion_report.atlasefficiency">atlasEfficiency</a> : real
  }
  val <a href="#val-tutteembed">tutteEmbed</a> : {<a href="#fld-tutteembed.weight">weight</a> : tutte_weight, <a href="#fld-tutteembed.circleboundary">circleBoundary</a> : bool} -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-lscm">lscm</a> : {
    <a href="#fld-lscm.pina">pinA</a> : (int * Geom2d.point) option,
    <a href="#fld-lscm.pinb">pinB</a> : (int * Geom2d.point) option
  } -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-autoseamcut">autoSeamCut</a> : {<a href="#fld-autoseamcut.anglethresholdrad">angleThresholdRad</a> : real, <a href="#fld-autoseamcut.maxcharts">maxCharts</a> : int option} -&gt; Mesh.t -&gt; uv_chart vector
  val <a href="#val-packatlas">packAtlas</a> : {
    <a href="#fld-packatlas.paddingpx">paddingPx</a> : int,
    <a href="#fld-packatlas.resolutionpx">resolutionPx</a> : int,
    <a href="#fld-packatlas.allowrotate90">allowRotate90</a> : bool
  } -&gt; Mesh.t vector -&gt; {mesh : Mesh.t, efficiency : real}
  val <a href="#val-unwrap">unwrap</a> : unwrap_options -&gt; Mesh.t -&gt; {
    <a href="#fld-unwrap.mesh">mesh</a> : Mesh.t,
    <a href="#fld-unwrap.chartcount">chartCount</a> : int,
    <a href="#fld-unwrap.distortion">distortion</a> : distortion_report
  }
  val <a href="#val-uvdistortion">uvDistortion</a> : Mesh.t -&gt; distortion_report
end
</pre>

## Types

### <a name="type-tutte_weight"></a>`tutte_weight`

```sml
datatype tutte_weight =
    TutteUniform
  | TutteCotangent
```

Weighting scheme for Tutte fixed-boundary disk parameterization.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tutteuniform"></a>`TutteUniform` |  | Graph-combinatorial uniform barycentric weights (guaranteed bijective on convex boundary). |
| <a name="con-tuttecotangent"></a>`TutteCotangent` |  | Discrete harmonic cotangent weights clamped for stability. |

### <a name="type-uv_chart"></a>`uv_chart`

```sml
type uv_chart = {
  chartId : int,
  triIndices : int vector,
  mesh : Mesh.t
}
```

One segmented topological-disk UV chart extracted by [`autoSeamCut`](#val-autoseamcut).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-uv_chart.chartid"></a>`chartId` | `int` |  |
| <a name="fld-uv_chart.triindices"></a>`triIndices` | `int vector` |  |
| <a name="fld-uv_chart.mesh"></a>`mesh` | `Mesh.t` |  |

### <a name="type-unwrap_options"></a>`unwrap_options`

```sml
type unwrap_options = {
  angleThresholdRad : real,
  maxCharts : int option,
  paddingPx : int,
  resolutionPx : int,
  allowRotate90 : bool
}
```

Configuration for automatic UV unwrapping and atlas packing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unwrap_options.anglethresholdrad"></a>`angleThresholdRad` | `real` |  |
| <a name="fld-unwrap_options.maxcharts"></a>`maxCharts` | `int option` |  |
| <a name="fld-unwrap_options.paddingpx"></a>`paddingPx` | `int` |  |
| <a name="fld-unwrap_options.resolutionpx"></a>`resolutionPx` | `int` |  |
| <a name="fld-unwrap_options.allowrotate90"></a>`allowRotate90` | `bool` |  |

### <a name="type-distortion_report"></a>`distortion_report`

```sml
type distortion_report = {
  flippedTriangles : int,
  zeroAreaUvTriangles : int,
  meanConformalError : real,
  maxConformalError : real,
  meanAreaStretch : real,
  atlasEfficiency : real
}
```

UV parameterization distortion and overlap quality report.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-distortion_report.flippedtriangles"></a>`flippedTriangles` | `int` |  |
| <a name="fld-distortion_report.zeroareauvtriangles"></a>`zeroAreaUvTriangles` | `int` |  |
| <a name="fld-distortion_report.meanconformalerror"></a>`meanConformalError` | `real` |  |
| <a name="fld-distortion_report.maxconformalerror"></a>`maxConformalError` | `real` |  |
| <a name="fld-distortion_report.meanareastretch"></a>`meanAreaStretch` | `real` |  |
| <a name="fld-distortion_report.atlasefficiency"></a>`atlasEfficiency` | `real` |  |

## Parameterization and chart packing

### <a name="val-tutteembed"></a>`tutteEmbed`

```sml
val tutteEmbed : {weight : tutte_weight, circleBoundary : bool} -> Mesh.t -> Mesh.t
```

`tutteEmbed {weight, circleBoundary} diskMesh` maps a single topological-disk [`Mesh.t`](../../mesh/sig/MESH.md#type-t) into `[0, 1]^2` (`texcoords0`) via Tutte embedding.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-tutteembed.weight"></a>`weight` | `tutte_weight` |  |
| <a name="fld-tutteembed.circleboundary"></a>`circleBoundary` | `bool` |  |

### <a name="val-lscm"></a>`lscm`

```sml
val lscm : {
  pinA : (int * Geom2d.point) option,
  pinB : (int * Geom2d.point) option
} -> Mesh.t -> Mesh.t
```

`lscm {pinA, pinB} diskMesh` computes a free-boundary Least-Squares Conformal Map via `lib/sparse`, auto-picking extremal pins when `NONE`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-lscm.pina"></a>`pinA` | `(int * Geom2d.point) option` |  |
| <a name="fld-lscm.pinb"></a>`pinB` | `(int * Geom2d.point) option` |  |

### <a name="val-autoseamcut"></a>`autoSeamCut`

```sml
val autoSeamCut : {angleThresholdRad : real, maxCharts : int option} -> Mesh.t -> uv_chart vector
```

`autoSeamCut {angleThresholdRad, maxCharts} m` partitions `m` into disk-topology UV charts along sharp creases and cut-graphs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-autoseamcut.anglethresholdrad"></a>`angleThresholdRad` | `real` |  |
| <a name="fld-autoseamcut.maxcharts"></a>`maxCharts` | `int option` |  |

### <a name="val-packatlas"></a>`packAtlas`

```sml
val packAtlas : {
  paddingPx : int,
  resolutionPx : int,
  allowRotate90 : bool
} -> Mesh.t vector -> {mesh : Mesh.t, efficiency : real}
```

`packAtlas {paddingPx, resolutionPx, allowRotate90} charts` packs parameterized UV charts into `[0, 1]^2` and reassembles a single [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-packatlas.paddingpx"></a>`paddingPx` | `int` |  |
| <a name="fld-packatlas.resolutionpx"></a>`resolutionPx` | `int` |  |
| <a name="fld-packatlas.allowrotate90"></a>`allowRotate90` | `bool` |  |

### <a name="val-unwrap"></a>`unwrap`

```sml
val unwrap : unwrap_options -> Mesh.t -> {
  mesh : Mesh.t,
  chartCount : int,
  distortion : distortion_report
}
```

`unwrap opts m` executes end-to-end automatic UV unwrapping (`autoSeamCut -> lscm -> packAtlas`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unwrap.mesh"></a>`mesh` | `Mesh.t` |  |
| <a name="fld-unwrap.chartcount"></a>`chartCount` | `int` |  |
| <a name="fld-unwrap.distortion"></a>`distortion` | `distortion_report` |  |

### <a name="val-uvdistortion"></a>`uvDistortion`

```sml
val uvDistortion : Mesh.t -> distortion_report
```

`uvDistortion m` evaluates flipped UV triangles, conformal angle distortion, area stretch, and atlas occupancy of `texcoords0 m`.

---

<sub>Generated by runedoc from lib/mesh/geom/mesh\_param\_sig.sml; do not edit.</sub>
