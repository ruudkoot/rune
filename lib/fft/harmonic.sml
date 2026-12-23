(* Generalized harmonic transforms: Chirp-Z Transform (`czt`, `cztPlan`,
   `zoomFft`), Discrete Hartley Transform (`dht`, `idht`, `dht2`, `dhtn`),
   Fast Walsh-Hadamard Transform (`fwht`, `ifwht`, `fwhtI64`, `fwhtIntInf`),
   and Hamilton's FFTLog Fast Hankel Transform (`fhtLog`, `ifhtLog`,
   `fhtOffset`).

   Implements: HARMONIC *)
structure Harmonic :> HARMONIC =
struct
  datatype fwht_order =
      Natural
    | Sequency
    | Dyadic

  type czt_plan = {
    n : int,
    m : int,
    fftLen : int,
    a : Complex.t,
    w : Complex.t,
    awk2 : RealVector.vector,
    wk2m : RealVector.vector,
    fwk2 : RealVector.vector,
    fftPlan : FftPlan.c128_plan
  }

  type czt_opts = {
    m : int option,
    w : Complex.t option,
    a : Complex.t,
    axis : int,
    limits : FftError.limits
  }

  type zoom_opts = {
    f1 : real,
    f2 : real,
    m : int option,
    fs : real,
    endpoint : bool,
    axis : int,
    limits : FftError.limits
  }

  type fht_opts = {
    dln : real,
    mu : real,
    offset : real,
    bias : real,
    axis : int,
    limits : FftError.limits
  }

  val defaultCztOpts : czt_opts = {
    m = NONE,
    w = NONE,
    a = Complex.one,
    axis = ~1,
    limits = FftError.defaultLimits
  }

  val defaultZoomOpts : zoom_opts = {
    f1 = 0.0,
    f2 = 2.0,
    m = NONE,
    fs = 2.0,
    endpoint = false,
    axis = ~1,
    limits = FftError.defaultLimits
  }

  fun defaultFhtOpts {dln : real, mu : real} : fht_opts = {
    dln = dln,
    mu = mu,
    offset = 0.0,
    bias = 0.0,
    axis = ~1,
    limits = FftError.defaultLimits
  }

  val twoPi : real = 2.0 * Math.pi
  val ln2 : real = Math.ln 2.0
  val lnPi : real = Math.ln Math.pi
  val lnSqrtTwoPi : real = 0.5 * Math.ln twoPi

  val maxIntInf : IntInf.int =
    IntInf.fromInt (case Int.maxInt of SOME m => m | NONE => 1073741823)

  val maxRealArrInf : IntInf.int = IntInf.fromInt RealArray.maxLen
  val maxRealVecInf : IntInf.int = IntInf.fromInt RealVector.maxLen

  (* ---- Shared Validation & Tensor Stride Helpers ---- *)

  fun checkElements (ctx : string, lim : FftError.limits, count : IntInf.int) : unit =
    if IntInf.> (count, #maxElements lim) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "element count " ^ IntInf.toString count ^ " exceeds maxElements ("
        ^ IntInf.toString (#maxElements lim) ^ ")")
    else ()

  fun checkRank (ctx : string, lim : FftError.limits, rk : int) : unit =
    if rk > #maxRank lim then
      FftError.fail (FftError.LimitExceeded, ctx,
        "rank " ^ Int.toString rk ^ " exceeds maxRank (" ^ Int.toString (#maxRank lim) ^ ")")
    else ()

  fun checkPlanBytes (ctx : string, lim : FftError.limits, bytes : IntInf.int) : int =
    if IntInf.> (bytes, #maxPlanBytes lim) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "plan memory " ^ IntInf.toString bytes ^ " bytes exceeds maxPlanBytes ("
        ^ IntInf.toString (#maxPlanBytes lim) ^ ")")
    else if IntInf.> (bytes, maxIntInf) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "plan memory " ^ IntInf.toString bytes ^ " bytes exceeds machine int range")
    else IntInf.toInt bytes

  fun checkRealBufInf (ctx : string, lenInf : IntInf.int) : int =
    if IntInf.> (lenInf, maxRealArrInf) orelse IntInf.> (lenInf, maxRealVecInf) then
      FftError.fail (FftError.LimitExceeded, ctx,
        "buffer length " ^ IntInf.toString lenInf ^ " exceeds RealArray/RealVector maxLen")
    else IntInf.toInt lenInf

  fun nextSmooth5Inf (ctx : string, nInf : IntInf.int) : IntInf.int =
    if IntInf.<= (nInf, IntInf.fromInt 1) then IntInf.fromInt 1
    else
      let
        val i2 = IntInf.fromInt 2
        val i3 = IntInf.fromInt 3
        val i5 = IntInf.fromInt 5
        fun minOpt (NONE, v) = SOME v
          | minOpt (SOME b, v) = SOME (if IntInf.< (v, b) then v else b)
        fun loop5 (p235, best) =
          if IntInf.>= (p235, nInf) then minOpt (best, p235)
          else loop5 (IntInf.* (p235, i5), best)
        fun loop3 (p23, best) =
          if IntInf.>= (p23, nInf) then minOpt (best, p23)
          else loop3 (IntInf.* (p23, i3), loop5 (p23, best))
        fun loop2 (p2, best) =
          if IntInf.>= (p2, nInf) then minOpt (best, p2)
          else loop2 (IntInf.* (p2, i2), loop3 (p2, best))
      in
        case loop2 (IntInf.fromInt 1, NONE) of
          SOME v => v
        | NONE => FftError.fail (FftError.LimitExceeded, ctx, "failed to find 5-smooth length")
      end

  fun prodShapeInf (shp : int list) : IntInf.int =
    List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) shp

  fun checkOutShapeLimits (ctx : string, lim : FftError.limits, shp : int list, realsPerElem : int) : int =
    let
      val () = checkRank (ctx, lim, List.length shp)
      val elemsInf = prodShapeInf shp
      val () = checkElements (ctx, lim, elemsInf)
      val () =
        if IntInf.> (elemsInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString elemsInf ^ " exceeds machine int range")
        else ()
      val () =
        if realsPerElem > 0 then
          let val _ = checkRealBufInf (ctx, IntInf.* (IntInf.fromInt realsPerElem, elemsInf))
          in () end
        else ()
    in
      IntInf.toInt elemsInf
    end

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

  fun scaleFactor (n : int, forward : bool, nm : FftPlan.norm) : real =
    case nm of
      FftPlan.Backward => if forward then 1.0 else 1.0 / Real.fromInt n
    | FftPlan.Ortho => 1.0 / Math.sqrt (Real.fromInt n)
    | FftPlan.Forward => if forward then 1.0 / Real.fromInt n else 1.0
    | FftPlan.Unnormalized => 1.0

  fun copyRealsFromVec (src : RealVector.vector, srcOff : int,
                        dst : RealArray.array, dstOff : int, count : int) : unit =
    let
      fun lp i =
        if i >= count then ()
        else (
          RealArray.update (dst, dstOff + i, RealVector.sub (src, srcOff + i));
          lp (i + 1)
        )
    in
      lp 0
    end

  fun copyRealsArr (src : RealArray.array, srcOff : int,
                    dst : RealArray.array, dstOff : int, count : int) : unit =
    let
      fun lp i =
        if i >= count then ()
        else (
          RealArray.update (dst, dstOff + i, RealArray.sub (src, srcOff + i));
          lp (i + 1)
        )
    in
      lp 0
    end

  fun zeroReals (arr : RealArray.array, off : int, count : int) : unit =
    let
      fun lp i =
        if i >= count then ()
        else (RealArray.update (arr, off + i, 0.0); lp (i + 1))
    in
      lp 0
    end

  (* ---- Chirp-Z Transform & Zoom FFT ---- *)

  fun checkCztConvLimits (ctx : string, lim : FftError.limits, n : int, m : int) : int =
    let
      val convLenInf = IntInf.+ (IntInf.fromInt n, IntInf.fromInt (m - 1))
      val fftLenInf = nextSmooth5Inf (ctx, convLenInf)
      val () = checkElements (ctx, lim, fftLenInf)
      val _ = checkPlanBytes (ctx, lim, IntInf.* (IntInf.fromInt 16, fftLenInf))
      val _ = checkRealBufInf (ctx, IntInf.* (IntInf.fromInt 2, fftLenInf))
    in
      if IntInf.> (fftLenInf, maxIntInf) then
        FftError.fail (FftError.LimitExceeded, ctx,
          "CZT FFT length " ^ IntInf.toString fftLenInf ^ " exceeds machine int range")
      else IntInf.toInt fftLenInf
    end

  fun assembleCztPlan (ctx : string, lim : FftError.limits, n : int, m : int,
                       a : Complex.t, wVal : Complex.t,
                       wk2Arr : RealArray.array, awk2Arr : RealArray.array) : czt_plan =
    let
      val fftLen = checkCztConvLimits (ctx, lim, n, m)
      val fftPl = FftPlan.planC128WithLimits lim fftLen
      val sc = FftPlan.allocScratch fftPl
      val h = RealArray.array (2 * fftLen, 0.0)
      fun invWk2 k =
        let
          val z = {re = RealArray.sub (wk2Arr, 2 * k), im = RealArray.sub (wk2Arr, 2 * k + 1)}
        in
          Complex.divide (Complex.one, z)
        end
      fun fillLeft j =
        if j >= n - 1 then ()
        else
          let
            val invZ = invWk2 (n - 1 - j)
          in
            RealArray.update (h, 2 * j, #re invZ);
            RealArray.update (h, 2 * j + 1, #im invZ);
            fillLeft (j + 1)
          end
      fun fillRight j =
        if j >= m then ()
        else
          let
            val invZ = invWk2 j
            val idx = n - 1 + j
          in
            RealArray.update (h, 2 * idx, #re invZ);
            RealArray.update (h, 2 * idx + 1, #im invZ);
            fillRight (j + 1)
          end
      val () = fillLeft 0
      val () = fillRight 0
      val () = FftPlan.execC128InPlace (fftPl, sc) {forward = true, norm = FftPlan.Unnormalized} h
      val wk2mArr = RealArray.array (2 * m, 0.0)
      val () = copyRealsArr (wk2Arr, 0, wk2mArr, 0, 2 * m)
    in
      {
        n = n,
        m = m,
        fftLen = fftLen,
        a = a,
        w = wVal,
        awk2 = RealArray.vector awk2Arr,
        wk2m = RealArray.vector wk2mArr,
        fwk2 = RealArray.vector h,
        fftPlan = fftPl
      }
    end

  fun cztPlan {n : int, m : int option, w : Complex.t option, a : Complex.t, limits : FftError.limits} : czt_plan =
    let
      val ctx = "Harmonic.cztPlan"
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "input length n must be positive, got " ^ Int.toString n)
        else ()
      val mVal = case m of SOME v => v | NONE => n
      val () =
        if mVal <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "output length m must be positive, got " ^ Int.toString mVal)
        else ()
      val () =
        if not (Complex.isFinite a) then
          FftError.fail (FftError.InvalidArgument, ctx, "starting point a must be finite")
        else if Real.== (Complex.absSq a, 0.0) andalso n > 1 then
          FftError.fail (FftError.InvalidArgument, ctx, "starting point a cannot be zero for n > 1")
        else ()
      val () =
        case w of
          NONE => ()
        | SOME wv =>
            if not (Complex.isFinite wv) then
              FftError.fail (FftError.InvalidArgument, ctx, "step ratio w must be finite")
            else if Real.== (Complex.absSq wv, 0.0) andalso Int.max (n, mVal) > 1 then
              FftError.fail (FftError.InvalidArgument, ctx, "step ratio w cannot be zero when max(n, m) > 1")
            else ()
      val maxNM = Int.max (n, mVal)
      val _ = checkCztConvLimits (ctx, limits, n, mVal)
      val wk2Arr = RealArray.array (2 * maxNM, 0.0)
      val wActual =
        case w of
          NONE =>
            let
              val twoM = IntInf.fromInt (2 * mVal)
              val dm = Real.fromInt mVal
              fun fill k =
                if k >= maxNM then ()
                else
                  let
                    val ki = IntInf.fromInt k
                    val k2mod = IntInf.toInt (IntInf.mod (IntInf.* (ki, ki), twoM))
                    val ang = ~(Math.pi * Real.fromInt k2mod / dm)
                  in
                    RealArray.update (wk2Arr, 2 * k, Math.cos ang);
                    RealArray.update (wk2Arr, 2 * k + 1, Math.sin ang);
                    fill (k + 1)
                  end
              val () = fill 0
            in
              Complex.polar (1.0, ~(twoPi / dm))
            end
        | SOME wv =>
            let
              val lnW = Complex.ln wv
              fun fill k =
                if k >= maxNM then ()
                else if k = 0 then (
                  RealArray.update (wk2Arr, 0, 1.0);
                  RealArray.update (wk2Arr, 1, 0.0);
                  fill 1
                ) else
                  let
                    val kf = Real.fromInt k
                    val z = Complex.exp (Complex.scale (0.5 * kf * kf, lnW))
                  in
                    RealArray.update (wk2Arr, 2 * k, #re z);
                    RealArray.update (wk2Arr, 2 * k + 1, #im z);
                    fill (k + 1)
                  end
              val () = fill 0
            in
              wv
            end
      val awk2Arr = RealArray.array (2 * n, 0.0)
      val aIsOne = Real.== (#re a, 1.0) andalso Real.== (#im a, 0.0)
      val () =
        if aIsOne then
          copyRealsArr (wk2Arr, 0, awk2Arr, 0, 2 * n)
        else
          let
            val lnA = Complex.ln a
            fun fill k =
              if k >= n then ()
              else
                let
                  val wr = RealArray.sub (wk2Arr, 2 * k)
                  val wi = RealArray.sub (wk2Arr, 2 * k + 1)
                in
                  if k = 0 then (
                    RealArray.update (awk2Arr, 0, wr);
                    RealArray.update (awk2Arr, 1, wi);
                    fill 1
                  ) else
                    let
                      val ak = Complex.exp (Complex.scale (Real.fromInt (~k), lnA))
                      val z = Complex.mul (ak, {re = wr, im = wi})
                    in
                      RealArray.update (awk2Arr, 2 * k, #re z);
                      RealArray.update (awk2Arr, 2 * k + 1, #im z);
                      fill (k + 1)
                    end
                end
          in
            fill 0
          end
    in
      assembleCztPlan (ctx, limits, n, mVal, a, wActual, wk2Arr, awk2Arr)
    end

  fun cztPlanInfo (pl : czt_plan) = {
    n = #n pl,
    m = #m pl,
    fftLen = #fftLen pl,
    a = #a pl,
    w = #w pl
  }

  fun execCztPlanCore (ctx : string, lim : FftError.limits, isReal : bool,
                       pl : czt_plan, axis : int, shp : int list, srcVec : RealVector.vector) : Tensor.c128 =
    let
      val rk = List.length shp
      val () = checkRank (ctx, lim, rk)
      val () = checkElements (ctx, lim, prodShapeInf shp)
      val normAx = normalizeAxis (ctx, rk, axis)
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, normAx)
      val n = #n pl
      val m = #m pl
      val fftLen = #fftLen pl
      val () =
        if inLen <> n then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "axis length " ^ Int.toString inLen ^ " does not match CZT plan input length " ^ Int.toString n)
        else ()
      val outShp = replaceAt (shp, normAx, m)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 2)
    in
      if outElems = 0 then Tensor.zeros TensorDtype.c128 outShp
      else
        let
          val awk2 = #awk2 pl
          val wk2m = #wk2m pl
          val fwk2 = #fwk2 pl
          val fftPl = #fftPlan pl
          val sc = FftPlan.allocScratch fftPl
          val work = RealArray.array (2 * fftLen, 0.0)
          val outArr = RealArray.array (2 * outElems, 0.0)
          fun runWork () =
            let
              val () = zeroReals (work, 2 * n, 2 * (fftLen - n))
              val () = FftPlan.execC128InPlace (fftPl, sc) {forward = true, norm = FftPlan.Unnormalized} work
              fun mulFwk2 r =
                if r >= fftLen then ()
                else
                  let
                    val r2 = 2 * r
                    val xr = RealArray.sub (work, r2)
                    val xi = RealArray.sub (work, r2 + 1)
                    val fr = RealVector.sub (fwk2, r2)
                    val fi = RealVector.sub (fwk2, r2 + 1)
                  in
                    RealArray.update (work, r2, xr * fr - xi * fi);
                    RealArray.update (work, r2 + 1, xr * fi + xi * fr);
                    mulFwk2 (r + 1)
                  end
              val () = mulFwk2 0
            in
              FftPlan.execC128InPlace (fftPl, sc) {forward = false, norm = FftPlan.Backward} work
            end
          val shiftOff = 2 * (n - 1)
          fun loopOuter oIdx =
            if oIdx >= outerProd then ()
            else if innerProd = 1 then
              let
                val srcBase = (if isReal then 1 else 2) * oIdx * n
                val dstBase = 2 * oIdx * m
                fun load j =
                  if j >= n then ()
                  else
                    let
                      val ar = RealVector.sub (awk2, 2 * j)
                      val ai = RealVector.sub (awk2, 2 * j + 1)
                    in
                      if isReal then
                        let val x = RealVector.sub (srcVec, srcBase + j)
                        in
                          RealArray.update (work, 2 * j, x * ar);
                          RealArray.update (work, 2 * j + 1, x * ai)
                        end
                      else
                        let
                          val xr = RealVector.sub (srcVec, srcBase + 2 * j)
                          val xi = RealVector.sub (srcVec, srcBase + 2 * j + 1)
                        in
                          RealArray.update (work, 2 * j, xr * ar - xi * ai);
                          RealArray.update (work, 2 * j + 1, xr * ai + xi * ar)
                        end;
                      load (j + 1)
                    end
                val () = load 0
                val () = runWork ()
                fun store k =
                  if k >= m then ()
                  else
                    let
                      val k2 = 2 * k
                      val yr = RealArray.sub (work, shiftOff + k2)
                      val yi = RealArray.sub (work, shiftOff + k2 + 1)
                      val wr = RealVector.sub (wk2m, k2)
                      val wi = RealVector.sub (wk2m, k2 + 1)
                    in
                      RealArray.update (outArr, dstBase + k2, yr * wr - yi * wi);
                      RealArray.update (outArr, dstBase + k2 + 1, yr * wi + yi * wr);
                      store (k + 1)
                    end
              in
                store 0;
                loopOuter (oIdx + 1)
              end
            else
              let
                fun loopInner kIdx =
                  if kIdx >= innerProd then ()
                  else
                    let
                      fun gather j =
                        if j >= n then ()
                        else
                          let
                            val elemIdx = (oIdx * n + j) * innerProd + kIdx
                            val ar = RealVector.sub (awk2, 2 * j)
                            val ai = RealVector.sub (awk2, 2 * j + 1)
                          in
                            if isReal then
                              let val x = RealVector.sub (srcVec, elemIdx)
                              in
                                RealArray.update (work, 2 * j, x * ar);
                                RealArray.update (work, 2 * j + 1, x * ai)
                              end
                            else
                              let
                                val p = 2 * elemIdx
                                val xr = RealVector.sub (srcVec, p)
                                val xi = RealVector.sub (srcVec, p + 1)
                              in
                                RealArray.update (work, 2 * j, xr * ar - xi * ai);
                                RealArray.update (work, 2 * j + 1, xr * ai + xi * ar)
                              end;
                            gather (j + 1)
                          end
                      val () = gather 0
                      val () = runWork ()
                      fun scatter k =
                        if k >= m then ()
                        else
                          let
                            val p = 2 * ((oIdx * m + k) * innerProd + kIdx)
                            val k2 = 2 * k
                            val yr = RealArray.sub (work, shiftOff + k2)
                            val yi = RealArray.sub (work, shiftOff + k2 + 1)
                            val wr = RealVector.sub (wk2m, k2)
                            val wi = RealVector.sub (wk2m, k2 + 1)
                          in
                            RealArray.update (outArr, p, yr * wr - yi * wi);
                            RealArray.update (outArr, p + 1, yr * wi + yi * wr);
                            scatter (k + 1)
                          end
                    in
                      scatter 0;
                      loopInner (kIdx + 1)
                    end
              in
                loopInner 0;
                loopOuter (oIdx + 1)
              end
        in
          loopOuter 0;
          Tensor.fromComplex128RealVector (outShp, RealArray.vector outArr)
        end
    end

  fun execCztPlan (pl : czt_plan) {axis : int} (x : Tensor.c128) : Tensor.c128 =
    execCztPlanCore ("Harmonic.execCztPlan", FftError.defaultLimits, false, pl, axis,
      Tensor.shape x, Tensor.toComplex128RealVector x)

  fun execCztPlanF64 (pl : czt_plan) {axis : int} (x : Tensor.f64) : Tensor.c128 =
    execCztPlanCore ("Harmonic.execCztPlanF64", FftError.defaultLimits, true, pl, axis,
      Tensor.shape x, Tensor.toRealVector x)

  fun czt (opts : czt_opts) (x : Tensor.c128) : Tensor.c128 =
    let
      val ctx = "Harmonic.czt"
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = checkRank (ctx, lim, rk)
      val () = checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val normAx = normalizeAxis (ctx, rk, #axis opts)
      val n = List.nth (shp, normAx)
      val pl = cztPlan {n = n, m = #m opts, w = #w opts, a = #a opts, limits = lim}
    in
      execCztPlanCore (ctx, lim, false, pl, normAx, shp, Tensor.toComplex128RealVector x)
    end

  fun cztF64 (opts : czt_opts) (x : Tensor.f64) : Tensor.c128 =
    let
      val ctx = "Harmonic.cztF64"
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = checkRank (ctx, lim, rk)
      val () = checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val normAx = normalizeAxis (ctx, rk, #axis opts)
      val n = List.nth (shp, normAx)
      val pl = cztPlan {n = n, m = #m opts, w = #w opts, a = #a opts, limits = lim}
    in
      execCztPlanCore (ctx, lim, true, pl, normAx, shp, Tensor.toRealVector x)
    end

  fun cztPoints {m : int, w : Complex.t option, a : Complex.t} : Tensor.c128 =
    let
      val ctx = "Harmonic.cztPoints"
      val () =
        if m <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "m must be positive, got " ^ Int.toString m)
        else if not (Complex.isFinite a) then
          FftError.fail (FftError.InvalidArgument, ctx, "starting point a must be finite")
        else ()
      val _ = checkOutShapeLimits (ctx, FftError.defaultLimits, [m], 2)
      val arr = RealArray.array (2 * m, 0.0)
      val () =
        case w of
          NONE =>
            let
              val dm = Real.fromInt m
              fun lp k =
                if k >= m then ()
                else
                  let
                    val ang = twoPi * Real.fromInt k / dm
                    val pt = Complex.mul (a, {re = Math.cos ang, im = Math.sin ang})
                  in
                    RealArray.update (arr, 2 * k, #re pt);
                    RealArray.update (arr, 2 * k + 1, #im pt);
                    lp (k + 1)
                  end
            in
              lp 0
            end
        | SOME wv =>
            let
              val () =
                if not (Complex.isFinite wv) then
                  FftError.fail (FftError.InvalidArgument, ctx, "step ratio w must be finite")
                else if Real.== (Complex.absSq wv, 0.0) andalso m > 1 then
                  FftError.fail (FftError.InvalidArgument, ctx, "step ratio w cannot be zero for m > 1")
                else ()
              val lnW = if m > 1 then Complex.ln wv else Complex.zero
              fun lp k =
                if k >= m then ()
                else
                  let
                    val pt =
                      if k = 0 then a
                      else Complex.mul (a, Complex.exp (Complex.scale (Real.fromInt (~k), lnW)))
                  in
                    RealArray.update (arr, 2 * k, #re pt);
                    RealArray.update (arr, 2 * k + 1, #im pt);
                    lp (k + 1)
                  end
            in
              lp 0
            end
    in
      Tensor.fromComplex128RealVector ([m], RealArray.vector arr)
    end

  fun buildZoomPlan (ctx : string, n : int, opts : zoom_opts) : czt_plan =
    let
      val f1 = #f1 opts
      val f2 = #f2 opts
      val fs = #fs opts
      val lim = #limits opts
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "input length n must be positive, got " ^ Int.toString n)
        else if not (Real.isFinite f1 andalso Real.isFinite f2 andalso Real.isFinite fs) then
          FftError.fail (FftError.InvalidArgument, ctx, "f1, f2, and fs must be finite")
        else if fs <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "sampling frequency fs must be positive")
        else ()
      val m = case #m opts of SOME v => v | NONE => n
      val () =
        if m <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "output length m must be positive, got " ^ Int.toString m)
        else ()
      val _ = checkCztConvLimits (ctx, lim, n, m)
      val mf = Real.fromInt m
      val scale =
        if m = 1 then 0.0
        else if #endpoint opts then ((f2 - f1) * mf) / (fs * Real.fromInt (m - 1))
        else (f2 - f1) / fs
      val a = Complex.polar (1.0, twoPi * f1 / fs)
      val w = Complex.polar (1.0, ~(twoPi * scale / mf))
      val maxNM = Int.max (n, m)
      val wk2Arr = RealArray.array (2 * maxNM, 0.0)
      fun fillWk2 k =
        if k >= maxNM then ()
        else
          let
            val kf = Real.fromInt k
            val ang = ~(Math.pi * scale * kf * kf / mf)
          in
            RealArray.update (wk2Arr, 2 * k, Math.cos ang);
            RealArray.update (wk2Arr, 2 * k + 1, Math.sin ang);
            fillWk2 (k + 1)
          end
      val () = fillWk2 0
      val awk2Arr = RealArray.array (2 * n, 0.0)
      val f1OverFs = f1 / fs
      fun fillAwk2 k =
        if k >= n then ()
        else
          let
            val ang = ~(twoPi * f1OverFs * Real.fromInt k)
            val ar = Math.cos ang
            val ai = Math.sin ang
            val wr = RealArray.sub (wk2Arr, 2 * k)
            val wi = RealArray.sub (wk2Arr, 2 * k + 1)
          in
            RealArray.update (awk2Arr, 2 * k, ar * wr - ai * wi);
            RealArray.update (awk2Arr, 2 * k + 1, ar * wi + ai * wr);
            fillAwk2 (k + 1)
          end
      val () = fillAwk2 0
    in
      assembleCztPlan (ctx, lim, n, m, a, w, wk2Arr, awk2Arr)
    end

  fun zoomFft (opts : zoom_opts) (x : Tensor.c128) : Tensor.c128 =
    let
      val ctx = "Harmonic.zoomFft"
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = checkRank (ctx, lim, rk)
      val () = checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val normAx = normalizeAxis (ctx, rk, #axis opts)
      val n = List.nth (shp, normAx)
      val pl = buildZoomPlan (ctx, n, opts)
    in
      execCztPlanCore (ctx, lim, false, pl, normAx, shp, Tensor.toComplex128RealVector x)
    end

  fun zoomFftF64 (opts : zoom_opts) (x : Tensor.f64) : Tensor.c128 =
    let
      val ctx = "Harmonic.zoomFftF64"
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = checkRank (ctx, lim, rk)
      val () = checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val normAx = normalizeAxis (ctx, rk, #axis opts)
      val n = List.nth (shp, normAx)
      val pl = buildZoomPlan (ctx, n, opts)
    in
      execCztPlanCore (ctx, lim, true, pl, normAx, shp, Tensor.toRealVector x)
    end

  fun zoomFftPoints {f1 : real, f2 : real, m : int, fs : real, endpoint : bool} : Tensor.c128 =
    let
      val ctx = "Harmonic.zoomFftPoints"
      val () =
        if m <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "m must be positive, got " ^ Int.toString m)
        else if not (Real.isFinite f1 andalso Real.isFinite f2 andalso Real.isFinite fs) then
          FftError.fail (FftError.InvalidArgument, ctx, "f1, f2, and fs must be finite")
        else if fs <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "sampling frequency fs must be positive")
        else ()
      val _ = checkOutShapeLimits (ctx, FftError.defaultLimits, [m], 2)
      val step =
        if m = 1 then 0.0
        else if endpoint then (f2 - f1) / Real.fromInt (m - 1)
        else (f2 - f1) / Real.fromInt m
      val arr = RealArray.array (2 * m, 0.0)
      fun lp k =
        if k >= m then ()
        else
          let
            val fk = f1 + Real.fromInt k * step
            val ang = twoPi * fk / fs
          in
            RealArray.update (arr, 2 * k, Math.cos ang);
            RealArray.update (arr, 2 * k + 1, Math.sin ang);
            lp (k + 1)
          end
      val () = lp 0
    in
      Tensor.fromComplex128RealVector ([m], RealArray.vector arr)
    end

  (* ---- Discrete Hartley Transform ---- *)

  fun dhtArrayAxisPass (ctx : string, forward : bool, nOpt : int option, ax : int,
                        nm : FftPlan.norm, lim : FftError.limits)
                       (shp : int list, srcVec : RealVector.vector) : int list * RealVector.vector =
    let
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val n = case nOpt of SOME v => v | NONE => inLen
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "DHT length must be positive, got " ^ Int.toString n)
        else ()
      val outShp = replaceAt (shp, ax, n)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 1)
      val rfftPl = FftPlan.planRfftWithLimits lim n
    in
      if outElems = 0 then (outShp, RealVector.fromList [])
      else
        let
          val sc = FftPlan.allocRfftScratch rfftPl
          val half = n div 2 + 1
          val scFac = scaleFactor (n, forward, nm)
          val copyLen = Int.min (inLen, n)
          val inFiber = RealArray.array (n, 0.0)
          val cplxBuf = RealArray.array (2 * half, 0.0)
          val outArr = RealArray.array (outElems, 0.0)
          fun runDhtFiber () =
            let
              val () = zeroReals (inFiber, copyLen, n - copyLen)
              val () =
                FftPlan.execRfftInto (rfftPl, sc) {norm = FftPlan.Unnormalized}
                  {src = RealArray.vector inFiber, dst = cplxBuf}
            in
              ()
            end
          fun writePositives (dstArr, dstBase, stride) =
            let
              val () = RealArray.update (dstArr, dstBase, scFac * RealArray.sub (cplxBuf, 0))
              fun lp1 k =
                if k >= half then ()
                else
                  let
                    val re = RealArray.sub (cplxBuf, 2 * k)
                    val im = RealArray.sub (cplxBuf, 2 * k + 1)
                  in
                    RealArray.update (dstArr, dstBase + k * stride, scFac * (re - im));
                    lp1 (k + 1)
                  end
              fun lp2 k =
                if k >= n then ()
                else
                  let
                    val m = n - k
                    val re = RealArray.sub (cplxBuf, 2 * m)
                    val im = RealArray.sub (cplxBuf, 2 * m + 1)
                  in
                    RealArray.update (dstArr, dstBase + k * stride, scFac * (re + im));
                    lp2 (k + 1)
                  end
            in
              lp1 1;
              lp2 half
            end
          fun loopOuter oIdx =
            if oIdx >= outerProd then ()
            else if innerProd = 1 then
              let
                val srcBase = oIdx * inLen
                val dstBase = oIdx * n
              in
                copyRealsFromVec (srcVec, srcBase, inFiber, 0, copyLen);
                runDhtFiber ();
                writePositives (outArr, dstBase, 1);
                loopOuter (oIdx + 1)
              end
            else
              let
                fun loopInner kIdx =
                  if kIdx >= innerProd then ()
                  else
                    let
                      fun gather j =
                        if j >= copyLen then ()
                        else (
                          RealArray.update (inFiber, j,
                            RealVector.sub (srcVec, (oIdx * inLen + j) * innerProd + kIdx));
                          gather (j + 1)
                        )
                    in
                      gather 0;
                      runDhtFiber ();
                      writePositives (outArr, oIdx * n * innerProd + kIdx, innerProd);
                      loopInner (kIdx + 1)
                    end
              in
                loopInner 0;
                loopOuter (oIdx + 1)
              end
        in
          loopOuter 0;
          (outShp, RealArray.vector outArr)
        end
    end

  fun dht1dCore (ctx : string, forward : bool, opts : Fft.opts1d, x : Tensor.f64) : Tensor.f64 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = checkRank (ctx, lim, rk)
      val () = checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val normAx = normalizeAxis (ctx, rk, #axis opts)
      val (outShp, outVec) =
        dhtArrayAxisPass (ctx, forward, #n opts, normAx, #norm opts, lim)
          (shp, Tensor.toRealVector x)
    in
      Tensor.fromRealVector (outShp, outVec)
    end

  fun dhtOpts opts x = dht1dCore ("Harmonic.dhtOpts", true, opts, x)
  fun idhtOpts opts x = dht1dCore ("Harmonic.idhtOpts", false, opts, x)
  fun dht x = dht1dCore ("Harmonic.dht", true, Fft.defaultOpts1d, x)
  fun idht x = dht1dCore ("Harmonic.idht", false, Fft.defaultOpts1d, x)

  fun dhtnCore (ctx : string, forward : bool, opts : Fft.optsNd, x : Tensor.f64) : Tensor.f64 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = checkRank (ctx, lim, rk)
      val () = checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
    in
      if null specs then Tensor.copy x
      else
        let
          fun precheck ([], curShp) = curShp
            | precheck ((ax, nOpt) :: rest, curShp) =
                let
                  val inLen = List.nth (curShp, ax)
                  val n = case nOpt of SOME v => v | NONE => inLen
                  val () =
                    if n <= 0 then
                      FftError.fail (FftError.InvalidLength, ctx,
                        "DHT length must be positive, got " ^ Int.toString n)
                    else ()
                  val nextShp = replaceAt (curShp, ax, n)
                  val _ = checkOutShapeLimits (ctx, lim, nextShp, 1)
                  val _ = FftPlan.planRfftWithLimits lim n
                in
                  precheck (rest, nextShp)
                end
          val finalShp = precheck (specs, shp)
          val finalElems = checkOutShapeLimits (ctx, lim, finalShp, 1)
        in
          if finalElems = 0 then Tensor.zeros TensorDtype.f64 finalShp
          else
            let
              val (_, outVec) =
                List.foldl (fn ((ax, nOpt), (curShp, curVec)) =>
                  dhtArrayAxisPass (ctx, forward, nOpt, ax, #norm opts, lim) (curShp, curVec))
                  (shp, Tensor.toRealVector x) specs
            in
              Tensor.fromRealVector (finalShp, outVec)
            end
        end
    end

  fun dhtn opts x = dhtnCore ("Harmonic.dhtn", true, opts, x)
  fun idhtn opts x = dhtnCore ("Harmonic.idhtn", false, opts, x)

  fun dht2 x =
    let
      val rk = Tensor.rank x
    in
      if rk < 2 then
        FftError.fail (FftError.InvalidShape, "Harmonic.dht2",
          "expected tensor of rank >= 2, got rank " ^ Int.toString rk)
      else
        dhtnCore ("Harmonic.dht2", true,
          {s = NONE, axes = SOME [~2, ~1], norm = FftPlan.Backward, limits = FftError.defaultLimits}, x)
    end

  fun idht2 x =
    let
      val rk = Tensor.rank x
    in
      if rk < 2 then
        FftError.fail (FftError.InvalidShape, "Harmonic.idht2",
          "expected tensor of rank >= 2, got rank " ^ Int.toString rk)
      else
        dhtnCore ("Harmonic.idht2", false,
          {s = NONE, axes = SOME [~2, ~1], norm = FftPlan.Backward, limits = FftError.defaultLimits}, x)
    end

  (* ---- Fast Walsh-Hadamard Transform ---- *)

  fun isPowerOfTwo (n : int) : bool =
    n >= 1 andalso Word.andb (Word.fromInt n, Word.fromInt (n - 1)) = 0w0

  fun log2Exact (n : int) : int =
    let
      fun lp (p, k) = if p >= n then k else lp (p * 2, k + 1)
    in
      lp (1, 0)
    end

  fun bitRev (bits : int, x : int) : int =
    let
      fun lp (b, v, acc) =
        if b >= bits then acc
        else lp (b + 1, v div 2, acc * 2 + (v mod 2))
    in
      lp (0, x, 0)
    end

  fun fwhtPermIndex (order : fwht_order, bits : int, r : int) : int =
    case order of
      Natural => r
    | Dyadic => bitRev (bits, r)
    | Sequency =>
        let
          val wr = Word.fromInt r
          val gray = Word.toInt (Word.xorb (wr, Word.>> (wr, 0w1)))
        in
          bitRev (bits, gray)
        end

  fun fwhtNaturalRealInPlace (arr : RealArray.array, n : int) : unit =
    let
      fun stage h =
        if h >= n then ()
        else
          let
            val step = 2 * h
            fun outer i =
              if i >= n then ()
              else
                let
                  fun inner j =
                    if j >= h then ()
                    else
                      let
                        val u = RealArray.sub (arr, i + j)
                        val v = RealArray.sub (arr, i + j + h)
                      in
                        RealArray.update (arr, i + j, u + v);
                        RealArray.update (arr, i + j + h, u - v);
                        inner (j + 1)
                      end
                in
                  inner 0;
                  outer (i + step)
                end
          in
            outer 0;
            stage step
          end
    in
      stage 1
    end

  fun fwhtCore (ctx : string, forward : bool, order : fwht_order, opts : Fft.opts1d, x : Tensor.f64) : Tensor.f64 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val () = checkRank (ctx, lim, rk)
      val () = checkElements (ctx, lim, IntInf.fromInt (Tensor.size x))
      val normAx = normalizeAxis (ctx, rk, #axis opts)
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, normAx)
      val n = case #n opts of SOME v => v | NONE => inLen
      val () =
        if not (isPowerOfTwo n) then
          FftError.fail (FftError.InvalidLength, ctx,
            "FWHT length must be a positive power of 2, got " ^ Int.toString n)
        else ()
      val outShp = replaceAt (shp, normAx, n)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, 1)
    in
      if outElems = 0 then Tensor.zeros TensorDtype.f64 outShp
      else
        let
          val bits = log2Exact n
          val scFac = scaleFactor (n, forward, #norm opts)
          val copyLen = Int.min (inLen, n)
          val srcVec = Tensor.toRealVector x
          val work = RealArray.array (n, 0.0)
          val outArr = RealArray.array (outElems, 0.0)
          val permLut =
            case order of
              Natural => Vector.fromList []
            | _ => Vector.tabulate (n, fn r => fwhtPermIndex (order, bits, r))
          fun execFiber (readAt : int -> real, writeAt : int * real -> unit) : unit =
            case (forward, order) of
              (_, Natural) =>
                let
                  fun load j =
                    if j >= copyLen then ()
                    else (RealArray.update (work, j, readAt j); load (j + 1))
                  val () = load 0
                  val () = zeroReals (work, copyLen, n - copyLen)
                  val () = fwhtNaturalRealInPlace (work, n)
                  fun store r =
                    if r >= n then ()
                    else (writeAt (r, scFac * RealArray.sub (work, r)); store (r + 1))
                in
                  store 0
                end
            | (true, _) =>
                let
                  fun load j =
                    if j >= copyLen then ()
                    else (RealArray.update (work, j, readAt j); load (j + 1))
                  val () = load 0
                  val () = zeroReals (work, copyLen, n - copyLen)
                  val () = fwhtNaturalRealInPlace (work, n)
                  fun store r =
                    if r >= n then ()
                    else (
                      writeAt (r, scFac * RealArray.sub (work, Vector.sub (permLut, r)));
                      store (r + 1)
                    )
                in
                  store 0
                end
            | (false, _) =>
                let
                  val () = zeroReals (work, 0, n)
                  fun load r =
                    if r >= copyLen then ()
                    else (
                      RealArray.update (work, Vector.sub (permLut, r), readAt r);
                      load (r + 1)
                    )
                  val () = load 0
                  val () = fwhtNaturalRealInPlace (work, n)
                  fun store r =
                    if r >= n then ()
                    else (writeAt (r, scFac * RealArray.sub (work, r)); store (r + 1))
                in
                  store 0
                end
          fun loopOuter oIdx =
            if oIdx >= outerProd then ()
            else if innerProd = 1 then
              let
                val srcBase = oIdx * inLen
                val dstBase = oIdx * n
              in
                execFiber (
                  fn j => RealVector.sub (srcVec, srcBase + j),
                  fn (r, v) => RealArray.update (outArr, dstBase + r, v)
                );
                loopOuter (oIdx + 1)
              end
            else
              let
                fun loopInner kIdx =
                  if kIdx >= innerProd then ()
                  else (
                    execFiber (
                      fn j => RealVector.sub (srcVec, (oIdx * inLen + j) * innerProd + kIdx),
                      fn (r, v) => RealArray.update (outArr, (oIdx * n + r) * innerProd + kIdx, v)
                    );
                    loopInner (kIdx + 1)
                  )
              in
                loopInner 0;
                loopOuter (oIdx + 1)
              end
        in
          loopOuter 0;
          Tensor.fromRealVector (outShp, RealArray.vector outArr)
        end
    end

  fun fwhtOpts order opts x = fwhtCore ("Harmonic.fwhtOpts", true, order, opts, x)
  fun ifwhtOpts order opts x = fwhtCore ("Harmonic.ifwhtOpts", false, order, opts, x)
  fun fwht order x = fwhtCore ("Harmonic.fwht", true, order, Fft.defaultOpts1d, x)
  fun ifwht order x = fwhtCore ("Harmonic.ifwht", false, order, Fft.defaultOpts1d, x)

  fun fwhtI64 (order : fwht_order) (v : Int64.int vector) : Int64.int vector =
    let
      val ctx = "Harmonic.fwhtI64"
      val n = Vector.length v
      val () =
        if not (isPowerOfTwo n) then
          FftError.fail (FftError.InvalidLength, ctx,
            "FWHT length must be a positive power of 2, got " ^ Int.toString n)
        else checkElements (ctx, FftError.defaultLimits, IntInf.fromInt n)
      val arr = Array.tabulate (n, fn i => Vector.sub (v, i))
      fun stage h =
        if h >= n then ()
        else
          let
            val step = 2 * h
            fun outer i =
              if i >= n then ()
              else
                let
                  fun inner j =
                    if j >= h then ()
                    else
                      let
                        val x = Array.sub (arr, i + j)
                        val y = Array.sub (arr, i + j + h)
                      in
                        Array.update (arr, i + j, Int64.+ (x, y));
                        Array.update (arr, i + j + h, Int64.- (x, y));
                        inner (j + 1)
                      end
                in
                  inner 0;
                  outer (i + step)
                end
          in
            outer 0;
            stage step
          end
      val () = stage 1
    in
      case order of
        Natural => Array.vector arr
      | _ =>
          let val bits = log2Exact n
          in Vector.tabulate (n, fn r => Array.sub (arr, fwhtPermIndex (order, bits, r)))
          end
    end

  fun fwhtIntInf (order : fwht_order) (v : IntInf.int vector) : IntInf.int vector =
    let
      val ctx = "Harmonic.fwhtIntInf"
      val n = Vector.length v
      val () =
        if not (isPowerOfTwo n) then
          FftError.fail (FftError.InvalidLength, ctx,
            "FWHT length must be a positive power of 2, got " ^ Int.toString n)
        else checkElements (ctx, FftError.defaultLimits, IntInf.fromInt n)
      val arr = Array.tabulate (n, fn i => Vector.sub (v, i))
      fun stage h =
        if h >= n then ()
        else
          let
            val step = 2 * h
            fun outer i =
              if i >= n then ()
              else
                let
                  fun inner j =
                    if j >= h then ()
                    else
                      let
                        val x = Array.sub (arr, i + j)
                        val y = Array.sub (arr, i + j + h)
                      in
                        Array.update (arr, i + j, IntInf.+ (x, y));
                        Array.update (arr, i + j + h, IntInf.- (x, y));
                        inner (j + 1)
                      end
                in
                  inner 0;
                  outer (i + step)
                end
          in
            outer 0;
            stage step
          end
      val () = stage 1
    in
      case order of
        Natural => Array.vector arr
      | _ =>
          let val bits = log2Exact n
          in Vector.tabulate (n, fn r => Array.sub (arr, fwhtPermIndex (order, bits, r)))
          end
    end

  (* ---- Complex Lanczos ln Gamma & Hamilton FFTLog ---- *)

  (* Godfrey Lanczos coefficients (g = 7, N = 9) matching scipy/libm precision. *)
  val lanczosP : real vector = Vector.fromList [
    0.99999999999980993,
    676.5203681218851,
    ~1259.1392167224028,
    771.32342877765313,
    ~176.61502916214059,
    12.507343278686905,
    ~0.13857109526572012,
    9.9843695780195716e~6,
    1.5056327351493116e~7
  ]

  fun lanczosLogGammaRight (z : Complex.t) : Complex.t =
    let
      val w = Complex.sub (z, Complex.one)
      fun sumLoop (k, acc : Complex.t) =
        if k >= 9 then acc
        else
          let
            val pk = Vector.sub (lanczosP, k)
            val denom = Complex.add (w, Complex.fromReal (Real.fromInt k))
            val term = Complex.divide (Complex.fromReal pk, denom)
          in
            sumLoop (k + 1, Complex.add (acc, term))
          end
      val x = sumLoop (1, Complex.fromReal (Vector.sub (lanczosP, 0)))
      val tVal = Complex.add (w, Complex.fromReal 7.5)
      val wHalf = Complex.add (w, Complex.fromReal 0.5)
    in
      Complex.add (Complex.sub (Complex.mul (wHalf, Complex.ln tVal), tVal),
                   Complex.add (Complex.fromReal lnSqrtTwoPi, Complex.ln x))
    end

  fun logGammaUpperHalf (z as {re = x, im = y} : Complex.t) : Complex.t =
    if x >= 0.5 then lanczosLogGammaRight z
    else
      let
        val k = Real.realFloor x
        val r = x - k
        val logSinBase =
          if y > 20.0 then
            let
              val e = Complex.exp {re = ~twoPi * y, im = twoPi * r}
              val corr = Complex.ln (Complex.sub (Complex.one, e))
            in
              Complex.add (
                {re = Math.pi * y - ln2, im = 0.5 * Math.pi - Math.pi * r},
                corr
              )
            end
          else
            let
              val pr = Math.pi * r
              val py = Math.pi * y
              val s = {
                re = Math.sin pr * Math.cosh py,
                im = Math.cos pr * Math.sinh py
              }
            in
              Complex.ln s
            end
        val logSin = Complex.sub (logSinBase, {re = 0.0, im = Math.pi * k})
        val lgRef = lanczosLogGammaRight (Complex.sub (Complex.one, z))
      in
        Complex.sub (Complex.fromReal lnPi, Complex.add (logSin, lgRef))
      end

  fun isNonPosInt (r : real) : bool =
    r <= 0.0 andalso Real.== (r, Real.realFloor r)

  fun fhtU0Special (xp : real, xm : real, q : real) : real =
    let
      val npXp = isNonPosInt xp
      val npXm = isNonPosInt xm
    in
      if npXp andalso npXm then
        let
          val a = Real.round (~xp)
          val b = Real.round (~xm)
          val sgn = if ((b - a) mod 2) = 0 then 1.0 else ~1.0
          val ratio = Math.exp (Special.lgamma (Real.fromInt (b + 1))
                                - Special.lgamma (Real.fromInt (a + 1)))
        in
          Math.exp (ln2 * q) * sgn * ratio
        end
      else if npXp then
        Real.posInf
      else if npXm then
        0.0
      else
        let
          val lgP = logGammaUpperHalf {re = xp, im = 0.0}
          val lgM = logGammaUpperHalf {re = xm, im = 0.0}
          val z = Complex.exp {re = (#re lgP - #re lgM) + ln2 * q, im = #im lgP + #im lgM}
        in
          #re z
        end
    end

  fun fhtCoeffs (n : int, dln : real, mu : real, offset : real, bias : real) : RealVector.vector =
    let
      val half = n div 2 + 1
      val xp = 0.5 * (mu + 1.0 + bias)
      val xm = 0.5 * (mu + 1.0 - bias)
      val denom = Real.fromInt n * dln
      val uArr = RealArray.array (2 * half, 0.0)
      fun fill m =
        if m >= half then ()
        else
          let
            val ym = Math.pi * Real.fromInt m / denom
            val up = logGammaUpperHalf {re = xp, im = ym}
            val um = logGammaUpperHalf {re = xm, im = ym}
            val reLog = (#re up - #re um) + ln2 * bias
            val imLog = (#im up + #im um) + 2.0 * ym * (ln2 - offset)
            val mag = Math.exp reLog
            val ur = mag * Math.cos imLog
            val ui = mag * Math.sin imLog
          in
            RealArray.update (uArr, 2 * m, ur);
            RealArray.update (uArr, 2 * m + 1, ui);
            fill (m + 1)
          end
      val () = fill 0
      val u0r = RealArray.sub (uArr, 0)
      val u0i = RealArray.sub (uArr, 1)
      val () =
        if isNonPosInt xp orelse isNonPosInt xm
           orelse not (Real.isFinite u0r andalso Real.isFinite u0i)
        then (
          RealArray.update (uArr, 0, fhtU0Special (xp, xm, bias));
          RealArray.update (uArr, 1, 0.0)
        ) else ()
      val () = RealArray.update (uArr, 2 * (half - 1) + 1, 0.0)
    in
      RealArray.vector uArr
    end

  fun fhtOffset {dln : real, mu : real, initial : real, bias : real} : real =
    let
      val ctx = "Harmonic.fhtOffset"
      val () =
        if not (Real.isFinite dln andalso Real.isFinite mu
                andalso Real.isFinite initial andalso Real.isFinite bias) then
          FftError.fail (FftError.InvalidArgument, ctx,
            "dln, mu, initial, and bias must be finite")
        else if dln <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "logarithmic spacing dln must be positive")
        else ()
      val xp = 0.5 * (mu + 1.0 + bias)
      val xm = 0.5 * (mu + 1.0 - bias)
      val y = Math.pi / (2.0 * dln)
      val zp = logGammaUpperHalf {re = xp, im = y}
      val zm = logGammaUpperHalf {re = xm, im = y}
      val arg = (ln2 - initial) / dln + (#im zp + #im zm) / Math.pi
    in
      initial + (arg - Real.realRound arg) * dln
    end

  fun fhtLogCore (ctx : string, inverse : bool, opts : fht_opts, a : Tensor.f64) : Tensor.f64 =
    let
      val dln = #dln opts
      val mu = #mu opts
      val offset = #offset opts
      val bias = #bias opts
      val lim = #limits opts
      val () =
        if not (Real.isFinite dln andalso Real.isFinite mu
                andalso Real.isFinite offset andalso Real.isFinite bias) then
          FftError.fail (FftError.InvalidArgument, ctx,
            "dln, mu, offset, and bias must be finite")
        else if dln <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "logarithmic spacing dln must be positive")
        else ()
      val shp = Tensor.shape a
      val rk = List.length shp
      val () = checkRank (ctx, lim, rk)
      val () = checkElements (ctx, lim, IntInf.fromInt (Tensor.size a))
      val normAx = normalizeAxis (ctx, rk, #axis opts)
      val (outerProd, n, innerProd) = splitShapeAround (shp, normAx)
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "FFTLog axis length must be positive, got " ^ Int.toString n)
        else ()
      val outElems = checkOutShapeLimits (ctx, lim, shp, 1)
      val rfftPl = FftPlan.planRfftWithLimits lim n
    in
      if outElems = 0 then Tensor.zeros TensorDtype.f64 shp
      else
        let
          val sc = FftPlan.allocRfftScratch rfftPl
          val half = n div 2 + 1
          val uVec = fhtCoeffs (n, dln, mu, offset, bias)
          val multArr = RealArray.array (2 * half, 0.0)
          val () =
            if not inverse then
              let
                val u0r = RealVector.sub (uVec, 0)
                val u0i = RealVector.sub (uVec, 1)
                val () =
                  if not (Real.isFinite u0r andalso Real.isFinite u0i) then (
                    RealArray.update (multArr, 0, 0.0);
                    RealArray.update (multArr, 1, 0.0)
                  ) else (
                    RealArray.update (multArr, 0, u0r);
                    RealArray.update (multArr, 1, u0i)
                  )
                fun fill k =
                  if k >= half then ()
                  else (
                    RealArray.update (multArr, 2 * k, RealVector.sub (uVec, 2 * k));
                    RealArray.update (multArr, 2 * k + 1, RealVector.sub (uVec, 2 * k + 1));
                    fill (k + 1)
                  )
              in
                fill 1
              end
            else
              let
                val u0r = RealVector.sub (uVec, 0)
                val u0i = RealVector.sub (uVec, 1)
                val () =
                  if (Real.== (u0r, 0.0) andalso Real.== (u0i, 0.0))
                     orelse not (Real.isFinite u0r andalso Real.isFinite u0i)
                  then (
                    RealArray.update (multArr, 0, 0.0);
                    RealArray.update (multArr, 1, 0.0)
                  ) else
                    let val q0 = Complex.divide (Complex.one, {re = u0r, im = ~u0i})
                    in
                      RealArray.update (multArr, 0, #re q0);
                      RealArray.update (multArr, 1, #im q0)
                    end
                fun fill k =
                  if k >= half then ()
                  else
                    let
                      val ur = RealVector.sub (uVec, 2 * k)
                      val ui = RealVector.sub (uVec, 2 * k + 1)
                      val qk = Complex.divide (Complex.one, {re = ur, im = ~ui})
                    in
                      RealArray.update (multArr, 2 * k, #re qk);
                      RealArray.update (multArr, 2 * k + 1, #im qk);
                      fill (k + 1)
                    end
              in
                fill 1
              end
          val hasBias = not (Real.== (bias, 0.0))
          val jc = 0.5 * Real.fromInt (n - 1)
          val inWeight =
            if not hasBias then Vector.fromList []
            else Vector.tabulate (n, fn j =>
              let val xj = (Real.fromInt j - jc) * dln
              in
                if not inverse then Math.exp (~bias * xj)
                else Math.exp (bias * (xj + offset))
              end)
          val outWeight =
            if not hasBias then Vector.fromList []
            else Vector.tabulate (n, fn j =>
              let val xj = (Real.fromInt j - jc) * dln
              in
                if not inverse then Math.exp (~bias * (xj + offset))
                else Math.exp (bias * xj)
              end)
          val srcVec = Tensor.toRealVector a
          val inFiber = RealArray.array (n, 0.0)
          val cplxBuf = RealArray.array (2 * half, 0.0)
          val outFiber = RealArray.array (n, 0.0)
          val outArr = RealArray.array (outElems, 0.0)
          fun transformFiber (readAt : int -> real, writeAt : int * real -> unit) : unit =
            let
              fun load j =
                if j >= n then ()
                else
                  let
                    val v = readAt j
                    val w = if hasBias then v * Vector.sub (inWeight, j) else v
                  in
                    RealArray.update (inFiber, j, w);
                    load (j + 1)
                  end
              val () = load 0
              val () =
                FftPlan.execRfftInto (rfftPl, sc) {norm = FftPlan.Unnormalized}
                  {src = RealArray.vector inFiber, dst = cplxBuf}
              fun mulU k =
                if k >= half then ()
                else
                  let
                    val k2 = 2 * k
                    val ar = RealArray.sub (cplxBuf, k2)
                    val ai = RealArray.sub (cplxBuf, k2 + 1)
                    val mr = RealArray.sub (multArr, k2)
                    val mi = RealArray.sub (multArr, k2 + 1)
                  in
                    RealArray.update (cplxBuf, k2, ar * mr - ai * mi);
                    RealArray.update (cplxBuf, k2 + 1, ar * mi + ai * mr);
                    mulU (k + 1)
                  end
              val () = mulU 0
              val () =
                FftPlan.execIrfftInto (rfftPl, sc) {norm = FftPlan.Backward}
                  {src = RealArray.vector cplxBuf, dst = outFiber}
              fun store j =
                if j >= n then ()
                else
                  let
                    val v = RealArray.sub (outFiber, n - 1 - j)
                    val w = if hasBias then v * Vector.sub (outWeight, j) else v
                  in
                    writeAt (j, w);
                    store (j + 1)
                  end
            in
              store 0
            end
          fun loopOuter oIdx =
            if oIdx >= outerProd then ()
            else if innerProd = 1 then
              let val base = oIdx * n
              in
                transformFiber (
                  fn j => RealVector.sub (srcVec, base + j),
                  fn (j, v) => RealArray.update (outArr, base + j, v)
                );
                loopOuter (oIdx + 1)
              end
            else
              let
                fun loopInner kIdx =
                  if kIdx >= innerProd then ()
                  else (
                    transformFiber (
                      fn j => RealVector.sub (srcVec, (oIdx * n + j) * innerProd + kIdx),
                      fn (j, v) => RealArray.update (outArr, (oIdx * n + j) * innerProd + kIdx, v)
                    );
                    loopInner (kIdx + 1)
                  )
              in
                loopInner 0;
                loopOuter (oIdx + 1)
              end
        in
          loopOuter 0;
          Tensor.fromRealVector (shp, RealArray.vector outArr)
        end
    end

  fun fhtLog opts a = fhtLogCore ("Harmonic.fhtLog", false, opts, a)
  fun ifhtLog opts A = fhtLogCore ("Harmonic.ifhtLog", true, opts, A)
end
