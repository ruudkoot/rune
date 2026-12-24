(* Discrete Cosine and Sine Transforms (DCT I-IV, DST I-IV) in 1-D, 2-D,
   and N-D over `F64` and `F32` tensors, plus 50%-overlap TDAC Modified Discrete
   Cosine Transform (`mdct`, `imdct`, `mdctFrames`, `imdctFrames`).

   Implements: DCT *)
structure Dct :> DCT =
struct
  datatype kind = Type1 | Type2 | Type3 | Type4
  datatype norm = datatype FftPlan.norm

  datatype mdct_window =
      MdctSine
    | MdctKbd of real
    | MdctVorbis
    | MdctCustom of Tensor.f64

  type opts1d = {
    kind : kind,
    n : int option,
    axis : int,
    norm : norm,
    limits : FftError.limits
  }

  type optsNd = {
    kind : kind,
    s : int list option,
    axes : int list option,
    norm : norm,
    limits : FftError.limits
  }

  val defaultOpts1d : opts1d = {
    kind = Type2,
    n = NONE,
    axis = ~1,
    norm = Backward,
    limits = FftError.defaultLimits
  }

  val defaultOptsNd : optsNd = {
    kind = Type2,
    s = NONE,
    axes = NONE,
    norm = Backward,
    limits = FftError.defaultLimits
  }

  val sqrt2 : real = Math.sqrt 2.0
  val invSqrt2 : real = Math.sqrt 0.5

  val maxIntInf : IntInf.int =
    IntInf.fromInt (case Int.maxInt of SOME m => m | NONE => 1073741823)
  val maxRealArrInf : IntInf.int = IntInf.fromInt RealArray.maxLen
  val maxRealVecInf : IntInf.int = IntInf.fromInt RealVector.maxLen
  val maxWord8ArrInf : IntInf.int = IntInf.fromInt Word8Array.maxLen
  val maxWord8VecInf : IntInf.int = IntInf.fromInt Word8Vector.maxLen

  (* ---- Validation, Limits & Axis Helpers ---- *)

  fun prodShapeInf (shp : int list) : IntInf.int =
    List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) shp

  fun checkOutShapeLimits (ctx : string, lim : FftError.limits, shp : int list,
                           isF32 : bool) : int =
    let
      val rk = List.length shp
      val () =
        if rk > #maxRank lim then
          FftError.fail (FftError.LimitExceeded, ctx,
            "rank " ^ Int.toString rk ^ " exceeds maxRank (" ^ Int.toString (#maxRank lim) ^ ")")
        else ()
      val elemsInf = prodShapeInf shp
      val () =
        if IntInf.> (elemsInf, #maxElements lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString elemsInf ^ " exceeds maxElements ("
            ^ IntInf.toString (#maxElements lim) ^ ")")
        else if IntInf.> (elemsInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString elemsInf ^ " exceeds machine int range")
        else if IntInf.> (elemsInf, maxRealArrInf) orelse IntInf.> (elemsInf, maxRealVecInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString elemsInf ^ " exceeds RealArray/RealVector maxLen")
        else ()
      val () =
        if isF32 then
          let
            val bytesInf = IntInf.* (IntInf.fromInt 4, elemsInf)
          in
            if IntInf.> (bytesInf, maxWord8ArrInf) orelse IntInf.> (bytesInf, maxWord8VecInf) then
              FftError.fail (FftError.LimitExceeded, ctx,
                "byte buffer size " ^ IntInf.toString bytesInf ^ " exceeds Word8Array/Word8Vector maxLen")
            else ()
          end
        else ()
    in
      IntInf.toInt elemsInf
    end

  fun checkLimitsOnly (ctx : string, lim : FftError.limits, nInf : IntInf.int, bytesPerElem : int) : int =
    let
      val () =
        if IntInf.> (nInf, #maxElements lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "length " ^ IntInf.toString nInf ^ " exceeds maxElements ("
            ^ IntInf.toString (#maxElements lim) ^ ")")
        else if IntInf.> (nInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "length " ^ IntInf.toString nInf ^ " exceeds machine int range")
        else if IntInf.> (nInf, maxRealArrInf) orelse IntInf.> (nInf, maxRealVecInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "length " ^ IntInf.toString nInf ^ " exceeds RealArray/RealVector maxLen")
        else ()
      val bytesInf = IntInf.* (IntInf.fromInt bytesPerElem, nInf)
    in
      if IntInf.> (bytesInf, #maxPlanBytes lim) then
        FftError.fail (FftError.LimitExceeded, ctx,
          "plan memory " ^ IntInf.toString bytesInf ^ " bytes exceeds maxPlanBytes ("
          ^ IntInf.toString (#maxPlanBytes lim) ^ ")")
      else IntInf.toInt nInf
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

  fun kindToInt (k : kind) : int =
    case k of
      Type1 => 1
    | Type2 => 2
    | Type3 => 3
    | Type4 => 4

  fun invertKind (k : kind) : kind =
    case k of
      Type1 => Type1
    | Type2 => Type3
    | Type3 => Type2
    | Type4 => Type4

  fun logicalDftLenInf (isDst : bool, k : kind, n : int) : IntInf.int =
    let
      val ni = IntInf.fromInt n
    in
      case k of
        Type1 =>
          if isDst then IntInf.* (IntInf.fromInt 2, IntInf.+ (ni, IntInf.fromInt 1))
          else IntInf.* (IntInf.fromInt 2, IntInf.- (ni, IntInf.fromInt 1))
      | _ => IntInf.* (IntInf.fromInt 2, ni)
    end

  fun validateTransformLength (ctx : string, isDst : bool, k : kind, n : int, lim : FftError.limits) : unit =
    let
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "transform length must be positive, got " ^ Int.toString n)
        else if (not isDst) andalso k = Type1 andalso n < 2 then
          FftError.fail (FftError.InvalidLength, ctx,
            "DCT-I requires length >= 2, got " ^ Int.toString n)
        else ()
      val lInf = logicalDftLenInf (isDst, k, n)
      val _ = checkLimitsOnly (ctx, lim, IntInf.max (IntInf.fromInt n, lInf), 16)
    in
      ()
    end

  (* ---- Array & Byte Helpers ---- *)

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

  fun scaleRealArr (arr : RealArray.array, len : int, sc : real) : unit =
    if Real.== (sc, 1.0) then ()
    else
      let
        fun lp i =
          if i >= len then ()
          else (RealArray.update (arr, i, sc * RealArray.sub (arr, i)); lp (i + 1))
      in
        lp 0
      end

  fun packRealArrToF32Bytes (src : RealArray.array, nF32 : int) : Word8Vector.vector =
    let
      val outBytes = Word8Array.array (nF32 * 4, 0w0)
      fun lp i =
        if i >= nF32 then ()
        else (
          PackReal32Little.update (outBytes, i,
            Real32.fromLarge IEEEReal.TO_NEAREST (RealArray.sub (src, i)));
          lp (i + 1)
        )
      val () = lp 0
    in
      Word8Array.vector outBytes
    end

  fun unpackF32BytesToRealVec (bytes : Word8Vector.vector, nF32 : int) : RealVector.vector =
    RealVector.tabulate (nF32, fn i => Real32.toLarge (PackReal32Little.subVec (bytes, i)))

  (* ---- 1-D O(N log N) R2R Kernel Builder ---- *)

  datatype r2r_runner = R2R of (RealArray.array * RealArray.array -> unit)

  fun buildUnnormalizedDctRunner (ctx : string, k : kind, n : int, lim : FftError.limits) : r2r_runner =
    case k of
      Type1 =>
        let
          val l = 2 * (n - 1)
          val pl = FftPlan.planRfftWithLimits lim l
          val sc = FftPlan.allocRfftScratch pl
          val ext = RealArray.array (l, 0.0)
          val spec = RealArray.array (2 * (l div 2 + 1), 0.0)
        in
          R2R (fn (src, dst) =>
            let
              fun fill j =
                if j >= n then ()
                else
                  let val v = RealArray.sub (src, j)
                  in
                    RealArray.update (ext, j, v);
                    if j >= 1 andalso j <= n - 2 then
                      RealArray.update (ext, l - j, v)
                    else ();
                    fill (j + 1)
                  end
              val () = fill 0
              val () = FftPlan.execRfftInto (pl, sc) {norm = FftPlan.Unnormalized}
                         {src = RealArray.vector ext, dst = spec}
              fun extract i =
                if i >= n then ()
                else (
                  RealArray.update (dst, i, RealArray.sub (spec, 2 * i));
                  extract (i + 1)
                )
            in
              extract 0
            end)
        end
    | Type2 =>
        if n = 1 then
          R2R (fn (src, dst) => RealArray.update (dst, 0, 2.0 * RealArray.sub (src, 0)))
        else
          let
            val pl = FftPlan.planRfftWithLimits lim n
            val sc = FftPlan.allocRfftScratch pl
            val perm = RealArray.array (n, 0.0)
            val half = n div 2
            val spec = RealArray.array (2 * (half + 1), 0.0)
            val cosT = RealVector.tabulate (half + 1, fn i =>
              Math.cos (Math.pi * Real.fromInt i / Real.fromInt (2 * n)))
            val sinT = RealVector.tabulate (half + 1, fn i =>
              Math.sin (Math.pi * Real.fromInt i / Real.fromInt (2 * n)))
            val evenCount = (n + 1) div 2
          in
            R2R (fn (src, dst) =>
              let
                fun permEven m =
                  if m >= evenCount then ()
                  else (
                    RealArray.update (perm, m, RealArray.sub (src, 2 * m));
                    permEven (m + 1)
                  )
                fun permOdd m =
                  if m >= half then ()
                  else (
                    RealArray.update (perm, n - 1 - m, RealArray.sub (src, 2 * m + 1));
                    permOdd (m + 1)
                  )
                val () = permEven 0
                val () = permOdd 0
                val () = FftPlan.execRfftInto (pl, sc) {norm = FftPlan.Unnormalized}
                           {src = RealArray.vector perm, dst = spec}
                val () = RealArray.update (dst, 0, 2.0 * RealArray.sub (spec, 0))
                fun unpack i =
                  if i > half then ()
                  else
                    let
                      val re = RealArray.sub (spec, 2 * i)
                      val im = RealArray.sub (spec, 2 * i + 1)
                      val c = RealVector.sub (cosT, i)
                      val s = RealVector.sub (sinT, i)
                      val () = RealArray.update (dst, i, 2.0 * (c * re + s * im))
                      val () =
                        if n - i <> i then
                          RealArray.update (dst, n - i, 2.0 * (s * re - c * im))
                        else ()
                    in
                      unpack (i + 1)
                    end
              in
                unpack 1
              end)
          end
    | Type3 =>
        if n = 1 then
          R2R (fn (src, dst) => RealArray.update (dst, 0, RealArray.sub (src, 0)))
        else
          let
            val pl = FftPlan.planRfftWithLimits lim n
            val sc = FftPlan.allocRfftScratch pl
            val half = n div 2
            val spec = RealArray.array (2 * (half + 1), 0.0)
            val tmp = RealArray.array (n, 0.0)
            val cosT = RealVector.tabulate (half + 1, fn i =>
              Math.cos (Math.pi * Real.fromInt i / Real.fromInt (2 * n)))
            val sinT = RealVector.tabulate (half + 1, fn i =>
              Math.sin (Math.pi * Real.fromInt i / Real.fromInt (2 * n)))
            val evenCount = (n + 1) div 2
          in
            R2R (fn (src, dst) =>
              let
                val () = RealArray.update (spec, 0, RealArray.sub (src, 0))
                val () = RealArray.update (spec, 1, 0.0)
                fun pack i =
                  if i > half then ()
                  else
                    let
                      val () =
                        if 2 * i = n then (
                          RealArray.update (spec, 2 * i, sqrt2 * RealArray.sub (src, i));
                          RealArray.update (spec, 2 * i + 1, 0.0)
                        ) else
                          let
                            val xk = RealArray.sub (src, i)
                            val xnk = RealArray.sub (src, n - i)
                            val c = RealVector.sub (cosT, i)
                            val s = RealVector.sub (sinT, i)
                          in
                            RealArray.update (spec, 2 * i, c * xk + s * xnk);
                            RealArray.update (spec, 2 * i + 1, s * xk - c * xnk)
                          end
                    in
                      pack (i + 1)
                    end
                val () = pack 1
                val () = FftPlan.execIrfftInto (pl, sc) {norm = FftPlan.Unnormalized}
                           {src = RealArray.vector spec, dst = tmp}
                fun unpermEven m =
                  if m >= evenCount then ()
                  else (
                    RealArray.update (dst, 2 * m, RealArray.sub (tmp, m));
                    unpermEven (m + 1)
                  )
                fun unpermOdd m =
                  if m >= half then ()
                  else (
                    RealArray.update (dst, 2 * m + 1, RealArray.sub (tmp, n - 1 - m));
                    unpermOdd (m + 1)
                  )
              in
                unpermEven 0;
                unpermOdd 0
              end)
          end
    | Type4 =>
        if n = 1 then
          R2R (fn (src, dst) => RealArray.update (dst, 0, sqrt2 * RealArray.sub (src, 0)))
        else if n mod 2 = 0 then
          let
            val m = n div 2
            val pl = FftPlan.planC128WithLimits lim m
            val sc = FftPlan.allocScratch pl
            val z = RealArray.array (2 * m, 0.0)
            val preCos = RealVector.tabulate (m, fn j =>
              Math.cos (Math.pi * Real.fromInt (4 * j + 1) / Real.fromInt (8 * m)))
            val preSin = RealVector.tabulate (m, fn j =>
              Math.sin (Math.pi * Real.fromInt (4 * j + 1) / Real.fromInt (8 * m)))
            val postCos = RealVector.tabulate (m, fn p =>
              Math.cos (Math.pi * Real.fromInt p / Real.fromInt (2 * m)))
            val postSin = RealVector.tabulate (m, fn p =>
              Math.sin (Math.pi * Real.fromInt p / Real.fromInt (2 * m)))
          in
            R2R (fn (src, dst) =>
              let
                fun pre j =
                  if j >= m then ()
                  else
                    let
                      val a = RealArray.sub (src, 2 * j)
                      val b = RealArray.sub (src, n - 1 - 2 * j)
                      val c = RealVector.sub (preCos, j)
                      val s = RealVector.sub (preSin, j)
                    in
                      RealArray.update (z, 2 * j, a * c + b * s);
                      RealArray.update (z, 2 * j + 1, b * c - a * s);
                      pre (j + 1)
                    end
                val () = pre 0
                val () = FftPlan.execC128InPlace (pl, sc) {forward = true, norm = FftPlan.Unnormalized} z
                fun post p =
                  if p >= m then ()
                  else
                    let
                      val re = RealArray.sub (z, 2 * p)
                      val im = RealArray.sub (z, 2 * p + 1)
                      val c = RealVector.sub (postCos, p)
                      val s = RealVector.sub (postSin, p)
                    in
                      RealArray.update (dst, 2 * p, 2.0 * (c * re + s * im));
                      RealArray.update (dst, n - 1 - 2 * p, 2.0 * (s * re - c * im));
                      post (p + 1)
                    end
              in
                post 0
              end)
          end
        else
          let
            val l = 2 * n
            val pl = FftPlan.planC128WithLimits lim l
            val sc = FftPlan.allocScratch pl
            val u = RealArray.array (2 * l, 0.0)
            val preCos = RealVector.tabulate (n, fn j =>
              Math.cos (Math.pi * Real.fromInt j / Real.fromInt (2 * n)))
            val preSin = RealVector.tabulate (n, fn j =>
              Math.sin (Math.pi * Real.fromInt j / Real.fromInt (2 * n)))
            val postCos = RealVector.tabulate (n, fn i =>
              Math.cos (Math.pi * Real.fromInt (2 * i + 1) / Real.fromInt (4 * n)))
            val postSin = RealVector.tabulate (n, fn i =>
              Math.sin (Math.pi * Real.fromInt (2 * i + 1) / Real.fromInt (4 * n)))
          in
            R2R (fn (src, dst) =>
              let
                fun pre j =
                  if j >= n then ()
                  else
                    let
                      val xj = RealArray.sub (src, j)
                      val c = RealVector.sub (preCos, j)
                      val s = RealVector.sub (preSin, j)
                    in
                      RealArray.update (u, 2 * j, xj * c);
                      RealArray.update (u, 2 * j + 1, ~(xj * s));
                      pre (j + 1)
                    end
                val () = pre 0
                val () = zeroReals (u, 2 * n, 2 * n)
                val () = FftPlan.execC128InPlace (pl, sc) {forward = true, norm = FftPlan.Unnormalized} u
                fun post i =
                  if i >= n then ()
                  else
                    let
                      val re = RealArray.sub (u, 2 * i)
                      val im = RealArray.sub (u, 2 * i + 1)
                      val c = RealVector.sub (postCos, i)
                      val s = RealVector.sub (postSin, i)
                    in
                      RealArray.update (dst, i, 2.0 * (c * re + s * im));
                      post (i + 1)
                    end
              in
                post 0
              end)
          end

  fun buildUnnormalizedDstRunner (ctx : string, k : kind, n : int, lim : FftError.limits) : r2r_runner =
    case k of
      Type1 =>
        let
          val l = 2 * (n + 1)
          val pl = FftPlan.planRfftWithLimits lim l
          val sc = FftPlan.allocRfftScratch pl
          val ext = RealArray.array (l, 0.0)
          val spec = RealArray.array (2 * (l div 2 + 1), 0.0)
        in
          R2R (fn (src, dst) =>
            let
              val () = RealArray.update (ext, 0, 0.0)
              val () = RealArray.update (ext, n + 1, 0.0)
              fun fill j =
                if j >= n then ()
                else
                  let val v = RealArray.sub (src, j)
                  in
                    RealArray.update (ext, j + 1, v);
                    RealArray.update (ext, l - (j + 1), ~v);
                    fill (j + 1)
                  end
              val () = fill 0
              val () = FftPlan.execRfftInto (pl, sc) {norm = FftPlan.Unnormalized}
                         {src = RealArray.vector ext, dst = spec}
              fun extract i =
                if i >= n then ()
                else (
                  RealArray.update (dst, i, ~(RealArray.sub (spec, 2 * (i + 1) + 1)));
                  extract (i + 1)
                )
            in
              extract 0
            end)
        end
    | Type2 =>
        let
          val R2R dct2 = buildUnnormalizedDctRunner (ctx, Type2, n, lim)
          val tmpIn = RealArray.array (n, 0.0)
          val tmpOut = RealArray.array (n, 0.0)
        in
          R2R (fn (src, dst) =>
            let
              fun prep j =
                if j >= n then ()
                else
                  let val v = RealArray.sub (src, j)
                  in
                    RealArray.update (tmpIn, j, if j mod 2 = 0 then v else ~v);
                    prep (j + 1)
                  end
              val () = prep 0
              val () = dct2 (tmpIn, tmpOut)
              fun revOut i =
                if i >= n then ()
                else (
                  RealArray.update (dst, i, RealArray.sub (tmpOut, n - 1 - i));
                  revOut (i + 1)
                )
            in
              revOut 0
            end)
        end
    | Type3 =>
        let
          val R2R dct3 = buildUnnormalizedDctRunner (ctx, Type3, n, lim)
          val tmpIn = RealArray.array (n, 0.0)
          val tmpOut = RealArray.array (n, 0.0)
        in
          R2R (fn (src, dst) =>
            let
              fun revIn j =
                if j >= n then ()
                else (
                  RealArray.update (tmpIn, j, RealArray.sub (src, n - 1 - j));
                  revIn (j + 1)
                )
              val () = revIn 0
              val () = dct3 (tmpIn, tmpOut)
              fun signOut i =
                if i >= n then ()
                else
                  let val v = RealArray.sub (tmpOut, i)
                  in
                    RealArray.update (dst, i, if i mod 2 = 0 then v else ~v);
                    signOut (i + 1)
                  end
            in
              signOut 0
            end)
        end
    | Type4 =>
        let
          val R2R dct4 = buildUnnormalizedDctRunner (ctx, Type4, n, lim)
          val tmpIn = RealArray.array (n, 0.0)
          val tmpOut = RealArray.array (n, 0.0)
        in
          R2R (fn (src, dst) =>
            let
              fun prep j =
                if j >= n then ()
                else
                  let val v = RealArray.sub (src, j)
                  in
                    RealArray.update (tmpIn, j, if j mod 2 = 0 then v else ~v);
                    prep (j + 1)
                  end
              val () = prep 0
              val () = dct4 (tmpIn, tmpOut)
              fun revOut i =
                if i >= n then ()
                else (
                  RealArray.update (dst, i, RealArray.sub (tmpOut, n - 1 - i));
                  revOut (i + 1)
                )
            in
              revOut 0
            end)
        end

  fun buildR2RRunner (ctx : string, isDst : bool, effKind : kind, nm : norm, n : int,
                      isInverse : bool, lim : FftError.limits) : r2r_runner =
    let
      val b = FftBackend.currentBackend ()
      val baseRunner =
        if not isDst then
          case (if n >= #minSize b then #dctF64 b else NONE) of
            SOME cb =>
              let val tInt = kindToInt effKind
              in
                R2R (fn (src, dst) =>
                  cb {dctType = tInt, n = n, src = RealArray.vector src, srcOff = 0, dst = dst, dstOff = 0})
              end
          | NONE => buildUnnormalizedDctRunner (ctx, effKind, n, lim)
        else
          case (if n >= #minSize b then #dstF64 b else NONE) of
            SOME cb =>
              let val tInt = kindToInt effKind
              in
                R2R (fn (src, dst) =>
                  cb {dstType = tInt, n = n, src = RealArray.vector src, srcOff = 0, dst = dst, dstOff = 0})
              end
          | NONE => buildUnnormalizedDstRunner (ctx, effKind, n, lim)
      val R2R runBase = baseRunner
      val logicalLen =
        case effKind of
          Type1 => if isDst then Real.fromInt (2 * (n + 1)) else Real.fromInt (2 * (n - 1))
        | _ => Real.fromInt (2 * n)
    in
      case nm of
        Unnormalized => baseRunner
      | Backward =>
          if not isInverse then baseRunner
          else
            let val sc = 1.0 / logicalLen
            in R2R (fn (src, dst) => (runBase (src, dst); scaleRealArr (dst, n, sc))) end
      | Forward =>
          if isInverse then baseRunner
          else
            let val sc = 1.0 / logicalLen
            in R2R (fn (src, dst) => (runBase (src, dst); scaleRealArr (dst, n, sc))) end
      | Ortho =>
          let
            val sc = 1.0 / Math.sqrt logicalLen
          in
            case (isDst, effKind) of
              (false, Type1) =>
                R2R (fn (src, dst) => (
                  RealArray.update (src, 0, sqrt2 * RealArray.sub (src, 0));
                  RealArray.update (src, n - 1, sqrt2 * RealArray.sub (src, n - 1));
                  runBase (src, dst);
                  RealArray.update (dst, 0, invSqrt2 * RealArray.sub (dst, 0));
                  RealArray.update (dst, n - 1, invSqrt2 * RealArray.sub (dst, n - 1));
                  scaleRealArr (dst, n, sc)
                ))
            | (false, Type2) =>
                R2R (fn (src, dst) => (
                  runBase (src, dst);
                  RealArray.update (dst, 0, invSqrt2 * RealArray.sub (dst, 0));
                  scaleRealArr (dst, n, sc)
                ))
            | (false, Type3) =>
                R2R (fn (src, dst) => (
                  RealArray.update (src, 0, sqrt2 * RealArray.sub (src, 0));
                  runBase (src, dst);
                  scaleRealArr (dst, n, sc)
                ))
            | (false, Type4) =>
                R2R (fn (src, dst) => (runBase (src, dst); scaleRealArr (dst, n, sc)))
            | (true, Type1) =>
                R2R (fn (src, dst) => (runBase (src, dst); scaleRealArr (dst, n, sc)))
            | (true, Type2) =>
                R2R (fn (src, dst) => (
                  runBase (src, dst);
                  RealArray.update (dst, n - 1, invSqrt2 * RealArray.sub (dst, n - 1));
                  scaleRealArr (dst, n, sc)
                ))
            | (true, Type3) =>
                R2R (fn (src, dst) => (
                  RealArray.update (src, n - 1, sqrt2 * RealArray.sub (src, n - 1));
                  runBase (src, dst);
                  scaleRealArr (dst, n, sc)
                ))
            | (true, Type4) =>
                R2R (fn (src, dst) => (runBase (src, dst); scaleRealArr (dst, n, sc)))
          end
    end

  (* ---- Axis Pass over Unboxed RealVector ---- *)

  fun r2rAxisPass (ctx : string, isDst : bool, isInverse : bool, k : kind,
                   nOpt : int option, ax : int, nm : norm, lim : FftError.limits)
                  (shp : int list, srcVec : RealVector.vector) : int list * RealVector.vector =
    let
      val (outerProd, inLen, innerProd) = splitShapeAround (shp, ax)
      val n = case nOpt of SOME v => v | NONE => inLen
      val () = validateTransformLength (ctx, isDst, k, n, lim)
      val outShp = replaceAt (shp, ax, n)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, false)
      val effKind = if isInverse then invertKind k else k
      val R2R runFiber = buildR2RRunner (ctx, isDst, effKind, nm, n, isInverse, lim)
    in
      if outElems = 0 then (outShp, RealVector.fromList [])
      else
        let
          val copyLen = Int.min (inLen, n)
          val outArr = RealArray.array (outElems, 0.0)
          val srcFiber = RealArray.array (n, 0.0)
          val dstFiber = RealArray.array (n, 0.0)
          fun loopOuter oIdx =
            if oIdx >= outerProd then ()
            else if innerProd = 1 then
              let
                val srcBase = oIdx * inLen
                val dstBase = oIdx * n
              in
                copyRealsFromVec (srcVec, srcBase, srcFiber, 0, copyLen);
                zeroReals (srcFiber, copyLen, n - copyLen);
                runFiber (srcFiber, dstFiber);
                copyRealsArr (dstFiber, 0, outArr, dstBase, n);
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
                          RealArray.update (srcFiber, j,
                            RealVector.sub (srcVec, (oIdx * inLen + j) * innerProd + kIdx));
                          gather (j + 1)
                        )
                      val () = gather 0
                      val () = zeroReals (srcFiber, copyLen, n - copyLen)
                      val () = runFiber (srcFiber, dstFiber)
                      fun scatter j =
                        if j >= n then ()
                        else (
                          RealArray.update (outArr, (oIdx * n + j) * innerProd + kIdx,
                            RealArray.sub (dstFiber, j));
                          scatter (j + 1)
                        )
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
          (outShp, RealArray.vector outArr)
        end
    end

  (* ---- Public 1-D / 2-D / N-D DCT & DST Drivers (`F64` and `F32`) ---- *)

  fun r2r1dF64 (ctx : string, isDst : bool, isInverse : bool, opts : opts1d, x : Tensor.f64) : Tensor.f64 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val _ = checkOutShapeLimits (ctx, lim, shp, false)
      val ax = normalizeAxis (ctx, rk, #axis opts)
      val srcVec = Tensor.toRealVector x
      val (outShp, outVec) =
        r2rAxisPass (ctx, isDst, isInverse, #kind opts, #n opts, ax, #norm opts, lim) (shp, srcVec)
    in
      Tensor.fromRealVector (outShp, outVec)
    end

  fun r2rNdF64 (ctx : string, isDst : bool, isInverse : bool, opts : optsNd, x : Tensor.f64) : Tensor.f64 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val _ = checkOutShapeLimits (ctx, lim, shp, false)
      val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
    in
      if null specs then Tensor.copy x
      else
        let
          fun precheck ([], curShp) = ()
            | precheck ((ax, nOpt) :: rest, curShp) =
                let
                  val inLen = List.nth (curShp, ax)
                  val n = case nOpt of SOME v => v | NONE => inLen
                  val () = validateTransformLength (ctx, isDst, #kind opts, n, lim)
                  val nextShp = replaceAt (curShp, ax, n)
                  val _ = checkOutShapeLimits (ctx, lim, nextShp, false)
                in
                  precheck (rest, nextShp)
                end
          val () = precheck (specs, shp)
          val initVec = Tensor.toRealVector x
          val (finalShp, finalVec) =
            List.foldl (fn ((ax, nOpt), (curShp, curVec)) =>
              r2rAxisPass (ctx, isDst, isInverse, #kind opts, nOpt, ax, #norm opts, lim)
                (curShp, curVec))
              (shp, initVec) specs
        in
          Tensor.fromRealVector (finalShp, finalVec)
        end
    end

  fun r2r1dF32 (ctx : string, isDst : bool, isInverse : bool, opts : opts1d, x : Tensor.f32) : Tensor.f32 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val _ = checkOutShapeLimits (ctx, lim, shp, true)
      val ax = normalizeAxis (ctx, rk, #axis opts)
      val inElems = Tensor.size x
      val inVec = unpackF32BytesToRealVec (Tensor.toCompactBytes x, inElems)
      val (outShp, outVec) =
        r2rAxisPass (ctx, isDst, isInverse, #kind opts, #n opts, ax, #norm opts, lim) (shp, inVec)
      val outElems = checkOutShapeLimits (ctx, lim, outShp, true)
    in
      if outElems = 0 then Tensor.zeros TensorDtype.f32 outShp
      else
        let
          val outArr = RealArray.array (outElems, 0.0)
          val () = RealArray.copyVec {src = outVec, dst = outArr, di = 0}
          val outBytes = packRealArrToF32Bytes (outArr, outElems)
        in
          Tensor.fromBytes TensorDtype.f32 {shape = outShp, order = Tensor.COrder, bytes = outBytes}
        end
    end

  fun r2rNdF32 (ctx : string, isDst : bool, isInverse : bool, opts : optsNd, x : Tensor.f32) : Tensor.f32 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = #limits opts
      val _ = checkOutShapeLimits (ctx, lim, shp, true)
      val specs = resolveNdSpecs (ctx, rk, #s opts, #axes opts)
    in
      if null specs then Tensor.copy x
      else
        let
          fun precheck ([], curShp) = ()
            | precheck ((ax, nOpt) :: rest, curShp) =
                let
                  val inLen = List.nth (curShp, ax)
                  val n = case nOpt of SOME v => v | NONE => inLen
                  val () = validateTransformLength (ctx, isDst, #kind opts, n, lim)
                  val nextShp = replaceAt (curShp, ax, n)
                  val _ = checkOutShapeLimits (ctx, lim, nextShp, true)
                in
                  precheck (rest, nextShp)
                end
          val () = precheck (specs, shp)
          val initVec = unpackF32BytesToRealVec (Tensor.toCompactBytes x, Tensor.size x)
          val (finalShp, finalVec) =
            List.foldl (fn ((ax, nOpt), (curShp, curVec)) =>
              r2rAxisPass (ctx, isDst, isInverse, #kind opts, nOpt, ax, #norm opts, lim)
                (curShp, curVec))
              (shp, initVec) specs
          val outElems = checkOutShapeLimits (ctx, lim, finalShp, true)
        in
          if outElems = 0 then Tensor.zeros TensorDtype.f32 finalShp
          else
            let
              val outArr = RealArray.array (outElems, 0.0)
              val () = RealArray.copyVec {src = finalVec, dst = outArr, di = 0}
              val outBytes = packRealArrToF32Bytes (outArr, outElems)
            in
              Tensor.fromBytes TensorDtype.f32 {shape = finalShp, order = Tensor.COrder, bytes = outBytes}
            end
        end
    end

  fun dctOpts opts x = r2r1dF64 ("Dct.dctOpts", false, false, opts, x)
  fun idctOpts opts x = r2r1dF64 ("Dct.idctOpts", false, true, opts, x)
  fun dct x = r2r1dF64 ("Dct.dct", false, false, defaultOpts1d, x)
  fun idct x = r2r1dF64 ("Dct.idct", false, true, defaultOpts1d, x)

  fun dct2 x =
    if Tensor.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "Dct.dct2",
        "dct2 requires tensor rank >= 2, got rank " ^ Int.toString (Tensor.rank x))
    else r2rNdF64 ("Dct.dct2", false, false,
      {kind = Type2, s = NONE, axes = SOME [~2, ~1], norm = Backward, limits = FftError.defaultLimits}, x)

  fun idct2 x =
    if Tensor.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "Dct.idct2",
        "idct2 requires tensor rank >= 2, got rank " ^ Int.toString (Tensor.rank x))
    else r2rNdF64 ("Dct.idct2", false, true,
      {kind = Type2, s = NONE, axes = SOME [~2, ~1], norm = Backward, limits = FftError.defaultLimits}, x)

  fun dctn opts x = r2rNdF64 ("Dct.dctn", false, false, opts, x)
  fun idctn opts x = r2rNdF64 ("Dct.idctn", false, true, opts, x)

  fun dctOptsF32 opts x = r2r1dF32 ("Dct.dctOptsF32", false, false, opts, x)
  fun idctOptsF32 opts x = r2r1dF32 ("Dct.idctOptsF32", false, true, opts, x)
  fun dctF32 x = r2r1dF32 ("Dct.dctF32", false, false, defaultOpts1d, x)
  fun idctF32 x = r2r1dF32 ("Dct.idctF32", false, true, defaultOpts1d, x)
  fun dctnF32 opts x = r2rNdF32 ("Dct.dctnF32", false, false, opts, x)
  fun idctnF32 opts x = r2rNdF32 ("Dct.idctnF32", false, true, opts, x)

  fun dstOpts opts x = r2r1dF64 ("Dct.dstOpts", true, false, opts, x)
  fun idstOpts opts x = r2r1dF64 ("Dct.idstOpts", true, true, opts, x)
  fun dst x = r2r1dF64 ("Dct.dst", true, false, defaultOpts1d, x)
  fun idst x = r2r1dF64 ("Dct.idst", true, true, defaultOpts1d, x)

  fun dst2 x =
    if Tensor.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "Dct.dst2",
        "dst2 requires tensor rank >= 2, got rank " ^ Int.toString (Tensor.rank x))
    else r2rNdF64 ("Dct.dst2", true, false,
      {kind = Type2, s = NONE, axes = SOME [~2, ~1], norm = Backward, limits = FftError.defaultLimits}, x)

  fun idst2 x =
    if Tensor.rank x < 2 then
      FftError.fail (FftError.InvalidShape, "Dct.idst2",
        "idst2 requires tensor rank >= 2, got rank " ^ Int.toString (Tensor.rank x))
    else r2rNdF64 ("Dct.idst2", true, true,
      {kind = Type2, s = NONE, axes = SOME [~2, ~1], norm = Backward, limits = FftError.defaultLimits}, x)

  fun dstn opts x = r2rNdF64 ("Dct.dstn", true, false, opts, x)
  fun idstn opts x = r2rNdF64 ("Dct.idstn", true, true, opts, x)

  fun dstOptsF32 opts x = r2r1dF32 ("Dct.dstOptsF32", true, false, opts, x)
  fun idstOptsF32 opts x = r2r1dF32 ("Dct.idstOptsF32", true, true, opts, x)
  fun dstF32 x = r2r1dF32 ("Dct.dstF32", true, false, defaultOpts1d, x)
  fun idstF32 x = r2r1dF32 ("Dct.idstF32", true, true, defaultOpts1d, x)
  fun dstnF32 opts x = r2rNdF32 ("Dct.dstnF32", true, false, opts, x)
  fun idstnF32 opts x = r2rNdF32 ("Dct.idstnF32", true, true, opts, x)

  (* ---- MDCT / IMDCT (Malvar DCT-IV Folding + 50%-Overlap TDAC) ---- *)

  fun buildMdctWindowVec (ctx : string, win : mdct_window, frameLen : int) : RealVector.vector =
    let
      val m = frameLen div 2
      val nReal = Real.fromInt frameLen
    in
      case win of
        MdctSine =>
          RealVector.tabulate (frameLen, fn i =>
            Math.sin (Math.pi * (Real.fromInt i + 0.5) / nReal))
      | MdctVorbis =>
          RealVector.tabulate (frameLen, fn i =>
            let
              val s = Math.sin (Math.pi * (Real.fromInt i + 0.5) / nReal)
            in
              Math.sin (0.5 * Math.pi * s * s)
            end)
      | MdctKbd beta =>
          if not (Real.isFinite beta) orelse beta < 0.0 then
            FftError.fail (FftError.InvalidArgument, ctx,
              "MdctKbd beta must be finite and non-negative")
          else
            let
              val denomI0 = Special.besselI0 beta
              val kLen = m + 1
              val csum = RealArray.array (kLen, 0.0)
              val mReal = Real.fromInt m
              fun accum (j, acc) =
                if j >= kLen then ()
                else
                  let
                    val u = 2.0 * Real.fromInt j / mReal - 1.0
                    val arg = 1.0 - u * u
                    val rad = if arg <= 0.0 then 0.0 else Math.sqrt arg
                    val kv = Special.besselI0 (beta * rad) / denomI0
                    val acc' = acc + kv
                  in
                    RealArray.update (csum, j, acc');
                    accum (j + 1, acc')
                  end
              val () = accum (0, 0.0)
              val total = RealArray.sub (csum, m)
              val () =
                if not (Real.isFinite total) orelse total <= 0.0 then
                  FftError.fail (FftError.InvalidArgument, ctx,
                    "MdctKbd window normalization failed for beta")
                else ()
            in
              RealVector.tabulate (frameLen, fn i =>
                let
                  val idx = if i < m then i else frameLen - 1 - i
                  val ratio = RealArray.sub (csum, idx) / total
                in
                  if ratio <= 0.0 then 0.0 else Math.sqrt ratio
                end)
            end
      | MdctCustom w =>
          if Tensor.rank w <> 1 then
            FftError.fail (FftError.InvalidShape, ctx,
              "MdctCustom window must be 1-D, got rank " ^ Int.toString (Tensor.rank w))
          else if Tensor.size w <> frameLen then
            FftError.fail (FftError.ShapeMismatch, ctx,
              "MdctCustom window length " ^ Int.toString (Tensor.size w)
              ^ " does not match frame length " ^ Int.toString frameLen)
          else Tensor.toRealVector w
    end

  fun buildMdctCore (ctx : string, m : int, lim : FftError.limits) : r2r_runner =
    if m mod 2 = 0 then
      let
        val q = m div 2
        val R2R runDct4 = buildUnnormalizedDctRunner (ctx, Type4, m, lim)
        val folded = RealArray.array (m, 0.0)
        val dctOut = RealArray.array (m, 0.0)
      in
        R2R (fn (src, dst) =>
          let
            fun fold j =
              if j >= q then ()
              else (
                RealArray.update (folded, j,
                  ~(RealArray.sub (src, 3 * q - 1 - j)) - RealArray.sub (src, 3 * q + j));
                RealArray.update (folded, q + j,
                  RealArray.sub (src, j) - RealArray.sub (src, 2 * q - 1 - j));
                fold (j + 1)
              )
            val () = fold 0
            val () = runDct4 (folded, dctOut)
            fun writeOut k =
              if k >= m then ()
              else (RealArray.update (dst, k, 0.5 * RealArray.sub (dctOut, k)); writeOut (k + 1))
          in
            writeOut 0
          end)
      end
    else
      let
        val n = 2 * m
        val p = (m + 1) div 2
        val pl = FftPlan.planC128WithLimits lim n
        val sc = FftPlan.allocScratch pl
        val buf = RealArray.array (2 * n, 0.0)
        val nReal = Real.fromInt n
        val preCos = RealVector.tabulate (n, fn j => Math.cos (Math.pi * Real.fromInt j / nReal))
        val preSin = RealVector.tabulate (n, fn j => Math.sin (Math.pi * Real.fromInt j / nReal))
        val postCos = RealVector.tabulate (m, fn k =>
          Math.cos (Math.pi * Real.fromInt (p * (2 * k + 1)) / nReal))
        val postSin = RealVector.tabulate (m, fn k =>
          Math.sin (Math.pi * Real.fromInt (p * (2 * k + 1)) / nReal))
      in
        R2R (fn (src, dst) =>
          let
            fun pre j =
              if j >= n then ()
              else
                let
                  val yj = RealArray.sub (src, j)
                  val c = RealVector.sub (preCos, j)
                  val s = RealVector.sub (preSin, j)
                in
                  RealArray.update (buf, 2 * j, yj * c);
                  RealArray.update (buf, 2 * j + 1, ~(yj * s));
                  pre (j + 1)
                end
            val () = pre 0
            val () = FftPlan.execC128InPlace (pl, sc) {forward = true, norm = FftPlan.Unnormalized} buf
            fun post k =
              if k >= m then ()
              else
                let
                  val re = RealArray.sub (buf, 2 * k)
                  val im = RealArray.sub (buf, 2 * k + 1)
                  val c = RealVector.sub (postCos, k)
                  val s = RealVector.sub (postSin, k)
                in
                  RealArray.update (dst, k, c * re + s * im);
                  post (k + 1)
                end
          in
            post 0
          end)
      end

  fun buildImdctCore (ctx : string, m : int, lim : FftError.limits) : r2r_runner =
    if m mod 2 = 0 then
      let
        val q = m div 2
        val R2R runDct4 = buildUnnormalizedDctRunner (ctx, Type4, m, lim)
        val dctOut = RealArray.array (m, 0.0)
        val sc = 1.0 / Real.fromInt m
      in
        R2R (fn (src, dst) =>
          let
            val () = runDct4 (src, dctOut)
            fun unfold j =
              if j >= q then ()
              else (
                RealArray.update (dst, j, sc * RealArray.sub (dctOut, q + j));
                RealArray.update (dst, q + j, ~(sc * RealArray.sub (dctOut, 2 * q - 1 - j)));
                RealArray.update (dst, 2 * q + j, ~(sc * RealArray.sub (dctOut, q - 1 - j)));
                RealArray.update (dst, 3 * q + j, ~(sc * RealArray.sub (dctOut, j)));
                unfold (j + 1)
              )
          in
            unfold 0
          end)
      end
    else
      let
        val n = 2 * m
        val p = (m + 1) div 2
        val pl = FftPlan.planC128WithLimits lim n
        val sc = FftPlan.allocScratch pl
        val buf = RealArray.array (2 * n, 0.0)
        val nReal = Real.fromInt n
        val postCos = RealVector.tabulate (n, fn j => Math.cos (Math.pi * Real.fromInt (j + p) / nReal))
        val postSin = RealVector.tabulate (n, fn j => Math.sin (Math.pi * Real.fromInt (j + p) / nReal))
        val outScale = 2.0 / Real.fromInt m
      in
        R2R (fn (src, dst) =>
          let
            fun load k =
              if k >= m then ()
              else (
                RealArray.update (buf, 2 * k, RealArray.sub (src, k));
                RealArray.update (buf, 2 * k + 1, 0.0);
                load (k + 1)
              )
            val () = load 0
            val () = zeroReals (buf, 2 * m, 2 * m)
            val () = FftPlan.execC128InPlace (pl, sc) {forward = false, norm = FftPlan.Unnormalized} buf
            fun post j =
              if j >= n then ()
              else
                let
                  val idx = (j + p) mod n
                  val re = RealArray.sub (buf, 2 * idx)
                  val im = RealArray.sub (buf, 2 * idx + 1)
                  val c = RealVector.sub (postCos, j)
                  val s = RealVector.sub (postSin, j)
                in
                  RealArray.update (dst, j, outScale * (c * re - s * im));
                  post (j + 1)
                end
          in
            post 0
          end)
      end

  fun mdct (win : mdct_window) (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Dct.mdct"
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = FftError.defaultLimits
      val _ = checkOutShapeLimits (ctx, lim, shp, false)
    in
      if rk = 0 then
        FftError.fail (FftError.InvalidShape, ctx,
          "mdct requires tensor rank >= 1")
      else
        let
          val n = List.last shp
          val () =
            if n <= 0 orelse n mod 2 <> 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "mdct frame length must be a positive even integer, got " ^ Int.toString n)
            else ()
          val m = n div 2
          val outShp = replaceAt (shp, rk - 1, m)
          val outElems = checkOutShapeLimits (ctx, lim, outShp, false)
          val winVec = buildMdctWindowVec (ctx, win, n)
          val R2R runMdct = buildMdctCore (ctx, m, lim)
        in
          if outElems = 0 then Tensor.zeros TensorDtype.f64 outShp
          else
            let
              val srcVec = Tensor.toRealVector x
              val outer = Tensor.size x div n
              val outArr = RealArray.array (outElems, 0.0)
              val inBuf = RealArray.array (n, 0.0)
              val outBuf = RealArray.array (m, 0.0)
              fun loopFrame f =
                if f >= outer then ()
                else
                  let
                    val srcBase = f * n
                    val dstBase = f * m
                    fun mulWin j =
                      if j >= n then ()
                      else (
                        RealArray.update (inBuf, j,
                          RealVector.sub (srcVec, srcBase + j) * RealVector.sub (winVec, j));
                        mulWin (j + 1)
                      )
                  in
                    mulWin 0;
                    runMdct (inBuf, outBuf);
                    copyRealsArr (outBuf, 0, outArr, dstBase, m);
                    loopFrame (f + 1)
                  end
            in
              loopFrame 0;
              Tensor.fromRealVector (outShp, RealArray.vector outArr)
            end
        end
    end

  fun imdct (win : mdct_window) (coeffs : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Dct.imdct"
      val shp = Tensor.shape coeffs
      val rk = List.length shp
      val lim = FftError.defaultLimits
      val _ = checkOutShapeLimits (ctx, lim, shp, false)
    in
      if rk = 0 then
        FftError.fail (FftError.InvalidShape, ctx,
          "imdct requires tensor rank >= 1")
      else
        let
          val m = List.last shp
          val () =
            if m <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "imdct spectrum length must be positive, got " ^ Int.toString m)
            else ()
          val nInf = IntInf.* (IntInf.fromInt 2, IntInf.fromInt m)
          val n = checkLimitsOnly (ctx, lim, nInf, 8)
          val outShp = replaceAt (shp, rk - 1, n)
          val outElems = checkOutShapeLimits (ctx, lim, outShp, false)
          val winVec = buildMdctWindowVec (ctx, win, n)
          val R2R runImdct = buildImdctCore (ctx, m, lim)
        in
          if outElems = 0 then Tensor.zeros TensorDtype.f64 outShp
          else
            let
              val srcVec = Tensor.toRealVector coeffs
              val outer = Tensor.size coeffs div m
              val outArr = RealArray.array (outElems, 0.0)
              val inBuf = RealArray.array (m, 0.0)
              val outBuf = RealArray.array (n, 0.0)
              fun loopFrame f =
                if f >= outer then ()
                else
                  let
                    val srcBase = f * m
                    val dstBase = f * n
                    fun mulWin j =
                      if j >= n then ()
                      else (
                        RealArray.update (outArr, dstBase + j,
                          RealArray.sub (outBuf, j) * RealVector.sub (winVec, j));
                        mulWin (j + 1)
                      )
                  in
                    copyRealsFromVec (srcVec, srcBase, inBuf, 0, m);
                    runImdct (inBuf, outBuf);
                    mulWin 0;
                    loopFrame (f + 1)
                  end
            in
              loopFrame 0;
              Tensor.fromRealVector (outShp, RealArray.vector outArr)
            end
        end
    end

  fun mdctFrames (win : mdct_window, frameLen : int) (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Dct.mdctFrames"
      val shp = Tensor.shape x
      val rk = List.length shp
      val lim = FftError.defaultLimits
      val _ = checkOutShapeLimits (ctx, lim, shp, false)
    in
      if rk = 0 then
        FftError.fail (FftError.InvalidShape, ctx,
          "mdctFrames requires tensor rank >= 1")
      else if frameLen <= 0 orelse frameLen mod 2 <> 0 then
        FftError.fail (FftError.InvalidLength, ctx,
          "frameLen must be a positive even integer, got " ^ Int.toString frameLen)
      else
        let
          val m = frameLen div 2
          val sigLen = List.last shp
          val () =
            if sigLen <= 0 then
              FftError.fail (FftError.InvalidLength, ctx,
                "signal length must be positive, got " ^ Int.toString sigLen)
            else ()
          val numFrames = (sigLen + m - 1) div m + 1
          val () =
            if numFrames > #maxSegments lim then
              FftError.fail (FftError.LimitExceeded, ctx,
                "frame count " ^ Int.toString numFrames ^ " exceeds maxSegments ("
                ^ Int.toString (#maxSegments lim) ^ ")")
            else ()
          val batchShp = List.take (shp, rk - 1)
          val outShp = batchShp @ [numFrames, m]
          val outElems = checkOutShapeLimits (ctx, lim, outShp, false)
          val winVec = buildMdctWindowVec (ctx, win, frameLen)
          val R2R runMdct = buildMdctCore (ctx, m, lim)
        in
          if outElems = 0 then Tensor.zeros TensorDtype.f64 outShp
          else
            let
              val srcVec = Tensor.toRealVector x
              val batchCount = Tensor.size x div sigLen
              val outArr = RealArray.array (outElems, 0.0)
              val inBuf = RealArray.array (frameLen, 0.0)
              val outBuf = RealArray.array (m, 0.0)
              fun loopBatch bIdx =
                if bIdx >= batchCount then ()
                else
                  let
                    val srcBase = bIdx * sigLen
                    val dstBatchBase = bIdx * numFrames * m
                    fun loopFrame f =
                      if f >= numFrames then ()
                      else
                        let
                          val padStart = f * m - m
                          fun load j =
                            if j >= frameLen then ()
                            else
                              let
                                val sIdx = padStart + j
                                val sample =
                                  if sIdx < 0 orelse sIdx >= sigLen then 0.0
                                  else RealVector.sub (srcVec, srcBase + sIdx)
                              in
                                RealArray.update (inBuf, j, sample * RealVector.sub (winVec, j));
                                load (j + 1)
                              end
                        in
                          load 0;
                          runMdct (inBuf, outBuf);
                          copyRealsArr (outBuf, 0, outArr, dstBatchBase + f * m, m);
                          loopFrame (f + 1)
                        end
                  in
                    loopFrame 0;
                    loopBatch (bIdx + 1)
                  end
            in
              loopBatch 0;
              Tensor.fromRealVector (outShp, RealArray.vector outArr)
            end
        end
    end

  fun imdctFrames (win : mdct_window, frameLen : int) (frames : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Dct.imdctFrames"
      val shp = Tensor.shape frames
      val rk = List.length shp
      val lim = FftError.defaultLimits
      val _ = checkOutShapeLimits (ctx, lim, shp, false)
    in
      if rk < 2 then
        FftError.fail (FftError.InvalidShape, ctx,
          "imdctFrames requires tensor rank >= 2, got rank " ^ Int.toString rk)
      else if frameLen <= 0 orelse frameLen mod 2 <> 0 then
        FftError.fail (FftError.InvalidLength, ctx,
          "frameLen must be a positive even integer, got " ^ Int.toString frameLen)
      else
        let
          val m = frameLen div 2
          val batchShp = List.take (shp, rk - 2)
          val numFrames = List.nth (shp, rk - 2)
          val mIn = List.nth (shp, rk - 1)
          val () =
            if mIn <> m then
              FftError.fail (FftError.ShapeMismatch, ctx,
                "last axis length " ^ Int.toString mIn ^ " does not match frameLen div 2 ("
                ^ Int.toString m ^ ")")
            else if numFrames < 2 then
              FftError.fail (FftError.InvalidLength, ctx,
                "imdctFrames requires numFrames >= 2 for 50%-overlap TDAC, got "
                ^ Int.toString numFrames)
            else if numFrames > #maxSegments lim then
              FftError.fail (FftError.LimitExceeded, ctx,
                "frame count " ^ Int.toString numFrames ^ " exceeds maxSegments ("
                ^ Int.toString (#maxSegments lim) ^ ")")
            else ()
          val outLenInf = IntInf.* (IntInf.fromInt (numFrames - 1), IntInf.fromInt m)
          val outLen = checkLimitsOnly (ctx, lim, outLenInf, 8)
          val padLenInf = IntInf.* (IntInf.fromInt (numFrames + 1), IntInf.fromInt m)
          val padLen = checkLimitsOnly (ctx, lim, padLenInf, 8)
          val outShp = batchShp @ [outLen]
          val outElems = checkOutShapeLimits (ctx, lim, outShp, false)
          val winVec = buildMdctWindowVec (ctx, win, frameLen)
          val R2R runImdct = buildImdctCore (ctx, m, lim)
        in
          if outElems = 0 then Tensor.zeros TensorDtype.f64 outShp
          else
            let
              val srcVec = Tensor.toRealVector frames
              val batchCount = Tensor.size frames div (numFrames * m)
              val outArr = RealArray.array (outElems, 0.0)
              val inBuf = RealArray.array (m, 0.0)
              val outBuf = RealArray.array (frameLen, 0.0)
              val oaBuf = RealArray.array (padLen, 0.0)
              fun loopBatch bIdx =
                if bIdx >= batchCount then ()
                else
                  let
                    val srcBatchBase = bIdx * numFrames * m
                    val dstBatchBase = bIdx * outLen
                    val () = zeroReals (oaBuf, 0, padLen)
                    fun loopFrame f =
                      if f >= numFrames then ()
                      else
                        let
                          val oaOff = f * m
                          fun addWin j =
                            if j >= frameLen then ()
                            else (
                              RealArray.update (oaBuf, oaOff + j,
                                RealArray.sub (oaBuf, oaOff + j)
                                + RealArray.sub (outBuf, j) * RealVector.sub (winVec, j));
                              addWin (j + 1)
                            )
                        in
                          copyRealsFromVec (srcVec, srcBatchBase + f * m, inBuf, 0, m);
                          runImdct (inBuf, outBuf);
                          addWin 0;
                          loopFrame (f + 1)
                        end
                  in
                    loopFrame 0;
                    copyRealsArr (oaBuf, m, outArr, dstBatchBase, outLen);
                    loopBatch (bIdx + 1)
                  end
            in
              loopBatch 0;
              Tensor.fromRealVector (outShp, RealArray.vector outArr)
            end
        end
    end
end
