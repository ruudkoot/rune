(* Truncated formal Puiseux series `sum c_k x^{(v+k)/e} + O(x^{(v+n)/e})` with
   normalized fractional exponents over any `RingCtx` or `FieldCtx`, including
   quadratic Newton `n`-th roots, fractional reversion, and full Newton-Puiseux
   root extraction and factorization over `AlgClosure`.

   Implements: PUISEUX_SERIES_CTX *)

structure PuiseuxSeries :> PUISEUX_SERIES_CTX =
struct
  type 'a pser = {
    ramif : int,
    valNum : int,
    coeffs : 'a vector
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  fun gcdInt (a : int, b : int) : int =
    let
      fun go (x, y) = if y = 0 then x else go (y, x mod y)
    in
      go (Int.abs a, Int.abs b)
    end

  fun lcmInt (a : int, b : int) : int =
    if a = 0 orelse b = 0 then 0
    else Int.abs ((a div gcdInt (a, b)) * b)

  fun ratOf (num : int, den : int) : Rational.t =
    Rational.make (IntInf.fromInt num, IntInf.fromInt den)

  fun ratParts (q : Rational.t) : int * int =
    (IntInf.toInt (Rational.num q), IntInf.toInt (Rational.den q))

  fun emptyVec () : 'a vector = Vector.fromList []

  (* ---- Normalization ---- *)

  fun normalize (r : 'a RingCtx.ring_ctx) (ramif0 : int, valNum0 : int, cs0 : 'a vector) : 'a pser =
    let
      val e0 = if ramif0 < 1 then 1 else ramif0
      val len0 = Vector.length cs0
      fun firstNZ i =
        if i >= len0 then len0
        else if #isZero r (Vector.sub (cs0, i)) then firstNZ (i + 1)
        else i
      val k = firstNZ 0
    in
      if k >= len0 then
        let
          val vn = valNum0 + len0
          val g = gcdInt (e0, vn)
        in
          {ramif = e0 div g, valNum = vn div g, coeffs = emptyVec ()}
        end
      else
        let
          val vn = valNum0 + k
          val len = len0 - k
          val cs =
            if k = 0 then cs0
            else Vector.tabulate (len, fn i => Vector.sub (cs0, k + i))
          fun computeG (i, g) =
            if g = 1 orelse i >= len then g
            else if #isZero r (Vector.sub (cs, i)) then computeG (i + 1, g)
            else computeG (i + 1, gcdInt (g, i))
          val g0 = gcdInt (e0, gcdInt (vn, len))
          val g = computeG (1, g0)
        in
          if g <= 1 then {ramif = e0, valNum = vn, coeffs = cs}
          else
            {
              ramif = e0 div g,
              valNum = vn div g,
              coeffs = Vector.tabulate (len div g, fn i => Vector.sub (cs, i * g))
            }
        end
    end

  fun upsample (r : 'a RingCtx.ring_ctx) (s : 'a pser, mult : int) : int * 'a vector =
    if mult = 1 then (#valNum s, #coeffs s)
    else
      let
        val cs = #coeffs s
        val len = Vector.length cs
      in
        (#valNum s * mult,
         Vector.tabulate (len * mult, fn i =>
           if i mod mult = 0 then Vector.sub (cs, i div mult) else #zero r))
      end

  fun toPS (r : 'a RingCtx.ring_ctx) (valNum : int, cs : 'a vector) : 'a PowerSeries.ser =
    PowerSeries.fromCoeffs r {valuation = valNum, coeffs = cs}

  fun fromPS (r : 'a RingCtx.ring_ctx) (e : int, ps : 'a PowerSeries.ser) : 'a pser =
    let
      val v = PowerSeries.valuation ps
      val n = PowerSeries.relPrec ps
      val cs = Vector.tabulate (n, fn i => PowerSeries.coeff r (ps, v + i))
    in
      normalize r (e, v, cs)
    end

  (* ---- Construction and inspection ---- *)

  fun zero (prec : Rational.t) : 'a pser =
    let val (n, d) = ratParts prec in
      {ramif = d, valNum = n, coeffs = emptyVec ()}
    end

  fun const (r : 'a RingCtx.ring_ctx) (c : 'a, prec : Rational.t) : 'a pser =
    if #isZero r c then zero prec
    else if Rational.<= (prec, Rational.zero) then
      zero prec
    else
      let
        val (pn, pd) = ratParts prec
      in
        normalize r (pd, 0, Vector.tabulate (pn, fn i => if i = 0 then c else #zero r))
      end

  fun fromPowerSeries (r : 'a RingCtx.ring_ctx) (ps : 'a PowerSeries.ser) : 'a pser =
    fromPS r (1, ps)

  fun toPowerSeriesOpt (r : 'a RingCtx.ring_ctx) (s : 'a pser) : 'a PowerSeries.ser option =
    if #ramif s <> 1 then NONE
    else SOME (PowerSeries.fromCoeffs r {valuation = #valNum s, coeffs = #coeffs s})

  fun fromPoly (r : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly, prec : int) : 'a pser =
    fromPowerSeries r (PowerSeries.fromPoly r (p, prec))

  fun fromTerms (r : 'a RingCtx.ring_ctx)
        {terms : ('a * Rational.t) list, prec : Rational.t} : 'a pser =
    let
      val kept = List.filter (fn (c, q) => not (#isZero r c) andalso Rational.< (q, prec)) terms
    in
      if null kept then zero prec
      else
        let
          val (_, pDen) = ratParts prec
          val e = List.foldl (fn ((_, q), l) => lcmInt (l, #2 (ratParts q))) pDen kept
          fun scaleExp q =
            let val (qn, qd) = ratParts q in qn * (e div qd) end
          val precN = scaleExp prec
          val minN =
            List.foldl (fn ((_, q), mn) => Int.min (mn, scaleExp q)) (scaleExp (#2 (hd kept))) (tl kept)
          val len = precN - minN
          val arr = Array.array (len, #zero r)
          val () =
            List.app (fn (c, q) =>
              let val idx = scaleExp q - minN in
                Array.update (arr, idx, #add r (Array.sub (arr, idx), c))
              end) kept
        in
          normalize r (e, minN, Array.vector arr)
        end
    end

  fun ramification (s : 'a pser) : int = #ramif s
  fun valuation (s : 'a pser) : Rational.t = ratOf (#valNum s, #ramif s)
  fun absPrec (s : 'a pser) : Rational.t = ratOf (#valNum s + Vector.length (#coeffs s), #ramif s)
  fun relPrec (s : 'a pser) : Rational.t = ratOf (Vector.length (#coeffs s), #ramif s)
  fun isZero (s : 'a pser) : bool = Vector.length (#coeffs s) = 0

  fun coeff (r : 'a RingCtx.ring_ctx) (s : 'a pser, exp : Rational.t) : 'a =
    let
      val v = valuation s
      val ap = absPrec s
    in
      if Rational.< (exp, v) then #zero r
      else if not (Rational.< (exp, ap)) then
        MathError.raiseError (MathError.Precision, "PuiseuxSeries.coeff",
          "requested exponent meets or exceeds series precision")
      else
        let
          val (en, ed) = ratParts exp
          val e = #ramif s
        in
          if e mod ed <> 0 then #zero r
          else
            let val idx = en * (e div ed) - #valNum s in
              if idx < 0 orelse idx >= Vector.length (#coeffs s) then #zero r
              else Vector.sub (#coeffs s, idx)
            end
        end
    end

  fun toTerms (r : 'a RingCtx.ring_ctx) (s : 'a pser) : ('a * Rational.t) list =
    let
      val e = #ramif s
      val v = #valNum s
      val cs = #coeffs s
      val len = Vector.length cs
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val ci = Vector.sub (cs, i) in
            if #isZero r ci then go (i - 1, acc)
            else go (i - 1, (ci, ratOf (v + i, e)) :: acc)
          end
    in
      go (len - 1, [])
    end

  fun changePrec (r : 'a RingCtx.ring_ctx) (s : 'a pser, newPrec : Rational.t) : 'a pser =
    let
      val curAp = absPrec s
    in
      if Rational.> (newPrec, curAp) then
        MathError.raiseError (MathError.Precision, "PuiseuxSeries.changePrec",
          "cannot increase series precision beyond current precision")
      else if newPrec = curAp then s
      else
        fromTerms r {terms = toTerms r s, prec = newPrec}
    end

  fun equal (r : 'a RingCtx.ring_ctx) (a : 'a pser, b : 'a pser) : bool =
    let
      val e = lcmInt (#ramif a, #ramif b)
      val (va, ca) = upsample r (a, e div #ramif a)
      val (vb, cb) = upsample r (b, e div #ramif b)
      val ap = Int.min (va + Vector.length ca, vb + Vector.length cb)
      val vMin = Int.min (va, vb)
      fun getA k = if k < va orelse k >= va + Vector.length ca then #zero r else Vector.sub (ca, k - va)
      fun getB k = if k < vb orelse k >= vb + Vector.length cb then #zero r else Vector.sub (cb, k - vb)
      fun go k =
        if k >= ap then true
        else #equal r (getA k, getB k) andalso go (k + 1)
    in
      go vMin
    end

  fun fmtExp (q : Rational.t) : string =
    if Rational.isInt q then IntInf.toString (Rational.num q)
    else "(" ^ IntInf.toString (Rational.num q) ^ "/" ^ IntInf.toString (Rational.den q) ^ ")"

  fun toString (r : 'a RingCtx.ring_ctx) (varName : string, s : 'a pser) : string =
    let
      val ts = toTerms r s
      fun fmtTerm (c, q) =
        let val cs = #toString r c in
          if Rational.isZero q then cs
          else if q = Rational.one then
            if #equal r (c, #one r) then varName else cs ^ "*" ^ varName
          else
            let val xp = varName ^ "^" ^ fmtExp q in
              if #equal r (c, #one r) then xp else cs ^ "*" ^ xp
            end
        end
      val oTerm = "O(" ^ varName ^ "^" ^ fmtExp (absPrec s) ^ ")"
    in
      case ts of
        [] => oTerm
      | _ => String.concatWith " + " (List.map fmtTerm ts @ [oTerm])
    end

  (* ---- Arithmetic, calculus, roots, composition, and reversion ---- *)

  fun add (r : 'a RingCtx.ring_ctx) (a : 'a pser, b : 'a pser) : 'a pser =
    let
      val e = lcmInt (#ramif a, #ramif b)
      val (va, ca) = upsample r (a, e div #ramif a)
      val (vb, cb) = upsample r (b, e div #ramif b)
      val ps = PowerSeries.add r (toPS r (va, ca), toPS r (vb, cb))
    in
      fromPS r (e, ps)
    end

  fun sub (r : 'a RingCtx.ring_ctx) (a : 'a pser, b : 'a pser) : 'a pser =
    let
      val e = lcmInt (#ramif a, #ramif b)
      val (va, ca) = upsample r (a, e div #ramif a)
      val (vb, cb) = upsample r (b, e div #ramif b)
      val ps = PowerSeries.sub r (toPS r (va, ca), toPS r (vb, cb))
    in
      fromPS r (e, ps)
    end

  fun neg (r : 'a RingCtx.ring_ctx) (a : 'a pser) : 'a pser =
    {ramif = #ramif a, valNum = #valNum a, coeffs = Vector.map (#neg r) (#coeffs a)}

  fun scale (r : 'a RingCtx.ring_ctx) (c : 'a, a : 'a pser) : 'a pser =
    if #isZero r c then zero (absPrec a)
    else normalize r (#ramif a, #valNum a, Vector.map (fn ci => #mul r (c, ci)) (#coeffs a))

  fun mul (r : 'a RingCtx.ring_ctx) (a : 'a pser, b : 'a pser) : 'a pser =
    let
      val e = lcmInt (#ramif a, #ramif b)
      val (va, ca) = upsample r (a, e div #ramif a)
      val (vb, cb) = upsample r (b, e div #ramif b)
      val ps = PowerSeries.mul r (toPS r (va, ca), toPS r (vb, cb))
    in
      fromPS r (e, ps)
    end

  fun inv (fctx : 'a RingCtx.field_ctx) (a : 'a pser) : 'a pser =
    if isZero a then
      MathError.raiseError (MathError.DivByZero, "PuiseuxSeries.inv", "inversion of zero Puiseux series")
    else
      let
        val r = #ring fctx
        val ps = PowerSeries.inv fctx (toPS r (#valNum a, #coeffs a))
      in
        fromPS r (#ramif a, ps)
      end

  fun divF (fctx : 'a RingCtx.field_ctx) (a : 'a pser, b : 'a pser) : 'a pser =
    if isZero b then
      MathError.raiseError (MathError.DivByZero, "PuiseuxSeries.divF", "division by zero Puiseux series")
    else
      mul (#ring fctx) (a, inv fctx b)

  fun powInt (fctx : 'a RingCtx.field_ctx) (a : 'a pser, k : int) : 'a pser =
    let val r = #ring fctx in
      if k = 0 then
        let val p = if isZero a then Rational.one else relPrec a in
          const r (#one r, if Rational.> (p, Rational.zero) then p else Rational.one)
        end
      else if k < 0 then
        powInt fctx (inv fctx a, ~k)
      else if isZero a then
        zero (Rational.* (Rational.fromIntInf (IntInf.fromInt k), absPrec a))
      else
        let
          fun go (base, e, acc) =
            if e = 1 then mul r (acc, base)
            else if e mod 2 = 1 then go (mul r (base, base), e div 2, mul r (acc, base))
            else go (mul r (base, base), e div 2, acc)
          fun start (base, e) =
            if e = 1 then base
            else if e mod 2 = 1 then go (mul r (base, base), e div 2, base)
            else start (mul r (base, base), e div 2)
        in
          start (a, k)
        end
    end

  (* Quadratic Newton (1 + u)^{1/n} in PowerSeries over any FieldCtx with char not dividing n *)
  fun unitNthRootPS (fctx : 'a RingCtx.field_ctx) (uSeries : 'a PowerSeries.ser, n : int)
        : 'a PowerSeries.ser =
    let
      val r = #ring fctx
      val prec = PowerSeries.relPrec uSeries
      val nElem = #fromInt r (IntInf.fromInt n)
      val () =
        if #isZero r nElem then
          MathError.raiseError (MathError.DivByZero, "PuiseuxSeries.nthRoot",
            "n is divisible by field characteristic")
        else ()
      val invN = #inv fctx nElem
      val nm1 = #fromInt r (IntInf.fromInt (n - 1))
      fun scalePS (c, s) =
        let val v = PowerSeries.valuation s val l = PowerSeries.relPrec s in
          PowerSeries.fromCoeffs r {
            valuation = v,
            coeffs = Vector.tabulate (l, fn i => #mul r (c, PowerSeries.coeff r (s, v + i)))
          }
        end
      fun powPS (s, k) =
        if k = 0 then PowerSeries.fromPoly r (Vector.fromList [#one r], prec)
        else if k = 1 then s
        else
          let
            fun go (b, e, acc) =
              if e = 0 then acc
              else
                let val acc' = if e mod 2 = 1 then PowerSeries.mul r (acc, b) else acc in
                  if e = 1 then acc' else go (PowerSeries.mul r (b, b), e div 2, acc')
                end
          in
            go (s, k, PowerSeries.fromPoly r (Vector.fromList [#one r], prec))
          end
      fun truncatePS (s, m) =
        let val v = PowerSeries.valuation s in
          PowerSeries.fromCoeffs r {
            valuation = v,
            coeffs = Vector.tabulate (Int.max (0, m - v), fn i => PowerSeries.coeff r (s, v + i))
          }
        end
      (* Iterate y_{k+1} = (1/n) * ((n-1)*y_k + uSeries * y_k^{-(n-1)}) *)
      fun newton (y, curP) =
        if curP >= prec then truncatePS (y, prec)
        else
          let
            val nextP = Int.min (prec, curP * 2)
            val uCur = truncatePS (uSeries, nextP)
            val yPad = PowerSeries.fromCoeffs r {
              valuation = 0,
              coeffs = Vector.tabulate (nextP, fn i =>
                if i < curP then PowerSeries.coeff r (y, i) else #zero r)
            }
            val yNm1Inv = PowerSeries.inv fctx (powPS (yPad, n - 1))
            val term2 = PowerSeries.mul r (uCur, yNm1Inv)
            val sumT = PowerSeries.add r (scalePS (nm1, yPad), term2)
            val yNext = scalePS (invN, sumT)
          in
            newton (yNext, nextP)
          end
    in
      if prec <= 1 then PowerSeries.fromPoly r (Vector.fromList [#one r], prec)
      else newton (PowerSeries.fromPoly r (Vector.fromList [#one r], 1), 1)
    end

  fun nthRoot (fctx : 'a RingCtx.field_ctx) (rootFn : 'a * int -> 'a option)
        (a : 'a pser, n : int) : 'a pser =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "PuiseuxSeries.nthRoot", "root index must be >= 1")
    else if n = 1 then a
    else if isZero a then
      zero (Rational./ (absPrec a, Rational.fromIntInf (IntInf.fromInt n)))
    else
      let
        val r = #ring fctx
        val cs = #coeffs a
        val c0 = Vector.sub (cs, 0)
        val r0 =
          case rootFn (c0, n) of
            SOME v => v
          | NONE => MathError.raiseError (MathError.Domain, "PuiseuxSeries.nthRoot",
              "leading coefficient has no n-th root in base field")
        val invC0 = #inv fctx c0
        val len = Vector.length cs
        val unitPS = PowerSeries.fromCoeffs r {
          valuation = 0,
          coeffs = Vector.tabulate (len, fn i => #mul r (Vector.sub (cs, i), invC0))
        }
        val hPS = unitNthRootPS fctx (unitPS, n)
        val hLen = PowerSeries.relPrec hPS
        val outRamif = #ramif a * n
        val outCoeffs =
          Vector.tabulate (hLen * n, fn i =>
            if i mod n = 0 then #mul r (r0, PowerSeries.coeff r (hPS, i div n)) else #zero r)
      in
        normalize r (outRamif, #valNum a, outCoeffs)
      end

  fun powRat (fctx : 'a RingCtx.field_ctx) (rootFn : 'a * int -> 'a option)
        (a : 'a pser, q : Rational.t) : 'a pser =
    let
      val (num, den) = ratParts q
    in
      if den = 1 then powInt fctx (a, num)
      else powInt fctx (nthRoot fctx rootFn (a, den), num)
    end

  fun deriv (fctx : 'a RingCtx.field_ctx) (s : 'a pser) : 'a pser =
    let
      val r = #ring fctx
      val e = #ramif s
      val v = #valNum s
      val cs = #coeffs s
      val len = Vector.length cs
    in
      if len = 0 then zero (Rational.- (absPrec s, Rational.one))
      else
        let
          val newCs =
            Vector.tabulate (len, fn i =>
              let val q = ratOf (v + i, e) in
                #mul r (Vector.sub (cs, i), #fromRational fctx q)
              end)
        in
          normalize r (e, v - e, newCs)
        end
    end

  fun intFormal (fctx : 'a RingCtx.field_ctx) (s : 'a pser) : 'a pser =
    let
      val r = #ring fctx
      val e = #ramif s
      val v = #valNum s
      val cs = #coeffs s
      val len = Vector.length cs
    in
      if len = 0 then zero (Rational.+ (absPrec s, Rational.one))
      else
        let
          val newCs =
            Vector.tabulate (len, fn i =>
              let
                val ci = Vector.sub (cs, i)
                val qPlus1 = ratOf (v + i + e, e)
              in
                if #isZero r ci then #zero r
                else if Rational.isZero qPlus1 then
                  MathError.raiseError (MathError.Domain, "PuiseuxSeries.intFormal",
                    "cannot formally integrate x^(-1) term")
                else
                  #divF fctx (ci, #fromRational fctx qPlus1)
              end)
        in
          normalize r (e, v + e, newCs)
        end
    end

  fun composeWithRoot (fctx : 'a RingCtx.field_ctx) (rootFn : 'a * int -> 'a option)
        (f : 'a pser, g : 'a pser) : 'a pser =
    let
      val r = #ring fctx
      val vg = valuation g
    in
      if not (Rational.> (vg, Rational.zero)) then
        MathError.raiseError (MathError.Domain, "PuiseuxSeries.compose",
          "inner series must have strictly positive valuation")
      else if isZero f then
        zero (Rational.* (absPrec f, vg))
      else
        let
          val ef = #ramif f
          val vf = #valNum f
          val cf = #coeffs f
          val nf = Vector.length cf
          val gRoot = if ef = 1 then g else nthRoot fctx rootFn (g, ef)
          val gPowStart = powInt fctx (gRoot, vf)
          val outPrec = Rational.min (Rational.* (absPrec f, vg),
            Rational.+ (Rational.* (valuation f, vg), Rational.- (absPrec g, vg)))
          fun loop (k, curPow, acc) =
            if k >= nf then acc
            else
              let
                val ck = Vector.sub (cf, k)
                val acc' = if #isZero r ck then acc else add r (acc, scale r (ck, curPow))
              in
                if k + 1 >= nf then acc'
                else loop (k + 1, mul r (curPow, gRoot), acc')
              end
          val raw = loop (0, gPowStart, zero outPrec)
        in
          if Rational.< (outPrec, absPrec raw) then changePrec r (raw, outPrec) else raw
        end
    end

  fun compose (fctx : 'a RingCtx.field_ctx) (f : 'a pser, g : 'a pser) : 'a pser =
    let val r = #ring fctx in
      composeWithRoot fctx (fn (c, n) =>
        if n = 1 orelse #equal r (c, #one r) then SOME c else NONE) (f, g)
    end

  fun reversion (fctx : 'a RingCtx.field_ctx) (rootFn : 'a * int -> 'a option) (s : 'a pser) : 'a pser =
    let
      val r = #ring fctx
    in
      if isZero s then
        MathError.raiseError (MathError.Precision, "PuiseuxSeries.reversion",
          "cannot revert zero Puiseux series")
      else if #valNum s <= 0 then
        MathError.raiseError (MathError.Domain, "PuiseuxSeries.reversion",
          "reversion requires strictly positive valuation")
      else
        let
          val e = #ramif s
          val v = #valNum s
          val cs = #coeffs s
          val len = Vector.length cs
          val c0 = Vector.sub (cs, 0)
          val r0 =
            if v = 1 then c0
            else
              case rootFn (c0, v) of
                SOME rt => rt
              | NONE => MathError.raiseError (MathError.Domain, "PuiseuxSeries.reversion",
                  "leading coefficient has no v-th root for reversion")
          val invC0 = #inv fctx c0
          val unitPS = PowerSeries.fromCoeffs r {
            valuation = 0,
            coeffs = Vector.tabulate (len, fn i => #mul r (Vector.sub (cs, i), invC0))
          }
          val rootUnit = if v = 1 then unitPS else unitNthRootPS fctx (unitPS, v)
          (* w(t) = r0 * t * rootUnit(t) + O(t^{1+len}) *)
          val wPS = PowerSeries.fromCoeffs r {
            valuation = 1,
            coeffs = Vector.tabulate (len, fn i => #mul r (r0, PowerSeries.coeff r (rootUnit, i)))
          }
          val tOfW = PowerSeries.reverse fctx wPS
          (* x(w) = t(w)^e *)
          fun powPS (p, k) =
            if k = 1 then p
            else
              let
                fun go (b, m, acc) =
                  if m = 0 then acc
                  else
                    let val acc' = if m mod 2 = 1 then PowerSeries.mul r (acc, b) else acc in
                      if m = 1 then acc' else go (PowerSeries.mul r (b, b), m div 2, acc')
                    end
              in
                go (p, k, PowerSeries.fromPoly r (Vector.fromList [#one r], len))
              end
          val xOfW = powPS (tOfW, e)
        in
          fromPS r (v, xOfW)
        end
    end

  (* ---- Newton-Puiseux root extraction & factorization over AlgClosure ---- *)

  fun acInv (ac : 'k AlgClosure.closure, a : 'k AlgClosure.elt)
        : 'k AlgClosure.closure * 'k AlgClosure.elt =
    case AlgClosure.inv (ac, a) of
      AlgClosure.Resolved res => res
    | AlgClosure.Split ((ac1, v1) :: _) => (ac1, v1)
    | AlgClosure.Split [] =>
        MathError.raiseError (MathError.DivByZero, "PuiseuxSeries.acInv", "empty split in AlgClosure")

  fun makeAcFieldCtx (ac : 'k AlgClosure.closure) : 'k AlgClosure.elt RingCtx.field_ctx =
    let
      val baseR = #ring (AlgClosure.baseField ac)
      val rCtx : 'k AlgClosure.elt RingCtx.ring_ctx = {
        name = "Kbar",
        isCommutative = true,
        characteristic = #characteristic baseR,
        zero = AlgClosure.zero ac,
        one = AlgClosure.one ac,
        isZero = fn a => #2 (AlgClosure.isZero (ac, a)),
        equal = fn (a, b) => #2 (AlgClosure.equal (ac, a, b)),
        compare = fn (a, b) => String.compare (AlgClosure.toString (ac, a), AlgClosure.toString (ac, b)),
        toString = fn a => AlgClosure.toString (ac, a),
        add = fn (a, b) => AlgClosure.add (ac, a, b),
        sub = fn (a, b) => AlgClosure.sub (ac, a, b),
        neg = fn a => AlgClosure.neg (ac, a),
        mul = fn (a, b) => AlgClosure.mul (ac, a, b),
        fromInt = fn k => AlgClosure.fromBase (ac, #fromInt baseR k),
        invOpt = fn a =>
          if #2 (AlgClosure.isZero (ac, a)) then NONE
          else SOME (#2 (acInv (ac, a)))
      }
    in
      {
        ring = rCtx,
        inv = fn a => #2 (acInv (ac, a)),
        divF = fn (a, b) => AlgClosure.mul (ac, a, #2 (acInv (ac, b))),
        fromRational = fn q => AlgClosure.fromBase (ac, #fromRational (AlgClosure.baseField ac) q)
      }
    end

  (* Lower convex hull of points (i : int, v : Rational.t) sorted by ascending i *)
  fun lowerHullEdges (pts : (int * Rational.t) list) : ((int * Rational.t) * (int * Rational.t)) list =
    let
      fun cross ((x1, y1), (x2, y2), (x3, y3)) =
        Rational.- (
          Rational.* (Rational.fromIntInf (IntInf.fromInt (x2 - x1)), Rational.- (y3, y1)),
          Rational.* (Rational.fromIntInf (IntInf.fromInt (x3 - x1)), Rational.- (y2, y1)))
      fun push (p, hull) =
        case hull of
          b :: a :: rest =>
            if Rational.<= (cross (a, b, p), Rational.zero) then push (p, a :: rest)
            else p :: hull
        | _ => p :: hull
      val revHull = List.foldl push [] pts
      val hull = List.rev revHull
      fun toEdges [] = []
        | toEdges [_] = []
        | toEdges (a :: b :: rest) = (a, b) :: toEdges (b :: rest)
    in
      toEdges hull
    end

  fun puiseuxRoots (ac0 : 'k AlgClosure.closure, poly0 : 'k AlgClosure.elt pser PolyCtx.poly, precTerms : int)
        : 'k AlgClosure.closure * ('k AlgClosure.elt pser * int) list =
    if precTerms < 1 then
      MathError.raiseError (MathError.Domain, "PuiseuxSeries.puiseuxRoots", "precTerms must be >= 1")
    else
      let
        val charK = #characteristic (#ring (AlgClosure.baseField ac0))
        val () =
          if charK <> zeroI then
            MathError.raiseError (MathError.Unsupported, "PuiseuxSeries.puiseuxRoots",
              "Newton-Puiseux root extraction requires characteristic 0")
          else ()

        fun trimPoly (ac : 'k AlgClosure.closure, f : 'k AlgClosure.elt pser vector)
              : 'k AlgClosure.closure * 'k AlgClosure.elt pser vector =
          let
            val fctx = makeAcFieldCtx ac
            val r = #ring fctx
            val normF = Vector.map (fn s => normalize r (#ramif s, #valNum s, #coeffs s)) f
            fun top i =
              if i < 0 then ~1
              else if isZero (Vector.sub (normF, i)) then top (i - 1)
              else i
            val t = top (Vector.length normF - 1)
          in
            (ac, if t < 0 then emptyVec () else Vector.tabulate (t + 1, fn i => Vector.sub (normF, i)))
          end

        fun evalPoly (r : 'a RingCtx.ring_ctx) (f : 'a pser vector, y : 'a pser) : 'a pser =
          let
            val d = Vector.length f - 1
            fun go (i, acc) =
              if i < 0 then acc
              else go (i - 1, add r (Vector.sub (f, i), mul r (acc, y)))
          in
            if d < 0 then zero (absPrec y)
            else go (d - 1, Vector.sub (f, d))
          end

        fun derivY (r : 'a RingCtx.ring_ctx) (f : 'a pser vector) : 'a pser vector =
          let val len = Vector.length f in
            if len <= 1 then emptyVec ()
            else Vector.tabulate (len - 1, fn i =>
              scale r (#fromInt r (IntInf.fromInt (i + 1)), Vector.sub (f, i + 1)))
          end

        (* Shift F(y) -> G(w) = F(t + w) via Taylor / Horner binomial shift *)
        fun shiftPoly (r : 'a RingCtx.ring_ctx) (f : 'a pser vector, t : 'a pser) : 'a pser vector =
          let
            val d = Vector.length f - 1
            val arr = Array.tabulate (d + 1, fn i => Vector.sub (f, i))
            fun outer k =
              if k > d then ()
              else
                let
                  fun inner j =
                    if j < k then ()
                    else
                      (Array.update (arr, j - 1, add r (Array.sub (arr, j - 1), mul r (t, Array.sub (arr, j))));
                       inner (j - 1))
                in
                  inner d;
                  outer (k + 1)
                end
          in
            if d <= 0 then f else (outer 1; Array.vector arr)
          end

        (* Quadratic Newton-Hensel refinement for simple branch G(w) = 0 with w = 0 + O(x^mu) *)
        fun henselLiftSimple (ac : 'k AlgClosure.closure, g : 'k AlgClosure.elt pser vector,
                              startExp : Rational.t, targetPrec : Rational.t)
              : 'k AlgClosure.elt pser =
          let
            val fctx = makeAcFieldCtx ac
            val r = #ring fctx
            val dg = derivY r g
            fun loop (w, iter) =
              if iter <= 0 then w
              else
                let
                  val gw = evalPoly r (g, w)
                in
                  if isZero gw then w
                  else
                    let
                      val dgw = evalPoly r (dg, w)
                    in
                      if isZero dgw then w
                      else
                        let
                          val delta = divF fctx (gw, dgw)
                        in
                          if isZero delta orelse Rational.>= (valuation delta, targetPrec) then w
                          else
                            let
                              val wNext = sub r (w, delta)
                              val wCap =
                                if Rational.> (absPrec wNext, targetPrec) then
                                  changePrec r (wNext, targetPrec)
                                else wNext
                            in
                              if equal r (wCap, w) then wCap
                              else loop (wCap, iter - 1)
                            end
                        end
                    end
                end
          in
            loop (zero targetPrec, precTerms + 12)
          end

        fun solveRec (ac : 'k AlgClosure.closure, fIn : 'k AlgClosure.elt pser vector,
                      prefix : 'k AlgClosure.elt pser, minMuOpt : Rational.t option,
                      depth : int)
              : 'k AlgClosure.closure * ('k AlgClosure.elt pser * int) list =
          let
            val (ac1, f) = trimPoly (ac, fIn)
            val d = Vector.length f - 1
            val fctx = makeAcFieldCtx ac1
            val r = #ring fctx
          in
            if d <= 0 then (ac1, [])
            else if depth <= 0 then (ac1, [(prefix, d)])
            else
              let
                (* Strip y^zMult factor *)
                fun countZero i =
                  if i > d then i
                  else if isZero (Vector.sub (f, i)) then countZero (i + 1)
                  else i
                val zMult = countZero 0
                val zeroBranches = if zMult > 0 then [(prefix, zMult)] else []
              in
                if zMult = d then (ac1, zeroBranches)
                else
                  let
                    val fRem =
                      if zMult = 0 then f
                      else Vector.tabulate (d - zMult + 1, fn i => Vector.sub (f, i + zMult))
                    val dRem = Vector.length fRem - 1
                  in
                    if dRem = 1 then
                      let
                        val rt = neg r (divF fctx (Vector.sub (fRem, 0), Vector.sub (fRem, 1)))
                        val branch = add r (prefix, rt)
                      in
                        (ac1, zeroBranches @ [(branch, 1)])
                      end
                    else
                      let
                        val pts =
                          let
                            fun collect (i, acc) =
                              if i > dRem then List.rev acc
                              else
                                let val ai = Vector.sub (fRem, i) in
                                  if isZero ai then collect (i + 1, acc)
                                  else collect (i + 1, (i, valuation ai) :: acc)
                                end
                          in
                            collect (0, [])
                          end
                        val allEdges = lowerHullEdges pts
                        val activeEdges =
                          case minMuOpt of
                            NONE => allEdges
                          | SOME minMu =>
                              List.filter (fn ((x1, y1), (x2, y2)) =>
                                let
                                  val mu = Rational./ (Rational.- (y1, y2),
                                             Rational.fromIntInf (IntInf.fromInt (x2 - x1)))
                                in
                                  Rational.> (mu, minMu)
                                end) allEdges
                        fun processEdge (((i0, v0), (i1, v1)), (curAc, acc)) =
                          let
                            val edgeLen = i1 - i0
                            val mu = Rational./ (Rational.- (v0, v1),
                                       Rational.fromIntInf (IntInf.fromInt edgeLen))
                            (* Build edge polynomial Psi(c) = sum_{k=0}^{edgeLen} coeff(a_{i0+k}, v0 - k*mu) * c^k *)
                            val curR = #ring (makeAcFieldCtx curAc)
                            val psiVec =
                              Vector.tabulate (edgeLen + 1, fn k =>
                                let
                                  val ai = Vector.sub (fRem, i0 + k)
                                  val targetExp = Rational.- (v0, Rational.* (Rational.fromIntInf (IntInf.fromInt k), mu))
                                in
                                  if isZero ai orelse Rational.>= (targetExp, absPrec ai) then #zero curR
                                  else coeff curR (ai, targetExp)
                                end)
                            val (ac2, cRoots) = AlgClosure.roots (curAc, psiVec)
                            fun handleRoot ((cVal, mult), (acR, bAcc)) =
                              let
                                val rNow = #ring (makeAcFieldCtx acR)
                                val (_, muDen) = ratParts mu
                                val stepSpan = Rational./ (Rational.fromIntInf (IntInf.fromInt precTerms),
                                                 Rational.fromIntInf (IntInf.fromInt (Int.max (1, muDen))))
                                val targetP = Rational.+ (mu, stepSpan)
                                val maxWorkP =
                                  Vector.foldl (fn (ai, mn) => Rational.min (mn, absPrec ai))
                                    (Rational.+ (targetP, Rational.fromIntInf (IntInf.fromInt (2 * precTerms)))) fRem
                                val termPrec = Rational.max (targetP, maxWorkP)
                                val term = fromTerms rNow {terms = [(cVal, mu)], prec = termPrec}
                                val newPrefix = add rNow (prefix, term)
                                val gShifted = shiftPoly rNow (fRem, term)
                              in
                                if mult = 1 then
                                  let
                                    val wLift = henselLiftSimple (acR, gShifted, mu, targetP)
                                    val fullBranch = add rNow (newPrefix, wLift)
                                  in
                                    (acR, (fullBranch, 1) :: bAcc)
                                  end
                                else
                                  let
                                    val (acNext, subBranches) =
                                      solveRec (acR, gShifted, newPrefix, SOME mu, depth - 1)
                                  in
                                    if null subBranches then
                                      (acNext, (newPrefix, mult) :: bAcc)
                                    else
                                      (acNext, List.revAppend (subBranches, bAcc))
                                  end
                              end
                          in
                            List.foldl handleRoot (ac2, acc) cRoots
                          end
                        val (acFinal, edgeBranches) = List.foldl processEdge (ac1, []) activeEdges
                      in
                        (acFinal, zeroBranches @ List.rev edgeBranches)
                      end
                  end
              end
          end

        val (acTrim, fTrim) = trimPoly (ac0, poly0)
        val d0 = Vector.length fTrim - 1
      in
        if d0 < 0 then
          MathError.raiseError (MathError.Domain, "PuiseuxSeries.puiseuxRoots",
            "zero polynomial has infinitely many roots")
        else if d0 = 0 then (acTrim, [])
        else
          let
            val initPrec = Rational.fromIntInf (IntInf.fromInt (precTerms * (d0 + 2)))
          in
            solveRec (acTrim, fTrim, zero initPrec, NONE, precTerms + d0 + 6)
          end
      end

  fun factor (ac0 : 'k AlgClosure.closure, poly0 : 'k AlgClosure.elt pser PolyCtx.poly, precTerms : int)
        : 'k AlgClosure.closure
          * ('k AlgClosure.elt pser * ('k AlgClosure.elt pser PolyCtx.poly * int) list) =
    let
      val r0 = #ring (makeAcFieldCtx ac0)
      val normP = Vector.map (fn s => normalize r0 (#ramif s, #valNum s, #coeffs s)) poly0
      fun top i = if i < 0 then ~1 else if isZero (Vector.sub (normP, i)) then top (i - 1) else i
      val d = top (Vector.length normP - 1)
    in
      if d < 0 then
        MathError.raiseError (MathError.Domain, "PuiseuxSeries.factor", "cannot factor zero polynomial")
      else
        let
          val lc = Vector.sub (normP, d)
        in
          if d = 0 then (ac0, (lc, []))
          else
            let
              val (ac1, rootMults) = puiseuxRoots (ac0, normP, precTerms)
              val r1 = #ring (makeAcFieldCtx ac1)
              val linFacs =
                List.map (fn (rt, mult) =>
                  let
                    val pOne = const r1 (#one r1, absPrec rt)
                  in
                    (Vector.fromList [neg r1 rt, pOne], mult)
                  end) rootMults
            in
              (ac1, (lc, linFacs))
            end
        end
    end

  (* ---- Runtime FieldCtx adapter ---- *)

  fun fieldCtx (fctx : 'a RingCtx.field_ctx) : 'a pser RingCtx.field_ctx =
    let
      val r = #ring fctx
      val defaultPrec = Rational.fromIntInf (IntInf.fromInt 16)
      val rCtx : 'a pser RingCtx.ring_ctx = {
        name = #name r ^ "{{x}}",
        isCommutative = #isCommutative r,
        characteristic = #characteristic r,
        zero = zero defaultPrec,
        one = const r (#one r, defaultPrec),
        isZero = isZero,
        equal = equal r,
        compare = fn (a, b) =>
          if equal r (a, b) then EQUAL
          else
            case Rational.compare (valuation a, valuation b) of
              EQUAL => String.compare (toString r ("x", a), toString r ("x", b))
            | ord => ord,
        toString = fn s => toString r ("x", s),
        add = add r,
        sub = sub r,
        neg = neg r,
        mul = mul r,
        fromInt = fn k => const r (#fromInt r k, defaultPrec),
        invOpt = fn s => if isZero s then NONE else SOME (inv fctx s)
      }
    in
      {
        ring = rCtx,
        inv = inv fctx,
        divF = divF fctx,
        fromRational = fn q => const r (#fromRational fctx q, defaultPrec)
      }
    end
end
