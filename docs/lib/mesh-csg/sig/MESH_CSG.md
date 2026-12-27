# signature MESH_CSG

[Exact 3D Mesh CSG Booleans](../README.md) &rsaquo; Graphics &rsaquo; **MESH_CSG**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 15 of 15 entries documented |
| Tests | not listed |
| Source | [lib/mesh/csg/mesh\_csg\_sig.sml](../../../../lib/mesh/csg/mesh_csg_sig.sml) |

## Synopsis

```sml
signature MESH_CSG
structure MeshCsg :> MESH_CSG
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshCsg`](../str/MeshCsg.md) |  | [lib/mesh/csg/mesh\_csg.sml](../../../../lib/mesh/csg/mesh_csg.sml) |

Exact corefinement and mesh-arrangement CSG boolean operations (Zhou/Cherchi/CGAL
style using adaptive-exact `orient3d`, [`Rational.t`](../../rational/sig/RATIONAL.md#type-t) exact intersection points,
2D CDT coplanar retriangulation, and generalized winding-number classification),
watertight plane slicing/clipping, and optional SDF/voxel CSG for non-manifold soups.

## Contents

[Types](#types) &middot;
[Boolean operations and corefinement](#boolean-operations-and-corefinement) &middot;
[Watertight plane slicing and clipping](#watertight-plane-slicing-and-clipping)

## Interface

<pre>
signature MESH_CSG =
sig
  datatype <a href="#type-bool_op">bool_op</a> =
      <a href="#con-union">Union</a>
    | <a href="#con-intersection">Intersection</a>
    | <a href="#con-difference">Difference</a>
    | <a href="#con-xor">Xor</a>
  datatype <a href="#type-csg_mode">csg_mode</a> =
      <a href="#con-exactcorefine">ExactCorefine</a>
    | <a href="#con-voxelsdf">VoxelSdf</a> of {<a href="#fld-voxelsdf.resolution">resolution</a> : int, <a href="#fld-voxelsdf.dualcontour">dualContour</a> : bool}
  datatype <a href="#type-csg_expr">csg_expr</a> =
      <a href="#con-csgmesh">CsgMesh</a> of Mesh.t
    | <a href="#con-csgtransform">CsgTransform</a> of Geom3d.mat4 * csg_expr
    | <a href="#con-csgop">CsgOp</a> of bool_op * csg_expr list
  type <a href="#type-corefine_result">corefine_result</a> = {
    <a href="#fld-corefine_result.mesha">meshA</a> : Mesh.t,
    <a href="#fld-corefine_result.meshb">meshB</a> : Mesh.t,
    <a href="#fld-corefine_result.intersectionpolylines">intersectionPolylines</a> : Geom3d.point3 vector list
  }
  type <a href="#type-slice_result">slice_result</a> = {
    <a href="#fld-slice_result.front">front</a> : Mesh.t,
    <a href="#fld-slice_result.back">back</a> : Mesh.t,
    <a href="#fld-slice_result.sectioncontours">sectionContours</a> : Geom3d.point3 vector list
  }
  val <a href="#val-boolean">boolean</a> : {
    <a href="#fld-boolean.operation">operation</a> : bool_op,
    <a href="#fld-boolean.mode">mode</a> : csg_mode,
    <a href="#fld-boolean.limits">limits</a> : MeshLimits.limits
  } -&gt; Mesh.t * Mesh.t -&gt; Mesh.t
  val <a href="#val-union">union</a> : Mesh.t * Mesh.t -&gt; Mesh.t
  val <a href="#val-intersect">intersect</a> : Mesh.t * Mesh.t -&gt; Mesh.t
  val <a href="#val-difference">difference</a> : Mesh.t * Mesh.t -&gt; Mesh.t
  val <a href="#val-xor">xor</a> : Mesh.t * Mesh.t -&gt; Mesh.t
  val <a href="#val-corefine">corefine</a> : MeshLimits.limits -&gt; Mesh.t * Mesh.t -&gt; corefine_result
  val <a href="#val-evaluate">evaluate</a> : {<a href="#fld-evaluate.mode">mode</a> : csg_mode, <a href="#fld-evaluate.limits">limits</a> : MeshLimits.limits} -&gt; csg_expr -&gt; Mesh.t
  val <a href="#val-sliceplane">slicePlane</a> : Geom3d.plane3 * Mesh.t -&gt; Geom3d.point3 vector list
  val <a href="#val-splitbyplane">splitByPlane</a> : {<a href="#fld-splitbyplane.plane">plane</a> : Geom3d.plane3, <a href="#fld-splitbyplane.cap">cap</a> : bool} -&gt; Mesh.t -&gt; slice_result
  val <a href="#val-clipplane">clipPlane</a> : {<a href="#fld-clipplane.plane">plane</a> : Geom3d.plane3, <a href="#fld-clipplane.cap">cap</a> : bool} -&gt; Mesh.t -&gt; Mesh.t
end
</pre>

## Types

### <a name="type-bool_op"></a>`bool_op`

```sml
datatype bool_op =
    Union
  | Intersection
  | Difference
  | Xor
```

Boolean set operation on 3D solid regions.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-union"></a>`Union` |  | Solid union `A U B`. |
| <a name="con-intersection"></a>`Intersection` |  | Solid intersection `A ^ B`. |
| <a name="con-difference"></a>`Difference` |  | Solid difference `A \ B`. |
| <a name="con-xor"></a>`Xor` |  | Symmetric difference `(A \ B) U (B \ A)`. |

### <a name="type-csg_mode"></a>`csg_mode`

```sml
datatype csg_mode =
    ExactCorefine
  | VoxelSdf of {resolution : int, dualContour : bool}
```

CSG evaluation backend.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-exactcorefine"></a>`ExactCorefine` |  | Exact rational/IntInf corefinement + 2D CDT + winding-number classification (watertight, zero T-junctions). |
| <a name="con-voxelsdf"></a>`VoxelSdf` | `{resolution : int, dualContour : bool}` | Volumetric SDF fallback handling dirty, open, or non-manifold polygon soups. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-voxelsdf.resolution"></a>`resolution` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-voxelsdf.dualcontour"></a>`dualContour` | `bool` |  |

### <a name="type-csg_expr"></a>`csg_expr`

```sml
datatype csg_expr =
    CsgMesh of Mesh.t
  | CsgTransform of Geom3d.mat4 * csg_expr
  | CsgOp of bool_op * csg_expr list
```

Composable N-ary CSG expression tree.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-csgmesh"></a>`CsgMesh` | `Mesh.t` | Leaf solid mesh operand. |
| <a name="con-csgtransform"></a>`CsgTransform` | `Geom3d.mat4 * csg_expr` | Affine rigid/scaled transformation of a CSG subtree. |
| <a name="con-csgop"></a>`CsgOp` | `bool_op * csg_expr list` | N-ary associative boolean combination ([`Difference`](#con-difference) folds left-to-right). |

### <a name="type-corefine_result"></a>`corefine_result`

```sml
type corefine_result = {
  meshA : Mesh.t,
  meshB : Mesh.t,
  intersectionPolylines : Geom3d.point3 vector list
}
```

Result of exact mutual corefinement without discarding patches.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-corefine_result.mesha"></a>`meshA` | `Mesh.t` |  |
| <a name="fld-corefine_result.meshb"></a>`meshB` | `Mesh.t` |  |
| <a name="fld-corefine_result.intersectionpolylines"></a>`intersectionPolylines` | `Geom3d.point3 vector list` |  |

### <a name="type-slice_result"></a>`slice_result`

```sml
type slice_result = {
  front : Mesh.t,
  back : Mesh.t,
  sectionContours : Geom3d.point3 vector list
}
```

Result of exact plane slicing and optional watertight half-space capping.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-slice_result.front"></a>`front` | `Mesh.t` |  |
| <a name="fld-slice_result.back"></a>`back` | `Mesh.t` |  |
| <a name="fld-slice_result.sectioncontours"></a>`sectionContours` | `Geom3d.point3 vector list` |  |

## Boolean operations and corefinement

### <a name="val-boolean"></a>`boolean`

```sml
val boolean : {
  operation : bool_op,
  mode : csg_mode,
  limits : MeshLimits.limits
} -> Mesh.t * Mesh.t -> Mesh.t
```

`boolean cfg (a, b)` computes exact or SDF-backed boolean operation `operation` on `(a, b)`, enforcing `limits`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boolean.operation"></a>`operation` | `bool_op` |  |
| <a name="fld-boolean.mode"></a>`mode` | `csg_mode` |  |
| <a name="fld-boolean.limits"></a>`limits` | `MeshLimits.limits` |  |

### <a name="val-union"></a>`union`

```sml
val union : Mesh.t * Mesh.t -> Mesh.t
```

`union (a, b)` is `boolean {operation = Union, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`.

### <a name="val-intersect"></a>`intersect`

```sml
val intersect : Mesh.t * Mesh.t -> Mesh.t
```

`intersect (a, b)` is `boolean {operation = Intersection, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`.

### <a name="val-difference"></a>`difference`

```sml
val difference : Mesh.t * Mesh.t -> Mesh.t
```

`difference (a, b)` is `boolean {operation = Difference, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`.

### <a name="val-xor"></a>`xor`

```sml
val xor : Mesh.t * Mesh.t -> Mesh.t
```

`xor (a, b)` is `boolean {operation = Xor, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`.

### <a name="val-corefine"></a>`corefine`

```sml
val corefine : MeshLimits.limits -> Mesh.t * Mesh.t -> corefine_result
```

`corefine limits (a, b)` mutually subdivides `a` and `b` along their exact intersection curves without discarding triangles.

### <a name="val-evaluate"></a>`evaluate`

```sml
val evaluate : {mode : csg_mode, limits : MeshLimits.limits} -> csg_expr -> Mesh.t
```

`evaluate {mode, limits} expr` evaluates an arbitrary N-ary [`csg_expr`](#type-csg_expr) tree into a single watertight [`Mesh.t`](../../mesh/sig/MESH.md#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-evaluate.mode"></a>`mode` | `csg_mode` |  |
| <a name="fld-evaluate.limits"></a>`limits` | `MeshLimits.limits` |  |

## Watertight plane slicing and clipping

### <a name="val-sliceplane"></a>`slicePlane`

```sml
val slicePlane : Geom3d.plane3 * Mesh.t -> Geom3d.point3 vector list
```

`slicePlane (plane, m)` extracts all closed and open 3D intersection polylines where `plane` cuts `m`.

### <a name="val-splitbyplane"></a>`splitByPlane`

```sml
val splitByPlane : {plane : Geom3d.plane3, cap : bool} -> Mesh.t -> slice_result
```

`splitByPlane {plane, cap} m` splits `m` into front (`signedPlaneDist >= 0`) and back half-spaces, capping cross-sections via earcut when `cap = true`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-splitbyplane.plane"></a>`plane` | `Geom3d.plane3` |  |
| <a name="fld-splitbyplane.cap"></a>`cap` | `bool` |  |

### <a name="val-clipplane"></a>`clipPlane`

```sml
val clipPlane : {plane : Geom3d.plane3, cap : bool} -> Mesh.t -> Mesh.t
```

`clipPlane {plane, cap} m` keeps only the front half-space (`signedPlaneDist >= 0`) of `m`, capping the cut when `cap = true`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-clipplane.plane"></a>`plane` | `Geom3d.plane3` |  |
| <a name="fld-clipplane.cap"></a>`cap` | `bool` |  |

---

<sub>Generated by runedoc from lib/mesh/csg/mesh\_csg\_sig.sml; do not edit.</sub>
