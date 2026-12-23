(* Exact univariate polynomial factorization over `Z[x]` and `Q[x]` (Hensel
   lifting + van Hoeij LLL recombination), Sturm root counting, VCA real root
   isolation, certified complex roots (Aberth-Ehrlich + Krawczyk / Smith),
   continued fractions, and Pade rational approximation.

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

  (* ---- Exact Integral LLL (Cohen Algorithm 2.6.7) ---- *)

  (* Returns (reducedRows, exactD) where ||b_i^*||^2 = d[i+1] / d[i]. *)
  fun integralLll (rows : IntInf.int list list) : IntInf.int array array * IntInf.int array =
    let
      val m = List.length rows
    in
      if m = 0 then (Array.fromList [], Array.fromList [oneI])
      else
        let
          val b = Array.fromList (List.map Array.fromList rows)
          val ncols = Array.length (Array.sub (b, 0))
          val d = Array.array (m + 1, oneI)
          val lam = Array.tabulate (m, fn _ => Array.array (m, zeroI))

          fun dotRow (i, j) : IntInf.int =
            let
              val ri = Array.sub (b, i)
              val rj = Array.sub (b, j)
              fun loop (c, acc) =
                if c >= ncols then acc
                else loop (c + 1, IntInf.+ (acc, IntInf.* (Array.sub (ri, c), Array.sub (rj, c))))
            in
              loop (0, zeroI)
            end

          fun initGs () =
            let
              fun outer i =
                if i >= m then ()
                else
                  let
                    fun inner j =
                      if j > i then ()
                      else
                        let
                          val u0 = dotRow (i, j)
                          fun red (l, u) =
                            if l >= j then u
                            else
                              let
                                val dl = Array.sub (d, l)
                                val dl1 = Array.sub (d, l + 1)
                                val num = IntInf.- (IntInf.* (dl1, u),
                                            IntInf.* (Array.sub (Array.sub (lam, i), l),
                                                      Array.sub (Array.sub (lam, j), l)))
                              in
                                red (l + 1, IntInf.quot (num, dl))
                              end
                          val uFin = red (0, u0)
                        in
                          if j < i then
                            Array.update (Array.sub (lam, i), j, uFin)
                          else
                            Array.update (d, i + 1, uFin);
                          inner (j + 1)
                        end
                  in
                    inner 0;
                    outer (i + 1)
                  end
            in
              Array.update (d, 0, oneI);
              outer 0
            end

          fun redi (k, l) =
            let
              val dl1 = Array.sub (d, l + 1)
              val lkl = Array.sub (Array.sub (lam, k), l)
            in
              if IntInf.> (IntInf.* (twoI, IntInf.abs lkl), dl1) then
                let
                  val q = roundDivNearest (lkl, dl1)
                  val bk = Array.sub (b, k)
                  val bl = Array.sub (b, l)
                  fun subCols c =
                    if c >= ncols then ()
                    else
                      (Array.update (bk, c, IntInf.- (Array.sub (bk, c), IntInf.* (q, Array.sub (bl, c))));
                       subCols (c + 1))
                  val lamK = Array.sub (lam, k)
                  val lamL = Array.sub (lam, l)
                  fun subLam i =
                    if i >= l then ()
                    else
                      (Array.update (lamK, i, IntInf.- (Array.sub (lamK, i), IntInf.* (q, Array.sub (lamL, i))));
                       subLam (i + 1))
                in
                  subCols 0;
                  Array.update (lamK, l, IntInf.- (lkl, IntInf.* (q, dl1)));
                  subLam 0
                end
              else ()
            end

          fun swapi k =
            let
              val tmpRow = Array.sub (b, k - 1)
              val () = Array.update (b, k - 1, Array.sub (b, k))
              val () = Array.update (b, k, tmpRow)
              val lamKm1 = Array.sub (lam, k - 1)
              val lamK = Array.sub (lam, k)
              fun swapJ j =
                if j >= k - 1 then ()
                else
                  let
                    val t = Array.sub (lamKm1, j)
                  in
                    Array.update (lamKm1, j, Array.sub (lamK, j));
                    Array.update (lamK, j, t);
                    swapJ (j + 1)
                  end
              val () = swapJ 0
              val tLam = Array.sub (lamK, k - 1)
              val dk = Array.sub (d, k)
              val dkm1 = Array.sub (d, k - 1)
              val dkp1 = Array.sub (d, k + 1)
              val bigB = IntInf.quot (IntInf.+ (IntInf.* (dkm1, dkp1), IntInf.* (tLam, tLam)), dk)
              fun updateI i =
                if i >= m then ()
                else
                  let
                    val lamI = Array.sub (lam, i)
                    val t = Array.sub (lamI, k)
                    val likNew =
                      IntInf.quot (IntInf.- (IntInf.* (dkp1, Array.sub (lamI, k - 1)),
                                             IntInf.* (tLam, t)), dk)
                    val likm1New =
                      IntInf.quot (IntInf.+ (IntInf.* (bigB, t),
                                             IntInf.* (tLam, likNew)), dkp1)
                  in
                    Array.update (lamI, k, likNew);
                    Array.update (lamI, k - 1, likm1New);
                    updateI (i + 1)
                  end
            in
              updateI (k + 1);
              Array.update (d, k, bigB)
            end

          val c99 = IntInf.fromInt 99
          val c100 = IntInf.fromInt 100

          fun loop (k, kMax) =
            if k >= m then ()
            else
              let
                val () = redi (k, k - 1)
                val lhs = IntInf.* (c100,
                            IntInf.+ (IntInf.* (Array.sub (d, k - 1), Array.sub (d, k + 1)),
                                      IntInf.* (Array.sub (Array.sub (lam, k), k - 1),
                                                Array.sub (Array.sub (lam, k), k - 1))))
                val rhs = IntInf.* (c99, IntInf.* (Array.sub (d, k), Array.sub (d, k)))
              in
                if IntInf.< (lhs, rhs) then
                  (swapi k;
                   loop (Int.max (1, k - 1), kMax))
                else
                  let
                    fun redRest l =
                      if l < 0 then ()
                      else (redi (k, l); redRest (l - 1))
                  in
                    redRest (k - 2);
                    loop (k + 1, Int.max (kMax, k + 1))
                  end
              end
        in
          initGs ();
          if m > 1 then loop (1, 1) else ();
          (b, d)
        end
    end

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
                  fun tryCard card =
                    if card > maxCard then NONE
                    else
                      let
                        fun choose (startIdx, left, idxs) =
                          if left = 0 then
                            let
                              val prodMod =
                                List.foldl (fn (idx, pAcc) =>
                                  modMulPoly (pAcc, Vector.sub (fVec, idx), mMod))
                                  (IntPoly.const (IntInf.mod (lc, mMod))) idxs
                              val cand = IntPoly.primitivePart (centerLiftPoly (prodMod, mMod))
                            in
                              if IntPoly.degree cand > 0 andalso IntPoly.degree cand < IntPoly.degree curF then
                                case IntPoly.exactDiv (curF, cand) of
                                  SOME q => SOME (cand, q, idxs)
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
                            val lcRem = IntPoly.lead fRem
                            val prodMod =
                              List.foldl (fn (idx, pAcc) =>
                                modMulPoly (pAcc, Vector.sub (hVec, idx), mMod))
                                (IntPoly.const (IntInf.mod (lcRem, mMod))) validIdxs
                            val cand = IntPoly.primitivePart (centerLiftPoly (prodMod, mMod))
                          in
                            if IntPoly.degree cand > 0 andalso IntPoly.degree cand < IntPoly.degree fRem then
                              case IntPoly.exactDiv (fRem, cand) of
                                SOME q =>
                                  let
                                    val newMask = Vector.tabulate (r, fn i =>
                                      Vector.sub (aliveMask, i) andalso
                                      not (List.exists (fn j => j = i) validIdxs))
                                    val subFacs =
                                      if List.length validIdxs <= 1 then [cand]
                                      else if List.length validIdxs <= 4 then
                                        let
                                          val subL = List.map (fn i => Vector.sub (hVec, i)) validIdxs
                                        in
                                          zassenhausRecombine (cand, subL, mMod)
                                        end
                                      else
                                        let
                                          val subP = List.map (fn i => Vector.sub (fpVec, i)) validIdxs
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
                     candBasis : IntInf.int vector list, kStart : int, acc : IntPoly.t list)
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
          else if List.length candBasis <= 4 then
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
              else
                let
                  val rRem = List.length remP
                  val idRem = List.tabulate (rRem, fn i =>
                    Vector.tabulate (rRem, fn j => if i = j then oneI else zeroI))
                  val nextK = if rRem < r then 1 else kStart + 4
                in
                  if nextK > Int.min (IntPoly.degree remF, 2 * rRem) then
                    zassenhausRecombine (remF, remL, mMod) @ acc1
                  else
                    runRounds (remF, remP, idRem, nextK, acc1)
                end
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
              val maxB = List.foldl (fn ((_, e, _), mx) => Int.max (e, mx)) 0 bShifts
              val extraBits = r + 24
              val minExtraExp = ceilLogBase (IntInf.<< (oneI, Word.fromInt extraBits), p)
              val mig = IntInf.* (twoI, IntInf.* (lc, mignotteBound curF))
              val liftExp = Int.max (ceilLogBase (mig, p), maxB + minExtraExp)
              val (lifted, mMod) = liftMonic (curF, curFacsP, liftExp)
              val pSums = List.map (fn h => powerSumsMod (h, lc, kEnd, mMod)) lifted
              val pSumVec = Vector.fromList pSums
              val wScale = IntInf.fromInt (r + 1)
              val numCols = List.length bShifts

              val topRows =
                List.map (fn bRow =>
                  let
                    val firstPart = List.tabulate (r, fn i => IntInf.* (wScale, Vector.sub (bRow, i)))
                    val tailPart =
                      List.map (fn (k, bExp, pB) =>
                        let
                          val pDiff = powInf (p, liftExp - bExp)
                          val sumRaw =
                            List.foldl (fn (i, accS) =>
                              let
                                val ci = Vector.sub (bRow, i)
                              in
                                if ci = zeroI then accS
                                else IntInf.+ (accS, IntInf.* (ci, Vector.sub (Vector.sub (pSumVec, i), k)))
                              end) zeroI (List.tabulate (r, fn i => i))
                          val uVal = roundDivNearest (centerLift (sumRaw, mMod), pB)
                        in
                          centerLift (uVal, pDiff)
                        end) bShifts
                  in
                    firstPart @ tailPart
                  end) candBasis

              val modRows =
                List.tabulate (numCols, fn colIdx =>
                  let
                    val (_, bExp, _) = List.nth (bShifts, colIdx)
                    val pDiff = powInf (p, liftExp - bExp)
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
                else runRounds (remF, remP, newBasis, kEnd + 1, acc1)
              else
                let
                  val rRem = List.length remP
                  val idRem = List.tabulate (rRem, fn i =>
                    Vector.tabulate (rRem, fn j => if i = j then oneI else zeroI))
                in
                  runRounds (remF, remP, idRem, 1, acc1)
                end
            end
        end
      val initBasis =
        List.tabulate (rInit, fn i => Vector.tabulate (rInit, fn j => if i = j then oneI else zeroI))
    in
      runRounds (fInit, facsPInit, initBasis, 1, [])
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
                    val accR = iso (fRight, mid, hi, accMid)
                  in
                    iso (fLeft, lo, mid, accR)
                  end
              end
          end
    in
      iso (p0, Rational.zero, Rational.one, [])
    end

  fun evalIntPolyBigFloat (prec : int, p : IntPoly.t, x : BigFloat.t) : RealBall.t =
    let
      val d = IntPoly.degree p
      val xb = RealBall.fromBigFloat x
      fun go (i, acc) =
        if i < 0 then acc
        else
          go (i - 1, RealBall.fma prec (acc, xb, RealBall.fromIntInf (IntPoly.coeff (p, i))))
    in
      go (d, RealBall.zero)
    end

  fun refineRealRoot (prec : int, p : IntPoly.t, lo0 : Rational.t, hi0 : Rational.t) : RealBall.t =
    if lo0 = hi0 then RealBall.fromRational prec lo0
    else
      let
        val wp = Int.max (prec + 40, 80)
        val dp = IntPoly.deriv p
        fun signAt (r : Rational.t) : int = evalIntPolySignAtRat (p, r)

        fun bisect (lo : Rational.t, hi : Rational.t, sLo : int, sHi : int, iters : int)
              : Rational.t * Rational.t =
          let
            val diff = Rational.- (hi, lo)
            val widthGoal = Rational.make (oneI, IntInf.<< (oneI, Word.fromInt (prec + 6)))
          in
            if Rational.<= (diff, widthGoal) orelse iters <= 0 then (lo, hi)
            else
              let
                val mid = Rational./ (Rational.+ (lo, hi), Rational.fromInt 2)
                val sMid = signAt mid
              in
                if sMid = 0 then (mid, mid)
                else if sMid = sLo then bisect (mid, hi, sMid, sHi, iters - 1)
                else bisect (lo, mid, sLo, sMid, iters - 1)
              end
          end

        val sLo0 = signAt lo0
        val sHi0 = signAt hi0
        val (lo1, hi1) = bisect (lo0, hi0, sLo0, sHi0, 24)
      in
        if lo1 = hi1 then RealBall.fromRational prec lo1
        else
          let
            val mid0 = BigFloat.fromRational (wp, BigFloat.ToNearestEven,
                         Rational./ (Rational.+ (lo1, hi1), Rational.fromInt 2))
            fun newton (xCur, step) =
              if step >= 12 then xCur
              else
                let
                  val fx = evalIntPolyBigFloat (wp, p, xCur)
                  val dfx = evalIntPolyBigFloat (wp, dp, xCur)
                in
                  if RealBall.containsZero dfx then xCur
                  else
                    let
                      val delta = RealBall.divide wp (fx, dfx)
                      val xNext = BigFloat.sub (wp, BigFloat.ToNearestEven, xCur, RealBall.mid delta)
                      val eps = BigFloat.from2Exp (IntInf.fromInt (~ (prec + 8)))
                      val dMag = BigFloat.abs (BigFloat.sub (wp, BigFloat.ToNearestEven, xNext, xCur))
                    in
                      if BigFloat.le (dMag, eps) then xNext
                      else newton (xNext, step + 1)
                    end
                end
            val xCand = newton (mid0, 0)
            val epsR = Rational.make (oneI, IntInf.<< (oneI, Word.fromInt (prec + 4)))
            val candRatOpt = BigFloat.toRational xCand
            val verifiedOpt =
              case candRatOpt of
                NONE => NONE
              | SOME xR =>
                  let
                    val a = Rational.- (xR, epsR)
                    val b = Rational.+ (xR, epsR)
                  in
                    if Rational.>= (a, lo0) andalso Rational.<= (b, hi0) then
                      let
                        val sa = signAt a
                        val sb = signAt b
                      in
                        if sa = 0 then SOME (RealBall.fromRational prec a)
                        else if sb = 0 then SOME (RealBall.fromRational prec b)
                        else if sa <> sb then
                          SOME (RealBall.fromInterval prec
                            (BigFloat.fromRational (prec + 8, BigFloat.ToNegInf, a),
                             BigFloat.fromRational (prec + 8, BigFloat.ToPosInf, b)))
                        else NONE
                      end
                    else NONE
                  end
          in
            case verifiedOpt of
              SOME b => b
            | NONE =>
                let
                  val (loF, hiF) = bisect (lo1, hi1, signAt lo1, signAt hi1, prec + 16)
                in
                  if loF = hiF then RealBall.fromRational prec loF
                  else
                    RealBall.fromInterval prec
                      (BigFloat.fromRational (prec + 8, BigFloat.ToNegInf, loF),
                       BigFloat.fromRational (prec + 8, BigFloat.ToPosInf, hiF))
                end
          end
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
            rootsRealInterval prec (p, SOME (a, b))
      | NONE => rootsRealInterval prec (p, NONE)

  and rootsRealInterval (prec : int) (p : RatPoly.t, rangeOpt : (Rational.t * Rational.t) option)
        : (RealBall.t * int) list =
    let
      val (ip0, _) = RatPoly.clearDenom p
      val pp = IntPoly.primitivePart ip0
      val sqf = sqfIntPoly pp
      val (aBound, bBound) =
        case rangeOpt of
          SOME (a, b) => (a, b)
        | NONE =>
            let
              val rb = rootsBound (Int.max (prec, 64)) p
              val hi = BigFloat.ceil (RealBall.upper 64 rb)
              val bInt = IntInf.+ (IntInf.max (oneI, hi), oneI)
              val bR = Rational.fromIntInf bInt
            in
              (Rational.~ bR, bR)
            end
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

  fun evalComplexPolyMid (prec : int, csMid : ComplexBall.t vector, z : ComplexBall.t)
        : ComplexBall.t * ComplexBall.t =
    let
      val d = Vector.length csMid - 1
      val zAbs = ComplexBall.abs prec z
    in
      if RealBall.provablyGt (zAbs, RealBall.one) then
        let
          (* Evaluate via reciprocal polynomial at w = 1/z to avoid overflow *)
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
          val zPowD = ComplexBall.powInt prec (z, IntInf.fromInt d)
          val zPowDm1 = ComplexBall.powInt prec (z, IntInf.fromInt (d - 1))
          val pVal = ComplexBall.mul prec (zPowD, rVal)
          val term1 = ComplexBall.mul prec (ComplexBall.fromInt d, ComplexBall.mul prec (zPowDm1, rVal))
          val term2 = ComplexBall.mul prec (ComplexBall.powInt prec (z, IntInf.fromInt (d - 2)), drVal)
          val dpVal = ComplexBall.sub prec (term1, term2)
        in
          (pVal, dpVal)
        end
      else
        evalComplexPolyDeriv (prec, csMid, z)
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
      (* Initial root radius bound using Cauchy bound on midpoints *)
      val lcMag = ComplexBall.abs 64 (Vector.sub (csMid, d))
      val rInit =
        let
          fun loop (k, mx) =
            if k >= d then mx
            else
              let
                val ckMag = ComplexBall.abs 64 (Vector.sub (csMid, k))
                val ratio = RealBall.divide 64 (ckMag, lcMag)
                val cand = RealBall.add 64 (RealBall.one, ratio)
              in
                loop (k + 1, RealBall.max 64 (mx, cand))
              end
          val bound = loop (0, RealBall.one)
          val radVal = RealBall.toReal bound
        in
          if Real.isFinite radVal andalso radVal > 0.0 then 0.5 * radVal else 1.0
        end
      val pi = 3.14159265358979323846
      val zs = Array.tabulate (d, fn j =>
        let
          val theta = 2.0 * pi * Real.fromInt j / Real.fromInt d + 0.17319 + 0.031 * Real.fromInt (j mod 5)
          val r = rInit * (0.7 + 0.5 * Real.fromInt ((j * 7) mod d) / Real.fromInt (Int.max (1, d)))
          val rx = RealBall.fromRealExact (r * Math.cos theta)
          val ry = RealBall.fromRealExact (r * Math.sin theta)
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
                  val (pv, dpv) = evalComplexPolyMid (curPrec, csMid, zi)
                in
                  if ComplexBall.containsZero pv then updateI (i + 1)
                  else
                    let
                      val dpvSafe =
                        if ComplexBall.containsZero dpv then
                          ComplexBall.fromRealBall (RealBall.fromRealExact 1.0E~30)
                        else dpv
                      val w = ComplexBall.divide curPrec (pv, dpvSafe)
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
                      val shiftMag = ComplexBall.abs 32 delta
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

      (* Try Krawczyk certification for root i *)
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
              val wAbs = BigFloat.magUpper (RealBall.mid (ComplexBall.abs 32 w0))
              val rInit = Mag.max (Mag.mul2Exp (wAbs, twoI), Mag.from2Exp (IntInf.fromInt (~ (wp - 8))))
              fun attempt rRad =
                let
                  val zBall = ComplexBall.addError (z0, rRad)
                  val (_, dpBall) = evalComplexPolyDeriv (wp, cs, zBall)
                  val slope = ComplexBall.sub wp (ComplexBall.one, ComplexBall.mul wp (y0, dpBall))
                  val kBall = ComplexBall.sub wp (z0, ComplexBall.sub wp (w0,
                    ComplexBall.mul wp (slope, ComplexBall.sub wp (zBall, z0))))
                in
                  if ComplexBall.contains (zBall, kBall) then
                    let
                      val z1 = ballMidComplex kBall
                      val (p1, dp1) = evalComplexPolyDeriv (wp, cs, z1)
                      val finalBall =
                        if ComplexBall.containsZero dp1 then kBall
                        else
                          let
                            val y1 = ballMidComplex (ComplexBall.inv wp dp1)
                            val w1 = ComplexBall.mul wp (y1, p1)
                            val (_, dp2) = evalComplexPolyDeriv (wp, cs, kBall)
                            val s2 = ComplexBall.sub wp (ComplexBall.one, ComplexBall.mul wp (y1, dp2))
                            val k2 = ComplexBall.sub wp (z1, ComplexBall.sub wp (w1,
                              ComplexBall.mul wp (s2, ComplexBall.sub wp (kBall, z1))))
                          in
                            if ComplexBall.contains (kBall, k2) then k2 else kBall
                          end
                    in
                      SOME (ComplexBall.trim (ComplexBall.add prec (finalBall, ComplexBall.zero)))
                    end
                  else NONE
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
        fun solveSqfComponent (g : IntPoly.t) : ComplexBall.t list =
          let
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
            if dg = 1 then
              let
                val r = Rational.make (IntInf.~ (IntPoly.coeff (g, 0)), IntPoly.coeff (g, 1))
              in
                [ComplexBall.fromRational prec r]
              end
            else
              tryPrec (Int.max (prec + 64, 128))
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

  (* ---- Continued fractions and Pade / rational approximation ---- *)

  fun contFracRat (r : Rational.t) : IntInf.int list =
    let
      fun go (cur, acc) =
        let
          val a = Rational.floor cur
          val rem = Rational.- (cur, Rational.fromIntInf a)
        in
          if Rational.isZero rem then List.rev (a :: acc)
          else go (Rational.inv rem, a :: acc)
        end
    in
      go (r, [])
    end

  fun contFracBall (x : RealBall.t, maxTerms : int) : IntInf.int list =
    if not (RealBall.isFinite x) then []
    else
      let
        val wp =
          if RealBall.isExact x then
            Int.max (BigFloat.bitLength (RealBall.mid x) + 16, 64)
          else
            Int.max (RealBall.relAccuracyBits x + 64, 128)
        val loR = Option.valOf (BigFloat.toRational (RealBall.lower wp x))
        val hiR = Option.valOf (BigFloat.toRational (RealBall.upper wp x))
        val limit = if maxTerms <= 0 then 10000 else maxTerms
        fun go (lo, hi, cnt, acc) =
          if cnt >= limit then List.rev acc
          else
            let
              val aLo = Rational.floor lo
              val aHi = Rational.floor hi
            in
              if aLo <> aHi then List.rev acc
              else
                let
                  val aRat = Rational.fromIntInf aLo
                  val rLo = Rational.- (lo, aRat)
                  val rHi = Rational.- (hi, aRat)
                in
                  if Rational.isZero rLo andalso Rational.isZero rHi then
                    List.rev (aLo :: acc)
                  else if Rational.<= (rLo, Rational.zero) then
                    List.rev (aLo :: acc)
                  else
                    go (Rational.inv rHi, Rational.inv rLo, cnt + 1, aLo :: acc)
                end
            end
      in
        go (loR, hiR, 0, [])
      end

  fun contFracPnqn (terms : IntInf.int list, keepAll : bool) : (IntInf.int * IntInf.int) list =
    case terms of
      [] => []
    | a0 :: rest =>
        let
          fun go ([], _, _, pCur, qCur, acc) =
                if keepAll then List.rev acc else [(pCur, qCur)]
            | go (a :: rs, pPrev, qPrev, pCur, qCur, acc) =
                let
                  val pNext = IntInf.+ (IntInf.* (a, pCur), pPrev)
                  val qNext = IntInf.+ (IntInf.* (a, qCur), qPrev)
                in
                  go (rs, pCur, qCur, pNext, qNext, (pNext, qNext) :: acc)
                end
        in
          go (rest, oneI, zeroI, a0, oneI, [(a0, oneI)])
        end

  fun bestAppr (x : RealBall.t, maxDenom : IntInf.int) : Rational.t =
    if IntInf.< (maxDenom, oneI) then
      MathError.raiseError (MathError.Domain, "PolyFactor.bestAppr", "maxDenom must be >= 1")
    else if not (RealBall.isFinite x) then
      MathError.raiseError (MathError.Domain, "PolyFactor.bestAppr", "input ball must be finite")
    else
      let
        val r = Option.valOf (BigFloat.toRational (RealBall.mid x))
        val cf = contFracRat r
      in
        case cf of
          [] => Rational.zero
        | a0 :: rest =>
            let
              fun go ([], _, _, pCur, qCur) = Rational.make (pCur, qCur)
                | go (a :: rs, pPrev, qPrev, pCur, qCur) =
                    let
                      val pNext = IntInf.+ (IntInf.* (a, pCur), pPrev)
                      val qNext = IntInf.+ (IntInf.* (a, qCur), qPrev)
                    in
                      if IntInf.<= (qNext, maxDenom) then
                        go (rs, pCur, qCur, pNext, qNext)
                      else
                        let
                          val m = IntInf.quot (IntInf.- (maxDenom, qPrev), qCur)
                        in
                          if IntInf.<= (m, zeroI) then Rational.make (pCur, qCur)
                          else
                            let
                              val pSemi = IntInf.+ (pPrev, IntInf.* (m, pCur))
                              val qSemi = IntInf.+ (qPrev, IntInf.* (m, qCur))
                              val rConv = Rational.make (pCur, qCur)
                              val rSemi = Rational.make (pSemi, qSemi)
                            in
                              if Rational.< (Rational.abs (Rational.- (r, rSemi)),
                                             Rational.abs (Rational.- (r, rConv))) then
                                rSemi
                              else
                                rConv
                            end
                        end
                    end
            in
              go (rest, oneI, zeroI, a0, oneI)
            end
      end

  fun bestApprPade {series : Rational.t vector, numDeg : int, denDeg : int} : RatPoly.t * RatPoly.t =
    if numDeg < 0 orelse denDeg < 0 then
      MathError.raiseError (MathError.Domain, "PolyFactor.bestApprPade", "degrees must be >= 0")
    else if Vector.length series < numDeg + denDeg + 1 then
      MathError.raiseError (MathError.Precision, "PolyFactor.bestApprPade",
        "series length must be >= numDeg + denDeg + 1")
    else
      let
        val total = numDeg + denDeg + 1
        val sPoly = RatPoly.fromCoeffs (Vector.tabulate (total, fn i => Vector.sub (series, i)))
      in
        if RatPoly.isZero sPoly then (RatPoly.zero, RatPoly.one)
        else
          let
            val xPow = RatPoly.fromCoeffs (Vector.tabulate (total + 1, fn i =>
              if i = total then Rational.one else Rational.zero))
            fun euclid (r0, r1, t0, t1) =
              if RatPoly.degree r1 <= numDeg then (r1, t1)
              else
                let
                  val (q, r2) = RatPoly.divRem (r0, r1)
                  val t2 = RatPoly.sub (t0, RatPoly.mul (q, t1))
                in
                  euclid (r1, r2, t1, t2)
                end
            val (pRaw, qRaw) = euclid (xPow, sPoly, RatPoly.zero, RatPoly.one)
            val g = RatPoly.gcd (pRaw, qRaw)
            val (pRed, _) =
              if RatPoly.degree g > 0 then RatPoly.divRem (pRaw, g) else (pRaw, RatPoly.zero)
            val (qRed, _) =
              if RatPoly.degree g > 0 then RatPoly.divRem (qRaw, g) else (qRaw, RatPoly.zero)
            val q0 = RatPoly.coeff (qRed, 0)
            val degOk = RatPoly.degree pRed <= numDeg andalso RatPoly.degree qRed <= denDeg
            val diff = RatPoly.sub (pRed, RatPoly.mul (qRed, sPoly))
            fun matchesSeries i =
              if i >= total then true
              else if not (Rational.isZero (RatPoly.coeff (diff, i))) then false
              else matchesSeries (i + 1)
          in
            if Rational.isZero q0 orelse not degOk orelse not (matchesSeries 0) then
              MathError.raiseError (MathError.Singular, "PolyFactor.bestApprPade",
                "degenerate Pade block")
            else
              let
                val invQ0 = Rational.inv q0
              in
                (RatPoly.scale (invQ0, pRed), RatPoly.scale (invQ0, qRed))
              end
          end
      end
end
