(* Thin plotting compatibility bridge in `lib/compat/pari/plot` implementing
   all 33 PARI/GP 2.19.1 `graphic` functions over Rune's `lib/plot` and
   `lib/draw` (SVG, PNG, PDF, and PostScript/ASCII export).

   No Rune library under `lib/` may ever depend on `lib/compat/*`.

   Area: Mathematics, time, and finance

   Equivalents: PARI/GP `plot`, `ploth`, `plothraw`, `plotexport`,
   `plothexport`, `plothrawexport`, `plotinit`, `plotkill`, `plotmove`,
   `plotrmove`, `plotlines`, `plotrline`, `plotpoints`, `plotrpoint`,
   `plotbox`, `plotrbox`, `plotarc`, `plotstring`, `plotcolor`, `plotlinetype`,
   `plotpointsize`, `plotpointtype`, `plotclip`, `plotcopy`, `plotcursor`,
   `plotdraw`, `plotscale`, `plotrecth`, `plotrecthraw`, `plothsizes`,
   `psdraw`, `psploth`, `psplothraw`. *)
signature PARI_PLOT =
sig
  (* ---- Rectwindow canvas state ---- *)

  (* Immutable collection of PARI rectwindow buffers backed by `Draw.scene` primitives. *)
  type canvas

  (* Supported export formats (`"svg"`, `"ps"`, `"png"`, `"pdf"`). *)
  datatype format = FmtSvg | FmtPs | FmtPng | FmtPdf

  (* Empty rectwindow collection. *)
  val emptyCanvas : canvas

  (* ---- High-level function and data plotting ---- *)

  (* `plot ctx (f, a, b, opts)` renders an ASCII-art terminal plot of `f` on `[a, b]`.

     Equivalents: PARI/GP `plot`. *)
  val plot : PariGen.ctx -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * {ymin : RealBall.t option, ymax : RealBall.t option, width : int, height : int} -> string

  (* `ploth ctx (f, a, b, flags, nPts)` builds a `Draw.scene` plotting real/parametric/recursive curve `f` on `[a, b]` over `lib/plot`.

     Equivalents: PARI/GP `ploth`. *)
  val ploth : PariGen.ctx -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> Draw.scene * {xmin : real, xmax : real, ymin : real, ymax : real}

  (* `plothexport ctx (fmt, f, a, b, flags, nPts)` exports `ploth` directly to SVG/PS/PNG/PDF bytes.

     Equivalents: PARI/GP `plothexport`. *)
  val plothexport : PariGen.ctx -> format * (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> Word8Vector.vector

  (* `plothraw ctx (xs, ys, flags)` builds a `Draw.scene` from coordinate vectors `(xs, ys)`.

     Equivalents: PARI/GP `plothraw`. *)
  val plothraw : PariGen.ctx -> PariGen.gen * PariGen.gen * int -> Draw.scene

  (* `plothrawexport ctx (fmt, xs, ys, flags)` exports `plothraw` directly to SVG/PS/PNG/PDF bytes.

     Equivalents: PARI/GP `plothrawexport`. *)
  val plothrawexport : PariGen.ctx -> format * PariGen.gen * PariGen.gen * int -> Word8Vector.vector

  (* `plothsizes ()` returns the default plot dimensions `(width, height, hunit, vunit, fwidth, fheight, dpi)`.

     Equivalents: PARI/GP `plothsizes`. *)
  val plothsizes : unit -> {width : int, height : int, hunit : int, vunit : int, fwidth : int, fheight : int, dpi : int}

  (* `psploth ctx (f, a, b, flags, nPts)` renders `ploth` in PostScript/EPS format.

     Equivalents: PARI/GP `psploth`. *)
  val psploth : PariGen.ctx -> (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> string

  (* `psplothraw ctx (xs, ys, flags)` renders `plothraw` in PostScript/EPS format.

     Equivalents: PARI/GP `psplothraw`. *)
  val psplothraw : PariGen.ctx -> PariGen.gen * PariGen.gen * int -> string

  (* ---- Rectwindow low-level drawing primitives ---- *)

  (* `plotinit (cv, w, xOpt, yOpt, flags)` allocates rectwindow `w` of size `(x, y)` in `cv`.

     Equivalents: PARI/GP `plotinit`. *)
  val plotinit : canvas * int * int option * int option * int -> canvas

  (* `plotkill (cv, w)` frees rectwindow `w`.

     Equivalents: PARI/GP `plotkill`. *)
  val plotkill : canvas * int -> canvas

  (* `plotscale (cv, w, x1, x2, y1, y2)` sets the world coordinate bounding box of rectwindow `w`.

     Equivalents: PARI/GP `plotscale`. *)
  val plotscale : canvas * int * real * real * real * real -> canvas

  (* `plotmove (cv, w, x, y)` moves the cursor of rectwindow `w` to `(x, y)`.

     Equivalents: PARI/GP `plotmove`. *)
  val plotmove : canvas * int * real * real -> canvas

  (* `plotrmove (cv, w, dx, dy)` moves the cursor of rectwindow `w` by `(dx, dy)`.

     Equivalents: PARI/GP `plotrmove`. *)
  val plotrmove : canvas * int * real * real -> canvas

  (* `plotcursor (cv, w)` returns the current cursor coordinates `(x, y)` of rectwindow `w`.

     Equivalents: PARI/GP `plotcursor`. *)
  val plotcursor : canvas * int -> real * real

  (* `plotlines (cv, w, xs, ys, closeFlag)` draws a polyline or polygon through `(xs, ys)`.

     Equivalents: PARI/GP `plotlines`. *)
  val plotlines : canvas * int * real vector * real vector * bool -> canvas

  (* `plotrline (cv, w, dx, dy)` draws a line segment from cursor by `(dx, dy)`.

     Equivalents: PARI/GP `plotrline`. *)
  val plotrline : canvas * int * real * real -> canvas

  (* `plotpoints (cv, w, xs, ys)` plots point markers at `(xs, ys)`.

     Equivalents: PARI/GP `plotpoints`. *)
  val plotpoints : canvas * int * real vector * real vector -> canvas

  (* `plotrpoint (cv, w, dx, dy)` plots a single point relative to cursor by `(dx, dy)`.

     Equivalents: PARI/GP `plotrpoint`. *)
  val plotrpoint : canvas * int * real * real -> canvas

  (* `plotbox (cv, w, x2, y2, fillFlag)` draws a rectangle from cursor to `(x2, y2)`.

     Equivalents: PARI/GP `plotbox`. *)
  val plotbox : canvas * int * real * real * bool -> canvas

  (* `plotrbox (cv, w, dx, dy, fillFlag)` draws a rectangle relative to cursor by `(dx, dy)`.

     Equivalents: PARI/GP `plotrbox`. *)
  val plotrbox : canvas * int * real * real * bool -> canvas

  (* `plotarc (cv, w, rx, ry, startAngle, endAngle, fillFlag)` draws an elliptic arc around cursor.

     Equivalents: PARI/GP `plotarc`. *)
  val plotarc : canvas * int * real * real * real * real * bool -> canvas

  (* `plotstring (cv, w, text, flags)` draws string `text` at the cursor of rectwindow `w`.

     Equivalents: PARI/GP `plotstring`. *)
  val plotstring : canvas * int * string * int -> canvas

  (* `plotcolor (cv, w, colorIdx)` sets the active palette color of rectwindow `w`.

     Equivalents: PARI/GP `plotcolor`. *)
  val plotcolor : canvas * int * int -> canvas

  (* `plotlinetype (cv, w, lineType)` sets the stroke style of rectwindow `w`.

     Equivalents: PARI/GP `plotlinetype`. *)
  val plotlinetype : canvas * int * int -> canvas

  (* `plotpointsize (cv, w, size)` sets the marker radius scale of rectwindow `w`.

     Equivalents: PARI/GP `plotpointsize`. *)
  val plotpointsize : canvas * int * real -> canvas

  (* `plotpointtype (cv, w, ptType)` sets the marker glyph shape of rectwindow `w`.

     Equivalents: PARI/GP `plotpointtype`. *)
  val plotpointtype : canvas * int * int -> canvas

  (* `plotclip (cv, w)` clips all primitives of rectwindow `w` to its viewport.

     Equivalents: PARI/GP `plotclip`. *)
  val plotclip : canvas * int -> canvas

  (* `plotcopy (cv, srcW, dstW, dx, dy, flags)` copies primitives from `srcW` into `dstW` shifted by `(dx, dy)`.

     Equivalents: PARI/GP `plotcopy`. *)
  val plotcopy : canvas * int * int * real * real * int -> canvas

  (* `plotrecth ctx (cv, w, f, a, b, flags, nPts)` draws function curve `f` into rectwindow `w`.

     Equivalents: PARI/GP `plotrecth`. *)
  val plotrecth : PariGen.ctx -> canvas * int * (PariGen.gen -> PariGen.gen) * PariGen.gen * PariGen.gen * int * int -> canvas * {xmin : real, xmax : real, ymin : real, ymax : real}

  (* `plotrecthraw ctx (cv, w, data, flags)` draws raw coordinate vectors into rectwindow `w`.

     Equivalents: PARI/GP `plotrecthraw`. *)
  val plotrecthraw : PariGen.ctx -> canvas * int * PariGen.gen * int -> canvas

  (* `plotdraw (cv, placements, flags)` composites rectwindows `[(w, xOff, yOff)]` into a single `Draw.scene`.

     Equivalents: PARI/GP `plotdraw`. *)
  val plotdraw : canvas * (int * real * real) list * int -> Draw.scene

  (* `plotexport (fmt, cv, placements, flags)` composites rectwindows and exports to SVG/PS/PNG/PDF bytes.

     Equivalents: PARI/GP `plotexport`. *)
  val plotexport : format * canvas * (int * real * real) list * int -> Word8Vector.vector

  (* `psdraw (cv, placements, flags)` composites rectwindows into PostScript/EPS text.

     Equivalents: PARI/GP `psdraw`. *)
  val psdraw : canvas * (int * real * real) list * int -> string
end
