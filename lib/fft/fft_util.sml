(* Unexported internal axis, shape, and compensated summation helpers shared
   across `lib/fft` modules.

   No top-level non-module bindings (safe under `annotate "demand"`). *)
structure FftUtil =
struct
  fun normalizeAxis (ctx : string, rk : int, ax : int) : int =
    if rk = 0 then
      FftError.fail (FftError.InvalidShape, ctx,
        "cannot transform a 0-D scalar tensor")
    else
      let
        val a = if ax < 0 then rk + ax else ax
      in
        if a < 0 orelse a >= rk then
          FftError.fail (FftError.InvalidAxis, ctx,
            "axis " ^ Int.toString ax ^ " is out of bounds for rank " ^ Int.toString rk)
        else a
      end

  fun normalizeAxesList (ctx : string, rk : int, axes : int list) : int list =
    let
      val seen = Array.array (rk, false)
      fun step ax =
        let
          val a = if ax < 0 then rk + ax else ax
        in
          if a < 0 orelse a >= rk then
            FftError.fail (FftError.InvalidAxis, ctx,
              "axis " ^ Int.toString ax ^ " is out of bounds for rank " ^ Int.toString rk)
          else if Array.sub (seen, a) then
            FftError.fail (FftError.InvalidAxis, ctx,
              "duplicate axis " ^ Int.toString ax ^ " in axis list")
          else (Array.update (seen, a, true); a)
        end
    in
      List.map step axes
    end

  fun resolveNdSpecs (ctx : string, rk : int, sOpt : int list option, axesOpt : int list option)
      : (int * int option) list =
    case (sOpt, axesOpt) of
      (NONE, NONE) => List.tabulate (rk, fn i => (i, NONE))
    | (SOME sList, NONE) =>
        let
          val k = List.length sList
        in
          if k > rk then
            FftError.fail (FftError.InvalidShape, ctx,
              "shape list s of length " ^ Int.toString k
              ^ " exceeds tensor rank " ^ Int.toString rk)
          else
            let
              val startAx = rk - k
              val axList = List.tabulate (k, fn i => startAx + i)
            in
              ListPair.zip (axList, List.map SOME sList)
            end
        end
    | (NONE, SOME axList) =>
        List.map (fn a => (a, NONE)) (normalizeAxesList (ctx, rk, axList))
    | (SOME sList, SOME axList) =>
        if List.length sList <> List.length axList then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "s (length " ^ Int.toString (List.length sList)
            ^ ") and axes (length " ^ Int.toString (List.length axList) ^ ") must have equal length")
        else
          ListPair.zip (normalizeAxesList (ctx, rk, axList), List.map SOME sList)

  fun replaceAt (xs : 'a list, idx : int, v : 'a) : 'a list =
    let
      fun lp ([], _, acc) = List.rev acc
        | lp (y :: ys, i, acc) =
            lp (ys, i + 1, (if i = idx then v else y) :: acc)
    in
      lp (xs, 0, [])
    end

  fun removeAt (xs : 'a list, idx : int) : 'a list =
    let
      fun lp ([], _, acc) = List.rev acc
        | lp (y :: ys, i, acc) =
            lp (ys, i + 1, if i = idx then acc else y :: acc)
    in
      lp (xs, 0, [])
    end

  fun splitShapeAround (shp : int list, ax : int) : int * int * int =
    let
      fun lp ([], _, outer, mid, inner) = (outer, mid, inner)
        | lp (d :: ds, i, outer, mid, inner) =
            if i < ax then lp (ds, i + 1, outer * d, mid, inner)
            else if i = ax then lp (ds, i + 1, outer, d, inner)
            else lp (ds, i + 1, outer, mid, inner * d)
    in
      lp (shp, 0, 1, 1, 1)
    end

  fun neumaierSum (n : int, f : int -> real) : real =
    let
      fun lp (i, s, c) =
        if i >= n then s + c
        else
          let
            val x = f i
            val t = s + x
            val c' = if Real.abs s >= Real.abs x then c + ((s - t) + x) else c + ((x - t) + s)
          in
            lp (i + 1, t, c')
          end
    in
      lp (0, 0.0, 0.0)
    end

  (* Overflow-safe ratio `I_0(x) / I_0(beta)` using the exponentially scaled
     modified Bessel function `besselIe(0, z) = exp(-|z|) * I_0(z)`. *)
  fun besselI0Ratio (x : real, beta : real) : real =
    let
      val ax = Real.abs x
      val ab = Real.abs beta
      val diff = ax - ab
    in
      if ab < 700.0 andalso ax < 700.0 then
        Special.besselI0 ax / Special.besselI0 ab
      else if diff < ~745.0 then
        0.0
      else if diff > 709.0 then
        Real.posInf
      else
        (Special.besselIe (0.0, ax) / Special.besselIe (0.0, ab)) * Math.exp diff
    end
end
