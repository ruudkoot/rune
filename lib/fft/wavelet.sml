(* 1-D and 2-D discrete, stationary, packet, and FFT-accelerated continuous
   wavelet transforms, shrinkage denoising, and Torrence-Compo Cone-of-Influence.

   Implements: WAVELET *)
structure Wavelet :> WAVELET =
struct
  structure F = WaveletFilters

  datatype family =
      Haar
    | Db of int
    | Sym of int
    | Coif of int
    | Bior of int * int
    | Rbio of int * int
    | Dmey
    | Beylkin
    | CustomBank of {
        name : string,
        decLo : real vector,
        decHi : real vector,
        recLo : real vector,
        recHi : real vector
      }

  datatype border_mode =
      Zero
    | Constant
    | Symmetric
    | Reflect
    | Periodic
    | Periodization
    | Smooth

  datatype cwt_wavelet =
      Morlet of real
    | ComplexMorlet of {bw : real, centerFreq : real}
    | Ricker
    | Paul of int
    | Dog of int
    | Shannon of {bw : real, centerFreq : real}

  datatype coeff_part =
      Approx
    | Detail

  datatype entropy_kind =
      ShannonEntropy
    | LogEnergyEntropy
    | ThresholdEntropy of real
    | NormEntropy of real

  datatype threshold_mode =
      Soft
    | Hard

  datatype threshold_rule =
      VisuShrink
    | BayesShrink
    | SureShrink
    | FixedThreshold of real

  type filter_bank = F.bank

  type dwt2_coeffs = {
    cA : Tensor.f64,
    cH : Tensor.f64,
    cV : Tensor.f64,
    cD : Tensor.f64
  }

  type detail2 = {
    cH : Tensor.f64,
    cV : Tensor.f64,
    cD : Tensor.f64
  }

  datatype wp_node = WpNode of {
    path : string,
    data : Tensor.f64,
    left : wp_node option,
    right : wp_node option
  }

  datatype wp_tree = WpTree of {
    bank : filter_bank,
    mode : border_mode,
    limits : FftError.limits,
    origLen : int,
    maxLevel : int,
    root : wp_node
  }

  datatype wp2_node = Wp2Node of {
    path : string,
    data : Tensor.f64,
    children : (wp2_node * wp2_node * wp2_node * wp2_node) option
  }

  datatype wp2_tree = Wp2Tree of {
    bank : filter_bank,
    mode : border_mode,
    limits : FftError.limits,
    origRows : int,
    origCols : int,
    maxLevel : int,
    root : wp2_node
  }

  type 'a dwt3_coeffs = {
    aaa : 'a Tensor.t,
    aad : 'a Tensor.t,
    ada : 'a Tensor.t,
    add : 'a Tensor.t,
    daa : 'a Tensor.t,
    dad : 'a Tensor.t,
    dda : 'a Tensor.t,
    ddd : 'a Tensor.t
  }

  type 'a detail3 = {
    aad : 'a Tensor.t,
    ada : 'a Tensor.t,
    add : 'a Tensor.t,
    daa : 'a Tensor.t,
    dad : 'a Tensor.t,
    dda : 'a Tensor.t,
    ddd : 'a Tensor.t
  }

  val twoPi : real = 2.0 * Math.pi
  val madScale : real = 0.6744897501960817
  val maxIntInf : IntInf.int =
    IntInf.fromInt (case Int.maxInt of SOME m => m | NONE => 1073741823)
  val maxRealArrInf : IntInf.int = IntInf.fromInt RealArray.maxLen
  val maxRealVecInf : IntInf.int = IntInf.fromInt RealVector.maxLen

  (* ---- Validation & Limit Enforcement ---- *)

  fun checkFiniteVec (ctx : string, what : string, v : real vector) : unit =
    let
      val n = Vector.length v
      fun lp i =
        if i >= n then ()
        else if Real.isFinite (Vector.sub (v, i)) then lp (i + 1)
        else FftError.fail (FftError.NonFiniteInput, ctx,
               what ^ " contains non-finite value at index " ^ Int.toString i)
    in
      lp 0
    end

  fun checkFiniteRealVec (ctx : string, what : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun lp i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (v, i)) then lp (i + 1)
        else FftError.fail (FftError.NonFiniteInput, ctx,
               what ^ " contains non-finite value at index " ^ Int.toString i)
    in
      lp 0
    end

  fun checkRankLim (ctx : string, lim : FftError.limits, rk : int) : unit =
    if rk > #maxRank lim then
      FftError.fail (FftError.LimitExceeded, ctx,
        "rank " ^ Int.toString rk ^ " exceeds maxRank (" ^ Int.toString (#maxRank lim) ^ ")")
    else ()

  fun checkElemsLim (ctx : string, lim : FftError.limits, elemsInf : IntInf.int, realsPerElem : int) : int =
    let
      val () =
        if IntInf.> (elemsInf, #maxElements lim) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString elemsInf ^ " exceeds maxElements ("
            ^ IntInf.toString (#maxElements lim) ^ ")")
        else ()
      val () =
        if IntInf.> (elemsInf, maxIntInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "element count " ^ IntInf.toString elemsInf ^ " exceeds machine int range")
        else ()
      val realsInf = IntInf.* (IntInf.fromInt realsPerElem, elemsInf)
      val () =
        if IntInf.> (realsInf, maxRealArrInf) orelse IntInf.> (realsInf, maxRealVecInf) then
          FftError.fail (FftError.LimitExceeded, ctx,
            "buffer size " ^ IntInf.toString realsInf ^ " exceeds RealArray/RealVector maxLen")
        else ()
    in
      IntInf.toInt elemsInf
    end

  fun prodShapeInf (shp : int list) : IntInf.int =
    List.foldl (fn (d, acc) => IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) shp

  fun checkShapeLim (ctx : string, lim : FftError.limits, shp : int list, realsPerElem : int) : int =
    let
      val () = checkRankLim (ctx, lim, List.length shp)
    in
      checkElemsLim (ctx, lim, prodShapeInf shp, realsPerElem)
    end

  fun checkWaveletLevel (ctx : string, lim : FftError.limits, lvl : int) : unit =
    if lvl < 0 then
      FftError.fail (FftError.InvalidArgument, ctx,
        "decomposition level must be non-negative, got " ^ Int.toString lvl)
    else if lvl > #maxWaveletLevel lim then
      FftError.fail (FftError.LimitExceeded, ctx,
        "decomposition level " ^ Int.toString lvl ^ " exceeds maxWaveletLevel ("
        ^ Int.toString (#maxWaveletLevel lim) ^ ")")
    else ()

  fun resolveBank (ctx : string, fam : family) : filter_bank =
    case fam of
      Haar => F.haar
    | Db p =>
        (case F.db p of
           SOME b => b
         | NONE => FftError.fail (FftError.UnsupportedWavelet, ctx,
             "unsupported Daubechies order db" ^ Int.toString p ^ " (expected 1..20)"))
    | Sym p =>
        (case F.sym p of
           SOME b => b
         | NONE => FftError.fail (FftError.UnsupportedWavelet, ctx,
             "unsupported Symlet order sym" ^ Int.toString p ^ " (expected 2..20)"))
    | Coif p =>
        (case F.coif p of
           SOME b => b
         | NONE => FftError.fail (FftError.UnsupportedWavelet, ctx,
             "unsupported Coiflet order coif" ^ Int.toString p ^ " (expected 1..5)"))
    | Bior (nr, nd) =>
        (case F.bior (nr, nd) of
           SOME b => b
         | NONE => FftError.fail (FftError.UnsupportedWavelet, ctx,
             "unsupported biorthogonal wavelet bior" ^ Int.toString nr ^ "." ^ Int.toString nd))
    | Rbio (nr, nd) =>
        (case F.rbio (nr, nd) of
           SOME b => b
         | NONE => FftError.fail (FftError.UnsupportedWavelet, ctx,
             "unsupported reverse-biorthogonal wavelet rbio" ^ Int.toString nr ^ "." ^ Int.toString nd))
    | Dmey => F.dmey
    | Beylkin => F.beylkin
    | CustomBank {name, decLo, decHi, recLo, recHi} =>
        let
          val n = Vector.length decLo
        in
          if Vector.length decHi <> n orelse Vector.length recLo <> n orelse Vector.length recHi <> n then
            FftError.fail (FftError.ShapeMismatch, ctx,
              "custom filter bank '" ^ name ^ "' filters must have equal length")
          else if n < 2 orelse n mod 2 <> 0 then
            FftError.fail (FftError.InvalidLength, ctx,
              "custom filter bank '" ^ name ^ "' length must be even and >= 2, got " ^ Int.toString n)
          else (
            checkFiniteVec (ctx, "custom decLo", decLo);
            checkFiniteVec (ctx, "custom decHi", decHi);
            checkFiniteVec (ctx, "custom recLo", recLo);
            checkFiniteVec (ctx, "custom recHi", recHi);
            {name = name, decLo = decLo, decHi = decHi, recLo = recLo, recHi = recHi}
          )
        end

  fun filters (fam : family) : filter_bank = resolveBank ("Wavelet.filters", fam)

  fun filterLength (fam : family) : int =
    Vector.length (#decLo (resolveBank ("Wavelet.filterLength", fam)))

  fun maxLevelFor (dataLen : int, fLen : int) : int =
    if dataLen < fLen orelse fLen <= 1 then 0
    else
      let
        val ratio = dataLen div (fLen - 1)
        fun log2Floor (v, acc) =
          if v < 2 then acc else log2Floor (v div 2, acc + 1)
      in
        if ratio < 1 then 0 else log2Floor (ratio, 0)
      end

  fun dwtMaxLevel {dataLen : int, wavelet : family} : int =
    let
      val bank = resolveBank ("Wavelet.dwtMaxLevel", wavelet)
      val () =
        if dataLen < 0 then
          FftError.fail (FftError.InvalidLength, "Wavelet.dwtMaxLevel",
            "dataLen must be non-negative, got " ^ Int.toString dataLen)
        else ()
    in
      maxLevelFor (dataLen, Vector.length (#decLo bank))
    end

  (* ---- Shape Helpers ---- *)

  fun splitLastAxis (ctx : string, shp : int list) : int list * int * int =
    case List.rev shp of
      [] => FftError.fail (FftError.InvalidShape, ctx, "expected tensor rank >= 1, got scalar")
    | last :: revPref =>
        let
          val prefix = List.rev revPref
          val outer = List.foldl (fn (d, acc) => d * acc) 1 prefix
        in
          (prefix, outer, last)
        end

  fun splitLast2Axes (ctx : string, shp : int list) : int list * int * int * int =
    case List.rev shp of
      [] => FftError.fail (FftError.InvalidShape, ctx, "expected tensor rank >= 2, got rank 0")
    | [_] => FftError.fail (FftError.InvalidShape, ctx, "expected tensor rank >= 2, got rank 1")
    | cols :: rows :: revPref =>
        let
          val prefix = List.rev revPref
          val outer = List.foldl (fn (d, acc) => d * acc) 1 prefix
        in
          (prefix, outer, rows, cols)
        end

  fun sliceLastAxis (x : Tensor.f64, targetLen : int) : Tensor.f64 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val curLen = List.nth (shp, rk - 1)
    in
      if curLen = targetLen then x
      else
        let
          val items = List.tabulate (rk, fn i =>
            if i = rk - 1 then Tensor.Range {start = SOME 0, stop = SOME targetLen, step = NONE}
            else Tensor.All)
        in
          Tensor.contiguous (Tensor.slice (x, items))
        end
    end

  fun sliceLast2Axes (x : Tensor.f64, targetRows : int, targetCols : int) : Tensor.f64 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val curRows = List.nth (shp, rk - 2)
      val curCols = List.nth (shp, rk - 1)
    in
      if curRows = targetRows andalso curCols = targetCols then x
      else
        let
          val items = List.tabulate (rk, fn i =>
            if i = rk - 2 then Tensor.Range {start = SOME 0, stop = SOME targetRows, step = NONE}
            else if i = rk - 1 then Tensor.Range {start = SOME 0, stop = SOME targetCols, step = NONE}
            else Tensor.All)
        in
          Tensor.contiguous (Tensor.slice (x, items))
        end
    end

  (* ---- Unboxed 1-D DWT & IDWT Kernels ---- *)

  fun dwtOutLen (n : int, fLen : int, mode : border_mode) : int =
    case mode of
      Periodization => (n + 1) div 2
    | _ => (n + fLen - 1) div 2

  fun idwtOutLen (ctx : string, cLen : int, fLen : int, mode : border_mode) : int =
    let
      val n =
        case mode of
          Periodization => 2 * cLen
        | _ => 2 * cLen - fLen + 2
    in
      if n <= 0 then
        FftError.fail (FftError.InvalidLength, ctx,
          "coefficient length " ^ Int.toString cLen
          ^ " is too short for filter length " ^ Int.toString fLen)
      else n
    end

  fun extSample (mode : border_mode, src : RealVector.vector, srcOff : int, n : int, i : int) : real =
    if i >= 0 andalso i < n then RealVector.sub (src, srcOff + i)
    else
      case mode of
        Zero => 0.0
      | Constant => RealVector.sub (src, srcOff + (if i < 0 then 0 else n - 1))
      | Symmetric =>
          if n = 1 then RealVector.sub (src, srcOff)
          else
            let
              val p = 2 * n
              val j = i mod p
              val idx = if j >= n then p - 1 - j else j
            in
              RealVector.sub (src, srcOff + idx)
            end
      | Reflect =>
          if n = 1 then RealVector.sub (src, srcOff)
          else
            let
              val p = 2 * (n - 1)
              val j = i mod p
              val idx = if j >= n then p - j else j
            in
              RealVector.sub (src, srcOff + idx)
            end
      | Periodic => RealVector.sub (src, srcOff + (i mod n))
      | Periodization => RealVector.sub (src, srcOff + (i mod n))
      | Smooth =>
          if n = 1 then RealVector.sub (src, srcOff)
          else if i < 0 then
            let
              val x0 = RealVector.sub (src, srcOff)
              val x1 = RealVector.sub (src, srcOff + 1)
            in
              x0 + Real.fromInt (~i) * (x0 - x1)
            end
          else
            let
              val xn1 = RealVector.sub (src, srcOff + n - 1)
              val xn2 = RealVector.sub (src, srcOff + n - 2)
            in
              xn1 + Real.fromInt (i - (n - 1)) * (xn1 - xn2)
            end

  fun dwt1dFiber (bank : filter_bank, mode : border_mode,
                  src : RealVector.vector, srcOff : int, n : int,
                  dstA : RealArray.array, dstD : RealArray.array, dstOff : int) : unit =
    let
      val decLo = #decLo bank
      val decHi = #decHi bank
      val fLen = Vector.length decLo
    in
      case mode of
        Periodization =>
          let
            val n2 = if n mod 2 = 1 then n + 1 else n
            val outLen = n2 div 2
            val halfF = fLen div 2
            fun readP idx =
              let val m = idx mod n2
              in RealVector.sub (src, srcOff + (if m = n then n - 1 else m)) end
            fun loopK k =
              if k >= outLen then ()
              else
                let
                  val base = 2 * k + halfF
                  fun loopJ (j, sa, sd) =
                    if j >= fLen then (sa, sd)
                    else
                      let val x = readP (base - j)
                      in loopJ (j + 1, sa + Vector.sub (decLo, j) * x, sd + Vector.sub (decHi, j) * x) end
                  val (sa, sd) = loopJ (0, 0.0, 0.0)
                in
                  RealArray.update (dstA, dstOff + k, sa);
                  RealArray.update (dstD, dstOff + k, sd);
                  loopK (k + 1)
                end
          in
            loopK 0
          end
      | _ =>
          let
            val outLen = (n + fLen - 1) div 2
            fun loopK k =
              if k >= outLen then ()
              else
                let
                  val base = 2 * k + 1
                  val (sa, sd) =
                    if base >= fLen - 1 andalso base < n then
                      let
                        fun loopJ (j, sa, sd) =
                          if j >= fLen then (sa, sd)
                          else
                            let val x = RealVector.sub (src, srcOff + base - j)
                            in loopJ (j + 1, sa + Vector.sub (decLo, j) * x, sd + Vector.sub (decHi, j) * x) end
                      in
                        loopJ (0, 0.0, 0.0)
                      end
                    else
                      let
                        fun loopJ (j, sa, sd) =
                          if j >= fLen then (sa, sd)
                          else
                            let val x = extSample (mode, src, srcOff, n, base - j)
                            in loopJ (j + 1, sa + Vector.sub (decLo, j) * x, sd + Vector.sub (decHi, j) * x) end
                      in
                        loopJ (0, 0.0, 0.0)
                      end
                in
                  RealArray.update (dstA, dstOff + k, sa);
                  RealArray.update (dstD, dstOff + k, sd);
                  loopK (k + 1)
                end
          in
            loopK 0
          end
    end

  fun idwt1dFiber (bank : filter_bank, mode : border_mode,
                   srcA : RealVector.vector, srcAOff : int, hasA : bool,
                   srcD : RealVector.vector, srcDOff : int, hasD : bool,
                   cLen : int, dst : RealArray.array, dstOff : int) : unit =
    let
      val recLo = #recLo bank
      val recHi = #recHi bank
      val fLen = Vector.length recLo
    in
      case mode of
        Periodization =>
          let
            val n2 = 2 * cLen
            val shift = fLen div 2 - 1
            fun zero i =
              if i >= n2 then ()
              else (RealArray.update (dst, dstOff + i, 0.0); zero (i + 1))
            val () = zero 0
            fun loopK k =
              if k >= cLen then ()
              else
                let
                  val a = if hasA then RealVector.sub (srcA, srcAOff + k) else 0.0
                  val d = if hasD then RealVector.sub (srcD, srcDOff + k) else 0.0
                  val base = 2 * k - shift
                  fun loopJ j =
                    if j >= fLen then ()
                    else
                      let
                        val pos = dstOff + ((base + j) mod n2)
                        val contrib = a * Vector.sub (recLo, j) + d * Vector.sub (recHi, j)
                      in
                        RealArray.update (dst, pos, RealArray.sub (dst, pos) + contrib);
                        loopJ (j + 1)
                      end
                in
                  loopJ 0;
                  loopK (k + 1)
                end
          in
            loopK 0
          end
      | _ =>
          let
            val outLen = 2 * cLen - fLen + 2
            val twoCLen = 2 * cLen
            fun loopN n =
              if n >= outLen then ()
              else
                let
                  val parity = n mod 2
                  val jMin0 = Int.max (0, n + fLen - twoCLen)
                  val jMin = if jMin0 mod 2 = parity then jMin0 else jMin0 + 1
                  val jMax = Int.min (fLen - 1, n + fLen - 2)
                  val nPlusFMinus2 = n + fLen - 2
                  fun loopJ (j, acc) =
                    if j > jMax then acc
                    else
                      let
                        val k = (nPlusFMinus2 - j) div 2
                        val aTerm = if hasA then RealVector.sub (srcA, srcAOff + k) * Vector.sub (recLo, j) else 0.0
                        val dTerm = if hasD then RealVector.sub (srcD, srcDOff + k) * Vector.sub (recHi, j) else 0.0
                      in
                        loopJ (j + 2, acc + aTerm + dTerm)
                      end
                in
                  RealArray.update (dst, dstOff + n, loopJ (jMin, 0.0));
                  loopN (n + 1)
                end
          in
            loopN 0
          end
    end

  (* ---- 1-D Public DWT / IDWT / Wavedec / Waverec / Upcoef ---- *)

  fun dwtWithBank (ctx : string, bank : filter_bank, mode : border_mode,
                   lim : FftError.limits, x : Tensor.f64) : {cA : Tensor.f64, cD : Tensor.f64} =
    let
      val shp = Tensor.shape x
      val (prefix, outer, n) = splitLastAxis (ctx, shp)
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "input axis length must be positive, got " ^ Int.toString n)
        else ()
      val fLen = Vector.length (#decLo bank)
      val outLen = dwtOutLen (n, fLen, mode)
      val outShp = prefix @ [outLen]
      val outElems = checkShapeLim (ctx, lim, outShp, 1)
      val srcVec = Tensor.toRealVector x
      val dstA = RealArray.array (outElems, 0.0)
      val dstD = RealArray.array (outElems, 0.0)
      fun loopOuter oIdx =
        if oIdx >= outer then ()
        else (
          dwt1dFiber (bank, mode, srcVec, oIdx * n, n, dstA, dstD, oIdx * outLen);
          loopOuter (oIdx + 1)
        )
      val () = loopOuter 0
    in
      {
        cA = Tensor.fromRealVector (outShp, RealArray.vector dstA),
        cD = Tensor.fromRealVector (outShp, RealArray.vector dstD)
      }
    end

  fun dwt {wavelet : family, mode : border_mode, limits : FftError.limits} (x : Tensor.f64) =
    let
      val bank = resolveBank ("Wavelet.dwt", wavelet)
    in
      dwtWithBank ("Wavelet.dwt", bank, mode, limits, x)
    end

  fun idwtWithBank (ctx : string, bank : filter_bank, mode : border_mode, lim : FftError.limits,
                    cAOpt : Tensor.f64 option, cDOpt : Tensor.f64 option) : Tensor.f64 =
    let
      val refTensor =
        case (cAOpt, cDOpt) of
          (NONE, NONE) =>
            FftError.fail (FftError.InvalidArgument, ctx,
              "at least one of cA or cD must be SOME")
        | (SOME a, NONE) => a
        | (NONE, SOME d) => d
        | (SOME a, SOME d) =>
            if Tensor.shape a <> Tensor.shape d then
              FftError.fail (FftError.ShapeMismatch, ctx, "cA and cD shapes must match")
            else a
      val shp = Tensor.shape refTensor
      val (prefix, outer, cLen) = splitLastAxis (ctx, shp)
      val () =
        if cLen <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "coefficient axis length must be positive, got " ^ Int.toString cLen)
        else ()
      val fLen = Vector.length (#recLo bank)
      val outLen = idwtOutLen (ctx, cLen, fLen, mode)
      val outShp = prefix @ [outLen]
      val outElems = checkShapeLim (ctx, lim, outShp, 1)
      val emptyVec = RealVector.fromList []
      val (hasA, vecA) = case cAOpt of SOME a => (true, Tensor.toRealVector a) | NONE => (false, emptyVec)
      val (hasD, vecD) = case cDOpt of SOME d => (true, Tensor.toRealVector d) | NONE => (false, emptyVec)
      val dst = RealArray.array (outElems, 0.0)
      fun loopOuter oIdx =
        if oIdx >= outer then ()
        else (
          idwt1dFiber (bank, mode, vecA, oIdx * cLen, hasA, vecD, oIdx * cLen, hasD, cLen, dst, oIdx * outLen);
          loopOuter (oIdx + 1)
        )
      val () = loopOuter 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector dst)
    end

  fun idwt {wavelet : family, mode : border_mode, limits : FftError.limits}
           {cA : Tensor.f64 option, cD : Tensor.f64 option} : Tensor.f64 =
    let
      val bank = resolveBank ("Wavelet.idwt", wavelet)
    in
      idwtWithBank ("Wavelet.idwt", bank, mode, limits, cA, cD)
    end

  fun wavedec {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits}
              (x : Tensor.f64) : Tensor.f64 list =
    let
      val ctx = "Wavelet.wavedec"
      val bank = resolveBank (ctx, wavelet)
      val shp = Tensor.shape x
      val _ = checkShapeLim (ctx, limits, shp, 1)
      val (_, outer, n) = splitLastAxis (ctx, shp)
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "input axis length must be positive, got " ^ Int.toString n)
        else ()
      val fLen = Vector.length (#decLo bank)
      val lvl =
        case level of
          SOME l => l
        | NONE => maxLevelFor (n, fLen)
      val () = checkWaveletLevel (ctx, limits, lvl)
      (* Pre-check cumulative output element count against maxElements before iterating. *)
      fun predictTotal (curN, remLvl, accInf) =
        if remLvl <= 0 then IntInf.+ (accInf, IntInf.* (IntInf.fromInt outer, IntInf.fromInt curN))
        else
          let
            val nextN = dwtOutLen (curN, fLen, mode)
            val stepInf = IntInf.* (IntInf.fromInt outer, IntInf.fromInt nextN)
          in
            predictTotal (nextN, remLvl - 1, IntInf.+ (accInf, stepInf))
          end
      val _ = checkElemsLim (ctx, limits, predictTotal (n, lvl, IntInf.fromInt 0), 1)
      fun step (remLvl, curA, detailsRev) =
        if remLvl <= 0 then curA :: detailsRev
        else
          let
            val {cA, cD} = dwtWithBank (ctx, bank, mode, limits, curA)
          in
            step (remLvl - 1, cA, cD :: detailsRev)
          end
    in
      step (lvl, x, [])
    end

  fun waverec {wavelet : family, mode : border_mode, limits : FftError.limits}
              (coeffs : Tensor.f64 list) : Tensor.f64 =
    let
      val ctx = "Wavelet.waverec"
      val bank = resolveBank (ctx, wavelet)
    in
      case coeffs of
        [] => FftError.fail (FftError.InvalidArgument, ctx, "coefficient list must be non-empty")
      | [cA] =>
          let
            val shp = Tensor.shape cA
            val (_, _, n) = splitLastAxis (ctx, shp)
            val () = if n <= 0 then FftError.fail (FftError.InvalidLength, ctx, "non-positive length") else ()
            val _ = checkShapeLim (ctx, limits, shp, 1)
          in
            Tensor.contiguous cA
          end
      | cA :: rest =>
          let
            val nLevels = List.length rest
            val () = checkWaveletLevel (ctx, limits, nLevels)
            fun loop (curA, ds) =
              case ds of
                [] => curA
              | d :: dRest =>
                  let
                    val (_, _, aLen) = splitLastAxis (ctx, Tensor.shape curA)
                    val (_, _, dLen) = splitLastAxis (ctx, Tensor.shape d)
                    val curA' =
                      if aLen = dLen then curA
                      else if aLen = dLen + 1 then sliceLastAxis (curA, dLen)
                      else FftError.fail (FftError.ShapeMismatch, ctx,
                             "approximation length " ^ Int.toString aLen
                             ^ " incompatible with detail length " ^ Int.toString dLen)
                    val recA = idwtWithBank (ctx, bank, mode, limits, SOME curA', SOME d)
                  in
                    loop (recA, dRest)
                  end
          in
            loop (cA, rest)
          end
    end

  fun upcoef {part : coeff_part, wavelet : family, level : int, take : int option, limits : FftError.limits}
             (coeffs : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Wavelet.upcoef"
      val bank = resolveBank (ctx, wavelet)
      val () =
        if level < 1 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "level must be >= 1, got " ^ Int.toString level)
        else ()
      val () = checkWaveletLevel (ctx, limits, level)
      val shp = Tensor.shape coeffs
      val _ = checkShapeLim (ctx, limits, shp, 1)
      val (_, _, n0) = splitLastAxis (ctx, shp)
      val () = if n0 <= 0 then FftError.fail (FftError.InvalidLength, ctx, "input axis length must be positive") else ()
      val () =
        case take of
          SOME t =>
            if t <= 0 then
              FftError.fail (FftError.InvalidLength, ctx, "take must be positive, got " ^ Int.toString t)
            else ()
        | NONE => ()
      val firstRec =
        case part of
          Approx => idwtWithBank (ctx, bank, Zero, limits, SOME coeffs, NONE)
        | Detail => idwtWithBank (ctx, bank, Zero, limits, NONE, SOME coeffs)
      fun upStep (rem, cur) =
        if rem <= 0 then cur
        else upStep (rem - 1, idwtWithBank (ctx, bank, Zero, limits, SOME cur, NONE))
      val full = upStep (level - 1, firstRec)
    in
      case take of
        NONE => full
      | SOME t =>
          let
            val (_, _, fullLen) = splitLastAxis (ctx, Tensor.shape full)
          in
            if t > fullLen then
              FftError.fail (FftError.InvalidLength, ctx,
                "take=" ^ Int.toString t ^ " exceeds reconstructed length " ^ Int.toString fullLen)
            else if t = fullLen then full
            else
              (* Centered slice matching pywt.upcoef *)
              let
                val offset = (fullLen - t) div 2
                val rk = Tensor.rank full
                val items = List.tabulate (rk, fn i =>
                  if i = rk - 1 then Tensor.Range {start = SOME offset, stop = SOME (offset + t), step = NONE}
                  else Tensor.All)
              in
                Tensor.contiguous (Tensor.slice (full, items))
              end
          end
    end

  (* ---- 1-D Stationary Wavelet Transform (SWT / ISWT) ---- *)

  fun pow2Checked (ctx : string, e : int, bound : int) : int =
    let
      fun lp (k, acc) =
        if k >= e then acc
        else if acc > bound div 2 then bound + 1
        else lp (k + 1, acc * 2)
    in
      lp (0, 1)
    end

  fun trailingZeroBits (n : int) : int =
    let
      fun lp (v, acc) = if v mod 2 = 0 then lp (v div 2, acc + 1) else acc
    in
      if n <= 0 then 0 else lp (n, 0)
    end

  fun swtStepFiber (bank : filter_bank, step : int,
                    src : RealVector.vector, srcOff : int, n : int,
                    dstA : RealArray.array, dstD : RealArray.array, dstOff : int) : unit =
    let
      val decLo = #decLo bank
      val decHi = #decHi bank
      val fLen = Vector.length decLo
      val halfF = fLen div 2
      fun loopK k =
        if k >= n then ()
        else
          let
            fun loopI (i, sa, sd) =
              if i >= fLen then (sa, sd)
              else
                let
                  val idx = (k + step * (halfF - i)) mod n
                  val x = RealVector.sub (src, srcOff + idx)
                in
                  loopI (i + 1, sa + Vector.sub (decLo, i) * x, sd + Vector.sub (decHi, i) * x)
                end
            val (sa, sd) = loopI (0, 0.0, 0.0)
          in
            RealArray.update (dstA, dstOff + k, sa);
            RealArray.update (dstD, dstOff + k, sd);
            loopK (k + 1)
          end
    in
      loopK 0
    end

  fun iswtStepFiber (bank : filter_bank, step : int, n : int,
                     srcA : RealVector.vector, srcAOff : int,
                     srcD : RealVector.vector, srcDOff : int,
                     dst : RealArray.array, dstOff : int) : unit =
    let
      val recLo = #recLo bank
      val recHi = #recHi bank
      val fLen = Vector.length recLo
      val shift = fLen div 2 - 1
      val subLen = n div step
      val halfSub = subLen div 2
      val rec0 = RealArray.array (subLen, 0.0)
      val rec1 = RealArray.array (subLen, 0.0)
      fun zeroBuf (arr, len, i) =
        if i >= len then () else (RealArray.update (arr, i, 0.0); zeroBuf (arr, len, i + 1))
      fun loopOffset off =
        if off >= step then ()
        else
          let
            val () = zeroBuf (rec0, subLen, 0)
            val () = zeroBuf (rec1, subLen, 0)
            fun loopM m =
              if m >= halfSub then ()
              else
                let
                  val k0 = off + 2 * step * m
                  val k1 = k0 + step
                  val a0 = RealVector.sub (srcA, srcAOff + k0)
                  val d0 = RealVector.sub (srcD, srcDOff + k0)
                  val a1 = RealVector.sub (srcA, srcAOff + k1)
                  val d1 = RealVector.sub (srcD, srcDOff + k1)
                  fun loopI i =
                    if i >= fLen then ()
                    else
                      let
                        val lo = Vector.sub (recLo, i)
                        val hi = Vector.sub (recHi, i)
                        val r0 = (2 * m + i - shift) mod subLen
                        val r1 = (2 * m + 1 + i - shift) mod subLen
                      in
                        RealArray.update (rec0, r0, RealArray.sub (rec0, r0) + a0 * lo + d0 * hi);
                        RealArray.update (rec1, r1, RealArray.sub (rec1, r1) + a1 * lo + d1 * hi);
                        loopI (i + 1)
                      end
                in
                  loopI 0;
                  loopM (m + 1)
                end
            val () = loopM 0
            fun writeR r =
              if r >= subLen then ()
              else (
                RealArray.update (dst, dstOff + off + step * r,
                  0.5 * (RealArray.sub (rec0, r) + RealArray.sub (rec1, r)));
                writeR (r + 1)
              )
          in
            writeR 0;
            loopOffset (off + 1)
          end
    in
      loopOffset 0
    end

  fun swt {wavelet : family, level : int option, startLevel : int, limits : FftError.limits}
          (x : Tensor.f64) : {cA : Tensor.f64, cD : Tensor.f64} list =
    let
      val ctx = "Wavelet.swt"
      val bank = resolveBank (ctx, wavelet)
      val shp = Tensor.shape x
      val nElems = checkShapeLim (ctx, limits, shp, 1)
      val (_, outer, n) = splitLastAxis (ctx, shp)
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "input axis length must be positive")
        else if startLevel < 0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "startLevel must be non-negative, got " ^ Int.toString startLevel)
        else ()
      val maxBits = trailingZeroBits n
      val lvl =
        case level of
          SOME l => l
        | NONE => Int.max (0, maxBits - startLevel)
      val () = checkWaveletLevel (ctx, limits, lvl)
      val () =
        if lvl > 0 andalso startLevel + lvl > maxBits then
          FftError.fail (FftError.InvalidLength, ctx,
            "input length " ^ Int.toString n ^ " must be divisible by 2^"
            ^ Int.toString (startLevel + lvl))
        else ()
      val _ = checkElemsLim (ctx, limits,
                IntInf.* (IntInf.fromInt (2 * Int.max (1, lvl)), IntInf.fromInt nElems), 1)
      fun loop (j, curVec, acc) =
        if j >= lvl then acc
        else
          let
            val step = pow2Checked (ctx, startLevel + j, n)
            val dstA = RealArray.array (nElems, 0.0)
            val dstD = RealArray.array (nElems, 0.0)
            fun loopOuter oIdx =
              if oIdx >= outer then ()
              else (
                swtStepFiber (bank, step, curVec, oIdx * n, n, dstA, dstD, oIdx * n);
                loopOuter (oIdx + 1)
              )
            val () = loopOuter 0
            val vecA = RealArray.vector dstA
            val tA = Tensor.fromRealVector (shp, vecA)
            val tD = Tensor.fromRealVector (shp, RealArray.vector dstD)
          in
            loop (j + 1, vecA, {cA = tA, cD = tD} :: acc)
          end
    in
      loop (0, Tensor.toRealVector x, [])
    end

  fun iswtWithStart (ctx : string, bank : filter_bank, startLevel : int, limits : FftError.limits,
                     coeffs : {cA : Tensor.f64, cD : Tensor.f64} list) : Tensor.f64 =
    case coeffs of
      [] => FftError.fail (FftError.InvalidArgument, ctx, "SWT coefficient list must be non-empty")
    | first :: _ =>
        let
          val lvl = List.length coeffs
          val () = checkWaveletLevel (ctx, limits, lvl)
          val shp = Tensor.shape (#cA first)
          val nElems = checkShapeLim (ctx, limits, shp, 1)
          val (_, outer, n) = splitLastAxis (ctx, shp)
          val () =
            if n <= 0 then
              FftError.fail (FftError.InvalidLength, ctx, "length must be positive")
            else if trailingZeroBits n < startLevel + lvl then
              FftError.fail (FftError.InvalidLength, ctx,
                "length " ^ Int.toString n ^ " must be divisible by 2^"
                ^ Int.toString (startLevel + lvl))
            else ()
          val () = List.app (fn {cA, cD} =>
            if Tensor.shape cA <> shp orelse Tensor.shape cD <> shp then
              FftError.fail (FftError.ShapeMismatch, ctx, "all SWT subbands must share the same shape")
            else ()) coeffs
          val dst = RealArray.array (nElems, 0.0)
          fun stepDown (j, curAVec, rem) =
            case rem of
              [] => Tensor.fromRealVector (shp, curAVec)
            | {cA = _, cD} :: rest =>
                let
                  val dVec = Tensor.toRealVector cD
                  val step = pow2Checked (ctx, startLevel + j, n)
                  fun loopOuter oIdx =
                    if oIdx >= outer then ()
                    else (
                      iswtStepFiber (bank, step, n, curAVec, oIdx * n, dVec, oIdx * n, dst, oIdx * n);
                      loopOuter (oIdx + 1)
                    )
                  val () = loopOuter 0
                in
                  stepDown (j - 1, RealArray.vector dst, rest)
                end
        in
          stepDown (lvl - 1, Tensor.toRealVector (#cA first), coeffs)
        end

  fun iswt {wavelet : family, limits : FftError.limits}
           (coeffs : {cA : Tensor.f64, cD : Tensor.f64} list) : Tensor.f64 =
    let
      val bank = resolveBank ("Wavelet.iswt", wavelet)
    in
      iswtWithStart ("Wavelet.iswt", bank, 0, limits, coeffs)
    end

  (* ---- 1-D Wavelet Packets ---- *)

  fun wpdec {wavelet : family, mode : border_mode, maxLevel : int option, limits : FftError.limits}
            (x : Tensor.f64) : wp_tree =
    let
      val ctx = "Wavelet.wpdec"
      val bank = resolveBank (ctx, wavelet)
      val shp = Tensor.shape x
      val () =
        case shp of
          [n] =>
            if n <= 0 then
              FftError.fail (FftError.InvalidLength, ctx, "signal length must be positive")
            else ()
        | _ => FftError.fail (FftError.InvalidShape, ctx, "wpdec requires a 1-D tensor")
      val n = hd shp
      val fLen = Vector.length (#decLo bank)
      val lvl =
        case maxLevel of
          SOME l => l
        | NONE => maxLevelFor (n, fLen)
      val () = checkWaveletLevel (ctx, limits, lvl)
      (* Guard against exponential packet tree explosion in levels/elements. *)
      val () =
        if lvl > 20 then
          FftError.fail (FftError.LimitExceeded, ctx,
            "wavelet packet depth " ^ Int.toString lvl ^ " exceeds packet cap 20")
        else ()
      val estNodes =
        let
          fun p2 (k, acc) = if k <= 0 then acc else p2 (k - 1, acc * 2)
        in
          p2 (lvl + 1, 1) - 1
        end
      val _ = checkElemsLim (ctx, limits,
                IntInf.* (IntInf.fromInt estNodes, IntInf.fromInt (Int.max (n, fLen))), 1)
      fun build (depth, path, t) : wp_node =
        if depth >= lvl then
          WpNode {path = path, data = t, left = NONE, right = NONE}
        else
          let
            val {cA, cD} = dwtWithBank (ctx, bank, mode, limits, t)
          in
            WpNode {
              path = path,
              data = t,
              left = SOME (build (depth + 1, path ^ "a", cA)),
              right = SOME (build (depth + 1, path ^ "d", cD))
            }
          end
      val root = build (0, "", Tensor.contiguous x)
    in
      WpTree {
        bank = bank,
        mode = mode,
        limits = limits,
        origLen = n,
        maxLevel = lvl,
        root = root
      }
    end

  fun wpLevel (WpTree {maxLevel, ...}) : int = maxLevel

  fun wpFindNode (WpNode node, chars : char list) : wp_node option =
    case chars of
      [] => SOME (WpNode node)
    | #"a" :: rest =>
        (case #left node of SOME l => wpFindNode (l, rest) | NONE => NONE)
    | #"d" :: rest =>
        (case #right node of SOME r => wpFindNode (r, rest) | NONE => NONE)
    | _ => NONE

  fun validatePathChars (ctx : string, path : string) : char list =
    let
      val cs = String.explode path
      val () = List.app (fn c =>
        if c = #"a" orelse c = #"d" then ()
        else FftError.fail (FftError.InvalidArgument, ctx,
               "packet path '" ^ path ^ "' must contain only 'a' and 'd'")) cs
    in
      cs
    end

  fun wpNode (WpTree {root, ...}) (path : string) : Tensor.f64 =
    let
      val cs = validatePathChars ("Wavelet.wpNode", path)
    in
      case wpFindNode (root, cs) of
        SOME (WpNode n) => #data n
      | NONE => FftError.fail (FftError.InvalidArgument, "Wavelet.wpNode",
                  "packet path '" ^ path ^ "' does not exist in tree")
    end

  fun wpPaths (WpTree {maxLevel, ...}) (level : int) : string list =
    let
      val ctx = "Wavelet.wpPaths"
      val () =
        if level < 0 orelse level > maxLevel then
          FftError.fail (FftError.InvalidArgument, ctx,
            "level " ^ Int.toString level ^ " out of bounds [0, " ^ Int.toString maxLevel ^ "]")
        else ()
      (* Gray-code / Paley frequency ordering: when splitting parent node of parity p,
         even parity splits ("a", "d") and odd parity splits ("d", "a"). *)
      fun build (depth, prefix, flip) =
        if depth >= level then [prefix]
        else if not flip then
          build (depth + 1, prefix ^ "a", false) @ build (depth + 1, prefix ^ "d", true)
        else
          build (depth + 1, prefix ^ "d", false) @ build (depth + 1, prefix ^ "a", true)
    in
      build (0, "", false)
    end

  fun evalEntropy (ctx : string, ent : entropy_kind, x : Tensor.f64) : real =
    let
      val v = Tensor.toRealVector x
      val n = RealVector.length v
    in
      case ent of
        ShannonEntropy =>
          let
            fun lp (i, acc) =
              if i >= n then ~acc
              else
                let val e = RealVector.sub (v, i) * RealVector.sub (v, i)
                in lp (i + 1, if e > 0.0 then acc + e * Math.ln e else acc) end
          in
            lp (0, 0.0)
          end
      | LogEnergyEntropy =>
          let
            fun lp (i, acc) =
              if i >= n then acc
              else
                let val e = RealVector.sub (v, i) * RealVector.sub (v, i)
                in lp (i + 1, if e > 0.0 then acc + Math.ln e else acc) end
          in
            lp (0, 0.0)
          end
      | ThresholdEntropy eps =>
          let
            val () =
              if not (Real.isFinite eps) orelse eps < 0.0 then
                FftError.fail (FftError.InvalidArgument, ctx,
                  "ThresholdEntropy epsilon must be finite and >= 0")
              else ()
            fun lp (i, acc) =
              if i >= n then Real.fromInt acc
              else lp (i + 1, if Real.abs (RealVector.sub (v, i)) > eps then acc + 1 else acc)
          in
            lp (0, 0)
          end
      | NormEntropy p =>
          let
            val () =
              if not (Real.isFinite p) orelse p < 1.0 then
                FftError.fail (FftError.InvalidArgument, ctx,
                  "NormEntropy p must be finite and >= 1.0")
              else ()
            fun lp (i, acc) =
              if i >= n then acc
              else lp (i + 1, acc + Math.pow (Real.abs (RealVector.sub (v, i)), p))
          in
            lp (0, 0.0)
          end
    end

  fun wpBestBasis (WpTree {root, ...}) (ent : entropy_kind) : string list =
    let
      val ctx = "Wavelet.wpBestBasis"
      fun dp (WpNode node) : real * string list =
        let
          val selfCost = evalEntropy (ctx, ent, #data node)
        in
          case (#left node, #right node) of
            (SOME l, SOME r) =>
              let
                val (costL, pathsL) = dp l
                val (costR, pathsR) = dp r
              in
                if selfCost <= costL + costR then (selfCost, [#path node])
                else (costL + costR, pathsL @ pathsR)
              end
          | _ => (selfCost, [#path node])
        end
    in
      #2 (dp root)
    end

  fun wpReconstructNode (ctx : string, bank : filter_bank, mode : border_mode,
                         limits : FftError.limits, findOverride : string -> Tensor.f64 option,
                         WpNode node) : Tensor.f64 =
    case findOverride (#path node) of
      SOME ov =>
        if Tensor.shape ov <> Tensor.shape (#data node) then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "override tensor shape mismatch at packet path '" ^ #path node ^ "'")
        else ov
    | NONE =>
        (case (#left node, #right node) of
           (SOME l, SOME r) =>
             let
               val recL = wpReconstructNode (ctx, bank, mode, limits, findOverride, l)
               val recR = wpReconstructNode (ctx, bank, mode, limits, findOverride, r)
               val combined = idwtWithBank (ctx, bank, mode, limits, SOME recL, SOME recR)
               val targetLen = Tensor.size (#data node)
             in
               sliceLastAxis (combined, targetLen)
             end
         | _ => #data node)

  fun wprec (WpTree {bank, mode, limits, root, ...}) : Tensor.f64 =
    wpReconstructNode ("Wavelet.wprec", bank, mode, limits, fn _ => NONE, root)

  fun wpReconstructFrom (WpTree {bank, mode, limits, root, maxLevel, ...})
                        (overrides : (string * Tensor.f64) list) : Tensor.f64 =
    let
      val ctx = "Wavelet.wpReconstructFrom"
      val () = List.app (fn (p, _) =>
        let
          val cs = validatePathChars (ctx, p)
        in
          case wpFindNode (root, cs) of
            SOME _ => ()
          | NONE => FftError.fail (FftError.InvalidArgument, ctx,
                      "packet path '" ^ p ^ "' does not exist (maxLevel="
                      ^ Int.toString maxLevel ^ ")")
        end) overrides
      fun findOv p =
        case List.find (fn (k, _) => k = p) overrides of
          SOME (_, t) => SOME t
        | NONE => NONE
    in
      wpReconstructNode (ctx, bank, mode, limits, findOv, root)
    end

  (* ---- 2-D DWT / IDWT / Wavedec2 / Waverec2 / SWT2 / ISWT2 ---- *)

  fun dwt2Plane (bank : filter_bank, mode : border_mode,
                 src : RealVector.vector, srcOff : int, rows : int, cols : int,
                 outRows : int, outCols : int,
                 dstA : RealArray.array, dstH : RealArray.array,
                 dstV : RealArray.array, dstD : RealArray.array, dstOff : int) : unit =
    let
      val rowA = RealArray.array (rows * outCols, 0.0)
      val rowD = RealArray.array (rows * outCols, 0.0)
      fun loopR r =
        if r >= rows then ()
        else (
          dwt1dFiber (bank, mode, src, srcOff + r * cols, cols, rowA, rowD, r * outCols);
          loopR (r + 1)
        )
      val () = loopR 0
      val rowAVec = RealArray.vector rowA
      val rowDVec = RealArray.vector rowD
      val colSrc = RealArray.array (rows, 0.0)
      val colOutLo = RealArray.array (outRows, 0.0)
      val colOutHi = RealArray.array (outRows, 0.0)
      fun gatherCol (v, c, r) =
        if r >= rows then ()
        else (
          RealArray.update (colSrc, r, RealVector.sub (v, r * outCols + c));
          gatherCol (v, c, r + 1)
        )
      fun scatterCol (srcArr, dstArr, c, r) =
        if r >= outRows then ()
        else (
          RealArray.update (dstArr, dstOff + r * outCols + c, RealArray.sub (srcArr, r));
          scatterCol (srcArr, dstArr, c, r + 1)
        )
      fun loopC c =
        if c >= outCols then ()
        else (
          gatherCol (rowAVec, c, 0);
          dwt1dFiber (bank, mode, RealArray.vector colSrc, 0, rows, colOutLo, colOutHi, 0);
          scatterCol (colOutLo, dstA, c, 0);
          scatterCol (colOutHi, dstH, c, 0);
          gatherCol (rowDVec, c, 0);
          dwt1dFiber (bank, mode, RealArray.vector colSrc, 0, rows, colOutLo, colOutHi, 0);
          scatterCol (colOutLo, dstV, c, 0);
          scatterCol (colOutHi, dstD, c, 0);
          loopC (c + 1)
        )
    in
      loopC 0
    end

  fun dwt2WithBank (ctx : string, bank : filter_bank, mode : border_mode,
                    lim : FftError.limits, x : Tensor.f64) : dwt2_coeffs =
    let
      val shp = Tensor.shape x
      val (prefix, outer, rows, cols) = splitLast2Axes (ctx, shp)
      val () =
        if rows <= 0 orelse cols <= 0 then
          FftError.fail (FftError.InvalidLength, ctx,
            "2-D transform dimensions must be positive, got ["
            ^ Int.toString rows ^ ", " ^ Int.toString cols ^ "]")
        else ()
      val fLen = Vector.length (#decLo bank)
      val outRows = dwtOutLen (rows, fLen, mode)
      val outCols = dwtOutLen (cols, fLen, mode)
      val outShp = prefix @ [outRows, outCols]
      val outElems = checkShapeLim (ctx, lim, outShp, 1)
      val srcVec = Tensor.toRealVector x
      val dstA = RealArray.array (outElems, 0.0)
      val dstH = RealArray.array (outElems, 0.0)
      val dstV = RealArray.array (outElems, 0.0)
      val dstD = RealArray.array (outElems, 0.0)
      val inPlane = rows * cols
      val outPlane = outRows * outCols
      fun loopOuter oIdx =
        if oIdx >= outer then ()
        else (
          dwt2Plane (bank, mode, srcVec, oIdx * inPlane, rows, cols, outRows, outCols,
                     dstA, dstH, dstV, dstD, oIdx * outPlane);
          loopOuter (oIdx + 1)
        )
      val () = loopOuter 0
    in
      {
        cA = Tensor.fromRealVector (outShp, RealArray.vector dstA),
        cH = Tensor.fromRealVector (outShp, RealArray.vector dstH),
        cV = Tensor.fromRealVector (outShp, RealArray.vector dstV),
        cD = Tensor.fromRealVector (outShp, RealArray.vector dstD)
      }
    end

  fun dwt2 {wavelet : family, mode : border_mode, limits : FftError.limits} (x : Tensor.f64) : dwt2_coeffs =
    dwt2WithBank ("Wavelet.dwt2", resolveBank ("Wavelet.dwt2", wavelet), mode, limits, x)

  fun idwt2WithBank (ctx : string, bank : filter_bank, mode : border_mode, lim : FftError.limits,
                     cAOpt : Tensor.f64 option, cHOpt : Tensor.f64 option,
                     cVOpt : Tensor.f64 option, cDOpt : Tensor.f64 option) : Tensor.f64 =
    let
      val present = List.mapPartial (fn opt => opt) [cAOpt, cHOpt, cVOpt, cDOpt]
      val refT =
        case present of
          [] => FftError.fail (FftError.InvalidArgument, ctx, "at least one subband must be SOME")
        | t :: rest =>
            let
              val s = Tensor.shape t
              val () = List.app (fn u =>
                if Tensor.shape u <> s then
                  FftError.fail (FftError.ShapeMismatch, ctx, "all present 2-D subbands must share shape")
                else ()) rest
            in
              t
            end
      val shp = Tensor.shape refT
      val (prefix, outer, cRows, cCols) = splitLast2Axes (ctx, shp)
      val () =
        if cRows <= 0 orelse cCols <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "subband dimensions must be positive")
        else ()
      val fLen = Vector.length (#recLo bank)
      val outRows = idwtOutLen (ctx, cRows, fLen, mode)
      val outCols = idwtOutLen (ctx, cCols, fLen, mode)
      val outShp = prefix @ [outRows, outCols]
      val outElems = checkShapeLim (ctx, lim, outShp, 1)
      val emptyVec = RealVector.fromList []
      fun unpack opt = case opt of SOME t => (true, Tensor.toRealVector t) | NONE => (false, emptyVec)
      val (hasA, vecA) = unpack cAOpt
      val (hasH, vecH) = unpack cHOpt
      val (hasV, vecV) = unpack cVOpt
      val (hasD, vecD) = unpack cDOpt
      val dst = RealArray.array (outElems, 0.0)
      val inPlane = cRows * cCols
      val outPlane = outRows * outCols
      val rowA = RealArray.array (outRows * cCols, 0.0)
      val rowD = RealArray.array (outRows * cCols, 0.0)
      val colIn1 = RealArray.array (cRows, 0.0)
      val colIn2 = RealArray.array (cRows, 0.0)
      val colOut = RealArray.array (outRows, 0.0)
      fun gatherCol (v, off, arr, c, r) =
        if r >= cRows then ()
        else (RealArray.update (arr, r, RealVector.sub (v, off + r * cCols + c));
              gatherCol (v, off, arr, c, r + 1))
      fun scatterCol (dstArr, c, r) =
        if r >= outRows then ()
        else (RealArray.update (dstArr, r * cCols + c, RealArray.sub (colOut, r));
              scatterCol (dstArr, c, r + 1))
      fun loopOuter oIdx =
        if oIdx >= outer then ()
        else
          let
            val inOff = oIdx * inPlane
            val outOff = oIdx * outPlane
            val hasRowA = hasA orelse hasH
            val hasRowD = hasV orelse hasD
            fun loopCol c =
              if c >= cCols then ()
              else (
                if hasRowA then (
                  if hasA then gatherCol (vecA, inOff, colIn1, c, 0) else ();
                  if hasH then gatherCol (vecH, inOff, colIn2, c, 0) else ();
                  idwt1dFiber (bank, mode, RealArray.vector colIn1, 0, hasA,
                               RealArray.vector colIn2, 0, hasH, cRows, colOut, 0);
                  scatterCol (rowA, c, 0)
                ) else ();
                if hasRowD then (
                  if hasV then gatherCol (vecV, inOff, colIn1, c, 0) else ();
                  if hasD then gatherCol (vecD, inOff, colIn2, c, 0) else ();
                  idwt1dFiber (bank, mode, RealArray.vector colIn1, 0, hasV,
                               RealArray.vector colIn2, 0, hasD, cRows, colOut, 0);
                  scatterCol (rowD, c, 0)
                ) else ();
                loopCol (c + 1)
              )
            val () = loopCol 0
            val rowAVec = if hasRowA then RealArray.vector rowA else emptyVec
            val rowDVec = if hasRowD then RealArray.vector rowD else emptyVec
            fun loopRow r =
              if r >= outRows then ()
              else (
                idwt1dFiber (bank, mode, rowAVec, r * cCols, hasRowA,
                             rowDVec, r * cCols, hasRowD, cCols, dst, outOff + r * outCols);
                loopRow (r + 1)
              )
          in
            loopRow 0;
            loopOuter (oIdx + 1)
          end
      val () = loopOuter 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector dst)
    end

  fun idwt2 {wavelet : family, mode : border_mode, limits : FftError.limits}
            {cA : Tensor.f64 option, cH : Tensor.f64 option, cV : Tensor.f64 option, cD : Tensor.f64 option} =
    idwt2WithBank ("Wavelet.idwt2", resolveBank ("Wavelet.idwt2", wavelet), mode, limits, cA, cH, cV, cD)

  fun wavedec2 {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits}
               (x : Tensor.f64) : {cA : Tensor.f64, details : detail2 list} =
    let
      val ctx = "Wavelet.wavedec2"
      val bank = resolveBank (ctx, wavelet)
      val shp = Tensor.shape x
      val _ = checkShapeLim (ctx, limits, shp, 1)
      val (_, outer, rows, cols) = splitLast2Axes (ctx, shp)
      val () =
        if rows <= 0 orelse cols <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "2-D dimensions must be positive")
        else ()
      val fLen = Vector.length (#decLo bank)
      val lvl =
        case level of
          SOME l => l
        | NONE => Int.min (maxLevelFor (rows, fLen), maxLevelFor (cols, fLen))
      val () = checkWaveletLevel (ctx, limits, lvl)
      fun predict (r, c, rem, accInf) =
        if rem <= 0 then
          IntInf.+ (accInf,
            IntInf.* (IntInf.fromInt outer, IntInf.* (IntInf.fromInt r, IntInf.fromInt c)))
        else
          let
            val r' = dwtOutLen (r, fLen, mode)
            val c' = dwtOutLen (c, fLen, mode)
            val rc' = IntInf.* (IntInf.fromInt r', IntInf.fromInt c')
            val add = IntInf.* (IntInf.* (IntInf.fromInt 3, IntInf.fromInt outer), rc')
          in
            predict (r', c', rem - 1, IntInf.+ (accInf, add))
          end
      val _ = checkElemsLim (ctx, limits, predict (rows, cols, lvl, IntInf.fromInt 0), 1)
      fun loop (rem, curA, detailsRev) =
        if rem <= 0 then {cA = curA, details = detailsRev}
        else
          let
            val {cA, cH, cV, cD} = dwt2WithBank (ctx, bank, mode, limits, curA)
          in
            loop (rem - 1, cA, {cH = cH, cV = cV, cD = cD} :: detailsRev)
          end
    in
      loop (lvl, x, [])
    end

  fun waverec2 {wavelet : family, mode : border_mode, limits : FftError.limits}
               {cA : Tensor.f64, details : detail2 list} : Tensor.f64 =
    let
      val ctx = "Wavelet.waverec2"
      val bank = resolveBank (ctx, wavelet)
      val lvl = List.length details
      val () = checkWaveletLevel (ctx, limits, lvl)
      fun loop (curA, ds) =
        case ds of
          [] =>
            let val _ = checkShapeLim (ctx, limits, Tensor.shape curA, 1)
            in Tensor.contiguous curA end
        | {cH, cV, cD} :: rest =>
            let
              val (_, _, aR, aC) = splitLast2Axes (ctx, Tensor.shape curA)
              val sH = Tensor.shape cH
              val () =
                if Tensor.shape cV <> sH orelse Tensor.shape cD <> sH then
                  FftError.fail (FftError.ShapeMismatch, ctx, "cH, cV, cD shapes must match")
                else ()
              val (_, _, dR, dC) = splitLast2Axes (ctx, sH)
              val () =
                if (aR <> dR andalso aR <> dR + 1) orelse (aC <> dC andalso aC <> dC + 1) then
                  FftError.fail (FftError.ShapeMismatch, ctx,
                    "2-D approximation shape incompatible with detail shape")
                else ()
              val curA' = sliceLast2Axes (curA, dR, dC)
              val recA = idwt2WithBank (ctx, bank, mode, limits, SOME curA', SOME cH, SOME cV, SOME cD)
            in
              loop (recA, rest)
            end
    in
      loop (cA, details)
    end

  fun swt2 {wavelet : family, level : int option, startLevel : int, limits : FftError.limits}
           (x : Tensor.f64) : dwt2_coeffs list =
    let
      val ctx = "Wavelet.swt2"
      val bank = resolveBank (ctx, wavelet)
      val shp = Tensor.shape x
      val nElems = checkShapeLim (ctx, limits, shp, 1)
      val (_, outer, rows, cols) = splitLast2Axes (ctx, shp)
      val () =
        if rows <= 0 orelse cols <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "2-D dimensions must be positive")
        else if startLevel < 0 then
          FftError.fail (FftError.InvalidArgument, ctx, "startLevel must be >= 0")
        else ()
      val maxBits = Int.min (trailingZeroBits rows, trailingZeroBits cols)
      val lvl =
        case level of
          SOME l => l
        | NONE => Int.max (0, maxBits - startLevel)
      val () = checkWaveletLevel (ctx, limits, lvl)
      val () =
        if lvl > 0 andalso startLevel + lvl > maxBits then
          FftError.fail (FftError.InvalidLength, ctx,
            "2-D dimensions [" ^ Int.toString rows ^ ", " ^ Int.toString cols
            ^ "] must both be divisible by 2^" ^ Int.toString (startLevel + lvl))
        else ()
      val _ = checkElemsLim (ctx, limits,
                IntInf.* (IntInf.fromInt (4 * Int.max (1, lvl)), IntInf.fromInt nElems), 1)
      val plane = rows * cols
      val rowA = RealArray.array (plane, 0.0)
      val rowD = RealArray.array (plane, 0.0)
      val colSrc = RealArray.array (rows, 0.0)
      val colOutLo = RealArray.array (rows, 0.0)
      val colOutHi = RealArray.array (rows, 0.0)
      fun gatherCol (v, c, r) =
        if r >= rows then ()
        else (RealArray.update (colSrc, r, RealVector.sub (v, r * cols + c)); gatherCol (v, c, r + 1))
      fun scatterCol (srcArr, dstArr, off, c, r) =
        if r >= rows then ()
        else (RealArray.update (dstArr, off + r * cols + c, RealArray.sub (srcArr, r));
              scatterCol (srcArr, dstArr, off, c, r + 1))
      fun loop (j, curVec, acc) =
        if j >= lvl then acc
        else
          let
            val step = pow2Checked (ctx, startLevel + j, Int.min (rows, cols))
            val dstA = RealArray.array (nElems, 0.0)
            val dstH = RealArray.array (nElems, 0.0)
            val dstV = RealArray.array (nElems, 0.0)
            val dstD = RealArray.array (nElems, 0.0)
            fun loopOuter oIdx =
              if oIdx >= outer then ()
              else
                let
                  val off = oIdx * plane
                  fun loopR r =
                    if r >= rows then ()
                    else (
                      swtStepFiber (bank, step, curVec, off + r * cols, cols, rowA, rowD, r * cols);
                      loopR (r + 1)
                    )
                  val () = loopR 0
                  val rAV = RealArray.vector rowA
                  val rDV = RealArray.vector rowD
                  fun loopC c =
                    if c >= cols then ()
                    else (
                      gatherCol (rAV, c, 0);
                      swtStepFiber (bank, step, RealArray.vector colSrc, 0, rows, colOutLo, colOutHi, 0);
                      scatterCol (colOutLo, dstA, off, c, 0);
                      scatterCol (colOutHi, dstH, off, c, 0);
                      gatherCol (rDV, c, 0);
                      swtStepFiber (bank, step, RealArray.vector colSrc, 0, rows, colOutLo, colOutHi, 0);
                      scatterCol (colOutLo, dstV, off, c, 0);
                      scatterCol (colOutHi, dstD, off, c, 0);
                      loopC (c + 1)
                    )
                in
                  loopC 0;
                  loopOuter (oIdx + 1)
                end
            val () = loopOuter 0
            val vecA = RealArray.vector dstA
          in
            loop (j + 1, vecA,
              {
                cA = Tensor.fromRealVector (shp, vecA),
                cH = Tensor.fromRealVector (shp, RealArray.vector dstH),
                cV = Tensor.fromRealVector (shp, RealArray.vector dstV),
                cD = Tensor.fromRealVector (shp, RealArray.vector dstD)
              } :: acc)
          end
    in
      loop (0, Tensor.toRealVector x, [])
    end

  fun iswt2 {wavelet : family, limits : FftError.limits} (coeffs : dwt2_coeffs list) : Tensor.f64 =
    let
      val ctx = "Wavelet.iswt2"
      val bank = resolveBank (ctx, wavelet)
    in
      case coeffs of
        [] => FftError.fail (FftError.InvalidArgument, ctx, "SWT2 coefficient list must be non-empty")
      | first :: _ =>
          let
            val lvl = List.length coeffs
            val () = checkWaveletLevel (ctx, limits, lvl)
            val shp = Tensor.shape (#cA first)
            val nElems = checkShapeLim (ctx, limits, shp, 1)
            val (_, outer, rows, cols) = splitLast2Axes (ctx, shp)
            val maxBits = Int.min (trailingZeroBits rows, trailingZeroBits cols)
            val () =
              if rows <= 0 orelse cols <= 0 then
                FftError.fail (FftError.InvalidLength, ctx, "2-D dimensions must be positive")
              else if maxBits < lvl then
                FftError.fail (FftError.InvalidLength, ctx,
                  "2-D dimensions must be divisible by 2^" ^ Int.toString lvl)
              else ()
            val () = List.app (fn {cA, cH, cV, cD} =>
              if Tensor.shape cA <> shp orelse Tensor.shape cH <> shp
                 orelse Tensor.shape cV <> shp orelse Tensor.shape cD <> shp then
                FftError.fail (FftError.ShapeMismatch, ctx, "all SWT2 subbands must share shape")
              else ()) coeffs
            val plane = rows * cols
            val dst = RealArray.array (nElems, 0.0)
            val rowA = RealArray.array (plane, 0.0)
            val rowD = RealArray.array (plane, 0.0)
            val col1 = RealArray.array (rows, 0.0)
            val col2 = RealArray.array (rows, 0.0)
            val colOut = RealArray.array (rows, 0.0)
            fun gatherCol (v, off, arr, c, r) =
              if r >= rows then ()
              else (RealArray.update (arr, r, RealVector.sub (v, off + r * cols + c));
                    gatherCol (v, off, arr, c, r + 1))
            fun scatterCol (dstArr, c, r) =
              if r >= rows then ()
              else (RealArray.update (dstArr, r * cols + c, RealArray.sub (colOut, r));
                    scatterCol (dstArr, c, r + 1))
            fun stepDown (j, curAVec, rem) =
              case rem of
                [] => Tensor.fromRealVector (shp, curAVec)
              | {cA = _, cH, cV, cD} :: rest =>
                  let
                    val hVec = Tensor.toRealVector cH
                    val vVec = Tensor.toRealVector cV
                    val dVec = Tensor.toRealVector cD
                    val step = pow2Checked (ctx, j, Int.min (rows, cols))
                    fun loopOuter oIdx =
                      if oIdx >= outer then ()
                      else
                        let
                          val off = oIdx * plane
                          fun loopC c =
                            if c >= cols then ()
                            else (
                              gatherCol (curAVec, off, col1, c, 0);
                              gatherCol (hVec, off, col2, c, 0);
                              iswtStepFiber (bank, step, rows, RealArray.vector col1, 0,
                                             RealArray.vector col2, 0, colOut, 0);
                              scatterCol (rowA, c, 0);
                              gatherCol (vVec, off, col1, c, 0);
                              gatherCol (dVec, off, col2, c, 0);
                              iswtStepFiber (bank, step, rows, RealArray.vector col1, 0,
                                             RealArray.vector col2, 0, colOut, 0);
                              scatterCol (rowD, c, 0);
                              loopC (c + 1)
                            )
                          val () = loopC 0
                          val rAV = RealArray.vector rowA
                          val rDV = RealArray.vector rowD
                          fun loopR r =
                            if r >= rows then ()
                            else (
                              iswtStepFiber (bank, step, cols, rAV, r * cols, rDV, r * cols, dst, off + r * cols);
                              loopR (r + 1)
                            )
                        in
                          loopR 0;
                          loopOuter (oIdx + 1)
                        end
                    val () = loopOuter 0
                  in
                    stepDown (j - 1, RealArray.vector dst, rest)
                  end
          in
            stepDown (lvl - 1, Tensor.toRealVector (#cA first), coeffs)
          end
    end

  (* ---- Thresholding & Shrinkage Denoising ---- *)

  fun medianAbs (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
    in
      if n = 0 then 0.0
      else
        let
          val arr = Array.tabulate (n, fn i => Real.abs (RealVector.sub (v, i)))
          val () = ArraySort.sortInPlace Real.compare arr
        in
          if n mod 2 = 1 then Array.sub (arr, n div 2)
          else 0.5 * (Array.sub (arr, n div 2 - 1) + Array.sub (arr, n div 2))
        end
    end

  fun thresholdVec (mode : threshold_mode, t : real, v : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length v
      val arr = RealArray.array (n, 0.0)
      fun loopSoft i =
        if i >= n then ()
        else
          let
            val x = RealVector.sub (v, i)
            val ax = Real.abs x
            val y =
              if ax <= t then 0.0
              else if x >= 0.0 then ax - t
              else ~(ax - t)
          in
            RealArray.update (arr, i, y);
            loopSoft (i + 1)
          end
      fun loopHard i =
        if i >= n then ()
        else
          let
            val x = RealVector.sub (v, i)
            val y = if Real.abs x <= t then 0.0 else x
          in
            RealArray.update (arr, i, y);
            loopHard (i + 1)
          end
    in
      (case mode of Soft => loopSoft 0 | Hard => loopHard 0);
      RealArray.vector arr
    end

  fun threshold (mode : threshold_mode) (t : real) (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Wavelet.threshold"
      val () =
        if not (Real.isFinite t) orelse t < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "threshold must be finite and >= 0.0, got " ^ Real.toString t)
        else ()
      val v = Tensor.toRealVector x
      val () = checkFiniteRealVec (ctx, "input", v)
    in
      Tensor.fromRealVector (Tensor.shape x, thresholdVec (mode, t, v))
    end

  fun sureThreshold (sigma : real, v : RealVector.vector) : real =
    let
      val m = RealVector.length v
    in
      if m <= 1 orelse sigma <= 0.0 then 0.0
      else
        let
          val invS2 = 1.0 / (sigma * sigma)
          val u = Array.tabulate (m, fn i =>
            let val x = RealVector.sub (v, i) in x * x * invS2 end)
          val () = ArraySort.sortInPlace Real.compare u
          fun sumAll (i, acc) = if i >= m then acc else sumAll (i + 1, acc + Array.sub (u, i))
          val totalU = sumAll (0, 0.0)
          val dm = Real.fromInt m
          val eta = (totalU - dm) / dm
          val log2m = Math.ln dm / Math.ln 2.0
          val crit = Math.pow (log2m, 1.5) / Math.sqrt dm
          val univT = sigma * Math.sqrt (2.0 * Math.ln dm)
        in
          if eta <= crit then univT
          else
            let
              fun scan (k, prefSum, bestRisk, bestT2) =
                if k >= m then Math.sqrt bestT2 * sigma
                else
                  let
                    val uk = Array.sub (u, k)
                    val pref' = prefSum + uk
                    val risk = dm - 2.0 * Real.fromInt (k + 1) + pref' + Real.fromInt (m - 1 - k) * uk
                  in
                    if risk < bestRisk then scan (k + 1, pref', risk, uk)
                    else scan (k + 1, pref', bestRisk, bestT2)
                  end
              val tSure = scan (0, 0.0, dm + totalU, 0.0)
            in
              Real.min (tSure, univT)
            end
        end
    end

  fun subbandThreshold (ctx : string, rule : threshold_rule, sigma : real,
                        nTotal : int, sub : Tensor.f64) : real =
    case rule of
      FixedThreshold t =>
        if not (Real.isFinite t) orelse t < 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "FixedThreshold must be finite and >= 0")
        else t
    | VisuShrink =>
        sigma * Math.sqrt (2.0 * Math.ln (Real.fromInt (Int.max (2, nTotal))))
    | BayesShrink =>
        if sigma <= 0.0 then 0.0
        else
          let
            val v = Tensor.toRealVector sub
            val m = RealVector.length v
          in
            if m = 0 then 0.0
            else
              let
                fun sumSq (i, acc) =
                  if i >= m then acc
                  else let val x = RealVector.sub (v, i) in sumSq (i + 1, acc + x * x) end
                val varY = sumSq (0, 0.0) / Real.fromInt m
                val varN = sigma * sigma
                val varX = varY - varN
              in
                if varX <= 0.0 then
                  let
                    fun maxAbs (i, mx) =
                      if i >= m then mx
                      else maxAbs (i + 1, Real.max (mx, Real.abs (RealVector.sub (v, i))))
                  in
                    maxAbs (0, 0.0)
                  end
                else varN / Math.sqrt varX
              end
          end
    | SureShrink => sureThreshold (sigma, Tensor.toRealVector sub)

  fun denoise1d {wavelet : family, mode : border_mode, level : int option,
                  rule : threshold_rule, threshMode : threshold_mode, limits : FftError.limits}
               (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Wavelet.denoise1d"
      val bank = resolveBank (ctx, wavelet)
      val shp = Tensor.shape x
      val _ = checkShapeLim (ctx, limits, shp, 1)
      val (_, _, n) = splitLastAxis (ctx, shp)
      val () = if n <= 0 then FftError.fail (FftError.InvalidLength, ctx, "axis length must be positive") else ()
      val () = checkFiniteRealVec (ctx, "input", Tensor.toRealVector x)
      val () =
        case rule of
          FixedThreshold t =>
            if not (Real.isFinite t) orelse t < 0.0 then
              FftError.fail (FftError.InvalidArgument, ctx, "FixedThreshold must be finite and >= 0")
            else ()
        | _ => ()
      val fLen = Vector.length (#decLo bank)
      val lvl =
        case level of
          SOME l => (checkWaveletLevel (ctx, limits, l); l)
        | NONE =>
            let val l = Int.max (1, maxLevelFor (n, fLen))
            in checkWaveletLevel (ctx, limits, l); l end
    in
      if lvl = 0 then Tensor.contiguous x
      else
        let
          val coeffs = wavedec {wavelet = wavelet, mode = mode, level = SOME lvl, limits = limits} x
          val (cA, details) = case coeffs of a :: ds => (a, ds) | [] => (x, [])
          val finest = List.last details
          val sigma = medianAbs (Tensor.toRealVector finest) / madScale
          val shrunkDetails = List.map (fn d =>
            let val t = subbandThreshold (ctx, rule, sigma, n, d)
            in threshold threshMode t d end) details
          val recX = waverec {wavelet = wavelet, mode = mode, limits = limits} (cA :: shrunkDetails)
        in
          sliceLastAxis (recX, n)
        end
    end

  fun denoise2d {wavelet : family, mode : border_mode, level : int option,
                  rule : threshold_rule, threshMode : threshold_mode, limits : FftError.limits}
               (x : Tensor.f64) : Tensor.f64 =
    let
      val ctx = "Wavelet.denoise2d"
      val bank = resolveBank (ctx, wavelet)
      val shp = Tensor.shape x
      val _ = checkShapeLim (ctx, limits, shp, 1)
      val (_, _, rows, cols) = splitLast2Axes (ctx, shp)
      val () =
        if rows <= 0 orelse cols <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "2-D dimensions must be positive")
        else ()
      val () = checkFiniteRealVec (ctx, "input", Tensor.toRealVector x)
      val () =
        case rule of
          FixedThreshold t =>
            if not (Real.isFinite t) orelse t < 0.0 then
              FftError.fail (FftError.InvalidArgument, ctx, "FixedThreshold must be finite and >= 0")
            else ()
        | _ => ()
      val fLen = Vector.length (#decLo bank)
      val lvl =
        case level of
          SOME l => (checkWaveletLevel (ctx, limits, l); l)
        | NONE =>
            let val l = Int.max (1, Int.min (maxLevelFor (rows, fLen), maxLevelFor (cols, fLen)))
            in checkWaveletLevel (ctx, limits, l); l end
    in
      if lvl = 0 then Tensor.contiguous x
      else
        let
          val {cA, details} = wavedec2 {wavelet = wavelet, mode = mode, level = SOME lvl, limits = limits} x
          val finestDiag = #cD (List.last details)
          val sigma = medianAbs (Tensor.toRealVector finestDiag) / madScale
          val nTotal = rows * cols
          fun shrinkOne sub =
            let val t = subbandThreshold (ctx, rule, sigma, nTotal, sub)
            in threshold threshMode t sub end
          val shrunkDetails = List.map (fn {cH, cV, cD} =>
            {cH = shrinkOne cH, cV = shrinkOne cV, cD = shrinkOne cD}) details
          val recImg = waverec2 {wavelet = wavelet, mode = mode, limits = limits}
                         {cA = cA, details = shrunkDetails}
        in
          sliceLast2Axes (recImg, rows, cols)
        end
    end

  (* ---- FFT-Accelerated Continuous Wavelet Transform & Cone of Influence ---- *)

  fun validateCwtWavelet (ctx : string, w : cwt_wavelet) : unit =
    case w of
      Morlet w0 =>
        if not (Real.isFinite w0) orelse w0 <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "Morlet w0 must be finite and > 0")
        else ()
    | ComplexMorlet {bw, centerFreq} =>
        if not (Real.isFinite bw) orelse bw <= 0.0 orelse
           not (Real.isFinite centerFreq) orelse centerFreq <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "ComplexMorlet bw and centerFreq must be finite and > 0")
        else ()
    | Ricker => ()
    | Paul m =>
        if m < 1 then
          FftError.fail (FftError.InvalidArgument, ctx, "Paul order must be >= 1, got " ^ Int.toString m)
        else ()
    | Dog m =>
        if m < 1 then
          FftError.fail (FftError.InvalidArgument, ctx, "Dog order must be >= 1, got " ^ Int.toString m)
        else ()
    | Shannon {bw, centerFreq} =>
        if not (Real.isFinite bw) orelse bw <= 0.0 orelse
           not (Real.isFinite centerFreq) orelse centerFreq <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx,
            "Shannon bw and centerFreq must be finite and > 0")
        else ()

  fun cwtParams (w : cwt_wavelet) : real * real =
    (* Returns (fourierFactor, eFoldRatio) per Torrence & Compo (1998) Table 1. *)
    case w of
      Morlet w0 => (4.0 * Math.pi / (w0 + Math.sqrt (2.0 + w0 * w0)), Math.sqrt 2.0)
    | ComplexMorlet {bw, centerFreq} => (1.0 / centerFreq, Math.sqrt bw)
    | Ricker => (twoPi / Math.sqrt 2.5, Math.sqrt 2.0)
    | Paul m => (4.0 * Math.pi / Real.fromInt (2 * m + 1), Math.sqrt 0.5)
    | Dog m => (twoPi / Math.sqrt (Real.fromInt m + 0.5), Math.sqrt 2.0)
    | Shannon {bw, centerFreq} => (1.0 / centerFreq, 1.0 / bw)

  fun scaleToFrequency {wavelet : cwt_wavelet, scales : Tensor.f64, dt : real} : Tensor.f64 =
    let
      val ctx = "Wavelet.scaleToFrequency"
      val () = validateCwtWavelet (ctx, wavelet)
      val () =
        if not (Real.isFinite dt) orelse dt <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "dt must be finite and > 0")
        else ()
      val () =
        if Tensor.rank scales <> 1 orelse Tensor.size scales <= 0 then
          FftError.fail (FftError.InvalidShape, ctx, "scales must be a non-empty 1-D tensor")
        else ()
      val sVec = Tensor.toRealVector scales
      val nS = RealVector.length sVec
      val (ff, _) = cwtParams wavelet
      val out = RealVector.tabulate (nS, fn i =>
        let
          val s = RealVector.sub (sVec, i)
          val () =
            if not (Real.isFinite s) then
              FftError.fail (FftError.NonFiniteInput, ctx, "scale contains NaN/Inf")
            else if s <= 0.0 then
              FftError.fail (FftError.InvalidArgument, ctx, "all scales must be > 0")
            else ()
        in
          1.0 / (ff * s * dt)
        end)
    in
      Tensor.fromRealVector ([nS], out)
    end

  fun coi {wavelet : cwt_wavelet, n : int, dt : real} : Tensor.f64 =
    let
      val ctx = "Wavelet.coi"
      val () = validateCwtWavelet (ctx, wavelet)
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "n must be positive, got " ^ Int.toString n)
        else if not (Real.isFinite dt) orelse dt <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "dt must be finite and > 0")
        else ()
      val _ = checkElemsLim (ctx, FftError.defaultLimits, IntInf.fromInt n, 1)
      val (ff, eFold) = cwtParams wavelet
      val out = RealVector.tabulate (n, fn j =>
        let
          val edgeSamples = Real.fromInt (Int.min (j, n - 1 - j)) + 0.5
          val tEdge = edgeSamples * dt
          val sMax = tEdge / eFold
        in
          1.0 / (ff * sMax)
        end)
    in
      Tensor.fromRealVector ([n], out)
    end

  (* Evaluate conjugate of Fourier-domain wavelet `conj(psi_hat(w))` as `(re, im)`. *)
  fun evalPsiHatConj (w : cwt_wavelet) : real -> real * real =
    case w of
      Morlet w0 =>
        let
          val norm = Math.sqrt 2.0 * Math.pow (Math.pi, 0.25)
          val corr = Math.exp (~0.5 * w0 * w0)
        in
          fn omega =>
            if omega <= 0.0 then (0.0, 0.0)
            else
              let
                val dw = omega - w0
                val v = norm * (Math.exp (~0.5 * dw * dw) - corr * Math.exp (~0.5 * omega * omega))
              in
                (v, 0.0)
              end
        end
    | ComplexMorlet {bw, centerFreq} =>
        let
          val norm = Math.pow (twoPi * bw, 0.25)
          val w0 = twoPi * centerFreq
          val c = ~0.25 * bw
        in
          fn omega =>
            let val dw = omega - w0
            in (norm * Math.exp (c * dw * dw), 0.0) end
        end
    | Ricker =>
        let
          val norm = 2.0 * Math.sqrt 2.0 * Math.pow (Math.pi, 0.25) / Math.sqrt 3.0
        in
          fn omega =>
            let val w2 = omega * omega
            in (norm * w2 * Math.exp (~0.5 * w2), 0.0) end
        end
    | Paul m =>
        let
          val dm = Real.fromInt m
          val logNorm = dm * Math.ln 2.0 + 0.5 * Math.ln twoPi
                        - 0.5 * (Math.ln dm + Special.lgamma (Real.fromInt (2 * m)))
        in
          fn omega =>
            if omega <= 0.0 then (0.0, 0.0)
            else (Math.exp (logNorm + dm * Math.ln omega - omega), 0.0)
        end
    | Dog m =>
        let
          val dm = Real.fromInt m
          val logNorm = 0.5 * Math.ln twoPi - 0.5 * Special.lgamma (dm + 0.5)
          (* psi_0(eta) = (-1)^(m+1) / sqrt(Gamma(m+0.5)) * d^m/deta^m exp(-eta^2/2)
             has FT (-1)^(m+1) * (i*omega)^m * |norm| * exp(-omega^2/2), so
             conj(psi_hat(omega)) = (-1)^(m+1) * (-i)^m * |norm| * omega^m * exp(-omega^2/2)
                                  = -(i^m) * |norm| * omega^m * exp(-omega^2/2). *)
          val (cRe, cIm) =
            case m mod 4 of
              0 => (~1.0, 0.0)
            | 1 => (0.0, ~1.0)
            | 2 => (1.0, 0.0)
            | _ => (0.0, 1.0)
          val oddM = m mod 2 = 1
        in
          fn omega =>
            if Real.== (omega, 0.0) then (0.0, 0.0)
            else
              let
                val mag = Math.exp (logNorm + dm * Math.ln (Real.abs omega) - 0.5 * omega * omega)
                val sgn = if omega < 0.0 andalso oddM then ~mag else mag
              in
                (cRe * sgn, cIm * sgn)
              end
        end
    | Shannon {bw, centerFreq} =>
        let
          val amp = 1.0 / Math.sqrt bw
          val halfBw = 0.5 * bw
          val invTwoPi = 1.0 / twoPi
        in
          fn omega =>
            let val f = omega * invTwoPi
            in if Real.abs (f - centerFreq) <= halfBw then (amp, 0.0) else (0.0, 0.0) end
        end

  fun cwt {wavelet : cwt_wavelet, scales : Tensor.f64, dt : real, limits : FftError.limits}
          (x : Tensor.f64) : {coeffs : Tensor.c128, frequencies : Tensor.f64, coi : Tensor.f64} =
    let
      val ctx = "Wavelet.cwt"
      val () = validateCwtWavelet (ctx, wavelet)
      val () =
        if not (Real.isFinite dt) orelse dt <= 0.0 then
          FftError.fail (FftError.InvalidArgument, ctx, "dt must be finite and > 0")
        else ()
      val () =
        if Tensor.rank x <> 1 then
          FftError.fail (FftError.InvalidShape, ctx, "cwt requires a 1-D input signal")
        else if Tensor.rank scales <> 1 then
          FftError.fail (FftError.InvalidShape, ctx, "scales must be a 1-D tensor")
        else ()
      val n = Tensor.size x
      val nScales = Tensor.size scales
      val () =
        if n <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "signal length must be positive")
        else if nScales <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "scales must be non-empty")
        else ()
      val () = checkRankLim (ctx, limits, 2)
      val outElems = checkElemsLim (ctx, limits,
                       IntInf.* (IntInf.fromInt nScales, IntInf.fromInt n), 2)
      val xVec = Tensor.toRealVector x
      val sVec = Tensor.toRealVector scales
      val () = checkFiniteRealVec (ctx, "signal", xVec)
      val () = checkFiniteRealVec (ctx, "scales", sVec)
      val () =
        let
          fun chk i =
            if i >= nScales then ()
            else if RealVector.sub (sVec, i) > 0.0 then chk (i + 1)
            else FftError.fail (FftError.InvalidArgument, ctx, "all scales must be > 0")
        in
          chk 0
        end
      val twoNInf = IntInf.* (IntInf.fromInt 2, IntInf.fromInt n)
      val padTarget =
        if IntInf.<= (twoNInf, #maxElements limits) andalso IntInf.<= (twoNInf, maxIntInf) then
          FftPlan.nextFastLen (IntInf.toInt twoNInf)
        else n
      val mFft =
        if IntInf.<= (IntInf.fromInt padTarget, #maxElements limits) then padTarget else n
      val plan = FftPlan.planC128WithLimits limits mFft
      val scratch = FftPlan.allocScratch plan
      val xSpec = RealArray.array (2 * mFft, 0.0)
      fun fillIn i =
        if i >= n then ()
        else (RealArray.update (xSpec, 2 * i, RealVector.sub (xVec, i)); fillIn (i + 1))
      val () = fillIn 0
      val () = FftPlan.execC128InPlace (plan, scratch) {forward = true, norm = FftPlan.Backward} xSpec
      val xSpecVec = RealArray.vector xSpec
      val work = RealArray.array (2 * mFft, 0.0)
      val outArr = RealArray.array (2 * outElems, 0.0)
      val evalConj = evalPsiHatConj wavelet
      val dOmega = twoPi / Real.fromInt mFft
      val halfM = mFft div 2
      fun loopScale sIdx =
        if sIdx >= nScales then ()
        else
          let
            val s = RealVector.sub (sVec, sIdx)
            val sqrtS = Math.sqrt s
            fun fillK k =
              if k >= mFft then ()
              else
                let
                  val kSigned = if k <= halfM then k else k - mFft
                  val omega = Real.fromInt kSigned * dOmega
                  val (pr, pi) = evalConj (s * omega)
                  val xr = RealVector.sub (xSpecVec, 2 * k)
                  val xi = RealVector.sub (xSpecVec, 2 * k + 1)
                  val wr = sqrtS * (xr * pr - xi * pi)
                  val wi = sqrtS * (xr * pi + xi * pr)
                in
                  RealArray.update (work, 2 * k, wr);
                  RealArray.update (work, 2 * k + 1, wi);
                  fillK (k + 1)
                end
            val () = fillK 0
            val () = FftPlan.execC128InPlace (plan, scratch)
                       {forward = false, norm = FftPlan.Backward} work
            val outOff = 2 * sIdx * n
            fun copyOut i =
              if i >= 2 * n then ()
              else (RealArray.update (outArr, outOff + i, RealArray.sub (work, i)); copyOut (i + 1))
          in
            copyOut 0;
            loopScale (sIdx + 1)
          end
      val () = loopScale 0
      val freqs = scaleToFrequency {wavelet = wavelet, scales = scales, dt = dt}
      val coiVec = coi {wavelet = wavelet, n = n, dt = dt}
    in
      {
        coeffs = Tensor.fromComplex128RealVector ([nScales, n], RealArray.vector outArr),
        frequencies = freqs,
        coi = coiVec
      }
    end

  (* ---- 3-D Discrete & Multilevel Wavelet Transforms (`C09` `c09fa`-`c09fd`) ---- *)

  fun checkFloatDtype (ctx : string, dt : 'a TensorDtype.dtype) : unit =
    case TensorDtype.id dt of
      TensorDtype.F64 => ()
    | TensorDtype.F32 => ()
    | _ => FftError.fail (FftError.InvalidDtype, ctx,
             "3-D DWT supports F64 and F32 tensors; got " ^ TensorDtype.name dt)

  fun toF64Tensor (t : 'a Tensor.t) : Tensor.f64 =
    case DynTensor.pack (Tensor.contiguous t) of
      DynTensor.F64 f => f
    | _ => DynTensor.unpackExn TensorDtype.f64
             (DynTensor.pack (Tensor.cast TensorDtype.f64 (Tensor.contiguous t)))

  fun fromF64Tensor (dt : 'a TensorDtype.dtype, tf : Tensor.f64) : 'a Tensor.t =
    case TensorDtype.id dt of
      TensorDtype.F64 => DynTensor.unpackExn dt (DynTensor.F64 tf)
    | _ => Tensor.cast dt tf

  fun splitLast3Axes (ctx : string, shp : int list) : int list * int * int * int * int =
    case List.rev shp of
      d2 :: d1 :: d0 :: revPref =>
        let
          val prefix = List.rev revPref
          val outer = List.foldl (fn (d, acc) => d * acc) 1 prefix
        in (prefix, outer, d0, d1, d2) end
    | _ => FftError.fail (FftError.InvalidShape, ctx,
             "3-D transform requires tensor rank >= 3, got rank " ^ Int.toString (List.length shp))

  fun sliceLast3Axes (x : Tensor.f64, t0 : int, t1 : int, t2 : int) : Tensor.f64 =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
      val c0 = List.nth (shp, rk - 3)
      val c1 = List.nth (shp, rk - 2)
      val c2 = List.nth (shp, rk - 1)
    in
      if c0 = t0 andalso c1 = t1 andalso c2 = t2 then x
      else
        let
          val items = List.tabulate (rk, fn i =>
            if i = rk - 3 then Tensor.Range {start = SOME 0, stop = SOME t0, step = NONE}
            else if i = rk - 2 then Tensor.Range {start = SOME 0, stop = SOME t1, step = NONE}
            else if i = rk - 1 then Tensor.Range {start = SOME 0, stop = SOME t2, step = NONE}
            else Tensor.All)
        in Tensor.contiguous (Tensor.slice (x, items)) end
    end

  (* Separable 1-D forward DWT along axis `ax` of a single `[d0, d1, d2]` volume. *)
  fun dwt3Axis2 (bank : filter_bank, mode : border_mode,
                 src : RealVector.vector, srcOff : int, d0 : int, d1 : int, d2 : int, o2 : int)
      : RealVector.vector * RealVector.vector =
    let
      val nRows = d0 * d1
      val dstL = RealArray.array (nRows * o2, 0.0)
      val dstH = RealArray.array (nRows * o2, 0.0)
      fun lp r =
        if r >= nRows then ()
        else (dwt1dFiber (bank, mode, src, srcOff + r * d2, d2, dstL, dstH, r * o2); lp (r + 1))
      val () = lp 0
    in (RealArray.vector dstL, RealArray.vector dstH) end

  fun dwt3Axis1 (bank : filter_bank, mode : border_mode,
                 src : RealVector.vector, d0 : int, d1 : int, d2 : int, o1 : int)
      : RealVector.vector * RealVector.vector =
    let
      val dstL = RealArray.array (d0 * o1 * d2, 0.0)
      val dstH = RealArray.array (d0 * o1 * d2, 0.0)
      val fib = RealArray.array (d1, 0.0)
      val outL = RealArray.array (o1, 0.0)
      val outH = RealArray.array (o1, 0.0)
      fun lp0 i0 =
        if i0 >= d0 then ()
        else
          let
            val inPlane = i0 * d1 * d2
            val outPlane = i0 * o1 * d2
            fun lp2 i2 =
              if i2 >= d2 then ()
              else
                let
                  fun gath i1 =
                    if i1 >= d1 then ()
                    else (RealArray.update (fib, i1, RealVector.sub (src, inPlane + i1 * d2 + i2)); gath (i1 + 1))
                  fun scat i1 =
                    if i1 >= o1 then ()
                    else (
                      RealArray.update (dstL, outPlane + i1 * d2 + i2, RealArray.sub (outL, i1));
                      RealArray.update (dstH, outPlane + i1 * d2 + i2, RealArray.sub (outH, i1));
                      scat (i1 + 1)
                    )
                in
                  gath 0;
                  dwt1dFiber (bank, mode, RealArray.vector fib, 0, d1, outL, outH, 0);
                  scat 0;
                  lp2 (i2 + 1)
                end
          in lp2 0; lp0 (i0 + 1) end
      val () = lp0 0
    in (RealArray.vector dstL, RealArray.vector dstH) end

  fun dwt3Axis0 (bank : filter_bank, mode : border_mode,
                 src : RealVector.vector, d0 : int, d1 : int, d2 : int, o0 : int,
                 dstL : RealArray.array, dstH : RealArray.array, dstOff : int) : unit =
    let
      val stride = d1 * d2
      val fib = RealArray.array (d0, 0.0)
      val outL = RealArray.array (o0, 0.0)
      val outH = RealArray.array (o0, 0.0)
      fun lpP p =
        if p >= stride then ()
        else
          let
            fun gath i0 =
              if i0 >= d0 then ()
              else (RealArray.update (fib, i0, RealVector.sub (src, i0 * stride + p)); gath (i0 + 1))
            fun scat i0 =
              if i0 >= o0 then ()
              else (
                RealArray.update (dstL, dstOff + i0 * stride + p, RealArray.sub (outL, i0));
                RealArray.update (dstH, dstOff + i0 * stride + p, RealArray.sub (outH, i0));
                scat (i0 + 1)
              )
          in
            gath 0;
            dwt1dFiber (bank, mode, RealArray.vector fib, 0, d0, outL, outH, 0);
            scat 0;
            lpP (p + 1)
          end
    in lpP 0 end

  fun dwt3dF64WithBank (ctx : string, bank : filter_bank, mode : border_mode,
                        lim : FftError.limits, x : Tensor.f64) : real dwt3_coeffs =
    let
      val shp = Tensor.shape x
      val (prefix, outer, d0, d1, d2) = splitLast3Axes (ctx, shp)
      val () =
        if d0 <= 0 orelse d1 <= 0 orelse d2 <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "3-D transform dimensions must be positive")
        else ()
      val fLen = Vector.length (#decLo bank)
      val o0 = dwtOutLen (d0, fLen, mode)
      val o1 = dwtOutLen (d1, fLen, mode)
      val o2 = dwtOutLen (d2, fLen, mode)
      val outShp = prefix @ [o0, o1, o2]
      val outElems = checkShapeLim (ctx, lim, outShp, 1)
      val _ = checkElemsLim (ctx, lim, IntInf.* (IntInf.fromInt 8, IntInf.fromInt outElems), 1)
      val srcVec = Tensor.toRealVector x
      val inVol = d0 * d1 * d2
      val outVol = o0 * o1 * o2
      val dstAAA = RealArray.array (outElems, 0.0)
      val dstAAD = RealArray.array (outElems, 0.0)
      val dstADA = RealArray.array (outElems, 0.0)
      val dstADD = RealArray.array (outElems, 0.0)
      val dstDAA = RealArray.array (outElems, 0.0)
      val dstDAD = RealArray.array (outElems, 0.0)
      val dstDDA = RealArray.array (outElems, 0.0)
      val dstDDD = RealArray.array (outElems, 0.0)
      fun loopOuter oIdx =
        if oIdx >= outer then ()
        else
          let
            val (l2, h2) = dwt3Axis2 (bank, mode, srcVec, oIdx * inVol, d0, d1, d2, o2)
            val (l1l2, h1l2) = dwt3Axis1 (bank, mode, l2, d0, d1, o2, o1)
            val (l1h2, h1h2) = dwt3Axis1 (bank, mode, h2, d0, d1, o2, o1)
            val off = oIdx * outVol
          in
            dwt3Axis0 (bank, mode, l1l2, d0, o1, o2, o0, dstAAA, dstDAA, off);
            dwt3Axis0 (bank, mode, l1h2, d0, o1, o2, o0, dstAAD, dstDAD, off);
            dwt3Axis0 (bank, mode, h1l2, d0, o1, o2, o0, dstADA, dstDDA, off);
            dwt3Axis0 (bank, mode, h1h2, d0, o1, o2, o0, dstADD, dstDDD, off);
            loopOuter (oIdx + 1)
          end
      val () = loopOuter 0
    in
      {
        aaa = Tensor.fromRealVector (outShp, RealArray.vector dstAAA),
        aad = Tensor.fromRealVector (outShp, RealArray.vector dstAAD),
        ada = Tensor.fromRealVector (outShp, RealArray.vector dstADA),
        add = Tensor.fromRealVector (outShp, RealArray.vector dstADD),
        daa = Tensor.fromRealVector (outShp, RealArray.vector dstDAA),
        dad = Tensor.fromRealVector (outShp, RealArray.vector dstDAD),
        dda = Tensor.fromRealVector (outShp, RealArray.vector dstDDA),
        ddd = Tensor.fromRealVector (outShp, RealArray.vector dstDDD)
      }
    end

  fun idwt3dF64WithBank (ctx : string, bank : filter_bank, mode : border_mode, lim : FftError.limits,
                         aaaOpt : Tensor.f64 option, aadOpt : Tensor.f64 option,
                         adaOpt : Tensor.f64 option, addOpt : Tensor.f64 option,
                         daaOpt : Tensor.f64 option, dadOpt : Tensor.f64 option,
                         ddaOpt : Tensor.f64 option, dddOpt : Tensor.f64 option) : Tensor.f64 =
    let
      val present = List.mapPartial (fn x => x) [aaaOpt, aadOpt, adaOpt, addOpt, daaOpt, dadOpt, ddaOpt, dddOpt]
      val refT =
        case present of
          [] => FftError.fail (FftError.InvalidArgument, ctx, "at least one 3-D subband must be SOME")
        | t :: rest =>
            let
              val s = Tensor.shape t
              val () = List.app (fn u =>
                if Tensor.shape u <> s then
                  FftError.fail (FftError.ShapeMismatch, ctx, "all present 3-D subbands must share shape")
                else ()) rest
            in t end
      val shp = Tensor.shape refT
      val (prefix, outer, c0, c1, c2) = splitLast3Axes (ctx, shp)
      val () =
        if c0 <= 0 orelse c1 <= 0 orelse c2 <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "3-D subband dimensions must be positive")
        else ()
      val fLen = Vector.length (#recLo bank)
      val o0 = idwtOutLen (ctx, c0, fLen, mode)
      val o1 = idwtOutLen (ctx, c1, fLen, mode)
      val o2 = idwtOutLen (ctx, c2, fLen, mode)
      val outShp = prefix @ [o0, o1, o2]
      val outElems = checkShapeLim (ctx, lim, outShp, 1)
      val emptyVec = RealVector.fromList []
      fun unp opt = case opt of SOME t => (true, Tensor.toRealVector t) | NONE => (false, emptyVec)
      val (hAAA, vAAA) = unp aaaOpt
      val (hAAD, vAAD) = unp aadOpt
      val (hADA, vADA) = unp adaOpt
      val (hADD, vADD) = unp addOpt
      val (hDAA, vDAA) = unp daaOpt
      val (hDAD, vDAD) = unp dadOpt
      val (hDDA, vDDA) = unp ddaOpt
      val (hDDD, vDDD) = unp dddOpt
      val dst = RealArray.array (outElems, 0.0)
      val inVol = c0 * c1 * c2
      val outVol = o0 * o1 * o2
      val fibA = RealArray.array (c0, 0.0)
      val fibD = RealArray.array (c0, 0.0)
      val fibOut0 = RealArray.array (o0, 0.0)
      val fib1A = RealArray.array (c1, 0.0)
      val fib1D = RealArray.array (c1, 0.0)
      val fibOut1 = RealArray.array (o1, 0.0)

      fun invAxis0 (hasL : bool, vL : RealVector.vector, hasH : bool, vH : RealVector.vector, inOff : int)
          : bool * RealVector.vector =
        if not hasL andalso not hasH then (false, emptyVec)
        else
          let
            val stride = c1 * c2
            val res = RealArray.array (o0 * stride, 0.0)
            fun lpP p =
              if p >= stride then ()
              else
                let
                  fun gath i0 =
                    if i0 >= c0 then ()
                    else (
                      if hasL then RealArray.update (fibA, i0, RealVector.sub (vL, inOff + i0 * stride + p)) else ();
                      if hasH then RealArray.update (fibD, i0, RealVector.sub (vH, inOff + i0 * stride + p)) else ();
                      gath (i0 + 1)
                    )
                  fun scat i0 =
                    if i0 >= o0 then ()
                    else (RealArray.update (res, i0 * stride + p, RealArray.sub (fibOut0, i0)); scat (i0 + 1))
                in
                  gath 0;
                  idwt1dFiber (bank, mode, RealArray.vector fibA, 0, hasL,
                               RealArray.vector fibD, 0, hasH, c0, fibOut0, 0);
                  scat 0;
                  lpP (p + 1)
                end
            val () = lpP 0
          in (true, RealArray.vector res) end

      fun invAxis1 (hasL : bool, vL : RealVector.vector, hasH : bool, vH : RealVector.vector)
          : bool * RealVector.vector =
        if not hasL andalso not hasH then (false, emptyVec)
        else
          let
            val res = RealArray.array (o0 * o1 * c2, 0.0)
            fun lp0 i0 =
              if i0 >= o0 then ()
              else
                let
                  val inP = i0 * c1 * c2
                  val outP = i0 * o1 * c2
                  fun lp2 i2 =
                    if i2 >= c2 then ()
                    else
                      let
                        fun gath i1 =
                          if i1 >= c1 then ()
                          else (
                            if hasL then RealArray.update (fib1A, i1, RealVector.sub (vL, inP + i1 * c2 + i2)) else ();
                            if hasH then RealArray.update (fib1D, i1, RealVector.sub (vH, inP + i1 * c2 + i2)) else ();
                            gath (i1 + 1)
                          )
                        fun scat i1 =
                          if i1 >= o1 then ()
                          else (RealArray.update (res, outP + i1 * c2 + i2, RealArray.sub (fibOut1, i1)); scat (i1 + 1))
                      in
                        gath 0;
                        idwt1dFiber (bank, mode, RealArray.vector fib1A, 0, hasL,
                                     RealArray.vector fib1D, 0, hasH, c1, fibOut1, 0);
                        scat 0;
                        lp2 (i2 + 1)
                      end
                in lp2 0; lp0 (i0 + 1) end
            val () = lp0 0
          in (true, RealArray.vector res) end

      fun loopOuter oIdx =
        if oIdx >= outer then ()
        else
          let
            val inOff = oIdx * inVol
            val outOff = oIdx * outVol
            val (hL1L2, vL1L2) = invAxis0 (hAAA, vAAA, hDAA, vDAA, inOff)
            val (hL1H2, vL1H2) = invAxis0 (hAAD, vAAD, hDAD, vDAD, inOff)
            val (hH1L2, vH1L2) = invAxis0 (hADA, vADA, hDDA, vDDA, inOff)
            val (hH1H2, vH1H2) = invAxis0 (hADD, vADD, hDDD, vDDD, inOff)
            val (hL2, vL2) = invAxis1 (hL1L2, vL1L2, hH1L2, vH1L2)
            val (hH2, vH2) = invAxis1 (hL1H2, vL1H2, hH1H2, vH1H2)
            val nRows = o0 * o1
            fun lpR r =
              if r >= nRows then ()
              else (
                idwt1dFiber (bank, mode, vL2, r * c2, hL2, vH2, r * c2, hH2, c2, dst, outOff + r * o2);
                lpR (r + 1)
              )
          in
            lpR 0;
            loopOuter (oIdx + 1)
          end
      val () = loopOuter 0
    in
      Tensor.fromRealVector (outShp, RealArray.vector dst)
    end

  fun dwt3d {wavelet : family, mode : border_mode, limits : FftError.limits} (x : 'a Tensor.t)
      : 'a dwt3_coeffs =
    let
      val ctx = "Wavelet.dwt3d"
      val dt = Tensor.dtype x
      val () = checkFloatDtype (ctx, dt)
      val bank = resolveBank (ctx, wavelet)
      val r = dwt3dF64WithBank (ctx, bank, mode, limits, toF64Tensor x)
    in
      {
        aaa = fromF64Tensor (dt, #aaa r), aad = fromF64Tensor (dt, #aad r),
        ada = fromF64Tensor (dt, #ada r), add = fromF64Tensor (dt, #add r),
        daa = fromF64Tensor (dt, #daa r), dad = fromF64Tensor (dt, #dad r),
        dda = fromF64Tensor (dt, #dda r), ddd = fromF64Tensor (dt, #ddd r)
      }
    end

  fun idwt3d {wavelet : family, mode : border_mode, limits : FftError.limits}
             {aaa, aad, ada, add, daa, dad, dda, ddd} : 'a Tensor.t =
    let
      val ctx = "Wavelet.idwt3d"
      val present = List.mapPartial (fn x => x) [aaa, aad, ada, add, daa, dad, dda, ddd]
      val dt =
        case present of
          [] => FftError.fail (FftError.InvalidArgument, ctx, "at least one 3-D subband must be SOME")
        | t :: _ => Tensor.dtype t
      val () = checkFloatDtype (ctx, dt)
      val bank = resolveBank (ctx, wavelet)
      val res = idwt3dF64WithBank (ctx, bank, mode, limits,
                  Option.map toF64Tensor aaa, Option.map toF64Tensor aad,
                  Option.map toF64Tensor ada, Option.map toF64Tensor add,
                  Option.map toF64Tensor daa, Option.map toF64Tensor dad,
                  Option.map toF64Tensor dda, Option.map toF64Tensor ddd)
    in
      fromF64Tensor (dt, res)
    end

  fun wavedec3 {wavelet : family, mode : border_mode, level : int option, limits : FftError.limits}
               (x : 'a Tensor.t) : {aaa : 'a Tensor.t, details : 'a detail3 list} =
    let
      val ctx = "Wavelet.wavedec3"
      val dt = Tensor.dtype x
      val () = checkFloatDtype (ctx, dt)
      val bank = resolveBank (ctx, wavelet)
      val shp = Tensor.shape x
      val _ = checkShapeLim (ctx, limits, shp, 1)
      val (_, outer, d0, d1, d2) = splitLast3Axes (ctx, shp)
      val () =
        if d0 <= 0 orelse d1 <= 0 orelse d2 <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "3-D dimensions must be positive")
        else ()
      val fLen = Vector.length (#decLo bank)
      val lvl =
        case level of
          SOME l => l
        | NONE => Int.min (maxLevelFor (d0, fLen), Int.min (maxLevelFor (d1, fLen), maxLevelFor (d2, fLen)))
      val () = checkWaveletLevel (ctx, limits, lvl)
      fun predict (s0, s1, s2, rem, accInf) =
        if rem <= 0 then
          IntInf.+ (accInf,
            IntInf.* (IntInf.fromInt outer,
              IntInf.* (IntInf.fromInt s0, IntInf.* (IntInf.fromInt s1, IntInf.fromInt s2))))
        else
          let
            val n0 = dwtOutLen (s0, fLen, mode)
            val n1 = dwtOutLen (s1, fLen, mode)
            val n2 = dwtOutLen (s2, fLen, mode)
            val vol = IntInf.* (IntInf.fromInt n0, IntInf.* (IntInf.fromInt n1, IntInf.fromInt n2))
            val add = IntInf.* (IntInf.* (IntInf.fromInt 7, IntInf.fromInt outer), vol)
          in predict (n0, n1, n2, rem - 1, IntInf.+ (accInf, add)) end
      val _ = checkElemsLim (ctx, limits, predict (d0, d1, d2, lvl, IntInf.fromInt 0), 1)
      fun loop (rem, curA, detailsRev) =
        if rem <= 0 then {aaa = fromF64Tensor (dt, curA), details = detailsRev}
        else
          let
            val c = dwt3dF64WithBank (ctx, bank, mode, limits, curA)
            val det : 'a detail3 = {
              aad = fromF64Tensor (dt, #aad c), ada = fromF64Tensor (dt, #ada c),
              add = fromF64Tensor (dt, #add c), daa = fromF64Tensor (dt, #daa c),
              dad = fromF64Tensor (dt, #dad c), dda = fromF64Tensor (dt, #dda c),
              ddd = fromF64Tensor (dt, #ddd c)
            }
          in
            loop (rem - 1, #aaa c, det :: detailsRev)
          end
    in
      loop (lvl, toF64Tensor x, [])
    end

  fun waverec3 {wavelet : family, mode : border_mode, limits : FftError.limits}
               {aaa : 'a Tensor.t, details : 'a detail3 list} : 'a Tensor.t =
    let
      val ctx = "Wavelet.waverec3"
      val dt = Tensor.dtype aaa
      val () = checkFloatDtype (ctx, dt)
      val bank = resolveBank (ctx, wavelet)
      val lvl = List.length details
      val () = checkWaveletLevel (ctx, limits, lvl)
      fun loop (curA : Tensor.f64, ds : 'a detail3 list) : Tensor.f64 =
        case ds of
          [] =>
            let val _ = checkShapeLim (ctx, limits, Tensor.shape curA, 1)
            in Tensor.contiguous curA end
        | {aad, ada, add, daa, dad, dda, ddd} :: rest =>
            let
              val (_, _, a0, a1, a2) = splitLast3Axes (ctx, Tensor.shape curA)
              val sRef = Tensor.shape aad
              val () = List.app (fn t =>
                if Tensor.shape t <> sRef then
                  FftError.fail (FftError.ShapeMismatch, ctx, "all seven 3-D detail subbands must share shape")
                else ()) [ada, add, daa, dad, dda, ddd]
              val (_, _, d0, d1, d2) = splitLast3Axes (ctx, sRef)
              val () =
                if (a0 <> d0 andalso a0 <> d0 + 1)
                   orelse (a1 <> d1 andalso a1 <> d1 + 1)
                   orelse (a2 <> d2 andalso a2 <> d2 + 1) then
                  FftError.fail (FftError.ShapeMismatch, ctx,
                    "3-D approximation shape incompatible with detail shape")
                else ()
              val curA' = sliceLast3Axes (curA, d0, d1, d2)
              val recA = idwt3dF64WithBank (ctx, bank, mode, limits,
                           SOME curA', SOME (toF64Tensor aad), SOME (toF64Tensor ada),
                           SOME (toF64Tensor add), SOME (toF64Tensor daa), SOME (toF64Tensor dad),
                           SOME (toF64Tensor dda), SOME (toF64Tensor ddd))
            in
              loop (recA, rest)
            end
    in
      fromF64Tensor (dt, loop (toF64Tensor aaa, details))
    end

  (* ---- 2-D Quadtree Wavelet Packets ---- *)

  fun wpdec2 {wavelet : family, mode : border_mode, maxLevel : int option, limits : FftError.limits}
             (x : Tensor.f64) : wp2_tree =
    let
      val ctx = "Wavelet.wpdec2"
      val bank = resolveBank (ctx, wavelet)
      val (rows, cols) =
        case Tensor.shape x of
          [r, c] =>
            if r <= 0 orelse c <= 0 then
              FftError.fail (FftError.InvalidLength, ctx, "2-D packet dimensions must be positive")
            else (r, c)
        | _ => FftError.fail (FftError.InvalidShape, ctx, "wpdec2 requires a 2-D tensor")
      val fLen = Vector.length (#decLo bank)
      val lvl =
        case maxLevel of
          SOME l => l
        | NONE => Int.min (maxLevelFor (rows, fLen), maxLevelFor (cols, fLen))
      val () = checkWaveletLevel (ctx, limits, lvl)
      val () =
        if lvl > 10 then
          FftError.fail (FftError.LimitExceeded, ctx,
            "2-D wavelet packet depth " ^ Int.toString lvl ^ " exceeds cap 10")
        else ()
      val estElems =
        IntInf.* (IntInf.fromInt (lvl + 1),
          IntInf.* (IntInf.fromInt (Int.max (rows, fLen)), IntInf.fromInt (Int.max (cols, fLen))))
      val _ = checkElemsLim (ctx, limits, estElems, 1)
      fun build (depth, path, t) : wp2_node =
        if depth >= lvl then
          Wp2Node {path = path, data = t, children = NONE}
        else
          let
            val {cA, cH, cV, cD} = dwt2WithBank (ctx, bank, mode, limits, t)
          in
            Wp2Node {
              path = path,
              data = t,
              children = SOME (
                build (depth + 1, path ^ "a", cA),
                build (depth + 1, path ^ "h", cH),
                build (depth + 1, path ^ "v", cV),
                build (depth + 1, path ^ "d", cD)
              )
            }
          end
      val root = build (0, "", Tensor.contiguous x)
    in
      Wp2Tree {
        bank = bank, mode = mode, limits = limits,
        origRows = rows, origCols = cols, maxLevel = lvl, root = root
      }
    end

  fun wpLevel2 (Wp2Tree {maxLevel, ...}) : int = maxLevel

  fun validatePathChars2 (ctx : string, path : string) : char list =
    let
      val cs = String.explode path
      val () = List.app (fn c =>
        if c = #"a" orelse c = #"h" orelse c = #"v" orelse c = #"d" then ()
        else FftError.fail (FftError.InvalidArgument, ctx,
               "2-D packet path '" ^ path ^ "' must contain only 'a', 'h', 'v', 'd'")) cs
    in cs end

  fun wpFindNode2 (Wp2Node node, chars : char list) : wp2_node option =
    case chars of
      [] => SOME (Wp2Node node)
    | c :: rest =>
        (case #children node of
           NONE => NONE
         | SOME (na, nh, nv, nd) =>
             case c of
               #"a" => wpFindNode2 (na, rest)
             | #"h" => wpFindNode2 (nh, rest)
             | #"v" => wpFindNode2 (nv, rest)
             | #"d" => wpFindNode2 (nd, rest)
             | _ => NONE)

  fun wpNode2 (Wp2Tree {root, ...}) (path : string) : Tensor.f64 =
    let val cs = validatePathChars2 ("Wavelet.wpNode2", path)
    in
      case wpFindNode2 (root, cs) of
        SOME (Wp2Node n) => #data n
      | NONE => FftError.fail (FftError.InvalidArgument, "Wavelet.wpNode2",
                  "2-D packet path '" ^ path ^ "' does not exist in tree")
    end

  fun wpPaths2 (Wp2Tree {maxLevel, ...}) (level : int) : string list =
    let
      val ctx = "Wavelet.wpPaths2"
      val () =
        if level < 0 orelse level > maxLevel then
          FftError.fail (FftError.InvalidArgument, ctx,
            "level " ^ Int.toString level ^ " out of bounds [0, " ^ Int.toString maxLevel ^ "]")
        else ()
      fun build (depth, prefix) =
        if depth >= level then [prefix]
        else
          build (depth + 1, prefix ^ "a")
          @ build (depth + 1, prefix ^ "h")
          @ build (depth + 1, prefix ^ "v")
          @ build (depth + 1, prefix ^ "d")
    in build (0, "") end

  fun wpBestBasis2 (Wp2Tree {root, ...}) (ent : entropy_kind) : string list =
    let
      val ctx = "Wavelet.wpBestBasis2"
      fun dp (Wp2Node node) : real * string list =
        let val selfCost = evalEntropy (ctx, ent, #data node)
        in
          case #children node of
            NONE => (selfCost, [#path node])
          | SOME (na, nh, nv, nd) =>
              let
                val (ca, pa) = dp na
                val (ch, ph) = dp nh
                val (cv, pv) = dp nv
                val (cd, pd) = dp nd
                val childSum = ca + ch + cv + cd
              in
                if selfCost <= childSum then (selfCost, [#path node])
                else (childSum, pa @ ph @ pv @ pd)
              end
        end
    in #2 (dp root) end

  fun wpReconstructNode2 (ctx : string, bank : filter_bank, mode : border_mode,
                          limits : FftError.limits, findOv : string -> Tensor.f64 option,
                          Wp2Node node) : Tensor.f64 =
    case findOv (#path node) of
      SOME ov =>
        if Tensor.shape ov <> Tensor.shape (#data node) then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "override shape mismatch at 2-D packet path '" ^ #path node ^ "'")
        else ov
    | NONE =>
        (case #children node of
           NONE => #data node
         | SOME (na, nh, nv, nd) =>
             let
               val ra = wpReconstructNode2 (ctx, bank, mode, limits, findOv, na)
               val rh = wpReconstructNode2 (ctx, bank, mode, limits, findOv, nh)
               val rv = wpReconstructNode2 (ctx, bank, mode, limits, findOv, nv)
               val rd = wpReconstructNode2 (ctx, bank, mode, limits, findOv, nd)
               val combined = idwt2WithBank (ctx, bank, mode, limits, SOME ra, SOME rh, SOME rv, SOME rd)
             in
               case Tensor.shape (#data node) of
                 [tR, tC] => sliceLast2Axes (combined, tR, tC)
               | _ => combined
             end)

  fun wprec2 (Wp2Tree {bank, mode, limits, root, ...}) : Tensor.f64 =
    wpReconstructNode2 ("Wavelet.wprec2", bank, mode, limits, fn _ => NONE, root)

  fun wpReconstructFrom2 (Wp2Tree {bank, mode, limits, root, maxLevel, ...})
                         (overrides : (string * Tensor.f64) list) : Tensor.f64 =
    let
      val ctx = "Wavelet.wpReconstructFrom2"
      val () = List.app (fn (p, _) =>
        let val cs = validatePathChars2 (ctx, p)
        in
          case wpFindNode2 (root, cs) of
            SOME _ => ()
          | NONE => FftError.fail (FftError.InvalidArgument, ctx,
                      "2-D packet path '" ^ p ^ "' does not exist (maxLevel="
                      ^ Int.toString maxLevel ^ ")")
        end) overrides
      fun findOv p =
        case List.find (fn (k, _) => k = p) overrides of
          SOME (_, t) => SOME t
        | NONE => NONE
    in wpReconstructNode2 (ctx, bank, mode, limits, findOv, root) end

  (* ---- Integer-to-Integer & Real Sweldens Lifting Wavelets (CDF 5/3 & 9/7) ---- *)

  fun splitI64 (ctx : string, x : Tensor.i64) : Int64.int array * Int64.int array * int * int =
    case Tensor.shape x of
      [n] =>
        if n <= 0 then FftError.fail (FftError.InvalidLength, ctx, "lifting input length must be positive")
        else
          let
            val v = Tensor.toVector (Tensor.contiguous x)
            val ne = (n + 1) div 2
            val no = n div 2
            val s = Array.tabulate (ne, fn k => Vector.sub (v, 2 * k))
            val d = Array.tabulate (no, fn k => Vector.sub (v, 2 * k + 1))
          in (s, d, ne, no) end
    | _ => FftError.fail (FftError.InvalidShape, ctx, "lifting transform requires a 1-D Tensor.i64")

  fun checkLiftingPair (ctx : string, approx : 'a Tensor.t, detail : 'a Tensor.t) : int * int =
    case (Tensor.shape approx, Tensor.shape detail) of
      ([ne], [no]) =>
        if ne <= 0 then FftError.fail (FftError.InvalidLength, ctx, "approx length must be positive")
        else if no <> ne andalso no <> ne - 1 then
          FftError.fail (FftError.ShapeMismatch, ctx,
            "detail length must equal approx length or approx length - 1")
        else (ne, no)
    | _ => FftError.fail (FftError.InvalidShape, ctx, "lifting inverse requires 1-D approx and detail tensors")

  fun liftingForward53 (x : Tensor.i64) : {approx : Tensor.i64, detail : Tensor.i64} =
    let
      val (s, d, ne, no) = splitI64 ("Wavelet.liftingForward53", x)
      val i2 = Int64.fromInt 2
      val i4 = Int64.fromInt 4
    in
      if no = 0 then
        {approx = Tensor.fromVector TensorDtype.i64 ([ne], Array.vector s),
         detail = Tensor.zeros TensorDtype.i64 [0]}
      else
        let
          fun predict k =
            if k >= no then ()
            else
              let
                val s0 = Array.sub (s, k)
                val s1 = Array.sub (s, Int.min (k + 1, ne - 1))
              in
                Array.update (d, k, Int64.- (Array.sub (d, k), Int64.div (Int64.+ (s0, s1), i2)));
                predict (k + 1)
              end
          fun update k =
            if k >= ne then ()
            else
              let
                val d0 = Array.sub (d, Int.max (k - 1, 0))
                val d1 = Array.sub (d, Int.min (k, no - 1))
              in
                Array.update (s, k, Int64.+ (Array.sub (s, k), Int64.div (Int64.+ (Int64.+ (d0, d1), i2), i4)));
                update (k + 1)
              end
          val () = predict 0
          val () = update 0
        in
          {approx = Tensor.fromVector TensorDtype.i64 ([ne], Array.vector s),
           detail = Tensor.fromVector TensorDtype.i64 ([no], Array.vector d)}
        end
    end

  fun liftingInverse53 {approx : Tensor.i64, detail : Tensor.i64} : Tensor.i64 =
    let
      val (ne, no) = checkLiftingPair ("Wavelet.liftingInverse53", approx, detail)
      val av = Tensor.toVector (Tensor.contiguous approx)
      val dv = Tensor.toVector (Tensor.contiguous detail)
      val s = Array.tabulate (ne, fn k => Vector.sub (av, k))
      val d = Array.tabulate (no, fn k => Vector.sub (dv, k))
      val i2 = Int64.fromInt 2
      val i4 = Int64.fromInt 4
      val n = ne + no
    in
      if no = 0 then Tensor.fromVector TensorDtype.i64 ([ne], Array.vector s)
      else
        let
          fun undoUpdate k =
            if k >= ne then ()
            else
              let
                val d0 = Array.sub (d, Int.max (k - 1, 0))
                val d1 = Array.sub (d, Int.min (k, no - 1))
              in
                Array.update (s, k, Int64.- (Array.sub (s, k), Int64.div (Int64.+ (Int64.+ (d0, d1), i2), i4)));
                undoUpdate (k + 1)
              end
          fun undoPredict k =
            if k >= no then ()
            else
              let
                val s0 = Array.sub (s, k)
                val s1 = Array.sub (s, Int.min (k + 1, ne - 1))
              in
                Array.update (d, k, Int64.+ (Array.sub (d, k), Int64.div (Int64.+ (s0, s1), i2)));
                undoPredict (k + 1)
              end
          val () = undoUpdate 0
          val () = undoPredict 0
          val out = Vector.tabulate (n, fn i =>
            if i mod 2 = 0 then Array.sub (s, i div 2) else Array.sub (d, i div 2))
        in
          Tensor.fromVector TensorDtype.i64 ([n], out)
        end
    end

  (* CDF 9/7 lifting constants (Daubechies & Sweldens 1998). *)
  val lift97Alpha : real = ~1.586134342059924
  val lift97Beta  : real = ~0.052980118572961
  val lift97Gamma : real =  0.882911075530934
  val lift97Delta : real =  0.443506852043971
  val lift97K     : real =  1.230174104914001

  fun roundToI64 (x : real) : Int64.int =
    Int64.fromLarge (Real.toLargeInt IEEEReal.TO_NEGINF (x + 0.5))

  fun liftingForward97 (x : Tensor.i64) : {approx : Tensor.i64, detail : Tensor.i64} =
    let
      val (s, d, ne, no) = splitI64 ("Wavelet.liftingForward97", x)
      fun predStep (c : real) =
        let
          fun lp k =
            if k >= no then ()
            else
              let
                val sum = Real.fromLargeInt (Int64.toLarge (Int64.+ (Array.sub (s, k), Array.sub (s, Int.min (k + 1, ne - 1)))))
              in
                Array.update (d, k, Int64.+ (Array.sub (d, k), roundToI64 (c * sum)));
                lp (k + 1)
              end
        in lp 0 end
      fun updStep (c : real) =
        let
          fun lp k =
            if k >= ne then ()
            else
              let
                val sum = Real.fromLargeInt (Int64.toLarge (Int64.+ (Array.sub (d, Int.max (k - 1, 0)), Array.sub (d, Int.min (k, no - 1)))))
              in
                Array.update (s, k, Int64.+ (Array.sub (s, k), roundToI64 (c * sum)));
                lp (k + 1)
              end
        in lp 0 end
    in
      if no = 0 then
        {approx = Tensor.fromVector TensorDtype.i64 ([ne], Array.vector s),
         detail = Tensor.zeros TensorDtype.i64 [0]}
      else (
        predStep lift97Alpha;
        updStep lift97Beta;
        predStep lift97Gamma;
        updStep lift97Delta;
        {approx = Tensor.fromVector TensorDtype.i64 ([ne], Array.vector s),
         detail = Tensor.fromVector TensorDtype.i64 ([no], Array.vector d)}
      )
    end

  fun liftingInverse97 {approx : Tensor.i64, detail : Tensor.i64} : Tensor.i64 =
    let
      val (ne, no) = checkLiftingPair ("Wavelet.liftingInverse97", approx, detail)
      val av = Tensor.toVector (Tensor.contiguous approx)
      val dv = Tensor.toVector (Tensor.contiguous detail)
      val s = Array.tabulate (ne, fn k => Vector.sub (av, k))
      val d = Array.tabulate (no, fn k => Vector.sub (dv, k))
      val n = ne + no
      fun undoPred (c : real) =
        let
          fun lp k =
            if k >= no then ()
            else
              let
                val sum = Real.fromLargeInt (Int64.toLarge (Int64.+ (Array.sub (s, k), Array.sub (s, Int.min (k + 1, ne - 1)))))
              in
                Array.update (d, k, Int64.- (Array.sub (d, k), roundToI64 (c * sum)));
                lp (k + 1)
              end
        in lp 0 end
      fun undoUpd (c : real) =
        let
          fun lp k =
            if k >= ne then ()
            else
              let
                val sum = Real.fromLargeInt (Int64.toLarge (Int64.+ (Array.sub (d, Int.max (k - 1, 0)), Array.sub (d, Int.min (k, no - 1)))))
              in
                Array.update (s, k, Int64.- (Array.sub (s, k), roundToI64 (c * sum)));
                lp (k + 1)
              end
        in lp 0 end
    in
      if no = 0 then Tensor.fromVector TensorDtype.i64 ([ne], Array.vector s)
      else (
        undoUpd lift97Delta;
        undoPred lift97Gamma;
        undoUpd lift97Beta;
        undoPred lift97Alpha;
        Tensor.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
          if i mod 2 = 0 then Array.sub (s, i div 2) else Array.sub (d, i div 2)))
      )
    end

  fun liftingForward97F64 (x : Tensor.f64) : {approx : Tensor.f64, detail : Tensor.f64} =
    let
      val ctx = "Wavelet.liftingForward97F64"
      val n =
        case Tensor.shape x of
          [n] => if n <= 0 then FftError.fail (FftError.InvalidLength, ctx, "input length must be positive") else n
        | _ => FftError.fail (FftError.InvalidShape, ctx, "liftingForward97F64 requires a 1-D Tensor.f64")
      val v = Tensor.toRealVector (Tensor.contiguous x)
      val () = checkFiniteRealVec (ctx, "x", v)
      val ne = (n + 1) div 2
      val no = n div 2
      val s = RealArray.tabulate (ne, fn k => RealVector.sub (v, 2 * k))
      val d = RealArray.tabulate (no, fn k => RealVector.sub (v, 2 * k + 1))
      fun pred c =
        let fun lp k = if k >= no then ()
                       else (RealArray.update (d, k, RealArray.sub (d, k) + c * (RealArray.sub (s, k) + RealArray.sub (s, Int.min (k + 1, ne - 1)))); lp (k + 1))
        in lp 0 end
      fun upd c =
        let fun lp k = if k >= ne then ()
                       else (RealArray.update (s, k, RealArray.sub (s, k) + c * (RealArray.sub (d, Int.max (k - 1, 0)) + RealArray.sub (d, Int.min (k, no - 1)))); lp (k + 1))
        in lp 0 end
    in
      if no = 0 then
        {approx = Tensor.fromRealVector ([ne], RealArray.vector s), detail = Tensor.zeros TensorDtype.f64 [0]}
      else (
        pred lift97Alpha;
        upd lift97Beta;
        pred lift97Gamma;
        upd lift97Delta;
        let
          val invK = 1.0 / lift97K
          fun scS k = if k >= ne then () else (RealArray.update (s, k, RealArray.sub (s, k) * invK); scS (k + 1))
          fun scD k = if k >= no then () else (RealArray.update (d, k, RealArray.sub (d, k) * lift97K); scD (k + 1))
        in
          scS 0; scD 0;
          {approx = Tensor.fromRealVector ([ne], RealArray.vector s),
           detail = Tensor.fromRealVector ([no], RealArray.vector d)}
        end
      )
    end

  fun liftingInverse97F64 {approx : Tensor.f64, detail : Tensor.f64} : Tensor.f64 =
    let
      val ctx = "Wavelet.liftingInverse97F64"
      val (ne, no) = checkLiftingPair (ctx, approx, detail)
      val av = Tensor.toRealVector (Tensor.contiguous approx)
      val dv = Tensor.toRealVector (Tensor.contiguous detail)
      val () = checkFiniteRealVec (ctx, "approx", av)
      val () = checkFiniteRealVec (ctx, "detail", dv)
      val s = RealArray.tabulate (ne, fn k => RealVector.sub (av, k))
      val d = RealArray.tabulate (no, fn k => RealVector.sub (dv, k))
      val n = ne + no
      fun pred c =
        let fun lp k = if k >= no then ()
                       else (RealArray.update (d, k, RealArray.sub (d, k) - c * (RealArray.sub (s, k) + RealArray.sub (s, Int.min (k + 1, ne - 1)))); lp (k + 1))
        in lp 0 end
      fun upd c =
        let fun lp k = if k >= ne then ()
                       else (RealArray.update (s, k, RealArray.sub (s, k) - c * (RealArray.sub (d, Int.max (k - 1, 0)) + RealArray.sub (d, Int.min (k, no - 1)))); lp (k + 1))
        in lp 0 end
    in
      if no = 0 then Tensor.fromRealVector ([ne], RealArray.vector s)
      else
        let
          val invK = 1.0 / lift97K
          fun scS k = if k >= ne then () else (RealArray.update (s, k, RealArray.sub (s, k) * lift97K); scS (k + 1))
          fun scD k = if k >= no then () else (RealArray.update (d, k, RealArray.sub (d, k) * invK); scD (k + 1))
        in
          scS 0; scD 0;
          upd lift97Delta;
          pred lift97Gamma;
          upd lift97Beta;
          pred lift97Alpha;
          Tensor.fromRealVector ([n], RealVector.tabulate (n, fn i =>
            if i mod 2 = 0 then RealArray.sub (s, i div 2) else RealArray.sub (d, i div 2)))
        end
    end

  (* ---- 1-D & 2-D Maximal Overlap Discrete Wavelet Transform (MODWT, NAG c09da/c09ea) ---- *)

  val invSqrt2 : real = 1.0 / Math.sqrt 2.0

  fun modwtFilters (bank : filter_bank)
      : {ga : RealVector.vector, ha : RealVector.vector,
         gs : RealVector.vector, hs : RealVector.vector} =
    let
      val decLo = #decLo bank
      val decHi = #decHi bank
      val recLo = #recLo bank
      val recHi = #recHi bank
      val l = Vector.length decLo
    in
      {
        ga = RealVector.tabulate (l, fn i => Vector.sub (decLo, l - 1 - i) * invSqrt2),
        ha = RealVector.tabulate (l, fn i => Vector.sub (decHi, l - 1 - i) * invSqrt2),
        gs = RealVector.tabulate (l, fn i => Vector.sub (recLo, i) * invSqrt2),
        hs = RealVector.tabulate (l, fn i => Vector.sub (recHi, i) * invSqrt2)
      }
    end

  fun modwtDefaultLevel (n : int) : int =
    if n <= 1 then 0
    else
      let
        fun fl (m, acc) = if m < 2 then acc else fl (m div 2, acc + 1)
      in fl (n, 0) end

  fun modwtStep1dFiber (ga : RealVector.vector, ha : RealVector.vector, step : int,
                        src : RealVector.vector, srcOff : int, n : int,
                        dstV : RealArray.array, dstW : RealArray.array, dstOff : int) : unit =
    let
      val fLen = RealVector.length ga
      fun lpT t =
        if t >= n then ()
        else
          let
            fun lpL (l, sv, sw) =
              if l >= fLen then (sv, sw)
              else
                let
                  val idx = (t - step * l) mod n
                  val x = RealVector.sub (src, srcOff + idx)
                in
                  lpL (l + 1, sv + RealVector.sub (ga, l) * x, sw + RealVector.sub (ha, l) * x)
                end
            val (sv, sw) = lpL (0, 0.0, 0.0)
          in
            RealArray.update (dstV, dstOff + t, sv);
            RealArray.update (dstW, dstOff + t, sw);
            lpT (t + 1)
          end
    in lpT 0 end

  fun imodwtStep1dFiber (gs : RealVector.vector, hs : RealVector.vector, step : int,
                         srcV : RealVector.vector, vOff : int,
                         srcW : RealVector.vector, wOff : int,
                         n : int, dst : RealArray.array, dstOff : int) : unit =
    let
      val fLen = RealVector.length gs
      fun lpT t =
        if t >= n then ()
        else
          let
            fun lpL (l, acc) =
              if l >= fLen then acc
              else
                let
                  val idx = (t + step * l) mod n
                  val v = RealVector.sub (srcV, vOff + idx)
                  val w = RealVector.sub (srcW, wOff + idx)
                in
                  lpL (l + 1, acc + RealVector.sub (gs, l) * v + RealVector.sub (hs, l) * w)
                end
          in
            RealArray.update (dst, dstOff + t, lpL (0, 0.0));
            lpT (t + 1)
          end
    in lpT 0 end

  fun modwtStride (ctx : string, j : int) : int =
    if j >= 30 then
      FftError.fail (FftError.LimitExceeded, ctx, "MODWT level " ^ Int.toString (j + 1) ^ " overflows stride")
    else
      let fun p2 (k, acc) = if k <= 0 then acc else p2 (k - 1, acc * 2)
      in p2 (j, 1) end

  fun modwt1d {wavelet : family, level : int option, limits : FftError.limits} (x : Tensor.f64)
      : {cA : Tensor.f64, details : Tensor.f64 list} =
    let
      val ctx = "Wavelet.modwt1d"
      val bank = resolveBank (ctx, wavelet)
      val shp = Tensor.shape x
      val nElems = checkShapeLim (ctx, limits, shp, 1)
      val (_, outer, n) = splitLastAxis (ctx, shp)
      val () =
        if n <= 0 then FftError.fail (FftError.InvalidLength, ctx, "MODWT length must be positive")
        else ()
      val lvl = case level of SOME l => l | NONE => modwtDefaultLevel n
      val () = checkWaveletLevel (ctx, limits, lvl)
      val _ = checkElemsLim (ctx, limits,
                IntInf.* (IntInf.fromInt (lvl + 1), IntInf.fromInt nElems), 1)
      val {ga, ha, ...} = modwtFilters bank
      fun loop (j, curVec, detAcc) =
        if j >= lvl then
          {cA = Tensor.fromRealVector (shp, curVec), details = detAcc}
        else
          let
            val step = modwtStride (ctx, j)
            val dstV = RealArray.array (nElems, 0.0)
            val dstW = RealArray.array (nElems, 0.0)
            fun lpO oIdx =
              if oIdx >= outer then ()
              else (
                modwtStep1dFiber (ga, ha, step, curVec, oIdx * n, n, dstV, dstW, oIdx * n);
                lpO (oIdx + 1)
              )
            val () = lpO 0
            val vNext = RealArray.vector dstV
            val wTen = Tensor.fromRealVector (shp, RealArray.vector dstW)
          in
            loop (j + 1, vNext, wTen :: detAcc)
          end
    in
      loop (0, Tensor.toRealVector (Tensor.contiguous x), [])
    end

  fun imodwt1d {wavelet : family, limits : FftError.limits}
               {cA : Tensor.f64, details : Tensor.f64 list} : Tensor.f64 =
    let
      val ctx = "Wavelet.imodwt1d"
      val bank = resolveBank (ctx, wavelet)
      val lvl = List.length details
      val () = checkWaveletLevel (ctx, limits, lvl)
      val shp = Tensor.shape cA
      val nElems = checkShapeLim (ctx, limits, shp, 1)
      val (_, outer, n) = splitLastAxis (ctx, shp)
      val () =
        if n <= 0 then FftError.fail (FftError.InvalidLength, ctx, "IMODWT length must be positive")
        else List.app (fn w =>
          if Tensor.shape w <> shp then
            FftError.fail (FftError.ShapeMismatch, ctx, "all MODWT subbands must share shape")
          else ()) details
      val {gs, hs, ...} = modwtFilters bank
      val dst = RealArray.array (nElems, 0.0)
      fun loop (j, curV, rem) =
        case rem of
          [] => Tensor.fromRealVector (shp, curV)
        | wTen :: rest =>
            let
              val step = modwtStride (ctx, j)
              val wVec = Tensor.toRealVector (Tensor.contiguous wTen)
              fun lpO oIdx =
                if oIdx >= outer then ()
                else (
                  imodwtStep1dFiber (gs, hs, step, curV, oIdx * n, wVec, oIdx * n, n, dst, oIdx * n);
                  lpO (oIdx + 1)
                )
              val () = lpO 0
            in
              loop (j - 1, RealArray.vector dst, rest)
            end
    in
      loop (lvl - 1, Tensor.toRealVector (Tensor.contiguous cA), details)
    end

  fun modwt2d {wavelet : family, level : int option, limits : FftError.limits} (x : Tensor.f64)
      : {cA : Tensor.f64, details : detail2 list} =
    let
      val ctx = "Wavelet.modwt2d"
      val bank = resolveBank (ctx, wavelet)
      val shp = Tensor.shape x
      val nElems = checkShapeLim (ctx, limits, shp, 1)
      val (_, outer, rows, cols) = splitLast2Axes (ctx, shp)
      val () =
        if rows <= 0 orelse cols <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "2-D MODWT dimensions must be positive")
        else ()
      val lvl = case level of SOME l => l | NONE => modwtDefaultLevel (Int.min (rows, cols))
      val () = checkWaveletLevel (ctx, limits, lvl)
      val _ = checkElemsLim (ctx, limits,
                IntInf.* (IntInf.fromInt (3 * lvl + 1), IntInf.fromInt nElems), 1)
      val {ga, ha, ...} = modwtFilters bank
      val plane = rows * cols
      val rowV = RealArray.array (plane, 0.0)
      val rowW = RealArray.array (plane, 0.0)
      val colSrc = RealArray.array (rows, 0.0)
      val colLo = RealArray.array (rows, 0.0)
      val colHi = RealArray.array (rows, 0.0)
      fun gatherCol (v, c, r) =
        if r >= rows then ()
        else (RealArray.update (colSrc, r, RealVector.sub (v, r * cols + c)); gatherCol (v, c, r + 1))
      fun scatterCol (srcArr, dstArr, off, c, r) =
        if r >= rows then ()
        else (RealArray.update (dstArr, off + r * cols + c, RealArray.sub (srcArr, r));
              scatterCol (srcArr, dstArr, off, c, r + 1))
      fun loop (j, curVec, detAcc) =
        if j >= lvl then {cA = Tensor.fromRealVector (shp, curVec), details = detAcc}
        else
          let
            val step = modwtStride (ctx, j)
            val dstA = RealArray.array (nElems, 0.0)
            val dstH = RealArray.array (nElems, 0.0)
            val dstV = RealArray.array (nElems, 0.0)
            val dstD = RealArray.array (nElems, 0.0)
            fun lpO oIdx =
              if oIdx >= outer then ()
              else
                let
                  val off = oIdx * plane
                  fun lpR r =
                    if r >= rows then ()
                    else (
                      modwtStep1dFiber (ga, ha, step, curVec, off + r * cols, cols, rowV, rowW, r * cols);
                      lpR (r + 1)
                    )
                  val () = lpR 0
                  val rVV = RealArray.vector rowV
                  val rWV = RealArray.vector rowW
                  fun lpC c =
                    if c >= cols then ()
                    else (
                      gatherCol (rVV, c, 0);
                      modwtStep1dFiber (ga, ha, step, RealArray.vector colSrc, 0, rows, colLo, colHi, 0);
                      scatterCol (colLo, dstA, off, c, 0);
                      scatterCol (colHi, dstH, off, c, 0);
                      gatherCol (rWV, c, 0);
                      modwtStep1dFiber (ga, ha, step, RealArray.vector colSrc, 0, rows, colLo, colHi, 0);
                      scatterCol (colLo, dstV, off, c, 0);
                      scatterCol (colHi, dstD, off, c, 0);
                      lpC (c + 1)
                    )
                in lpC 0; lpO (oIdx + 1) end
            val () = lpO 0
            val nextA = RealArray.vector dstA
            val det : detail2 = {
              cH = Tensor.fromRealVector (shp, RealArray.vector dstH),
              cV = Tensor.fromRealVector (shp, RealArray.vector dstV),
              cD = Tensor.fromRealVector (shp, RealArray.vector dstD)
            }
          in
            loop (j + 1, nextA, det :: detAcc)
          end
    in
      loop (0, Tensor.toRealVector (Tensor.contiguous x), [])
    end

  fun imodwt2d {wavelet : family, limits : FftError.limits}
               {cA : Tensor.f64, details : detail2 list} : Tensor.f64 =
    let
      val ctx = "Wavelet.imodwt2d"
      val bank = resolveBank (ctx, wavelet)
      val lvl = List.length details
      val () = checkWaveletLevel (ctx, limits, lvl)
      val shp = Tensor.shape cA
      val nElems = checkShapeLim (ctx, limits, shp, 1)
      val (_, outer, rows, cols) = splitLast2Axes (ctx, shp)
      val () =
        if rows <= 0 orelse cols <= 0 then
          FftError.fail (FftError.InvalidLength, ctx, "2-D IMODWT dimensions must be positive")
        else List.app (fn {cH, cV, cD} =>
          if Tensor.shape cH <> shp orelse Tensor.shape cV <> shp orelse Tensor.shape cD <> shp then
            FftError.fail (FftError.ShapeMismatch, ctx, "all 2-D MODWT subbands must share shape")
          else ()) details
      val {gs, hs, ...} = modwtFilters bank
      val plane = rows * cols
      val rowV = RealArray.array (plane, 0.0)
      val rowW = RealArray.array (plane, 0.0)
      val colV = RealArray.array (rows, 0.0)
      val colW = RealArray.array (rows, 0.0)
      val colOut = RealArray.array (rows, 0.0)
      val dst = RealArray.array (nElems, 0.0)
      fun gatherCol (v, off, arr, c, r) =
        if r >= rows then ()
        else (RealArray.update (arr, r, RealVector.sub (v, off + r * cols + c)); gatherCol (v, off, arr, c, r + 1))
      fun scatterCol (dstArr, c, r) =
        if r >= rows then ()
        else (RealArray.update (dstArr, r * cols + c, RealArray.sub (colOut, r)); scatterCol (dstArr, c, r + 1))
      fun loop (j, curA, rem) =
        case rem of
          [] => Tensor.fromRealVector (shp, curA)
        | {cH, cV, cD} :: rest =>
            let
              val step = modwtStride (ctx, j)
              val vH = Tensor.toRealVector (Tensor.contiguous cH)
              val vV = Tensor.toRealVector (Tensor.contiguous cV)
              val vD = Tensor.toRealVector (Tensor.contiguous cD)
              fun lpO oIdx =
                if oIdx >= outer then ()
                else
                  let
                    val off = oIdx * plane
                    fun lpC c =
                      if c >= cols then ()
                      else (
                        gatherCol (curA, off, colV, c, 0);
                        gatherCol (vH, off, colW, c, 0);
                        imodwtStep1dFiber (gs, hs, step, RealArray.vector colV, 0,
                                           RealArray.vector colW, 0, rows, colOut, 0);
                        scatterCol (rowV, c, 0);
                        gatherCol (vV, off, colV, c, 0);
                        gatherCol (vD, off, colW, c, 0);
                        imodwtStep1dFiber (gs, hs, step, RealArray.vector colV, 0,
                                           RealArray.vector colW, 0, rows, colOut, 0);
                        scatterCol (rowW, c, 0);
                        lpC (c + 1)
                      )
                    val () = lpC 0
                    val rVV = RealArray.vector rowV
                    val rWV = RealArray.vector rowW
                    fun lpR r =
                      if r >= rows then ()
                      else (
                        imodwtStep1dFiber (gs, hs, step, rVV, r * cols, rWV, r * cols, cols, dst, off + r * cols);
                        lpR (r + 1)
                      )
                  in lpR 0; lpO (oIdx + 1) end
              val () = lpO 0
            in
              loop (j - 1, RealArray.vector dst, rest)
            end
    in
      loop (lvl - 1, Tensor.toRealVector (Tensor.contiguous cA), details)
    end
end
