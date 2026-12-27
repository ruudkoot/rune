(* Heterogeneous multi-panel figure layout composing any renderable panels
   into grids, rows, columns, insets, and titled compositions with shared
   coordinate viewports and extensible payloads.

   Area: Graphics *)
signature VIZ_FIGURE =
sig
  (* ---- Types ---- *)

  (* Extensible SML '97 payload type carried by compiled panels for domain-specific picking and coordinate views. *)
  type panel_payload = exn

  (* Renderable rectangular panel producing a `Draw.scene` and optional `panel_payload`. *)
  type panel

  (* Composable single-panel or multi-panel figure layout tree. *)
  type t

  (* Resolved screen rectangle and optional domain payload of one compiled panel. *)
  type compiled_panel = {
    panelId : int,
    screenRectPt : Geom2d.box,
    payload : panel_payload option
  }

  (* Compiled figure pairing the combined `Draw.scene` with all resolved panel records. *)
  type compiled = {
    scene : Draw.scene,
    panels : compiled_panel vector
  }

  (* ---- Panel & figure constructors ---- *)

  (* `makePanel cfg` constructs a `panel` from nominal `#sizePt cfg` and stateful `#render cfg` callback.

     Example: `let val p = makePanel {sizePt = (100.0, 80.0), render = fn _ => fn {nextTag, ...} => {scene = {widthPt = 100.0, heightPt = 80.0, background = SOME Color.white, root = Draw.Empty}, nextTag = nextTag, payload = NONE}} val c = compile (FontBook.default ()) (single p) in Vector.length (#panels c) = 1 end` *)
  val makePanel : {
    sizePt : real * real,
    render : FontBook.t -> {
      panelId : int,
      nextTag : int,
      overrideSizePt : (real * real) option
    } -> {
      scene : Draw.scene,
      nextTag : int,
      payload : panel_payload option
    }
  } -> panel

  (* `fromScene sc` lifts a static `Draw.scene` into a `panel`, scaling proportionally if resized by an inset.

     Example: `let val p = fromScene {widthPt = 120.0, heightPt = 80.0, background = SOME Color.white, root = Draw.Empty} val sc = toDraw (FontBook.default ()) (single p) in Real.== (#widthPt sc, 120.0) end` *)
  val fromScene : Draw.scene -> panel

  (* `single p` lifts panel `p` into a single-panel figure.

     Figure: Heterogeneous 2-panel `row` with `withTitle` and an `inset` overlay composed from `fromScene` panels.

         let
           val book = FontBook.default ()
           val mkCard = fn (w, h, col) => fromScene {
             widthPt = w, heightPt = h, background = SOME Color.white,
             root = Draw.FillAndStroke {
               contours = DrawPath.roundedRect ({minX = 4.0, minY = 4.0, maxX = w - 4.0, maxY = h - 4.0}, 5.0, 5.0),
               rule = Draw.NonZero,
               fill = Draw.Solid (Color.withAlpha 0.16 col),
               style = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
               stroke = Draw.Solid col
             }
           }
           val mainFig = inset {
             parent = single (mkCard (180.0, 120.0, Vector.sub (ColorPalette.okabeIto, 4))),
             overlay = mkCard (64.0, 44.0, Vector.sub (ColorPalette.okabeIto, 5)),
             rectFrac = {minX = 0.56, minY = 0.12, maxX = 0.92, maxY = 0.50}
           }
           val sideFig = single (mkCard (150.0, 120.0, Vector.sub (ColorPalette.okabeIto, 2)))
         in
           toDraw book (withTitle "Heterogeneous VizFigure Composition" (row 10.0 [mainFig, sideFig]))
         end *)
  val single : panel -> t

  (* `grid cfg figs` arranges `figs` row-major in a `#rows cfg` by `#cols cfg` grid separated by `#gapPt cfg`.

     Figure: 2 x 2 heterogeneous `VizFigure.grid` composition styled with `withTheme` and `withTitle`.

         let
           val book = FontBook.default ()
           val pal = #palette VizTheme.publication
           fun mkPanel (idx, lbl) =
             let
               val col = Vector.sub (pal, idx mod Vector.length pal)
               val w = 156.0
               val h = 92.0
               val box = Draw.FillAndStroke {
                 contours = DrawPath.roundedRect ({minX = 4.0, minY = 4.0, maxX = w - 4.0, maxY = h - 4.0}, 5.0, 5.0),
                 rule = Draw.NonZero,
                 fill = Draw.Solid (Color.withAlpha 0.14 col),
                 style = {widthPt = 1.2, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
                 stroke = Draw.Solid col
               }
               val para = FontLayout.layoutParagraph {
                 book = book, typeface = #typeface VizTheme.publication, sizePt = 9.0,
                 maxWidthPt = NONE, lineHeightFactor = 1.15, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
               } lbl
               val txt = Draw.Paragraph {
                 origin = Geom2d.pt (0.5 * (w - #widthPt para), 0.5 * (h - #heightPt para)),
                 paragraph = para,
                 paint = Draw.Solid Color.black
               }
             in
               single (fromScene {widthPt = w, heightPt = h, background = SOME Color.white, root = Draw.Group [box, txt]})
             end
         in
           toDraw book
             (withTheme VizTheme.publication
               (withTitle "2 x 2 Heterogeneous VizFigure Grid"
                 (grid {rows = 2, cols = 2, gapPt = 10.0} [
                   mkPanel (4, "Panel A (Scatter)"),
                   mkPanel (0, "Panel B (Layered)"),
                   mkPanel (2, "Panel C (Matrix)"),
                   mkPanel (5, "Panel D (3D)")
                 ])))
         end *)
  val grid : {rows : int, cols : int, gapPt : real} -> t list -> t

  (* `row gapPt figs` arranges `figs` horizontally in a single row separated by `gapPt`. *)
  val row : real -> t list -> t

  (* `col gapPt figs` arranges `figs` vertically in a single column separated by `gapPt`. *)
  val col : real -> t list -> t

  (* `inset cfg` overlays `#overlay cfg` onto `#parent cfg` inside normalized fraction rectangle `#rectFrac cfg` in `[0, 1]^2`. *)
  val inset : {parent : t, overlay : panel, rectFrac : Geom2d.box} -> t

  (* `withTitle title fig` places centered prose or LaTeX math header `title` above `fig`. *)
  val withTitle : string -> t -> t

  (* `withTheme th fig` sets base theme `th` for title typography and container background of `fig`. *)
  val withTheme : VizTheme.t -> t -> t

  (* ---- Compilation and output ---- *)

  (* `compile book fig` lays out `fig`, invokes all panel renderers, and returns the combined scene and panel bounds.

     Example: `let val p = fromScene {widthPt = 80.0, heightPt = 60.0, background = SOME Color.white, root = Draw.Empty} val c = compile (FontBook.default ()) (row 8.0 [single p, single p]) in Vector.length (#panels c) = 2 andalso Real.== (#widthPt (#scene c), 168.0) end` *)
  val compile : FontBook.t -> t -> compiled

  (* `toDraw book fig` compiles `fig` and returns its combined `Draw.scene`. *)
  val toDraw : FontBook.t -> t -> Draw.scene

  (* `toImage (book, opts) fig` compiles `fig` and rasterizes it using `opts` into a pure native `Image.t`.

     Raises: `DrawRaster.RasterLimitError` if `#dpi opts <= 0.0`, `#supersample opts < 1`, or dimensions exceed raster limits. *)
  val toImage : FontBook.t * VizText.image_options -> t -> Image.t
end
