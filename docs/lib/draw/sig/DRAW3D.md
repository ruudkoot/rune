# signature DRAW3D

[2D and 3D vector graphics](../README.md) &rsaquo; Graphics &rsaquo; **DRAW3D**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 7 of 7 entries documented |
| Tests | not listed |
| Source | [lib/draw/draw3d\_sig.sml](../../../../lib/draw/draw3d_sig.sml) |

## Synopsis

```sml
signature DRAW3D
structure Draw3d :> DRAW3D
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Draw3d`](../str/Draw3d.md) |  | [lib/draw/draw3d.sml](../../../../lib/draw/draw3d.sml) |

Native 3D vector scene DAG with 6-plane frustum clipping, normal lighting,
BSP exact vector 3D-to-2D projection, and float32 Z-buffer rasterization.

## Contents

[Types](#types) &middot;
[Defaults, 3D-to-2D projection, and direct Z-buffer rasterization](#defaults-3d-to-2d-projection-and-direct-z-buffer-rasterization)

## Interface

<pre>
signature DRAW3D =
sig
  datatype <a href="#type-shading">shading</a> =
      <a href="#con-unlit">Unlit</a>
    | <a href="#con-flatdirectional">FlatDirectional</a>
    | <a href="#con-hemispheresmooth">HemisphereSmooth</a>
    | <a href="#con-shadedwireframe">ShadedWireframe</a> of {<a href="#fld-shadedwireframe.wirecolor">wireColor</a> : Color.t, <a href="#fld-shadedwireframe.wirewidthpt">wireWidthPt</a> : real}
  datatype <a href="#type-hsr_mode">hsr_mode</a> =
      <a href="#con-bspexactvector">BspExactVector</a> of {<a href="#fld-bspexactvector.maxbspfragments">maxBspFragments</a> : int}
    | <a href="#con-depthsortpainter">DepthSortPainter</a>
  datatype <a href="#type-node3d">node3d</a> =
      <a href="#con-empty3d">Empty3d</a>
    | <a href="#con-polyline3d">Polyline3d</a> of {
        <a href="#fld-polyline3d.points">points</a> : Geom3d.point3 vector,
        <a href="#fld-polyline3d.color">color</a> : Color.t,
        <a href="#fld-polyline3d.widthpt">widthPt</a> : real,
        <a href="#fld-polyline3d.dash">dash</a> : real list
      }
    | <a href="#con-coloredpolyline3d">ColoredPolyline3d</a> of {
        <a href="#fld-coloredpolyline3d.points">points</a> : (Geom3d.point3 * Color.t) vector,
        <a href="#fld-coloredpolyline3d.widthpt">widthPt</a> : real
      }
    | <a href="#con-polygon3d">Polygon3d</a> of {
        <a href="#fld-polygon3d.vertices">vertices</a> : Geom3d.point3 vector,
        <a href="#fld-polygon3d.fill">fill</a> : Color.t,
        <a href="#fld-polygon3d.stroke">stroke</a> : (Color.t * real) option,
        <a href="#fld-polygon3d.shading">shading</a> : shading,
        <a href="#fld-polygon3d.opacity">opacity</a> : real
      }
    | <a href="#con-mesh3d">Mesh3d</a> of {
        <a href="#fld-mesh3d.vertices">vertices</a> : Geom3d.point3 vector,
        <a href="#fld-mesh3d.normals">normals</a> : Geom3d.vec3 vector option,
        <a href="#fld-mesh3d.colors">colors</a> : Color.t vector,
        <a href="#fld-mesh3d.triangles">triangles</a> : (int * int * int) vector,
        <a href="#fld-mesh3d.shading">shading</a> : shading,
        <a href="#fld-mesh3d.opacity">opacity</a> : real
      }
    | <a href="#con-points3d">Points3d</a> of {
        <a href="#fld-points3d.points">points</a> : (Geom3d.point3 * Color.t * real) vector
      }
    | <a href="#con-arrows3d">Arrows3d</a> of {
        <a href="#fld-arrows3d.arrows">arrows</a> : {origin : Geom3d.point3, dir : Geom3d.vec3, color : Color.t} vector,
        <a href="#fld-arrows3d.widthpt">widthPt</a> : real,
        <a href="#fld-arrows3d.headsizept">headSizePt</a> : real
      }
    | <a href="#con-billboard3d">Billboard3d</a> of {
        <a href="#fld-billboard3d.anchor">anchor</a> : Geom3d.point3,
        <a href="#fld-billboard3d.offsetpt">offsetPt</a> : Geom2d.vec,
        <a href="#fld-billboard3d.node">node</a> : Draw.node
      }
    | <a href="#con-tagged3d">Tagged3d</a> of {<a href="#fld-tagged3d.id">id</a> : int, <a href="#fld-tagged3d.role">role</a> : string, <a href="#fld-tagged3d.child">child</a> : node3d}
    | <a href="#con-group3d">Group3d</a> of node3d list
    | <a href="#con-transform3d">Transform3d</a> of Geom3d.mat4 * node3d
  type <a href="#type-scene3d">scene3d</a> = {
    <a href="#fld-scene3d.widthpt">widthPt</a> : real,
    <a href="#fld-scene3d.heightpt">heightPt</a> : real,
    <a href="#fld-scene3d.background">background</a> : Color.t option,
    <a href="#fld-scene3d.camera">camera</a> : Geom3d.camera,
    <a href="#fld-scene3d.lightdir">lightDir</a> : Geom3d.vec3,
    <a href="#fld-scene3d.ambient">ambient</a> : real,
    <a href="#fld-scene3d.root">root</a> : node3d
  }
  val <a href="#val-defaulthsr">defaultHsr</a> : hsr_mode
  val <a href="#val-projectto2d">projectTo2d</a> : hsr_mode -&gt; scene3d -&gt; Draw.scene
  val <a href="#val-rasterizezbuffer">rasterizeZBuffer</a> : FontBook.t * {<a href="#fld-rasterizezbuffer.dpi">dpi</a> : real, <a href="#fld-rasterizezbuffer.supersample">supersample</a> : int} -&gt; scene3d -&gt; Image.t
end
</pre>

## Types

### <a name="type-shading"></a>`shading`

```sml
datatype shading =
    Unlit
  | FlatDirectional
  | HemisphereSmooth
  | ShadedWireframe of {wireColor : Color.t, wireWidthPt : real}
```

Surface illumination and optional wireframe overlay model for 3D polygons and meshes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-unlit"></a>`Unlit` |  | Uses flat unshaded surface color without directional lighting. |
| <a name="con-flatdirectional"></a>`FlatDirectional` |  | Two-sided Lambertian directional shading from face normals. |
| <a name="con-hemispheresmooth"></a>`HemisphereSmooth` |  | Smooth sky/ground hemisphere and directional shading using vertex normals. |
| <a name="con-shadedwireframe"></a>`ShadedWireframe` | `{wireColor : Color.t, wireWidthPt : real}` | Directional face shading overlaid with depth-resolved wireframe edges. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shadedwireframe.wirecolor"></a>`wireColor` | `Color.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-shadedwireframe.wirewidthpt"></a>`wireWidthPt` | `real` |  |

### <a name="type-hsr_mode"></a>`hsr_mode`

```sml
datatype hsr_mode =
    BspExactVector of {maxBspFragments : int}
  | DepthSortPainter
```

Hidden-surface removal strategy used by [`projectTo2d`](#val-projectto2d).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-bspexactvector"></a>`BspExactVector` | `{maxBspFragments : int}` | Exact 3D BSP plane-splitting HSR capped at `maxBspFragments` with painter fallback. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-bspexactvector.maxbspfragments"></a>`maxBspFragments` | `int` |  |
| <a name="con-depthsortpainter"></a>`DepthSortPainter` |  | Fast back-to-front centroid NDC depth sorting. |

### <a name="type-node3d"></a>`node3d`

```sml
datatype node3d =
    Empty3d
  | Polyline3d of {
      points : Geom3d.point3 vector,
      color : Color.t,
      widthPt : real,
      dash : real list
    }
  | ColoredPolyline3d of {
      points : (Geom3d.point3 * Color.t) vector,
      widthPt : real
    }
  | Polygon3d of {
      vertices : Geom3d.point3 vector,
      fill : Color.t,
      stroke : (Color.t * real) option,
      shading : shading,
      opacity : real
    }
  | Mesh3d of {
      vertices : Geom3d.point3 vector,
      normals : Geom3d.vec3 vector option,
      colors : Color.t vector,
      triangles : (int * int * int) vector,
      shading : shading,
      opacity : real
    }
  | Points3d of {
      points : (Geom3d.point3 * Color.t * real) vector
    }
  | Arrows3d of {
      arrows : {origin : Geom3d.point3, dir : Geom3d.vec3, color : Color.t} vector,
      widthPt : real,
      headSizePt : real
    }
  | Billboard3d of {
      anchor : Geom3d.point3,
      offsetPt : Geom2d.vec,
      node : Draw.node
    }
  | Tagged3d of {id : int, role : string, child : node3d}
  | Group3d of node3d list
  | Transform3d of Geom3d.mat4 * node3d
```

Algebraic 3D vector scene graph node in right-handed world coordinates.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-empty3d"></a>`Empty3d` |  | Empty 3D node producing no primitives. |
| <a name="con-polyline3d"></a>`Polyline3d` | `{ points : Geom3d.point3 vector, color : Color.t, widthPt : real, dash : real list }` | Connected 3D space polyline with uniform color, width, and dash pattern. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polyline3d.points"></a>`points` | `Geom3d.point3 vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polyline3d.color"></a>`color` | `Color.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polyline3d.widthpt"></a>`widthPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polyline3d.dash"></a>`dash` | `real list` |  |
| <a name="con-coloredpolyline3d"></a>`ColoredPolyline3d` | `{ points : (Geom3d.point3 * Color.t) vector, widthPt : real }` | Connected 3D space polyline with per-vertex colors. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-coloredpolyline3d.points"></a>`points` | `(Geom3d.point3 * Color.t) vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-coloredpolyline3d.widthpt"></a>`widthPt` | `real` |  |
| <a name="con-polygon3d"></a>`Polygon3d` | `{ vertices : Geom3d.point3 vector, fill : Color.t, stroke : (Color.t * real) option, shading : shading, opacity : real }` | Planar 3D polygon with optional edge stroke, shading mode, and opacity. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polygon3d.vertices"></a>`vertices` | `Geom3d.point3 vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polygon3d.fill"></a>`fill` | `Color.t` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polygon3d.stroke"></a>`stroke` | `(Color.t * real) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polygon3d.shading"></a>`shading` | `shading` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-polygon3d.opacity"></a>`opacity` | `real` |  |
| <a name="con-mesh3d"></a>`Mesh3d` | `{ vertices : Geom3d.point3 vector, normals : Geom3d.vec3 vector option, colors : Color.t vector, triangles : (int * int * int) vector, shading : shading, opacity : real }` | Indexed 3D triangle mesh with optional vertex normals and per-vertex or per-face colors. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mesh3d.vertices"></a>`vertices` | `Geom3d.point3 vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mesh3d.normals"></a>`normals` | `Geom3d.vec3 vector option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mesh3d.colors"></a>`colors` | `Color.t vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mesh3d.triangles"></a>`triangles` | `(int * int * int) vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mesh3d.shading"></a>`shading` | `shading` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-mesh3d.opacity"></a>`opacity` | `real` |  |
| <a name="con-points3d"></a>`Points3d` | `{ points : (Geom3d.point3 * Color.t * real) vector }` | 3D scatter markers as `(position, color, radiusPt)` triples. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-points3d.points"></a>`points` | `(Geom3d.point3 * Color.t * real) vector` |  |
| <a name="con-arrows3d"></a>`Arrows3d` | `{ arrows : {origin : Geom3d.point3, dir : Geom3d.vec3, color : Color.t} vector, widthPt : real, headSizePt : real }` | 3D vector field arrows with shaft width and projected arrowhead size in points. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arrows3d.arrows"></a>`arrows` | `{origin : Geom3d.point3, dir : Geom3d.vec3, color : Color.t} vector` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arrows3d.widthpt"></a>`widthPt` | `real` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-arrows3d.headsizept"></a>`headSizePt` | `real` |  |
| <a name="con-billboard3d"></a>`Billboard3d` | `{ anchor : Geom3d.point3, offsetPt : Geom2d.vec, node : Draw.node }` | Screen-aligned 2D [`Draw.node`](../sig/DRAW.md#type-node) (such as text or math) anchored to a 3D world point. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-billboard3d.anchor"></a>`anchor` | `Geom3d.point3` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-billboard3d.offsetpt"></a>`offsetPt` | `Geom2d.vec` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-billboard3d.node"></a>`node` | `Draw.node` |  |
| <a name="con-tagged3d"></a>`Tagged3d` | `{id : int, role : string, child : node3d}` | Semantic picking wrapper propagated to [`Draw.Tagged`](../sig/DRAW.md#con-tagged) by [`projectTo2d`](#val-projectto2d). |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagged3d.id"></a>`id` | `int` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagged3d.role"></a>`role` | `string` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-tagged3d.child"></a>`child` | `node3d` |  |
| <a name="con-group3d"></a>`Group3d` | `node3d list` | Ordered collection of 3D child nodes. |
| <a name="con-transform3d"></a>`Transform3d` | `Geom3d.mat4 * node3d` | Child 3D subtree transformed by column-major 4x4 matrix. |

### <a name="type-scene3d"></a>`scene3d`

```sml
type scene3d = {
  widthPt : real,
  heightPt : real,
  background : Color.t option,
  camera : Geom3d.camera,
  lightDir : Geom3d.vec3,
  ambient : real,
  root : node3d
}
```

Complete 3D scene specification with output viewport size, camera, lighting, and root node.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scene3d.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-scene3d.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-scene3d.background"></a>`background` | `Color.t option` |  |
| <a name="fld-scene3d.camera"></a>`camera` | `Geom3d.camera` |  |
| <a name="fld-scene3d.lightdir"></a>`lightDir` | `Geom3d.vec3` |  |
| <a name="fld-scene3d.ambient"></a>`ambient` | `real` |  |
| <a name="fld-scene3d.root"></a>`root` | `node3d` |  |

## Defaults, 3D-to-2D projection, and direct Z-buffer rasterization

### <a name="val-defaulthsr"></a>`defaultHsr`

```sml
val defaultHsr : hsr_mode
```

Default exact vector HSR mode (`BspExactVector {maxBspFragments = 200000}`).

**Example** `case defaultHsr of BspExactVector {maxBspFragments} => maxBspFragments = 200000 | DepthSortPainter => false`

### <a name="val-projectto2d"></a>`projectTo2d`

```sml
val projectTo2d : hsr_mode -> scene3d -> Draw.scene
```

`projectTo2d hsr sc` clips `sc` against the 6 frustum planes and projects it into a 2D [`Draw.scene`](../sig/DRAW.md#type-scene).

Applies directional/hemisphere shading, resolves occlusion via `hsr`, and propagates [`Tagged3d`](#con-tagged3d) to [`Draw.Tagged`](../sig/DRAW.md#con-tagged).

**Example** `let val cam = Geom3d.orbitCamera {target = Geom3d.origin3, distance = 5.0, azimuthDeg = 0.0, elevationDeg = 0.0, projection = Geom3d.Perspective {fovYRad = Math.pi / 3.0, aspect = 1.0, near = 0.5, far = 20.0}} val sc = {widthPt = 100.0, heightPt = 100.0, background = SOME Color.white, camera = cam, lightDir = Geom3d.unitZ, ambient = 0.3, root = Polygon3d {vertices = Vector.fromList [Geom3d.pt3 (~1.0, ~1.0, 0.0), Geom3d.pt3 (1.0, ~1.0, 0.0), Geom3d.pt3 (0.0, 1.0, 0.0)], fill = Color.black, stroke = NONE, shading = Unlit, opacity = 1.0}} val d = projectTo2d defaultHsr sc in Real.== (#widthPt d, 100.0) end`

### <a name="val-rasterizezbuffer"></a>`rasterizeZBuffer`

```sml
val rasterizeZBuffer : FontBook.t * {dpi : real, supersample : int} -> scene3d -> Image.t
```

`rasterizeZBuffer (book, cfg) sc` renders `sc` directly into an [`Image.t`](../../image/sig/IMAGE.md#type-t) using a supersampled Z-buffer.

Performs 4D homogeneous frustum clipping, perspective-correct interpolation, depth-biased wireframes, and 2D billboard overlays.

**Raises** [`DrawRaster.RasterLimitError`](../sig/DRAW_RASTER.md#exn-rasterlimiterror) if `dpi` or canvas dimensions violate raster safety limits.

**Example** `let val b = FontBook.default () val cam = Geom3d.orbitCamera {target = Geom3d.origin3, distance = 5.0, azimuthDeg = 0.0, elevationDeg = 0.0, projection = Geom3d.Isometric {scale = 2.0, aspect = 1.0, near = 0.5, far = 20.0}} val sc = {widthPt = 16.0, heightPt = 16.0, background = SOME Color.white, camera = cam, lightDir = Geom3d.unitZ, ambient = 0.3, root = Empty3d} val img = rasterizeZBuffer (b, {dpi = 72.0, supersample = 1}) sc in Image.width img = 16 andalso Image.height img = 16 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rasterizezbuffer.dpi"></a>`dpi` | `real` |  |
| <a name="fld-rasterizezbuffer.supersample"></a>`supersample` | `int` |  |

---

<sub>Generated by runedoc from lib/draw/draw3d\_sig.sml; do not edit.</sub>
