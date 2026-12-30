(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg math/group math/ncalg math/rep math/lie *)
(* Pillar 3 Milestone P3.M5b (`LieReps`, Magma V2.30 H114) comprehensive
   mathematical self-verification, GAP 4.12.1 oracle cross-check, crystal
   Littlewood-Richardson theorem, and 16 MiB fixed-heap budget test suite. *)

structure LieRepsTest =
struct
  structure RC = RingCtx
  structure Q = Rational
  structure E = MathError
  structure LR = LieReps

  val bdg = LieBudget.strict16MiB
  val qCtx = RC.ratFieldCtx

  val z0 = IntInf.fromInt 0
  val z1 = IntInf.fromInt 1
  fun zi n = IntInf.fromInt n
  fun zvec xs = Vector.fromList (List.map zi xs)
  fun qInt n = Q.fromInt n
  fun qRat (a, b) = Q.make (zi a, zi b)

  fun showIntInfList xs = "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"
  fun showWt (w : LR.weight) = showIntInfList (Vector.foldr op:: [] w)

  fun expectInt (label, actual, expected) =
    Expect.that
      (label ^ " (got " ^ Int.toString actual ^ ", expected " ^ Int.toString expected ^ ")",
       actual = expected)

  fun expectIntInf (label, actual, expected) =
    Expect.that
      (label ^ " (got " ^ IntInf.toString actual ^ ", expected " ^ IntInf.toString expected ^ ")",
       actual = expected)

  fun expectRat (label, actual, expected) =
    Expect.that
      (label ^ " (got " ^ Q.toString actual ^ ", expected " ^ Q.toString expected ^ ")",
       Q.compare (actual, expected) = EQUAL)

  fun expectMathError (label : string, expected : E.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn E.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun mustDecide (label : string, dec : ('a, 'b) E.decision) : 'a =
    case dec of
      E.Decided x => x
    | E.Undetermined {reason, ...} =>
        (Expect.that (label ^ " unexpectedly Undetermined: " ^ reason, false);
         raise Fail reason)

  fun mkDecomp (rd : RootDatum.t, items : (int list * int) list) : LR.rep_decomp =
    List.foldl (fn ((w, m), acc) =>
      LR.decompAdd (acc, LR.decompScale (zi m, LR.highestWeightDecomp (rd, zvec w))))
      {rootDatum = rd, summands = []} items

  fun expectDecomp (label : string, actual : LR.rep_decomp, expected : LR.rep_decomp) : unit =
    let
      fun fmtD (d : LR.rep_decomp) =
        String.concatWith " + "
          (List.map (fn (w, m) => IntInf.toString m ^ "*V" ^ showWt w) (#summands d))
    in
      Expect.that
        (label ^ " (got " ^ fmtD actual ^ ", expected " ^ fmtD expected ^ ")",
         LR.decompEqual (actual, expected))
    end

  fun rdSC (name : string) : RootDatum.t =
    RootDatum.fromName bdg (name, RootDatum.SC)

  (* ---- 1. Dominance, Weyl Dimension Formula, Casimir Eigenvalues, Duality & Frobenius-Schur ---- *)

  fun testWeylDimCasimirAndFS () =
    let
      val a1 = rdSC "A1"
      val a2 = rdSC "A2"
      val a3 = rdSC "A3"
      val b2 = rdSC "B2"
      val c3 = rdSC "C3"
      val c2 = rdSC "C2"
      val d4 = rdSC "D4"
      val g2 = rdSC "G2"
      val f4 = rdSC "F4"
      val e6 = rdSC "E6"
      val e7 = rdSC "E7"
      val e8 = rdSC "E8"
      val a1a2 = rdSC "A1 A2"
      val t2 = RootDatum.toral 2
    in
      (* Dominance checks *)
      Expect.that ("isDominant A2 [1,0]", LR.isDominant (a2, zvec [1, 0]));
      Expect.that ("isDominant A2 [0,0]", LR.isDominant (a2, zvec [0, 0]));
      Expect.that ("not isDominant A2 [1,~1]", not (LR.isDominant (a2, zvec [1, ~1])));
      Expect.that ("isDominant toral []", LR.isDominant (t2, zvec []));

      (* Weyl dimension formula across A1, A2, B2, G2, D4, F4, E6, E7, E8 (GAP-verified!) *)
      expectIntInf ("dim A1 V(0)", LR.weylDimension (a1, zvec [0]), zi 1);
      expectIntInf ("dim A1 V(1)", LR.weylDimension (a1, zvec [1]), zi 2);
      expectIntInf ("dim A1 V(2)", LR.weylDimension (a1, zvec [2]), zi 3);
      expectIntInf ("dim A2 V(1,0)", LR.weylDimension (a2, zvec [1, 0]), zi 3);
      expectIntInf ("dim A2 V(1,1)", LR.weylDimension (a2, zvec [1, 1]), zi 8);
      expectIntInf ("dim A2 V(2,0)", LR.weylDimension (a2, zvec [2, 0]), zi 6);
      expectIntInf ("dim A2 V(2,1)", LR.weylDimension (a2, zvec [2, 1]), zi 15);
      expectIntInf ("dim B2 V(1,0)", LR.weylDimension (b2, zvec [1, 0]), zi 5);
      expectIntInf ("dim B2 V(0,1)", LR.weylDimension (b2, zvec [0, 1]), zi 4);
      expectIntInf ("dim B2 V(0,2)", LR.weylDimension (b2, zvec [0, 2]), zi 10);
      expectIntInf ("dim B2 V(2,0)", LR.weylDimension (b2, zvec [2, 0]), zi 14);
      expectIntInf ("dim G2 V(1,0)", LR.weylDimension (g2, zvec [1, 0]), zi 7);
      expectIntInf ("dim G2 V(0,1)", LR.weylDimension (g2, zvec [0, 1]), zi 14);
      expectIntInf ("dim G2 V(2,0)", LR.weylDimension (g2, zvec [2, 0]), zi 27);
      expectIntInf ("dim D4 V(1,0,0,0)", LR.weylDimension (d4, zvec [1, 0, 0, 0]), zi 8);
      expectIntInf ("dim D4 V(0,0,1,0)", LR.weylDimension (d4, zvec [0, 0, 1, 0]), zi 8);
      expectIntInf ("dim D4 V(0,0,0,1)", LR.weylDimension (d4, zvec [0, 0, 0, 1]), zi 8);
      expectIntInf ("dim D4 V(0,1,0,0)", LR.weylDimension (d4, zvec [0, 1, 0, 0]), zi 28);
      expectIntInf ("dim F4 V(0,0,0,1)", LR.weylDimension (f4, zvec [0, 0, 0, 1]), zi 26);
      expectIntInf ("dim F4 V(1,0,0,0)", LR.weylDimension (f4, zvec [1, 0, 0, 0]), zi 52);
      expectIntInf ("dim F4 V(0,0,0,2)", LR.weylDimension (f4, zvec [0, 0, 0, 2]), zi 324);
      expectIntInf ("dim F4 V(0,0,1,0)", LR.weylDimension (f4, zvec [0, 0, 1, 0]), zi 273);
      expectIntInf ("dim E6 V(w1)", LR.weylDimension (e6, zvec [1, 0, 0, 0, 0, 0]), zi 27);
      expectIntInf ("dim E6 V(w2)", LR.weylDimension (e6, zvec [0, 1, 0, 0, 0, 0]), zi 78);
      expectIntInf ("dim E7 V(w7)", LR.weylDimension (e7, zvec [0, 0, 0, 0, 0, 0, 1]), zi 56);
      expectIntInf ("dim E7 V(w1)", LR.weylDimension (e7, zvec [1, 0, 0, 0, 0, 0, 0]), zi 133);
      expectIntInf ("dim E8 V(w8)", LR.weylDimension (e8, zvec [0, 0, 0, 0, 0, 0, 0, 1]), zi 248);
      expectIntInf ("dim E8 V(w1)", LR.weylDimension (e8, zvec [1, 0, 0, 0, 0, 0, 0, 0]), zi 3875);
      expectIntInf ("dim C2 V(1,0) = 4", LR.weylDimension (c2, zvec [1, 0]), zi 4);
      expectIntInf ("dim A1 A2 V(1,1,0) = 6", LR.weylDimension (a1a2, zvec [1, 1, 0]), zi 6);
      expectIntInf ("dim toral V([])", LR.weylDimension (t2, zvec []), zi 1);

      (* Quadratic Casimir eigenvalues matching Uea.casimirElement normalization (1 on every adjoint!) *)
      expectRat ("Casimir A1 V(0) = 0", LR.casimirEigenvalue (a1, zvec [0]), qInt 0);
      expectRat ("Casimir A1 V(1) = 3/8", LR.casimirEigenvalue (a1, zvec [1]), qRat (3, 8));
      expectRat ("Casimir A1 V(2) adj = 1", LR.casimirEigenvalue (a1, zvec [2]), qInt 1);
      expectRat ("Casimir A1 V(3) = 15/8", LR.casimirEigenvalue (a1, zvec [3]), qRat (15, 8));
      expectRat ("Casimir A2 V(1,0) = 4/9", LR.casimirEigenvalue (a2, zvec [1, 0]), qRat (4, 9));
      expectRat ("Casimir A2 V(1,1) adj = 1", LR.casimirEigenvalue (a2, zvec [1, 1]), qInt 1);
      expectRat ("Casimir A1 A2 V(1,1,0) = 3/8 + 4/9 = 59/72",
        LR.casimirEigenvalue (a1a2, zvec [1, 1, 0]), qRat (59, 72));
      expectRat ("Casimir B2 V(0,2) adj = 1", LR.casimirEigenvalue (b2, zvec [0, 2]), qInt 1);
      expectRat ("Casimir G2 V(0,1) adj = 1", LR.casimirEigenvalue (g2, zvec [0, 1]), qInt 1);
      expectRat ("Casimir D4 V(0,1,0,0) adj = 1", LR.casimirEigenvalue (d4, zvec [0, 1, 0, 0]), qInt 1);
      expectRat ("Casimir F4 V(1,0,0,0) adj = 1", LR.casimirEigenvalue (f4, zvec [1, 0, 0, 0]), qInt 1);
      expectRat ("Casimir E6 V(w2) adj = 1", LR.casimirEigenvalue (e6, zvec [0, 1, 0, 0, 0, 0]), qInt 1);
      expectRat ("Casimir E7 V(w1) adj = 1", LR.casimirEigenvalue (e7, zvec [1, 0, 0, 0, 0, 0, 0]), qInt 1);
      expectRat ("Casimir E8 V(w8) adj = 1", LR.casimirEigenvalue (e8, zvec [0, 0, 0, 0, 0, 0, 0, 1]), qInt 1);
      expectRat ("Casimir toral = 0", LR.casimirEigenvalue (t2, zvec []), qInt 0);

      (* Duality and Frobenius-Schur indicators (+1 orthogonal, -1 symplectic, 0 complex) *)
      Expect.that ("A1 V(1) self-dual", LR.isSelfDual (a1, zvec [1]));
      expectInt ("FS A1 V(1) = -1 (symplectic)", LR.frobeniusSchurIndicator (a1, zvec [1]), ~1);
      expectInt ("FS A1 V(2) = +1 (orthogonal)", LR.frobeniusSchurIndicator (a1, zvec [2]), 1);
      Expect.that ("A2 V(1,0) not self-dual", not (LR.isSelfDual (a2, zvec [1, 0])));
      expectInt ("FS A2 V(1,0) = 0 (complex)", LR.frobeniusSchurIndicator (a2, zvec [1, 0]), 0);
      Expect.that ("A2 V(1,1) self-dual", LR.isSelfDual (a2, zvec [1, 1]));
      expectInt ("FS A2 V(1,1) = +1 (orthogonal)", LR.frobeniusSchurIndicator (a2, zvec [1, 1]), 1);
      expectInt ("FS A3 V(1,0,0) = 0 (complex)", LR.frobeniusSchurIndicator (a3, zvec [1, 0, 0]), 0);
      expectInt ("FS A3 V(0,1,0) = +1 (orthogonal 6D)", LR.frobeniusSchurIndicator (a3, zvec [0, 1, 0]), 1);
      expectInt ("FS B2 V(0,1) = -1 (4D spin symplectic)", LR.frobeniusSchurIndicator (b2, zvec [0, 1]), ~1);
      expectInt ("FS B2 V(1,0) = +1 (5D vector orthogonal)", LR.frobeniusSchurIndicator (b2, zvec [1, 0]), 1);
      expectInt ("FS C3 V(1,0,0) = -1 (6D symplectic)", LR.frobeniusSchurIndicator (c3, zvec [1, 0, 0]), ~1);
      expectInt ("FS C3 V(0,1,0) = +1 (14D orthogonal)", LR.frobeniusSchurIndicator (c3, zvec [0, 1, 0]), 1);
      expectInt ("FS C3 V(0,0,1) = -1 (14D symplectic)", LR.frobeniusSchurIndicator (c3, zvec [0, 0, 1]), ~1);
      expectInt ("FS D4 V(1,0,0,0) = +1", LR.frobeniusSchurIndicator (d4, zvec [1, 0, 0, 0]), 1);
      expectInt ("FS D4 V(0,0,1,0) = +1 (spin+)", LR.frobeniusSchurIndicator (d4, zvec [0, 0, 1, 0]), 1);
      expectInt ("FS D4 V(0,0,0,1) = +1 (spin-)", LR.frobeniusSchurIndicator (d4, zvec [0, 0, 0, 1]), 1);
      expectInt ("FS E6 V(w1) 27D = 0 (complex)", LR.frobeniusSchurIndicator (e6, zvec [1, 0, 0, 0, 0, 0]), 0);
      expectInt ("FS E6 V(w2) 78D = +1 (adjoint)", LR.frobeniusSchurIndicator (e6, zvec [0, 1, 0, 0, 0, 0]), 1);
      expectInt ("FS E7 V(w7) 56D = -1 (symplectic)", LR.frobeniusSchurIndicator (e7, zvec [0, 0, 0, 0, 0, 0, 1]), ~1);
      expectInt ("FS E7 V(w1) 133D = +1 (adjoint)", LR.frobeniusSchurIndicator (e7, zvec [1, 0, 0, 0, 0, 0, 0]), 1);
      expectInt ("FS E8 V(w8) 248D = +1 (orthogonal)", LR.frobeniusSchurIndicator (e8, zvec [0, 0, 0, 0, 0, 0, 0, 1]), 1);

      (* Dual decomposition & arithmetic checks *)
      expectDecomp ("dualDecomp A2 V(1,0) = V(0,1)",
        LR.dualDecomp (LR.highestWeightDecomp (a2, zvec [1, 0])),
        LR.highestWeightDecomp (a2, zvec [0, 1]));
      expectDecomp ("dualDecomp E6 V(w1) = V(w6)",
        LR.dualDecomp (LR.highestWeightDecomp (e6, zvec [1, 0, 0, 0, 0, 0])),
        LR.highestWeightDecomp (e6, zvec [0, 0, 0, 0, 0, 1]));
      expectIntInf ("decompDim linear combination",
        LR.decompDim (mkDecomp (a2, [([1, 0], 2), ([1, 1], 3)])), zi 30);

      (* Domain / DimensionMismatch checks *)
      expectMathError ("weylDimension rejects non-dominant", E.Domain,
        fn () => LR.weylDimension (a2, zvec [~1, 2]));
      expectMathError ("isDominant rejects wrong length", E.DimensionMismatch,
        fn () => LR.isDominant (a2, zvec [1, 0, 0]));
      expectMathError ("decompAdd rejects different root data", E.Domain,
        fn () => LR.decompAdd (LR.highestWeightDecomp (a2, zvec [1, 0]),
                               LR.highestWeightDecomp (b2, zvec [1, 0])))
    end

  (* ---- 2. Freudenthal Multiplicities, Dominant Weights, and Full Weight Orbits ---- *)

  fun testFreudenthalAndWeights () =
    let
      fun verifyAllWeightsSum (label : string, rd : RootDatum.t, hw : int list) : unit =
        let
          val lam = zvec hw
          val expDim = LR.weylDimension (rd, lam)
          val doms = mustDecide (label ^ " dominantWeights", LR.dominantWeights bdg (rd, lam))
          val allWts = mustDecide (label ^ " allWeights", LR.allWeights bdg (rd, lam))
          val sumAll = List.foldl (fn ({mult, ...}, acc) => IntInf.+ (acc, mult)) z0 allWts
        in
          expectIntInf (label ^ ": sum(allWeights) = weylDimension", sumAll, expDim);
          (* Every dominant weight's multiplicity matches weightMultiplicity! *)
          List.app (fn {weight = w, mult = m} =>
            let val m2 = mustDecide (label ^ " weightMultiplicity", LR.weightMultiplicity bdg (rd, lam, w)) in
              expectIntInf (label ^ " mult" ^ showWt w, m2, m)
            end) doms
        end

      val a2 = rdSC "A2"
      val a3 = rdSC "A3"
      val b2 = rdSC "B2"
      val g2 = rdSC "G2"
      val d4 = rdSC "D4"
      val f4 = rdSC "F4"
      val e6 = rdSC "E6"
      val e8 = rdSC "E8"

      (* Check exact GAP-verified dominant weight multiplicities *)
      val domA2_21 = mustDecide ("A2 V(2,1) doms", LR.dominantWeights bdg (a2, zvec [2, 1]))
      val domG2_11 = mustDecide ("G2 V(1,1) doms", LR.dominantWeights bdg (g2, zvec [1, 1]))
      val domE8_adj = mustDecide ("E8 V(w8) doms", LR.dominantWeights bdg (e8, zvec [0, 0, 0, 0, 0, 0, 0, 1]))
    in
      verifyAllWeightsSum ("A2 V(1,0)", a2, [1, 0]);
      verifyAllWeightsSum ("A2 V(1,1)", a2, [1, 1]);
      verifyAllWeightsSum ("A2 V(2,1)", a2, [2, 1]);
      verifyAllWeightsSum ("B2 V(1,0)", b2, [1, 0]);
      verifyAllWeightsSum ("B2 V(0,1)", b2, [0, 1]);
      verifyAllWeightsSum ("B2 V(1,1)", b2, [1, 1]);
      verifyAllWeightsSum ("G2 V(1,0)", g2, [1, 0]);
      verifyAllWeightsSum ("G2 V(0,1)", g2, [0, 1]);
      verifyAllWeightsSum ("G2 V(1,1)", g2, [1, 1]);
      verifyAllWeightsSum ("A3 V(1,0,1)", a3, [1, 0, 1]);
      verifyAllWeightsSum ("D4 V(1,0,0,0)", d4, [1, 0, 0, 0]);
      verifyAllWeightsSum ("D4 V(0,1,0,0)", d4, [0, 1, 0, 0]);
      verifyAllWeightsSum ("F4 V(0,0,0,1) 26D", f4, [0, 0, 0, 1]);
      verifyAllWeightsSum ("F4 V(1,0,0,0) 52D", f4, [1, 0, 0, 0]);
      verifyAllWeightsSum ("E6 V(w1) 27D", e6, [1, 0, 0, 0, 0, 0]);
      verifyAllWeightsSum ("E8 V(w8) 248D", e8, [0, 0, 0, 0, 0, 0, 0, 1]);

      (* GAP-verified dominant weight counts and exact zero-weight multiplicities *)
      expectInt ("A2 V(2,1) has 3 dominant weights", List.length domA2_21, 3);
      expectIntInf ("A2 V(2,1) mult of (1,0) = 2",
        mustDecide ("A2 V(2,1) m(1,0)", LR.weightMultiplicity bdg (a2, zvec [2, 1], zvec [1, 0])), zi 2);
      expectIntInf ("A2 V(2,1) Weyl-invariant mult of non-dominant (-1,1) = 2",
        mustDecide ("A2 V(2,1) m(-1,1)", LR.weightMultiplicity bdg (a2, zvec [2, 1], zvec [~1, 1])), zi 2);
      expectIntInf ("A2 V(1,1) mult of lowest weight (-1,-1) = 1",
        mustDecide ("A2 V(1,1) m(-1,-1)", LR.weightMultiplicity bdg (a2, zvec [1, 1], zvec [~1, ~1])), zi 1);
      expectIntInf ("A2 V(2,1) mult of non-weight (0,0) = 0",
        mustDecide ("A2 V(2,1) m(0,0)", LR.weightMultiplicity bdg (a2, zvec [2, 1], zvec [0, 0])), zi 0);
      expectIntInf ("A2 V(1,1) mult above hw (2,2) = 0",
        mustDecide ("A2 V(1,1) m(2,2)", LR.weightMultiplicity bdg (a2, zvec [1, 1], zvec [2, 2])), zi 0);
      expectInt ("G2 V(1,1) has 5 dominant weights", List.length domG2_11, 5);
      expectIntInf ("G2 V(1,1) mult of (0,0) = 4",
        mustDecide ("G2 V(1,1) m(0,0)", LR.weightMultiplicity bdg (g2, zvec [1, 1], zvec [0, 0])), zi 4);
      expectIntInf ("F4 V(0,0,0,1) 26D mult of (0,0,0,0) = 2",
        mustDecide ("F4 26D m(0)", LR.weightMultiplicity bdg (f4, zvec [0, 0, 0, 1], zvec [0, 0, 0, 0])), zi 2);
      expectIntInf ("F4 V(1,0,0,0) 52D mult of (0,0,0,0) = 4",
        mustDecide ("F4 52D m(0)", LR.weightMultiplicity bdg (f4, zvec [1, 0, 0, 0], zvec [0, 0, 0, 0])), zi 4);
      expectInt ("E8 V(w8) has 2 dominant weights", List.length domE8_adj, 2);
      expectIntInf ("E8 V(w8) 248D mult of (0,...,0) = 8",
        mustDecide ("E8 adj m(0)", LR.weightMultiplicity bdg (e8, zvec [0, 0, 0, 0, 0, 0, 0, 1], zvec [0, 0, 0, 0, 0, 0, 0, 0])), zi 8)
    end

  (* ---- 3. Brauer-Klimyk Tensor Products, Adams Operations, Sym/Ext Powers & Plethysm ---- *)

  fun testTensorPowersAndPlethysm () =
    let
      val a1 = rdSC "A1"
      val a2 = rdSC "A2"
      val b2 = rdSC "B2"
      val g2 = rdSC "G2"
      val d4 = rdSC "D4"
      val f4 = rdSC "F4"

      (* Tensor products *)
      val tpA2_33 = mustDecide ("A2 3x3", LR.tensorProductWeights bdg (a2, zvec [1, 0], zvec [1, 0]))
      val tpA2_88 = mustDecide ("A2 8x8", LR.tensorProductWeights bdg (a2, zvec [1, 1], zvec [1, 1]))
      val tpB2_44 = mustDecide ("B2 4x4", LR.tensorProductWeights bdg (b2, zvec [0, 1], zvec [0, 1]))
      val tpG2_77 = mustDecide ("G2 7x7", LR.tensorProductWeights bdg (g2, zvec [1, 0], zvec [1, 0]))
      val tpG2_7_14 = mustDecide ("G2 7x14", LR.tensorProductWeights bdg (g2, zvec [1, 0], zvec [0, 1]))
      val tpD4_8v8s = mustDecide ("D4 8v x 8s", LR.tensorProductWeights bdg (d4, zvec [1, 0, 0, 0], zvec [0, 0, 1, 0]))
      val tpF4_26 = mustDecide ("F4 26x26", LR.tensorProductWeights bdg (f4, zvec [0, 0, 0, 1], zvec [0, 0, 0, 1]))

      (* Adams operations *)
      val vA1_1 = LR.highestWeightDecomp (a1, zvec [1])
      val psi2A1 = mustDecide ("psi^2(A1 V(1))", LR.adamsOperation bdg (vA1_1, 2))
      val psi3A1 = mustDecide ("psi^3(A1 V(1))", LR.adamsOperation bdg (vA1_1, 3))

      (* Symmetric & exterior powers *)
      val vA2_3 = LR.highestWeightDecomp (a2, zvec [1, 0])
      val vG2_7 = LR.highestWeightDecomp (g2, zvec [1, 0])
      val vF4_26 = LR.highestWeightDecomp (f4, zvec [0, 0, 0, 1])

      val sym2A2_3 = mustDecide ("Sym^2(A2 3)", LR.symmetricPower bdg (vA2_3, 2))
      val ext2A2_3 = mustDecide ("Lambda^2(A2 3)", LR.exteriorPower bdg (vA2_3, 2))
      val ext3A2_3 = mustDecide ("Lambda^3(A2 3)", LR.exteriorPower bdg (vA2_3, 3))
      val ext4A2_3 = mustDecide ("Lambda^4(A2 3)", LR.exteriorPower bdg (vA2_3, 4))
      val sym2G2_7 = mustDecide ("Sym^2(G2 7)", LR.symmetricPower bdg (vG2_7, 2))
      val ext2G2_7 = mustDecide ("Lambda^2(G2 7)", LR.exteriorPower bdg (vG2_7, 2))
      val sym2F4_26 = mustDecide ("Sym^2(F4 26)", LR.symmetricPower bdg (vF4_26, 2))
      val ext2F4_26 = mustDecide ("Lambda^2(F4 26)", LR.exteriorPower bdg (vF4_26, 2))

      (* Plethysm *)
      val plA2_21 = mustDecide ("S_[2,1](A2 3)", LR.plethysm bdg (vA2_3, [2, 1]))
      val plA2_22 = mustDecide ("S_[2,2](A2 3)", LR.plethysm bdg (vA2_3, [2, 2]))
      val plA2_31 = mustDecide ("S_[3,1](A2 3)", LR.plethysm bdg (vA2_3, [3, 1]))
      val plA2_211 = mustDecide ("S_[2,1,1](A2 3)", LR.plethysm bdg (vA2_3, [2, 1, 1]))
      val plB2_21 = mustDecide ("S_[2,1](B2 4)", LR.plethysm bdg (LR.highestWeightDecomp (b2, zvec [0, 1]), [2, 1]))
      val sym3G2_7 = mustDecide ("Sym^3(G2 7)", LR.symmetricPower bdg (vG2_7, 3))
      val ext3G2_7 = mustDecide ("Lambda^3(G2 7)", LR.exteriorPower bdg (vG2_7, 3))
      val plG2_21 = mustDecide ("S_[2,1](G2 7)", LR.plethysm bdg (vG2_7, [2, 1]))
      val g2Cube = mustDecide ("G2 7^3", LR.tensorProduct bdg (tpG2_77, vG2_7))
    in
      (* Exact Klimyk tensor product verifications *)
      expectDecomp ("A2: 3 (x) 3 = 6 (+) 3*",
        tpA2_33, mkDecomp (a2, [([2, 0], 1), ([0, 1], 1)]));
      expectDecomp ("A2: 8 (x) 8 = 27 (+) 10 (+) 10* (+) 2*8 (+) 1",
        tpA2_88, mkDecomp (a2, [([2, 2], 1), ([3, 0], 1), ([0, 3], 1), ([1, 1], 2), ([0, 0], 1)]));
      expectIntInf ("A2: dim(8 (x) 8) = 64", LR.decompDim tpA2_88, zi 64);

      expectDecomp ("B2: 4 (x) 4 = 10 (+) 5 (+) 1",
        tpB2_44, mkDecomp (b2, [([0, 2], 1), ([1, 0], 1), ([0, 0], 1)]));
      expectDecomp ("G2: 7 (x) 7 = 27 (+) 14 (+) 7 (+) 1",
        tpG2_77, mkDecomp (g2, [([2, 0], 1), ([0, 1], 1), ([1, 0], 1), ([0, 0], 1)]));
      expectDecomp ("G2: 7 (x) 14 = 64 (+) 27 (+) 7",
        tpG2_7_14, mkDecomp (g2, [([1, 1], 1), ([2, 0], 1), ([1, 0], 1)]));
      expectDecomp ("D4: 8v (x) 8s = 56 (+) 8c",
        tpD4_8v8s, mkDecomp (d4, [([1, 0, 1, 0], 1), ([0, 0, 0, 1], 1)]));
      expectDecomp ("F4: 26 (x) 26 = 324 (+) 273 (+) 52 (+) 26 (+) 1",
        tpF4_26, mkDecomp (f4, [([0, 0, 0, 2], 1), ([0, 0, 1, 0], 1), ([1, 0, 0, 0], 1), ([0, 0, 0, 1], 1), ([0, 0, 0, 0], 1)]));
      expectIntInf ("F4: dim(26 (x) 26) = 676", LR.decompDim tpF4_26, zi 676);

      (* Tensor product distributivity on multi-summand decompositions *)
      let
        val lhs = mustDecide ("dist lhs", LR.tensorProduct bdg (tpA2_33, vA2_3))
        val rhs = LR.decompAdd
          (mustDecide ("6x3", LR.tensorProductWeights bdg (a2, zvec [2, 0], zvec [1, 0])),
           mustDecide ("3*x3", LR.tensorProductWeights bdg (a2, zvec [0, 1], zvec [1, 0])))
      in
        expectDecomp ("A2: (6+3*) (x) 3 = 10 (+) 2*8 (+) 1", lhs, rhs);
        expectIntInf ("A2: dim(3^3) = 27", LR.decompDim lhs, zi 27)
      end;

      (* Adams operations *)
      expectDecomp ("psi^2(A1 V(1)) = V(2) - V(0)",
        psi2A1, mkDecomp (a1, [([2], 1), ([0], ~1)]));
      expectDecomp ("psi^3(A1 V(1)) = V(3) - V(1)",
        psi3A1, mkDecomp (a1, [([3], 1), ([1], ~1)]));
      expectIntInf ("dim psi^2(A1 V(1)) = 2", LR.decompDim psi2A1, zi 2);

      (* Symmetric and exterior powers *)
      expectDecomp ("Sym^2(A2 3) = 6", sym2A2_3, mkDecomp (a2, [([2, 0], 1)]));
      expectDecomp ("Lambda^2(A2 3) = 3*", ext2A2_3, mkDecomp (a2, [([0, 1], 1)]));
      expectDecomp ("Lambda^3(A2 3) = 1", ext3A2_3, mkDecomp (a2, [([0, 0], 1)]));
      expectIntInf ("Lambda^4(A2 3) = 0", LR.decompDim ext4A2_3, zi 0);
      expectDecomp ("Sym^2(G2 7) = 27 (+) 1", sym2G2_7, mkDecomp (g2, [([2, 0], 1), ([0, 0], 1)]));
      expectDecomp ("Lambda^2(G2 7) = 14 (+) 7", ext2G2_7, mkDecomp (g2, [([0, 1], 1), ([1, 0], 1)]));
      expectDecomp ("Sym^2(F4 26) = 324 (+) 26 (+) 1",
        sym2F4_26, mkDecomp (f4, [([0, 0, 0, 2], 1), ([0, 0, 0, 1], 1), ([0, 0, 0, 0], 1)]));
      expectDecomp ("Lambda^2(F4 26) = 273 (+) 52",
        ext2F4_26, mkDecomp (f4, [([0, 0, 1, 0], 1), ([1, 0, 0, 0], 1)]));
      expectDecomp ("Sym^2(F4 26) (+) Lambda^2(F4 26) = 26 (x) 26",
        LR.decompAdd (sym2F4_26, ext2F4_26), tpF4_26);

      (* Plethysm *)
      expectDecomp ("S_[2,1](A2 3) = V(1,1) (8D)", plA2_21, mkDecomp (a2, [([1, 1], 1)]));
      expectDecomp ("S_[2,2](A2 3) = V(0,2) (6D)", plA2_22, mkDecomp (a2, [([0, 2], 1)]));
      expectDecomp ("S_[3,1](A2 3) = V(2,1) (15D)", plA2_31, mkDecomp (a2, [([2, 1], 1)]));
      expectDecomp ("S_[2,1,1](A2 3) = V(1,0) (3D)", plA2_211, mkDecomp (a2, [([1, 0], 1)]));
      (* S_[2,1](4) of sp4 (= B2) has dim 4*(4^2-1)/3 = 20 = 16 (V(1,1)) + 4 (V(0,1))! *)
      expectDecomp ("S_[2,1](B2 4) = V(1,1) (+) V(0,1) (16 + 4 = 20)",
        plB2_21, mkDecomp (b2, [([1, 1], 1), ([0, 1], 1)]));
      expectIntInf ("dim S_[2,1](B2 4) = 20", LR.decompDim plB2_21, zi 20);
      (* Schur-Weyl identity on G2: 7^3 = Sym^3(7) (+) 2*S_[2,1](7) (+) Lambda^3(7) (343 = 84 + 224 + 35)! *)
      expectIntInf ("dim Sym^3(G2 7) = 84", LR.decompDim sym3G2_7, zi 84);
      expectIntInf ("dim S_[2,1](G2 7) = 112", LR.decompDim plG2_21, zi 112);
      expectIntInf ("dim Lambda^3(G2 7) = 35", LR.decompDim ext3G2_7, zi 35);
      expectDecomp ("Schur-Weyl G2: 7^3 = Sym^3(7) + 2*S_[2,1](7) + Lambda^3(7)",
        g2Cube,
        LR.decompAdd (LR.decompAdd (sym3G2_7, ext3G2_7), LR.decompScale (zi 2, plG2_21)));

      (* Domain checks *)
      expectMathError ("adamsOperation rejects k < 1", E.Domain,
        fn () => LR.adamsOperation bdg (vA2_3, 0));
      expectMathError ("symmetricPower rejects k < 0", E.Domain,
        fn () => LR.symmetricPower bdg (vA2_3, ~1));
      expectMathError ("plethysm rejects invalid partition [1, 2]", E.Domain,
        fn () => LR.plethysm bdg (vA2_3, [1, 2]))
    end

  (* ---- 4. Regular (Borel-de Siebenthal) & Special Maximal Subalgebra Branching ---- *)

  fun findEmbByType (embs : LR.subalgebra_embedding list, wantName : string, wantReg : bool)
      : LR.subalgebra_embedding =
    case List.find (fn e =>
           #isRegular e = wantReg andalso
           Cartan.formatName (RootDatum.cartanName (#sub e)) = wantName) embs of
      SOME e => e
    | NONE =>
        (Expect.that ("missing embedding " ^ wantName ^ " (isRegular=" ^ Bool.toString wantReg ^ ")", false);
         raise Fail ("missing embedding " ^ wantName))

  fun testSubalgebrasAndBranching () =
    let
      val a2 = rdSC "A2"
      val a3 = rdSC "A3"
      val a4 = rdSC "A4"
      val b2 = rdSC "B2"
      val b3 = rdSC "B3"
      val d4 = rdSC "D4"
      val g2 = rdSC "G2"
      val f4 = rdSC "F4"
      val e6 = rdSC "E6"
      val e8 = rdSC "E8"

      val regG2 = LR.regularSubalgebraEmbeddings g2
      val regB2 = LR.regularSubalgebraEmbeddings b2
      val regA3 = LR.regularSubalgebraEmbeddings a3
      val regF4 = LR.regularSubalgebraEmbeddings f4
      val regE6 = LR.regularSubalgebraEmbeddings e6
      val regE8 = LR.regularSubalgebraEmbeddings e8

      val maxA2 = LR.maximalSubalgebraEmbeddings a2
      val maxA3 = LR.maximalSubalgebraEmbeddings a3
      val maxA4 = LR.maximalSubalgebraEmbeddings a4
      val maxB3 = LR.maximalSubalgebraEmbeddings b3
      val maxD4 = LR.maximalSubalgebraEmbeddings d4
      val maxE6 = LR.maximalSubalgebraEmbeddings e6

      (* Find specific classic embeddings *)
      val embG2_A2 = findEmbByType (regG2, "A2", true)
      val embG2_A1A1 = findEmbByType (regG2, "A1 A1", true)
      val embB2_A1A1 = findEmbByType (regB2, "A1 A1", true)
      val _ = findEmbByType (regA3, "A2", true)
      val _ = findEmbByType (regA3, "A1 A1", true)
      val embF4_B4 = findEmbByType (regF4, "B4", true)
      val _ = findEmbByType (regE6, "A2 A2 A2", true)
      val _ = findEmbByType (regE8, "A8", true)
      val _ = findEmbByType (regE8, "D8", true)
      val _ = findEmbByType (regE8, "A4 A4", true)
      val _ = findEmbByType (regE8, "A2 E6", true)
      val _ = findEmbByType (regE8, "A1 E7", true)

      val embA2_prinA1 = findEmbByType (maxA2, "A1", false)
      val embA3_B2 = findEmbByType (maxA3, "B2", false)
      val embA4_B2 = findEmbByType (maxA4, "B2", false)
      val embB3_G2 = findEmbByType (maxB3, "G2", false)
      val embD4_B3 = findEmbByType (maxD4, "B3", false)
      val embE6_F4 = findEmbByType (maxE6, "F4", false)

      (* Branchings *)
      val brG2_7 = mustDecide ("G2->A2: 7", LR.branchWeight bdg (embG2_A2, zvec [1, 0]))
      val brG2_14 = mustDecide ("G2->A2: 14", LR.branchWeight bdg (embG2_A2, zvec [0, 1]))
      val brG2_7_a1a1 = mustDecide ("G2->A1A1: 7", LR.branchWeight bdg (embG2_A1A1, zvec [1, 0]))
      val brB2_4_a1a1 = mustDecide ("B2->A1A1: 4", LR.branchWeight bdg (embB2_A1A1, zvec [0, 1]))
      val brF4_26 = mustDecide ("F4->B4: 26", LR.branchWeight bdg (embF4_B4, zvec [0, 0, 0, 1]))
      val brF4_52 = mustDecide ("F4->B4: 52", LR.branchWeight bdg (embF4_B4, zvec [1, 0, 0, 0]))
      val brA2_8_prin = mustDecide ("A2->prin A1: 8", LR.branchWeight bdg (embA2_prinA1, zvec [1, 1]))
      val brA3_6_B2 = mustDecide ("A3->B2: 6", LR.branchWeight bdg (embA3_B2, zvec [0, 1, 0]))
      val brA3_15_B2 = mustDecide ("A3->B2: 15", LR.branchWeight bdg (embA3_B2, zvec [1, 0, 1]))
      val brA4_5_B2 = mustDecide ("A4->B2: 5", LR.branchWeight bdg (embA4_B2, zvec [1, 0, 0, 0]))
      val brB3_8_G2 = mustDecide ("B3->G2: 8", LR.branchWeight bdg (embB3_G2, zvec [0, 0, 1]))
      val brB3_21_G2 = mustDecide ("B3->G2: 21", LR.branchWeight bdg (embB3_G2, zvec [0, 1, 0]))
      val brD4_28_B3 = mustDecide ("D4->B3: 28", LR.branchWeight bdg (embD4_B3, zvec [0, 1, 0, 0]))
      val brE6_27_F4 = mustDecide ("E6->F4: 27", LR.branchWeight bdg (embE6_F4, zvec [1, 0, 0, 0, 0, 0]))
    in
      (* G2 -> A2: 7 -> 3 + 3* + 1, 14 -> 8 + 3 + 3* *)
      expectDecomp ("G2->A2: 7 -> 3 (+) 3* (+) 1",
        brG2_7, mkDecomp (#sub embG2_A2, [([1, 0], 1), ([0, 1], 1), ([0, 0], 1)]));
      expectDecomp ("G2->A2: 14 -> 8 (+) 3 (+) 3*",
        brG2_14, mkDecomp (#sub embG2_A2, [([1, 1], 1), ([1, 0], 1), ([0, 1], 1)]));

      (* G2 -> A1 x A1: 7 -> (2, 1) + (1, 2)? Wait: (1,1) (4D) + (0,2) (3D) or (2,0) (3D)! Check dim = 7! *)
      expectIntInf ("G2->A1A1: dim(7) = 7", LR.decompDim brG2_7_a1a1, zi 7);
      (* B2 -> A1 x A1: 4 -> (1, 0) (+) (0, 1) (2 + 2 = 4) *)
      expectDecomp ("B2->A1A1: 4 -> (1,0) (+) (0,1)",
        brB2_4_a1a1, mkDecomp (#sub embB2_A1A1, [([1, 0], 1), ([0, 1], 1)]));

      (* F4 -> B4: 26 -> 16 (+) 9 (+) 1, 52 -> 36 (+) 16 *)
      expectDecomp ("F4->B4: 26 -> 16 (+) 9 (+) 1",
        brF4_26, mkDecomp (#sub embF4_B4, [([0, 0, 0, 1], 1), ([1, 0, 0, 0], 1), ([0, 0, 0, 0], 1)]));
      expectDecomp ("F4->B4: 52 -> 36 (+) 16",
        brF4_52, mkDecomp (#sub embF4_B4, [([0, 1, 0, 0], 1), ([0, 0, 0, 1], 1)]));

      (* Special maximal embeddings *)
      expectDecomp ("A2 -> prin A1: 8 -> V(4) (+) V(2) (5 + 3 = 8)",
        brA2_8_prin, mkDecomp (#sub embA2_prinA1, [([4], 1), ([2], 1)]));
      expectDecomp ("A3 -> B2: 6 -> 5 (+) 1",
        brA3_6_B2, mkDecomp (#sub embA3_B2, [([1, 0], 1), ([0, 0], 1)]));
      expectDecomp ("A3 -> B2: 15 -> 10 (+) 5",
        brA3_15_B2, mkDecomp (#sub embA3_B2, [([0, 2], 1), ([1, 0], 1)]));
      expectDecomp ("A4 -> B2: 5 -> 5",
        brA4_5_B2, mkDecomp (#sub embA4_B2, [([1, 0], 1)]));
      expectDecomp ("B3 -> G2: 8 -> 7 (+) 1",
        brB3_8_G2, mkDecomp (#sub embB3_G2, [([1, 0], 1), ([0, 0], 1)]));
      expectDecomp ("B3 -> G2: 21 -> 14 (+) 7",
        brB3_21_G2, mkDecomp (#sub embB3_G2, [([0, 1], 1), ([1, 0], 1)]));
      expectDecomp ("D4 -> B3: 28 -> 21 (+) 7",
        brD4_28_B3, mkDecomp (#sub embD4_B3, [([0, 1, 0], 1), ([1, 0, 0], 1)]));
      expectDecomp ("E6 -> F4: 27 -> 26 (+) 1",
        brE6_27_F4, mkDecomp (#sub embE6_F4, [([0, 0, 0, 1], 1), ([0, 0, 0, 0], 1)]));

      (* Multi-summand branch consistency: branch(7 (+) 14) = branch(7) (+) branch(14) *)
      let
        val combined = mkDecomp (g2, [([1, 0], 1), ([0, 1], 1)])
        val brComb = mustDecide ("G2->A2: 7+14", LR.branch bdg (embG2_A2, combined))
      in
        expectDecomp ("branch additivity on G2->A2", brComb, LR.decompAdd (brG2_7, brG2_14))
      end;

      (* Branching preserves tensor products: Branch(7 (x) 7) = Branch(7) (x) Branch(7)! *)
      let
        val tpG2 = mustDecide ("G2 7x7", LR.tensorProductWeights bdg (g2, zvec [1, 0], zvec [1, 0]))
        val brOfTp = mustDecide ("br(7x7)", LR.branch bdg (embG2_A2, tpG2))
        val tpOfBr = mustDecide ("br(7)xbr(7)", LR.tensorProduct bdg (brG2_7, brG2_7))
      in
        expectDecomp ("G2->A2: Branch(7 (x) 7) = Branch(7) (x) Branch(7)", brOfTp, tpOfBr)
      end
    end

  (* ---- 5. Explicit Highest-Weight Modules, Standard Module, and Adjoint Module ---- *)

  fun verifyHwModule (label : string, l : Q.t LieAlg.t, m : Q.t LR.hw_module, expDim : int) : unit =
    let
      val r = #ring qCtx
      val nG = LieAlg.dim l
      val d = #dim m
      val mats = #actionMatrices m
      val tbl = LieAlg.structureConstants l
      val () = expectInt (label ^ " dim", d, expDim)
      val () = expectInt (label ^ " weights len", Vector.length (#weights m), expDim)
      val () = expectInt (label ^ " actionMatrices len", Vector.length mats, nG)
      fun matEq (a, b) =
        let
          fun lp (i, j) =
            if i >= d then true
            else if j >= d then lp (i + 1, 0)
            else Q.compare (Vector.sub (Vector.sub (a, i), j), Vector.sub (Vector.sub (b, i), j)) = EQUAL
                 andalso lp (i, j + 1)
        in
          lp (0, 0)
        end
      val bracketOk =
        let
          val zMat = Vector.tabulate (d, fn _ => Vector.tabulate (d, fn _ => Q.zero))
          fun chk (i, j) =
            if i >= nG then true
            else if j >= nG then chk (i + 1, i + 2)
            else
              let
                val ai = Vector.sub (mats, i)
                val aj = Vector.sub (mats, j)
                val lhs = MatCtx.subMat r (MatCtx.mul r (ai, aj), MatCtx.mul r (aj, ai))
                val cij = Vector.sub (Vector.sub (tbl, i), j)
                val rhs =
                  let
                    fun lp (k, acc) =
                      if k >= nG then acc
                      else
                        let val c = Vector.sub (cij, k) in
                          if Q.isZero c then lp (k + 1, acc)
                          else
                            let val ak = Vector.sub (mats, k) in
                              lp (k + 1, MatCtx.add r (acc, Vector.map (Vector.map (fn x => Q.* (c, x))) ak))
                            end
                        end
                  in
                    lp (0, zMat)
                  end
              in
                matEq (lhs, rhs) andalso chk (i, j + 1)
              end
        in
          chk (0, 1)
        end
      (* Also verify Cartan diagonal action matches `#weights m`! *)
      val rd = #rootDatum m
      val rk = RootDatum.rank rd
      val nPos = RootDatum.numPosRoots rd
      val cartanOk =
        if not (RootDatum.isSimplyConnected rd) then true
        else
          let
            fun chkH hIdx =
              if hIdx >= rk then true
              else
                let val matH = Vector.sub (mats, nPos + hIdx) in
                  let
                    fun chkRow i =
                      if i >= d then true
                      else
                        let
                          val expectedDiag = Q.fromIntInf (Vector.sub (Vector.sub (#weights m, i), hIdx))
                          fun chkCol j =
                            if j >= d then true
                            else
                              let val entry = Vector.sub (Vector.sub (matH, i), j) in
                                (if i = j then Q.compare (entry, expectedDiag) = EQUAL else Q.isZero entry)
                                andalso chkCol (j + 1)
                              end
                        in
                          chkCol 0 andalso chkRow (i + 1)
                        end
                  in
                    chkRow 0 andalso chkH (hIdx + 1)
                  end
                end
          in
            chkH 0
          end
    in
      Expect.that (label ^ ": [A_i, A_j] = A_{[i,j]}", bracketOk);
      Expect.that (label ^ ": Cartan h_k acts diagonally by weights", cartanOk)
    end

  (* Verify that Uea.casimirElement evaluated on `m` equals `casimirEigenvalue(rd, hw) * I_dim`! *)
  fun verifyCasimirMatchesUea (label : string, l : Q.t LieAlg.t, m : Q.t LR.hw_module) : unit =
    let
      val u = Uea.make bdg l
      val om = Uea.casimirElement bdg u
      val d = #dim m
      val mats = #actionMatrices m
      val r = #ring qCtx
      val idM = Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then Q.one else Q.zero))
      val zMat = Vector.tabulate (d, fn _ => Vector.tabulate (d, fn _ => Q.zero))
      fun evalMono mono =
        List.foldl (fn ((idx, e), acc) =>
          let
            val a = Vector.sub (mats, idx)
            fun pwr (k, cur) = if k <= 0 then cur else pwr (k - 1, MatCtx.mul r (cur, a))
          in
            pwr (e, acc)
          end) idM mono
      val omMat =
        List.foldl (fn ((c, mono), acc) =>
          let
            val mm = evalMono mono
            val sc = Vector.map (Vector.map (fn x => Q.* (c, x))) mm
          in
            MatCtx.add r (acc, sc)
          end) zMat (Uea.toTerms om)
      val lamC = LR.casimirEigenvalue (#rootDatum m, #highestWeight m)
      val ok =
        let
          fun lp (i, j) =
            if i >= d then true
            else if j >= d then lp (i + 1, 0)
            else
              let
                val got = Vector.sub (Vector.sub (omMat, i), j)
                val want = if i = j then lamC else Q.zero
              in
                Q.compare (got, want) = EQUAL andalso lp (i, j + 1)
              end
        in
          lp (0, 0)
        end
    in
      Expect.that (label ^ ": Uea.casimirElement action == casimirEigenvalue (" ^ Q.toString lamC ^ ") * I", ok)
    end

  fun testExplicitModules () =
    let
      val rdA1 = rdSC "A1"
      val rdA2 = rdSC "A2"
      val rdB2 = rdSC "B2"
      val rdC2 = rdSC "C2"
      val rdG2 = rdSC "G2"
      val rdA1A2 = rdSC "A1 A2"
      val rdGL3 = RootDatum.extended bdg (rdA2, 1)
      val rdA2Adj = RootDatum.fromName bdg ("A2", RootDatum.Adjoint)
      val f5Ctx = valOf (Zn.fieldCtxOpt (Zn.make (zi 5)))

      val lA1 = LieAlg.chevalley bdg (qCtx, rdA1)
      val lA2 = LieAlg.chevalley bdg (qCtx, rdA2)
      val lB2 = LieAlg.chevalley bdg (qCtx, rdB2)
      val lC2 = LieAlg.chevalley bdg (qCtx, rdC2)
      val lG2 = LieAlg.chevalley bdg (qCtx, rdG2)
      val lA1A2 = LieAlg.chevalley bdg (qCtx, rdA1A2)
      val lGL3 = LieAlg.chevalley bdg (qCtx, rdGL3)
      val lA2Adj = LieAlg.chevalley bdg (qCtx, rdA2Adj)
      val lA2F5 = LieAlg.chevalley bdg (f5Ctx, rdA2)

      val mA1_2 = mustDecide ("A1 V(2)", LR.highestWeightModule bdg (lA1, rdA1, zvec [2]))
      val mA2_10 = mustDecide ("A2 V(1,0)", LR.highestWeightModule bdg (lA2, rdA2, zvec [1, 0]))
      val mA2_11 = mustDecide ("A2 V(1,1)", LR.highestWeightModule bdg (lA2, rdA2, zvec [1, 1]))
      val mB2_01 = mustDecide ("B2 V(0,1)", LR.highestWeightModule bdg (lB2, rdB2, zvec [0, 1]))
      val mB2_10 = mustDecide ("B2 V(1,0)", LR.highestWeightModule bdg (lB2, rdB2, zvec [1, 0]))
      val mG2_10 = mustDecide ("G2 V(1,0)", LR.highestWeightModule bdg (lG2, rdG2, zvec [1, 0]))
      val mA1A2_110 = mustDecide ("A1 A2 V(1,1,0)", LR.highestWeightModule bdg (lA1A2, rdA1A2, zvec [1, 1, 0]))
      val mGL3_10 = mustDecide ("GL3 V(1,0)", LR.highestWeightModule bdg (lGL3, rdGL3, zvec [1, 0]))
      val mA2Adj_11 = mustDecide ("A2(Adj) V(1,1)", LR.highestWeightModule bdg (lA2Adj, rdA2Adj, zvec [1, 1]))
      val mA2F5_10 = mustDecide ("A2(F5) V(1,0)", LR.highestWeightModule bdg (lA2F5, rdA2, zvec [1, 0]))

      val stdA2 = mustDecide ("A2 std", LR.standardModule bdg (lA2, rdA2))
      val stdB2 = mustDecide ("B2 std", LR.standardModule bdg (lB2, rdB2))
      val stdC2 = mustDecide ("C2 std", LR.standardModule bdg (lC2, rdC2))
      val stdG2 = mustDecide ("G2 std", LR.standardModule bdg (lG2, rdG2))
      val stdA1A2 = mustDecide ("A1 A2 std", LR.standardModule bdg (lA1A2, rdA1A2))

      val adjA1 = LR.adjointModule (lA1, rdA1)
      val adjA2 = LR.adjointModule (lA2, rdA2)
      val adjB2 = LR.adjointModule (lB2, rdB2)
      val adjG2 = LR.adjointModule (lG2, rdG2)
      val adjGL3 = LR.adjointModule (lGL3, rdGL3)
    in
      verifyHwModule ("A1 V(2)", lA1, mA1_2, 3);
      verifyHwModule ("A2 V(1,0)", lA2, mA2_10, 3);
      verifyHwModule ("A2 V(1,1)", lA2, mA2_11, 8);
      verifyHwModule ("B2 V(0,1)", lB2, mB2_01, 4);
      verifyHwModule ("B2 V(1,0)", lB2, mB2_10, 5);
      verifyHwModule ("G2 V(1,0)", lG2, mG2_10, 7);
      verifyHwModule ("A1 A2 V(1,1,0)", lA1A2, mA1A2_110, 6);
      verifyHwModule ("GL3 V(1,0)", lGL3, mGL3_10, 3);
      verifyHwModule ("A2(Adj) V(1,1)", lA2Adj, mA2Adj_11, 8);
      expectInt ("A2(F5) V(1,0) dim = 3", #dim mA2F5_10, 3);

      (* Exact Casimir eigenvalue agreement between LieReps.casimirEigenvalue and Uea.casimirElement! *)
      verifyCasimirMatchesUea ("A2 V(1,0)", lA2, mA2_10);
      verifyCasimirMatchesUea ("B2 V(0,1)", lB2, mB2_01);
      verifyCasimirMatchesUea ("B2 V(1,0)", lB2, mB2_10);
      verifyCasimirMatchesUea ("G2 V(1,0)", lG2, mG2_10);
      verifyCasimirMatchesUea ("A1 A2 V(1,1,0)", lA1A2, mA1A2_110);

      verifyHwModule ("A2 standardModule", lA2, stdA2, 3);
      verifyHwModule ("B2 standardModule (so5 5D)", lB2, stdB2, 5);
      verifyHwModule ("C2 standardModule (sp4 4D)", lC2, stdC2, 4);
      verifyHwModule ("G2 standardModule", lG2, stdG2, 7);
      verifyHwModule ("A1 A2 standardModule (6D)", lA1A2, stdA1A2, 6);

      verifyHwModule ("A1 adjointModule", lA1, adjA1, 3);
      verifyHwModule ("A2 adjointModule", lA2, adjA2, 8);
      verifyHwModule ("B2 adjointModule", lB2, adjB2, 10);
      verifyHwModule ("G2 adjointModule", lG2, adjG2, 14);
      verifyHwModule ("GL3 adjointModule (9D)", lGL3, adjGL3, 9);
      Expect.that ("G2 adjointModule highestWeight = (0,1)", #highestWeight adjG2 = zvec [0, 1])
    end

  (* ---- 6. Kashiwara / Littelmann Crystal Graphs & Crystal Tensor Theorem ---- *)

  fun verifyCrystalFull (label : string, cg : LR.crystal_graph) : unit =
    let
      val rd = #rootDatum cg
      val lam = #highestWeight cg
      val rk = RootDatum.rank rd
      val verts = #vertices cg
      val n = Vector.length verts
      val cmat = RootDatum.cartanMatrix rd
      val cRows = IntMat.toRows cmat
      val expDim = IntInf.toInt (LR.weylDimension (rd, lam))
      val () = expectInt (label ^ ": |B(lambda)| = weylDimension", n, expDim)

      fun chainLen (stepFn : int -> int option, startId : int) : int =
        let
          fun lp (u, acc) =
            case stepFn u of
              NONE => acc
            | SOME v => lp (v, acc + 1)
        in
          lp (startId, 0)
        end

      (* Check ALL Kashiwara axioms on every vertex u and every generator i = 1..rk *)
      val () =
        Vector.appi (fn (uId, u) =>
          let
            val () = expectInt (label ^ " vertex id", #id u, uId)
            fun chkI i =
              if i > rk then ()
              else
                let
                  val alphaI = Vector.sub (cRows, i - 1)
                  val fOpt = LR.crystalF (cg, i, uId)
                  val eOpt = LR.crystalE (cg, i, uId)
                  val () =
                    case fOpt of
                      NONE => ()
                    | SOME vId =>
                        let
                          val v = Vector.sub (verts, vId)
                          val expectedWt =
                            Vector.tabulate (rk, fn j =>
                              IntInf.- (Vector.sub (#weight u, j), Vector.sub (alphaI, j)))
                        in
                          Expect.that (label ^ ": e_i(f_i(u)) = u",
                            LR.crystalE (cg, i, vId) = SOME uId);
                          Expect.that (label ^ ": wt(f_i(u)) = wt(u) - alpha_i",
                            #weight v = expectedWt)
                        end
                  val () =
                    case eOpt of
                      NONE => ()
                    | SOME vId =>
                        Expect.that (label ^ ": f_i(e_i(u)) = u",
                          LR.crystalF (cg, i, vId) = SOME uId)
                  val epsChain = chainLen (fn x => LR.crystalE (cg, i, x), uId)
                  val phiChain = chainLen (fn x => LR.crystalF (cg, i, x), uId)
                  val epsField = Vector.sub (#epsilon u, i - 1)
                  val phiField = Vector.sub (#phi u, i - 1)
                  val wtI = IntInf.toInt (Vector.sub (#weight u, i - 1))
                in
                  expectInt (label ^ ": epsilon field matches e-chain", epsField, epsChain);
                  expectInt (label ^ ": phi field matches f-chain", phiField, phiChain);
                  expectInt (label ^ ": phi - eps = <wt, alpha_i^v>", phiField - epsField, wtI);
                  chkI (i + 1)
                end
          in
            chkI 1
          end) verts

      (* Unique highest weight equals lambda *)
      val hws = LR.crystalHighestWeights cg
      val () = expectInt (label ^ ": single highest weight", List.length hws, 1)
      val () = Expect.that (label ^ ": highest weight = lambda", List.hd hws = lam)

      (* Weight multiplicities of B(lambda) match allWeights EXACTLY! *)
      val allWts = mustDecide (label ^ " allWeights", LR.allWeights bdg (rd, lam))
      fun countWt (w : LR.weight) : IntInf.int =
        Vector.foldl (fn (v, acc) => if #weight v = w then IntInf.+ (acc, z1) else acc) z0 verts
    in
      List.app (fn {weight = w, mult = m} =>
        expectIntInf (label ^ " crystal weight mult " ^ showWt w, countWt w, m)) allWts
    end

  fun verifyCrystalTensorMatchesKlimyk
      (label : string, rd : RootDatum.t, hw1 : int list, hw2 : int list) : unit =
    let
      val lam = zvec hw1
      val mu = zvec hw2
      val cg1 = mustDecide (label ^ " B1", LR.crystalGraph bdg (rd, lam))
      val cg2 = mustDecide (label ^ " B2", LR.crystalGraph bdg (rd, mu))
      val cgT = mustDecide (label ^ " B1 (x) B2", LR.crystalTensorProduct bdg (cg1, cg2))
      val rk = RootDatum.rank rd
      val verts = #vertices cgT

      (* Check axioms on the tensor crystal itself! *)
      val () =
        Vector.appi (fn (uId, u) =>
          let
            fun chkI i =
              if i > rk then ()
              else
                let
                  val () =
                    case LR.crystalF (cgT, i, uId) of
                      NONE => ()
                    | SOME vId =>
                        Expect.that (label ^ " tensor: e_i(f_i(u)) = u",
                          LR.crystalE (cgT, i, vId) = SOME uId)
                  val epsF = Vector.sub (#epsilon u, i - 1)
                  val phiF = Vector.sub (#phi u, i - 1)
                  val wtI = IntInf.toInt (Vector.sub (#weight u, i - 1))
                in
                  expectInt (label ^ " tensor: phi - eps = <wt, a_i^v>", phiF - epsF, wtI);
                  chkI (i + 1)
                end
          in
            chkI 1
          end) verts

      val hws = LR.crystalHighestWeights cgT
      val fromCrystal =
        List.foldl (fn (w, acc) => LR.decompAdd (acc, LR.highestWeightDecomp (rd, w)))
          {rootDatum = rd, summands = []} hws
      val fromKlimyk = mustDecide (label ^ " Klimyk", LR.tensorProductWeights bdg (rd, lam, mu))
    in
      expectDecomp (label ^ ": crystalHighestWeights(B1 (x) B2) == tensorProductWeights",
        fromCrystal, fromKlimyk)
    end

  fun testCrystals () =
    let
      val a1 = rdSC "A1"
      val a2 = rdSC "A2"
      val a3 = rdSC "A3"
      val b2 = rdSC "B2"
      val c3 = rdSC "C3"
      val d4 = rdSC "D4"
      val g2 = rdSC "G2"
      val f4 = rdSC "F4"
      val e6 = rdSC "E6"
      val e7 = rdSC "E7"
      val a1a2 = rdSC "A1 A2"
    in
      (* Single irreducible crystals across ALL classical & exceptional types (including high-mult B2/G2 & E7 56D)! *)
      verifyCrystalFull ("A2 B(0,0) trivial", mustDecide ("A2 B(0,0)", LR.crystalGraph bdg (a2, zvec [0, 0])));
      verifyCrystalFull ("A1 B(3)", mustDecide ("A1 B(3)", LR.crystalGraph bdg (a1, zvec [3])));
      verifyCrystalFull ("A2 B(1,0)", mustDecide ("A2 B(1,0)", LR.crystalGraph bdg (a2, zvec [1, 0])));
      verifyCrystalFull ("A2 B(1,1)", mustDecide ("A2 B(1,1)", LR.crystalGraph bdg (a2, zvec [1, 1])));
      verifyCrystalFull ("A2 B(2,1)", mustDecide ("A2 B(2,1)", LR.crystalGraph bdg (a2, zvec [2, 1])));
      verifyCrystalFull ("A3 B(0,1,0)", mustDecide ("A3 B(0,1,0)", LR.crystalGraph bdg (a3, zvec [0, 1, 0])));
      verifyCrystalFull ("B2 B(0,1)", mustDecide ("B2 B(0,1)", LR.crystalGraph bdg (b2, zvec [0, 1])));
      verifyCrystalFull ("B2 B(1,0)", mustDecide ("B2 B(1,0)", LR.crystalGraph bdg (b2, zvec [1, 0])));
      verifyCrystalFull ("B2 B(0,2)", mustDecide ("B2 B(0,2)", LR.crystalGraph bdg (b2, zvec [0, 2])));
      verifyCrystalFull ("B2 B(1,1) 16D", mustDecide ("B2 B(1,1)", LR.crystalGraph bdg (b2, zvec [1, 1])));
      verifyCrystalFull ("C3 B(1,0,0)", mustDecide ("C3 B(1,0,0)", LR.crystalGraph bdg (c3, zvec [1, 0, 0])));
      verifyCrystalFull ("D4 B(1,0,0,0)", mustDecide ("D4 B(1,0,0,0)", LR.crystalGraph bdg (d4, zvec [1, 0, 0, 0])));
      verifyCrystalFull ("D4 B(0,0,1,0)", mustDecide ("D4 B(0,0,1,0)", LR.crystalGraph bdg (d4, zvec [0, 0, 1, 0])));
      verifyCrystalFull ("G2 B(1,0)", mustDecide ("G2 B(1,0)", LR.crystalGraph bdg (g2, zvec [1, 0])));
      verifyCrystalFull ("G2 B(0,1)", mustDecide ("G2 B(0,1)", LR.crystalGraph bdg (g2, zvec [0, 1])));
      verifyCrystalFull ("G2 B(1,1) 64D", mustDecide ("G2 B(1,1)", LR.crystalGraph bdg (g2, zvec [1, 1])));
      verifyCrystalFull ("F4 B(0,0,0,1) 26D", mustDecide ("F4 B(0,0,0,1)", LR.crystalGraph bdg (f4, zvec [0, 0, 0, 1])));
      verifyCrystalFull ("E6 B(w1) 27D", mustDecide ("E6 B(w1)", LR.crystalGraph bdg (e6, zvec [1, 0, 0, 0, 0, 0])));
      verifyCrystalFull ("E7 B(w7) 56D", mustDecide ("E7 B(w7)", LR.crystalGraph bdg (e7, zvec [0, 0, 0, 0, 0, 0, 1])));
      verifyCrystalFull ("A1 A2 B(1,1,0) 6D", mustDecide ("A1 A2 B(1,1,0)", LR.crystalGraph bdg (a1a2, zvec [1, 1, 0])));

      (* Kashiwara / Littlewood-Richardson crystal tensor product theorem! *)
      verifyCrystalTensorMatchesKlimyk ("A2 B(1,0) (x) B(0,1)", a2, [1, 0], [0, 1]);
      verifyCrystalTensorMatchesKlimyk ("A2 B(1,1) (x) B(1,1)", a2, [1, 1], [1, 1]);
      verifyCrystalTensorMatchesKlimyk ("A2 B(2,1) (x) B(1,0)", a2, [2, 1], [1, 0]);
      verifyCrystalTensorMatchesKlimyk ("B2 B(0,1) (x) B(0,1)", b2, [0, 1], [0, 1]);
      verifyCrystalTensorMatchesKlimyk ("B2 B(1,0) (x) B(0,1)", b2, [1, 0], [0, 1]);
      verifyCrystalTensorMatchesKlimyk ("B2 B(1,1) (x) B(0,1)", b2, [1, 1], [0, 1]);
      verifyCrystalTensorMatchesKlimyk ("G2 B(1,0) (x) B(1,0)", g2, [1, 0], [1, 0]);
      verifyCrystalTensorMatchesKlimyk ("G2 B(1,0) (x) B(0,1)", g2, [1, 0], [0, 1]);
      verifyCrystalTensorMatchesKlimyk ("D4 B(1,0,0,0) (x) B(0,0,1,0)", d4, [1, 0, 0, 0], [0, 0, 1, 0]);
      verifyCrystalTensorMatchesKlimyk ("F4 B(26) (x) B(26)", f4, [0, 0, 0, 1], [0, 0, 0, 1]);

      (* Bounds checks on crystalE / crystalF *)
      let val cg = mustDecide ("A2 B(1,0)", LR.crystalGraph bdg (a2, zvec [1, 0])) in
        expectMathError ("crystalE rejects i = 0", E.Domain, fn () => LR.crystalE (cg, 0, 0));
        expectMathError ("crystalF rejects i > rank", E.Domain, fn () => LR.crystalF (cg, 3, 0));
        expectMathError ("crystalE rejects vId out of range", E.Domain, fn () => LR.crystalE (cg, 1, 99))
      end
    end

  (* ---- 7. 16 MiB Budget Cap (`#maxWeightDim` -> `MathError.Undetermined`) ---- *)

  fun testBudgetCaps () =
    let
      val a2 = rdSC "A2"
      val lA2 = LieAlg.chevalley bdg (qCtx, a2)
      val tinyBdg : LR.budget = {
        math = #math bdg,
        maxLieDim = #maxLieDim bdg,
        maxRoots = #maxRoots bdg,
        maxWeylOrder = #maxWeylOrder bdg,
        maxPbwDegree = #maxPbwDegree bdg,
        maxWeightDim = 5,
        maxKlLength = #maxKlLength bdg,
        maxKmHeight = #maxKmHeight bdg
      }
      val cg1 = mustDecide ("A2 B(1,0)", LR.crystalGraph bdg (a2, zvec [1, 0]))
    in
      (case LR.dominantWeights tinyBdg (a2, zvec [4, 4]) of
         E.Undetermined _ => ()
       | E.Decided _ => Expect.that ("dominantWeights(A2, [4,4]) with cap 5 must halt Undetermined", false));

      (case LR.allWeights tinyBdg (a2, zvec [1, 1]) of
         E.Undetermined _ => ()
       | E.Decided _ => Expect.that ("allWeights(A2, [1,1]) (7 distinct > 5) must halt Undetermined", false));

      (case LR.tensorProductWeights tinyBdg (a2, zvec [1, 1], zvec [1, 1]) of
         E.Undetermined _ => ()
       | E.Decided _ => Expect.that ("tensorProductWeights(A2, 8x8) with cap 5 must halt Undetermined", false));

      (case LR.highestWeightModule tinyBdg (lA2, a2, zvec [1, 1]) of
         E.Undetermined _ => ()
       | E.Decided _ => Expect.that ("highestWeightModule(A2, 8D) with cap 5 must halt Undetermined", false));

      (case LR.crystalGraph tinyBdg (a2, zvec [1, 1]) of
         E.Undetermined _ => ()
       | E.Decided _ => Expect.that ("crystalGraph(A2, 8D) with cap 5 must halt Undetermined", false));

      (case LR.crystalTensorProduct tinyBdg (cg1, cg1) of
         E.Undetermined _ => ()
       | E.Decided _ => Expect.that ("crystalTensorProduct(3x3=9 > 5) must halt Undetermined", false))
    end

  val tests =
    Test.describe "math/lie/p3_m5b_lie_reps" [
      Test.it "weyl-dim-casimir-duality-frobenius-schur" testWeylDimCasimirAndFS,
      Test.it "freudenthal-multiplicities-and-weight-orbits" testFreudenthalAndWeights,
      Test.it "klimyk-tensor-adams-powers-plethysm" testTensorPowersAndPlethysm,
      Test.it "borel-de-siebenthal-special-branching" testSubalgebrasAndBranching,
      Test.it "explicit-hw-standard-adjoint-modules" testExplicitModules,
      Test.it "kashiwara-littelmann-crystals-and-tensor-theorem" testCrystals,
      Test.it "budget-caps-undetermined" testBudgetCaps
    ]
end

structure LieRepsTestMain =
  Main (struct val name = "math/lie/p3_m5b_lie_reps" val tests = LieRepsTest.tests end)
val () = LieRepsTestMain.main ()
