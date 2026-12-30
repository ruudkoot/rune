(* libraries: test/unit collections random rational digest graph math/algebra math/nt math/poly math/linalg sparse/exact math/funfield math/code *)
(* Unit tests for AgCode (H166): evaluation codes C_L(D, G), differential codes
   C_Omega(D, G), exact Residue Theorem duality C_L(D, G)^perp = C_Omega(D, G),
   genus-0 GRS/MDS equivalence, elliptic curve AG codes (char 5 and char 2,
   including infinite evaluation places and multi-point divisors), Hermitian
   AG codes for q = 2 (n = 8, g = 1, self-dual [8, 4, 4]), q = 3 (n = 27,
   g = 3, [27, 4, 21], [27, 7, 18], [27, 10, 15]), and q = 4 (n = 64, g = 6),
   and Skorobogatov-Vladut algebraic error-locator decoding up to
   floor((d* - 1 - g) / 2) errors. *)

structure AgCodeTest =
struct
  structure FF = FiniteField
  structure PC = PolyCtx
  structure LC = LinCode
  structure AC = AgCode
  structure CB = CodeBudget
  structure FFB = FunFieldBudget
  structure AFF = AlgFunField
  structure PL = Places
  structure DV = Divisor
  structure RR = RiemannRoch

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  val z2 = IntInf.fromInt 2
  val z3 = IntInf.fromInt 3

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun ffPoly (ff : FF.field) (cs : int list) : FF.elt PC.poly =
    PC.normalize (#ring (FF.fieldCtx ff))
      (Vector.fromList (List.map (fn k => FF.ofInt (ff, z k)) cs))

  fun allFieldElems (ff : FF.field) : FF.elt vector =
    let
      val p = FF.prime ff
      val deg = FF.degree ff
      val q = IntInf.toInt (FF.order ff)
      fun decode idx =
        let
          fun loop (i, rem, acc) =
            if i >= deg then Vector.fromList (List.rev acc)
            else
              let val (qn, d) = IntInf.quotRem (rem, p) in
                loop (i + 1, qn, d :: acc)
              end
        in
          FF.fromCoeffs (ff, loop (0, IntInf.fromInt idx, []))
        end
    in
      Vector.tabulate (q, decode)
    end

  fun nonzeroFieldElems (ff : FF.field) : FF.elt vector =
    let
      val all = allFieldElems ff
      val lst = List.filter (fn x => not (FF.isZero x)) (Vector.foldr (op ::) [] all)
    in
      Vector.fromList lst
    end

  (* Pure functional random vector generation and error injection *)
  fun randFieldElem (ff : FF.field, all : FF.elt vector, g : Random.gen) : FF.elt * Random.gen =
    let
      val (idx, g') = Random.int (0, Vector.length all - 1) g
    in
      (Vector.sub (all, idx), g')
    end

  fun randNonzeroElem (nz : FF.elt vector, g : Random.gen) : FF.elt * Random.gen =
    let
      val (idx, g') = Random.int (0, Vector.length nz - 1) g
    in
      (Vector.sub (nz, idx), g')
    end

  fun randCodeword (c : AC.t, g : Random.gen) : AC.codeword * Random.gen =
    let
      val ff = AC.field c
      val all = allFieldElems ff
      val k = AC.dimension c
      fun build (i, acc, gen) =
        if i >= k then (Vector.fromList (List.rev acc), gen)
        else
          let val (e, gen') = randFieldElem (ff, all, gen) in
            build (i + 1, e :: acc, gen')
          end
      val (msg, g') = build (0, [], g)
    in
      (AC.encode (c, msg), g')
    end

  fun chooseDistinctPositions (n : int, w : int, g : Random.gen) : int list * Random.gen =
    let
      fun pick (k, chosen, gen) =
        if k >= w then (chosen, gen)
        else
          let val (pos, gen') = Random.int (0, n - 1) gen in
            if List.exists (fn p => p = pos) chosen then pick (k, chosen, gen')
            else pick (k + 1, pos :: chosen, gen')
          end
      fun insertSorted (x, []) = [x]
        | insertSorted (x, y :: ys) = if x < y then x :: y :: ys else y :: insertSorted (x, ys)
      val (raw, g') = pick (0, [], g)
    in
      (List.foldl insertSorted [] raw, g')
    end

  fun injectErrors (c : AC.t, cw : AC.codeword, w : int, g : Random.gen)
      : AC.codeword * int list * Random.gen =
    let
      val ff = AC.field c
      val n = AC.length c
      val nz = nonzeroFieldElems ff
      val (positions, g1) = chooseDistinctPositions (n, w, g)
      fun pickVals ([], acc, gen) = (List.rev acc, gen)
        | pickVals (pos :: ps, acc, gen) =
            let val (ev, gen') = randNonzeroElem (nz, gen) in
              pickVals (ps, (pos, ev) :: acc, gen')
            end
      val (pairs, g2) = pickVals (positions, [], g1)
      fun findErr i =
        case List.find (fn (p, _) => p = i) pairs of
          SOME (_, ev) => ev
        | NONE => FF.zero ff
      val recv = Vector.tabulate (n, fn i => FF.add (ff, Vector.sub (cw, i), findErr i))
    in
      (recv, positions, g2)
    end

  fun checkDecodeExact (label : string, c : AC.t, cw : AC.codeword, recv : AC.codeword, expectedPos : int list) : unit =
    case AC.decodeWithInfo (c, recv) of
      NONE => Expect.fail (label ^ ": decode returned NONE")
    | SOME res =>
        let
          val ff = AC.field c
          val cwOk = (#codeword res = cw)
          val memOk = AC.member (c, #codeword res)
          val posOk = (#errorPositions res = expectedPos)
          val errSumOk =
            Vector.tabulate (AC.length c, fn i =>
              FF.add (ff, Vector.sub (#codeword res, i), Vector.sub (#error res, i))) = recv
          val locOk =
            if List.null expectedPos then
              not (Option.isSome (#locator res))
            else
              case #locator res of
                NONE => false
              | SOME locF =>
                  let
                    val pls = AC.places c
                  in
                    not (AFF.isZero (AC.funField c, locF)) andalso
                    List.all (fn idx =>
                      case PL.evaluateOpt (Vector.sub (pls, idx), locF) of
                        SOME r =>
                          (case PL.residueToBaseOpt (Vector.sub (pls, idx), r) of
                             SOME v => FF.isZero v
                           | NONE => false)
                      | NONE => false) expectedPos
                  end
        in
          Expect.that (label ^ "-cw", cwOk);
          Expect.that (label ^ "-member", memOk);
          Expect.that (label ^ "-positions", posOk);
          Expect.that (label ^ "-sum", errSumOk);
          Expect.that (label ^ "-locator-vanishes", locOk)
        end

  fun checkDuality (label : string, evalC : AC.t) : AC.t =
    let
      val diffC = AC.dualCode evalC
      val backC = AC.dualCode diffC
      val lcEval = AC.toLinCode evalC
      val lcDiff = AC.toLinCode diffC
      val lcBack = AC.toLinCode backC
    in
      Expect.that (label ^ "-eval-is-EvalCode", AC.kindOf evalC = AC.EvalCode);
      Expect.that (label ^ "-diff-is-DiffCode", AC.kindOf diffC = AC.DiffCode);
      Expect.that (label ^ "-CL-perp-eq-COmega", LC.equal (LC.dual lcEval, lcDiff));
      Expect.that (label ^ "-COmega-perp-eq-CL", LC.equal (LC.dual lcDiff, lcEval));
      Expect.that (label ^ "-dual-dual-eq", LC.equal (lcEval, lcBack));
      Expect.eq Int.toString (label ^ "-dim-sum", AC.length evalC,
        fn () => AC.dimension evalC + AC.dimension diffC);
      diffC
    end

  fun checkExactMinDist (label : string, c : AC.t, expectedD : int) : unit =
    case LC.minimumWeight CB.default (AC.toLinCode c) of
      MathError.Decided {distance, ...} =>
        (Expect.eq Int.toString (label ^ "-exact-d", expectedD, fn () => distance);
         Expect.that (label ^ "-dStar-le-d", AC.designedMinimumDistance c <= distance))
    | MathError.Undetermined _ =>
        Expect.fail (label ^ ": minimumWeight undetermined")

  (* ---- 1. Rational g = 0 AG codes = Generalized Reed-Solomon MDS codes ---- *)
  fun testRationalGrs () =
    let
      val f7 = FF.init (z 7, 1)
      val pts = allFieldElems f7
      val mults = Vector.fromList (List.map (fn k => FF.ofInt (f7, z k)) [1, 2, 3, 5, 4, 6, 2])
      val ones = Vector.tabulate (7, fn _ => FF.one f7)

      (* Standard RS [7, 3, 5] without multipliers *)
      val agRs3 = AC.rationalAgCode {field = f7, evalPoints = pts, multipliers = NONE, dimension = 3}
      val grs3 = LC.generalizedReedSolomon (f7, {evalPoints = pts, multipliers = ones, dimension = 3})

      (* Generalized RS [7, 3, 5] with nontrivial multipliers *)
      val agGrs3 = AC.rationalAgCode {field = f7, evalPoints = pts, multipliers = SOME mults, dimension = 3}
      val grs3m = LC.generalizedReedSolomon (f7, {evalPoints = pts, multipliers = mults, dimension = 3})

      (* Generalized RS [7, 4, 4] *)
      val agGrs4 = AC.rationalAgCode {field = f7, evalPoints = pts, multipliers = SOME mults, dimension = 4}
      val grs4m = LC.generalizedReedSolomon (f7, {evalPoints = pts, multipliers = mults, dimension = 4})

      (* Boundary dimensions k = 0 and k = n *)
      val agZero = AC.rationalAgCode {field = f7, evalPoints = pts, multipliers = NONE, dimension = 0}
      val agUniv = AC.rationalAgCode {field = f7, evalPoints = pts, multipliers = SOME mults, dimension = 7}

      val diffRs3 = checkDuality ("rat-rs3", agRs3)
      val diffGrs3 = checkDuality ("rat-grs3", agGrs3)
      val _ = checkDuality ("rat-grs4", agGrs4)
      val _ = checkDuality ("rat-zero", agZero)
      val _ = checkDuality ("rat-univ", agUniv)

      (* Decoding tests for g = 0: full unique-decoding radius floor((d* - 1) / 2) *)
      val rng0 = Random.fromSeed (Word64.fromInt 16601)
      fun runDecodeTrials (label, code, weights, gen) =
        List.foldl (fn (w, gCur) =>
          let
            val (cw, g1) = randCodeword (code, gCur)
            val (recv, pos, g2) = injectErrors (code, cw, w, g1)
            val () = checkDecodeExact (label ^ "-w" ^ Int.toString w, code, cw, recv, pos)
          in
            g2
          end) gen weights
      val rng1 = runDecodeTrials ("rat-rs3-eval", agRs3, [0, 1, 2, 2], rng0)
      val (cwDecTest, rng1b) = randCodeword (agGrs3, rng1)
      val (recvDecTest, _, rng1c) = injectErrors (agGrs3, cwDecTest, 2, rng1b)
      val () = Expect.that ("rat-grs3-decode-direct", AC.decode (agGrs3, recvDecTest) = SOME cwDecTest)
      val rng2 = runDecodeTrials ("rat-grs3-eval", agGrs3, [0, 1, 2, 2], rng1c)
      val rng3 = runDecodeTrials ("rat-grs3-diff", diffGrs3, [0, 1], rng2)
      val _ = runDecodeTrials ("rat-rs3-diff", diffRs3, [0, 1], rng3)
    in
      Expect.eq Int.toString ("rat-rs3-genus", 0, fn () => AC.genus agRs3);
      Expect.eq Int.toString ("rat-rs3-n", 7, fn () => AC.length agRs3);
      Expect.eq Int.toString ("rat-rs3-k", 3, fn () => AC.dimension agRs3);
      Expect.eq Int.toString ("rat-rs3-dStar", 5, fn () => AC.designedMinimumDistance agRs3);
      Expect.eq Int.toString ("rat-rs3-t", 2, fn () => AC.decodingRadius agRs3);
      Expect.that ("rat-rs3-eq-grs", LC.equal (AC.toLinCode agRs3, grs3));
      Expect.that ("rat-grs3-eq-grs", LC.equal (AC.toLinCode agGrs3, grs3m));
      Expect.that ("rat-grs4-eq-grs", LC.equal (AC.toLinCode agGrs4, grs4m));
      checkExactMinDist ("rat-rs3", agRs3, 5);
      checkExactMinDist ("rat-grs3", agGrs3, 5);
      checkExactMinDist ("rat-grs4", agGrs4, 4);
      (* MDS check: k + d = n + 1 *)
      Expect.eq Int.toString ("rat-grs3-mds", 8, fn () => AC.dimension agGrs3 + 5);
      Expect.eq Int.toString ("rat-grs4-mds", 8, fn () => AC.dimension agGrs4 + 4);
      (* Dual of [7, 3, 5] GRS is [7, 4, 4] MDS *)
      Expect.eq Int.toString ("rat-diffGrs3-k", 4, fn () => AC.dimension diffGrs3);
      Expect.eq Int.toString ("rat-diffGrs3-dStar", 4, fn () => AC.designedMinimumDistance diffGrs3);
      checkExactMinDist ("rat-diffGrs3", diffGrs3, 4);
      (* Boundary codes *)
      Expect.eq Int.toString ("rat-zero-k", 0, fn () => AC.dimension agZero);
      Expect.eq Int.toString ("rat-zero-dStar", 0, fn () => AC.designedMinimumDistance agZero);
      Expect.eq Int.toString ("rat-univ-k", 7, fn () => AC.dimension agUniv);
      Expect.eq Int.toString ("rat-univ-dStar", 1, fn () => AC.designedMinimumDistance agUniv)
    end

  (* ---- 2. Elliptic curve y^2 = x^3 + x + 1 / F_5 (n = 8, g = 1) + char 2 + general divisors ---- *)
  fun testEllipticCodes () =
    let
      val f5 = FF.init (z 5, 1)
      val one5 = FF.one f5
      fun ellM m = AC.ellipticShortCode {field = f5, a = one5, b = one5, m = m}
      val eNeg1 = ellM (~1)
      val e0 = ellM 0
      val e1 = ellM 1
      val e2 = ellM 2
      val e3 = ellM 3
      val e4 = ellM 4
      val e5 = ellM 5
      val e6 = ellM 6
      val e7 = ellM 7
      val e8 = ellM 8
      val e9 = ellM 9

      val d0 = checkDuality ("ellF5-m0", e0)
      val _ = checkDuality ("ellF5-m-1", eNeg1)
      val _ = checkDuality ("ellF5-m1", e1)
      val _ = checkDuality ("ellF5-m2", e2)
      val d3 = checkDuality ("ellF5-m3", e3)
      val d4 = checkDuality ("ellF5-m4", e4)
      val _ = checkDuality ("ellF5-m5", e5)
      val d6 = checkDuality ("ellF5-m6", e6)
      val _ = checkDuality ("ellF5-m7", e7)
      val _ = checkDuality ("ellF5-m8", e8)
      val _ = checkDuality ("ellF5-m9", e9)
      val _ = d0

      (* Verify MDS or near-MDS minimum distance: n - k <= d <= n - k + 1 *)
      fun checkNearMds (label, c) =
        let
          val n = AC.length c
          val k = AC.dimension c
          val dStar = AC.designedMinimumDistance c
        in
          case LC.minimumWeight CB.default (AC.toLinCode c) of
            MathError.Decided {distance, ...} =>
              (Expect.that (label ^ "-dStar-le-d", dStar <= distance);
               Expect.that (label ^ "-near-mds", distance >= n - k andalso distance <= n - k + 1))
          | MathError.Undetermined _ => Expect.fail (label ^ ": minWeight undetermined")
        end

      (* Direct verification of evalFunction & residueDifferential on basis elements *)
      val rrE3 = RR.basis (AC.divisor e3)
      val () = Vector.app (fn f =>
        Expect.that ("ellF5-evalFunction-member", AC.member (e3, AC.evalFunction (e3, f)))) rrE3
      val dsE3 = RR.differentialSpace (DV.sub (AC.divisor e3, AC.supportDivisor e3))
      val () = Vector.app (fn w =>
        Expect.that ("ellF5-resDiff-member", AC.member (d3, AC.residueDifferential (d3, w)))) (#basis dsE3)

      (* Decoding on elliptic EvalCode and DiffCode *)
      val rng0 = Random.fromSeed (Word64.fromInt 16602)
      fun testDec (label, code, w, g) =
        let
          val (cw, g1) = randCodeword (code, g)
          val (recv, pos, g2) = injectErrors (code, cw, w, g1)
          val () = checkDecodeExact (label, code, cw, recv, pos)
        in
          g2
        end
      val rng1 = testDec ("ellF5-e2-w1", e2, 1, rng0)
      val rng2 = testDec ("ellF5-e2-w2", e2, 2, rng1)
      val rng3 = testDec ("ellF5-e3-w1", e3, 1, rng2)
      val rng4 = testDec ("ellF5-e4-w1", e4, 1, rng3)
      val rng5 = testDec ("ellF5-d6-w1", d6, 1, rng4)
      val rng6 = testDec ("ellF5-d6-w2", d6, 2, rng5)

      (* General non-one-point elliptic AG code with P_oo INSIDE support D and G = 2*Q1 + Q2! *)
      val fldE = AC.funField e3
      val allRatE = PL.rationalPlaces fldE
      val pInfE = hd (PL.infinitePlaces fldE)
      val affE = List.filter PL.isFinite allRatE
      val q1 = List.nth (affE, 0)
      val q2 = List.nth (affE, 1)
      val supportWithInf = Vector.fromList (pInfE :: List.drop (affE, 2))
      val gMulti = DV.add (DV.scale (2, DV.fromPlace q1), DV.fromPlace q2)
      val eGen = AC.evalCode {field = f5, places = supportWithInf, divisor = gMulti}
      val dGen = checkDuality ("ellF5-inf-in-D-multiG", eGen)
      val _ = testDec ("ellF5-inf-in-D-w1", eGen, 1, rng6)
      val _ = dGen

      (* Characteristic 2 long Weierstrass curve y^2 + y = x^3 / F_4 *)
      val f4 = FF.init (z2, 2)
      val z4 = FF.zero f4
      val o4 = FF.one f4
      val ellChar2 = AC.ellipticCode {
        field = f4, a1 = z4, a2 = z4, a3 = o4, a4 = z4, a6 = z4, m = 4
      }
      val herm2m4 = AC.hermitianCode (2, 4)
    in
      Expect.eq Int.toString ("ellF5-genus", 1, fn () => AC.genus e3);
      Expect.eq Int.toString ("ellF5-n", 8, fn () => AC.length e3);
      Expect.eq Int.toString ("ellF5-m-1-k", 0, fn () => AC.dimension eNeg1);
      Expect.eq Int.toString ("ellF5-m0-k", 1, fn () => AC.dimension e0);
      Expect.eq Int.toString ("ellF5-m1-k", 1, fn () => AC.dimension e1);
      Expect.eq Int.toString ("ellF5-m2-k", 2, fn () => AC.dimension e2);
      Expect.eq Int.toString ("ellF5-m3-k", 3, fn () => AC.dimension e3);
      Expect.eq Int.toString ("ellF5-m4-k", 4, fn () => AC.dimension e4);
      Expect.eq Int.toString ("ellF5-m5-k", 5, fn () => AC.dimension e5);
      Expect.eq Int.toString ("ellF5-m6-k", 6, fn () => AC.dimension e6);
      Expect.eq Int.toString ("ellF5-m7-k", 7, fn () => AC.dimension e7);
      Expect.eq Int.toString ("ellF5-m9-k", 8, fn () => AC.dimension e9);
      Expect.eq Int.toString ("ellF5-e2-dStar", 6, fn () => AC.designedMinimumDistance e2);
      Expect.eq Int.toString ("ellF5-e2-t", 2, fn () => AC.decodingRadius e2);
      Expect.eq Int.toString ("ellF5-e3-dStar", 5, fn () => AC.designedMinimumDistance e3);
      Expect.eq Int.toString ("ellF5-d4-dStar", 4, fn () => AC.designedMinimumDistance d4);
      Expect.eq Int.toString ("ellF5-d6-dStar", 6, fn () => AC.designedMinimumDistance d6);
      Expect.eq Int.toString ("ellF5-d6-t", 2, fn () => AC.decodingRadius d6);
      checkNearMds ("ellF5-e2", e2);
      checkNearMds ("ellF5-e3", e3);
      checkNearMds ("ellF5-e4", e4);
      checkNearMds ("ellF5-e5", e5);
      checkNearMds ("ellF5-e6", e6);
      Expect.eq Int.toString ("ellF5-multiG-n", 7, fn () => AC.length eGen);
      Expect.eq Int.toString ("ellF5-multiG-k", 3, fn () => AC.dimension eGen);
      Expect.eq Int.toString ("ellF5-multiG-dStar", 4, fn () => AC.designedMinimumDistance eGen);
      (* Char 2 elliptic y^2 + y = x^3 over F_4 is identical to Hermitian q = 2! *)
      Expect.that ("ellChar2-eq-herm2m4",
        LC.equal (AC.toLinCode ellChar2, AC.toLinCode herm2m4))
    end

  (* ---- 3. Hermitian AG codes for q = 2 (n = 8, g = 1) ---- *)
  fun testHermitianQ2 () =
    let
      val h2m3 = AC.hermitianCode (2, 3)
      val h2m4 = AC.hermitianCode (2, 4)
      val h2m3Dual = AC.hermitianDualCode (2, 3)
      val h2m4Dual = AC.hermitianDualCode (2, 4)

      val d3 = checkDuality ("herm2-m3", h2m3)
      val d4 = checkDuality ("herm2-m4", h2m4)

      (* Decode every single-error position on [8, 3, 5] and [8, 4, 4] *)
      val rng0 = Random.fromSeed (Word64.fromInt 16603)
      val (cw3, rng1) = randCodeword (h2m3, rng0)
      val (cw4, _) = randCodeword (h2m4, rng1)
      val f4 = AC.field h2m3
      val gen4 = FF.gen f4
      fun testAllSingle (label, c, cw) =
        let
          fun go i =
            if i >= 8 then ()
            else
              let
                val recv = Vector.tabulate (8, fn j =>
                  if j = i then FF.add (f4, Vector.sub (cw, j), gen4) else Vector.sub (cw, j))
              in
                checkDecodeExact (label ^ "-pos" ^ Int.toString i, c, cw, recv, [i]);
                go (i + 1)
              end
        in
          go 0
        end
    in
      Expect.eq Int.toString ("herm2-genus", 1, fn () => AC.genus h2m3);
      Expect.eq Int.toString ("herm2-m3-n", 8, fn () => AC.length h2m3);
      Expect.eq Int.toString ("herm2-m3-k", 3, fn () => AC.dimension h2m3);
      Expect.eq Int.toString ("herm2-m3-dStar", 5, fn () => AC.designedMinimumDistance h2m3);
      Expect.eq Int.toString ("herm2-m3-t", 1, fn () => AC.decodingRadius h2m3);
      checkExactMinDist ("herm2-m3", h2m3, 5);
      Expect.that ("herm2-m3-dual-fn", LC.equal (AC.toLinCode d3, AC.toLinCode h2m3Dual));
      checkExactMinDist ("herm2-m3-dual", h2m3Dual, 3);

      (* Self-dual [8, 4, 4] over F_4! *)
      Expect.eq Int.toString ("herm2-m4-n", 8, fn () => AC.length h2m4);
      Expect.eq Int.toString ("herm2-m4-k", 4, fn () => AC.dimension h2m4);
      Expect.eq Int.toString ("herm2-m4-dStar", 4, fn () => AC.designedMinimumDistance h2m4);
      Expect.eq Int.toString ("herm2-m4-t", 1, fn () => AC.decodingRadius h2m4);
      checkExactMinDist ("herm2-m4", h2m4, 4);
      Expect.that ("herm2-m4-self-dual", LC.isSelfDual (AC.toLinCode h2m4));
      Expect.that ("herm2-m4-eq-dualCode", LC.equal (AC.toLinCode h2m4, AC.toLinCode d4));
      Expect.that ("herm2-m4-eq-hermDual", LC.equal (AC.toLinCode h2m4, AC.toLinCode h2m4Dual));

      testAllSingle ("herm2-m3", h2m3, cw3);
      testAllSingle ("herm2-m4", h2m4, cw4)
    end

  (* ---- 4. Hermitian AG codes for q = 3 (n = 27, g = 3): exact duality & multi-error decoding ---- *)
  fun testHermitianQ3 () =
    let
      val h3m6 = AC.hermitianCode (3, 6)
      val h3m9 = AC.hermitianCode (3, 9)
      val h3m12 = AC.hermitianCode (3, 12)
      val h3m19 = AC.hermitianCode (3, 19)
      val h3m22 = AC.hermitianCode (3, 22)
      val h3m25 = AC.hermitianCode (3, 25)

      (* Exact Residue Theorem duality C_L(D, m P_oo)^perp = C_Omega(D, m P_oo) *)
      val d3m6 = checkDuality ("herm3-m6", h3m6)
      val d3m9 = checkDuality ("herm3-m9", h3m9)
      val d3m12 = checkDuality ("herm3-m12", h3m12)

      (* Exact Hermitian duality theorem: C_Omega(D, m P_oo) = C_L(D, (31 - m) P_oo) *)
      val () = Expect.that ("herm3-m6-dual-eq-m25", LC.equal (AC.toLinCode d3m6, AC.toLinCode h3m25))
      val () = Expect.that ("herm3-m9-dual-eq-m22", LC.equal (AC.toLinCode d3m9, AC.toLinCode h3m22))
      val () = Expect.that ("herm3-m12-dual-eq-m19", LC.equal (AC.toLinCode d3m12, AC.toLinCode h3m19))

      (* Exact minimum distance for [27, 4, 21] (only 9^4 = 6561 codewords -> exact!) *)
      val () = checkExactMinDist ("herm3-m6", h3m6, 21)

      (* Verify designed distances and Riemann-Roch dimensions *)
      val () = (
        Expect.eq Int.toString ("herm3-genus", 3, fn () => AC.genus h3m6);
        Expect.eq Int.toString ("herm3-m6-n", 27, fn () => AC.length h3m6);
        Expect.eq Int.toString ("herm3-m6-k", 4, fn () => AC.dimension h3m6);
        Expect.eq Int.toString ("herm3-m6-dStar", 21, fn () => AC.designedMinimumDistance h3m6);
        Expect.eq Int.toString ("herm3-m6-t", 8, fn () => AC.decodingRadius h3m6);

        Expect.eq Int.toString ("herm3-m9-n", 27, fn () => AC.length h3m9);
        Expect.eq Int.toString ("herm3-m9-k", 7, fn () => AC.dimension h3m9);
        Expect.eq Int.toString ("herm3-m9-dStar", 18, fn () => AC.designedMinimumDistance h3m9);
        Expect.eq Int.toString ("herm3-m9-t", 7, fn () => AC.decodingRadius h3m9);

        Expect.eq Int.toString ("herm3-m12-n", 27, fn () => AC.length h3m12);
        Expect.eq Int.toString ("herm3-m12-k", 10, fn () => AC.dimension h3m12);
        Expect.eq Int.toString ("herm3-m12-dStar", 15, fn () => AC.designedMinimumDistance h3m12);
        Expect.eq Int.toString ("herm3-m12-t", 5, fn () => AC.decodingRadius h3m12);

        Expect.eq Int.toString ("herm3-d12-k", 17, fn () => AC.dimension d3m12);
        Expect.eq Int.toString ("herm3-d12-dStar", 8, fn () => AC.designedMinimumDistance d3m12);
        Expect.eq Int.toString ("herm3-d12-t", 2, fn () => AC.decodingRadius d3m12)
      )

      (* Skorobogatov-Vladut decoding across multi-error patterns up to floor((d* - 1 - g)/2) *)
      val rng0 = Random.fromSeed (Word64.fromInt 16609)
      fun runSuite (label, code, weights, gStart) =
        let
          fun loop ([], _, g) = g
            | loop (w :: ws, idx, g) =
                let
                  val (cw, g1) = randCodeword (code, g)
                  val (recv, pos, g2) = injectErrors (code, cw, w, g1)
                  val tag = label ^ "-t" ^ Int.toString idx ^ "-w" ^ Int.toString w
                  val () = checkDecodeExact (tag, code, cw, recv, pos)
                in
                  loop (ws, idx + 1, g2)
                end
        in
          loop (weights, 0, gStart)
        end

      (* m = 6: t = 8 errors! Test weights 0, 1, 2, 4, 6, 7, 8, 8, 8 *)
      val rng1 = runSuite ("herm3-m6", h3m6, [0, 1, 2, 4, 6, 7, 8, 8, 8], rng0)
      (* m = 9: t = 7 errors! Test weights 0, 1, 3, 5, 7, 7, 7 *)
      val rng2 = runSuite ("herm3-m9", h3m9, [0, 1, 3, 5, 7, 7, 7], rng1)
      (* m = 12: t = 5 errors! Test weights 0, 1, 2, 4, 5, 5, 5 *)
      val rng3 = runSuite ("herm3-m12", h3m12, [0, 1, 2, 4, 5, 5, 5], rng2)
      (* Dual differential code C_Omega(D, 12 P_oo): t = 2 errors! *)
      val rng4 = runSuite ("herm3-d12", d3m12, [0, 1, 2, 2, 2], rng3)
      (* Dual differential code C_Omega(D, 18 P_oo): d* = 14, t = 5 errors! *)
      val d3m18 = AC.hermitianDualCode (3, 18)
      val rng5 = runSuite ("herm3-d18", d3m18, [0, 1, 3, 5, 5], rng4)

      (* Explicit decodeWithDivisor test using F = 8 * P_oo on h3m12 *)
      val (cwExp, rng6) = randCodeword (h3m12, rng5)
      val (recvExp, posExp, rng7) = injectErrors (h3m12, cwExp, 5, rng6)
      val pInf3 = hd (PL.infinitePlaces (AC.funField h3m12))
      val aux8 = DV.scale (8, DV.fromPlace pInf3)
      val resExp = AC.decodeWithDivisor (h3m12, aux8, recvExp)
      val () = Expect.that ("herm3-m12-decode-direct", AC.decode (h3m12, recvExp) = SOME cwExp)
      (* Uncorrectable heavy error beyond unique decoding radius must not return wrong codeword *)
      val (recvTooMany, _, _) = injectErrors (h3m12, cwExp, 12, rng7)
      val () =
        case AC.decode (h3m12, recvTooMany) of
          NONE => ()
        | SOME cOut =>
            Expect.that ("herm3-m12-too-many-if-some-is-valid",
              AC.member (h3m12, cOut) andalso
              LC.hammingDistance (recvTooMany, cOut) <= (AC.designedMinimumDistance h3m12 - 1) div 2)
    in
      Expect.eq Int.toString ("herm3-d18-dStar", 14, fn () => AC.designedMinimumDistance d3m18);
      Expect.eq Int.toString ("herm3-d18-t", 5, fn () => AC.decodingRadius d3m18);
      case resExp of
        SOME r =>
          (Expect.that ("herm3-explicit-aux-cw", #codeword r = cwExp);
           Expect.that ("herm3-explicit-aux-pos", #errorPositions r = posExp);
           Expect.that ("herm3-explicit-aux-div",
             case #auxDivisor r of
               SOME df => DV.equal (df, aux8)
             | NONE => false))
      | NONE => Expect.fail "herm3-explicit-aux returned NONE"
    end

  (* ---- 5. Hermitian AG code for q = 4 (n = 64, g = 6, over F_16) inside 16 MiB heap ---- *)
  fun testHermitianQ4 () =
    let
      val h4m15 = AC.hermitianCode (4, 15)
      val rng0 = Random.fromSeed (Word64.fromInt 16616)
      val (cw, rng1) = randCodeword (h4m15, rng0)
      val (recv10, pos10, rng2) = injectErrors (h4m15, cw, 10, rng1)
      val (recv21, pos21, _) = injectErrors (h4m15, cw, 21, rng2)
    in
      Expect.eq Int.toString ("herm4-genus", 6, fn () => AC.genus h4m15);
      Expect.eq Int.toString ("herm4-n", 64, fn () => AC.length h4m15);
      Expect.eq Int.toString ("herm4-k", 10, fn () => AC.dimension h4m15);
      Expect.eq Int.toString ("herm4-dStar", 49, fn () => AC.designedMinimumDistance h4m15);
      Expect.eq Int.toString ("herm4-t", 21, fn () => AC.decodingRadius h4m15);
      checkDecodeExact ("herm4-m15-w10", h4m15, cw, recv10, pos10);
      checkDecodeExact ("herm4-m15-w21", h4m15, cw, recv21, pos21)
    end

  (* ---- 6. Validation, boundary, and error handling ---- *)
  fun testValidationAndErrors () =
    let
      val f5 = FF.init (z 5, 1)
      val f7 = FF.init (z 7, 1)
      val one5 = FF.one f5
      val zero5 = FF.zero f5
      val e3 = AC.ellipticShortCode {field = f5, a = one5, b = one5, m = 3}
      val fldE = AC.funField e3
      val plsE = AC.places e3
      val gE = AC.divisor e3
      val p0 = Vector.sub (plsE, 0)
      val pDeg2 = hd (PL.placesAboveLinear (fldE, one5))
    in
      (* Empty places *)
      expectMathError ("empty-places", MathError.Domain,
        fn () => AC.evalCode {field = f5, places = Vector.fromList [], divisor = gE});
      (* Duplicate places *)
      expectMathError ("dup-places", MathError.Domain,
        fn () => AC.evalCode {field = f5, places = Vector.fromList [p0, p0], divisor = gE});
      (* Non-disjoint support D and G *)
      expectMathError ("non-disjoint-D-G", MathError.Domain,
        fn () => AC.evalCode {field = f5, places = plsE, divisor = DV.fromPlace p0});
      (* Higher-degree place in D *)
      Expect.eq Int.toString ("pDeg2-is-deg2", 2, fn () => PL.degreeOverBase pDeg2);
      expectMathError ("higher-deg-place", MathError.Domain,
        fn () => AC.evalCode {field = f5, places = Vector.fromList [pDeg2], divisor = gE});
      (* Field mismatch *)
      expectMathError ("field-mismatch", MathError.RingMismatch,
        fn () => AC.evalCode {field = f7, places = plsE, divisor = gE});
      (* Hermitian non-prime-power & oversized *)
      expectMathError ("herm-q1", MathError.Domain, fn () => AC.hermitianCode (1, 2));
      expectMathError ("herm-q6", MathError.Domain, fn () => AC.hermitianCode (6, 2));
      expectMathError ("herm-budget", MathError.Budget, fn () => AC.hermitianCode (101, 2));
      (* Singular elliptic curve y^2 = x^3 *)
      expectMathError ("ell-singular", MathError.Singular,
        fn () => AC.ellipticShortCode {field = f5, a = zero5, b = zero5, m = 3});
      (* Rational AG invalid inputs *)
      expectMathError ("rat-dup-pts", MathError.Domain,
        fn () => AC.rationalAgCode {
          field = f5, evalPoints = Vector.fromList [one5, one5],
          multipliers = NONE, dimension = 1
        });
      expectMathError ("rat-zero-mult", MathError.Domain,
        fn () => AC.rationalAgCode {
          field = f5, evalPoints = Vector.fromList [zero5, one5],
          multipliers = SOME (Vector.fromList [one5, zero5]), dimension = 1
        });
      expectMathError ("rat-bad-dim", MathError.Domain,
        fn () => AC.rationalAgCode {
          field = f5, evalPoints = Vector.fromList [zero5, one5],
          multipliers = NONE, dimension = 3
        });
      (* Decode wrong length and non-disjoint auxiliary divisor *)
      expectMathError ("decode-bad-len", MathError.DimensionMismatch,
        fn () => AC.decode (e3, Vector.fromList [zero5]));
      expectMathError ("decode-aux-overlap", MathError.Domain,
        fn () => AC.decodeWithDivisor (e3, DV.fromPlace p0, Vector.tabulate (8, fn _ => zero5)));
      (* evalFunction at a pole raises DivByZero *)
      expectMathError ("evalFunction-pole", MathError.DivByZero,
        fn () => AC.evalFunction (e3, AFF.inv (fldE, PL.uniformizer p0)));
      (* Code with decodingRadius = 0 returns NONE on non-codeword, SOME on codeword *)
      let
        val e6 = AC.ellipticShortCode {field = f5, a = one5, b = one5, m = 6}
        val cw6 = AC.encode (e6, Vector.tabulate (AC.dimension e6, fn _ => one5))
        val bad6 = Vector.tabulate (8, fn i =>
          if i = 0 then FF.add (f5, Vector.sub (cw6, 0), one5) else Vector.sub (cw6, i))
      in
        Expect.eq Int.toString ("e6-decodingRadius-0", 0, fn () => AC.decodingRadius e6);
        Expect.that ("e6-decode-zero-err", AC.decode (e6, cw6) = SOME cw6);
        Expect.that ("e6-decode-non-cw-none", not (Option.isSome (AC.decode (e6, bad6))))
      end
    end

  val tests =
    Test.describe "math/code/ag_code"
      [Test.it "rational-g0-grs-mds" testRationalGrs,
       Test.it "elliptic-char5-char2-general" testEllipticCodes,
       Test.it "hermitian-q2-self-dual" testHermitianQ2,
       Test.it "hermitian-q3-duality-sv-decode" testHermitianQ3,
       Test.it "hermitian-q4-64-16mib" testHermitianQ4,
       Test.it "validation-and-errors" testValidationAndErrors]
end

structure AgCodeTestMain =
  Main (struct val name = "math/code/ag_code" val tests = AgCodeTest.tests end)
val () = AgCodeTestMain.main ()
