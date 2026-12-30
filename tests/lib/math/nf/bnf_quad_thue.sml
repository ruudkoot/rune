(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/realinf math/nf *)
(* M17 black-box acceptance tests for lib/math/nf Part 3: Bnf, QuadField, Thue. *)

structure BnfQuadThueTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun vecToList (v : 'a vector) : 'a list =
    List.tabulate (Vector.length v, fn i => Vector.sub (v, i))

  fun intPoly (cs : int list) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.fromList (List.map z cs))

  fun ratPolyInt (cs : int list) : RatPoly.t =
    RatPoly.fromCoeffs (Vector.fromList (List.map R.fromInt cs))

  fun algInt (k : Nf.t, cs : int list) : Nf.elt =
    Nf.algToBasis (k, ratPolyInt cs)

  fun isIntegralElt (x : Nf.elt) : bool =
    List.all (fn c => R.den c = z 1) (vecToList (Nf.toCoords x))

  fun mathErrorKindStr (k : MathError.kind) : string =
    case k of
      MathError.Domain => "Domain"
    | MathError.DivByZero => "DivByZero"
    | MathError.Singular => "Singular"
    | MathError.NotPrime => "NotPrime"
    | MathError.NotIrreducible => "NotIrreducible"
    | MathError.DimensionMismatch => "DimensionMismatch"
    | MathError.RingMismatch => "RingMismatch"
    | MathError.Precision => "Precision"
    | MathError.Budget => "Budget"
    | MathError.DataMissing => "DataMissing"
    | MathError.Unsupported => "Unsupported"

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": expected " ^ mathErrorKindStr expected ^
        ", got " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun expectAnyMathError (label : string, kinds : MathError.kind list, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if List.exists (fn k => k = kind) kinds then Expect.that (label, true)
      else Expect.that (label ^ ": unexpected " ^ mathErrorKindStr kind ^ " (" ^ msg ^ ")", false)

  fun evalHomog (poly : IntPoly.t, x : IntInf.int, y : IntInf.int) : IntInf.int =
    let
      val d = IntPoly.degree poly
      fun go (i : int, yPow : IntInf.int, xPow : IntInf.int vector, acc : IntInf.int) : IntInf.int =
        if i < 0 then acc
        else
          let
            val ci = IntPoly.coeff (poly, i)
            val term = IntInf.* (ci, IntInf.* (Vector.sub (xPow, i), yPow))
          in
            go (i - 1, IntInf.* (yPow, y), xPow, IntInf.+ (acc, term))
          end
      val xPows =
        let
          val arr = Array.array (d + 1, z 1)
          fun fill i =
            if i > d then Array.vector arr
            else (Array.update (arr, i, IntInf.* (Array.sub (arr, i - 1), x)); fill (i + 1))
        in
          fill 1
        end
    in
      go (d, z 1, xPows, z 0)
    end

  fun sortPairs (ps : (IntInf.int * IntInf.int) list) : (IntInf.int * IntInf.int) list =
    let
      fun cmp ((x1, y1), (x2, y2)) =
        case IntInf.compare (x1, x2) of
          EQUAL => IntInf.compare (y1, y2)
        | ord => ord
      fun insert (p, []) = [p]
        | insert (p, x :: xs) =
            if cmp (p, x) <> GREATER then p :: x :: xs
            else x :: insert (p, xs)
    in
      List.foldl insert [] ps
    end

  fun pairListToString (ps : (IntInf.int * IntInf.int) list) : string =
    "[" ^ String.concatWith ", "
      (List.map (fn (x, y) => "(" ^ IntInf.toString x ^ ", " ^ IntInf.toString y ^ ")") ps) ^ "]"

  (* Compute regulator independently from fundUnits via |det(c_i * log |sigma_i(u_j)|)| *)
  fun computeRegFromUnits (prec : int, k : Nf.t, fus : Nf.elt list) : RB.t =
    let
      val (r1, r2) = Nf.sign k
      val r = r1 + r2 - 1
    in
      if r <= 0 then RB.one
      else
        let
          val wp = Int.max (prec + 64, 192)
          val rows = List.tabulate (r, fn i =>
            let val wt = if i < r1 then RB.one else RB.fromInt 2 in
              List.map (fn u =>
                let
                  val embs = Nf.eltEmbed wp (k, u)
                  val absEmb = CB.abs wp (Vector.sub (embs, i))
                in
                  RB.mul wp (wt, RealElem.ln wp absEmb)
                end) fus
            end)
          val mat = BallLinAlg.realMat rows
        in
          RB.abs (BallLinAlg.realDet wp mat)
        end
    end

  fun ballApproxEq (label : string, prec : int, expected : RB.t, got : RB.t) : unit =
    let
      val diff = RB.abs (RB.sub prec (expected, got))
      val tol = RB.fromBigFloat (BigFloat.mul2Exp (BigFloat.one, z ~40))
    in
      Expect.that (label ^ "-finite", RB.isFinite got);
      Expect.that (label ^ "-tight-rad",
        Mag.compare (RB.rad got, Mag.from2Exp (z ~45)) <> GREATER);
      Expect.that (label ^ "-matches-ref (got=" ^ RB.toBallString (18, got) ^
        ", exp=" ^ RB.toBallString (18, expected) ^ ")",
        RB.overlaps (expected, got) orelse RB.provablyLt (diff, tol))
    end

  (* ---- Canonical field polynomials ---- *)
  val pM23 = intPoly [23, 0, 1]                   (* x^2 + 23, d=-23, h=3 *)
  val pM47 = intPoly [47, 0, 1]                   (* x^2 + 47, d=-47, h=5 *)
  val pM199 = intPoly [199, 0, 1]                 (* x^2 + 199, d=-199, h=9 *)
  val p40 = intPoly [~10, 0, 1]                   (* x^2 - 10, d=40, h=2 *)
  val p229 = intPoly [~229, 0, 1]                 (* x^2 - 229, d=229, h=3 *)
  val p145 = intPoly [~145, 0, 1]                 (* x^2 - 145, d=145, h=4 *)
  val p79 = intPoly [~79, 0, 1]                   (* x^2 - 79, d=316, h=3 *)
  val pCbrt2 = intPoly [~2, 0, 0, 1]              (* x^3 - 2, d=-108, h=1 *)
  val pCub81 = intPoly [~1, ~3, 0, 1]             (* x^3 - 3x - 1, d=81, h=1 *)
  val pCubP11 = intPoly [11, 0, 0, 1]             (* x^3 + 11, d=-3267, h=2 *)
  val pCubM19 = intPoly [~19, 0, 0, 1]            (* x^3 - 19, d=-1083, h=3 *)
  val pZ8 = intPoly [1, 0, 0, 0, 1]               (* x^4 + 1, d=256, h=1, w=8 *)
  val pQ23 = intPoly [1, 0, ~4, 0, 1]             (* x^4 - 4x^2 + 1, d=2304, h=1, narrow=[2] *)
  val pQ4p23 = intPoly [23, 0, 0, 0, 1]           (* x^4 + 23, d=48668, h=3 *)
  val pZ18 = intPoly [1, 0, 0, ~1, 0, 0, 1]       (* x^6 - x^3 + 1, d=-19683, h=1, w=18 *)
  val pPhi7 = intPoly [1, 1, 1, 1, 1, 1, 1]       (* Phi_7, d=-16807, h=1, w=14 *)

  val bnfCache : (IntPoly.t * Bnf.t) list ref = ref []

  fun putCertifiedBnf (pol : IntPoly.t, b : Bnf.t) : unit =
    let
      val rest = List.filter (fn (p, _) => p <> pol) (!bnfCache)
    in
      bnfCache := (pol, b) :: rest
    end

  fun getCertifiedBnf (pol : IntPoly.t) : Bnf.t =
    case List.find (fn (p, _) => p = pol) (!bnfCache) of
      SOME (_, b) => b
    | NONE =>
        let
          val b = Bnf.certify (Bnf.init {poly = pol, prec = 128, tech = NONE})
          val () = putCertifiedBnf (pol, b)
        in
          b
        end

  (* ---- 1. Bnf initialization, certification, class groups, regulators, units ---- *)
  fun testBnfFieldsAndCertify () =
    let
      val cases =
        [("Q(sqrt(-23))", pM23, ~23, (0, 1), [3], 2, "1.0"),
         ("Q(sqrt(-47))", pM47, ~47, (0, 1), [5], 2, "1.0"),
         ("Q(sqrt(-199))", pM199, ~199, (0, 1), [9], 2, "1.0"),
         ("Q(sqrt(40))", p40, 40, (2, 0), [2], 2, "1.8184464592320668234836989635607"),
         ("Q(sqrt(229))", p229, 229, (2, 0), [3], 2, "2.7124653051843439746808795106061"),
         ("Q(sqrt(145))", p145, 145, (2, 0), [4], 2, "3.1797854376998788269169715277695"),
         ("Q(sqrt(79))", p79, 316, (2, 0), [3], 2, "5.0751347504448098597876951184787"),
         ("Q(cbrt(2))", pCbrt2, ~108, (1, 1), [], 2, "1.3473773483293841009181878914457"),
         ("x^3-3x-1", pCub81, 81, (3, 0), [], 2, "0.8492874506461925286447620049374"),
         ("x^3+11", pCubP11, ~3267, (1, 1), [2], 2, "5.5872066260609077618554130205200"),
         ("x^3-19", pCubM19, ~1083, (1, 1), [3], 2, "2.6290729598739134067456765648223"),
         ("x^4+1", pZ8, 256, (0, 2), [], 8, "1.7627471740390860504652186499596"),
         ("x^4-4x^2+1", pQ23, 2304, (4, 0), [], 2, "2.6608985801903704689206836958928"),
         ("x^4+23", pQ4p23, 48668, (0, 2), [3], 2, "5.9216715753416436268313631874106"),
         ("x^6-x^3+1", pZ18, ~19683, (0, 3), [], 18, "3.3971498025847701145790480197498"),
         ("Phi_7", pPhi7, ~16807, (0, 3), [], 14, "2.1018187284902895533553041817933")]

      fun checkOne (tag, pol, expDisc, (expR1, expR2), expCycInt, expW, expRegStr) =
        let
          val b0 = Bnf.init {poly = pol, prec = 128, tech = NONE}
          val b = Bnf.certify b0
          val () = putCertifiedBnf (pol, b)
          val k = Bnf.nf b
          val {group = clGrp, gens = clGens} = Bnf.classGroup b
          val expCyc = List.map z expCycInt
          val expOrd = List.foldl IntInf.* (z 1) expCyc
          val (w, zeta) = Bnf.torsionUnit b
          val fus = Bnf.fundUnits b
          val expUnitRank = expR1 + expR2 - 1
          val reg = Bnf.regulator b
          val regFromFu = computeRegFromUnits (128, k, fus)
          val regPari = Option.valOf (RB.fromString 128 expRegStr)
        in
          Expect.that (tag ^ "-init-status-valid",
            Bnf.status b0 = MathError.AssumedGRH orelse Bnf.status b0 = MathError.Unconditional);
          Expect.that (tag ^ "-certify-unconditional",
            Bnf.status b = MathError.Unconditional);
          Expect.eq IntInf.toString (tag ^ "-disc", z expDisc, fn () => Nf.fieldDisc k);
          Expect.that (tag ^ "-sign", Nf.sign k = (expR1, expR2));
          Expect.eq IntInf.toString (tag ^ "-clgp-order", expOrd, fn () => AbelianGroup.order clGrp);
          Expect.that (tag ^ "-clgp-cyc", AbelianGroup.invariants clGrp = expCyc);
          Expect.eq Int.toString (tag ^ "-clgp-gens-len", List.length expCyc, fn () => List.length clGens);
          Expect.eq Int.toString (tag ^ "-tu-order", expW, fn () => w);
          Expect.that (tag ^ "-tu-integral", isIntegralElt zeta);
          Expect.that (tag ^ "-tu-pow-w=1", Nf.eltPow (k, zeta, z w) = Nf.one k);
          Expect.that (tag ^ "-tu-primitive",
            List.all (fn d => d = w orelse w mod d <> 0 orelse Nf.eltPow (k, zeta, z d) <> Nf.one k)
              (List.tabulate (w - 1, fn i => i + 1)));
          Expect.eq Int.toString (tag ^ "-fu-len", expUnitRank, fn () => List.length fus);
          Expect.that (tag ^ "-fu-integral-norm-pm1",
            List.all (fn u =>
              isIntegralElt u andalso
              let val nm = Nf.eltNorm (k, u) in
                nm = R.one orelse nm = R.fromInt ~1
              end) fus);
          Expect.that (tag ^ "-reg-pos", RB.isPositive reg);
          ballApproxEq (tag ^ "-reg-vs-fu", 128, regFromFu, reg);
          ballApproxEq (tag ^ "-reg-vs-pari", 128, regPari, reg)
        end

      (* Also verify explicit tech parameter on init *)
      val bTech = Bnf.certify (Bnf.init {poly = p40, prec = 128, tech = SOME {c1 = 0.4, c2 = 0.4}})
    in
      List.app checkOne cases;
      Expect.that ("tech-opt-unconditional", Bnf.status bTech = MathError.Unconditional);
      Expect.that ("tech-opt-cyc", AbelianGroup.invariants (#group (Bnf.classGroup bTech)) = [z 2])
    end

  (* ---- 2. isUnit, sUnits, isSUnit, isPrincipal ---- *)
  fun testUnitsSUnitsAndPrincipality () =
    let
      val fields =
        [("Q(sqrt(-23))", pM23),
         ("Q(sqrt(40))", p40),
         ("x^3-3x-1", pCub81),
         ("x^3+11", pCubP11),
         ("x^4+1", pZ8),
         ("x^4-4x^2+1", pQ23)]

      fun checkField (tag, pol) =
        let
          val b = getCertifiedBnf pol
          val k = Bnf.nf b
          val {group = clGrp, gens = clGens} = Bnf.classGroup b
          val cyc = AbelianGroup.invariants clGrp
          val (w, zeta) = Bnf.torsionUnit b
          val fus = Bnf.fundUnits b
          val r = List.length fus

          (* Reconstruct unit from isUnit exponent list *)
          fun evalUnitExps (exps : IntInf.int list) : Nf.elt =
            let
              fun mulFus ([], [e0], acc) =
                    Nf.eltMul (k, acc, Nf.eltPow (k, zeta, e0))
                | mulFus (u :: us, e :: es, acc) =
                    mulFus (us, es, Nf.eltMul (k, acc, Nf.eltPow (k, u, e)))
                | mulFus _ = Nf.zero k
            in
              mulFus (fus, exps, Nf.one k)
            end

          val testUnit =
            let
              val uPart =
                if r = 0 then Nf.one k
                else if r = 1 then Nf.eltPow (k, List.nth (fus, 0), z ~2)
                else Nf.eltMul (k, Nf.eltPow (k, List.nth (fus, 0), z 2),
                                   Nf.eltPow (k, List.nth (fus, 1), z ~1))
            in
              Nf.eltMul (k, uPart, Nf.eltPow (k, zeta, z (w - 1)))
            end

          val twoElt = algInt (k, [2])
          val halfElt = Nf.eltDiv (k, Nf.one k, twoElt)

          (* Class group generator principality and ideal powers *)
          val () = List.app (fn (idx, (di, gi)) =>
            let
              val ipGen = Bnf.isPrincipal (b, gi)
              val giPow = Ideal.pow (k, gi, di)
              val ipPow = Bnf.isPrincipal (b, giPow)
              val expBasis = List.tabulate (List.length cyc, fn j => if j = idx then z 1 else z 0)
            in
              Expect.that (tag ^ "-gen-nonprinc-" ^ Int.toString idx,
                #generator ipGen = NONE);
              Expect.that (tag ^ "-gen-coords-" ^ Int.toString idx,
                #classCoords ipGen = expBasis);
              Expect.that (tag ^ "-gen-pow-zero-coords-" ^ Int.toString idx,
                List.all (fn c => c = z 0) (#classCoords ipPow));
              case #generator ipPow of
                NONE => Expect.fail (tag ^ "-gen-pow-should-be-principal-" ^ Int.toString idx)
              | SOME alpha =>
                  (Expect.that (tag ^ "-gen-pow-integral-" ^ Int.toString idx, isIntegralElt alpha);
                   Expect.that (tag ^ "-gen-pow-matches-ideal-" ^ Int.toString idx,
                     Ideal.hnf (k, [alpha]) = giPow))
            end) (ListPair.zip (List.tabulate (List.length cyc, fn i => i), ListPair.zip (cyc, clGens)))

          (* Principal ideal from fractional element *)
          val fracBeta = Nf.eltDiv (k, algInt (k, [3, 1]), algInt (k, [5]))
          val fracIdl = Ideal.hnf (k, [fracBeta])
          val ipFrac = Bnf.isPrincipal (b, fracIdl)

          (* S-units *)
          val prs2 = Ideal.primeDec (k, z 2, NONE)
          val prs3 = Ideal.primeDec (k, z 3, NONE)
          val prs5 = Ideal.primeDec (k, z 5, NONE)
          val sPrimes = [hd prs2, hd prs3]
          val suEmpty = Bnf.sUnits (b, [])
          val su = Bnf.sUnits (b, sPrimes)
          val hOrd = AbelianGroup.order clGrp
          val sElt1 = Option.valOf (#generator (Bnf.isPrincipal (b,
            Ideal.pow (k, Ideal.fromPrime (k, hd prs2), hOrd))))
          val sElt2 = Option.valOf (#generator (Bnf.isPrincipal (b,
            Ideal.pow (k, Ideal.fromPrime (k, hd prs3), hOrd))))
          val sProd = Nf.eltMul (k, Nf.eltMul (k, sElt1, Nf.eltPow (k, sElt2, z ~1)), testUnit)
          val outPrime =
            let
              val p5a = hd prs5
            in
              Option.valOf (#generator (Bnf.isPrincipal (b,
                Ideal.pow (k, Ideal.fromPrime (k, p5a), hOrd))))
            end
        in
          Expect.that (tag ^ "-isUnit-1",
            Bnf.isUnit (b, Nf.one k) = SOME (List.tabulate (r + 1, fn _ => z 0)));
          (case Bnf.isUnit (b, testUnit) of
             NONE => Expect.fail (tag ^ "-isUnit-testUnit-NONE")
           | SOME exps =>
               (Expect.eq Int.toString (tag ^ "-isUnit-len", r + 1, fn () => List.length exps);
                Expect.that (tag ^ "-isUnit-recon", evalUnitExps exps = testUnit)));
          Expect.that (tag ^ "-isUnit-2-NONE", Bnf.isUnit (b, twoElt) = NONE);
          Expect.that (tag ^ "-isUnit-half-NONE", Bnf.isUnit (b, halfElt) = NONE);
          Expect.that (tag ^ "-isUnit-zero-NONE", Bnf.isUnit (b, Nf.zero k) = NONE);

          Expect.that (tag ^ "-frac-isPrincipal-zero",
            List.all (fn c => c = z 0) (#classCoords ipFrac));
          (case #generator ipFrac of
             NONE => Expect.fail (tag ^ "-frac-isPrincipal-NONE")
           | SOME alpha =>
               (Expect.that (tag ^ "-frac-isPrincipal-ideal",
                  Ideal.hnf (k, [alpha]) = fracIdl);
                Expect.that (tag ^ "-frac-isPrincipal-unit-ratio",
                  Option.isSome (Bnf.isUnit (b, Nf.eltDiv (k, alpha, fracBeta))))));

          Expect.that (tag ^ "-isSUnit-empty-matches-isUnit",
            Bnf.isSUnit (b, suEmpty, testUnit) = Bnf.isUnit (b, testUnit));
          Expect.that (tag ^ "-isSUnit-empty-nonunit-NONE",
            Bnf.isSUnit (b, suEmpty, sElt1) = NONE);
          Expect.that (tag ^ "-isSUnit-zero-NONE",
            Bnf.isSUnit (b, su, Nf.zero k) = NONE);
          Expect.that (tag ^ "-isSUnit-outsidePrime-NONE",
            Bnf.isSUnit (b, su, outPrime) = NONE);
          (case (Bnf.isSUnit (b, su, sElt1), Bnf.isSUnit (b, su, sElt2), Bnf.isSUnit (b, su, sProd)) of
             (SOME e1, SOME e2, SOME ep) =>
               let
                 val sPart1 = List.drop (e1, r + 1)
                 val sPart2 = List.drop (e2, r + 1)
                 val sPartP = List.drop (ep, r + 1)
                 val expS = ListPair.map (fn (a, b) => IntInf.- (a, b)) (sPart1, sPart2)
               in
                 Expect.eq Int.toString (tag ^ "-isSUnit-len", r + 1 + List.length sPrimes,
                   fn () => List.length ep);
                 Expect.that (tag ^ "-isSUnit-hom-S-part", sPartP = expS)
               end
           | _ => Expect.fail (tag ^ "-isSUnit-valid-returned-NONE"))
        end
    in
      List.app checkField fields
    end

  (* ---- 3. signUnit, narrow, isNorm, isIntNorm ---- *)
  fun testSignNarrowAndNorms () =
    let
      val pSqrt3 = intPoly [~3, 0, 1]     (* d=12, h=1, N(eps)=+1 -> Cl^+ = [2] *)
      val pSqrt15 = intPoly [~15, 0, 1]   (* d=60, h=2, N(eps)=+1 -> Cl^+ has order 4 *)

      fun checkNarrowAndSign (tag, pol, expClCyc, expNarrowCyc) =
        let
          val b = getCertifiedBnf pol
          val k = Bnf.nf b
          val (r1, _) = Nf.sign k
          val fus = Bnf.fundUnits b
          val r = List.length fus
          val sMat = Bnf.signUnit b
          val {group = clGrp, ...} = Bnf.classGroup b
          val {group = nrGrp, gens = nrGens} = Bnf.narrow b
          val nrCyc = AbelianGroup.invariants nrGrp
        in
          Expect.eq Int.toString (tag ^ "-signUnit-rows", r1, fn () => Vector.length sMat);
          Expect.that (tag ^ "-signUnit-entries",
            List.all (fn i =>
              let val row = Vector.sub (sMat, i) in
                Vector.length row = r andalso
                List.all (fn j =>
                  let val u = List.nth (fus, j) in
                    Vector.sub (row, j) = Vector.sub (Nf.eltSign (k, u), i)
                  end) (List.tabulate (r, fn j => j))
              end) (List.tabulate (r1, fn i => i)));
          Expect.that (tag ^ "-cl-cyc", AbelianGroup.invariants clGrp = List.map z expClCyc);
          Expect.that (tag ^ "-narrow-cyc", nrCyc = List.map z expNarrowCyc);
          Expect.eq Int.toString (tag ^ "-narrow-gens-len", List.length nrCyc,
            fn () => List.length nrGens);
          Expect.that (tag ^ "-narrow-gens-totpos-powers",
            ListPair.all (fn (di, gi) =>
              case #generator (Bnf.isPrincipal (b, Ideal.pow (k, gi, di))) of
                NONE => false
              | SOME alpha =>
                  let
                    val sgns = Nf.eltSign (k, alpha)
                    val allPos = Vector.all (fn s => s > 0) sgns
                  in
                    allPos orelse
                    (* Check if a unit u adjusts signs to all positive *)
                    List.exists (fn u =>
                      Vector.all (fn s => s > 0) (Nf.eltSign (k, Nf.eltMul (k, alpha, u))))
                      (#2 (Bnf.torsionUnit b) :: fus)
                  end) (nrCyc, nrGens))
        end

      (* Norm equation tests *)
      val bM23 = getCertifiedBnf pM23
      val kM23 = Bnf.nf bM23
      val b40 = getCertifiedBnf p40
      val k40 = Bnf.nf b40
      val bC2 = getCertifiedBnf pCbrt2
      val kC2 = Bnf.nf bC2

      fun checkIsNormSolvable (tag, b, rhs) =
        let
          val k = Bnf.nf b
          val {solution, obstruction} = Bnf.isNorm (b, rhs, true)
        in
          Expect.eq IntInf.toString (tag ^ "-obs=1", z 1, fn () => obstruction);
          Expect.eq R.toString (tag ^ "-norm=rhs", rhs, fn () => Nf.eltNorm (k, solution))
        end

      fun checkIsNormInsolvable (tag, b, rhs) =
        let
          val {obstruction, ...} = Bnf.isNorm (b, rhs, true)
        in
          Expect.that (tag ^ "-obs<>1", obstruction <> z 1)
        end

      fun checkIntNorms (tag, b, nTarget, expCount) =
        let
          val k = Bnf.nf b
          val sols = Bnf.isIntNorm (b, z nTarget)
        in
          Expect.eq Int.toString (tag ^ "-count", expCount, fn () => List.length sols);
          Expect.that (tag ^ "-all-integral-and-norm",
            List.all (fn a =>
              isIntegralElt a andalso Nf.eltNorm (k, a) = R.fromInt nTarget) sols)
        end
    in
      checkNarrowAndSign ("Q(sqrt(-23))", pM23, [3], [3]);
      checkNarrowAndSign ("Q(sqrt(40))", p40, [2], [2]);
      checkNarrowAndSign ("Q(sqrt(229))", p229, [3], [3]);
      checkNarrowAndSign ("Q(sqrt(3))", pSqrt3, [], [2]);
      checkNarrowAndSign ("Q(sqrt(15))", pSqrt15, [2], [2, 2]);
      checkNarrowAndSign ("x^3-3x-1", pCub81, [], []);
      checkNarrowAndSign ("x^4-4x^2+1", pQ23, [], [2]);

      checkIsNormSolvable ("M23-norm-0", bM23, R.zero);
      checkIsNormSolvable ("M23-norm-1", bM23, R.one);
      checkIsNormSolvable ("M23-norm-2", bM23, R.fromInt 2);
      checkIsNormSolvable ("M23-norm-3", bM23, R.fromInt 3);
      checkIsNormSolvable ("M23-norm-8", bM23, R.fromInt 8);
      checkIsNormSolvable ("M23-norm-3/2", bM23, q (3, 2));
      checkIsNormInsolvable ("M23-norm-neg1", bM23, R.fromInt ~1);
      checkIsNormInsolvable ("M23-norm-5", bM23, R.fromInt 5);

      checkIsNormSolvable ("40-norm-neg1", b40, R.fromInt ~1);
      checkIsNormSolvable ("40-norm-6", b40, R.fromInt 6);
      checkIsNormSolvable ("40-norm-10", b40, R.fromInt 10);
      checkIsNormInsolvable ("40-norm-2", b40, R.fromInt 2);
      checkIsNormInsolvable ("40-norm-3", b40, R.fromInt 3);

      checkIsNormSolvable ("C2-norm-2", bC2, R.fromInt 2);
      checkIsNormSolvable ("C2-norm-neg2", bC2, R.fromInt ~2);
      checkIsNormSolvable ("C2-norm-5", bC2, R.fromInt 5);
      checkIsNormInsolvable ("C2-norm-7", bC2, R.fromInt 7);

      checkIntNorms ("M23-intnorm-2", bM23, 2, 0);
      checkIntNorms ("M23-intnorm-3", bM23, 3, 0);
      checkIntNorms ("M23-intnorm-6", bM23, 6, 2);
      checkIntNorms ("M23-intnorm-8", bM23, 8, 2);
      checkIntNorms ("M23-intnorm-neg2", bM23, ~2, 0);

      checkIntNorms ("40-intnorm-2", b40, 2, 0);
      checkIntNorms ("40-intnorm-3", b40, 3, 0);
      checkIntNorms ("40-intnorm-6", b40, 6, 2);
      checkIntNorms ("40-intnorm-neg1", b40, ~1, 1);

      checkIntNorms ("C2-intnorm-1", bC2, 1, 1);
      checkIntNorms ("C2-intnorm-2", bC2, 2, 1);
      checkIntNorms ("C2-intnorm-neg2", bC2, ~2, 1);
      (* Avoid unused warnings *)
      ignore (kM23, k40, kC2)
    end

  (* ---- 4. decodeModule, logClassGroup, logDegree, logEf, dirZetaK ---- *)
  fun testModuleLogAndZeta () =
    let
      val bM23 = getCertifiedBnf pM23
      val bM47 = getCertifiedBnf pM47
      val b40 = getCertifiedBnf p40
      val bC2 = getCertifiedBnf pCbrt2
      val bZ8 = getCertifiedBnf pZ8
      val k40 = Bnf.nf b40
      val kM23 = Bnf.nf bM23
      val kM47 = Bnf.nf bM47
      val kC2 = Bnf.nf bC2
      val kZ8 = Bnf.nf bZ8

      (* decodeModule checks *)
      val (m0Idl, m0Arch) = Bnf.decodeModule (k40, z 0)
      val (m1Idl, m1Arch) = Bnf.decodeModule (k40, z 1)
      val (mNeg1Idl, mNeg1Arch) = Bnf.decodeModule (k40, z ~1)
      val (mNeg3Idl, mNeg3Arch) = Bnf.decodeModule (k40, z ~3)
      val (m5Idl, m5Arch) = Bnf.decodeModule (k40, z 5)
      (* Prime ideal encoding: p * n^2 + (f - 1) * n + idx *)
      val prs3_40 = Ideal.primeDec (k40, z 3, NONE)
      val encPrime3_0 = z (3 * 4 + 0 * 2 + 0)
      val encPrime3_1 = z (3 * 4 + 0 * 2 + 1)
      val (mP0Idl, mP0Arch) = Bnf.decodeModule (k40, encPrime3_0)
      val (mP1Idl, mP1Arch) = Bnf.decodeModule (k40, encPrime3_1)

      (* logEf & logDegree checks *)
      val p2M47 = hd (Ideal.primeDec (kM47, z 2, NONE))
      val p3M47 = hd (Ideal.primeDec (kM47, z 3, NONE))
      val p2Z8 = hd (Ideal.primeDec (kZ8, z 2, NONE))
      val (e2_47, f2_47) = Bnf.logEf (kM47, p2M47, z 2)
      val (e3_47, f3_47) = Bnf.logEf (kM47, p3M47, z 3)
      val (e2_Z8, f2_Z8) = Bnf.logEf (kZ8, p2Z8, z 2)
      val (e2_3_Z8, f2_3_Z8) = Bnf.logEf (kZ8, p2Z8, z 3)

      (* dirZetaK checks *)
      val zM23 = Bnf.dirZetaK (kM23, 20)
      val zC2 = Bnf.dirZetaK (kC2, 20)
      val zZ8 = Bnf.dirZetaK (kZ8, 20)
      val kQ = Nf.init {poly = intPoly [~1, 1], prec = 64, partialMaxOrder = false}
      val zQ = Bnf.dirZetaK (kQ, 12)

      val expM23 = List.map z [1, 2, 2, 3, 0, 4, 0, 4, 3, 0, 0, 6, 2, 0, 0, 5, 0, 6, 0, 0]
      val expC2 = List.map z [1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 0, 1, 1, 1, 1, 0, 1]
      val expZ8 = List.map z [1, 1, 0, 1, 0, 0, 0, 1, 2, 0, 0, 0, 0, 0, 0, 1, 4, 2, 0, 0]

      fun checkMultiplicative (tag : string, v : IntInf.int vector) : unit =
        let
          val n = Vector.length v
          fun checkPair (a, b) =
            if a * b <= n andalso FactorInt.gcd (z a, z b) = z 1 then
              Expect.eq IntInf.toString
                (tag ^ "-mult-" ^ Int.toString a ^ "*" ^ Int.toString b,
                 IntInf.* (Vector.sub (v, a - 1), Vector.sub (v, b - 1)),
                 fn () => Vector.sub (v, a * b - 1))
            else ()
          fun loopA a =
            if a > n then ()
            else
              let
                fun loopB b = if b > n then () else (checkPair (a, b); loopB (b + 1))
              in
                loopB (a + 1); loopA (a + 1)
              end
        in
          loopA 2
        end
    in
      Expect.that ("decode-0", m0Idl = Ideal.fromInt (k40, z 1) andalso m0Arch = Vector.fromList [false, false]);
      Expect.that ("decode-1", m1Idl = Ideal.fromInt (k40, z 1) andalso m1Arch = Vector.fromList [false, false]);
      Expect.that ("decode-neg1", mNeg1Idl = Ideal.fromInt (k40, z 1) andalso mNeg1Arch = Vector.fromList [true, false]);
      Expect.that ("decode-neg3", mNeg3Idl = Ideal.fromInt (k40, z 1) andalso mNeg3Arch = Vector.fromList [true, true]);
      Expect.that ("decode-5", m5Idl = Ideal.fromInt (k40, z 5) andalso m5Arch = Vector.fromList [false, false]);
      Expect.that ("decode-prime3-0",
        mP0Idl = Ideal.fromPrime (k40, List.nth (prs3_40, 0)) andalso mP0Arch = Vector.fromList [false, false]);
      Expect.that ("decode-prime3-1",
        mP1Idl = Ideal.fromPrime (k40, List.nth (prs3_40, 1)) andalso mP1Arch = Vector.fromList [false, false]);
      Expect.eq IntInf.toString ("decode-star-5", z 20,
        fn () => AbelianGroup.order (Ideal.bidGroup (Ideal.star (k40, (m5Idl, m5Arch)))));

      Expect.that ("logEf-M47-p2-l2", (e2_47, f2_47) = (1, 1));
      Expect.that ("logEf-M47-p3-l3", (e3_47, f3_47) = (1, 1));
      Expect.eq Int.toString ("logDegree-M47-p2-l2", 5, fn () => Bnf.logDegree (kM47, p2M47, z 2));
      Expect.eq Int.toString ("logDegree-M47-p3-l3", 4, fn () => Bnf.logDegree (kM47, p3M47, z 3));
      Expect.eq Int.toString ("logEf-Z8-p2-l2-product", #e p2Z8 * #f p2Z8, fn () => e2_Z8 * f2_Z8);
      Expect.that ("logEf-Z8-p2-l3-tame", (e2_3_Z8, f2_3_Z8) = (#e p2Z8, #f p2Z8));
      Expect.eq Int.toString ("logDegree-Z8-p2-l3-tame", 2, fn () => Bnf.logDegree (kZ8, p2Z8, z 3));

      Expect.that ("logClassGroup-M23-l2", AbelianGroup.invariants (Bnf.logClassGroup (bM23, z 2)) = []);
      Expect.that ("logClassGroup-M23-l3", AbelianGroup.invariants (Bnf.logClassGroup (bM23, z 3)) = []);
      Expect.that ("logClassGroup-40-l2", AbelianGroup.invariants (Bnf.logClassGroup (b40, z 2)) = []);
      Expect.that ("logClassGroup-M47-l2", AbelianGroup.invariants (Bnf.logClassGroup (bM47, z 2)) = [z 2]);
      Expect.that ("logClassGroup-M47-l3", AbelianGroup.invariants (Bnf.logClassGroup (bM47, z 3)) = [z 9]);
      Expect.that ("logClassGroup-M47-l5", AbelianGroup.invariants (Bnf.logClassGroup (bM47, z 5)) = [z 5]);
      Expect.that ("logClassGroup-C2-l2", AbelianGroup.invariants (Bnf.logClassGroup (bC2, z 2)) = []);
      Expect.that ("logClassGroup-Z8-l2", AbelianGroup.invariants (Bnf.logClassGroup (bZ8, z 2)) = []);
      let
        val b229 = getCertifiedBnf p229
        val b145 = getCertifiedBnf p145
        val b79 = getCertifiedBnf p79
        val bCub11 = getCertifiedBnf pCubP11
        val bCub19 = getCertifiedBnf pCubM19
        val bQ4p23 = getCertifiedBnf pQ4p23
        val b205 = getCertifiedBnf (intPoly [~205, 0, 1])
        val b257 = getCertifiedBnf (intPoly [~257, 0, 1])
      in
        Expect.that ("logClassGroup-229-l3", AbelianGroup.invariants (Bnf.logClassGroup (b229, z 3)) = []);
        Expect.that ("logClassGroup-145-l2", AbelianGroup.invariants (Bnf.logClassGroup (b145, z 2)) = []);
        Expect.that ("logClassGroup-79-l3", AbelianGroup.invariants (Bnf.logClassGroup (b79, z 3)) = []);
        Expect.that ("logClassGroup-x3p11-l2", AbelianGroup.invariants (Bnf.logClassGroup (bCub11, z 2)) = []);
        Expect.that ("logClassGroup-x3m19-l3", AbelianGroup.invariants (Bnf.logClassGroup (bCub19, z 3)) = []);
        Expect.that ("logClassGroup-x4p23-l3", AbelianGroup.invariants (Bnf.logClassGroup (bQ4p23, z 3)) = []);
        Expect.that ("logClassGroup-205-l2", AbelianGroup.invariants (Bnf.logClassGroup (b205, z 2)) = [z 2]);
        Expect.that ("logClassGroup-257-l2", AbelianGroup.invariants (Bnf.logClassGroup (b257, z 2)) = [z 2])
      end;

      Expect.that ("dirZetaK-Q-all1", vecToList zQ = List.tabulate (12, fn _ => z 1));
      Expect.that ("dirZetaK-M23", vecToList zM23 = expM23);
      Expect.that ("dirZetaK-C2", vecToList zC2 = expC2);
      Expect.that ("dirZetaK-Z8", vecToList zZ8 = expZ8);
      checkMultiplicative ("M23", zM23);
      checkMultiplicative ("C2", zC2);
      checkMultiplicative ("Z8", zZ8)
    end

  (* ---- 5. QuadField ---- *)
  fun testQuadField () =
    let
      (* disc *)
      val discCases =
        [(R.fromInt 5, 5),
         (R.fromInt ~3, ~3),
         (R.fromInt 12, 12),
         (R.fromInt ~20, ~20),
         (R.fromInt 8, 8),
         (q (3, 5), 60),
         (q (~7, 4), ~7),
         (q (8, 9), 8),
         (q (~12, 5), ~15)]
      val () = List.app (fn (x, expD) =>
        Expect.eq IntInf.toString ("quad-disc-" ^ R.toString x, z expD,
          fn () => QuadField.disc x)) discCases

      (* poly and gen *)
      val () = List.app (fn d =>
        let
          val p = QuadField.poly (z d)
        in
          Expect.eq Int.toString ("quad-poly-deg-" ^ Int.toString d, 2, fn () => IntPoly.degree p);
          Expect.eq IntInf.toString ("quad-poly-disc-" ^ Int.toString d, z d, fn () => IntPoly.disc p);
          Expect.that ("quad-gen-eq-" ^ Int.toString d, QuadField.gen (z d) = QuadField.gen (z d))
        end) [~15, ~23, 5, 8, 12, 40, 229, ~12]
      val () = Expect.that ("quad-gen-5-eq-unit-5", QuadField.gen (z 5) = QuadField.unit (z 5))
      val () = Expect.that ("quad-gen-5-ne-8", QuadField.gen (z 5) <> QuadField.gen (z 8))
      val () = Expect.that ("quad-unit-8-ne-gen-8", QuadField.unit (z 8) <> QuadField.gen (z 8))

      (* unitIndex, unitNorm, regulator, classUnit for fundamental & non-fundamental discs *)
      val imagDiscs =
        [(~15, [2], 1),
         (~23, [3], 1),
         (~47, [5], 1),
         (~12, [], 3),
         (~16, [], 2),
         (~28, [], 1)]
      val () = List.app (fn (d, expCycInt, expUi) =>
        let
          val cu = QuadField.classUnit 128 (z d)
          val expCyc = List.map z expCycInt
        in
          Expect.eq IntInf.toString ("quad-im-ui-" ^ Int.toString d, z expUi,
            fn () => QuadField.unitIndex (z d));
          Expect.that ("quad-im-cu-status-" ^ Int.toString d,
            #status cu = MathError.Unconditional);
          Expect.eq IntInf.toString ("quad-im-cu-disc-" ^ Int.toString d, z d, fn () => #disc cu);
          Expect.that ("quad-im-cu-cyc-" ^ Int.toString d,
            AbelianGroup.invariants (#group cu) = expCyc);
          Expect.eq Int.toString ("quad-im-cu-gens-" ^ Int.toString d, List.length expCyc,
            fn () => List.length (#gens cu));
          Expect.that ("quad-im-cu-gens-disc-" ^ Int.toString d,
            List.all (fn g => Qfb.disc g = z d) (#gens cu))
        end) imagDiscs

      val realDiscs =
        [(5, [], ~1, 1, "0.48121182505960344749775891342437"),
         (8, [], ~1, 1, "0.88137358701954302523260932497979"),
         (12, [], 1, 1, "1.3169578969248167086250463473080"),
         (40, [2], ~1, 1, "1.8184464592320668234836989635607"),
         (229, [3], ~1, 1, "2.7124653051843439746808795106061"),
         (145, [4], ~1, 1, "3.1797854376998788269169715277695"),
         (32, [], 1, 2, "1.7627471740390860504652186499596"),
         (45, [], 1, 4, "1.9248473002384137899910356536975")]
      val () = List.app (fn (d, expCycInt, expUn, expUi, expRegStr) =>
        let
          val cu = QuadField.classUnit 128 (z d)
          val reg = QuadField.regulator 128 (z d)
          val regPari = Option.valOf (RB.fromString 128 expRegStr)
          val expCyc = List.map z expCycInt
        in
          Expect.eq Int.toString ("quad-re-un-" ^ Int.toString d, expUn,
            fn () => QuadField.unitNorm (z d));
          Expect.eq IntInf.toString ("quad-re-ui-" ^ Int.toString d, z expUi,
            fn () => QuadField.unitIndex (z d));
          ballApproxEq ("quad-re-reg-" ^ Int.toString d, 128, regPari, reg);
          ballApproxEq ("quad-re-cu-reg-" ^ Int.toString d, 128, reg, #regulator cu);
          Expect.that ("quad-re-cu-status-" ^ Int.toString d,
            #status cu = MathError.Unconditional);
          Expect.that ("quad-re-cu-cyc-" ^ Int.toString d,
            AbelianGroup.invariants (#group cu) = expCyc);
          Expect.eq Int.toString ("quad-re-cu-gens-" ^ Int.toString d, List.length expCyc,
            fn () => List.length (#gens cu));
          Expect.that ("quad-re-cu-gens-disc-" ^ Int.toString d,
            List.all (fn g => Qfb.disc g = z d) (#gens cu))
        end) realDiscs

      (* hilbert: complex -15, -23 & real 40, 229, plus Rank-1 Stark 145, 401 *)
      val hilbertCases = [(~15, 2), (~23, 3), (40, 2), (229, 3)]
      val () = List.app (fn (d, expH) =>
        let
          val hPol = QuadField.hilbert (z d)
          val kPol = QuadField.poly (z d)
          val comps = Nf.compositum (kPol, hPol)
          val compPol = #poly (hd comps)
          val compDisc = Nf.disc {poly = compPol, maxPrimeOpt = NONE}
          val expCompDisc = IntInf.pow (z d, expH)
        in
          Expect.that ("quad-hilbert-irred-" ^ Int.toString d, PolyFactor.isIrreducibleInt hPol);
          Expect.eq Int.toString ("quad-hilbert-deg-" ^ Int.toString d, expH,
            fn () => IntPoly.degree hPol);
          Expect.eq Int.toString ("quad-hilbert-comp-deg-" ^ Int.toString d, 2 * expH,
            fn () => IntPoly.degree compPol);
          Expect.eq IntInf.toString ("quad-hilbert-unramified-disc-" ^ Int.toString d,
            expCompDisc, fn () => compDisc)
        end) hilbertCases
      val () = List.app (fn (d, expH) =>
        let
          val hPol = QuadField.hilbert (z d)
          val kPol = QuadField.poly (z d)
          val comps = Nf.compositum (kPol, hPol)
          val compPol = #poly (hd comps)
        in
          Expect.that ("quad-hilbert-irred-" ^ Int.toString d, PolyFactor.isIrreducibleInt hPol);
          Expect.eq Int.toString ("quad-hilbert-deg-" ^ Int.toString d, expH,
            fn () => IntPoly.degree hPol);
          Expect.eq Int.toString ("quad-hilbert-comp-deg-" ^ Int.toString d, 2 * expH,
            fn () => IntPoly.degree compPol)
        end) [(145, 4), (401, 5)]

      (* ray: (-7, 3), (5, 11), (12, 4), (8, 5), and (316, 3) *)
      val rayCases = [(~7, 3, 4), (5, 11, 5), (12, 4, 2), (8, 5, 2)]
      val () = List.app (fn (d, cond, expHf) =>
        let
          val rPol = QuadField.ray (z d, z cond)
          val kPol = QuadField.poly (z d)
          val comps = Nf.compositum (kPol, rPol)
          val compPol = #poly (hd comps)
          val compDisc = Nf.disc {poly = compPol, maxPrimeOpt = NONE}
          val dFacs = #factors (FactorInt.factorInt (IntInf.abs compDisc))
          val prodAllowed = IntInf.* (IntInf.abs (z d), z cond)
        in
          Expect.that ("quad-ray-irred-" ^ Int.toString d ^ "-" ^ Int.toString cond,
            PolyFactor.isIrreducibleInt rPol);
          Expect.eq Int.toString ("quad-ray-comp-deg-" ^ Int.toString d ^ "-" ^ Int.toString cond,
            2 * expHf, fn () => IntPoly.degree compPol);
          Expect.that ("quad-ray-ram-only-in-df-" ^ Int.toString d ^ "-" ^ Int.toString cond,
            List.all (fn (p, _) => IntInf.rem (prodAllowed, p) = z 0) dFacs)
        end) rayCases
      val () =
        let
          val r316 = QuadField.ray (z 316, z 3)
        in
          Expect.that ("quad-ray-316-3-irred", PolyFactor.isIrreducibleInt r316);
          Expect.eq Int.toString ("quad-ray-316-3-deg", 12, fn () => IntPoly.degree r316);
          Expect.eq Int.toString ("quad-ray-316-3-sturm", 12,
            fn () => PolyFactor.sturmCount (RatPoly.fromIntPoly r316, NONE))
        end

      (* Domain errors *)
      val () =
        (expectMathError ("err-quad-unit-neg", MathError.Domain, fn () => QuadField.unit (z ~3));
         expectMathError ("err-quad-unit-0", MathError.Domain, fn () => QuadField.unit (z 0));
         expectMathError ("err-quad-unit-sq4", MathError.Domain, fn () => QuadField.unit (z 4));
         expectMathError ("err-quad-unit-sq9", MathError.Domain, fn () => QuadField.unit (z 9));
         expectMathError ("err-quad-unit-nonsq2", MathError.Domain, fn () => QuadField.unit (z 2));
         expectMathError ("err-quad-unitNorm-neg", MathError.Domain, fn () => QuadField.unitNorm (z ~4));
         expectMathError ("err-quad-reg-neg", MathError.Domain, fn () => QuadField.regulator 64 (z ~7));
         expectMathError ("err-quad-poly-badmod", MathError.Domain, fn () => QuadField.poly (z 2));
         expectMathError ("err-quad-gen-sq", MathError.Domain, fn () => QuadField.gen (z 9));
         expectMathError ("err-quad-hilbert-nonfund", MathError.Domain, fn () => QuadField.hilbert (z 20));
         expectMathError ("err-quad-ray-cond0", MathError.Domain, fn () => QuadField.ray (z ~7, z 0)))
    in
      ()
    end

  (* ---- 6. Thue solver ---- *)
  fun testThueSolver () =
    let
      fun mkSols (ps : (int * int) list) : (IntInf.int * IntInf.int) list =
        sortPairs (List.map (fn (x, y) => (z x, z y)) ps)

      val thueCases =
        [("x^3-x=6", intPoly [0, ~1, 0, 1], 6,
          mkSols [(2, ~1), (2, 1)]),
         ("(x^2-2)(x^2-3)=6", intPoly [6, 0, ~5, 0, 1], 6,
          mkSols [(0, ~1), (0, 1)]),
         ("x^2+1=5", intPoly [1, 0, 1], 5,
          mkSols [(~2, ~1), (~2, 1), (~1, ~2), (~1, 2), (1, ~2), (1, 2), (2, ~1), (2, 1)]),
         ("x^2+x+1=7", intPoly [1, 1, 1], 7,
          mkSols [(~3, 1), (~3, 2), (~2, ~1), (~2, 3), (~1, ~2), (~1, 3),
                  (1, ~3), (1, 2), (2, ~3), (2, 1), (3, ~2), (3, ~1)]),
         ("2x^2+2=10", intPoly [2, 0, 2], 10,
          mkSols [(~2, ~1), (~2, 1), (~1, ~2), (~1, 2), (1, ~2), (1, 2), (2, ~1), (2, 1)]),
         ("x^3+2=1", intPoly [2, 0, 0, 1], 1,
          mkSols [(~1, 1), (1, 0)]),
         ("x^3+x+1=1", intPoly [1, 1, 0, 1], 1,
          mkSols [(~2, 3), (0, 1), (1, ~1), (1, 0)]),
         ("x^3-3x-1=1", intPoly [~1, ~3, 0, 1], 1,
          mkSols [(~3, 2), (~1, 1), (0, ~1), (1, ~3), (1, 0), (2, 1)]),
         ("x^3+11=1", intPoly [11, 0, 0, 1], 1,
          mkSols [(1, 0)]),
         ("x^3-7x+2=1", intPoly [2, ~7, 0, 1], 1,
          mkSols [(1, 0), (5, 2)]),
         ("2x^3-5=11", intPoly [~5, 0, 0, 2], 11,
          mkSols [(2, 1)]),
         ("2x^3-5=3", intPoly [~5, 0, 0, 2], 3,
          mkSols [(~1, ~1)]),
         ("x^4-2=1", intPoly [~2, 0, 0, 0, 1], 1,
          mkSols [(~1, 0), (1, 0)]),
         ("x^4+1=17", intPoly [1, 0, 0, 0, 1], 17,
          mkSols [(~2, ~1), (~2, 1), (~1, ~2), (~1, 2), (1, ~2), (1, 2), (2, ~1), (2, 1)]),
         ("x^4-4x^2+1=1", intPoly [1, 0, ~4, 0, 1], 1,
          mkSols [(~2, ~1), (~2, 1), (~1, ~2), (~1, 0), (~1, 2), (0, ~1),
                  (0, 1), (1, ~2), (1, 0), (1, 2), (2, ~1), (2, 1)]),
         ("x^5-x-1=1", intPoly [~1, ~1, 0, 0, 0, 1], 1,
          mkSols [(~1, ~1), (0, ~1), (1, ~1), (1, 0)])]

      fun checkCase (tag, pol, rhs, expSols) =
        let
          val th = Thue.init {poly = pol, unconditional = true}
          val sols = sortPairs (Thue.solve (th, z rhs, NONE))
          val fac = FactorInt.factorInt (z rhs)
          val solsWithFac = sortPairs (Thue.solve (th, z rhs, SOME fac))
        in
          Expect.that (tag ^ "-unconditional", Thue.status th = MathError.Unconditional);
          Expect.that (tag ^ "-all-satisfy",
            List.all (fn (x, y) => evalHomog (pol, x, y) = z rhs) sols);
          Expect.that (tag ^ "-exact-sols (got " ^ pairListToString sols ^
            ", exp " ^ pairListToString expSols ^ ")", sols = expSols);
          Expect.that (tag ^ "-with-fac-matches", solsWithFac = expSols)
        end

      (* Check AssumedGRH mode and rhs = 0 *)
      val thGrh = Thue.init {poly = intPoly [2, 0, 0, 1], unconditional = false}
      val solsZero = Thue.solve (thGrh, z 0, NONE)

      (* Domain errors *)
      val thLin = Thue.init {poly = intPoly [~3, 2], unconditional = true}
      val thIndef = Thue.init {poly = intPoly [~2, 0, 1], unconditional = true}
    in
      List.app checkCase thueCases;
      Expect.that ("thue-grh-status",
        Thue.status thGrh = MathError.AssumedGRH orelse Thue.status thGrh = MathError.Unconditional);
      Expect.that ("thue-rhs0", solsZero = [(z 0, z 0)]);
      expectMathError ("err-thue-deg0", MathError.Domain,
        fn () => Thue.init {poly = intPoly [5], unconditional = true});
      expectMathError ("err-thue-linear", MathError.Domain,
        fn () => Thue.solve (thLin, z 1, NONE));
      expectMathError ("err-thue-indef-quad", MathError.Domain,
        fn () => Thue.solve (thIndef, z 1, NONE))
    end

  (* ---- 7. Audit regression tests (Bnf, QuadField, Thue, NfTables) ---- *)
  fun testAuditRegressions () =
    let
      (* 1. Bnf C_2 x C_4 class group generator coordinates & orders (d = -260, x^2 + 65) *)
      val bnf260 = Bnf.certify (Bnf.init {poly = intPoly [65, 0, 1], prec = 128, tech = NONE})
      val k260 = Bnf.nf bnf260
      val {group = cl260, gens = gens260} = Bnf.classGroup bnf260
      val g260_0 = List.nth (gens260, 0)
      val g260_1 = List.nth (gens260, 1)
      val r0 = Bnf.isPrincipal (bnf260, g260_0)
      val r1 = Bnf.isPrincipal (bnf260, g260_1)
      val r0_2 = Bnf.isPrincipal (bnf260, Ideal.pow (k260, g260_0, z 2))
      val r1_2 = Bnf.isPrincipal (bnf260, Ideal.pow (k260, g260_1, z 2))
      val r1_4 = Bnf.isPrincipal (bnf260, Ideal.pow (k260, g260_1, z 4))
      val () =
        (Expect.that ("reg-bnf260-cyc-2-4", AbelianGroup.invariants cl260 = [z 2, z 4]);
         Expect.eq Int.toString ("reg-bnf260-ngens", 2, fn () => List.length gens260);
         Expect.that ("reg-bnf260-g0-coords", #classCoords r0 = [z 1, z 0]);
         Expect.that ("reg-bnf260-g1-coords", #classCoords r1 = [z 0, z 1]);
         Expect.that ("reg-bnf260-g0-sq-princ", Option.isSome (#generator r0_2));
         Expect.that ("reg-bnf260-g1-sq-nonprinc", not (Option.isSome (#generator r1_2)));
         Expect.that ("reg-bnf260-g1-4th-princ", Option.isSome (#generator r1_4)))

      (* 2. Bnf.narrow C_2 x C_4 generator orders (d = 777 = 3*7*37, x^2 - x - 194, N(eps) = +1) *)
      val bnf777 = Bnf.init {poly = QuadField.poly (z 777), prec = 128, tech = NONE}
      val k777 = Bnf.nf bnf777
      val {group = nar777, gens = narGens777} = Bnf.narrow bnf777
      fun isStrictPrinc777 (idl : Ideal.t) : bool =
        case #generator (Bnf.isPrincipal (bnf777, idl)) of
          NONE => false
        | SOME alpha => R.sign (Nf.eltNorm (k777, alpha)) > 0
      val ng0 = List.nth (narGens777, 0)
      val ng1 = List.nth (narGens777, 1)
      val () =
        (Expect.that ("reg-narrow777-cyc-2-4", AbelianGroup.invariants nar777 = [z 2, z 4]);
         Expect.eq Int.toString ("reg-narrow777-ngens", 2, fn () => List.length narGens777);
         Expect.that ("reg-narrow777-g0-not-strict", not (isStrictPrinc777 ng0));
         Expect.that ("reg-narrow777-g0-sq-strict",
           isStrictPrinc777 (Ideal.pow (k777, ng0, z 2)));
         Expect.that ("reg-narrow777-g1-not-strict", not (isStrictPrinc777 ng1));
         Expect.that ("reg-narrow777-g1-sq-not-strict",
           not (isStrictPrinc777 (Ideal.pow (k777, ng1, z 2))));
         Expect.that ("reg-narrow777-g1-4th-strict",
           isStrictPrinc777 (Ideal.pow (k777, ng1, z 4)));
         Expect.that ("reg-narrow777-g0-g1-indep",
           not (isStrictPrinc777 (Ideal.mul (k777, ng0, Ideal.pow (k777, ng1, z 2))))))

      (* 3. Bnf.isUnit large unit power precision retry + Bnf validation errors *)
      val bnfS5 = Bnf.init {poly = intPoly [~1, ~1, 1], prec = 64, tech = NONE}
      val kS5 = Bnf.nf bnfS5
      val uS5 = hd (Bnf.fundUnits bnfS5)
      val (_, zS5) = Bnf.torsionUnit bnfS5
      val uPow40 = Nf.eltPow (kS5, uS5, z 40)
      val pr5S5 = hd (Ideal.primeDec (kS5, z 5, NONE))
      val () =
        (case Bnf.isUnit (bnfS5, uPow40) of
           SOME [eU, eT] =>
             let
               val recon = Nf.eltMul (kS5, Nf.eltPow (kS5, uS5, eU), Nf.eltPow (kS5, zS5, eT))
             in
               Expect.that ("reg-isUnit-u40-recon", recon = uPow40)
             end
         | _ => Expect.that ("reg-isUnit-u40-found", false);
         expectMathError ("reg-bnf-bad-tech-c1", MathError.Domain,
           fn () => Bnf.init {poly = intPoly [~1, ~1, 1], prec = 64,
                              tech = SOME {c1 = 0.0, c2 = 0.4}});
         expectMathError ("reg-bnf-bad-tech-c2", MathError.Domain,
           fn () => Bnf.init {poly = intPoly [~1, ~1, 1], prec = 64,
                              tech = SOME {c1 = 0.4, c2 = ~1.0}});
         expectMathError ("reg-sUnits-dup-prime", MathError.Domain,
           fn () => Bnf.sUnits (bnfS5, [pr5S5, pr5S5]));
         expectMathError ("reg-dirZetaK-budget", MathError.Budget,
           fn () => Bnf.dirZetaK (kS5, 10000000)))

      (* 4. QuadField.classUnit C_2 x C_4 generator orders (d = -260) *)
      val cu260 = QuadField.classUnit 128 (z ~260)
      val qId260 = Qfb.red (Qfb.make (z 1, z 0, z 65))
      fun qMul260 (a, b) = Qfb.red (Qfb.comp (a, b))
      val qg0 = List.nth (#gens cu260, 0)
      val qg1 = List.nth (#gens cu260, 1)
      val qg0_2 = qMul260 (qg0, qg0)
      val qg1_2 = qMul260 (qg1, qg1)
      val qg1_4 = qMul260 (qg1_2, qg1_2)
      val () =
        (Expect.that ("reg-quad-cu260-cyc-2-4", AbelianGroup.invariants (#group cu260) = [z 2, z 4]);
         Expect.that ("reg-quad-cu260-g0-ord2", qg0 <> qId260 andalso qg0_2 = qId260);
         Expect.that ("reg-quad-cu260-g1-ord4", qg1_2 <> qId260 andalso qg1_4 = qId260);
         Expect.that ("reg-quad-cu260-g0-indep", qg0 <> qg1_2))

      (* 5. QuadField.hilbert real quadratic C_2 x C_2 (d = 780 and d = 1105) *)
      fun checkGenusHcf (tag : string, d : int) =
        let
          val hPol = QuadField.hilbert (z d)
          val kH = Nf.init {poly = hPol, prec = 64, partialMaxOrder = false}
          val comps = Nf.compositum (QuadField.poly (z d), hPol)
        in
          Expect.that (tag ^ "-irred", PolyFactor.isIrreducibleInt hPol);
          Expect.eq Int.toString (tag ^ "-deg4", 4, fn () => IntPoly.degree hPol);
          Expect.eq Int.toString (tag ^ "-totally-real", 4,
            fn () => PolyFactor.sturmCount (RatPoly.fromIntPoly hPol, NONE));
          Expect.eq IntInf.toString (tag ^ "-disc-4225", z 4225, fn () => Nf.fieldDisc kH);
          Expect.eq Int.toString (tag ^ "-compositum-deg8", 8,
            fn () => IntPoly.degree (#poly (hd comps)))
        end
      val () =
        (checkGenusHcf ("reg-quad-hilbert-780", 780);
         checkGenusHcf ("reg-quad-hilbert-1105", 1105))

      (* 6. Thue regressions: negative lead, reducible content > 1 with fac, single-factor power, deg-5 r1=1 r2=2 *)
      fun mkSols (ps : (int * int) list) : (IntInf.int * IntInf.int) list =
        sortPairs (List.map (fn (x, y) => (z x, z y)) ps)
      fun checkThueReg (tag, pol, rhs, expSols) =
        let
          val th = Thue.init {poly = pol, unconditional = true}
          val sols = sortPairs (Thue.solve (th, z rhs, NONE))
          val fac = FactorInt.factorInt (z rhs)
          val solsFac = sortPairs (Thue.solve (th, z rhs, SOME fac))
        in
          Expect.that (tag ^ "-all-satisfy",
            List.all (fn (x, y) => evalHomog (pol, x, y) = z rhs) sols);
          Expect.that (tag ^ "-exact (got " ^ pairListToString sols ^
            ", exp " ^ pairListToString expSols ^ ")", sols = expSols);
          Expect.that (tag ^ "-with-fac-matches", solsFac = expSols)
        end
      val () =
        (checkThueReg ("reg-thue-negLead-neg1", intPoly [2, 0, 0, ~1], ~1,
           mkSols [(~1, ~1), (1, 0)]);
         checkThueReg ("reg-thue-negLead-pos1", intPoly [2, 0, 0, ~1], 1,
           mkSols [(~1, 0), (1, 1)]);
         checkThueReg ("reg-thue-reducible-content2", intPoly [0, ~2, 0, 2], 12,
           mkSols [(2, ~1), (2, 1)]);
         checkThueReg ("reg-thue-sq-irred", intPoly [4, 0, 0, ~4, 0, 0, 1], 1,
           mkSols [(~1, ~1), (~1, 0), (1, 0), (1, 1)]);
         checkThueReg ("reg-thue-deg5-x5m2", intPoly [~2, 0, 0, 0, 0, 1], 1,
           mkSols [(~1, ~1), (1, 0)]))

      (* 7. NfTables regressions: Hasse unit index Q = 2 in subcycloHMinus, Iwasawa p=2 m=31 & Q(zeta_9) p=3, parseGroupName *)
      val zn24 = ZnStar.init (z 24)
      val subs24Idx4 = AbelianGroup.subgroupList {bound = SOME (z 4), exactIndex = true}
                         (ZnStar.abelianGroup zn24)
      fun findSub24 (genRes : int) : AbelianGroup.subgroup =
        Option.valOf (List.find (fn sub =>
          List.exists (fn g => g = z genRes) (ZnStar.subgroupGenerators (zn24, sub))) subs24Idx4)
      val sub24_5 = findSub24 5   (* Q(i, sqrt(6)): Q = 2, h^- = 2 *)
      val sub24_11 = findSub24 11 (* Q(sqrt(-2), sqrt(3)): Q = 2, h^- = 2 *)
      val sub24_7 = findSub24 7   (* Q(sqrt(-3), sqrt(2)): Q = 1, h^- = 1 *)
      val sub24_19 = findSub24 19 (* Q(sqrt(-3), sqrt(6)): Q = 2, h^- = 1 *)

      val zn31 = ZnStar.init (z 31)
      val sub31Quad = hd (AbelianGroup.subgroupList {bound = SOME (z 2), exactIndex = true}
                            (ZnStar.abelianGroup zn31))
      val iw31_2 = NfTables.subcycloIwasawa (z 2, z 31, sub31Quad)

      val zn9 = ZnStar.init (z 9)
      val sub9Full = hd (AbelianGroup.subgroupList {bound = SOME (z 6), exactIndex = true}
                           (ZnStar.abelianGroup zn9))
      val iw9_3 = NfTables.subcycloIwasawa (z 3, z 9, sub9Full)
      val () =
        (Expect.eq IntInf.toString ("reg-hMinus-24-H5-Q2", z 2,
           fn () => NfTables.subcycloHMinus (z 24, sub24_5));
         Expect.eq IntInf.toString ("reg-hMinus-24-H11-Q2", z 2,
           fn () => NfTables.subcycloHMinus (z 24, sub24_11));
         Expect.eq IntInf.toString ("reg-hMinus-24-H7-Q1", z 1,
           fn () => NfTables.subcycloHMinus (z 24, sub24_7));
         Expect.eq IntInf.toString ("reg-hMinus-24-H19-Q2", z 1,
           fn () => NfTables.subcycloHMinus (z 24, sub24_19));
         Expect.eq Int.toString ("reg-iw-31-p2-lambda", 7, fn () => #lambda iw31_2);
         Expect.eq Int.toString ("reg-iw-31-p2-mu", 0, fn () => #mu iw31_2);
         Expect.eq Int.toString ("reg-iw-31-p2-nu", ~11, fn () => #nu iw31_2);
         Expect.eq Int.toString ("reg-iw-9-p3-lambda", 0, fn () => #lambda iw9_3);
         Expect.eq Int.toString ("reg-iw-9-p3-mu", 0, fn () => #mu iw9_3);
         Expect.eq Int.toString ("reg-iw-9-p3-nu", 0, fn () => #nu iw9_3);
         expectMathError ("reg-nfList-bad-C0", MathError.Unsupported,
           fn () => NfTables.nfList {groupName = "C0", discMin = z 1, discMax = z 100,
                                     onlyReal = NONE, dataHook = NONE});
         expectMathError ("reg-nfList-bad-C3XYZ", MathError.Unsupported,
           fn () => NfTables.nfList {groupName = "C3XYZ", discMin = z 1, discMax = z 100,
                                     onlyReal = NONE, dataHook = NONE});
         expectMathError ("reg-nfList-C2-huge-budget", MathError.Budget,
           fn () => NfTables.nfList {groupName = "C2", discMin = z 1,
                                     discMax = IntInf.<< (z 1, 0w80),
                                     onlyReal = NONE, dataHook = NONE}))
    in
      ()
    end

  val tests =
    Test.describe "math/nf/bnf_quad_thue"
      [Test.it "bnf-fields-and-certify" testBnfFieldsAndCertify,
       Test.it "bnf-units-sunits-principality" testUnitsSUnitsAndPrincipality,
       Test.it "bnf-sign-narrow-norms" testSignNarrowAndNorms,
       Test.it "bnf-module-log-zeta" testModuleLogAndZeta,
       Test.it "quad-field" testQuadField,
       Test.it "thue-solver" testThueSolver,
       Test.it "audit-regressions" testAuditRegressions]
end

structure BnfQuadThueTestMain =
  Main (struct val name = "math/nf/bnf_quad_thue" val tests = BnfQuadThueTest.tests end)
val () = BnfQuadThueTestMain.main ()
