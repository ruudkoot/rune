# signature MESH_PRIM

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **MESH_PRIM**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 17 of 17 entries documented |
| Tests | not listed |
| Source | [lib/mesh/mesh\_prim\_sig.sml](../../../../lib/mesh/mesh_prim_sig.sml) |

## Synopsis

```sml
signature MESH_PRIM
structure MeshPrim :> MESH_PRIM
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshPrim`](../str/MeshPrim.md) |  | [lib/mesh/mesh\_prim.sml](../../../../lib/mesh/mesh_prim.sml) |

Procedural 3D primitive mesh generators, Platonic solids, quad meshes,
and 2D-to-3D extrusion, lathe revolution, and sweep constructors with
analytical normals and clean UV parameterizations.

## Contents

[Types](#types) &middot;
[Standard watertight 3D primitives](#standard-watertight-3d-primitives) &middot;
[Quad PolyMesh primitives (for Catmull-Clark subdivision)](#quad-polymesh-primitives-for-catmull-clark-subdivision) &middot;
[Constructive 2D-to-3D generators](#constructive-2d-to-3d-generators)

## Interface

<pre>
signature MESH_PRIM =
sig
  datatype <a href="#type-platonic_solid">platonic_solid</a> =
      <a href="#con-tetrahedron">Tetrahedron</a>
    | <a href="#con-cube">Cube</a>
    | <a href="#con-octahedron">Octahedron</a>
    | <a href="#con-dodecahedron">Dodecahedron</a>
    | <a href="#con-icosahedron">Icosahedron</a>
  datatype <a href="#type-sweep_frame">sweep_frame</a> =
      <a href="#con-bishopframe">BishopFrame</a>
    | <a href="#con-frenetframe">FrenetFrame</a>
  val <a href="#val-box">box</a> : {<a href="#fld-box.width">width</a> : real, <a href="#fld-box.height">height</a> : real, <a href="#fld-box.depth">depth</a> : real} -&gt; Mesh.t
  val <a href="#val-boxsubdivided">boxSubdivided</a> : {
    <a href="#fld-boxsubdivided.width">width</a> : real, <a href="#fld-boxsubdivided.height">height</a> : real, <a href="#fld-boxsubdivided.depth">depth</a> : real,
    <a href="#fld-boxsubdivided.segx">segX</a> : int, <a href="#fld-boxsubdivided.segy">segY</a> : int, <a href="#fld-boxsubdivided.segz">segZ</a> : int
  } -&gt; Mesh.t
  val <a href="#val-uvsphere">uvSphere</a> : {<a href="#fld-uvsphere.radius">radius</a> : real, <a href="#fld-uvsphere.slices">slices</a> : int, <a href="#fld-uvsphere.stacks">stacks</a> : int} -&gt; Mesh.t
  val <a href="#val-icosphere">icoSphere</a> : {<a href="#fld-icosphere.radius">radius</a> : real, <a href="#fld-icosphere.subdivisions">subdivisions</a> : int} -&gt; Mesh.t
  val <a href="#val-cylinder">cylinder</a> : {
    <a href="#fld-cylinder.radiusbottom">radiusBottom</a> : real,
    <a href="#fld-cylinder.radiustop">radiusTop</a> : real,
    <a href="#fld-cylinder.height">height</a> : real,
    <a href="#fld-cylinder.slices">slices</a> : int,
    <a href="#fld-cylinder.stacks">stacks</a> : int,
    <a href="#fld-cylinder.capped">capped</a> : bool
  } -&gt; Mesh.t
  val <a href="#val-cone">cone</a> : {<a href="#fld-cone.radius">radius</a> : real, <a href="#fld-cone.height">height</a> : real, <a href="#fld-cone.slices">slices</a> : int, <a href="#fld-cone.capped">capped</a> : bool} -&gt; Mesh.t
  val <a href="#val-capsule">capsule</a> : {
    <a href="#fld-capsule.radius">radius</a> : real,
    <a href="#fld-capsule.cylinderheight">cylinderHeight</a> : real,
    <a href="#fld-capsule.slices">slices</a> : int,
    <a href="#fld-capsule.hemistacks">hemiStacks</a> : int
  } -&gt; Mesh.t
  val <a href="#val-torus">torus</a> : {
    <a href="#fld-torus.majorradius">majorRadius</a> : real,
    <a href="#fld-torus.minorradius">minorRadius</a> : real,
    <a href="#fld-torus.majorsegments">majorSegments</a> : int,
    <a href="#fld-torus.minorsegments">minorSegments</a> : int
  } -&gt; Mesh.t
  val <a href="#val-plane">plane</a> : {<a href="#fld-plane.width">width</a> : real, <a href="#fld-plane.depth">depth</a> : real, <a href="#fld-plane.segx">segX</a> : int, <a href="#fld-plane.segz">segZ</a> : int} -&gt; Mesh.t
  val <a href="#val-platonic">platonic</a> : {<a href="#fld-platonic.solid">solid</a> : platonic_solid, <a href="#fld-platonic.radius">radius</a> : real} -&gt; Mesh.t
  val <a href="#val-polybox">polyBox</a> : {<a href="#fld-polybox.width">width</a> : real, <a href="#fld-polybox.height">height</a> : real, <a href="#fld-polybox.depth">depth</a> : real} -&gt; PolyMesh.t
  val <a href="#val-polytorus">polyTorus</a> : {
    <a href="#fld-polytorus.majorradius">majorRadius</a> : real,
    <a href="#fld-polytorus.minorradius">minorRadius</a> : real,
    <a href="#fld-polytorus.majorsegments">majorSegments</a> : int,
    <a href="#fld-polytorus.minorsegments">minorSegments</a> : int
  } -&gt; PolyMesh.t
  val <a href="#val-extrude2d">extrude2d</a> : {
    <a href="#fld-extrude2d.polygon">polygon</a> : Geom2dMesh.polygon_with_holes,
    <a href="#fld-extrude2d.depth">depth</a> : real,
    <a href="#fld-extrude2d.bevelsize">bevelSize</a> : real,
    <a href="#fld-extrude2d.bevelsegments">bevelSegments</a> : int,
    <a href="#fld-extrude2d.capped">capped</a> : bool
  } -&gt; Mesh.t
  val <a href="#val-revolve2d">revolve2d</a> : {
    <a href="#fld-revolve2d.profile">profile</a> : Geom2d.point vector,
    <a href="#fld-revolve2d.segments">segments</a> : int,
    <a href="#fld-revolve2d.anglerad">angleRad</a> : real,
    <a href="#fld-revolve2d.weldpoles">weldPoles</a> : bool
  } -&gt; Mesh.t
  val <a href="#val-sweeppolyline">sweepPolyline</a> : {
    <a href="#fld-sweeppolyline.profile">profile</a> : Geom2d.point vector,
    <a href="#fld-sweeppolyline.spine">spine</a> : Geom3d.point3 vector,
    <a href="#fld-sweeppolyline.closedspine">closedSpine</a> : bool,
    <a href="#fld-sweeppolyline.frame">frame</a> : sweep_frame,
    <a href="#fld-sweeppolyline.capped">capped</a> : bool
  } -&gt; Mesh.t
end
</pre>

## Types

### <a name="type-platonic_solid"></a>`platonic_solid`

```sml
datatype platonic_solid =
    Tetrahedron
  | Cube
  | Octahedron
  | Dodecahedron
  | Icosahedron
```

The five regular convex Platonic solids.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-tetrahedron"></a>`Tetrahedron` |  | 4 equilateral triangle faces, 4 vertices. |
| <a name="con-cube"></a>`Cube` |  | 6 square faces (12 triangles), 8 logical corners. |
| <a name="con-octahedron"></a>`Octahedron` |  | 8 equilateral triangle faces, 6 vertices. |
| <a name="con-dodecahedron"></a>`Dodecahedron` |  | 12 regular pentagon faces (36 triangles), 20 vertices. |
| <a name="con-icosahedron"></a>`Icosahedron` |  | 20 equilateral triangle faces, 12 vertices. |

### <a name="type-sweep_frame"></a>`sweep_frame`

```sml
datatype sweep_frame =
    BishopFrame
  | FrenetFrame
```

Sweep frame propagation strategy along a 3D spine curve.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bishopframe"></a>`BishopFrame` |  | Rotation-minimizing parallel transport frame (twist-free). |
| <a name="con-frenetframe"></a>`FrenetFrame` |  | Classical Frenet-Serret `(T, N, B)` frame with fallback at inflections. |

## Standard watertight 3D primitives

### <a name="val-box"></a>`box`

```sml
val box : {width : real, height : real, depth : real} -> Mesh.t
```

`box {width, height, depth}` creates a centered outward-oriented box with face normals and per-face UVs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-box.width"></a>`width` | `real` |  |
| <a name="fld-box.height"></a>`height` | `real` |  |
| <a name="fld-box.depth"></a>`depth` | `real` |  |

### <a name="val-boxsubdivided"></a>`boxSubdivided`

```sml
val boxSubdivided : {
  width : real, height : real, depth : real,
  segX : int, segY : int, segZ : int
} -> Mesh.t
```

`boxSubdivided {width, height, depth, segX, segY, segZ}` creates a subdivided box grid.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boxsubdivided.width"></a>`width` | `real` |  |
| <a name="fld-boxsubdivided.height"></a>`height` | `real` |  |
| <a name="fld-boxsubdivided.depth"></a>`depth` | `real` |  |
| <a name="fld-boxsubdivided.segx"></a>`segX` | `int` |  |
| <a name="fld-boxsubdivided.segy"></a>`segY` | `int` |  |
| <a name="fld-boxsubdivided.segz"></a>`segZ` | `int` |  |

### <a name="val-uvsphere"></a>`uvSphere`

```sml
val uvSphere : {radius : real, slices : int, stacks : int} -> Mesh.t
```

`uvSphere {radius, slices, stacks}` creates a latitude-longitude sphere with smooth normals and equirectangular UVs.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-uvsphere.radius"></a>`radius` | `real` |  |
| <a name="fld-uvsphere.slices"></a>`slices` | `int` |  |
| <a name="fld-uvsphere.stacks"></a>`stacks` | `int` |  |

### <a name="val-icosphere"></a>`icoSphere`

```sml
val icoSphere : {radius : real, subdivisions : int} -> Mesh.t
```

`icoSphere {radius, subdivisions}` creates a geodesically subdivided icosahedron sphere with uniform triangle area.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-icosphere.radius"></a>`radius` | `real` |  |
| <a name="fld-icosphere.subdivisions"></a>`subdivisions` | `int` |  |

### <a name="val-cylinder"></a>`cylinder`

```sml
val cylinder : {
  radiusBottom : real,
  radiusTop : real,
  height : real,
  slices : int,
  stacks : int,
  capped : bool
} -> Mesh.t
```

`cylinder {radiusBottom, radiusTop, height, slices, stacks, capped}` creates a Y-axis cylinder or frustum with optional end caps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cylinder.radiusbottom"></a>`radiusBottom` | `real` |  |
| <a name="fld-cylinder.radiustop"></a>`radiusTop` | `real` |  |
| <a name="fld-cylinder.height"></a>`height` | `real` |  |
| <a name="fld-cylinder.slices"></a>`slices` | `int` |  |
| <a name="fld-cylinder.stacks"></a>`stacks` | `int` |  |
| <a name="fld-cylinder.capped"></a>`capped` | `bool` |  |

### <a name="val-cone"></a>`cone`

```sml
val cone : {radius : real, height : real, slices : int, capped : bool} -> Mesh.t
```

`cone {radius, height, slices, capped}` creates a Y-axis cone of base `radius` and `height`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-cone.radius"></a>`radius` | `real` |  |
| <a name="fld-cone.height"></a>`height` | `real` |  |
| <a name="fld-cone.slices"></a>`slices` | `int` |  |
| <a name="fld-cone.capped"></a>`capped` | `bool` |  |

### <a name="val-capsule"></a>`capsule`

```sml
val capsule : {
  radius : real,
  cylinderHeight : real,
  slices : int,
  hemiStacks : int
} -> Mesh.t
```

`capsule {radius, cylinderHeight, slices, hemiStacks}` creates a watertight hemispherical-capped capsule along the Y axis.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-capsule.radius"></a>`radius` | `real` |  |
| <a name="fld-capsule.cylinderheight"></a>`cylinderHeight` | `real` |  |
| <a name="fld-capsule.slices"></a>`slices` | `int` |  |
| <a name="fld-capsule.hemistacks"></a>`hemiStacks` | `int` |  |

### <a name="val-torus"></a>`torus`

```sml
val torus : {
  majorRadius : real,
  minorRadius : real,
  majorSegments : int,
  minorSegments : int
} -> Mesh.t
```

`torus {majorRadius, minorRadius, majorSegments, minorSegments}` creates a watertight genus-1 torus in the XZ plane.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-torus.majorradius"></a>`majorRadius` | `real` |  |
| <a name="fld-torus.minorradius"></a>`minorRadius` | `real` |  |
| <a name="fld-torus.majorsegments"></a>`majorSegments` | `int` |  |
| <a name="fld-torus.minorsegments"></a>`minorSegments` | `int` |  |

### <a name="val-plane"></a>`plane`

```sml
val plane : {width : real, depth : real, segX : int, segZ : int} -> Mesh.t
```

`plane {width, depth, segX, segZ}` creates a horizontal XZ grid plane facing `+Y`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-plane.width"></a>`width` | `real` |  |
| <a name="fld-plane.depth"></a>`depth` | `real` |  |
| <a name="fld-plane.segx"></a>`segX` | `int` |  |
| <a name="fld-plane.segz"></a>`segZ` | `int` |  |

### <a name="val-platonic"></a>`platonic`

```sml
val platonic : {solid : platonic_solid, radius : real} -> Mesh.t
```

`platonic {solid, radius}` creates the specified Platonic solid inscribed in a sphere of `radius`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-platonic.solid"></a>`solid` | `platonic_solid` |  |
| <a name="fld-platonic.radius"></a>`radius` | `real` |  |

## Quad PolyMesh primitives (for Catmull-Clark subdivision)

### <a name="val-polybox"></a>`polyBox`

```sml
val polyBox : {width : real, height : real, depth : real} -> PolyMesh.t
```

`polyBox {width, height, depth}` creates a pure-quad 6-face [`PolyMesh.t`](../sig/POLY_MESH.md#type-t) cube/box.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polybox.width"></a>`width` | `real` |  |
| <a name="fld-polybox.height"></a>`height` | `real` |  |
| <a name="fld-polybox.depth"></a>`depth` | `real` |  |

### <a name="val-polytorus"></a>`polyTorus`

```sml
val polyTorus : {
  majorRadius : real,
  minorRadius : real,
  majorSegments : int,
  minorSegments : int
} -> PolyMesh.t
```

`polyTorus {majorRadius, minorRadius, majorSegments, minorSegments}` creates a pure-quad [`PolyMesh.t`](../sig/POLY_MESH.md#type-t) torus.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polytorus.majorradius"></a>`majorRadius` | `real` |  |
| <a name="fld-polytorus.minorradius"></a>`minorRadius` | `real` |  |
| <a name="fld-polytorus.majorsegments"></a>`majorSegments` | `int` |  |
| <a name="fld-polytorus.minorsegments"></a>`minorSegments` | `int` |  |

## Constructive 2D-to-3D generators

### <a name="val-extrude2d"></a>`extrude2d`

```sml
val extrude2d : {
  polygon : Geom2dMesh.polygon_with_holes,
  depth : real,
  bevelSize : real,
  bevelSegments : int,
  capped : bool
} -> Mesh.t
```

`extrude2d cfg` extrudes a 2D polygon with holes along `+Z` by `depth`, with optional end caps and bevel chamfer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-extrude2d.polygon"></a>`polygon` | `Geom2dMesh.polygon_with_holes` |  |
| <a name="fld-extrude2d.depth"></a>`depth` | `real` |  |
| <a name="fld-extrude2d.bevelsize"></a>`bevelSize` | `real` |  |
| <a name="fld-extrude2d.bevelsegments"></a>`bevelSegments` | `int` |  |
| <a name="fld-extrude2d.capped"></a>`capped` | `bool` |  |

### <a name="val-revolve2d"></a>`revolve2d`

```sml
val revolve2d : {
  profile : Geom2d.point vector,
  segments : int,
  angleRad : real,
  weldPoles : bool
} -> Mesh.t
```

`revolve2d cfg` revolves a 2D profile `(r, y)` around the Y axis over `angleRad` (`2*pi` for closed lathe) in `segments` steps.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-revolve2d.profile"></a>`profile` | `Geom2d.point vector` |  |
| <a name="fld-revolve2d.segments"></a>`segments` | `int` |  |
| <a name="fld-revolve2d.anglerad"></a>`angleRad` | `real` |  |
| <a name="fld-revolve2d.weldpoles"></a>`weldPoles` | `bool` |  |

### <a name="val-sweeppolyline"></a>`sweepPolyline`

```sml
val sweepPolyline : {
  profile : Geom2d.point vector,
  spine : Geom3d.point3 vector,
  closedSpine : bool,
  frame : sweep_frame,
  capped : bool
} -> Mesh.t
```

`sweepPolyline cfg` sweeps a closed 2D cross-section along a 3D spine polyline using `frame`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sweeppolyline.profile"></a>`profile` | `Geom2d.point vector` |  |
| <a name="fld-sweeppolyline.spine"></a>`spine` | `Geom3d.point3 vector` |  |
| <a name="fld-sweeppolyline.closedspine"></a>`closedSpine` | `bool` |  |
| <a name="fld-sweeppolyline.frame"></a>`frame` | `sweep_frame` |  |
| <a name="fld-sweeppolyline.capped"></a>`capped` | `bool` |  |

---

<sub>Generated by runedoc from lib/mesh/mesh\_prim\_sig.sml; do not edit.</sub>
