# signature MESH_DRAW

[3D Mesh Visualization and Rendering](../README.md) &rsaquo; Graphics &rsaquo; **MESH_DRAW**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 22 of 22 entries documented |
| Tests | not listed |
| Source | [lib/mesh/draw/mesh\_draw\_sig.sml](../../../../lib/mesh/draw/mesh_draw_sig.sml) |

## Synopsis

```sml
signature MESH_DRAW
structure MeshDraw :> MESH_DRAW
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshDraw`](../str/MeshDraw.md) |  | [lib/mesh/draw/mesh\_draw.sml](../../../../lib/mesh/draw/mesh_draw.sml) |

Native vector and analytical 3D mesh visualization bridging `lib/mesh` to
[`Draw3d`](../../draw/str/Draw3d.md), [`Draw`](../../draw/str/Draw.md), [`VizLegend`](../../viz/str/VizLegend.md), and [`VizFigure`](../../viz/str/VizFigure.md) for exact SVG/PDF export,
multi-view engineering sheets, scalar-field colormaps, and `runedoc`
visual documentation galleries.

## Contents

[Types](#types) &middot;
[Defaults and camera framing](#defaults-and-camera-framing) &middot;
[\`Draw3d\` node and overlay constructors](#draw3d-node-and-overlay-constructors) &middot;
[\`Draw.scene\` and \`VizFigure\` publication compositions](#drawscene-and-vizfigure-publication-compositions)

## Interface

<pre>
signature MESH_DRAW =
sig
  datatype <a href="#type-scalar_field">scalar_field</a> =
      <a href="#con-vertexscalar">VertexScalar</a> of RealVector.vector
    | <a href="#con-facescalar">FaceScalar</a> of RealVector.vector
  datatype <a href="#type-color_mode">color_mode</a> =
      <a href="#con-solidcolor">SolidColor</a> of Color.t
    | <a href="#con-vertexcolors">VertexColors</a>
    | <a href="#con-materialpalette">MaterialPalette</a>
    | <a href="#con-scalarcolormap">ScalarColormap</a> of {
        <a href="#fld-scalarcolormap.field">field</a> : scalar_field,
        <a href="#fld-scalarcolormap.stops">stops</a> : (real * Color.t) list,
        <a href="#fld-scalarcolormap.range">range</a> : (real * real) option,
        <a href="#fld-scalarcolormap.label">label</a> : string option
      }
  type <a href="#type-overlay_options">overlay_options</a> = {
    <a href="#fld-overlay_options.showwireframe">showWireframe</a> : bool,
    <a href="#fld-overlay_options.showboundaryedges">showBoundaryEdges</a> : bool,
    <a href="#fld-overlay_options.shownonmanifoldedges">showNonManifoldEdges</a> : bool,
    <a href="#fld-overlay_options.showvertexnormals">showVertexNormals</a> : real option,
    <a href="#fld-overlay_options.showbvhdepth">showBvhDepth</a> : int option,
    <a href="#fld-overlay_options.showobb">showObb</a> : bool
  }
  type <a href="#type-view_spec">view_spec</a> = {
    <a href="#fld-view_spec.widthpt">widthPt</a> : real,
    <a href="#fld-view_spec.heightpt">heightPt</a> : real,
    <a href="#fld-view_spec.theme">theme</a> : MeshDrawTheme.t,
    <a href="#fld-view_spec.camera">camera</a> : Geom3d.camera option,
    <a href="#fld-view_spec.shading">shading</a> : Draw3d.shading,
    <a href="#fld-view_spec.colormode">colorMode</a> : color_mode,
    <a href="#fld-view_spec.overlays">overlays</a> : overlay_options,
    <a href="#fld-view_spec.hsr">hsr</a> : Draw3d.hsr_mode,
    <a href="#fld-view_spec.title">title</a> : string option,
    <a href="#fld-view_spec.showcolorbar">showColorbar</a> : bool
  }
  val <a href="#val-nooverlays">noOverlays</a> : overlay_options
  val <a href="#val-defaultviewspec">defaultViewSpec</a> : view_spec
  val <a href="#val-autoorbitcamera">autoOrbitCamera</a> : {
    <a href="#fld-autoorbitcamera.azimuthdeg">azimuthDeg</a> : real,
    <a href="#fld-autoorbitcamera.elevationdeg">elevationDeg</a> : real,
    <a href="#fld-autoorbitcamera.aspect">aspect</a> : real,
    <a href="#fld-autoorbitcamera.fovyrad">fovYRad</a> : real option,
    <a href="#fld-autoorbitcamera.margin">margin</a> : real
  } -&gt; Geom3d.bbox3 -&gt; Geom3d.camera
  val <a href="#val-fourviewcameras">fourViewCameras</a> : {<a href="#fld-fourviewcameras.aspect">aspect</a> : real, <a href="#fld-fourviewcameras.margin">margin</a> : real} -&gt; Geom3d.bbox3 -&gt; {
    front : Geom3d.camera,
    top : Geom3d.camera,
    right : Geom3d.camera,
    iso : Geom3d.camera
  }
  val <a href="#val-meshtonode3d">meshToNode3d</a> : {
    <a href="#fld-meshtonode3d.theme">theme</a> : MeshDrawTheme.t,
    <a href="#fld-meshtonode3d.shading">shading</a> : Draw3d.shading,
    <a href="#fld-meshtonode3d.colormode">colorMode</a> : color_mode
  } -&gt; Mesh.t -&gt; Draw3d.node3d
  val <a href="#val-polymeshtonode3d">polyMeshToNode3d</a> : {<a href="#fld-polymeshtonode3d.theme">theme</a> : MeshDrawTheme.t, <a href="#fld-polymeshtonode3d.shading">shading</a> : Draw3d.shading} -&gt; PolyMesh.t -&gt; Draw3d.node3d
  val <a href="#val-scenetonode3d">sceneToNode3d</a> : {
    <a href="#fld-scenetonode3d.theme">theme</a> : MeshDrawTheme.t,
    <a href="#fld-scenetonode3d.shading">shading</a> : Draw3d.shading,
    <a href="#fld-scenetonode3d.pose">pose</a> : MeshScene.pose
  } -&gt; MeshScene.scene -&gt; Draw3d.node3d
  val <a href="#val-boundaryoverlay">boundaryOverlay</a> : {<a href="#fld-boundaryoverlay.color">color</a> : Color.t, <a href="#fld-boundaryoverlay.widthpt">widthPt</a> : real} -&gt; Mesh.t -&gt; Draw3d.node3d
  val <a href="#val-nonmanifoldoverlay">nonManifoldOverlay</a> : {<a href="#fld-nonmanifoldoverlay.color">color</a> : Color.t, <a href="#fld-nonmanifoldoverlay.widthpt">widthPt</a> : real} -&gt; Mesh.t -&gt; Draw3d.node3d
  val <a href="#val-normalquivers">normalQuivers</a> : {<a href="#fld-normalquivers.color">color</a> : Color.t, <a href="#fld-normalquivers.scale">scale</a> : real, <a href="#fld-normalquivers.stride">stride</a> : int} -&gt; Mesh.t -&gt; Draw3d.node3d
  val <a href="#val-bvhoverlay">bvhOverlay</a> : {<a href="#fld-bvhoverlay.color">color</a> : Color.t, <a href="#fld-bvhoverlay.maxdepth">maxDepth</a> : int, <a href="#fld-bvhoverlay.widthpt">widthPt</a> : real} -&gt; MeshBvh.t -&gt; Draw3d.node3d
  val <a href="#val-obboverlay">obbOverlay</a> : {<a href="#fld-obboverlay.color">color</a> : Color.t, <a href="#fld-obboverlay.widthpt">widthPt</a> : real} -&gt; MeshHull.obb -&gt; Draw3d.node3d
  val <a href="#val-pointcloudoverlay">pointCloudOverlay</a> : {<a href="#fld-pointcloudoverlay.color">color</a> : Color.t, <a href="#fld-pointcloudoverlay.radiuspt">radiusPt</a> : real} -&gt; MeshPointCloud.t -&gt; Draw3d.node3d
  val <a href="#val-toscene3d">toScene3d</a> : view_spec -&gt; Mesh.t -&gt; Draw3d.scene3d
  val <a href="#val-todraw">toDraw</a> : FontBook.t -&gt; view_spec -&gt; Mesh.t -&gt; Draw.scene
  val <a href="#val-meshpanel">meshPanel</a> : view_spec -&gt; Mesh.t -&gt; VizFigure.panel
  val <a href="#val-fourviewsheet">fourViewSheet</a> : {
    <a href="#fld-fourviewsheet.theme">theme</a> : MeshDrawTheme.t,
    <a href="#fld-fourviewsheet.panelsizept">panelSizePt</a> : real * real,
    <a href="#fld-fourviewsheet.shading">shading</a> : Draw3d.shading,
    <a href="#fld-fourviewsheet.colormode">colorMode</a> : color_mode,
    <a href="#fld-fourviewsheet.title">title</a> : string option
  } -&gt; Mesh.t -&gt; VizFigure.t
  val <a href="#val-comparisonsheet">comparisonSheet</a> : {
    <a href="#fld-comparisonsheet.theme">theme</a> : MeshDrawTheme.t,
    <a href="#fld-comparisonsheet.panelsizept">panelSizePt</a> : real * real,
    <a href="#fld-comparisonsheet.shading">shading</a> : Draw3d.shading,
    <a href="#fld-comparisonsheet.title">title</a> : string option
  } -&gt; (string * Mesh.t) list -&gt; VizFigure.t
end
</pre>

## Types

### <a name="type-scalar_field"></a>`scalar_field`

```sml
datatype scalar_field =
    VertexScalar of RealVector.vector
  | FaceScalar of RealVector.vector
```

Per-vertex or per-triangle scalar field mapped through a perceptual [`ColorPalette`](../../color/str/ColorPalette.md).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-vertexscalar"></a>`VertexScalar` | `RealVector.vector` | One scalar value per vertex (`length = Mesh.vertexCount m`). |
| <a name="con-facescalar"></a>`FaceScalar` | `RealVector.vector` | One scalar value per triangle (`length = Mesh.triangleCount m`). |

### <a name="type-color_mode"></a>`color_mode`

```sml
datatype color_mode =
    SolidColor of Color.t
  | VertexColors
  | MaterialPalette
  | ScalarColormap of {
      field : scalar_field,
      stops : (real * Color.t) list,
      range : (real * real) option,
      label : string option
    }
```

Surface coloring mode for [`Draw3d`](../../draw/str/Draw3d.md) mesh projection.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-solidcolor"></a>`SolidColor` | `Color.t` | Uniform single surface color across all triangles. |
| <a name="con-vertexcolors"></a>`VertexColors` |  | Use per-vertex linear RGBA `Mesh.colors` channel when present. |
| <a name="con-materialpalette"></a>`MaterialPalette` |  | Map per-triangle `Mesh.materialIds` onto the theme categorical palette. |
| <a name="con-scalarcolormap"></a>`ScalarColormap` | `{ field : scalar_field, stops : (real * Color.t) list, range : (real * real) option, label : string option }` | Map `field` linearly over `range` (auto min/max when `NONE`) through `stops`. |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalarcolormap.field"></a>`field` | `scalar_field` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalarcolormap.stops"></a>`stops` | `(real * Color.t) list` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalarcolormap.range"></a>`range` | `(real * real) option` |  |
| &nbsp;&nbsp;&nbsp;&nbsp;<a name="fld-scalarcolormap.label"></a>`label` | `string option` |  |

### <a name="type-overlay_options"></a>`overlay_options`

```sml
type overlay_options = {
  showWireframe : bool,
  showBoundaryEdges : bool,
  showNonManifoldEdges : bool,
  showVertexNormals : real option,
  showBvhDepth : int option,
  showObb : bool
}
```

Optional analytical geometry overlays drawn atop a 3D mesh.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-overlay_options.showwireframe"></a>`showWireframe` | `bool` |  |
| <a name="fld-overlay_options.showboundaryedges"></a>`showBoundaryEdges` | `bool` |  |
| <a name="fld-overlay_options.shownonmanifoldedges"></a>`showNonManifoldEdges` | `bool` |  |
| <a name="fld-overlay_options.showvertexnormals"></a>`showVertexNormals` | `real option` |  |
| <a name="fld-overlay_options.showbvhdepth"></a>`showBvhDepth` | `int option` |  |
| <a name="fld-overlay_options.showobb"></a>`showObb` | `bool` |  |

### <a name="type-view_spec"></a>`view_spec`

```sml
type view_spec = {
  widthPt : real,
  heightPt : real,
  theme : MeshDrawTheme.t,
  camera : Geom3d.camera option,
  shading : Draw3d.shading,
  colorMode : color_mode,
  overlays : overlay_options,
  hsr : Draw3d.hsr_mode,
  title : string option,
  showColorbar : bool
}
```

Panel specification for single-view 3D vector/Z-buffer mesh visualization.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-view_spec.widthpt"></a>`widthPt` | `real` |  |
| <a name="fld-view_spec.heightpt"></a>`heightPt` | `real` |  |
| <a name="fld-view_spec.theme"></a>`theme` | `MeshDrawTheme.t` |  |
| <a name="fld-view_spec.camera"></a>`camera` | `Geom3d.camera option` |  |
| <a name="fld-view_spec.shading"></a>`shading` | `Draw3d.shading` |  |
| <a name="fld-view_spec.colormode"></a>`colorMode` | `color_mode` |  |
| <a name="fld-view_spec.overlays"></a>`overlays` | `overlay_options` |  |
| <a name="fld-view_spec.hsr"></a>`hsr` | `Draw3d.hsr_mode` |  |
| <a name="fld-view_spec.title"></a>`title` | `string option` |  |
| <a name="fld-view_spec.showcolorbar"></a>`showColorbar` | `bool` |  |

## Defaults and camera framing

### <a name="val-nooverlays"></a>`noOverlays`

```sml
val noOverlays : overlay_options
```

Empty overlay configuration (all diagnostic overlays disabled).

**Example** `not (#showWireframe noOverlays) andalso not (#showObb noOverlays)`

### <a name="val-defaultviewspec"></a>`defaultViewSpec`

```sml
val defaultViewSpec : view_spec
```

Default publication view specification (`320 x 240 pt`, [`MeshDrawTheme.studio`](../sig/MESH_DRAW_THEME.md#val-studio), `HemisphereSmooth`).

**Example** `Real.== (#widthPt defaultViewSpec, 320.0) andalso Real.== (#heightPt defaultViewSpec, 240.0)`

### <a name="val-autoorbitcamera"></a>`autoOrbitCamera`

```sml
val autoOrbitCamera : {
  azimuthDeg : real,
  elevationDeg : real,
  aspect : real,
  fovYRad : real option,
  margin : real
} -> Geom3d.bbox3 -> Geom3d.camera
```

`autoOrbitCamera cfg bbox` frames `bbox` cleanly at `azimuthDeg`, `elevationDeg`, and `aspect` with margin factor `margin`.

**Example** `let val cam = autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 25.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (Geom3d.Box3 {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0}) in Geom3d.dist3 (#eye cam, #target cam) > 1.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-autoorbitcamera.azimuthdeg"></a>`azimuthDeg` | `real` |  |
| <a name="fld-autoorbitcamera.elevationdeg"></a>`elevationDeg` | `real` |  |
| <a name="fld-autoorbitcamera.aspect"></a>`aspect` | `real` |  |
| <a name="fld-autoorbitcamera.fovyrad"></a>`fovYRad` | `real option` |  |
| <a name="fld-autoorbitcamera.margin"></a>`margin` | `real` |  |

### <a name="val-fourviewcameras"></a>`fourViewCameras`

```sml
val fourViewCameras : {aspect : real, margin : real} -> Geom3d.bbox3 -> {
  front : Geom3d.camera,
  top : Geom3d.camera,
  right : Geom3d.camera,
  iso : Geom3d.camera
}
```

`fourViewCameras {aspect, margin} bbox` builds `(front, top, right, iso)` orthographic/isometric cameras framing `bbox`.

**Example** `let val cams = fourViewCameras {aspect = 1.0, margin = 1.15} (Geom3d.Box3 {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0}) in Geom3d.dist3 (#eye (#front cams), #target (#front cams)) > 1.0 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fourviewcameras.aspect"></a>`aspect` | `real` |  |
| <a name="fld-fourviewcameras.margin"></a>`margin` | `real` |  |

## \`Draw3d\` node and overlay constructors

### <a name="val-meshtonode3d"></a>`meshToNode3d`

```sml
val meshToNode3d : {
  theme : MeshDrawTheme.t,
  shading : Draw3d.shading,
  colorMode : color_mode
} -> Mesh.t -> Draw3d.node3d
```

`meshToNode3d {theme, shading, colorMode} m` converts `m` into a [`Draw3d.node3d`](../../draw/sig/DRAW3D.md#type-node3d).

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` if a [`ScalarColormap`](#con-scalarcolormap) field length mismatches vertex or triangle count.

**Example** `case meshToNode3d {theme = MeshDrawTheme.studio, shading = Draw3d.FlatDirectional, colorMode = SolidColor Color.black} Mesh.empty of Draw3d.Empty3d => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-meshtonode3d.theme"></a>`theme` | `MeshDrawTheme.t` |  |
| <a name="fld-meshtonode3d.shading"></a>`shading` | `Draw3d.shading` |  |
| <a name="fld-meshtonode3d.colormode"></a>`colorMode` | `color_mode` |  |

### <a name="val-polymeshtonode3d"></a>`polyMeshToNode3d`

```sml
val polyMeshToNode3d : {theme : MeshDrawTheme.t, shading : Draw3d.shading} -> PolyMesh.t -> Draw3d.node3d
```

`polyMeshToNode3d {theme, shading} pm` converts [`PolyMesh.t`](../../mesh/sig/POLY_MESH.md#type-t) preserving quad/N-gon wireframe edges into [`Draw3d.node3d`](../../draw/sig/DRAW3D.md#type-node3d).

**Example** `case polyMeshToNode3d {theme = MeshDrawTheme.studio, shading = Draw3d.FlatDirectional} PolyMesh.empty of Draw3d.Empty3d => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-polymeshtonode3d.theme"></a>`theme` | `MeshDrawTheme.t` |  |
| <a name="fld-polymeshtonode3d.shading"></a>`shading` | `Draw3d.shading` |  |

### <a name="val-scenetonode3d"></a>`sceneToNode3d`

```sml
val sceneToNode3d : {
  theme : MeshDrawTheme.t,
  shading : Draw3d.shading,
  pose : MeshScene.pose
} -> MeshScene.scene -> Draw3d.node3d
```

`sceneToNode3d {theme, shading, pose} sc` converts a posed [`MeshScene.scene`](../../mesh/sig/MESH_SCENE.md#type-scene) into a [`Draw3d.node3d`](../../draw/sig/DRAW3D.md#type-node3d).

**Example** `case sceneToNode3d {theme = MeshDrawTheme.studio, shading = Draw3d.FlatDirectional, pose = MeshScene.restPose MeshScene.empty} MeshScene.empty of Draw3d.Empty3d => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scenetonode3d.theme"></a>`theme` | `MeshDrawTheme.t` |  |
| <a name="fld-scenetonode3d.shading"></a>`shading` | `Draw3d.shading` |  |
| <a name="fld-scenetonode3d.pose"></a>`pose` | `MeshScene.pose` |  |

### <a name="val-boundaryoverlay"></a>`boundaryOverlay`

```sml
val boundaryOverlay : {color : Color.t, widthPt : real} -> Mesh.t -> Draw3d.node3d
```

`boundaryOverlay {color, widthPt} m` emits [`Draw3d.Polyline3d`](../../draw/sig/DRAW3D.md#con-polyline3d) segments for all open boundary edges of `m`.

![Open plane mesh with boundary edge, vertex normal quiver, and OBB overlays.](../fig/MESH_DRAW-val-boundaryoverlay-diagnostic-overlays.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val m = MeshPrim.plane {width = 2.0, depth = 1.6, segX = 3, segZ = 2}
  val spec : view_spec = {
    widthPt = 300.0,
    heightPt = 200.0,
    theme = MeshDrawTheme.cadShaded,
    camera = NONE,
    shading = Draw3d.FlatDirectional,
    colorMode = SolidColor (#surfaceColor MeshDrawTheme.cadShaded),
    overlays = {
      showWireframe = true,
      showBoundaryEdges = true,
      showNonManifoldEdges = false,
      showVertexNormals = SOME 0.35,
      showBvhDepth = NONE,
      showObb = true
    },
    hsr = Draw3d.DepthSortPainter,
    title = SOME "Wireframe, Boundary, Normals, and OBB Overlays",
    showColorbar = false
  }
in
  toDraw book spec m
end
```

</details>

**Example** `case boundaryOverlay {color = Color.black, widthPt = 1.0} (MeshPrim.plane {width = 1.0, depth = 1.0, segX = 1, segZ = 1}) of Draw3d.Group3d xs => List.length xs = 4 | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-boundaryoverlay.color"></a>`color` | `Color.t` |  |
| <a name="fld-boundaryoverlay.widthpt"></a>`widthPt` | `real` |  |

### <a name="val-nonmanifoldoverlay"></a>`nonManifoldOverlay`

```sml
val nonManifoldOverlay : {color : Color.t, widthPt : real} -> Mesh.t -> Draw3d.node3d
```

`nonManifoldOverlay {color, widthPt} m` emits highlighted edges for all edges with `> 2` incident faces.

**Example** `case nonManifoldOverlay {color = Color.black, widthPt = 1.0} (MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}) of Draw3d.Empty3d => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-nonmanifoldoverlay.color"></a>`color` | `Color.t` |  |
| <a name="fld-nonmanifoldoverlay.widthpt"></a>`widthPt` | `real` |  |

### <a name="val-normalquivers"></a>`normalQuivers`

```sml
val normalQuivers : {color : Color.t, scale : real, stride : int} -> Mesh.t -> Draw3d.node3d
```

`normalQuivers {color, scale, stride} m` emits [`Draw3d.Arrows3d`](../../draw/sig/DRAW3D.md#con-arrows3d) depicting unit vertex normals.

**Example** `case normalQuivers {color = Color.black, scale = 0.2, stride = 1} (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) of Draw3d.Arrows3d _ => true | _ => false`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-normalquivers.color"></a>`color` | `Color.t` |  |
| <a name="fld-normalquivers.scale"></a>`scale` | `real` |  |
| <a name="fld-normalquivers.stride"></a>`stride` | `int` |  |

### <a name="val-bvhoverlay"></a>`bvhOverlay`

```sml
val bvhOverlay : {color : Color.t, maxDepth : int, widthPt : real} -> MeshBvh.t -> Draw3d.node3d
```

`bvhOverlay {color, maxDepth, widthPt} bvh` emits wireframe boxes for BVH nodes up to `maxDepth`.

**Example** `let val bvh = MeshBvh.build MeshBvh.defaultMode (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) in case bvhOverlay {color = Color.black, maxDepth = 2, widthPt = 0.8} bvh of Draw3d.Group3d xs => not (List.null xs) | _ => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-bvhoverlay.color"></a>`color` | `Color.t` |  |
| <a name="fld-bvhoverlay.maxdepth"></a>`maxDepth` | `int` |  |
| <a name="fld-bvhoverlay.widthpt"></a>`widthPt` | `real` |  |

### <a name="val-obboverlay"></a>`obbOverlay`

```sml
val obbOverlay : {color : Color.t, widthPt : real} -> MeshHull.obb -> Draw3d.node3d
```

`obbOverlay {color, widthPt} obb` emits the 12 wireframe edges of a [`MeshHull.obb`](../../mesh/sig/MESH_HULL.md#type-obb).

**Example** `let val m = MeshPrim.box {width = 2.0, height = 1.0, depth = 1.0} val pts = Vector.tabulate (Mesh.vertexCount m, fn i => Mesh.vertexPos (m, i)) in case MeshHull.orientedBoundingBox pts of SOME obb => (case obbOverlay {color = Color.black, widthPt = 1.0} obb of Draw3d.Group3d xs => List.length xs = 12 | _ => false) | NONE => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-obboverlay.color"></a>`color` | `Color.t` |  |
| <a name="fld-obboverlay.widthpt"></a>`widthPt` | `real` |  |

### <a name="val-pointcloudoverlay"></a>`pointCloudOverlay`

```sml
val pointCloudOverlay : {color : Color.t, radiusPt : real} -> MeshPointCloud.t -> Draw3d.node3d
```

`pointCloudOverlay {color, radiusPt} pc` converts [`MeshPointCloud.t`](../../mesh-geom/sig/MESH_POINT_CLOUD.md#type-t) into [`Draw3d.Points3d`](../../draw/sig/DRAW3D.md#con-points3d).

**Example** `let val pc = MeshPointCloud.fromPoints (Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.0, 0.0, 0.0)]) in case pointCloudOverlay {color = Color.black, radiusPt = 2.0} pc of Draw3d.Points3d {points} => Vector.length points = 2 | _ => false end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-pointcloudoverlay.color"></a>`color` | `Color.t` |  |
| <a name="fld-pointcloudoverlay.radiuspt"></a>`radiusPt` | `real` |  |

## \`Draw.scene\` and \`VizFigure\` publication compositions

### <a name="val-toscene3d"></a>`toScene3d`

```sml
val toScene3d : view_spec -> Mesh.t -> Draw3d.scene3d
```

`toScene3d spec m` assembles a complete [`Draw3d.scene3d`](../../draw/sig/DRAW3D.md#type-scene3d) with overlays and auto-framed camera.

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` if a [`ScalarColormap`](#con-scalarcolormap) field length mismatches vertex or triangle count.

**Example** `let val sc = toScene3d defaultViewSpec (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) in Real.== (#widthPt sc, 320.0) andalso Real.== (#heightPt sc, 240.0) end`

### <a name="val-todraw"></a>`toDraw`

```sml
val toDraw : FontBook.t -> view_spec -> Mesh.t -> Draw.scene
```

`toDraw book spec m` projects `m` (plus optional colorbar and title) into a 2D vector [`Draw.scene`](../../draw/sig/DRAW.md#type-scene).

**Raises** [`MeshError.MeshError`](../../mesh/sig/MESH_ERROR.md#exn-mesherror) with `InvalidAttribute` if a [`ScalarColormap`](#con-scalarcolormap) field length mismatches vertex or triangle count.

![Geodesic-style height scalar field rendered with Viridis colormap and perceptual colorbar.](../fig/MESH_DRAW-val-todraw-scalar-colormap.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val m = MeshPrim.icoSphere {radius = 1.0, subdivisions = 1}
  val nV = Mesh.vertexCount m
  val scalars = RealVector.tabulate (nV, fn i =>
    let val p = Mesh.vertexPos (m, i)
    in #y p end)
  val spec : view_spec = {
    widthPt = 340.0,
    heightPt = 220.0,
    theme = MeshDrawTheme.studio,
    camera = NONE,
    shading = Draw3d.HemisphereSmooth,
    colorMode = ScalarColormap {
      field = VertexScalar scalars,
      stops = ColorPalette.viridis,
      range = SOME (~1.0, 1.0),
      label = SOME "Height y"
    },
    overlays = {
      showWireframe = true,
      showBoundaryEdges = false,
      showNonManifoldEdges = false,
      showVertexNormals = NONE,
      showBvhDepth = NONE,
      showObb = false
    },
    hsr = Draw3d.DepthSortPainter,
    title = SOME "Icosphere Height Scalar Field",
    showColorbar = true
  }
in
  toDraw book spec m
end
```

</details>

**Example** `let val sc = toDraw (FontBook.default ()) defaultViewSpec (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) in Real.== (#widthPt sc, 320.0) andalso Option.isSome (#background sc) end`

### <a name="val-meshpanel"></a>`meshPanel`

```sml
val meshPanel : view_spec -> Mesh.t -> VizFigure.panel
```

`meshPanel spec m` wraps a single mesh view as a composable [`VizFigure.panel`](../../viz/sig/VIZ_FIGURE.md#type-panel).

**Example** `let val fig = VizFigure.single (meshPanel defaultViewSpec (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0})) val sc = VizFigure.toDraw (FontBook.default ()) fig in Real.== (#widthPt sc, 320.0) end`

### <a name="val-fourviewsheet"></a>`fourViewSheet`

```sml
val fourViewSheet : {
  theme : MeshDrawTheme.t,
  panelSizePt : real * real,
  shading : Draw3d.shading,
  colorMode : color_mode,
  title : string option
} -> Mesh.t -> VizFigure.t
```

`fourViewSheet cfg m` builds a 2x2 Front/Top/Right/Isometric engineering [`VizFigure.t`](../../viz/sig/VIZ_FIGURE.md#type-t) sheet for `m`.

![Engineering 2x2 orthographic Front/Top/Right/Isometric sheet for an extruded L-bracket.](../fig/MESH_DRAW-val-fourviewsheet-four-view.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val ext = Vector.fromList [
    Geom2d.pt (~0.9, ~0.7), Geom2d.pt (0.9, ~0.7),
    Geom2d.pt (0.9, ~0.15), Geom2d.pt (~0.2, ~0.15),
    Geom2d.pt (~0.2, 0.8), Geom2d.pt (~0.9, 0.8)
  ]
  val m = MeshPrim.extrude2d {
    polygon = {exterior = ext, holes = Vector.fromList []},
    depth = 0.7,
    bevelSize = 0.0,
    bevelSegments = 0,
    capped = true
  }
  val fig = fourViewSheet {
    theme = MeshDrawTheme.blueprint,
    panelSizePt = (150.0, 110.0),
    shading = Draw3d.ShadedWireframe {
      wireColor = #wireColor MeshDrawTheme.blueprint,
      wireWidthPt = 0.55
    },
    colorMode = SolidColor (#surfaceColor MeshDrawTheme.blueprint),
    title = SOME "Four-View Engineering Sheet (L-Bracket)"
  } m
in
  VizFigure.toDraw book fig
end
```

</details>

**Example** `let val fig = fourViewSheet {theme = MeshDrawTheme.studio, panelSizePt = (120.0, 90.0), shading = Draw3d.FlatDirectional, colorMode = SolidColor (#surfaceColor MeshDrawTheme.studio), title = NONE} (MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}) val c = VizFigure.compile (FontBook.default ()) fig in Vector.length (#panels c) = 4 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fourviewsheet.theme"></a>`theme` | `MeshDrawTheme.t` |  |
| <a name="fld-fourviewsheet.panelsizept"></a>`panelSizePt` | `real * real` |  |
| <a name="fld-fourviewsheet.shading"></a>`shading` | `Draw3d.shading` |  |
| <a name="fld-fourviewsheet.colormode"></a>`colorMode` | `color_mode` |  |
| <a name="fld-fourviewsheet.title"></a>`title` | `string option` |  |

### <a name="val-comparisonsheet"></a>`comparisonSheet`

```sml
val comparisonSheet : {
  theme : MeshDrawTheme.t,
  panelSizePt : real * real,
  shading : Draw3d.shading,
  title : string option
} -> (string * Mesh.t) list -> VizFigure.t
```

`comparisonSheet cfg items` builds a side-by-side labeled [`VizFigure.t`](../../viz/sig/VIZ_FIGURE.md#type-t) comparing meshes.

![Side-by-side comparison of Platonic solids rendered in clay shading.](../fig/MESH_DRAW-val-comparisonsheet-comparison.svg)

<details><summary>Code</summary>

```sml
let
  val book = FontBook.default ()
  val items = [
    ("Tetrahedron", MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}),
    ("Octahedron", MeshPrim.platonic {solid = MeshPrim.Octahedron, radius = 1.0}),
    ("Icosahedron", MeshPrim.platonic {solid = MeshPrim.Icosahedron, radius = 1.0})
  ]
  val fig = comparisonSheet {
    theme = MeshDrawTheme.clay,
    panelSizePt = (115.0, 100.0),
    shading = Draw3d.ShadedWireframe {
      wireColor = #wireColor MeshDrawTheme.clay,
      wireWidthPt = 0.55
    },
    title = SOME "Platonic Solids Comparison"
  } items
in
  VizFigure.toDraw book fig
end
```

</details>

**Example** `let val fig = comparisonSheet {theme = MeshDrawTheme.studio, panelSizePt = (100.0, 80.0), shading = Draw3d.FlatDirectional, title = SOME "Comp"} [("A", MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}), ("B", MeshPrim.platonic {solid = MeshPrim.Octahedron, radius = 1.0})] val c = VizFigure.compile (FontBook.default ()) fig in Vector.length (#panels c) = 2 end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-comparisonsheet.theme"></a>`theme` | `MeshDrawTheme.t` |  |
| <a name="fld-comparisonsheet.panelsizept"></a>`panelSizePt` | `real * real` |  |
| <a name="fld-comparisonsheet.shading"></a>`shading` | `Draw3d.shading` |  |
| <a name="fld-comparisonsheet.title"></a>`title` | `string option` |  |

## See also

[`MESH_DRAW_THEME`](../sig/MESH_DRAW_THEME.md), `Draw3d`, `Draw`, `VizLegend`, `VizFigure`

---

<sub>Generated by runedoc from lib/mesh/draw/mesh\_draw\_sig.sml; do not edit.</sub>
