(* Constructive algebraic closure `Kbar` over any exact `RingCtx.field_ctx`
   using immutable D5 / Steel dynamic triangular splitting systems, exact
   Cantor-Zassenhaus (char p) and Berlekamp-Zassenhaus (char 0) univariate
   factorization, Kronecker minimal polynomials, and primitive-element
   simplification with zero hidden mutable state. *)

structure AlgClosure :> ALG_CLOSURE =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* Recursive dense multivariate polynomial ordered by ascending var id `v >= 0`.
     Invariant: `Poly (v, cs)` has `Vector.length cs >= 2`, top coeff nonzero,
     and every coefficient only contains variables `< v`. *)
  datatype 'k poly =
      Const of 'k
    | Poly of int * 'k poly vector

  type 'k elt = 'k poly

  type 'k closure = {
    budget : MathBudget.t,
    base : 'k RingCtx.field_ctx,
    nextVar : int,
    tri : (int * 'k poly vector) list,
    substs : (int * 'k poly) list
  }

  datatype ('k, 'a) split_result =
      Resolved of 'k closure * 'a
    | Split of ('k closure * 'a) list

  (* ---- Base-field univariate helpers ---- *)

  fun trimK (fctx : 'k RingCtx.field_ctx) (v : 'k vector) : 'k vector =
    let
      val r = #ring fctx
      fun findTop i =
        if i < 0 then ~1
        else if #isZero r (Vector.sub (v, i)) then findTop (i - 1)
        else i
      val top = findTop (Vector.length v - 1)
    in
      if top < 0 then Vector.fromList []
      else if top = Vector.length v - 1 then v
      else Vector.tabulate (top + 1, fn i => Vector.sub (v, i))
    end

  fun makeMonicK (fctx : 'k RingCtx.field_ctx) (v0 : 'k vector) : 'k vector =
    let
      val v = trimK fctx v0
      val len = Vector.length v
    in
      if len = 0 then v
      else
        let
          val r = #ring fctx
          val lc = Vector.sub (v, len - 1)
        in
          if #equal r (lc, #one r) then v
          else
            let val invLc = #inv fctx lc
            in Vector.map (fn c => #mul r (c, invLc)) v end
        end
    end

  (* ---- Exact Z[x] and F_p[x] factorization for Q and F_p base fields ---- *)

  local
    val zeroZ : IntInf.int vector = Vector.fromList []
    val oneZ : IntInf.int vector = Vector.fromList [oneI]

    fun trimZ (v : IntInf.int vector) : IntInf.int vector =
      let
        fun findTop i =
          if i < 0 then ~1
          else if Vector.sub (v, i) = zeroI then findTop (i - 1)
          else i
        val top = findTop (Vector.length v - 1)
      in
        if top < 0 then zeroZ
        else if top = Vector.length v - 1 then v
        else Vector.tabulate (top + 1, fn i => Vector.sub (v, i))
      end

    fun coeffZ (v : IntInf.int vector, i : int) : IntInf.int =
      if i < Vector.length v then Vector.sub (v, i) else zeroI

    fun trimModP (m : IntInf.int, v : IntInf.int vector) : IntInf.int vector =
      trimZ (Vector.map (fn c => IntInf.mod (c, m)) v)

    fun addModP (m : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
      let val n = Int.max (Vector.length a, Vector.length b)
      in trimZ (Vector.tabulate (n, fn i => IntInf.mod (IntInf.+ (coeffZ (a, i), coeffZ (b, i)), m))) end

    fun subModP (m : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
      let val n = Int.max (Vector.length a, Vector.length b)
      in trimZ (Vector.tabulate (n, fn i => IntInf.mod (IntInf.- (coeffZ (a, i), coeffZ (b, i)), m))) end

    fun scaleModP (m : IntInf.int, c : IntInf.int, a : IntInf.int vector) : IntInf.int vector =
      let val c0 = IntInf.mod (c, m)
      in
        if c0 = zeroI orelse Vector.length a = 0 then zeroZ
        else trimZ (Vector.map (fn x => IntInf.mod (IntInf.* (c0, x), m)) a)
      end

    fun mulModP (m : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
      let
        val na = Vector.length a
        val nb = Vector.length b
      in
        if na = 0 orelse nb = 0 then zeroZ
        else
          let
            val arr = Array.array (na + nb - 1, zeroI)
            fun outer i =
              if i >= na then ()
              else
                let
                  val ai = Vector.sub (a, i)
                  fun inner j =
                    if j >= nb then ()
                    else
                      (Array.update (arr, i + j, IntInf.+ (Array.sub (arr, i + j), IntInf.* (ai, Vector.sub (b, j))));
                       inner (j + 1))
                in
                  if ai <> zeroI then inner 0 else ();
                  outer (i + 1)
                end
            val () = outer 0
            fun normAll i =
              if i >= na + nb - 1 then ()
              else (Array.update (arr, i, IntInf.mod (Array.sub (arr, i), m)); normAll (i + 1))
            val () = normAll 0
          in
            trimZ (Array.vector arr)
          end
      end

    fun invModM (a : IntInf.int, m : IntInf.int) : IntInf.int =
      let val {u, ...} = MathAlgNtInternal.extGcdInf (IntInf.mod (a, m), m)
      in IntInf.mod (u, m) end

    fun divRemModP (m : IntInf.int, a0 : IntInf.int vector, b0 : IntInf.int vector)
        : IntInf.int vector * IntInf.int vector =
      let
        val a = trimModP (m, a0)
        val b = trimModP (m, b0)
        val da = Vector.length a - 1
        val db = Vector.length b - 1
      in
        if db < 0 then
          MathError.raiseError (MathError.DivByZero, "AlgClosure", "polynomial division by zero mod m")
        else if da < db then (zeroZ, a)
        else
          let
            val invLc = invModM (Vector.sub (b, db), m)
            val rem = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
            val qArr = Array.array (da - db + 1, zeroI)
            fun step k =
              if k < db then ()
              else
                let val ck = IntInf.mod (Array.sub (rem, k), m)
                in
                  if ck = zeroI then (Array.update (rem, k, zeroI); step (k - 1))
                  else
                    let
                      val qc = IntInf.mod (IntInf.* (ck, invLc), m)
                      val shift = k - db
                      val () = Array.update (qArr, shift, qc)
                      fun subJ j =
                        if j >= db then ()
                        else
                          (Array.update (rem, shift + j, IntInf.- (Array.sub (rem, shift + j), IntInf.* (qc, Vector.sub (b, j))));
                           subJ (j + 1))
                    in
                      subJ 0;
                      step (k - 1)
                    end
                end
            val () = step da
            val remVec = Vector.tabulate (db, fn i => IntInf.mod (Array.sub (rem, i), m))
          in
            (trimZ (Array.vector qArr), trimZ remVec)
          end
      end

    fun gcdExtModP (p : IntInf.int, a0 : IntInf.int vector, b0 : IntInf.int vector)
        : IntInf.int vector * IntInf.int vector * IntInf.int vector =
      let
        fun go (r0, r1, s0, s1, t0, t1) =
          if Vector.length r1 = 0 then (r0, s0, t0)
          else
            let
              val (q, r2) = divRemModP (p, r0, r1)
              val s2 = subModP (p, s0, mulModP (p, q, s1))
              val t2 = subModP (p, t0, mulModP (p, q, t1))
            in
              go (r1, r2, s1, s2, t1, t2)
            end
        val (g, s, t) = go (trimModP (p, a0), trimModP (p, b0), oneZ, zeroZ, zeroZ, oneZ)
      in
        if Vector.length g = 0 then (zeroZ, zeroZ, zeroZ)
        else
          let val invLc = invModM (Vector.sub (g, Vector.length g - 1), p)
          in (scaleModP (p, invLc, g), scaleModP (p, invLc, s), scaleModP (p, invLc, t)) end
      end

    fun gcdModP (p : IntInf.int, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
      #1 (gcdExtModP (p, a, b))

    fun powModP (p : IntInf.int, base : IntInf.int vector, exp : IntInf.int, modP : IntInf.int vector)
        : IntInf.int vector =
      let
        fun remP x = #2 (divRemModP (p, x, modP))
        fun go (b, e, acc) =
          if e = zeroI then acc
          else
            let
              val acc' = if IntInf.andb (e, oneI) <> zeroI then remP (mulModP (p, acc, b)) else acc
              val e' = IntInf.~>> (e, 0w1)
            in
              if e' = zeroI then acc'
              else go (remP (mulModP (p, b, b)), e', acc')
            end
      in
        go (remP base, exp, remP oneZ)
      end

    fun powIntInf (b : IntInf.int, e : int) : IntInf.int =
      if e <= 0 orelse b = oneI then oneI
      else
        let
          fun go (base, n, acc) =
            let
              val acc' = if n mod 2 = 1 then IntInf.* (acc, base) else acc
              val n' = n div 2
            in
              if n' = 0 then acc'
              else go (IntInf.* (base, base), n', acc')
            end
        in go (b, e, oneI) end

    (* Complete Cantor-Zassenhaus factorization of monic squarefree polynomial over F_p. *)
    fun factorSquarefreeModP (p : IntInf.int, f0 : IntInf.int vector) : IntInf.int vector list =
      let
        val xPoly = Vector.fromList [zeroI, oneI]
        fun ddf (f : IntInf.int vector, d : int, hCur : IntInf.int vector, acc : (IntInf.int vector * int) list) =
          let val df = Vector.length f - 1
          in
            if df <= 0 then List.rev acc
            else if df < 2 * d then List.rev ((f, df) :: acc)
            else
              let
                val hNext = powModP (p, hCur, p, f)
                val g = gcdModP (p, f, subModP (p, hNext, xPoly))
                val dg = Vector.length g - 1
              in
                if dg > 0 then
                  let val f' = #1 (divRemModP (p, f, g))
                  in ddf (f', d + 1, #2 (divRemModP (p, hNext, f')), (g, d) :: acc) end
                else
                  ddf (f, d + 1, hNext, acc)
              end
          end

        fun randPoly (degLim : int, rng : Random.gen) : IntInf.int vector * Random.gen =
          let
            fun build (i, acc, g) =
              if i >= degLim then (trimZ (Vector.fromList (List.rev acc)), g)
              else
                let val (c, g') = MathAlgNtInternal.randomBelowInf (p, g)
                in build (i + 1, c :: acc, g') end
          in
            build (0, [], rng)
          end

        fun edf (g : IntInf.int vector, d : int, rng : Random.gen) : IntInf.int vector list * Random.gen =
          let val dg = Vector.length g - 1
          in
            if dg <= d then ([g], rng)
            else
              let
                val expOdd = if p = twoI then zeroI else IntInf.~>> (IntInf.- (powIntInf (p, d), oneI), 0w1)
                fun trySplit rng0 =
                  let
                    val (a, rng1) = randPoly (dg, rng0)
                  in
                    if Vector.length a <= 1 then trySplit rng1
                    else
                      let
                        val g1 = gcdModP (p, a, g)
                        val d1 = Vector.length g1 - 1
                      in
                        if d1 > 0 andalso d1 < dg then
                          let
                            val (ls, rng2) = edf (g1, d, rng1)
                            val (rs, rng3) = edf (#1 (divRemModP (p, g, g1)), d, rng2)
                          in (ls @ rs, rng3) end
                        else
                          let
                            val h =
                              if p = twoI then
                                let
                                  fun traceLoop (j, cur, acc) =
                                    if j >= d then acc
                                    else
                                      let val cur2 = #2 (divRemModP (p, mulModP (p, cur, cur), g))
                                      in traceLoop (j + 1, cur2, addModP (p, acc, cur)) end
                                in traceLoop (0, a, zeroZ) end
                              else
                                subModP (p, powModP (p, a, expOdd, g), oneZ)
                            val g2 = gcdModP (p, h, g)
                            val d2 = Vector.length g2 - 1
                          in
                            if d2 > 0 andalso d2 < dg then
                              let
                                val (ls, rng2) = edf (g2, d, rng1)
                                val (rs, rng3) = edf (#1 (divRemModP (p, g, g2)), d, rng2)
                              in (ls @ rs, rng3) end
                            else trySplit rng1
                          end
                      end
                  end
              in
                trySplit rng
              end
          end

        val ddfList = ddf (f0, 1, xPoly, [])
        val initRng = Random.fromSeed 0wxA16C1050E
        val (factors, _) =
          List.foldl
            (fn ((g, d), (acc, rng)) =>
              let val (fs, rng') = edf (g, d, rng)
              in (acc @ fs, rng') end)
            ([], initRng) ddfList
      in
        factors
      end

    (* Exact integer polynomial helpers for Zassenhaus lifting *)
    fun primPartZ (v : IntInf.int vector) : IntInf.int vector =
      let
        val v0 = trimZ v
        val len = Vector.length v0
      in
        if len = 0 then zeroZ
        else
          let
            val c = Vector.foldl (fn (x, acc) => MathAlgNtInternal.gcdInf (acc, x)) zeroI v0
            val sgn = if IntInf.< (Vector.sub (v0, len - 1), zeroI) then IntInf.~ c else c
          in
            if sgn = oneI then v0
            else Vector.map (fn x => IntInf.quot (x, sgn)) v0
          end
      end

    fun exactDivZ (a0 : IntInf.int vector, b0 : IntInf.int vector) : IntInf.int vector option =
      let
        val a = trimZ a0
        val b = trimZ b0
        val da = Vector.length a - 1
        val db = Vector.length b - 1
      in
        if db < 0 then NONE
        else if da < db then if da < 0 then SOME zeroZ else NONE
        else
          let
            val lcB = Vector.sub (b, db)
            val rem = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
            val qArr = Array.array (da - db + 1, zeroI)
            fun step k =
              if k < db then true
              else
                let
                  val ck = Array.sub (rem, k)
                  val (q, r) = IntInf.quotRem (ck, lcB)
                in
                  if r <> zeroI then false
                  else
                    let
                      val shift = k - db
                      val () = Array.update (qArr, shift, q)
                      fun subJ j =
                        if j >= db then ()
                        else
                          (Array.update (rem, shift + j, IntInf.- (Array.sub (rem, shift + j), IntInf.* (q, Vector.sub (b, j))));
                           subJ (j + 1))
                    in
                      if q <> zeroI then subJ 0 else ();
                      step (k - 1)
                    end
                end
            fun remZero i =
              if i >= db then true
              else Array.sub (rem, i) = zeroI andalso remZero (i + 1)
          in
            if step da andalso remZero 0 then SOME (trimZ (Array.vector qArr)) else NONE
          end
      end

    fun centerLiftVec (m : IntInf.int, v : IntInf.int vector) : IntInf.int vector =
      let val half = IntInf.quot (m, twoI)
      in
        trimZ (Vector.map (fn x =>
          let val x0 = IntInf.mod (x, m)
          in if IntInf.> (x0, half) then IntInf.- (x0, m) else x0 end) v)
      end

    (* Quadratic Hensel lift of `f == a * b (mod p)` (with `a` monic, `gcd(a, b) = 1 mod p`) up to `mod M` (`M > target`). *)
    fun henselLiftPair (p : IntInf.int, target : IntInf.int, f : IntInf.int vector,
                        a0 : IntInf.int vector, b0 : IntInf.int vector)
        : IntInf.int * IntInf.int vector * IntInf.int vector =
      let
        val (_, s0, t0) = gcdExtModP (p, a0, b0)
        fun loop (m, a, b, s, t) =
          if IntInf.>= (m, target) then (m, a, b)
          else
            let
              val m2 = IntInf.* (m, m)
              val fM = trimModP (m2, f)
              val err = subModP (m2, fM, mulModP (m2, a, b))
              val (q, r) = divRemModP (m2, mulModP (m2, t, err), a)
              val a' = addModP (m2, a, r)
              val b' = addModP (m2, b, addModP (m2, mulModP (m2, s, err), mulModP (m2, q, b)))
              val err2 = subModP (m2, addModP (m2, mulModP (m2, s, a'), mulModP (m2, t, b')), oneZ)
              val (q2, r2) = divRemModP (m2, mulModP (m2, t, err2), a')
              val t' = subModP (m2, t, r2)
              val s' = subModP (m2, s, addModP (m2, mulModP (m2, s, err2), mulModP (m2, q2, b')))
            in
              loop (m2, a', b', s', t')
            end
      in
        loop (p, trimModP (p, a0), trimModP (p, b0), s0, t0)
      end

    (* Lift full list of monic coprime factors `[h_1, ..., h_r]` of `f` mod `p` to `mod M >= target`. *)
    fun henselLiftAll (p : IntInf.int, target : IntInf.int, f : IntInf.int vector,
                       factors : IntInf.int vector list) : IntInf.int * IntInf.int vector list =
      let
        fun prodMod (m, fs) = List.foldl (fn (h, acc) => mulModP (m, acc, h)) oneZ fs
        fun liftTree (curF : IntInf.int vector, fs : IntInf.int vector list) : IntInf.int * IntInf.int vector list =
          case fs of
            [] => (target, [])
          | [h] =>
              let
                fun findM m = if IntInf.>= (m, target) then m else findM (IntInf.* (m, m))
                val m = findM p
                val lcInv = invModM (Vector.sub (curF, Vector.length curF - 1), m)
              in
                (m, [scaleModP (m, lcInv, trimModP (m, curF))])
              end
          | _ =>
              let
                val mid = List.length fs div 2
                val left = List.take (fs, mid)
                val right = List.drop (fs, mid)
                val a0 = prodMod (p, left)
                val lcP = IntInf.mod (Vector.sub (curF, Vector.length curF - 1), p)
                val b0 = scaleModP (p, lcP, prodMod (p, right))
                val (m, aLifted, bLifted) = henselLiftPair (p, target, curF, a0, b0)
                val (_, leftLifted) = liftTree (aLifted, left)
                val (_, rightLifted) = liftTree (bLifted, right)
              in
                (m, leftLifted @ rightLifted)
              end
      in
        liftTree (f, factors)
      end

    fun derivZ (v : IntInf.int vector) : IntInf.int vector =
      let val len = Vector.length v
      in
        if len <= 1 then zeroZ
        else trimZ (Vector.tabulate (len - 1, fn i => IntInf.* (IntInf.fromInt (i + 1), Vector.sub (v, i + 1))))
      end

    (* Complete Berlekamp-Zassenhaus factorization of primitive squarefree `fZ in Z[X]` with `lc > 0`. *)
    fun factorSquarefreeZ (f0 : IntInf.int vector) : IntInf.int vector list =
      let
        val f = primPartZ f0
        val deg = Vector.length f - 1
      in
        if deg <= 1 then [f]
        else
          let
            val lc = Vector.sub (f, deg)
            val df = derivZ f
            fun findGoodPrime pInt =
              let val p = IntInf.fromInt pInt
              in
                if not (MathAlgNtInternal.isPrime p) orelse IntInf.rem (lc, p) = zeroI then
                  findGoodPrime (pInt + 2)
                else
                  let
                    val fp = trimModP (p, f)
                    val dfp = trimModP (p, df)
                  in
                    if Vector.length (gcdModP (p, fp, dfp)) = 1 then p
                    else findGoodPrime (pInt + 2)
                  end
              end
            val p = findGoodPrime 3
            val fpMonic = scaleModP (p, invModM (lc, p), trimModP (p, f))
            val modFactors = factorSquarefreeModP (p, fpMonic)
          in
            if List.length modFactors <= 1 then [f]
            else
              let
                (* Mignotte bound: 2 * lc * 2^deg * ||f||_inf * (deg + 1) *)
                val maxCoeff = Vector.foldl (fn (c, m) => IntInf.max (m, IntInf.abs c)) oneI f
                val bound =
                  IntInf.* (IntInf.* (IntInf.fromInt (2 * (deg + 1)), lc),
                            IntInf.* (IntInf.<< (oneI, Word.fromInt deg), maxCoeff))
                val target = IntInf.+ (IntInf.* (twoI, bound), oneI)
                val (mMod, lifted) = henselLiftAll (p, target, f, modFactors)

                fun combinations (xs : 'a list, k : int) : ('a list * 'a list) list =
                  if k = 0 then [([], xs)]
                  else
                    case xs of
                      [] => []
                    | h :: t =>
                        let
                          val withH = List.map (fn (chosen, rest) => (h :: chosen, rest)) (combinations (t, k - 1))
                          val withoutH = List.map (fn (chosen, rest) => (chosen, h :: rest)) (combinations (t, k))
                        in
                          withH @ withoutH
                        end

                fun recombine (curF : IntInf.int vector, remFactors : IntInf.int vector list,
                               s : int, acc : IntInf.int vector list) : IntInf.int vector list =
                  let val r = List.length remFactors
                  in
                    if 2 * s > r then
                      if Vector.length curF > 1 then List.rev (primPartZ curF :: acc) else List.rev acc
                    else
                      let
                        val curLc = Vector.sub (curF, Vector.length curF - 1)
                        val curScaled = Vector.map (fn c => IntInf.* (c, curLc)) curF
                        val cands = combinations (remFactors, s)
                        fun search [] = recombine (curF, remFactors, s + 1, acc)
                          | search ((chosen, rest) :: tl) =
                              let
                                val prodH = List.foldl (fn (h, a) => mulModP (mMod, a, h)) oneZ chosen
                                val gScaled = centerLiftVec (mMod, scaleModP (mMod, curLc, prodH))
                                val gCand = primPartZ gScaled
                              in
                                if Vector.length gCand <= 1 then search tl
                                else
                                  case exactDivZ (curScaled, gCand) of
                                    NONE => search tl
                                  | SOME qScaled =>
                                      let val nextF = primPartZ qScaled
                                      in recombine (nextF, rest, s, gCand :: acc) end
                              end
                      in
                        search cands
                      end
                  end
              in
                recombine (f, lifted, 1, [])
              end
          end
      end
  in
    val factorSquarefreeFp = factorSquarefreeModP
    val factorSquarefreeInt = factorSquarefreeZ
  end

  (* Factor a monic squarefree univariate polynomial over `K` whenever coefficients
     lie in the prime subfield `Q` (char 0) or `F_p` (char p). *)
  fun factorOverBase (fctx : 'k RingCtx.field_ctx, monicSqfree : 'k vector) : 'k vector list =
    let
      val r = #ring fctx
      val deg = Vector.length monicSqfree - 1
      val p = #characteristic r
    in
      if deg <= 1 then [monicSqfree]
      else if IntInf.> (p, zeroI) then
        let
          fun tryFp c =
            case IntInf.fromString (#toString r c) of
              SOME k => if #equal r (#fromInt r k, c) then SOME (IntInf.mod (k, p)) else NONE
            | NONE => NONE
          fun collect (i, acc) =
            if i > deg then SOME (Vector.fromList (List.rev acc))
            else
              case tryFp (Vector.sub (monicSqfree, i)) of
                NONE => NONE
              | SOME k => collect (i + 1, k :: acc)
        in
          case collect (0, []) of
            NONE => [monicSqfree]
          | SOME fpVec =>
              List.map
                (fn fac => Vector.map (#fromInt r) fac)
                (factorSquarefreeFp (p, fpVec))
        end
      else
        let
          fun tryRat c =
            case Rational.fromString (#toString r c) of
              SOME q => if #equal r (#fromRational fctx q, c) then SOME q else NONE
            | NONE => NONE
          fun collect (i, acc) =
            if i > deg then SOME (Vector.fromList (List.rev acc))
            else
              case tryRat (Vector.sub (monicSqfree, i)) of
                NONE => NONE
              | SOME q => collect (i + 1, q :: acc)
        in
          case collect (0, []) of
            NONE => [monicSqfree]
          | SOME qVec =>
              let
                val lcmDen = Vector.foldl (fn (q, acc) => Rational.lcm (acc, Rational.den q)) oneI qVec
                val zVec =
                  Vector.map (fn q => IntInf.* (Rational.num q, IntInf.quot (lcmDen, Rational.den q))) qVec
                val zFactors = factorSquarefreeInt zVec
              in
                List.map
                  (fn zf => makeMonicK fctx (Vector.map (#fromInt r) zf))
                  zFactors
              end
        end
    end

  (* ---- Recursive multivariate polynomial arithmetic ---- *)

  fun pZero (fctx : 'k RingCtx.field_ctx) : 'k poly = Const (#zero (#ring fctx))
  fun pOne (fctx : 'k RingCtx.field_ctx) : 'k poly = Const (#one (#ring fctx))

  fun isStructZero (fctx : 'k RingCtx.field_ctx) (p : 'k poly) : bool =
    case p of
      Const c => #isZero (#ring fctx) c
    | Poly _ => false

  fun makePoly (fctx : 'k RingCtx.field_ctx) (v : int, cs : 'k poly vector) : 'k poly =
    let
      fun findTop i =
        if i < 0 then ~1
        else if isStructZero fctx (Vector.sub (cs, i)) then findTop (i - 1)
        else i
      val top = findTop (Vector.length cs - 1)
    in
      if top < 0 then pZero fctx
      else if top = 0 then Vector.sub (cs, 0)
      else if top = Vector.length cs - 1 then Poly (v, cs)
      else Poly (v, Vector.tabulate (top + 1, fn i => Vector.sub (cs, i)))
    end

  fun pNeg (fctx : 'k RingCtx.field_ctx) (p : 'k poly) : 'k poly =
    case p of
      Const c => Const (#neg (#ring fctx) c)
    | Poly (v, cs) => Poly (v, Vector.map (pNeg fctx) cs)

  fun pAdd (fctx : 'k RingCtx.field_ctx) (a : 'k poly, b : 'k poly) : 'k poly =
    let val r = #ring fctx
    in
      case (a, b) of
        (Const x, Const y) => Const (#add r (x, y))
      | (Const x, Poly (v, cs)) =>
          if #isZero r x then b
          else
            let
              val c0 = pAdd fctx (a, Vector.sub (cs, 0))
            in
              makePoly fctx (v, Vector.tabulate (Vector.length cs, fn i => if i = 0 then c0 else Vector.sub (cs, i)))
            end
      | (Poly (v, cs), Const y) =>
          if #isZero r y then a
          else
            let
              val c0 = pAdd fctx (Vector.sub (cs, 0), b)
            in
              makePoly fctx (v, Vector.tabulate (Vector.length cs, fn i => if i = 0 then c0 else Vector.sub (cs, i)))
            end
      | (Poly (v1, cs1), Poly (v2, cs2)) =>
          if v1 = v2 then
            let
              val n1 = Vector.length cs1
              val n2 = Vector.length cs2
              val n = Int.max (n1, n2)
              fun get (cs, nLen, i) = if i < nLen then Vector.sub (cs, i) else pZero fctx
            in
              makePoly fctx (v1, Vector.tabulate (n, fn i => pAdd fctx (get (cs1, n1, i), get (cs2, n2, i))))
            end
          else if v1 < v2 then
            let val c0 = pAdd fctx (a, Vector.sub (cs2, 0))
            in makePoly fctx (v2, Vector.tabulate (Vector.length cs2, fn i => if i = 0 then c0 else Vector.sub (cs2, i))) end
          else
            let val c0 = pAdd fctx (Vector.sub (cs1, 0), b)
            in makePoly fctx (v1, Vector.tabulate (Vector.length cs1, fn i => if i = 0 then c0 else Vector.sub (cs1, i))) end
    end

  fun pSub (fctx : 'k RingCtx.field_ctx) (a : 'k poly, b : 'k poly) : 'k poly =
    pAdd fctx (a, pNeg fctx b)

  fun pMul (fctx : 'k RingCtx.field_ctx) (a : 'k poly, b : 'k poly) : 'k poly =
    let val r = #ring fctx
    in
      case (a, b) of
        (Const x, Const y) => Const (#mul r (x, y))
      | (Const x, Poly (v, cs)) =>
          if #isZero r x then pZero fctx
          else if #equal r (x, #one r) then b
          else makePoly fctx (v, Vector.map (fn ci => pMul fctx (a, ci)) cs)
      | (Poly (v, cs), Const y) =>
          if #isZero r y then pZero fctx
          else if #equal r (y, #one r) then a
          else makePoly fctx (v, Vector.map (fn ci => pMul fctx (ci, b)) cs)
      | (Poly (v1, cs1), Poly (v2, cs2)) =>
          if v1 = v2 then
            let
              val n1 = Vector.length cs1
              val n2 = Vector.length cs2
              val arr = Array.array (n1 + n2 - 1, pZero fctx)
              fun outer i =
                if i >= n1 then ()
                else
                  let
                    val ai = Vector.sub (cs1, i)
                    fun inner j =
                      if j >= n2 then ()
                      else
                        let val idx = i + j
                        in
                          Array.update (arr, idx, pAdd fctx (Array.sub (arr, idx), pMul fctx (ai, Vector.sub (cs2, j))));
                          inner (j + 1)
                        end
                  in
                    if isStructZero fctx ai then () else inner 0;
                    outer (i + 1)
                  end
              val () = outer 0
            in
              makePoly fctx (v1, Array.vector arr)
            end
          else if v1 < v2 then
            makePoly fctx (v2, Vector.map (fn ci => pMul fctx (a, ci)) cs2)
          else
            makePoly fctx (v1, Vector.map (fn ci => pMul fctx (ci, b)) cs1)
    end

  fun lookupAssoc (k : int, xs : (int * 'a) list) : 'a option =
    case xs of
      [] => NONE
    | (k0, v0) :: rest => if k0 = k then SOME v0 else lookupAssoc (k, rest)

  fun applySubsts (fctx : 'k RingCtx.field_ctx, substs : (int * 'k poly) list, p : 'k poly) : 'k poly =
    if List.null substs then p
    else
      case p of
        Const _ => p
      | Poly (v, cs) =>
          let
            val cs' = Vector.map (fn ci => applySubsts (fctx, substs, ci)) cs
          in
            case lookupAssoc (v, substs) of
              NONE =>
                (* Re-insert cleanly via pAdd/pMul in case a substituted coeff introduced vars >= v *)
                let
                  val varP = Poly (v, Vector.fromList [pZero fctx, pOne fctx])
                  fun horner (i, acc) =
                    if i < 0 then acc
                    else horner (i - 1, pAdd fctx (pMul fctx (acc, varP), Vector.sub (cs', i)))
                in
                  horner (Vector.length cs' - 1, pZero fctx)
                end
            | SOME rhs =>
                let
                  fun horner (i, acc) =
                    if i < 0 then acc
                    else horner (i - 1, pAdd fctx (pMul fctx (acc, rhs), Vector.sub (cs', i)))
                in
                  horner (Vector.length cs' - 1, pZero fctx)
                end
          end

  (* Reduce a polynomial modulo the active monic triangular set `tri` (vars sorted ascending). *)
  fun reduceModTri (fctx : 'k RingCtx.field_ctx, tri : (int * 'k poly vector) list, p : 'k poly) : 'k poly =
    case p of
      Const _ => p
    | Poly (v, cs) =>
        let
          val csRed = Vector.map (fn ci => reduceModTri (fctx, tri, ci)) cs
        in
          case lookupAssoc (v, tri) of
            NONE => makePoly fctx (v, csRed)
          | SOME modV =>
              let
                val d = Vector.length modV - 1
                val na = Vector.length csRed
              in
                if na <= d then makePoly fctx (v, csRed)
                else
                  let
                    val rem = Array.tabulate (na, fn i => Vector.sub (csRed, i))
                    fun step idx =
                      if idx < d then ()
                      else
                        let val ck = reduceModTri (fctx, tri, Array.sub (rem, idx))
                        in
                          if isStructZero fctx ck then
                            (Array.update (rem, idx, pZero fctx); step (idx - 1))
                          else
                            let
                              val shift = idx - d
                              fun subLoop j =
                                if j >= d then ()
                                else
                                  let
                                    val pos = shift + j
                                    val prod = reduceModTri (fctx, tri, pMul fctx (ck, Vector.sub (modV, j)))
                                  in
                                    Array.update (rem, pos, pSub fctx (Array.sub (rem, pos), prod));
                                    subLoop (j + 1)
                                  end
                            in
                              subLoop 0;
                              Array.update (rem, idx, pZero fctx);
                              step (idx - 1)
                            end
                        end
                    val () = step (na - 1)
                    val out = Vector.tabulate (d, fn i => reduceModTri (fctx, tri, Array.sub (rem, i)))
                  in
                    makePoly fctx (v, out)
                  end
              end
        end

  fun reduceElt (ac : 'k closure, p : 'k elt) : 'k elt =
    reduceModTri (#base ac, #tri ac, applySubsts (#base ac, #substs ac, p))

  (* ---- Univariate polynomial operations over `ac` (coefficients are `'k elt`) ---- *)

  fun trimUni (ac : 'k closure, v : 'k elt vector) : 'k elt vector =
    let
      val fctx = #base ac
      val red = Vector.map (fn c => reduceElt (ac, c)) v
      fun findTop i =
        if i < 0 then ~1
        else if isStructZero fctx (Vector.sub (red, i)) then findTop (i - 1)
        else i
      val top = findTop (Vector.length red - 1)
    in
      if top < 0 then Vector.fromList []
      else if top = Vector.length red - 1 then red
      else Vector.tabulate (top + 1, fn i => Vector.sub (red, i))
    end

  fun coeffUni (fctx : 'k RingCtx.field_ctx) (v : 'k elt vector, i : int) : 'k elt =
    if i < Vector.length v then Vector.sub (v, i) else pZero fctx

  fun addUni (ac : 'k closure, a : 'k elt vector, b : 'k elt vector) : 'k elt vector =
    let
      val fctx = #base ac
      val n = Int.max (Vector.length a, Vector.length b)
    in
      trimUni (ac, Vector.tabulate (n, fn i => pAdd fctx (coeffUni fctx (a, i), coeffUni fctx (b, i))))
    end

  fun subUni (ac : 'k closure, a : 'k elt vector, b : 'k elt vector) : 'k elt vector =
    let
      val fctx = #base ac
      val n = Int.max (Vector.length a, Vector.length b)
    in
      trimUni (ac, Vector.tabulate (n, fn i => pSub fctx (coeffUni fctx (a, i), coeffUni fctx (b, i))))
    end

  fun scaleUni (ac : 'k closure, c : 'k elt, a : 'k elt vector) : 'k elt vector =
    let val fctx = #base ac
    in
      if isStructZero fctx c orelse Vector.length a = 0 then Vector.fromList []
      else trimUni (ac, Vector.map (fn ci => pMul fctx (c, ci)) a)
    end

  fun mulUni (ac : 'k closure, a : 'k elt vector, b : 'k elt vector) : 'k elt vector =
    let
      val fctx = #base ac
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then Vector.fromList []
      else
        let
          val arr = Array.array (na + nb - 1, pZero fctx)
          fun outer i =
            if i >= na then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun inner j =
                  if j >= nb then ()
                  else
                    let val idx = i + j
                    in
                      Array.update (arr, idx, pAdd fctx (Array.sub (arr, idx), pMul fctx (ai, Vector.sub (b, j))));
                      inner (j + 1)
                    end
              in
                if isStructZero fctx ai then () else inner 0;
                outer (i + 1)
              end
          val () = outer 0
        in
          trimUni (ac, Array.vector arr)
        end
    end

  (* Exact division by a MONIC univariate polynomial `b` over `ac` (zero inversions required). *)
  fun divRemMonicUni (ac : 'k closure, a0 : 'k elt vector, b0 : 'k elt vector) : 'k elt vector * 'k elt vector =
    let
      val fctx = #base ac
      val a = trimUni (ac, a0)
      val b = trimUni (ac, b0)
      val da = Vector.length a - 1
      val db = Vector.length b - 1
    in
      if db < 0 then
        MathError.raiseError (MathError.DivByZero, "AlgClosure", "polynomial division by zero")
      else if da < db then (Vector.fromList [], a)
      else
        let
          val rem = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
          val qArr = Array.array (da - db + 1, pZero fctx)
          fun step k =
            if k < db then ()
            else
              let val ck = reduceElt (ac, Array.sub (rem, k))
              in
                if isStructZero fctx ck then
                  (Array.update (rem, k, pZero fctx); step (k - 1))
                else
                  let
                    val shift = k - db
                    val () = Array.update (qArr, shift, ck)
                    fun subJ j =
                      if j >= db then ()
                      else
                        let val pos = shift + j
                        in
                          Array.update (rem, pos, pSub fctx (Array.sub (rem, pos), pMul fctx (ck, Vector.sub (b, j))));
                          subJ (j + 1)
                        end
                  in
                    subJ 0;
                    Array.update (rem, k, pZero fctx);
                    step (k - 1)
                  end
              end
          val () = step da
          val remVec = Vector.tabulate (db, fn i => Array.sub (rem, i))
        in
          (trimUni (ac, Array.vector qArr), trimUni (ac, remVec))
        end
    end

  fun derivUni (ac : 'k closure, a : 'k elt vector) : 'k elt vector =
    let
      val fctx = #base ac
      val r = #ring fctx
      val len = Vector.length a
    in
      if len <= 1 then Vector.fromList []
      else
        trimUni (ac, Vector.tabulate (len - 1, fn i =>
          pMul fctx (Const (#fromInt r (IntInf.fromInt (i + 1))), Vector.sub (a, i + 1))))
    end

  (* ---- Closure maintenance: adding substitutions and lifting branches ---- *)

  fun addSubsts (ac : 'k closure, newSubs : (int * 'k poly) list, newTri : (int * 'k poly vector) list) : 'k closure =
    let
      val fctx = #base ac
      fun substPoly p = reduceModTri (fctx, newTri, applySubsts (fctx, newSubs, p))
      val oldUpdated = List.map (fn (v, rhs) => (v, substPoly rhs)) (#substs ac)
      val newUpdated = List.map (fn (v, rhs) => (v, reduceModTri (fctx, newTri, rhs))) newSubs
      val mergedSubsts = newUpdated @ oldUpdated
      val cleanTri =
        List.map (fn (v, mv) => (v, Vector.map (fn c => reduceModTri (fctx, newTri, applySubsts (fctx, newSubs, c))) mv)) newTri
    in
      {
        budget = #budget ac,
        base = fctx,
        nextVar = #nextVar ac,
        tri = cleanTri,
        substs = mergedSubsts
      }
    end

  fun splitTriAt (v : int, tri : (int * 'k poly vector) list)
      : (int * 'k poly vector) list * 'k poly vector option * (int * 'k poly vector) list =
    let
      fun go ([], loRev) = (List.rev loRev, NONE, [])
        | go ((u, mu) :: rest, loRev) =
            if u < v then go (rest, (u, mu) :: loRev)
            else if u = v then (List.rev loRev, SOME mu, rest)
            else (List.rev loRev, NONE, (u, mu) :: rest)
    in
      go (tri, [])
    end

  (* Attach variable `v` with monic modulus `modV` and higher triangular equations `triHigh` onto `acLow`. *)
  fun liftClosure (acLow : 'k closure, v : int, modV : 'k poly vector, triHigh : (int * 'k poly vector) list) : 'k closure =
    let
      val fctx = #base acLow
      val modVRed = trimUni (acLow, modV)
      val d = Vector.length modVRed - 1
    in
      if d = 1 then
        let
          val rhs = pNeg fctx (Vector.sub (modVRed, 0))
          val acWithSub = addSubsts (acLow, [(v, rhs)], #tri acLow)
          val hiReduced =
            List.map (fn (u, mu) => (u, Vector.map (fn c => reduceElt (acWithSub, c)) mu)) triHigh
        in
          {
            budget = #budget acWithSub,
            base = fctx,
            nextVar = #nextVar acWithSub,
            tri = #tri acWithSub @ hiReduced,
            substs = #substs acWithSub
          }
        end
      else
        let
          val triBase = #tri acLow @ [(v, modVRed)]
          val hiReduced =
            List.map (fn (u, mu) =>
              (u, Vector.map (fn c => reduceModTri (fctx, triBase, applySubsts (fctx, #substs acLow, c))) mu)) triHigh
        in
          {
            budget = #budget acLow,
            base = fctx,
            nextVar = #nextVar acLow,
            tri = triBase @ hiReduced,
            substs = #substs acLow
          }
        end
    end

  fun totalTowerDegree (ac : 'k closure) : int =
    List.foldl (fn ((_, mv), acc) => acc * (Vector.length mv - 1)) 1 (#tri ac)

  (* ---- Core D5 triangular splitting: exact classification into zero & invertible branches ---- *)

  type 'k split_class = {
    zeroBranches : 'k closure list,
    unitBranches : ('k closure * 'k elt) list
  }

  fun classifyTri (ac : 'k closure, a0 : 'k elt) : 'k split_class =
    let
      val fctx = #base ac
      val r = #ring fctx
      val a = reduceElt (ac, a0)
    in
      case a of
        Const c =>
          if #isZero r c then {zeroBranches = [ac], unitBranches = []}
          else {zeroBranches = [], unitBranches = [(ac, Const (#inv fctx c))]}
      | Poly (v, cs) =>
          let
            val (triLow, modVOpt, triHigh) = splitTriAt (v, #tri ac)
          in
            case modVOpt of
              NONE =>
                MathError.raiseError (MathError.Domain, "AlgClosure", "internal error: unbound variable in closure")
            | SOME modV =>
                let
                  val acLow : 'k closure = {
                    budget = #budget ac,
                    base = fctx,
                    nextVar = #nextVar ac,
                    tri = triLow,
                    substs = #substs ac
                  }
                  val gcdBranches = polyGcdExtTri (acLow, cs, modV)
                  fun processBranch ((acL, gPoly, uPoly), {zeroBranches, unitBranches}) =
                    let
                      val dg = Vector.length gPoly - 1
                      val dm = Vector.length modV - 1
                      val modVL = trimUni (acL, modV)
                    in
                      if dg <= 0 then
                        let
                          val acFull = liftClosure (acL, v, modVL, triHigh)
                          val uElt = reduceElt (acFull, makePoly fctx (v, uPoly))
                        in
                          {zeroBranches = zeroBranches, unitBranches = (acFull, uElt) :: unitBranches}
                        end
                      else if dg = dm then
                        let
                          val acFull = liftClosure (acL, v, modVL, triHigh)
                        in
                          {zeroBranches = acFull :: zeroBranches, unitBranches = unitBranches}
                        end
                      else
                        let
                          val (hPoly, _) = divRemMonicUni (acL, modVL, gPoly)
                          val acZero = liftClosure (acL, v, gPoly, triHigh)
                          val acUnitBase = liftClosure (acL, v, hPoly, triHigh)
                          val subRes = classifyTri (acUnitBase, a)
                        in
                          {
                            zeroBranches = acZero :: (#zeroBranches subRes @ zeroBranches),
                            unitBranches = #unitBranches subRes @ unitBranches
                          }
                        end
                    end
                  val res = List.foldl processBranch {zeroBranches = [], unitBranches = []} gcdBranches
                in
                  {
                    zeroBranches = List.rev (#zeroBranches res),
                    unitBranches = List.rev (#unitBranches res)
                  }
                end
          end
    end

  (* D5 extended polynomial GCD in `acLow[X]` returning `(acL', monicGcd, u)` with `u * f == monicGcd (mod g)`. *)
  and polyGcdExtTri (acLow : 'k closure, f0 : 'k elt vector, g0 : 'k elt vector)
      : ('k closure * 'k elt vector * 'k elt vector) list =
    let
      val fctx = #base acLow
      val oneUni = Vector.fromList [pOne fctx]
      val zeroUni = Vector.fromList []

      fun stripTop (v : 'k elt vector) : 'k elt vector =
        let val len = Vector.length v
        in if len <= 1 then zeroUni else Vector.tabulate (len - 1, fn i => Vector.sub (v, i)) end

      fun euclid (acL : 'k closure, r0Raw : 'k elt vector, r1Raw : 'k elt vector,
                  s0Raw : 'k elt vector, s1Raw : 'k elt vector)
          : ('k closure * 'k elt vector * 'k elt vector) list =
        let
          val r0 = trimUni (acL, r0Raw)
          val r1 = trimUni (acL, r1Raw)
          val s0 = trimUni (acL, s0Raw)
          val s1 = trimUni (acL, s1Raw)
        in
          if Vector.length r1 = 0 then
            if Vector.length r0 = 0 then [(acL, zeroUni, zeroUni)]
            else
              let
                val lc0 = Vector.sub (r0, Vector.length r0 - 1)
                val cl = classifyTri (acL, lc0)
                val fromZ =
                  List.concat (List.map (fn acZ => euclid (acZ, stripTop r0, zeroUni, s0, zeroUni)) (#zeroBranches cl))
                val fromU =
                  List.map (fn (acU, invLc) => (acU, scaleUni (acU, invLc, r0), scaleUni (acU, invLc, s0))) (#unitBranches cl)
              in
                fromZ @ fromU
              end
          else
            let
              val lc1 = Vector.sub (r1, Vector.length r1 - 1)
              val cl = classifyTri (acL, lc1)
              val fromZ =
                List.concat (List.map (fn acZ => euclid (acZ, r0, stripTop r1, s0, s1)) (#zeroBranches cl))
              val fromU =
                List.concat
                  (List.map
                    (fn (acU, invLc) =>
                      let
                        val r1M = scaleUni (acU, invLc, r1)
                        val s1M = scaleUni (acU, invLc, s1)
                        val (q, r2) = divRemMonicUni (acU, r0, r1M)
                        val s2 = subUni (acU, s0, mulUni (acU, q, s1M))
                      in
                        euclid (acU, r1M, r2, s1M, s2)
                      end)
                    (#unitBranches cl))
            in
              fromZ @ fromU
            end
        end
    in
      euclid (acLow, f0, g0, oneUni, zeroUni)
    end

  (* ---- Public basic construction and arithmetic ---- *)

  fun init (bdg : MathBudget.t, baseCtx : 'k RingCtx.field_ctx) : 'k closure = {
    budget = bdg,
    base = baseCtx,
    nextVar = 0,
    tri = [],
    substs = []
  }

  fun baseField (ac : 'k closure) : 'k RingCtx.field_ctx = #base ac
  fun numVars (ac : 'k closure) : int = List.length (#tri ac)
  fun fromBase (_ : 'k closure, c : 'k) : 'k elt = Const c
  fun zero (ac : 'k closure) : 'k elt = pZero (#base ac)
  fun one (ac : 'k closure) : 'k elt = pOne (#base ac)

  fun add (ac : 'k closure, a : 'k elt, b : 'k elt) : 'k elt =
    reduceElt (ac, pAdd (#base ac) (reduceElt (ac, a), reduceElt (ac, b)))

  fun sub (ac : 'k closure, a : 'k elt, b : 'k elt) : 'k elt =
    reduceElt (ac, pSub (#base ac) (reduceElt (ac, a), reduceElt (ac, b)))

  fun neg (ac : 'k closure, a : 'k elt) : 'k elt =
    reduceElt (ac, pNeg (#base ac) (reduceElt (ac, a)))

  fun mul (ac : 'k closure, a : 'k elt, b : 'k elt) : 'k elt =
    reduceElt (ac, pMul (#base ac) (reduceElt (ac, a), reduceElt (ac, b)))

  fun pickSmallestClosure (xs : 'k closure list) : 'k closure =
    case xs of
      [] => MathError.raiseError (MathError.Domain, "AlgClosure", "internal error: empty branch list")
    | h :: t =>
        List.foldl
          (fn (c, best) => if totalTowerDegree c < totalTowerDegree best then c else best)
          h t

  fun isZero (ac : 'k closure, a : 'k elt) : 'k closure * bool =
    let
      val cl = classifyTri (ac, a)
    in
      case (#zeroBranches cl, #unitBranches cl) of
        (zs as _ :: _, _) => (pickSmallestClosure zs, true)
      | ([], (acU, _) :: _) => (acU, false)
      | ([], []) => (ac, true)
    end

  fun equal (ac : 'k closure, a : 'k elt, b : 'k elt) : 'k closure * bool =
    isZero (ac, sub (ac, a, b))

  fun inv (ac : 'k closure, a : 'k elt) : ('k, 'k elt) split_result =
    let
      val cl = classifyTri (ac, a)
    in
      case (#zeroBranches cl, #unitBranches cl) of
        (_, []) =>
          MathError.raiseError (MathError.DivByZero, "AlgClosure.inv", "division by zero in algebraic closure")
      | ([], [pair]) => Resolved pair
      | (_, pairs) => Split pairs
    end

  (* ---- Polynomial normalization, GCD, and squarefree decomposition over `ac` ---- *)

  fun normalizeMonicUni (ac : 'k closure, poly0 : 'k elt vector) : 'k closure * 'k elt vector =
    let
      fun stripLoop (curAc, v) =
        let
          val trimmed = trimUni (curAc, v)
          val len = Vector.length trimmed
        in
          if len = 0 then (curAc, trimmed)
          else
            let
              val lc = Vector.sub (trimmed, len - 1)
              val cl = classifyTri (curAc, lc)
            in
              case #unitBranches cl of
                (acU, invLc) :: _ => (acU, scaleUni (acU, invLc, trimmed))
              | [] =>
                  let
                    val acZ = pickSmallestClosure (#zeroBranches cl)
                    val shorter = Vector.tabulate (len - 1, fn i => Vector.sub (trimmed, i))
                  in
                    stripLoop (acZ, shorter)
                  end
            end
        end
    in
      stripLoop (ac, poly0)
    end

  fun uniGcd (ac : 'k closure, f : 'k elt vector, g : 'k elt vector) : 'k closure * 'k elt vector =
    case polyGcdExtTri (ac, f, g) of
      [] => (ac, Vector.fromList [])
    | (ac', gMonic, _) :: _ => (ac', gMonic)

  (* Extract coefficients if all entries of `poly` are base-field constants. *)
  fun tryAsBasePoly (ac : 'k closure, poly : 'k elt vector) : 'k vector option =
    let
      val len = Vector.length poly
      fun go (i, acc) =
        if i >= len then SOME (Vector.fromList (List.rev acc))
        else
          case reduceElt (ac, Vector.sub (poly, i)) of
            Const c => go (i + 1, c :: acc)
          | Poly _ => NONE
    in
      go (0, [])
    end

  (* Squarefree decomposition of monic polynomial `poly` over `ac` -> `(ac', [(sqfreeFactor, mult)])`. *)
  fun squarefreeDecomp (ac : 'k closure, poly0 : 'k elt vector) : 'k closure * ('k elt vector * int) list =
    let
      val fctx = #base ac
      val pChar = #characteristic (#ring fctx)
      val (ac1, f) = normalizeMonicUni (ac, poly0)
      val df = Vector.length f - 1
    in
      if df <= 0 then (ac1, [])
      else if df = 1 then (ac1, [(f, 1)])
      else
        let
          val fDeriv = derivUni (ac1, f)
        in
          if Vector.length fDeriv = 0 then
            (* Pure p-th power in char p: extract p-th root of exponents when coefficients are in F_p *)
            if IntInf.> (pChar, zeroI) andalso IntInf.< (pChar, IntInf.fromInt 1000000) then
              let
                val pInt = IntInf.toInt pChar
                val rootDeg = df div pInt
                val canExtract =
                  case tryAsBasePoly (ac1, f) of
                    SOME _ => df mod pInt = 0
                  | NONE => false
              in
                if canExtract then
                  let
                    val rootPoly = Vector.tabulate (rootDeg + 1, fn i => Vector.sub (f, i * pInt))
                    val (ac2, sub) = squarefreeDecomp (ac1, rootPoly)
                  in
                    (ac2, List.map (fn (h, m) => (h, m * pInt)) sub)
                  end
                else
                  (ac1, [(f, 1)])
              end
            else
              (ac1, [(f, 1)])
          else
            let
              val (ac2, g) = uniGcd (ac1, f, fDeriv)
              val dg = Vector.length g - 1
            in
              if dg = 0 then (ac2, [(f, 1)])
              else
                let
                  val (w, _) = divRemMonicUni (ac2, f, g)
                  (* Yun-style extraction: iteratively peel factors of multiplicity 1, 2, ... *)
                  fun peel (curAc, curW, curG, mult, acc) =
                    if Vector.length curW <= 1 then (curAc, curG, acc)
                    else
                      let
                        val (acN, y) = uniGcd (curAc, curW, curG)
                        val (z, _) = divRemMonicUni (acN, curW, y)
                        val (gNext, _) = divRemMonicUni (acN, curG, y)
                        val acc' = if Vector.length z > 1 then (z, mult) :: acc else acc
                      in
                        peel (acN, y, gNext, mult + 1, acc')
                      end
                  val (ac3, remG, sepFacs) = peel (ac2, w, g, 1, [])
                in
                  if Vector.length remG <= 1 then
                    (ac3, List.rev sepFacs)
                  else
                    (* Remaining `remG` in char p is a pure p-th power *)
                    let
                      val (ac4, more) = squarefreeDecomp (ac3, remG)
                    in
                      (ac4, List.rev sepFacs @ more)
                    end
                end
            end
        end
    end

  fun adjoinRoot (ac : 'k closure, poly0 : 'k elt vector) : 'k closure * 'k elt =
    let
      val fctx = #base ac
      val (ac1, monic) = normalizeMonicUni (ac, poly0)
      val deg = Vector.length monic - 1
      val () =
        if deg < 1 then
          MathError.raiseError
            (MathError.Domain, "AlgClosure.adjoinRoot",
             "defining polynomial must have degree >= 1")
        else ()
      val () = MathBudget.checkDegree (#budget ac1, "AlgClosure.adjoinRoot", deg)
    in
      if deg = 1 then
        (ac1, neg (ac1, Vector.sub (monic, 0)))
      else
        let
          val (ac2, sqFacs) = squarefreeDecomp (ac1, monic)
          val sqPoly =
            case sqFacs of
              (h, _) :: _ => h
            | [] => monic
          val degSq = Vector.length sqPoly - 1
        in
          if degSq = 1 then
            (ac2, neg (ac2, Vector.sub (sqPoly, 0)))
          else
            (* If `sqPoly` lies in base field `K[X]`, factor over `K` and pick an irreducible factor *)
            let
              val chosenPoly =
                case tryAsBasePoly (ac2, sqPoly) of
                  NONE => sqPoly
                | SOME baseVec =>
                    case factorOverBase (fctx, baseVec) of
                      f1 :: _ => Vector.map Const f1
                    | [] => sqPoly
              val degChosen = Vector.length chosenPoly - 1
            in
              if degChosen = 1 then
                (ac2, neg (ac2, Vector.sub (chosenPoly, 0)))
              else
                let
                  val newTotalDeg = totalTowerDegree ac2 * degChosen
                  val () = MathBudget.checkDegree (#budget ac2, "AlgClosure.adjoinRoot", newTotalDeg)
                  val v = #nextVar ac2
                  val ac3 : 'k closure = {
                    budget = #budget ac2,
                    base = fctx,
                    nextVar = v + 1,
                    tri = #tri ac2 @ [(v, chosenPoly)],
                    substs = #substs ac2
                  }
                  val alpha = Poly (v, Vector.fromList [pZero fctx, pOne fctx])
                in
                  (ac3, alpha)
                end
            end
        end
    end

  fun evalUniAt (ac : 'k closure, poly : 'k elt vector, x : 'k elt) : 'k elt =
    let
      val len = Vector.length poly
      fun horner (i, acc) =
        if i < 0 then acc
        else horner (i - 1, add (ac, mul (ac, acc, x), Vector.sub (poly, i)))
    in
      if len = 0 then zero ac else horner (len - 1, zero ac)
    end

  fun powElt (ac : 'k closure, base : 'k elt, exp : IntInf.int) : 'k elt =
    let
      fun go (b, e, acc) =
        if e = zeroI then acc
        else
          let
            val acc' = if IntInf.andb (e, oneI) <> zeroI then mul (ac, acc, b) else acc
            val e' = IntInf.~>> (e, 0w1)
          in
            if e' = zeroI then acc'
            else go (mul (ac, b, b), e', acc')
          end
    in
      go (reduceElt (ac, base), exp, one ac)
    end

  fun isAllPrimeFieldFp (fctx : 'k RingCtx.field_ctx, p : IntInf.int, vec : 'k vector) : bool =
    let
      val r = #ring fctx
      val len = Vector.length vec
      fun go i =
        if i >= len then true
        else
          let val c = Vector.sub (vec, i)
          in
            case IntInf.fromString (#toString r c) of
              SOME k => #equal r (#fromInt r k, c) andalso go (i + 1)
            | NONE => false
          end
    in
      IntInf.> (p, zeroI) andalso go 0
    end

  fun splitSquarefree (ac : 'k closure, poly0 : 'k elt vector) : 'k closure * 'k elt list =
    let
      val fctx = #base ac
      val pChar = #characteristic (#ring fctx)
      val (ac1, poly) = normalizeMonicUni (ac, poly0)
      val d = Vector.length poly - 1
    in
      if d <= 0 then (ac1, [])
      else if d = 1 then (ac1, [neg (ac1, Vector.sub (poly, 0))])
      else
        case tryAsBasePoly (ac1, poly) of
          SOME baseVec =>
            (case factorOverBase (fctx, baseVec) of
               facs as (_ :: _ :: _) =>
                 List.foldl
                   (fn (facK, (curAc, acc)) =>
                     let val (acN, rs) = splitSquarefree (curAc, Vector.map Const facK)
                     in (acN, acc @ rs) end)
                   (ac1, []) facs
             | _ =>
                 if isAllPrimeFieldFp (fctx, pChar, baseVec) then
                   (* Irreducible over F_p: all d roots are the Frobenius orbit {r, r^p, ..., r^{p^{d-1}}} in F_p(r) *)
                   let
                     val (ac2, r0) = adjoinRoot (ac1, poly)
                     fun frobOrbit (j, cur, acc) =
                       if j >= d then List.rev acc
                       else frobOrbit (j + 1, powElt (ac2, cur, pChar), cur :: acc)
                   in
                     (ac2, frobOrbit (0, r0, []))
                   end
                 else
                   let
                     val (ac2, r) = adjoinRoot (ac1, poly)
                     val lin = Vector.fromList [neg (ac2, r), one ac2]
                     val (q, _) = divRemMonicUni (ac2, poly, lin)
                     val (ac3, rest) = splitSquarefree (ac2, q)
                   in
                     (ac3, r :: rest)
                   end)
        | NONE =>
            let
              val (ac2, r) = adjoinRoot (ac1, poly)
              val lin = Vector.fromList [neg (ac2, r), one ac2]
              val (q, _) = divRemMonicUni (ac2, poly, lin)
              val (ac3, rest) = splitSquarefree (ac2, q)
            in
              (ac3, r :: rest)
            end
    end

  fun roots (ac : 'k closure, poly0 : 'k elt vector) : 'k closure * ('k elt * int) list =
    let
      val (ac1, monic) = normalizeMonicUni (ac, poly0)
      val deg = Vector.length monic - 1
    in
      if deg < 0 then
        MathError.raiseError (MathError.Domain, "AlgClosure.roots", "zero polynomial has infinitely many roots")
      else if deg = 0 then
        (ac1, [])
      else
        let
          val (ac2, sqFacs) = squarefreeDecomp (ac1, monic)
          fun collect ([], curAc, acc) = (curAc, List.rev acc)
            | collect ((fac, mult) :: rest, curAc, acc) =
                let
                  val (acN, rs) = splitSquarefree (curAc, fac)
                  val pairs = List.map (fn r => (r, mult)) rs
                in
                  collect (rest, acN, List.revAppend (pairs, acc))
                end
        in
          collect (sqFacs, ac2, [])
        end
    end

  (* ---- Kronecker linear algebra over K for `minPoly`, `absDegree`, and `simplify` ---- *)

  fun toCoordVec (ac : 'k closure, p0 : 'k elt) : 'k vector =
    let
      val fctx = #base ac
      val r = #ring fctx
      val tri = #tri ac
      val totalD = totalTowerDegree ac
      val arr = Array.array (totalD, #zero r)
      val p = reduceElt (ac, p0)

      fun fill (curP : 'k poly, remaining : (int * 'k poly vector) list, offset : int, stride : int) : unit =
        case remaining of
          [] =>
            (case curP of
               Const c => Array.update (arr, offset, #add r (Array.sub (arr, offset), c))
             | Poly _ => ())
        | (v, mv) :: rest =>
            let
              val dv = Vector.length mv - 1
              val nextStride = stride * dv
            in
              case curP of
                Const _ => fill (curP, rest, offset, nextStride)
              | Poly (u, cs) =>
                  if u = v then
                    let
                      val len = Vector.length cs
                      fun loop i =
                        if i >= len then ()
                        else
                          (fill (Vector.sub (cs, i), rest, offset + i * stride, nextStride);
                           loop (i + 1))
                    in loop 0 end
                  else if u < v then
                    (* u is below v -> degree 0 in v *)
                    fill (curP, rest, offset, nextStride)
                  else
                    ()
            end
      val () = fill (p, List.rev tri, 0, 1)
    in
      Array.vector arr
    end

  (* Computes the minimal annihilating polynomial of `a` in `ac` over `K`, together with
     an echelon basis allowing any element in `K[a]` to be expressed as a polynomial in `a`. *)
  fun annPolyAndSolver (ac : 'k closure, a0 : 'k elt)
      : 'k vector * ('k elt -> 'k vector option) =
    let
      val fctx = #base ac
      val r = #ring fctx
      val totalD = totalTowerDegree ac
      val a = reduceElt (ac, a0)

      fun addVecScaled (dst : 'k array, src : 'k vector, s : 'k) : unit =
        let
          val n = Array.length dst
          fun go i =
            if i >= n then ()
            else
              (Array.update (dst, i, #add r (Array.sub (dst, i), #mul r (s, Vector.sub (src, i))));
               go (i + 1))
        in
          if #isZero r s then () else go 0
        end

      fun reduceAgainst (vec : 'k vector, polyComb : 'k array,
                         pivots : (int * 'k vector * 'k vector) list) : 'k vector * 'k vector =
        let
          val vArr = Array.tabulate (totalD, fn i => Vector.sub (vec, i))
          fun step [] = ()
            | step ((pCol, pVec, pComb) :: rest) =
                let val c = Array.sub (vArr, pCol)
                in
                  if #isZero r c then step rest
                  else
                    let val negC = #neg r c
                    in
                      addVecScaled (vArr, pVec, negC);
                      addVecScaled (polyComb, pComb, negC);
                      step rest
                    end
                end
          val () = step pivots
        in
          (Array.vector vArr, Array.vector polyComb)
        end

      fun firstNonZero (v : 'k vector) : int option =
        let
          val n = Vector.length v
          fun go i =
            if i >= n then NONE
            else if not (#isZero r (Vector.sub (v, i))) then SOME i
            else go (i + 1)
        in go 0 end

      fun build (deg : int, curPow : 'k elt, pivotsRev : (int * 'k vector * 'k vector) list)
          : 'k vector * (int * 'k vector * 'k vector) list =
        let
          val pivots = List.rev pivotsRev
          val comb = Array.array (totalD + 1, #zero r)
          val () = Array.update (comb, deg, #one r)
          val (remVec, combVec) = reduceAgainst (toCoordVec (ac, curPow), comb, pivots)
        in
          case firstNonZero remVec of
            NONE => (trimK fctx combVec, pivots)
          | SOME pCol =>
              let
                val invP = #inv fctx (Vector.sub (remVec, pCol))
                val normV = Vector.map (fn x => #mul r (x, invP)) remVec
                val normC = Vector.map (fn x => #mul r (x, invP)) combVec
                val nextPow = mul (ac, curPow, a)
              in
                build (deg + 1, nextPow, (pCol, normV, normC) :: pivotsRev)
              end
        end

      val (annPoly, pivots) = build (0, one ac, [])
      val annDeg = Vector.length annPoly - 1

      fun express (target : 'k elt) : 'k vector option =
        let
          val vArr = Array.tabulate (totalD, fn i => Vector.sub (toCoordVec (ac, target), i))
          val cArr = Array.array (totalD + 1, #zero r)
          fun step [] = ()
            | step ((pCol, pVec, pComb) :: rest) =
                let val c = Array.sub (vArr, pCol)
                in
                  if #isZero r c then step rest
                  else
                    (addVecScaled (vArr, pVec, #neg r c);
                     addVecScaled (cArr, pComb, c);
                     step rest)
                end
          val () = step pivots
          val remOk = not (Option.isSome (firstNonZero (Array.vector vArr)))
        in
          if remOk then SOME (trimK fctx (Vector.tabulate (annDeg, fn i => Array.sub (cArr, i))))
          else NONE
        end
    in
      (annPoly, express)
    end

  fun evalBasePolyAt (ac : 'k closure, pK : 'k vector, x : 'k elt) : 'k elt =
    let
      val len = Vector.length pK
      fun horner (i, acc) =
        if i < 0 then acc
        else horner (i - 1, add (ac, mul (ac, acc, x), Const (Vector.sub (pK, i))))
    in
      if len = 0 then zero ac else horner (len - 1, zero ac)
    end

  fun minPoly (ac : 'k closure, a : 'k elt) : 'k closure * 'k vector =
    let
      val fctx = #base ac
      val (ann, _) = annPolyAndSolver (ac, a)
      val factors = factorOverBase (fctx, ann)
    in
      case factors of
        [] => (ac, ann)
      | [irred] => (ac, irred)
      | _ =>
          let
            fun pickFactor [] = (ac, ann)
              | pickFactor (fac :: rest) =
                  let
                    val v = evalBasePolyAt (ac, fac, a)
                    val cl = classifyTri (ac, v)
                  in
                    case #zeroBranches cl of
                      zs as _ :: _ => (pickSmallestClosure zs, fac)
                    | [] => pickFactor rest
                  end
          in
            pickFactor factors
          end
    end

  fun absDegree (ac : 'k closure, a : 'k elt) : 'k closure * int =
    let val (ac', mp) = minPoly (ac, a)
    in (ac', Vector.length mp - 1) end

  fun conjugates (ac : 'k closure, a : 'k elt) : 'k closure * 'k elt list =
    let
      val (ac1, mp) = minPoly (ac, a)
      val deg = Vector.length mp - 1
    in
      if deg <= 1 then (ac1, [reduceElt (ac1, a)])
      else
        let
          val aRed = reduceElt (ac1, a)
          val mpElt = Vector.map Const mp
          val lin = Vector.fromList [neg (ac1, aRed), one ac1]
          val (quotPoly, _) = divRemMonicUni (ac1, mpElt, lin)
          val (ac2, otherRoots) = splitSquarefree (ac1, quotPoly)
        in
          (ac2, reduceElt (ac2, aRed) :: otherRoots)
        end
    end

  (* ---- Simplification (`simplify`) and Pruning (`prune`) ---- *)

  fun prune (ac : 'k closure) : 'k closure =
    let
      val fctx = #base ac
      fun pass (curAc : 'k closure) : 'k closure =
        let
          fun findLinear [] = NONE
            | findLinear ((v, mv) :: rest) =
                let val mvRed = trimUni (curAc, mv)
                in
                  if Vector.length mvRed = 2 then SOME (v, pNeg fctx (Vector.sub (mvRed, 0)))
                  else findLinear rest
                end
        in
          case findLinear (#tri curAc) of
            NONE => curAc
          | SOME (v, rhs) =>
              let
                val remTri = List.filter (fn (u, _) => u <> v) (#tri curAc)
                val nextAc = addSubsts (curAc, [(v, rhs)], remTri)
              in
                pass nextAc
              end
        end
      val cleaned = pass ac
      val triRed =
        List.map (fn (v, mv) => (v, Vector.map (fn c => reduceElt (cleaned, c)) mv)) (#tri cleaned)
      val substsRed =
        List.map (fn (v, rhs) => (v, reduceElt (cleaned, rhs))) (#substs cleaned)
    in
      {
        budget = #budget cleaned,
        base = fctx,
        nextVar = #nextVar cleaned,
        tri = triRed,
        substs = substsRed
      }
    end

  fun simplify (ac0 : 'k closure) : 'k closure =
    let
      val fctx = #base ac0
      val r = #ring fctx
      val ac = prune ac0

      fun varElt v = Poly (v, Vector.fromList [pZero fctx, pOne fctx])

      fun polyKToVar (v : int, pK : 'k vector) : 'k poly =
        makePoly fctx (v, Vector.map Const pK)

      fun simplifyLoop (curAc : 'k closure, fuel : int) : 'k closure =
        let
          val cAc = prune curAc
        in
          if fuel <= 0 then cAc
          else
            case #tri cAc of
              [] => cAc
            | [(v, mv)] =>
                (case tryAsBasePoly (cAc, mv) of
                   NONE => cAc
                 | SOME baseVec =>
                     case factorOverBase (fctx, baseVec) of
                       [] => cAc
                     | [_] => cAc
                     | f1 :: _ =>
                         let
                           val f1Elt = Vector.map Const f1
                           val nextAc = liftClosure (
                             {budget = #budget cAc, base = fctx, nextVar = #nextVar cAc, tri = [], substs = #substs cAc},
                             v, f1Elt, [])
                         in
                           simplifyLoop (nextAc, fuel - 1)
                         end)
            | (v1, m1) :: (v2, m2) :: triRest =>
                (* Simplify the bottom two-layer sub-tower `(v1, m1), (v2, m2)` into a single irreducible generator over K *)
                let
                  val subAc : 'k closure = {
                    budget = #budget cAc,
                    base = fctx,
                    nextVar = #nextVar cAc,
                    tri = [(v1, m1), (v2, m2)],
                    substs = #substs cAc
                  }
                  val subD = (Vector.length m1 - 1) * (Vector.length m2 - 1)
                  val a1 = varElt v1
                  val a2 = varElt v2
                  val maxTry = Int.max (subD * subD + 4, 16)

                  fun tryCoeff k =
                    if k > maxTry then
                      (* Fallback: keep sub-tower as-is if base field has too few elements for linear combo *)
                      cAc
                    else
                      let
                        val pChar = #characteristic r
                        val theta =
                          if IntInf.> (pChar, zeroI) andalso IntInf.>= (IntInf.fromInt k, pChar) then
                            let
                              val shift = k - IntInf.toInt pChar + 1
                              val a1Pow = powElt (subAc, a1, IntInf.fromInt shift)
                            in
                              add (subAc, a1, mul (subAc, a1Pow, a2))
                            end
                          else
                            let val ck = Const (#fromInt r (IntInf.fromInt k))
                            in add (subAc, a1, mul (subAc, ck, a2)) end
                        val (ann, express) = annPolyAndSolver (subAc, theta)
                        val annDeg = Vector.length ann - 1
                        val factors = factorOverBase (fctx, ann)
                      in
                        if List.length factors > 1 then
                          (* Found nontrivial factorization of `ann(theta)` -> split `cAc`! *)
                          let
                            fun tryFacs [] = tryCoeff (k + 1)
                              | tryFacs (fac :: restF) =
                                  let
                                    val ev = evalBasePolyAt (cAc, fac, theta)
                                    val cl = classifyTri (cAc, ev)
                                  in
                                    case #zeroBranches cl of
                                      zs as _ :: _ =>
                                        let val nextAc = pickSmallestClosure zs
                                        in
                                          if totalTowerDegree nextAc < totalTowerDegree cAc then
                                            simplifyLoop (nextAc, fuel - 1)
                                          else tryFacs restF
                                        end
                                    | [] => tryFacs restF
                                  end
                          in
                            tryFacs factors
                          end
                        else if annDeg = subD then
                          (* `theta` is a primitive element of `subAc` with irreducible `ann` of degree `subD`! *)
                          case (express a1, express a2) of
                            (SOME r1, SOME r2) =>
                              let
                                val vNew = #nextVar cAc
                                val newMod = Vector.map Const ann
                                val sub1 = polyKToVar (vNew, r1)
                                val sub2 = polyKToVar (vNew, r2)
                                (* Re-index triRest to fresh var ids > vNew to preserve ascending var-id order *)
                                fun reindex ([], nxtId, subsRev, triRev) =
                                      (nxtId, List.rev subsRev, List.rev triRev)
                                  | reindex ((u, mu) :: rs, nxtId, subsRev, triRev) =
                                      reindex (rs, nxtId + 1, (u, varElt nxtId) :: subsRev, (nxtId, mu) :: triRev)
                                val (finalNext, restSubs, restTri) = reindex (triRest, vNew + 1, [], [])
                                val allNewSubs = (v1, sub1) :: (v2, sub2) :: restSubs
                                val triWithNew = (vNew, newMod) :: restTri
                                val baseAc : 'k closure = {
                                  budget = #budget cAc,
                                  base = fctx,
                                  nextVar = finalNext,
                                  tri = triWithNew,
                                  substs = #substs cAc
                                }
                                val nextAc = addSubsts (baseAc, allNewSubs, triWithNew)
                              in
                                simplifyLoop (nextAc, fuel - 1)
                              end
                          | _ => tryCoeff (k + 1)
                        else
                          tryCoeff (k + 1)
                      end
                in
                  tryCoeff 1
                end
        end
    in
      simplifyLoop (ac, Int.max (16, totalTowerDegree ac * 4))
    end

  (* ---- Pretty ASCII formatting ---- *)

  fun toString (ac : 'k closure, a0 : 'k elt) : string =
    let
      val fctx = #base ac
      val r = #ring fctx
      val a = reduceElt (ac, a0)

      fun fmtPoly (p : 'k poly) : string =
        case p of
          Const c => #toString r c
        | Poly (v, cs) =>
            let
              val vName = "r" ^ Int.toString (v + 1)
              val len = Vector.length cs
              fun isOneP (Const c) = #equal r (c, #one r)
                | isOneP (Poly _) = false
              fun fmtCoeff (ci : 'k poly) : string =
                case ci of
                  Const c => #toString r c
                | Poly _ => "(" ^ fmtPoly ci ^ ")"
              fun fmtTerm (i, ci) =
                if i = 0 then fmtPoly ci
                else if i = 1 then
                  if isOneP ci then vName else fmtCoeff ci ^ "*" ^ vName
                else
                  let val vp = vName ^ "^" ^ Int.toString i
                  in if isOneP ci then vp else fmtCoeff ci ^ "*" ^ vp end
              fun collect (i, acc) =
                if i >= len then acc
                else
                  let val ci = Vector.sub (cs, i)
                  in
                    if isStructZero fctx ci then collect (i + 1, acc)
                    else collect (i + 1, fmtTerm (i, ci) :: acc)
                  end
            in
              case collect (0, []) of
                [] => #toString r (#zero r)
              | parts => String.concatWith " + " parts
            end
    in
      fmtPoly a
    end
end
