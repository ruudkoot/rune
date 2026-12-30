(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/group *)
(* Pillar 1 Milestones P1.M3b (`MatGroupInf`, H68) & P1.M5b (`FpQuotients`, H80)
   acceptance and live GAP 4.12.1 cross-check suite. *)

structure InfQuotTest =
struct
  val bdg = GroupBudget.default
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun expectIntInf (label : string, actual : IntInf.int, expected : IntInf.int) : unit =
    Expect.that
      (label ^ " (got " ^ IntInf.toString actual ^ ", expected " ^ IntInf.toString expected ^ ")",
       actual = expected)

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.that
      (label ^ " (got " ^ Int.toString actual ^ ", expected " ^ Int.toString expected ^ ")",
       actual = expected)

  fun intListShow (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun expectIntList (label : string, actual : int list, expected : int list) : unit =
    Expect.that
      (label ^ " (got " ^ intListShow actual ^ ", expected " ^ intListShow expected ^ ")",
       actual = expected)

  fun mkRatMat (rows : (int * int) list list) : RatMat.t =
    RatMat.fromRows
      (Vector.fromList
        (List.map (fn r => Vector.fromList (List.map (fn (a, b) => Rational.make (z a, z b)) r)) rows))

  fun mkRatIntMat (rows : int list list) : RatMat.t =
    mkRatMat (List.map (fn r => List.map (fn x => (x, 1)) r) rows)

  fun ratInv (m : RatMat.t) : RatMat.t =
    case RatMat.invOpt m of
      SOME iv => iv
    | NONE => raise Fail "singular test matrix"

  fun conjRat (p : RatMat.t, m : RatMat.t) : RatMat.t =
    RatMat.mul (RatMat.mul (p, m), ratInv p)

  (* ---- 1. MatGroupInf: construction, inspection, unipotency, congruence hom, finiteness ---- *)
  fun testMatGroupInfBasicAndFinite () =
    let
      (* Finite D_6 (order 12) in GL(2, Q), conjugated by fractional matrix with denominator 3 *)
      val r6 = mkRatIntMat [[1, ~1], [1, 0]]    (* order 6: x^2 - x + 1 = 0 *)
      val sRefl = mkRatIntMat [[0, 1], [1, 0]]  (* order 2: s*r*s = r^-1 *)
      val pConj2 = mkRatMat [[(3, 1), (1, 3)], [(1, 1), (2, 1)]]
      val d6Gens = [conjRat (pConj2, r6), conjRat (pConj2, sRefl)]
      val gD6 = MatGroupInf.fromRatGens (2, d6Gens)

      (* Finite B_3 (signed permutation matrices, order 48) in GL(3, Q) conjugated by non-integral matrix *)
      val b3a = mkRatIntMat [[0, 1, 0], [0, 0, 1], [1, 0, 0]]
      val b3b = mkRatIntMat [[0, 1, 0], [1, 0, 0], [0, 0, 1]]
      val b3c = mkRatIntMat [[~1, 0, 0], [0, 1, 0], [0, 0, 1]]
      val pConj3 = mkRatMat [[(2, 1), (1, 3), (0, 1)], [(0, 1), (1, 1), (1, 2)], [(1, 1), (0, 1), (3, 1)]]
      val b3Gens = List.map (fn m => conjRat (pConj3, m)) [b3a, b3b, b3c]
      val gB3 = MatGroupInf.fromRatGens (3, b3Gens)

      (* Discrete Heisenberg H_3(Z) in GL(3, Z), plus a non-triangular conjugate *)
      val h1 = mkRatIntMat [[1, 1, 0], [0, 1, 0], [0, 0, 1]]
      val h2 = mkRatIntMat [[1, 0, 0], [0, 1, 1], [0, 0, 1]]
      val gHeis = MatGroupInf.fromRatGens (3, [h1, h2])
      val gHeisConj = MatGroupInf.fromRatGens (3, [conjRat (pConj3, h1), conjRat (pConj3, h2)])

      (* Non-soluble Sanov / SL(2, Z) subgroup: <[[1,2],[0,1]], [[1,0],[2,1]]> *)
      val sl1 = mkRatIntMat [[1, 2], [0, 1]]
      val sl2 = mkRatIntMat [[1, 0], [2, 1]]
      val gSanov = MatGroupInf.fromRatGens (2, [sl1, sl2])

      (* Abelian diagonal infinite group *)
      val diag1 = mkRatIntMat [[2, 0], [0, 3]]
      val diag2 = mkRatIntMat [[5, 0], [0, 1]]
      val gDiag = MatGroupInf.fromRatGens (2, [diag1, diag2])

      (* Congruence hom checks *)
      val (cD6, redD6) = MatGroupInf.congruenceHomRat bdg gD6
      val (cB3, _) = MatGroupInf.congruenceHomRat bdg gB3
      val (cHeis, redHeis) = MatGroupInf.congruenceHomRat bdg gHeis
      val (cSanov, _) = MatGroupInf.congruenceHomRat bdg gSanov

      (* Matrix with denominator divisible by #prime cD6 must raise Domain under redD6 *)
      val badDenMat = RatMat.fromRows (Vector.fromList [
        Vector.fromList [Rational.make (oneI, #prime cD6), Rational.zero],
        Vector.fromList [Rational.zero, Rational.one]
      ])

      (* General field Q(t) finiteness tests via RatFunc *)
      val qCtx = RingCtx.ratFieldCtx
      val qtCtx = RatFunc.fieldCtx qCtx
      val oneP = Vector.fromList [Rational.one]
      val tP = Vector.fromList [Rational.zero, Rational.one]
      val zeroRf = RatFunc.make qCtx (Vector.fromList [], oneP)
      val oneRf = RatFunc.make qCtx (oneP, oneP)
      val negOneRf = RatFunc.neg qCtx oneRf
      val tRf = RatFunc.make qCtx (tP, oneP)
      val negTRf = RatFunc.neg qCtx tRf

      (* Finite S_3 in GL(2, Q(t)) conjugated by [[1, t], [0, 1]] *)
      val matP_t : Rational.t RatFunc.rfrac MatCtx.mat =
        Vector.fromList [Vector.fromList [oneRf, tRf], Vector.fromList [zeroRf, oneRf]]
      val matPInv_t : Rational.t RatFunc.rfrac MatCtx.mat =
        Vector.fromList [Vector.fromList [oneRf, negTRf], Vector.fromList [zeroRf, oneRf]]
      val s3a_t : Rational.t RatFunc.rfrac MatCtx.mat =
        Vector.fromList [Vector.fromList [zeroRf, negOneRf], Vector.fromList [oneRf, negOneRf]]
      val s3b_t : Rational.t RatFunc.rfrac MatCtx.mat =
        Vector.fromList [Vector.fromList [zeroRf, oneRf], Vector.fromList [oneRf, zeroRf]]
      val qtRing = #ring qtCtx
      fun qtConj m = MatCtx.mul qtRing (MatCtx.mul qtRing (matP_t, m), matPInv_t)
      val gS3Qt = MatGroupInf.fromGens (qtCtx, 2, [qtConj s3a_t, qtConj s3b_t])
      val gUnipQt = MatGroupInf.fromGens (qtCtx, 2, [matP_t])

      (* Specialization Q(t) -> F_p by evaluating at t = 2 and reducing mod p *)
      fun reduceQtMod (rf : Rational.t RatFunc.rfrac, p : IntInf.int) : IntInf.int option =
        let
          val qValOpt = (SOME (RatFunc.eval qCtx (rf, Rational.fromInt 2))) handle MathError.Error _ => NONE
        in
          case qValOpt of
            NONE => NONE
          | SOME qv =>
              let val den = Rational.den qv in
                if IntInf.rem (den, p) = zeroI then NONE
                else
                  let
                    val {u, ...} = FactorInt.gcdExt (den, p)
                    val r = IntInf.rem (IntInf.* (Rational.num qv, u), p)
                  in
                    SOME (if IntInf.< (r, zeroI) then IntInf.+ (r, p) else r)
                  end
              end
        end
    in
      (* Domain / Singular validation *)
      expectMathError ("fromRatGens negative degree raises Domain", MathError.Domain,
        fn () => MatGroupInf.fromRatGens (~1, []));
      expectMathError ("fromRatGens singular raises Singular", MathError.Singular,
        fn () => MatGroupInf.fromRatGens (2, [mkRatIntMat [[1, 2], [2, 4]]]));
      expectMathError ("fromRatGens wrong size raises Domain", MathError.Domain,
        fn () => MatGroupInf.fromRatGens (3, [mkRatIntMat [[1, 0], [0, 1]]]));

      (* Inspection, isAbelian, isUnipotent *)
      expectInt ("degree D6 = 2", MatGroupInf.degree gD6, 2);
      expectInt ("#generators D6 = 2", List.length (MatGroupInf.generators gD6), 2);
      Expect.that ("gDiag isAbelian", MatGroupInf.isAbelian gDiag);
      Expect.that ("gD6 not isAbelian", not (MatGroupInf.isAbelian gD6));
      Expect.that ("gHeis isUnipotent", MatGroupInf.isUnipotent gHeis);
      Expect.that ("gHeisConj (non-triangular basis) isUnipotent", MatGroupInf.isUnipotent gHeisConj);
      Expect.that ("gD6 not isUnipotent", not (MatGroupInf.isUnipotent gD6));
      Expect.that ("gSanov not isUnipotent", not (MatGroupInf.isUnipotent gSanov));
      Expect.that ("gUnipQt over Q(t) isUnipotent", MatGroupInf.isUnipotent gUnipQt);

      (* Congruence homs *)
      Expect.that ("D6 congruence prime >= 3 and odd",
        IntInf.>= (#prime cD6, z 3) andalso Prime.isPrime (#prime cD6));
      expectIntInf ("D6 congruence imageOrder = 12", #imageOrder cD6, z 12);
      Expect.that ("D6 congruence isIsomorphism = true", #isIsomorphism cD6);
      expectMathError ("redD6 on bad denominator raises Domain", MathError.Domain,
        fn () => redD6 badDenMat);
      (* Verify congruence map preserves multiplication on generators *)
      let
        val g0 = List.nth (d6Gens, 0)
        val g1 = List.nth (d6Gens, 1)
        val pD6 = #prime cD6
        val lhs = redD6 (RatMat.mul (g0, g1))
        val rhsRaw = IntMat.mul (redD6 g0, redD6 g1)
        val rhs = IntMat.tabulate (2, 2, fn (i, j) => IntInf.rem (IntMat.sub (rhsRaw, i, j), pD6))
      in
        Expect.that ("redD6(g0 * g1) = redD6(g0) * redD6(g1) mod p", lhs = rhs)
      end;

      expectIntInf ("B3 congruence imageOrder = 48", #imageOrder cB3, z 48);
      Expect.that ("B3 congruence isIsomorphism = true", #isIsomorphism cB3);

      expectIntInf ("Heisenberg mod 3 imageOrder = 27", #imageOrder cHeis, z 27);
      Expect.that ("Heisenberg congruence isIsomorphism = false", not (#isIsomorphism cHeis));
      Expect.that ("Heisenberg redHeis(I) = I", redHeis (RatMat.identity 3) = IntMat.identity 3);
      Expect.that ("Sanov congruence isIsomorphism = false", not (#isIsomorphism cSanov));

      (* Finiteness and orders over Q *)
      Expect.that ("isFiniteRat D6 = Decided true",
        MatGroupInf.isFiniteRat bdg gD6 = MathError.Decided true);
      Expect.that ("finiteOrderRat D6 = Decided (SOME 12)",
        MatGroupInf.finiteOrderRat bdg gD6 = MathError.Decided (SOME (z 12)));
      Expect.that ("finiteOrderRat B3 = Decided (SOME 48)",
        MatGroupInf.finiteOrderRat bdg gB3 = MathError.Decided (SOME (z 48)));
      Expect.that ("isFiniteRat Heis = Decided false",
        MatGroupInf.isFiniteRat bdg gHeis = MathError.Decided false);
      Expect.that ("finiteOrderRat Heis = Decided NONE",
        MatGroupInf.finiteOrderRat bdg gHeis = MathError.Decided NONE);
      Expect.that ("isFiniteRat Sanov = Decided false",
        MatGroupInf.isFiniteRat bdg gSanov = MathError.Decided false);

      (* General-field finiteness over Q(t) *)
      Expect.that ("isFinite S_3 over Q(t) = Decided true",
        MatGroupInf.isFinite bdg (gS3Qt, reduceQtMod) = MathError.Decided true);
      Expect.that ("isFinite unipotent over Q(t) = Decided false",
        MatGroupInf.isFinite bdg (gUnipQt, reduceQtMod) = MathError.Decided false)
    end

  (* ---- 2. MatGroupInf Polenta: solubility, nilpotency, complete reducibility, GPC & Perm reps ---- *)
  fun testMatGroupInfPolenta () =
    let
      (* Finite D_6 conjugate (order 12, soluble, non-nilpotent, completely reducible) *)
      val r6 = mkRatIntMat [[1, ~1], [1, 0]]
      val sRefl = mkRatIntMat [[0, 1], [1, 0]]
      val pConj2 = mkRatMat [[(3, 1), (1, 3)], [(1, 1), (2, 1)]]
      val d6Gens = [conjRat (pConj2, r6), conjRat (pConj2, sRefl)]
      val gD6 = MatGroupInf.fromRatGens (2, d6Gens)

      (* Finite D_4 (order 8, nilpotent) *)
      val d4Gens = [mkRatIntMat [[0, 1], [~1, 0]], mkRatIntMat [[1, 0], [0, ~1]]]
      val gD4 = MatGroupInf.fromRatGens (2, d4Gens)

      (* Discrete Heisenberg H_3(Z) (infinite, unipotent -> soluble, nilpotent, Hirsch 3) *)
      val h1 = mkRatIntMat [[1, 1, 0], [0, 1, 0], [0, 0, 1]]
      val h2 = mkRatIntMat [[1, 0, 0], [0, 1, 1], [0, 0, 1]]
      val gHeis = MatGroupInf.fromRatGens (3, [h1, h2])

      (* Infinite dihedral D_inf = <[[-1,0],[0,1]], [[1,1],[0,1]]> (soluble, non-nilpotent, polycyclic Hirsch 1) *)
      val di1 = mkRatIntMat [[~1, 0], [0, 1]]
      val di2 = mkRatIntMat [[1, 1], [0, 1]]
      val gDInf = MatGroupInf.fromRatGens (2, [di1, di2])

      (* Klein bottle group in GL(3, Z): a^-1 * b * a = b^-1 (soluble, non-nilpotent, torsion-free Hirsch 2!) *)
      val kbA = mkRatIntMat [[~1, 0, 0], [0, 1, 0], [0, 1, 1]]
      val kbB = mkRatIntMat [[1, 0, 0], [0, 1, 0], [1, 0, 1]]
      val gKlein = MatGroupInf.fromRatGens (3, [kbA, kbB])

      (* Hyperbolic affine Z |x Z^2 in GL(3, Z) with irrational-eigenvalue unimodular [[2,1],[1,1]] (Hirsch 3!) *)
      val hypA = mkRatIntMat [[2, 1, 0], [1, 1, 0], [0, 0, 1]]
      val hypT1 = mkRatIntMat [[1, 0, 0], [0, 1, 0], [1, 0, 1]]
      val hypT2 = mkRatIntMat [[1, 0, 0], [0, 1, 0], [0, 1, 1]]
      val gHyp = MatGroupInf.fromRatGens (3, [hypA, hypT1, hypT2])

      (* Affine soluble non-polycyclic BS(1, 2) = <[[2,0],[0,1]], [[1,1],[0,1]]> *)
      val bsA = mkRatIntMat [[2, 0], [0, 1]]
      val bsB = mkRatIntMat [[1, 1], [0, 1]]
      val gBS12 = MatGroupInf.fromRatGens (2, [bsA, bsB])

      (* Semisimple infinite non-nilpotent D_inf = <diag(2, 1/2), [[0,1],[1,0]]> *)
      val ssA = mkRatMat [[(2, 1), (0, 1)], [(0, 1), (1, 2)]]
      val ssB = mkRatIntMat [[0, 1], [1, 0]]
      val gSsDInf = MatGroupInf.fromRatGens (2, [ssA, ssB])

      (* Mixed semisimple+unipotent NILPOTENT (non-abelian, non-unipotent!):
         g1 = [[2,0,0],[0,2,1],[0,0,2]] = 2I * [[1,0,0],[0,1,1/2],[0,0,1]], g2 = [[1,1,0],[0,1,0],[0,0,1]] *)
      val mxNilp1 = mkRatIntMat [[2, 0, 0], [0, 2, 1], [0, 0, 2]]
      val mxNilp2 = mkRatIntMat [[1, 1, 0], [0, 1, 0], [0, 0, 1]]
      val gMixNilp = MatGroupInf.fromRatGens (3, [mxNilp1, mxNilp2])

      (* Mixed semisimple+unipotent NON-NILPOTENT: s1 = diag(2,1,1) fails to commute with u2 *)
      val mxNonNilp1 = mkRatIntMat [[2, 0, 0], [0, 1, 1], [0, 0, 1]]
      val gMixNonNilp = MatGroupInf.fromRatGens (3, [mxNonNilp1, mxNilp2])

      (* Trivial & degree-0 boundary cases *)
      val gDeg0 = MatGroupInf.fromRatGens (0, [])
      val gTriv3 = MatGroupInf.fromRatGens (3, [RatMat.identity 3])

      (* Non-soluble Sanov group in SL(2, Z) *)
      val sl1 = mkRatIntMat [[1, 2], [0, 1]]
      val sl2 = mkRatIntMat [[1, 0], [2, 1]]
      val gSanov = MatGroupInf.fromRatGens (2, [sl1, sl2])

      (* Infinite abelian diagonal group (completely reducible, nilpotent, Hirsch 2) *)
      val gDiag = MatGroupInf.fromRatGens (2, [mkRatIntMat [[2, 0], [0, 3]], mkRatIntMat [[5, 0], [0, 1]]])

      (* Helper: verify GPC homomorphism on generator pairs & preimages *)
      fun verifyGpcHom (label : string, gens : RatMat.t list, grp : GpcGroup.t,
                        hom : (RatMat.t, IntInf.int vector) MathMap.hom) : unit =
        let
          val () = Expect.that (label ^ " isConsistent", GpcGroup.isConsistent bdg grp)
          fun toElt m = GpcGroup.fromExponents (grp, MathMap.applyHom (hom, m))
          val () =
            List.app (fn x =>
              let
                val ev = MathMap.applyHom (hom, x)
                val pre = MathMap.preimageHom (hom, ev)
              in
                Expect.that (label ^ " preimage(hom(x)) = x", pre = SOME x)
              end) gens
          fun checkPairs [] = ()
            | checkPairs (x :: xs) =
                (List.app (fn y =>
                  let
                    val lhs = toElt (RatMat.mul (x, y))
                    val rhs = GpcGroup.mul bdg (grp, toElt x, toElt y)
                  in
                    Expect.that (label ^ " hom(x*y) = hom(x)*hom(y)", lhs = rhs)
                  end) (x :: xs);
                 checkPairs xs)
        in
          checkPairs gens
        end
    in
      (* Solubility *)
      Expect.that ("isSolubleRat D6 = true", MatGroupInf.isSolubleRat bdg gD6 = MathError.Decided true);
      Expect.that ("isSolubleRat Heis = true", MatGroupInf.isSolubleRat bdg gHeis = MathError.Decided true);
      Expect.that ("isSolubleRat D_inf = true", MatGroupInf.isSolubleRat bdg gDInf = MathError.Decided true);
      Expect.that ("isSolubleRat Klein = true", MatGroupInf.isSolubleRat bdg gKlein = MathError.Decided true);
      Expect.that ("isSolubleRat Hyp(Z|x Z^2) = true", MatGroupInf.isSolubleRat bdg gHyp = MathError.Decided true);
      Expect.that ("isSolubleRat BS(1,2) = true", MatGroupInf.isSolubleRat bdg gBS12 = MathError.Decided true);
      Expect.that ("isSolubleRat Sanov SL(2,Z) = false", MatGroupInf.isSolubleRat bdg gSanov = MathError.Decided false);

      (* Nilpotency *)
      Expect.that ("isNilpotentRat D6 = false", MatGroupInf.isNilpotentRat bdg gD6 = MathError.Decided false);
      Expect.that ("isNilpotentRat D4 = true", MatGroupInf.isNilpotentRat bdg gD4 = MathError.Decided true);
      Expect.that ("isNilpotentRat Heis = true", MatGroupInf.isNilpotentRat bdg gHeis = MathError.Decided true);
      Expect.that ("isNilpotentRat D_inf = false", MatGroupInf.isNilpotentRat bdg gDInf = MathError.Decided false);
      Expect.that ("isNilpotentRat Klein = false", MatGroupInf.isNilpotentRat bdg gKlein = MathError.Decided false);
      Expect.that ("isNilpotentRat Hyp = false", MatGroupInf.isNilpotentRat bdg gHyp = MathError.Decided false);
      Expect.that ("isNilpotentRat BS(1,2) = false", MatGroupInf.isNilpotentRat bdg gBS12 = MathError.Decided false);
      Expect.that ("isNilpotentRat semisimple D_inf = false", MatGroupInf.isNilpotentRat bdg gSsDInf = MathError.Decided false);
      Expect.that ("isNilpotentRat mixed Jordan nilpotent = true", MatGroupInf.isNilpotentRat bdg gMixNilp = MathError.Decided true);
      Expect.that ("isSolubleRat mixed Jordan nilpotent = true", MatGroupInf.isSolubleRat bdg gMixNilp = MathError.Decided true);
      Expect.that ("isNilpotentRat mixed Jordan non-nilpotent = false", MatGroupInf.isNilpotentRat bdg gMixNonNilp = MathError.Decided false);
      Expect.that ("isSolubleRat mixed Jordan non-nilpotent = true", MatGroupInf.isSolubleRat bdg gMixNonNilp = MathError.Decided true);
      Expect.that ("isNilpotentRat Sanov = false", MatGroupInf.isNilpotentRat bdg gSanov = MathError.Decided false);
      Expect.that ("isNilpotentRat Diag = true", MatGroupInf.isNilpotentRat bdg gDiag = MathError.Decided true);
      Expect.that ("deg 0 finite/soluble/nilpotent/CR",
        MatGroupInf.isFiniteRat bdg gDeg0 = MathError.Decided true
        andalso MatGroupInf.isSolubleRat bdg gDeg0 = MathError.Decided true
        andalso MatGroupInf.isNilpotentRat bdg gDeg0 = MathError.Decided true
        andalso MatGroupInf.isCompletelyReducibleRat bdg gDeg0 = MathError.Decided true);
      Expect.that ("trivial deg 3 order = SOME 1",
        MatGroupInf.finiteOrderRat bdg gTriv3 = MathError.Decided (SOME oneI));

      (* Complete reducibility *)
      Expect.that ("isCompletelyReducibleRat D6 = true", MatGroupInf.isCompletelyReducibleRat bdg gD6 = MathError.Decided true);
      Expect.that ("isCompletelyReducibleRat Diag = true", MatGroupInf.isCompletelyReducibleRat bdg gDiag = MathError.Decided true);
      Expect.that ("isCompletelyReducibleRat Sanov = true", MatGroupInf.isCompletelyReducibleRat bdg gSanov = MathError.Decided true);
      Expect.that ("isCompletelyReducibleRat Heis = false", MatGroupInf.isCompletelyReducibleRat bdg gHeis = MathError.Decided false);
      Expect.that ("isCompletelyReducibleRat BS(1,2) = false", MatGroupInf.isCompletelyReducibleRat bdg gBS12 = MathError.Decided false);

      (* Polycyclic presentations (`toGpcGroupRat`) *)
      (case MatGroupInf.toGpcGroupRat bdg gHeis of
         MathError.Decided (SOME {group, hom}) =>
           (expectInt ("Heis Hirsch = 3", GpcGroup.hirschNumber group, 3);
            Expect.that ("Heis Gpc isNilpotent", GpcGroup.isNilpotent bdg group);
            Expect.that ("Heis Gpc not isAbelian", not (GpcGroup.isAbelian group));
            Expect.that ("Heis Gpc isTorsionFree", GpcGroup.isTorsionFree bdg group);
            verifyGpcHom ("Heis", [h1, h2], group, hom))
       | _ => raise Fail "toGpcGroupRat Heis failed");

      (case MatGroupInf.toGpcGroupRat bdg gKlein of
         MathError.Decided (SOME {group, hom}) =>
           (expectInt ("Klein Hirsch = 2", GpcGroup.hirschNumber group, 2);
            Expect.that ("Klein Gpc not isNilpotent", not (GpcGroup.isNilpotent bdg group));
            Expect.that ("Klein Gpc isTorsionFree", GpcGroup.isTorsionFree bdg group);
            verifyGpcHom ("Klein", [kbA, kbB], group, hom))
       | _ => raise Fail "toGpcGroupRat Klein failed");

      (case MatGroupInf.toGpcGroupRat bdg gDInf of
         MathError.Decided (SOME {group, hom}) =>
           (expectInt ("D_inf Hirsch = 1", GpcGroup.hirschNumber group, 1);
            Expect.that ("D_inf Gpc not isNilpotent", not (GpcGroup.isNilpotent bdg group));
            verifyGpcHom ("D_inf", [di1, di2], group, hom))
       | _ => raise Fail "toGpcGroupRat D_inf failed");

      (case MatGroupInf.toGpcGroupRat bdg gHyp of
         MathError.Decided (SOME {group, hom}) =>
           (expectInt ("Hyp(Z|x Z^2) Hirsch = 3", GpcGroup.hirschNumber group, 3);
            Expect.that ("Hyp Gpc not isNilpotent", not (GpcGroup.isNilpotent bdg group));
            verifyGpcHom ("Hyp", [hypA, hypT1, hypT2], group, hom))
       | _ => raise Fail "toGpcGroupRat Hyp failed");

      (case MatGroupInf.toGpcGroupRat bdg gD6 of
         MathError.Decided (SOME {group, hom}) =>
           (expectInt ("D6 Hirsch = 0", GpcGroup.hirschNumber group, 0);
            Expect.that ("D6 Gpc order = SOME 12", GpcGroup.orderOpt group = SOME (z 12));
            verifyGpcHom ("D6", d6Gens, group, hom))
       | _ => raise Fail "toGpcGroupRat D6 failed");

      (case MatGroupInf.toGpcGroupRat bdg gDiag of
         MathError.Decided (SOME {group, hom}) =>
           (expectInt ("Diag Hirsch = 2", GpcGroup.hirschNumber group, 2);
            Expect.that ("Diag Gpc isAbelian", GpcGroup.isAbelian group);
            verifyGpcHom ("Diag", [mkRatIntMat [[2, 0], [0, 3]], mkRatIntMat [[5, 0], [0, 1]]], group, hom))
       | _ => raise Fail "toGpcGroupRat Diag failed");

      (case MatGroupInf.toGpcGroupRat bdg gSsDInf of
         MathError.Decided (SOME {group, hom}) =>
           (expectInt ("Semisimple D_inf Hirsch = 1", GpcGroup.hirschNumber group, 1);
            Expect.that ("Semisimple D_inf Gpc not isNilpotent", not (GpcGroup.isNilpotent bdg group));
            verifyGpcHom ("SsDInf", [ssA, ssB], group, hom))
       | _ => raise Fail "toGpcGroupRat SsDInf failed");

      (case MatGroupInf.toGpcGroupRat bdg gMixNilp of
         MathError.Decided (SOME {group, hom}) =>
           let
             val lcs = GpcGroup.lowerCentralSeries bdg group
           in
             expectInt ("MixNilp Hirsch = 3", GpcGroup.hirschNumber group, 3);
             Expect.that ("MixNilp Gpc not isAbelian", not (GpcGroup.isAbelian group));
             Expect.that ("MixNilp Gpc LCS terminates at trivial (class 2)",
               List.length lcs = 3 andalso GpcGroup.orderOpt (List.last lcs) = SOME oneI);
             verifyGpcHom ("MixNilp", [mxNilp1, mxNilp2], group, hom)
           end
       | _ => raise Fail "toGpcGroupRat MixNilp failed");

      (* Non-polycyclic BS(1,2) and non-soluble Sanov return Decided NONE *)
      Expect.that ("toGpcGroupRat BS(1,2) (non-polycyclic) = Decided NONE",
        case MatGroupInf.toGpcGroupRat bdg gBS12 of MathError.Decided NONE => true | _ => false);
      Expect.that ("toGpcGroupRat Sanov (non-soluble) = Decided NONE",
        case MatGroupInf.toGpcGroupRat bdg gSanov of MathError.Decided NONE => true | _ => false);

      (* Faithful permutation rep (`toPermGroupRat`) *)
      (case MatGroupInf.toPermGroupRat bdg gD6 of
         MathError.Decided (SOME {group, iso}) =>
           (expectIntInf ("toPermGroupRat D6 order = 12", PermGroup.order group, z 12);
            Expect.that ("toPermGroupRat D6 iso round-trips on gens",
              MathMap.verifyIsoOn (fn (a, b) => a = b, fn (a, b) => a = b)
                (iso, d6Gens, PermGroup.generators group)))
       | _ => raise Fail "toPermGroupRat D6 failed");

      Expect.that ("toPermGroupRat Heis (infinite) = Decided NONE",
        case MatGroupInf.toPermGroupRat bdg gHeis of MathError.Decided NONE => true | _ => false)
    end

  (* ---- 3. FpQuotients: abelianQuotient & Havas-Newman pQuotient (GAP-verified!) ---- *)
  fun testFpAbelianAndPQuotient () =
    let
      val f2 = FreeGroup.makeNamed ["a", "b"]
      val a = FreeGroup.generator (f2, 1)
      val b = FreeGroup.generator (f2, 2)
      val fpF2 = FpGroup.make (f2, [])
      val ab = FreeGroup.mul (a, b)
      val abInv = FreeGroup.mul (a, FreeGroup.inv b)
      val fpB23 = FpGroup.make (f2, [FreeGroup.pow (a, z 3), FreeGroup.pow (b, z 3),
                                     FreeGroup.pow (ab, z 3), FreeGroup.pow (abInv, z 3)])
      val fpQ8 = FpGroup.make (f2, [FreeGroup.pow (a, z 4),
                                    FreeGroup.mul (FreeGroup.pow (a, z 2), FreeGroup.pow (b, z ~2)),
                                    FreeGroup.mul (FreeGroup.mul (FreeGroup.inv b, a), FreeGroup.mul (b, a))])
      val fpT237 = FpGroup.make (f2, [FreeGroup.pow (a, z 2), FreeGroup.pow (b, z 3), FreeGroup.pow (ab, z 7)])
      val fpMixAb = FpGroup.make (f2, [FreeGroup.mul (FreeGroup.pow (a, z 6), FreeGroup.pow (b, z ~4))])

      fun verifyPcHom (label : string, fp : FpGroup.t, q : PcGroup.t, hom : (FreeGroup.word, PcGroup.elt) MathMap.hom) =
        let
          val idQ = PcGroup.identity q
          val () =
            List.app (fn r =>
              Expect.that (label ^ " relator maps to 1", MathMap.applyHom (hom, r) = idQ))
              (FpGroup.relators fp)
          val g0 = MathMap.applyHom (hom, a)
          val g1 = MathMap.applyHom (hom, b)
          val g01 = MathMap.applyHom (hom, ab)
          val () = Expect.that (label ^ " hom(a*b) = hom(a)*hom(b)", g01 = PcGroup.mul (q, g0, g1))
          val subOrd = PcGroup.order (PcGroup.subgroup (q, [g0, g1]))
        in
          expectIntInf (label ^ " hom is surjective", subOrd, PcGroup.order q)
        end

      (* Abelian quotients *)
      val abF2 = FpQuotients.abelianQuotient fpF2
      val abT237 = FpQuotients.abelianQuotient fpT237
      val abMix = FpQuotients.abelianQuotient fpMixAb

      (* GAP-verified pQuotient on F2, p = 2, class 1, 2, 3 *)
      val pq2c1 = FpQuotients.pQuotient bdg {prime = z 2, pClass = 1, exponentBound = NONE} fpF2
      val pq2c2 = FpQuotients.pQuotient bdg {prime = z 2, pClass = 2, exponentBound = NONE} fpF2
      val pq2c3 = FpQuotients.pQuotient bdg {prime = z 2, pClass = 3, exponentBound = NONE} fpF2

      (* GAP-verified pQuotient on F2, p = 3, class 1, 2 *)
      val pq3c1 = FpQuotients.pQuotient bdg {prime = z 3, pClass = 1, exponentBound = NONE} fpF2
      val pq3c2 = FpQuotients.pQuotient bdg {prime = z 3, pClass = 2, exponentBound = NONE} fpF2

      (* GAP-verified Burnside B(2, 3) = order 27, class 2, ranks [2, 1]: BOTH via relators AND exponentBound! *)
      val pqB23Rel = FpQuotients.pQuotient bdg {prime = z 3, pClass = 3, exponentBound = NONE} fpB23
      val pqB23Exp = FpQuotients.pQuotient bdg {prime = z 3, pClass = 3, exponentBound = SOME (z 3)} fpF2

      (* GAP-verified Q_8 = order 8, class 2, ranks [2, 1] *)
      val pqQ8 = FpQuotients.pQuotient bdg {prime = z 2, pClass = 3, exponentBound = NONE} fpQ8

      (* Redundant-generator cyclic lift test: <a, b | a^2 * b^-1> ~= Z => p=2 class 3 MUST be C_8 with b |-> a^2 <> 1! *)
      val fpRedundCyc = FpGroup.make (f2, [FreeGroup.mul (FreeGroup.pow (a, z 2), FreeGroup.inv b)])
      val pqRedund = FpQuotients.pQuotient bdg {prime = z 2, pClass = 3, exponentBound = NONE} fpRedundCyc
    in
      (* Abelian checks *)
      expectInt ("ab(F2) freeRank = 2", AbelianGroup.freeRank (#quot abF2), 2);
      Expect.that ("ab(F2) invariants = []", List.null (AbelianGroup.invariants (#quot abF2)));
      expectInt ("ab(T237) freeRank = 0", AbelianGroup.freeRank (#quot abT237), 0);
      Expect.that ("ab(T237) invariants = [] (perfect)", List.null (AbelianGroup.invariants (#quot abT237)));
      expectInt ("ab(a^6 b^-4) freeRank = 1", AbelianGroup.freeRank (#quot abMix), 1);
      Expect.that ("ab(a^6 b^-4) invariants = [2]", AbelianGroup.invariants (#quot abMix) = [z 2]);
      let
        val ha = MathMap.applyHom (#hom abMix, a)
        val hb = MathMap.applyHom (#hom abMix, b)
        val hab = MathMap.applyHom (#hom abMix, ab)
      in
        Expect.that ("abMix hom law", hab = AbelianGroup.add (#quot abMix, ha, hb))
      end;

      (* pQuotient F2 p=2 checks against GAP EpimorphismPGroup *)
      expectIntInf ("pQuotient(F2, 2, 1) order = 4", PcGroup.order (#quot pq2c1), z 4);
      expectIntList ("pQuotient(F2, 2, 1) ranks = [2]", #classRanks pq2c1, [2]);
      verifyPcHom ("F2,2,1", fpF2, #quot pq2c1, #hom pq2c1);

      expectIntInf ("pQuotient(F2, 2, 2) order = 32", PcGroup.order (#quot pq2c2), z 32);
      expectIntList ("pQuotient(F2, 2, 2) ranks = [2, 3]", #classRanks pq2c2, [2, 3]);
      verifyPcHom ("F2,2,2", fpF2, #quot pq2c2, #hom pq2c2);

      expectIntInf ("pQuotient(F2, 2, 3) order = 1024", PcGroup.order (#quot pq2c3), z 1024);
      expectInt ("pQuotient(F2, 2, 3) pClass = 3", #pClass pq2c3, 3);
      expectIntList ("pQuotient(F2, 2, 3) ranks = [2, 3, 5]", #classRanks pq2c3, [2, 3, 5]);
      verifyPcHom ("F2,2,3", fpF2, #quot pq2c3, #hom pq2c3);

      (* pQuotient F2 p=3 checks against GAP *)
      expectIntInf ("pQuotient(F2, 3, 1) order = 9", PcGroup.order (#quot pq3c1), z 9);
      expectIntInf ("pQuotient(F2, 3, 2) order = 243", PcGroup.order (#quot pq3c2), z 243);
      expectIntList ("pQuotient(F2, 3, 2) ranks = [2, 3]", #classRanks pq3c2, [2, 3]);
      verifyPcHom ("F2,3,2", fpF2, #quot pq3c2, #hom pq3c2);

      (* Burnside B(2,3) checks against GAP (order 27, class 2, ranks [2, 1]) *)
      expectIntInf ("pQuotient(B(2,3) rels, 3, 3) order = 27", PcGroup.order (#quot pqB23Rel), z 27);
      expectInt ("pQuotient(B(2,3) rels) pClass = 2", #pClass pqB23Rel, 2);
      expectIntList ("pQuotient(B(2,3) rels) ranks = [2, 1]", #classRanks pqB23Rel, [2, 1]);
      verifyPcHom ("B23Rel", fpB23, #quot pqB23Rel, #hom pqB23Rel);

      expectIntInf ("pQuotient(F2, 3, 3, exp=3) order = 27", PcGroup.order (#quot pqB23Exp), z 27);
      expectInt ("pQuotient(F2, 3, 3, exp=3) pClass = 2", #pClass pqB23Exp, 2);
      expectIntList ("pQuotient(F2, 3, 3, exp=3) ranks = [2, 1]", #classRanks pqB23Exp, [2, 1]);
      verifyPcHom ("B23Exp", fpF2, #quot pqB23Exp, #hom pqB23Exp);

      (* Q_8 checks against GAP (order 8, class 2, ranks [2, 1]) *)
      expectIntInf ("pQuotient(Q8, 2, 3) order = 8", PcGroup.order (#quot pqQ8), z 8);
      expectInt ("pQuotient(Q8, 2, 3) pClass = 2", #pClass pqQ8, 2);
      expectIntList ("pQuotient(Q8, 2, 3) ranks = [2, 1]", #classRanks pqQ8, [2, 1]);
      verifyPcHom ("Q8", fpQ8, #quot pqQ8, #hom pqQ8);

      (* Redundant-generator cyclic lift check: C_8 with hom(b) = hom(a)^2 <> 1 *)
      expectIntInf ("pQuotient(<a,b|a^2=b>, 2, 3) order = 8", PcGroup.order (#quot pqRedund), z 8);
      expectIntList ("pQuotient(<a,b|a^2=b>, 2, 3) ranks = [1, 1, 1]", #classRanks pqRedund, [1, 1, 1]);
      verifyPcHom ("RedundCyc", fpRedundCyc, #quot pqRedund, #hom pqRedund);
      Expect.that ("pQuotient(<a,b|a^2=b>) hom(b) <> 1",
        MathMap.applyHom (#hom pqRedund, b) <> PcGroup.identity (#quot pqRedund));

      (* Validation errors *)
      expectMathError ("pQuotient composite prime raises NotPrime", MathError.NotPrime,
        fn () => FpQuotients.pQuotient bdg {prime = z 4, pClass = 1, exponentBound = NONE} fpF2);
      expectMathError ("pQuotient pClass = 0 raises Domain", MathError.Domain,
        fn () => FpQuotients.pQuotient bdg {prime = z 2, pClass = 0, exponentBound = NONE} fpF2)
    end

  (* ---- 4. FpQuotients: Nickel nilpotentQuotient (GAP `nq`-verified!) ---- *)
  fun testFpNilpotentQuotient () =
    let
      val f2 = FreeGroup.makeNamed ["a", "b"]
      val a = FreeGroup.generator (f2, 1)
      val b = FreeGroup.generator (f2, 2)
      val fpF2 = FpGroup.make (f2, [])
      val ab = FreeGroup.mul (a, b)
      val commAB = FreeGroup.commutator (a, b)

      val fpD4 = FpGroup.make (f2, [FreeGroup.pow (a, z 4), FreeGroup.pow (b, z 2), FreeGroup.pow (ab, z 2)])
      val fpMixed = FpGroup.make (f2, [FreeGroup.pow (commAB, z 2),
                                       FreeGroup.commutator (commAB, a),
                                       FreeGroup.commutator (commAB, b)])

      fun verifyGpcHom (label : string, fp : FpGroup.t, q : GpcGroup.t, hom : (FreeGroup.word, GpcGroup.elt) MathMap.hom) =
        let
          val idQ = GpcGroup.identity q
          val () = Expect.that (label ^ " Gpc isConsistent", GpcGroup.isConsistent bdg q)
          val () =
            List.app (fn r =>
              Expect.that (label ^ " relator maps to 1", MathMap.applyHom (hom, r) = idQ))
              (FpGroup.relators fp)
          val g0 = MathMap.applyHom (hom, a)
          val g1 = MathMap.applyHom (hom, b)
          val g01 = MathMap.applyHom (hom, ab)
        in
          Expect.that (label ^ " hom(a*b) = hom(a)*hom(b)", g01 = GpcGroup.mul bdg (q, g0, g1))
        end

      val nq0 = FpQuotients.nilpotentQuotient bdg {nilpClass = 0} fpF2
      val nq1 = FpQuotients.nilpotentQuotient bdg {nilpClass = 1} fpF2
      val nq2 = FpQuotients.nilpotentQuotient bdg {nilpClass = 2} fpF2
      val nq3 = FpQuotients.nilpotentQuotient bdg {nilpClass = 3} fpF2
      val nqD4 = FpQuotients.nilpotentQuotient bdg {nilpClass = 3} fpD4
      val nqMixed = FpQuotients.nilpotentQuotient bdg {nilpClass = 3} fpMixed
    in
      expectInt ("NQ(F2, 0) Hirsch = 0", GpcGroup.hirschNumber (#quot nq0), 0);
      expectInt ("NQ(F2, 0) nilpClass = 0", #nilpClass nq0, 0);

      expectInt ("NQ(F2, 1) Hirsch = 2", GpcGroup.hirschNumber (#quot nq1), 2);
      Expect.that ("NQ(F2, 1) isAbelian", GpcGroup.isAbelian (#quot nq1));
      verifyGpcHom ("NQ(F2,1)", fpF2, #quot nq1, #hom nq1);

      expectInt ("NQ(F2, 2) (Heisenberg) Hirsch = 3", GpcGroup.hirschNumber (#quot nq2), 3);
      expectInt ("NQ(F2, 2) nilpClass = 2", #nilpClass nq2, 2);
      Expect.that ("NQ(F2, 2) isNilpotent", GpcGroup.isNilpotent bdg (#quot nq2));
      Expect.that ("NQ(F2, 2) not isAbelian", not (GpcGroup.isAbelian (#quot nq2)));
      verifyGpcHom ("NQ(F2,2)", fpF2, #quot nq2, #hom nq2);

      expectInt ("NQ(F2, 3) (free class-3 nilpotent) Hirsch = 5", GpcGroup.hirschNumber (#quot nq3), 5);
      expectInt ("NQ(F2, 3) nilpClass = 3", #nilpClass nq3, 3);
      Expect.that ("NQ(F2, 3) isNilpotent", GpcGroup.isNilpotent bdg (#quot nq3));
      verifyGpcHom ("NQ(F2,3)", fpF2, #quot nq3, #hom nq3);

      expectInt ("NQ(D4, 3) stabilizes at nilpClass = 2", #nilpClass nqD4, 2);
      expectInt ("NQ(D4, 3) Hirsch = 0", GpcGroup.hirschNumber (#quot nqD4), 0);
      Expect.that ("NQ(D4, 3) order = SOME 8", GpcGroup.orderOpt (#quot nqD4) = SOME (z 8));
      verifyGpcHom ("NQ(D4,3)", fpD4, #quot nqD4, #hom nqD4);

      expectInt ("NQ(Mixed, 3) nilpClass = 2", #nilpClass nqMixed, 2);
      expectInt ("NQ(Mixed, 3) Hirsch = 2", GpcGroup.hirschNumber (#quot nqMixed), 2);
      Expect.that ("NQ(Mixed, 3) relOrders = [NONE, NONE, SOME 2]",
        GpcGroup.relOrders (#quot nqMixed) = Vector.fromList [NONE, NONE, SOME (z 2)]);
      verifyGpcHom ("NQ(Mixed,3)", fpMixed, #quot nqMixed, #hom nqMixed);

      expectMathError ("nilpotentQuotient nilpClass = ~1 raises Domain", MathError.Domain,
        fn () => FpQuotients.nilpotentQuotient bdg {nilpClass = ~1} fpF2)
    end

  (* ---- 5. FpQuotients: solubleQuotient (Niemeyer / Plesken-Bruckner) ---- *)
  fun testFpSolubleQuotient () =
    let
      val f2 = FreeGroup.makeNamed ["a", "b"]
      val a = FreeGroup.generator (f2, 1)
      val b = FreeGroup.generator (f2, 2)
      val ab = FreeGroup.mul (a, b)

      val fpS3 = FpGroup.make (f2, [FreeGroup.pow (a, z 2), FreeGroup.pow (b, z 3), FreeGroup.pow (ab, z 2)])
      val fpA4 = FpGroup.make (f2, [FreeGroup.pow (a, z 2), FreeGroup.pow (b, z 3), FreeGroup.pow (ab, z 3)])
      val fpS4 = FpGroup.make (f2, [FreeGroup.pow (a, z 2), FreeGroup.pow (b, z 3), FreeGroup.pow (ab, z 4)])
      val fpF21 = FpGroup.make (f2, [FreeGroup.pow (a, z 3), FreeGroup.pow (b, z 7),
                                     FreeGroup.mul (FreeGroup.conjugate (b, a), FreeGroup.pow (b, z ~2))])
      val fpT237 = FpGroup.make (f2, [FreeGroup.pow (a, z 2), FreeGroup.pow (b, z 3), FreeGroup.pow (ab, z 7)])
      val fpF2 = FpGroup.make (f2, [])

      fun checkSq (label : string, fp : FpGroup.t, opts : FpQuotients.sq_opts, expectedOrd : IntInf.int) =
        case FpQuotients.solubleQuotient bdg opts fp of
          MathError.Decided {quot, hom} =>
            let
              val idQ = PcGroup.identity quot
              val () = expectIntInf (label ^ " order", PcGroup.order quot, expectedOrd)
              val () =
                List.app (fn r =>
                  Expect.that (label ^ " relator maps to 1", MathMap.applyHom (hom, r) = idQ))
                  (FpGroup.relators fp)
              val ga = MathMap.applyHom (hom, a)
              val gb = MathMap.applyHom (hom, b)
              val gab = MathMap.applyHom (hom, ab)
              val () = Expect.that (label ^ " hom law", gab = PcGroup.mul (quot, ga, gb))
              val subOrd = PcGroup.order (PcGroup.subgroup (quot, [ga, gb]))
            in
              expectIntInf (label ^ " surjective", subOrd, expectedOrd)
            end
        | MathError.Undetermined {reason, ...} =>
            raise Fail (label ^ " undetermined: " ^ reason)
    in
      checkSq ("SQ(S3)", fpS3, {orderBound = NONE, primes = SOME [z 2, z 3]}, z 6);
      checkSq ("SQ(A4)", fpA4, {orderBound = NONE, primes = SOME [z 2, z 3]}, z 12);
      checkSq ("SQ(VonDyck 2,3,4 = S4)", fpS4, {orderBound = NONE, primes = SOME [z 2, z 3]}, z 24);
      checkSq ("SQ(VonDyck 2,3,4 default opts = S4)", fpS4, {orderBound = NONE, primes = NONE}, z 24);
      checkSq ("SQ(Frobenius F_21 = C_3 |x C_7)", fpF21, {orderBound = NONE, primes = SOME [z 3, z 7]}, z 21);
      checkSq ("SQ(T237 perfect = 1)", fpT237, {orderBound = NONE, primes = NONE}, z 1);

      (case FpQuotients.solubleQuotient bdg {orderBound = SOME (z 16), primes = SOME [z 2]} fpF2 of
         MathError.Decided {quot, ...} =>
           Expect.that ("SQ(F2, bound=16, p=2) nontrivial and <= 16",
             IntInf.> (PcGroup.order quot, oneI) andalso IntInf.<= (PcGroup.order quot, z 16))
       | MathError.Undetermined {reason, ...} =>
           raise Fail ("SQ(F2, bound=16) undetermined: " ^ reason));

      expectMathError ("solubleQuotient non-prime raises NotPrime", MathError.NotPrime,
        fn () => FpQuotients.solubleQuotient bdg {orderBound = NONE, primes = SOME [z 9]} fpS3);
      expectMathError ("solubleQuotient orderBound=0 raises Domain", MathError.Domain,
        fn () => FpQuotients.solubleQuotient bdg {orderBound = SOME zeroI, primes = NONE} fpS3)
    end

  (* ---- 6. FpQuotients: gQuotients & simpleQuotients (GAP `GQuotients`-verified!) ---- *)
  fun testFpGQuotientsAndSimple () =
    let
      val f2 = FreeGroup.makeNamed ["a", "b"]
      val a = FreeGroup.generator (f2, 1)
      val b = FreeGroup.generator (f2, 2)
      val ab = FreeGroup.mul (a, b)

      val fpF2 = FpGroup.make (f2, [])
      val fpS4 = FpGroup.make (f2, [FreeGroup.pow (a, z 2), FreeGroup.pow (b, z 3), FreeGroup.pow (ab, z 4)])
      val fpT235 = FpGroup.make (f2, [FreeGroup.pow (a, z 2), FreeGroup.pow (b, z 3), FreeGroup.pow (ab, z 5)])
      val fpT237 = FpGroup.make (f2, [FreeGroup.pow (a, z 2), FreeGroup.pow (b, z 3), FreeGroup.pow (ab, z 7)])

      val gS3 = PermGroup.sym 3
      val gA4 = PermGroup.alt 4
      val gS4 = PermGroup.sym 4
      val gA5 = PermGroup.alt 5
      val gPSL27 =
        case AlmostSimple.standardGenerators bdg (AlmostSimple.LieSimple {family = AlmostSimple.FamA, rank = 1, fieldOrder = z 7}) of
          SOME {permGroup, ...} => permGroup
        | NONE => raise Fail "PSL(2,7) std gens unavailable"

      fun verifyGqs (label : string, fp : FpGroup.t, tgt : PermGroup.t, res : FpQuotients.gq_result list) =
        List.app (fn {target, hom, genImages} =>
          let
            val () = expectIntInf (label ^ " target order", PermGroup.order target, PermGroup.order tgt)
            val () =
              List.app (fn r =>
                Expect.that (label ^ " relator maps to id", Perm.isIdentity (MathMap.applyHom (hom, r))))
                (FpGroup.relators fp)
            val subG = PermGroup.fromGens bdg (PermGroup.degree tgt, Vector.foldr op:: [] genImages)
          in
            expectIntInf (label ^ " surjective", PermGroup.order subG, PermGroup.order tgt)
          end) res

      val gqF2S3 = FpQuotients.gQuotients bdg (fpF2, gS3)
      val gqF2A4 = FpQuotients.gQuotients bdg (fpF2, gA4)
      val gqF2A5 = FpQuotients.gQuotients bdg (fpF2, gA5)
      val gqD234S4 = FpQuotients.gQuotients bdg (fpS4, gS4)
      val gqT235A5 = FpQuotients.gQuotients bdg (fpT235, gA5)
      val gqT237A5 = FpQuotients.gQuotients bdg (fpT237, gA5)
      val gqT237PSL27 = FpQuotients.gQuotients bdg (fpT237, gPSL27)

      val sqT237 = FpQuotients.simpleQuotients bdg {minOrder = z 60, maxOrder = z 504} fpT237
      val sqF2_60 = FpQuotients.simpleQuotients bdg {minOrder = z 2, maxOrder = z 60} fpF2

      val tightBdg : GroupBudget.t = {
        math = #math bdg,
        maxCosets = #maxCosets bdg,
        maxBacktrackNodes = 2,
        maxRewriteRules = #maxRewriteRules bdg,
        maxFsaStates = #maxFsaStates bdg,
        maxSubgroups = #maxSubgroups bdg,
        maxCompTreeDepth = #maxCompTreeDepth bdg
      }
    in
      (* Exact GAP GQuotients counts *)
      expectInt ("GQuotients(F2, S3) = 3", List.length gqF2S3, 3);
      verifyGqs ("F2->S3", fpF2, gS3, gqF2S3);
      expectInt ("GQuotients(F2, A4) = 4", List.length gqF2A4, 4);
      verifyGqs ("F2->A4", fpF2, gA4, gqF2A4);
      expectInt ("GQuotients(F2, A5) = 19", List.length gqF2A5, 19);
      verifyGqs ("F2->A5", fpF2, gA5, gqF2A5);
      expectInt ("GQuotients(D234, S4) = 1", List.length gqD234S4, 1);
      verifyGqs ("D234->S4", fpS4, gS4, gqD234S4);
      expectInt ("GQuotients(T235, A5) = 1", List.length gqT235A5, 1);
      verifyGqs ("T235->A5", fpT235, gA5, gqT235A5);
      expectInt ("GQuotients(T237, A5) = 0", List.length gqT237A5, 0);
      expectInt ("GQuotients(T237, PSL(2,7)) = 1", List.length gqT237PSL27, 1);
      verifyGqs ("T237->PSL(2,7)", fpT237, gPSL27, gqT237PSL27);

      (* simpleQuotients on T(2,3,7) in [60, 504] finds Hurwitz groups PSL(2,7) & PSL(2,8)! *)
      expectInt ("simpleQuotients(T237, [60, 504]) count = 2", List.length sqT237, 2);
      Expect.that ("simpleQuotients(T237) names = [PSL(2, 7), PSL(2, 8)]",
        List.map #name sqT237 = ["PSL(2, 7)", "PSL(2, 8)"]);
      Expect.that ("simpleQuotients(T237) orders = [168, 504]",
        List.map (fn r => PermGroup.order (#quot r)) sqT237 = [z 168, z 504]);

      (* simpleQuotients on F2 in [2, 60] finds 19 epimorphisms onto A5 *)
      expectInt ("simpleQuotients(F2, [2, 60]) count = 19", List.length sqF2_60, 19);
      Expect.that ("simpleQuotients(F2, [2, 60]) all named A5 of order 60",
        List.all (fn r => #name r = "A5" andalso PermGroup.order (#quot r) = z 60) sqF2_60);

      (* Budget & Domain error guards *)
      expectMathError ("gQuotients tiny maxBacktrackNodes raises Budget", MathError.Budget,
        fn () => FpQuotients.gQuotients tightBdg (fpF2, gA5));
      expectMathError ("simpleQuotients minOrder < 2 raises Domain", MathError.Domain,
        fn () => FpQuotients.simpleQuotients bdg {minOrder = oneI, maxOrder = z 60} fpF2);
      expectMathError ("simpleQuotients maxOrder < minOrder raises Domain", MathError.Domain,
        fn () => FpQuotients.simpleQuotients bdg {minOrder = z 100, maxOrder = z 60} fpF2)
    end

  val tests =
    Test.describe "math/group/p1_m3b_m5b"
      [Test.it "mat-group-inf-basic-finite"
         (fn () => testMatGroupInfBasicAndFinite () handle MathError.Error e => raise Fail (MathError.format e)),
       Test.it "mat-group-inf-polenta"
         (fn () => testMatGroupInfPolenta () handle MathError.Error e => raise Fail (MathError.format e)),
       Test.it "fp-abelian-and-pquotient"
         (fn () => testFpAbelianAndPQuotient () handle MathError.Error e => raise Fail (MathError.format e)),
       Test.it "fp-nilpotent-quotient"
         (fn () => testFpNilpotentQuotient () handle MathError.Error e => raise Fail (MathError.format e)),
       Test.it "fp-soluble-quotient"
         (fn () => testFpSolubleQuotient () handle MathError.Error e => raise Fail (MathError.format e)),
       Test.it "fp-gquotients-and-simple"
         (fn () => testFpGQuotientsAndSimple () handle MathError.Error e => raise Fail (MathError.format e))]
end

structure InfQuotTestMain =
  Main (struct val name = "math/group/p1_m3b_m5b" val tests = InfQuotTest.tests end)
val () = InfQuotTestMain.main ()
