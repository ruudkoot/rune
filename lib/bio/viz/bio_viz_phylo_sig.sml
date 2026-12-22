(* Pure-SML phylogenetic tree rendering (rectangular, slanted, and radial /
   circular phylograms and cladograms) with branch-length scale bars, bootstrap
   support badges, clade highlights, and tip annotation strips over `lib/draw`,
   `lib/svg`, and `lib/viz`.

   Area: Science and engineering *)
signature BIO_VIZ_PHYLO =
sig
  (* ---- Types ---- *)

  (* Tree geometric layout style. *)
  datatype layout =
      Rectangular  (* Orthogonal rectangular phylogram / cladogram. *)
    | Slanted      (* Diagonal / slanted cladogram branches. *)
    | Circular     (* Radial circular tree spanning `[0, 360)` degrees. *)
    | Fan of {startDeg : real, sweepDeg : real} (* Partial circular fan tree. *)

  (* Colored background highlight spanning all descendants of a clade root node. *)
  type clade_highlight = {
    nodeId : int,
    label : string option,
    fill : Color.t
  }

  (* Configuration for phylogenetic tree rendering. *)
  type config = {
    layout : layout,
    useBranchLengths : bool,
    widthPt : real,
    heightPt : real,
    title : string option,
    showTipLabels : bool,
    showSupport : bool,
    minSupportToShow : real,
    showScaleBar : bool,
    highlights : clade_highlight list,
    collapsedNodes : (int * string) list,
    tipColors : (string * Color.t) list,
    theme : BioVizTheme.theme
  }

  (* ---- Default Config & Renderers ---- *)

  (* Default rectangular phylogram configuration (`480 x 360 pt`, `BioVizTheme.publication`). *)
  val defaultConfig : config

  (* `toDraw (book, cfg, t)` renders phylogenetic tree `t` into a `Draw.scene` using font book `book`. *)
  val toDraw : FontBook.t * config * BioPhylo.tree -> Draw.scene

  (* `toPanel (cfg, t)` lifts phylogenetic tree `t` into a composable `VizFigure.panel`. *)
  val toPanel : config * BioPhylo.tree -> VizFigure.panel

  (* `toSvg (book, cfg, t)` renders `t` directly into a typed `Svg.document`. *)
  val toSvg : FontBook.t * config * BioPhylo.tree -> Svg.document
end
