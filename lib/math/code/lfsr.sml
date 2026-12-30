(* Linear feedback shift registers (LFSRs), exact algebraic periods,
   Berlekamp-Massey linear complexity, shrinking and alternating-step
   generators, decimation, periodic correlations, and SHA-1 digests via
   `Sha1` in `lib/digest` (Magma V2.30 Chapter `H172`).

   Implements: LFSR *)
structure Lfsr :> LFSR =
struct
  structure FF = FiniteField
  structure PC = PolyCtx

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  datatype t = R of {
    f : FF.field,
    conn : FF.elt PC.poly,   (* normalized C(x) = 1 + c_1 x + ... + c_L x^L, deg = L *)
    deg : int,
    st : FF.elt vector       (* [s_0, ..., s_{L-1}] *)
  }

  type bm_result = {
    linearComplexity : int,
    connectionPoly : FF.elt PC.poly
  }

  fun gf2 () : FF.field = FF.init (z2, 1)

  fun isGf2 (f : FF.field) : bool = FF.order f = z2

  fun init (f : FF.field, connPoly : FF.elt PC.poly, initState : FF.elt vector) : t =
    let
      val rctx = #ring (FF.fieldCtx f)
      val norm = PC.normalize rctx connPoly
      val d = PC.degree norm
    in
      if d < 1 then
        MathError.raiseError (MathError.Domain, "Lfsr.init", "connection polynomial must have degree >= 1")
      else
        let
          val c0 = Vector.sub (norm, 0)
        in
          if FF.isZero c0 then
            MathError.raiseError (MathError.Domain, "Lfsr.init", "connection polynomial must have nonzero constant term")
          else if Vector.length initState <> d then
            MathError.raiseError (MathError.DimensionMismatch, "Lfsr.init", "initial state length must equal connection polynomial degree")
          else
            let
              val invC0 = FF.inv (f, c0)
              val normalized = Vector.map (fn c => FF.mul (f, c, invC0)) norm
            in
              R {f = f, conn = normalized, deg = d, st = initState}
            end
        end
    end

  fun initBits (connCoeffs : bool vector, initState : bool vector) : t =
    let
      val f2 = gf2 ()
      val o0 = FF.zero f2
      val o1 = FF.one f2
      val poly = Vector.map (fn b => if b then o1 else o0) connCoeffs
      val st = Vector.map (fn b => if b then o1 else o0) initState
    in
      init (f2, poly, st)
    end

  fun field (R {f, ...}) = f
  fun connectionPoly (R {conn, ...}) = conn
  fun state (R {st, ...}) = st
  fun degree (R {deg, ...}) = deg

  (* Recurrence: s_t + c_1 s_{t-1} + ... + c_L s_{t-L} = 0  =>  s_L = -sum_{i=1}^L c_i * s_{L-i} *)
  fun step (R {f, conn, deg, st}) : FF.elt * t =
    let
      val out = Vector.sub (st, 0)
      fun dot (i, acc) =
        if i > deg then acc
        else
          let
            val ci = Vector.sub (conn, i)
            val si = Vector.sub (st, deg - i)
          in
            if FF.isZero ci orelse FF.isZero si then dot (i + 1, acc)
            else dot (i + 1, FF.add (f, acc, FF.mul (f, ci, si)))
          end
      val nextVal = FF.neg (f, dot (1, FF.zero f))
      val nextSt = Vector.tabulate (deg, fn j => if j + 1 < deg then Vector.sub (st, j + 1) else nextVal)
    in
      (out, R {f = f, conn = conn, deg = deg, st = nextSt})
    end

  fun stepN (r : t, k : int) : FF.elt vector * t =
    if k < 0 then
      MathError.raiseError (MathError.Domain, "Lfsr.stepN", "step count must be >= 0")
    else
      let
        val () = MathBudget.checkSeriesTerms (MathBudget.default, "Lfsr.stepN", k)
        val arr = Array.array (k, FF.zero (field r))
        fun go (i, cur) =
          if i >= k then (Array.vector arr, cur)
          else
            let val (x, cur') = step cur
            in Array.update (arr, i, x); go (i + 1, cur') end
      in
        go (0, r)
      end

  fun sequence (r : t, k : int) : FF.elt vector = #1 (stepN (r, k))

  fun sequenceBits (r : t, k : int) : bool vector =
    if not (isGf2 (field r)) then
      MathError.raiseError (MathError.Domain, "Lfsr.sequenceBits", "LFSR must be defined over F_2")
    else
      Vector.map (fn x => not (FF.isZero x)) (sequence (r, k))

  (* ---- Exact algebraic period via minimal connection polynomial factorization ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then z1
    else
      let
        fun go (base, k, acc) =
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            val k' = k div 2
          in
            if k' = 0 then acc'
            else go (IntInf.* (base, base), k', acc')
          end
      in go (b, e, z1) end

  (* Order of monic irreducible polynomial fPoly over F_q (with fPoly(0) <> 0) *)
  fun irredPolyOrder (f : FF.field, fPoly : FF.elt PC.poly) : IntInf.int =
    let
      val d = PC.degree fPoly
    in
      if d <= 0 then z1
      else
        let
          val fctx = FF.fieldCtx f
          val q = FF.order f
          val maxOrd = IntInf.- (powInf (q, d), z1)
          val {factors, ...} = FactorInt.factorInt maxOrd
          val polyX = Vector.fromList [FF.zero f, FF.one f]
          val poly1 = Vector.fromList [FF.one f]
          fun reduceOrder (ord, []) = ord
            | reduceOrder (ord, (primeP, mult) :: rest) =
                let
                  fun strip (curOrd, remE) =
                    if remE <= 0 then curOrd
                    else
                      let
                        val cand = IntInf.quot (curOrd, primeP)
                        val r = PC.powMod fctx (polyX, cand, fPoly)
                      in
                        if r = poly1 then strip (cand, remE - 1)
                        else curOrd
                      end
                in
                  reduceOrder (strip (ord, mult), rest)
                end
        in
          reduceOrder (maxOrd, factors)
        end
    end

  fun period (R {f, conn, deg, st}) : IntInf.int =
    if Vector.all FF.isZero st then z1
    else
      let
        val fctx = FF.fieldCtx f
        val rctx = #ring fctx
        val ffctx = FF.finiteFieldCtx f
        (* Generating function S(x) = P(x) / C(x), where P(x) = (C(x) * S_init(x)) mod x^deg *)
        val sInit = PC.normalize rctx st
        val prodCS = PC.mul rctx (conn, sInit)
        val pNum = PC.normalize rctx (Vector.tabulate (Int.min (deg, Vector.length prodCS), fn i => Vector.sub (prodCS, i)))
        val g = PC.gcd fctx (pNum, conn)
        val cMin =
          case PC.exactDiv fctx (conn, g) of
            SOME qPoly => PC.makeMonic fctx qPoly
          | NONE => PC.makeMonic fctx conn
        val dMin = PC.degree cMin
      in
        if dMin <= 0 then z1
        else
          let
            val (_, facs) = PC.factorFiniteField ffctx cMin
            val p = FF.prime f
            (* Strip any x^e factor (transient only), compute order(f_i^e_i) = order(f_i) * p^ceil(log_p e_i) *)
            fun pPowerCeil (e : int, pw : IntInf.int) : IntInf.int =
              if IntInf.>= (pw, IntInf.fromInt e) then pw
              else pPowerCeil (e, IntInf.* (pw, p))
            fun foldOrd ([], acc) = acc
              | foldOrd ((fi, ei) :: rest, acc) =
                  if Vector.length fi > 0 andalso FF.isZero (Vector.sub (fi, 0)) then
                    foldOrd (rest, acc)
                  else
                    let
                      val ordF = irredPolyOrder (f, fi)
                      val ordPow = IntInf.* (ordF, pPowerCeil (ei, z1))
                    in
                      foldOrd (rest, FactorInt.lcm (acc, ordPow))
                    end
          in
            foldOrd (facs, z1)
          end
      end

  (* ---- Berlekamp-Massey ---- *)

  fun berlekampMassey (f : FF.field, seq : FF.elt vector) : bm_result =
    let
      val n = Vector.length seq
      val rctx = #ring (FF.fieldCtx f)
      val zeroE = FF.zero f
      val oneE = FF.one f
      fun coeffAt (p : FF.elt PC.poly, i : int) : FF.elt =
        if i >= 0 andalso i < Vector.length p then Vector.sub (p, i) else zeroE
      fun shiftScaleSub (cPoly, coef, shift, bPoly) =
        let
          val len = Int.max (Vector.length cPoly, Vector.length bPoly + shift)
        in
          PC.normalize rctx (Vector.tabulate (len, fn i =>
            let
              val ci = coeffAt (cPoly, i)
              val bi = if i >= shift then coeffAt (bPoly, i - shift) else zeroE
            in
              if FF.isZero bi then ci
              else FF.sub (f, ci, FF.mul (f, coef, bi))
            end))
        end
      fun loop (stepIdx, cPoly, bPoly, l, m, prevD) =
        if stepIdx >= n then {linearComplexity = l, connectionPoly = cPoly}
        else
          let
            fun calcD (i, acc) =
              if i > l then acc
              else
                let
                  val ci = coeffAt (cPoly, i)
                  val si = Vector.sub (seq, stepIdx - i)
                in
                  if FF.isZero ci orelse FF.isZero si then calcD (i + 1, acc)
                  else calcD (i + 1, FF.add (f, acc, FF.mul (f, ci, si)))
                end
            val d = calcD (0, zeroE)
          in
            if FF.isZero d then
              loop (stepIdx + 1, cPoly, bPoly, l, m + 1, prevD)
            else
              let
                val coef = FF.divF (f, d, prevD)
                val cNew = shiftScaleSub (cPoly, coef, m, bPoly)
              in
                if 2 * l <= stepIdx then
                  loop (stepIdx + 1, cNew, cPoly, stepIdx + 1 - l, 1, d)
                else
                  loop (stepIdx + 1, cNew, bPoly, l, m + 1, prevD)
              end
          end
    in
      loop (0, Vector.fromList [oneE], Vector.fromList [oneE], 0, 1, oneE)
    end

  fun berlekampMasseyBits (seq : bool vector) : {linearComplexity : int, connectionCoeffs : bool vector} =
    let
      val f2 = gf2 ()
      val o0 = FF.zero f2
      val o1 = FF.one f2
      val s = Vector.map (fn b => if b then o1 else o0) seq
      val {linearComplexity, connectionPoly} = berlekampMassey (f2, s)
    in
      {
        linearComplexity = linearComplexity,
        connectionCoeffs = Vector.map (fn x => not (FF.isZero x)) connectionPoly
      }
    end

  (* ---- Nonlinear generators, decimation, correlations, and SHA-1 ---- *)

  fun shrinkingGenerator {control, data, length = k, maxSteps} : bool vector =
    if not (isGf2 (field control)) orelse not (isGf2 (field data)) then
      MathError.raiseError (MathError.Domain, "Lfsr.shrinkingGenerator", "control and data LFSRs must be over F_2")
    else if k < 0 orelse maxSteps < 0 then
      MathError.raiseError (MathError.Domain, "Lfsr.shrinkingGenerator", "length and maxSteps must be >= 0")
    else
      let
        val () = MathBudget.checkSeriesTerms (MathBudget.default, "Lfsr.shrinkingGenerator", k)
        val out = Array.array (k, false)
        fun go (got, steps, ctl, dat) =
          if got >= k then Array.vector out
          else if steps >= maxSteps then
            MathError.raiseError (MathError.Budget, "Lfsr.shrinkingGenerator", "maxSteps exhausted before generating required bits")
          else
            let
              val (cBit, ctl') = step ctl
              val (dBit, dat') = step dat
            in
              if not (FF.isZero cBit) then
                (Array.update (out, got, not (FF.isZero dBit));
                 go (got + 1, steps + 1, ctl', dat'))
              else
                go (got, steps + 1, ctl', dat')
            end
      in
        go (0, 0, control, data)
      end

  fun alternatingStepGenerator {control, lfsr1, lfsr2, length = k} : bool vector =
    if not (isGf2 (field control)) orelse not (isGf2 (field lfsr1)) orelse not (isGf2 (field lfsr2)) then
      MathError.raiseError (MathError.Domain, "Lfsr.alternatingStepGenerator", "all three LFSRs must be over F_2")
    else if k < 0 then
      MathError.raiseError (MathError.Domain, "Lfsr.alternatingStepGenerator", "length must be >= 0")
    else
      let
        val () = MathBudget.checkSeriesTerms (MathBudget.default, "Lfsr.alternatingStepGenerator", k)
        val out = Array.array (k, false)
        fun initBit r = not (FF.isZero (Vector.sub (state r, 0)))
        fun go (i, ctl, r1, r2, b1, b2) =
          if i >= k then Array.vector out
          else
            let
              val (cBit, ctl') = step ctl
            in
              if not (FF.isZero cBit) then
                let
                  val (x1, r1') = step r1
                  val b1' = not (FF.isZero x1)
                in
                  Array.update (out, i, b1' <> b2);
                  go (i + 1, ctl', r1', r2, b1', b2)
                end
              else
                let
                  val (x2, r2') = step r2
                  val b2' = not (FF.isZero x2)
                in
                  Array.update (out, i, b1 <> b2');
                  go (i + 1, ctl', r1, r2', b1, b2')
                end
            end
      in
        go (0, control, lfsr1, lfsr2, initBit lfsr1, initBit lfsr2)
      end

  fun decimation (seq : 'a vector, start : int, stepSz : int) : 'a vector =
    if start < 0 orelse stepSz < 1 then
      MathError.raiseError (MathError.Domain, "Lfsr.decimation", "require start >= 0 and step >= 1")
    else
      let
        val n = Vector.length seq
      in
        if start >= n then Vector.fromList []
        else
          let val cnt = ((n - 1 - start) div stepSz) + 1
          in Vector.tabulate (cnt, fn i => Vector.sub (seq, start + i * stepSz)) end
      end

  fun periodicDecimation (seq : 'a vector, start : int, stepSz : int, count : int) : 'a vector =
    if stepSz < 1 orelse count < 0 then
      MathError.raiseError (MathError.Domain, "Lfsr.periodicDecimation", "require step >= 1 and count >= 0")
    else if count = 0 then Vector.fromList []
    else
      let
        val n = Vector.length seq
      in
        if n = 0 then
          MathError.raiseError (MathError.Domain, "Lfsr.periodicDecimation", "sequence must be non-empty")
        else
          Vector.tabulate (count, fn i => Vector.sub (seq, (start + i * stepSz) mod n))
      end

  fun crossCorrelation (a : bool vector, b : bool vector, shift : int) : int =
    let
      val n = Vector.length a
    in
      if n = 0 then
        MathError.raiseError (MathError.Domain, "Lfsr.crossCorrelation", "sequences must be non-empty")
      else if Vector.length b <> n then
        MathError.raiseError (MathError.DimensionMismatch, "Lfsr.crossCorrelation", "sequence lengths differ")
      else
        let
          val sh = shift mod n
          fun go (i, acc) =
            if i >= n then acc
            else
              let
                val ai = Vector.sub (a, i)
                val bi = Vector.sub (b, (i + sh) mod n)
              in
                go (i + 1, if ai = bi then acc + 1 else acc - 1)
              end
        in
          go (0, 0)
        end
    end

  fun autoCorrelation (seq : bool vector, shift : int) : int =
    crossCorrelation (seq, seq, shift)

  fun sha1Digest (bytes : Word8Vector.vector) : Word8Vector.vector =
    Sha1.digest bytes

  fun sha1Hex (text : string) : string =
    Sha1.finishHex (Sha1.updateString (Sha1.empty, text))
end
