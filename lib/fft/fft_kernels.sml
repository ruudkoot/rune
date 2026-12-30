(* Unexported pure-SML arbitrary-length 1-D FFT engine (`SplitRadix`,
   unrolled `MixedRadix` Stockham `{2, 3, 4, 5, 7, 8}`, `Rader`, and
   `Bluestein` chirp-z with `IntInf` modular phase reduction), true
   half-length `RFFT`/`IRFFT` packing, and `IntInf` pre-allocation limit
   enforcement over unboxed `RealVector` / `RealArray`.

   No top-level non-module bindings (safe under `annotate "demand"`). *)
structure FftKernels =
struct
  datatype norm = Backward | Ortho | Forward | Unnormalized
  datatype algorithm = SplitRadix | MixedRadix | Rader | Bluestein

  type plan_info = {
    length : int,
    factors : int list,
    algorithm : algorithm,
    estimatedBytes : int
  }

  val twoPi : real = 2.0 * Math.pi
  val halfSqrt2 : real = Math.sqrt 0.5
  val halfSqrt3 : real = 0.5 * Math.sqrt 3.0
  val quarterSqrt5 : real = 0.25 * Math.sqrt 5.0
  val cos2Pi5 : real = Math.cos (twoPi / 5.0)
  val sin2Pi5 : real = Math.sin (twoPi / 5.0)
  val cos4Pi5 : real = Math.cos (4.0 * Math.pi / 5.0)
  val sin4Pi5 : real = Math.sin (4.0 * Math.pi / 5.0)
  val cos2Pi7 : real = Math.cos (twoPi / 7.0)
  val sin2Pi7 : real = Math.sin (twoPi / 7.0)
  val cos4Pi7 : real = Math.cos (4.0 * Math.pi / 7.0)
  val sin4Pi7 : real = Math.sin (4.0 * Math.pi / 7.0)
  val cos6Pi7 : real = Math.cos (6.0 * Math.pi / 7.0)
  val sin6Pi7 : real = Math.sin (6.0 * Math.pi / 7.0)

  val maxIntInf : IntInf.int =
    IntInf.fromInt (case Int.maxInt of SOME m => m | NONE => 1073741823)

  val maxRealArrInf : IntInf.int = IntInf.fromInt RealArray.maxLen
  val maxRealVecInf : IntInf.int = IntInf.fromInt RealVector.maxLen

  (* 256-entry byte bit-reversal LUT for zero-allocation arbitrary-power-of-2 bit reversal. *)
  val byteRevLut : int vector =
    Vector.tabulate (256, fn i =>
      let
        fun loop (b, x, acc) =
          if b >= 8 then acc
          else loop (b + 1, x div 2, acc * 2 + (x mod 2))
      in
        loop (0, i, 0)
      end)

  fun bitReverse32 (bits : int, x : int) : int =
    let
      val w = Word32.fromInt x
      val b0 = Vector.sub (byteRevLut, Word32.toInt (Word32.andb (w, 0wxFF)))
      val b1 = Vector.sub (byteRevLut, Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF)))
      val b2 = Vector.sub (byteRevLut, Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF)))
      val b3 = Vector.sub (byteRevLut, Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF)))
      val rev32 =
        Word32.orb (Word32.<< (Word32.fromInt b0, 0w24),
          Word32.orb (Word32.<< (Word32.fromInt b1, 0w16),
            Word32.orb (Word32.<< (Word32.fromInt b2, 0w8), Word32.fromInt b3)))
    in
      Word32.toInt (Word32.>> (rev32, Word.fromInt (32 - bits)))
    end

  (* ---- Limit & Factorization Helpers ---- *)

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

  fun isPowerOfTwo (n : int) : bool =
    n >= 1 andalso Word.andb (Word.fromInt n, Word.fromInt (n - 1)) = 0w0

  fun log2Exact (n : int) : int =
    let
      fun lp (p, k) = if p >= n then k else lp (p * 2, k + 1)
    in
      lp (1, 0)
    end

  fun factorize (n : int) : int list =
    if n <= 0 then
      FftError.fail (FftError.InvalidLength, "FftPlan.factorize",
        "length must be positive, got " ^ Int.toString n)
    else if n = 1 then []
    else
      let
        fun pullSmall (rem, r, acc) =
          if rem mod r = 0 then pullSmall (rem div r, r, r :: acc)
          else (rem, acc)
        val (r1, a1) = pullSmall (n, 8, [])
        val (r2, a2) = pullSmall (r1, 4, a1)
        val (r3, a3) = pullSmall (r2, 2, a2)
        val (r4, a4) = pullSmall (r3, 5, a3)
        val (r5, a5) = pullSmall (r4, 3, a4)
        val (r6, a6) = pullSmall (r5, 7, a5)
        fun trial (rem, d, acc) =
          if rem <= 1 then acc
          else if d > rem div d then rem :: acc
          else if rem mod d = 0 then trial (rem div d, d, d :: acc)
          else trial (rem, d + 2, acc)
        val revFactors = trial (r6, 11, a6)
      in
        List.rev revFactors
      end

  fun isSmooth5 (n : int) : bool =
    if n <= 0 then false
    else
      let
        fun strip (x, p) = if x mod p = 0 then strip (x div p, p) else x
      in
        strip (strip (strip (n, 2), 3), 5) = 1
      end

  fun isSmooth7 (n : int) : bool =
    if n <= 0 then false
    else
      let
        fun strip (x, p) = if x mod p = 0 then strip (x div p, p) else x
      in
        strip (strip (strip (strip (n, 2), 3), 5), 7) = 1
      end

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

  fun nextSmooth7Inf (ctx : string, nInf : IntInf.int) : IntInf.int =
    if IntInf.<= (nInf, IntInf.fromInt 1) then IntInf.fromInt 1
    else
      let
        val i2 = IntInf.fromInt 2
        val i3 = IntInf.fromInt 3
        val i5 = IntInf.fromInt 5
        val i7 = IntInf.fromInt 7
        fun minOpt (NONE, v) = SOME v
          | minOpt (SOME b, v) = SOME (if IntInf.< (v, b) then v else b)
        fun loop7 (p2357, best) =
          if IntInf.>= (p2357, nInf) then minOpt (best, p2357)
          else loop7 (IntInf.* (p2357, i7), best)
        fun loop5 (p235, best) =
          if IntInf.>= (p235, nInf) then minOpt (best, p235)
          else loop5 (IntInf.* (p235, i5), loop7 (p235, best))
        fun loop3 (p23, best) =
          if IntInf.>= (p23, nInf) then minOpt (best, p23)
          else loop3 (IntInf.* (p23, i3), loop5 (p23, best))
        fun loop2 (p2, best) =
          if IntInf.>= (p2, nInf) then minOpt (best, p2)
          else loop2 (IntInf.* (p2, i2), loop3 (p2, best))
      in
        case loop2 (IntInf.fromInt 1, NONE) of
          SOME v => v
        | NONE => FftError.fail (FftError.LimitExceeded, ctx, "failed to find 7-smooth length")
      end

  fun nextFastLen (n : int) : int =
    if n < 0 then
      FftError.fail (FftError.InvalidLength, "FftPlan.nextFastLen",
        "length must be non-negative, got " ^ Int.toString n)
    else if n <= 1 then 1
    else
      let
        val v = nextSmooth5Inf ("FftPlan.nextFastLen", IntInf.fromInt n)
      in
        if IntInf.> (v, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, "FftPlan.nextFastLen",
            "nextFastLen exceeds int range")
        else IntInf.toInt v
      end

  fun nextFastLen7 (n : int) : int =
    if n < 0 then
      FftError.fail (FftError.InvalidLength, "FftPlan.nextFastLen7",
        "length must be non-negative, got " ^ Int.toString n)
    else if n <= 1 then 1
    else
      let
        val v = nextSmooth7Inf ("FftPlan.nextFastLen7", IntInf.fromInt n)
      in
        if IntInf.> (v, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, "FftPlan.nextFastLen7",
            "nextFastLen7 exceeds int range")
        else IntInf.toInt v
      end

  fun prevFastLen (n : int) : int =
    if n <= 0 then
      FftError.fail (FftError.InvalidLength, "FftPlan.prevFastLen",
        "length must be positive, got " ^ Int.toString n)
    else
      let
        val nInf = IntInf.fromInt n
        val i2 = IntInf.fromInt 2
        val i3 = IntInf.fromInt 3
        val i5 = IntInf.fromInt 5
        fun loop5 (p235, best) =
          if IntInf.> (p235, nInf) then best
          else loop5 (IntInf.* (p235, i5), if IntInf.> (p235, best) then p235 else best)
        fun loop3 (p23, best) =
          if IntInf.> (p23, nInf) then best
          else loop3 (IntInf.* (p23, i3), loop5 (p23, best))
        fun loop2 (p2, best) =
          if IntInf.> (p2, nInf) then best
          else loop2 (IntInf.* (p2, i2), loop3 (p2, best))
      in
        IntInf.toInt (loop2 (IntInf.fromInt 1, IntInf.fromInt 1))
      end

  (* ---- Number-Theoretic Helpers for Rader ---- *)

  fun powModInf (a : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val zero = IntInf.fromInt 0
      val one = IntInf.fromInt 1
      val two = IntInf.fromInt 2
      fun loop (base, exp, acc) =
        if exp = zero then acc
        else
          let
            val acc' = if IntInf.mod (exp, two) = one then IntInf.mod (IntInf.* (acc, base), m) else acc
          in
            loop (IntInf.mod (IntInf.* (base, base), m), IntInf.div (exp, two), acc')
          end
    in
      loop (IntInf.mod (a, m), e, one)
    end

  fun distinctPrimeFactors (n : int) : int list =
    let
      fun strip (x, d) = if x mod d = 0 then strip (x div d, d) else x
      fun loop (rem, d, acc) =
        if rem <= 1 then acc
        else if d > rem div d then rem :: acc
        else if rem mod d = 0 then loop (strip (rem, d), d + (if d = 2 then 1 else 2), d :: acc)
        else loop (rem, d + (if d = 2 then 1 else 2), acc)
    in
      loop (n, 2, [])
    end

  fun primitiveRootPrime (p : int) : int =
    let
      val phi = p - 1
      val qList = distinctPrimeFactors phi
      val pInf = IntInf.fromInt p
      val phiInf = IntInf.fromInt phi
      val oneInf = IntInf.fromInt 1
      fun ok gInf =
        List.all (fn q =>
          powModInf (gInf, IntInf.div (phiInf, IntInf.fromInt q), pInf) <> oneInf) qList
      fun search g =
        if g >= p then FftError.fail (FftError.InvalidArgument, "FftPlan.Rader", "no primitive root")
        else if ok (IntInf.fromInt g) then g
        else search (g + 1)
    in
      search 2
    end

  (* ---- Plan & Scratch Types ---- *)

  datatype stage_op =
      OpRadix2
    | OpRadix3
    | OpRadix4
    | OpRadix5
    | OpRadix7
    | OpRadix8
    | OpPrime of c128_plan

  and exec_kind =
      KTrivial
    | KSplitRadix of {
        bits : int,
        cosTab : RealVector.vector,
        sinTab : RealVector.vector
      }
    | KStockham of {
        stages : {radix : int, s : int, m : int, opKind : stage_op} vector,
        cosTab : RealVector.vector,
        sinTab : RealVector.vector
      }
    | KRader of {
        p : int,
        convLen : int,
        inPerm : int vector,
        outPerm : int vector,
        bFft : RealVector.vector,
        subPlan : c128_plan
      }
    | KBluestein of {
        n : int,
        m : int,
        chirp : RealVector.vector,
        bFft : RealVector.vector,
        subPlan : c128_plan
      }

  withtype c128_plan = {
    info : plan_info,
    kind : exec_kind,
    maxSubN : int,
    maxSubWork : int
  }

  type rfft_plan = {
    info : plan_info,
    isEven : bool,
    subPlan : c128_plan,
    unpackCos : RealVector.vector,
    unpackSin : RealVector.vector
  }

  datatype c128_scratch = Scratch of {
    bufA : RealArray.array,
    bufB : RealArray.array,
    subBuf : RealArray.array,
    subScratch : c128_scratch option
  }

  fun c128Info (pl : c128_plan) : plan_info = #info pl
  fun rfftInfo (pl : rfft_plan) : plan_info = #info pl

  fun useRaderForPrime (p : int) : bool =
    (p >= 11 andalso p <= 2048) orelse (p <= 65536 andalso isSmooth7 (p - 1))

  (* Estimate plan bytes + required RealArray size in IntInf BEFORE allocating. *)
  fun estimatePlanCostInf (n : int) : algorithm * IntInf.int * IntInf.int =
    if n = 1 then (MixedRadix, IntInf.fromInt 64, IntInf.fromInt 2)
    else if isPowerOfTwo n andalso n >= 64 then
      let
        val nInf = IntInf.fromInt n
        val bytes = IntInf.* (IntInf.fromInt 16, nInf)
      in
        (SplitRadix, bytes, IntInf.* (IntInf.fromInt 2, nInf))
      end
    else
      let
        val fs = factorize n
      in
        case fs of
          [p] =>
            if p <= 8 then
              let
                val nInf = IntInf.fromInt n
                val bytes = IntInf.* (IntInf.fromInt 16, nInf)
              in
                (MixedRadix, bytes, IntInf.* (IntInf.fromInt 2, nInf))
              end
            else if useRaderForPrime p then
              let
                val pm1 = p - 1
                val lInf =
                  if isSmooth7 pm1 then IntInf.fromInt pm1
                  else nextSmooth5Inf ("FftPlan.planC128", IntInf.fromInt (2 * pm1 - 1))
                val bytes = IntInf.+ (IntInf.* (IntInf.fromInt 16, IntInf.fromInt pm1),
                                      IntInf.* (IntInf.fromInt 48, lInf))
              in
                (Rader, bytes, IntInf.* (IntInf.fromInt 2, lInf))
              end
            else
              let
                val nInf = IntInf.fromInt n
                val mInf = nextSmooth5Inf ("FftPlan.planC128", IntInf.- (IntInf.* (IntInf.fromInt 2, nInf), IntInf.fromInt 1))
                val bytes = IntInf.+ (IntInf.* (IntInf.fromInt 16, nInf),
                                      IntInf.* (IntInf.fromInt 48, mInf))
              in
                (Bluestein, bytes, IntInf.* (IntInf.fromInt 2, mInf))
              end
        | _ =>
            let
              val nInf = IntInf.fromInt n
              fun addFactor (r, (bAcc, maxBuf)) =
                if r <= 8 then (bAcc, maxBuf)
                else
                  let
                    val (_, rb, rBuf) = estimatePlanCostInf r
                    val m' = if IntInf.> (rBuf, maxBuf) then rBuf else maxBuf
                  in
                    (IntInf.+ (bAcc, rb), m')
                  end
              val (subBytes, maxSubBuf) = List.foldl addFactor (IntInf.fromInt 0, IntInf.* (IntInf.fromInt 2, nInf)) fs
              val bytes = IntInf.+ (IntInf.* (IntInf.fromInt 16, nInf), subBytes)
            in
              (MixedRadix, bytes, maxSubBuf)
            end
      end

  fun buildTwiddles (n : int) : RealVector.vector * RealVector.vector =
    let
      val dn = Real.fromInt n
      val cosTab = RealVector.tabulate (n, fn k => Math.cos (twoPi * Real.fromInt k / dn))
      val sinTab = RealVector.tabulate (n, fn k => Math.sin (twoPi * Real.fromInt k / dn))
    in
      (cosTab, sinTab)
    end

  (* ---- Split-Radix Recursive DIF Kernel ---- *)

  fun splitRadixDIF (arr : RealArray.array, cosTab : RealVector.vector, sinTab : RealVector.vector,
                     sign : real, off : int, len : int, step : int) : unit =
    if len <= 1 then ()
    else if len = 2 then
      let
        val i0 = 2 * off
        val i1 = i0 + 2
        val x0r = RealArray.sub (arr, i0)
        val x0i = RealArray.sub (arr, i0 + 1)
        val x1r = RealArray.sub (arr, i1)
        val x1i = RealArray.sub (arr, i1 + 1)
      in
        RealArray.update (arr, i0, x0r + x1r);
        RealArray.update (arr, i0 + 1, x0i + x1i);
        RealArray.update (arr, i1, x0r - x1r);
        RealArray.update (arr, i1 + 1, x0i - x1i)
      end
    else if len = 4 then
      let
        val i0 = 2 * off
        val i1 = i0 + 2
        val i2 = i0 + 4
        val i3 = i0 + 6
        val x0r = RealArray.sub (arr, i0)
        val x0i = RealArray.sub (arr, i0 + 1)
        val x1r = RealArray.sub (arr, i1)
        val x1i = RealArray.sub (arr, i1 + 1)
        val x2r = RealArray.sub (arr, i2)
        val x2i = RealArray.sub (arr, i2 + 1)
        val x3r = RealArray.sub (arr, i3)
        val x3i = RealArray.sub (arr, i3 + 1)
        val t0r = x0r + x2r
        val t0i = x0i + x2i
        val t1r = x0r - x2r
        val t1i = x0i - x2i
        val t2r = x1r + x3r
        val t2i = x1i + x3i
        val t3r = x1r - x3r
        val t3i = x1i - x3i
        (* Output in bit-reversed order [0, 2, 1, 3] *)
      in
        RealArray.update (arr, i0, t0r + t2r);
        RealArray.update (arr, i0 + 1, t0i + t2i);
        RealArray.update (arr, i1, t0r - t2r);
        RealArray.update (arr, i1 + 1, t0i - t2i);
        RealArray.update (arr, i2, t1r - sign * t3i);
        RealArray.update (arr, i2 + 1, t1i + sign * t3r);
        RealArray.update (arr, i3, t1r + sign * t3i);
        RealArray.update (arr, i3 + 1, t1i - sign * t3r)
      end
    else
      let
        val n2 = len div 2
        val n4 = len div 4
        val n34 = n2 + n4
        fun bfly j =
          if j >= n4 then ()
          else
            let
              val p0 = 2 * (off + j)
              val p1 = 2 * (off + j + n4)
              val p2 = 2 * (off + j + n2)
              val p3 = 2 * (off + j + n34)
              val x0r = RealArray.sub (arr, p0)
              val x0i = RealArray.sub (arr, p0 + 1)
              val x1r = RealArray.sub (arr, p1)
              val x1i = RealArray.sub (arr, p1 + 1)
              val x2r = RealArray.sub (arr, p2)
              val x2i = RealArray.sub (arr, p2 + 1)
              val x3r = RealArray.sub (arr, p3)
              val x3i = RealArray.sub (arr, p3 + 1)
              val u0r = x0r - x2r
              val u0i = x0i - x2i
              val u1r = x1r - x3r
              val u1i = x1i - x3i
              (* v1 = u0 + (sign * i) * u1; v3 = u0 - (sign * i) * u1 *)
              val v1r = u0r - sign * u1i
              val v1i = u0i + sign * u1r
              val v3r = u0r + sign * u1i
              val v3i = u0i - sign * u1r
              val tw1 = j * step
              val tw3 = 3 * tw1
              val c1 = RealVector.sub (cosTab, tw1)
              val s1 = sign * RealVector.sub (sinTab, tw1)
              val c3 = RealVector.sub (cosTab, tw3)
              val s3 = sign * RealVector.sub (sinTab, tw3)
            in
              RealArray.update (arr, p0, x0r + x2r);
              RealArray.update (arr, p0 + 1, x0i + x2i);
              RealArray.update (arr, p1, x1r + x3r);
              RealArray.update (arr, p1 + 1, x1i + x3i);
              RealArray.update (arr, p2, c1 * v1r - s1 * v1i);
              RealArray.update (arr, p2 + 1, c1 * v1i + s1 * v1r);
              RealArray.update (arr, p3, c3 * v3r - s3 * v3i);
              RealArray.update (arr, p3 + 1, c3 * v3i + s3 * v3r);
              bfly (j + 1)
            end
      in
        bfly 0;
        splitRadixDIF (arr, cosTab, sinTab, sign, off, n2, step * 2);
        splitRadixDIF (arr, cosTab, sinTab, sign, off + n2, n4, step * 4);
        splitRadixDIF (arr, cosTab, sinTab, sign, off + n34, n4, step * 4)
      end

  fun bitRevPermute (arr : RealArray.array, n : int, bits : int) : unit =
    let
      fun loop i =
        if i >= n then ()
        else
          let
            val j = bitReverse32 (bits, i)
          in
            if i < j then
              let
                val i2 = 2 * i
                val j2 = 2 * j
                val tr = RealArray.sub (arr, i2)
                val ti = RealArray.sub (arr, i2 + 1)
              in
                RealArray.update (arr, i2, RealArray.sub (arr, j2));
                RealArray.update (arr, i2 + 1, RealArray.sub (arr, j2 + 1));
                RealArray.update (arr, j2, tr);
                RealArray.update (arr, j2 + 1, ti)
              end
            else ();
            loop (i + 1)
          end
    in
      loop 0
    end

  (* ---- Unrolled Stockham Stage Kernels (Radices 2, 3, 4, 5, 7, 8) ---- *)

  fun stockhamRadix2 (src : RealArray.array, dst : RealArray.array,
                      cosTab : RealVector.vector, sinTab : RealVector.vector,
                      sign : real, s : int, m : int) : unit =
    if s = 1 then
      let
        fun loop q =
          if q >= m then ()
          else
            let
              val i0 = 2 * q
              val i1 = 2 * (q + m)
              val o0 = 4 * q
              val z0r = RealArray.sub (src, i0)
              val z0i = RealArray.sub (src, i0 + 1)
              val z1r = RealArray.sub (src, i1)
              val z1i = RealArray.sub (src, i1 + 1)
            in
              RealArray.update (dst, o0, z0r + z1r);
              RealArray.update (dst, o0 + 1, z0i + z1i);
              RealArray.update (dst, o0 + 2, z0r - z1r);
              RealArray.update (dst, o0 + 3, z0i - z1i);
              loop (q + 1)
            end
      in
        loop 0
      end
    else
      let
        val ms = m * s
        val s2 = 2 * s
        fun loopQ q =
          if q >= m then ()
          else
            let
              val inBase = 2 * q * s
              val outBase = 2 * q * s2
              fun loopC c =
                if c >= s then ()
                else
                  let
                    val c2 = 2 * c
                    val i0 = inBase + c2
                    val i1 = i0 + 2 * ms
                    val z0r = RealArray.sub (src, i0)
                    val z0i = RealArray.sub (src, i0 + 1)
                    val x1r = RealArray.sub (src, i1)
                    val x1i = RealArray.sub (src, i1 + 1)
                    val tw = c * m
                    val w1r = RealVector.sub (cosTab, tw)
                    val w1i = sign * RealVector.sub (sinTab, tw)
                    val z1r = w1r * x1r - w1i * x1i
                    val z1i = w1r * x1i + w1i * x1r
                    val o0 = outBase + c2
                    val o1 = o0 + 2 * s
                  in
                    RealArray.update (dst, o0, z0r + z1r);
                    RealArray.update (dst, o0 + 1, z0i + z1i);
                    RealArray.update (dst, o1, z0r - z1r);
                    RealArray.update (dst, o1 + 1, z0i - z1i);
                    loopC (c + 1)
                  end
            in
              loopC 0;
              loopQ (q + 1)
            end
      in
        loopQ 0
      end

  fun stockhamRadix3 (src : RealArray.array, dst : RealArray.array,
                      cosTab : RealVector.vector, sinTab : RealVector.vector,
                      sign : real, s : int, m : int) : unit =
    let
      val ms = m * s
      val ms2 = 2 * ms
      val s2 = 2 * s
      val s4 = 4 * s
      val s3 = 3 * s
      val sin3 = sign * halfSqrt3
    in
      if s = 1 then
        let
          fun loopQ q =
            if q >= m then ()
            else
              let
                val i0 = 2 * q
                val i1 = i0 + 2 * ms
                val i2 = i0 + 2 * ms2
                val z0r = RealArray.sub (src, i0)
                val z0i = RealArray.sub (src, i0 + 1)
                val z1r = RealArray.sub (src, i1)
                val z1i = RealArray.sub (src, i1 + 1)
                val z2r = RealArray.sub (src, i2)
                val z2i = RealArray.sub (src, i2 + 1)
                val t1r = z1r + z2r
                val t1i = z1i + z2i
                val t2r = z0r - 0.5 * t1r
                val t2i = z0i - 0.5 * t1i
                val t3r = sin3 * (z1r - z2r)
                val t3i = sin3 * (z1i - z2i)
                val o0 = 6 * q
              in
                RealArray.update (dst, o0, z0r + t1r);
                RealArray.update (dst, o0 + 1, z0i + t1i);
                RealArray.update (dst, o0 + 2, t2r - t3i);
                RealArray.update (dst, o0 + 3, t2i + t3r);
                RealArray.update (dst, o0 + 4, t2r + t3i);
                RealArray.update (dst, o0 + 5, t2i - t3r);
                loopQ (q + 1)
              end
        in
          loopQ 0
        end
      else
        let
          fun loopQ q =
            if q >= m then ()
            else
              let
                val inBase = 2 * q * s
                val outBase = 2 * q * s3
                fun loopC c =
                  if c >= s then ()
                  else
                    let
                      val c2 = 2 * c
                      val i0 = inBase + c2
                      val i1 = i0 + 2 * ms
                      val i2 = i0 + 2 * ms2
                      val z0r = RealArray.sub (src, i0)
                      val z0i = RealArray.sub (src, i0 + 1)
                      val x1r = RealArray.sub (src, i1)
                      val x1i = RealArray.sub (src, i1 + 1)
                      val x2r = RealArray.sub (src, i2)
                      val x2i = RealArray.sub (src, i2 + 1)
                      val tw1 = c * m
                      val tw2 = 2 * tw1
                      val w1r = RealVector.sub (cosTab, tw1)
                      val w1i = sign * RealVector.sub (sinTab, tw1)
                      val w2r = RealVector.sub (cosTab, tw2)
                      val w2i = sign * RealVector.sub (sinTab, tw2)
                      val z1r = w1r * x1r - w1i * x1i
                      val z1i = w1r * x1i + w1i * x1r
                      val z2r = w2r * x2r - w2i * x2i
                      val z2i = w2r * x2i + w2i * x2r
                      val t1r = z1r + z2r
                      val t1i = z1i + z2i
                      val t2r = z0r - 0.5 * t1r
                      val t2i = z0i - 0.5 * t1i
                      val t3r = sin3 * (z1r - z2r)
                      val t3i = sin3 * (z1i - z2i)
                      val o0 = outBase + c2
                      val o1 = o0 + s2
                      val o2 = o0 + s4
                    in
                      RealArray.update (dst, o0, z0r + t1r);
                      RealArray.update (dst, o0 + 1, z0i + t1i);
                      RealArray.update (dst, o1, t2r - t3i);
                      RealArray.update (dst, o1 + 1, t2i + t3r);
                      RealArray.update (dst, o2, t2r + t3i);
                      RealArray.update (dst, o2 + 1, t2i - t3r);
                      loopC (c + 1)
                    end
              in
                loopC 0;
                loopQ (q + 1)
              end
        in
          loopQ 0
        end
    end

  fun stockhamRadix4 (src : RealArray.array, dst : RealArray.array,
                      cosTab : RealVector.vector, sinTab : RealVector.vector,
                      sign : real, s : int, m : int) : unit =
    let
      val ms = m * s
      val ms2 = 2 * ms
      val ms3 = 3 * ms
      val s2 = 2 * s
      val s4 = 4 * s
      val s6 = 6 * s
    in
      if s = 1 then
        let
          fun loopQ q =
            if q >= m then ()
            else
              let
                val i0 = 2 * q
                val i1 = i0 + 2 * ms
                val i2 = i0 + 2 * ms2
                val i3 = i0 + 2 * ms3
                val z0r = RealArray.sub (src, i0)
                val z0i = RealArray.sub (src, i0 + 1)
                val z1r = RealArray.sub (src, i1)
                val z1i = RealArray.sub (src, i1 + 1)
                val z2r = RealArray.sub (src, i2)
                val z2i = RealArray.sub (src, i2 + 1)
                val z3r = RealArray.sub (src, i3)
                val z3i = RealArray.sub (src, i3 + 1)
                val t0r = z0r + z2r
                val t0i = z0i + z2i
                val t1r = z0r - z2r
                val t1i = z0i - z2i
                val t2r = z1r + z3r
                val t2i = z1i + z3i
                val t3r = z1r - z3r
                val t3i = z1i - z3i
                val o0 = 8 * q
              in
                RealArray.update (dst, o0, t0r + t2r);
                RealArray.update (dst, o0 + 1, t0i + t2i);
                RealArray.update (dst, o0 + 2, t1r - sign * t3i);
                RealArray.update (dst, o0 + 3, t1i + sign * t3r);
                RealArray.update (dst, o0 + 4, t0r - t2r);
                RealArray.update (dst, o0 + 5, t0i - t2i);
                RealArray.update (dst, o0 + 6, t1r + sign * t3i);
                RealArray.update (dst, o0 + 7, t1i - sign * t3r);
                loopQ (q + 1)
              end
        in
          loopQ 0
        end
      else
        let
          fun loopQ q =
            if q >= m then ()
            else
              let
                val inBase = 2 * q * s
                val outBase = 2 * q * s4
                fun loopC c =
                  if c >= s then ()
                  else
                    let
                      val c2 = 2 * c
                      val i0 = inBase + c2
                      val i1 = i0 + 2 * ms
                      val i2 = i0 + 2 * ms2
                      val i3 = i0 + 2 * ms3
                      val z0r = RealArray.sub (src, i0)
                      val z0i = RealArray.sub (src, i0 + 1)
                      val x1r = RealArray.sub (src, i1)
                      val x1i = RealArray.sub (src, i1 + 1)
                      val x2r = RealArray.sub (src, i2)
                      val x2i = RealArray.sub (src, i2 + 1)
                      val x3r = RealArray.sub (src, i3)
                      val x3i = RealArray.sub (src, i3 + 1)
                      val tw1 = c * m
                      val tw2 = 2 * tw1
                      val tw3 = 3 * tw1
                      val w1r = RealVector.sub (cosTab, tw1)
                      val w1i = sign * RealVector.sub (sinTab, tw1)
                      val w2r = RealVector.sub (cosTab, tw2)
                      val w2i = sign * RealVector.sub (sinTab, tw2)
                      val w3r = RealVector.sub (cosTab, tw3)
                      val w3i = sign * RealVector.sub (sinTab, tw3)
                      val z1r = w1r * x1r - w1i * x1i
                      val z1i = w1r * x1i + w1i * x1r
                      val z2r = w2r * x2r - w2i * x2i
                      val z2i = w2r * x2i + w2i * x2r
                      val z3r = w3r * x3r - w3i * x3i
                      val z3i = w3r * x3i + w3i * x3r
                      val t0r = z0r + z2r
                      val t0i = z0i + z2i
                      val t1r = z0r - z2r
                      val t1i = z0i - z2i
                      val t2r = z1r + z3r
                      val t2i = z1i + z3i
                      val t3r = z1r - z3r
                      val t3i = z1i - z3i
                      val o0 = outBase + c2
                      val o1 = o0 + s2
                      val o2 = o0 + s4
                      val o3 = o0 + s6
                    in
                      RealArray.update (dst, o0, t0r + t2r);
                      RealArray.update (dst, o0 + 1, t0i + t2i);
                      RealArray.update (dst, o1, t1r - sign * t3i);
                      RealArray.update (dst, o1 + 1, t1i + sign * t3r);
                      RealArray.update (dst, o2, t0r - t2r);
                      RealArray.update (dst, o2 + 1, t0i - t2i);
                      RealArray.update (dst, o3, t1r + sign * t3i);
                      RealArray.update (dst, o3 + 1, t1i - sign * t3r);
                      loopC (c + 1)
                    end
              in
                loopC 0;
                loopQ (q + 1)
              end
        in
          loopQ 0
        end
    end

  fun stockhamRadix5 (src : RealArray.array, dst : RealArray.array,
                      cosTab : RealVector.vector, sinTab : RealVector.vector,
                      sign : real, s : int, m : int) : unit =
    let
      val ms = m * s
      val ms2 = 2 * ms
      val ms3 = 3 * ms
      val ms4 = 4 * ms
      val s2 = 2 * s
      val s4 = 4 * s
      val s6 = 6 * s
      val s8 = 8 * s
      val s5 = 5 * s
      val s1 = sign * sin2Pi5
      val s2c = sign * sin4Pi5
    in
      if s = 1 then
        let
          fun loopQ q =
            if q >= m then ()
            else
              let
                val i0 = 2 * q
                val i1 = i0 + 2 * ms
                val i2 = i0 + 2 * ms2
                val i3 = i0 + 2 * ms3
                val i4 = i0 + 2 * ms4
                val z0r = RealArray.sub (src, i0)
                val z0i = RealArray.sub (src, i0 + 1)
                val z1r = RealArray.sub (src, i1)
                val z1i = RealArray.sub (src, i1 + 1)
                val z2r = RealArray.sub (src, i2)
                val z2i = RealArray.sub (src, i2 + 1)
                val z3r = RealArray.sub (src, i3)
                val z3i = RealArray.sub (src, i3 + 1)
                val z4r = RealArray.sub (src, i4)
                val z4i = RealArray.sub (src, i4 + 1)
                val t1r = z1r + z4r
                val t1i = z1i + z4i
                val t2r = z2r + z3r
                val t2i = z2i + z3i
                val t3r = z1r - z4r
                val t3i = z1i - z4i
                val t4r = z2r - z3r
                val t4i = z2i - z3i
                val sum12r = t1r + t2r
                val sum12i = t1i + t2i
                val m1r = ~0.25 * sum12r
                val m1i = ~0.25 * sum12i
                val m2r = quarterSqrt5 * (t1r - t2r)
                val m2i = quarterSqrt5 * (t1i - t2i)
                val r1r = z0r + m1r + m2r
                val r1i = z0i + m1i + m2i
                val r2r = z0r + m1r - m2r
                val r2i = z0i + m1i - m2i
                val u1r = s1 * t3r + s2c * t4r
                val u1i = s1 * t3i + s2c * t4i
                val u2r = s2c * t3r - s1 * t4r
                val u2i = s2c * t3i - s1 * t4i
                val o0 = 10 * q
              in
                RealArray.update (dst, o0, z0r + sum12r);
                RealArray.update (dst, o0 + 1, z0i + sum12i);
                RealArray.update (dst, o0 + 2, r1r - u1i);
                RealArray.update (dst, o0 + 3, r1i + u1r);
                RealArray.update (dst, o0 + 8, r1r + u1i);
                RealArray.update (dst, o0 + 9, r1i - u1r);
                RealArray.update (dst, o0 + 4, r2r - u2i);
                RealArray.update (dst, o0 + 5, r2i + u2r);
                RealArray.update (dst, o0 + 6, r2r + u2i);
                RealArray.update (dst, o0 + 7, r2i - u2r);
                loopQ (q + 1)
              end
        in
          loopQ 0
        end
      else
        let
          fun loopQ q =
            if q >= m then ()
            else
              let
                val inBase = 2 * q * s
                val outBase = 2 * q * s5
                fun loopC c =
                  if c >= s then ()
                  else
                    let
                      val c2 = 2 * c
                      val i0 = inBase + c2
                      val i1 = i0 + 2 * ms
                      val i2 = i0 + 2 * ms2
                      val i3 = i0 + 2 * ms3
                      val i4 = i0 + 2 * ms4
                      val z0r = RealArray.sub (src, i0)
                      val z0i = RealArray.sub (src, i0 + 1)
                      val x1r = RealArray.sub (src, i1)
                      val x1i = RealArray.sub (src, i1 + 1)
                      val x2r = RealArray.sub (src, i2)
                      val x2i = RealArray.sub (src, i2 + 1)
                      val x3r = RealArray.sub (src, i3)
                      val x3i = RealArray.sub (src, i3 + 1)
                      val x4r = RealArray.sub (src, i4)
                      val x4i = RealArray.sub (src, i4 + 1)
                      val tw1 = c * m
                      val tw2 = 2 * tw1
                      val tw3 = 3 * tw1
                      val tw4 = 4 * tw1
                      val w1r = RealVector.sub (cosTab, tw1)
                      val w1i = sign * RealVector.sub (sinTab, tw1)
                      val w2r = RealVector.sub (cosTab, tw2)
                      val w2i = sign * RealVector.sub (sinTab, tw2)
                      val w3r = RealVector.sub (cosTab, tw3)
                      val w3i = sign * RealVector.sub (sinTab, tw3)
                      val w4r = RealVector.sub (cosTab, tw4)
                      val w4i = sign * RealVector.sub (sinTab, tw4)
                      val z1r = w1r * x1r - w1i * x1i
                      val z1i = w1r * x1i + w1i * x1r
                      val z2r = w2r * x2r - w2i * x2i
                      val z2i = w2r * x2i + w2i * x2r
                      val z3r = w3r * x3r - w3i * x3i
                      val z3i = w3r * x3i + w3i * x3r
                      val z4r = w4r * x4r - w4i * x4i
                      val z4i = w4r * x4i + w4i * x4r
                      val t1r = z1r + z4r
                      val t1i = z1i + z4i
                      val t2r = z2r + z3r
                      val t2i = z2i + z3i
                      val t3r = z1r - z4r
                      val t3i = z1i - z4i
                      val t4r = z2r - z3r
                      val t4i = z2i - z3i
                      val sum12r = t1r + t2r
                      val sum12i = t1i + t2i
                      val m1r = ~0.25 * sum12r
                      val m1i = ~0.25 * sum12i
                      val m2r = quarterSqrt5 * (t1r - t2r)
                      val m2i = quarterSqrt5 * (t1i - t2i)
                      val r1r = z0r + m1r + m2r
                      val r1i = z0i + m1i + m2i
                      val r2r = z0r + m1r - m2r
                      val r2i = z0i + m1i - m2i
                      val u1r = s1 * t3r + s2c * t4r
                      val u1i = s1 * t3i + s2c * t4i
                      val u2r = s2c * t3r - s1 * t4r
                      val u2i = s2c * t3i - s1 * t4i
                      val o0 = outBase + c2
                      val o1 = o0 + s2
                      val o2 = o0 + s4
                      val o3 = o0 + s6
                      val o4 = o0 + s8
                    in
                      RealArray.update (dst, o0, z0r + sum12r);
                      RealArray.update (dst, o0 + 1, z0i + sum12i);
                      RealArray.update (dst, o1, r1r - u1i);
                      RealArray.update (dst, o1 + 1, r1i + u1r);
                      RealArray.update (dst, o4, r1r + u1i);
                      RealArray.update (dst, o4 + 1, r1i - u1r);
                      RealArray.update (dst, o2, r2r - u2i);
                      RealArray.update (dst, o2 + 1, r2i + u2r);
                      RealArray.update (dst, o3, r2r + u2i);
                      RealArray.update (dst, o3 + 1, r2i - u2r);
                      loopC (c + 1)
                    end
              in
                loopC 0;
                loopQ (q + 1)
              end
        in
          loopQ 0
        end
    end

  fun stockhamRadix7 (src : RealArray.array, dst : RealArray.array,
                      cosTab : RealVector.vector, sinTab : RealVector.vector,
                      sign : real, s : int, m : int) : unit =
    let
      val ms = m * s
      val s2 = 2 * s
      val s4 = 4 * s
      val s6 = 6 * s
      val s8 = 8 * s
      val s10 = 10 * s
      val s12 = 12 * s
      val s7 = 7 * s
      val s1v = sign * sin2Pi7
      val s2v = sign * sin4Pi7
      val s3v = sign * sin6Pi7
      fun emit7 (o0, z0r, z0i, z1r, z1i, z2r, z2i, z3r, z3i, z4r, z4i, z5r, z5i, z6r, z6i) =
        let
          val t1r = z1r + z6r
          val t1i = z1i + z6i
          val t2r = z2r + z5r
          val t2i = z2i + z5i
          val t3r = z3r + z4r
          val t3i = z3i + z4i
          val d1r = z1r - z6r
          val d1i = z1i - z6i
          val d2r = z2r - z5r
          val d2i = z2i - z5i
          val d3r = z3r - z4r
          val d3i = z3i - z4i
          val r1r = z0r + cos2Pi7 * t1r + cos4Pi7 * t2r + cos6Pi7 * t3r
          val r1i = z0i + cos2Pi7 * t1i + cos4Pi7 * t2i + cos6Pi7 * t3i
          val r2r = z0r + cos4Pi7 * t1r + cos6Pi7 * t2r + cos2Pi7 * t3r
          val r2i = z0i + cos4Pi7 * t1i + cos6Pi7 * t2i + cos2Pi7 * t3i
          val r3r = z0r + cos6Pi7 * t1r + cos2Pi7 * t2r + cos4Pi7 * t3r
          val r3i = z0i + cos6Pi7 * t1i + cos2Pi7 * t2i + cos4Pi7 * t3i
          val u1r = s1v * d1r + s2v * d2r + s3v * d3r
          val u1i = s1v * d1i + s2v * d2i + s3v * d3i
          val u2r = s2v * d1r - s3v * d2r - s1v * d3r
          val u2i = s2v * d1i - s3v * d2i - s1v * d3i
          val u3r = s3v * d1r - s1v * d2r + s2v * d3r
          val u3i = s3v * d1i - s1v * d2i + s2v * d3i
        in
          RealArray.update (dst, o0, z0r + t1r + t2r + t3r);
          RealArray.update (dst, o0 + 1, z0i + t1i + t2i + t3i);
          RealArray.update (dst, o0 + s2, r1r - u1i);
          RealArray.update (dst, o0 + s2 + 1, r1i + u1r);
          RealArray.update (dst, o0 + s12, r1r + u1i);
          RealArray.update (dst, o0 + s12 + 1, r1i - u1r);
          RealArray.update (dst, o0 + s4, r2r - u2i);
          RealArray.update (dst, o0 + s4 + 1, r2i + u2r);
          RealArray.update (dst, o0 + s10, r2r + u2i);
          RealArray.update (dst, o0 + s10 + 1, r2i - u2r);
          RealArray.update (dst, o0 + s6, r3r - u3i);
          RealArray.update (dst, o0 + s6 + 1, r3i + u3r);
          RealArray.update (dst, o0 + s8, r3r + u3i);
          RealArray.update (dst, o0 + s8 + 1, r3i - u3r)
        end
    in
      if s = 1 then
        let
          fun loopQ q =
            if q >= m then ()
            else
              let
                val i0 = 2 * q
              in
                emit7 (14 * q,
                  RealArray.sub (src, i0), RealArray.sub (src, i0 + 1),
                  RealArray.sub (src, i0 + 2 * ms), RealArray.sub (src, i0 + 2 * ms + 1),
                  RealArray.sub (src, i0 + 4 * ms), RealArray.sub (src, i0 + 4 * ms + 1),
                  RealArray.sub (src, i0 + 6 * ms), RealArray.sub (src, i0 + 6 * ms + 1),
                  RealArray.sub (src, i0 + 8 * ms), RealArray.sub (src, i0 + 8 * ms + 1),
                  RealArray.sub (src, i0 + 10 * ms), RealArray.sub (src, i0 + 10 * ms + 1),
                  RealArray.sub (src, i0 + 12 * ms), RealArray.sub (src, i0 + 12 * ms + 1));
                loopQ (q + 1)
              end
        in
          loopQ 0
        end
      else
        let
          fun loopQ q =
            if q >= m then ()
            else
              let
                val inBase = 2 * q * s
                val outBase = 2 * q * s7
                fun loopC c =
                  if c >= s then ()
                  else
                    let
                      val c2 = 2 * c
                      val i0 = inBase + c2
                      val tw1 = c * m
                      val tw2 = 2 * tw1
                      val tw3 = 3 * tw1
                      val tw4 = 4 * tw1
                      val tw5 = 5 * tw1
                      val tw6 = 6 * tw1
                      val w1r = RealVector.sub (cosTab, tw1)
                      val w1i = sign * RealVector.sub (sinTab, tw1)
                      val w2r = RealVector.sub (cosTab, tw2)
                      val w2i = sign * RealVector.sub (sinTab, tw2)
                      val w3r = RealVector.sub (cosTab, tw3)
                      val w3i = sign * RealVector.sub (sinTab, tw3)
                      val w4r = RealVector.sub (cosTab, tw4)
                      val w4i = sign * RealVector.sub (sinTab, tw4)
                      val w5r = RealVector.sub (cosTab, tw5)
                      val w5i = sign * RealVector.sub (sinTab, tw5)
                      val w6r = RealVector.sub (cosTab, tw6)
                      val w6i = sign * RealVector.sub (sinTab, tw6)
                      val x1r = RealArray.sub (src, i0 + 2 * ms)
                      val x1i = RealArray.sub (src, i0 + 2 * ms + 1)
                      val x2r = RealArray.sub (src, i0 + 4 * ms)
                      val x2i = RealArray.sub (src, i0 + 4 * ms + 1)
                      val x3r = RealArray.sub (src, i0 + 6 * ms)
                      val x3i = RealArray.sub (src, i0 + 6 * ms + 1)
                      val x4r = RealArray.sub (src, i0 + 8 * ms)
                      val x4i = RealArray.sub (src, i0 + 8 * ms + 1)
                      val x5r = RealArray.sub (src, i0 + 10 * ms)
                      val x5i = RealArray.sub (src, i0 + 10 * ms + 1)
                      val x6r = RealArray.sub (src, i0 + 12 * ms)
                      val x6i = RealArray.sub (src, i0 + 12 * ms + 1)
                    in
                      emit7 (outBase + c2,
                        RealArray.sub (src, i0), RealArray.sub (src, i0 + 1),
                        w1r * x1r - w1i * x1i, w1r * x1i + w1i * x1r,
                        w2r * x2r - w2i * x2i, w2r * x2i + w2i * x2r,
                        w3r * x3r - w3i * x3i, w3r * x3i + w3i * x3r,
                        w4r * x4r - w4i * x4i, w4r * x4i + w4i * x4r,
                        w5r * x5r - w5i * x5i, w5r * x5i + w5i * x5r,
                        w6r * x6r - w6i * x6i, w6r * x6i + w6i * x6r);
                      loopC (c + 1)
                    end
              in
                loopC 0;
                loopQ (q + 1)
              end
        in
          loopQ 0
        end
    end

  fun stockhamRadix8 (src : RealArray.array, dst : RealArray.array,
                      cosTab : RealVector.vector, sinTab : RealVector.vector,
                      sign : real, s : int, m : int) : unit =
    let
      val ms = m * s
      val s2 = 2 * s
      val s4 = 4 * s
      val s6 = 6 * s
      val s8 = 8 * s
      val s10 = 10 * s
      val s12 = 12 * s
      val s14 = 14 * s
      val s8e = 8 * s
      fun emit8 (out0, z0r, z0i, z1r, z1i, z2r, z2i, z3r, z3i,
                 z4r, z4i, z5r, z5i, z6r, z6i, z7r, z7i) =
        let
          (* Even radix-4: z0, z2, z4, z6 *)
          val a0r = z0r + z4r
          val a0i = z0i + z4i
          val a1r = z0r - z4r
          val a1i = z0i - z4i
          val a2r = z2r + z6r
          val a2i = z2i + z6i
          val a3r = z2r - z6r
          val a3i = z2i - z6i
          val e0r = a0r + a2r
          val e0i = a0i + a2i
          val e2r = a0r - a2r
          val e2i = a0i - a2i
          val e1r = a1r - sign * a3i
          val e1i = a1i + sign * a3r
          val e3r = a1r + sign * a3i
          val e3i = a1i - sign * a3r
          (* Odd radix-4: z1, z3, z5, z7 *)
          val b0r = z1r + z5r
          val b0i = z1i + z5i
          val b1r = z1r - z5r
          val b1i = z1i - z5i
          val b2r = z3r + z7r
          val b2i = z3i + z7i
          val b3r = z3r - z7r
          val b3i = z3i - z7i
          val o0r = b0r + b2r
          val o0i = b0i + b2i
          val o2r = b0r - b2r
          val o2i = b0i - b2i
          val o1r = b1r - sign * b3i
          val o1i = b1i + sign * b3r
          val o3r = b1r + sign * b3i
          val o3i = b1i - sign * b3r
          (* Twiddles W_8^k *)
          val t1r = halfSqrt2 * (o1r - sign * o1i)
          val t1i = halfSqrt2 * (o1i + sign * o1r)
          val t2r = ~sign * o2i
          val t2i = sign * o2r
          val t3r = halfSqrt2 * (~o3r - sign * o3i)
          val t3i = halfSqrt2 * (~o3i + sign * o3r)
        in
          RealArray.update (dst, out0, e0r + o0r);
          RealArray.update (dst, out0 + 1, e0i + o0i);
          RealArray.update (dst, out0 + s8, e0r - o0r);
          RealArray.update (dst, out0 + s8 + 1, e0i - o0i);
          RealArray.update (dst, out0 + s2, e1r + t1r);
          RealArray.update (dst, out0 + s2 + 1, e1i + t1i);
          RealArray.update (dst, out0 + s10, e1r - t1r);
          RealArray.update (dst, out0 + s10 + 1, e1i - t1i);
          RealArray.update (dst, out0 + s4, e2r + t2r);
          RealArray.update (dst, out0 + s4 + 1, e2i + t2i);
          RealArray.update (dst, out0 + s12, e2r - t2r);
          RealArray.update (dst, out0 + s12 + 1, e2i - t2i);
          RealArray.update (dst, out0 + s6, e3r + t3r);
          RealArray.update (dst, out0 + s6 + 1, e3i + t3i);
          RealArray.update (dst, out0 + s14, e3r - t3r);
          RealArray.update (dst, out0 + s14 + 1, e3i - t3i)
        end
    in
      if s = 1 then
        let
          fun loopQ q =
            if q >= m then ()
            else
              let
                val i0 = 2 * q
              in
                emit8 (16 * q,
                  RealArray.sub (src, i0), RealArray.sub (src, i0 + 1),
                  RealArray.sub (src, i0 + 2 * ms), RealArray.sub (src, i0 + 2 * ms + 1),
                  RealArray.sub (src, i0 + 4 * ms), RealArray.sub (src, i0 + 4 * ms + 1),
                  RealArray.sub (src, i0 + 6 * ms), RealArray.sub (src, i0 + 6 * ms + 1),
                  RealArray.sub (src, i0 + 8 * ms), RealArray.sub (src, i0 + 8 * ms + 1),
                  RealArray.sub (src, i0 + 10 * ms), RealArray.sub (src, i0 + 10 * ms + 1),
                  RealArray.sub (src, i0 + 12 * ms), RealArray.sub (src, i0 + 12 * ms + 1),
                  RealArray.sub (src, i0 + 14 * ms), RealArray.sub (src, i0 + 14 * ms + 1));
                loopQ (q + 1)
              end
        in
          loopQ 0
        end
      else
        let
          fun loopQ q =
            if q >= m then ()
            else
              let
                val inBase = 2 * q * s
                val outBase = 2 * q * s8e
                fun loopC c =
                  if c >= s then ()
                  else
                    let
                      val c2 = 2 * c
                      val i0 = inBase + c2
                      val tw1 = c * m
                      val tw2 = 2 * tw1
                      val tw3 = 3 * tw1
                      val tw4 = 4 * tw1
                      val tw5 = 5 * tw1
                      val tw6 = 6 * tw1
                      val tw7 = 7 * tw1
                      val w1r = RealVector.sub (cosTab, tw1)
                      val w1i = sign * RealVector.sub (sinTab, tw1)
                      val w2r = RealVector.sub (cosTab, tw2)
                      val w2i = sign * RealVector.sub (sinTab, tw2)
                      val w3r = RealVector.sub (cosTab, tw3)
                      val w3i = sign * RealVector.sub (sinTab, tw3)
                      val w4r = RealVector.sub (cosTab, tw4)
                      val w4i = sign * RealVector.sub (sinTab, tw4)
                      val w5r = RealVector.sub (cosTab, tw5)
                      val w5i = sign * RealVector.sub (sinTab, tw5)
                      val w6r = RealVector.sub (cosTab, tw6)
                      val w6i = sign * RealVector.sub (sinTab, tw6)
                      val w7r = RealVector.sub (cosTab, tw7)
                      val w7i = sign * RealVector.sub (sinTab, tw7)
                      val x1r = RealArray.sub (src, i0 + 2 * ms)
                      val x1i = RealArray.sub (src, i0 + 2 * ms + 1)
                      val x2r = RealArray.sub (src, i0 + 4 * ms)
                      val x2i = RealArray.sub (src, i0 + 4 * ms + 1)
                      val x3r = RealArray.sub (src, i0 + 6 * ms)
                      val x3i = RealArray.sub (src, i0 + 6 * ms + 1)
                      val x4r = RealArray.sub (src, i0 + 8 * ms)
                      val x4i = RealArray.sub (src, i0 + 8 * ms + 1)
                      val x5r = RealArray.sub (src, i0 + 10 * ms)
                      val x5i = RealArray.sub (src, i0 + 10 * ms + 1)
                      val x6r = RealArray.sub (src, i0 + 12 * ms)
                      val x6i = RealArray.sub (src, i0 + 12 * ms + 1)
                      val x7r = RealArray.sub (src, i0 + 14 * ms)
                      val x7i = RealArray.sub (src, i0 + 14 * ms + 1)
                    in
                      emit8 (outBase + c2,
                        RealArray.sub (src, i0), RealArray.sub (src, i0 + 1),
                        w1r * x1r - w1i * x1i, w1r * x1i + w1i * x1r,
                        w2r * x2r - w2i * x2i, w2r * x2i + w2i * x2r,
                        w3r * x3r - w3i * x3i, w3r * x3i + w3i * x3r,
                        w4r * x4r - w4i * x4i, w4r * x4i + w4i * x4r,
                        w5r * x5r - w5i * x5i, w5r * x5i + w5i * x5r,
                        w6r * x6r - w6i * x6i, w6r * x6i + w6i * x6r,
                        w7r * x7r - w7i * x7i, w7r * x7i + w7i * x7r);
                      loopC (c + 1)
                    end
              in
                loopC 0;
                loopQ (q + 1)
              end
        in
          loopQ 0
        end
    end

  (* ---- Scaling & Copy Helpers ---- *)

  fun scaleFactor (n : int, forward : bool, norm : norm) : real =
    case norm of
      Backward => if forward then 1.0 else 1.0 / Real.fromInt n
    | Ortho => 1.0 / Math.sqrt (Real.fromInt n)
    | Forward => if forward then 1.0 / Real.fromInt n else 1.0
    | Unnormalized => 1.0

  fun scaleC128Array (arr : RealArray.array, lenReals : int, scale : real) : unit =
    if Real.== (scale, 1.0) then ()
    else
      let
        fun lp i =
          if i >= lenReals then ()
          else (RealArray.update (arr, i, scale * RealArray.sub (arr, i)); lp (i + 1))
      in
        lp 0
      end

  fun copyC128Slice (src : RealArray.array, srcOff : int, dst : RealArray.array, dstOff : int, lenReals : int) : unit =
    let
      fun lp i =
        if i >= lenReals then ()
        else (RealArray.update (dst, dstOff + i, RealArray.sub (src, srcOff + i)); lp (i + 1))
    in
      lp 0
    end

  fun conjC128Prefix (arr : RealArray.array, n : int) : unit =
    let
      fun lp i =
        if i >= n then ()
        else
          let val idx = 2 * i + 1
          in RealArray.update (arr, idx, ~(RealArray.sub (arr, idx))); lp (i + 1) end
    in
      lp 0
    end

  (* ---- Plan Execution (Zero Heap Allocation) ---- *)

  fun execC128Unnormalized (pl : c128_plan, forward : bool, arr : RealArray.array, sc : c128_scratch) : unit =
    let
      val n = #length (#info pl)
    in
      if n <= 1 then ()
      else
        case #kind pl of
          KTrivial => ()
        | KSplitRadix {bits, cosTab, sinTab} =>
            let
              val sign = if forward then ~1.0 else 1.0
            in
              splitRadixDIF (arr, cosTab, sinTab, sign, 0, n, 1);
              bitRevPermute (arr, n, bits)
            end
        | KStockham {stages, cosTab, sinTab} =>
            let
              val sign = if forward then ~1.0 else 1.0
              val numStages = Vector.length stages
              val Scratch {bufA, subBuf, subScratch, ...} = sc
              val () =
                if numStages mod 2 = 1 then
                  copyC128Slice (arr, 0, bufA, 0, 2 * n)
                else ()
              fun runStage (idx, srcBuf, dstBuf) =
                if idx >= numStages then ()
                else
                  let
                    val {radix, s, m, opKind} = Vector.sub (stages, idx)
                    val () =
                      case opKind of
                        OpRadix2 => stockhamRadix2 (srcBuf, dstBuf, cosTab, sinTab, sign, s, m)
                      | OpRadix3 => stockhamRadix3 (srcBuf, dstBuf, cosTab, sinTab, sign, s, m)
                      | OpRadix4 => stockhamRadix4 (srcBuf, dstBuf, cosTab, sinTab, sign, s, m)
                      | OpRadix5 => stockhamRadix5 (srcBuf, dstBuf, cosTab, sinTab, sign, s, m)
                      | OpRadix7 => stockhamRadix7 (srcBuf, dstBuf, cosTab, sinTab, sign, s, m)
                      | OpRadix8 => stockhamRadix8 (srcBuf, dstBuf, cosTab, sinTab, sign, s, m)
                      | OpPrime subPl =>
                          let
                            val subSc =
                              case subScratch of
                                SOME x => x
                              | NONE => FftError.fail (FftError.ShapeMismatch, "FftPlan.exec", "missing prime stage scratch")
                            val ms = m * s
                            fun loopQ q =
                              if q >= m then ()
                              else
                                let
                                  val inBase = 2 * q * s
                                  val outBase = 2 * q * radix * s
                                  fun loopC c =
                                    if c >= s then ()
                                    else
                                      let
                                        val c2 = 2 * c
                                        val i0 = inBase + c2
                                        fun gather b =
                                          if b >= radix then ()
                                          else
                                            let
                                              val idxIn = i0 + 2 * b * ms
                                              val xr = RealArray.sub (srcBuf, idxIn)
                                              val xi = RealArray.sub (srcBuf, idxIn + 1)
                                              val (zr, zi) =
                                                if s = 1 orelse b = 0 then (xr, xi)
                                                else
                                                  let
                                                    val tw = b * c * m
                                                    val wr = RealVector.sub (cosTab, tw)
                                                    val wi = sign * RealVector.sub (sinTab, tw)
                                                  in
                                                    (wr * xr - wi * xi, wr * xi + wi * xr)
                                                  end
                                            in
                                              RealArray.update (subBuf, 2 * b, zr);
                                              RealArray.update (subBuf, 2 * b + 1, if forward then zi else ~zi);
                                              gather (b + 1)
                                            end
                                        val () = gather 0
                                        val () = execC128Unnormalized (subPl, true, subBuf, subSc)
                                        fun scatter v =
                                          if v >= radix then ()
                                          else
                                            let
                                              val idxOut = outBase + c2 + 2 * v * s
                                              val yr = RealArray.sub (subBuf, 2 * v)
                                              val yi = RealArray.sub (subBuf, 2 * v + 1)
                                            in
                                              RealArray.update (dstBuf, idxOut, yr);
                                              RealArray.update (dstBuf, idxOut + 1, if forward then yi else ~yi);
                                              scatter (v + 1)
                                            end
                                      in
                                        scatter 0;
                                        loopC (c + 1)
                                      end
                                in
                                  loopC 0;
                                  loopQ (q + 1)
                                end
                          in
                            loopQ 0
                          end
                  in
                    runStage (idx + 1, dstBuf, srcBuf)
                  end
            in
              if numStages mod 2 = 1 then runStage (0, bufA, arr)
              else runStage (0, arr, bufA)
            end
        | KRader {p, convLen, inPerm, outPerm, bFft, subPlan} =>
            let
              val Scratch {bufA, bufB = _, subBuf = _, subScratch} = sc
              val subSc =
                case subScratch of
                  SOME x => x
                | NONE => FftError.fail (FftError.ShapeMismatch, "FftPlan.exec", "missing Rader scratch")
              val pm1 = p - 1
              val () = if not forward then conjC128Prefix (arr, p) else ()
              val x0r = RealArray.sub (arr, 0)
              val x0i = RealArray.sub (arr, 1)
              fun sumAll (j, sr, si) =
                if j >= p then (sr, si)
                else sumAll (j + 1, sr + RealArray.sub (arr, 2 * j), si + RealArray.sub (arr, 2 * j + 1))
              val (dcR, dcI) = sumAll (1, x0r, x0i)
              fun fillA q =
                if q >= pm1 then ()
                else
                  let
                    val idx = 2 * Vector.sub (inPerm, q)
                  in
                    RealArray.update (bufA, 2 * q, RealArray.sub (arr, idx));
                    RealArray.update (bufA, 2 * q + 1, RealArray.sub (arr, idx + 1));
                    fillA (q + 1)
                  end
              fun zeroPad q =
                if q >= convLen then ()
                else (RealArray.update (bufA, 2 * q, 0.0); RealArray.update (bufA, 2 * q + 1, 0.0); zeroPad (q + 1))
              val () = fillA 0
              val () = zeroPad pm1
              val () = execC128Unnormalized (subPlan, true, bufA, subSc)
              fun mulSpec j =
                if j >= convLen then ()
                else
                  let
                    val j2 = 2 * j
                    val ar = RealArray.sub (bufA, j2)
                    val ai = RealArray.sub (bufA, j2 + 1)
                    val br = RealVector.sub (bFft, j2)
                    val bi = RealVector.sub (bFft, j2 + 1)
                  in
                    RealArray.update (bufA, j2, ar * br - ai * bi);
                    RealArray.update (bufA, j2 + 1, ar * bi + ai * br);
                    mulSpec (j + 1)
                  end
              val () = mulSpec 0
              val () = execC128Unnormalized (subPlan, false, bufA, subSc)
              val invL = 1.0 / Real.fromInt convLen
              val () = (RealArray.update (arr, 0, dcR); RealArray.update (arr, 1, dcI))
              fun writeOut u =
                if u >= pm1 then ()
                else
                  let
                    val idx = 2 * Vector.sub (outPerm, u)
                    val u2 = 2 * u
                  in
                    RealArray.update (arr, idx, x0r + invL * RealArray.sub (bufA, u2));
                    RealArray.update (arr, idx + 1, x0i + invL * RealArray.sub (bufA, u2 + 1));
                    writeOut (u + 1)
                  end
            in
              writeOut 0;
              if not forward then conjC128Prefix (arr, p) else ()
            end
        | KBluestein {n, m, chirp, bFft, subPlan} =>
            let
              val Scratch {bufA, bufB = _, subBuf = _, subScratch} = sc
              val subSc =
                case subScratch of
                  SOME x => x
                | NONE => FftError.fail (FftError.ShapeMismatch, "FftPlan.exec", "missing Bluestein scratch")
              val () = if not forward then conjC128Prefix (arr, n) else ()
              fun loadA k =
                if k >= n then ()
                else
                  let
                    val k2 = 2 * k
                    val xr = RealArray.sub (arr, k2)
                    val xi = RealArray.sub (arr, k2 + 1)
                    val wr = RealVector.sub (chirp, k2)
                    val wi = RealVector.sub (chirp, k2 + 1)
                  in
                    RealArray.update (bufA, k2, xr * wr - xi * wi);
                    RealArray.update (bufA, k2 + 1, xr * wi + xi * wr);
                    loadA (k + 1)
                  end
              fun zeroPad k =
                if k >= m then ()
                else (RealArray.update (bufA, 2 * k, 0.0); RealArray.update (bufA, 2 * k + 1, 0.0); zeroPad (k + 1))
              val () = loadA 0
              val () = zeroPad n
              val () = execC128Unnormalized (subPlan, true, bufA, subSc)
              fun mulB j =
                if j >= m then ()
                else
                  let
                    val j2 = 2 * j
                    val ar = RealArray.sub (bufA, j2)
                    val ai = RealArray.sub (bufA, j2 + 1)
                    val br = RealVector.sub (bFft, j2)
                    val bi = RealVector.sub (bFft, j2 + 1)
                  in
                    RealArray.update (bufA, j2, ar * br - ai * bi);
                    RealArray.update (bufA, j2 + 1, ar * bi + ai * br);
                    mulB (j + 1)
                  end
              val () = mulB 0
              val () = execC128Unnormalized (subPlan, false, bufA, subSc)
              val invM = 1.0 / Real.fromInt m
              fun finish k =
                if k >= n then ()
                else
                  let
                    val k2 = 2 * k
                    val cr = RealArray.sub (bufA, k2) * invM
                    val ci = RealArray.sub (bufA, k2 + 1) * invM
                    val wr = RealVector.sub (chirp, k2)
                    val wi = RealVector.sub (chirp, k2 + 1)
                  in
                    RealArray.update (arr, k2, cr * wr - ci * wi);
                    RealArray.update (arr, k2 + 1, cr * wi + ci * wr);
                    finish (k + 1)
                  end
            in
              finish 0;
              if not forward then conjC128Prefix (arr, n) else ()
            end
    end

  fun allocScratch (pl : c128_plan) : c128_scratch =
    let
      val n = #length (#info pl)
      val (bufLen, subScratch) =
        case #kind pl of
          KTrivial => (2, NONE)
        | KSplitRadix _ => (2 * n, NONE)
        | KStockham {stages, ...} =>
            let
              fun collectPrimePlans (i, acc) =
                if i >= Vector.length stages then acc
                else
                  case #opKind (Vector.sub (stages, i)) of
                    OpPrime subPl => collectPrimePlans (i + 1, subPl :: acc)
                  | _ => collectPrimePlans (i + 1, acc)
              val primePlans = collectPrimePlans (0, [])
              val subSc =
                case primePlans of
                  [] => NONE
                | _ =>
                    let
                      fun maxOf f = List.foldl (fn (p, m) => Int.max (f p, m)) 0 primePlans
                      val reqA = maxOf #maxSubWork
                      val reqB = maxOf (fn p => 2 * (#length (#info p)))
                      fun nestedPlanOf p =
                        case #kind p of
                          KRader {subPlan, ...} => SOME subPlan
                        | KBluestein {subPlan, ...} => SOME subPlan
                        | _ => NONE
                      val nestedPlans = List.mapPartial nestedPlanOf primePlans
                      val nestedSc =
                        case nestedPlans of
                          [] => NONE
                        | _ =>
                            let
                              val nReqA = List.foldl (fn (p, m) => Int.max (#maxSubWork p, m)) 0 nestedPlans
                              val nReqB = List.foldl (fn (p, m) => Int.max (2 * (#length (#info p)), m)) 0 nestedPlans
                              val sz = Int.max (nReqA, nReqB)
                            in
                              SOME (Scratch {
                                bufA = RealArray.array (sz, 0.0),
                                bufB = RealArray.array (sz, 0.0),
                                subBuf = RealArray.array (0, 0.0),
                                subScratch = NONE
                              })
                            end
                    in
                      SOME (Scratch {
                        bufA = RealArray.array (reqA, 0.0),
                        bufB = RealArray.array (reqB, 0.0),
                        subBuf = RealArray.array (0, 0.0),
                        subScratch = nestedSc
                      })
                    end
            in
              (2 * n, subSc)
            end
        | KRader {convLen, subPlan, ...} => (2 * convLen, SOME (allocScratch subPlan))
        | KBluestein {m, subPlan, ...} => (2 * m, SOME (allocScratch subPlan))
      val subBufLen = if #maxSubN pl > 0 then 2 * (#maxSubN pl) else 0
    in
      Scratch {
        bufA = RealArray.array (bufLen, 0.0),
        bufB = RealArray.array (2 * n, 0.0),
        subBuf = RealArray.array (subBufLen, 0.0),
        subScratch = subScratch
      }
    end

  (* ---- Plan Builders ---- *)

  fun buildPlanUnchecked (n : int) : c128_plan =
    let
      val fs = factorize n
    in
      if n = 1 then
        {
          info = {length = 1, factors = [], algorithm = MixedRadix, estimatedBytes = 64},
          kind = KTrivial,
          maxSubN = 0,
          maxSubWork = 2
        }
      else if isPowerOfTwo n andalso n >= 64 then
        let
          val bits = log2Exact n
          val (cosTab, sinTab) = buildTwiddles n
          val estBytes = 16 * n
        in
          {
            info = {length = n, factors = fs, algorithm = SplitRadix, estimatedBytes = estBytes},
            kind = KSplitRadix {bits = bits, cosTab = cosTab, sinTab = sinTab},
            maxSubN = 0,
            maxSubWork = 2 * n
          }
        end
      else
        case fs of
          [p] =>
            if p <= 8 then
              let
                val (cosTab, sinTab) = buildTwiddles n
                val opK =
                  case p of
                    2 => OpRadix2
                  | 3 => OpRadix3
                  | 4 => OpRadix4
                  | 5 => OpRadix5
                  | 7 => OpRadix7
                  | 8 => OpRadix8
                  | _ => OpRadix2
                val stage = {radix = p, s = 1, m = 1, opKind = opK}
              in
                {
                  info = {length = n, factors = fs, algorithm = MixedRadix, estimatedBytes = 16 * n},
                  kind = KStockham {stages = Vector.fromList [stage], cosTab = cosTab, sinTab = sinTab},
                  maxSubN = 0,
                  maxSubWork = 2 * n
                }
              end
            else if useRaderForPrime p then
              let
                val pm1 = p - 1
                val convLen =
                  if isSmooth7 pm1 then pm1
                  else nextFastLen (2 * pm1 - 1)
                val g = primitiveRootPrime p
                val gInf = IntInf.fromInt g
                val pInf = IntInf.fromInt p
                val gInvInf = powModInf (gInf, IntInf.fromInt (p - 2), pInf)
                val inPermArr = Array.array (pm1, 0)
                val outPermArr = Array.array (pm1, 0)
                fun buildPerms (q, curIn, curOut) =
                  if q >= pm1 then ()
                  else (
                    Array.update (inPermArr, q, IntInf.toInt curIn);
                    Array.update (outPermArr, q, IntInf.toInt curOut);
                    buildPerms (q + 1,
                      IntInf.mod (IntInf.* (curIn, gInf), pInf),
                      IntInf.mod (IntInf.* (curOut, gInvInf), pInf))
                  )
                val () = buildPerms (0, IntInf.fromInt 1, IntInf.fromInt 1)
                val inPerm = Array.vector inPermArr
                val outPerm = Array.vector outPermArr
                val bArr = RealArray.array (2 * convLen, 0.0)
                val dp = Real.fromInt p
                fun setB (r, idx) =
                  let
                    val k = Vector.sub (outPerm, idx)
                    val ang = twoPi * Real.fromInt k / dp
                  in
                    RealArray.update (bArr, 2 * r, Math.cos ang);
                    RealArray.update (bArr, 2 * r + 1, ~(Math.sin ang))
                  end
                val () = setB (0, 0)
                val () =
                  if convLen = pm1 then
                    let
                      fun lp r = if r >= pm1 then () else (setB (r, r); lp (r + 1))
                    in lp 1 end
                  else
                    let
                      fun lp r =
                        if r >= pm1 then ()
                        else (setB (r, r); setB (convLen - r, pm1 - r); lp (r + 1))
                    in lp 1 end
                val subPlan = buildPlanUnchecked convLen
                val subSc = allocScratch subPlan
                val () = execC128Unnormalized (subPlan, true, bArr, subSc)
                val bFft = RealArray.vector bArr
                val estBytes = 16 * pm1 + 48 * convLen
              in
                {
                  info = {length = p, factors = fs, algorithm = Rader, estimatedBytes = estBytes},
                  kind = KRader {
                    p = p,
                    convLen = convLen,
                    inPerm = inPerm,
                    outPerm = outPerm,
                    bFft = bFft,
                    subPlan = subPlan
                  },
                  maxSubN = 0,
                  maxSubWork = 2 * convLen
                }
              end
            else
              let
                val m = nextFastLen (2 * n - 1)
                val n2Inf = IntInf.* (IntInf.fromInt 2, IntInf.fromInt n)
                val dn = Real.fromInt n
                val chirpArr = RealArray.array (2 * n, 0.0)
                fun fillChirp k =
                  if k >= n then ()
                  else
                    let
                      val kInf = IntInf.fromInt k
                      val rem = IntInf.toInt (IntInf.mod (IntInf.* (kInf, kInf), n2Inf))
                      val ang = Math.pi * Real.fromInt rem / dn
                    in
                      RealArray.update (chirpArr, 2 * k, Math.cos ang);
                      RealArray.update (chirpArr, 2 * k + 1, ~(Math.sin ang));
                      fillChirp (k + 1)
                    end
                val () = fillChirp 0
                val chirp = RealArray.vector chirpArr
                val bArr = RealArray.array (2 * m, 0.0)
                val () = RealArray.update (bArr, 0, 1.0)
                fun fillB k =
                  if k >= n then ()
                  else
                    let
                      val cr = RealVector.sub (chirp, 2 * k)
                      val ci = ~(RealVector.sub (chirp, 2 * k + 1))
                    in
                      RealArray.update (bArr, 2 * k, cr);
                      RealArray.update (bArr, 2 * k + 1, ci);
                      RealArray.update (bArr, 2 * (m - k), cr);
                      RealArray.update (bArr, 2 * (m - k) + 1, ci);
                      fillB (k + 1)
                    end
                val () = fillB 1
                val subPlan = buildPlanUnchecked m
                val subSc = allocScratch subPlan
                val () = execC128Unnormalized (subPlan, true, bArr, subSc)
                val bFft = RealArray.vector bArr
                val estBytes = 16 * n + 48 * m
              in
                {
                  info = {length = n, factors = fs, algorithm = Bluestein, estimatedBytes = estBytes},
                  kind = KBluestein {n = n, m = m, chirp = chirp, bFft = bFft, subPlan = subPlan},
                  maxSubN = 0,
                  maxSubWork = 2 * m
                }
              end
        | _ =>
            let
              val (cosTab, sinTab) = buildTwiddles n
              fun buildStages ([], _, acc, maxSub, subBytes) =
                    (Vector.fromList (List.rev acc), maxSub, subBytes)
                | buildStages (r :: rest, s, acc, maxSub, subBytes) =
                    let
                      val m = n div (r * s)
                      val (opK, ms', sb') =
                        case r of
                          2 => (OpRadix2, maxSub, subBytes)
                        | 3 => (OpRadix3, maxSub, subBytes)
                        | 4 => (OpRadix4, maxSub, subBytes)
                        | 5 => (OpRadix5, maxSub, subBytes)
                        | 7 => (OpRadix7, maxSub, subBytes)
                        | 8 => (OpRadix8, maxSub, subBytes)
                        | p =>
                            let
                              val subPl = buildPlanUnchecked p
                              val ms'' = Int.max (maxSub, p)
                              val sb'' = subBytes + #estimatedBytes (#info subPl)
                            in
                              (OpPrime subPl, ms'', sb'')
                            end
                    in
                      buildStages (rest, r * s, {radix = r, s = s, m = m, opKind = opK} :: acc, ms', sb')
                    end
              val (stages, maxSub, subBytes) = buildStages (fs, 1, [], 0, 0)
            in
              {
                info = {
                  length = n,
                  factors = fs,
                  algorithm = MixedRadix,
                  estimatedBytes = 16 * n + subBytes
                },
                kind = KStockham {stages = stages, cosTab = cosTab, sinTab = sinTab},
                maxSubN = maxSub,
                maxSubWork = 2 * n
              }
            end
    end

  fun planC128WithLimits (lim : FftError.limits) (n : int) : c128_plan =
    let
      val ctx = "FftPlan.planC128"
    in
      if n <= 0 then
        FftError.fail (FftError.InvalidLength, ctx,
          "FFT length must be positive, got " ^ Int.toString n)
      else
        let
          val () = checkElements (ctx, lim, IntInf.fromInt n)
          val (_, estBytesInf, reqBufInf) = estimatePlanCostInf n
          val _ = checkRealBufInf (ctx, reqBufInf)
          val _ = checkPlanBytes (ctx, lim, estBytesInf)
        in
          buildPlanUnchecked n
        end
    end

  fun planRfftWithLimits (lim : FftError.limits) (n : int) : rfft_plan =
    let
      val ctx = "FftPlan.planRfft"
    in
      if n <= 0 then
        FftError.fail (FftError.InvalidLength, ctx,
          "RFFT length must be positive, got " ^ Int.toString n)
      else
        let
          val () = checkElements (ctx, lim, IntInf.fromInt n)
          val isEven = (n mod 2 = 0)
          val subN = if isEven then n div 2 else n
          val (_, subBytesInf, subBufInf) = estimatePlanCostInf subN
          val unpackLen = if isEven then subN div 2 + 1 else 0
          val extraBytes = IntInf.* (IntInf.fromInt 16, IntInf.fromInt unpackLen)
          val totalBytesInf = IntInf.+ (subBytesInf, extraBytes)
          val outLenInf = IntInf.* (IntInf.fromInt 2, IntInf.fromInt (n div 2 + 1))
          val _ = checkRealBufInf (ctx, if IntInf.> (outLenInf, subBufInf) then outLenInf else subBufInf)
          val estBytes = checkPlanBytes (ctx, lim, totalBytesInf)
          val subPl = buildPlanUnchecked subN
          val (unpackCos, unpackSin) =
            if isEven then
              let
                val dn = Real.fromInt n
                val c = RealVector.tabulate (unpackLen, fn k => Math.cos (twoPi * Real.fromInt k / dn))
                val s = RealVector.tabulate (unpackLen, fn k => Math.sin (twoPi * Real.fromInt k / dn))
              in
                (c, s)
              end
            else (RealVector.fromList [], RealVector.fromList [])
          val subInfo = #info subPl
        in
          {
            info = {
              length = n,
              factors = factorize n,
              algorithm = #algorithm subInfo,
              estimatedBytes = estBytes
            },
            isEven = isEven,
            subPlan = subPl,
            unpackCos = unpackCos,
            unpackSin = unpackSin
          }
        end
    end

  fun allocRfftScratch (pl : rfft_plan) : c128_scratch =
    allocScratch (#subPlan pl)

  (* ---- Public Execution Kernels ---- *)

  fun checkScratchBuf (ctx : string, pl : c128_plan, sc : c128_scratch) : unit =
    let
      val Scratch {bufA, bufB, subBuf, subScratch} = sc
      val n = #length (#info pl)
    in
      if RealArray.length bufA < #maxSubWork pl
         orelse RealArray.length bufB < 2 * n
         orelse RealArray.length subBuf < 2 * (#maxSubN pl)
      then
        FftError.fail (FftError.ShapeMismatch, ctx,
          "scratch workspace is smaller than required for plan length " ^ Int.toString n)
      else
        case #kind pl of
          KTrivial => ()
        | KSplitRadix _ => ()
        | KRader {subPlan, ...} =>
            (case subScratch of
               NONE =>
                 FftError.fail (FftError.ShapeMismatch, ctx,
                   "scratch workspace is missing Rader sub-scratch for plan length " ^ Int.toString n)
             | SOME subSc => checkScratchBuf (ctx, subPlan, subSc))
        | KBluestein {subPlan, ...} =>
            (case subScratch of
               NONE =>
                 FftError.fail (FftError.ShapeMismatch, ctx,
                   "scratch workspace is missing Bluestein sub-scratch for plan length " ^ Int.toString n)
             | SOME subSc => checkScratchBuf (ctx, subPlan, subSc))
        | KStockham {stages, ...} =>
            let
              val numStages = Vector.length stages
              fun checkStage i =
                if i >= numStages then ()
                else
                  (case #opKind (Vector.sub (stages, i)) of
                     OpPrime subPl =>
                       (case subScratch of
                          NONE =>
                            FftError.fail (FftError.ShapeMismatch, ctx,
                              "scratch workspace is missing prime stage sub-scratch for plan length "
                              ^ Int.toString n)
                        | SOME subSc => checkScratchBuf (ctx, subPl, subSc))
                   | _ => ();
                   checkStage (i + 1))
            in
              checkStage 0
            end
    end

  fun execC128InPlace (pl : c128_plan, sc : c128_scratch)
                      ({forward : bool, norm : norm})
                      (arr : RealArray.array) : unit =
    let
      val n = #length (#info pl)
      val () =
        if RealArray.length arr < 2 * n then
          FftError.fail (FftError.ShapeMismatch, "FftPlan.execC128InPlace",
            "expected RealArray of length >= " ^ Int.toString (2 * n)
            ^ ", got " ^ Int.toString (RealArray.length arr))
        else checkScratchBuf ("FftPlan.execC128InPlace", pl, sc)
      val () = execC128Unnormalized (pl, forward, arr, sc)
      val scFac = scaleFactor (n, forward, norm)
    in
      scaleC128Array (arr, 2 * n, scFac)
    end

  fun execC128SplitInPlace (pl : c128_plan, sc : c128_scratch)
                           ({forward : bool, norm : norm})
                           (re : RealArray.array, im : RealArray.array) : unit =
    let
      val n = #length (#info pl)
      val () =
        if RealArray.length re < n orelse RealArray.length im < n then
          FftError.fail (FftError.ShapeMismatch, "FftPlan.execC128SplitInPlace",
            "expected split arrays of length >= " ^ Int.toString n)
        else checkScratchBuf ("FftPlan.execC128SplitInPlace", pl, sc)
      val () =
        if n <= 1 then
          let
            val scFac = scaleFactor (n, forward, norm)
          in
            if Real.== (scFac, 1.0) then ()
            else (
              RealArray.update (re, 0, scFac * RealArray.sub (re, 0));
              RealArray.update (im, 0, scFac * RealArray.sub (im, 0))
            )
          end
        else
          let
            val Scratch {bufB, ...} = sc
            fun pack i =
              if i >= n then ()
              else (
                RealArray.update (bufB, 2 * i, RealArray.sub (re, i));
                RealArray.update (bufB, 2 * i + 1, RealArray.sub (im, i));
                pack (i + 1)
              )
            val () = pack 0
            val () = execC128Unnormalized (pl, forward, bufB, sc)
            val scFac = scaleFactor (n, forward, norm)
            fun unpack i =
              if i >= n then ()
              else (
                RealArray.update (re, i, scFac * RealArray.sub (bufB, 2 * i));
                RealArray.update (im, i, scFac * RealArray.sub (bufB, 2 * i + 1));
                unpack (i + 1)
              )
          in
            unpack 0
          end
    in
      ()
    end

  fun execRfftInto (pl : rfft_plan, sc : c128_scratch)
                   ({norm : norm})
                   {src : RealVector.vector, dst : RealArray.array} : unit =
    let
      val n = #length (#info pl)
      val half = n div 2 + 1
      val () =
        if RealVector.length src <> n then
          FftError.fail (FftError.ShapeMismatch, "FftPlan.execRfftInto",
            "expected src RealVector of length " ^ Int.toString n
            ^ ", got " ^ Int.toString (RealVector.length src))
        else if RealArray.length dst < 2 * half then
          FftError.fail (FftError.ShapeMismatch, "FftPlan.execRfftInto",
            "expected dst RealArray of length >= " ^ Int.toString (2 * half)
            ^ ", got " ^ Int.toString (RealArray.length dst))
        else checkScratchBuf ("FftPlan.execRfftInto", #subPlan pl, sc)
      val scFac = scaleFactor (n, true, norm)
    in
      if n = 1 then
        (RealArray.update (dst, 0, scFac * RealVector.sub (src, 0));
         RealArray.update (dst, 1, 0.0))
      else if #isEven pl then
        let
          val m = n div 2
          val Scratch {bufB = work, ...} = sc
          val cosT = #unpackCos pl
          val sinT = #unpackSin pl
          fun pack i =
            if i >= n then ()
            else (RealArray.update (work, i, RealVector.sub (src, i)); pack (i + 1))
          val () = pack 0
          val () = execC128Unnormalized (#subPlan pl, true, work, sc)
          val z0r = RealArray.sub (work, 0)
          val z0i = RealArray.sub (work, 1)
          val () = (
            RealArray.update (dst, 0, scFac * (z0r + z0i));
            RealArray.update (dst, 1, 0.0);
            RealArray.update (dst, 2 * m, scFac * (z0r - z0i));
            RealArray.update (dst, 2 * m + 1, 0.0)
          )
          val kMax = m div 2
          fun unpack k =
            if k > kMax then ()
            else
              let
                val k2 = 2 * k
                val mk2 = 2 * (m - k)
                val ar = RealArray.sub (work, k2)
                val ai = RealArray.sub (work, k2 + 1)
                val br = RealArray.sub (work, mk2)
                val bi = RealArray.sub (work, mk2 + 1)
                val er = 0.5 * (ar + br)
                val ei = 0.5 * (ai - bi)
                val or_ = 0.5 * (ai + bi)
                val oi = 0.5 * (br - ar)
                val c = RealVector.sub (cosT, k)
                val s = RealVector.sub (sinT, k)
                val tr = c * or_ + s * oi
                val ti = c * oi - s * or_
              in
                RealArray.update (dst, k2, scFac * (er + tr));
                RealArray.update (dst, k2 + 1, scFac * (ei + ti));
                if k < m - k then (
                  RealArray.update (dst, mk2, scFac * (er - tr));
                  RealArray.update (dst, mk2 + 1, scFac * (ti - ei))
                ) else ();
                unpack (k + 1)
              end
        in
          unpack 1
        end
      else
        let
          val Scratch {bufB = work, ...} = sc
          fun pack i =
            if i >= n then ()
            else (
              RealArray.update (work, 2 * i, RealVector.sub (src, i));
              RealArray.update (work, 2 * i + 1, 0.0);
              pack (i + 1)
            )
          val () = pack 0
          val () = execC128Unnormalized (#subPlan pl, true, work, sc)
          fun copyOut k =
            if k >= half then ()
            else (
              RealArray.update (dst, 2 * k, scFac * RealArray.sub (work, 2 * k));
              RealArray.update (dst, 2 * k + 1, scFac * RealArray.sub (work, 2 * k + 1));
              copyOut (k + 1)
            )
        in
          copyOut 0
        end
    end

  fun execIrfftInto (pl : rfft_plan, sc : c128_scratch)
                    ({norm : norm})
                    {src : RealVector.vector, dst : RealArray.array} : unit =
    let
      val n = #length (#info pl)
      val half = n div 2 + 1
      val () =
        if RealVector.length src <> 2 * half then
          FftError.fail (FftError.ShapeMismatch, "FftPlan.execIrfftInto",
            "expected src RealVector of length " ^ Int.toString (2 * half)
            ^ ", got " ^ Int.toString (RealVector.length src))
        else if RealArray.length dst < n then
          FftError.fail (FftError.ShapeMismatch, "FftPlan.execIrfftInto",
            "expected dst RealArray of length >= " ^ Int.toString n
            ^ ", got " ^ Int.toString (RealArray.length dst))
        else checkScratchBuf ("FftPlan.execIrfftInto", #subPlan pl, sc)
    in
      if n = 1 then
        RealArray.update (dst, 0, RealVector.sub (src, 0))
      else if #isEven pl then
        let
          val m = n div 2
          val Scratch {bufB = work, ...} = sc
          val cosT = #unpackCos pl
          val sinT = #unpackSin pl
          val x0r = RealVector.sub (src, 0)
          val xmr = RealVector.sub (src, 2 * m)
          val () = (
            RealArray.update (work, 0, 0.5 * (x0r + xmr));
            RealArray.update (work, 1, 0.5 * (x0r - xmr))
          )
          val kMax = m div 2
          fun pack k =
            if k > kMax then ()
            else
              let
                val k2 = 2 * k
                val mk2 = 2 * (m - k)
                val ar = RealVector.sub (src, k2)
                val ai = RealVector.sub (src, k2 + 1)
                val br = RealVector.sub (src, mk2)
                val bi = RealVector.sub (src, mk2 + 1)
                val er = 0.5 * (ar + br)
                val ei = 0.5 * (ai - bi)
                val dr = 0.5 * (ar - br)
                val di = 0.5 * (ai + bi)
                val c = RealVector.sub (cosT, k)
                val s = RealVector.sub (sinT, k)
                val or_ = c * dr - s * di
                val oi = c * di + s * dr
              in
                RealArray.update (work, k2, er - oi);
                RealArray.update (work, k2 + 1, ei + or_);
                if k < m - k then (
                  RealArray.update (work, mk2, er + oi);
                  RealArray.update (work, mk2 + 1, or_ - ei)
                ) else ();
                pack (k + 1)
              end
          val () = pack 1
          val () = execC128Unnormalized (#subPlan pl, false, work, sc)
          val scFac =
            case norm of
              Backward => 1.0 / Real.fromInt m
            | Ortho => 2.0 / Math.sqrt (Real.fromInt n)
            | Forward => 2.0
            | Unnormalized => 2.0
          fun writeOut i =
            if i >= n then ()
            else (RealArray.update (dst, i, scFac * RealArray.sub (work, i)); writeOut (i + 1))
        in
          writeOut 0
        end
      else
        let
          val Scratch {bufB = work, ...} = sc
          val () = (
            RealArray.update (work, 0, RealVector.sub (src, 0));
            RealArray.update (work, 1, 0.0)
          )
          fun pack k =
            if k >= half then ()
            else
              let
                val re = RealVector.sub (src, 2 * k)
                val im = RealVector.sub (src, 2 * k + 1)
              in
                RealArray.update (work, 2 * k, re);
                RealArray.update (work, 2 * k + 1, im);
                RealArray.update (work, 2 * (n - k), re);
                RealArray.update (work, 2 * (n - k) + 1, ~im);
                pack (k + 1)
              end
          val () = pack 1
          val () = execC128Unnormalized (#subPlan pl, false, work, sc)
          val scFac = scaleFactor (n, false, norm)
          fun writeOut j =
            if j >= n then ()
            else (RealArray.update (dst, j, scFac * RealArray.sub (work, 2 * j)); writeOut (j + 1))
        in
          writeOut 0
        end
    end

  (* ---- Additional Internal Helpers for Fft (M4), Dct (M5), Harmonic (M6) ---- *)

  (* Zero-copy variants of `execRfftInto` and `execIrfftInto` reading directly
     from a caller-owned `RealArray.array` without intermediate `RealVector` copy. *)
  fun execRfftArrayInto (pl : rfft_plan, sc : c128_scratch)
                        ({norm : norm})
                        {src : RealArray.array, dst : RealArray.array} : unit =
    let
      val n = #length (#info pl)
      val half = n div 2 + 1
      val () =
        if RealArray.length src < n then
          FftError.fail (FftError.ShapeMismatch, "FftKernels.execRfftArrayInto",
            "expected src RealArray of length >= " ^ Int.toString n
            ^ ", got " ^ Int.toString (RealArray.length src))
        else if RealArray.length dst < 2 * half then
          FftError.fail (FftError.ShapeMismatch, "FftKernels.execRfftArrayInto",
            "expected dst RealArray of length >= " ^ Int.toString (2 * half)
            ^ ", got " ^ Int.toString (RealArray.length dst))
        else checkScratchBuf ("FftKernels.execRfftArrayInto", #subPlan pl, sc)
      val scFac = scaleFactor (n, true, norm)
    in
      if n = 1 then
        (RealArray.update (dst, 0, scFac * RealArray.sub (src, 0));
         RealArray.update (dst, 1, 0.0))
      else if #isEven pl then
        let
          val m = n div 2
          val Scratch {bufB = work, ...} = sc
          val cosT = #unpackCos pl
          val sinT = #unpackSin pl
          fun pack i =
            if i >= n then ()
            else (RealArray.update (work, i, RealArray.sub (src, i)); pack (i + 1))
          val () = pack 0
          val () = execC128Unnormalized (#subPlan pl, true, work, sc)
          val z0r = RealArray.sub (work, 0)
          val z0i = RealArray.sub (work, 1)
          val () = (
            RealArray.update (dst, 0, scFac * (z0r + z0i));
            RealArray.update (dst, 1, 0.0);
            RealArray.update (dst, 2 * m, scFac * (z0r - z0i));
            RealArray.update (dst, 2 * m + 1, 0.0)
          )
          val kMax = m div 2
          fun unpack k =
            if k > kMax then ()
            else
              let
                val k2 = 2 * k
                val mk2 = 2 * (m - k)
                val ar = RealArray.sub (work, k2)
                val ai = RealArray.sub (work, k2 + 1)
                val br = RealArray.sub (work, mk2)
                val bi = RealArray.sub (work, mk2 + 1)
                val er = 0.5 * (ar + br)
                val ei = 0.5 * (ai - bi)
                val or_ = 0.5 * (ai + bi)
                val oi = 0.5 * (br - ar)
                val c = RealVector.sub (cosT, k)
                val s = RealVector.sub (sinT, k)
                val tr = c * or_ + s * oi
                val ti = c * oi - s * or_
              in
                RealArray.update (dst, k2, scFac * (er + tr));
                RealArray.update (dst, k2 + 1, scFac * (ei + ti));
                if k < m - k then (
                  RealArray.update (dst, mk2, scFac * (er - tr));
                  RealArray.update (dst, mk2 + 1, scFac * (ti - ei))
                ) else ();
                unpack (k + 1)
              end
        in
          unpack 1
        end
      else
        let
          val Scratch {bufB = work, ...} = sc
          fun pack i =
            if i >= n then ()
            else (
              RealArray.update (work, 2 * i, RealArray.sub (src, i));
              RealArray.update (work, 2 * i + 1, 0.0);
              pack (i + 1)
            )
          val () = pack 0
          val () = execC128Unnormalized (#subPlan pl, true, work, sc)
          fun copyOut k =
            if k >= half then ()
            else (
              RealArray.update (dst, 2 * k, scFac * RealArray.sub (work, 2 * k));
              RealArray.update (dst, 2 * k + 1, scFac * RealArray.sub (work, 2 * k + 1));
              copyOut (k + 1)
            )
        in
          copyOut 0
        end
    end

  fun execIrfftArrayInto (pl : rfft_plan, sc : c128_scratch)
                         ({norm : norm})
                         {src : RealArray.array, dst : RealArray.array} : unit =
    let
      val n = #length (#info pl)
      val half = n div 2 + 1
      val () =
        if RealArray.length src < 2 * half then
          FftError.fail (FftError.ShapeMismatch, "FftKernels.execIrfftArrayInto",
            "expected src RealArray of length >= " ^ Int.toString (2 * half)
            ^ ", got " ^ Int.toString (RealArray.length src))
        else if RealArray.length dst < n then
          FftError.fail (FftError.ShapeMismatch, "FftKernels.execIrfftArrayInto",
            "expected dst RealArray of length >= " ^ Int.toString n
            ^ ", got " ^ Int.toString (RealArray.length dst))
        else checkScratchBuf ("FftKernels.execIrfftArrayInto", #subPlan pl, sc)
    in
      if n = 1 then
        RealArray.update (dst, 0, RealArray.sub (src, 0))
      else if #isEven pl then
        let
          val m = n div 2
          val Scratch {bufB = work, ...} = sc
          val cosT = #unpackCos pl
          val sinT = #unpackSin pl
          val x0r = RealArray.sub (src, 0)
          val xmr = RealArray.sub (src, 2 * m)
          val () = (
            RealArray.update (work, 0, 0.5 * (x0r + xmr));
            RealArray.update (work, 1, 0.5 * (x0r - xmr))
          )
          val kMax = m div 2
          fun pack k =
            if k > kMax then ()
            else
              let
                val k2 = 2 * k
                val mk2 = 2 * (m - k)
                val ar = RealArray.sub (src, k2)
                val ai = RealArray.sub (src, k2 + 1)
                val br = RealArray.sub (src, mk2)
                val bi = RealArray.sub (src, mk2 + 1)
                val er = 0.5 * (ar + br)
                val ei = 0.5 * (ai - bi)
                val dr = 0.5 * (ar - br)
                val di = 0.5 * (ai + bi)
                val c = RealVector.sub (cosT, k)
                val s = RealVector.sub (sinT, k)
                val or_ = c * dr - s * di
                val oi = c * di + s * dr
              in
                RealArray.update (work, k2, er - oi);
                RealArray.update (work, k2 + 1, ei + or_);
                if k < m - k then (
                  RealArray.update (work, mk2, er + oi);
                  RealArray.update (work, mk2 + 1, or_ - ei)
                ) else ();
                pack (k + 1)
              end
          val () = pack 1
          val () = execC128Unnormalized (#subPlan pl, false, work, sc)
          val scFac =
            case norm of
              Backward => 1.0 / Real.fromInt m
            | Ortho => 2.0 / Math.sqrt (Real.fromInt n)
            | Forward => 2.0
            | Unnormalized => 2.0
          fun writeOut i =
            if i >= n then ()
            else (RealArray.update (dst, i, scFac * RealArray.sub (work, i)); writeOut (i + 1))
        in
          writeOut 0
        end
      else
        let
          val Scratch {bufB = work, ...} = sc
          val () = (
            RealArray.update (work, 0, RealArray.sub (src, 0));
            RealArray.update (work, 1, 0.0)
          )
          fun pack k =
            if k >= half then ()
            else
              let
                val re = RealArray.sub (src, 2 * k)
                val im = RealArray.sub (src, 2 * k + 1)
              in
                RealArray.update (work, 2 * k, re);
                RealArray.update (work, 2 * k + 1, im);
                RealArray.update (work, 2 * (n - k), re);
                RealArray.update (work, 2 * (n - k) + 1, ~im);
                pack (k + 1)
              end
          val () = pack 1
          val () = execC128Unnormalized (#subPlan pl, false, work, sc)
          val scFac = scaleFactor (n, false, norm)
          fun writeOut j =
            if j >= n then ()
            else (RealArray.update (dst, j, scFac * RealArray.sub (work, 2 * j)); writeOut (j + 1))
        in
          writeOut 0
        end
    end

  fun execC128Offset (pl : c128_plan, sc : c128_scratch)
                     ({forward : bool, norm : norm})
                     (arr : RealArray.array, offReals : int) : unit =
    let
      val n = #length (#info pl)
    in
      if offReals = 0 andalso RealArray.length arr >= 2 * n then
        execC128InPlace (pl, sc) {forward = forward, norm = norm} arr
      else
        let
          val () =
            if offReals < 0 orelse offReals + 2 * n > RealArray.length arr then
              FftError.fail (FftError.ShapeMismatch, "FftKernels.execC128Offset",
                "slice exceeds RealArray bounds")
            else checkScratchBuf ("FftKernels.execC128Offset", pl, sc)
          val Scratch {bufB, ...} = sc
          val () = copyC128Slice (arr, offReals, bufB, 0, 2 * n)
          val () = execC128Unnormalized (pl, forward, bufB, sc)
          val scFac = scaleFactor (n, forward, norm)
          val () = scaleC128Array (bufB, 2 * n, scFac)
        in
          copyC128Slice (bufB, 0, arr, offReals, 2 * n)
        end
    end

  fun execC128Strided (pl : c128_plan, sc : c128_scratch)
                      ({forward : bool, norm : norm})
                      (arr : RealArray.array, baseCplx : int, strideCplx : int) : unit =
    let
      val n = #length (#info pl)
      val () = checkScratchBuf ("FftKernels.execC128Strided", pl, sc)
      val Scratch {bufB, ...} = sc
      fun gather k =
        if k >= n then ()
        else
          let
            val p = 2 * (baseCplx + k * strideCplx)
          in
            RealArray.update (bufB, 2 * k, RealArray.sub (arr, p));
            RealArray.update (bufB, 2 * k + 1, RealArray.sub (arr, p + 1));
            gather (k + 1)
          end
      val () = gather 0
      val () = execC128Unnormalized (pl, forward, bufB, sc)
      val scFac = scaleFactor (n, forward, norm)
      fun scatter k =
        if k >= n then ()
        else
          let
            val p = 2 * (baseCplx + k * strideCplx)
          in
            RealArray.update (arr, p, scFac * RealArray.sub (bufB, 2 * k));
            RealArray.update (arr, p + 1, scFac * RealArray.sub (bufB, 2 * k + 1));
            scatter (k + 1)
          end
    in
      scatter 0
    end
end
