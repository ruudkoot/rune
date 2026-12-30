(* Thin PARI/GP 2.19.1 `graphic` compatibility facade (`PariPlot`) over
   Rune's `lib/plot`, `lib/draw`, `lib/svg/draw`, `lib/png`, and `lib/pdf/draw`.

   Pure SML '97 implementation with immutable rectwindow buffers, full flag
   decoding (including Parametric, Recursive, Complex, Splines, No_MinMax,
   plotcopy corner flags, and plotstring alignment/gap flags), overflow-safe
   coordinate transforms, pole-splitting curve sampling, hard resource/DoS
   budgets, PostScript/EPS vector & glyph emission, and ASCII terminal plot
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
  val flagComplex : int = 4096
  val flagNoMinMax : int = 8192

  (* PARI/GP plotstring gap flags *)
  val flagStringHGap : int = 16
  val flagStringVGap : int = 32

  (* Hard resource / DoS safety caps *)
  val maxWindows : int = 1024
  val maxWinDim : real = 1.0e7
  val maxPrimsPerWin : int = 100000
  val maxPointsPerWin : int = 200000
  val maxDataPoints : int = 100000
  val maxPlothPoints : int = 65536
  val maxTotalSamples : int = 100000
  val maxCurves : int = 256
  val maxPlacements : int = 4096
  val maxDrawPrims : int = 200000
  val maxStringBytes : int = 65536
  val maxLayoutStringBytes : int = 4096
  val maxAsciiWidth : int = 1024
  val maxAsciiHeight : int = 512
  val maxAsciiCells : int = 262144
  val maxSplinePts : int = 32768
  val maxPsDepth : int = 128

  val pngRasterOptions : DrawRaster.options = {
    dpi = #dpi DrawRaster.defaultOptions,
    tolerancePx = #tolerancePx DrawRaster.defaultOptions,
    hintText = #hintText DrawRaster.defaultOptions,
    lcdText = #lcdText DrawRaster.defaultOptions,
    clipRectPx = NONE,
    limits = {
      maxWidthPx = 4096,
      maxHeightPx = 4096,
      maxPixels = 16777216,
      maxDepth = 64
    }
  }

  fun hasFlag (flags : int, bit : int) : bool =
    Word.andb (Word.fromInt flags, Word.fromInt bit) <> 0w0

  (* ---- Overflow-safe numeric helpers ---- *)

  fun checkFinite (oper : string, x : real) : real =
    if Real.isFinite x then x
    else MathError.raiseError (MathError.Domain, oper, "expected finite real value")

  fun checkFinitePt (oper : string, p : Geom2d.point) : Geom2d.point =
    if Geom2d.isFinitePoint p then p
    else MathError.raiseError (MathError.Domain, oper, "coordinate overflowed finite real range")

  fun lerpSafe (a : real, b : real, t : real) : real =
    let val d = b - a
    in
      if Real.isFinite d then
        let val td = t * d
        in
          if Real.isFinite td then
            let val res = a + td
            in if Real.isFinite res then res else (1.0 - t) * a + t * b end
          else
            (1.0 - t) * a + t * b
        end
      else
        (1.0 - t) * a + t * b
    end

  fun midpointSafe (a : real, b : real) : real =
    let val s = a + b
    in if Real.isFinite s then 0.5 * s else 0.5 * a + 0.5 * b end

  fun safeFrac (v : real, lo : real, hi : real) : real =
    let val d = hi - lo
    in
      if Real.isFinite d then
        let val dv = v - lo
        in
          if Real.isFinite dv then dv / d
          else (0.5 * v - 0.5 * lo) / (0.5 * d)
        end
      else
        (0.5 * v - 0.5 * lo) / (0.5 * hi - 0.5 * lo)
    end

  fun safeSpanScale (r : real, dim : real, a : real, b : real) : real =
    let val d = Real.abs (b - a)
    in
      if Real.isFinite d then (r / d) * dim
      else (0.5 * r / Real.abs (0.5 * b - 0.5 * a)) * dim
    end

  fun padDegenerateRange (v : real) : real * real =
    let
      val av = Real.abs v
      val delta = if av < 1.0 then 1.0 else Real.max (1.0, av * 1.0e~3)
      val lo = v - delta
      val hi = v + delta
    in
      if Real.isFinite lo andalso Real.isFinite hi andalso lo < hi then (lo, hi)
      else if v > 0.0 then (v * 0.999, v)
      else (v, v * 0.999)
    end

  fun padUpperOnly (lo : real) : real * real =
    let
      val av = Real.abs lo
      val delta = if av < 1.0 then 1.0 else Real.max (1.0, av * 1.0e~3)
      val hi = lo + delta
    in
      if Real.isFinite hi andalso lo < hi then (lo, hi)
      else (lo * 0.999, lo)
    end

  fun padLowerOnly (hi : real) : real * real =
    let
      val av = Real.abs hi
      val delta = if av < 1.0 then 1.0 else Real.max (1.0, av * 1.0e~3)
      val lo = hi - delta
    in
      if Real.isFinite lo andalso lo < hi then (lo, hi)
      else (hi, hi * 0.999)
    end

  fun checkProductCap (oper : string, a : int, b : int, cap : int, msg : string) : unit =
    if IntInf.> (IntInf.* (IntInf.fromInt a, IntInf.fromInt b), IntInf.fromInt cap) then
      MathError.raiseError (MathError.Budget, oper, msg)
    else ()

  fun capLayoutText (s : string) : string =
    let val n = String.size s
    in
      if n <= maxLayoutStringBytes then s
      else
        let
          fun back i =
            if i <= 0 then 0
            else
              let val b = Char.ord (String.sub (s, i))
              in if b >= 128 andalso b < 192 then back (i - 1) else i end
        in
          String.substring (s, 0, back maxLayoutStringBytes)
        end
    end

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
    (let
       val rb = PariGen.toRealBall (ctx, g)
     in
       if not (RealBall.isFinite rb) then NONE
       else
         let val x = RealBall.toReal rb
         in if Real.isFinite x then SOME x else NONE end
     end)
    handle _ => NONE

  fun genToComplexOpt (ctx : PariGen.ctx, g : PariGen.gen) : (real * real) option =
    (let
       val cb = PariGen.toComplexBall (ctx, g)
     in
       if not (ComplexBall.isFinite cb) then NONE
       else
         let
           val x = RealBall.toReal (ComplexBall.re cb)
           val y = RealBall.toReal (ComplexBall.im cb)
         in
           if Real.isFinite x andalso Real.isFinite y then SOME (x, y)
           else NONE
         end
     end)
    handle _ => NONE

  fun genToFiniteComplex (oper : string, ctx : PariGen.ctx, g : PariGen.gen) : real * real =
    let
      val cb = PariGen.toComplexBall (ctx, g)
    in
      if not (ComplexBall.isFinite cb) then
        MathError.raiseError (MathError.Domain, oper, "expected finite complex value")
      else
        (checkFinite (oper, RealBall.toReal (ComplexBall.re cb)),
         checkFinite (oper, RealBall.toReal (ComplexBall.im cb)))
    end

  fun realToGen (x : real) : PariGen.gen =
    PariGen.GReal (RealBall.fromRealExact x)

  fun genToRealVec (oper : string, ctx : PariGen.ctx, g : PariGen.gen) : real vector =
    let
      fun conv v =
        if Vector.length v > maxDataPoints then
          MathError.raiseError (MathError.Budget, oper, "coordinate vector exceeds point budget")
        else
          Vector.map (fn item => genToFiniteReal (oper, ctx, item)) v
    in
      case g of
        PariGen.GVec v => conv v
      | PariGen.GCol v => conv v
      | PariGen.GList xs =>
          let
            fun collect (_, [], acc) = Vector.fromList (List.rev acc)
              | collect (k, item :: rest, acc) =
                  if k >= maxDataPoints then
                    MathError.raiseError (MathError.Budget, oper, "coordinate vector exceeds point budget")
                  else
                    collect (k + 1, rest, genToFiniteReal (oper, ctx, item) :: acc)
          in
            collect (0, xs, [])
          end
      | PariGen.GVecSmall iv =>
          if Vector.length iv > maxDataPoints then
            MathError.raiseError (MathError.Budget, oper, "coordinate vector exceeds point budget")
          else
            Vector.map Real.fromInt iv
      | _ => MathError.raiseError (MathError.Domain, oper, "expected coordinate vector")
    end

  fun genToComplexVec (oper : string, ctx : PariGen.ctx, g : PariGen.gen) : (real * real) vector =
    let
      fun conv v =
        if Vector.length v > maxDataPoints then
          MathError.raiseError (MathError.Budget, oper, "coordinate vector exceeds point budget")
        else
          Vector.map (fn item => genToFiniteComplex (oper, ctx, item)) v
    in
      case g of
        PariGen.GVec v => conv v
      | PariGen.GCol v => conv v
      | PariGen.GList xs =>
          let
            fun collect (_, [], acc) = Vector.fromList (List.rev acc)
              | collect (k, item :: rest, acc) =
                  if k >= maxDataPoints then
                    MathError.raiseError (MathError.Budget, oper, "coordinate vector exceeds point budget")
                  else
                    collect (k + 1, rest, genToFiniteComplex (oper, ctx, item) :: acc)
          in
            collect (0, xs, [])
          end
      | PariGen.GVecSmall iv =>
          if Vector.length iv > maxDataPoints then
            MathError.raiseError (MathError.Budget, oper, "coordinate vector exceeds point budget")
          else
            Vector.map (fn i => (Real.fromInt i, 0.0)) iv
      | _ => MathError.raiseError (MathError.Domain, oper, "expected coordinate vector")
    end

  fun extractVecElementsBounded (oper : string, maxLen : int, g : PariGen.gen) : PariGen.gen vector option =
    case g of
      PariGen.GVec v =>
        if Vector.length v > maxLen then
          MathError.raiseError (MathError.Budget, oper, "vector exceeds element budget")
        else SOME v
    | PariGen.GCol v =>
        if Vector.length v > maxLen then
          MathError.raiseError (MathError.Budget, oper, "vector exceeds element budget")
        else SOME v
    | PariGen.GList xs =>
        let
          fun collect (_, [], acc) = SOME (Vector.fromList (List.rev acc))
            | collect (k, item :: rest, acc) =
                if k >= maxLen then
                  MathError.raiseError (MathError.Budget, oper, "list exceeds element budget")
                else collect (k + 1, rest, item :: acc)
        in
          collect (0, xs, [])
        end
    | PariGen.GVecSmall iv =>
        if Vector.length iv > maxLen then
          MathError.raiseError (MathError.Budget, oper, "vecsmall exceeds element budget")
        else SOME (Vector.map (fn i => PariGen.GInt (IntInf.fromInt i)) iv)
    | _ => NONE

  fun extractVecElementsClipped (maxLen : int, g : PariGen.gen) : PariGen.gen vector option =
    case g of
      PariGen.GVec v =>
        if Vector.length v <= maxLen then SOME v
        else SOME (Vector.tabulate (maxLen, fn i => Vector.sub (v, i)))
    | PariGen.GCol v =>
        if Vector.length v <= maxLen then SOME v
        else SOME (Vector.tabulate (maxLen, fn i => Vector.sub (v, i)))
    | PariGen.GList xs =>
        let
          fun take (0, _, acc) = SOME (Vector.fromList (List.rev acc))
            | take (_, [], acc) = SOME (Vector.fromList (List.rev acc))
            | take (k, item :: rest, acc) = take (k - 1, rest, item :: acc)
        in
          take (maxLen, xs, [])
        end
    | PariGen.GVecSmall iv =>
        let val n = Int.min (maxLen, Vector.length iv)
        in SOME (Vector.tabulate (n, fn i => PariGen.GInt (IntInf.fromInt (Vector.sub (iv, i))))) end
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
      val halfD = 0.5 * endAngle - 0.5 * startAngle
    in
      if not (Real.isFinite cx) orelse not (Real.isFinite cy)
         orelse not (Real.isFinite rx) orelse not (Real.isFinite ry)
         orelse not (Real.isFinite startAngle) orelse not (Real.isFinite endAngle)
         orelse not (Real.isFinite halfD)
         orelse rx <= 0.0 orelse ry <= 0.0
         orelse not (Real.isFinite (cx + rx) andalso Real.isFinite (cx - rx)
                     andalso Real.isFinite (cy + ry) andalso Real.isFinite (cy - ry)) then
        []
      else if Real.abs halfD >= Math.pi - 0.5e~9 then
        DrawPath.ellipse (center, rx, ry)
      else
        let
          val dTheta = endAngle - startAngle
        in
          if not (Real.isFinite dTheta) orelse Real.abs dTheta < 1.0e~12 then
            []
          else
            let
              (* |dTheta| < 2*pi so nSlices is guaranteed to be in 1..4 *)
              val nSlices = Int.max (1, Int.min (4, Real.ceil (Real.abs dTheta / (0.5 * Math.pi))))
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
              if not (List.all Geom2d.isFiniteSegment arcSegs) then []
              else if filled then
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
    end

  (* Scale-invariant, overflow-safe Catmull-Rom spline flattening with point cap.
     Normalizes data coordinates into [0, 1000] x [0, 1000] before centripetal
     Catmull-Rom interpolation and curve flattening so tolerance 0.5 corresponds
     to 0.05% of curve extent regardless of data scale (1e-6 .. 1e308). *)
  fun flattenCatmullPts (pts : (real * real) list) : (real * real) list =
    case pts of
      [] => pts
    | [_] => pts
    | [_, _] => pts
    | (x0, y0) :: rest =>
        let
          val (minX, maxX, minY, maxY) =
            List.foldl (fn ((x, y), (xl, xh, yl, yh)) =>
              (Real.min (xl, x), Real.max (xh, x), Real.min (yl, y), Real.max (yh, y)))
              (x0, x0, y0, y0) rest
          val flatX = Real.== (minX, maxX)
          val flatY = Real.== (minY, maxY)
        in
          if flatX andalso flatY then pts
          else
            let
              fun toNorm (x, y) =
                let
                  val nx = if flatX then 500.0 else 1000.0 * safeFrac (x, minX, maxX)
                  val ny = if flatY then 500.0 else 1000.0 * safeFrac (y, minY, maxY)
                in
                  Geom2d.pt (nx, ny)
                end
              fun fromNorm (p : Geom2d.point) =
                let
                  val x = if flatX then minX else lerpSafe (minX, maxX, #x p / 1000.0)
                  val y = if flatY then minY else lerpSafe (minY, maxY, #y p / 1000.0)
                in
                  (x, y)
                end
              val gPts = Vector.fromList (List.map toNorm pts)
              val segs =
                case DrawPath.catmullRom (gPts, false) of
                  c :: _ => c
                | [] => []
              val countRef = ref 1
              fun addSeg (seg, acc) =
                if !countRef >= maxSplinePts then
                  let val pEnd = fromNorm (Geom2d.segmentEnd seg)
                  in (countRef := !countRef + 1; pEnd :: acc) end
                else
                  let
                    val flat = Geom2d.flattenSegment (0.5, seg)
                    val tailPts = case flat of _ :: rs => rs | [] => []
                  in
                    List.foldl (fn (p, a) =>
                      if !countRef >= maxSplinePts then a
                      else (countRef := !countRef + 1; fromNorm p :: a)) acc tailPts
                  end
            in
              List.rev (List.foldl addSeg [(x0, y0)] segs)
            end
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
    | PString of {
        origin : Geom2d.point,
        text : string,
        hAlign : int,
        vAlign : int,
        hGap : bool,
        vGap : bool,
        color : Color.t
      }
    | PClip of {box : Geom2d.box, ops : prim list}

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
    primCount : int,
    pointCount : int,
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

  fun worldToLocal (oper : string, win : rectwin, x : real, y : real) : Geom2d.point =
    case #scale win of
      NONE => Geom2d.pt (x, y)
    | SOME {x1, x2, y1, y2} =>
        let
          val lx = (#width win) * safeFrac (x, x1, x2)
          val ly = (#height win) * safeFrac (y, y2, y1)
        in
          checkFinitePt (oper, Geom2d.pt (lx, ly))
        end

  fun localToWorld (win : rectwin, p : Geom2d.point) : real * real =
    case #scale win of
      NONE => (#x p, #y p)
    | SOME {x1, x2, y1, y2} =>
        let
          val wx = lerpSafe (x1, x2, #x p / #width win)
          val wy = lerpSafe (y2, y1, #y p / #height win)
        in
          (if Real.isFinite wx then wx else x1,
           if Real.isFinite wy then wy else y2)
        end

  fun worldRadiiToLocal (oper : string, win : rectwin, rx : real, ry : real) : real * real =
    case #scale win of
      NONE => (rx, ry)
    | SOME {x1, x2, y1, y2} =>
        (checkFinite (oper, safeSpanScale (rx, #width win, x1, x2)),
         checkFinite (oper, safeSpanScale (ry, #height win, y1, y2)))

  fun withWin (cv : canvas, w : int, win : rectwin) : canvas =
    IntMap.insert (cv, w, win)

  fun appendPrim (oper : string, win : rectwin, opNode : prim, ptsAdded : int) : rectwin =
    let
      val nextPrims = #primCount win + 1
      val nextPts = #pointCount win + ptsAdded
      val _ =
        if nextPrims > maxPrimsPerWin then
          MathError.raiseError (MathError.Budget, oper, "rectwindow primitive count exceeds budget")
        else if nextPts > maxPointsPerWin then
          MathError.raiseError (MathError.Budget, oper, "rectwindow point count exceeds budget")
        else ()
    in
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
        primCount = nextPrims,
        pointCount = nextPts,
        opsRev = opNode :: #opsRev win
      }
    end

  fun countPrimStats (p : prim) : int * int =
    case p of
      PPolyline {pts, ...} => (1, List.length pts)
    | PRect _ => (1, 4)
    | PArc _ => (1, 4)
    | PPoints {pts, ...} => (1, List.length pts)
    | PString _ => (1, 1)
    | PClip {ops, ...} =>
        List.foldl (fn (c, (pr, pt)) =>
          let val (cpr, cpt) = countPrimStats c
          in (pr + cpr, pt + cpt) end) (0, 0) ops

  fun shiftPrim (oper : string, ox : real, oy : real) (p : prim) : prim =
    let
      fun shiftPt (q : Geom2d.point) : Geom2d.point =
        checkFinitePt (oper, Geom2d.pt (#x q + ox, #y q + oy))
      fun shiftBox (b : Geom2d.box) : Geom2d.box = {
        minX = checkFinite (oper, #minX b + ox),
        minY = checkFinite (oper, #minY b + oy),
        maxX = checkFinite (oper, #maxX b + ox),
        maxY = checkFinite (oper, #maxY b + oy)
      }
    in
      case p of
        PPolyline {pts, closed, color, lineType} =>
          PPolyline {pts = List.map shiftPt pts, closed = closed, color = color, lineType = lineType}
      | PRect {box, filled, color, lineType} =>
          PRect {box = shiftBox box, filled = filled, color = color, lineType = lineType}
      | PArc {center, rx, ry, startAngle, endAngle, filled, color, lineType} =>
          PArc {
            center = shiftPt center, rx = rx, ry = ry,
            startAngle = startAngle, endAngle = endAngle,
            filled = filled, color = color, lineType = lineType
          }
      | PPoints {pts, color, ptType, ptSize} =>
          PPoints {pts = List.map shiftPt pts, color = color, ptType = ptType, ptSize = ptSize}
      | PString {origin, text, hAlign, vAlign, hGap, vGap, color} =>
          PString {
            origin = shiftPt origin, text = text,
            hAlign = hAlign, vAlign = vAlign, hGap = hGap, vGap = vGap,
            color = color
          }
      | PClip {box, ops} =>
          PClip {box = shiftBox box, ops = List.map (shiftPrim (oper, ox, oy)) ops}
    end

  (* ---- Rectwindow low-level drawing primitives ---- *)

  fun plotinit (cv : canvas, w : int, xOpt : int option, yOpt : int option, flags : int) : canvas =
    let
      val oper = "PariPlot.plotinit"
      val _ = if w < 0 then MathError.raiseError (MathError.Domain, oper, "negative rectwindow id") else ()
      val _ =
        if not (IntMap.member (cv, w)) andalso IntMap.size cv >= maxWindows then
          MathError.raiseError (MathError.Budget, oper, "rectwindow count exceeds budget")
        else ()
      val sz = plothsizes ()
      val rel = flags <> 0
      fun resolveDim (opt : int option, defVal : int) : real =
        case opt of
          NONE => Real.fromInt defVal
        | SOME v =>
            if v <= 0 then
              MathError.raiseError (MathError.Domain, oper, "non-positive window dimension")
            else
              let
                val d =
                  if rel then
                    let val full = Real.fromInt defVal
                    in
                      if v = 1 then full
                      else if v <= 100 then full * Real.fromInt v / 100.0
                      else full * Real.fromInt v / 1000.0
                    end
                  else
                    Real.fromInt v
              in
                if not (Real.isFinite d) orelse d > maxWinDim then
                  MathError.raiseError (MathError.Budget, oper, "rectwindow dimension exceeds budget")
                else d
              end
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
        primCount = 0,
        pointCount = 0,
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
        primCount = #primCount win,
        pointCount = #pointCount win,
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
        primCount = #primCount tmpWin,
        pointCount = #pointCount tmpWin,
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
      val lp = worldToLocal (oper, win, x, y)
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
        primCount = #primCount win,
        pointCount = #pointCount win,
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
      plotmove (cv, w, checkFinite (oper, cx + dx), checkFinite (oper, cy + dy))
    end

  fun plotcursor (cv : canvas, w : int) : real * real =
    #cursor (lookupWin ("PariPlot.plotcursor", cv, w))

  (* Per PARI/GP spec, vector plotlines does NOT move the virtual cursor. *)
  fun plotlines (cv : canvas, w : int, xs : real vector, ys : real vector, closeFlag : bool) : canvas =
    let
      val oper = "PariPlot.plotlines"
      val win = lookupWin (oper, cv, w)
      val nx = Vector.length xs
      val ny = Vector.length ys
      val _ =
        if nx <> ny then
          MathError.raiseError (MathError.Domain, oper, "mismatched xs and ys vector lengths")
        else if nx > maxDataPoints then
          MathError.raiseError (MathError.Budget, oper, "plotlines vector exceeds point budget")
        else ()
    in
      if nx = 0 then cv
      else
        let
          val localPts = List.tabulate (nx, fn i =>
            worldToLocal (oper, win,
              checkFinite (oper, Vector.sub (xs, i)),
              checkFinite (oper, Vector.sub (ys, i))))
          val col = paletteColor (oper, #colorIdx win)
          val opNode =
            if nx = 1 then
              PPoints {pts = localPts, color = col, ptType = #pointType win, ptSize = #pointSize win}
            else
              PPolyline {pts = localPts, closed = closeFlag, color = col, lineType = #lineType win}
          val win1 = appendPrim (oper, win, opNode, nx)
        in
          withWin (cv, w, win1)
        end
    end

  fun plotrline (cv : canvas, w : int, dx : real, dy : real) : canvas =
    let
      val oper = "PariPlot.plotrline"
      val win = lookupWin (oper, cv, w)
      val _ = checkFinite (oper, dx)
      val _ = checkFinite (oper, dy)
      val (cx, cy) = #cursor win
      val nx = checkFinite (oper, cx + dx)
      val ny = checkFinite (oper, cy + dy)
      val p0 = #cursorLocal win
      val p1 = worldToLocal (oper, win, nx, ny)
      val col = paletteColor (oper, #colorIdx win)
      val win1 = appendPrim (oper, win, PPolyline {
        pts = [p0, p1],
        closed = false,
        color = col,
        lineType = #lineType win
      }, 2)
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
        primCount = #primCount win1,
        pointCount = #pointCount win1,
        opsRev = #opsRev win1
      }
    in
      withWin (cv, w, win2)
    end

  (* Per PARI/GP spec, vector plotpoints does NOT move the virtual cursor. *)
  fun plotpoints (cv : canvas, w : int, xs : real vector, ys : real vector) : canvas =
    let
      val oper = "PariPlot.plotpoints"
      val win = lookupWin (oper, cv, w)
      val nx = Vector.length xs
      val ny = Vector.length ys
      val _ =
        if nx <> ny then
          MathError.raiseError (MathError.Domain, oper, "mismatched xs and ys vector lengths")
        else if nx > maxDataPoints then
          MathError.raiseError (MathError.Budget, oper, "plotpoints vector exceeds point budget")
        else ()
    in
      if nx = 0 then cv
      else
        let
          val localPts = List.tabulate (nx, fn i =>
            worldToLocal (oper, win,
              checkFinite (oper, Vector.sub (xs, i)),
              checkFinite (oper, Vector.sub (ys, i))))
          val col = paletteColor (oper, #colorIdx win)
          val win1 = appendPrim (oper, win, PPoints {
            pts = localPts,
            color = col,
            ptType = #pointType win,
            ptSize = #pointSize win
          }, nx)
        in
          withWin (cv, w, win1)
        end
    end

  fun plotrpoint (cv : canvas, w : int, dx : real, dy : real) : canvas =
    let
      val oper = "PariPlot.plotrpoint"
      val win = lookupWin (oper, cv, w)
      val _ = checkFinite (oper, dx)
      val _ = checkFinite (oper, dy)
      val (cx, cy) = #cursor win
      val nx = checkFinite (oper, cx + dx)
      val ny = checkFinite (oper, cy + dy)
      val lp = worldToLocal (oper, win, nx, ny)
      val col = paletteColor (oper, #colorIdx win)
      val win1 = appendPrim (oper, win, PPoints {
        pts = [lp],
        color = col,
        ptType = #pointType win,
        ptSize = #pointSize win
      }, 1)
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
        primCount = #primCount win1,
        pointCount = #pointCount win1,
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
      val p1 = worldToLocal (oper, win, x2, y2)
      val bx : Geom2d.box = {
        minX = Real.min (#x p0, #x p1),
        minY = Real.min (#y p0, #y p1),
        maxX = Real.max (#x p0, #x p1),
        maxY = Real.max (#y p0, #y p1)
      }
      val col = paletteColor (oper, #colorIdx win)
      val win1 = appendPrim (oper, win, PRect {
        box = bx,
        filled = fillFlag,
        color = col,
        lineType = #lineType win
      }, 4)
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
      plotbox (cv, w, checkFinite (oper, cx + dx), checkFinite (oper, cy + dy), fillFlag)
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
      val (lrx, lry) = worldRadiiToLocal (oper, win, rx, ry)
      val col = paletteColor (oper, #colorIdx win)
      val win1 = appendPrim (oper, win, PArc {
        center = #cursorLocal win,
        rx = lrx,
        ry = lry,
        startAngle = startAngle,
        endAngle = endAngle,
        filled = fillFlag,
        color = col,
        lineType = #lineType win
      }, 4)
    in
      withWin (cv, w, win1)
    end

  fun plotstring (cv : canvas, w : int, text : string, flags : int) : canvas =
    let
      val oper = "PariPlot.plotstring"
      val win = lookupWin (oper, cv, w)
      val _ =
        if String.size text > maxStringBytes then
          MathError.raiseError (MathError.Budget, oper, "string length exceeds budget")
        else ()
      val col = paletteColor (oper, #colorIdx win)
      val fw = Word.fromInt flags
      val hAlign = Word.toInt (Word.andb (fw, 0w3))
      val vAlign = Word.toInt (Word.andb (Word.>> (fw, 0w2), 0w3))
      val hGap = hasFlag (flags, flagStringHGap)
      val vGap = hasFlag (flags, flagStringVGap)
      val win1 = appendPrim (oper, win, PString {
        origin = #cursorLocal win,
        text = text,
        hAlign = hAlign,
        vAlign = vAlign,
        hGap = hGap,
        vGap = vGap,
        color = col
      }, 1)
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
        primCount = #primCount win,
        pointCount = #pointCount win,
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
        primCount = #primCount win,
        pointCount = #pointCount win,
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
        primCount = #primCount win,
        pointCount = #pointCount win,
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
        primCount = #primCount win,
        pointCount = #pointCount win,
        opsRev = #opsRev win
      }
    in
      withWin (cv, w, newWin)
    end

  (* Per PARI/GP spec, plotclip clips all primitives except strings to [0, width] x [0, height].
     Intersecting existing PClip boxes guarantees PClip nesting depth is always <= 1. *)
  fun plotclip (cv : canvas, w : int) : canvas =
    let
      val win = lookupWin ("PariPlot.plotclip", cv, w)
      val clipBox : Geom2d.box = {
        minX = 0.0,
        minY = 0.0,
        maxX = #width win,
        maxY = #height win
      }
      fun flushGeom (geomRev : prim list, outRev : prim list) : prim list =
        case geomRev of
          [] => outRev
        | _ => PClip {box = clipBox, ops = List.rev geomRev} :: outRev
      fun step ([], geomRev, outRev) = flushGeom (geomRev, outRev)
        | step (opNode :: rest, geomRev, outRev) =
            (case opNode of
               PString _ =>
                 step (rest, [], opNode :: flushGeom (geomRev, outRev))
             | PClip {box = innerBox, ops = innerOps} =>
                 let
                   val out1 = flushGeom (geomRev, outRev)
                 in
                   case Geom2d.intersectBox (clipBox, innerBox) of
                     NONE => step (rest, [], out1)
                   | SOME interBox =>
                       step (rest, [], PClip {box = interBox, ops = innerOps} :: out1)
                 end
             | _ =>
                 step (rest, opNode :: geomRev, outRev))
      val newOpsRev = step (List.rev (#opsRev win), [], [])
      val (newPrims, newPts) =
        List.foldl (fn (opNode, (pr, pt)) =>
          let val (cpr, cpt) = countPrimStats opNode
          in (pr + cpr, pt + cpt) end) (0, 0) newOpsRev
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
        primCount = newPrims,
        pointCount = newPts,
        opsRev = newOpsRev
      }
    in
      withWin (cv, w, newWin)
    end

  (* Per PARI/GP spec: bit 1 = relative offset, bits 2 & 4 = corner alignment
     (0=NW, 2=SW, 4=SE, 6=NE). Translates primitives directly (avoiding nesting
     depth growth) and enforces O(1) primCount/pointCount caps against self-copy
     exponential blowup. *)
  fun plotcopy (cv : canvas, srcW : int, dstW : int, dx : real, dy : real, flags : int) : canvas =
    let
      val oper = "PariPlot.plotcopy"
      val src = lookupWin (oper, cv, srcW)
      val dst = lookupWin (oper, cv, dstW)
      val _ = checkFinite (oper, dx)
      val _ = checkFinite (oper, dy)
      val rel = hasFlag (flags, flagParametric)
      val ox0 = checkFinite (oper, if rel then dx * #width dst else dx)
      val oy0 = checkFinite (oper, if rel then dy * #height dst else dy)
      val corner = Word.toInt (Word.andb (Word.fromInt flags, 0w6))
      val ox =
        checkFinite (oper,
          if corner = 4 orelse corner = 6 then #width dst - #width src - ox0
          else ox0)
      val oy =
        checkFinite (oper,
          if corner = 2 orelse corner = 4 then #height dst - #height src - oy0
          else oy0)
      val nextPrims = #primCount dst + #primCount src
      val nextPts = #pointCount dst + #pointCount src
      val _ =
        if nextPrims > maxPrimsPerWin then
          MathError.raiseError (MathError.Budget, oper, "rectwindow primitive count exceeds budget")
        else if nextPts > maxPointsPerWin then
          MathError.raiseError (MathError.Budget, oper, "rectwindow point count exceeds budget")
        else ()
    in
      if List.null (#opsRev src) then cv
      else
        let
          val shiftedSrcRev = List.map (shiftPrim (oper, ox, oy)) (#opsRev src)
          val newDst : rectwin = {
            width = #width dst,
            height = #height dst,
            scale = #scale dst,
            cursor = #cursor dst,
            cursorLocal = #cursorLocal dst,
            colorIdx = #colorIdx dst,
            lineType = #lineType dst,
            pointSize = #pointSize dst,
            pointType = #pointType dst,
            primCount = nextPrims,
            pointCount = nextPts,
            opsRev = shiftedSrcRev @ #opsRev dst
          }
        in
          withWin (cv, dstW, newDst)
        end
    end

  (* ---- Draw.scene rendering from rectwindows ---- *)

  fun markerToDraw (pt : Geom2d.point, ptType : int, ptSize : real, col : Color.t) : Draw.node =
    let
      val safeSz = if Real.isFinite ptSize andalso ptSize >= 0.0 then ptSize else 1.0
      val r = Real.max (0.6, Real.min (200.0, 2.5 * safeSz))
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

  fun geomPrimToDraw (opNode : prim) : Draw.node =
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
    | _ => Draw.Empty

  fun primToDraw (getBook : unit -> FontBook.t) (opNode : prim) : Draw.node =
    case opNode of
      PString {origin, text, hAlign, vAlign, hGap, vGap, color} =>
        if String.size text = 0 orelse not (Geom2d.isFinitePoint origin) then Draw.Empty
        else
          let
            val sz = plothsizes ()
            val hUnit = Real.fromInt (#hunit sz)
            val vUnit = Real.fromInt (#vunit sz)
            val opts : FontLayout.paragraph_options = {
              book = getBook (),
              typeface = FontBook.latinModernPair,
              sizePt = 10.5,
              maxWidthPt = NONE,
              lineHeightFactor = 1.15,
              baseDir = FontBidi.DirLtr,
              wrap = FontLayout.NoWrap,
              align = FontLayout.AlignLeft,
              tabularNums = true
            }
            val para = FontLayout.layoutParagraph opts (capLayoutText text)
            val dxAlign =
              case hAlign of
                0 => 0.0
              | 2 => ~(#widthPt para)
              | _ => ~0.5 * #widthPt para
            val dxGap =
              if hGap then (if hAlign = 0 then hUnit else ~hUnit) else 0.0
            val dyAlign =
              case vAlign of
                0 => ~(#firstBaselineYPt para)
              | 2 => 0.0
              | _ => ~0.5 * #heightPt para
            val dyGap =
              if vGap then (if vAlign = 0 then ~vUnit else vUnit) else 0.0
            val pOut = Geom2d.pt (#x origin + dxAlign + dxGap, #y origin + dyAlign + dyGap)
          in
            if not (Geom2d.isFinitePoint pOut) then Draw.Empty
            else
              Draw.Paragraph {
                origin = pOut,
                paragraph = para,
                paint = Draw.Solid color
              }
          end
    | PClip {box, ops} =>
        Draw.Clip {
          contours = DrawPath.rect box,
          rule = Draw.NonZero,
          child = Draw.Group (List.map (primToDraw getBook) ops)
        }
    | _ => geomPrimToDraw opNode

  fun resolvePlacements (oper : string, cv : canvas,
                         placements : (int * real * real) list, flags : int)
                        : (rectwin * real * real) list * real * real =
    let
      val sz = plothsizes ()
      val refW = Real.fromInt (#width sz)
      val refH = Real.fromInt (#height sz)
      val rel = flags <> 0
      fun walk ([], _, _, accRev) = List.rev accRev
        | walk ((w, xOff, yOff) :: rest, nPl, totPrims, accRev) =
            if nPl >= maxPlacements then
              MathError.raiseError (MathError.Budget, oper, "placement count exceeds budget")
            else
              let
                val win = lookupWin (oper, cv, w)
                val nextPrims = totPrims + #primCount win
                val _ =
                  if nextPrims > maxDrawPrims then
                    MathError.raiseError (MathError.Budget, oper, "total drawn primitives exceed budget")
                  else ()
                val _ = checkFinite (oper, xOff)
                val _ = checkFinite (oper, yOff)
                val ox = checkFinite (oper, if rel then xOff * refW else xOff)
                val oy = checkFinite (oper, if rel then yOff * refH else yOff)
                val _ = checkFinite (oper, ox + #width win)
                val _ = checkFinite (oper, oy + #height win)
              in
                walk (rest, nPl + 1, nextPrims, (win, ox, oy) :: accRev)
              end
      val items = walk (placements, 0, 0, [])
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
      val bookRef : FontBook.t option ref = ref NONE
      fun getBook () =
        case !bookRef of
          SOME b => b
        | NONE =>
            let val b = FontBook.default ()
            in bookRef := SOME b; b end
      val nodes = List.map (fn (win, ox, oy) =>
        Draw.translate (ox, oy) (Draw.Group (List.map (primToDraw getBook) (List.rev (#opsRev win)))))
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

  fun safeBbInt (x : real) : string =
    if not (Real.isFinite x) orelse x <= 1.0 then "1"
    else if x <= 1.0e9 then Int.toString (Int.max (1, Real.ceil x))
    else LargeInt.toString (Real.toLargeInt IEEEReal.TO_POSINF x)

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
            if List.all Geom2d.isFiniteSegment (seg0 :: rest) then
              let
                val pStart = Geom2d.segmentStart seg0
                val pEnd = Geom2d.segmentEnd (List.last (seg0 :: rest))
                val shouldClose = closed orelse Geom2d.dist (pStart, pEnd) <= 1.0e~9
              in
                ptCmd (pStart, "moveto");
                List.app emitSeg (seg0 :: rest);
                if shouldClose then CharBuf.pushString (buf, "closepath\n") else ()
              end
            else ()
    in
      CharBuf.pushString (buf, "newpath\n");
      List.app emitOne contours
    end

  fun emitStrokeStylePs (buf : CharBuf.t, st : DrawPath.stroke_style) : unit =
    let
      val w = if Real.isFinite (#widthPt st) then Real.max (0.1, Real.min (200.0, #widthPt st)) else 1.0
      val capCode =
        case #cap st of
          DrawPath.CapButt => "0"
        | DrawPath.CapRound => "1"
        | DrawPath.CapSquare => "2"
      val (joinCode, miterLim) =
        case #join st of
          DrawPath.JoinMiter lim =>
            ("0", if Real.isFinite lim then Real.max (1.0, lim) else 4.0)
        | DrawPath.JoinRound => ("1", 4.0)
        | DrawPath.JoinBevel => ("2", 4.0)
      fun cleanDash (_, [], acc, sum) = if sum > 1.0e~9 then List.rev acc else []
        | cleanDash (0, _, acc, sum) = if sum > 1.0e~9 then List.rev acc else []
        | cleanDash (k, d :: ds, acc, sum) =
            if Real.isFinite d andalso d >= 0.0 then
              let val v = Real.min (1000.0, d)
              in cleanDash (k - 1, ds, v :: acc, sum + v) end
            else cleanDash (k, ds, acc, sum)
      val validDash = cleanDash (64, #dash st, [], 0.0)
      val dashStr =
        if List.null validDash then "[] 0 setdash\n"
        else
          "[" ^ String.concatWith " " (List.map psReal validDash) ^ "] "
          ^ psReal (if Real.isFinite (#dashOffset st) then #dashOffset st else 0.0) ^ " setdash\n"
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
    (let
       val fm = OpenType.metrics font
       val upm = Real.fromInt (Int.max (1, #unitsPerEm fm))
       val s = sizePt / upm
       val out = OpenTypeOutline.glyphOutline (font, gid)
       val m = Geom2d.mul (Geom2d.translate (gx, gy), Geom2d.scale (s, ~s))
     in
       Geom2d.transformContours (m, #contours out)
     end)
    handle _ => []

  fun sceneToPs (sc : Draw.scene) : string =
    let
      val w = if Real.isFinite (#widthPt sc) andalso #widthPt sc > 0.0 then #widthPt sc else 1.0
      val h = if Real.isFinite (#heightPt sc) andalso #heightPt sc > 0.0 then #heightPt sc else 1.0
      val bbW = safeBbInt w
      val bbH = safeBbInt h
      val buf = CharBuf.new 4096
      val () = CharBuf.pushString (buf,
        "%!PS-Adobe-3.0 EPSF-3.0\n"
        ^ "%%BoundingBox: 0 0 " ^ bbW ^ " " ^ bbH ^ "\n"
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
        if depth > maxPsDepth then ()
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
          | Draw.DropShadow {child, ...} => emitNode (depth + 1, child)
      val () = emitNode (0, #root sc)
      val () = CharBuf.pushString (buf, "grestore\nshowpage\n%%EOF\n")
    in
      CharBuf.toString buf
    end

  fun primToPs (buf : CharBuf.t, depth : int, opNode : prim) : unit =
    if depth > maxPsDepth then ()
    else
      case opNode of
        PString {origin, text, hAlign, vAlign, hGap, vGap, color} =>
          if String.size text = 0 orelse not (Geom2d.isFinitePoint origin) then ()
          else
            let
              val sz = plothsizes ()
              val hUnit = Real.fromInt (#hunit sz)
              val vUnit = Real.fromInt (#vunit sz)
              val hGapDx =
                if hGap then (if hAlign = 0 then hUnit else ~hUnit) else 0.0
              (* Inside PString's local 1 -1 scale, +Y points upward. *)
              val vBase =
                case vAlign of
                  0 => 0.0
                | 2 => ~8.5
                | _ => ~3.5
              val vGapDy =
                if vGap then (if vAlign = 0 then vUnit else ~vUnit) else 0.0
              val hShift =
                case hAlign of
                  0 => ""
                | 2 => "dup stringwidth pop neg 0 rmoveto "
                | _ => "dup stringwidth pop -0.5 mul 0 rmoveto "
            in
              CharBuf.pushString (buf, "gsave\n");
              CharBuf.pushString (buf, psColor color);
              CharBuf.pushString (buf, "/Helvetica findfont 10.5 scalefont setfont\n");
              CharBuf.pushString (buf, psReal (#x origin) ^ " " ^ psReal (#y origin) ^ " translate 1 -1 scale\n");
              CharBuf.pushString (buf,
                psReal hGapDx ^ " " ^ psReal (vBase + vGapDy) ^ " moveto "
                ^ psEscapeStr text ^ " " ^ hShift ^ "show\n");
              CharBuf.pushString (buf, "grestore\n")
            end
      | PClip {box, ops} => (
          CharBuf.pushString (buf, "gsave\n");
          emitContoursPs (buf, true, DrawPath.rect box);
          CharBuf.pushString (buf, "clip\n");
          List.app (fn p => primToPs (buf, depth + 1, p)) ops;
          CharBuf.pushString (buf, "grestore\n")
        )
      | _ =>
          let
            val node = geomPrimToDraw opNode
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
      val bbW = safeBbInt totW
      val bbH = safeBbInt totH
      val buf = CharBuf.new 4096
      val () = CharBuf.pushString (buf,
        "%!PS-Adobe-3.0 EPSF-3.0\n"
        ^ "%%BoundingBox: 0 0 " ^ bbW ^ " " ^ bbH ^ "\n"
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
        List.app (fn p => primToPs (buf, 0, p)) (List.rev (#opsRev win));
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
    | FmtPng => Png.encode (DrawRaster.rasterize pngRasterOptions sc)
    | FmtPdf => PdfDraw.fromDrawBytes (FontBook.default (), PdfDraw.defaultOptions) sc

  fun plotexport (fmt : format, cv : canvas, placements : (int * real * real) list, flags : int) : Word8Vector.vector =
    case fmt of
      FmtPs => Byte.stringToBytes (psdraw (cv, placements, flags))
    | _ => exportScene (fmt, plotdraw (cv, placements, flags))

  (* ---- High-level function & data curve helpers ---- *)

  fun probeArity (oper : string, ctx : PariGen.ctx, f : PariGen.gen -> PariGen.gen,
                  a : real, b : real, isParametric : bool, isComplex : bool) : bool * int =
    let
      val fracs = [0.5, 0.37, 0.63, 0.21, 0.79, 0.11, 0.89, 0.05, 0.95, 0.0, 1.0]
      fun hasValidCurveElem (vec : PariGen.gen vector) : bool =
        let
          val len = Vector.length vec
          fun anyReal i =
            if i >= len then false
            else Option.isSome (genToRealOpt (ctx, Vector.sub (vec, i))) orelse anyReal (i + 1)
          fun anyComplex i =
            if i >= len then false
            else Option.isSome (genToComplexOpt (ctx, Vector.sub (vec, i))) orelse anyComplex (i + 1)
          fun anyPair i =
            if i + 1 >= len then false
            else
              (Option.isSome (genToRealOpt (ctx, Vector.sub (vec, i)))
               andalso Option.isSome (genToRealOpt (ctx, Vector.sub (vec, i + 1))))
              orelse anyPair (i + 2)
        in
          if isComplex then anyComplex 0
          else if isParametric then anyPair 0
          else anyReal 0
        end
      fun tryProbe [] =
            MathError.raiseError (MathError.Domain, oper, "function yielded no valid values on domain")
        | tryProbe (fr :: rest) =
            let
              val x = lerpSafe (a, b, fr)
              val resOpt = (SOME (f (realToGen x))) handle _ => NONE
            in
              case resOpt of
                NONE => tryProbe rest
              | SOME res =>
                  (case extractVecElementsBounded (oper, 2 * maxCurves, res) of
                     SOME vec =>
                       let val len = Vector.length vec
                       in
                         if isComplex then
                           if len < 1 then
                             MathError.raiseError (MathError.Domain, oper,
                               "function returned empty vector")
                           else if len > maxCurves then
                             MathError.raiseError (MathError.Budget, oper,
                               "curve count exceeds budget")
                           else if hasValidCurveElem vec then (true, len)
                           else tryProbe rest
                         else if isParametric then
                           if len >= 2 andalso len mod 2 = 0 then
                             let val nc = len div 2
                             in
                               if nc > maxCurves then
                                 MathError.raiseError (MathError.Budget, oper,
                                   "curve count exceeds budget")
                               else if hasValidCurveElem vec then (true, nc)
                               else tryProbe rest
                             end
                           else MathError.raiseError (MathError.Domain, oper,
                                  "parametric function must return [x, y] vector of even length")
                         else
                           if len < 1 then
                             MathError.raiseError (MathError.Domain, oper,
                               "function returned empty vector")
                           else if len > maxCurves then
                             MathError.raiseError (MathError.Budget, oper,
                               "curve count exceeds budget")
                           else if hasValidCurveElem vec then (true, len)
                           else tryProbe rest
                       end
                   | NONE =>
                       if isComplex then
                         (case genToComplexOpt (ctx, res) of
                            SOME _ => (false, 1)
                          | NONE => tryProbe rest)
                       else if isParametric then
                         MathError.raiseError (MathError.Domain, oper,
                           "parametric function must return [x, y] vector")
                       else
                         (case genToRealOpt (ctx, res) of
                            SOME _ => (false, 1)
                          | NONE => tryProbe rest))
            end
    in
      tryProbe fracs
    end

  fun evalScalarCurve (ctx : PariGen.ctx, f : PariGen.gen -> PariGen.gen,
                       isVec : bool, idx : int) (x : real) : real =
    (let
       val res = f (realToGen x)
     in
       if not isVec then
         case genToRealOpt (ctx, res) of
           SOME y => y
         | NONE => nan
       else
         case extractVecElementsClipped (idx + 1, res) of
           SOME v =>
             if idx < Vector.length v then
               Option.getOpt (genToRealOpt (ctx, Vector.sub (v, idx)), nan)
             else nan
         | NONE => nan
     end)
    handle _ => nan

  fun evalParametricCurve (ctx : PariGen.ctx, f : PariGen.gen -> PariGen.gen,
                           idx : int) (t : real) : real * real =
    (let
       val res = f (realToGen t)
     in
       case extractVecElementsClipped (2 * idx + 2, res) of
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
     end)
    handle _ => (nan, nan)

  fun evalComplexCurve (ctx : PariGen.ctx, f : PariGen.gen -> PariGen.gen,
                        isVec : bool, idx : int) (t : real) : real * real =
    (let
       val res = f (realToGen t)
     in
       if not isVec then
         Option.getOpt (genToComplexOpt (ctx, res), (nan, nan))
       else
         case extractVecElementsClipped (idx + 1, res) of
           SOME v =>
             if idx < Vector.length v then
               Option.getOpt (genToComplexOpt (ctx, Vector.sub (v, idx)), (nan, nan))
             else (nan, nan)
         | NONE => (nan, nan)
     end)
    handle _ => (nan, nan)

  fun sampleUniform1dList (a : real, b : real, n : int, fnY : real -> real) : (real * real) list =
    let
      val count = Int.max (2, n)
      val denom = Real.fromInt (count - 1)
    in
      List.tabulate (count, fn i =>
        let val x = lerpSafe (a, b, Real.fromInt i / denom)
        in (x, fnY x) end)
    end

  fun sampleUniformParamList (a : real, b : real, n : int, fnXY : real -> real * real) : (real * real) list =
    let
      val count = Int.max (2, n)
      val denom = Real.fromInt (count - 1)
    in
      List.tabulate (count, fn i =>
        let val t = lerpSafe (a, b, Real.fromInt i / denom)
        in fnXY t end)
    end

  (* Detect vertical asymptotes / poles between adjacent uniform 1D samples using
     an IQR scale test plus midpoint divergence check, inserting a NaN break so
     polylines never draw vertical walls across singularities. *)
  fun breakPoles1d (fnY : real -> real, pts : (real * real) list) : (real * real) list =
    let
      val finiteYs =
        List.foldl (fn ((_, y), acc) => if Real.isFinite y then y :: acc else acc) [] pts
      val arr = Array.fromList finiteYs
      val n = Array.length arr
    in
      if n < 4 then pts
      else
        let
          val () = ArraySort.sortInPlace Real.compare arr
          val q25 = Array.sub (arr, n div 4)
          val med = Array.sub (arr, n div 2)
          val q75 = Array.sub (arr, (3 * n) div 4)
          val iqr = q75 - q25
          val scale =
            if Real.isFinite iqr andalso iqr > 0.0 then iqr
            else
              let val span = Array.sub (arr, n - 1) - Array.sub (arr, 0)
              in if Real.isFinite span andalso span > 0.0 then span else 1.0 end
          fun isPoleBetween (x0 : real, y0 : real, x1 : real, y1 : real) : bool =
            if not (Real.isFinite y0) orelse not (Real.isFinite y1) then false
            else
              let
                val jump = Real.abs (y1 - y0)
                val bigJump = (not (Real.isFinite jump)) orelse jump > 4.0 * scale
                val d0 = Real.abs (y0 - med)
                val d1 = Real.abs (y1 - med)
                val bothFar =
                  ((not (Real.isFinite d0)) orelse d0 > 10.0 * scale)
                  andalso ((not (Real.isFinite d1)) orelse d1 > 10.0 * scale)
                  andalso ((y0 > med andalso y1 > med) orelse (y0 < med andalso y1 < med))
              in
                if not bigJump andalso not bothFar then false
                else
                  let
                    val xm = midpointSafe (x0, x1)
                    val ym = fnY xm
                    val lo = Real.min (y0, y1)
                    val hi = Real.max (y0, y1)
                  in
                    if not (Real.isFinite ym) then true
                    else if bigJump then
                      let val margin = if Real.isFinite jump then 0.05 * jump else 0.0
                      in ym < lo - margin orelse ym > hi + margin end
                    else
                      let val dev = Real.min (d0, d1)
                      in
                        if not (Real.isFinite dev) then true
                        else if y0 > med then ym > hi + 0.25 * dev
                        else ym < lo - 0.25 * dev
                      end
                  end
              end
          fun walk ([], acc) = List.rev acc
            | walk ([p], acc) = List.rev (p :: acc)
            | walk ((p0 as (x0, y0)) :: (rest as ((x1, y1) :: _)), acc) =
                if isPoleBetween (x0, y0, x1, y1) then
                  walk (rest, (midpointSafe (x0, x1), nan) :: p0 :: acc)
                else
                  walk (rest, p0 :: acc)
        in
          walk (pts, [])
        end
    end

  (* Robust quantile outlier detector matching PlotSample.estimateFunYRange:
     returns SOME (lo, hi) only when pole spikes blow up fullSpan > 12 * iqr. *)
  fun robustPoleRangeOpt (vals : real list) : (real * real) option =
    let
      val arr = Array.fromList vals
      val n = Array.length arr
    in
      if n < 16 then NONE
      else
        let
          val () = ArraySort.sortInPlace Real.compare arr
          val loAll = Array.sub (arr, 0)
          val q05 = Array.sub (arr, n div 20)
          val q25 = Array.sub (arr, n div 4)
          val q75 = Array.sub (arr, (3 * n) div 4)
          val q95 = Array.sub (arr, Int.min (n - 1, (19 * n) div 20))
          val hiAll = Array.sub (arr, n - 1)
          val iqr = Real.max (q75 - q25, q95 - q05)
          val fullSpan = hiAll - loAll
        in
          if Real.isFinite iqr andalso iqr > 0.0
             andalso (not (Real.isFinite fullSpan) orelse fullSpan > 12.0 * iqr) then
            let
              val pad = Real.max (0.1 * (q95 - q05), 0.5 * (q75 - q25))
              val loR = Real.max (loAll, q05 - pad)
              val hiR = Real.min (hiAll, q95 + pad)
            in
              if Real.isFinite loR andalso Real.isFinite hiR andalso loR < hiR then
                SOME (loR, hiR)
              else NONE
            end
          else NONE
        end
    end

  fun joinRunsWithNan (runs : (real * real) list list) : (real * real) vector =
    let
      fun go ([], accRev) = Vector.fromList (List.rev accRev)
        | go ([r], accRev) = Vector.fromList (List.rev (List.foldl (fn (p, a) => p :: a) accRev r))
        | go (r :: rest, accRev) =
            let val acc1 = List.foldl (fn (p, a) => p :: a) accRev r
            in go (rest, (nan, nan) :: acc1) end
    in
      go (runs, [])
    end

  fun splitFiniteRunsList (pts : (real * real) list) : (real * real) list list =
    let
      fun step ([], cur, acc) =
            let val acc' = if List.null cur then acc else List.rev cur :: acc
            in List.rev acc' end
        | step ((x, y) :: rest, cur, acc) =
            if Real.isFinite x andalso Real.isFinite y then
              step (rest, (x, y) :: cur, acc)
            else
              let val acc' = if List.null cur then acc else List.rev cur :: acc
              in step (rest, [], acc') end
    in
      step (pts, [], [])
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
      val noMinMax = hasFlag (flags, flagNoMinMax)
      val baseTheme = PlotTheme.classic
      val theme : PlotTheme.t = {
        base = #base baseTheme,
        widthPt = Real.fromInt (#width sz),
        heightPt = Real.fromInt (#height sz),
        panelBackground = #panelBackground baseTheme,
        gridColor = #gridColor baseTheme,
        minorGridColor = #minorGridColor baseTheme,
        showMajorGrid = if noFrame then false else #showMajorGrid baseTheme,
        showMinorGrid = if noFrame then false else #showMinorGrid baseTheme,
        showTopRightSpines = not noFrame,
        axisLabelSizePt = #axisLabelSizePt baseTheme,
        tickLabelSizePt = #tickLabelSizePt baseTheme,
        legendSizePt = #legendSizePt baseTheme,
        lineWidthPt = #lineWidthPt baseTheme
      }
      val p1 = Plot.withTheme theme basePlot
      val p2 = Plot.withSizePt (Real.fromInt (#width sz), Real.fromInt (#height sz)) p1
      val p3 = if noXAxis orelse noXTicks orelse noMinMax then Plot.withXTicks (SOME []) p2 else p2
      val p4 = if noYAxis orelse noYTicks orelse noMinMax then Plot.withYTicks (SOME []) p3 else p3
      val p5 = if sameTicks then Plot.withAspectEqual true p4 else p4
    in
      p5
    end

  (* ---- Adaptive sampling for rectwindows & recursive scatter ---- *)

  fun adaptiveSample1d (a : real, b : real, yFn : real -> real,
                        nInit : int, maxPts : int) : (real * real) list =
    let
      val probeN = 32
      val ySpanGuess =
        let
          fun collect (i, hasAny, lo, hi) =
            if i > probeN then (hasAny, lo, hi)
            else
              let
                val x = lerpSafe (a, b, Real.fromInt i / Real.fromInt probeN)
                val y = yFn x
              in
                if Real.isFinite y then
                  if not hasAny then collect (i + 1, true, y, y)
                  else collect (i + 1, true, Real.min (lo, y), Real.max (hi, y))
                else collect (i + 1, hasAny, lo, hi)
              end
          val (hasAny, lo, hi) = collect (0, false, 0.0, 0.0)
        in
          if not hasAny then 1.0
          else
            let val d = hi - lo
            in
              if Real.isFinite d then Real.max (1.0e~6, d)
              else Real.max (1.0e~6, 0.5 * hi - 0.5 * lo)
            end
        end
      val tolY = 0.005 * ySpanGuess
      val budget = ref maxPts
      fun subdiv (depth : int, x0 : real, y0 : real, x1 : real, y1 : real, acc : (real * real) list) =
        if depth >= 8 orelse !budget <= 0 then (x1, y1) :: acc
        else
          let
            val xm = midpointSafe (x0, x1)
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
              else if not (Real.isFinite ym) then
                (x1, y1) :: (xm, nan) :: acc
              else
                (x1, y1) :: acc
            else
              let
                val midY = midpointSafe (y0, y1)
                val dev = Real.abs (ym - midY)
              in
                if (not (Real.isFinite dev)) orelse dev > tolY then
                  let
                    val () = budget := !budget - 1
                    val acc1 = subdiv (depth + 1, x0, y0, xm, ym, acc)
                  in
                    subdiv (depth + 1, xm, ym, x1, y1, acc1)
                  end
                else
                  (x1, y1) :: acc
              end
          end
      val segs = Int.max (4, Int.min (nInit, maxPts))
      val denom = Real.fromInt segs
      fun walkSeg (i, prevX, prevY, acc) =
        if i > segs then List.rev acc
        else
          let
            val nx = lerpSafe (a, b, Real.fromInt i / denom)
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
          fun collect (i, hasAny, xlo, xhi, ylo, yhi) =
            if i > probeN then (hasAny, xlo, xhi, ylo, yhi)
            else
              let
                val t = lerpSafe (a, b, Real.fromInt i / Real.fromInt probeN)
                val (x, y) = xyFn t
              in
                if Real.isFinite x andalso Real.isFinite y then
                  if not hasAny then collect (i + 1, true, x, x, y, y)
                  else collect (i + 1, true, Real.min (xlo, x), Real.max (xhi, x),
                                Real.min (ylo, y), Real.max (yhi, y))
                else collect (i + 1, hasAny, xlo, xhi, ylo, yhi)
              end
          fun safeSpan (lo, hi) =
            let val d = hi - lo
            in
              if Real.isFinite d then Real.max (1.0e~6, d)
              else Real.max (1.0e~6, 0.5 * hi - 0.5 * lo)
            end
          val (hasAny, xlo, xhi, ylo, yhi) = collect (0, false, 0.0, 0.0, 0.0, 0.0)
        in
          if not hasAny then (1.0, 1.0)
          else (safeSpan (xlo, xhi), safeSpan (ylo, yhi))
        end
      val tolX = 0.005 * xSpan
      val tolY = 0.005 * ySpan
      val budget = ref maxPts
      fun subdiv (depth : int, t0 : real, p0 : real * real, t1 : real, p1 : real * real, acc : (real * real) list) =
        if depth >= 8 orelse !budget <= 0 then p1 :: acc
        else
          let
            val tm = midpointSafe (t0, t1)
            val pm = xyFn tm
            val (x0, y0) = p0
            val (x1, y1) = p1
            val (xm, ym) = pm
            val fin0 = Real.isFinite x0 andalso Real.isFinite y0
            val fin1 = Real.isFinite x1 andalso Real.isFinite y1
            val finM = Real.isFinite xm andalso Real.isFinite ym
          in
            if not fin0 orelse not fin1 orelse not finM then
              if depth < 3 then
                let
                  val () = budget := !budget - 1
                  val acc1 = subdiv (depth + 1, t0, p0, tm, pm, acc)
                in
                  subdiv (depth + 1, tm, pm, t1, p1, acc1)
                end
              else if not finM then
                p1 :: (nan, nan) :: acc
              else
                p1 :: acc
            else
              let
                val devX = Real.abs (xm - midpointSafe (x0, x1))
                val devY = Real.abs (ym - midpointSafe (y0, y1))
              in
                if (not (Real.isFinite devX)) orelse devX > tolX
                   orelse (not (Real.isFinite devY)) orelse devY > tolY then
                  let
                    val () = budget := !budget - 1
                    val acc1 = subdiv (depth + 1, t0, p0, tm, pm, acc)
                  in
                    subdiv (depth + 1, tm, pm, t1, p1, acc1)
                  end
                else
                  p1 :: acc
              end
          end
      val segs = Int.max (4, Int.min (nInit, maxPts))
      val denom = Real.fromInt segs
      fun walkSeg (i, prevT, prevP, acc) =
        if i > segs then List.rev acc
        else
          let
            val nt = lerpSafe (a, b, Real.fromInt i / denom)
            val np = xyFn nt
            val acc' = subdiv (0, prevT, prevP, nt, np, acc)
          in
            walkSeg (i + 1, nt, np, acc')
          end
      val pStart = xyFn a
    in
      walkSeg (1, a, pStart, [pStart])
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
        else if w > maxAsciiWidth orelse h > maxAsciiHeight then
          MathError.raiseError (MathError.Budget, oper, "ASCII plot dimensions exceed budget")
        else
          checkProductCap (oper, w, h, maxAsciiCells, "ASCII plot cell count exceeds budget")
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
            if w = 1 then midpointSafe (aR, bR)
            else lerpSafe (aR, bR, Real.fromInt i / Real.fromInt (w - 1))
          val resOpt = (SOME (f (realToGen x))) handle _ => NONE
        in
          case resOpt of
            NONE => []
          | SOME g =>
              (case extractVecElementsClipped (maxCurves, g) of
                 SOME v =>
                   List.tabulate (Vector.length v, fn k =>
                     genToRealOpt (ctx, Vector.sub (v, k)))
               | NONE => [genToRealOpt (ctx, g)])
        end
      val cols = Vector.tabulate (w, evalCol)
      val (hasFinite, dMin, dMax) =
        Vector.foldl (fn (ys, st) =>
          List.foldl (fn (opt, (found, lo, hi)) =>
            case opt of
              NONE => (found, lo, hi)
            | SOME y =>
                if not found then (true, y, y)
                else (true, Real.min (lo, y), Real.max (hi, y))) st ys)
          (false, 0.0, 0.0) cols
      val _ =
        if not hasFinite andalso not (Option.isSome yMinOpt andalso Option.isSome yMaxOpt) then
          MathError.raiseError (MathError.Domain, oper, "function yielded no finite values")
        else ()
      val (rawMin, rawMax) = if hasFinite then (dMin, dMax) else (~1.0, 1.0)
      val yLo0 = Option.getOpt (yMinOpt, rawMin)
      val yHi0 = Option.getOpt (yMaxOpt, rawMax)
      val (yLo, yHi) =
        if yLo0 < yHi0 then (yLo0, yHi0)
        else if Option.isSome yMinOpt then padUpperOnly yLo0
        else if Option.isSome yMaxOpt then padLowerOnly yHi0
        else padDegenerateRange yLo0
      val grid = Array.tabulate (h, fn _ => CharArray.array (w, #" "))
      fun setCell (r, c, ch) =
        if r >= 0 andalso r < h andalso c >= 0 andalso c < w then
          CharArray.update (Array.sub (grid, r), c, ch)
        else ()
      fun mapToIndex (frac : real, maxIdx : int) : int =
        if maxIdx <= 0 orelse not (Real.isFinite frac) then 0
        else
          let val clamped = Real.max (0.0, Real.min (1.0, frac))
          in Int.max (0, Int.min (maxIdx, Real.round (clamped * Real.fromInt maxIdx))) end
      val yAxisRow =
        if yLo <= 0.0 andalso 0.0 <= yHi then
          SOME (mapToIndex (safeFrac (0.0, yHi, yLo), h - 1))
        else NONE
      val xAxisCol =
        if aR <= 0.0 andalso 0.0 <= bR then
          SOME (mapToIndex (safeFrac (0.0, aR, bR), w - 1))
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
          fun plotCurve (_, []) = ()
            | plotCurve (k, yOpt :: rest) = (
                case yOpt of
                  NONE => ()
                | SOME y =>
                    if y >= yLo andalso y <= yHi then
                      let
                        val r = mapToIndex (safeFrac (y, yHi, yLo), h - 1)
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
        else if nPts > maxPlothPoints then
          MathError.raiseError (MathError.Budget, oper, "nPts exceeds sampling budget")
        else ()
      val isComplex = hasFlag (flags, flagComplex)
      val isParametric = hasFlag (flags, flagParametric)
      val is2dCurve = isComplex orelse isParametric
      val isRecursive = hasFlag (flags, flagRecursive)
      val noLines = hasFlag (flags, flagNoLines)
      val pointsToo = hasFlag (flags, flagPoints)
      val pointsOnly = noLines andalso not pointsToo
      val showPoints = noLines orelse pointsToo
      val useSplines = hasFlag (flags, flagSplines)
      val (isVec, nCurves) = probeArity (oper, ctx, f, aR, bR, isParametric, isComplex)
      val sampleCount =
        if nPts >= 2 then nPts
        else if nPts = 1 then 2
        else if useSplines then 64
        else 200
      val _ = checkProductCap (oper, nCurves, sampleCount, maxTotalSamples,
                               "total sample count exceeds budget")
      val sampledYsRef : real list ref = ref []
      fun recordYs (pts : (real * real) list) : unit =
        sampledYsRef :=
          List.foldl (fn ((_, y), acc) => if Real.isFinite y then y :: acc else acc)
            (!sampledYsRef) pts

      fun buildLayersForCurve (k : int) : Plot.layer2d list =
        if is2dCurve then
          let
            val pFn =
              if isComplex then evalComplexCurve (ctx, f, isVec, k)
              else evalParametricCurve (ctx, f, k)
          in
            if pointsOnly then
              let
                val pts =
                  if isRecursive then
                    adaptiveSampleParam (aR, bR, pFn, Int.min (64, sampleCount), Int.min (4096, maxTotalSamples div nCurves))
                  else sampleUniformParamList (aR, bR, sampleCount, pFn)
              in
                [Plot.scatter (Vector.fromList pts)]
              end
            else if useSplines then
              let
                val rawList =
                  if isRecursive then
                    adaptiveSampleParam (aR, bR, pFn, Int.min (64, sampleCount), Int.min (4096, maxTotalSamples div nCurves))
                  else sampleUniformParamList (aR, bR, sampleCount, pFn)
                val runs = List.map flattenCatmullPts (splitFiniteRunsList rawList)
                val joined = joinRunsWithNan runs
              in
                if Vector.length joined = 0 then
                  if showPoints then [Plot.scatter (Vector.fromList rawList)] else []
                else if showPoints then
                  [Plot.line joined,
                   Plot.withMarker (Plot.MarkerCircle, 2.5) (Plot.scatter (Vector.fromList rawList))]
                else
                  [Plot.line joined]
              end
            else if not isRecursive andalso nPts >= 2 then
              let
                val raw = Vector.fromList (sampleUniformParamList (aR, bR, nPts, pFn))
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
                           (Plot.scatter (Vector.fromList
                             (sampleUniformParamList (aR, bR, Int.max (16, Int.min (64, sampleCount)), pFn))))]
                else [base]
              end
          end
        else
          let
            val yFn = evalScalarCurve (ctx, f, isVec, k)
          in
            if pointsOnly then
              let
                val pts =
                  if isRecursive then
                    adaptiveSample1d (aR, bR, yFn, Int.min (64, sampleCount), Int.min (4096, maxTotalSamples div nCurves))
                  else sampleUniform1dList (aR, bR, sampleCount, yFn)
                val () = recordYs pts
              in
                [Plot.scatter (Vector.fromList pts)]
              end
            else if useSplines then
              let
                val rawList =
                  if isRecursive then
                    adaptiveSample1d (aR, bR, yFn, Int.min (64, sampleCount), Int.min (4096, maxTotalSamples div nCurves))
                  else sampleUniform1dList (aR, bR, sampleCount, yFn)
                val broken = breakPoles1d (yFn, rawList)
                val () = recordYs broken
                val runs = List.map flattenCatmullPts (splitFiniteRunsList broken)
                val joined = joinRunsWithNan runs
              in
                if Vector.length joined = 0 then
                  if showPoints then [Plot.scatter (Vector.fromList rawList)] else []
                else if showPoints then
                  [Plot.line joined,
                   Plot.withMarker (Plot.MarkerCircle, 2.5) (Plot.scatter (Vector.fromList rawList))]
                else
                  [Plot.line joined]
              end
            else if not isRecursive andalso nPts >= 2 then
              let
                val rawList = breakPoles1d (yFn, sampleUniform1dList (aR, bR, nPts, yFn))
                val () = recordYs rawList
                val lyr = Plot.line (Vector.fromList rawList)
              in
                [if showPoints then Plot.withMarker (Plot.MarkerCircle, 2.5) lyr else lyr]
              end
            else
              let
                val base = Plot.fun2dRange ((aR, bR), yFn)
              in
                if showPoints then
                  [base, Plot.withMarker (Plot.MarkerCircle, 2.2)
                           (Plot.scatter (Vector.fromList
                             (sampleUniform1dList (aR, bR, Int.max (16, Int.min (64, sampleCount)), yFn))))]
                else [base]
              end
          end

      val layers = List.concat (List.tabulate (nCurves, buildLayersForCurve))
      val baseP2d = applyPlotFlags (Plot.plot2d layers, flags)
      val p2d =
        if is2dCurve then baseP2d
        else
          case robustPoleRangeOpt (!sampledYsRef) of
            SOME (yLo, yHi) => Plot.withYLim (yLo, yHi) baseP2d
          | NONE => baseP2d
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

  (* Per PARI/GP plothraw: flags=0 plots points only; nonzero flags connect lines
     unless bit 64 (no_Lines) is set without bit 128 (Points_too). *)
  fun plothrawLayers (pts : (real * real) vector, flags : int) : Plot.layer2d list =
    let
      val noLines = hasFlag (flags, flagNoLines)
      val pointsToo = hasFlag (flags, flagPoints)
      val connectLines =
        if flags = 0 then false
        else (not noLines) orelse pointsToo
      val showPoints =
        if flags = 0 then true
        else noLines orelse pointsToo
      val useSplines = hasFlag (flags, flagSplines)
    in
      if not connectLines then
        [Plot.scatter pts]
      else if useSplines then
        let
          val runs = List.map flattenCatmullPts (splitFiniteRuns pts)
          val joined = joinRunsWithNan runs
        in
          if Vector.length joined = 0 then
            if showPoints then [Plot.scatter pts] else []
          else if showPoints then
            [Plot.line joined, Plot.withMarker (Plot.MarkerCircle, 2.8) (Plot.scatter pts)]
          else
            [Plot.line joined]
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

  (* ---- Rectwindow curve bounds, clipping, chrome & rendering ---- *)

  fun computeDataBounds (oper : string, robustY : bool,
                         curves : (real * real) list list) : real * real * real * real =
    let
      val (found, xmin0, xmax0, ymin0, ymax0, ysAcc) =
        List.foldl (fn (pts, st) =>
          List.foldl (fn ((x, y), (has, xlo, xhi, ylo, yhi, ys)) =>
            if Real.isFinite x andalso Real.isFinite y then
              let val ys' = if robustY then y :: ys else ys
              in
                if not has then (true, x, x, y, y, ys')
                else (true, Real.min (xlo, x), Real.max (xhi, x),
                      Real.min (ylo, y), Real.max (yhi, y), ys')
              end
            else (has, xlo, xhi, ylo, yhi, ys)) st pts)
          (false, 0.0, 0.0, 0.0, 0.0, []) curves
    in
      if not found then
        MathError.raiseError (MathError.Domain, oper, "no finite data points to plot")
      else
        let
          val (xmin, xmax) =
            if Real.== (xmin0, xmax0) then padDegenerateRange xmin0 else (xmin0, xmax0)
          val (yLoRaw, yHiRaw) =
            if robustY then
              case robustPoleRangeOpt ysAcc of
                SOME r => r
              | NONE => (ymin0, ymax0)
            else (ymin0, ymax0)
          val (ymin, ymax) =
            if Real.== (yLoRaw, yHiRaw) then padDegenerateRange yLoRaw else (yLoRaw, yHiRaw)
        in
          (xmin, xmax, ymin, ymax)
        end
    end

  (* Overflow-safe Liang-Barsky clipper in normalized [0, 1] x [0, 1] viewport space. *)
  fun clipUnitSeg (x0 : real, y0 : real, x1 : real, y1 : real)
                  : ((real * real) * (real * real)) option =
    if not (Real.isFinite x0 andalso Real.isFinite y0
            andalso Real.isFinite x1 andalso Real.isFinite y1) then
      NONE
    else
      let
        val dx0 = x1 - x0
        val dy0 = y1 - y0
        val (s, dx, dy) =
          if Real.isFinite dx0 andalso Real.isFinite dy0 then (1.0, dx0, dy0)
          else (0.5, 0.5 * x1 - 0.5 * x0, 0.5 * y1 - 0.5 * y0)
        fun clipEdge (p : real, q : real, t0 : real, t1 : real) : (real * real) option =
          if Real.== (p, 0.0) then
            if q < 0.0 then NONE else SOME (t0, t1)
          else
            let val r = q / p
            in
              if not (Real.isFinite r) then NONE
              else if p < 0.0 then
                if r > t1 then NONE
                else SOME (if r > t0 then r else t0, t1)
              else
                if r < t0 then NONE
                else SOME (t0, if r < t1 then r else t1)
            end
        fun at (t : real) : real * real =
          let
            val (ax, ay) =
              if Real.== (s, 1.0) then (x0 + t * dx, y0 + t * dy)
              else ((1.0 - t) * x0 + t * x1, (1.0 - t) * y0 + t * y1)
          in
            (Real.max (0.0, Real.min (1.0, ax)),
             Real.max (0.0, Real.min (1.0, ay)))
          end
      in
        case clipEdge (~dx, s * x0, 0.0, 1.0) of
          NONE => NONE
        | SOME (a0, b0) =>
            (case clipEdge (dx, s - s * x0, a0, b0) of
               NONE => NONE
             | SOME (a1, b1) =>
                 (case clipEdge (~dy, s * y0, a1, b1) of
                    NONE => NONE
                  | SOME (a2, b2) =>
                      (case clipEdge (dy, s - s * y0, a2, b2) of
                         NONE => NONE
                       | SOME (a3, b3) => SOME (at a3, at b3))))
      end

  fun clipRunToLocal (win : rectwin, run : (real * real) list) : Geom2d.point list list =
    let
      val winW = #width win
      val winH = #height win
      fun worldToUnit (x : real, y : real) : real * real =
        case #scale win of
          NONE => (x / winW, y / winH)
        | SOME {x1, x2, y1, y2} => (safeFrac (x, x1, x2), safeFrac (y, y2, y1))
      fun unitToPt (u : real, v : real) : Geom2d.point =
        Geom2d.pt (u * winW, v * winH)
      fun samePt (p : Geom2d.point, q : Geom2d.point) : bool =
        Real.abs (#x p - #x q) <= 1.0e~6 andalso Real.abs (#y p - #y q) <= 1.0e~6
      fun flush (curRev, acc) =
        case curRev of
          [] => acc
        | [_] => acc
        | _ => List.rev curRev :: acc
      fun walk ([], curRev, acc) = List.rev (flush (curRev, acc))
        | walk ([_], curRev, acc) = List.rev (flush (curRev, acc))
        | walk (p0 :: (rest as (p1 :: _)), curRev, acc) =
            let
              val (u0, v0) = worldToUnit p0
              val (u1, v1) = worldToUnit p1
            in
              case clipUnitSeg (u0, v0, u1, v1) of
                NONE => walk (rest, [], flush (curRev, acc))
              | SOME (c0, c1) =>
                  let
                    val q0 = unitToPt c0
                    val q1 = unitToPt c1
                  in
                    case curRev of
                      [] => walk (rest, [q1, q0], acc)
                    | lastQ :: _ =>
                        if samePt (lastQ, q0) then walk (rest, q1 :: curRev, acc)
                        else walk (rest, [q1, q0], flush (curRev, acc))
                  end
            end
    in
      case run of
        [] => []
      | [(x, y)] =>
          let val (u, v) = worldToUnit (x, y)
          in
            if Real.isFinite u andalso Real.isFinite v
               andalso u >= 0.0 andalso u <= 1.0 andalso v >= 0.0 andalso v <= 1.0 then
              [[unitToPt (u, v)]]
            else []
          end
      | _ => walk (run, [], [])
    end

  fun filterPointsToLocal (win : rectwin, run : (real * real) list) : Geom2d.point list =
    let
      val winW = #width win
      val winH = #height win
      fun worldToUnit (x : real, y : real) : real * real =
        case #scale win of
          NONE => (x / winW, y / winH)
        | SOME {x1, x2, y1, y2} => (safeFrac (x, x1, x2), safeFrac (y, y2, y1))
      fun step ((x, y), acc) =
        let val (u, v) = worldToUnit (x, y)
        in
          if Real.isFinite u andalso Real.isFinite v
             andalso u >= 0.0 andalso u <= 1.0 andalso v >= 0.0 andalso v <= 1.0 then
            Geom2d.pt (u * winW, v * winH) :: acc
          else acc
        end
    in
      List.rev (List.foldl step [] run)
    end

  fun drawRectwinChrome (cv : canvas, w : int, xmin : real, xmax : real,
                         ymin : real, ymax : real, flags : int) : canvas =
    let
      val noXAxis = hasFlag (flags, flagNoXAxis)
      val noYAxis = hasFlag (flags, flagNoYAxis)
      val noFrame = hasFlag (flags, flagNoFrame)
      val noXTicks = hasFlag (flags, flagNoXTicks)
      val noYTicks = hasFlag (flags, flagNoYTicks)
      val xLo = Real.min (xmin, xmax)
      val xHi = Real.max (xmin, xmax)
      val yLo = Real.min (ymin, ymax)
      val yHi = Real.max (ymin, ymax)
      val cv0 = plotcolor (cv, w, 1)
      val cv1 =
        if not noFrame then
          let
            val c1 = plotlinetype (cv0, w, ~2)
          in
            plotlines (c1, w,
              Vector.fromList [xLo, xHi, xHi, xLo],
              Vector.fromList [yLo, yLo, yHi, yHi], true)
          end
        else cv0
      val cv2 =
        if not noXAxis andalso yLo <= 0.0 andalso 0.0 <= yHi then
          let val c1 = plotlinetype (cv1, w, ~1)
          in plotlines (c1, w, Vector.fromList [xLo, xHi], Vector.fromList [0.0, 0.0], false) end
        else cv1
      val cv3 =
        if not noYAxis andalso xLo <= 0.0 andalso 0.0 <= xHi then
          let val c1 = plotlinetype (cv2, w, ~1)
          in plotlines (c1, w, Vector.fromList [0.0, 0.0], Vector.fromList [yLo, yHi], false) end
        else cv2
      val cv4 =
        if not noXTicks andalso not noFrame then
          let
            val yTickEnd = lerpSafe (yLo, yHi, 0.02)
            val c1 = plotlinetype (cv3, w, ~1)
            fun addTicks (i, acc) =
              if i > 4 then acc
              else
                let
                  val tx = lerpSafe (xLo, xHi, Real.fromInt i / 4.0)
                  val a1 = plotlines (acc, w, Vector.fromList [tx, tx], Vector.fromList [yLo, yTickEnd], false)
                in
                  addTicks (i + 1, a1)
                end
          in
            addTicks (0, c1)
          end
        else cv3
      val cv5 =
        if not noYTicks andalso not noFrame then
          let
            val xTickEnd = lerpSafe (xLo, xHi, 0.015)
            val c1 = plotlinetype (cv4, w, ~1)
            fun addTicks (i, acc) =
              if i > 4 then acc
              else
                let
                  val ty = lerpSafe (yLo, yHi, Real.fromInt i / 4.0)
                  val a1 = plotlines (acc, w, Vector.fromList [xLo, xTickEnd], Vector.fromList [ty, ty], false)
                in
                  addTicks (i + 1, a1)
                end
          in
            addTicks (0, c1)
          end
        else cv4
    in
      cv5
    end

  fun drawCurvesIntoRectwin (oper : string, cv : canvas, w : int, curves : (real * real) list list,
                             connectLines : bool, showPoints : bool, useSplines : bool) : canvas =
    let
      fun oneCurve (idx : int, pts : (real * real) list, accCv : canvas) : canvas =
        let
          val colIdx = 2 + (idx mod 6)
          val col = paletteColor (oper, colIdx)
          val runs = splitFiniteRunsList pts
          val win0 = lookupWin (oper, accCv, w)
          val win1 =
            if not connectLines then win0
            else
              List.foldl (fn (run, wAcc) =>
                let
                  val ptsRun = if useSplines then flattenCatmullPts run else run
                  val clippedPieces = clipRunToLocal (wAcc, ptsRun)
                in
                  List.foldl (fn (piece, wP) =>
                    case piece of
                      [] => wP
                    | [_] =>
                        appendPrim (oper, wP, PPoints {
                          pts = piece, color = col, ptType = #pointType wP, ptSize = #pointSize wP
                        }, 1)
                    | _ =>
                        appendPrim (oper, wP, PPolyline {
                          pts = piece, closed = false, color = col, lineType = 0
                        }, List.length piece)) wAcc clippedPieces
                end) win0 runs
          val win2 =
            if not showPoints then win1
            else
              List.foldl (fn (run, wAcc) =>
                let val localPts = filterPointsToLocal (wAcc, run)
                in
                  if List.null localPts then wAcc
                  else
                    appendPrim (oper, wAcc, PPoints {
                      pts = localPts, color = col, ptType = #pointType wAcc, ptSize = #pointSize wAcc
                    }, List.length localPts)
                end) win1 runs
        in
          withWin (accCv, w, win2)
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
        else if nPts > maxPlothPoints then
          MathError.raiseError (MathError.Budget, oper, "nPts exceeds sampling budget")
        else ()
      val isComplex = hasFlag (flags, flagComplex)
      val isParametric = hasFlag (flags, flagParametric)
      val is2dCurve = isComplex orelse isParametric
      val isRecursive = hasFlag (flags, flagRecursive)
      val noRescale = hasFlag (flags, flagNoRescale)
      val noLines = hasFlag (flags, flagNoLines)
      val pointsToo = hasFlag (flags, flagPoints)
      val connectLines = (not noLines) orelse pointsToo
      val showPoints = noLines orelse pointsToo
      val useSplines = hasFlag (flags, flagSplines)
      val (isVec, nCurves) = probeArity (oper, ctx, f, aR, bR, isParametric, isComplex)
      val effCount = if nPts >= 2 then nPts else if nPts = 1 then 2 else 64
      val _ = checkProductCap (oper, nCurves, effCount, maxTotalSamples,
                               "total sample count exceeds budget")
      val perCurveBudget = Int.max (64, Int.min (4096, maxTotalSamples div nCurves))

      val curves = List.tabulate (nCurves, fn k =>
        if is2dCurve then
          let
            val pFn =
              if isComplex then evalComplexCurve (ctx, f, isVec, k)
              else evalParametricCurve (ctx, f, k)
          in
            if isRecursive orelse nPts = 0 then
              adaptiveSampleParam (aR, bR, pFn, Int.min (256, effCount), perCurveBudget)
            else
              sampleUniformParamList (aR, bR, effCount, pFn)
          end
        else
          let
            val yFn = evalScalarCurve (ctx, f, isVec, k)
            val raw =
              if isRecursive orelse nPts = 0 then
                adaptiveSample1d (aR, bR, yFn, Int.min (256, effCount), perCurveBudget)
              else
                sampleUniform1dList (aR, bR, effCount, yFn)
          in
            breakPoles1d (yFn, raw)
          end)

      val (xmin, xmax, ymin, ymax) = computeDataBounds (oper, not is2dCurve, curves)
      val (cvScaled, bxMin, bxMax, byMin, byMax) =
        if noRescale then
          case #scale win0 of
            SOME s => (cv, #x1 s, #x2 s, #y1 s, #y2 s)
          | NONE => (plotscale (cv, w, xmin, xmax, ymin, ymax), xmin, xmax, ymin, ymax)
        else
          (plotscale (cv, w, xmin, xmax, ymin, ymax), xmin, xmax, ymin, ymax)
      val cvChrome = drawRectwinChrome (cvScaled, w, bxMin, bxMax, byMin, byMax, flags)
      val cvDone = drawCurvesIntoRectwin (oper, cvChrome, w, curves, connectLines, showPoints, useSplines)
      val cvRestored = plotcolor (plotlinetype (cvDone, w, #lineType win0), w, #colorIdx win0)
    in
      (cvRestored, {xmin = bxMin, xmax = bxMax, ymin = byMin, ymax = byMax})
    end

  fun unpackRawData (oper : string, ctx : PariGen.ctx, data : PariGen.gen, flags : int)
                    : (real * real) list list =
    let
      val isComplex = hasFlag (flags, flagComplex)
      val isParametric = hasFlag (flags, flagParametric)
    in
      case data of
        PariGen.GMat rows =>
          let val nr = Vector.length rows
          in
            if nr = 0 then MathError.raiseError (MathError.Domain, oper, "empty matrix data")
            else if nr = 2 then
              let
                val r0 = Vector.sub (rows, 0)
                val r1 = Vector.sub (rows, 1)
                val nc = Vector.length r0
              in
                if nc <> Vector.length r1 orelse nc = 0 then
                  MathError.raiseError (MathError.Domain, oper, "mismatched matrix row lengths")
                else if nc > maxDataPoints then
                  MathError.raiseError (MathError.Budget, oper, "matrix column count exceeds point budget")
                else
                  [List.tabulate (nc, fn i =>
                    (genToFiniteReal (oper, ctx, Vector.sub (r0, i)),
                     genToFiniteReal (oper, ctx, Vector.sub (r1, i))))]
              end
            else if nr > maxDataPoints then
              MathError.raiseError (MathError.Budget, oper, "matrix row count exceeds point budget")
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
          (case extractVecElementsBounded (oper, maxDataPoints, data) of
             NONE => MathError.raiseError (MathError.Domain, oper, "expected vector or matrix data")
           | SOME v =>
               let val n = Vector.length v
               in
                 if n = 0 then
                   MathError.raiseError (MathError.Domain, oper, "empty data vector")
                 else if Vector.all isVectorGen v then
                   if isComplex then
                     if n > maxCurves then
                       MathError.raiseError (MathError.Budget, oper, "curve count exceeds budget")
                     else
                       let
                         val totRef = ref 0
                       in
                         List.tabulate (n, fn k =>
                           let
                             val zv = genToComplexVec (oper, ctx, Vector.sub (v, k))
                             val len = Vector.length zv
                             val () =
                               if len = 0 then
                                 MathError.raiseError (MathError.Domain, oper, "empty curve vector")
                               else ()
                             val () = totRef := !totRef + len
                             val () =
                               if !totRef > maxDataPoints then
                                 MathError.raiseError (MathError.Budget, oper, "total raw points exceed budget")
                               else ()
                           in
                             List.tabulate (len, fn i => Vector.sub (zv, i))
                           end)
                       end
                   else if isParametric then
                     if n mod 2 <> 0 then
                       MathError.raiseError (MathError.Domain, oper, "expected [xs, ys] vector pairs")
                     else if n div 2 > maxCurves then
                       MathError.raiseError (MathError.Budget, oper, "curve count exceeds budget")
                     else
                       let
                         val totRef = ref 0
                       in
                         List.tabulate (n div 2, fn k =>
                           let
                             val xv = genToRealVec (oper, ctx, Vector.sub (v, 2 * k))
                             val yv = genToRealVec (oper, ctx, Vector.sub (v, 2 * k + 1))
                             val lx = Vector.length xv
                             val ly = Vector.length yv
                             val () =
                               if lx <> ly orelse lx = 0 then
                                 MathError.raiseError (MathError.Domain, oper, "mismatched xs and ys lengths")
                               else ()
                             val () = totRef := !totRef + lx
                             val () =
                               if !totRef > maxDataPoints then
                                 MathError.raiseError (MathError.Budget, oper, "total raw points exceed budget")
                               else ()
                           in
                             List.tabulate (lx, fn i => (Vector.sub (xv, i), Vector.sub (yv, i)))
                           end)
                       end
                   else
                     (* Non-parametric PARI/GP convention: [X, Y1, Y2, ..., Yk] *)
                     if n < 2 then
                       MathError.raiseError (MathError.Domain, oper, "expected [xs, ys, ...] coordinate vectors")
                     else if n - 1 > maxCurves then
                       MathError.raiseError (MathError.Budget, oper, "curve count exceeds budget")
                     else
                       let
                         val xv = genToRealVec (oper, ctx, Vector.sub (v, 0))
                         val lx = Vector.length xv
                         val () =
                           if lx = 0 then
                             MathError.raiseError (MathError.Domain, oper, "empty x coordinate vector")
                           else ()
                         val () = checkProductCap (oper, n - 1, lx, maxDataPoints,
                                                   "total raw points exceed budget")
                       in
                         List.tabulate (n - 1, fn k =>
                           let
                             val yv = genToRealVec (oper, ctx, Vector.sub (v, k + 1))
                           in
                             if Vector.length yv <> lx then
                               MathError.raiseError (MathError.Domain, oper, "mismatched xs and ys lengths")
                             else
                               List.tabulate (lx, fn i => (Vector.sub (xv, i), Vector.sub (yv, i)))
                           end)
                       end
                 else if isComplex then
                   let val zv = genToComplexVec (oper, ctx, data)
                   in [List.tabulate (Vector.length zv, fn i => Vector.sub (zv, i))] end
                 else
                   [List.tabulate (n, fn i =>
                     (Real.fromInt i, genToFiniteReal (oper, ctx, Vector.sub (v, i))))]
               end)
    end

  fun plotrecthraw (ctx : PariGen.ctx)
                   (cv : canvas, w : int, data : PariGen.gen, flags : int) : canvas =
    let
      val oper = "PariPlot.plotrecthraw"
      val win0 = lookupWin (oper, cv, w)
      val curves = unpackRawData (oper, ctx, data, flags)
      val noRescale = hasFlag (flags, flagNoRescale)
      val noLines = hasFlag (flags, flagNoLines)
      val pointsToo = hasFlag (flags, flagPoints)
      val connectLines = (not noLines) orelse pointsToo
      val showPoints = noLines orelse pointsToo
      val useSplines = hasFlag (flags, flagSplines)
      val (xmin, xmax, ymin, ymax) = computeDataBounds (oper, false, curves)
      val (cvScaled, bxMin, bxMax, byMin, byMax) =
        if noRescale then
          case #scale win0 of
            SOME s => (cv, #x1 s, #x2 s, #y1 s, #y2 s)
          | NONE => (plotscale (cv, w, xmin, xmax, ymin, ymax), xmin, xmax, ymin, ymax)
        else
          (plotscale (cv, w, xmin, xmax, ymin, ymax), xmin, xmax, ymin, ymax)
      val cvChrome = drawRectwinChrome (cvScaled, w, bxMin, bxMax, byMin, byMax, flags)
      val cvDone = drawCurvesIntoRectwin (oper, cvChrome, w, curves, connectLines, showPoints, useSplines)
    in
      plotcolor (plotlinetype (cvDone, w, #lineType win0), w, #colorIdx win0)
    end
end
