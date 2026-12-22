(* First-class port model supporting ELK/yFiles port sides, ordering and
   ratio constraints, border offsets, and Graphviz compass point resolution.

   Area: Graphics *)
signature GRAPH_PORT =
sig
  (* ---- Types ---- *)

  (* Unique port identifier within a node. *)
  type port_id = string

  (* Side of a node boundary to which a port is attached. *)
  datatype port_side =
      PortNorth (* Top side (`minY`) of the node. *)
    | PortSouth (* Bottom side (`maxY`) of the node. *)
    | PortEast  (* Right side (`maxX`) of the node. *)
    | PortWest  (* Left side (`minX`) of the node. *)
    | PortFree  (* Unconstrained side chosen by layout or routing. *)

  (* Degree of port placement constraint enforced by layout engines. *)
  datatype port_constraint =
      PortsFree       (* Layout may assign both port sides and positions. *)
    | PortsFixedSide  (* Port side is fixed; order and ratio are free. *)
    | PortsFixedOrder (* Port side and relative order along each side are fixed. *)
    | PortsFixedRatio (* Port side and normalized position ratio in `[0, 1]` are fixed. *)
    | PortsFixedPos   (* Exact local port offset relative to node center is fixed. *)

  (* Graphviz 9-way compass attachment point on a node boundary or center. *)
  datatype compass =
      CompassN  (* North (top center). *)
    | CompassNE (* Northeast (top right). *)
    | CompassE  (* East (middle right). *)
    | CompassSE (* Southeast (bottom right). *)
    | CompassS  (* South (bottom center). *)
    | CompassSW (* Southwest (bottom left). *)
    | CompassW  (* West (middle left). *)
    | CompassNW (* Northwest (top left). *)
    | CompassC  (* Center of the node. *)

  (* Declarative port specification with side, order, ratio, border offset, and dimensions. *)
  type port_spec = {
    id : port_id,
    side : port_side,
    order : int,
    ratio : real option,
    borderOffsetPt : real,
    localOffset : Geom2d.vec option,
    size : Geom2d.size
  }

  (* ---- Defaults and compass helpers ---- *)

  (* `defaultSpec id` constructs a free port named `id` with zero border offset and zero size.

     Example: `#id (defaultSpec "p0") = "p0" andalso #side (defaultSpec "p0") = PortFree` *)
  val defaultSpec : port_id -> port_spec

  (* `parseCompass s` parses a Graphviz compass name (`n`, `ne`, `e`, `se`, `s`, `sw`, `w`, `nw`, `c`, `_`).

     Example: `parseCompass "nw" = SOME CompassNW andalso parseCompass "bad" = NONE` *)
  val parseCompass : string -> compass option

  (* `compassToString c` formats `c` as its lowercase Graphviz compass token.

     Example: `compassToString CompassSE = "se"` *)
  val compassToString : compass -> string

  (* `compassSide c` maps compass point `c` to its primary `port_side`.

     Example: `compassSide CompassN = PortNorth andalso compassSide CompassC = PortFree` *)
  val compassSide : compass -> port_side

  (* `compassDir c` returns the outward direction vector for `c` in top-down 2D coordinates.

     Example: `Real.== (#dy (compassDir CompassN), ~1.0)` *)
  val compassDir : compass -> Geom2d.vec

  (* `sideNormal side` returns the unit outward normal vector of `side`, or `Geom2d.zeroVec` for `PortFree`.

     Example: `Real.== (#dx (sideNormal PortEast), 1.0)` *)
  val sideNormal : port_side -> Geom2d.vec

  (* ---- Coordinate resolution ---- *)

  (* `resolveCompassBox (box, c)` resolves compass point `c` on axis-aligned `box`.

     Example: `let val p = resolveCompassBox ({minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 10.0}, CompassSE) in Real.== (#x p, 20.0) andalso Real.== (#y p, 10.0) end` *)
  val resolveCompassBox : Geom2d.box * compass -> Geom2d.point

  (* `resolveCompassShape (shape, box, c)` resolves compass point `c` on the boundary of `shape` fitted to `box`.

     Example: `let val p = resolveCompassShape (GraphShape.Diamond, {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, CompassE) in Real.abs (#x p - 20.0) < 1.0e~9 andalso Real.abs (#y p - 10.0) < 1.0e~9 end` *)
  val resolveCompassShape : GraphShape.t * Geom2d.box * compass -> Geom2d.point

  (* `resolvePortBox (box, spec)` computes the resolved 2D port position on `box` honoring `localOffset`, `ratio`, and `borderOffsetPt`.

     Example: `let val sp = {id = "in", side = PortWest, order = 0, ratio = SOME 0.5, borderOffsetPt = 3.0, localOffset = NONE, size = {width = 4.0, height = 4.0}} val p = resolvePortBox ({minX = 10.0, minY = 0.0, maxX = 50.0, maxY = 20.0}, sp) in Real.== (#x p, 7.0) andalso Real.== (#y p, 10.0) end` *)
  val resolvePortBox : Geom2d.box * port_spec -> Geom2d.point

  (* `resolvePortShape (shape, box, spec)` resolves `spec` onto the true boundary of `shape` plus `borderOffsetPt`.

     Example: `let val sp = {id = "e", side = PortEast, order = 0, ratio = SOME 0.5, borderOffsetPt = 0.0, localOffset = NONE, size = {width = 0.0, height = 0.0}} val p = resolvePortShape (GraphShape.Diamond, {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0}, sp) in Real.abs (#x p - 20.0) < 1.0e~9 end` *)
  val resolvePortShape : GraphShape.t * Geom2d.box * port_spec -> Geom2d.point

  (* `distributeSidePorts (box, side, specs)` orders `specs` by `#order`, assigns missing ratios evenly along `side`, and resolves positions on `box`.

     Example: `let val ps = distributeSidePorts ({minX = 0.0, minY = 0.0, maxX = 30.0, maxY = 10.0}, PortNorth, [defaultSpec "b", defaultSpec "a"]) in List.length ps = 2 end` *)
  val distributeSidePorts : Geom2d.box * port_side * port_spec list -> (port_id * Geom2d.point) list

  (* `distributeSidePortsShape (shape, box, side, specs)` orders `specs` by `#order` and resolves positions onto `shape`.

     Example: `let val ps = distributeSidePortsShape (GraphShape.Ellipse, {minX = 0.0, minY = 0.0, maxX = 40.0, maxY = 20.0}, PortSouth, [defaultSpec "p"]) in List.length ps = 1 end` *)
  val distributeSidePortsShape : GraphShape.t * Geom2d.box * port_side * port_spec list -> (port_id * Geom2d.point) list
end
