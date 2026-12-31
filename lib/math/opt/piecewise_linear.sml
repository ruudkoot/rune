(* Immutable exact arbitrary-precision (`IntInf.int`) piecewise-linear functions.

   Implements: PIECEWISE_LINEAR *)
structure PiecewiseLinear :> PIECEWISE_LINEAR =
struct
  type segment = {
    startX : IntInf.int,
    endX : IntInf.int,
    startY : IntInf.int,
    slope : IntInf.int
  }

  type t = segment vector

  val z0 : IntInf.int = IntInf.fromInt 0

  val empty : t = Vector.fromList []

  fun isPoint (s : segment) : bool =
    #startX s = #endX s

  fun normalizeSeg (s as {startX, endX, startY, slope} : segment) : segment =
    if IntInf.> (startX, endX) then
      OptError.fail (OptError.InvalidModel, "PiecewiseLinear: segment startX exceeds endX")
    else if startX = endX then
      {startX = startX, endX = endX, startY = startY, slope = z0}
    else
      s

  fun evalSeg ({startX, startY, slope, ...} : segment, x : IntInf.int) : IntInf.int =
    IntInf.+ (startY, IntInf.* (slope, IntInf.- (x, startX)))

  fun endY (s : segment) : IntInf.int =
    evalSeg (s, #endX s)

  fun compareSeg (a : segment, b : segment) : order =
    case IntInf.compare (#startX a, #startX b) of
      EQUAL => IntInf.compare (#endX a, #endX b)
    | ord => ord

  (* Append a validated normalized segment `b` onto a reversed canonical accumulator
     whose head `a` satisfies `a.startX <= b.startX`. *)
  fun appendCanonical (b : segment, acc : segment list) : segment list =
    case acc of
      [] => [b]
    | a :: rest =>
        if IntInf.< (#endX a, #startX b) then
          b :: a :: rest
        else if #endX a = #startX b then
          let
            val ya = endY a
          in
            if ya <> #startY b then
              OptError.fail (OptError.InvalidModel,
                "PiecewiseLinear: overlapping segments disagree at shared endpoint")
            else if isPoint a then
              b :: rest
            else if isPoint b then
              a :: rest
            else if #slope a = #slope b then
              {startX = #startX a,
               endX = #endX b,
               startY = #startY a,
               slope = #slope a} :: rest
            else
              b :: a :: rest
          end
        else
          (* Strict overlap: `a.startX <= b.startX < a.endX`, so `a` is non-degenerate. *)
          let
            val yaAtB = evalSeg (a, #startX b)
          in
            if yaAtB <> #startY b then
              OptError.fail (OptError.InvalidModel,
                "PiecewiseLinear: overlapping segments disagree in value")
            else if isPoint b then
              a :: rest
            else if #slope a <> #slope b then
              OptError.fail (OptError.InvalidModel,
                "PiecewiseLinear: overlapping segments disagree in slope")
            else
              {startX = #startX a,
               endX = IntInf.max (#endX a, #endX b),
               startY = #startY a,
               slope = #slope a} :: rest
          end

  fun fromSegments (segs : segment list) : t =
    let
      val norm = List.map normalizeSeg segs
      val sorted = ListSort.sort compareSeg norm
      fun merge ([], acc) = Vector.fromList (List.rev acc)
        | merge (s :: rest, acc) = merge (rest, appendCanonical (s, acc))
    in
      merge (sorted, [])
    end

  fun fromPoints (pts : (IntInf.int * IntInf.int) list) : t =
    case pts of
      [] => empty
    | [(x, y)] =>
        Vector.fromList [{startX = x, endX = x, startY = y, slope = z0}]
    | (x0, y0) :: rest =>
        let
          fun go (_, _, [], acc) = Vector.fromList (List.rev acc)
            | go (prevX, prevY, (x, y) :: more, acc) =
                let
                  val dx = IntInf.- (x, prevX)
                  val () =
                    if IntInf.<= (dx, z0) then
                      OptError.fail (OptError.InvalidModel,
                        "PiecewiseLinear.fromPoints: x values must be strictly increasing")
                    else ()
                  val dy = IntInf.- (y, prevY)
                  val (q, r) = IntInf.quotRem (dy, dx)
                  val () =
                    if r <> z0 then
                      OptError.fail (OptError.InvalidModel,
                        "PiecewiseLinear.fromPoints: slope between knots is not an exact integer")
                    else ()
                  val seg = {startX = prevX, endX = x, startY = prevY, slope = q}
                in
                  go (x, y, more, appendCanonical (seg, acc))
                end
        in
          go (x0, y0, rest, [])
        end

  fun segments (f : t) : segment list =
    Vector.foldr (op ::) [] f

  (* Least index `i` in `[0, length f]` such that `f[i].startX > x`. *)
  fun upperBoundStart (f : t, x : IntInf.int) : int =
    let
      fun go (lo, hi) =
        if lo >= hi then lo
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            if IntInf.<= (#startX (Vector.sub (f, mid)), x) then
              go (mid + 1, hi)
            else
              go (lo, mid)
          end
    in
      go (0, Vector.length f)
    end

  fun findSegment (f : t, x : IntInf.int) : segment option =
    let
      val ub = upperBoundStart (f, x)
    in
      if ub = 0 then NONE
      else
        let
          val s = Vector.sub (f, ub - 1)
        in
          if IntInf.<= (x, #endX s) then SOME s else NONE
        end
    end

  fun inDomain (f : t, x : IntInf.int) : bool =
    case findSegment (f, x) of
      SOME _ => true
    | NONE => false

  fun eval (f : t, x : IntInf.int) : IntInf.int option =
    case findSegment (f, x) of
      SOME s => SOME (evalSeg (s, x))
    | NONE => NONE

  fun rangeBounds (f : t, lo : IntInf.int, hi : IntInf.int)
      : {minY : IntInf.int, maxY : IntInf.int} option =
    let
      val n = Vector.length f
    in
      if n = 0 orelse IntInf.> (lo, hi) then
        NONE
      else
        let
          val ub = upperBoundStart (f, lo)
          val startIdx = if ub > 0 then ub - 1 else 0
          fun scan (i, bounds) =
            if i >= n then bounds
            else
              let
                val s = Vector.sub (f, i)
              in
                if IntInf.> (#startX s, hi) then
                  bounds
                else if IntInf.< (#endX s, lo) then
                  scan (i + 1, bounds)
                else
                  let
                    val a = IntInf.max (lo, #startX s)
                    val b = IntInf.min (hi, #endX s)
                    val ya = evalSeg (s, a)
                    val yb = evalSeg (s, b)
                    val sMin = IntInf.min (ya, yb)
                    val sMax = IntInf.max (ya, yb)
                    val bounds' =
                      case bounds of
                        NONE => SOME {minY = sMin, maxY = sMax}
                      | SOME {minY, maxY} =>
                          SOME {minY = IntInf.min (minY, sMin),
                                maxY = IntInf.max (maxY, sMax)}
                  in
                    scan (i + 1, bounds')
                  end
              end
        in
          scan (startIdx, NONE)
        end
    end

  fun isConvex (f : t) : bool =
    let
      val n = Vector.length f
      fun go i =
        if i >= n then true
        else
          let
            val prev = Vector.sub (f, i - 1)
            val curr = Vector.sub (f, i)
          in
            #endX prev = #startX curr
            andalso endY prev = #startY curr
            andalso IntInf.<= (#slope prev, #slope curr)
            andalso go (i + 1)
          end
    in
      if n <= 1 then true else go 1
    end

  fun isNonDecreasing (f : t) : bool =
    let
      val n = Vector.length f
      fun go (i, prevEndYOpt) =
        if i >= n then true
        else
          let
            val s = Vector.sub (f, i)
            val sy = #startY s
            val ey = endY s
            val stepOk =
              case prevEndYOpt of
                NONE => true
              | SOME py => IntInf.<= (py, sy)
          in
            stepOk andalso IntInf.<= (sy, ey) andalso go (i + 1, SOME ey)
          end
    in
      go (0, NONE)
    end

  fun addConstantX (dx : IntInf.int, f : t) : t =
    if dx = z0 then f
    else
      Vector.map (fn {startX, endX, startY, slope} =>
        {startX = IntInf.+ (startX, dx),
         endX = IntInf.+ (endX, dx),
         startY = startY,
         slope = slope}) f

  fun addConstantY (dy : IntInf.int, f : t) : t =
    if dy = z0 then f
    else
      Vector.map (fn {startX, endX, startY, slope} =>
        {startX = startX,
         endX = endX,
         startY = IntInf.+ (startY, dy),
         slope = slope}) f

  fun scaleY (c : IntInf.int, f : t) : t =
    if c = IntInf.fromInt 1 then f
    else if c = z0 then
      let
        val n = Vector.length f
        fun go (i, acc) =
          if i >= n then Vector.fromList (List.rev acc)
          else
            let
              val {startX, endX, ...} = Vector.sub (f, i)
              val seg = {startX = startX, endX = endX, startY = z0, slope = z0}
            in
              go (i + 1, appendCanonical (seg, acc))
            end
      in
        go (0, [])
      end
    else
      Vector.map (fn {startX, endX, startY, slope} =>
        {startX = startX,
         endX = endX,
         startY = IntInf.* (c, startY),
         slope = IntInf.* (c, slope)}) f

  fun combineWith (opF : IntInf.int * IntInf.int -> IntInf.int) (f : t, g : t) : t =
    let
      val nf = Vector.length f
      val ng = Vector.length g
      fun sweep (i, j, acc) =
        if i >= nf orelse j >= ng then
          Vector.fromList (List.rev acc)
        else
          let
            val sf = Vector.sub (f, i)
            val sg = Vector.sub (g, j)
            val lo = IntInf.max (#startX sf, #startX sg)
            val hi = IntInf.min (#endX sf, #endX sg)
            val acc' =
              if IntInf.<= (lo, hi) then
                let
                  val y0 = opF (evalSeg (sf, lo), evalSeg (sg, lo))
                  val sl = if lo = hi then z0 else opF (#slope sf, #slope sg)
                  val seg = {startX = lo, endX = hi, startY = y0, slope = sl}
                in
                  appendCanonical (seg, acc)
                end
              else
                acc
          in
            case IntInf.compare (#endX sf, #endX sg) of
              LESS => sweep (i + 1, j, acc')
            | GREATER => sweep (i, j + 1, acc')
            | EQUAL => sweep (i + 1, j + 1, acc')
          end
    in
      sweep (0, 0, [])
    end

  fun add (f : t, g : t) : t = combineWith IntInf.+ (f, g)

  fun sub (f : t, g : t) : t = combineWith IntInf.- (f, g)
end
