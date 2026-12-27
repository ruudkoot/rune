(* Display-only REPL configuration and automatic `Compiler.addPrettyPrinter`
   hooks for `Mesh.t`, `PolyMesh.t`, `HalfEdge.t`, `MeshBvh.t`,
   `MeshPointCloud.t`, and `MeshScene.scene` activated upon
   `rune-repl --library mesh/geom` or `:load mesh/geom`.

   Area: Graphics

   Equivalents: `Trimesh` / `Open3D` / `PyVista` REPL `__repr__` formatters. *)
signature MESH_REPL =
sig
  (* Display options controlling component preview count, ASCII borders, and detail lines. *)
  type print_options = {
    maxItems : int,
    ascii : bool,
    showDetails : bool
  }

  (* Default print options (`maxItems = 16`, `ascii = false`, `showDetails = true`). *)
  val defaultOptions : print_options

  (* Global mutable reference holding the active REPL mesh print options. *)
  val replOptions : print_options ref

  (* `setPrintOptions opts` updates `replOptions` and legacy refs to `opts`. *)
  val setPrintOptions : print_options -> unit

  (* `getPrintOptions ()` returns the synchronized active print options. *)
  val getPrintOptions : unit -> print_options

  (* Maximum scene nodes or components expanded in REPL pretty output (default `16`). *)
  val maxItems : int ref

  (* When `true`, render 7-bit ASCII symbols instead of UTF-8 formatting (default `false`). *)
  val ascii : bool ref

  (* When `true`, include bounding box and present attribute channels in mesh summaries (default `true`). *)
  val showDetails : bool ref

  (* `prettyMesh m` formats `m` as a compact `unit Pretty.doc` summary. *)
  val prettyMesh : Mesh.t -> unit Pretty.doc

  (* `prettyPolyMesh pm` formats `pm` as a compact `unit Pretty.doc` summary. *)
  val prettyPolyMesh : PolyMesh.t -> unit Pretty.doc

  (* `prettyHalfEdge he` formats `he` with vertex/edge/face/Euler counts as a `unit Pretty.doc`. *)
  val prettyHalfEdge : HalfEdge.t -> unit Pretty.doc

  (* `prettyBvh bvh` formats `bvh` tree statistics as a `unit Pretty.doc`. *)
  val prettyBvh : MeshBvh.t -> unit Pretty.doc

  (* `prettyPointCloud pc` formats `pc` point count and attributes as a `unit Pretty.doc`. *)
  val prettyPointCloud : MeshPointCloud.t -> unit Pretty.doc

  (* `prettyScene sc` formats `sc` hierarchy, materials, skins, and animations as a `unit Pretty.doc`. *)
  val prettyScene : MeshScene.scene -> unit Pretty.doc

  (* `prettyReport rep` formats a `MeshRepair.mesh_report` as a tabular `unit Pretty.doc`. *)
  val prettyReport : MeshRepair.mesh_report -> unit Pretty.doc

  (* `installPrinters ()` registers `Compiler.addPrettyPrinter` hooks for mesh types (no-op in batch builds). *)
  val installPrinters : unit -> unit
end
