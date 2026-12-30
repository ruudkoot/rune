(* Pure immutable thunk-backed univariate and multivariate lazy formal power
   series streams over any `RingCtx` or `FieldCtx` with ZERO `ref` caches.

   Implements: LAZY_SERIES_CTX *)

structure LazySeries :> LAZY_SERIES_CTX =
struct
  (* Univariate lazy series: given degree `d >= 0`, returns exact length-(d+1) prefix #[c_0, ..., c_d]. *)
  datatype 'a user = USer of int -> 'a vector

  (* Multivariate lazy series: given total degree `d >= 0`, returns exact MPoly truncation of total deg <= d. *)
  datatype 'a mser = MSer of {
    spec : MPoly.ring_spec,
    trunc : int -> 'a MPoly.mpoly
  }

  fun evalU (USer f) (d : int) : 'a vector =
    if d < 0 then
      MathError.raiseError (MathError.Domain, "LazySeries", "degree must be >= 0")
    else f d

  fun monoDeg (m : MPoly.mono) : int =
    Vector.foldl (fn (e, s) => e + s) 0 m

  fun equalMono (a : MPoly.mono, b : MPoly.mono) : bool =
    let
      val n = Vector.length a
      fun go i = i >= n orelse (Vector.sub (a, i) = Vector.sub (b, i) andalso go (i + 1))
    in
      n = Vector.length b andalso go 0
    end

  fun equalSpec (s1 : MPoly.ring_spec, s2 : MPoly.ring_spec) : bool =
    let
      val v1 = #vars s1
      val v2 = #vars s2
      val n = Vector.length v1
      fun go i = i >= n orelse (Vector.sub (v1, i) = Vector.sub (v2, i) andalso go (i + 1))
    in
      n = Vector.length v2 andalso go 0
    end

  fun requireSameSpec (oper : string, s1 : MPoly.ring_spec, s2 : MPoly.ring_spec) : unit =
    if equalSpec (s1, s2) then ()
    else MathError.raiseError (MathError.RingMismatch, "LazySeries." ^ oper,
      "multivariate lazy series have different variable specs")

  (* ---- Univariate lazy power series ---- *)

  fun uZero (r : 'a RingCtx.ring_ctx) : 'a user =
    USer (fn d => Vector.tabulate (d + 1, fn _ => #zero r))

  fun uOne (r : 'a RingCtx.ring_ctx) : 'a user =
    USer (fn d => Vector.tabulate (d + 1, fn i => if i = 0 then #one r else #zero r))

  fun uConst (r : 'a RingCtx.ring_ctx) (c : 'a) : 'a user =
    USer (fn d => Vector.tabulate (d + 1, fn i => if i = 0 then c else #zero r))

  fun uVar (r : 'a RingCtx.ring_ctx) : 'a user =
    USer (fn d => Vector.tabulate (d + 1, fn i => if i = 1 then #one r else #zero r))

  fun uFromPoly (r : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly) : 'a user =
    let val len = Vector.length p in
      USer (fn d => Vector.tabulate (d + 1, fn i => if i < len then Vector.sub (p, i) else #zero r))
    end

  fun uFromFn (f : int -> 'a) : 'a user =
    USer (fn d => Vector.tabulate (d + 1, f))

  fun uCoeff (s : 'a user, k : int) : 'a =
    if k < 0 then
      MathError.raiseError (MathError.Domain, "LazySeries.uCoeff", "index must be >= 0")
    else
      Vector.sub (evalU s k, k)

  fun uTruncate (r : 'a RingCtx.ring_ctx) (s : 'a user, deg : int) : 'a PolyCtx.poly =
    PolyCtx.normalize r (evalU s deg)

  fun uToPowerSeries (r : 'a RingCtx.ring_ctx) (s : 'a user, prec : int) : 'a PowerSeries.ser =
    if prec < 0 then
      MathError.raiseError (MathError.Domain, "LazySeries.uToPowerSeries", "precision must be >= 0")
    else if prec = 0 then PowerSeries.zero 0
    else PowerSeries.fromCoeffs r {valuation = 0, coeffs = evalU s (prec - 1)}

  fun uAdd (r : 'a RingCtx.ring_ctx) (a : 'a user, b : 'a user) : 'a user =
    USer (fn d =>
      let
        val va = evalU a d
        val vb = evalU b d
      in
        Vector.tabulate (d + 1, fn i => #add r (Vector.sub (va, i), Vector.sub (vb, i)))
      end)

  fun uSub (r : 'a RingCtx.ring_ctx) (a : 'a user, b : 'a user) : 'a user =
    USer (fn d =>
      let
        val va = evalU a d
        val vb = evalU b d
      in
        Vector.tabulate (d + 1, fn i => #sub r (Vector.sub (va, i), Vector.sub (vb, i)))
      end)

  fun uNeg (r : 'a RingCtx.ring_ctx) (a : 'a user) : 'a user =
    USer (fn d => Vector.map (#neg r) (evalU a d))

  fun uScale (r : 'a RingCtx.ring_ctx) (c : 'a, a : 'a user) : 'a user =
    USer (fn d => Vector.map (fn x => #mul r (c, x)) (evalU a d))

  fun uMul (r : 'a RingCtx.ring_ctx) (a : 'a user, b : 'a user) : 'a user =
    USer (fn d =>
      let
        val va = evalU a d
        val vb = evalU b d
        val arr = Array.array (d + 1, #zero r)
        fun outer i =
          if i > d then ()
          else
            let
              val ai = Vector.sub (va, i)
              fun inner j =
                if i + j > d then ()
                else
                  (Array.update (arr, i + j, #add r (Array.sub (arr, i + j), #mul r (ai, Vector.sub (vb, j))));
                   inner (j + 1))
            in
              if #isZero r ai then outer (i + 1)
              else (inner 0; outer (i + 1))
            end
        val () = outer 0
      in
        Array.vector arr
      end)

  fun uPow (r : 'a RingCtx.ring_ctx) (a : 'a user, n : int) : 'a user =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "LazySeries.uPow", "negative exponent")
    else if n = 0 then uOne r
    else if n = 1 then a
    else
      USer (fn d =>
        let
          fun mulVec (x : 'a vector, y : 'a vector) : 'a vector =
            let
              val arr = Array.array (d + 1, #zero r)
              fun outer i =
                if i > d then ()
                else
                  let
                    val xi = Vector.sub (x, i)
                    fun inner j =
                      if i + j > d then ()
                      else
                        (Array.update (arr, i + j, #add r (Array.sub (arr, i + j), #mul r (xi, Vector.sub (y, j))));
                         inner (j + 1))
                  in
                    if #isZero r xi then outer (i + 1)
                    else (inner 0; outer (i + 1))
                  end
              val () = outer 0
            in
              Array.vector arr
            end
          val base0 = evalU a d
          val oneV = Vector.tabulate (d + 1, fn i => if i = 0 then #one r else #zero r)
          fun go (b, k, acc) =
            if k = 0 then acc
            else
              let val acc' = if k mod 2 = 1 then mulVec (acc, b) else acc in
                if k = 1 then acc' else go (mulVec (b, b), k div 2, acc')
              end
        in
          go (base0, n, oneV)
        end)

  fun psToPrefix (r : 'a RingCtx.ring_ctx) (ps : 'a PowerSeries.ser, d : int) : 'a vector =
    Vector.tabulate (d + 1, fn i => PowerSeries.coeff r (ps, i))

  fun uInv (fctx : 'a RingCtx.field_ctx) (a : 'a user) : 'a user =
    let val r = #ring fctx in
      USer (fn d =>
        let
          val va = evalU a d
        in
          if #isZero r (Vector.sub (va, 0)) then
            MathError.raiseError (MathError.DivByZero, "LazySeries.uInv",
              "constant term is zero")
          else
            let
              val ps = PowerSeries.fromCoeffs r {valuation = 0, coeffs = va}
              val invPs = PowerSeries.inv fctx ps
            in
              psToPrefix r (invPs, d)
            end
        end)
    end

  fun uDiv (fctx : 'a RingCtx.field_ctx) (a : 'a user, b : 'a user) : 'a user =
    uMul (#ring fctx) (a, uInv fctx b)

  fun uDeriv (r : 'a RingCtx.ring_ctx) (a : 'a user) : 'a user =
    USer (fn d =>
      let val va = evalU a (d + 1) in
        Vector.tabulate (d + 1, fn i =>
          #mul r (#fromInt r (IntInf.fromInt (i + 1)), Vector.sub (va, i + 1)))
      end)

  fun uIntegral (fctx : 'a RingCtx.field_ctx) (a : 'a user) : 'a user =
    let val r = #ring fctx in
      USer (fn d =>
        if d = 0 then Vector.fromList [#zero r]
        else
          let val va = evalU a (d - 1) in
            Vector.tabulate (d + 1, fn i =>
              if i = 0 then #zero r
              else
                let val den = #fromInt r (IntInf.fromInt i) in
                  if #isZero r den then
                    MathError.raiseError (MathError.DivByZero, "LazySeries.uIntegral",
                      "denominator vanishes in positive characteristic")
                  else #divF fctx (Vector.sub (va, i - 1), den)
                end)
          end)
    end

  fun uCompose (fctx : 'a RingCtx.field_ctx) (f : 'a user, g : 'a user) : 'a user =
    let val r = #ring fctx in
      USer (fn d =>
        let
          val vf = evalU f d
          val vg = evalU g d
        in
          if not (#isZero r (Vector.sub (vg, 0))) then
            MathError.raiseError (MathError.Domain, "LazySeries.uCompose",
              "inner series must have zero constant term")
          else
            let
              val psF = PowerSeries.fromCoeffs r {valuation = 0, coeffs = vf}
              val psG = PowerSeries.fromCoeffs r {valuation = 0, coeffs = vg}
              val comp = PowerSeries.compose fctx (psF, psG)
            in
              psToPrefix r (comp, d)
            end
        end)
    end

  fun uReversion (fctx : 'a RingCtx.field_ctx) (s : 'a user) : 'a user =
    let val r = #ring fctx in
      USer (fn d =>
        let
          val vs = evalU s (Int.max (1, d))
        in
          if not (#isZero r (Vector.sub (vs, 0))) orelse #isZero r (Vector.sub (vs, 1)) then
            MathError.raiseError (MathError.Domain, "LazySeries.uReversion",
              "reversion requires valuation 1 (s(0) = 0 and s'(0) <> 0)")
          else if d = 0 then Vector.fromList [#zero r]
          else
            let
              val ps = PowerSeries.fromCoeffs r {valuation = 0, coeffs = vs}
              val revPs = PowerSeries.reverse fctx ps
            in
              psToPrefix r (revPs, d)
            end
        end)
    end

  fun uExp (fctx : 'a RingCtx.field_ctx) (s : 'a user) : 'a user =
    let val r = #ring fctx in
      USer (fn d =>
        let val vs = evalU s d in
          if not (#isZero r (Vector.sub (vs, 0))) then
            MathError.raiseError (MathError.Domain, "LazySeries.uExp", "exp requires zero constant term")
          else if d = 0 then Vector.fromList [#one r]
          else
            let
              val ps = PowerSeries.fromCoeffs r {valuation = 0, coeffs = vs}
              val expPs = PowerSeries.exp fctx ps
            in
              psToPrefix r (expPs, d)
            end
        end)
    end

  fun uLog (fctx : 'a RingCtx.field_ctx) (s : 'a user) : 'a user =
    let val r = #ring fctx in
      USer (fn d =>
        let val vs = evalU s d in
          if not (#equal r (Vector.sub (vs, 0), #one r)) then
            MathError.raiseError (MathError.Domain, "LazySeries.uLog", "log requires constant term 1")
          else if d = 0 then Vector.fromList [#zero r]
          else
            let
              val ps = PowerSeries.fromCoeffs r {valuation = 0, coeffs = vs}
              val logPs = PowerSeries.log fctx ps
            in
              psToPrefix r (logPs, d)
            end
        end)
    end

  fun uSqrt (fctx : 'a RingCtx.field_ctx) (s : 'a user) : 'a user =
    let val r = #ring fctx in
      USer (fn d =>
        let val vs = evalU s d in
          if not (#equal r (Vector.sub (vs, 0), #one r)) then
            MathError.raiseError (MathError.Domain, "LazySeries.uSqrt", "sqrt requires constant term 1")
          else if d = 0 then Vector.fromList [#one r]
          else
            let
              val ps = PowerSeries.fromCoeffs r {valuation = 0, coeffs = vs}
              val sqPs = PowerSeries.sqrt fctx ps
            in
              psToPrefix r (sqPs, d)
            end
        end)
    end

  (* Pure immutable degree-by-degree causal fixed point: ZERO refs! *)
  fun uFix (r : 'a RingCtx.ring_ctx) (phi : 'a user -> 'a user) : 'a user =
    let
      fun knownPrefix (v : 'a vector) : 'a user =
        let val len = Vector.length v in
          USer (fn m => Vector.tabulate (m + 1, fn i => if i < len then Vector.sub (v, i) else #zero r))
        end
      fun vecEqual (a : 'a vector, b : 'a vector) : bool =
        let
          val n = Vector.length a
          fun go i = i >= n orelse (#equal r (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1))
        in
          n = Vector.length b andalso go 0
        end
    in
      USer (fn d =>
        let
          fun step (k, prev) =
            if k > d then prev
            else
              let val nextV = evalU (phi (knownPrefix prev)) k in
                step (k + 1, nextV)
              end
          val res = step (0, Vector.fromList [])
          val verify = evalU (phi (knownPrefix res)) d
        in
          if vecEqual (res, verify) then res
          else MathError.raiseError (MathError.Domain, "LazySeries.uFix",
            "fixed-point operator is not causal or did not converge")
        end)
    end

  (* ---- Multivariate lazy power series ---- *)

  fun truncMPoly (r : 'a RingCtx.ring_ctx) (p : 'a MPoly.mpoly, maxD : int) : 'a MPoly.mpoly =
    let
      val sp = MPoly.spec p
      val kept = List.filter (fn (_, m) => monoDeg m <= maxD) (MPoly.toTerms p)
    in
      MPoly.fromTerms r (sp, kept)
    end

  fun truncMulMPoly (r : 'a RingCtx.ring_ctx) (a : 'a MPoly.mpoly, b : 'a MPoly.mpoly, maxD : int)
        : 'a MPoly.mpoly =
    let
      val sp = MPoly.spec a
      val n = Vector.length (#vars sp)
      val ta = MPoly.toTerms a
      val tb = MPoly.toTerms b
      val raw =
        List.foldl (fn ((ca, ma), acc1) =>
          let val da = monoDeg ma in
            if da > maxD then acc1
            else
              List.foldl (fn ((cb, mb), acc2) =>
                if da + monoDeg mb > maxD then acc2
                else
                  let val c = #mul r (ca, cb) in
                    if #isZero r c then acc2
                    else
                      let val m = Vector.tabulate (n, fn i => Vector.sub (ma, i) + Vector.sub (mb, i)) in
                        (c, m) :: acc2
                      end
                  end) acc1 tb
          end) [] ta
    in
      MPoly.fromTerms r (sp, raw)
    end

  fun mSpec (MSer {spec, ...}) : MPoly.ring_spec = spec

  fun mTruncate (MSer {trunc, ...}, totalDeg : int) : 'a MPoly.mpoly =
    if totalDeg < 0 then
      MathError.raiseError (MathError.Domain, "LazySeries.mTruncate", "totalDeg must be >= 0")
    else trunc totalDeg

  fun mZero (sp : MPoly.ring_spec) : 'a mser =
    let val z = MPoly.zero sp in
      MSer {spec = sp, trunc = fn _ => z}
    end

  fun mOne (r : 'a RingCtx.ring_ctx) (sp : MPoly.ring_spec) : 'a mser =
    let val oP = MPoly.const r (sp, #one r) in
      MSer {spec = sp, trunc = fn _ => oP}
    end

  fun mConst (r : 'a RingCtx.ring_ctx) (sp : MPoly.ring_spec, c : 'a) : 'a mser =
    let val cP = MPoly.const r (sp, c) in
      MSer {spec = sp, trunc = fn _ => cP}
    end

  fun mVar (r : 'a RingCtx.ring_ctx) (sp : MPoly.ring_spec, idx : int) : 'a mser =
    let
      val vP = MPoly.var r (sp, idx)
      val zP = MPoly.zero sp
    in
      MSer {spec = sp, trunc = fn d => if d < 1 then zP else vP}
    end

  fun mFromMPoly (r : 'a RingCtx.ring_ctx) (p : 'a MPoly.mpoly) : 'a mser =
    MSer {spec = MPoly.spec p, trunc = fn d => truncMPoly r (p, d)}

  (* Enumerate all monomials of n variables with total degree <= d *)
  fun enumMonos (n : int, maxD : int) : MPoly.mono list =
    let
      fun go (idx, remD, cur, acc) =
        if idx = n then Vector.fromList (List.rev cur) :: acc
        else
          let
            fun tryE (e, a) =
              if e > remD then a
              else tryE (e + 1, go (idx + 1, remD - e, e :: cur, a))
          in
            tryE (0, acc)
          end
    in
      go (0, maxD, [], [])
    end

  fun mFromFn (r : 'a RingCtx.ring_ctx) (sp : MPoly.ring_spec, f : MPoly.mono -> 'a) : 'a mser =
    let
      val _ = MPoly.zero sp
      val n = Vector.length (#vars sp)
    in
      MSer {
        spec = sp,
        trunc = fn d =>
          let
            val monos = enumMonos (n, d)
            val terms =
              List.mapPartial (fn m =>
                let val c = f m in
                  if #isZero r c then NONE else SOME (c, m)
                end) monos
          in
            MPoly.fromTerms r (sp, terms)
          end
      }
    end

  fun mCoeff (r : 'a RingCtx.ring_ctx) (s : 'a mser, m : MPoly.mono) : 'a =
    let
      val sp = mSpec s
      val n = Vector.length (#vars sp)
      val () =
        if Vector.length m <> n then
          MathError.raiseError (MathError.DimensionMismatch, "LazySeries.mCoeff",
            "monomial length does not match variable count")
        else
          Vector.app (fn e =>
            if e < 0 then
              MathError.raiseError (MathError.Domain, "LazySeries.mCoeff", "negative exponent")
            else ()) m
      val p = mTruncate (s, monoDeg m)
      fun find [] = #zero r
        | find ((c, mn) :: rest) = if equalMono (mn, m) then c else find rest
    in
      find (MPoly.toTerms p)
    end

  fun mHomogeneousPart (r : 'a RingCtx.ring_ctx) (s : 'a mser, deg : int) : 'a MPoly.mpoly =
    if deg < 0 then
      MathError.raiseError (MathError.Domain, "LazySeries.mHomogeneousPart", "degree must be >= 0")
    else
      let
        val p = mTruncate (s, deg)
        val sp = mSpec s
        val hom = List.filter (fn (_, m) => monoDeg m = deg) (MPoly.toTerms p)
      in
        MPoly.fromTerms r (sp, hom)
      end

  fun mAdd (r : 'a RingCtx.ring_ctx) (a : 'a mser, b : 'a mser) : 'a mser =
    let val sp = mSpec a val () = requireSameSpec ("mAdd", sp, mSpec b) in
      MSer {spec = sp, trunc = fn d => MPoly.add r (mTruncate (a, d), mTruncate (b, d))}
    end

  fun mSub (r : 'a RingCtx.ring_ctx) (a : 'a mser, b : 'a mser) : 'a mser =
    let val sp = mSpec a val () = requireSameSpec ("mSub", sp, mSpec b) in
      MSer {spec = sp, trunc = fn d => MPoly.sub r (mTruncate (a, d), mTruncate (b, d))}
    end

  fun mNeg (r : 'a RingCtx.ring_ctx) (a : 'a mser) : 'a mser =
    MSer {spec = mSpec a, trunc = fn d => MPoly.neg r (mTruncate (a, d))}

  fun mScale (r : 'a RingCtx.ring_ctx) (c : 'a, a : 'a mser) : 'a mser =
    MSer {spec = mSpec a, trunc = fn d => MPoly.scale r (c, mTruncate (a, d))}

  fun mMul (r : 'a RingCtx.ring_ctx) (a : 'a mser, b : 'a mser) : 'a mser =
    let val sp = mSpec a val () = requireSameSpec ("mMul", sp, mSpec b) in
      MSer {spec = sp, trunc = fn d => truncMulMPoly r (mTruncate (a, d), mTruncate (b, d), d)}
    end

  fun mPow (r : 'a RingCtx.ring_ctx) (a : 'a mser, n : int) : 'a mser =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "LazySeries.mPow", "negative exponent")
    else if n = 0 then mOne r (mSpec a)
    else if n = 1 then a
    else
      let val sp = mSpec a in
        MSer {
          spec = sp,
          trunc = fn d =>
            let
              val base = mTruncate (a, d)
              fun go (b, k, acc) =
                if k = 0 then acc
                else
                  let val acc' = if k mod 2 = 1 then truncMulMPoly r (acc, b, d) else acc in
                    if k = 1 then acc' else go (truncMulMPoly r (b, b, d), k div 2, acc')
                  end
            in
              go (base, n, MPoly.const r (sp, #one r))
            end
        }
      end

  fun mConstTerm (r : 'a RingCtx.ring_ctx) (p : 'a MPoly.mpoly) : 'a =
    let
      fun find [] = #zero r
        | find ((c, m) :: rest) = if monoDeg m = 0 then c else find rest
    in
      find (MPoly.toTerms p)
    end

  (* Quadratic Newton inversion in K[[x_0, ..., x_{n-1}]] / m^{d+1} *)
  fun mInv (fctx : 'a RingCtx.field_ctx) (a : 'a mser) : 'a mser =
    let
      val r = #ring fctx
      val sp = mSpec a
    in
      MSer {
        spec = sp,
        trunc = fn d =>
          let
            val pFull = mTruncate (a, d)
            val c0 = mConstTerm r pFull
          in
            if #isZero r c0 then
              MathError.raiseError (MathError.DivByZero, "LazySeries.mInv",
                "constant term is zero")
            else
              let
                val twoP = MPoly.const r (sp, #fromInt r (IntInf.fromInt 2))
                fun newton (g, curD) =
                  if curD >= d then truncMPoly r (g, d)
                  else
                    let
                      val nextD = Int.min (d, 2 * curD + 1)
                      val pCur = truncMPoly r (pFull, nextD)
                      val gp = truncMulMPoly r (g, pCur, nextD)
                      val gNext = truncMulMPoly r (g, MPoly.sub r (twoP, gp), nextD)
                    in
                      newton (gNext, nextD)
                    end
              in
                newton (MPoly.const r (sp, #inv fctx c0), 0)
              end
          end
      }
    end

  fun mDiv (fctx : 'a RingCtx.field_ctx) (a : 'a mser, b : 'a mser) : 'a mser =
    mMul (#ring fctx) (a, mInv fctx b)

  fun mDeriv (r : 'a RingCtx.ring_ctx) (s : 'a mser, varIdx : int) : 'a mser =
    let
      val sp = mSpec s
      val n = Vector.length (#vars sp)
    in
      if varIdx < 0 orelse varIdx >= n then
        MathError.raiseError (MathError.Domain, "LazySeries.mDeriv", "variable index out of bounds")
      else
        MSer {spec = sp, trunc = fn d => truncMPoly r (MPoly.deriv r (mTruncate (s, d + 1), varIdx), d)}
    end

  fun mIntegral (fctx : 'a RingCtx.field_ctx) (s : 'a mser, varIdx : int) : 'a mser =
    let
      val r = #ring fctx
      val sp = mSpec s
      val n = Vector.length (#vars sp)
    in
      if varIdx < 0 orelse varIdx >= n then
        MathError.raiseError (MathError.Domain, "LazySeries.mIntegral", "variable index out of bounds")
      else
        MSer {
          spec = sp,
          trunc = fn d =>
            if d = 0 then MPoly.zero sp
            else
              let
                val p = mTruncate (s, d - 1)
                val raw =
                  List.map (fn (c, m) =>
                    let
                      val e = Vector.sub (m, varIdx)
                      val den = #fromInt r (IntInf.fromInt (e + 1))
                    in
                      if #isZero r den then
                        MathError.raiseError (MathError.DivByZero, "LazySeries.mIntegral",
                          "denominator vanishes in positive characteristic")
                      else
                        let
                          val c' = #divF fctx (c, den)
                          val m' = Vector.tabulate (n, fn i => if i = varIdx then e + 1 else Vector.sub (m, i))
                        in
                          (c', m')
                        end
                    end) (MPoly.toTerms p)
              in
                MPoly.fromTerms r (sp, raw)
              end
        }
    end

  fun truncComposeMPoly (r : 'a RingCtx.ring_ctx)
        (spDst : MPoly.ring_spec, pf : 'a MPoly.mpoly, pgs : 'a MPoly.mpoly vector, maxD : int)
        : 'a MPoly.mpoly =
    let
      val n = Vector.length pgs
      val powTables =
        Vector.tabulate (n, fn i =>
          let
            val gi = Vector.sub (pgs, i)
            val maxE = Int.max (0, MPoly.degreeIn (pf, i))
            val arr = Array.array (maxE + 1, MPoly.const r (spDst, #one r))
            fun fill e =
              if e > maxE then ()
              else (Array.update (arr, e, truncMulMPoly r (Array.sub (arr, e - 1), gi, maxD)); fill (e + 1))
          in
            if maxE >= 1 then (Array.update (arr, 1, truncMPoly r (gi, maxD)); fill 2) else ();
            Array.vector arr
          end)
      fun evalTerm (c, m) =
        let
          fun go (i, acc) =
            if i >= n then acc
            else
              let val e = Vector.sub (m, i) in
                if e = 0 then go (i + 1, acc)
                else go (i + 1, truncMulMPoly r (acc, Vector.sub (Vector.sub (powTables, i), e), maxD))
              end
        in
          go (0, MPoly.const r (spDst, c))
        end
    in
      List.foldl (fn (t, acc) => MPoly.add r (acc, evalTerm t)) (MPoly.zero spDst) (MPoly.toTerms pf)
    end

  fun mCompose (r : 'a RingCtx.ring_ctx) (f : 'a mser, gs : 'a mser vector) : 'a mser =
    let
      val spF = mSpec f
      val nF = Vector.length (#vars spF)
    in
      if Vector.length gs <> nF then
        MathError.raiseError (MathError.DimensionMismatch, "LazySeries.mCompose",
          "replacement vector length must match number of variables in f")
      else if nF = 0 then f
      else
        let
          val spDst = mSpec (Vector.sub (gs, 0))
          val () = Vector.app (fn g => requireSameSpec ("mCompose", spDst, mSpec g)) gs
        in
          MSer {
            spec = spDst,
            trunc = fn d =>
              let
                val () = Vector.app (fn g =>
                  if #isZero r (mConstTerm r (mTruncate (g, 0))) then ()
                  else MathError.raiseError (MathError.Domain, "LazySeries.mCompose",
                    "inner series must have zero constant term")) gs
                val pf = mTruncate (f, d)
                val pgs = Vector.map (fn g => mTruncate (g, d)) gs
              in
                truncComposeMPoly r (spDst, pf, pgs, d)
              end
          }
        end
    end

  (* Small exact n x n matrix inverse over FieldCtx for multivariate reversion Jacobian *)
  fun invertSmallMatrix (fctx : 'a RingCtx.field_ctx) (mat : 'a vector vector) : 'a vector vector option =
    let
      val r = #ring fctx
      val n = Vector.length mat
      val aug =
        Array.tabulate (n, fn i =>
          Array.tabulate (2 * n, fn j =>
            if j < n then Vector.sub (Vector.sub (mat, i), j)
            else if j - n = i then #one r
            else #zero r))
      fun elim col =
        if col >= n then true
        else
          let
            fun findPiv row =
              if row >= n then NONE
              else if not (#isZero r (Array.sub (Array.sub (aug, row), col))) then SOME row
              else findPiv (row + 1)
          in
            case findPiv col of
              NONE => false
            | SOME pRow =>
                let
                  val () =
                    if pRow <> col then
                      let val tmp = Array.sub (aug, col) in
                        Array.update (aug, col, Array.sub (aug, pRow));
                        Array.update (aug, pRow, tmp)
                      end
                    else ()
                  val pivRow = Array.sub (aug, col)
                  val invPiv = #inv fctx (Array.sub (pivRow, col))
                  fun scalePiv j =
                    if j >= 2 * n then ()
                    else (Array.update (pivRow, j, #mul r (Array.sub (pivRow, j), invPiv)); scalePiv (j + 1))
                  val () = scalePiv col
                  fun elimOther row =
                    if row >= n then ()
                    else if row = col then elimOther (row + 1)
                    else
                      let
                        val curRow = Array.sub (aug, row)
                        val fac = Array.sub (curRow, col)
                      in
                        if #isZero r fac then elimOther (row + 1)
                        else
                          let
                            fun subCols j =
                              if j >= 2 * n then ()
                              else (Array.update (curRow, j,
                                #sub r (Array.sub (curRow, j), #mul r (fac, Array.sub (pivRow, j))));
                                subCols (j + 1))
                          in
                            subCols col;
                            elimOther (row + 1)
                          end
                      end
                in
                  elimOther 0;
                  elim (col + 1)
                end
          end
    in
      if elim 0 then
        SOME (Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j => Array.sub (Array.sub (aug, i), n + j))))
      else NONE
    end

  fun mReversion (fctx : 'a RingCtx.field_ctx) (gs : 'a mser vector) : 'a mser vector =
    let
      val r = #ring fctx
      val n = Vector.length gs
    in
      if n = 0 then Vector.fromList []
      else
        let
          val sp = mSpec (Vector.sub (gs, 0))
          val () =
            if Vector.length (#vars sp) <> n then
              MathError.raiseError (MathError.DimensionMismatch, "LazySeries.mReversion",
                "number of series must equal number of variables")
            else ()
          val () = Vector.app (fn g => requireSameSpec ("mReversion", sp, mSpec g)) gs
          val () = Vector.app (fn g =>
            if #isZero r (mConstTerm r (mTruncate (g, 0))) then ()
            else MathError.raiseError (MathError.Domain, "LazySeries.mReversion",
              "all series must have zero constant term")) gs
          (* Jacobian matrix J_{i, j} = coeff of x_j in g_i *)
          val jac =
            Vector.tabulate (n, fn i =>
              let val gi = Vector.sub (gs, i) in
                Vector.tabulate (n, fn j =>
                  mCoeff r (gi, Vector.tabulate (n, fn k => if k = j then 1 else 0)))
              end)
          val jacInv =
            case invertSmallMatrix fctx jac of
              SOME m => m
            | NONE => MathError.raiseError (MathError.Singular, "LazySeries.mReversion",
                "Jacobian at origin is singular")
          (* Solve H(y) = J^{-1} * (y - g_{>=2}(H(y))) degree by degree *)
          fun computeUpTo (d : int) : 'a MPoly.mpoly vector =
            let
              val gHigh =
                Vector.tabulate (n, fn i =>
                  let
                    val p = mTruncate (Vector.sub (gs, i), d)
                    val hiTerms = List.filter (fn (_, m) => monoDeg m >= 2) (MPoly.toTerms p)
                  in
                    MPoly.fromTerms r (sp, hiTerms)
                  end)
              val yVars = Vector.tabulate (n, fn i => MPoly.var r (sp, i))
              fun applyJInv (vs : 'a MPoly.mpoly vector) : 'a MPoly.mpoly vector =
                Vector.tabulate (n, fn i =>
                  let val row = Vector.sub (jacInv, i) in
                    Vector.foldli (fn (j, vj, acc) =>
                      let val cij = Vector.sub (row, j) in
                        if #isZero r cij then acc else MPoly.add r (acc, MPoly.scale r (cij, vj))
                      end) (MPoly.zero sp) vs
                  end)
              val h1 = applyJInv yVars
              fun lift (k, curH) =
                if k >= d then curH
                else
                  let
                    val nextK = k + 1
                    val rhs =
                      Vector.tabulate (n, fn i =>
                        let
                          val comp = truncComposeMPoly r (sp, Vector.sub (gHigh, i), curH, nextK)
                        in
                          MPoly.sub r (Vector.sub (yVars, i), comp)
                        end)
                  in
                    lift (nextK, applyJInv rhs)
                  end
            in
              if d = 0 then Vector.tabulate (n, fn _ => MPoly.zero sp)
              else lift (1, h1)
            end
        in
          Vector.tabulate (n, fn idx =>
            MSer {spec = sp, trunc = fn d => Vector.sub (computeUpTo d, idx)})
        end
    end

  (* Pure immutable total-degree-by-total-degree multivariate fixed point: ZERO refs! *)
  fun mFix (r : 'a RingCtx.ring_ctx) (sp : MPoly.ring_spec, phi : 'a mser -> 'a mser) : 'a mser =
    let
      val _ = MPoly.zero sp
      fun knownM (p : 'a MPoly.mpoly) : 'a mser =
        MSer {spec = sp, trunc = fn m => truncMPoly r (p, m)}
    in
      MSer {
        spec = sp,
        trunc = fn d =>
          let
            fun step (k, prev) =
              if k > d then prev
              else
                let val nextP = mTruncate (phi (knownM prev), k) in
                  step (k + 1, nextP)
                end
            val res = step (0, MPoly.zero sp)
            val verify = mTruncate (phi (knownM res), d)
          in
            if MPoly.equal r (res, verify) then res
            else MathError.raiseError (MathError.Domain, "LazySeries.mFix",
              "multivariate fixed-point operator is not causal or did not converge")
          end
      }
    end
end
