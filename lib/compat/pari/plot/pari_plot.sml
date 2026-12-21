(* Thin PARI/GP 2.19.1 `graphic` compatibility facade (`PariPlot`) over
   Rune's `lib/plot`, `lib/draw`, `lib/svg/draw`, `lib/png`, and `lib/pdf/draw`.

   Pure SML '97 implementation with immutable rectwindow buffers, full flag
   decoding, PostScript/EPS vector & glyph emission, and ASCII terminal plot
   rendering. *)

(* Implements: PARI_PLOT *)
structure PariPlot :> PARI_PLOT =
struct
  (* ---- Format & flag constants ---- *)

  datatype format = FmtSvg | FmtPs | FmtPng | FmtPdf

  val nan : real = 0.0 / 0.0

  (* PARI/GP ploth / plotrecth / plothraw bitmask flags *)
  val flagParametric : int = 1
  val flagRecursive : int = 2
  val flagNoRescale : int = 4
  val flagNoXAxis : int = 8
  val flagNoYAxis : int = 16
  val flagNoFrame : int = 32
  val flagNoLines : int = 64
  val flagPoints : int = 128
  val flagSplines : int = 256
  val flagNoXTicks : int = 512
  val flagNoYTicks : int = 1024
  val flagSameTicks : int = 2048

  fun hasFlag (flags : int, bit : int) : bool =
    Word.andb (Word.fromInt flags, Word.fromInt bit) <> 0w0

  fun checkFinite (oper : string, x : real) : real =
    if Real.isFinite x then x
    else MathError.raiseError (MathError.Domain, oper, "expected finite real value")

  (* ---- Default sizes & PARI colormap ---- *)

  fun plothsizes () : {
        width : int,
        height : int,
        hunit : int,
        vunit : int,
        fwidth : int,
        fheight : int,
        dpi : int
      } = {
    width = 640,
    height = 480,
    hunit = 4,
    vunit = 4,
    fwidth = 6,
    fheight = 12,
    dpi = 72
  }

  val pariPalette : Color.t vector = Vector.fromList [
    Color.fromRgb8 (255, 255, 255), (* 0: white *)
    Color.fromRgb8 (0, 0, 0),       (* 1: black *)
    Color.fromRgb8 (0, 0, 255),     (* 2: blue *)
    Color.fromRgb8 (160, 82, 45),   (* 3: sienna *)
    Color.fromRgb8 (255, 0, 0),     (* 4: red *)
    Color.fromRgb8 (0, 160, 0),     (* 5: green *)
    Color.fromRgb8 (140, 140, 140), (* 6: grey *)
    Color.fromRgb8 (200, 140, 0)    (* 7: dark yellow/orange *)
  ]

  fun paletteColor (oper : string, idx : int) : Color.t =
    if idx < 0 then
      MathError.raiseError (MathError.Domain, oper, "negative color index")
    else if idx < Vector.length pariPalette then
      Vector.sub (pariPalette, idx)
    else
      let
        val oi = ColorPalette.okabeIto
        val k = (idx - Vector.length pariPalette) mod Vector.length oi
      in
        Vector.sub (oi, k)
      end

  fun strokeStyleOf (lineType : int) : DrawPath.stroke_style =
    let
      val w = if lineType < 0 then 0.7 else 1.2
      val pat =
        if lineType < 0 then []
        else
          case lineType mod 6 of
            0 => []
          | 1 => []
          | 2 => [6.0, 4.0]
          | 3 => [1.5, 3.0]
          | 4 => [6.0, 3.0, 1.5, 3.0]
          | _ => [10.0, 4.0]
    in
      {
        widthPt = w,
        cap = DrawPath.CapRound,
        join = DrawPath.JoinRound,
        dash = pat,
        dashOffset = 0.0
      }
    end

  (* ---- Numeric / PariGen conversions ---- *)

  fun genToFiniteReal (oper : string, ctx : PariGen.ctx, g : PariGen.gen) : real =
    let
      val rb = PariGen.toRealBall (ctx, g)
    in
      if not (RealBall.isFinite rb) then
        MathError.raiseError (MathError.Domain, oper, "expected finite real value")
      else
        let val x = RealBall.toReal rb
        in checkFinite (oper, x) end
    end

  fun genToRealOpt (ctx : PariGen.ctx, g : PariGen.gen) : real option =
    let
      val rb = PariGen.toRealBall (ctx, g)
    in
      if not (RealBall.isFinite rb) then NONE
      else
        let val x = RealBall.toReal rb
        in if Real.isFinite x then SOME x else NONE end
    end
    handle _ => NONE

  fun realToGen (x : real) : PariGen.gen =
    PariGen.GReal (RealBall.fromRealExact x)

  fun genToRealVec (oper : string, ctx : PariGen.ctx, g : PariGen.gen) : real vector =
    let
      fun conv v = Vector.map (fn item => genToFiniteReal (oper, ctx, item)) v
    in
      case g of
        PariGen.GVec v => conv v
      | PariGen.GCol v => conv v
      | PariGen.GList xs => conv (Vector.fromList xs)
      | PariGen.GVecSmall iv => Vector.map Real.fromInt iv
      | _ => MathError.raiseError (MathError.Domain, oper, "expected coordinate vector")
    end

  fun extractVecElements (g : PariGen.gen) : PariGen.gen vector option =
    case g of
      PariGen.GVec v => SOME v
    | PariGen.GCol v => SOME v
    | PariGen.GList xs => SOME (Vector.fromList xs)
    | PariGen.GVecSmall iv => SOME (Vector.map (fn i => PariGen.GInt (IntInf.fromInt i)) iv)
    | _ => NONE

  fun isVectorGen (g : PariGen.gen) : bool =
    case g of
      PariGen.GVec _ => true
    | PariGen.GCol _ => true
    | PariGen.GList _ => true
    | PariGen.GVecSmall _ => true
    | _ => false

  (* ---- Arc & spline contour builders ---- *)

  fun arcToContours (center : Geom2d.point, rx : real, ry : real,
                     startAngle : real, endAngle : real, filled : bool) : Geom2d.segment list list =
    let
      val cx = #x center
      val cy = #y center
      val dTheta = endAngle - startAngle
    in
      if not (Real.isFinite cx) orelse not (Real.isFinite cy)
         orelse not (Real.isFinite rx) orelse not (Real.isFinite ry)
         orelse not (Real.isFinite dTheta)
         orelse rx <= 0.0 orelse ry <= 0.0 then
        []
      else if Real.abs dTheta >= 2.0 * Math.pi - 1.0e~9 then
        DrawPath.ellipse (center, rx, ry)
      else if Real.abs dTheta < 1.0e~12 then
        []
      else
        let
          val nSlices = Int.max (1, Real.ceil (Real.abs dTheta / (0.5 * Math.pi)))
          val step = dTheta / Real.fromInt nSlices
          val alpha = (4.0 / 3.0) * (Math.sin (0.25 * step) / Math.cos (0.25 * step))
          fun ptAt t =
            Geom2d.pt (cx + rx * Math.cos t, cy - ry * Math.sin t)
          fun sliceSeg i =
            let
              val t0 = startAngle + Real.fromInt i * step
              val t1 = if i = nSlices - 1 then endAngle else t0 + step
              val p0 = ptAt t0
              val p3 = ptAt t1
              val c1 = Geom2d.pt (#x p0 - alpha * rx * Math.sin t0,
                                  #y p0 - alpha * ry * Math.cos t0)
              val c2 = Geom2d.pt (#x p3 + alpha * rx * Math.sin t1,
                                  #y p3 + alpha * ry * Math.cos t1)
            in
              Geom2d.SegCubic (p0, c1, c2, p3)
            end
          val arcSegs = List.tabulate (nSlices, sliceSeg)
        in
          if filled then
            let
              val pStart = ptAt startAngle
              val pEnd = ptAt endAngle
            in
              [arcSegs @ [Geom2d.SegLine (pEnd, center), Geom2d.SegLine (center, pStart)]]
            end
          else
            [arcSegs]
        end
    end

  fun flattenCatmullPts (pts : (real * real) list) : (real * real) list =
    if List.length pts < 3 then pts
    else
      let
        val gPts = Vector.fromList (List.map Geom2d.pt pts)
        val segs =
          case DrawPath.catmullRom (gPts, false) of
            c :: _ => c
          | [] => []
        fun addSeg (seg, acc) =
          let
            val flat = Geom2d.flattenSegment (0.01, seg)
            val tailPts = case flat of _ :: rest => rest | [] => []
          in
            List.foldl (fn (p, a) => (#x p, #y p) :: a) acc tailPts
          end
      in
        case pts of
          [] => []
        | p0 :: _ => List.rev (List.foldl addSeg [p0] segs)
      end

  (* ---- Rectwindow buffer & state ---- *)

  type world_scale = {x1 : real, x2 : real, y1 : real, y2 : real}

  datatype prim =
      PPolyline of {pts : Geom2d.point list, closed : bool, color : Color.t, lineType : int}
    | PRect of {box : Geom2d.box, filled : bool, color : Color.t, lineType : int}
    | PArc of {
        center : Geom2d.point,
        rx : real,
        ry : real,
        startAngle : real,
        endAngle : real,
        filled : bool,
        color : Color.t,
        lineType : int
      }
    | PPoints of {pts : Geom2d.point list, color : Color.t, ptType : int, ptSize : real}
    | PString of {origin : Geom2d.point, text : string, hAlign : int, vAlign : int, color : Color.t}
    | PClip of {box : Geom2d.box, ops : prim list}
    | PGroup of {offset : real * real, ops : prim list}

  type rectwin = {
    width : real,
    height : real,
    scale : world_scale option,
    cursor : real * real,
    cursorLocal : Geom2d.point,
    colorIdx : int,
    lineType : int,
    pointSize : real,
    pointType : int,
    opsRev : prim list
  }

  type canvas = rectwin IntMap.map

  val emptyCanvas : canvas = IntMap.empty

  fun lookupWin (oper : string, cv : canvas, w : int) : rectwin =
    if w < 0 then
      MathError.raiseError (MathError.Domain, oper, "negative rectwindow id")
    else
      case IntMap.find (cv, w) of
        SOME win => win
      | NONE =>
          MathError.raiseError (MathError.Domain, oper,
                                "uninitialized rectwindow id " ^ Int.toString w)

  fun worldToLocal (win : rectwin, x : real, y : real) : Geom2d.point =
    case #scale win of
      NONE => Geom2d.pt (x, y)
    | SOME {x1, x2, y1, y2} =>
        let
          val lx = (#width win) * (x - x1) / (x2 - x1)
          val ly = (#height win) * (y2 - y) / (y2 - y1)
        in
          Geom2d.pt (lx, ly)
        end

  fun localToWorld (win : rectwin, p : Geom2d.point) : real * real =
    case #scale win of
      NONE => (#x p, #y p)
    | SOME {x1, x2, y1, y2} =>
        let
          val wx = x1 + (#x p / #width win) * (x2 - x1)
          val wy = y2 - (#y p / #height win) * (y2 - y1)
        in
          (wx, wy)
        end

  fun worldRadiiToLocal (win : rectwin, rx : real, ry : real) : real * real =
    case #scale win of
      NONE => (rx, ry)
    | SOME {x1, x2, y1, y2} =>
        (rx * #width win / Real.abs (x2 - x1),
         ry * #height win / Real.abs (y2 - y1))

  fun withWin (cv : canvas, w : int, win : rectwin) : canvas =
    IntMap.insert (cv, w, win)

  fun appendPrim (win : rectwin, opNode : prim) : rectwin =
    {
      width = #width win,
      height = #height win,
      scale = #scale win,
      cursor = #cursor win,
      cursorLocal = #cursorLocal win,
      colorIdx = #colorIdx win,
      lineType = #lineType win,
      pointSize = #pointSize win,
      pointType = #pointType win,
      opsRev = opNode :: #opsRev win
    }

  (* ---- Rectwindow low-level drawing primitives ---- *)

  fun plotinit (cv : canvas, w : int, xOpt : int option, yOpt : int option, flags : int) : canvas =
    let
      val _ = if w < 0 then MathError.raiseError (MathError.Domain, "PariPlot.plotinit", "negative rectwindow id") else ()
      val sz = plothsizes ()
      val rel = hasFlag (flags, flagParametric)
      fun resolveDim (opt : int option, defVal : int) : real =
        case opt of
          NONE => Real.fromInt defVal
        | SOME v =>
            if v <= 0 then
              MathError.raiseError (MathError.Domain, "PariPlot.plotinit", "non-positive window dimension")
            else if rel then
              let
                val full = Real.fromInt defVal
              in
                if v = 1 then full
                else if v <= 100 then full * Real.fromInt v / 100.0
                else full * Real.fromInt v / 1000.0
              end
            else
              Real.fromInt v
      val winW = resolveDim (xOpt, #width sz)
      val winH = resolveDim (yOpt, #height sz)
      val win : rectwin = {
        width = winW,
        height = winH,
        scale = NONE,
        cursor = (0.0, 0.0),
        cursorLocal = Geom2d.origin,
        colorIdx = 1,
        lineType = 0,
        pointSize = 1.0,
        pointType = 0,
        opsRev = []
      }
    in
      IntMap.insert (cv, w, win)
    end

  fun plotkill (cv : canvas, w : int) : canvas =
    let
      val _ = lookupWin ("PariPlot.plotkill", cv, w)
    in
      IntMap.remove (cv, w)
    end

  fun plotscale (cv : canvas, w : int, x1 : real, x2 : real, y1 : real, y2 : real) : canvas =
    let
      val oper = "PariPlot.plotscale"
      val win = lookupWin (oper, cv, w)
      val _ = checkFinite (oper, x1)
      val _ = checkFinite (oper, x2)
      val _ = checkFinite (oper, y1)
      val _ = checkFinite (oper, y2)
      val _ =
        if Real.== (x1, x2) orelse Real.== (y1, y2) then
          MathError.raiseError (MathError.Domain, oper, "degenerate plotscale bounds")
        else ()
      val tmpWin : rectwin = {
        width = #width win,
        height = #height win,
        scale = SOME {x1 = x1, x2 = x2, y1 = y1, y2 = y2},
        cursor = #cursor win,
        cursorLocal = #cursorLocal win,
        colorIdx = #colorIdx win,
        lineType = #lineType win,
        pointSize = #pointSize win,
        pointType = #pointType win,
        opsRev = #opsRev win
      }
      val newCursor = localToWorld (tmpWin, #cursorLocal win)
      val newWin : rectwin = {
        width = #width tmpWin,
        height = #height tmpWin,
        scale = #scale tmpWin,
        cursor = newCursor,
        cursorLocal = #cursorLocal tmpWin,
        colorIdx = #colorIdx tmpWin,
        lineType = #lineType tmpWin,
        pointSize = #pointSize tmpWin,
        pointType = #pointType tmpWin,
        opsRev = #opsRev tmpWin
      }
    in
      withWin (cv, w, newWin)
    end

  fun plotmove (cv : canvas, w : int, x : real, y : real) : canvas =
    let
      val oper = "PariPlot.plotmove"
      val win = lookupWin (oper, cv, w)
      val _ = checkFinite (oper, x)
      val _ = checkFinite (oper, y)
      val lp = worldToLocal (win, x, y)
      val newWin : rectwin = {
        width = #width win,
        height = #height win,
        scale = #scale win,
        cursor = (x, y),
        cursorLocal = lp,
        colorIdx = #colorIdx win,
        lineType = #lineType win,
        pointSize = #pointSize win,
        pointType = #pointType win,
        opsRev = #opsRev win
      }
    in
      withWin (cv, w, newWin)
    end

  fun plotrmove (cv : canvas, w : int, dx : real, dy : real) : canvas =
    let
      val oper = "PariPlot.plotrmove"
      val win = lookupWin (oper, cv, w)
      val _ = checkFinite (oper, dx)
      val _ = checkFinite (oper, dy)
      val (cx, cy) = #cursor win
    in
      plotmove (cv, w, cx + dx, cy + dy)
    end

  fun plotcursor (cv : canvas, w : int) : real * real =
    #cursor (lookupWin ("PariPlot.plotcursor", cv, w))

  fun plotlines (cv : canvas, w : int, xs : real vector, ys : real vector, closeFlag : bool) : canvas =
    let
      val oper = "PariPlot.plotlines"
      val win = lookupWin (oper, cv, w)
      val nx = Vector.length xs
      val ny = Vector.length ys
      val _ =
        if nx <> ny then
          MathError.raiseError (MathError.Domain, oper, "mismatched xs and ys vector lengths")
        else ()
    in
      if nx = 0 then cv
      else
        let
          val worldPts = List.tabulate (nx, fn i =>
            (checkFinite (oper, Vector.sub (xs, i)),
             checkFinite (oper, Vector.sub (ys, i))))
          val localPts = List.map (fn (x, y) => worldToLocal (win, x, y)) worldPts
          val (lastX, lastY) = List.last worldPts
          val lastLP = List.last localPts
          val col = paletteColor (oper, #colorIdx win)
          val opNode =
            if nx = 1 then
              PPoints {pts = localPts, color = col, ptType = #pointType win, ptSize = #pointSize win}
            else
              PPolyline {pts = localPts, closed = closeFlag, color = col, lineType = #lineType win}
          val win1 = appendPrim (win, opNode)
          val win2 : rectwin = {
            width = #width win1,
            height = #height win1,
            scale = #scale win1,
            cursor = (lastX, lastY),
            cursorLocal = lastLP,
            colorIdx = #colorIdx win1,
            lineType = #lineType win1,
            pointSize = #pointSize win1,
            pointType = #pointType win1,
            opsRev = #opsRev win1
          }
        in
          withWin (cv, w, win2)
        end
    end

  fun plotrline (cv : canvas, w : int, dx : real, dy : real) : canvas =
    let
      val oper = "PariPlot.plotrline"
      val win = lookupWin (oper, cv, w)
      val _ = checkFinite (oper, dx)
      val _ = checkFinite (oper, dy)
      val (cx, cy) = #cursor win
      val nx = cx + dx
      val ny = cy + dy
      val p0 = #cursorLocal win
      val p1 = worldToLocal (win, nx, ny)
      val col = paletteColor (oper, #colorIdx win)
      val win1 = appendPrim (win, PPolyline {
        pts = [p0, p1],
        closed = false,
        color = col,
        lineType = #lineType win
      })
      val win2 : rectwin = {
        width = #width win1,
        height = #height win1,
        scale = #scale win1,
        cursor = (nx, ny),
        cursorLocal = p1,
        colorIdx = #colorIdx win1,
        lineType = #lineType win1,
        pointSize = #pointSize win1,
        pointType = #pointType win1,
        opsRev = #opsRev win1
      }
    in
      withWin (cv, w, win2)
    end

  fun plotpoints (cv : canvas, w : int, xs : real vector, ys : real vector) : canvas =
    let
      val oper = "PariPlot.plotpoints"
      val win = lookupWin (oper, cv, w)
      val nx = Vector.length xs
      val ny = Vector.length ys
      val _ =
        if nx <> ny then
          MathError.raiseError (MathError.Domain, oper, "mismatched xs and ys vector lengths")
        else ()
    in
      if nx = 0 then cv
      else
        let
          val worldPts = List.tabulate (nx, fn i =>
            (checkFinite (oper, Vector.sub (xs, i)),
             checkFinite (oper, Vector.sub (ys, i))))
          val localPts = List.map (fn (x, y) => worldToLocal (win, x, y)) worldPts
          val (lastX, lastY) = List.last worldPts
          val lastLP = List.last localPts
          val col = paletteColor (oper, #colorIdx win)
          val win1 = appendPrim (win, PPoints {
            pts = localPts,
            color = col,
            ptType = #pointType win,
            ptSize = #pointSize win
          })
          val win2 : rectwin = {
            width = #width win1,
            height = #height win1,
            scale = #scale win1,
            cursor = (lastX, lastY),
            cursorLocal = lastLP,
            colorIdx = #colorIdx win1,
            lineType = #lineType win1,
            pointSize = #pointSize win1,
            pointType = #pointType win1,
            opsRev = #opsRev win1
          }
        in
          withWin (cv, w, win2)
        end
    end

  fun plotrpoint (cv : canvas, w : int, dx : real, dy : real) : canvas =
    let
      val oper = "PariPlot.plotrpoint"
      val win = lookupWin (oper, cv, w)
      val _ = checkFinite (oper, dx)
      val _ = checkFinite (oper, dy)
      val (cx, cy) = #cursor win
      val nx = cx + dx
      val ny = cy + dy
      val lp = worldToLocal (win, nx, ny)
      val col = paletteColor (oper, #colorIdx win)
      val win1 = appendPrim (win, PPoints {
        pts = [lp],
        color = col,
        ptType = #pointType win,
        ptSize = #pointSize win
      })
      val win2 : rectwin = {
        width = #width win1,
        height = #height win1,
        scale = #scale win1,
        cursor = (nx, ny),
        cursorLocal = lp,
        colorIdx = #colorIdx win1,
        lineType = #lineType win1,
        pointSize = #pointSize win1,
        pointType = #pointType win1,
        opsRev = #opsRev win1
      }
    in
      withWin (cv, w, win2)
    end

  fun plotbox (cv : canvas, w : int, x2 : real, y2 : real, fillFlag : bool) : canvas =
    let
      val oper = "PariPlot.plotbox"
      val win = lookupWin (oper, cv, w)
      val _ = checkFinite (oper, x2)
      val _ = checkFinite (oper, y2)
      val p0 = #cursorLocal win
      val p1 = worldToLocal (win, x2, y2)
      val bx : Geom2d.box = {
        minX = Real.min (#x p0, #x p1),
        minY = Real.min (#y p0, #y p1),
        maxX = Real.max (#x p0, #x p1),
        maxY = Real.max (#y p0, #y p1)
      }
      val col = paletteColor (oper, #colorIdx win)
      val win1 = appendPrim (win, PRect {
        box = bx,
        filled = fillFlag,
        color = col,
        lineType = #lineType win
      })
    in
      withWin (cv, w, win1)
    end

  fun plotrbox (cv : canvas, w : int, dx : real, dy : real, fillFlag : bool) : canvas =
    let
      val oper = "PariPlot.plotrbox"
      val win = lookupWin (oper, cv, w)
      val _ = checkFinite (oper, dx)
      val _ = checkFinite (oper, dy)
      val (cx, cy) = #cursor win
    in
      plotbox (cv, w, cx + dx, cy + dy, fillFlag)
    end

  fun plotarc (cv : canvas, w : int, rx : real, ry : real,
               startAngle : real, endAngle : real, fillFlag : bool) : canvas =
    let
      val oper = "PariPlot.plotarc"
      val win = lookupWin (oper, cv, w)
      val _ = checkFinite (oper, rx)
      val _ = checkFinite (oper, ry)
      val _ = checkFinite (oper, startAngle)
      val _ = checkFinite (oper, endAngle)
      val _ =
        if rx < 0.0 orelse ry < 0.0 then
          MathError.raiseError (MathError.Domain, oper, "negative arc radius")
        else ()
      val (lrx, lry) = worldRadiiToLocal (win, rx, ry)
      val col = paletteColor (oper, #colorIdx win)
      val win1 = appendPrim (win, PArc {
        center = #cursorLocal win,
        rx = lrx,
        ry = lry,
        startAngle = startAngle,
        endAngle = endAngle,
        filled = fillFlag,
        color = col,
        lineType = #lineType win
      })
    in
      withWin (cv, w, win1)
    end

  fun plotstring (cv : canvas, w : int, text : string, flags : int) : canvas =
    let
      val oper = "PariPlot.plotstring"
      val win = lookupWin (oper, cv, w)
      val col = paletteColor (oper, #colorIdx win)
      val hAlign = flags mod 4
      val vAlign = (flags div 4) mod 4
      val win1 = appendPrim (win, PString {
        origin = #cursorLocal win,
        text = text,
        hAlign = hAlign,
        vAlign = vAlign,
        color = col
      })
    in
      withWin (cv, w, win1)
    end

  fun plotcolor (cv : canvas, w : int, colorIdx : int) : canvas =
    let
      val oper = "PariPlot.plotcolor"
      val win = lookupWin (oper, cv, w)
      val _ = paletteColor (oper, colorIdx)
      val newWin : rectwin = {
        width = #width win,
        height = #height win,
        scale = #scale win,
        cursor = #cursor win,
        cursorLocal = #cursorLocal win,
        colorIdx = colorIdx,
        lineType = #lineType win,
        pointSize = #pointSize win,
        pointType = #pointType win,
        opsRev = #opsRev win
      }
    in
      withWin (cv, w, newWin)
    end

  fun plotlinetype (cv : canvas, w : int, lineType : int) : canvas =
    let
      val win = lookupWin ("PariPlot.plotlinetype", cv, w)
      val newWin : rectwin = {
        width = #width win,
        height = #height win,
        scale = #scale win,
        cursor = #cursor win,
        cursorLocal = #cursorLocal win,
        colorIdx = #colorIdx win,
        lineType = lineType,
        pointSize = #pointSize win,
        pointType = #pointType win,
        opsRev = #opsRev win
      }
    in
      withWin (cv, w, newWin)
    end

  fun plotpointsize (cv : canvas, w : int, size : real) : canvas =
    let
      val oper = "PariPlot.plotpointsize"
      val win = lookupWin (oper, cv, w)
      val _ = checkFinite (oper, size)
      val _ =
        if size < 0.0 then
          MathError.raiseError (MathError.Domain, oper, "negative point size")
        else ()
      val newWin : rectwin = {
        width = #width win,
        height = #height win,
        scale = #scale win,
        cursor = #cursor win,
        cursorLocal = #cursorLocal win,
        colorIdx = #colorIdx win,
        lineType = #lineType win,
        pointSize = size,
        pointType = #pointType win,
        opsRev = #opsRev win
      }
    in
      withWin (cv, w, newWin)
    end

  fun plotpointtype (cv : canvas, w : int, ptType : int) : canvas =
    let
      val win = lookupWin ("PariPlot.plotpointtype", cv, w)
      val newWin : rectwin = {
        width = #width win,
        height = #height win,
        scale = #scale win,
        cursor = #cursor win,
        cursorLocal = #cursorLocal win,
        colorIdx = #colorIdx win,
        lineType = #lineType win,
        pointSize = #pointSize win,
        pointType = ptType,
        opsRev = #opsRev win
      }
    in
      withWin (cv, w, newWin)
    end

  fun plotclip (cv : canvas, w : int) : canvas =
    let
      val win = lookupWin ("PariPlot.plotclip", cv, w)
      val clipBox : Geom2d.box = {
        minX = 0.0,
        minY = 0.0,
        maxX = #width win,
        maxY = #height win
      }
      val newOps =
        if List.null (#opsRev win) then []
        else [PClip {box = clipBox, ops = List.rev (#opsRev win)}]
      val newWin : rectwin = {
        width = #width win,
        height = #height win,
        scale = #scale win,
        cursor = #cursor win,
        cursorLocal = #cursorLocal win,
        colorIdx = #colorIdx win,
        lineType = #lineType win,
        pointSize = #pointSize win,
        pointType = #pointType win,
        opsRev = newOps
      }
    in
      withWin (cv, w, newWin)
    end

  fun plotcopy (cv : canvas, srcW : int, dstW : int, dx : real, dy : real, flags : int) : canvas =
    let
      val oper = "PariPlot.plotcopy"
      val src = lookupWin (oper, cv, srcW)
      val dst = lookupWin (oper, cv, dstW)
      val _ = checkFinite (oper, dx)
      val _ = checkFinite (oper, dy)
      val rel = hasFlag (flags, flagParametric)
      val ox = if rel then dx * #width dst else dx
      val oy = if rel then dy * #height dst else dy
      val copied = PGroup {offset = (ox, oy), ops = List.rev (#opsRev src)}
      val newDst = appendPrim (dst, copied)
    in
      withWin (cv, dstW, newDst)
    end

  (* ---- Draw.scene rendering from rectwindows ---- *)

  fun markerToDraw (pt : Geom2d.point, ptType : int, ptSize : real, col : Color.t) : Draw.node =
    let
      val r = Real.max (0.6, 2.5 * ptSize)
      val cx = #x pt
      val cy = #y pt
      val kind = if ptType < 0 then 0 else ptType mod 6
      val strokeStyle : DrawPath.stroke_style = {
        widthPt = Real.max (0.8, 0.45 * r),
        cap = DrawPath.CapRound,
        join = DrawPath.JoinRound,
        dash = [],
        dashOffset = 0.0
      }
    in
      if not (Real.isFinite cx) orelse not (Real.isFinite cy) then Draw.Empty
      else
        case kind of
          0 => Draw.Fill {contours = DrawPath.circle (pt, r), rule = Draw.NonZero, paint = Draw.Solid col}
        | 1 =>
            Draw.Stroke {
              contours = [
                [Geom2d.SegLine (Geom2d.pt (cx - r, cy), Geom2d.pt (cx + r, cy))],
                [Geom2d.SegLine (Geom2d.pt (cx, cy - r), Geom2d.pt (cx, cy + r))]
              ],
              style = strokeStyle,
              paint = Draw.Solid col
            }
        | 2 =>
            Draw.Stroke {
              contours = [
                [Geom2d.SegLine (Geom2d.pt (cx - r, cy - r), Geom2d.pt (cx + r, cy + r))],
                [Geom2d.SegLine (Geom2d.pt (cx - r, cy + r), Geom2d.pt (cx + r, cy - r))]
              ],
              style = strokeStyle,
              paint = Draw.Solid col
            }
        | 3 =>
            Draw.Fill {
              contours = DrawPath.rect {minX = cx - r, minY = cy - r, maxX = cx + r, maxY = cy + r},
              rule = Draw.NonZero,
              paint = Draw.Solid col
            }
        | 4 =>
            Draw.Fill {
              contours = DrawPath.polygon (Vector.fromList [
                Geom2d.pt (cx, cy - r),
                Geom2d.pt (cx + r, cy + 0.8 * r),
                Geom2d.pt (cx - r, cy + 0.8 * r)
              ]),
              rule = Draw.NonZero,
              paint = Draw.Solid col
            }
        | _ =>
            Draw.Fill {
              contours = DrawPath.polygon (Vector.fromList [
                Geom2d.pt (cx, cy - r),
                Geom2d.pt (cx + r, cy),
                Geom2d.pt (cx, cy + r),
                Geom2d.pt (cx - r, cy)
              ]),
              rule = Draw.NonZero,
              paint = Draw.Solid col
            }
    end

  fun primToDraw (book : FontBook.t) (opNode : prim) : Draw.node =
    case opNode of
      PPolyline {pts, closed, color, lineType} =>
        let
          val pv = Vector.fromList pts
          val cs = if closed then DrawPath.polygon pv else DrawPath.polyline pv
        in
          if List.null cs then Draw.Empty
          else Draw.Stroke {
            contours = cs,
            style = strokeStyleOf lineType,
            paint = Draw.Solid color
          }
        end
    | PRect {box, filled, color, lineType} =>
        let
          val cs = DrawPath.rect box
        in
          if List.null cs then Draw.Empty
          else if filled then
            Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid color}
          else
            Draw.Stroke {contours = cs, style = strokeStyleOf lineType, paint = Draw.Solid color}
        end
    | PArc {center, rx, ry, startAngle, endAngle, filled, color, lineType} =>
        let
          val cs = arcToContours (center, rx, ry, startAngle, endAngle, filled)
        in
          if List.null cs then Draw.Empty
          else if filled then
            Draw.Fill {contours = cs, rule = Draw.NonZero, paint = Draw.Solid color}
          else
            Draw.Stroke {contours = cs, style = strokeStyleOf lineType, paint = Draw.Solid color}
        end
    | PPoints {pts, color, ptType, ptSize} =>
        Draw.Group (List.map (fn p => markerToDraw (p, ptType, ptSize, color)) pts)
    | PString {origin, text, hAlign, vAlign, color} =>
        if String.size text = 0 then Draw.Empty
        else
          let
            val opts : FontLayout.paragraph_options = {
              book = book,
              typeface = FontBook.latinModernPair,
              sizePt = 10.5,
              maxWidthPt = NONE,
              lineHeightFactor = 1.15,
              baseDir = FontBidi.DirLtr,
              wrap = FontLayout.NoWrap,
              align = FontLayout.AlignLeft,
              tabularNums = true
            }
            val para = FontLayout.layoutParagraph opts text
            val dx =
              case hAlign of
                1 => ~0.5 * #widthPt para
              | 2 => ~(#widthPt para)
              | _ => 0.0
            val dy =
              case vAlign of
                1 => ~0.5 * #heightPt para
              | 2 => 0.0
              | _ => ~(#firstBaselineYPt para)
          in
            Draw.Paragraph {
              origin = Geom2d.pt (#x origin + dx, #y origin + dy),
              paragraph = para,
              paint = Draw.Solid color
            }
          end
    | PClip {box, ops} =>
        Draw.Clip {
          contours = DrawPath.rect box,
          rule = Draw.NonZero,
          child = Draw.Group (List.map (primToDraw book) ops)
        }
    | PGroup {offset = (ox, oy), ops} =>
        Draw.translate (ox, oy) (Draw.Group (List.map (primToDraw book) ops))

  fun resolvePlacements (oper : string, cv : canvas,
                         placements : (int * real * real) list, flags : int)
                        : (rectwin * real * real) list * real * real =
    let
      val sz = plothsizes ()
      val refW = Real.fromInt (#width sz)
      val refH = Real.fromInt (#height sz)
      val rel = hasFlag (flags, flagParametric)
      val items = List.map (fn (w, xOff, yOff) =>
        let
          val win = lookupWin (oper, cv, w)
          val _ = checkFinite (oper, xOff)
          val _ = checkFinite (oper, yOff)
          val ox = if rel then xOff * refW else xOff
          val oy = if rel then yOff * refH else yOff
        in
          (win, ox, oy)
        end) placements
      val (totW, totH) =
        case items of
          [] => (refW, refH)
        | _ =>
            List.foldl (fn ((win, ox, oy), (mw, mh)) =>
              (Real.max (mw, ox + #width win), Real.max (mh, oy + #height win)))
              (1.0, 1.0) items
    in
      (items, Real.max (1.0, totW), Real.max (1.0, totH))
    end

  fun plotdraw (cv : canvas, placements : (int * real * real) list, flags : int) : Draw.scene =
    let
      val (items, totW, totH) = resolvePlacements ("PariPlot.plotdraw", cv, placements, flags)
      val book = FontBook.default ()
      val nodes = List.map (fn (win, ox, oy) =>
        Draw.translate (ox, oy) (Draw.Group (List.map (primToDraw book) (List.rev (#opsRev win)))))
        items
    in
      {
        widthPt = totW,
        heightPt = totH,
        background = SOME Color.white,
        root = Draw.Group nodes
      }
    end

  (* ---- PostScript / EPS generation ---- *)

  fun psReal (x : real) : string =
    if not (Real.isFinite x) then "0"
    else if Real.abs x < 1.0e~12 then "0"
    else
      let
        val raw =
          if Real.abs x < 1.0e7 andalso Real.abs x >= 1.0e~4 then
            Real.fmt (StringCvt.FIX (SOME 4)) x
          else
            Real.toString x
        val ascii = String.map (fn c =>
          if c = #"~" then #"-"
          else if c = #"E" then #"e"
          else c) raw
        fun hasDot s = CharVector.exists (fn c => c = #".") s
        fun hasExp s = CharVector.exists (fn c => c = #"e") s
        fun trimFrac s =
          if not (hasDot s) orelse hasExp s then s
          else
            let
              fun drop0 idx =
                if idx <= 0 then "0"
                else
                  let val ch = String.sub (s, idx - 1)
                  in
                    if ch = #"0" then drop0 (idx - 1)
                    else if ch = #"." then String.substring (s, 0, idx - 1)
                    else String.substring (s, 0, idx)
                  end
              val trimmed = drop0 (String.size s)
            in
              if trimmed = "-0" then "0" else trimmed
            end
      in
        trimFrac ascii
      end

  fun psColor (col : Color.t) : string =
    let
      val {r, g, b, ...} = Color.toSrgb col
      fun c01 v = if not (Real.isFinite v) then 0.0 else Real.max (0.0, Real.min (1.0, v))
    in
      psReal (c01 r) ^ " " ^ psReal (c01 g) ^ " " ^ psReal (c01 b) ^ " setrgbcolor\n"
    end

  fun psEscapeStr (s : string) : string =
    let
      val buf = CharBuf.new (String.size s + 8)
      val () = CharBuf.pushChar (buf, #"(")
      fun one c =
        if c = #"(" orelse c = #")" orelse c = #"\\" then
          (CharBuf.pushChar (buf, #"\\"); CharBuf.pushChar (buf, c))
        else if Char.ord c < 32 orelse Char.ord c > 126 then
          CharBuf.pushChar (buf, #" ")
        else
          CharBuf.pushChar (buf, c)
      val () = CharVector.app one s
      val () = CharBuf.pushChar (buf, #")")
    in
      CharBuf.toString buf
    end

  fun emitContoursPs (buf : CharBuf.t, closed : bool, contours : Geom2d.segment list list) : unit =
    let
      fun ptCmd (p : Geom2d.point, cmd : string) = (
        CharBuf.pushString (buf, psReal (#x p));
        CharBuf.pushChar (buf, #" ");
        CharBuf.pushString (buf, psReal (#y p));
        CharBuf.pushChar (buf, #" ");
        CharBuf.pushString (buf, cmd);
        CharBuf.pushChar (buf, #"\n")
      )
      fun emitSeg (seg : Geom2d.segment) =
        case seg of
          Geom2d.SegLine (_, p1) => ptCmd (p1, "lineto")
        | Geom2d.SegQuad (p0, p1, p2) =>
            let val (_, c1, c2, p3) = Geom2d.quadToCubic (p0, p1, p2)
            in
              CharBuf.pushString (buf,
                psReal (#x c1) ^ " " ^ psReal (#y c1) ^ " "
                ^ psReal (#x c2) ^ " " ^ psReal (#y c2) ^ " "
                ^ psReal (#x p3) ^ " " ^ psReal (#y p3) ^ " curveto\n")
            end
        | Geom2d.SegCubic (_, c1, c2, p3) =>
            CharBuf.pushString (buf,
              psReal (#x c1) ^ " " ^ psReal (#y c1) ^ " "
              ^ psReal (#x c2) ^ " " ^ psReal (#y c2) ^ " "
              ^ psReal (#x p3) ^ " " ^ psReal (#y p3) ^ " curveto\n")
        | Geom2d.SegArc arc =>
            List.app (fn (_, c1, c2, p3) =>
              CharBuf.pushString (buf,
                psReal (#x c1) ^ " " ^ psReal (#y c1) ^ " "
                ^ psReal (#x c2) ^ " " ^ psReal (#y c2) ^ " "
                ^ psReal (#x p3) ^ " " ^ psReal (#y p3) ^ " curveto\n"))
              (Geom2d.arcToCubics arc)
      fun emitOne [] = ()
        | emitOne (seg0 :: rest) =
            if List.all Geom2d.isFiniteSegment (seg0 :: rest) then (
              ptCmd (Geom2d.segmentStart seg0, "moveto");
              List.app emitSeg (seg0 :: rest);
              if closed then CharBuf.pushString (buf, "closepath\n") else ()
            ) else ()
    in
      CharBuf.pushString (buf, "newpath\n");
      List.app emitOne contours
    end

  fun emitStrokeStylePs (buf : CharBuf.t, st : DrawPath.stroke_style) : unit =
    let
      val w = if Real.isFinite (#widthPt st) then Real.max (0.1, #widthPt st) else 1.0
      val capCode =
        case #cap st of
          DrawPath.CapButt => "0"
        | DrawPath.CapRound => "1"
        | DrawPath.CapSquare => "2"
      val (joinCode, miterLim) =
        case #join st of
          DrawPath.JoinMiter lim => ("0", Real.max (1.0, lim))
        | DrawPath.JoinRound => ("1", 4.0)
        | DrawPath.JoinBevel => ("2", 4.0)
      val dashStr =
        if List.null (#dash st) then "[] 0 setdash\n"
        else
          "[" ^ String.concatWith " " (List.map psReal (#dash st)) ^ "] "
          ^ psReal (#dashOffset st) ^ " setdash\n"
    in
      CharBuf.pushString (buf, psReal w ^ " setlinewidth\n");
      CharBuf.pushString (buf, capCode ^ " setlinecap\n");
      CharBuf.pushString (buf, joinCode ^ " setlinejoin\n");
      CharBuf.pushString (buf, psReal miterLim ^ " setmiterlimit\n");
      CharBuf.pushString (buf, dashStr)
    end

  fun paintColorOf (p : Draw.paint) : Color.t =
    case p of
      Draw.Solid c => c
    | Draw.LinearGradient {stops = s :: _, ...} => #color s
    | Draw.LinearGradient {stops = [], ...} => Color.black
    | Draw.RadialGradient {stops = s :: _, ...} => #color s
    | Draw.RadialGradient {stops = [], ...} => Color.black
    | Draw.ImagePattern _ => Color.fromRgb8 (128, 128, 128)

  fun glyphContoursAt (font : OpenType.font, gid : int, sizePt : real,
                       gx : real, gy : real) : Geom2d.segment list list =
    let
      val fm = OpenType.metrics font
      val upm = Real.fromInt (Int.max (1, #unitsPerEm fm))
      val s = sizePt / upm
      val out = OpenTypeOutline.glyphOutline (font, gid)
      val m = Geom2d.mul (Geom2d.translate (gx, gy), Geom2d.scale (s, ~s))
    in
      Geom2d.transformContours (m, #contours out)
    end
    handle _ => []

  fun sceneToPs (sc : Draw.scene) : string =
    let
      val w = if Real.isFinite (#widthPt sc) andalso #widthPt sc > 0.0 then #widthPt sc else 1.0
      val h = if Real.isFinite (#heightPt sc) andalso #heightPt sc > 0.0 then #heightPt sc else 1.0
      val bbW = Int.max (1, Real.ceil w)
      val bbH = Int.max (1, Real.ceil h)
      val buf = CharBuf.new 4096
      val () = CharBuf.pushString (buf,
        "%!PS-Adobe-3.0 EPSF-3.0\n"
        ^ "%%BoundingBox: 0 0 " ^ Int.toString bbW ^ " " ^ Int.toString bbH ^ "\n"
        ^ "%%Creator: Rune PariPlot\n"
        ^ "%%EndComments\n"
        ^ "gsave\n"
        ^ "0 " ^ psReal h ^ " translate\n"
        ^ "1 -1 scale\n")
      val () =
        case #background sc of
          NONE => ()
        | SOME bg => (
            CharBuf.pushString (buf, psColor bg);
            CharBuf.pushString (buf,
              "newpath 0 0 moveto " ^ psReal w ^ " 0 lineto "
              ^ psReal w ^ " " ^ psReal h ^ " lineto 0 " ^ psReal h
              ^ " lineto closepath fill\n")
          )
      fun emitFill (contours, rule, paint) =
        if List.null contours then ()
        else (
          CharBuf.pushString (buf, psColor (paintColorOf paint));
          emitContoursPs (buf, true, contours);
          CharBuf.pushString (buf,
            case rule of
              Geom2dRaster.EvenOdd => "eofill\n"
            | Geom2dRaster.NonZero => "fill\n")
        )
      fun emitStroke (contours, style, paint) =
        if List.null contours then ()
        else (
          CharBuf.pushString (buf, psColor (paintColorOf paint));
          emitStrokeStylePs (buf, style);
          emitContoursPs (buf, false, contours);
          CharBuf.pushString (buf, "stroke\n")
        )
      fun emitNode (depth : int, node : Draw.node) : unit =
        if depth > 256 then ()
        else
          case node of
            Draw.Empty => ()
          | Draw.Fill {contours, rule, paint} =>
              emitFill (contours, rule, paint)
          | Draw.Stroke {contours, style, paint} =>
              emitStroke (contours, style, paint)
          | Draw.FillAndStroke {contours, rule, fill, style, stroke} => (
              emitFill (contours, rule, fill);
              emitStroke (contours, style, stroke)
            )
          | Draw.GlyphRun {origin, glyphs, paint} =>
              if not (Geom2d.isFinitePoint origin) then ()
              else
                let
                  fun step (g : FontShape.shaped_glyph, (cx, cy, acc)) =
                    let
                      val gx = cx + #xOffsetPt g
                      val gy = cy - #yOffsetPt g
                      val cs = glyphContoursAt (#font g, #glyphId g, #sizePt g, gx, gy)
                    in
                      (cx + #xAdvancePt g, cy + #yAdvancePt g, cs @ acc)
                    end
                  val (_, _, allCs) = List.foldl step (#x origin, #y origin, []) glyphs
                in
                  emitFill (allCs, Geom2dRaster.NonZero, paint)
                end
          | Draw.Paragraph {origin, paragraph, paint} =>
              if not (Geom2d.isFinitePoint origin) then ()
              else
                let
                  val ox = #x origin
                  val oy = #y origin
                  fun lineCs (ln : FontLayout.line) =
                    let
                      val baseY = oy + #baselineYPt ln
                      val gCs = List.concat (List.map (fn (g : FontLayout.positioned_glyph) =>
                        glyphContoursAt (#font g, #glyphId g, #sizePt g, ox + #xPt g, baseY - #yPt g))
                        (#glyphs ln))
                      val rCs = List.concat (List.map (fn (r : FontLayout.rule_box) =>
                        if #widthPt r <= 0.0 orelse #heightPt r <= 0.0 then []
                        else
                          let
                            val x0 = ox + #xPt r
                            val y1 = baseY - #yPt r
                          in
                            DrawPath.rect {minX = x0, minY = y1 - #heightPt r, maxX = x0 + #widthPt r, maxY = y1}
                          end) (#rules ln))
                    in
                      gCs @ rCs
                    end
                  val allCs = List.concat (List.map lineCs (#lines paragraph))
                in
                  emitFill (allCs, Geom2dRaster.NonZero, paint)
                end
          | Draw.Math {origin, mathBox, paint} =>
              if not (Geom2d.isFinitePoint origin) then ()
              else
                let
                  val outlines = FontMath.toOutlinesPt mathBox
                  val m = Geom2d.mul (Geom2d.translate (#x origin, #y origin), Geom2d.scale (1.0, ~1.0))
                  val cs = Geom2d.transformContours (m, outlines)
                in
                  emitFill (cs, Geom2dRaster.NonZero, paint)
                end
          | Draw.Raster {dest, ...} =>
              emitStroke (DrawPath.rect dest, DrawPath.defaultStroke, Draw.Solid (Color.fromRgb8 (180, 180, 180)))
          | Draw.Tagged {child, ...} => emitNode (depth + 1, child)
          | Draw.Group ns => List.app (fn c => emitNode (depth + 1, c)) ns
          | Draw.Transform (m, child) =>
              if not (Geom2d.isFiniteMatrix m) then ()
              else (
                CharBuf.pushString (buf,
                  "gsave [" ^ psReal (#a m) ^ " " ^ psReal (#b m) ^ " "
                  ^ psReal (#c m) ^ " " ^ psReal (#d m) ^ " "
                  ^ psReal (#e m) ^ " " ^ psReal (#f m) ^ "] concat\n");
                emitNode (depth + 1, child);
                CharBuf.pushString (buf, "grestore\n")
              )
          | Draw.Clip {contours, rule, child} =>
              if List.null contours then ()
              else (
                CharBuf.pushString (buf, "gsave\n");
                emitContoursPs (buf, true, contours);
                CharBuf.pushString (buf,
                  case rule of
                    Geom2dRaster.EvenOdd => "eoclip\n"
                  | Geom2dRaster.NonZero => "clip\n");
                emitNode (depth + 1, child);
                CharBuf.pushString (buf, "grestore\n")
              )
          | Draw.Mask {child, ...} => emitNode (depth + 1, child)
          | Draw.Opacity (alpha, child) =>
              if Real.isFinite alpha andalso alpha > 1.0e~9 then
                emitNode (depth + 1, child)
              else ()
          | Draw.Blend (_, child) => emitNode (depth + 1, child)
      val () = emitNode (0, #root sc)
      val () = CharBuf.pushString (buf, "grestore\nshowpage\n%%EOF\n")
    in
      CharBuf.toString buf
    end

  fun primToPs (buf : CharBuf.t, opNode : prim) : unit =
    case opNode of
      PString {origin, text, hAlign, vAlign, color} =>
        if String.size text = 0 then ()
        else
          let
            val hShift =
              case hAlign of
                1 => "dup stringwidth pop -0.5 mul 0 rmoveto "
              | 2 => "dup stringwidth pop neg 0 rmoveto "
              | _ => ""
            val vShift =
              case vAlign of
                1 => "0 -3.5 rmoveto "
              | 2 => "0 -8.5 rmoveto "
              | _ => ""
          in
            CharBuf.pushString (buf, "gsave\n");
            CharBuf.pushString (buf, psColor color);
            CharBuf.pushString (buf, "/Helvetica findfont 10.5 scalefont setfont\n");
            CharBuf.pushString (buf, psReal (#x origin) ^ " " ^ psReal (#y origin) ^ " translate 1 -1 scale\n");
            CharBuf.pushString (buf, "0 0 moveto " ^ vShift ^ psEscapeStr text ^ " " ^ hShift ^ "show\n");
            CharBuf.pushString (buf, "grestore\n")
          end
    | PClip {box, ops} => (
        CharBuf.pushString (buf, "gsave\n");
        emitContoursPs (buf, true, DrawPath.rect box);
        CharBuf.pushString (buf, "clip\n");
        List.app (fn p => primToPs (buf, p)) ops;
        CharBuf.pushString (buf, "grestore\n")
      )
    | PGroup {offset = (ox, oy), ops} => (
        CharBuf.pushString (buf, "gsave " ^ psReal ox ^ " " ^ psReal oy ^ " translate\n");
        List.app (fn p => primToPs (buf, p)) ops;
        CharBuf.pushString (buf, "grestore\n")
      )
    | _ =>
        let
          val node = primToDraw (FontBook.default ()) opNode
          fun emitSimple n =
            case n of
              Draw.Empty => ()
            | Draw.Fill {contours, rule, paint} => (
                CharBuf.pushString (buf, psColor (paintColorOf paint));
                emitContoursPs (buf, true, contours);
                CharBuf.pushString (buf,
                  case rule of
                    Geom2dRaster.EvenOdd => "eofill\n"
                  | Geom2dRaster.NonZero => "fill\n")
              )
            | Draw.Stroke {contours, style, paint} => (
                CharBuf.pushString (buf, psColor (paintColorOf paint));
                emitStrokeStylePs (buf, style);
                emitContoursPs (buf, false, contours);
                CharBuf.pushString (buf, "stroke\n")
              )
            | Draw.Group ns => List.app emitSimple ns
            | _ => ()
        in
          emitSimple node
        end

  fun psdraw (cv : canvas, placements : (int * real * real) list, flags : int) : string =
    let
      val (items, totW, totH) = resolvePlacements ("PariPlot.psdraw", cv, placements, flags)
      val bbW = Int.max (1, Real.ceil totW)
      val bbH = Int.max (1, Real.ceil totH)
      val buf = CharBuf.new 4096
      val () = CharBuf.pushString (buf,
        "%!PS-Adobe-3.0 EPSF-3.0\n"
        ^ "%%BoundingBox: 0 0 " ^ Int.toString bbW ^ " " ^ Int.toString bbH ^ "\n"
        ^ "%%Creator: Rune PariPlot\n"
        ^ "%%EndComments\n"
        ^ "gsave\n"
        ^ "0 " ^ psReal totH ^ " translate\n"
        ^ "1 -1 scale\n"
        ^ "1 1 1 setrgbcolor\n"
        ^ "newpath 0 0 moveto " ^ psReal totW ^ " 0 lineto "
        ^ psReal totW ^ " " ^ psReal totH ^ " lineto 0 " ^ psReal totH
        ^ " lineto closepath fill\n")
      val () = List.app (fn (win, ox, oy) => (
        CharBuf.pushString (buf, "gsave " ^ psReal ox ^ " " ^ psReal oy ^ " translate\n");
        List.app (fn p => primToPs (buf, p)) (List.rev (#opsRev win));
        CharBuf.pushString (buf, "grestore\n")
      )) items
      val () = CharBuf.pushString (buf, "grestore\nshowpage\n%%EOF\n")
    in
      CharBuf.toString buf
    end

  (* ---- Format byte exporters ---- *)

  fun exportScene (fmt : format, sc : Draw.scene) : Word8Vector.vector =
    case fmt of
      FmtSvg => Byte.stringToBytes (Svg.toString (SvgDraw.fromDraw sc))
    | FmtPs => Byte.stringToBytes (sceneToPs sc)
    | FmtPng => Png.encode (DrawRaster.rasterize DrawRaster.defaultOptions sc)
    | FmtPdf => PdfDraw.fromDrawBytes (FontBook.default (), PdfDraw.defaultOptions) sc

  fun plotexport (fmt : format, cv : canvas, placements : (int * real * real) list, flags : int) : Word8Vector.vector =
    case fmt of
      FmtPs => Byte.stringToBytes (psdraw (cv, placements, flags))
    | _ => exportScene (fmt, plotdraw (cv, placements, flags))

  (* ---- High-level function & data curve helpers ---- *)

  fun probeArity (oper : string, ctx : PariGen.ctx, f : PariGen.gen -> PariGen.gen,
                  a : real, b : real, isParametric : bool) : bool * int =
    let
      val fracs = [0.5, 0.37, 0.63, 0.21, 0.79, 0.11, 0.89, 0.05, 0.95]
      fun tryProbe [] =
            MathError.raiseError (MathError.Domain, oper, "function yielded no valid values on domain")
        | tryProbe (fr :: rest) =
            let
              val x = a + fr * (b - a)
              val resOpt = SOME (f (realToGen x)) handle _ => NONE
            in
              case resOpt of
                NONE => tryProbe rest
              | SOME res =>
                  (case extractVecElements res of
                     SOME vec =>
                       let val len = Vector.length vec
                       in
                         if isParametric then
                           if len >= 2 andalso len mod 2 = 0 then (true, len div 2)
                           else MathError.raiseError (MathError.Domain, oper,
                                  "parametric function must return [x, y] vector of even length")
                         else
                           if len >= 1 then (true, len)
                           else MathError.raiseError (MathError.Domain, oper,
                                  "function returned empty vector")
                       end
                   | NONE =>
                       if isParametric then
                         MathError.raiseError (MathError.Domain, oper,
                           "parametric function must return [x, y] vector")
                       else
                         case genToRealOpt (ctx, res) of
                           SOME _ => (false, 1)
                         | NONE => tryProbe rest)
            end
    in
      tryProbe fracs
    end

  fun evalScalarCurve (ctx : PariGen.ctx, f : PariGen.gen -> PariGen.gen,
                       isVec : bool, idx : int) (x : real) : real =
    let
      val res = f (realToGen x)
    in
      if not isVec then
        case genToRealOpt (ctx, res) of
          SOME y => y
        | NONE => nan
      else
        case extractVecElements res of
          SOME v =>
            if idx < Vector.length v then
              Option.getOpt (genToRealOpt (ctx, Vector.sub (v, idx)), nan)
            else nan
        | NONE => nan
    end
    handle _ => nan

  fun evalParametricCurve (ctx : PariGen.ctx, f : PariGen.gen -> PariGen.gen,
                           idx : int) (t : real) : real * real =
    let
      val res = f (realToGen t)
    in
      case extractVecElements res of
        SOME v =>
          if 2 * idx + 1 < Vector.length v then
            let
              val xo = genToRealOpt (ctx, Vector.sub (v, 2 * idx))
              val yo = genToRealOpt (ctx, Vector.sub (v, 2 * idx + 1))
            in
              case (xo, yo) of
                (SOME x, SOME y) => (x, y)
              | _ => (nan, nan)
            end
          else (nan, nan)
      | NONE => (nan, nan)
    end
    handle _ => (nan, nan)

  fun sampleUniform1d (a : real, b : real, n : int, fnY : real -> real) : (real * real) vector =
    let
      val count = Int.max (2, n)
      val span = b - a
    in
      Vector.tabulate (count, fn i =>
        let val x = a + (Real.fromInt i / Real.fromInt (count - 1)) * span
        in (x, fnY x) end)
    end

  fun sampleUniformParam (a : real, b : real, n : int, fnXY : real -> real * real) : (real * real) vector =
    let
      val count = Int.max (2, n)
      val span = b - a
    in
      Vector.tabulate (count, fn i =>
        let val t = a + (Real.fromInt i / Real.fromInt (count - 1)) * span
        in fnXY t end)
    end

  fun splitFiniteRuns (pts : (real * real) vector) : (real * real) list list =
    let
      val n = Vector.length pts
      fun step (i, cur, acc) =
        if i >= n then
          let val acc' = if List.null cur then acc else List.rev cur :: acc
          in List.rev acc' end
        else
          let val (x, y) = Vector.sub (pts, i)
          in
            if Real.isFinite x andalso Real.isFinite y then
              step (i + 1, (x, y) :: cur, acc)
            else
              let val acc' = if List.null cur then acc else List.rev cur :: acc
              in step (i + 1, [], acc') end
          end
    in
      step (0, [], [])
    end

  fun applyPlotFlags (basePlot : Plot.plot2d, flags : int) : Plot.plot2d =
    let
      val sz = plothsizes ()
      val noXAxis = hasFlag (flags, flagNoXAxis)
      val noYAxis = hasFlag (flags, flagNoYAxis)
      val noFrame = hasFlag (flags, flagNoFrame)
      val noXTicks = hasFlag (flags, flagNoXTicks)
      val noYTicks = hasFlag (flags, flagNoYTicks)
      val sameTicks = hasFlag (flags, flagSameTicks)
      val baseTheme = PlotTheme.classic
      val theme : PlotTheme.t = {
        name = #name baseTheme,
        widthPt = Real.fromInt (#width sz),
        heightPt = Real.fromInt (#height sz),
        background = #background baseTheme,
        panelBackground = #panelBackground baseTheme,
        foreground = #foreground baseTheme,
        gridColor = #gridColor baseTheme,
        minorGridColor = #minorGridColor baseTheme,
        showMajorGrid = if noFrame then false else #showMajorGrid baseTheme,
        showMinorGrid = if noFrame then false else #showMinorGrid baseTheme,
        showTopRightSpines = not noFrame,
        typeface = #typeface baseTheme,
        titleSizePt = #titleSizePt baseTheme,
        axisLabelSizePt = #axisLabelSizePt baseTheme,
        tickLabelSizePt = #tickLabelSizePt baseTheme,
        legendSizePt = #legendSizePt baseTheme,
        lineWidthPt = #lineWidthPt baseTheme,
        palette = #palette baseTheme,
        colormap = #colormap baseTheme
      }
      val p1 = Plot.withTheme theme basePlot
      val p2 = Plot.withSizePt (Real.fromInt (#width sz), Real.fromInt (#height sz)) p1
      val p3 = if noXAxis orelse noXTicks then Plot.withXTicks (SOME []) p2 else p2
      val p4 = if noYAxis orelse noYTicks then Plot.withYTicks (SOME []) p3 else p3
      val p5 = if sameTicks then Plot.withAspectEqual true p4 else p4
    in
      p5
    end

  (* ---- High-level plotting functions ---- *)

  fun plot (ctx : PariGen.ctx)
           (f : PariGen.gen -> PariGen.gen, a : PariGen.gen, b : PariGen.gen,
            opts : {ymin : RealBall.t option, ymax : RealBall.t option, width : int, height : int}) : string =
    let
      val oper = "PariPlot.plot"
      val aR = genToFiniteReal (oper, ctx, a)
      val bR = genToFiniteReal (oper, ctx, b)
      val _ =
        if aR >= bR then
          MathError.raiseError (MathError.Domain, oper, "empty or inverted plot domain [a, b]")
        else ()
      val w = #width opts
      val h = #height opts
      val _ =
        if w < 1 orelse h < 1 then
          MathError.raiseError (MathError.Domain, oper, "width and height must be positive")
        else ()
      fun parseBound (opt : RealBall.t option) : real option =
        case opt of
          NONE => NONE
        | SOME rb =>
            if not (RealBall.isFinite rb) then
              MathError.raiseError (MathError.Domain, oper, "non-finite y bound")
            else
              SOME (checkFinite (oper, RealBall.toReal rb))
      val yMinOpt = parseBound (#ymin opts)
      val yMaxOpt = parseBound (#ymax opts)
      val _ =
        case (yMinOpt, yMaxOpt) of
          (SOME lo, SOME hi) =>
            if lo >= hi then
              MathError.raiseError (MathError.Domain, oper, "ymin must be less than ymax")
            else ()
        | _ => ()
      fun evalCol i =
        let
          val x =
            if w = 1 then 0.5 * (aR + bR)
            else aR + (Real.fromInt i / Real.fromInt (w - 1)) * (bR - aR)
          val resOpt = SOME (f (realToGen x)) handle _ => NONE
        in
          case resOpt of
            NONE => []
          | SOME g =>
              (case extractVecElements g of
                 SOME v =>
                   List.tabulate (Vector.length v, fn k =>
                     genToRealOpt (ctx, Vector.sub (v, k)))
               | NONE => [genToRealOpt (ctx, g)])
        end
      val cols = Vector.tabulate (w, evalCol)
      val finiteYs =
        Vector.foldl (fn (ys, acc) =>
          List.foldl (fn (SOME y, a0) => y :: a0 | (NONE, a0) => a0) acc ys) [] cols
      val _ =
        if List.null finiteYs andalso not (Option.isSome yMinOpt andalso Option.isSome yMaxOpt) then
          MathError.raiseError (MathError.Domain, oper, "function yielded no finite values")
        else ()
      val (dMin, dMax) =
        case finiteYs of
          [] => (~1.0, 1.0)
        | y0 :: rest => List.foldl (fn (y, (lo, hi)) => (Real.min (lo, y), Real.max (hi, y))) (y0, y0) rest
      val yLo0 = Option.getOpt (yMinOpt, dMin)
      val yHi0 = Option.getOpt (yMaxOpt, dMax)
      val (yLo, yHi) =
        if yLo0 < yHi0 then (yLo0, yHi0)
        else if Option.isSome yMinOpt then (yLo0, yLo0 + 1.0)
        else if Option.isSome yMaxOpt then (yHi0 - 1.0, yHi0)
        else (yLo0 - 1.0, yLo0 + 1.0)
      val grid = Array.tabulate (h, fn _ => CharArray.array (w, #" "))
      fun setCell (r, c, ch) =
        if r >= 0 andalso r < h andalso c >= 0 andalso c < w then
          CharArray.update (Array.sub (grid, r), c, ch)
        else ()
      val yAxisRow =
        if yLo <= 0.0 andalso 0.0 <= yHi then
          SOME (Int.max (0, Int.min (h - 1, Real.round ((yHi / (yHi - yLo)) * Real.fromInt (h - 1)))))
        else NONE
      val xAxisCol =
        if aR <= 0.0 andalso 0.0 <= bR then
          SOME (Int.max (0, Int.min (w - 1, Real.round (((0.0 - aR) / (bR - aR)) * Real.fromInt (w - 1)))))
        else NONE
      val () =
        case yAxisRow of
          SOME r =>
            let fun loop c = if c >= w then () else (setCell (r, c, #"-"); loop (c + 1))
            in loop 0 end
        | NONE => ()
      val () =
        case xAxisCol of
          SOME c =>
            let fun loop r = if r >= h then () else (setCell (r, c, #"|"); loop (r + 1))
            in loop 0 end
        | NONE => ()
      val () =
        case (yAxisRow, xAxisCol) of
          (SOME r, SOME c) => setCell (r, c, #"+")
        | _ => ()
      val markers = Vector.fromList [#".", #"x", #"o", #"+"]
      val () = Vector.appi (fn (c, ys) =>
        let
          fun plotCurve (k, []) = ()
            | plotCurve (k, yOpt :: rest) = (
                case yOpt of
                  NONE => ()
                | SOME y =>
                    if y >= yLo andalso y <= yHi then
                      let
                        val r = Real.round (((yHi - y) / (yHi - yLo)) * Real.fromInt (h - 1))
                        val ch = if k = 0 then #"*" else Vector.sub (markers, k mod Vector.length markers)
                      in
                        setCell (r, c, ch)
                      end
                    else ();
                plotCurve (k + 1, rest)
              )
        in
          plotCurve (0, ys)
        end) cols
      val buf = CharBuf.new (h * (w + 1))
      fun emitRow r =
        if r >= h then ()
        else
          let
            val rowArr = Array.sub (grid, r)
            fun emitCol c =
              if c >= w then ()
              else (CharBuf.pushChar (buf, CharArray.sub (rowArr, c)); emitCol (c + 1))
          in
            emitCol 0;
            CharBuf.pushChar (buf, #"\n");
            emitRow (r + 1)
          end
      val () = emitRow 0
    in
      CharBuf.toString buf
    end

  fun ploth (ctx : PariGen.ctx)
            (f : PariGen.gen -> PariGen.gen, a : PariGen.gen, b : PariGen.gen,
             flags : int, nPts : int)
            : Draw.scene * {xmin : real, xmax : real, ymin : real, ymax : real} =
    let
      val oper = "PariPlot.ploth"
      val aR = genToFiniteReal (oper, ctx, a)
      val bR = genToFiniteReal (oper, ctx, b)
      val _ =
        if aR >= bR then
          MathError.raiseError (MathError.Domain, oper, "empty or inverted plot domain [a, b]")
        else ()
      val _ =
        if nPts < 0 then
          MathError.raiseError (MathError.Domain, oper, "negative nPts")
        else ()
      val isParametric = hasFlag (flags, flagParametric)
      val isRecursive = hasFlag (flags, flagRecursive)
      val noLines = hasFlag (flags, flagNoLines)
      val showPoints = hasFlag (flags, flagPoints)
      val useSplines = hasFlag (flags, flagSplines)
      val (isVec, nCurves) = probeArity (oper, ctx, f, aR, bR, isParametric)
      val sampleCount = if nPts >= 2 then nPts else if useSplines then 64 else 200

      fun buildLayersForCurve (k : int) : Plot.layer2d list =
        if isParametric then
          let
            val pFn = evalParametricCurve (ctx, f, k)
          in
            if noLines then
              [Plot.scatter (sampleUniformParam (aR, bR, sampleCount, pFn))]
            else if useSplines then
              let
                val raw = sampleUniformParam (aR, bR, sampleCount, pFn)
                val runs = splitFiniteRuns raw
                val curveLayers = List.map (fn r =>
                  let val lyr = Plot.line (Vector.fromList (flattenCatmullPts r))
                  in if showPoints then Plot.withMarker (Plot.MarkerCircle, 2.5) lyr else lyr end) runs
              in
                if showPoints andalso List.null curveLayers then [Plot.scatter raw]
                else curveLayers
              end
            else if not isRecursive andalso nPts >= 2 then
              let
                val raw = sampleUniformParam (aR, bR, nPts, pFn)
                val lyr = Plot.line raw
              in
                [if showPoints then Plot.withMarker (Plot.MarkerCircle, 2.5) lyr else lyr]
              end
            else
              let
                val base = Plot.parametric2d ((aR, bR), pFn)
              in
                if showPoints then
                  [base, Plot.withMarker (Plot.MarkerCircle, 2.2)
                           (Plot.scatter (sampleUniformParam (aR, bR, Int.max (16, Int.min (64, sampleCount)), pFn)))]
                else [base]
              end
          end
        else
          let
            val yFn = evalScalarCurve (ctx, f, isVec, k)
          in
            if noLines then
              [Plot.scatter (sampleUniform1d (aR, bR, sampleCount, yFn))]
            else if useSplines then
              let
                val raw = sampleUniform1d (aR, bR, sampleCount, yFn)
                val runs = splitFiniteRuns raw
                val curveLayers = List.map (fn r =>
                  let val lyr = Plot.line (Vector.fromList (flattenCatmullPts r))
                  in if showPoints then Plot.withMarker (Plot.MarkerCircle, 2.5) lyr else lyr end) runs
              in
                if showPoints andalso List.null curveLayers then [Plot.scatter raw]
                else curveLayers
              end
            else if not isRecursive andalso nPts >= 2 then
              let
                val raw = sampleUniform1d (aR, bR, nPts, yFn)
                val lyr = Plot.line raw
              in
                [if showPoints then Plot.withMarker (Plot.MarkerCircle, 2.5) lyr else lyr]
              end
            else
              let
                val base = Plot.fun2dRange ((aR, bR), yFn)
              in
                if showPoints then
                  [base, Plot.withMarker (Plot.MarkerCircle, 2.2)
                           (Plot.scatter (sampleUniform1d (aR, bR, Int.max (16, Int.min (64, sampleCount)), yFn)))]
                else [base]
              end
          end

      val layers = List.concat (List.tabulate (nCurves, buildLayersForCurve))
      val p2d = applyPlotFlags (Plot.plot2d layers, flags)
      val cf = Plot.compile (FontBook.default ()) (Plot.single p2d)
      val (xLo, xHi, yLo, yHi) =
        if Vector.length (#panels2d cf) > 0 then
          let val v = Vector.sub (#panels2d cf, 0)
          in (#1 (#xLim v), #2 (#xLim v), #1 (#yLim v), #2 (#yLim v)) end
        else (aR, bR, 0.0, 1.0)
    in
      (#scene cf, {xmin = xLo, xmax = xHi, ymin = yLo, ymax = yHi})
    end

  fun plothexport (ctx : PariGen.ctx)
                  (fmt : format, f : PariGen.gen -> PariGen.gen,
                   a : PariGen.gen, b : PariGen.gen, flags : int, nPts : int) : Word8Vector.vector =
    let
      val (sc, _) = ploth ctx (f, a, b, flags, nPts)
    in
      exportScene (fmt, sc)
    end

  fun psploth (ctx : PariGen.ctx)
              (f : PariGen.gen -> PariGen.gen, a : PariGen.gen, b : PariGen.gen,
               flags : int, nPts : int) : string =
    let
      val (sc, _) = ploth ctx (f, a, b, flags, nPts)
    in
      sceneToPs sc
    end

  fun plothrawLayers (pts : (real * real) vector, flags : int) : Plot.layer2d list =
    let
      val connectLines =
        (hasFlag (flags, flagParametric) orelse hasFlag (flags, flagSplines))
        andalso not (hasFlag (flags, flagNoLines))
      val showPoints = hasFlag (flags, flagPoints) orelse not connectLines
      val useSplines = hasFlag (flags, flagSplines)
    in
      if not connectLines then
        [Plot.scatter pts]
      else if useSplines then
        let
          val runs = splitFiniteRuns pts
        in
          List.map (fn r =>
            let val lyr = Plot.line (Vector.fromList (flattenCatmullPts r))
            in if showPoints then Plot.withMarker (Plot.MarkerCircle, 2.8) lyr else lyr end) runs
        end
      else
        let val lyr = Plot.line pts
        in [if showPoints then Plot.withMarker (Plot.MarkerCircle, 2.8) lyr else lyr] end
    end

  fun plothraw (ctx : PariGen.ctx) (xs : PariGen.gen, ys : PariGen.gen, flags : int) : Draw.scene =
    let
      val oper = "PariPlot.plothraw"
      val xv = genToRealVec (oper, ctx, xs)
      val yv = genToRealVec (oper, ctx, ys)
      val n = Vector.length xv
      val _ =
        if n <> Vector.length yv then
          MathError.raiseError (MathError.Domain, oper, "mismatched xs and ys vector lengths")
        else if n = 0 then
          MathError.raiseError (MathError.Domain, oper, "empty coordinate vectors")
        else ()
      val pts = Vector.tabulate (n, fn i => (Vector.sub (xv, i), Vector.sub (yv, i)))
      val layers = plothrawLayers (pts, flags)
      val p2d = applyPlotFlags (Plot.plot2d layers, flags)
    in
      Plot.toDraw (FontBook.default ()) (Plot.single p2d)
    end

  fun plothrawexport (ctx : PariGen.ctx)
                     (fmt : format, xs : PariGen.gen, ys : PariGen.gen, flags : int) : Word8Vector.vector =
    exportScene (fmt, plothraw ctx (xs, ys, flags))

  fun psplothraw (ctx : PariGen.ctx) (xs : PariGen.gen, ys : PariGen.gen, flags : int) : string =
    sceneToPs (plothraw ctx (xs, ys, flags))

  (* ---- Rectwindow adaptive function & raw vector plotting ---- *)

  fun adaptiveSample1d (a : real, b : real, yFn : real -> real,
                        nInit : int, maxPts : int) : (real * real) list =
    let
      val ySpanGuess =
        let
          val probeN = 32
          fun collect (i, acc) =
            if i > probeN then acc
            else
              let
                val x = a + (Real.fromInt i / Real.fromInt probeN) * (b - a)
                val y = yFn x
              in
                if Real.isFinite y then collect (i + 1, y :: acc) else collect (i + 1, acc)
              end
        in
          case collect (0, []) of
            [] => 1.0
          | y0 :: rest =>
              let val (lo, hi) = List.foldl (fn (y, (l, h)) => (Real.min (l, y), Real.max (h, y))) (y0, y0) rest
              in Real.max (1.0e~6, hi - lo) end
        end
      val tolY = 0.005 * ySpanGuess
      val budget = ref maxPts
      fun subdiv (depth : int, x0 : real, y0 : real, x1 : real, y1 : real, acc : (real * real) list) =
        if depth >= 8 orelse !budget <= 0 then (x1, y1) :: acc
        else
          let
            val xm = 0.5 * (x0 + x1)
            val ym = yFn xm
          in
            if not (Real.isFinite y0) orelse not (Real.isFinite y1) orelse not (Real.isFinite ym) then
              if depth < 3 then
                let
                  val () = budget := !budget - 1
                  val acc1 = subdiv (depth + 1, x0, y0, xm, ym, acc)
                in
                  subdiv (depth + 1, xm, ym, x1, y1, acc1)
                end
              else (x1, y1) :: acc
            else if Real.abs (ym - 0.5 * (y0 + y1)) > tolY then
              let
                val () = budget := !budget - 1
                val acc1 = subdiv (depth + 1, x0, y0, xm, ym, acc)
              in
                subdiv (depth + 1, xm, ym, x1, y1, acc1)
              end
            else
              (x1, y1) :: acc
          end
      val segs = Int.max (4, nInit)
      fun walkSeg (i, prevX, prevY, acc) =
        if i > segs then List.rev acc
        else
          let
            val nx = a + (Real.fromInt i / Real.fromInt segs) * (b - a)
            val ny = yFn nx
            val acc' = subdiv (0, prevX, prevY, nx, ny, acc)
          in
            walkSeg (i + 1, nx, ny, acc')
          end
      val yStart = yFn a
    in
      walkSeg (1, a, yStart, [(a, yStart)])
    end

  fun adaptiveSampleParam (a : real, b : real, xyFn : real -> real * real,
                           nInit : int, maxPts : int) : (real * real) list =
    let
      val probeN = 32
      val (xSpan, ySpan) =
        let
          fun collect (i, xs, ys) =
            if i > probeN then (xs, ys)
            else
              let
                val t = a + (Real.fromInt i / Real.fromInt probeN) * (b - a)
                val (x, y) = xyFn t
              in
                if Real.isFinite x andalso Real.isFinite y then
                  collect (i + 1, x :: xs, y :: ys)
                else
                  collect (i + 1, xs, ys)
              end
          fun spanOf [] = 1.0
            | spanOf (v0 :: rest) =
                let val (lo, hi) = List.foldl (fn (v, (l, h)) => (Real.min (l, v), Real.max (h, v))) (v0, v0) rest
                in Real.max (1.0e~6, hi - lo) end
          val (xs, ys) = collect (0, [], [])
        in
          (spanOf xs, spanOf ys)
        end
      val tolX = 0.005 * xSpan
      val tolY = 0.005 * ySpan
      val budget = ref maxPts
      fun subdiv (depth : int, t0 : real, p0 : real * real, t1 : real, p1 : real * real, acc : (real * real) list) =
        if depth >= 8 orelse !budget <= 0 then p1 :: acc
        else
          let
            val tm = 0.5 * (t0 + t1)
            val pm = xyFn tm
            val (x0, y0) = p0
            val (x1, y1) = p1
            val (xm, ym) = pm
          in
            if not (Real.isFinite x0 andalso Real.isFinite y0
                    andalso Real.isFinite x1 andalso Real.isFinite y1
                    andalso Real.isFinite xm andalso Real.isFinite ym) then
              if depth < 3 then
                let
                  val () = budget := !budget - 1
                  val acc1 = subdiv (depth + 1, t0, p0, tm, pm, acc)
                in
                  subdiv (depth + 1, tm, pm, t1, p1, acc1)
                end
              else p1 :: acc
            else if Real.abs (xm - 0.5 * (x0 + x1)) > tolX
                    orelse Real.abs (ym - 0.5 * (y0 + y1)) > tolY then
              let
                val () = budget := !budget - 1
                val acc1 = subdiv (depth + 1, t0, p0, tm, pm, acc)
              in
                subdiv (depth + 1, tm, pm, t1, p1, acc1)
              end
            else
              p1 :: acc
          end
      val segs = Int.max (4, nInit)
      fun walkSeg (i, prevT, prevP, acc) =
        if i > segs then List.rev acc
        else
          let
            val nt = a + (Real.fromInt i / Real.fromInt segs) * (b - a)
            val np = xyFn nt
            val acc' = subdiv (0, prevT, prevP, nt, np, acc)
          in
            walkSeg (i + 1, nt, np, acc')
          end
      val pStart = xyFn a
    in
      walkSeg (1, a, pStart, [pStart])
    end

  fun computeDataBounds (oper : string, curves : (real * real) list list) : real * real * real * real =
    let
      val allFinite = List.concat (List.map (fn pts =>
        List.filter (fn (x, y) => Real.isFinite x andalso Real.isFinite y) pts) curves)
    in
      case allFinite of
        [] => MathError.raiseError (MathError.Domain, oper, "no finite data points to plot")
      | (x0, y0) :: rest =>
          let
            val (xmin0, xmax0, ymin0, ymax0) =
              List.foldl (fn ((x, y), (xlo, xhi, ylo, yhi)) =>
                (Real.min (xlo, x), Real.max (xhi, x), Real.min (ylo, y), Real.max (yhi, y)))
                (x0, x0, y0, y0) rest
            val (xmin, xmax) =
              if Real.== (xmin0, xmax0) then (xmin0 - 1.0, xmax0 + 1.0) else (xmin0, xmax0)
            val (ymin, ymax) =
              if Real.== (ymin0, ymax0) then (ymin0 - 1.0, ymax0 + 1.0) else (ymin0, ymax0)
          in
            (xmin, xmax, ymin, ymax)
          end
    end

  fun drawRectwinChrome (cv : canvas, w : int, xmin : real, xmax : real,
                         ymin : real, ymax : real, flags : int) : canvas =
    let
      val noXAxis = hasFlag (flags, flagNoXAxis)
      val noYAxis = hasFlag (flags, flagNoYAxis)
      val noFrame = hasFlag (flags, flagNoFrame)
      val noXTicks = hasFlag (flags, flagNoXTicks)
      val noYTicks = hasFlag (flags, flagNoYTicks)
      val cv0 = plotcolor (cv, w, 1)
      val cv1 =
        if not noFrame then
          let
            val c1 = plotlinetype (cv0, w, ~2)
            val c2 = plotmove (c1, w, xmin, ymin)
          in
            plotbox (c2, w, xmax, ymax, false)
          end
        else cv0
      val cv2 =
        if not noXAxis andalso ymin <= 0.0 andalso 0.0 <= ymax then
          let
            val c1 = plotlinetype (cv1, w, ~1)
            val c2 = plotmove (c1, w, xmin, 0.0)
          in
            plotrline (c2, w, xmax - xmin, 0.0)
          end
        else cv1
      val cv3 =
        if not noYAxis andalso xmin <= 0.0 andalso 0.0 <= xmax then
          let
            val c1 = plotlinetype (cv2, w, ~1)
            val c2 = plotmove (c1, w, 0.0, ymin)
          in
            plotrline (c2, w, 0.0, ymax - ymin)
          end
        else cv2
      val dx = xmax - xmin
      val dy = ymax - ymin
      val cv4 =
        if not noXAxis andalso not noXTicks andalso not noFrame then
          let
            val tickH = 0.02 * dy
            val c1 = plotlinetype (cv3, w, ~1)
            fun addTicks (i, acc) =
              if i > 4 then acc
              else
                let
                  val tx = xmin + (Real.fromInt i / 4.0) * dx
                  val a1 = plotmove (acc, w, tx, ymin)
                  val a2 = plotrline (a1, w, 0.0, tickH)
                in
                  addTicks (i + 1, a2)
                end
          in
            addTicks (0, c1)
          end
        else cv3
      val cv5 =
        if not noYAxis andalso not noYTicks andalso not noFrame then
          let
            val tickW = 0.015 * dx
            val c1 = plotlinetype (cv4, w, ~1)
            fun addTicks (i, acc) =
              if i > 4 then acc
              else
                let
                  val ty = ymin + (Real.fromInt i / 4.0) * dy
                  val a1 = plotmove (acc, w, xmin, ty)
                  val a2 = plotrline (a1, w, tickW, 0.0)
                in
                  addTicks (i + 1, a2)
                end
          in
            addTicks (0, c1)
          end
        else cv4
    in
      cv5
    end

  fun drawCurvesIntoRectwin (cv : canvas, w : int, curves : (real * real) list list,
                             connectLines : bool, showPoints : bool, useSplines : bool) : canvas =
    let
      fun oneCurve (idx : int, pts : (real * real) list, accCv : canvas) : canvas =
        let
          val colIdx = 2 + (idx mod 6)
          val c0 = plotcolor (accCv, w, colIdx)
          val c1 = plotlinetype (c0, w, 0)
          val runs = splitFiniteRuns (Vector.fromList pts)
          val c2 =
            if not connectLines then c1
            else
              List.foldl (fn (run, cvRun) =>
                let
                  val ptsRun = if useSplines then flattenCatmullPts run else run
                  val xs = Vector.fromList (List.map #1 ptsRun)
                  val ys = Vector.fromList (List.map #2 ptsRun)
                in
                  plotlines (cvRun, w, xs, ys, false)
                end) c1 runs
          val c3 =
            if not showPoints then c2
            else
              List.foldl (fn (run, cvRun) =>
                let
                  val xs = Vector.fromList (List.map #1 run)
                  val ys = Vector.fromList (List.map #2 run)
                in
                  plotpoints (cvRun, w, xs, ys)
                end) c2 runs
        in
          c3
        end
      fun foldCurves (_, [], accCv) = accCv
        | foldCurves (i, c :: rest, accCv) = foldCurves (i + 1, rest, oneCurve (i, c, accCv))
    in
      foldCurves (0, curves, cv)
    end

  fun plotrecth (ctx : PariGen.ctx)
                (cv : canvas, w : int, f : PariGen.gen -> PariGen.gen,
                 a : PariGen.gen, b : PariGen.gen, flags : int, nPts : int)
                : canvas * {xmin : real, xmax : real, ymin : real, ymax : real} =
    let
      val oper = "PariPlot.plotrecth"
      val win0 = lookupWin (oper, cv, w)
      val aR = genToFiniteReal (oper, ctx, a)
      val bR = genToFiniteReal (oper, ctx, b)
      val _ =
        if aR >= bR then
          MathError.raiseError (MathError.Domain, oper, "empty or inverted plot domain [a, b]")
        else ()
      val _ =
        if nPts < 0 then
          MathError.raiseError (MathError.Domain, oper, "negative nPts")
        else ()
      val isParametric = hasFlag (flags, flagParametric)
      val isRecursive = hasFlag (flags, flagRecursive)
      val noRescale = hasFlag (flags, flagNoRescale)
      val noLines = hasFlag (flags, flagNoLines)
      val showPoints = hasFlag (flags, flagPoints)
      val useSplines = hasFlag (flags, flagSplines)
      val (isVec, nCurves) = probeArity (oper, ctx, f, aR, bR, isParametric)

      val curves = List.tabulate (nCurves, fn k =>
        if isParametric then
          let val pFn = evalParametricCurve (ctx, f, k)
          in
            if isRecursive orelse nPts = 0 then adaptiveSampleParam (aR, bR, pFn, 64, 4096)
            else
              let val v = sampleUniformParam (aR, bR, nPts, pFn)
              in List.tabulate (Vector.length v, fn i => Vector.sub (v, i)) end
          end
        else
          let val yFn = evalScalarCurve (ctx, f, isVec, k)
          in
            if isRecursive orelse nPts = 0 then adaptiveSample1d (aR, bR, yFn, 64, 4096)
            else
              let val v = sampleUniform1d (aR, bR, nPts, yFn)
              in List.tabulate (Vector.length v, fn i => Vector.sub (v, i)) end
          end)

      val (xmin, xmax, ymin, ymax) = computeDataBounds (oper, curves)
      val (cvScaled, bxMin, bxMax, byMin, byMax) =
        if noRescale then
          case #scale win0 of
            SOME s => (cv, #x1 s, #x2 s, #y1 s, #y2 s)
          | NONE => (plotscale (cv, w, xmin, xmax, ymin, ymax), xmin, xmax, ymin, ymax)
        else
          (plotscale (cv, w, xmin, xmax, ymin, ymax), xmin, xmax, ymin, ymax)
      val cvChrome = drawRectwinChrome (cvScaled, w, bxMin, bxMax, byMin, byMax, flags)
      val cvDone = drawCurvesIntoRectwin (cvChrome, w, curves, not noLines, showPoints, useSplines)
      val cvRestored = plotcolor (plotlinetype (cvDone, w, #lineType win0), w, #colorIdx win0)
    in
      (cvRestored, {xmin = bxMin, xmax = bxMax, ymin = byMin, ymax = byMax})
    end

  fun unpackRawData (oper : string, ctx : PariGen.ctx, data : PariGen.gen) : (real * real) list list =
    case data of
      PariGen.GMat rows =>
        let val nr = Vector.length rows
        in
          if nr = 0 then MathError.raiseError (MathError.Domain, oper, "empty matrix data")
          else if nr = 2 then
            let
              val r0 = Vector.sub (rows, 0)
              val r1 = Vector.sub (rows, 1)
            in
              if Vector.length r0 <> Vector.length r1 orelse Vector.length r0 = 0 then
                MathError.raiseError (MathError.Domain, oper, "mismatched matrix row lengths")
              else
                [List.tabulate (Vector.length r0, fn i =>
                  (genToFiniteReal (oper, ctx, Vector.sub (r0, i)),
                   genToFiniteReal (oper, ctx, Vector.sub (r1, i))))]
            end
          else
            [List.tabulate (nr, fn i =>
              let val row = Vector.sub (rows, i)
              in
                if Vector.length row <> 2 then
                  MathError.raiseError (MathError.Domain, oper, "expected 2-column matrix")
                else
                  (genToFiniteReal (oper, ctx, Vector.sub (row, 0)),
                   genToFiniteReal (oper, ctx, Vector.sub (row, 1)))
              end)]
        end
    | _ =>
        (case extractVecElements data of
           NONE => MathError.raiseError (MathError.Domain, oper, "expected vector or matrix data")
         | SOME v =>
             let val n = Vector.length v
             in
               if n = 0 then
                 MathError.raiseError (MathError.Domain, oper, "empty data vector")
               else if Vector.all isVectorGen v then
                 if n mod 2 <> 0 then
                   MathError.raiseError (MathError.Domain, oper, "expected [xs, ys] vector pairs")
                 else
                   List.tabulate (n div 2, fn k =>
                     let
                       val xv = genToRealVec (oper, ctx, Vector.sub (v, 2 * k))
                       val yv = genToRealVec (oper, ctx, Vector.sub (v, 2 * k + 1))
                       val lx = Vector.length xv
                       val ly = Vector.length yv
                     in
                       if lx <> ly orelse lx = 0 then
                         MathError.raiseError (MathError.Domain, oper, "mismatched xs and ys lengths")
                       else
                         List.tabulate (lx, fn i => (Vector.sub (xv, i), Vector.sub (yv, i)))
                     end)
               else
                 [List.tabulate (n, fn i =>
                   (Real.fromInt i, genToFiniteReal (oper, ctx, Vector.sub (v, i))))]
             end)

  fun plotrecthraw (ctx : PariGen.ctx)
                   (cv : canvas, w : int, data : PariGen.gen, flags : int) : canvas =
    let
      val oper = "PariPlot.plotrecthraw"
      val win0 = lookupWin (oper, cv, w)
      val curves = unpackRawData (oper, ctx, data)
      val noRescale = hasFlag (flags, flagNoRescale)
      val noLines = hasFlag (flags, flagNoLines)
      val connectLines =
        (hasFlag (flags, flagParametric) orelse hasFlag (flags, flagSplines))
        andalso not noLines
      val showPoints = hasFlag (flags, flagPoints) orelse not connectLines
      val useSplines = hasFlag (flags, flagSplines)
      val (xmin, xmax, ymin, ymax) = computeDataBounds (oper, curves)
      val (cvScaled, bxMin, bxMax, byMin, byMax) =
        if noRescale then
          case #scale win0 of
            SOME s => (cv, #x1 s, #x2 s, #y1 s, #y2 s)
          | NONE => (plotscale (cv, w, xmin, xmax, ymin, ymax), xmin, xmax, ymin, ymax)
        else
          (plotscale (cv, w, xmin, xmax, ymin, ymax), xmin, xmax, ymin, ymax)
      val cvChrome = drawRectwinChrome (cvScaled, w, bxMin, bxMax, byMin, byMax, flags)
      val cvDone = drawCurvesIntoRectwin (cvChrome, w, curves, connectLines, showPoints, useSplines)
    in
      plotcolor (plotlinetype (cvDone, w, #lineType win0), w, #colorIdx win0)
    end
end
