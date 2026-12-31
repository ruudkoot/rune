(* Compensated and exact-rounding extended-precision summation and inner
   products via Knuth TwoSum, Veltkamp-Dekker TwoProd, Ogita-Rump-Oishi
   Sum2/SumK/Dot2/DotK, and Shewchuk Grow-Expansion exact rounding. *)

(* Implements: DOT_ACC *)
structure DotAcc :> DOT_ACC =
struct
  (* ---- Error-free scalar transformations ---- *)

  fun twoSum (a : real, b : real) : real * real =
    let
      val s = a + b
      val bVirt = s - a
      val aVirt = s - bVirt
      val bRound = b - bVirt
      val aRound = a - aVirt
    in
      (s, aRound + bRound)
    end

  (* Veltkamp-Dekker binary64 splitting constant 2^27 + 1. *)
  val splitFactor : real = 134217729.0
  val splitHi : real = Real.fromManExp {man = 1.0, exp = 995}
  val splitLo : real = Real.fromManExp {man = 1.0, exp = ~969}

  fun split (x : real) : real * real =
    let
      val c = splitFactor * x
      val hi = c - (c - x)
    in
      (hi, x - hi)
    end

  fun twoProd (a : real, b : real) : real * real =
    if not (Real.isFinite a) orelse not (Real.isFinite b) then
      (a * b, 0.0)
    else if Real.== (a, 0.0) orelse Real.== (b, 0.0) then
      (a * b, 0.0)
    else
      let
        val p = a * b
      in
        if not (Real.isFinite p) then
          (p, 0.0)
        else
          let
            val aa = Real.abs a
            val ab = Real.abs b
          in
            if aa > splitHi orelse ab > splitHi orelse aa < splitLo orelse ab < splitLo then
              let
                val {man = ma, exp = ea} = Real.toManExp a
                val {man = mb, exp = eb} = Real.toManExp b
                val ps = ma * mb
                val (aHi, aLo) = split ma
                val (bHi, bLo) = split mb
                val es = ((aHi * bHi - ps) + aHi * bLo + aLo * bHi) + aLo * bLo
                val eExp = ea + eb
                val pOut = Real.fromManExp {man = ps, exp = eExp}
              in
                if not (Real.isFinite pOut) orelse Real.== (pOut, 0.0) then
                  (pOut, 0.0)
                else if Real.isNormal pOut then
                  (pOut, Real.fromManExp {man = es, exp = eExp})
                else
                  let
                    val pBack = Real.fromManExp {man = pOut, exp = ~eExp}
                    val diff = (ps - pBack) + es
                  in
                    (pOut, Real.fromManExp {man = diff, exp = eExp})
                  end
              end
            else
              let
                val (aHi, aLo) = split a
                val (bHi, bLo) = split b
                val e = ((aHi * bHi - p) + aHi * bLo + aLo * bHi) + aLo * bLo
              in
                (p, e)
              end
          end
      end

  (* ---- Ogita-Rump-Oishi Sum2 and SumK ---- *)

  fun plainSum (xs : RealVector.vector) : real =
    let
      val n = RealVector.length xs
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealVector.sub (xs, i))
    in
      loop (0, 0.0)
    end

  fun sum2 (xs : RealVector.vector) : real =
    let
      val n = RealVector.length xs
    in
      if n = 0 then 0.0
      else if n = 1 then RealVector.sub (xs, 0)
      else
        let
          fun loop (i, p, s) =
            if i >= n then
              let val r = p + s
              in if Real.isFinite r then r else plainSum xs end
            else
              let
                val x = RealVector.sub (xs, i)
                val (p', q) = twoSum (p, x)
              in
                if Real.isFinite p' andalso Real.isFinite q then
                  loop (i + 1, p', s + q)
                else
                  plainSum xs
              end
          val x0 = RealVector.sub (xs, 0)
        in
          if Real.isFinite x0 then loop (1, x0, 0.0) else plainSum xs
        end
    end

  (* Ogita-Rump-Oishi VecSum in-place pass + K-fold reduction on a RealArray. *)
  fun sumKInPlace (k : int, arr : RealArray.array, n : int) : real option =
    if n = 0 then SOME 0.0
    else if n = 1 then SOME (RealArray.sub (arr, 0))
    else
      let
        fun vecSumPass i =
          if i >= n then true
          else
            let
              val (s, e) = twoSum (RealArray.sub (arr, i), RealArray.sub (arr, i - 1))
            in
              if Real.isFinite s andalso Real.isFinite e then
                (RealArray.update (arr, i, s);
                 RealArray.update (arr, i - 1, e);
                 vecSumPass (i + 1))
              else
                false
            end
        fun passes r =
          if r <= 0 then true
          else if vecSumPass 1 then passes (r - 1)
          else false
      in
        if passes (k - 1) then
          let
            fun sumTail (i, acc) =
              if i >= n - 1 then acc + RealArray.sub (arr, n - 1)
              else sumTail (i + 1, acc + RealArray.sub (arr, i))
            val res = sumTail (0, 0.0)
          in
            if Real.isFinite res then SOME res else NONE
          end
        else
          NONE
      end

  fun sumK (k : int, xs : RealVector.vector) : real =
    if k < 1 then
      MathError.raiseError (MathError.Domain, "DotAcc.sumK", "k must be >= 1")
    else
      let
        val n = RealVector.length xs
      in
        if n = 0 then 0.0
        else if k = 1 then plainSum xs
        else if k = 2 then sum2 xs
        else if not (RealVector.all Real.isFinite xs) then plainSum xs
        else
          let
            val arr = RealArray.tabulate (n, fn i => RealVector.sub (xs, i))
          in
            case sumKInPlace (k, arr, n) of
              SOME r => r
            | NONE => plainSum xs
          end
      end

  (* ---- Shewchuk Grow-Expansion with exact round-to-nearest-even reduction ---- *)

  val scaleCutoff : real = Real.fromManExp {man = 1.0, exp = 512}
  val hiOverflowBound : real = Real.fromManExp {man = 1.0, exp = 513}
  val hiMergeBound : real = Real.fromManExp {man = 1.0, exp = 510}

  (* Local mutable expansion buffer; a binary64 non-overlapping expansion has
     at most ~40 entries, and resizes automatically if ever needed. *)
  type exp_acc = {buf : RealArray.array ref, len : int ref}

  fun newExpAcc () : exp_acc =
    {buf = ref (RealArray.array (64, 0.0)), len = ref 0}

  fun ensureCap ({buf, ...} : exp_acc, need : int) : RealArray.array =
    let
      val a = !buf
      val cap = RealArray.length a
    in
      if need <= cap then a
      else
        let
          val nextCap = Int.max (need, 2 * cap)
          val a' = RealArray.tabulate (nextCap, fn i =>
            if i < cap then RealArray.sub (a, i) else 0.0)
        in
          buf := a';
          a'
        end
    end

  (* Grow expansion by a finite x. Returns false if an intermediate sum overflows. *)
  fun expGrow (acc as {buf, len} : exp_acc, xInit : real) : bool =
    if Real.== (xInit, 0.0) then true
    else
      let
        val n = !len
        val a = ensureCap (acc, n + 1)
        fun loop (j, outIdx, x) =
          if j >= n then
            if not (Real.isFinite x) then false
            else if Real.== (x, 0.0) then
              (len := outIdx; true)
            else
              (RealArray.update (a, outIdx, x);
               len := outIdx + 1;
               true)
          else
            let
              val y = RealArray.sub (a, j)
              val (x', y') = if Real.abs x < Real.abs y then (y, x) else (x, y)
              val (hi, lo) = twoSum (x', y')
            in
              if not (Real.isFinite hi) then false
              else if Real.== (lo, 0.0) then
                loop (j + 1, outIdx, hi)
              else
                (RealArray.update (a, outIdx, lo);
                 loop (j + 1, outIdx + 1, hi))
            end
      in
        loop (0, 0, xInit)
      end

  (* Correctly rounded binary64 reduction of a non-overlapping Shewchuk expansion
     (Mark Dickinson / CPython fsum finalization with exact half-ulp tie-breaking). *)
  fun expFinalize ({buf, len} : exp_acc) : real =
    let
      val n0 = !len
      val a = !buf
    in
      if n0 = 0 then 0.0
      else
        let
          fun topDown (n, hi) =
            if n <= 0 then hi
            else
              let
                val y = RealArray.sub (a, n - 1)
                val (hi', lo) = twoSum (hi, y)
                val n' = n - 1
              in
                if Real.== (lo, 0.0) then
                  topDown (n', hi')
                else
                  if n' > 0 then
                    let
                      val prev = RealArray.sub (a, n' - 1)
                      val sameSign =
                        (lo < 0.0 andalso prev < 0.0)
                        orelse (lo > 0.0 andalso prev > 0.0)
                    in
                      if sameSign then
                        let
                          val y2 = 2.0 * lo
                          val x2 = hi' + y2
                        in
                          if Real.== (y2, x2 - hi') then x2 else hi'
                        end
                      else
                        hi'
                    end
                  else
                    hi'
              end
        in
          topDown (n0 - 1, RealArray.sub (a, n0 - 1))
        end
    end

  (* Two-scale overflow-proof Shewchuk exact sum over a finite stream generator
     `feed : (real -> unit) -> unit`. Never spuriously overflows intermediate sums. *)
  fun exactSumScaled (feed : (real -> unit) -> unit) : real =
    let
      val hiAcc = newExpAcc ()
      val loAcc = newExpAcc ()
      val () =
        feed (fn x =>
          if Real.== (x, 0.0) then ()
          else if Real.abs x >= scaleCutoff then
            ignore (expGrow (hiAcc, Real.fromManExp {man = x, exp = ~512}))
          else
            ignore (expGrow (loAcc, x)))
      val hiLen = !(#len hiAcc)
    in
      if hiLen = 0 then
        expFinalize loAcc
      else
        let
          val hiTop = RealArray.sub (!(#buf hiAcc), hiLen - 1)
        in
          if Real.abs hiTop >= hiOverflowBound then
            if hiTop > 0.0 then Real.posInf else Real.negInf
          else if Real.abs hiTop < hiMergeBound then
            let
              val hiBuf = !(#buf hiAcc)
              fun mergeHi i =
                if i >= hiLen then ()
                else
                  (ignore (expGrow (loAcc, Real.fromManExp {man = RealArray.sub (hiBuf, i), exp = 512}));
                   mergeHi (i + 1))
            in
              mergeHi 0;
              expFinalize loAcc
            end
          else
            let
              val loLen = !(#len loAcc)
              val loBuf = !(#buf loAcc)
              val underflowSign = ref 0
              fun mergeLo i =
                if i >= loLen then ()
                else
                  let
                    val v = RealArray.sub (loBuf, i)
                    val vs = Real.fromManExp {man = v, exp = ~512}
                  in
                    if Real.== (vs, 0.0) then
                      underflowSign := (if v > 0.0 then 1 else ~1)
                    else
                      ignore (expGrow (hiAcc, vs));
                    mergeLo (i + 1)
                  end
              val () = mergeLo 0
              val () =
                if !underflowSign > 0 then
                  ignore (expGrow (hiAcc, Real.fromManExp {man = 1.0, exp = ~1070}))
                else if !underflowSign < 0 then
                  ignore (expGrow (hiAcc, Real.fromManExp {man = ~1.0, exp = ~1070}))
                else ()
              val resScaled = expFinalize hiAcc
            in
              Real.fromManExp {man = resScaled, exp = 512}
            end
        end
    end

  fun sumExact (xs : RealVector.vector) : real =
    let
      val n = RealVector.length xs
    in
      if n = 0 then 0.0
      else if not (RealVector.all Real.isFinite xs) then plainSum xs
      else
        let
          val acc = newExpAcc ()
          fun loop i =
            if i >= n then true
            else if expGrow (acc, RealVector.sub (xs, i)) then loop (i + 1)
            else false
        in
          if loop 0 then
            expFinalize acc
          else
            exactSumScaled (fn emit =>
              let
                fun lp i =
                  if i >= n then ()
                  else (emit (RealVector.sub (xs, i)); lp (i + 1))
              in
                lp 0
              end)
        end
    end

  (* ---- Real inner products: dot2, dotAdd2, dotK, dotExact ---- *)

  fun plainDot (init : real, xs : RealVector.vector, ys : RealVector.vector) : real =
    let
      val n = RealVector.length xs
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealVector.sub (xs, i) * RealVector.sub (ys, i))
    in
      loop (0, init)
    end

  fun checkSameLen (whereName : string, nx : int, ny : int) : unit =
    if nx <> ny then
      MathError.raiseError (MathError.DimensionMismatch, whereName,
        "vector lengths must match")
    else ()

  fun dotAdd2 (init : real, xs : RealVector.vector, ys : RealVector.vector) : real =
    let
      val n = RealVector.length xs
      val () = checkSameLen ("DotAcc.dotAdd2", n, RealVector.length ys)
    in
      if n = 0 then init
      else if not (Real.isFinite init) then plainDot (init, xs, ys)
      else
        let
          fun loop (i, p, s) =
            if i >= n then
              let val r = p + s
              in if Real.isFinite r then r else plainDot (init, xs, ys) end
            else
              let
                val (h, r) = twoProd (RealVector.sub (xs, i), RealVector.sub (ys, i))
                val (p', q) = twoSum (p, h)
              in
                if Real.isFinite p' andalso Real.isFinite q andalso Real.isFinite r then
                  loop (i + 1, p', s + (q + r))
                else
                  plainDot (init, xs, ys)
              end
        in
          loop (0, init, 0.0)
        end
    end

  fun dot2 (xs : RealVector.vector, ys : RealVector.vector) : real =
    let
      val n = RealVector.length xs
      val () = checkSameLen ("DotAcc.dot2", n, RealVector.length ys)
    in
      if n = 0 then 0.0
      else
        let
          val (p0, s0) = twoProd (RealVector.sub (xs, 0), RealVector.sub (ys, 0))
          fun loop (i, p, s) =
            if i >= n then
              let val r = p + s
              in if Real.isFinite r then r else plainDot (0.0, xs, ys) end
            else
              let
                val (h, r) = twoProd (RealVector.sub (xs, i), RealVector.sub (ys, i))
                val (p', q) = twoSum (p, h)
              in
                if Real.isFinite p' andalso Real.isFinite q andalso Real.isFinite r then
                  loop (i + 1, p', s + (q + r))
                else
                  plainDot (0.0, xs, ys)
              end
        in
          if Real.isFinite p0 andalso Real.isFinite s0 then
            loop (1, p0, s0)
          else
            plainDot (0.0, xs, ys)
        end
    end

  fun dotK (k : int, xs : RealVector.vector, ys : RealVector.vector) : real =
    let
      val n = RealVector.length xs
      val () =
        if k < 1 then
          MathError.raiseError (MathError.Domain, "DotAcc.dotK", "k must be >= 1")
        else checkSameLen ("DotAcc.dotK", n, RealVector.length ys)
    in
      if n = 0 then 0.0
      else if k = 1 then plainDot (0.0, xs, ys)
      else if k = 2 then dot2 (xs, ys)
      else if not (RealVector.all Real.isFinite xs) orelse not (RealVector.all Real.isFinite ys) then
        plainDot (0.0, xs, ys)
      else
        let
          val m = 2 * n
          val rArr = RealArray.array (m, 0.0)
          val (p0, e0) = twoProd (RealVector.sub (xs, 0), RealVector.sub (ys, 0))
          val () = RealArray.update (rArr, 0, e0)
          fun build (i, p) =
            if i >= n then
              (RealArray.update (rArr, m - 1, p); Real.isFinite p)
            else
              let
                val (h, ri) = twoProd (RealVector.sub (xs, i), RealVector.sub (ys, i))
                val (p', qi) = twoSum (p, h)
              in
                if Real.isFinite p' andalso Real.isFinite qi andalso Real.isFinite ri then
                  (RealArray.update (rArr, i, ri);
                   RealArray.update (rArr, n - 1 + i, qi);
                   build (i + 1, p'))
                else
                  false
              end
        in
          if Real.isFinite p0 andalso Real.isFinite e0 andalso build (1, p0) then
            case sumKInPlace (k - 1, rArr, m) of
              SOME r => r
            | NONE => plainDot (0.0, xs, ys)
          else
            plainDot (0.0, xs, ys)
        end
    end

  fun dotExact (xs : RealVector.vector, ys : RealVector.vector) : real =
    let
      val n = RealVector.length xs
      val () = checkSameLen ("DotAcc.dotExact", n, RealVector.length ys)
    in
      if n = 0 then 0.0
      else if not (RealVector.all Real.isFinite xs) orelse not (RealVector.all Real.isFinite ys) then
        plainDot (0.0, xs, ys)
      else
        let
          val acc = newExpAcc ()
          val prodOverflow = ref false
          fun loop i =
            if i >= n then true
            else
              let
                val (h, r) = twoProd (RealVector.sub (xs, i), RealVector.sub (ys, i))
              in
                if not (Real.isFinite h) orelse not (Real.isFinite r) then
                  (prodOverflow := true; false)
                else if expGrow (acc, h) andalso expGrow (acc, r) then
                  loop (i + 1)
                else
                  false
              end
        in
          if loop 0 then
            expFinalize acc
          else if !prodOverflow then
            plainDot (0.0, xs, ys)
          else
            exactSumScaled (fn emit =>
              let
                fun lp i =
                  if i >= n then ()
                  else
                    let val (h, r) = twoProd (RealVector.sub (xs, i), RealVector.sub (ys, i))
                    in emit h; emit r; lp (i + 1) end
              in
                lp 0
              end)
        end
    end

  (* ---- Complex summation and inner products (X03) ---- *)

  fun complexSum2 (zs : Complex.t vector) : Complex.t =
    let
      val n = Vector.length zs
      val reVec = RealVector.tabulate (n, fn i => #re (Vector.sub (zs, i)))
      val imVec = RealVector.tabulate (n, fn i => #im (Vector.sub (zs, i)))
    in
      {re = sum2 reVec, im = sum2 imVec}
    end

  fun plainComplexDot (conjFirst : bool, zs : Complex.t vector, ws : Complex.t vector) : Complex.t =
    let
      val n = Vector.length zs
      fun loop (i, accRe, accIm) =
        if i >= n then {re = accRe, im = accIm}
        else
          let
            val z0 = Vector.sub (zs, i)
            val z = if conjFirst then Complex.conj z0 else z0
            val w = Vector.sub (ws, i)
            val prod = Complex.mul (z, w)
          in
            loop (i + 1, accRe + #re prod, accIm + #im prod)
          end
    in
      loop (0, 0.0, 0.0)
    end

  fun complexDot2Impl (whereName : string, conjFirst : bool,
                       zs : Complex.t vector, ws : Complex.t vector) : Complex.t =
    let
      val n = Vector.length zs
      val () = checkSameLen (whereName, n, Vector.length ws)
    in
      if n = 0 then Complex.zero
      else
        let
          fun loop (i, pRe, sRe, pIm, sIm) =
            if i >= n then
              let
                val re = pRe + sRe
                val im = pIm + sIm
              in
                if Real.isFinite re andalso Real.isFinite im then {re = re, im = im}
                else plainComplexDot (conjFirst, zs, ws)
              end
            else
              let
                val {re = a, im = b0} = Vector.sub (zs, i)
                val b = if conjFirst then ~b0 else b0
                val {re = c, im = d} = Vector.sub (ws, i)
                val (h1, r1) = twoProd (a, c)
                val (h2, r2) = twoProd (~b, d)
                val (h3, r3) = twoProd (a, d)
                val (h4, r4) = twoProd (b, c)
                val (pRe1, q1) = twoSum (pRe, h1)
                val (pRe2, q2) = twoSum (pRe1, h2)
                val (pIm1, q3) = twoSum (pIm, h3)
                val (pIm2, q4) = twoSum (pIm1, h4)
              in
                if Real.isFinite pRe2 andalso Real.isFinite q1 andalso Real.isFinite q2
                   andalso Real.isFinite r1 andalso Real.isFinite r2
                   andalso Real.isFinite pIm2 andalso Real.isFinite q3 andalso Real.isFinite q4
                   andalso Real.isFinite r3 andalso Real.isFinite r4 then
                  loop (i + 1, pRe2, sRe + (q1 + r1) + (q2 + r2),
                        pIm2, sIm + (q3 + r3) + (q4 + r4))
                else
                  plainComplexDot (conjFirst, zs, ws)
              end
        in
          loop (0, 0.0, 0.0, 0.0, 0.0)
        end
    end

  fun complexDot2 (zs, ws) =
    complexDot2Impl ("DotAcc.complexDot2", false, zs, ws)

  fun complexDotConj2 (zs, ws) =
    complexDot2Impl ("DotAcc.complexDotConj2", true, zs, ws)

  fun complexDotExact (zs : Complex.t vector, ws : Complex.t vector) : Complex.t =
    let
      val n = Vector.length zs
      val () = checkSameLen ("DotAcc.complexDotExact", n, Vector.length ws)
    in
      if n = 0 then Complex.zero
      else
        let
          val allFin =
            Vector.all Complex.isFinite zs andalso Vector.all Complex.isFinite ws
        in
          if not allFin then
            plainComplexDot (false, zs, ws)
          else
            let
              val reAcc = newExpAcc ()
              val imAcc = newExpAcc ()
              val prodOverflow = ref false
              fun loop i =
                if i >= n then true
                else
                  let
                    val {re = a, im = b} = Vector.sub (zs, i)
                    val {re = c, im = d} = Vector.sub (ws, i)
                    val (h1, r1) = twoProd (a, c)
                    val (h2, r2) = twoProd (~b, d)
                    val (h3, r3) = twoProd (a, d)
                    val (h4, r4) = twoProd (b, c)
                  in
                    if not (Real.isFinite h1) orelse not (Real.isFinite r1)
                       orelse not (Real.isFinite h2) orelse not (Real.isFinite r2)
                       orelse not (Real.isFinite h3) orelse not (Real.isFinite r3)
                       orelse not (Real.isFinite h4) orelse not (Real.isFinite r4) then
                      (prodOverflow := true; false)
                    else if expGrow (reAcc, h1) andalso expGrow (reAcc, r1)
                            andalso expGrow (reAcc, h2) andalso expGrow (reAcc, r2)
                            andalso expGrow (imAcc, h3) andalso expGrow (imAcc, r3)
                            andalso expGrow (imAcc, h4) andalso expGrow (imAcc, r4) then
                      loop (i + 1)
                    else
                      false
                  end
            in
              if loop 0 then
                {re = expFinalize reAcc, im = expFinalize imAcc}
              else if !prodOverflow then
                plainComplexDot (false, zs, ws)
              else
                let
                  val re = exactSumScaled (fn emit =>
                    let
                      fun lp i =
                        if i >= n then ()
                        else
                          let
                            val {re = a, im = b} = Vector.sub (zs, i)
                            val {re = c, im = d} = Vector.sub (ws, i)
                            val (h1, r1) = twoProd (a, c)
                            val (h2, r2) = twoProd (~b, d)
                          in
                            emit h1; emit r1; emit h2; emit r2; lp (i + 1)
                          end
                    in lp 0 end)
                  val im = exactSumScaled (fn emit =>
                    let
                      fun lp i =
                        if i >= n then ()
                        else
                          let
                            val {re = a, im = b} = Vector.sub (zs, i)
                            val {re = c, im = d} = Vector.sub (ws, i)
                            val (h3, r3) = twoProd (a, d)
                            val (h4, r4) = twoProd (b, c)
                          in
                            emit h3; emit r3; emit h4; emit r4; lp (i + 1)
                          end
                    in lp 0 end)
                in
                  {re = re, im = im}
                end
            end
        end
    end
end
