(* Catalog of Graphviz, TikZ, UML, and Entity-Relationship arrowheads,
   compound Graphviz arrowhead specification parsing, and geometric tip placement
   with exact shaft trim distances.

   Area: Graphics *)
signature DRAW_ARROW =
sig
  (* ---- Types ---- *)

  (* Supported arrowhead shapes covering Graphviz, TikZ, UML, and ER notations. *)
  datatype primitive =
      ArrowNormal       (* Graphviz filled/open forward triangle. *)
    | ArrowInv          (* Graphviz inverted backward triangle. *)
    | ArrowDot          (* Graphviz circular dot head. *)
    | ArrowBox          (* Graphviz square box head. *)
    | ArrowCrow         (* Graphviz crow's-foot pronged head. *)
    | ArrowDiamond      (* Graphviz diamond head. *)
    | ArrowTee          (* Graphviz perpendicular tee bar. *)
    | ArrowVee          (* Graphviz notched chevron vee head. *)
    | ArrowCurve        (* Graphviz forward concave arc cup. *)
    | ArrowIcurve       (* Graphviz inverted convex arc cup. *)
    | ArrowNone         (* Empty spacer head producing no geometry. *)
    | TikzStealth       (* TikZ swept stealth dart head. *)
    | TikzLatex         (* TikZ concave-sided LaTeX dart head. *)
    | TikzBarbed        (* TikZ curved barbed chevron head. *)
    | TikzTo            (* TikZ curved two-wing arrow head. *)
    | UmlGeneralization (* UML hollow generalization triangle. *)
    | UmlComposition    (* UML filled composition diamond. *)
    | UmlAggregation    (* UML hollow aggregation diamond. *)
    | ErOne             (* ER single perpendicular one-bar marker. *)
    | ErMany            (* ER three-pronged many crow's foot. *)
    | ErZeroOrOne       (* ER circle plus perpendicular one-bar marker. *)
    | ErZeroOrMany      (* ER circle plus three-pronged many crow's foot. *)

  (* Half-plane clipping modifier matching Graphviz `l` and `r` arrow prefixes. *)
  datatype side =
      SideBoth  (* Symmetric full arrowhead across both sides of the shaft. *)
    | SideLeft  (* Clipped to the left half-plane along the incoming shaft. *)
    | SideRight (* Clipped to the right half-plane along the incoming shaft. *)

  (* Interior fill modifier matching Graphviz `o` open prefix. *)
  datatype fill_mode =
      Filled (* Solid filled arrowhead interior. *)
    | Open   (* Hollow stroked outline arrowhead interior. *)

  (* One arrowhead component combining primitive shape, side clipping, and fill mode. *)
  type head_part = {
    prim : primitive,
    side : side,
    fill : fill_mode
  }

  (* Compound arrowhead specification stacked tip-to-tail (up to 4 parts). *)
  type spec = head_part list

  (* ---- Parsing and placement ---- *)

  (* `parseGraphvizSpec s` parses a Graphviz `arrowhead` grammar string `s` into up to 4 stacked `head_part` items.

     Supports `[o][l|r]` modifiers (and `[l|r][o]`), all 11 Graphviz primitives, and `empty`/`invempty`/`open` aliases.

     Example: `parseGraphvizSpec "odiamondnormal" = [{prim = ArrowDiamond, side = SideBoth, fill = Open}, {prim = ArrowNormal, side = SideBoth, fill = Filled}]` *)
  val parseGraphvizSpec : string -> spec

  (* `placeArrow cfg` renders arrowhead `spec` anchored at `tip` pointing along `tangentAngleRad` in radians.

     Returns the positioned `Draw.node` and `trimDistPt` by which the incoming edge shaft should be shortened before `tip`.

     Example: `let val r = placeArrow {spec = [{prim = ArrowNormal, side = SideBoth, fill = Filled}], tip = Geom2d.pt (50.0, 20.0), tangentAngleRad = 0.0, sizePt = 10.0, strokeWidthPt = 1.5, color = Color.black} in #trimDistPt r > 0.0 end` *)
  val placeArrow : {
    spec : spec,
    tip : Geom2d.point,
    tangentAngleRad : real,
    sizePt : real,
    strokeWidthPt : real,
    color : Color.t
  } -> {
    node : Draw.node,
    trimDistPt : real
  }
end
