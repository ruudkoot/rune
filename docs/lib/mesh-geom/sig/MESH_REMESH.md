# signature MESH_REMESH

[3D Geometry Processing, Parameterization, and Point Clouds](../README.md) &rsaquo; Graphics &rsaquo; **MESH_REMESH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 12 of 12 entries documented |
| Tests | not listed |
| Source | [lib/mesh/geom/mesh\_remesh\_sig.sml](../../../../lib/mesh/geom/mesh_remesh_sig.sml) |

## Synopsis

```sml
signature MESH_REMESH
structure MeshRemesh :> MESH_REMESH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshRemesh`](../str/MeshRemesh.md) |  | [lib/mesh/geom/mesh\_remesh.sml](../../../../lib/mesh/geom/mesh_remesh.sml) |

Mesh decimation (Garland-Heckbert QEM with boundary and attribute preservation),
subdivision surfaces (Loop, Catmull-Clark, Sqrt(3), Midpoint), Botsch-Kobbelt
isotropic remeshing, and Laplacian / Taubin / implicit / bilateral smoothing.

## Contents

[Types](#types) &middot;
[Simplification](#simplification) &middot;
[Subdivision surfaces](#subdivision-surfaces) &middot;
[Isotropic remeshing and smoothing](#isotropic-remeshing-and-smoothing)

## Interface

<pre>
signature MESH_REMESH =
sig
  type <a href="#type-decimate_options">decimate_options</a> = {
    <a href="#fld-decimate_options.targettriangles">targetTriangles</a> : int option,
    <a href="#fld-decimate_options.maxerror">maxError</a> : real option,
    <a href="#fld-decimate_options.preserveboundary">preserveBoundary</a> : bool,
    <a href="#fld-decimate_options.boundaryweight">boundaryWeight</a> : real,
    <a href="#fld-decimate_options.preserveattributes">preserveAttributes</a> : bool,
    <a href="#fld-decimate_options.attributeweight">attributeWeight</a> : real,
    <a href="#fld-decimate_options.checkfoldover">checkFoldover</a> : bool
  }
  type <a href="#type-decimate_result">decimate_result</a> = {
    <a href="#fld-decimate_result.mesh">mesh</a> : Mesh.t,
    <a href="#fld-decimate_result.collapses">collapses</a> : int,
    <a href="#fld-decimate_result.maxcollapseerror">maxCollapseError</a> : real
  }
  type <a href="#type-isotropic_options">isotropic_options</a> = {
    <a href="#fld-isotropic_options.targetedgelength">targetEdgeLength</a> : real,
    <a href="#fld-isotropic_options.iterations">iterations</a> : int,
    <a href="#fld-isotropic_options.preserveboundary">preserveBoundary</a> : bool,
    <a href="#fld-isotropic_options.featureanglerad">featureAngleRad</a> : real option,
    <a href="#fld-isotropic_options.reproject">reproject</a> : bool
  }
  datatype <a href="#type-smooth_mode">smooth_mode</a> =
      <a href="#con-laplacianuniform">LaplacianUniform</a> of {<a href="#fld-laplacianuniform.lambda">lambda</a> : real, <a href="#fld-laplacianuniform.iterations">iterations</a> : int, <a href="#fld-laplacianuniform.preserveboundary">preserveBoundary</a> : bool}
    | <a href="#con-laplaciancotangent">LaplacianCotangent</a> of {<a href="#fld-laplaciancotangent.lambda">lambda</a> : real, <a href="#fld-laplaciancotangent.iterations">iterations</a> : int, <a href="#fld-laplaciancotangent.preserveboundary">preserveBoundary</a> : bool}
    | <a href="#con-taubin">Taubin</a> of {<a href="#fld-taubin.lambda">lambda</a> : real, <a href="#fld-taubin.mu">mu</a> : real, <a href="#fld-taubin.iterations">iterations</a> : int, <a href="#fld-taubin.preserveboundary">preserveBoundary</a> : bool}
    | <a href="#con-implicitmeancurvature">ImplicitMeanCurvature</a> of {<a href="#fld-implicitmeancurvature.timestep">timeStep</a> : real, <a href="#fld-implicitmeancurvature.iterations">iterations</a> : int}
    | <a href="#con-bilateral">Bilateral</a> of {<a href="#fld-bilateral.sigmac">sigmaC</a> : real, <a href="#fld-bilateral.sigmas">sigmaS</a> : real, <a href="#fld-bilateral.iterations">iterations</a> : int}
  val <a href="#val-defaultdecimateoptions">defaultDecimateOptions</a> : decimate_options
  val <a href="#val-decimate">decimate</a> : decimate_options -&gt; Mesh.t -&gt; decimate_result
  val <a href="#val-subdivideloop">subdivideLoop</a> : {<a href="#fld-subdivideloop.levels">levels</a> : int, <a href="#fld-subdivideloop.preserveboundary">preserveBoundary</a> : bool} -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-subdividecatmullclark">subdivideCatmullClark</a> : {<a href="#fld-subdividecatmullclark.levels">levels</a> : int, <a href="#fld-subdividecatmullclark.preserveboundary">preserveBoundary</a> : bool} -&gt; PolyMesh.t -&gt; PolyMesh.t
  val <a href="#val-subdividesqrt3">subdivideSqrt3</a> : {<a href="#fld-subdividesqrt3.levels">levels</a> : int} -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-subdividemidpoint">subdivideMidpoint</a> : {<a href="#fld-subdividemidpoint.levels">levels</a> : int} -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-remeshisotropic">remeshIsotropic</a> : isotropic_options -&gt; Mesh.t -&gt; Mesh.t
  val <a href="#val-smooth">smooth</a> : smooth_mode -&gt; Mesh.t -&gt; Mesh.t
end
</pre>

## Types

### <a name="type-decimate_options"></a>`decimate_options`

```sml
type decimate_options = {
  targetTriangles : int option,
  maxError : real option,
  preserveBoundary : bool,
  boundaryWeight : real,
  preserveAttributes : bool,
  attributeWeight : real,
  checkFoldover : bool
}
```

Configuration for Garland-Heckbert Quadric Error Metric (QEM) simplification.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decimate_options.targettriangles"></a>`targetTriangles` | `int option` |  |
| <a name="fld-decimate_options.maxerror"></a>`maxError` | `real option` |  |
| <a name="fld-decimate_options.preserveboundary"></a>`preserveBoundary` | `bool` |  |
| <a name="fld-decimate_options.boundaryweight"></a>`boundaryWeight` | `real` |  |
| <a name="fld-decimate_options.preserveattributes"></a>`preserveAttributes` | `bool` |  |
| <a name="fld-decimate_options.attributeweight"></a>`attributeWeight` | `real` |  |
| <a name="fld-decimate_options.checkfoldover"></a>`checkFoldover` | `bool` |  |

### <a name="type-decimate_result"></a>`decimate_result`

```sml
type decimate_result = {
  mesh : Mesh.t,
  collapses : int,
  maxCollapseError : real
}
```

Result of QEM simplification reporting final quadric error and collapse counts.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-decimate_result.mesh"></a>`mesh` | `Mesh.t` |  |
| <a name="fld-decimate_result.collapses"></a>`collapses` | `int` |  |
| <a name="fld-decimate_result.maxcollapseerror"></a>`maxCollapseError` | `real` |  |

### <a name="type-isotropic_options"></a>`isotropic_options`

```sml
type isotropic_options = {
  targetEdgeLength : real,
  iterations : int,
  preserveBoundary : bool,
  featureAngleRad : real option,
  reproject : bool
}
```

Configuration for Botsch-Kobbelt incremental isotropic surface remeshing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-isotropic_options.targetedgelength"></a>`targetEdgeLength` | `real` |  |
| <a name="fld-isotropic_options.iterations"></a>`iterations` | `int` |  |
| <a name="fld-isotropic_options.preserveboundary"></a>`preserveBoundary` | `bool` |  |
| <a name="fld-isotropic_options.featureanglerad"></a>`featureAngleRad` | `real option` |  |
| <a name="fld-isotropic_options.reproject"></a>`reproject` | `bool` |  |

### <a name="type-smooth_mode"></a>`smooth_mode`

```sml
datatype smooth_mode =
    LaplacianUniform of {lambda : real, iterations : int, preserveBoundary : bool}
  | LaplacianCotangent of {lambda : real, iterations : int, preserveBoundary : bool}
  | Taubin of {lambda : real, mu : real, iterations : int, preserveBoundary : bool}
  | ImplicitMeanCurvature of {timeStep : real, iterations : int}
  | Bilateral of {sigmaC : real, sigmaS : real, iterations : int}
```

Surface smoothing and denoising kernel.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-laplacianuniform"></a>`LaplacianUniform` | `{lambda : real, iterations : int, preserveBoundary : bool}` | Explicit uniform umbrella smoothing. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-laplacianuniform.lambda"></a>`lambda` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-laplacianuniform.iterations"></a>`iterations` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-laplacianuniform.preserveboundary"></a>`preserveBoundary` | `bool` |  |
| <a name="con-laplaciancotangent"></a>`LaplacianCotangent` | `{lambda : real, iterations : int, preserveBoundary : bool}` | Explicit cotangent-weighted smoothing. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-laplaciancotangent.lambda"></a>`lambda` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-laplaciancotangent.iterations"></a>`iterations` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-laplaciancotangent.preserveboundary"></a>`preserveBoundary` | `bool` |  |
| <a name="con-taubin"></a>`Taubin` | `{lambda : real, mu : real, iterations : int, preserveBoundary : bool}` | Shrinkage-free Taubin passband filter (`mu < ~lambda`). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-taubin.lambda"></a>`lambda` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-taubin.mu"></a>`mu` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-taubin.iterations"></a>`iterations` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-taubin.preserveboundary"></a>`preserveBoundary` | `bool` |  |
| <a name="con-implicitmeancurvature"></a>`ImplicitMeanCurvature` | `{timeStep : real, iterations : int}` | Desbrun et al. unconditionally stable implicit flow via `lib/sparse`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-implicitmeancurvature.timestep"></a>`timeStep` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-implicitmeancurvature.iterations"></a>`iterations` | `int` |  |
| <a name="con-bilateral"></a>`Bilateral` | `{sigmaC : real, sigmaS : real, iterations : int}` | Fleishman-Drori-Cohen-Or feature-preserving bilateral denoising. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bilateral.sigmac"></a>`sigmaC` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bilateral.sigmas"></a>`sigmaS` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bilateral.iterations"></a>`iterations` | `int` |  |

## Simplification

### <a name="val-defaultdecimateoptions"></a>`defaultDecimateOptions`

```sml
val defaultDecimateOptions : decimate_options
```

Default QEM simplification preset preserving boundaries and rejecting normal foldovers.

### <a name="val-decimate"></a>`decimate`

```sml
val decimate : decimate_options -> Mesh.t -> decimate_result
```

`decimate opts m` simplifies `m` via QEM edge collapses until `targetTriangles` or `maxError` is reached.

## Subdivision surfaces

### <a name="val-subdivideloop"></a>`subdivideLoop`

```sml
val subdivideLoop : {levels : int, preserveBoundary : bool} -> Mesh.t -> Mesh.t
```

`subdivideLoop {levels, preserveBoundary} m` applies `levels` iterations of Loop triangle subdivision.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subdivideloop.levels"></a>`levels` | `int` |  |
| <a name="fld-subdivideloop.preserveboundary"></a>`preserveBoundary` | `bool` |  |

### <a name="val-subdividecatmullclark"></a>`subdivideCatmullClark`

```sml
val subdivideCatmullClark : {levels : int, preserveBoundary : bool} -> PolyMesh.t -> PolyMesh.t
```

`subdivideCatmullClark {levels, preserveBoundary} pm` applies `levels` iterations of Catmull-Clark subdivision on general [`PolyMesh.t`](../../mesh/sig/POLY_MESH.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subdividecatmullclark.levels"></a>`levels` | `int` |  |
| <a name="fld-subdividecatmullclark.preserveboundary"></a>`preserveBoundary` | `bool` |  |

### <a name="val-subdividesqrt3"></a>`subdivideSqrt3`

```sml
val subdivideSqrt3 : {levels : int} -> Mesh.t -> Mesh.t
```

`subdivideSqrt3 {levels} m` applies `levels` iterations of Kobbelt Sqrt(3) subdivision on triangle [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subdividesqrt3.levels"></a>`levels` | `int` |  |

### <a name="val-subdividemidpoint"></a>`subdivideMidpoint`

```sml
val subdivideMidpoint : {levels : int} -> Mesh.t -> Mesh.t
```

`subdivideMidpoint {levels} m` splits every triangle into 4 linear midpoint sub-triangles without vertex smoothing.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-subdividemidpoint.levels"></a>`levels` | `int` |  |

## Isotropic remeshing and smoothing

### <a name="val-remeshisotropic"></a>`remeshIsotropic`

```sml
val remeshIsotropic : isotropic_options -> Mesh.t -> Mesh.t
```

`remeshIsotropic opts m` executes Botsch-Kobbelt split/collapse/flip/tangential-relax/reproject remeshing.

### <a name="val-smooth"></a>`smooth`

```sml
val smooth : smooth_mode -> Mesh.t -> Mesh.t
```

`smooth mode m` denoises or fairs vertex positions of `m` under `mode`.

---

<sub>Generated by runedoc from lib/mesh/geom/mesh\_remesh\_sig.sml; do not edit.</sub>
