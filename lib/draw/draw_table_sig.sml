(* Constraint-solved grid and table layout engine supporting colspan, rowspan,
   alignment, padding, spacing, per-side borders, rounded corners, port
   bounding boxes, inline LaTeX math, and Graphviz record parsing.

   Area: Graphics *)
signature DRAW_TABLE =
sig
  (* ---- Types ---- *)

  (* Horizontal alignment of cell text within its padded inner rectangle. *)
  datatype h_align = Left | Center | Right

  (* Vertical alignment of cell text within its padded inner rectangle. *)
  datatype v_align = Top | Middle | Bottom

  (* Per-side border visibility flags for tables and individual cells. *)
  type sides = {
    left : bool,
    right : bool,
    top : bool,
    bottom : bool
  }

  (* Single grid cell with position, spans, text/math content, styling, and optional port name. *)
  type cell = {
    row : int,
    col : int,
    rowspan : int,
    colspan : int,
    text : string,
    fontSizePt : real option,
    textColor : Color.t option,
    fill : Color.t option,
    borderWidthPt : real option,
    borderColor : Color.t option,
    sides : sides option,
    cornerRadiusPt : real,
    paddingPt : real option,
    hAlign : h_align,
    vAlign : v_align,
    minWidthPt : real,
    minHeightPt : real,
    port : string option
  }

  (* Grid table specification with spacing, outer border, background, and defaults. *)
  type table = {
    cells : cell list,
    cellSpacingPt : real,
    paddingPt : real,
    borderWidthPt : real,
    borderColor : Color.t,
    fill : Color.t option,
    cornerRadiusPt : real,
    sides : sides,
    defaultTextColor : Color.t,
    maxCellWidthPt : real option
  }

  (* ---- Defaults and presets ---- *)

  (* Border visibility record with all four sides enabled.

     Example: `#left allSides andalso #bottom allSides` *)
  val allSides : sides

  (* Border visibility record with all four sides disabled.

     Example: `not (#top noSides) andalso not (#right noSides)` *)
  val noSides : sides

  (* `defaultCell {row, col, text}` builds a 1x1 centered cell at `(row, col)` with inherited table styling.

     Example: `#rowspan (defaultCell {row = 1, col = 2, text = "x"}) = 1 andalso #colspan (defaultCell {row = 1, col = 2, text = "x"}) = 1` *)
  val defaultCell : {row : int, col : int, text : string} -> cell

  (* Empty table template with 0 pt cell spacing, 6 pt padding, 1 pt black border, and no cells.

     Example: `List.null (#cells emptyTable) andalso Real.== (#paddingPt emptyTable, 6.0)` *)
  val emptyTable : table

  (* ---- Constraint-solved layout and Graphviz record parser ---- *)

  (* `layout cfg` solves grid column widths and row heights and renders `table` to a `Draw.node`.

     Typesets cell text including inline LaTeX `$...$` via `FontLayout.layoutMixedMath` and returns overall `bounds` and named `ports`.

     Example: `let val b = FontBook.default () val tbl = {cells = [defaultCell {row = 0, col = 0, text = "A"}, defaultCell {row = 0, col = 1, text = "$x^2$"}], cellSpacingPt = 0.0, paddingPt = 4.0, borderWidthPt = 1.0, borderColor = Color.black, fill = NONE, cornerRadiusPt = 0.0, sides = allSides, defaultTextColor = Color.black, maxCellWidthPt = NONE} val r = layout {book = b, typeface = FontBook.latinModernPair, defaultSizePt = 10.0, table = tbl} in #maxX (#bounds r) > 0.0 andalso #maxY (#bounds r) > 0.0 end` *)
  val layout : {
    book : FontBook.t,
    typeface : FontBook.typeface_pair,
    defaultSizePt : real,
    table : table
  } -> {
    node : Draw.node,
    bounds : Geom2d.box,
    ports : (string * Geom2d.box) list
  }

  (* `parseRecord spec` parses a Graphviz `record`/`Mrecord` label string into a grid `table`.

     Supports alternating `{...}` horizontal/vertical groups, `|` dividers, `<port>` tags, and `\n`/`\l`/`\r` line breaks.

     Example: `let val t = parseRecord "{a|<p>b|{c|d}}" in List.length (#cells t) = 4 end` *)
  val parseRecord : string -> table
end
