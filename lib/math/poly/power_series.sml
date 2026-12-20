(* Truncated formal Laurent and power series `K((x))` over any `RingCtx` or
   `FieldCtx`, with Karatsuba multiplication, high-half Newton inversion,
   Brent-Kung composition, Newton reversion (`serreverse`), Hadamard
   convolution (`serconvol`), Borel-Laplace transform (`serlaplace`), Taylor
   expansion, `exp`/`log`/`sqrt`, and minimal-degree RREF algebraic/differential
   dependence detection (`seralgdep`/`serdiffdep`).

   Implements: POWER_SERIES_CTX *)

structure PowerSeries :> POWER_SERIES_CTX =
struct
  datatype 'a ser =
      Trunc of {valn : int, coeffs : 'a vector}
    | ExactZero
    | ExactConst of 'a

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Internal vector and normalization helpers ---- *)

  fun emptyVec () : 'a vector = Vector.fromList []

  fun zero (valn : int) : 'a ser =
    Trunc {valn = valn, coeffs = emptyVec ()}

  fun truncVec (n : int, v : 'a vector) : 'a vector =
    if n <= 0 then emptyVec ()
    else if n >= Vector.length v then v
    else Vector.tabulate (n, fn i => Vector.sub (v, i))

  fun padVec (r : 'a RingCtx.ring_ctx) (n : int, v : 'a vector) : 'a vector =
    if n <= 0 then emptyVec ()
    else
      let
        val len = Vector.length v
      in
        if len = n then v
        else Vector.tabulate (n, fn i => if i < len then Vector.sub (v, i) else #zero r)
      end

  fun sliceVec (v : 'a vector, lo : int, hi : int) : 'a vector =
    if hi <= lo then emptyVec ()
    else
      let
        val len = Vector.length v
        val hi' = Int.min (hi, len)
        val lo' = Int.max (0, lo)
      in
        if hi' <= lo' then emptyVec ()
        else Vector.tabulate (hi' - lo', fn i => Vector.sub (v, lo' + i))
      end

  fun normalizeTrunc (r : 'a RingCtx.ring_ctx) (valn : int, cs : 'a vector) : 'a ser =
    let
      val len = Vector.length cs
      fun firstNonZero i =
        if i >= len then len
        else if #isZero r (Vector.sub (cs, i)) then firstNonZero (i + 1)
        else i
      val k = firstNonZero 0
    in
      if k >= len then
        Trunc {valn = valn + len, coeffs = emptyVec ()}
      else if k = 0 then
        Trunc {valn = valn, coeffs = cs}
      else
        Trunc {
          valn = valn + k,
          coeffs = Vector.tabulate (len - k, fn i => Vector.sub (cs, k + i))
        }
    end

  fun fromPoly (r : 'a RingCtx.ring_ctx) (p0 : 'a PolyCtx.poly, prec : int) : 'a ser =
    if prec < 0 then
      MathError.raiseError (MathError.Domain, "PowerSeries.fromPoly", "precision must be >= 0")
    else
      let
        val p = PolyCtx.normalize r p0
        val len = Vector.length p
      in
        if len = 0 then
          Trunc {valn = prec, coeffs = emptyVec ()}
        else
          let
            fun firstNonZero i =
              if i >= len then len
              else if #isZero r (Vector.sub (p, i)) then firstNonZero (i + 1)
              else i
            val v = firstNonZero 0
          in
            if prec = 0 then
              Trunc {valn = v, coeffs = emptyVec ()}
            else
              Trunc {
                valn = v,
                coeffs = Vector.tabulate (prec, fn i =>
                  if v + i < len then Vector.sub (p, v + i) else #zero r)
              }
          end
      end

  fun fromCoeffs (r : 'a RingCtx.ring_ctx) {valuation : int, coeffs : 'a vector} : 'a ser =
    normalizeTrunc r (valuation, coeffs)

  fun valuation (s : 'a ser) : int =
    case s of
      Trunc {valn, ...} => valn
    | ExactZero => 0
    | ExactConst _ => 0

  fun relPrec (s : 'a ser) : int =
    case s of
      Trunc {coeffs, ...} => Vector.length coeffs
    | ExactZero => 0
    | ExactConst _ => 1

  fun coeff (r : 'a RingCtx.ring_ctx) (s : 'a ser, k : int) : 'a =
    case s of
      ExactZero => #zero r
    | ExactConst c => if k = 0 then c else #zero r
    | Trunc {valn, coeffs} =>
        if k < valn then #zero r
        else if k >= valn + Vector.length coeffs then
          MathError.raiseError (MathError.Precision, "PowerSeries.coeff",
            "requested degree exceeds series precision")
        else Vector.sub (coeffs, k - valn)

  fun truncate (r : 'a RingCtx.ring_ctx) (s : 'a ser) : 'a PolyCtx.poly =
    case s of
      ExactZero => emptyVec ()
    | ExactConst c => if #isZero r c then emptyVec () else Vector.fromList [c]
    | Trunc {valn, coeffs} =>
        if valn < 0 then
          MathError.raiseError (MathError.Domain, "PowerSeries.truncate",
            "cannot truncate series with negative valuation")
        else
          let
            val len = Vector.length coeffs
          in
            if len = 0 then emptyVec ()
            else
              PolyCtx.normalize r (Vector.tabulate (valn + len, fn i =>
                if i < valn then #zero r else Vector.sub (coeffs, i - valn)))
          end

  fun chop (r : 'a RingCtx.ring_ctx) (s : 'a ser, minDeg : int) : 'a ser =
    case s of
      ExactZero => ExactZero
    | ExactConst _ => if minDeg <= 0 then s else ExactZero
    | Trunc {valn, coeffs} =>
        let
          val len = Vector.length coeffs
          val absP = valn + len
        in
          if minDeg <= valn then s
          else if minDeg >= absP then Trunc {valn = absP, coeffs = emptyVec ()}
          else
            let
              val skip = minDeg - valn
              val rem = Vector.tabulate (len - skip, fn i => Vector.sub (coeffs, skip + i))
            in
              normalizeTrunc r (minDeg, rem)
            end
        end

  (* ---- Arithmetic ---- *)

  fun neg (r : 'a RingCtx.ring_ctx) (s : 'a ser) : 'a ser =
    case s of
      ExactZero => ExactZero
    | ExactConst c => ExactConst (#neg r c)
    | Trunc {valn, coeffs} => Trunc {valn = valn, coeffs = Vector.map (#neg r) coeffs}

  fun scaleTrunc (r : 'a RingCtx.ring_ctx) (c : 'a, valn : int, coeffs : 'a vector) : 'a ser =
    if #isZero r c then Trunc {valn = valn + Vector.length coeffs, coeffs = emptyVec ()}
    else if #equal r (c, #one r) then Trunc {valn = valn, coeffs = coeffs}
    else normalizeTrunc r (valn, Vector.map (fn ci => #mul r (c, ci)) coeffs)

  fun add (r : 'a RingCtx.ring_ctx) (a : 'a ser, b : 'a ser) : 'a ser =
    case (a, b) of
      (ExactZero, _) => b
    | (_, ExactZero) => a
    | (ExactConst ca, ExactConst cb) =>
        let val s = #add r (ca, cb) in
          if #isZero r s then ExactZero else ExactConst s
        end
    | (ExactConst c, Trunc {valn = vb, coeffs = cb}) =>
        let
          val absB = vb + Vector.length cb
        in
          if absB <= 0 then b
          else
            let
              val aTrunc = Trunc {
                valn = 0,
                coeffs = Vector.tabulate (absB, fn i => if i = 0 then c else #zero r)
              }
            in
              add r (aTrunc, b)
            end
        end
    | (Trunc _, ExactConst _) => add r (b, a)
    | (Trunc {valn = va, coeffs = ca}, Trunc {valn = vb, coeffs = cb}) =>
        let
          val la = Vector.length ca
          val lb = Vector.length cb
          val absA = va + la
          val absB = vb + lb
          val absOut = Int.min (absA, absB)
          val vMin = Int.min (va, vb)
        in
          if vMin >= absOut then
            Trunc {valn = absOut, coeffs = emptyVec ()}
          else
            let
              val outLen = absOut - vMin
              fun getA k = if k < va orelse k >= absA then #zero r else Vector.sub (ca, k - va)
              fun getB k = if k < vb orelse k >= absB then #zero r else Vector.sub (cb, k - vb)
              val raw = Vector.tabulate (outLen, fn i =>
                let val k = vMin + i in #add r (getA k, getB k) end)
            in
              normalizeTrunc r (vMin, raw)
            end
        end

  fun sub (r : 'a RingCtx.ring_ctx) (a : 'a ser, b : 'a ser) : 'a ser =
    add r (a, neg r b)

  fun addVec (r : 'a RingCtx.ring_ctx) (a : 'a vector, b : 'a vector) : 'a vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val n = Int.max (la, lb)
    in
      Vector.tabulate (n, fn i =>
        if i < la andalso i < lb then #add r (Vector.sub (a, i), Vector.sub (b, i))
        else if i < la then Vector.sub (a, i)
        else Vector.sub (b, i))
    end

  fun subVec (r : 'a RingCtx.ring_ctx) (a : 'a vector, b : 'a vector) : 'a vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val n = Int.max (la, lb)
    in
      Vector.tabulate (n, fn i =>
        if i < la andalso i < lb then #sub r (Vector.sub (a, i), Vector.sub (b, i))
        else if i < la then Vector.sub (a, i)
        else #neg r (Vector.sub (b, i)))
    end

  fun negVec (r : 'a RingCtx.ring_ctx) (a : 'a vector) : 'a vector =
    Vector.map (#neg r) a

  fun mulSchoolbook (r : 'a RingCtx.ring_ctx) (outLen : int, a : 'a vector, b : 'a vector) : 'a vector =
    let
      val la = Int.min (outLen, Vector.length a)
      val lb = Int.min (outLen, Vector.length b)
      val arr = Array.array (outLen, #zero r)
      fun outer i =
        if i >= la then ()
        else
          let
            val ai = Vector.sub (a, i)
            val jMax = Int.min (lb, outLen - i)
            fun inner j =
              if j >= jMax then ()
              else
                let val k = i + j in
                  Array.update (arr, k, #add r (Array.sub (arr, k), #mul r (ai, Vector.sub (b, j))));
                  inner (j + 1)
                end
          in
            if not (#isZero r ai) then inner 0 else ();
            outer (i + 1)
          end
    in
      outer 0;
      Vector.tabulate (outLen, fn i => Array.sub (arr, i))
    end

  fun mulTrunc (r : 'a RingCtx.ring_ctx) (n : int, a : 'a vector, b : 'a vector) : 'a vector =
    let
      val la = Int.min (n, Vector.length a)
      val lb = Int.min (n, Vector.length b)
    in
      if n <= 0 orelse la <= 0 orelse lb <= 0 then emptyVec ()
      else
        let
          val outLen = Int.min (n, la + lb - 1)
        in
          if not (#isCommutative r) orelse Int.min (la, lb) < 24 orelse outLen < 24 then
            mulSchoolbook r (outLen, a, b)
          else
            let
              val m = Int.max (la, lb) div 2
              val a0 = sliceVec (a, 0, Int.min (la, m))
              val a1 = sliceVec (a, m, la)
              val b0 = sliceVec (b, 0, Int.min (lb, m))
              val b1 = sliceVec (b, m, lb)
              val z0 = mulTrunc r (Int.min (outLen, 2 * m - 1), a0, b0)
              val n1 = outLen - m
              val z2 = if n1 > 0 then mulTrunc r (n1, a1, b1) else emptyVec ()
              val aSum = addVec r (a0, a1)
              val bSum = addVec r (b0, b1)
              val z1Raw = if n1 > 0 then mulTrunc r (n1, aSum, bSum) else emptyVec ()
              val z1 =
                if n1 > 0 then
                  subVec r (subVec r (z1Raw, truncVec (n1, z0)), truncVec (n1, z2))
                else emptyVec ()
              val res = Array.array (outLen, #zero r)
              fun addInto (src : 'a vector, offset : int) =
                let
                  val slen = Int.min (Vector.length src, outLen - offset)
                  fun loop i =
                    if i >= slen then ()
                    else
                      let val idx = offset + i in
                        Array.update (res, idx, #add r (Array.sub (res, idx), Vector.sub (src, i)));
                        loop (i + 1)
                      end
                in
                  if slen > 0 then loop 0 else ()
                end
            in
              addInto (z0, 0);
              addInto (z1, m);
              addInto (z2, 2 * m);
              Vector.tabulate (outLen, fn i => Array.sub (res, i))
            end
        end
    end

  fun mul (r : 'a RingCtx.ring_ctx) (a : 'a ser, b : 'a ser) : 'a ser =
    case (a, b) of
      (ExactZero, _) => ExactZero
    | (_, ExactZero) => ExactZero
    | (ExactConst ca, ExactConst cb) =>
        let val p = #mul r (ca, cb) in
          if #isZero r p then ExactZero else ExactConst p
        end
    | (ExactConst c, Trunc {valn, coeffs}) => scaleTrunc r (c, valn, coeffs)
    | (Trunc {valn, coeffs}, ExactConst c) =>
        if #isZero r c then Trunc {valn = valn + Vector.length coeffs, coeffs = emptyVec ()}
        else if #equal r (c, #one r) then a
        else normalizeTrunc r (valn, Vector.map (fn ci => #mul r (ci, c)) coeffs)
    | (Trunc {valn = va, coeffs = ca}, Trunc {valn = vb, coeffs = cb}) =>
        let
          val la = Vector.length ca
          val lb = Vector.length cb
        in
          if la = 0 orelse lb = 0 then
            Trunc {valn = va + vb, coeffs = emptyVec ()}
          else
            let
              val n = Int.min (la, lb)
              val prod = padVec r (n, mulTrunc r (n, ca, cb))
            in
              normalizeTrunc r (va + vb, prod)
            end
        end

  (* High-half Newton inversion of unit power series u with u[0] <> 0 mod x^n *)
  fun invUnit (ctx : 'a RingCtx.field_ctx) (n : int, u : 'a vector) : 'a vector =
    let
      val r = #ring ctx
      val g0 = Vector.fromList [#inv ctx (Vector.sub (u, 0))]
      fun loop (k, g) =
        if k >= n then truncVec (n, g)
        else
          let
            val k' = Int.min (n, 2 * k)
            val ug = mulTrunc r (k', u, g)
            val hi = sliceVec (ug, k, k')
            val delta = negVec r (mulTrunc r (k' - k, g, hi))
            val dl = Vector.length delta
            val g' = Vector.tabulate (k', fn i =>
              if i < k then Vector.sub (g, i)
              else if i - k < dl then Vector.sub (delta, i - k)
              else #zero r)
          in
            loop (k', g')
          end
    in
      loop (1, g0)
    end

  fun inv (ctx : 'a RingCtx.field_ctx) (a : 'a ser) : 'a ser =
    case a of
      ExactZero =>
        MathError.raiseError (MathError.DivByZero, "PowerSeries.inv", "inversion of zero power series")
    | ExactConst c => ExactConst (#inv ctx c)
    | Trunc {valn, coeffs} =>
        let
          val n = Vector.length coeffs
        in
          if n = 0 then
            MathError.raiseError (MathError.DivByZero, "PowerSeries.inv", "inversion of O(x^v)")
          else
            Trunc {valn = ~valn, coeffs = invUnit ctx (n, coeffs)}
        end

  fun divF (ctx : 'a RingCtx.field_ctx) (a : 'a ser, b : 'a ser) : 'a ser =
    let
      val r = #ring ctx
    in
      case (a, b) of
        (_, ExactZero) =>
          MathError.raiseError (MathError.DivByZero, "PowerSeries.divF", "division by zero power series")
      | (ExactZero, _) => ExactZero
      | (_, ExactConst cb) =>
          let val invB = #inv ctx cb in
            case a of
              ExactConst ca =>
                let val q = #mul r (ca, invB) in
                  if #isZero r q then ExactZero else ExactConst q
                end
            | Trunc {valn, coeffs} => scaleTrunc r (invB, valn, coeffs)
            | ExactZero => ExactZero
          end
      | (ExactConst ca, Trunc {valn = vb, coeffs = cb}) =>
          let
            val lb = Vector.length cb
          in
            if lb = 0 then
              MathError.raiseError (MathError.DivByZero, "PowerSeries.divF", "division by O(x^v)")
            else
              let
                val invB = invUnit ctx (lb, cb)
              in
                scaleTrunc r (ca, ~vb, invB)
              end
          end
      | (Trunc {valn = va, coeffs = ca}, Trunc {valn = vb, coeffs = cb}) =>
          let
            val la = Vector.length ca
            val lb = Vector.length cb
          in
            if lb = 0 then
              MathError.raiseError (MathError.DivByZero, "PowerSeries.divF", "division by O(x^v)")
            else if la = 0 then
              Trunc {valn = va - vb, coeffs = emptyVec ()}
            else
              let
                val n = Int.min (la, lb)
                val invB = invUnit ctx (n, cb)
                val q = padVec r (n, mulTrunc r (n, ca, invB))
              in
                normalizeTrunc r (va - vb, q)
              end
          end
    end

  (* ---- Calculus and series transforms ---- *)

  fun deriv (r : 'a RingCtx.ring_ctx) (s : 'a ser) : 'a ser =
    case s of
      ExactZero => ExactZero
    | ExactConst _ => ExactZero
    | Trunc {valn, coeffs} =>
        let
          val n = Vector.length coeffs
        in
          if n = 0 then Trunc {valn = valn - 1, coeffs = emptyVec ()}
          else
            let
              val raw = Vector.tabulate (n, fn i =>
                let
                  val k = IntInf.fromInt (valn + i)
                in
                  #mul r (#fromInt r k, Vector.sub (coeffs, i))
                end)
            in
              normalizeTrunc r (valn - 1, raw)
            end
        end

  fun intFormal (ctx : 'a RingCtx.field_ctx) (s : 'a ser) : 'a ser =
    let
      val r = #ring ctx
    in
      case s of
        ExactZero => ExactZero
      | ExactConst c => Trunc {valn = 1, coeffs = Vector.fromList [c]}
      | Trunc {valn, coeffs} =>
          let
            val n = Vector.length coeffs
          in
            if n = 0 then Trunc {valn = valn + 1, coeffs = emptyVec ()}
            else
              let
                val raw = Vector.tabulate (n, fn i =>
                  let
                    val ci = Vector.sub (coeffs, i)
                    val k = valn + i
                  in
                    if k = ~1 then
                      if #isZero r ci then #zero r
                      else
                        MathError.raiseError (MathError.Domain, "PowerSeries.intFormal",
                          "cannot formally integrate series with nonzero x^(-1) term")
                    else if #isZero r ci then #zero r
                    else
                      let
                        val denom = #fromInt r (IntInf.fromInt (k + 1))
                      in
                        if #isZero r denom then
                          MathError.raiseError (MathError.DivByZero, "PowerSeries.intFormal",
                            "division by characteristic in formal integration")
                        else
                          #divF ctx (ci, denom)
                      end
                  end)
              in
                normalizeTrunc r (valn + 1, raw)
              end
          end
    end

  fun isqrtInt (n : int) : int =
    if n <= 1 then n
    else
      let
        fun loop x =
          let val x' = (x + n div x) div 2 in
            if x' >= x then x else loop x'
          end
      in
        loop n
      end

  (* Evaluate polynomial/series U(t) = sum_{j=0}^{m-1} u_j * t^j at g(x) mod x^outLen,
     where g has valuation >= 1 (g[0] = 0). *)
  fun composePolyVec (r : 'a RingCtx.ring_ctx) (outLen : int, u : 'a vector, g : 'a vector) : 'a vector =
    let
      val m = Vector.length u
    in
      if outLen <= 0 orelse m = 0 then emptyVec ()
      else if m = 1 then
        Vector.tabulate (outLen, fn i => if i = 0 then Vector.sub (u, 0) else #zero r)
      else if m < 16 then
        let
          fun horner (j, acc) =
            if j < 0 then padVec r (outLen, acc)
            else
              let
                val prod = mulTrunc r (outLen, acc, g)
                val uj = Vector.sub (u, j)
                val acc' =
                  if #isZero r uj then prod
                  else if Vector.length prod = 0 then Vector.fromList [uj]
                  else
                    Vector.tabulate (Vector.length prod, fn i =>
                      if i = 0 then #add r (uj, Vector.sub (prod, 0))
                      else Vector.sub (prod, i))
              in
                horner (j - 1, acc')
              end
        in
          horner (m - 2, Vector.fromList [Vector.sub (u, m - 1)])
        end
      else
        (* Brent-Kung baby-step giant-step *)
        let
          val b = Int.max (2, isqrtInt m)
          val gPows = Array.array (b + 1, emptyVec ())
          val () = Array.update (gPows, 0, Vector.fromList [#one r])
          val () = Array.update (gPows, 1, truncVec (outLen, g))
          fun buildBaby i =
            if i > b then ()
            else
              (Array.update (gPows, i, mulTrunc r (outLen, Array.sub (gPows, i - 1), g));
               buildBaby (i + 1))
          val () = buildBaby 2
          val gB = Array.sub (gPows, b)
          val numBlocks = (m + b - 1) div b
          fun evalBlock blk =
            let
              val start = blk * b
              val lim = Int.min (b, m - start)
              val acc = Array.array (outLen, #zero r)
              fun addScaled (j : int) =
                if j >= lim then ()
                else
                  let
                    val cj = Vector.sub (u, start + j)
                  in
                    if #isZero r cj then addScaled (j + 1)
                    else
                      let
                        val gp = Array.sub (gPows, j)
                        val gl = Vector.length gp
                        fun inner i =
                          if i >= gl then ()
                          else
                            (Array.update (acc, i, #add r (Array.sub (acc, i), #mul r (cj, Vector.sub (gp, i))));
                             inner (i + 1))
                      in
                        inner 0;
                        addScaled (j + 1)
                      end
                  end
            in
              addScaled 0;
              Vector.tabulate (outLen, fn i => Array.sub (acc, i))
            end
          fun combineBlocks (blk, acc) =
            if blk < 0 then padVec r (outLen, acc)
            else
              let
                val prod = mulTrunc r (outLen, acc, gB)
                val blkVal = evalBlock blk
              in
                combineBlocks (blk - 1, addVec r (blkVal, prod))
              end
        in
          combineBlocks (numBlocks - 2, evalBlock (numBlocks - 1))
        end
    end

  fun powUnitVec (ctx : 'a RingCtx.field_ctx) (outLen : int, u : 'a vector, e : int) : 'a vector =
    let
      val r = #ring ctx
      fun binPow (base, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then mulTrunc r (outLen, acc, base) else acc
            val k' = k div 2
          in
            if k' = 0 then acc'
            else binPow (mulTrunc r (outLen, base, base), k', acc')
          end
    in
      if e = 0 then Vector.fromList [#one r]
      else if e < 0 then
        let val invU = invUnit ctx (outLen, u) in
          binPow (invU, ~e, Vector.fromList [#one r])
        end
      else
        binPow (truncVec (outLen, u), e, Vector.fromList [#one r])
    end

  fun compose (ctx : 'a RingCtx.field_ctx) (f : 'a ser, g : 'a ser) : 'a ser =
    let
      val r = #ring ctx
    in
      case (f, g) of
        (ExactZero, _) =>
          (case g of
             ExactZero => ExactZero
           | ExactConst _ =>
               MathError.raiseError (MathError.Domain, "PowerSeries.compose",
                 "inner series must have valuation >= 1")
           | Trunc {valn = vg, ...} =>
               if vg < 1 then
                 MathError.raiseError (MathError.Domain, "PowerSeries.compose",
                   "inner series must have valuation >= 1")
               else ExactZero)
      | (ExactConst _, _) =>
          (case g of
             ExactZero => f
           | ExactConst _ =>
               MathError.raiseError (MathError.Domain, "PowerSeries.compose",
                 "inner series must have valuation >= 1")
           | Trunc {valn = vg, ...} =>
               if vg < 1 then
                 MathError.raiseError (MathError.Domain, "PowerSeries.compose",
                   "inner series must have valuation >= 1")
               else f)
      | (Trunc {valn = vf, coeffs = cf}, ExactZero) =>
          let val nf = Vector.length cf in
            if vf < 0 then
              MathError.raiseError (MathError.DivByZero, "PowerSeries.compose",
                "negative valuation outer series composed with zero")
            else if vf > 0 orelse nf = 0 then ExactZero
            else ExactConst (Vector.sub (cf, 0))
          end
      | (_, ExactConst _) =>
          MathError.raiseError (MathError.Domain, "PowerSeries.compose",
            "inner series must have valuation >= 1")
      | (Trunc {valn = vf, coeffs = cf}, Trunc {valn = vg, coeffs = cg}) =>
          if vg < 1 then
            MathError.raiseError (MathError.Domain, "PowerSeries.compose",
              "inner series must have valuation >= 1")
          else
            let
              val nf = Vector.length cf
              val ng = Vector.length cg
            in
              if nf = 0 then
                if vf < 0 andalso ng = 0 then
                  MathError.raiseError (MathError.DivByZero, "PowerSeries.compose",
                    "negative valuation outer series composed with O(x^v)")
                else Trunc {valn = vf * vg, coeffs = emptyVec ()}
              else if ng = 0 then
                if vf < 0 then
                  MathError.raiseError (MathError.DivByZero, "PowerSeries.compose",
                    "negative valuation outer series composed with O(x^v)")
                else if vf > 0 then
                  Trunc {valn = vf * vg, coeffs = emptyVec ()}
                else
                  Trunc {
                    valn = 0,
                    coeffs = Vector.tabulate (vg, fn i => if i = 0 then Vector.sub (cf, 0) else #zero r)
                  }
              else
                let
                  fun firstNzFrom1 j =
                    if j >= nf then NONE
                    else if not (#isZero r (Vector.sub (cf, j))) then SOME j
                    else firstNzFrom1 (j + 1)
                  val bound1 = (vf + nf) * vg
                  val bound2Opt =
                    if vf <> 0 then SOME (vf * vg + ng)
                    else
                      case firstNzFrom1 1 of
                        NONE => NONE
                      | SOME k1 => SOME ((vf + k1) * vg + ng)
                  val absOut =
                    case bound2Opt of
                      NONE => bound1
                    | SOME b2 => Int.min (bound1, b2)
                  val relOut = absOut - vf * vg
                  val mTerms = Int.min (nf, (relOut + vg - 1) div vg)
                  val uSub = truncVec (mTerms, cf)
                  val gShifted = Vector.tabulate (relOut, fn i =>
                    if i < vg orelse i - vg >= ng then #zero r else Vector.sub (cg, i - vg))
                  val uVal = composePolyVec r (relOut, uSub, gShifted)
                  val fullVal =
                    if vf = 0 then uVal
                    else
                      let
                        val gUnit = padVec r (relOut, truncVec (relOut, cg))
                        val gPow = powUnitVec ctx (relOut, gUnit, vf)
                      in
                        padVec r (relOut, mulTrunc r (relOut, gPow, uVal))
                      end
                in
                  normalizeTrunc r (vf * vg, padVec r (relOut, fullVal))
                end
            end
    end

  fun reverse (ctx : 'a RingCtx.field_ctx) (s : 'a ser) : 'a ser =
    let
      val r = #ring ctx
    in
      case s of
        ExactZero =>
          MathError.raiseError (MathError.Domain, "PowerSeries.reverse",
            "serreverse requires valuation 1")
      | ExactConst _ =>
          MathError.raiseError (MathError.Domain, "PowerSeries.reverse",
            "serreverse requires valuation 1")
      | Trunc {valn, coeffs} =>
          if valn <> 1 then
            MathError.raiseError (MathError.Domain, "PowerSeries.reverse",
              "serreverse requires valuation 1")
          else
            let
              val n = Vector.length coeffs
            in
              if n = 0 then
                MathError.raiseError (MathError.Precision, "PowerSeries.reverse",
                  "serreverse requires at least 1 significant term")
              else if n = 1 then
                Trunc {valn = 1, coeffs = Vector.fromList [#inv ctx (Vector.sub (coeffs, 0))]}
              else
                let
                  val sPoly = Vector.tabulate (n + 1, fn i =>
                    if i = 0 then #zero r else Vector.sub (coeffs, i - 1))
                  val dsPoly = Vector.tabulate (n, fn i =>
                    #mul r (#fromInt r (IntInf.fromInt (i + 1)), Vector.sub (coeffs, i)))
                  val invC1 = #inv ctx (Vector.sub (coeffs, 0))
                  val rInit = Vector.fromList [#zero r, invC1]
                  fun loop (k, rVec) =
                    if k >= n then
                      Trunc {valn = 1, coeffs = Vector.tabulate (n, fn i => Vector.sub (rVec, i + 1))}
                    else
                      let
                        val k' = Int.min (n, 2 * k)
                        val sTrunc = truncVec (k' + 1, sPoly)
                        val sr = composePolyVec r (k' + 1, sTrunc, rVec)
                        (* sr - x has 0 in positions 0..k; extract positions k+1 .. k' *)
                        val dLen = k' - k
                        val hi = Vector.tabulate (dLen, fn i =>
                          let
                            val deg = k + 1 + i
                            val v = if deg < Vector.length sr then Vector.sub (sr, deg) else #zero r
                          in
                            if deg = 1 then #sub r (v, #one r) else v
                          end)
                        val dsTrunc = truncVec (dLen, dsPoly)
                        val dsR = composePolyVec r (dLen, dsTrunc, truncVec (dLen, rVec))
                        val invDs = invUnit ctx (dLen, dsR)
                        val delta = mulTrunc r (dLen, hi, invDs)
                        val dl = Vector.length delta
                        val rNext = Vector.tabulate (k' + 1, fn i =>
                          if i <= k then Vector.sub (rVec, i)
                          else if i - (k + 1) < dl then #neg r (Vector.sub (delta, i - (k + 1)))
                          else #zero r)
                      in
                        loop (k', rNext)
                      end
                in
                  loop (1, rInit)
                end
            end
    end

  fun convol (r : 'a RingCtx.ring_ctx) (a : 'a ser, b : 'a ser) : 'a ser =
    case (a, b) of
      (ExactZero, _) => ExactZero
    | (_, ExactZero) => ExactZero
    | (ExactConst ca, ExactConst cb) =>
        let val p = #mul r (ca, cb) in
          if #isZero r p then ExactZero else ExactConst p
        end
    | (ExactConst ca, Trunc {valn = vb, coeffs = cb}) =>
        let
          val absB = vb + Vector.length cb
        in
          if vb <= 0 andalso 0 < absB then
            let val p = #mul r (ca, Vector.sub (cb, ~vb)) in
              if #isZero r p then ExactZero else ExactConst p
            end
          else if vb > 0 then ExactZero
          else Trunc {valn = 0, coeffs = emptyVec ()}
        end
    | (Trunc _, ExactConst _) => convol r (b, a)
    | (Trunc {valn = va, coeffs = ca}, Trunc {valn = vb, coeffs = cb}) =>
        let
          val absA = va + Vector.length ca
          val absB = vb + Vector.length cb
          val vStart = Int.max (va, vb)
          val absOut = Int.max (vStart, Int.min (absA, absB))
        in
          if vStart >= absOut then
            Trunc {valn = absOut, coeffs = emptyVec ()}
          else
            let
              val raw = Vector.tabulate (absOut - vStart, fn i =>
                let val k = vStart + i in
                  #mul r (Vector.sub (ca, k - va), Vector.sub (cb, k - vb))
                end)
            in
              normalizeTrunc r (vStart, raw)
            end
        end

  fun laplace (r : 'a RingCtx.ring_ctx) (s : 'a ser) : 'a ser =
    case s of
      ExactZero => ExactZero
    | ExactConst _ => s
    | Trunc {valn, coeffs} =>
        if valn < 0 then
          MathError.raiseError (MathError.Domain, "PowerSeries.laplace",
            "serlaplace requires valuation >= 0")
        else
          let
            val n = Vector.length coeffs
          in
            if n = 0 then s
            else
              let
                fun factInit (k, acc) =
                  if k <= 1 then acc else factInit (k - 1, IntInf.* (IntInf.fromInt k, acc))
                val f0 = factInit (valn, oneI)
                val arr = Array.array (n, #zero r)
                fun loop (i, fCur) =
                  if i >= n then ()
                  else
                    let
                      val prod = #mul r (#fromInt r fCur, Vector.sub (coeffs, i))
                      val () = Array.update (arr, i, prod)
                      val fNext = IntInf.* (fCur, IntInf.fromInt (valn + i + 1))
                    in
                      loop (i + 1, fNext)
                    end
              in
                loop (0, f0);
                normalizeTrunc r (valn, Vector.tabulate (n, fn i => Array.sub (arr, i)))
              end
          end

  fun taylor (ctx : 'a RingCtx.field_ctx) (rf : 'a RatFunc.rfrac, prec : int) : 'a ser =
    if prec < 0 then
      MathError.raiseError (MathError.Domain, "PowerSeries.taylor", "precision must be >= 0")
    else
      let
        val r = #ring ctx
        val num = RatFunc.numerator rf
        val den = RatFunc.denominator rf
        val dn = Vector.length num
        val dd = Vector.length den
      in
        if dn = 0 then
          Trunc {valn = prec, coeffs = emptyVec ()}
        else
          let
            fun trailingZeros (v, len, i) =
              if i >= len then len
              else if #isZero r (Vector.sub (v, i)) then trailingZeros (v, len, i + 1)
              else i
            val vn = trailingZeros (num, dn, 0)
            val vd = trailingZeros (den, dd, 0)
            val valn = vn - vd
          in
            if prec = 0 then Trunc {valn = valn, coeffs = emptyVec ()}
            else
              let
                val uLen = dn - vn
                val vLen = dd - vd
                val uUnit = Vector.tabulate (Int.min (prec, uLen), fn i => Vector.sub (num, vn + i))
                val vUnit = Vector.tabulate (Int.min (prec, vLen), fn i => Vector.sub (den, vd + i))
                val coeffs =
                  if vLen <= 24 then
                    let
                      val invV0 = #inv ctx (Vector.sub (vUnit, 0))
                      val arr = Array.array (prec, #zero r)
                      val vl = Vector.length vUnit
                      val ul = Vector.length uUnit
                      fun step k =
                        if k >= prec then ()
                        else
                          let
                            val uk = if k < ul then Vector.sub (uUnit, k) else #zero r
                            val jLim = Int.min (k, vl - 1)
                            fun sumTerms (j, acc) =
                              if j > jLim then acc
                              else
                                sumTerms (j + 1,
                                  #add r (acc, #mul r (Vector.sub (vUnit, j), Array.sub (arr, k - j))))
                            val rem = #sub r (uk, sumTerms (1, #zero r))
                          in
                            Array.update (arr, k, #mul r (rem, invV0));
                            step (k + 1)
                          end
                    in
                      step 0;
                      Vector.tabulate (prec, fn i => Array.sub (arr, i))
                    end
                  else
                    let
                      val vPadded = padVec r (prec, vUnit)
                      val invV = invUnit ctx (prec, vPadded)
                    in
                      padVec r (prec, mulTrunc r (prec, uUnit, invV))
                    end
              in
                normalizeTrunc r (valn, coeffs)
              end
          end
      end

  (* ---- Elementary power series ---- *)

  fun log (ctx : 'a RingCtx.field_ctx) (s : 'a ser) : 'a ser =
    let
      val r = #ring ctx
      val ch = #characteristic r
    in
      case s of
        ExactZero =>
          MathError.raiseError (MathError.Domain, "PowerSeries.log",
            "log requires valuation 0 and constant term 1")
      | ExactConst c =>
          if #equal r (c, #one r) then ExactZero
          else
            MathError.raiseError (MathError.Domain, "PowerSeries.log",
              "log requires constant term 1")
      | Trunc {valn, coeffs} =>
          let
            val n = Vector.length coeffs
          in
            if valn <> 0 orelse n = 0 orelse not (#equal r (Vector.sub (coeffs, 0), #one r)) then
              MathError.raiseError (MathError.Domain, "PowerSeries.log",
                "log requires valuation 0 and constant term 1")
            else if ch <> zeroI andalso IntInf.> (IntInf.fromInt n, ch) then
              MathError.raiseError (MathError.DivByZero, "PowerSeries.log",
                "logarithm undefined at degree >= characteristic")
            else if n = 1 then
              Trunc {valn = 1, coeffs = emptyVec ()}
            else
              intFormal ctx (divF ctx (deriv r s, s))
          end
    end

  fun exp (ctx : 'a RingCtx.field_ctx) (s : 'a ser) : 'a ser =
    let
      val r = #ring ctx
      val ch = #characteristic r
    in
      case s of
        ExactZero => ExactConst (#one r)
      | ExactConst _ =>
          MathError.raiseError (MathError.Domain, "PowerSeries.exp",
            "exp requires valuation >= 1")
      | Trunc {valn, coeffs} =>
          if valn < 1 then
            MathError.raiseError (MathError.Domain, "PowerSeries.exp",
              "exp requires valuation >= 1")
          else
            let
              val n = Vector.length coeffs
              val absP = valn + n
            in
              if ch <> zeroI andalso IntInf.> (IntInf.fromInt absP, ch) then
                MathError.raiseError (MathError.DivByZero, "PowerSeries.exp",
                  "exponential undefined at degree >= characteristic")
              else if n = 0 then
                Trunc {
                  valn = 0,
                  coeffs = Vector.tabulate (valn, fn i => if i = 0 then #one r else #zero r)
                }
              else
                let
                  val sVec = Vector.tabulate (absP, fn i =>
                    if i < valn then #zero r else Vector.sub (coeffs, i - valn))
                  (* Start at precision k = valn where exp(s) = 1 + O(x^valn) *)
                  val eInit = Vector.tabulate (Int.min (absP, valn), fn i =>
                    if i = 0 then #one r else #zero r)
                  fun loop (k, eVec) =
                    if k >= absP then
                      Trunc {valn = 0, coeffs = truncVec (absP, eVec)}
                    else
                      let
                        val k' = Int.min (absP, 2 * k)
                        val ePadded = padVec r (k', eVec)
                        val eSer = Trunc {valn = 0, coeffs = ePadded}
                        val logE = log ctx eSer
                        val logEVec =
                          case logE of
                            Trunc {valn = lv, coeffs = lc} =>
                              let val ll = Vector.length lc in
                                Vector.tabulate (k', fn i =>
                                  if i < lv orelse i - lv >= ll then #zero r
                                  else Vector.sub (lc, i - lv))
                              end
                          | _ => Vector.tabulate (k', fn _ => #zero r)
                        val corr = Vector.tabulate (k', fn i =>
                          let
                            val base = #sub r (Vector.sub (sVec, i), Vector.sub (logEVec, i))
                          in
                            if i = 0 then #add r (#one r, base) else base
                          end)
                        val eNext = padVec r (k', mulTrunc r (k', ePadded, corr))
                      in
                        loop (k', eNext)
                      end
                in
                  loop (Int.min (absP, valn), eInit)
                end
            end
    end

  fun exactIntSqrt (n : IntInf.int) : IntInf.int option =
    if IntInf.< (n, zeroI) then NONE
    else if n = zeroI then SOME zeroI
    else if n = oneI then SOME oneI
    else
      let
        fun loop x =
          let val x' = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), twoI) in
            if IntInf.>= (x', x) then x else loop x'
          end
        val s = loop n
      in
        if IntInf.* (s, s) = n then SOME s else NONE
      end

  fun modPowInf (base : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun go (b, k, acc) =
        if k = zeroI then acc
        else
          let
            val acc' = if IntInf.andb (k, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, b), m) else acc
          in
            go (IntInf.mod (IntInf.* (b, b), m), IntInf.~>> (k, 0w1), acc')
          end
    in
      go (IntInf.mod (base, m), e, oneI)
    end

  fun tonelliShanks (a0 : IntInf.int, p : IntInf.int) : IntInf.int option =
    let
      val a = IntInf.mod (a0, p)
    in
      if a = zeroI then SOME zeroI
      else if modPowInf (a, IntInf.quot (IntInf.- (p, oneI), twoI), p) <> oneI then NONE
      else if IntInf.mod (p, IntInf.fromInt 4) = IntInf.fromInt 3 then
        SOME (modPowInf (a, IntInf.quot (IntInf.+ (p, oneI), IntInf.fromInt 4), p))
      else
        let
          fun factor2 (q, s) =
            if IntInf.andb (q, oneI) <> zeroI then (q, s)
            else factor2 (IntInf.~>> (q, 0w1), s + 1)
          val (q, s) = factor2 (IntInf.- (p, oneI), 0)
          fun findNonRes z =
            if modPowInf (z, IntInf.quot (IntInf.- (p, oneI), twoI), p) <> oneI then z
            else findNonRes (IntInf.+ (z, oneI))
          val z = findNonRes twoI
          fun loop (m, c, t, r) =
            if t = zeroI then SOME zeroI
            else if t = oneI then SOME r
            else
              let
                fun findI (i, tPow) =
                  if i >= m then m
                  else if tPow = oneI then i
                  else findI (i + 1, IntInf.mod (IntInf.* (tPow, tPow), p))
                val i = findI (1, IntInf.mod (IntInf.* (t, t), p))
              in
                if i >= m then NONE
                else
                  let
                    fun pow2k (v, k) =
                      if k <= 0 then v else pow2k (IntInf.mod (IntInf.* (v, v), p), k - 1)
                    val b = pow2k (c, m - i - 1)
                    val b2 = IntInf.mod (IntInf.* (b, b), p)
                  in
                    loop (i, b2, IntInf.mod (IntInf.* (t, b2), p), IntInf.mod (IntInf.* (r, b), p))
                  end
              end
        in
          loop (s, modPowInf (z, q, p), modPowInf (a, q, p),
            modPowInf (a, IntInf.quot (IntInf.+ (q, oneI), twoI), p))
        end
    end

  fun baseSqrt (ctx : 'a RingCtx.field_ctx) (c0 : 'a) : 'a option =
    let
      val r = #ring ctx
      val ch = #characteristic r
    in
      if #equal r (c0, #one r) then SOME (#one r)
      else if #isZero r c0 then SOME (#zero r)
      else if ch = zeroI then
        (case Rational.fromString (#toString r c0) of
           NONE => NONE
         | SOME q =>
             if not (#equal r (#fromRational ctx q, c0)) then NONE
             else
               case (exactIntSqrt (Rational.num q), exactIntSqrt (Rational.den q)) of
                 (SOME ns, SOME ds) => SOME (#fromRational ctx (Rational.make (ns, ds)))
               | _ => NONE)
      else if IntInf.> (ch, twoI) andalso Prime.isPrime ch then
        (case IntInf.fromString (#toString r c0) of
           NONE => NONE
         | SOME a =>
             if not (#equal r (#fromInt r a, c0)) then NONE
             else
               case tonelliShanks (a, ch) of
                 NONE => NONE
               | SOME s => SOME (#fromInt r s))
      else NONE
    end

  fun sqrt (ctx : 'a RingCtx.field_ctx) (s : 'a ser) : 'a ser =
    let
      val r = #ring ctx
    in
      if #characteristic r = twoI then
        MathError.raiseError (MathError.Domain, "PowerSeries.sqrt",
          "sqrt is not supported in characteristic 2")
      else
        case s of
          ExactZero => ExactZero
        | ExactConst c =>
            (case baseSqrt ctx c of
               SOME sc => ExactConst sc
             | NONE =>
                 MathError.raiseError (MathError.Domain, "PowerSeries.sqrt",
                   "leading coefficient is not a square in base field"))
        | Trunc {valn, coeffs} =>
            if valn mod 2 <> 0 then
              MathError.raiseError (MathError.Domain, "PowerSeries.sqrt",
                "sqrt requires even valuation")
            else
              let
                val n = Vector.length coeffs
                val outVal = valn div 2
              in
                if n = 0 then Trunc {valn = outVal, coeffs = emptyVec ()}
                else
                  let
                    val c0 = Vector.sub (coeffs, 0)
                    val s0 =
                      case baseSqrt ctx c0 of
                        SOME v => v
                      | NONE =>
                          MathError.raiseError (MathError.Domain, "PowerSeries.sqrt",
                            "leading coefficient is not a square in base field")
                  in
                    if n = 1 then
                      Trunc {valn = outVal, coeffs = Vector.fromList [s0]}
                    else
                      let
                        val inv2 = #inv ctx (#fromInt r twoI)
                        val h0 = Vector.fromList [#inv ctx s0]
                        fun loop (k, h) =
                          if k >= n then
                            let
                              val g = padVec r (n, mulTrunc r (n, coeffs, truncVec (n, h)))
                            in
                              Trunc {valn = outVal, coeffs = g}
                            end
                          else
                            let
                              val k' = Int.min (n, 2 * k)
                              val hPad = padVec r (k', h)
                              val h2 = mulTrunc r (k', hPad, hPad)
                              val uh2 = mulTrunc r (k', coeffs, h2)
                              val err = Vector.tabulate (k', fn i =>
                                let
                                  val v = if i < Vector.length uh2 then Vector.sub (uh2, i) else #zero r
                                in
                                  if i = 0 then #sub r (#one r, v) else #neg r v
                                end)
                              val delta = mulTrunc r (k', hPad, err)
                              val hNext = Vector.tabulate (k', fn i =>
                                let
                                  val di = if i < Vector.length delta then Vector.sub (delta, i) else #zero r
                                  val hi = Vector.sub (hPad, i)
                                in
                                  #add r (hi, #mul r (inv2, di))
                                end)
                            in
                              loop (k', hNext)
                            end
                      in
                        loop (1, h0)
                      end
                  end
              end
    end

  (* ---- Algebraic and differential relations (RREF minimal kernel) ---- *)

  fun rrefFirstKernel (ctx : 'a RingCtx.field_ctx) (rows : int, cols : int, mat : 'a array) : 'a vector option =
    let
      val r = #ring ctx
      fun swapRows (r1 : int, r2 : int, startCol : int) =
        let
          val b1 = r1 * cols
          val b2 = r2 * cols
          fun go c =
            if c >= cols then ()
            else
              let
                val tmp = Array.sub (mat, b1 + c)
              in
                Array.update (mat, b1 + c, Array.sub (mat, b2 + c));
                Array.update (mat, b2 + c, tmp);
                go (c + 1)
              end
        in
          go startCol
        end
      fun scaleRow (row : int, startCol : int, factor : 'a) =
        let
          val b = row * cols
          fun go c =
            if c >= cols then ()
            else
              (Array.update (mat, b + c, #mul r (factor, Array.sub (mat, b + c)));
               go (c + 1))
        in
          go startCol
        end
      fun elimOtherRows (pivRow : int, pivCol : int) =
        let
          val pBase = pivRow * cols
          fun rowLoop i =
            if i >= rows then ()
            else if i = pivRow then rowLoop (i + 1)
            else
              let
                val iBase = i * cols
                val fac = Array.sub (mat, iBase + pivCol)
              in
                if #isZero r fac then rowLoop (i + 1)
                else
                  let
                    fun colLoop c =
                      if c >= cols then ()
                      else
                        let
                          val v = #sub r (Array.sub (mat, iBase + c),
                                          #mul r (fac, Array.sub (mat, pBase + c)))
                        in
                          Array.update (mat, iBase + c, v);
                          colLoop (c + 1)
                        end
                  in
                    Array.update (mat, iBase + pivCol, #zero r);
                    colLoop (pivCol + 1);
                    rowLoop (i + 1)
                  end
              end
        in
          rowLoop 0
        end
      fun findPivot (startRow : int, col : int) : int =
        if startRow >= rows then ~1
        else if not (#isZero r (Array.sub (mat, startRow * cols + col))) then startRow
        else findPivot (startRow + 1, col)
      fun search (col : int) : int option =
        if col >= cols then NONE
        else
          let
            val p = findPivot (col, col)
          in
            if p < 0 then SOME col
            else
              let
                val () = if p <> col then swapRows (p, col, col) else ()
                val invP = #inv ctx (Array.sub (mat, col * cols + col))
                val () = scaleRow (col, col, invP)
                val () = elimOtherRows (col, col)
              in
                search (col + 1)
              end
          end
    in
      case search 0 of
        NONE => NONE
      | SOME freeCol =>
          SOME (Vector.tabulate (cols, fn c =>
            if c < freeCol then #neg r (Array.sub (mat, c * cols + freeCol))
            else if c = freeCol then #one r
            else #zero r))
    end

  fun algDep (ctx : 'a RingCtx.field_ctx) {series : 'a ser, polyDeg : int, coeffDeg : int}
      : 'a PolyCtx.poly vector option =
    if polyDeg < 0 orelse coeffDeg < 0 then
      MathError.raiseError (MathError.Domain, "PowerSeries.algDep",
        "polyDeg and coeffDeg must be >= 0")
    else
      let
        val r = #ring ctx
        val s =
          case series of
            ExactZero => Trunc {valn = 0, coeffs = emptyVec ()}
          | ExactConst c => Trunc {valn = 0, coeffs = Vector.fromList [c]}
          | Trunc _ => series
        val v = valuation s
        val n = relPrec s
        val cols = (polyDeg + 1) * (coeffDeg + 1)
      in
        if n = 0 then
          MathError.raiseError (MathError.Precision, "PowerSeries.algDep",
            "insufficient series precision")
        else
          let
            val absP = if v >= 0 then v + n else polyDeg * v + n
            val minVal = if v >= 0 then 0 else polyDeg * v
            val rows = absP - minVal
            val degCheck =
              if v >= 0 then coeffDeg < absP andalso polyDeg * v + coeffDeg < absP
              else coeffDeg < absP
          in
            if rows < cols orelse not degCheck then
              MathError.raiseError (MathError.Precision, "PowerSeries.algDep",
                "insufficient series precision for requested degrees")
            else
              let
                val oneSer = Trunc {
                  valn = 0,
                  coeffs = Vector.tabulate (Int.max (1, absP), fn i =>
                    if i = 0 then #one r else #zero r)
                }
                val sPows = Array.array (polyDeg + 1, oneSer)
                fun buildPows j =
                  if j > polyDeg then ()
                  else
                    (Array.update (sPows, j, mul r (Array.sub (sPows, j - 1), s));
                     buildPows (j + 1))
                val () = if polyDeg >= 1 then Array.update (sPows, 1, s) else ()
                val () = buildPows 2
                val mat = Array.array (rows * cols, #zero r)
                fun fillJ j =
                  if j > polyDeg then ()
                  else
                    let
                      val sj = Array.sub (sPows, j)
                      val (vj, cj) =
                        case sj of
                          Trunc {valn, coeffs} => (valn, coeffs)
                        | _ => (0, emptyVec ())
                      val lj = Vector.length cj
                      fun fillI i =
                        if i > coeffDeg then ()
                        else
                          let
                            val col = j * (coeffDeg + 1) + i
                            fun fillRow row =
                              if row >= rows then ()
                              else
                                let
                                  val targetDeg = minVal + row
                                  val srcDeg = targetDeg - i
                                in
                                  if srcDeg >= vj andalso srcDeg < vj + lj then
                                    Array.update (mat, row * cols + col, Vector.sub (cj, srcDeg - vj))
                                  else ();
                                  fillRow (row + 1)
                                end
                          in
                            fillRow 0;
                            fillI (i + 1)
                          end
                    in
                      fillI 0;
                      fillJ (j + 1)
                    end
                val () = fillJ 0
              in
                case rrefFirstKernel ctx (rows, cols, mat) of
                  NONE => NONE
                | SOME kv =>
                    let
                      val stride = coeffDeg + 1
                      val rawPolys = Vector.tabulate (polyDeg + 1, fn j =>
                        PolyCtx.normalize r (Vector.tabulate (stride, fn i =>
                          Vector.sub (kv, j * stride + i))))
                      fun topNonZero j =
                        if j < 0 then 0
                        else if Vector.length (Vector.sub (rawPolys, j)) > 0 then j
                        else topNonZero (j - 1)
                      val jTop = topNonZero polyDeg
                    in
                      SOME (Vector.tabulate (jTop + 1, fn j => Vector.sub (rawPolys, j)))
                    end
              end
          end
      end

  fun diffDep (ctx : 'a RingCtx.field_ctx) {series : 'a ser, order : int, coeffDeg : int}
      : 'a PolyCtx.poly vector option =
    if order < 0 orelse coeffDeg < 0 then
      MathError.raiseError (MathError.Domain, "PowerSeries.diffDep",
        "order and coeffDeg must be >= 0")
    else
      let
        val r = #ring ctx
        val s =
          case series of
            ExactZero => Trunc {valn = 0, coeffs = emptyVec ()}
          | ExactConst c => Trunc {valn = 0, coeffs = Vector.fromList [c]}
          | Trunc _ => series
        val n = relPrec s
        val cols = (order + 1) * (coeffDeg + 1)
      in
        if n <= order then
          MathError.raiseError (MathError.Precision, "PowerSeries.diffDep",
            "insufficient series precision for requested ODE order")
        else
          let
            val derivs = Array.array (order + 1, s)
            fun buildDerivs k =
              if k > order then ()
              else
                (Array.update (derivs, k, deriv r (Array.sub (derivs, k - 1)));
                 buildDerivs (k + 1))
            val () = buildDerivs 1
            fun bounds (k, minVOpt, minAbs) =
              if k > order then (minVOpt, minAbs)
              else
                let
                  val sk = Array.sub (derivs, k)
                  val vk = valuation sk
                  val lk = relPrec sk
                  val ak = vk + lk
                  val minVOpt' =
                    if lk > 0 then
                      case minVOpt of
                        NONE => SOME vk
                      | SOME mv => SOME (Int.min (mv, vk))
                    else minVOpt
                  val minAbs' = Int.min (minAbs, ak)
                in
                  bounds (k + 1, minVOpt', minAbs')
                end
            val (minValOpt, absP) = bounds (0, NONE, valuation s + n)
          in
            case minValOpt of
              NONE =>
                MathError.raiseError (MathError.Precision, "PowerSeries.diffDep",
                  "insufficient series precision for requested ODE order")
            | SOME minVal =>
                let
                  val rows = absP - minVal
                  fun supportOk k =
                    if k > order then true
                    else
                      let
                        val sk = Array.sub (derivs, k)
                      in
                        (relPrec sk = 0 orelse valuation sk + coeffDeg < absP)
                        andalso supportOk (k + 1)
                      end
                in
                  if rows < cols orelse not (supportOk 0) then
                    MathError.raiseError (MathError.Precision, "PowerSeries.diffDep",
                      "insufficient series precision for requested ODE order and degree")
                  else
                    let
                      val mat = Array.array (rows * cols, #zero r)
                fun fillK k =
                  if k > order then ()
                  else
                    let
                      val sk = Array.sub (derivs, k)
                      val (vk, ck) =
                        case sk of
                          Trunc {valn, coeffs} => (valn, coeffs)
                        | _ => (0, emptyVec ())
                      val lk = Vector.length ck
                      fun fillI i =
                        if i > coeffDeg then ()
                        else
                          let
                            val col = k * (coeffDeg + 1) + i
                            fun fillRow row =
                              if row >= rows then ()
                              else
                                let
                                  val targetDeg = minVal + row
                                  val srcDeg = targetDeg - i
                                in
                                  if srcDeg >= vk andalso srcDeg < vk + lk then
                                    Array.update (mat, row * cols + col, Vector.sub (ck, srcDeg - vk))
                                  else ();
                                  fillRow (row + 1)
                                end
                          in
                            fillRow 0;
                            fillI (i + 1)
                          end
                    in
                      fillI 0;
                      fillK (k + 1)
                    end
                val () = fillK 0
              in
                case rrefFirstKernel ctx (rows, cols, mat) of
                  NONE => NONE
                | SOME kv =>
                    let
                      val stride = coeffDeg + 1
                      val rawPolys = Vector.tabulate (order + 1, fn k =>
                        PolyCtx.normalize r (Vector.tabulate (stride, fn i =>
                          Vector.sub (kv, k * stride + i))))
                      fun topNonZero k =
                        if k < 0 then 0
                        else if Vector.length (Vector.sub (rawPolys, k)) > 0 then k
                        else topNonZero (k - 1)
                      val kTop = topNonZero order
                    in
                      SOME (Vector.tabulate (kTop + 1, fn k => Vector.sub (rawPolys, k)))
                    end
                    end
                end
          end
      end

  (* ---- ValuedFieldCtx ---- *)

  fun trimTrailingZeros (r : 'a RingCtx.ring_ctx) (v : 'a vector) : 'a vector =
    let
      fun findTop i =
        if i < 0 then ~1
        else if #isZero r (Vector.sub (v, i)) then findTop (i - 1)
        else i
      val top = findTop (Vector.length v - 1)
    in
      if top < 0 then emptyVec ()
      else if top = Vector.length v - 1 then v
      else Vector.tabulate (top + 1, fn i => Vector.sub (v, i))
    end

  fun canonicalForCmp (r : 'a RingCtx.ring_ctx) (s : 'a ser) : (int * 'a vector) option =
    case s of
      ExactZero => NONE
    | ExactConst c => if #isZero r c then NONE else SOME (0, Vector.fromList [c])
    | Trunc {valn, coeffs} =>
        let
          val trimmed = trimTrailingZeros r coeffs
        in
          if Vector.length trimmed = 0 then NONE
          else SOME (valn, trimmed)
        end

  fun serCompare (r : 'a RingCtx.ring_ctx) (a : 'a ser, b : 'a ser) : order =
    case (canonicalForCmp r a, canonicalForCmp r b) of
      (NONE, NONE) => EQUAL
    | (NONE, SOME _) => LESS
    | (SOME _, NONE) => GREATER
    | (SOME (va, ca), SOME (vb, cb)) =>
        (case Int.compare (va, vb) of
           EQUAL =>
             let
               val la = Vector.length ca
               val lb = Vector.length cb
               val lim = Int.min (la, lb)
               fun loop i =
                 if i >= lim then Int.compare (la, lb)
                 else
                   case #compare r (Vector.sub (ca, i), Vector.sub (cb, i)) of
                     EQUAL => loop (i + 1)
                   | ord => ord
             in
               loop 0
             end
         | ord => ord)

  fun serIsZero (s : 'a ser) : bool =
    case s of
      ExactZero => true
    | ExactConst _ => false
    | Trunc {coeffs, ...} => Vector.length coeffs = 0

  fun serToString (r : 'a RingCtx.ring_ctx) (s : 'a ser) : string =
    case s of
      ExactZero => #toString r (#zero r)
    | ExactConst c => #toString r c
    | Trunc {valn, coeffs} =>
        let
          val len = Vector.length coeffs
          val absP = valn + len
          fun fmtPow k =
            if k = 0 then ""
            else if k = 1 then "x"
            else "x^" ^ Int.toString k
          fun fmtTerm (k, c) =
            let val cs = #toString r c in
              if k = 0 then cs
              else if #equal r (c, #one r) then fmtPow k
              else cs ^ "*" ^ fmtPow k
            end
          fun collect (i, acc) =
            if i >= len then List.rev acc
            else
              let val ci = Vector.sub (coeffs, i) in
                if #isZero r ci then collect (i + 1, acc)
                else collect (i + 1, fmtTerm (valn + i, ci) :: acc)
              end
          val terms = collect (0, [])
          val rem = "O(" ^ (if absP = 1 then "x" else "x^" ^ Int.toString absP) ^ ")"
        in
          case terms of
            [] => rem
          | _ => String.concatWith " + " (terms @ [rem])
        end

  fun valuedFieldCtx (ctx : 'a RingCtx.field_ctx) : 'a ser RingCtx.valued_field_ctx =
    let
      val r = #ring ctx
      fun fromConst c =
        if #isZero r c then ExactZero else ExactConst c
      val ring : 'a ser RingCtx.ring_ctx = {
        name = "(" ^ #name r ^ ")((x))",
        isCommutative = #isCommutative r,
        characteristic = #characteristic r,
        zero = ExactZero,
        one = ExactConst (#one r),
        isZero = serIsZero,
        equal = fn (a, b) => serCompare r (a, b) = EQUAL,
        compare = serCompare r,
        toString = serToString r,
        add = add r,
        sub = sub r,
        neg = neg r,
        mul = mul r,
        fromInt = fn k => fromConst (#fromInt r k),
        invOpt = fn s => if serIsZero s then NONE else SOME (inv ctx s)
      }
      val field : 'a ser RingCtx.field_ctx = {
        ring = ring,
        inv = inv ctx,
        divF = divF ctx,
        fromRational = fn q => fromConst (#fromRational ctx q)
      }
    in
      {
        field = field,
        valuation = fn s =>
          case s of
            ExactZero => NONE
          | ExactConst _ => SOME 0
          | Trunc {valn, coeffs} => if Vector.length coeffs = 0 then NONE else SOME valn,
        precision = fn s =>
          case s of
            ExactZero => NONE
          | ExactConst _ => NONE
          | Trunc {coeffs, ...} => SOME (Vector.length coeffs)
      }
    end
end
