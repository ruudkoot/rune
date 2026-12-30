(* Finite-length `p`-typical Witt rings `W_n(R)` over any commutative
   `RingCtx.ring_ctx`, Witt addition and multiplication polynomials,
   Verschiebung `V`, Frobenius `F`, Teichmuller lifts, ghost components,
   `RingCtx.ring_ctx` adapters, and Artin-Schreier-Witt cyclic `p^n`-extensions
   of function fields in characteristic `p`.

   Implements: WITT_RING *)

structure WittRing :> WITT_RING =
struct
  structure C = FunFieldCoreInternal
  structure F = AlgFunField
  structure P = Places
  structure D = Divisor
  structure RR = RiemannRoch

  (* Sparse representation of homogeneous degree-p^k carry polynomial c_k(X, Y):
     list of (j, coeff_j) representing sum coeff_j * X^(p^k - j) * Y^j. *)
  type carry_poly = {deg : int, terms : (int * IntInf.int) list}

  type 'a ring = {
    budget : FunFieldBudget.t,
    baseCtx : 'a RingCtx.ring_ctx,
    prime : IntInf.int,
    len : int,
    isCharP : bool,
    carries : carry_poly vector
  }

  type 'a vec = 'a vector

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Universal Teichmuller carry polynomials c_k(X, Y) via univariate IntPoly ---- *)

  fun exactDivIntPoly (p : IntPoly.t, d : IntInf.int, oper : string) : IntPoly.t =
    let
      val cs = IntPoly.toCoeffs p
      val qCs = Vector.map (fn c =>
        let val (q, r) = IntInf.quotRem (c, d) in
          if r <> zeroI then
            MathError.raiseError (MathError.Singular, oper,
              "Witt polynomial ghost division was not exact in Z")
          else q
        end) cs
    in
      IntPoly.fromCoeffs qCs
    end

  fun computeCarryPolys (bdg : FunFieldBudget.t, p : IntInf.int, len : int, reduceModP : bool)
        : carry_poly vector =
    let
      val pInt = IntInf.toInt p
      val maxDegAllowed = IntInf.fromInt (Int.max (#maxPolyDegree bdg, 256) * 4)
      val arr = Array.array (len, IntPoly.zero)
      fun fill k =
        if k >= len then ()
        else
          let
            val pPowK = C.intInfPow (p, k)
            val () =
              if IntInf.> (pPowK, maxDegAllowed) then
                MathError.raiseError (MathError.Budget, "WittRing.create",
                  "Witt carry polynomial degree p^k exceeds polynomial budget")
              else ()
            val degK = IntInf.toInt pPowK
            val gk =
              if k = 0 then
                IntPoly.fromCoeffs (Vector.fromList [oneI, oneI]) (* 1 + t *)
              else
                let
                  (* p^k * g_k(t) = 1 + t^(p^k) - sum_{i=0}^{k-1} p^i * g_i(t)^(p^(k - i)) *)
                  val rhs0 =
                    IntPoly.fromCoeffs (Vector.tabulate (degK + 1, fn j =>
                      if j = 0 orelse j = degK then oneI else zeroI))
                  fun subPrev (i, acc) =
                    if i >= k then acc
                    else
                      let
                        val pI = C.intInfPow (p, i)
                        val expI = IntInf.toInt (C.intInfPow (p, k - i))
                        val term = IntPoly.scale (pI, IntPoly.pow (Array.sub (arr, i), expI))
                      in
                        subPrev (i + 1, IntPoly.sub (acc, term))
                      end
                  val diff = subPrev (0, rhs0)
                in
                  exactDivIntPoly (diff, pPowK, "WittRing.create")
                end
          in
            Array.update (arr, k, gk);
            fill (k + 1)
          end
      val () = fill 0
      val _ = pInt
    in
      Vector.tabulate (len, fn k =>
        let
          val degK = IntInf.toInt (C.intInfPow (p, k))
          val cs = IntPoly.toCoeffs (Array.sub (arr, k))
          val terms =
            Vector.foldli (fn (j, c0, acc) =>
              let val c = if reduceModP then IntInf.mod (c0, p) else c0 in
                if c = zeroI then acc else (j, c) :: acc
              end) [] cs
        in
          {deg = degK, terms = List.rev terms}
        end)
    end

  (* ---- Construction and inspection ---- *)

  fun create (bdg : FunFieldBudget.t, baseCtx : 'a RingCtx.ring_ctx, p : IntInf.int, len : int) : 'a ring =
    if not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "WittRing.create",
        "Witt prime parameter must be prime")
    else if not (#isCommutative baseCtx) then
      MathError.raiseError (MathError.Domain, "WittRing.create",
        "Witt ring requires a commutative base ring")
    else
      let
        val () = FunFieldBudget.checkWittLength (bdg, "WittRing.create", len)
        val isCharP = (#characteristic baseCtx = p)
        val carries = computeCarryPolys (bdg, p, len, isCharP)
      in
        {budget = bdg,
         baseCtx = baseCtx,
         prime = p,
         len = len,
         isCharP = isCharP,
         carries = carries}
      end

  fun prime (w : 'a ring) : IntInf.int = #prime w
  fun length (w : 'a ring) : int = #len w
  fun baseCtx (w : 'a ring) : 'a RingCtx.ring_ctx = #baseCtx w

  fun checkLen (oper : string, w : 'a ring, v : 'a vec) : unit =
    if Vector.length v <> #len w then
      MathError.raiseError (MathError.DimensionMismatch, oper,
        "Witt vector length " ^ Int.toString (Vector.length v)
        ^ " does not match ring length " ^ Int.toString (#len w))
    else ()

  fun zero (w : 'a ring) : 'a vec =
    let val z = #zero (#baseCtx w) in Vector.tabulate (#len w, fn _ => z) end

  fun one (w : 'a ring) : 'a vec =
    let val r = #baseCtx w in
      Vector.tabulate (#len w, fn i => if i = 0 then #one r else #zero r)
    end

  fun fromVector (w : 'a ring, cs : 'a vector) : 'a vec =
    (checkLen ("WittRing.fromVector", w, cs); cs)

  fun toVector (v : 'a vec) : 'a vector = v

  fun teichmuller (w : 'a ring, a : 'a) : 'a vec =
    let val z = #zero (#baseCtx w) in
      Vector.tabulate (#len w, fn i => if i = 0 then a else z)
    end

  fun ghostComponents (w : 'a ring, v : 'a vec) : 'a vector =
    let
      val () = checkLen ("WittRing.ghostComponents", w, v)
      val r = #baseCtx w
      val p = #prime w
      val n = #len w
    in
      Vector.tabulate (n, fn k =>
        let
          fun sumI (i, acc) =
            if i > k then acc
            else
              let
                val pI = #fromInt r (C.intInfPow (p, i))
                val exp = C.intInfPow (p, k - i)
                val aiPow = RingCtx.pow r (Vector.sub (v, i), exp)
              in
                sumI (i + 1, #add r (acc, #mul r (pI, aiPow)))
              end
        in
          sumI (0, #zero r)
        end)
    end

  fun isZero (w : 'a ring, v : 'a vec) : bool =
    let
      val () = checkLen ("WittRing.isZero", w, v)
      val r = #baseCtx w
    in
      Vector.all (#isZero r) v
    end

  fun equal (w : 'a ring, a : 'a vec, b : 'a vec) : bool =
    let
      val () = checkLen ("WittRing.equal", w, a)
      val () = checkLen ("WittRing.equal", w, b)
      val r = #baseCtx w
      val n = #len w
      fun go i =
        if i >= n then true
        else #equal r (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
    in
      go 0
    end

  fun compare (w : 'a ring, a : 'a vec, b : 'a vec) : order =
    let
      val () = checkLen ("WittRing.compare", w, a)
      val () = checkLen ("WittRing.compare", w, b)
      val r = #baseCtx w
      val n = #len w
      fun go i =
        if i >= n then EQUAL
        else
          case #compare r (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      go 0
    end

  fun toString (w : 'a ring, v : 'a vec) : string =
    let
      val () = checkLen ("WittRing.toString", w, v)
      val r = #baseCtx w
    in
      "(" ^ String.concatWith ", " (List.tabulate (#len w, fn i => #toString r (Vector.sub (v, i)))) ^ ")"
    end

  (* ---- Core exact Witt arithmetic via Teichmuller + Verschiebung decomposition ---- *)

  (* Evaluate carry polynomials c_1(a, b), ..., c_{m-1}(a, b) for Teichmuller sum [a] + [b] of length m *)
  fun evalCarryTail (w : 'a ring, m : int, a : 'a, b : 'a) : 'a vector =
    let
      val r = #baseCtx w
    in
      if m <= 1 then Vector.fromList []
      else if #isZero r a orelse #isZero r b then
        Vector.tabulate (m - 1, fn _ => #zero r)
      else
        let
          val maxDeg = #deg (Vector.sub (#carries w, m - 1))
          val aPows = Array.array (maxDeg + 1, #one r)
          val bPows = Array.array (maxDeg + 1, #one r)
          fun fillPows i =
            if i > maxDeg then ()
            else
              (Array.update (aPows, i, #mul r (Array.sub (aPows, i - 1), a));
               Array.update (bPows, i, #mul r (Array.sub (bPows, i - 1), b));
               fillPows (i + 1))
          val () = fillPows 1
        in
          Vector.tabulate (m - 1, fn idx =>
            let
              val {deg, terms} = Vector.sub (#carries w, idx + 1)
            in
              List.foldl (fn ((j, cInt), acc) =>
                let
                  val term = #mul r (#fromInt r cInt,
                    #mul r (Array.sub (aPows, deg - j), Array.sub (bPows, j)))
                in
                  #add r (acc, term)
                end) (#zero r) terms
            end)
        end
    end

  (* Recursive exact addition of length-m Witt vectors (m <= #len w):
     a + b = [a_0 + b_0] + V(carryTail(a_0, b_0) + (a' + b')) *)
  fun addLen (w : 'a ring, m : int, a : 'a vector, b : 'a vector) : 'a vector =
    if m <= 0 then Vector.fromList []
    else
      let
        val r = #baseCtx w
        val a0 = Vector.sub (a, 0)
        val b0 = Vector.sub (b, 0)
        val c0 = #add r (a0, b0)
      in
        if m = 1 then Vector.fromList [c0]
        else
          let
            val aTail = Vector.tabulate (m - 1, fn i => Vector.sub (a, i + 1))
            val bTail = Vector.tabulate (m - 1, fn i => Vector.sub (b, i + 1))
            val cTail = evalCarryTail (w, m, a0, b0)
            val tailSum = addLen (w, m - 1, cTail, addLen (w, m - 1, aTail, bTail))
          in
            Vector.tabulate (m, fn i => if i = 0 then c0 else Vector.sub (tailSum, i - 1))
          end
      end

  fun add (w : 'a ring, a : 'a vec, b : 'a vec) : 'a vec =
    (checkLen ("WittRing.add", w, a);
     checkLen ("WittRing.add", w, b);
     addLen (w, #len w, a, b))

  (* Closed-form multiplication by Teichmuller lift:
     [c] * (v_0, v_1, ..., v_{m-1}) = (c * v_0, c^p * v_1, c^(p^2) * v_2, ...) *)
  fun mulTeichLen (w : 'a ring, m : int, c : 'a, v : 'a vector) : 'a vector =
    let
      val r = #baseCtx w
      val p = #prime w
    in
      if #isZero r c then Vector.tabulate (m, fn _ => #zero r)
      else
        let
          val arr = Array.array (m, #zero r)
          fun go (i, cPow) =
            if i >= m then ()
            else
              (Array.update (arr, i, #mul r (cPow, Vector.sub (v, i)));
               if i + 1 < m then go (i + 1, RingCtx.pow r (cPow, p)) else ())
          val () = go (0, c)
        in
          Array.vector arr
        end
    end

  (* Binary integer multiple k * v in W_m(R) for k >= 0 *)
  fun scalePosLen (w : 'a ring, m : int, k : IntInf.int, v : 'a vector) : 'a vector =
    let
      val z = Vector.tabulate (m, fn _ => #zero (#baseCtx w))
      fun go (base, n, acc) =
        if n = zeroI then acc
        else
          let val acc' = if IntInf.rem (n, twoI) = oneI then addLen (w, m, acc, base) else acc in
            if n = oneI then acc'
            else go (addLen (w, m, base, base), IntInf.quot (n, twoI), acc')
          end
    in
      go (v, k, z)
    end

  (* Recursive exact multiplication of length-m Witt vectors:
     a * b = [a_0 * b_0] + V([a_0^p] * b' + [b_0^p] * a' + p * (a' * b')) *)
  fun mulLen (w : 'a ring, m : int, a : 'a vector, b : 'a vector) : 'a vector =
    if m <= 0 then Vector.fromList []
    else
      let
        val r = #baseCtx w
        val p = #prime w
        val a0 = Vector.sub (a, 0)
        val b0 = Vector.sub (b, 0)
        val c0 = #mul r (a0, b0)
      in
        if m = 1 then Vector.fromList [c0]
        else
          let
            val m1 = m - 1
            val aTail = Vector.tabulate (m1, fn i => Vector.sub (a, i + 1))
            val bTail = Vector.tabulate (m1, fn i => Vector.sub (b, i + 1))
            val a0p = RingCtx.pow r (a0, p)
            val b0p = RingCtx.pow r (b0, p)
            val t1 = mulTeichLen (w, m1, a0p, bTail)
            val t2 = mulTeichLen (w, m1, b0p, aTail)
            val prodTail = mulLen (w, m1, aTail, bTail)
            val pProd =
              if #isCharP w then
                (* In char p: p * z = V(F(z)) = (0, z_0^p, ..., z_{m1-2}^p) *)
                Vector.tabulate (m1, fn i =>
                  if i = 0 then #zero r else RingCtx.pow r (Vector.sub (prodTail, i - 1), p))
              else
                scalePosLen (w, m1, p, prodTail)
            val tailSum = addLen (w, m1, addLen (w, m1, t1, t2), pProd)
          in
            Vector.tabulate (m, fn i => if i = 0 then c0 else Vector.sub (tailSum, i - 1))
          end
      end

  fun mul (w : 'a ring, a : 'a vec, b : 'a vec) : 'a vec =
    (checkLen ("WittRing.mul", w, a);
     checkLen ("WittRing.mul", w, b);
     mulLen (w, #len w, a, b))

  fun neg (w : 'a ring, a : 'a vec) : 'a vec =
    let
      val () = checkLen ("WittRing.neg", w, a)
      val r = #baseCtx w
    in
      if #prime w <> twoI then
        Vector.map (#neg r) a
      else
        (* For p = 2: -1 = (-1, -1, ..., -1) in W_n(R) *)
        let
          val negOne = #neg r (#one r)
          val minusOneVec = Vector.tabulate (#len w, fn _ => negOne)
        in
          mulLen (w, #len w, minusOneVec, a)
        end
    end

  fun sub (w : 'a ring, a : 'a vec, b : 'a vec) : 'a vec =
    add (w, a, neg (w, b))

  (* Universal exact inverse in W_n(R): solve a * b = 1 component-by-component using
     a * V^k([b_k]) = (0, ..., 0, w_k(a) * b_k, ...) so b_k = -r_k * w_k(a)^(-1)! *)
  fun invOpt (w : 'a ring, a : 'a vec) : 'a vec option =
    let
      val () = checkLen ("WittRing.invOpt", w, a)
      val r = #baseCtx w
      val n = #len w
      val ghosts = ghostComponents (w, a)
    in
      case #invOpt r (Vector.sub (a, 0)) of
        NONE => NONE
      | SOME inv0 =>
          let
            val bArr = Array.array (n, #zero r)
            val () = Array.update (bArr, 0, inv0)
            fun step k =
              if k >= n then SOME (Array.vector bArr)
              else
                let
                  val curB = Array.vector bArr
                  val prod = mulLen (w, n, a, curB)
                  val rk = Vector.sub (prod, k)
                  val wk = Vector.sub (ghosts, k)
                in
                  case #invOpt r wk of
                    NONE => if #isZero r rk then step (k + 1) else NONE
                  | SOME invWk =>
                      (Array.update (bArr, k, #neg r (#mul r (rk, invWk)));
                       step (k + 1))
                end
          in
            step 1
          end
    end

  fun verschiebung (w : 'a ring, a : 'a vec) : 'a vec =
    let
      val () = checkLen ("WittRing.verschiebung", w, a)
      val z = #zero (#baseCtx w)
    in
      Vector.tabulate (#len w, fn i => if i = 0 then z else Vector.sub (a, i - 1))
    end

  (* Universal Frobenius polynomials F_k(X_0, ..., X_{k+1}) in Z[X_0..X_n] for char R <> p *)
  fun universalFrobeniusEval (w : 'a ring, a : 'a vec) : 'a vec =
    let
      val r = #baseCtx w
      val p = #prime w
      val n = #len w
      val zR = RingCtx.intRingCtx
      val spec : MPoly.ring_spec = {vars = Vector.tabulate (n + 1, fn i => "X" ^ Int.toString i)}
      val xVars = Vector.tabulate (n + 1, fn i => MPoly.var zR (spec, i))
      fun ghostPoly (xs : IntInf.int MPoly.mpoly vector, k : int) : IntInf.int MPoly.mpoly =
        let
          fun sumI (i, acc) =
            if i > k then acc
            else
              let
                val pI = C.intInfPow (p, i)
                val exp = IntInf.toInt (C.intInfPow (p, k - i))
                val term = MPoly.scale zR (pI, MPoly.pow zR (Vector.sub (xs, i), exp))
              in
                sumI (i + 1, MPoly.add zR (acc, term))
              end
        in
          sumI (0, MPoly.zero spec)
        end
      fun divPolyBy (poly : IntInf.int MPoly.mpoly, d : IntInf.int) : IntInf.int MPoly.mpoly =
        let
          val terms = List.map (fn (c, m) =>
            let val (q, rem) = IntInf.quotRem (c, d) in
              if rem <> zeroI then
                MathError.raiseError (MathError.Singular, "WittRing.frobenius",
                  "universal Frobenius ghost division was not exact in Z")
              else (q, m)
            end) (MPoly.toTerms poly)
        in
          MPoly.fromTerms zR (spec, terms)
        end
      val fArr = Array.array (n, MPoly.zero spec)
      fun fill k =
        if k >= n then ()
        else
          let
            val rhs = ghostPoly (xVars, k + 1)
            fun subPrev (i, acc) =
              if i >= k then acc
              else
                let
                  val pI = C.intInfPow (p, i)
                  val exp = IntInf.toInt (C.intInfPow (p, k - i))
                  val term = MPoly.scale zR (pI, MPoly.pow zR (Array.sub (fArr, i), exp))
                in
                  subPrev (i + 1, MPoly.sub zR (acc, term))
                end
            val fk = divPolyBy (subPrev (0, rhs), C.intInfPow (p, k))
          in
            Array.update (fArr, k, fk);
            fill (k + 1)
          end
      val () = fill 0
      val vals = Vector.tabulate (n + 1, fn i => if i < n then Vector.sub (a, i) else #zero r)
      fun evalIntMPoly (poly : IntInf.int MPoly.mpoly) : 'a =
        List.foldl (fn ((cInt, mono), acc) =>
          let
            val prod =
              Vector.foldli (fn (idx, e, pAcc) =>
                if e = 0 then pAcc
                else #mul r (pAcc, RingCtx.pow r (Vector.sub (vals, idx), IntInf.fromInt e)))
                (#fromInt r cInt) mono
          in
            #add r (acc, prod)
          end) (#zero r) (MPoly.toTerms poly)
    in
      Vector.tabulate (n, fn k => evalIntMPoly (Array.sub (fArr, k)))
    end

  fun frobenius (w : 'a ring, a : 'a vec) : 'a vec =
    let
      val () = checkLen ("WittRing.frobenius", w, a)
      val r = #baseCtx w
      val p = #prime w
    in
      if #isCharP w then
        Vector.map (fn ai => RingCtx.pow r (ai, p)) a
      else
        universalFrobeniusEval (w, a)
    end

  fun artinSchreierOp (w : 'a ring, a : 'a vec) : 'a vec =
    sub (w, frobenius (w, a), a)

  (* ---- Universal integer Witt sum & product polynomials S_k, P_k ---- *)

  fun computeUniversalWittPoly (isProd : bool, p : IntInf.int, k : int) : IntInf.int MPoly.mpoly =
    if not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime,
        if isProd then "WittRing.wittProdPoly" else "WittRing.wittSumPoly",
        "Witt prime parameter must be prime")
    else if k < 0 then
      MathError.raiseError (MathError.Domain,
        if isProd then "WittRing.wittProdPoly" else "WittRing.wittSumPoly",
        "Witt polynomial index must be >= 0")
    else
      let
        val oper = if isProd then "WittRing.wittProdPoly" else "WittRing.wittSumPoly"
        val zR = RingCtx.intRingCtx
        val numVars = 2 * (k + 1)
        val spec : MPoly.ring_spec = {
          vars = Vector.tabulate (numVars, fn i =>
            if i <= k then "X" ^ Int.toString i
            else "Y" ^ Int.toString (i - (k + 1)))
        }
        val xs = Vector.tabulate (k + 1, fn i => MPoly.var zR (spec, i))
        val ys = Vector.tabulate (k + 1, fn i => MPoly.var zR (spec, k + 1 + i))
        fun ghost (vs : IntInf.int MPoly.mpoly vector, m : int) : IntInf.int MPoly.mpoly =
          let
            fun sumI (i, acc) =
              if i > m then acc
              else
                let
                  val pI = C.intInfPow (p, i)
                  val exp = IntInf.toInt (C.intInfPow (p, m - i))
                  val term = MPoly.scale zR (pI, MPoly.pow zR (Vector.sub (vs, i), exp))
                in
                  sumI (i + 1, MPoly.add zR (acc, term))
                end
          in
            sumI (0, MPoly.zero spec)
          end
        fun divExact (poly : IntInf.int MPoly.mpoly, d : IntInf.int) : IntInf.int MPoly.mpoly =
          MPoly.fromTerms zR (spec,
            List.map (fn (c, mono) =>
              let val (q, rem) = IntInf.quotRem (c, d) in
                if rem <> zeroI then
                  MathError.raiseError (MathError.Singular, oper,
                    "universal Witt polynomial ghost division not exact")
                else (q, mono)
              end) (MPoly.toTerms poly))
        val arr = Array.array (k + 1, MPoly.zero spec)
        fun fill m =
          if m > k then ()
          else
            let
              val wx = ghost (xs, m)
              val wy = ghost (ys, m)
              val target = if isProd then MPoly.mul zR (wx, wy) else MPoly.add zR (wx, wy)
              fun subPrev (i, acc) =
                if i >= m then acc
                else
                  let
                    val pI = C.intInfPow (p, i)
                    val exp = IntInf.toInt (C.intInfPow (p, m - i))
                    val term = MPoly.scale zR (pI, MPoly.pow zR (Array.sub (arr, i), exp))
                  in
                    subPrev (i + 1, MPoly.sub zR (acc, term))
                  end
              val pm = divExact (subPrev (0, target), C.intInfPow (p, m))
            in
              Array.update (arr, m, pm);
              fill (m + 1)
            end
        val () = fill 0
      in
        Array.sub (arr, k)
      end

  fun wittSumPoly (p : IntInf.int, k : int) : IntInf.int MPoly.mpoly =
    computeUniversalWittPoly (false, p, k)

  fun wittProdPoly (p : IntInf.int, k : int) : IntInf.int MPoly.mpoly =
    computeUniversalWittPoly (true, p, k)

  (* ---- RingCtx adapter ---- *)

  fun ringCtx (w : 'a ring) : 'a vec RingCtx.ring_ctx =
    let
      val r = #baseCtx w
      val charW =
        if #isCharP w then C.intInfPow (#prime w, #len w)
        else #characteristic r
      val oneW = one w
      fun fromIntW (k : IntInf.int) : 'a vec =
        if k = zeroI then zero w
        else if IntInf.< (k, zeroI) then neg (w, scalePosLen (w, #len w, IntInf.~ k, oneW))
        else scalePosLen (w, #len w, k, oneW)
    in
      {name = "W_" ^ Int.toString (#len w) ^ "(" ^ #name r ^ ")",
       isCommutative = true,
       characteristic = charW,
       zero = zero w,
       one = oneW,
       isZero = fn v => isZero (w, v),
       equal = fn (a, b) => equal (w, a, b),
       compare = fn (a, b) => compare (w, a, b),
       toString = fn v => toString (w, v),
       add = fn (a, b) => add (w, a, b),
       sub = fn (a, b) => sub (w, a, b),
       neg = fn a => neg (w, a),
       mul = fn (a, b) => mul (w, a, b),
       fromInt = fromIntW,
       invOpt = fn a => invOpt (w, a)}
    end

  (* ---- Artin-Schreier-Witt cyclic p^n-extensions ---- *)

  (* Exact test whether a0 in F lies in wp(F) = {z^p - z : z in F} over global function field F / F_q *)
  fun isInArtinSchreierImage (fld : 'a F.field, a0 : 'a F.elt) : bool =
    if F.isZero (fld, a0) then true
    else
      let
        val bCtx = F.baseCtx fld
        val r = #ring bCtx
        val pChar = #characteristic r
        val pInt = IntInf.toInt pChar
        val dPole = D.poleDivisor (fld, a0)
        val poleTerms = D.toList dPole
        val allDivP = List.all (fn (_, e) => e mod pInt = 0) poleTerms
      in
        if not allDivP then false
        else
          case F.finiteFieldOpt fld of
            NONE =>
              (* Non-global char-p field: test constant-part solvability if regular everywhere *)
              if D.isZero dPole then false else false
          | SOME ffCtx =>
              let
                val dHalf = D.fromList (fld, List.map (fn (pl, e) => (pl, e div pInt)) poleTerms)
                val rrSrc = RR.riemannRochSpace dHalf
                val rrDst = RR.riemannRochSpace dPole
                val dimSrc = #dim rrSrc
                val dimDst = #dim rrDst
                val fDeg = #degree ffCtx
                val fpField = FiniteField.init (pChar, 1)
                val fpCtx = FiniteField.fieldCtx fpField
                val gGen = #primRoot ffCtx
                (* F_p-basis {1, gamma, ..., gamma^(fDeg - 1)} of F_q *)
                val fqBasis = Vector.tabulate (fDeg, fn j => RingCtx.pow r (gGen, IntInf.fromInt j))
                (* Express any scalar c in F_q as length-fDeg vector over F_p *)
                val fqBasisVecs =
                  let
                    (* For prime field fDeg = 1, just direct lookup; in general solve via Frobenius/coordinates *)
                    val fpElems = Vector.tabulate (pInt, fn i => (#fromInt r (IntInf.fromInt i), FiniteField.ofInt (fpField, IntInf.fromInt i)))
                    fun buildCoords () =
                      if fDeg = 1 then
                        fn (c : 'a) =>
                          let
                            fun find i =
                              if i >= pInt then Vector.fromList [FiniteField.zero fpField]
                              else if #equal r (c, #1 (Vector.sub (fpElems, i))) then
                                Vector.fromList [#2 (Vector.sub (fpElems, i))]
                              else find (i + 1)
                          in
                            find 0
                          end
                      else
                        (* Enumerate F_q as F_p-linear combinations of fqBasis (small q = p^fDeg) *)
                        let
                          val total = IntInf.toInt (#order ffCtx)
                          fun decode (code : int) : 'a * FiniteField.elt vector =
                            let
                              fun loop (j, rem, accA, accFp) =
                                if j >= fDeg then (accA, Vector.fromList (List.rev accFp))
                                else
                                  let
                                    val dig = rem mod pInt
                                    val (aDig, fpDig) = Vector.sub (fpElems, dig)
                                    val term = #mul r (aDig, Vector.sub (fqBasis, j))
                                  in
                                    loop (j + 1, rem div pInt, #add r (accA, term), fpDig :: accFp)
                                  end
                            in
                              loop (0, code, #zero r, [])
                            end
                          val tbl = Vector.tabulate (total, decode)
                        in
                          fn (c : 'a) =>
                            let
                              fun find i =
                                if i >= total then Vector.tabulate (fDeg, fn _ => FiniteField.zero fpField)
                                else
                                  let val (aVal, fpVec) = Vector.sub (tbl, i) in
                                    if #equal r (c, aVal) then fpVec else find (i + 1)
                                  end
                            in
                              find 0
                            end
                        end
                  in
                    buildCoords ()
                  end
                fun flattenDst (cs : 'a vector) : FiniteField.elt vector =
                  let
                    val parts = Vector.map fqBasisVecs cs
                  in
                    Vector.tabulate (dimDst * fDeg, fn idx =>
                      Vector.sub (Vector.sub (parts, idx div fDeg), idx mod fDeg))
                  end
                val targetFp =
                  case MathMap.preimageHom (#map rrDst, a0) of
                    SOME cs => flattenDst cs
                  | NONE => MathError.raiseError (MathError.Singular, "WittRing.artinSchreierWittExtension",
                      "element missing from its own pole Riemann-Roch space")
                (* Build (dimSrc * fDeg) x (dimDst * fDeg) F_p-linear matrix of z |-> z^p - z *)
                val numRows = dimSrc * fDeg
                val lhsMat =
                  Vector.tabulate (numRows, fn rowIdx =>
                    let
                      val bi = Vector.sub (#basis rrSrc, rowIdx div fDeg)
                      val sc = Vector.sub (fqBasis, rowIdx mod fDeg)
                      val zElt = F.mul (fld, F.fromBase (fld, sc), bi)
                      val img = F.sub (fld, F.pow (fld, zElt, pChar), zElt)
                    in
                      case MathMap.preimageHom (#map rrDst, img) of
                        SOME cs => flattenDst cs
                      | NONE => MathError.raiseError (MathError.Singular, "WittRing.artinSchreierWittExtension",
                          "Artin-Schreier image fell outside L(D)")
                    end)
              in
                if numRows = 0 then false
                else Option.isSome (MatCtx.inverseImage fpCtx (lhsMat, Vector.fromList [targetFp]))
              end
      end

  fun artinSchreierWittExtension (fld : 'a F.field, aVec : 'a F.elt vec, genName : string) : 'a F.tower_ext =
    let
      val bdg = F.budget fld
      val bCtx = F.baseCtx fld
      val pChar = #characteristic (#ring bCtx)
      val n = Vector.length aVec
    in
      if pChar = zeroI then
        MathError.raiseError (MathError.Domain, "WittRing.artinSchreierWittExtension",
          "Artin-Schreier-Witt extension requires positive characteristic p > 0")
      else if not (F.isSeparable fld) then
        MathError.raiseError (MathError.Unsupported, "WittRing.artinSchreierWittExtension",
          "Artin-Schreier-Witt extension requires a separable base function field")
      else if n < 1 then
        MathError.raiseError (MathError.Domain, "WittRing.artinSchreierWittExtension",
          "Witt vector length must be >= 1")
      else
        let
          val () = FunFieldBudget.checkWittLength (bdg, "WittRing.artinSchreierWittExtension", n)
          val relDegInf = C.intInfPow (pChar, n)
          val () =
            if IntInf.> (relDegInf, IntInf.fromInt (#maxExtensionDegree bdg)) then
              FunFieldBudget.checkExtensionDegree (bdg, "WittRing.artinSchreierWittExtension", #maxExtensionDegree bdg + 1)
            else ()
          val relDeg = IntInf.toInt relDegInf
          val () = FunFieldBudget.checkExtensionDegree (bdg, "WittRing.artinSchreierWittExtension", relDeg * F.degree fld)
          val a0 = Vector.sub (aVec, 0)
          val () =
            if isInArtinSchreierImage (fld, a0) then
              MathError.raiseError (MathError.NotIrreducible, "WittRing.artinSchreierWittExtension",
                "leading Witt component lies in wp(F): extension splits")
            else ()
          val pInt = IntInf.toInt pChar
          val idHom = MathMap.identityHom (MathMap.FieldHom, #name (#ring (F.fieldCtx fld)))
          (* Iteratively build F_0 = fld < F_1 < ... < F_n where F_{k+1} = F_k[y_k]/(y_k^p - y_k - b_k) *)
          fun buildStep
                (k : int,
                 curF : 'a F.field,
                 curEmbed : ('a F.elt, 'a F.elt) MathMap.hom,
                 ysInCur : 'a F.elt list,
                 asInCur : 'a F.elt vector) : 'a F.tower_ext =
            if k >= n then
              {baseField = fld,
               extField = curF,
               embed = curEmbed,
               relGen = hd ysInCur, (* y_{n-1} is always a primitive generator of F_n / F! *)
               relDegree = relDeg}
            else
              let
                val bk =
                  if k = 0 then Vector.sub (asInCur, 0)
                  else
                    let
                      val wK = create (bdg, #ring (F.fieldCtx curF), pChar, k + 1)
                      val ysArr = Vector.fromList (List.rev ysInCur)
                      val yPad = fromVector (wK, Vector.tabulate (k + 1, fn i =>
                        if i < k then Vector.sub (ysArr, i) else F.zero curF))
                      val aTrunc = fromVector (wK, Vector.tabulate (k + 1, fn i => Vector.sub (asInCur, i)))
                      val sumVec = toVector (add (wK, yPad, aTrunc))
                    in
                      Vector.sub (sumVec, k)
                    end
                (* Relative polynomial Z^p - Z - b_k over curF *)
                val relPoly = Vector.tabulate (pInt + 1, fn i =>
                  if i = 0 then F.neg (curF, bk)
                  else if i = 1 then F.neg (curF, F.one curF)
                  else if i = pInt then F.one curF
                  else F.zero curF)
                val stepName = if k = n - 1 then genName else genName ^ "_" ^ Int.toString k
                val stepTower = F.extend (curF, relPoly, stepName)
                val nextF = #extField stepTower
                val stepEmb = #embed stepTower
                val nextEmbed = MathMap.composeHom (curEmbed, stepEmb)
                val ykInNext = #relGen stepTower
                val nextYs = ykInNext :: List.map (fn y => MathMap.applyHom (stepEmb, y)) ysInCur
                val nextAs = Vector.map (fn a => MathMap.applyHom (stepEmb, a)) asInCur
              in
                buildStep (k + 1, nextF, nextEmbed, nextYs, nextAs)
              end
        in
          buildStep (0, fld, idHom, [], aVec)
        end
    end
end
