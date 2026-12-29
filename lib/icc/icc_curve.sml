(* ICC tone reproduction curves: curveType ('curv') and parametricCurveType
   ('para' function types 0..4, ICC.1:2022-05 section 10.6 and 10.18). *)
structure IccCurve =
struct
  datatype curve =
      Identity
    | Gamma of real
    | Table of real vector
    | Para0 of real
    | Para1 of real * real * real
    | Para2 of real * real * real * real
    | Para3 of real * real * real * real * real
    | Para4 of real * real * real * real * real * real * real

  datatype parse_result =
      Parsed of curve * int
    | Truncated of string
    | Unsupported of string

  fun powPos (base : real, exp : real) : real =
    if not (Real.isFinite base) orelse base <= 0.0 then
      (if exp <= 0.0 then 1.0 else 0.0)
    else
      Math.pow (base, exp)

  fun pad4 (n : int) : int =
    ((n + 3) div 4) * 4

  fun parseAt (v : Word8Vector.vector, off : int, avail : int) : parse_result =
    if avail < 12 then
      Truncated "curve tag shorter than 12 bytes"
    else
      let
        val sig4 = IccBin.fourCC (v, off)
      in
        if sig4 = "curv" then
          (case IccBin.u32IntOpt (v, off + 8) of
             NONE => Truncated "curveType entry count exceeds bounds"
           | SOME 0 => Parsed (Identity, 12)
           | SOME 1 =>
               if avail < 14 then
                 Truncated "curveType gamma entry truncated"
               else
                 Parsed (Gamma (IccBin.u8Fixed8 (v, off + 12)), 16)
           | SOME cnt =>
               if cnt > (avail - 12) div 2 then
                 Truncated "curveType table truncated"
               else
                 let
                   val tbl = Vector.tabulate (cnt, fn i =>
                     Real.fromInt (IccBin.u16 (v, off + 12 + i * 2)) / 65535.0)
                   val rawLen = 12 + cnt * 2
                 in
                   Parsed (Table tbl, pad4 rawLen)
                 end)
        else if sig4 = "para" then
          let
            val ft = IccBin.u16 (v, off + 8)
            fun p i = IccBin.s15Fixed16 (v, off + 12 + i * 4)
          in
            case ft of
              0 =>
                if avail < 16 then Truncated "parametricCurveType 0 truncated"
                else Parsed (Para0 (p 0), 16)
            | 1 =>
                if avail < 24 then Truncated "parametricCurveType 1 truncated"
                else Parsed (Para1 (p 0, p 1, p 2), 24)
            | 2 =>
                if avail < 28 then Truncated "parametricCurveType 2 truncated"
                else Parsed (Para2 (p 0, p 1, p 2, p 3), 28)
            | 3 =>
                if avail < 32 then Truncated "parametricCurveType 3 truncated"
                else Parsed (Para3 (p 0, p 1, p 2, p 3, p 4), 32)
            | 4 =>
                if avail < 40 then Truncated "parametricCurveType 4 truncated"
                else Parsed (Para4 (p 0, p 1, p 2, p 3, p 4, p 5, p 6), 40)
            | _ =>
                Unsupported ("unsupported parametricCurveType function " ^ Int.toString ft)
          end
        else
          Unsupported ("unsupported curve tag type '" ^ sig4 ^ "'")
      end

  fun evalTable (tbl : real vector, x0 : real) : real =
    let
      val n = Vector.length tbl
    in
      if n = 0 then x0
      else if n = 1 then Vector.sub (tbl, 0)
      else
        let
          val pos = x0 * Real.fromInt (n - 1)
          val i = Real.trunc pos
        in
          if i >= n - 1 then Vector.sub (tbl, n - 1)
          else if i < 0 then Vector.sub (tbl, 0)
          else
            let
              val f = pos - Real.fromInt i
              val a = Vector.sub (tbl, i)
              val b = Vector.sub (tbl, i + 1)
            in
              a + f * (b - a)
            end
        end
    end

  fun eval (c : curve) (x : real) : real =
    let
      val x0 = IccBin.clamp01 x
    in
      case c of
        Identity => x0
      | Gamma g =>
          if g <= 0.0 then 1.0
          else if x0 <= 0.0 then 0.0
          else IccBin.clamp01 (Math.pow (x0, g))
      | Table tbl => IccBin.clamp01 (evalTable (tbl, x0))
      | Para0 g => IccBin.clamp01 (powPos (x0, g))
      | Para1 (g, a, b) =>
          let
            val t = a * x0 + b
          in
            if a > 0.0 andalso x0 < ~b / a then 0.0
            else if t <= 0.0 then 0.0
            else IccBin.clamp01 (powPos (t, g))
          end
      | Para2 (g, a, b, cVal) =>
          let
            val t = a * x0 + b
          in
            if a > 0.0 andalso x0 < ~b / a then IccBin.clamp01 cVal
            else if t <= 0.0 then IccBin.clamp01 cVal
            else IccBin.clamp01 (powPos (t, g) + cVal)
          end
      | Para3 (g, a, b, cVal, d) =>
          if x0 >= d then
            IccBin.clamp01 (powPos (a * x0 + b, g))
          else
            IccBin.clamp01 (cVal * x0)
      | Para4 (g, a, b, cVal, d, e, f) =>
          if x0 >= d then
            IccBin.clamp01 (powPos (a * x0 + b, g) + e)
          else
            IccBin.clamp01 (cVal * x0 + f)
    end

  (* Binary-search inverse for a monotonically non-decreasing table. *)
  fun invertTableAsc (tbl : real vector, y0 : real) : real =
    let
      val n = Vector.length tbl
      val first = Vector.sub (tbl, 0)
      val last = Vector.sub (tbl, n - 1)
    in
      if y0 <= first then 0.0
      else if y0 >= last then 1.0
      else
        let
          val firstGe = BinarySearch.lowerBound Real.compare (tbl, y0)
          val lastLe = BinarySearch.upperBound Real.compare (tbl, y0) - 1
          val denom = Real.fromInt (n - 1)
        in
          if firstGe <= lastLe then
            (* Flat plateau matching y0: return midpoint of matching indices. *)
            (Real.fromInt firstGe + Real.fromInt lastLe) / (2.0 * denom)
          else if lastLe < 0 then 0.0
          else if firstGe >= n then 1.0
          else
            let
              val a = Vector.sub (tbl, lastLe)
              val b = Vector.sub (tbl, firstGe)
              val span = b - a
              val frac = if Real.abs span < 1e~15 then 0.0 else (y0 - a) / span
            in
              IccBin.clamp01 ((Real.fromInt lastLe + frac) / denom)
            end
        end
    end

  (* Safe fallback inverse for a non-monotonic table: find the first segment
     bracketing y0, or else the index whose value is nearest to y0. *)
  fun invertTableGeneral (tbl : real vector, y0 : real) : real =
    let
      val n = Vector.length tbl
      val denom = Real.fromInt (n - 1)
      fun scanSeg i =
        if i + 1 >= n then NONE
        else
          let
            val a = Vector.sub (tbl, i)
            val b = Vector.sub (tbl, i + 1)
          in
            if (a <= y0 andalso y0 <= b) orelse (b <= y0 andalso y0 <= a) then
              let
                val span = b - a
                val frac = if Real.abs span < 1e~15 then 0.5 else (y0 - a) / span
              in
                SOME (IccBin.clamp01 ((Real.fromInt i + frac) / denom))
              end
            else scanSeg (i + 1)
          end
      fun nearest (i, bestI, bestD) =
        if i >= n then Real.fromInt bestI / denom
        else
          let val d = Real.abs (Vector.sub (tbl, i) - y0)
          in if d < bestD then nearest (i + 1, i, d) else nearest (i + 1, bestI, bestD) end
    in
      case scanSeg 0 of
        SOME x => x
      | NONE => nearest (1, 0, Real.abs (Vector.sub (tbl, 0) - y0))
    end

  fun isMonotoneAsc (tbl : real vector) : bool =
    let
      val n = Vector.length tbl
      fun go i =
        i + 1 >= n orelse (Vector.sub (tbl, i) <= Vector.sub (tbl, i + 1) andalso go (i + 1))
    in go 0 end

  fun isMonotoneDesc (tbl : real vector) : bool =
    let
      val n = Vector.length tbl
      fun go i =
        i + 1 >= n orelse (Vector.sub (tbl, i) >= Vector.sub (tbl, i + 1) andalso go (i + 1))
    in go 0 end

  fun invert (c : curve) : real -> real =
    case c of
      Identity => IccBin.clamp01
    | Gamma g =>
        if g <= 0.0 then (fn _ => 0.0)
        else
          let val invG = 1.0 / g
          in
            fn y =>
              let val y0 = IccBin.clamp01 y
              in if y0 <= 0.0 then 0.0 else IccBin.clamp01 (Math.pow (y0, invG)) end
          end
    | Table tbl =>
        let
          val n = Vector.length tbl
        in
          if n = 0 then IccBin.clamp01
          else if n = 1 then (fn _ => 0.0)
          else if isMonotoneAsc tbl then
            (fn y => invertTableAsc (tbl, IccBin.clamp01 y))
          else if isMonotoneDesc tbl then
            let
              val revTbl = Vector.tabulate (n, fn i => Vector.sub (tbl, n - 1 - i))
            in
              fn y => 1.0 - invertTableAsc (revTbl, IccBin.clamp01 y)
            end
          else
            (fn y => invertTableGeneral (tbl, IccBin.clamp01 y))
        end
    | Para0 g =>
        if g <= 0.0 then (fn _ => 0.0)
        else
          let val invG = 1.0 / g
          in
            fn y =>
              let val y0 = IccBin.clamp01 y
              in if y0 <= 0.0 then 0.0 else IccBin.clamp01 (Math.pow (y0, invG)) end
          end
    | Para1 (g, a, b) =>
        if Real.abs a < 1e~15 orelse g <= 0.0 then (fn _ => 0.0)
        else
          let
            val invG = 1.0 / g
            val thresh = IccBin.clamp01 (~b / a)
          in
            fn y =>
              let val y0 = IccBin.clamp01 y
              in
                if y0 <= 0.0 then thresh
                else IccBin.clamp01 ((powPos (y0, invG) - b) / a)
              end
          end
    | Para2 (g, a, b, cVal) =>
        if Real.abs a < 1e~15 orelse g <= 0.0 then (fn _ => 0.0)
        else
          let
            val invG = 1.0 / g
            val thresh = IccBin.clamp01 (~b / a)
          in
            fn y =>
              let val y0 = IccBin.clamp01 y
              in
                if y0 <= cVal then thresh
                else IccBin.clamp01 ((powPos (y0 - cVal, invG) - b) / a)
              end
          end
    | Para3 (g, a, b, cVal, d) =>
        let
          val yd = cVal * d
          val dClamped = IccBin.clamp01 d
        in
          fn y =>
            let val y0 = IccBin.clamp01 y
            in
              if y0 >= yd then
                if Real.abs a < 1e~15 orelse g <= 0.0 then dClamped
                else IccBin.clamp01 ((powPos (y0, 1.0 / g) - b) / a)
              else
                if Real.abs cVal < 1e~15 then 0.0
                else IccBin.clamp01 (y0 / cVal)
            end
        end
    | Para4 (g, a, b, cVal, d, e, f) =>
        let
          val yd = cVal * d + f
          val dClamped = IccBin.clamp01 d
        in
          fn y =>
            let val y0 = IccBin.clamp01 y
            in
              if y0 >= yd then
                if Real.abs a < 1e~15 orelse g <= 0.0 then dClamped
                else if a > 0.0 andalso y0 <= e then dClamped
                else IccBin.clamp01 ((powPos (y0 - e, 1.0 / g) - b) / a)
              else
                if Real.abs cVal < 1e~15 then 0.0
                else IccBin.clamp01 ((y0 - f) / cVal)
            end
        end
end
