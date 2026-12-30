(* Magma V2.30 extensions (`H138`) to Roberts-Rodriguez-Villegas-Watkins
   hypergeometric motives (`Hgm`): wild/tame/bad prime classification, explicit
   wild-prime local conductor and Euler factor determination, elliptic curve
   and Artin representation identifications, repaired global L-functions, and
   Euler factor tables.

   Implements: HGM_EXT *)

structure HgmExt :> HGM_EXT =
struct
  type local_data = {
    conductorExp : int,
    eulerFactor : RatPoly.t,
    isWild : bool,
    method : string
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z3 : IntInf.int = IntInf.fromInt 3
  val z4 : IntInf.int = IntInf.fromInt 4
  val z6 : IntInf.int = IntInf.fromInt 6
  val z8 : IntInf.int = IntInf.fromInt 8

  val r0 : Rational.t = Rational.zero
  val r1 : Rational.t = Rational.one

  (* ---- Integer, rational, and list helpers ---- *)

  fun checkSingularT (oper : string, tVal : Rational.t) : unit =
    if Rational.isZero tVal orelse tVal = r1 then
      MathError.raiseError (MathError.Domain, oper, "parameter t cannot be 0 or 1")
    else ()

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = z0 then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = z0 orelse b = z0 then z0
    else IntInf.* (IntInf.quot (IntInf.abs a, gcdInf (a, b)), IntInf.abs b)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in go (IntInf.* (base, base), k div 2, acc') end
    in
      go (b, e, z1)
    end

  fun valuationInf (n : IntInf.int, p : IntInf.int) : int =
    if n = z0 then 0
    else
      let
        fun go (x, v) =
          if IntInf.rem (x, p) = z0 then go (IntInf.quot (x, p), v + 1)
          else v
      in
        go (IntInf.abs n, 0)
      end

  fun sortByCmp (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if cmp (x, y) = GREATER then y :: merge (x :: xs', ys')
            else x :: merge (xs', y :: ys')
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun msort [] = []
        | msort [x] = [x]
        | msort ys =
            let val (l, r) = split (ys, [], []) in
              merge (msort l, msort r)
            end
    in
      msort xs
    end

  fun sortDedupInf (xs : IntInf.int list) : IntInf.int list =
    let
      val s = sortByCmp IntInf.compare xs
      fun dedup [] = []
        | dedup [x] = [x]
        | dedup (x :: (rest as y :: _)) = if x = y then dedup rest else x :: dedup rest
    in
      dedup s
    end

  fun primeDivisors (n : IntInf.int) : IntInf.int list =
    let val a = IntInf.abs n in
      if IntInf.<= (a, z1) then []
      else List.map #1 (#factors (FactorInt.factorInt a))
    end

  fun memInf (x : IntInf.int, xs : IntInf.int list) : bool =
    List.exists (fn y => y = x) xs

  (* ---- 1. wildPrimes, tamePrimes, badPrimes ---- *)

  fun wildPrimes (h : Hgm.t) : IntInf.int list =
    let
      val (al, be) = Hgm.alpha h
      val lcmA = Vector.foldl (fn (r, acc) => lcmInf (acc, Rational.den r)) z1 al
      val lcmB = Vector.foldl (fn (r, acc) => lcmInf (acc, Rational.den r)) z1 be
    in
      sortDedupInf (primeDivisors (lcmInf (lcmA, lcmB)))
    end

  fun tamePrimes (h : Hgm.t, tVal : Rational.t) : IntInf.int list =
    let
      val () = checkSingularT ("HgmExt.tamePrimes", tVal)
      val wp = wildPrimes h
      val tm1 = Rational.- (tVal, r1)
      val raw =
        primeDivisors (Rational.num tVal) @
        primeDivisors (Rational.den tVal) @
        primeDivisors (Rational.num tm1)
      val filtered = List.filter (fn p => not (memInf (p, wp))) raw
    in
      sortDedupInf filtered
    end

  fun badPrimes (h : Hgm.t, tVal : Rational.t) : IntInf.int list =
    let
      val () = checkSingularT ("HgmExt.badPrimes", tVal)
    in
      sortDedupInf (wildPrimes h @ tamePrimes (h, tVal))
    end

  (* ---- Good-prime collector for cross-verification ---- *)

  fun collectGoodPrimes (h : Hgm.t, tVal : Rational.t, extraExclude : IntInf.int list, count : int)
      : IntInf.int list =
    let
      val excl = sortDedupInf (badPrimes (h, tVal) @ extraExclude)
      fun go (p, acc) =
        if List.length acc >= count then List.rev acc
        else if memInf (p, excl) then go (Prime.nextPrime (IntInf.+ (p, z1)), acc)
        else go (Prime.nextPrime (IntInf.+ (p, z1)), p :: acc)
    in
      go (z2, [])
    end

  (* ---- 2. identifyEllipticCurveOpt (all 10 degree-2 weight-1 HGM families!) ---- *)

  (* Base Weierstrass models for all 6 j-invariant classes covering all 10 degree-2 weight-1 families.
     In Hgm.init (A, B), A sits at t = 0 and B sits at t = oo; swapping (A, B) replaces t by 1/t. *)
  fun baseEllipticModelForFamily (cA : int list, cB : int list, t : Rational.t)
      : Rational.t Ell.weierstrass option =
    let
      val a = sortByCmp Int.compare cA
      val b = sortByCmp Int.compare cB
      val tInv = Rational.inv t
      fun mkLeg s =
        (* y^2 = x(x + 1)(x + s) = x^3 + (s + 1)x^2 + s*x *)
        {a1 = r0, a2 = Rational.+ (s, r1), a3 = r0, a4 = s, a6 = r0}
      fun mkHesse s =
        (* ([3],[1,1]) / ([6],[2,2]): y^2 + 3*s*x*y + s^2*y = x^3, j = 27*s*(9*s - 8)^3 / (s - 1) *)
        {a1 = Rational.* (Rational.fromInt 3, s), a2 = r0, a3 = Rational.* (s, s), a4 = r0, a6 = r0}
      fun mkGamma02 s =
        (* ([4],[1,1]) / ([4],[2,2]): y^2 = x^3 + 2*s*x^2 + s*x, j = 64*(4*s - 3)^3 / (s - 1) *)
        {a1 = r0, a2 = Rational.* (Rational.fromInt 2, s), a3 = r0, a4 = s, a6 = r0}
      fun mkGamma01 s =
        (* ([6],[1,1]) / ([3],[2,2]): y^2 = x^3 - 3*s^2*x + s^2*(2*s - 4), j = 432*s^2 / (s - 1) *)
        let val s2 = Rational.* (s, s) in
          {a1 = r0, a2 = r0, a3 = r0,
           a4 = Rational.* (Rational.fromInt ~3, s2),
           a6 = Rational.* (s2, Rational.- (Rational.* (Rational.fromInt 2, s), Rational.fromInt 4))}
        end
      fun mkFam43 s =
        (* ([4],[3]) / ([4],[6]): y^2 = x^3 - 3*s*x + 2*s^2, j = 1728 / (1 - s) *)
        {a1 = r0, a2 = r0, a3 = r0,
         a4 = Rational.* (Rational.fromInt ~3, s),
         a6 = Rational.* (Rational.fromInt 2, Rational.* (s, s))}
      fun mkFam63 s =
        (* ([6],[3]) / ([3],[6]): y^2 = x^3 - 12*s*x - 8*s*(s + 1), j = -6912*s / (s - 1)^2 *)
        {a1 = r0, a2 = r0, a3 = r0,
         a4 = Rational.* (Rational.fromInt ~12, s),
         a6 = Rational.* (Rational.fromInt ~8, Rational.* (s, Rational.+ (s, r1)))}
    in
      case (a, b) of
        ([1, 1], [2, 2]) => SOME (mkLeg t)
      | ([2, 2], [1, 1]) => SOME (mkLeg tInv)
      | ([3], [1, 1]) => SOME (mkHesse t)
      | ([1, 1], [3]) => SOME (mkHesse tInv)
      | ([6], [2, 2]) => SOME (mkHesse t)
      | ([2, 2], [6]) => SOME (mkHesse tInv)
      | ([4], [1, 1]) => SOME (mkGamma02 t)
      | ([1, 1], [4]) => SOME (mkGamma02 tInv)
      | ([4], [2, 2]) => SOME (mkGamma02 t)
      | ([2, 2], [4]) => SOME (mkGamma02 tInv)
      | ([6], [1, 1]) => SOME (mkGamma01 t)
      | ([1, 1], [6]) => SOME (mkGamma01 tInv)
      | ([3], [2, 2]) => SOME (mkGamma01 t)
      | ([2, 2], [3]) => SOME (mkGamma01 tInv)
      | ([4], [3]) => SOME (mkFam43 t)
      | ([3], [4]) => SOME (mkFam43 tInv)
      | ([4], [6]) => SOME (mkFam43 t)
      | ([6], [4]) => SOME (mkFam43 tInv)
      | ([6], [3]) => SOME (mkFam63 t)
      | ([3], [6]) => SOME (mkFam63 tInv)
      | _ => NONE
    end

  (* Solve linear system over GF(2): rows[r] = (bits[0..nCols-1], rhsBit), returning a solution bit vector. *)
  fun solveGF2 (nCols : int, rows : (int vector * int) list) : int vector option =
    let
      val nRows = List.length rows
      val mat = Array.tabulate (nRows, fn r =>
        let val (v, rhs) = List.nth (rows, r) in
          Array.tabulate (nCols + 1, fn c => if c < nCols then Vector.sub (v, c) mod 2 else rhs mod 2)
        end)
      val pivCol = Array.array (nRows, ~1)
      fun elim (r, c) =
        if r >= nRows orelse c >= nCols then r
        else
          let
            fun findPiv i =
              if i >= nRows then NONE
              else if Array.sub (Array.sub (mat, i), c) = 1 then SOME i
              else findPiv (i + 1)
          in
            case findPiv r of
              NONE => elim (r, c + 1)
            | SOME pRow =>
                let
                  val tmp = Array.sub (mat, r)
                  val () = Array.update (mat, r, Array.sub (mat, pRow))
                  val () = Array.update (mat, pRow, tmp)
                  val pivR = Array.sub (mat, r)
                  val () = Array.update (pivCol, r, c)
                  fun xorRow i =
                    if i >= nRows then ()
                    else
                      (if i <> r andalso Array.sub (Array.sub (mat, i), c) = 1 then
                         let
                           val rowI = Array.sub (mat, i)
                           fun xorCols j =
                             if j > nCols then ()
                             else
                               (Array.update (rowI, j, (Array.sub (rowI, j) + Array.sub (pivR, j)) mod 2);
                                xorCols (j + 1))
                         in
                           xorCols c
                         end
                       else ();
                       xorRow (i + 1))
                  val () = xorRow 0
                in
                  elim (r + 1, c + 1)
                end
          end
      val rank = elim (0, 0)
      fun checkInconsistent i =
        if i >= nRows then false
        else if Array.sub (Array.sub (mat, i), nCols) = 1 then true
        else checkInconsistent (i + 1)
    in
      if checkInconsistent rank then NONE
      else
        let
          val sol = Array.array (nCols, 0)
          fun assign r =
            if r >= rank then ()
            else
              let val c = Array.sub (pivCol, r) in
                Array.update (sol, c, Array.sub (Array.sub (mat, r), nCols));
                assign (r + 1)
              end
          val () = assign 0
        in
          SOME (Array.vector sol)
        end
    end

  fun curveMatchesHgm (e : Ell.curve_q, h : Hgm.t, tVal : Rational.t, goodPs : IntInf.int list) : bool =
    List.all (fn p => Ell.ap (e, p) = Hgm.coef (h, tVal, p)) goodPs

  fun identifyEllipticCurveOpt (h : Hgm.t, tVal : Rational.t) : Ell.curve_q option =
    let
      val () = checkSingularT ("HgmExt.identifyEllipticCurveOpt", tVal)
      val pm = Hgm.params h
    in
      if #degree pm <> 2 orelse #weight pm <> 1 then NONE
      else
        let
          val (cA, cB) = Hgm.cyclo h
        in
          case baseEllipticModelForFamily (cA, cB, tVal) of
            NONE => NONE
          | SOME wBase =>
              let
                val e0Raw = Ell.initQ {model = wBase, prec = 64}
                val (e0, _) = Ell.minimalModel e0Raw
                val invs = Ell.invariantsCtx RingCtx.ratFieldCtx (Ell.modelQ e0)
                val jVal = #j invs
                val condE0 = #conductor (Ell.globalRed e0)
                val goodPs = collectGoodPrimes (h, tVal, primeDivisors condE0, 10)
              in
                if curveMatchesHgm (e0, h, tVal, goodPs) then SOME e0
                else
                  let
                    (* Candidate twist prime basis: {-1} U badPrimes(h, t) U primeDivisors(condE0) *)
                    val primeBasis = sortDedupInf (z2 :: z3 :: badPrimes (h, tVal) @ primeDivisors condE0)
                    val basisGens = IntInf.fromInt ~1 :: primeBasis
                    val nCols = List.length basisGens
                    (* Collect GF(2) equations from good primes with a_p(e0) <> 0 *)
                    val eqRows = List.mapPartial (fn p =>
                      let
                        val aE = Ell.ap (e0, p)
                        val aH = Hgm.coef (h, tVal, p)
                      in
                        if aE = z0 then NONE
                        else if aH = aE orelse aH = IntInf.~ aE then
                          let
                            val rhs = if aH = aE then 0 else 1
                            val rowVec = Vector.fromList (List.map (fn g =>
                              if ArithFn.kronecker (g, p) < 0 then 1 else 0) basisGens)
                          in
                            SOME (rowVec, rhs)
                          end
                        else NONE
                      end) goodPs
                    val quadTwistOpt =
                      let
                        val directTry =
                          case solveGF2 (nCols, eqRows) of
                            NONE => NONE
                          | SOME sol =>
                              let
                                val d = List.foldl (fn ((g, idx), acc) =>
                                  if Vector.sub (sol, idx) = 1 then IntInf.* (acc, g) else acc)
                                  z1 (ListPair.zip (basisGens, List.tabulate (nCols, fn i => i)))
                                val eTw = #1 (Ell.minimalModel (Ell.twist (e0, d)))
                              in
                                if curveMatchesHgm (eTw, h, tVal, goodPs) then SOME eTw else NONE
                              end
                      in
                        case directTry of
                          SOME e => SOME e
                        | NONE =>
                            (* Try small explicit squarefree twists including -1, +-2, +-3, +-6, +-num/den *)
                            let
                              val tNum = Rational.num tVal
                              val tDen = Rational.den tVal
                              val tm1Num = Rational.num (Rational.- (tVal, r1))
                              val smallCands = [
                                IntInf.fromInt ~1, z2, IntInf.fromInt ~2, z3, IntInf.fromInt ~3,
                                z6, IntInf.fromInt ~6, tNum, IntInf.~ tNum, tDen, IntInf.~ tDen,
                                IntInf.* (tNum, tDen), IntInf.~ (IntInf.* (tNum, tDen)),
                                tm1Num, IntInf.~ tm1Num
                              ]
                              fun tryList [] = NONE
                                | tryList (d :: ds) =
                                    if d = z0 then tryList ds
                                    else
                                      let val eTw = #1 (Ell.minimalModel (Ell.twist (e0, d))) in
                                        if curveMatchesHgm (eTw, h, tVal, goodPs) then SOME eTw
                                        else tryList ds
                                      end
                            in
                              tryList smallCands
                            end
                      end
                  in
                    case quadTwistOpt of
                      SOME e => SOME e
                    | NONE =>
                        (* Special CM j = 1728 (quartic twists y^2 = x^3 + c*x) or j = 0 (sextic twists y^2 = x^3 + c) *)
                        if jVal = Rational.fromInt 1728 then
                          let
                            val ps = if List.length primeBasis > 4 then List.take (primeBasis, 4) else primeBasis
                            fun enumC [] = [z1, IntInf.fromInt ~1]
                              | enumC (p :: rest) =
                                  let val tails = enumC rest in
                                    List.concat (List.tabulate (4, fn e =>
                                      let val pe = powInf (p, e) in
                                        List.map (fn c => IntInf.* (pe, c)) tails
                                      end))
                                  end
                            fun tryQ [] = NONE
                              | tryQ (c :: cs) =
                                  let
                                    val w = {a1 = r0, a2 = r0, a3 = r0, a4 = Rational.fromIntInf c, a6 = r0}
                                    val eC = #1 (Ell.minimalModel (Ell.initQ {model = w, prec = 64}))
                                  in
                                    if curveMatchesHgm (eC, h, tVal, goodPs) then SOME eC else tryQ cs
                                  end
                          in
                            tryQ (enumC ps)
                          end
                        else if Rational.isZero jVal then
                          let
                            val ps = if List.length primeBasis > 3 then List.take (primeBasis, 3) else primeBasis
                            fun enumC [] = [z1, IntInf.fromInt ~1]
                              | enumC (p :: rest) =
                                  let val tails = enumC rest in
                                    List.concat (List.tabulate (6, fn e =>
                                      let val pe = powInf (p, e) in
                                        List.map (fn c => IntInf.* (pe, c)) tails
                                      end))
                                  end
                            fun tryS [] = NONE
                              | tryS (c :: cs) =
                                  let
                                    val w = {a1 = r0, a2 = r0, a3 = r0, a4 = r0, a6 = Rational.fromIntInf c}
                                    val eC = #1 (Ell.minimalModel (Ell.initQ {model = w, prec = 64}))
                                  in
                                    if curveMatchesHgm (eC, h, tVal, goodPs) then SOME eC else tryS cs
                                  end
                          in
                            tryS (enumC ps)
                          end
                        else NONE
                  end
              end
        end
    end

  (* ---- 3. identifyArtinRepOpt (weight-0 HGM families) ---- *)

  (* Scale rational monic polynomial f(x) = sum c_i x^i to a minimal-height monic integer polynomial. *)
  fun ratPolyToMonicIntPoly (rp : RatPoly.t) : IntPoly.t =
    let
      val monic = RatPoly.makeMonic rp
      val d = RatPoly.degree monic
      (* 1. Choose smallest integer scale kUp such that kUp^(d - i) * c_i in Z for all i *)
      val denLcm = List.foldl (fn (i, acc) => lcmInf (acc, Rational.den (RatPoly.coeff (monic, i))))
                     z1 (List.tabulate (d, fn i => i))
      val facsUp = if denLcm = z1 then [] else #factors (FactorInt.factorInt denLcm)
      val kUp = List.foldl (fn ((p, _), acc) =>
        let
          fun needExp (i, mx) =
            if i >= d then mx
            else
              let
                val ci = RatPoly.coeff (monic, i)
                val vd = valuationInf (Rational.den ci, p)
                val gap = d - i
                val req = if vd = 0 then 0 else (vd + gap - 1) div gap
              in
                needExp (i + 1, Int.max (mx, req))
              end
          val e = needExp (0, 0)
        in
          IntInf.* (acc, powInf (p, e))
        end) z1 facsUp
      val rawInt = Vector.tabulate (d + 1, fn i =>
        let
          val ci = RatPoly.coeff (monic, i)
          val scaled = Rational.* (ci, Rational.fromIntInf (powInf (kUp, d - i)))
        in
          Rational.num scaled
        end)
      (* 2. Strip any common prime power p^(d - i) | rawInt[i] for all i < d via x -> p*x *)
      val gcdAll = List.foldl (fn (i, acc) => gcdInf (acc, Vector.sub (rawInt, i)))
                     z0 (List.tabulate (d, fn i => i))
      val facsDown = if IntInf.<= (gcdAll, z1) then [] else #factors (FactorInt.factorInt gcdAll)
      val kDown = List.foldl (fn ((p, _), acc) =>
        let
          fun minExp (i, mnOpt) =
            if i >= d then Option.getOpt (mnOpt, 0)
            else
              let val ai = Vector.sub (rawInt, i) in
                if ai = z0 then minExp (i + 1, mnOpt)
                else
                  let
                    val avail = valuationInf (ai, p) div (d - i)
                    val nextMn = case mnOpt of NONE => SOME avail | SOME m => SOME (Int.min (m, avail))
                  in
                    minExp (i + 1, nextMn)
                  end
              end
          val e = minExp (0, NONE)
        in
          IntInf.* (acc, powInf (p, e))
        end) z1 facsDown
    in
      IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
        if i = d orelse kDown = z1 then Vector.sub (rawInt, i)
        else IntInf.quot (Vector.sub (rawInt, i), powInf (kDown, d - i))))
    end

  fun artinMatchesHgm (r : ArtinRep.t, h : Hgm.t, tVal : Rational.t, goodPs : IntInf.int list) : bool =
    let
      val deg = #degree (Hgm.params h)
    in
      ArtinRep.degree r = deg andalso
      List.all (fn p =>
        case ArtinRep.eulerFactorRatOpt (r, p) of
          SOME efA => efA = RatPoly.fromIntPoly (Hgm.eulerFactor (h, tVal, p))
        | NONE => false) goodPs
    end

  (* Build monic polynomial whose roots are alpha_i + sqrt(d) (or alpha_i * sqrt(d)) for twisting S_3/S_4 -> D_6/S_4xC_2. *)
  fun composeQuadraticTwistPoly (basePoly : RatPoly.t, d : IntInf.int) : RatPoly.t =
    (* For f(x) = x^3 + a*x + b (roots r_i), roots of f(y / sqrt(d)) = 0 are y_i = r_i * sqrt(d)
       Wait: minimal polynomial of r_i * sqrt(d) when f(r) = 0 is f(y/sqrt(d)) * f(-y/sqrt(d))!
       Compute Res_z(z^2 - d, f(x / z) * z^deg(f))? Even simpler:
       For f(x) = E(x^2) + x * O(x^2), f(y/sqrt(d)) = 0 <=> E(y^2/d) + (y/sqrt(d)) O(y^2/d) = 0
       <=> d * E(y^2/d)^2 - y^2 * O(y^2/d)^2 = 0!
       Multiply by d^(deg f): monic polynomial of degree 2 * deg(f) with roots +- r_i * sqrt(d)! *)
    let
      val f = RatPoly.makeMonic basePoly
      val deg = RatPoly.degree f
      val dR = Rational.fromIntInf d
      val dInv = Rational.inv dR
      (* E_sub(u) = sum f_{2j} * (u / d)^j, O_sub(u) = sum f_{2j+1} * (u / d)^j where u = y^2 *)
      fun buildHalf (offset : int) : RatPoly.t =
        let
          fun go (k, acc) =
            let val idx = 2 * k + offset in
              if idx > deg then acc
              else
                let
                  val c = Rational.* (RatPoly.coeff (f, idx), Rational.pow (dInv, k))
                  val term = RatPoly.scale (c, RatPoly.pow (RatPoly.x, 2 * k))
                in
                  go (k + 1, RatPoly.add (acc, term))
                end
            end
        in
          go (0, RatPoly.zero)
        end
      val ePoly = buildHalf 0
      val oPoly = buildHalf 1
      val lhs = RatPoly.scale (dR, RatPoly.mul (ePoly, ePoly))
      val rhs = RatPoly.mul (RatPoly.pow (RatPoly.x, 2), RatPoly.mul (oPoly, oPoly))
    in
      RatPoly.makeMonic (RatPoly.sub (lhs, rhs))
    end

  (* Fast mod-p distinct-degree factorization for pre-filtering candidate Artin polynomials. *)
  fun factorDegreesModP (ip : IntPoly.t, p : IntInf.int) : int list =
    let
      fun modP x = let val r = IntInf.rem (x, p) in if IntInf.< (r, z0) then IntInf.+ (r, p) else r end
      fun invModP a =
        let
          fun egcd (x, y) =
            if y = z0 then (x, z1, z0)
            else
              let val (g, s, t) = egcd (y, IntInf.rem (x, y)) in
                (g, t, IntInf.- (s, IntInf.* (IntInf.quot (x, y), t)))
              end
          val (_, s, _) = egcd (modP a, p)
        in
          modP s
        end
      fun trim v =
        let
          fun lastNz i = if i < 0 then ~1 else if Vector.sub (v, i) <> z0 then i else lastNz (i - 1)
          val n = lastNz (Vector.length v - 1)
        in
          Vector.tabulate (n + 1, fn i => Vector.sub (v, i))
        end
      fun degV v = Vector.length v - 1
      fun addV (a, b) =
        let val n = Int.max (Vector.length a, Vector.length b) in
          trim (Vector.tabulate (n, fn i =>
            modP (IntInf.+ (if i < Vector.length a then Vector.sub (a, i) else z0,
                            if i < Vector.length b then Vector.sub (b, i) else z0))))
        end
      fun subV (a, b) =
        let val n = Int.max (Vector.length a, Vector.length b) in
          trim (Vector.tabulate (n, fn i =>
            modP (IntInf.- (if i < Vector.length a then Vector.sub (a, i) else z0,
                            if i < Vector.length b then Vector.sub (b, i) else z0))))
        end
      fun mulV (a, b) =
        let val la = Vector.length a val lb = Vector.length b in
          if la = 0 orelse lb = 0 then Vector.fromList []
          else
            let
              val arr = Array.array (la + lb - 1, z0)
              fun li i = if i >= la then () else
                let val ai = Vector.sub (a, i)
                    fun lj j = if j >= lb then () else
                      (Array.update (arr, i + j, modP (IntInf.+ (Array.sub (arr, i + j), IntInf.* (ai, Vector.sub (b, j)))));
                       lj (j + 1))
                in lj 0; li (i + 1) end
            in
              li 0; trim (Array.vector arr)
            end
        end
      fun remV (a, b) =
        let
          val db = degV b
          val invLb = invModP (Vector.sub (b, db))
          fun go r =
            let val dr = degV r in
              if dr < db then r
              else
                let
                  val fac = modP (IntInf.* (Vector.sub (r, dr), invLb))
                  val shift = dr - db
                  val next = Vector.tabulate (dr, fn i =>
                    let
                      val ri = Vector.sub (r, i)
                      val bi = if i >= shift then Vector.sub (b, i - shift) else z0
                    in
                      modP (IntInf.- (ri, IntInf.* (fac, bi)))
                    end)
                in
                  go (trim next)
                end
            end
        in
          go (trim a)
        end
      fun gcdV (a, b) = if Vector.length b = 0 then a else gcdV (b, remV (a, b))
      fun powModV (base, exp, m) =
        let
          fun go (b, e, acc) =
            if e = z0 then acc
            else
              let val acc' = if IntInf.rem (e, z2) = z1 then remV (mulV (acc, b), m) else acc in
                go (remV (mulV (b, b), m), IntInf.quot (e, z2), acc')
              end
        in
          go (remV (base, m), exp, Vector.fromList [z1])
        end
      val f0 = trim (Vector.tabulate (IntPoly.degree ip + 1, fn i => modP (IntPoly.coeff (ip, i))))
      val xPoly = Vector.fromList [z0, z1]
      fun ddf (f, xPow, d, acc) =
        if degV f <= 0 then sortByCmp Int.compare acc
        else if 2 * d > degV f then sortByCmp Int.compare (degV f :: acc)
        else
          let
            val xPow1 = powModV (xPow, p, f)
            val g = gcdV (f, subV (xPow1, xPoly))
            val dg = degV g
          in
            if dg > 0 then
              let
                val cnt = dg div d
                val qArr = Array.array (degV f - dg + 1, z0)
                (* Exact division f / g mod p *)
                val invLg = invModP (Vector.sub (g, dg))
                fun divLoop r =
                  let val dr = degV r in
                    if dr < dg then trim (Array.vector qArr)
                    else
                      let
                        val fac = modP (IntInf.* (Vector.sub (r, dr), invLg))
                        val sh = dr - dg
                        val () = Array.update (qArr, sh, fac)
                        val next = Vector.tabulate (dr, fn i =>
                          let val bi = if i >= sh then Vector.sub (g, i - sh) else z0 in
                            modP (IntInf.- (Vector.sub (r, i), IntInf.* (fac, bi)))
                          end)
                      in
                        divLoop (trim next)
                      end
                  end
                val fNext = divLoop f
                val acc' = List.tabulate (cnt, fn _ => d) @ acc
              in
                ddf (fNext, remV (xPow1, fNext), d + 1, acc')
              end
            else ddf (f, xPow1, d + 1, acc)
          end
    in
      ddf (f0, xPoly, 1, [])
    end

  fun polyPreFilterMatches (ip : IntPoly.t, deg : int, h : Hgm.t, tVal : Rational.t,
                            testPs : IntInf.int list) : bool =
    let
      val n = IntPoly.degree ip
      val oneMinusT = RatPoly.fromCoeffs (Vector.fromList [r1, Rational.fromInt ~1])
      val onePlusT = RatPoly.fromCoeffs (Vector.fromList [r1, r1])
      fun oneMinusTk (k : int, sgn : int) : RatPoly.t =
        RatPoly.fromCoeffs (Vector.tabulate (k + 1, fn i =>
          if i = 0 then r1
          else if i = k then (if sgn < 0 andalso k mod 2 = 1 then r1 else Rational.fromInt ~1)
          else r0))
      fun checkOne p =
        let
          val ds = factorDegreesModP (ip, p)
          val efH = RatPoly.fromIntPoly (Hgm.eulerFactor (h, tVal, p))
        in
          if List.all (fn d => d = 1) ds then
            efH = RatPoly.pow (oneMinusT, deg)
          else if deg = n - 1 then
            let
              val parity = List.foldl (fn (d, acc) => (acc + d - 1) mod 2) 0 ds
              val eps = if parity = 0 then 1 else ~1
              val prodPlus = List.foldl (fn (d, acc) => RatPoly.mul (acc, oneMinusTk (d, 1))) RatPoly.one ds
              val (stdPlus, _) = RatPoly.divRem (prodPlus, oneMinusT)
              val prodMinus = List.foldl (fn (d, acc) => RatPoly.mul (acc, oneMinusTk (d, eps))) RatPoly.one ds
              val denMinus = if eps = 1 then oneMinusT else onePlusT
              val (stdMinus, _) = RatPoly.divRem (prodMinus, denMinus)
            in
              efH = stdPlus orelse efH = stdMinus
            end
          else if n = 4 andalso deg = 2 then
            case ds of
              [4] => efH = RatPoly.fromCoeffs (Vector.fromList [r1, r0, r1])
            | [1, 1, 2] => efH = RatPoly.fromCoeffs (Vector.fromList [r1, r0, Rational.fromInt ~1])
            | [2, 2] =>
                efH = RatPoly.fromCoeffs (Vector.fromList [r1, r0, Rational.fromInt ~1]) orelse
                efH = RatPoly.pow (onePlusT, 2)
            | _ => true
          else true
        end
    in
      List.all checkOne testPs
    end

  fun findMatchingArtinInPolys (h : Hgm.t, tVal : Rational.t, goodPs : IntInf.int list,
                                candPolys : RatPoly.t list) : ArtinRep.t option =
    let
      val deg = #degree (Hgm.params h)
      val bdg = GaloisFk.strict16MiB
      fun tryPoly (rp : RatPoly.t) : ArtinRep.t option =
        let
          val ip = ratPolyToMonicIntPoly rp
          val disc = IntPoly.disc ip
        in
          if disc = z0 then NONE
          else
            let
              val testPs = List.filter (fn p => IntInf.rem (disc, p) <> z0) goodPs
              val usePs = if List.length testPs >= 5 then List.take (testPs, 6) else testPs
            in
              if List.length usePs < 4 orelse not (polyPreFilterMatches (ip, deg, h, tVal, usePs)) then NONE
              else
                (let
                   val ctx = ArtinRep.initField bdg 64 ip
                   val reps = ArtinRep.irredReps ctx
                 in
                   case List.find (fn r => artinMatchesHgm (r, h, tVal, usePs))
                          (List.filter (fn r => ArtinRep.degree r = deg) reps) of
                     SOME r => SOME r
                   | NONE =>
                       (* Handle degenerate abelian/reducible specializations (e.g. D_4 -> C_4: chi + conj(chi)) *)
                       if deg = 2 then
                         let
                           val oneDs = List.filter (fn r => ArtinRep.degree r = 1) reps
                           val pairs = List.mapPartial (fn r1 =>
                             if not (ArtinRep.isSelfDual r1) then
                               SOME (ArtinRep.directSum (r1, ArtinRep.dual r1))
                             else NONE) oneDs
                         in
                           List.find (fn r => artinMatchesHgm (r, h, tVal, usePs)) pairs
                         end
                       else NONE
                 end handle MathError.Error _ => NONE)
            end
        end
      fun loop [] = NONE
        | loop (p :: ps) =
            case tryPoly p of
              SOME r => SOME r
            | NONE => loop ps
    in
      loop candPolys
    end

  fun identifyArtinRepOpt (h : Hgm.t, tVal : Rational.t) : ArtinRep.t option =
    let
      val () = checkSingularT ("HgmExt.identifyArtinRepOpt", tVal)
      val pm = Hgm.params h
      val deg = #degree pm
    in
      if #weight pm <> 0 then NONE
      else
        let
          val (cA0, cB0) = Hgm.cyclo h
          val cA = sortByCmp Int.compare cA0
          val cB = sortByCmp Int.compare cB0
          val goodPs = collectGoodPrimes (h, tVal, [], 12)
          val bdg = GaloisFk.strict16MiB
          fun ratP cs = RatPoly.fromCoeffs (Vector.fromList cs)
          val tInv = Rational.inv tVal
        in
          if deg = 1 then
            (* ([2],[1]): Q(sqrt(t*(t-1))); ([1],[2]): Q(sqrt((1-t)/t^2)) = Q(sqrt(1-t)) *)
            let
              val arg =
                if cA = [2] andalso cB = [1] then Rational.* (tVal, Rational.- (tVal, r1))
                else Rational.- (r1, tVal)
              val disc = QuadField.disc arg
              val rep =
                if disc = z1 then ArtinRep.trivial (ArtinRep.initField bdg 64 IntPoly.x)
                else ArtinRep.fromQuadraticField bdg 96 disc
            in
              if artinMatchesHgm (rep, h, tVal, goodPs) then SOME rep else NONE
            end
          else if deg = 2 then
            let
              (* S_3 cubic: x^3 + 3*s*(1-s)*x + 2*s*(1-s)^2 *)
              fun s3Cubic s =
                let
                  val oms = Rational.- (r1, s)
                  val a1 = Rational.* (Rational.fromInt 3, Rational.* (s, oms))
                  val a0 = Rational.* (Rational.fromInt 2, Rational.* (s, Rational.* (oms, oms)))
                in
                  ratP [a0, a1, r0, r1]
                end
              (* D_4 quartics: x^4 - 2*d*x^2 + d^2*(1 - 1/s) = 0,
                 with ramification [4] at s=0, pseudoreflection (2,1,1) at s=1, [1,2] at s=oo. *)
              fun d4Quartics s =
                let
                  val oms = Rational.- (r1, Rational.inv s) (* 1 - 1/s *)
                  fun mkQuart d =
                    let
                      val dR = Rational.fromIntInf d
                      val d2 = Rational.* (dR, dR)
                    in
                      ratP [Rational.* (d2, oms), r0, Rational.* (Rational.fromInt ~2, dR), r0, r1]
                    end
                  val omsInv = Rational.- (r1, s)
                  fun mkQuartInv d =
                    let
                      val dR = Rational.fromIntInf d
                      val d2 = Rational.* (dR, dR)
                    in
                      ratP [Rational.* (d2, omsInv), r0, Rational.* (Rational.fromInt ~2, dR), r0, r1]
                    end
                in
                  [mkQuart z1, mkQuart z2, mkQuart (IntInf.fromInt ~1), mkQuart (IntInf.fromInt ~2),
                   mkQuartInv z1, mkQuartInv z2]
                end
              (* D_6 sextics obtained by quadratic twisting the S_3 cubic *)
              fun d6Twists s =
                let
                  val base = s3Cubic s
                  val sNum = Rational.num s
                  val sDen = Rational.den s
                  val tProd = IntInf.* (sNum, sDen)
                  val oms = Rational.- (r1, s)
                  val omsProd = IntInf.* (Rational.num oms, Rational.den oms)
                  val ds = [IntInf.fromInt ~1, z3, IntInf.fromInt ~3, tProd, IntInf.~ tProd,
                            omsProd, IntInf.~ omsProd, IntInf.* (z3, tProd), IntInf.* (IntInf.fromInt ~3, tProd)]
                in
                  base :: List.mapPartial (fn d =>
                    if d = z0 orelse d = z1 then NONE
                    else SOME (composeQuadraticTwistPoly (base, d))) ds
                end
              val cands =
                case (cA, cB) of
                  ([3], [1, 2]) => [s3Cubic tVal, s3Cubic tInv]
                | ([1, 2], [3]) => [s3Cubic tInv, s3Cubic tVal]
                | ([4], [1, 2]) => d4Quartics tVal
                | ([1, 2], [4]) => d4Quartics tInv
                | ([6], [1, 2]) => d6Twists tVal
                | ([1, 2], [6]) => d6Twists tInv
                | _ => []
            in
              findMatchingArtinInPolys (h, tVal, goodPs, cands)
            end
          else if deg = 3 then
            let
              (* S_4 trinomial: x^4 - 4*s*x + 3*s, disc = 6912 * s^3 * (1 - s) *)
              fun s4Trin s = ratP [Rational.* (Rational.fromInt 3, s), Rational.* (Rational.fromInt ~4, s), r0, r0, r1]
              (* B_3 signed octahedral sextic: (x^2 - 1)^3 + s = x^6 - 3*x^4 + 3*x^2 + (s - 1) *)
              fun b3Sextic s = ratP [Rational.- (s, r1), r0, Rational.fromInt 3, r0, Rational.fromInt ~3, r0, r1]
              val cands =
                case (cA, cB) of
                  ([2, 4], [1, 3]) => [s4Trin tVal, s4Trin tInv]
                | ([1, 3], [2, 4]) => [s4Trin tInv, s4Trin tVal]
                | ([1, 3], [2, 6]) => [b3Sextic tVal, b3Sextic tInv]
                | ([2, 6], [1, 3]) => [b3Sextic tInv, b3Sextic tVal]
                | ([2, 6], [1, 4]) => [s4Trin tVal, s4Trin tInv]
                | ([1, 4], [2, 6]) => [s4Trin tInv, s4Trin tVal]
                | _ => []
            in
              findMatchingArtinInPolys (h, tVal, goodPs, cands)
            end
          else if deg = 4 then
            let
              (* S_5 trinomial: x^5 - 5*s*x + 4*s, disc = 4^4 * 5^5 * s^4 * (1 - s) *)
              fun s5Trin s = ratP [Rational.* (Rational.fromInt 4, s), Rational.* (Rational.fromInt ~5, s), r0, r0, r0, r1]
              val cands =
                case (cA, cB) of
                  ([5], [1, 2, 4]) => [s5Trin tVal, s5Trin tInv]
                | ([1, 2, 4], [5]) => [s5Trin tInv, s5Trin tVal]
                | _ => []
            in
              findMatchingArtinInPolys (h, tVal, goodPs, cands)
            end
          else NONE
        end
    end

  (* ---- 4. wildLocalData, lFunctionWithWildPrimes, eulerFactorTable ---- *)

  fun ellEulerFactorAt (e : Ell.curve_q, p : IntInf.int) : int * RatPoly.t =
    let
      val lr = Ell.localRed (e, p)
      val cExp = #condExp lr
      val ap = Ell.ap (e, p)
      val poly =
        if cExp = 0 then
          RatPoly.fromCoeffs (Vector.fromList [r1, Rational.fromIntInf (IntInf.~ ap), Rational.fromIntInf p])
        else if cExp = 1 then
          RatPoly.fromCoeffs (Vector.fromList [r1, Rational.fromIntInf (IntInf.~ ap)])
        else RatPoly.one
    in
      (cExp, poly)
    end

  (* Extract exact integer Euler factor P_p(T) of degree <= deg from LFun.an at prime p. *)
  fun extractEulerFromLFun (l : LFun.t, p : IntInf.int, deg : int) : RatPoly.t =
    let
      val pPowD = powInf (p, deg)
      val nNeed = IntInf.toInt pPowD
      val pInt = IntInf.toInt p
      val anVec = LFun.an 64 (l, nNeed)
      val sVec = Vector.tabulate (deg + 1, fn e =>
        if e = 0 then ComplexBall.one
        else Vector.sub (anVec, IntInf.toInt (powInf (p, e)) - 1))
      (* Invert sVec mod T^(deg + 1) *)
      val arr = Array.array (deg + 1, ComplexBall.zero)
      val () = Array.update (arr, 0, ComplexBall.one)
      fun fill e =
        if e > deg then ()
        else
          let
            fun sumK (k, acc) =
              if k > e then acc
              else sumK (k + 1, ComplexBall.sub 64 (acc,
                     ComplexBall.mul 64 (Vector.sub (sVec, k), Array.sub (arr, e - k))))
          in
            Array.update (arr, e, sumK (1, ComplexBall.zero));
            fill (e + 1)
          end
      val () = fill 1
      val _ = pInt
      val coeffs = Vector.tabulate (deg + 1, fn i =>
        let val c = ComplexBall.re (Array.sub (arr, i)) in
          case RealBall.roundInt c of
            SOME n => Rational.fromIntInf n
          | NONE => r0
        end)
    in
      RatPoly.fromCoeffs coeffs
    end

  fun wildLocalData (h : Hgm.t, tVal : Rational.t, p : IntInf.int) : local_data =
    let
      val () = checkSingularT ("HgmExt.wildLocalData", tVal)
      val () =
        if IntInf.< (p, z2) orelse not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "HgmExt.wildLocalData", "p must be prime")
        else ()
      val isW = memInf (p, wildPrimes h)
      val deg = #degree (Hgm.params h)
    in
      case identifyEllipticCurveOpt (h, tVal) of
        SOME e =>
          let val (cExp, ef) = ellEulerFactorAt (e, p) in
            {conductorExp = cExp, eulerFactor = ef, isWild = isW, method = "elliptic-tate"}
          end
      | NONE =>
          (case identifyArtinRepOpt (h, tVal) of
             SOME r =>
               let
                 val cExp = ArtinRep.conductorExponent (r, p)
                 val ef =
                   case ArtinRep.eulerFactorRatOpt (r, p) of
                     SOME poly => poly
                   | NONE => RatPoly.one
               in
                 {conductorExp = cExp, eulerFactor = ef, isWild = isW, method = "artin-ramification"}
               end
           | NONE =>
               (let
                  val efInt = Hgm.eulerFactor (h, tVal, p)
                  val ef = RatPoly.fromIntPoly efInt
                  val cExp =
                    if memInf (p, tamePrimes (h, tVal)) orelse isW then
                      Int.max (0, deg - IntPoly.degree efInt)
                    else 0
                in
                  {conductorExp = cExp, eulerFactor = ef, isWild = isW, method = "hgm-direct"}
                end
                handle MathError.Error {kind = MathError.Domain, ...} =>
                  (* Wild prime: recover via Hgm.toLFun functional-equation solver *)
                  let
                    val l = Hgm.toLFun (h, tVal)
                    val condN =
                      case RealBall.roundInt (#conductor (LFun.params l)) of
                        SOME n => n
                      | NONE => z1
                    val cExp = valuationInf (condN, p)
                    val ef = extractEulerFromLFun (l, p, deg)
                  in
                    {conductorExp = cExp, eulerFactor = ef, isWild = true, method = "dokchitser-feq"}
                  end))
    end

  fun lFunctionWithWildPrimes (h : Hgm.t, tVal : Rational.t) : LFun.t =
    let
      val () = checkSingularT ("HgmExt.lFunctionWithWildPrimes", tVal)
    in
      case identifyEllipticCurveOpt (h, tVal) of
        SOME e => LFun.fromEll e
      | NONE =>
          (case identifyArtinRepOpt (h, tVal) of
             SOME r => LFunExt.fromArtinRep r
           | NONE => Hgm.toLFun (h, tVal))
    end

  fun eulerFactorTable (h : Hgm.t, tVal : Rational.t, primeBound : IntInf.int)
      : (IntInf.int * RatPoly.t) list =
    let
      val () = checkSingularT ("HgmExt.eulerFactorTable", tVal)
      val () =
        if IntInf.< (primeBound, z0) then
          MathError.raiseError (MathError.Domain, "HgmExt.eulerFactorTable", "primeBound must be >= 0")
        else ()
    in
      if IntInf.< (primeBound, z2) then []
      else
        let
          val primes = Vector.foldr op:: [] (Prime.primesInRange (z2, primeBound))
          val deg = #degree (Hgm.params h)
        in
          case identifyEllipticCurveOpt (h, tVal) of
            SOME e =>
              List.map (fn p => (p, #2 (ellEulerFactorAt (e, p)))) primes
          | NONE =>
              (case identifyArtinRepOpt (h, tVal) of
                 SOME r =>
                   List.map (fn p =>
                     let val ef = Option.getOpt (ArtinRep.eulerFactorRatOpt (r, p), RatPoly.one) in
                       (p, ef)
                     end) primes
               | NONE =>
                   let
                     val wp = wildPrimes h
                     val needWild = List.exists (fn p => IntInf.<= (p, primeBound)) wp
                     val lOpt = if needWild then SOME (Hgm.toLFun (h, tVal)) else NONE
                   in
                     List.map (fn p =>
                       let
                         val ef =
                           (RatPoly.fromIntPoly (Hgm.eulerFactor (h, tVal, p)))
                           handle MathError.Error {kind = MathError.Domain, ...} =>
                             (case lOpt of
                                SOME l => extractEulerFromLFun (l, p, deg)
                              | NONE => RatPoly.one)
                       in
                         (p, ef)
                       end) primes
                   end)
        end
    end
end
