# signature POLY_MESH

[3D Meshes and Geometry Processing](../README.md) &rsaquo; Graphics &rsaquo; **POLY_MESH**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 18 of 18 entries documented |
| Tests | not listed |
| Source | [lib/mesh/poly\_mesh\_sig.sml](../../../../lib/mesh/poly_mesh_sig.sml) |

## Synopsis

```sml
signature POLY_MESH
structure PolyMesh :> POLY_MESH
```

| Implementation |  | Source |
| --- | --- | --- |
| [`PolyMesh`](../str/PolyMesh.md) |  | [lib/mesh/poly\_mesh.sml](../../../../lib/mesh/poly_mesh.sml) |

Lossless general polygonal mesh representation preserving triangles, quads,
and arbitrary N-gons with split per-corner attribute indices (OBJ, PLY, OFF,
Catmull-Clark subdivision) and deterministic earcut/fan triangulation.

## Contents

[Types](#types) &middot;
[Construction and inspection](#construction-and-inspection)

## Interface

<pre>
signature POLY_MESH =
sig
  type <a href="#type-t">t</a>
  datatype <a href="#type-triangulate_mode">triangulate_mode</a> =
      <a href="#con-earcut">Earcut</a>
    | <a href="#con-fan">Fan</a>
    | <a href="#con-minarea">MinArea</a>
  type <a href="#type-raw_poly">raw_poly</a> = {
    <a href="#fld-raw_poly.name">name</a> : string option,
    <a href="#fld-raw_poly.positions">positions</a> : RealVector.vector,
    <a href="#fld-raw_poly.normals">normals</a> : RealVector.vector option,
    <a href="#fld-raw_poly.texcoords">texcoords</a> : RealVector.vector option,
    <a href="#fld-raw_poly.colors">colors</a> : RealVector.vector option,
    <a href="#fld-raw_poly.faceoffsets">faceOffsets</a> : int vector,
    <a href="#fld-raw_poly.facepositions">facePositions</a> : int vector,
    <a href="#fld-raw_poly.facenormals">faceNormals</a> : int vector option,
    <a href="#fld-raw_poly.facetexcoords">faceTexcoords</a> : int vector option,
    <a href="#fld-raw_poly.facecolors">faceColors</a> : int vector option,
    <a href="#fld-raw_poly.facematerialids">faceMaterialIds</a> : int vector option,
    <a href="#fld-raw_poly.facesmoothinggroups">faceSmoothingGroups</a> : int vector option
  }
  val <a href="#val-empty">empty</a> : t
  val <a href="#val-fromraw">fromRaw</a> : raw_poly -&gt; t
  val <a href="#val-toraw">toRaw</a> : t -&gt; raw_poly
  val <a href="#val-frommesh">fromMesh</a> : Mesh.t -&gt; t
  val <a href="#val-tomesh">toMesh</a> : triangulate_mode -&gt; t -&gt; Mesh.t
  val <a href="#val-vertexcount">vertexCount</a> : t -&gt; int
  val <a href="#val-facecount">faceCount</a> : t -&gt; int
  val <a href="#val-cornercount">cornerCount</a> : t -&gt; int
  val <a href="#val-facearity">faceArity</a> : t * int -&gt; int
  val <a href="#val-facevertexindices">faceVertexIndices</a> : t * int -&gt; int vector
  val <a href="#val-facenormal">faceNormal</a> : t * int -&gt; Geom3d.vec3
  val <a href="#val-ispuretriangles">isPureTriangles</a> : t -&gt; bool
  val <a href="#val-ispurequads">isPureQuads</a> : t -&gt; bool
  val <a href="#val-bounds">bounds</a> : t -&gt; Geom3d.bbox3
  val <a href="#val-transform">transform</a> : Geom3d.mat4 * t -&gt; t
end
</pre>

## Types

### <a name="type-t"></a>`t`

```sml
type t
```

An immutable general polygonal mesh with CSR face offsets and split corner indices.

### <a name="type-triangulate_mode"></a>`triangulate_mode`

```sml
datatype triangulate_mode =
    Earcut
  | Fan
  | MinArea
```

Triangulation strategy used by [`toMesh`](#val-tomesh).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-earcut"></a>`Earcut` |  | Constrained 2D earcut via `Geom2dMesh.triangulatePolygon` projected onto Newell plane (handles concave N-gons). |
| <a name="con-fan"></a>`Fan` |  | Fast triangle fan anchored at corner 0 (exact for convex faces). |
| <a name="con-minarea"></a>`MinArea` |  | Optimal minimum-area dynamic programming triangulation for polygons up to 64 vertices, Earcut fallback above. |

### <a name="type-raw_poly"></a>`raw_poly`

```sml
type raw_poly = {
  name : string option,
  positions : RealVector.vector,
  normals : RealVector.vector option,
  texcoords : RealVector.vector option,
  colors : RealVector.vector option,
  faceOffsets : int vector,
  facePositions : int vector,
  faceNormals : int vector option,
  faceTexcoords : int vector option,
  faceColors : int vector option,
  faceMaterialIds : int vector option,
  faceSmoothingGroups : int vector option
}
```

Raw polygonal mesh construction record with split position/normal/UV/color corner indices.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-raw_poly.name"></a>`name` | `string option` |  |
| <a name="fld-raw_poly.positions"></a>`positions` | `RealVector.vector` |  |
| <a name="fld-raw_poly.normals"></a>`normals` | `RealVector.vector option` |  |
| <a name="fld-raw_poly.texcoords"></a>`texcoords` | `RealVector.vector option` |  |
| <a name="fld-raw_poly.colors"></a>`colors` | `RealVector.vector option` |  |
| <a name="fld-raw_poly.faceoffsets"></a>`faceOffsets` | `int vector` |  |
| <a name="fld-raw_poly.facepositions"></a>`facePositions` | `int vector` |  |
| <a name="fld-raw_poly.facenormals"></a>`faceNormals` | `int vector option` |  |
| <a name="fld-raw_poly.facetexcoords"></a>`faceTexcoords` | `int vector option` |  |
| <a name="fld-raw_poly.facecolors"></a>`faceColors` | `int vector option` |  |
| <a name="fld-raw_poly.facematerialids"></a>`faceMaterialIds` | `int vector option` |  |
| <a name="fld-raw_poly.facesmoothinggroups"></a>`faceSmoothingGroups` | `int vector option` |  |

## Construction and inspection

### <a name="val-empty"></a>`empty`

```sml
val empty : t
```

The empty polygonal mesh with zero vertices and zero faces.

### <a name="val-fromraw"></a>`fromRaw`

```sml
val fromRaw : raw_poly -> t
```

`fromRaw raw` validates CSR offsets, polygon arities (`>= 3`), and split index bounds.

### <a name="val-toraw"></a>`toRaw`

```sml
val toRaw : t -> raw_poly
```

`toRaw pm` returns the underlying CSR polygonal representation of `pm`.

### <a name="val-frommesh"></a>`fromMesh`

```sml
val fromMesh : Mesh.t -> t
```

`fromMesh m` wraps triangle mesh `m` losslessly as a 3-gon [`PolyMesh.t`](#type-t).

### <a name="val-tomesh"></a>`toMesh`

```sml
val toMesh : triangulate_mode -> t -> Mesh.t
```

`toMesh mode pm` triangulates every polygon using `mode` and unifies split corner attributes into an indexed [`Mesh.t`](../sig/MESH.md#type-t).

### <a name="val-vertexcount"></a>`vertexCount`

```sml
val vertexCount : t -> int
```

`vertexCount pm` returns the number of unique position vertices in `pm`.

### <a name="val-facecount"></a>`faceCount`

```sml
val faceCount : t -> int
```

`faceCount pm` returns the number of polygonal faces in `pm`.

### <a name="val-cornercount"></a>`cornerCount`

```sml
val cornerCount : t -> int
```

`cornerCount pm` returns the total number of face corners across all faces.

### <a name="val-facearity"></a>`faceArity`

```sml
val faceArity : t * int -> int
```

`faceArity (pm, f)` returns the number of vertices of face `f`.

### <a name="val-facevertexindices"></a>`faceVertexIndices`

```sml
val faceVertexIndices : t * int -> int vector
```

`faceVertexIndices (pm, f)` returns the ordered position indices around face `f`.

### <a name="val-facenormal"></a>`faceNormal`

```sml
val faceNormal : t * int -> Geom3d.vec3
```

`faceNormal (pm, f)` computes the unit Newell plane normal of polygonal face `f`.

### <a name="val-ispuretriangles"></a>`isPureTriangles`

```sml
val isPureTriangles : t -> bool
```

`isPureTriangles pm` is `true` iff every face has arity 3.

### <a name="val-ispurequads"></a>`isPureQuads`

```sml
val isPureQuads : t -> bool
```

`isPureQuads pm` is `true` iff every face has arity 4.

### <a name="val-bounds"></a>`bounds`

```sml
val bounds : t -> Geom3d.bbox3
```

`bounds pm` returns the tight [`Geom3d.bbox3`](../../geom3d/sig/GEOM3D.md#type-bbox3) enclosing all positions of `pm`.

### <a name="val-transform"></a>`transform`

```sml
val transform : Geom3d.mat4 * t -> t
```

`transform (xform, pm)` transforms positions and normals by `xform`, reversing face winding when `det4 xform < 0`.

---

<sub>Generated by runedoc from lib/mesh/poly\_mesh\_sig.sml; do not edit.</sub>
