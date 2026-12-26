# signature MESH_REPL

[3D Geometry Processing, Parameterization, and Point Clouds](../README.md) &rsaquo; Graphics &rsaquo; **MESH_REPL**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 16 of 16 entries documented |
| Tests | not listed |
| Source | [lib/mesh/geom/mesh\_repl\_sig.sml](../../../../lib/mesh/geom/mesh_repl_sig.sml) |

## Synopsis

```sml
signature MESH_REPL
structure MeshRepl :> MESH_REPL
```

| Implementation |  | Source |
| --- | --- | --- |
| [`MeshRepl`](../str/MeshRepl.md) | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for `Mesh.t`, `PolyMesh.t`, `HalfEdge.t`, `MeshBvh.t`, [`MeshPointCloud.t`](../sig/MESH_POINT_CLOUD.md#type-t), `MeshScene.scene`, and `MeshRepair.mesh_report`. | [lib/mesh/geom/mesh\_repl.sml](../../../../lib/mesh/geom/mesh_repl.sml) |

Display-only REPL configuration and automatic [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter)
hooks for [`Mesh.t`](../../mesh/sig/MESH.md#type-t), [`PolyMesh.t`](../../mesh/sig/POLY_MESH.md#type-t), [`HalfEdge.t`](../../mesh/sig/HALF_EDGE.md#type-t), [`MeshBvh.t`](../../mesh/sig/MESH_BVH.md#type-t),
[`MeshPointCloud.t`](../sig/MESH_POINT_CLOUD.md#type-t), and [`MeshScene.scene`](../../mesh/sig/MESH_SCENE.md#type-scene) activated upon
`rune-repl --library mesh/geom` or `:load mesh/geom`.

**Equivalents** `Trimesh` / `Open3D` / `PyVista` REPL `__repr__` formatters.

## Interface

<pre>
signature MESH_REPL =
sig
  type <a href="#type-print_options">print_options</a> = {
    <a href="#fld-print_options.maxitems">maxItems</a> : int,
    <a href="#fld-print_options.ascii">ascii</a> : bool,
    <a href="#fld-print_options.showdetails">showDetails</a> : bool
  }
  val <a href="#val-defaultoptions">defaultOptions</a> : print_options
  val <a href="#val-reploptions">replOptions</a> : print_options ref
  val <a href="#val-setprintoptions">setPrintOptions</a> : print_options -&gt; unit
  val <a href="#val-getprintoptions">getPrintOptions</a> : unit -&gt; print_options
  val <a href="#val-maxitems">maxItems</a> : int ref
  val <a href="#val-ascii">ascii</a> : bool ref
  val <a href="#val-showdetails">showDetails</a> : bool ref
  val <a href="#val-prettymesh">prettyMesh</a> : Mesh.t -&gt; unit Pretty.doc
  val <a href="#val-prettypolymesh">prettyPolyMesh</a> : PolyMesh.t -&gt; unit Pretty.doc
  val <a href="#val-prettyhalfedge">prettyHalfEdge</a> : HalfEdge.t -&gt; unit Pretty.doc
  val <a href="#val-prettybvh">prettyBvh</a> : MeshBvh.t -&gt; unit Pretty.doc
  val <a href="#val-prettypointcloud">prettyPointCloud</a> : MeshPointCloud.t -&gt; unit Pretty.doc
  val <a href="#val-prettyscene">prettyScene</a> : MeshScene.scene -&gt; unit Pretty.doc
  val <a href="#val-prettyreport">prettyReport</a> : MeshRepair.mesh_report -&gt; unit Pretty.doc
  val <a href="#val-installprinters">installPrinters</a> : unit -&gt; unit
end
</pre>

### <a name="type-print_options"></a>`print_options`

```sml
type print_options = {
  maxItems : int,
  ascii : bool,
  showDetails : bool
}
```

Display options controlling component preview count, ASCII borders, and detail lines.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-print_options.maxitems"></a>`maxItems` | `int` |  |
| <a name="fld-print_options.ascii"></a>`ascii` | `bool` |  |
| <a name="fld-print_options.showdetails"></a>`showDetails` | `bool` |  |

### <a name="val-defaultoptions"></a>`defaultOptions`

```sml
val defaultOptions : print_options
```

Default print options (`maxItems = 16`, `ascii = false`, `showDetails = true`).

### <a name="val-reploptions"></a>`replOptions`

```sml
val replOptions : print_options ref
```

Global mutable reference holding the active REPL mesh print options.

### <a name="val-setprintoptions"></a>`setPrintOptions`

```sml
val setPrintOptions : print_options -> unit
```

`setPrintOptions opts` updates [`replOptions`](#val-reploptions) and legacy refs to `opts`.

### <a name="val-getprintoptions"></a>`getPrintOptions`

```sml
val getPrintOptions : unit -> print_options
```

`getPrintOptions ()` returns the synchronized active print options.

### <a name="val-maxitems"></a>`maxItems`

```sml
val maxItems : int ref
```

Maximum scene nodes or components expanded in REPL pretty output (default `16`).

### <a name="val-ascii"></a>`ascii`

```sml
val ascii : bool ref
```

When `true`, render 7-bit ASCII symbols instead of UTF-8 formatting (default `false`).

### <a name="val-showdetails"></a>`showDetails`

```sml
val showDetails : bool ref
```

When `true`, include bounding box and present attribute channels in mesh summaries (default `true`).

### <a name="val-prettymesh"></a>`prettyMesh`

```sml
val prettyMesh : Mesh.t -> unit Pretty.doc
```

`prettyMesh m` formats `m` as a compact `unit Pretty.doc` summary.

### <a name="val-prettypolymesh"></a>`prettyPolyMesh`

```sml
val prettyPolyMesh : PolyMesh.t -> unit Pretty.doc
```

`prettyPolyMesh pm` formats `pm` as a compact `unit Pretty.doc` summary.

### <a name="val-prettyhalfedge"></a>`prettyHalfEdge`

```sml
val prettyHalfEdge : HalfEdge.t -> unit Pretty.doc
```

`prettyHalfEdge he` formats `he` with vertex/edge/face/Euler counts as a `unit Pretty.doc`.

### <a name="val-prettybvh"></a>`prettyBvh`

```sml
val prettyBvh : MeshBvh.t -> unit Pretty.doc
```

`prettyBvh bvh` formats `bvh` tree statistics as a `unit Pretty.doc`.

### <a name="val-prettypointcloud"></a>`prettyPointCloud`

```sml
val prettyPointCloud : MeshPointCloud.t -> unit Pretty.doc
```

`prettyPointCloud pc` formats `pc` point count and attributes as a `unit Pretty.doc`.

### <a name="val-prettyscene"></a>`prettyScene`

```sml
val prettyScene : MeshScene.scene -> unit Pretty.doc
```

`prettyScene sc` formats `sc` hierarchy, materials, skins, and animations as a `unit Pretty.doc`.

### <a name="val-prettyreport"></a>`prettyReport`

```sml
val prettyReport : MeshRepair.mesh_report -> unit Pretty.doc
```

`prettyReport rep` formats a [`MeshRepair.mesh_report`](../../mesh/sig/MESH_REPAIR.md#type-mesh_report) as a tabular `unit Pretty.doc`.

### <a name="val-installprinters"></a>`installPrinters`

```sml
val installPrinters : unit -> unit
```

`installPrinters ()` registers [`Compiler.addPrettyPrinter`](../../basis/sig/COMPILER.md#val-addprettyprinter) hooks for mesh types (no-op in batch builds).

---

<sub>Generated by runedoc from lib/mesh/geom/mesh\_repl\_sig.sml; do not edit.</sub>
