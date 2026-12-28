(* Exact univariate polynomial factorization over `Z[x]` and `Q[x]` (Hensel
   lifting + van Hoeij LLL recombination), Sturm root counting, VCA real root
   isolation, and certified complex roots (Aberth-Ehrlich + Krawczyk / Smith).

   Implements: POLY_FACTOR *)

structure PolyFactor :> POLY_FACTOR =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  (* ---- Small IntInf / Modular / Array utilities ---- *)

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x0, y0) = if y0 = zeroI then x0 else go (y0, IntInf.rem (x0, y0))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int)
        : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val {g, u = u0, v = v0} =
        go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun invModOpt (a : IntInf.int, m : IntInf.int) : IntInf.int option =
    let
      val a0 = IntInf.mod (a, m)
      val {g, u, ...} = extGcdInf (a0, m)
    in
      if g = oneI then SOME (IntInf.mod (u, m)) else NONE
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun centerLift (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val c = IntInf.mod (a, m)
      val half = IntInf.~>> (m, 0w1)
    in
      if IntInf.> (c, half) then IntInf.- (c, m) else c
    end

  fun centerLiftPoly (p : IntPoly.t, m : IntInf.int) : IntPoly.t =
    IntPoly.fromCoeffs
      (Vector.map (fn c => centerLift (c, m)) (IntPoly.toCoeffs p))

  fun modPoly (p : IntPoly.t, m : IntInf.int) : IntPoly.t =
    IntPoly.fromCoeffs
      (Vector.map (fn c => IntInf.mod (c, m)) (IntPoly.toCoeffs p))

  fun modMulPoly (a : IntPoly.t, b : IntPoly.t, m : IntInf.int) : IntPoly.t =
    modPoly (IntPoly.mul (a, b), m)

  fun modScalePoly (c : IntInf.int, a : IntPoly.t, m : IntInf.int) : IntPoly.t =
    let
      val c0 = IntInf.mod (c, m)
    in
      if c0 = zeroI orelse IntPoly.isZero a then IntPoly.zero
      else
        IntPoly.fromCoeffs
          (Vector.map (fn ai => IntInf.mod (IntInf.* (c0, ai), m)) (IntPoly.toCoeffs a))
    end

  fun roundDivNearest (num : IntInf.int, den : IntInf.int) : IntInf.int =
    let
      val absD = IntInf.abs den
      val absN = IntInf.abs num
      val q = IntInf.quot (IntInf.+ (IntInf.* (twoI, absN), absD), IntInf.* (twoI, absD))
      val neg = (IntInf.< (num, zeroI)) <> (IntInf.< (den, zeroI))
    in
      if neg then IntInf.~ q else q
    end

  fun ceilLogBase (target : IntInf.int, p : IntInf.int) : int =
    let
      fun go (cur, e) =
        if IntInf.> (cur, target) then e
        else go (IntInf.* (cur, p), e + 1)
    in
      go (p, 1)
    end

  fun intPolyCmp (a : IntPoly.t, b : IntPoly.t) : order =
    case Int.compare (IntPoly.degree a, IntPoly.degree b) of
      EQUAL =>
        let
          fun go i =
            if i < 0 then EQUAL
            else
              case IntInf.compare (IntPoly.coeff (a, i), IntPoly.coeff (b, i)) of
                EQUAL => go (i - 1)
              | ord => ord
        in
          go (IntPoly.degree a)
        end
    | ord => ord

  fun sortIntFactorPairs (xs : (IntPoly.t * int) list) : (IntPoly.t * int) list =
    let
      fun cmp ((p1, e1), (p2, e2)) =
        case intPolyCmp (p1, p2) of
          EQUAL => Int.compare (e1, e2)
        | ord => ord
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], ys) = ys
        | merge (xs0, []) = xs0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun msort [] = []
        | msort [a] = [a]
        | msort l =
            let val (a, b) = split l in merge (msort a, msort b) end
    in
      msort xs
    end

  fun integralLll (rows : IntInf.int list list) : IntInf.int array array * IntInf.int array =
    ArithFn.integralLll {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)} rows

  (* ---- Root bound (Fujiwara + Graeffe) ---- *)

  fun fujiwaraRat (prec : int, p : IntPoly.t) : RealBall.t =
    let
      val d = IntPoly.degree p
      val lc = RealBall.abs (RealBall.fromIntInf (IntPoly.lead p))
      fun loop (k, best) =
        if k > d then best
        else
          let
            val ck = IntPoly.coeff (p, d - k)
          in
            if ck = zeroI then loop (k + 1, best)
            else
              let
                val ratio = RealBall.divide prec
                  (RealBall.abs (RealBall.fromIntInf ck), lc)
                val r =
                  if k = 1 then ratio
                  else RealElem.exp prec
                    (RealBall.divide prec (RealElem.ln prec ratio, RealBall.fromInt k))
                val cand =
                  if k = d then r
                  else RealBall.mul2Exp (r, oneI)
              in
                loop (k + 1, RealBall.max prec (best, cand))
              end
          end
      val maxVal = loop (1, RealBall.zero)
    in
      RealBall.mul2Exp (maxVal, oneI)
    end

  fun rootsBound (prec : int) (p : RatPoly.t) : RealBall.t =
    if prec < 2 then
      MathError.raiseError (MathError.Precision, "PolyFactor.rootsBound", "precision must be >= 2")
    else if RatPoly.isZero p then
      MathError.raiseError (MathError.Domain, "PolyFactor.rootsBound", "zero polynomial has unbounded roots")
    else if RatPoly.degree p = 0 then RealBall.zero
    else
      let
        val (ip0, _) = RatPoly.clearDenom p
        val ip = IntPoly.primitivePart ip0
        val d = IntPoly.degree ip
        val wp = Int.max (prec + 32, 64)
        val b0 = fujiwaraRat (wp, ip)
        val steps = if d <= 24 then 3 else if d <= 80 then 2 else 1
        fun graeffeLoop (curP, k, best) =
          if k >= steps then best
          else
            let
              val g = IntPoly.primitivePart (IntPoly.graeffe curP)
              val bk = fujiwaraRat (wp, g)
              val shiftExp = IntInf.<< (oneI, Word.fromInt (k + 1))
              val rootBk =
                if RealBall.isZero bk then RealBall.zero
                else RealElem.exp wp
                  (RealBall.divide wp (RealElem.ln wp bk, RealBall.fromIntInf shiftExp))
            in
              graeffeLoop (g, k + 1, RealBall.min wp (best, rootBk))
            end
        val raw = graeffeLoop (ip, 0, b0)
        (* Ensure upper bound is strictly >= true Fujiwara/Graeffe upper endpoint *)
        val hiBf = RealBall.upper prec raw
      in
        RealBall.add prec (RealBall.fromBigFloat hiBf, RealBall.zero)
      end

  (* ---- Factorization over Z[x] and Q[x] (Hensel + van Hoeij LLL) ---- *)

  fun intPolyNorm2Sq (p : IntPoly.t) : IntInf.int =
    Vector.foldl (fn (c, acc) => IntInf.+ (acc, IntInf.* (c, c)))
      zeroI (IntPoly.toCoeffs p)

  fun mignotteBound (p : IntPoly.t) : IntInf.int =
    let
      val d = IntPoly.degree p
      val halfD = d div 2
      val (norm2Ceil, rem) = MathBits.sqrtInt (intPolyNorm2Sq p)
      val norm2 = if rem = zeroI then norm2Ceil else IntInf.+ (norm2Ceil, oneI)
    in
      IntInf.* (IntInf.<< (oneI, Word.fromInt halfD), norm2)
    end

  fun fujiwaraIntBound (p : IntPoly.t) : IntInf.int =
    let
      val d = IntPoly.degree p
      val lc = IntInf.abs (IntPoly.lead p)
      fun maxRatio (k, best) =
        if k > d then best
        else
          let
            val ck = IntInf.abs (IntPoly.coeff (p, d - k))
          in
            if ck = zeroI then maxRatio (k + 1, best)
            else
              let
                val ceilRat = IntInf.quot (IntInf.+ (ck, IntInf.- (lc, oneI)), lc)
                val r =
                  if k = 1 then ceilRat
                  else IntInf.+ (MathBits.sqrtnInt (ceilRat, k), oneI)
                val cand = if k = d then r else IntInf.* (twoI, r)
              in
                maxRatio (k + 1, if IntInf.> (cand, best) then cand else best)
              end
          end
    in
      IntInf.max (oneI, IntInf.* (twoI, maxRatio (1, zeroI)))
    end

  fun sqfIntPoly (p0 : IntPoly.t) : (IntPoly.t * int) list =
    let
      val pp = IntPoly.primitivePart p0
    in
      if IntPoly.degree pp <= 0 then []
      else
        let
          val dp = IntPoly.deriv pp
          val c = IntPoly.gcd (pp, dp)
          val w = Option.valOf (IntPoly.exactDiv (pp, c))
          fun loop (curW, curC, i, acc) =
            if IntPoly.degree curW <= 0 then List.rev acc
            else
              let
                val y = IntPoly.gcd (curW, curC)
                val z = IntPoly.primitivePart (Option.valOf (IntPoly.exactDiv (curW, y)))
                val acc' = if IntPoly.degree z > 0 then (z, i) :: acc else acc
                val nextC = Option.valOf (IntPoly.exactDiv (curC, y))
              in
                loop (y, nextC, i + 1, acc')
              end
        in
          loop (w, c, 1, [])
        end
    end

  fun stripXPower (p : IntPoly.t) : int * IntPoly.t =
    let
      val cs = IntPoly.toCoeffs p
      val n = Vector.length cs
      fun countZ i =
        if i >= n orelse Vector.sub (cs, i) <> zeroI then i
        else countZ (i + 1)
      val k = countZ 0
    in
      if k = 0 then (0, p)
      else (k, IntPoly.fromCoeffs (Vector.tabulate (n - k, fn i => Vector.sub (cs, i + k))))
    end

  fun reachableDegSet (degs : int list, maxDeg : int) : bool vector =
    let
      val arr = Array.array (maxDeg + 1, false)
      val () = Array.update (arr, 0, true)
      fun addDeg d =
        let
          fun down i =
            if i < d then ()
            else
              (if Array.sub (arr, i - d) then Array.update (arr, i, true) else ();
               down (i - 1))
        in
          down maxDeg
        end
      val () = List.app addDeg degs
    in
      Array.vector arr
    end

  fun modPolySqfCheck (f : IntPoly.t, p : IntInf.int) : bool =
    let
      val fp = modPoly (f, p)
      val dfp = modPoly (IntPoly.deriv f, p)
      fun modDivRem (a0, b0) =
        let
          val da = IntPoly.degree a0
          val db = IntPoly.degree b0
          val invLc = Option.valOf (invModOpt (IntPoly.lead b0, p))
        in
          if da < db then (IntPoly.zero, a0)
          else
            let
              val rArr = Array.tabulate (da + 1, fn i => IntPoly.coeff (a0, i))
              fun step k =
                if k < db then ()
                else
                  let
                    val ck = IntInf.mod (Array.sub (rArr, k), p)
                  in
                    if ck = zeroI then step (k - 1)
                    else
                      let
                        val qk = IntInf.mod (IntInf.* (ck, invLc), p)
                        val sh = k - db
                        fun subL j =
                          if j > db then ()
                          else
                            (Array.update (rArr, sh + j,
                               IntInf.mod (IntInf.- (Array.sub (rArr, sh + j),
                                 IntInf.* (qk, IntPoly.coeff (b0, j))), p));
                             subL (j + 1))
                      in
                        subL 0;
                        step (k - 1)
                      end
                  end
              val () = step da
            in
              (IntPoly.zero, IntPoly.fromCoeffs (Vector.tabulate (db, fn i => Array.sub (rArr, i))))
            end
        end
      fun gcdP (a, b) =
        if IntPoly.isZero b then a
        else gcdP (b, #2 (modDivRem (a, b)))
    in
      IntPoly.degree (gcdP (fp, dfp)) = 0
    end

  fun chooseGoodPrimes (f : IntPoly.t, count : int) : (IntInf.int * IntPoly.t list) list =
    let
      val lc = IntPoly.lead f
      fun search (pSeed, found) =
        if List.length found >= count then List.rev found
        else
          let
            val p = Prime.nextPrime pSeed
          in
            if IntInf.rem (lc, p) <> zeroI andalso modPolySqfCheck (f, p) then
              let
                val (_, facs) = PolyCtx.factorModPrime (p, f)
                val facPolys = List.map #1 facs
              in
                if List.length facPolys = 1 then
                  [(p, facPolys)]
                else
                  search (IntInf.+ (p, twoI), (p, facPolys) :: found)
              end
            else
              search (IntInf.+ (p, twoI), found)
          end
    in
      search (threeI, [])
    end

  fun zassenhausRecombine (f0 : IntPoly.t, facsMod : IntPoly.t list, mMod : IntInf.int)
        : IntPoly.t list =
    let
      fun go (curF, [], acc) =
            if IntPoly.degree curF > 0 then List.rev (IntPoly.primitivePart curF :: acc)
            else List.rev acc
        | go (curF, remFacs, acc) =
            let
              val r = List.length remFacs
            in
              if IntPoly.degree curF <= 0 then List.rev acc
              else if r <= 1 then List.rev (IntPoly.primitivePart curF :: acc)
              else
                let
                  val fVec = Vector.fromList remFacs
                  val lc = IntPoly.lead curF
                  val maxCard = r div 2
                  val halfDeg = IntPoly.degree curF div 2
                  fun subsetDeg idxs =
                    List.foldl (fn (idx, s) => s + IntPoly.degree (Vector.sub (fVec, idx))) 0 idxs
                  fun compOf idxs =
                    let
                      fun inIdxs i = List.exists (fn j => j = i) idxs
                      fun go (i, acc) =
                        if i < 0 then acc
                        else if inIdxs i then go (i - 1, acc)
                        else go (i - 1, i :: acc)
                    in
                      go (r - 1, [])
                    end
                  fun liftSubset idxs =
                    let
                      val prodMod =
                        List.foldl (fn (idx, pAcc) =>
                          modMulPoly (pAcc, Vector.sub (fVec, idx), mMod))
                          (IntPoly.const (IntInf.mod (lc, mMod))) idxs
                    in
                      IntPoly.primitivePart (centerLiftPoly (prodMod, mMod))
                    end
                  fun tryCard card =
                    if card > maxCard then NONE
                    else
                      let
                        fun choose (startIdx, left, idxs) =
                          if left = 0 then
                            if subsetDeg idxs <= halfDeg then
                              let
                                val cand = liftSubset idxs
                              in
                                if IntPoly.degree cand > 0 andalso IntPoly.degree cand < IntPoly.degree curF then
                                  case IntPoly.exactDiv (curF, cand) of
                                    SOME q => SOME (cand, q, idxs)
                                  | NONE => NONE
                                else NONE
                              end
                            else
                              let
                                (* Reconstruct smaller-degree complement so Landau-Mignotte 2^(d/2) always holds *)
                                val compCand = liftSubset (compOf idxs)
                              in
                                if IntPoly.degree compCand > 0 andalso IntPoly.degree compCand < IntPoly.degree curF then
                                  case IntPoly.exactDiv (curF, compCand) of
                                    SOME fac => SOME (IntPoly.primitivePart fac, compCand, idxs)
                                  | NONE => NONE
                                else NONE
                              end
                          else
                            let
                              fun iter i =
                                if i > r - left then NONE
                                else
                                  case choose (i + 1, left - 1, i :: idxs) of
                                    SOME res => SOME res
                                  | NONE => iter (i + 1)
                            in
                              iter startIdx
                            end
                      in
                        case choose (0, card, []) of
                          SOME res => SOME res
                        | NONE => tryCard (card + 1)
                      end
                in
                  case tryCard 1 of
                    NONE => List.rev (IntPoly.primitivePart curF :: acc)
                  | SOME (fac, quot, usedIdxs) =>
                      let
                        fun isUsed i = List.exists (fn j => j = i) usedIdxs
                        val nextRem =
                          List.rev (#2 (List.foldl (fn (h, (i, l)) =>
                            (i + 1, if isUsed i then l else h :: l)) (0, []) remFacs))
                      in
                        go (IntPoly.primitivePart quot, nextRem, fac :: acc)
                      end
                end
            end
    in
      go (IntPoly.primitivePart f0, facsMod, [])
    end

  fun factorSqfPrimInt (f0 : IntPoly.t) : IntPoly.t list =
    if IntPoly.degree f0 <= 0 then []
    else if IntPoly.degree f0 = 1 then [IntPoly.primitivePart f0]
    else
      let
        val f = IntPoly.primitivePart f0
        val degF = IntPoly.degree f
        val primeTries = chooseGoodPrimes (f, 4)
        val hasIrredPrime =
          List.exists (fn (_, facs) => List.length facs = 1) primeTries
      in
        if hasIrredPrime then [f]
        else
          let
            val degIntersect =
              List.foldl (fn ((_, facs), accVec) =>
                let
                  val s = reachableDegSet (List.map IntPoly.degree facs, degF)
                in
                  Vector.tabulate (degF + 1, fn i =>
                    Vector.sub (accVec, i) andalso Vector.sub (s, i))
                end)
                (Vector.tabulate (degF + 1, fn _ => true))
                primeTries
            fun checkOnlyZeroAndFull i =
              if i >= degF then true
              else if Vector.sub (degIntersect, i) then false
              else checkOnlyZeroAndFull (i + 1)
          in
            if checkOnlyZeroAndFull 1 then [f]
            else
              let
                val (bestP, bestFacs) =
                  List.foldl (fn (cand as (_, fs), cur as (_, cfs)) =>
                    if List.length fs < List.length cfs then cand else cur)
                    (hd primeTries) (tl primeTries)
                val rInit = List.length bestFacs
                val lc = IntPoly.lead f
                val migTarget = IntInf.* (twoI, IntInf.* (lc, mignotteBound f))
              in
                if rInit <= 4 then
                  let
                    val liftExp = ceilLogBase (migTarget, bestP)
                    val mMod = powInf (bestP, liftExp)
                    val liftedRaw =
                      IntPoly.henselLift
                        {poly = f, factors = bestFacs, prime = bestP, liftExp = liftExp}
                    val liftedMonic =
                      List.map (fn h =>
                        let
                          val hm = modPoly (h, mMod)
                          val lch = IntPoly.lead hm
                        in
                          if lch = oneI then hm
                          else modScalePoly (Option.valOf (invModOpt (lch, mMod)), hm, mMod)
                        end) liftedRaw
                  in
                    zassenhausRecombine (f, liftedMonic, mMod)
                  end
                else
                  vanHoeijFactor (f, bestP, bestFacs)
              end
          end
      end

  and vanHoeijFactor (fInit : IntPoly.t, p : IntInf.int, facsPInit : IntPoly.t list) : IntPoly.t list =
    let
      val rInit = List.length facsPInit
      val lcInit = IntPoly.lead fInit
      val fMonicRootBound = IntInf.* (lcInit, fujiwaraIntBound fInit)

      fun makeMonicMod (h : IntPoly.t, mMod : IntInf.int) : IntPoly.t =
        let
          val hm = modPoly (h, mMod)
          val lch = IntPoly.lead hm
        in
          if lch = oneI then hm
          else modScalePoly (Option.valOf (invModOpt (lch, mMod)), hm, mMod)
        end

      fun liftMonic (curF : IntPoly.t, curFacsP : IntPoly.t list, liftExp : int)
            : IntPoly.t list * IntInf.int =
        let
          val mMod = powInf (p, liftExp)
          val liftedRaw =
            IntPoly.henselLift
              {poly = curF, factors = curFacsP, prime = p, liftExp = liftExp}
          val monicFacs = List.map (fn h => makeMonicMod (h, mMod)) liftedRaw
        in
          (monicFacs, mMod)
        end

      (* Compute scaled Newton power sums (lc^k * s_{i, k}) mod mMod for k = 1 .. maxK *)
      fun powerSumsMod (h : IntPoly.t, lc : IntInf.int, maxK : int, mMod : IntInf.int)
            : IntInf.int vector =
        let
          val syms = IntPoly.newtonSym (h, maxK)
          val arr = Array.array (maxK + 1, zeroI)
          fun fill (k, lcPow) =
            if k > maxK then ()
            else
              let
                val lcPow' = IntInf.mod (IntInf.* (lcPow, lc), mMod)
                val sk = IntInf.mod (IntInf.* (lcPow', Vector.sub (syms, k)), mMod)
              in
                Array.update (arr, k, sk);
                fill (k + 1, lcPow')
              end
        in
          fill (1, oneI);
          Array.vector arr
        end

      fun extractAndSplit (curF : IntPoly.t, curFacsP : IntPoly.t list,
                           liftedMonic : IntPoly.t list, mMod : IntInf.int,
                           candVecs : IntInf.int vector list, foundAcc : IntPoly.t list)
            : IntPoly.t * IntPoly.t list * IntPoly.t list * IntPoly.t list =
        let
          val r = List.length liftedMonic
          val hVec = Vector.fromList liftedMonic
          val fpVec = Vector.fromList curFacsP
          fun norm01 (v : IntInf.int vector) : int list option =
            let
              val all01 = Vector.foldl (fn (x, ok) => ok andalso (x = zeroI orelse x = oneI)) true v
              val all0Neg1 =
                Vector.foldl (fn (x, ok) => ok andalso (x = zeroI orelse x = IntInf.fromInt (~1))) true v
            in
              if all01 then
                SOME (List.filter (fn i => i >= 0)
                  (List.tabulate (r, fn i => if Vector.sub (v, i) = oneI then i else ~1)))
              else if all0Neg1 then
                SOME (List.filter (fn i => i >= 0)
                  (List.tabulate (r, fn i => if Vector.sub (v, i) = IntInf.fromInt (~1) then i else ~1)))
              else NONE
            end
          fun tryVecs (fRem, aliveMask, [], fOut) =
                let
                  val remP =
                    List.rev (#2 (List.foldl (fn (h, (i, l)) =>
                      (i + 1, if Vector.sub (aliveMask, i) then h :: l else l)) (0, []) curFacsP))
                  val remL =
                    List.rev (#2 (List.foldl (fn (h, (i, l)) =>
                      (i + 1, if Vector.sub (aliveMask, i) then h :: l else l)) (0, []) liftedMonic))
                in
                  (fRem, remP, remL, fOut)
                end
            | tryVecs (fRem, aliveMask, v :: vs, fOut) =
                if IntPoly.degree fRem <= 0 then
                  tryVecs (fRem, aliveMask, [], fOut)
                else
                  case norm01 v of
                    NONE => tryVecs (fRem, aliveMask, vs, fOut)
                  | SOME idxs =>
                      let
                        val validIdxs = List.filter (fn i => Vector.sub (aliveMask, i)) idxs
                        val numAlive = Vector.foldl (fn (b, c) => if b then c + 1 else c) 0 aliveMask
                      in
                        if null validIdxs orelse List.length validIdxs >= numAlive then
                          tryVecs (fRem, aliveMask, vs, fOut)
                        else
                          let
                            val subDeg =
                              List.foldl (fn (idx, s) => s + IntPoly.degree (Vector.sub (hVec, idx))) 0 validIdxs
                            val testIdxs =
                              if subDeg <= IntPoly.degree fRem div 2 then validIdxs
                              else
                                List.filter
                                  (fn i => Vector.sub (aliveMask, i) andalso
                                           not (List.exists (fn j => j = i) validIdxs))
                                  (List.tabulate (r, fn i => i))
                            val lcRem = IntPoly.lead fRem
                            val prodMod =
                              List.foldl (fn (idx, pAcc) =>
                                modMulPoly (pAcc, Vector.sub (hVec, idx), mMod))
                                (IntPoly.const (IntInf.mod (lcRem, mMod))) testIdxs
                            val cand = IntPoly.primitivePart (centerLiftPoly (prodMod, mMod))
                          in
                            if IntPoly.degree cand > 0 andalso IntPoly.degree cand < IntPoly.degree fRem then
                              case IntPoly.exactDiv (fRem, cand) of
                                SOME q =>
                                  let
                                    val newMask = Vector.tabulate (r, fn i =>
                                      Vector.sub (aliveMask, i) andalso
                                      not (List.exists (fn j => j = i) testIdxs))
                                    val subFacs =
                                      if List.length testIdxs <= 1 then [cand]
                                      else if List.length testIdxs <= 4 then
                                        let
                                          val subL = List.map (fn i => Vector.sub (hVec, i)) testIdxs
                                        in
                                          zassenhausRecombine (cand, subL, mMod)
                                        end
                                      else
                                        let
                                          val subP = List.map (fn i => Vector.sub (fpVec, i)) testIdxs
                                        in
                                          vanHoeijFactor (cand, p, subP)
                                        end
                                  in
                                    tryVecs (IntPoly.primitivePart q, newMask, vs, subFacs @ fOut)
                                  end
                              | NONE => tryVecs (fRem, aliveMask, vs, fOut)
                            else
                              tryVecs (fRem, aliveMask, vs, fOut)
                          end
                      end
        in
          tryVecs (curF, Vector.tabulate (r, fn _ => true), candVecs, foundAcc)
        end

      fun runRounds (curF : IntPoly.t, curFacsP : IntPoly.t list,
                     candBasis : IntInf.int vector list, kStart : int,
                     trySmallFirst : bool, acc : IntPoly.t list)
            : IntPoly.t list =
        let
          val r = List.length curFacsP
          val dF = IntPoly.degree curF
        in
          if dF <= 0 then acc
          else if r <= 1 then IntPoly.primitivePart curF :: acc
          else if r <= 4 then
            let
              val mig = IntInf.* (twoI, IntInf.* (IntPoly.lead curF, mignotteBound curF))
              val liftExp = ceilLogBase (mig, p)
              val (lifted, mMod) = liftMonic (curF, curFacsP, liftExp)
            in
              zassenhausRecombine (curF, lifted, mMod) @ acc
            end
          else if kStart > Int.min (dF, 2 * r) then
            let
              val mig = IntInf.* (twoI, IntInf.* (IntPoly.lead curF, mignotteBound curF))
              val liftExp = ceilLogBase (mig, p)
              val (lifted, mMod) = liftMonic (curF, curFacsP, liftExp)
            in
              zassenhausRecombine (curF, lifted, mMod) @ acc
            end
          else if trySmallFirst andalso List.length candBasis <= 4 then
            let
              val mig = IntInf.* (twoI, IntInf.* (IntPoly.lead curF, mignotteBound curF))
              val liftExp = ceilLogBase (mig, p)
              val (lifted, mMod) = liftMonic (curF, curFacsP, liftExp)
              (* Enumerate {-1, 0, 1} combinations of candBasis *)
              val basisVec = Vector.fromList candBasis
              val nb = Vector.length basisVec
              fun addSubsets (curSum, i, out) =
                if i >= nb then curSum :: out
                else
                  let
                    val bi = Vector.sub (basisVec, i)
                    val sumPlus = Vector.tabulate (r, fn j =>
                      IntInf.+ (Vector.sub (curSum, j), Vector.sub (bi, j)))
                    val sumMinus = Vector.tabulate (r, fn j =>
                      IntInf.- (Vector.sub (curSum, j), Vector.sub (bi, j)))
                    val out1 = addSubsets (curSum, i + 1, out)
                    val out2 = addSubsets (sumPlus, i + 1, out1)
                  in
                    addSubsets (sumMinus, i + 1, out2)
                  end
              val allCands = addSubsets (Vector.tabulate (r, fn _ => zeroI), 0, [])
              val (remF, remP, remL, acc1) =
                extractAndSplit (curF, curFacsP, lifted, mMod, allCands, acc)
            in
              if IntPoly.degree remF <= 0 then acc1
              else if List.length remP <= 1 then IntPoly.primitivePart remF :: acc1
              else if List.length remP <= 4 then zassenhausRecombine (remF, remL, mMod) @ acc1
              else if List.length remP < r then
                let
                  val rRem = List.length remP
                  val idRem = List.tabulate (rRem, fn i =>
                    Vector.tabulate (rRem, fn j => if i = j then oneI else zeroI))
                in
                  runRounds (remF, remP, idRem, 1, false, acc1)
                end
              else
                (* Retain reduced candBasis and proceed directly to next LLL round *)
                runRounds (remF, remP, candBasis, kStart, false, acc1)
            end
          else
            let
              val kEnd = Int.min (dF, kStart + 3)
              val ks = List.tabulate (kEnd - kStart + 1, fn i => kStart + i)
              val lc = IntPoly.lead curF
              val bShifts = List.map (fn k =>
                let
                  val bk = IntInf.* (IntInf.fromInt dF, powInf (fMonicRootBound, k))
                  val e = ceilLogBase (IntInf.* (twoI, bk), p)
                in
                  (k, e, powInf (p, e))
                end) ks
              val bShiftVec = Vector.fromList bShifts
              val maxB = List.foldl (fn ((_, e, _), mx) => Int.max (e, mx)) 0 bShifts
              val extraBits = r + 24
              val minExtraExp = ceilLogBase (IntInf.<< (oneI, Word.fromInt extraBits), p)
              val mig = IntInf.* (twoI, IntInf.* (lc, mignotteBound curF))
              val liftExp = Int.max (ceilLogBase (mig, p), maxB + minExtraExp)
              val (lifted, mMod) = liftMonic (curF, curFacsP, liftExp)
              val pSums = List.map (fn h => powerSumsMod (h, lc, kEnd, mMod)) lifted
              val pSumVec = Vector.fromList pSums
              val wScale = IntInf.fromInt (r + 1)
              val numCols = Vector.length bShiftVec
              val pDiffVec = Vector.tabulate (numCols, fn c =>
                let val (_, bExp, _) = Vector.sub (bShiftVec, c) in
                  powInf (p, liftExp - bExp)
                end)
              (* Pre-round power sums per individual modular factor so any 0/1 combination
                 incurs rounding error <= (r+1)/2 regardless of candBasis coordinates. *)
              val uTable = Vector.tabulate (r, fn i =>
                let val psI = Vector.sub (pSumVec, i) in
                  Vector.tabulate (numCols, fn c =>
                    let val (k, _, pB) = Vector.sub (bShiftVec, c) in
                      roundDivNearest (centerLift (Vector.sub (psI, k), mMod), pB)
                    end)
                end)

              val topRows =
                List.map (fn bRow =>
                  let
                    val firstPart = List.tabulate (r, fn i => IntInf.* (wScale, Vector.sub (bRow, i)))
                    val tailPart =
                      List.tabulate (numCols, fn c =>
                        let
                          val pDiff = Vector.sub (pDiffVec, c)
                          fun sumLoop (i, accS) =
                            if i >= r then accS
                            else
                              let val ci = Vector.sub (bRow, i) in
                                if ci = zeroI then sumLoop (i + 1, accS)
                                else sumLoop (i + 1, IntInf.+ (accS,
                                  IntInf.* (ci, Vector.sub (Vector.sub (uTable, i), c))))
                              end
                        in
                          centerLift (sumLoop (0, zeroI), pDiff)
                        end)
                  in
                    firstPart @ tailPart
                  end) candBasis

              val modRows =
                List.tabulate (numCols, fn colIdx =>
                  let
                    val pDiff = Vector.sub (pDiffVec, colIdx)
                  in
                    List.tabulate (r + numCols, fn j =>
                      if j = r + colIdx then pDiff else zeroI)
                  end)

              val (redMat, dArr) = integralLll (topRows @ modRows)
              val mTotal = Array.length redMat
              val boundNum =
                IntInf.* (IntInf.* (wScale, wScale),
                  IntInf.+ (IntInf.fromInt r, IntInf.fromInt numCols))

              (* Gram-Schmidt cutoff: drop trailing rows with ||b_i^*||^2 > boundNum *)
              fun findCutoff idx =
                if idx < 0 then 0
                else
                  let
                    val num = Array.sub (dArr, idx + 1)
                    val den = Array.sub (dArr, idx)
                  in
                    if IntInf.> (num, IntInf.* (boundNum, den)) then findCutoff (idx - 1)
                    else idx + 1
                  end
              val keepCount = findCutoff (mTotal - 1)

              val newBasis =
                let
                  fun collect (i, out) =
                    if i >= keepCount then List.rev out
                    else
                      let
                        val row = Array.sub (redMat, i)
                        val v = Vector.tabulate (r, fn j => IntInf.quot (Array.sub (row, j), wScale))
                        val isZeroV = Vector.foldl (fn (x, z) => z andalso x = zeroI) true v
                      in
                        if isZeroV then collect (i + 1, out)
                        else collect (i + 1, v :: out)
                      end
                in
                  collect (0, [])
                end

              val (remF, remP, _, acc1) =
                extractAndSplit (curF, curFacsP, lifted, mMod, newBasis, acc)
            in
              if IntPoly.degree remF <= 0 then acc1
              else if List.length remP = 1 then IntPoly.primitivePart remF :: acc1
              else if List.length remP = r then
                if List.length newBasis <= 1 then IntPoly.primitivePart remF :: acc1
                else runRounds (remF, remP, newBasis, kEnd + 1, true, acc1)
              else
                let
                  val rRem = List.length remP
                  val idRem = List.tabulate (rRem, fn i =>
                    Vector.tabulate (rRem, fn j => if i = j then oneI else zeroI))
                in
                  runRounds (remF, remP, idRem, 1, false, acc1)
                end
            end
        end
      val initBasis =
        List.tabulate (rInit, fn i => Vector.tabulate (rInit, fn j => if i = j then oneI else zeroI))
    in
      runRounds (fInit, facsPInit, initBasis, 1, false, [])
    end

  fun factorIntPoly (p : IntPoly.t) : IntInf.int * (IntPoly.t * int) list =
    if IntPoly.isZero p then
      MathError.raiseError (MathError.Domain, "PolyFactor.factorIntPoly", "cannot factor zero polynomial")
    else
      let
        val c = IntPoly.content p
        val signedC = if IntInf.< (IntPoly.lead p, zeroI) then IntInf.~ c else c
        val pp = IntPoly.primitivePart p
      in
        if IntPoly.degree pp = 0 then (signedC, [])
        else
          let
            val (xExp, ppNoX) = stripXPower pp
            val xFacs = if xExp > 0 then [(IntPoly.x, xExp)] else []
            val sqfParts = sqfIntPoly ppNoX
            val irredPairs =
              List.concat (List.map (fn (g, mult) =>
                List.map (fn irred => (irred, mult)) (factorSqfPrimInt g)) sqfParts)
          in
            (signedC, sortIntFactorPairs (xFacs @ irredPairs))
          end
      end

  fun factorRatPoly (p : RatPoly.t) : Rational.t * (RatPoly.t * int) list =
    if RatPoly.isZero p then
      MathError.raiseError (MathError.Domain, "PolyFactor.factorRatPoly", "cannot factor zero polynomial")
    else
      let
        val lc = RatPoly.lead p
        val (ip, _) = RatPoly.clearDenom p
        val (_, intFacs) = factorIntPoly ip
        val ratFacs =
          List.map (fn (f, e) => (RatPoly.makeMonic (RatPoly.fromIntPoly f), e)) intFacs
      in
        (lc, ratFacs)
      end

  fun isIrreducibleInt (p : IntPoly.t) : bool =
    if IntPoly.degree p <= 0 then false
    else if IntPoly.degree p = 1 then IntPoly.content p = oneI
    else if IntPoly.content p <> oneI then false
    else
      let
        val (_, facs) = factorIntPoly p
      in
        case facs of
          [(_, 1)] => true
        | _ => false
      end

  fun isIrreducibleRat (p : RatPoly.t) : bool =
    if RatPoly.degree p <= 0 then false
    else if RatPoly.degree p = 1 then true
    else
      let
        val (ip, _) = RatPoly.clearDenom p
      in
        isIrreducibleInt (IntPoly.primitivePart ip)
      end

  (* ---- Sturm sequences and exact root counting ---- *)

  fun posPrim (p : IntPoly.t) : IntPoly.t =
    let
      val c = IntPoly.content p
    in
      if IntInf.<= (c, oneI) then p
      else
        let
          val coeffs = IntPoly.toCoeffs p
        in
          IntPoly.fromCoeffs (Vector.map (fn a => IntInf.quot (a, c)) coeffs)
        end
    end

  fun sturmSequence (p : IntPoly.t) : IntPoly.t list =
    let
      val p0 = IntPoly.primitivePart p
      val p1 = posPrim (IntPoly.deriv p0)
      fun go (a, b, acc) =
        if IntPoly.degree b <= 0 then List.rev (b :: acc)
        else
          let
            val lcb = IntPoly.lead b
            val bPos = if IntInf.< (lcb, zeroI) then IntPoly.neg b else b
            val (_, rem) = IntPoly.pseudoDivRem (a, bPos)
          in
            if IntPoly.isZero rem then List.rev (b :: acc)
            else
              let
                val nxt = posPrim (IntPoly.neg rem)
              in
                go (b, nxt, b :: acc)
              end
          end
    in
      go (p0, p1, [p0])
    end

  fun evalIntPolySignAtRat (p : IntPoly.t, r : Rational.t) : int =
    if IntPoly.isZero p then 0
    else
      let
        val d = IntPoly.degree p
        val num = Rational.num r
        val den = Rational.den r
        (* Horner in homogeneous form: sum c_k num^k den^(d-k) *)
        fun horner (i, acc) =
          if i < 0 then IntInf.sign acc
          else
            let
              val denPow = powInf (den, d - i)
              val term = IntInf.* (IntPoly.coeff (p, i), denPow)
            in
              horner (i - 1, IntInf.+ (IntInf.* (acc, num), term))
            end
      in
        horner (d, zeroI)
      end

  fun signChanges (signs : int list) : int =
    let
      fun go ([], _, cnt) = cnt
        | go (s :: ss, prev, cnt) =
            if s = 0 then go (ss, prev, cnt)
            else if prev <> 0 andalso s <> prev then go (ss, s, cnt + 1)
            else go (ss, s, cnt)
    in
      go (signs, 0, 0)
    end

  fun sturmVariationsAt (seq : IntPoly.t list, r : Rational.t) : int =
    signChanges (List.map (fn p => evalIntPolySignAtRat (p, r)) seq)

  fun sturmVariationsInf (seq : IntPoly.t list, posInf : bool) : int =
    let
      fun signAtInf p =
        let
          val s = IntInf.sign (IntPoly.lead p)
        in
          if posInf then s
          else if IntPoly.degree p mod 2 = 1 then ~s
          else s
        end
    in
      signChanges (List.map signAtInf seq)
    end

  fun divideOutRatRoot (p : IntPoly.t, r : Rational.t) : IntPoly.t =
    let
      val lin = IntPoly.fromCoeffs (Vector.fromList [IntInf.~ (Rational.num r), Rational.den r])
    in
      case IntPoly.exactDiv (p, lin) of
        SOME q => IntPoly.primitivePart q
      | NONE => p
    end

  fun sturmCount (p : RatPoly.t, rangeOpt : (Rational.t * Rational.t) option) : int =
    if RatPoly.isZero p then
      MathError.raiseError (MathError.Domain, "PolyFactor.sturmCount", "zero polynomial has infinitely many roots")
    else if RatPoly.degree p = 0 then 0
    else
      let
        val (ip0, _) = RatPoly.clearDenom p
        val pp = IntPoly.primitivePart ip0
        val g = IntPoly.gcd (pp, IntPoly.deriv pp)
        val sqfP = IntPoly.primitivePart (Option.valOf (IntPoly.exactDiv (pp, g)))
      in
        case rangeOpt of
          NONE =>
            let
              val seq = sturmSequence sqfP
            in
              sturmVariationsInf (seq, false) - sturmVariationsInf (seq, true)
            end
        | SOME (a, b) =>
            if Rational.>= (a, b) then 0
            else
              let
                val (p1, _) =
                  if evalIntPolySignAtRat (sqfP, a) = 0 then (divideOutRatRoot (sqfP, a), true)
                  else (sqfP, false)
                val (p2, bIsRoot) =
                  if IntPoly.degree p1 > 0 andalso evalIntPolySignAtRat (p1, b) = 0 then
                    (divideOutRatRoot (p1, b), true)
                  else (p1, false)
                val bonus = if bIsRoot then 1 else 0
              in
                if IntPoly.degree p2 <= 0 then bonus
                else
                  let
                    val seq = sturmSequence p2
                  in
                    bonus + (sturmVariationsAt (seq, a) - sturmVariationsAt (seq, b))
                  end
              end
      end

  (* ---- VCA Real Root Isolation and Certified Ball Refinement ---- *)

  (* Taylor shift p(x + 1) via Ruffini-Horner in O(d^2) *)
  fun taylorShiftOne (p : IntPoly.t) : IntPoly.t =
    let
      val d = IntPoly.degree p
    in
      if d <= 0 then p
      else
        let
          val arr = Array.tabulate (d + 1, fn i => IntPoly.coeff (p, i))
          fun outer i =
            if i >= d then ()
            else
              let
                fun inner j =
                  if j < i then ()
                  else
                    (Array.update (arr, j, IntInf.+ (Array.sub (arr, j), Array.sub (arr, j + 1)));
                     inner (j - 1))
              in
                inner (d - 1);
                outer (i + 1)
              end
        in
          outer 0;
          IntPoly.fromCoeffs (Array.vector arr)
        end
    end

  (* p_out(x) = 2^d * p(x / 2) *)
  fun scaleHalfArg (p : IntPoly.t) : IntPoly.t =
    let
      val d = IntPoly.degree p
    in
      if d <= 0 then p
      else
        IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
          IntInf.<< (IntPoly.coeff (p, i), Word.fromInt (d - i))))
    end

  fun descartesCount (p : IntPoly.t) : int =
    let
      val d = IntPoly.degree p
      fun go (i, prev, cnt) =
        if i > d then cnt
        else
          let
            val s = IntInf.sign (IntPoly.coeff (p, i))
          in
            if s = 0 then go (i + 1, prev, cnt)
            else if prev <> 0 andalso s <> prev then go (i + 1, s, cnt + 1)
            else go (i + 1, s, cnt)
          end
    in
      go (0, 0, 0)
    end

  (* Number of sign variations of (1 + t)^d * p(1 / (1 + t)) = shift1(recip(p)) *)
  fun vcaBound01 (p : IntPoly.t) : int =
    descartesCount (taylorShiftOne (IntPoly.recip p))

  (* Map p(x) on (a, b) to q(u) = (q_den) * p(a + (b - a) * u) on (0, 1) *)
  fun mapIntervalToUnit (p : IntPoly.t, a : Rational.t, b : Rational.t) : IntPoly.t =
    let
      val d = IntPoly.degree p
      val width = Rational.- (b, a)
      val numA = Rational.num a
      val denA = Rational.den a
      val numW = Rational.num width
      val denW = Rational.den width
      (* Horner in RatPoly? Exact IntPoly via homogeneous linear poly:
         x = (numA * denW + numW * denA * u) / (denA * denW) *)
      val c0 = IntInf.* (numA, denW)
      val c1 = IntInf.* (numW, denA)
      val D = IntInf.* (denA, denW)
      val lin = IntPoly.fromCoeffs (Vector.fromList [c0, c1])
      fun evalHomog (i, acc) =
        if i < 0 then acc
        else
          let
            val dPow = powInf (D, d - i)
            val term = IntPoly.const (IntInf.* (IntPoly.coeff (p, i), dPow))
          in
            evalHomog (i - 1, IntPoly.add (IntPoly.mul (acc, lin), term))
          end
    in
      IntPoly.primitivePart (evalHomog (d, IntPoly.zero))
    end

  (* Isolate all roots of square-free p in (0, 1), returning (lo, hi) pairs where
     lo = hi for exact dyadic rational roots, or lo < hi with unique simple root. *)
  fun vcaIsolateUnit (p0 : IntPoly.t) : (Rational.t * Rational.t) list =
    let
      fun iso (f : IntPoly.t, lo : Rational.t, hi : Rational.t, acc : (Rational.t * Rational.t) list)
            : (Rational.t * Rational.t) list =
        if IntPoly.degree f <= 0 then acc
        else
          let
            val (k0, fNZ) = stripXPower f
            val acc0 = if k0 > 0 then (lo, lo) :: acc else acc
          in
            if IntPoly.degree fNZ <= 0 then acc0
            else
              let
                val v = vcaBound01 fNZ
              in
                if v = 0 then acc0
                else if v = 1 then (lo, hi) :: acc0
                else
                  let
                    val mid = Rational./ (Rational.+ (lo, hi), Rational.fromInt 2)
                    val fLeft0 = scaleHalfArg fNZ
                    val fRight0 = taylorShiftOne fLeft0
                    val isMidRoot = (IntPoly.coeff (fRight0, 0) = zeroI)
                    val (accMid, fRight) =
                      if isMidRoot then
                        let
                          val (_, fR) = stripXPower fRight0
                        in
                          ((mid, mid) :: acc0, fR)
                        end
                      else (acc0, fRight0)
                    val fLeft =
                      if isMidRoot then
                        let
                          (* x = 1 is a root of fLeft0, i.e., (x - 1) | fLeft0 *)
                          val lin = IntPoly.fromCoeffs (Vector.fromList [IntInf.fromInt (~1), oneI])
                        in
                          Option.valOf (IntPoly.exactDiv (fLeft0, lin))
                        end
                      else fLeft0
                    val accR = iso (IntPoly.primitivePart fRight, mid, hi, accMid)
                  in
                    iso (IntPoly.primitivePart fLeft, lo, mid, accR)
                  end
              end
          end
    in
      iso (p0, Rational.zero, Rational.one, [])
    end

  fun intPolyToRatList (p : IntPoly.t) : Rational.t list =
    let
      val cs = IntPoly.toCoeffs p
    in
      List.tabulate (Vector.length cs, fn i => Rational.fromIntInf (Vector.sub (cs, i)))
    end

  fun refineRealRoot (prec : int, p : IntPoly.t, lo0 : Rational.t, hi0 : Rational.t) : RealBall.t =
    if lo0 = hi0 then RealBall.fromRational prec lo0
    else
      let
        val wp = Int.max (prec + 40, 80)
        val bracket = RealBall.fromInterval wp
          (BigFloat.fromRational (wp, BigFloat.ToNegInf, lo0),
           BigFloat.fromRational (wp, BigFloat.ToPosInf, hi0))
        val coeffs = intPolyToRatList p
        val opts : BallCalc.root_opts = {tolBits = prec, maxIters = 128}
      in
        case BallCalc.refinePolyRootReal prec opts (coeffs, bracket) of
          BallCalc.UniqueRoot b => b
        | BallCalc.Uncertified b => b
        | BallCalc.NoRoot => RealBall.add prec (bracket, RealBall.zero)
      end

  fun rootsReal (prec : int) (p : RatPoly.t, rangeOpt : (Rational.t * Rational.t) option)
        : (RealBall.t * int) list =
    if prec < 2 then
      MathError.raiseError (MathError.Precision, "PolyFactor.rootsReal", "precision must be >= 2")
    else if RatPoly.isZero p then
      MathError.raiseError (MathError.Domain, "PolyFactor.rootsReal", "zero polynomial has infinitely many roots")
    else if RatPoly.degree p = 0 then []
    else
      case rangeOpt of
        SOME (a, b) =>
          if Rational.> (a, b) then []
          else if a = b then
            if Rational.isZero (RatPoly.eval (p, a)) then
              let
                val (ip0, _) = RatPoly.clearDenom p
                val pp = IntPoly.primitivePart ip0
                fun countMult (cur, m) =
                  if IntPoly.degree cur > 0 andalso evalIntPolySignAtRat (cur, a) = 0 then
                    countMult (divideOutRatRoot (cur, a), m + 1)
                  else m
              in
                [(RealBall.fromRational prec a, countMult (pp, 0))]
              end
            else []
          else
            rootsRealInterval prec (p, a, b)
      | NONE =>
          let
            val (ip0, _) = RatPoly.clearDenom p
            val sqf = sqfIntPoly (IntPoly.primitivePart ip0)
            val rawRoots =
              List.concat (List.map (fn (g, mult) =>
                let
                  val rs = BallCalc.isolateRealPolyRoots prec (intPolyToRatList g)
                in
                  List.map (fn r => (r, mult)) rs
                end) sqf)
          in
            sortRealRootPairs rawRoots
          end

  and sortRealRootPairs (rawRoots : (RealBall.t * int) list) : (RealBall.t * int) list =
    let
      fun cmpBall ((b1, m1), (b2, m2)) =
        case RealBall.compare (b1, b2) of
          SOME ord => ord
        | NONE =>
            (case BigFloat.compare (RealBall.mid b1, RealBall.mid b2) of
               EQUAL => Int.compare (m1, m2)
             | ord => ord)
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (x :: y :: xs) =
            let val (l, r) = split xs in (x :: l, y :: r) end
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            case cmpBall (x, y) of
              GREATER => y :: merge (x :: xs, ys)
            | _ => x :: merge (xs, y :: ys)
      fun msort [] = []
        | msort [x] = [x]
        | msort xs =
            let val (l, r) = split xs in merge (msort l, msort r) end
    in
      msort rawRoots
    end

  and rootsRealInterval (prec : int) (p : RatPoly.t, aBound : Rational.t, bBound : Rational.t)
        : (RealBall.t * int) list =
    let
      val (ip0, _) = RatPoly.clearDenom p
      val pp = IntPoly.primitivePart ip0
      val sqf = sqfIntPoly pp
      val width = Rational.- (bBound, aBound)
      val rawRoots =
        List.concat (List.map (fn (g, mult) =>
          let
            val (g1, endPts) =
              let
                val (gA, accA) =
                  if evalIntPolySignAtRat (g, aBound) = 0 then
                    (divideOutRatRoot (g, aBound), [(RealBall.fromRational prec aBound, mult)])
                  else (g, [])
                val (gB, accB) =
                  if IntPoly.degree gA > 0 andalso evalIntPolySignAtRat (gA, bBound) = 0 then
                    (divideOutRatRoot (gA, bBound), (RealBall.fromRational prec bBound, mult) :: accA)
                  else (gA, accA)
              in
                (gB, accB)
              end
            val interior =
              if IntPoly.degree g1 <= 0 then []
              else
                let
                  val unitPoly = mapIntervalToUnit (g1, aBound, bBound)
                  val unitIntervals = vcaIsolateUnit unitPoly
                in
                  List.map (fn (uLo, uHi) =>
                    let
                      val xLo = Rational.+ (aBound, Rational.* (width, uLo))
                      val xHi = Rational.+ (aBound, Rational.* (width, uHi))
                    in
                      (refineRealRoot (prec, g1, xLo, xHi), mult)
                    end) unitIntervals
                end
          in
            endPts @ interior
          end) sqf)
    in
      sortRealRootPairs rawRoots
    end

  (* ---- Certified Complex Roots (Aberth-Ehrlich + Krawczyk + Smith) ---- *)

  fun evalComplexPolyDeriv (prec : int, cs : ComplexBall.t vector, z : ComplexBall.t)
        : ComplexBall.t * ComplexBall.t =
    let
      val d = Vector.length cs - 1
      fun go (i, pVal, dpVal) =
        if i < 0 then (pVal, dpVal)
        else
          let
            val ci = Vector.sub (cs, i)
            val dpNext = ComplexBall.add prec (ComplexBall.mul prec (dpVal, z), pVal)
            val pNext = ComplexBall.add prec (ComplexBall.mul prec (pVal, z), ci)
          in
            go (i - 1, pNext, dpNext)
          end
    in
      if d < 0 then (ComplexBall.zero, ComplexBall.zero)
      else go (d - 1, Vector.sub (cs, d), ComplexBall.zero)
    end

  (* Compute Newton step P(z)/P'(z) directly, using reciprocal evaluation for |z| > 1
     to avoid computing z^d and overflowing/losing precision on large roots. *)
  fun evalComplexNewtonStep (prec : int, csMid : ComplexBall.t vector, z : ComplexBall.t)
        : ComplexBall.t option =
    let
      val d = Vector.length csMid - 1
      val zAbs = ComplexBall.abs prec z
    in
      if RealBall.provablyGt (zAbs, RealBall.one) then
        let
          val w = ComplexBall.inv prec z
          fun goRev (i, rVal, drVal) =
            if i > d then (rVal, drVal)
            else
              let
                val ci = Vector.sub (csMid, i)
                val drNext = ComplexBall.add prec (ComplexBall.mul prec (drVal, w), rVal)
                val rNext = ComplexBall.add prec (ComplexBall.mul prec (rVal, w), ci)
              in
                goRev (i + 1, rNext, drNext)
              end
          val (rVal, drVal) = goRev (1, Vector.sub (csMid, 0), ComplexBall.zero)
        in
          if ComplexBall.containsZero rVal then NONE
          else
            let
              val num = ComplexBall.mul prec (z, rVal)
              val den =
                ComplexBall.sub prec
                  (ComplexBall.mul prec (ComplexBall.fromInt d, rVal),
                   ComplexBall.mul prec (w, drVal))
              val denSafe =
                if ComplexBall.containsZero den then
                  ComplexBall.fromRealBall (RealBall.fromRealExact 1.0E~30)
                else den
            in
              SOME (ComplexBall.divide prec (num, denSafe))
            end
        end
      else
        let
          val (pv, dpv) = evalComplexPolyDeriv (prec, csMid, z)
        in
          if ComplexBall.containsZero pv then NONE
          else
            let
              val dpvSafe =
                if ComplexBall.containsZero dpv then
                  ComplexBall.fromRealBall (RealBall.fromRealExact 1.0E~30)
                else dpv
            in
              SOME (ComplexBall.divide prec (pv, dpvSafe))
            end
        end
    end

  fun ballMidComplex (z : ComplexBall.t) : ComplexBall.t =
    ComplexBall.rect
      (RealBall.fromBigFloat (RealBall.mid (ComplexBall.re z)),
       RealBall.fromBigFloat (RealBall.mid (ComplexBall.im z)))

  fun magComplexMax (z : ComplexBall.t) : Mag.t =
    Mag.max (RealBall.rad (ComplexBall.re z), RealBall.rad (ComplexBall.im z))

  fun aberthRoots (wp : int, cs : ComplexBall.t vector) : ComplexBall.t array =
    let
      val d = Vector.length cs - 1
      val csMid = Vector.map ballMidComplex cs
      (* Geometric / Fujiwara root scale in RealBall (overflow-free for arbitrary exponents) *)
      val lcMag = ComplexBall.abs 64 (Vector.sub (csMid, d))
      val rInitBall =
        let
          fun loop (k, best) =
            if k > d then best
            else
              let
                val ckMag = ComplexBall.abs 64 (Vector.sub (csMid, d - k))
              in
                if RealBall.isZero ckMag orelse RealBall.containsZero ckMag then loop (k + 1, best)
                else
                  let
                    val ratio = RealBall.divide 64 (ckMag, lcMag)
                    val cand =
                      if k = 1 then ratio
                      else RealElem.exp 64
                        (RealBall.divide 64 (RealElem.ln 64 ratio, RealBall.fromInt k))
                  in
                    if RealBall.isFinite cand then loop (k + 1, RealBall.max 64 (best, cand))
                    else loop (k + 1, best)
                  end
              end
          val raw = loop (1, RealBall.zero)
        in
          if RealBall.isFinite raw andalso RealBall.provablyGt (raw, RealBall.zero) then
            RealBall.fromBigFloat (RealBall.mid raw)
          else RealBall.one
        end
      val pi = 3.14159265358979323846
      val zs = Array.tabulate (d, fn j =>
        let
          val theta = 2.0 * pi * Real.fromInt j / Real.fromInt d + 0.17319 + 0.031 * Real.fromInt (j mod 5)
          val factor = RealBall.fromRealExact
            (0.7 + 0.5 * Real.fromInt ((j * 7) mod d) / Real.fromInt (Int.max (1, d)))
          val rBall = RealBall.mul 64 (rInitBall, factor)
          val rx = RealBall.fromBigFloat (RealBall.mid
            (RealBall.mul 64 (rBall, RealBall.fromRealExact (Math.cos theta))))
          val ry = RealBall.fromBigFloat (RealBall.mid
            (RealBall.mul 64 (rBall, RealBall.fromRealExact (Math.sin theta))))
        in
          ComplexBall.rect (rx, ry)
        end)
      fun stepIter (iter, curPrec) =
        if iter >= 240 then ()
        else
          let
            val maxShift = ref Mag.zero
            fun updateI i =
              if i >= d then ()
              else
                let
                  val zi = Array.sub (zs, i)
                in
                  case evalComplexNewtonStep (curPrec, csMid, zi) of
                    NONE => updateI (i + 1)
                  | SOME w =>
                      let
                        fun sumInv (j, acc) =
                          if j >= d then acc
                          else if j = i then sumInv (j + 1, acc)
                          else
                            let
                              val diff = ComplexBall.sub curPrec (zi, Array.sub (zs, j))
                            in
                              if ComplexBall.containsZero diff then sumInv (j + 1, acc)
                              else sumInv (j + 1, ComplexBall.add curPrec (acc, ComplexBall.inv curPrec diff))
                            end
                        val s = sumInv (0, ComplexBall.zero)
                        val denom = ComplexBall.sub curPrec (ComplexBall.one, ComplexBall.mul curPrec (w, s))
                        val delta =
                          if ComplexBall.containsZero denom then w
                          else ComplexBall.divide curPrec (w, denom)
                        val zNext = ballMidComplex (ComplexBall.sub curPrec (zi, delta))
                        val scaleZ = RealBall.max 32 (RealBall.one, ComplexBall.abs 32 zi)
                        val shiftMag = RealBall.divide 32 (ComplexBall.abs 32 delta, scaleZ)
                        val sUp = Mag.add (RealBall.rad shiftMag, BigFloat.magUpper (RealBall.mid shiftMag))
                      in
                        if Mag.compare (sUp, !maxShift) = GREATER then maxShift := sUp else ();
                        Array.update (zs, i, zNext);
                        updateI (i + 1)
                      end
                end
            val () = updateI 0
            val goal = Mag.from2Exp (IntInf.fromInt (~ (curPrec - 16)))
          in
            if Mag.compare (!maxShift, goal) <> GREATER then
              if curPrec >= wp then ()
              else stepIter (iter + 1, Int.min (wp, curPrec * 2))
            else
              stepIter (iter + 1, if iter mod 8 = 7 andalso curPrec < wp then Int.min (wp, curPrec * 2) else curPrec)
          end
    in
      stepIter (0, Int.min (wp, 64));
      zs
    end

  fun certifyComplexRoots (prec : int, wp : int, cs : ComplexBall.t vector, zs : ComplexBall.t array)
        : ComplexBall.t list =
    let
      val d = Array.length zs
      val lc = Vector.sub (cs, d)

      (* Try Krawczyk certification for root i via BallCalc.findRootComplex *)
      fun tryKrawczyk (i : int) : ComplexBall.t option =
        let
          val z0 = Array.sub (zs, i)
          val (p0, dp0) = evalComplexPolyDeriv (wp, cs, z0)
        in
          if ComplexBall.containsZero dp0 then NONE
          else
            let
              val y0 = ballMidComplex (ComplexBall.inv wp dp0)
              val w0 = ComplexBall.mul wp (y0, p0)
              val wAbsBall = ComplexBall.abs 32 w0
              val wAbs = Mag.add (BigFloat.magUpper (RealBall.mid wAbsBall), RealBall.rad wAbsBall)
              val rInit = Mag.max (Mag.mul2Exp (wAbs, twoI), Mag.from2Exp (IntInf.fromInt (~ (wp - 8))))
              val opts : BallCalc.root_opts = {tolBits = prec, maxIters = 64}
              fun fJet p z = evalComplexPolyDeriv (p, cs, z)
              fun attempt rRad =
                let
                  val zBall = ComplexBall.addError (z0, rRad)
                in
                  case BallCalc.findRootComplex wp opts (fJet, zBall) of
                    BallCalc.UniqueRoot b =>
                      SOME (ComplexBall.trim (ComplexBall.add prec (b, ComplexBall.zero)))
                  | _ => NONE
                end
            in
              case attempt rInit of
                SOME b => SOME b
              | NONE => attempt (Mag.mul2Exp (rInit, IntInf.fromInt 4))
            end
        end

      val krawczykResults = Array.tabulate (d, tryKrawczyk)
      val allKrawczykOk =
        let
          fun chk i =
            if i >= d then true
            else Option.isSome (Array.sub (krawczykResults, i)) andalso chk (i + 1)
          fun pairwiseDisjoint (i, j) =
            if i >= d then true
            else if j >= d then pairwiseDisjoint (i + 1, i + 2)
            else
              let
                val bi = Option.valOf (Array.sub (krawczykResults, i))
                val bj = Option.valOf (Array.sub (krawczykResults, j))
              in
                not (ComplexBall.overlaps (bi, bj)) andalso pairwiseDisjoint (i, j + 1)
              end
        in
          chk 0 andalso pairwiseDisjoint (0, 1)
        end
    in
      if allKrawczykOk then
        List.tabulate (d, fn i => Option.valOf (Array.sub (krawczykResults, i)))
      else
        (* Smith's theorem fallback: D_i = D(z_i, d * |P(z_i) / (lc * prod_{j<>i} (z_i - z_j))|) *)
        let
          val cauchyRad =
            let
              val lcMag = ComplexBall.abs 64 lc
              fun loop (k, mx) =
                if k >= d then mx
                else
                  let
                    val ckMag = ComplexBall.abs 64 (Vector.sub (cs, k))
                    val ratio = RealBall.divide 64 (ckMag, lcMag)
                  in
                    loop (k + 1, RealBall.max 64 (mx, ratio))
                  end
              val bound = RealBall.add 64 (RealBall.one, loop (0, RealBall.zero))
            in
              if RealBall.isFinite bound then
                Mag.add (BigFloat.magUpper (RealBall.mid bound), RealBall.rad bound)
              else Mag.from2Exp (IntInf.fromInt 64)
            end
          val cauchyDisk = ComplexBall.addError (ComplexBall.zero, cauchyRad)

          fun buildSepCenters (sepExp : int) : ComplexBall.t array =
            let
              val sepMag = Mag.from2Exp (IntInf.fromInt sepExp)
              val sepBall = RealBall.addError (RealBall.zero, sepMag)
              val sepReal =
                let val r = Math.pow (2.0, Real.fromInt sepExp) in
                  if Real.isFinite r andalso r > 0.0 then r else 1.0E~6
                end
              val out = Array.tabulate (d, fn i => ballMidComplex (Array.sub (zs, i)))
              fun tooClose (cand, jLim) =
                let
                  fun go j =
                    if j >= jLim then false
                    else
                      let
                        val dist = ComplexBall.abs 32 (ComplexBall.sub 32 (cand, Array.sub (out, j)))
                      in
                        if RealBall.lt (dist, sepBall) <> RealBall.SurelyFalse then true
                        else go (j + 1)
                      end
                in
                  go 0
                end
              fun place i =
                if i >= d then ()
                else
                  let
                    val base = Array.sub (out, i)
                    fun tryOffset k =
                      if k > 4 * d + 8 then base
                      else
                        let
                          val angle = Real.fromInt k * 2.39996322972865332
                          val scale = sepReal * Real.fromInt (1 + k div (d + 2))
                          val dx = RealBall.fromRealExact (scale * Math.cos angle)
                          val dy = RealBall.fromRealExact (scale * Math.sin angle)
                          val cand = ballMidComplex (ComplexBall.add wp (base, ComplexBall.rect (dx, dy)))
                        in
                          if not (tooClose (cand, i)) then cand
                          else tryOffset (k + 1)
                        end
                    val chosen = if not (tooClose (base, i)) then base else tryOffset 1
                  in
                    Array.update (out, i, chosen);
                    place (i + 1)
                  end
              val () = place 1
            in
              out
            end

          fun trySmith (sepExp : int, attempt : int) : ComplexBall.t array =
            let
              val centers = buildSepCenters sepExp
              val hasIndet = ref false
              val disks = Array.tabulate (d, fn i =>
                let
                  val zi = Array.sub (centers, i)
                  val (pv, _) = evalComplexPolyDeriv (wp, cs, zi)
                  fun prodDiff (j, acc) =
                    if j >= d then acc
                    else if j = i then prodDiff (j + 1, acc)
                    else prodDiff (j + 1, ComplexBall.mul wp (acc, ComplexBall.sub wp (zi, Array.sub (centers, j))))
                  val denom = ComplexBall.mul wp (lc, prodDiff (0, ComplexBall.one))
                in
                  if ComplexBall.containsZero denom then
                    (hasIndet := true; cauchyDisk)
                  else
                    let
                      val w = ComplexBall.divide wp (pv, denom)
                      val wAbs = ComplexBall.abs wp w
                      val rBall = RealBall.mul wp (RealBall.fromInt d, wAbs)
                      val rMag = Mag.add (BigFloat.magUpper (RealBall.mid rBall), RealBall.rad rBall)
                      val disk = ComplexBall.addError (zi, rMag)
                    in
                      if ComplexBall.isFinite disk then disk
                      else (hasIndet := true; cauchyDisk)
                    end
                end)
            in
              if not (!hasIndet) orelse attempt >= 6 then disks
              else trySmith (sepExp + 2, attempt + 1)
            end

          val initSepExp = ~ (Int.max (8, wp div (Int.min (d, 8) + 2)))
          val smithDisks = trySmith (initSepExp, 0)

          (* Connected components of raw Smith disks *)
          val visited = Array.array (d, false)
          fun collectComp (start : int) : int list =
            let
              fun dfs ([], acc) = acc
                | dfs (u :: stack, acc) =
                    if Array.sub (visited, u) then dfs (stack, acc)
                    else
                      let
                        val () = Array.update (visited, u, true)
                        val du = Array.sub (smithDisks, u)
                        fun pushNeighbors (v, st) =
                          if v >= d then st
                          else if not (Array.sub (visited, v)) andalso
                                  ComplexBall.overlaps (du, Array.sub (smithDisks, v)) then
                            pushNeighbors (v + 1, v :: st)
                          else pushNeighbors (v + 1, st)
                      in
                        dfs (pushNeighbors (0, stack), u :: acc)
                      end
            in
              dfs ([start], [])
            end
          val out = Array.array (d, cauchyDisk)
          fun process i =
            if i >= d then ()
            else if Array.sub (visited, i) then process (i + 1)
            else
              let
                val comp = collectComp i
                val enclosed =
                  case comp of
                    [idx] =>
                      let
                        val sDisk = Array.sub (smithDisks, idx)
                      in
                        case Array.sub (krawczykResults, idx) of
                          SOME kb =>
                            if ComplexBall.contains (sDisk, kb) then kb else sDisk
                        | NONE => sDisk
                      end
                  | _ =>
                      List.foldl (fn (idx, acc) =>
                        ComplexBall.union prec (acc, Array.sub (smithDisks, idx)))
                        (Array.sub (smithDisks, hd comp)) (tl comp)
                val trimmed = ComplexBall.trim (ComplexBall.add prec (enclosed, ComplexBall.zero))
              in
                List.app (fn idx => Array.update (out, idx, trimmed)) comp;
                process (i + 1)
              end
          val () = process 0
        in
          List.tabulate (d, fn i => Array.sub (out, i))
        end
    end

  fun rootsComplexBall (prec : int) (coeffs : ComplexBall.t vector) : ComplexBall.t list =
    if prec < 2 then
      MathError.raiseError (MathError.Precision, "PolyFactor.rootsComplexBall", "precision must be >= 2")
    else
      let
        fun findLead i =
          if i < 0 then ~1
          else if ComplexBall.isZero (Vector.sub (coeffs, i)) then findLead (i - 1)
          else i
        val top = findLead (Vector.length coeffs - 1)
      in
        if top <= 0 then []
        else if ComplexBall.containsZero (Vector.sub (coeffs, top)) then
          List.tabulate (top, fn _ => ComplexBall.indeterminate)
        else
          let
            fun countZeroRoots i =
              if i > top orelse not (ComplexBall.isZero (Vector.sub (coeffs, i))) then i
              else countZeroRoots (i + 1)
            val zCount = countZeroRoots 0
            val zeroRoots = List.tabulate (zCount, fn _ => ComplexBall.zero)
            val dRem = top - zCount
          in
            if dRem = 0 then zeroRoots
            else if dRem = 1 then
              let
                val r1 = ComplexBall.divide prec
                  (ComplexBall.neg (Vector.sub (coeffs, zCount)),
                   Vector.sub (coeffs, top))
              in
                zeroRoots @ [ComplexBall.trim r1]
              end
            else
              let
                val csRem = Vector.tabulate (dRem + 1, fn i => Vector.sub (coeffs, zCount + i))
                val wp = Int.max (prec + 48, 96)
                val zs = aberthRoots (wp, csRem)
                val certified = certifyComplexRoots (prec, wp, csRem, zs)
              in
                zeroRoots @ certified
              end
          end
      end

  fun rootsComplex (prec : int) (p : RatPoly.t) : (ComplexBall.t * int) list =
    if prec < 2 then
      MathError.raiseError (MathError.Precision, "PolyFactor.rootsComplex", "precision must be >= 2")
    else if RatPoly.isZero p then
      MathError.raiseError (MathError.Domain, "PolyFactor.rootsComplex", "zero polynomial has infinitely many roots")
    else if RatPoly.degree p = 0 then []
    else
      let
        val (ip0, _) = RatPoly.clearDenom p
        val sqf = sqfIntPoly (IntPoly.primitivePart ip0)
        val radTarget = Mag.from2Exp (IntInf.fromInt (~prec))
        fun solveSqfComponent (g0 : IntPoly.t) : ComplexBall.t list =
          let
            val (zExp, g) = stripXPower g0
            val zeroPart = if zExp > 0 then [ComplexBall.zero] else []
            val dg = IntPoly.degree g
            val csInt = IntPoly.toCoeffs g
            fun tryPrec wp =
              let
                val cBalls = Vector.map ComplexBall.fromIntInf csInt
                val zs = aberthRoots (wp, cBalls)
                val roots = certifyComplexRoots (prec + 16, wp, cBalls, zs)
                fun allDisjoint [] = true
                  | allDisjoint (a :: rest) =
                      List.all (fn b => not (ComplexBall.overlaps (a, b))) rest andalso allDisjoint rest
                val allSharp =
                  List.all (fn z =>
                    ComplexBall.isFinite z andalso
                    Mag.compare (magComplexMax z, radTarget) <> GREATER) roots
              in
                if (allDisjoint roots andalso allSharp) orelse wp >= 8192 then
                  List.map (fn z => ComplexBall.trim (ComplexBall.add prec (z, ComplexBall.zero))) roots
                else
                  tryPrec (wp * 2)
              end
          in
            if dg <= 0 then zeroPart
            else if dg = 1 then
              let
                val r = Rational.make (IntInf.~ (IntPoly.coeff (g, 0)), IntPoly.coeff (g, 1))
              in
                zeroPart @ [ComplexBall.fromRational prec r]
              end
            else
              zeroPart @ tryPrec (Int.max (prec + 64, 128))
          end
        val raw =
          List.concat (List.map (fn (g, mult) =>
            List.map (fn r => (r, mult)) (solveSqfComponent g)) sqf)
        fun cmpComplex ((z1, m1), (z2, m2)) =
          case BigFloat.compare (RealBall.mid (ComplexBall.re z1), RealBall.mid (ComplexBall.re z2)) of
            EQUAL =>
              (case BigFloat.compare (RealBall.mid (ComplexBall.im z1), RealBall.mid (ComplexBall.im z2)) of
                 EQUAL => Int.compare (m1, m2)
               | ord => ord)
          | ord => ord
        fun split [] = ([], [])
          | split [x] = ([x], [])
          | split (x :: y :: xs) =
              let val (l, r) = split xs in (x :: l, y :: r) end
        fun merge ([], ys) = ys
          | merge (xs, []) = xs
          | merge (x :: xs, y :: ys) =
              case cmpComplex (x, y) of
                GREATER => y :: merge (x :: xs, ys)
              | _ => x :: merge (xs, y :: ys)
        fun msort [] = []
          | msort [x] = [x]
          | msort xs =
              let val (l, r) = split xs in merge (msort l, msort r) end
      in
        msort raw
      end
end
