(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/group *)
(* Pillar 1 Milestone P1.M2 acceptance and live GAP 4.12.1 cross-check suite for
   PcGroup (H70) and GpcGroup (H81). *)

structure PcGpcTest =
struct
  val bdg = GroupBudget.default
  val strictBdg = GroupBudget.strict16MiB
  val zeroI = IntInf.fromInt 0
  val oneI = IntInf.fromInt 1

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun intInfListShow (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun expectIntInf (label : string, actual : IntInf.int, expected : IntInf.int) : unit =
    Expect.that
      (label ^ " (got " ^ IntInf.toString actual ^ ", expected " ^ IntInf.toString expected ^ ")",
       actual = expected)

  fun expectInt (label : string, actual : int, expected : int) : unit =
    Expect.that
      (label ^ " (got " ^ Int.toString actual ^ ", expected " ^ Int.toString expected ^ ")",
       actual = expected)

  fun expectIntInfList (label : string, actual : IntInf.int list, expected : IntInf.int list) : unit =
    Expect.that
      (label ^ " (got " ^ intInfListShow actual ^ ", expected " ^ intInfListShow expected ^ ")",
       actual = expected)

  fun sortedIntInf (xs : IntInf.int list) : IntInf.int list =
    ListSort.sort IntInf.compare xs

  fun mkAgl17Perm () : PermGroup.t =
    PermGroup.fromGens bdg
      (7,
       [Perm.fromCycles (7, [[1, 2, 3, 4, 5, 6, 7]]),
        Perm.fromCycles (7, [[2, 4, 3, 7, 5, 6]])])

  fun mkQ8Perm () : PermGroup.t =
    PermGroup.fromGens bdg
      (8,
       [Perm.fromCycles (8, [[1, 2, 3, 4], [5, 6, 7, 8]]),
        Perm.fromCycles (8, [[1, 5, 3, 7], [2, 8, 4, 6]])])

  (* Verify Class Equation and class invariants for conjugacyClasses *)
  fun verifyConjClasses (label : string, g : PcGroup.t, ccs : PcGroup.conj_class list,
                         expCount : int, expLengths : IntInf.int list) : unit =
    let
      val total = List.foldl (fn (c, acc) => IntInf.+ (acc, #length c)) zeroI ccs
      val lens = sortedIntInf (List.map #length ccs)
      val allValid =
        List.all (fn c =>
          PcGroup.member (g, #rep c)
          andalso PcGroup.elemOrder (g, #rep c) = #order c
          andalso IntInf.* (#length c, PcGroup.order (#centralizer c)) = PcGroup.order g
          andalso List.all (fn x => PcGroup.commutator (g, #rep c, x) = PcGroup.identity g)
                    (PcGroup.pcGens (#centralizer c))) ccs
    in
      expectInt (label ^ " #CC", List.length ccs, expCount);
      expectIntInf (label ^ " class equation", total, PcGroup.order g);
      expectIntInfList (label ^ " class lengths", lens, expLengths);
      Expect.that (label ^ " centralizers valid", allValid)
    end

  (* ---- 1. PcGroup Constructors, Conversions, Arithmetic, Errors ---- *)
  fun testPcConstructorsAndArith () =
    let
      val c1 = PcGroup.cyclic 1
      val c12 = PcGroup.cyclic 12
      val v4 = PcGroup.dihedral 2
      val s3 = PcGroup.dihedral 3
      val d8 = PcGroup.dihedral 4
      val d12 = PcGroup.dihedral 6
      val ea23 = PcGroup.elementaryAbelian (2, 3)
      val ea32 = PcGroup.elementaryAbelian (3, 2)
      val es21p = PcGroup.extraspecial (z 2, 1, 1)
      val es21m = PcGroup.extraspecial (z 2, 1, ~1)
      val es22p = PcGroup.extraspecial (z 2, 2, 1)
      val es22m = PcGroup.extraspecial (z 2, 2, ~1)
      val es31p = PcGroup.extraspecial (z 3, 1, 1)
      val es31m = PcGroup.extraspecial (z 3, 1, ~1)
      val dp = PcGroup.directProduct (s3, PcGroup.cyclic 4)
      val wp = PcGroup.wreathProduct bdg (s3, PcGroup.cyclic 2)
      val ab = AbelianGroup.fromInvariants (0, [z 2, z 6, z 12])
      val {group = abPc, iso = abIso} = PcGroup.fromAbelianGroup ab
      (* Composite relative order presentation: D_4 with relOrders = [2, 4] *)
      val d8Comp = PcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [2, 4],
        powers = Vector.fromList [[], []],
        conjugates = [(1, 0, [(1, 3)])]
      }
      val s3Gens = PcGroup.pcGens s3
      val s = List.nth (s3Gens, 0)
      val r = List.nth (s3Gens, 1)
      val (rnd1, rng1) = PcGroup.random (d8, Random.fromSeed 0w42)
      val (rnd2, _) = PcGroup.random (d8, rng1)
      val d8Elts = PcGroup.elements bdg d8
    in
      expectIntInf ("|C1|", PcGroup.order c1, z 1);
      expectInt ("numPcGens C1", PcGroup.numPcGens c1, 0);
      Expect.that ("C1 isAbelian", PcGroup.isAbelian c1);
      Expect.that ("C1 isNilpotent", PcGroup.isNilpotent c1);
      Expect.that ("C1 isPGroup = NONE", not (Option.isSome (PcGroup.isPGroup c1)));

      expectIntInf ("|C12|", PcGroup.order c12, z 12);
      Expect.that ("C12 isAbelian", PcGroup.isAbelian c12);
      expectIntInf ("|V4|", PcGroup.order v4, z 4);
      Expect.that ("V4 isAbelian", PcGroup.isAbelian v4);
      expectIntInf ("|S3|", PcGroup.order s3, z 6);
      Expect.that ("S3 non-abelian", not (PcGroup.isAbelian s3));
      expectIntInf ("|D8|", PcGroup.order d8, z 8);
      expectIntInf ("|D12|", PcGroup.order d12, z 12);
      expectIntInf ("|C2^3|", PcGroup.order ea23, z 8);
      expectIntInf ("|C3^2|", PcGroup.order ea32, z 9);
      expectIntInf ("|ES(2,1,+)|", PcGroup.order es21p, z 8);
      expectIntInf ("|ES(2,1,-)|", PcGroup.order es21m, z 8);
      expectIntInf ("|ES(2,2,+)|", PcGroup.order es22p, z 32);
      expectIntInf ("|ES(2,2,-)|", PcGroup.order es22m, z 32);
      expectIntInf ("|ES(3,1,+)|", PcGroup.order es31p, z 27);
      expectIntInf ("|ES(3,1,-)|", PcGroup.order es31m, z 27);
      expectIntInf ("|S3 x C4|", PcGroup.order dp, z 24);
      expectIntInf ("|S3 wr C2|", PcGroup.order wp, z 72);
      expectIntInf ("|fromAbelianGroup|", PcGroup.order abPc, z 144);
      Expect.that ("fromAbelianGroup iso verified",
        MathMap.verifyIsoOn (op=, op=) (abIso, GroupOps.abelianGenerators ab, PcGroup.pcGens abPc));
      expectIntInf ("|D8 composite|", PcGroup.order d8Comp, z 8);

      (* Check ES(3,1,+) has exponent 3 while ES(3,1,-) has exponent 9 *)
      Expect.that ("ES(3,1,+) all non-id elements have order 3",
        List.all (fn x => x = PcGroup.identity es31p orelse PcGroup.elemOrder (es31p, x) = z 3)
          (PcGroup.elements bdg es31p));
      Expect.that ("ES(3,1,-) has element of order 9",
        List.exists (fn x => PcGroup.elemOrder (es31m, x) = z 9) (PcGroup.elements bdg es31m));
      (* Check ES(2,1,+) = D8 has 5 involutions, ES(2,1,-) = Q8 has 1 involution *)
      expectInt ("D8 involutions = 5",
        List.length (List.filter (fn x => PcGroup.elemOrder (es21p, x) = z 2) (PcGroup.elements bdg es21p)), 5);
      expectInt ("Q8 involutions = 1",
        List.length (List.filter (fn x => PcGroup.elemOrder (es21m, x) = z 2) (PcGroup.elements bdg es21m)), 1);

      (* Right-action conjugation & commutator identities *)
      Expect.that ("S3 r^s = r^-1", PcGroup.conjugate (s3, r, s) = PcGroup.inv (s3, r));
      Expect.that ("S3 [r, s] = r^-1 * s^-1 * r * s",
        PcGroup.commutator (s3, r, s)
        = PcGroup.mul (s3, PcGroup.mul (s3, PcGroup.inv (s3, r), PcGroup.inv (s3, s)), PcGroup.mul (s3, r, s)));
      Expect.that ("S3 pow negative", PcGroup.pow (s3, r, z ~1) = PcGroup.inv (s3, r));
      Expect.that ("S3 pow 0 = id", PcGroup.pow (s3, r, z 0) = PcGroup.identity s3);
      Expect.that ("fromExponents roundtrip",
        PcGroup.fromExponents (s3, PcGroup.exponents (PcGroup.mul (s3, s, r))) = PcGroup.mul (s3, s, r));
      Expect.that ("random elements in D8", PcGroup.member (d8, rnd1) andalso PcGroup.member (d8, rnd2));
      expectInt ("|elements D8| = 8", List.length d8Elts, 8);
      Expect.that ("D8 groupCtx axioms", GroupOps.verifyGroupAxioms (PcGroup.groupCtx d8, d8Elts));

      (* Validation & error paths *)
      expectMathError ("cyclic 0", MathError.Domain, fn () => PcGroup.cyclic 0);
      expectMathError ("dihedral 1", MathError.Domain, fn () => PcGroup.dihedral 1);
      expectMathError ("elementaryAbelian non-prime", MathError.NotPrime, fn () => PcGroup.elementaryAbelian (4, 2));
      expectMathError ("extraspecial non-prime", MathError.NotPrime, fn () => PcGroup.extraspecial (z 4, 1, 1));
      expectMathError ("extraspecial bad sign", MathError.Domain, fn () => PcGroup.extraspecial (z 2, 1, 2));
      expectMathError ("fromAbelianGroup infinite", MathError.Domain, fn () => PcGroup.fromAbelianGroup (AbelianGroup.freeAbelian 1));
      expectMathError ("fromExponents dim mismatch", MathError.DimensionMismatch,
        fn () => PcGroup.fromExponents (s3, Vector.fromList [0]));
      expectMathError ("fromExponents out of range", MathError.Domain,
        fn () => PcGroup.fromExponents (s3, Vector.fromList [2, 0]));
      expectMathError ("inconsistent PC presentation rejected", MathError.Domain,
        fn () => PcGroup.fromPresentation bdg {
          relOrders = Vector.fromList [2, 3],
          powers = Vector.fromList [[(1, 1)], []],
          conjugates = [(1, 0, [(1, 2)])]
        })
    end

  (* ---- 2. fromPermGroup & toPermGroup on S4, A4, AGL(1,7), S3 wr S2, C2 wr S4 ---- *)
  fun testPermConversions () =
    let
      val s4P = PermGroup.sym 4
      val a4P = PermGroup.alt 4
      val aglP = mkAgl17Perm ()
      val w32P = PermGroup.wreathProduct bdg (PermGroup.sym 3, PermGroup.sym 2)
      val w24P = PermGroup.wreathProduct bdg (PermGroup.cyclic 2, PermGroup.sym 4)
      val q8P = mkQ8Perm ()

      fun checkRoundTrip (name : string, pg : PermGroup.t) : PcGroup.t =
        let
          val {group = pcg, iso = p2c} = PcGroup.fromPermGroup bdg pg
          val pgGens = PermGroup.generators pg
          val pcGens = PcGroup.pcGens pcg
          val okHom =
            List.all (fn x =>
              List.all (fn y =>
                MathMap.applyHom (#forward p2c, Perm.compose (x, y))
                = PcGroup.mul (pcg, MathMap.applyHom (#forward p2c, x), MathMap.applyHom (#forward p2c, y))) pgGens) pgGens
        in
          expectIntInf (name ^ " fromPermGroup order", PcGroup.order pcg, PermGroup.order pg);
          Expect.that (name ^ " fromPermGroup iso", MathMap.verifyIsoOn (op=, op=) (p2c, pgGens, pcGens));
          Expect.that (name ^ " fromPermGroup hom law", okHom);
          pcg
        end

      val s4 = checkRoundTrip ("S4", s4P)
      val a4 = checkRoundTrip ("A4", a4P)
      val agl = checkRoundTrip ("AGL(1,7)", aglP)
      val w32 = checkRoundTrip ("S3 wr S2", w32P)
      val w24 = checkRoundTrip ("C2 wr S4", w24P)
      val q8 = checkRoundTrip ("Q8", q8P)

      (* toPermGroup round-trips *)
      val {group = s4Back, iso = s4Iso} = PcGroup.toPermGroup bdg s4
      val {group = w32Back, iso = w32Iso} = PcGroup.toPermGroup bdg w32
      val {group = es31Back, iso = es31Iso} = PcGroup.toPermGroup bdg (PcGroup.extraspecial (z 3, 1, 1))
    in
      expectIntInf ("toPermGroup S4 order", PermGroup.order s4Back, z 24);
      Expect.that ("toPermGroup S4 iso",
        MathMap.verifyIsoOn (op=, op=) (s4Iso, PcGroup.pcGens s4, PermGroup.generators s4Back));
      expectIntInf ("toPermGroup S3 wr S2 order", PermGroup.order w32Back, z 72);
      Expect.that ("toPermGroup S3 wr S2 reduced degree < 72", PermGroup.degree w32Back < 72);
      Expect.that ("toPermGroup S3 wr S2 iso",
        MathMap.verifyIsoOn (op=, op=) (w32Iso, PcGroup.pcGens w32, PermGroup.generators w32Back));
      expectIntInf ("toPermGroup ES(3,1,+) order", PermGroup.order es31Back, z 27);
      Expect.that ("toPermGroup ES(3,1,+) iso",
        MathMap.verifyIsoOn (op=, op=) (es31Iso, PcGroup.pcGens (PcGroup.extraspecial (z 3, 1, 1)), PermGroup.generators es31Back));
      (* Non-solvable A5 / S5 rejected *)
      expectMathError ("fromPermGroup A5 not solvable", MathError.Domain,
        fn () => PcGroup.fromPermGroup bdg (PermGroup.alt 5));
      expectMathError ("fromPermGroup S5 not solvable", MathError.Domain,
        fn () => PcGroup.fromPermGroup bdg (PermGroup.sym 5));
      let val _ = (a4, agl, w24, q8) in () end
    end

  (* ---- 3. IGS, Subgroups, Quotients, Series, SpecialPresentation, Hall/Sylow/Carter/Fitting/Frattini ---- *)
  fun testPcStructureAndSpecialAg () =
    let
      val s4 = #group (PcGroup.fromPermGroup bdg (PermGroup.sym 4))
      val a4 = #group (PcGroup.fromPermGroup bdg (PermGroup.alt 4))
      val agl = #group (PcGroup.fromPermGroup bdg (mkAgl17Perm ()))
      val w32 = #group (PcGroup.fromPermGroup bdg (PermGroup.wreathProduct bdg (PermGroup.sym 3, PermGroup.sym 2)))
      val w24 = #group (PcGroup.fromPermGroup bdg (PermGroup.wreathProduct bdg (PermGroup.cyclic 2, PermGroup.sym 4)))
      val d8 = PcGroup.dihedral 4
      val q8 = PcGroup.extraspecial (z 2, 1, ~1)
      val d12 = PcGroup.dihedral 6
      val es22p = PcGroup.extraspecial (z 2, 2, 1)
      val es31p = PcGroup.extraspecial (z 3, 1, 1)
      val es31m = PcGroup.extraspecial (z 3, 1, ~1)

      (* Canonical IGS uniqueness on A4 inside S4 *)
      val s4Der = PcGroup.derivedSubgroup s4
      val s4DerRev = PcGroup.subgroup (s4, List.rev (PcGroup.pcGens s4Der))
      val {quot = s4ModA4, hom = qHom} = PcGroup.quotient (s4, s4Der)

      (* Verify homFromImages on S4 -> C2 *)
      val c2 = PcGroup.cyclic 2
      val c2Ctx = PcGroup.groupCtx c2
      val imgList = List.map (fn x => MathMap.applyHom (qHom, x)) (PcGroup.pcGens s4)
      val qCopy = PcGroup.homFromImages (s4, c2Ctx, imgList)

      (* Verify Sylow basis pairwise permuting property *)
      fun verifySylowBasis (label : string, g : PcGroup.t) : unit =
        let
          val sb = PcGroup.sylowBasis bdg g
          val prodOrd = List.foldl (fn ((_, s), a) => IntInf.* (a, PcGroup.order s)) oneI sb
          fun checkPairs [] = true
            | checkPairs ((_, s1) :: rest) =
                List.all (fn (_, s2) =>
                  PcGroup.order (PcGroup.subgroup (g, PcGroup.pcGens s1 @ PcGroup.pcGens s2))
                  = IntInf.* (PcGroup.order s1, PcGroup.order s2)) rest
                andalso checkPairs rest
        in
          expectIntInf (label ^ " Sylow basis product order", prodOrd, PcGroup.order g);
          Expect.that (label ^ " Sylow basis pairwise permutes", checkPairs sb)
        end

      (* Verify Carter subgroup: nilpotent, self-normalizing, exact GAP order *)
      fun verifyCarter (label : string, g : PcGroup.t, expOrd : IntInf.int) : unit =
        let
          val c = PcGroup.carterSubgroup bdg g
        in
          expectIntInf (label ^ " |Carter|", PcGroup.order c, expOrd);
          Expect.that (label ^ " Carter isNilpotent", PcGroup.isNilpotent c);
          Expect.that (label ^ " Carter self-normalizing", PcGroup.equal (PcGroup.normalizer bdg (g, c), c))
        end

      (* Verify Leedham-Green specialPresentation: iso, exact GAP LGWeights, public Sylow system! *)
      fun verifySpecialAg (label : string, g : PcGroup.t, expWeights : (int * int * int) list) : unit =
        let
          val {group = sp, iso, ag} = PcGroup.specialPresentation bdg g
          val wts = Vector.foldr op:: [] (#weights ag)
          val sylowOk =
            List.all (fn (p, gens) =>
              let
                val spSub = PcGroup.subgroup (sp, gens)
                val expectedSyl = PcGroup.sylowSubgroup bdg (sp, p)
              in
                PcGroup.order spSub = PcGroup.order expectedSyl
              end) (#sylowGens ag)
        in
          expectIntInf (label ^ " |SpecialPc|", PcGroup.order sp, PcGroup.order g);
          Expect.that (label ^ " SpecialPc iso",
            MathMap.verifyIsoOn (op=, op=) (iso, PcGroup.pcGens g, PcGroup.pcGens sp));
          Expect.that (label ^ " LGWeights match GAP", wts = expWeights);
          Expect.that (label ^ " public Sylow system", sylowOk)
        end
    in
      expectIntInf ("|S4'|", PcGroup.order s4Der, z 12);
      Expect.that ("canonical IGS unique", PcGroup.igs (s4, PcGroup.pcGens s4Der) = PcGroup.igs (s4, List.rev (PcGroup.pcGens s4Der)));
      Expect.that ("subgroup equal", PcGroup.equal (s4Der, s4DerRev));
      Expect.that ("A4 normal in S4", PcGroup.isNormal (s4Der, s4));
      expectIntInf ("[S4:A4] = 2", PcGroup.index (s4, s4Der), z 2);
      expectIntInf ("|S4/A4| = 2", PcGroup.order s4ModA4, z 2);
      Expect.that ("homFromImages matches quotient hom",
        List.all (fn x => MathMap.applyHom (qCopy, x) = MathMap.applyHom (qHom, x)) (PcGroup.pcGens s4));

      (* Series cross-checks vs GAP 4.12.1 *)
      expectIntInfList ("S4 derivedSeries", List.map PcGroup.order (PcGroup.derivedSeries s4), [z 24, z 12, z 4, z 1]);
      expectIntInfList ("S4 LCS", List.map PcGroup.order (PcGroup.lowerCentralSeries s4), [z 24, z 12]);
      expectIntInfList ("S4 UCS (ascending)", List.map PcGroup.order (PcGroup.upperCentralSeries bdg s4), [z 1]);
      expectIntInfList ("D8 UCS (ascending)", List.map PcGroup.order (PcGroup.upperCentralSeries bdg d8), [z 1, z 2, z 8]);
      expectIntInfList ("D12 UCS (ascending)", List.map PcGroup.order (PcGroup.upperCentralSeries bdg d12), [z 1, z 2]);
      expectIntInfList ("S3 wr S2 derivedSeries", List.map PcGroup.order (PcGroup.derivedSeries w32), [z 72, z 18, z 9, z 1]);
      expectIntInfList ("S3 wr S2 LCS", List.map PcGroup.order (PcGroup.lowerCentralSeries w32), [z 72, z 18, z 9]);
      expectIntInfList ("C2 wr S4 derivedSeries", List.map PcGroup.order (PcGroup.derivedSeries w24), [z 384, z 96, z 32, z 2, z 1]);
      expectIntInfList ("C2 wr S4 UCS", List.map PcGroup.order (PcGroup.upperCentralSeries bdg w24), [z 1, z 2]);

      (* pCentralSeries vs GAP 4.12.1 *)
      expectIntInfList ("D8 pCS(2)", List.map PcGroup.order (PcGroup.pCentralSeries (d8, z 2)), [z 8, z 2, z 1]);
      expectIntInfList ("Q8 pCS(2)", List.map PcGroup.order (PcGroup.pCentralSeries (q8, z 2)), [z 8, z 2, z 1]);
      expectIntInfList ("S4 pCS(2)", List.map PcGroup.order (PcGroup.pCentralSeries (s4, z 2)), [z 24, z 12]);
      expectIntInfList ("S4 pCS(3)", List.map PcGroup.order (PcGroup.pCentralSeries (s4, z 3)), [z 24]);
      expectIntInfList ("ES(3,1,+) pCS(3)", List.map PcGroup.order (PcGroup.pCentralSeries (es31p, z 3)), [z 27, z 3, z 1]);
      expectIntInfList ("ES(3,1,-) pCS(3)", List.map PcGroup.order (PcGroup.pCentralSeries (es31m, z 3)), [z 27, z 3, z 1]);

      (* AbelianQuotient invariants vs GAP 4.12.1 *)
      expectIntInfList ("S4 AbInv", AbelianGroup.invariants (#quot (PcGroup.abelianQuotient s4)), [z 2]);
      expectIntInfList ("A4 AbInv", AbelianGroup.invariants (#quot (PcGroup.abelianQuotient a4)), [z 3]);
      expectIntInfList ("D8 AbInv", AbelianGroup.invariants (#quot (PcGroup.abelianQuotient d8)), [z 2, z 2]);
      expectIntInfList ("AGL(1,7) AbInv", AbelianGroup.invariants (#quot (PcGroup.abelianQuotient agl)), [z 6]);
      expectIntInfList ("S3 wr S2 AbInv", AbelianGroup.invariants (#quot (PcGroup.abelianQuotient w32)), [z 2, z 2]);
      expectIntInfList ("ES(2,2,+) AbInv", AbelianGroup.invariants (#quot (PcGroup.abelianQuotient es22p)), [z 2, z 2, z 2, z 2]);

      (* Hall & Sylow subgroups and Sylow bases *)
      expectIntInf ("AGL(1,7) Hall {2,3}", PcGroup.order (PcGroup.hallSubgroup bdg (agl, [z 2, z 3])), z 6);
      expectIntInf ("AGL(1,7) Hall {2,7}", PcGroup.order (PcGroup.hallSubgroup bdg (agl, [z 2, z 7])), z 14);
      expectIntInf ("AGL(1,7) Hall {3,7}", PcGroup.order (PcGroup.hallSubgroup bdg (agl, [z 3, z 7])), z 21);
      expectIntInf ("C2 wr S4 Syl_2", PcGroup.order (PcGroup.sylowSubgroup bdg (w24, z 2)), z 128);
      expectIntInf ("C2 wr S4 Syl_3", PcGroup.order (PcGroup.sylowSubgroup bdg (w24, z 3)), z 3);
      verifySylowBasis ("S4", s4);
      verifySylowBasis ("AGL(1,7)", agl);
      verifySylowBasis ("S3 wr S2", w32);
      verifySylowBasis ("C2 wr S4", w24);

      (* Carter subgroups vs GAP 4.12.1 *)
      verifyCarter ("S4", s4, z 8);
      verifyCarter ("A4", a4, z 3);
      verifyCarter ("D8", d8, z 8);
      verifyCarter ("D12", d12, z 4);
      verifyCarter ("AGL(1,7)", agl, z 6);
      verifyCarter ("S3 wr S2", w32, z 8);

      (* Fitting & Frattini subgroups vs GAP 4.12.1 *)
      expectIntInf ("|F(S4)|", PcGroup.order (PcGroup.fittingSubgroup bdg s4), z 4);
      expectIntInf ("|Phi(S4)|", PcGroup.order (PcGroup.frattiniSubgroup bdg s4), z 1);
      expectIntInf ("|F(A4)|", PcGroup.order (PcGroup.fittingSubgroup bdg a4), z 4);
      expectIntInf ("|Phi(A4)|", PcGroup.order (PcGroup.frattiniSubgroup bdg a4), z 1);
      expectIntInf ("|F(D8)|", PcGroup.order (PcGroup.fittingSubgroup bdg d8), z 8);
      expectIntInf ("|Phi(D8)|", PcGroup.order (PcGroup.frattiniSubgroup bdg d8), z 2);
      expectIntInf ("|F(D12)|", PcGroup.order (PcGroup.fittingSubgroup bdg d12), z 6);
      expectIntInf ("|Phi(D12)|", PcGroup.order (PcGroup.frattiniSubgroup bdg d12), z 1);
      expectIntInf ("|F(AGL(1,7))|", PcGroup.order (PcGroup.fittingSubgroup bdg agl), z 7);
      expectIntInf ("|Phi(AGL(1,7))|", PcGroup.order (PcGroup.frattiniSubgroup bdg agl), z 1);
      expectIntInf ("|F(S3 wr S2)|", PcGroup.order (PcGroup.fittingSubgroup bdg w32), z 9);
      expectIntInf ("|Phi(S3 wr S2)|", PcGroup.order (PcGroup.frattiniSubgroup bdg w32), z 1);
      expectIntInf ("|F(C2 wr S4)|", PcGroup.order (PcGroup.fittingSubgroup bdg w24), z 64);
      expectIntInf ("|Phi(C2 wr S4)|", PcGroup.order (PcGroup.frattiniSubgroup bdg w24), z 8);

      (* Leedham-Green SpecialPcgs LGWeights vs GAP 4.12.1! *)
      verifySpecialAg ("S4", s4, [(1, 1, 2), (2, 1, 3), (3, 1, 2), (3, 1, 2)]);
      verifySpecialAg ("A4", a4, [(1, 1, 3), (2, 1, 2), (2, 1, 2)]);
      verifySpecialAg ("D8", d8, [(1, 1, 2), (1, 1, 2), (1, 2, 2)]);
      verifySpecialAg ("Q8", q8, [(1, 1, 2), (1, 1, 2), (1, 2, 2)]);
      verifySpecialAg ("S3 wr S2", w32, [(1, 1, 2), (1, 1, 2), (1, 2, 2), (2, 1, 3), (2, 1, 3)]);
      verifySpecialAg ("ES(3,1,+)", es31p, [(1, 1, 3), (1, 1, 3), (1, 2, 3)])
    end

  (* ---- 4. Conjugacy Classes, Complements, Normal/Maximal/All Subgroups ---- *)
  fun testPcClassesComplementsSubgroups () =
    let
      val s4 = #group (PcGroup.fromPermGroup bdg (PermGroup.sym 4))
      val a4 = #group (PcGroup.fromPermGroup bdg (PermGroup.alt 4))
      val d8 = PcGroup.dihedral 4
      val q8 = PcGroup.extraspecial (z 2, 1, ~1)
      val d12 = PcGroup.dihedral 6
      val agl = #group (PcGroup.fromPermGroup bdg (mkAgl17Perm ()))
      val w32 = #group (PcGroup.fromPermGroup bdg (PermGroup.wreathProduct bdg (PermGroup.sym 3, PermGroup.sym 2)))
      val w24 = #group (PcGroup.fromPermGroup bdg (PermGroup.wreathProduct bdg (PermGroup.cyclic 2, PermGroup.sym 4)))
      val es22p = PcGroup.extraspecial (z 2, 2, 1)
      val es31p = PcGroup.extraspecial (z 3, 1, 1)
      val es31m = PcGroup.extraspecial (z 3, 1, ~1)

      (* Check complements across all normal subgroups *)
      fun checkAllComplements (label : string, g : PcGroup.t, expectedPairs : (IntInf.int * int) list) : unit =
        let
          val ns = PcGroup.normalSubgroups bdg g
          val actualPairs =
            ListSort.sort (fn ((o1, c1), (o2, c2)) =>
              case IntInf.compare (o1, o2) of EQUAL => Int.compare (c1, c2) | c => c)
              (List.map (fn {subgroup = n, order = ord, ...} =>
                let
                  val cs = PcGroup.complements bdg (g, n)
                  val allOk =
                    List.all (fn k =>
                      IntInf.* (PcGroup.order k, ord) = PcGroup.order g
                      andalso PcGroup.order (PcGroup.intersection bdg (k, n)) = oneI) cs
                  val () = Expect.that (label ^ " complements valid for |N|=" ^ IntInf.toString ord, allOk)
                in
                  (ord, List.length cs)
                end) ns)
        in
          Expect.that (label ^ " complement counts match GAP", actualPairs = expectedPairs)
        end

      (* isConjugate tests in S4 *)
      val s4CC = PcGroup.conjugacyClasses bdg s4
      val ccsS4Len6 = List.filter (fn c => #length c = z 6) s4CC
      val r1 = #rep (List.nth (ccsS4Len6, 0))
      val r2 = #rep (List.nth (ccsS4Len6, 1))
      val g0 = hd (PcGroup.pcGens s4)
      val r1Conj = PcGroup.conjugate (s4, r1, g0)
    in
      (* Mecky-Neubuser Conjugacy Classes certified by Class Equation & GAP 4.12.1 *)
      verifyConjClasses ("S4", s4, s4CC, 5, [z 1, z 3, z 6, z 6, z 8]);
      verifyConjClasses ("A4", a4, PcGroup.conjugacyClasses bdg a4, 4, [z 1, z 3, z 4, z 4]);
      verifyConjClasses ("D8", d8, PcGroup.conjugacyClasses bdg d8, 5, [z 1, z 1, z 2, z 2, z 2]);
      verifyConjClasses ("Q8", q8, PcGroup.conjugacyClasses bdg q8, 5, [z 1, z 1, z 2, z 2, z 2]);
      verifyConjClasses ("D12", d12, PcGroup.conjugacyClasses bdg d12, 6, [z 1, z 1, z 2, z 2, z 3, z 3]);
      verifyConjClasses ("AGL(1,7)", agl, PcGroup.conjugacyClasses bdg agl, 7, [z 1, z 6, z 7, z 7, z 7, z 7, z 7]);
      verifyConjClasses ("S3 wr S2", w32, PcGroup.conjugacyClasses bdg w32, 9,
        [z 1, z 4, z 4, z 6, z 6, z 9, z 12, z 12, z 18]);
      verifyConjClasses ("ES(3,1,+)", es31p, PcGroup.conjugacyClasses bdg es31p, 11,
        [z 1, z 1, z 1, z 3, z 3, z 3, z 3, z 3, z 3, z 3, z 3]);
      verifyConjClasses ("ES(2,2,+)", es22p, PcGroup.conjugacyClasses bdg es22p, 17,
        [z 1, z 1, z 2, z 2, z 2, z 2, z 2, z 2, z 2, z 2, z 2, z 2, z 2, z 2, z 2, z 2, z 2]);
      expectInt ("C2 wr S4 #CC = 20", List.length (PcGroup.conjugacyClasses bdg w24), 20);

      (* isConjugate *)
      Expect.that ("S4 isConjugate positive",
        case PcGroup.isConjugate bdg (s4, r1, r1Conj) of
          SOME c => PcGroup.conjugate (s4, r1, c) = r1Conj
        | NONE => false);
      Expect.that ("S4 isConjugate negative (distinct classes)",
        not (Option.isSome (PcGroup.isConjugate bdg (s4, r1, r2))));

      (* 1-Cocycle Complements vs GAP 4.12.1 *)
      checkAllComplements ("S4", s4, [(z 1, 1), (z 4, 1), (z 12, 1), (z 24, 1)]);
      checkAllComplements ("A4", a4, [(z 1, 1), (z 4, 1), (z 12, 1)]);
      checkAllComplements ("D8", d8, [(z 1, 1), (z 2, 0), (z 4, 1), (z 4, 1), (z 4, 2), (z 8, 1)]);
      checkAllComplements ("S3 wr S2", w32, [(z 1, 1), (z 9, 1), (z 18, 0), (z 36, 1), (z 36, 1), (z 36, 2), (z 72, 1)]);

      (* Normal subgroups vs GAP 4.12.1 *)
      expectIntInfList ("S4 normal orders", sortedIntInf (List.map #order (PcGroup.normalSubgroups bdg s4)), [z 1, z 4, z 12, z 24]);
      expectIntInfList ("A4 normal orders", sortedIntInf (List.map #order (PcGroup.normalSubgroups bdg a4)), [z 1, z 4, z 12]);
      expectIntInfList ("D8 normal orders", sortedIntInf (List.map #order (PcGroup.normalSubgroups bdg d8)), [z 1, z 2, z 4, z 4, z 4, z 8]);
      expectIntInfList ("Q8 normal orders", sortedIntInf (List.map #order (PcGroup.normalSubgroups bdg q8)), [z 1, z 2, z 4, z 4, z 4, z 8]);
      expectIntInfList ("D12 normal orders", sortedIntInf (List.map #order (PcGroup.normalSubgroups bdg d12)), [z 1, z 2, z 3, z 6, z 6, z 6, z 12]);
      expectIntInfList ("AGL(1,7) normal orders", sortedIntInf (List.map #order (PcGroup.normalSubgroups bdg agl)), [z 1, z 7, z 14, z 21, z 42]);
      expectIntInfList ("S3 wr S2 normal orders", sortedIntInf (List.map #order (PcGroup.normalSubgroups bdg w32)), [z 1, z 9, z 18, z 36, z 36, z 36, z 72]);
      expectInt ("ES(2,2,+) #normal = 68", List.length (PcGroup.normalSubgroups bdg es22p), 68);
      expectInt ("C2 wr S4 #normal = 11", List.length (PcGroup.normalSubgroups bdg w24), 11);

      (* Maximal subgroups vs GAP 4.12.1 *)
      expectIntInfList ("S4 maximal orders", sortedIntInf (List.map #order (PcGroup.maximalSubgroups bdg s4)), [z 6, z 8, z 12]);
      expectIntInfList ("A4 maximal orders", sortedIntInf (List.map #order (PcGroup.maximalSubgroups bdg a4)), [z 3, z 4]);
      expectIntInfList ("D8 maximal orders", sortedIntInf (List.map #order (PcGroup.maximalSubgroups bdg d8)), [z 4, z 4, z 4]);
      expectIntInfList ("Q8 maximal orders", sortedIntInf (List.map #order (PcGroup.maximalSubgroups bdg q8)), [z 4, z 4, z 4]);
      expectIntInfList ("D12 maximal orders", sortedIntInf (List.map #order (PcGroup.maximalSubgroups bdg d12)), [z 4, z 6, z 6, z 6]);
      expectIntInfList ("AGL(1,7) maximal orders", sortedIntInf (List.map #order (PcGroup.maximalSubgroups bdg agl)), [z 6, z 14, z 21]);
      expectIntInfList ("S3 wr S2 maximal orders", sortedIntInf (List.map #order (PcGroup.maximalSubgroups bdg w32)), [z 8, z 36, z 36, z 36]);
      expectInt ("ES(2,2,+) #max = 15", List.length (PcGroup.maximalSubgroups bdg es22p), 15);
      expectIntInfList ("C2 wr S4 maximal orders", sortedIntInf (List.map #order (PcGroup.maximalSubgroups bdg w24)), [z 96, z 128, z 192, z 192, z 192]);

      (* All subgroup conjugacy classes vs GAP 4.12.1 *)
      expectInt ("S4 #subgroups = 11", List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = NONE} s4), 11);
      expectInt ("A4 #subgroups = 5", List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = NONE} a4), 5);
      expectInt ("D8 #subgroups = 8", List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = NONE} d8), 8);
      expectInt ("Q8 #subgroups = 6", List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = NONE} q8), 6);
      expectInt ("D12 #subgroups = 10", List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = NONE} d12), 10);
      expectInt ("AGL(1,7) #subgroups = 8", List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = NONE} agl), 8);
      expectInt ("S3 wr S2 #subgroups = 26", List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = NONE} w32), 26);
      expectInt ("ES(3,1,+) #subgroups = 11", List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = NONE} es31p), 11);
      expectInt ("ES(3,1,-) #subgroups = 8", List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = NONE} es31m), 8);
      (* Filtered subgroups *)
      expectInt ("S4 subgroups of order 4 = 3",
        List.length (PcGroup.subgroups bdg {orderEqual = SOME (z 4), orderDividing = NONE} s4), 3);
      expectInt ("S4 subgroups dividing 6 = 5 (1, 2xC2, C3, S3)",
        List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = SOME (z 6)} s4), 5)
    end

  (* ---- 5. ELGO Isomorphism Testing & Newman-O'Brien p-Group Generation (5 of ord 8, 14 of ord 16, 5 of ord 27!) ---- *)
  fun testIsomorphismAndPGroupGen () =
    let
      val d8 = PcGroup.dihedral 4
      val es21p = PcGroup.extraspecial (z 2, 1, 1)
      val q8 = PcGroup.extraspecial (z 2, 1, ~1)
      val es22p = PcGroup.extraspecial (z 2, 2, 1)
      val es22m = PcGroup.extraspecial (z 2, 2, ~1)
      val es31p = PcGroup.extraspecial (z 3, 1, 1)
      val es31m = PcGroup.extraspecial (z 3, 1, ~1)
      val w32Pc = PcGroup.wreathProduct bdg (PcGroup.dihedral 3, PcGroup.cyclic 2)
      val w32FromPerm = #group (PcGroup.fromPermGroup bdg (PermGroup.wreathProduct bdg (PermGroup.sym 3, PermGroup.sym 2)))

      fun verifyIso (label : string, g1 : PcGroup.t, g2 : PcGroup.t) : unit =
        case PcGroup.isIsomorphic bdg (g1, g2) of
          NONE => Expect.that (label ^ " should be isomorphic", false)
        | SOME iso =>
            Expect.that (label ^ " iso verified",
              MathMap.verifyIsoOn (op=, op=) (iso, PcGroup.pcGens g1, PcGroup.pcGens g2))

      fun verifyNotIso (label : string, g1 : PcGroup.t, g2 : PcGroup.t) : unit =
        Expect.that (label ^ " should NOT be isomorphic",
          not (Option.isSome (PcGroup.isIsomorphic bdg (g1, g2))))

      fun allPairwiseNonIso (label : string, gs : PcGroup.t list) : unit =
        let
          fun check [] = true
            | check (a :: rest) =
                List.all (fn b => not (Option.isSome (PcGroup.isIsomorphic bdg (a, b)))) rest
                andalso check rest
        in
          Expect.that (label ^ " all pairwise non-isomorphic", check gs)
        end

      (* ---- The 5 groups of order 8 via Newman-O'Brien pGroupDescendants ---- *)
      val c2 = PcGroup.cyclic 2
      val c4 = PcGroup.cyclic 4
      val c2x2 = PcGroup.elementaryAbelian (2, 2)
      val c2x3 = PcGroup.elementaryAbelian (2, 3)
      val c2x4 = PcGroup.elementaryAbelian (2, 4)

      val descC4_1 = PcGroup.pGroupDescendants bdg {group = c4, stepSize = SOME 1, pClass = NONE}
      val descC2x2_1 = PcGroup.pGroupDescendants bdg {group = c2x2, stepSize = SOME 1, pClass = NONE}
      val groupsOrd8 = [c2x3] @ descC4_1 @ descC2x2_1

      (* ---- The 14 groups of order 16 via Newman-O'Brien pGroupDescendants ---- *)
      val c8 = hd descC4_1
      val descC8_1 = PcGroup.pGroupDescendants bdg {group = c8, stepSize = SOME 1, pClass = NONE}
      val descC2x2_2 = PcGroup.pGroupDescendants bdg {group = c2x2, stepSize = SOME 2, pClass = NONE}
      val descOrd8_1 =
        List.concat (List.map (fn g8 =>
          PcGroup.pGroupDescendants bdg {group = g8, stepSize = SOME 1, pClass = NONE}) descC2x2_1)
      val descC2x3_1 = PcGroup.pGroupDescendants bdg {group = c2x3, stepSize = SOME 1, pClass = NONE}
      val groupsOrd16 = [c2x4] @ descC8_1 @ descC2x2_2 @ descOrd8_1 @ descC2x3_1

      (* Verify Q8 is terminal (0 descendants!) *)
      val descQ8 = PcGroup.pGroupDescendants bdg {group = q8, stepSize = NONE, pClass = NONE}

      (* ---- The 5 groups of order 27 via Newman-O'Brien pGroupDescendants ---- *)
      val c9 = PcGroup.cyclic 9
      val c3x2 = PcGroup.elementaryAbelian (3, 2)
      val c3x3 = PcGroup.elementaryAbelian (3, 3)
      val descC9_1 = PcGroup.pGroupDescendants bdg {group = c9, stepSize = SOME 1, pClass = NONE}
      val descC3x2_1 = PcGroup.pGroupDescendants bdg {group = c3x2, stepSize = SOME 1, pClass = NONE}
      val groupsOrd27 = [c3x3] @ descC9_1 @ descC3x2_1

      (* Multi-class expansion from C2 up to pClass 4: [C4, C8, C16] *)
      val chainC2 = PcGroup.pGroupDescendants bdg {group = c2, stepSize = SOME 1, pClass = SOME 4}
    in
      verifyIso ("D8 ~= ES(2,1,+)", d8, es21p);
      verifyNotIso ("D8 !~= Q8", d8, q8);
      verifyNotIso ("ES(2,2,+) !~= ES(2,2,-)", es22p, es22m);
      verifyNotIso ("ES(3,1,+) !~= ES(3,1,-)", es31p, es31m);
      verifyIso ("S3 wr C2 ~= fromPerm(S3 wr S2)", w32Pc, w32FromPerm);

      (* Exact counts matching GAP SmallGroups *)
      expectInt ("desc(C4, step=1) = 1", List.length descC4_1, 1);
      expectInt ("desc(C2^2, step=1) = 3 (C4xC2, D8, Q8)", List.length descC2x2_1, 3);
      expectInt ("TOTAL groups of order 8 = 5", List.length groupsOrd8, 5);
      Expect.that ("all 5 groups have order 8", List.all (fn g => PcGroup.order g = z 8) groupsOrd8);
      allPairwiseNonIso ("5 groups of order 8", groupsOrd8);

      expectInt ("desc(C8, step=1) = 1", List.length descC8_1, 1);
      expectInt ("desc(C2^2, step=2) = 3", List.length descC2x2_2, 3);
      expectInt ("desc(ord8 rank2, step=1) = 5 (2 from C4xC2, 3 from D8, 0 from Q8)", List.length descOrd8_1, 5);
      expectInt ("desc(Q8) = 0 (terminal!)", List.length descQ8, 0);
      expectInt ("desc(C2^3, step=1) = 4", List.length descC2x3_1, 4);
      expectInt ("TOTAL groups of order 16 = 14", List.length groupsOrd16, 14);
      Expect.that ("all 14 groups have order 16", List.all (fn g => PcGroup.order g = z 16) groupsOrd16);
      allPairwiseNonIso ("14 groups of order 16", groupsOrd16);

      expectInt ("desc(C9, step=1) = 1", List.length descC9_1, 1);
      expectInt ("desc(C3^2, step=1) = 3", List.length descC3x2_1, 3);
      expectInt ("TOTAL groups of order 27 = 5", List.length groupsOrd27, 5);
      Expect.that ("all 5 groups have order 27", List.all (fn g => PcGroup.order g = z 27) groupsOrd27);
      allPairwiseNonIso ("5 groups of order 27", groupsOrd27);

      expectIntInfList ("pGroupDescendants C2 pClass=4 orders",
        sortedIntInf (List.map PcGroup.order chainC2), [z 4, z 8, z 16]);
      expectMathError ("pGroupDescendants non-p-group S3 rejected", MathError.Domain,
        fn () => PcGroup.pGroupDescendants bdg {group = PcGroup.dihedral 3, stepSize = NONE, pClass = NONE})
    end

  (* ---- 6. GpcGroup: Finite round-trips, D_inf, H_3(Z), H_3(Z)/<z^5>, Bieberbach, Hyperbolic ---- *)
  fun testGpcGroups () =
    testGpcGroupsInner ()
    handle MathError.Error e => Expect.that ("GpcGroup unexpected MathError: " ^ MathError.format e, false)

  and testGpcGroupsInner () =
    let
      (* 6a. Finite round-trip fromPcGroup / toPcGroupOpt *)
      val s4Pc = #group (PcGroup.fromPermGroup bdg (PermGroup.sym 4))
      val s4Gpc = GpcGroup.fromPcGroup s4Pc
      val s4PcBack = Option.valOf (GpcGroup.toPcGroupOpt s4Gpc)

      (* 6b. Infinite Dihedral D_inf = <s, r | s^2 = 1, r^s = r^-1> *)
      val dInf = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [SOME (z 2), NONE],
        powers = [],
        conjugates = [(1, 0, [(1, z ~1)])],
        invConjugates = [(1, 0, [(1, z ~1)])]
      }
      val dInfGens = GpcGroup.generators dInf
      val sD = List.nth (dInfGens, 0)
      val rD = List.nth (dInfGens, 1)
      val bigExp = IntInf.pow (z 10, 30)
      val rBig = GpcGroup.pow bdg (dInf, rD, bigExp)
      val rBigConj = GpcGroup.conjugate bdg (dInf, rBig, sD)
      val dInfAb = #quot (GpcGroup.abelianQuotient bdg dInf)
      val dInfNq2 = #quot (GpcGroup.nilpotentQuotient bdg (dInf, 2))
      val dInfNq3 = #quot (GpcGroup.nilpotentQuotient bdg (dInf, 3))
      val dInfFit = GpcGroup.fittingSubgroup bdg dInf
      val dInfZ = GpcGroup.center bdg dInf
      val dInfCs = GpcGroup.centralizerElem bdg (dInf, sD)
      val dInfCr = GpcGroup.centralizerElem bdg (dInf, rD)
      val dInfNs = GpcGroup.normalizer bdg (dInf, GpcGroup.subgroup bdg (dInf, [sD]))
      val dInfNr3 = GpcGroup.normalizer bdg (dInf, GpcGroup.subgroup bdg (dInf, [GpcGroup.pow bdg (dInf, rD, z 3)]))

      (* 6c. Discrete Heisenberg Group H_3(Z) = <x, y, z | y^x = y*z> (omit invConjugates to test auto-derivation!) *)
      val h3 = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [NONE, NONE, NONE],
        powers = [],
        conjugates = [(1, 0, [(1, z 1), (2, z 1)])],
        invConjugates = []
      }
      val h3Gens = GpcGroup.generators h3
      val hx = List.nth (h3Gens, 0)
      val hy = List.nth (h3Gens, 1)
      val hz = List.nth (h3Gens, 2)
      val e20 = IntInf.pow (z 10, 20)
      val e40 = IntInf.pow (z 10, 40)
      val bigComm = GpcGroup.commutator bdg (h3, GpcGroup.pow bdg (h3, hy, e20), GpcGroup.pow bdg (h3, hx, e20))
      val h3Z = GpcGroup.center bdg h3
      val h3Der = GpcGroup.derivedSubgroup bdg h3
      val h3Fit = GpcGroup.fittingSubgroup bdg h3
      val h3Lcs = GpcGroup.lowerCentralSeries bdg h3
      val h3Ab = #quot (GpcGroup.abelianQuotient bdg h3)
      val h3Sub36 = GpcGroup.subgroup bdg (h3, [GpcGroup.pow bdg (h3, hx, z 2), GpcGroup.pow bdg (h3, hy, z 3)])
      val h3SubInf = GpcGroup.subgroup bdg (h3, [hx, hz])
      val h3Cx = GpcGroup.centralizerElem bdg (h3, hx)
      val h3Norm = GpcGroup.normalizer bdg (h3, GpcGroup.subgroup bdg (h3, [hx, GpcGroup.pow bdg (h3, hz, z 2)]))
      val h3A = GpcGroup.subgroup bdg (h3, [GpcGroup.pow bdg (h3, hx, z 2), GpcGroup.pow bdg (h3, hy, z 3), GpcGroup.pow bdg (h3, hz, z 2)])
      val h3B = GpcGroup.subgroup bdg (h3, [GpcGroup.pow bdg (h3, hx, z 3), GpcGroup.pow bdg (h3, hy, z 2), GpcGroup.pow bdg (h3, hz, z 3)])
      val h3Inter1 = GpcGroup.intersection bdg (h3A, h3B)
      val h3C1 = GpcGroup.subgroup bdg (h3, [hx, GpcGroup.pow bdg (h3, hz, z 2)])
      val h3C2 = GpcGroup.subgroup bdg (h3, [GpcGroup.mul bdg (h3, hx, hz), GpcGroup.pow bdg (h3, hz, z 2)])
      val h3Inter2 = GpcGroup.intersection bdg (h3C1, h3C2)

      (* 6d. H_3(Z) / <z^5> (infinite nilpotent with torsion C_5 and infinite center of index 25!) *)
      val {quot = h3Mod5, hom = mod5Hom} =
        GpcGroup.quotient bdg (h3, GpcGroup.subgroup bdg (h3, [GpcGroup.pow bdg (h3, hz, z 5)]))
      val h3Mod5Tor = Option.valOf (GpcGroup.torsionSubgroup bdg h3Mod5)
      val h3Mod5Z = GpcGroup.center bdg h3Mod5

      (* 6e. 2D Bieberbach group p_g (Klein bottle, finite relOrder 2 yet TORSION-FREE!) *)
      val pg2d = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [SOME (z 2), NONE, NONE],
        powers = [(0, [(1, z 1)])],
        conjugates = [(2, 0, [(2, z ~1)])],
        invConjugates = []
      }
      val pg2dAb = #quot (GpcGroup.abelianQuotient bdg pg2d)

      (* 6f. 2-gen Klein bottle <a, b | b^a = b^-1> *)
      val klein2 = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [NONE, NONE],
        powers = [],
        conjugates = [(1, 0, [(1, z ~1)])],
        invConjugates = []
      }

      (* 6g. 3D Bieberbach group Z^3 : C_4 screw (g^4 = z, x^g = y, y^g = x^-1) *)
      val bieb3d = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [SOME (z 4), NONE, NONE, NONE],
        powers = [(0, [(3, z 1)])],
        conjugates = [(1, 0, [(2, z 1)]), (2, 0, [(1, z ~1)])],
        invConjugates = []
      }
      val bieb3dAb = #quot (GpcGroup.abelianQuotient bdg bieb3d)

      (* 6h. Hyperbolic Z^2 :| Z with A = [[2,1],[1,1]] (auto-derives invConjugates via GL(2,Z)!) *)
      val hyp = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [NONE, NONE, NONE],
        powers = [],
        conjugates = [(1, 0, [(1, z 2), (2, z 1)]), (2, 0, [(1, z 1), (2, z 1)])],
        invConjugates = []
      }
      val hypAb = #quot (GpcGroup.abelianQuotient bdg hyp)

      (* 6i. Non-nilpotent group with nontrivial finite torsion subgroup: S_3 x Z *)
      val s3xZ = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [NONE, SOME (z 2), SOME (z 3)],
        powers = [],
        conjugates = [(2, 1, [(2, z 2)])],
        invConjugates = []
      }
      val s3xZTor = Option.valOf (GpcGroup.torsionSubgroup bdg s3xZ)

      (* 6j. GpcGroup.homFromImages: H_3(Z) -> S_3 via x |-> (1,2), y |-> (1,2), z |-> 1 *)
      val s3Ctx = Perm.groupCtx 3
      val t12 = Perm.fromCycles (3, [[1, 2]])
      val id3 = Perm.identity 3
      val h3Hom = GpcGroup.homFromImages bdg (h3, s3Ctx, [t12, t12, id3])
    in
      (* Finite round-trip *)
      Expect.that ("S4 Gpc consistent", GpcGroup.isConsistent bdg s4Gpc);
      Expect.that ("S4 Gpc finite", GpcGroup.isFinite s4Gpc);
      expectInt ("S4 Gpc Hirsch = 0", GpcGroup.hirschNumber s4Gpc, 0);
      Expect.that ("S4 Gpc orderOpt = SOME 24", GpcGroup.orderOpt s4Gpc = SOME (z 24));
      Expect.that ("S4 Gpc <-> Pc isomorphic", Option.isSome (PcGroup.isIsomorphic bdg (s4Pc, s4PcBack)));

      (* D_inf vs GAP polycyclic *)
      Expect.that ("D_inf consistent", GpcGroup.isConsistent bdg dInf);
      expectInt ("D_inf Hirsch = 1", GpcGroup.hirschNumber dInf, 1);
      Expect.that ("D_inf infinite", not (GpcGroup.isFinite dInf) andalso not (Option.isSome (GpcGroup.orderOpt dInf)));
      Expect.that ("D_inf toPcGroupOpt = NONE", not (Option.isSome (GpcGroup.toPcGroupOpt dInf)));
      Expect.that ("D_inf non-abelian, non-nilpotent, not TF",
        not (GpcGroup.isAbelian dInf) andalso not (GpcGroup.isNilpotent bdg dInf) andalso not (GpcGroup.isTorsionFree bdg dInf));
      Expect.that ("D_inf torsionSubgroup = NONE", not (Option.isSome (GpcGroup.torsionSubgroup bdg dInf)));
      Expect.that ("D_inf ord(s) = SOME 2", GpcGroup.elemOrderOpt bdg (dInf, sD) = SOME (z 2));
      Expect.that ("D_inf ord(r) = NONE", not (Option.isSome (GpcGroup.elemOrderOpt bdg (dInf, rD))));
      Expect.that ("D_inf huge power conj r^{10^30}^s = r^{-10^30}",
        rBigConj = GpcGroup.pow bdg (dInf, rD, IntInf.~ bigExp));
      expectInt ("D_inf |Z| Hirsch = 0, order = 1", GpcGroup.hirschNumber dInfZ, 0);
      Expect.that ("D_inf Z = 1", GpcGroup.orderOpt dInfZ = SOME oneI);
      Expect.that ("D_inf [G : F] = 2", GpcGroup.indexOpt bdg (dInf, dInfFit) = SOME (z 2));
      Expect.that ("D_inf C(s) = <s> (ord 2)", GpcGroup.orderOpt dInfCs = SOME (z 2));
      Expect.that ("D_inf [G : C(r)] = 2", GpcGroup.indexOpt bdg (dInf, dInfCr) = SOME (z 2));
      Expect.that ("D_inf N(<s>) = <s> (ord 2)", GpcGroup.orderOpt dInfNs = SOME (z 2));
      Expect.that ("D_inf N(<r^3>) = D_inf", GpcGroup.indexOpt bdg (dInf, dInfNr3) = SOME oneI);
      expectInt ("D_inf AbInv freeRank = 0", AbelianGroup.freeRank dInfAb, 0);
      expectIntInfList ("D_inf AbInv = [2,2]", AbelianGroup.invariants dInfAb, [z 2, z 2]);
      Expect.that ("D_inf nilpQuot(2) ord 8", GpcGroup.orderOpt dInfNq2 = SOME (z 8));
      Expect.that ("D_inf nilpQuot(3) ord 16", GpcGroup.orderOpt dInfNq3 = SOME (z 16));
      Expect.that ("D_inf LCS bounded cleanly", List.length (GpcGroup.lowerCentralSeries strictBdg dInf) > 1);

      (* H_3(Z) vs GAP polycyclic *)
      Expect.that ("H3 consistent", GpcGroup.isConsistent bdg h3);
      expectInt ("H3 Hirsch = 3", GpcGroup.hirschNumber h3, 3);
      Expect.that ("H3 nilpotent & torsion-free", GpcGroup.isNilpotent bdg h3 andalso GpcGroup.isTorsionFree bdg h3);
      Expect.that ("H3 torsionSubgroup = SOME 1",
        case GpcGroup.torsionSubgroup bdg h3 of SOME t => GpcGroup.orderOpt t = SOME oneI | NONE => false);
      Expect.that ("H3 huge commutator [y^{10^20}, x^{10^20}] = z^{10^40}",
        bigComm = GpcGroup.pow bdg (h3, hz, e40));
      expectInt ("H3 Z Hirsch = 1", GpcGroup.hirschNumber h3Z, 1);
      expectInt ("H3 G' Hirsch = 1", GpcGroup.hirschNumber h3Der, 1);
      Expect.that ("H3 F = H3", GpcGroup.indexOpt bdg (h3, h3Fit) = SOME oneI);
      Expect.that ("H3 LCS Hirsch = [3, 1, 0]",
        List.map GpcGroup.hirschNumber h3Lcs = [3, 1, 0]);
      expectInt ("H3 AbInv freeRank = 2", AbelianGroup.freeRank h3Ab, 2);
      expectIntInfList ("H3 AbInv torsion = []", AbelianGroup.invariants h3Ab, []);
      Expect.that ("H3 [G : <x^2, y^3>] = 36", GpcGroup.indexOpt bdg (h3, h3Sub36) = SOME (z 36));
      Expect.that ("H3 z^6 in <x^2, y^3>", GpcGroup.member bdg (h3Sub36, GpcGroup.pow bdg (h3, hz, z 6)));
      Expect.that ("H3 z^5 not in <x^2, y^3>", not (GpcGroup.member bdg (h3Sub36, GpcGroup.pow bdg (h3, hz, z 5))));
      Expect.that ("H3 [G : <x, z>] = NONE", not (Option.isSome (GpcGroup.indexOpt bdg (h3, h3SubInf))));
      expectInt ("H3 C(x) Hirsch = 2", GpcGroup.hirschNumber h3Cx, 2);
      Expect.that ("H3 [G : N(<x, z^2>)] = 2", GpcGroup.indexOpt bdg (h3, h3Norm) = SOME (z 2));
      Expect.that ("H3 [G : (<2,3,2> cap <3,2,3>)] = 216", GpcGroup.indexOpt bdg (h3, h3Inter1) = SOME (z 216));
      Expect.that ("H3 (<x,z^2> cap <xz,z^2>) contains x^2, not x",
        GpcGroup.member bdg (h3Inter2, GpcGroup.pow bdg (h3, hx, z 2))
        andalso not (GpcGroup.member bdg (h3Inter2, hx)));

      (* H_3(Z) / <z^5> vs GAP polycyclic *)
      expectInt ("H3/<z^5> Hirsch = 2", GpcGroup.hirschNumber h3Mod5, 2);
      Expect.that ("H3/<z^5> nilpotent, not TF",
        GpcGroup.isNilpotent bdg h3Mod5 andalso not (GpcGroup.isTorsionFree bdg h3Mod5));
      Expect.that ("H3/<z^5> |T| = 5", GpcGroup.orderOpt h3Mod5Tor = SOME (z 5));
      expectInt ("H3/<z^5> Z Hirsch = 2", GpcGroup.hirschNumber h3Mod5Z, 2);
      Expect.that ("H3/<z^5> [G : Z] = 25", GpcGroup.indexOpt bdg (h3Mod5, h3Mod5Z) = SOME (z 25));
      Expect.that ("H3/<z^5> hom maps z^5 -> 1",
        MathMap.applyHom (mod5Hom, GpcGroup.pow bdg (h3, hz, z 5)) = GpcGroup.identity h3Mod5);

      (* Bieberbach 2D p_g vs GAP polycyclic *)
      expectInt ("Bieberbach p_g Hirsch = 2", GpcGroup.hirschNumber pg2d, 2);
      Expect.that ("Bieberbach p_g non-nilpotent, TORSION-FREE!",
        not (GpcGroup.isNilpotent bdg pg2d) andalso GpcGroup.isTorsionFree bdg pg2d);
      Expect.that ("Bieberbach p_g torsionSubgroup = SOME 1",
        case GpcGroup.torsionSubgroup bdg pg2d of SOME t => GpcGroup.orderOpt t = SOME oneI | NONE => false);
      expectInt ("Bieberbach p_g Z Hirsch = 1", GpcGroup.hirschNumber (GpcGroup.center bdg pg2d), 1);
      Expect.that ("Bieberbach p_g [G : F] = 2", GpcGroup.indexOpt bdg (pg2d, GpcGroup.fittingSubgroup bdg pg2d) = SOME (z 2));
      expectInt ("Bieberbach p_g AbInv freeRank = 1", AbelianGroup.freeRank pg2dAb, 1);
      expectIntInfList ("Bieberbach p_g AbInv torsion = [2]", AbelianGroup.invariants pg2dAb, [z 2]);

      (* Klein bottle 2-gen vs GAP *)
      expectInt ("Klein2 Z Hirsch = 1", GpcGroup.hirschNumber (GpcGroup.center bdg klein2), 1);
      Expect.that ("Klein2 [G : F] = 2", GpcGroup.indexOpt bdg (klein2, GpcGroup.fittingSubgroup bdg klein2) = SOME (z 2));

      (* 3D Bieberbach Z^3 : C_4 screw vs GAP polycyclic *)
      expectInt ("Bieberbach 3D Hirsch = 3", GpcGroup.hirschNumber bieb3d, 3);
      Expect.that ("Bieberbach 3D non-nilpotent, TORSION-FREE!",
        not (GpcGroup.isNilpotent bdg bieb3d) andalso GpcGroup.isTorsionFree bdg bieb3d);
      expectInt ("Bieberbach 3D Z Hirsch = 1", GpcGroup.hirschNumber (GpcGroup.center bdg bieb3d), 1);
      Expect.that ("Bieberbach 3D [G : F] = 4", GpcGroup.indexOpt bdg (bieb3d, GpcGroup.fittingSubgroup bdg bieb3d) = SOME (z 4));
      expectInt ("Bieberbach 3D AbInv freeRank = 1", AbelianGroup.freeRank bieb3dAb, 1);
      expectIntInfList ("Bieberbach 3D AbInv torsion = [2]", AbelianGroup.invariants bieb3dAb, [z 2]);

      (* Hyperbolic Z^2 :| Z vs GAP polycyclic *)
      expectInt ("Hyperbolic Hirsch = 3", GpcGroup.hirschNumber hyp, 3);
      Expect.that ("Hyperbolic non-nilpotent & TF",
        not (GpcGroup.isNilpotent bdg hyp) andalso GpcGroup.isTorsionFree bdg hyp);
      Expect.that ("Hyperbolic Z = 1", GpcGroup.orderOpt (GpcGroup.center bdg hyp) = SOME oneI);
      expectInt ("Hyperbolic F Hirsch = 2", GpcGroup.hirschNumber (GpcGroup.fittingSubgroup bdg hyp), 2);
      expectInt ("Hyperbolic AbInv freeRank = 1", AbelianGroup.freeRank hypAb, 1);
      expectIntInfList ("Hyperbolic AbInv torsion = []", AbelianGroup.invariants hypAb, []);

      (* S_3 x Z torsion subgroup *)
      Expect.that ("S_3 x Z torsionSubgroup = S_3 (ord 6)", GpcGroup.orderOpt s3xZTor = SOME (z 6));

      (* GpcGroup.homFromImages & validation *)
      Expect.that ("H3 -> S3 hom maps x*y -> 1", MathMap.applyHom (h3Hom, GpcGroup.mul bdg (h3, hx, hy)) = id3);
      expectMathError ("GpcGroup.homFromImages bad relation rejected", MathError.Domain,
        fn () => GpcGroup.homFromImages bdg (h3, s3Ctx, [t12, Perm.fromCycles (3, [[1, 2, 3]]), id3]));
      expectMathError ("GpcGroup inconsistent presentation rejected", MathError.Domain,
        fn () => GpcGroup.fromPresentation bdg {
          relOrders = Vector.fromList [NONE, NONE],
          powers = [],
          conjugates = [(1, 0, [(1, z 2)])],
          invConjugates = []
        });
      expectMathError ("GpcGroup bad invConjugate rejected", MathError.Domain,
        fn () => GpcGroup.fromPresentation bdg {
          relOrders = Vector.fromList [NONE, NONE],
          powers = [],
          conjugates = [(1, 0, [(1, z ~1)])],
          invConjugates = [(1, 0, [(1, z 1)])]
        });

      (* GpcGroup.fromAbelianGroup & groupCtx *)
      let
        val abMix = AbelianGroup.fromInvariants (2, [z 2, z 6])
        val gMix = GpcGroup.fromAbelianGroup abMix
        val gMixCtx = GpcGroup.groupCtx bdg gMix
      in
        expectInt ("fromAbelianGroup Hirsch = 2", GpcGroup.hirschNumber gMix, 2);
        Expect.that ("fromAbelianGroup abelian", GpcGroup.isAbelian gMix);
        Expect.that ("GpcGroup groupCtx axioms on gens",
          GroupOps.verifyGroupAxioms (gMixCtx, GpcGroup.generators gMix))
      end
    end

  (* ---- 7. Proper Subgroups, Composite RelOrders, Finite Gpc Delegation, and 16 MiB Bomb Bounds ---- *)
  fun testEdgeCasesSubgroupsAndBombs () =
    let
      (* 7a. Proper subgroup A4 < S4 exercised across every PC_GROUP operation *)
      val s4 = #group (PcGroup.fromPermGroup bdg (PermGroup.sym 4))
      val a4Sub = PcGroup.derivedSubgroup s4
      val v4Sub = PcGroup.derivedSubgroup a4Sub
      val a4Standalone = PcGroup.fromCollector (PcGroup.collector a4Sub)
      val {group = spA4, iso = spA4Iso, ag = spA4Ag} = PcGroup.specialPresentation bdg a4Sub
      val {group = pA4, iso = pA4Iso} = PcGroup.toPermGroup bdg a4Sub
      val syl2S4 = PcGroup.sylowSubgroup bdg (s4, z 2)
      val descSyl2 = PcGroup.pGroupDescendants bdg {group = syl2S4, stepSize = SOME 1, pClass = NONE}
      val centV4 = PcGroup.centralizerSubgroup bdg (s4, v4Sub)

      (* 7b. Composite relative order presentations: C_12 ([12]) and D_4 ([2, 4]) *)
      val c12Comp = PcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [12],
        powers = Vector.fromList [[]],
        conjugates = []
      }
      val d8Comp = PcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [2, 4],
        powers = Vector.fromList [[], []],
        conjugates = [(1, 0, [(1, 3)])]
      }
      val c12Gen = hd (PcGroup.pcGens c12Comp)
      val c6Sub = PcGroup.subgroup (c12Comp, [PcGroup.pow (c12Comp, c12Gen, z 2)])
      val {quot = c12Mod6, ...} = PcGroup.quotient (c12Comp, c6Sub)

      (* 7c. Proper subgroup of H_3(Z) and finite GpcGroup delegation *)
      val h3 = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [NONE, NONE, NONE],
        powers = [],
        conjugates = [(1, 0, [(1, z 1), (2, z 1)])],
        invConjugates = []
      }
      val h3Gens = GpcGroup.generators h3
      val hx = List.nth (h3Gens, 0)
      val hy = List.nth (h3Gens, 1)
      val hSub = GpcGroup.subgroup bdg (h3, [GpcGroup.pow bdg (h3, hx, z 2), GpcGroup.pow bdg (h3, hy, z 3)])
      val hSubDer = GpcGroup.derivedSubgroup bdg hSub
      val hSubZ = GpcGroup.center bdg hSub
      val hSubAb = #quot (GpcGroup.abelianQuotient bdg hSub)

      val s4Gpc = GpcGroup.fromPcGroup s4
      val s4GpcGens = GpcGroup.generators s4Gpc
      val s4GpcSub = GpcGroup.subgroup bdg (s4Gpc, [hd s4GpcGens])
      val s4GpcNorm = GpcGroup.normalizer bdg (s4Gpc, s4GpcSub)
      val s4GpcFit = GpcGroup.fittingSubgroup bdg s4Gpc
      val s4GpcZ = GpcGroup.center bdg s4Gpc
      val s4GpcInter = GpcGroup.intersection bdg (s4GpcFit, GpcGroup.derivedSubgroup bdg s4Gpc)

      (* D_inf intersection & normalizer checks *)
      val dInf = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [SOME (z 2), NONE],
        powers = [],
        conjugates = [(1, 0, [(1, z ~1)])],
        invConjugates = []
      }
      val sD = List.nth (GpcGroup.generators dInf, 0)
      val rD = List.nth (GpcGroup.generators dInf, 1)
      val interR = GpcGroup.intersection bdg (
        GpcGroup.subgroup bdg (dInf, [GpcGroup.pow bdg (dInf, rD, z 2)]),
        GpcGroup.subgroup bdg (dInf, [GpcGroup.pow bdg (dInf, rD, z 3)]))
      val interSR = GpcGroup.intersection bdg (
        GpcGroup.subgroup bdg (dInf, [sD]),
        GpcGroup.subgroup bdg (dInf, [rD]))

      (* 7c-reg. Regression: mixed torsion-tail nilpotent GpcGroup (finite relative orders
         with nontrivial tails into infinite generators + nontrivial commutator, plus 7-gen
         MatGroupInf Polenta presentation of mixed Jordan nilpotent group gMixNilp). *)
      val mixTorsionTail = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [SOME (z 2), SOME (z 2), NONE, NONE, NONE],
        powers = [(0, [(1, z 1)]), (1, [(2, z 1)])],
        conjugates = [
          (3, 0, [(3, z 1), (4, z 1)]),
          (3, 1, [(3, z 1), (4, z 2)]),
          (3, 2, [(3, z 1), (4, z 4)])
        ],
        invConjugates = []
      }
      val mttGens = GpcGroup.generators mixTorsionTail
      val mttG0 = List.nth (mttGens, 0)
      val mttG3 = List.nth (mttGens, 3)
      val mttCentG3 = GpcGroup.centralizerElem bdg (mixTorsionTail, mttG3)
      val mttCenter = GpcGroup.center bdg mixTorsionTail
      val mttInter = GpcGroup.intersection bdg (
        GpcGroup.subgroup bdg (mixTorsionTail, [mttG0]),
        mttCentG3)
      val gMixNilp =
        let
          fun mkRatIntMat rows =
            RatMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map Rational.fromInt r)) rows))
        in
          MatGroupInf.fromRatGens (3, [
            mkRatIntMat [[2, 0, 0], [0, 2, 1], [0, 0, 2]],
            mkRatIntMat [[1, 1, 0], [0, 1, 0], [0, 0, 1]]
          ])
        end
      val gMixNilpGpc =
        case MatGroupInf.toGpcGroupRat bdg gMixNilp of
          MathError.Decided (SOME {group, ...}) => group
        | _ => raise Fail "toGpcGroupRat gMixNilp regression setup failed"
      val gMixNilpZ = GpcGroup.center bdg gMixNilpGpc

      (* 7d. 16 MiB bomb bounds *)
      val ea20 = PcGroup.elementaryAbelian (2, 20)
      val hyp = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [NONE, NONE, NONE],
        powers = [],
        conjugates = [(1, 0, [(1, z 2), (2, z 1)]), (2, 0, [(1, z 1), (2, z 1)])],
        invConjugates = []
      }
      val hypG0 = List.nth (GpcGroup.generators hyp, 0)
      val hypG1 = List.nth (GpcGroup.generators hyp, 1)
      val tinyBitBdg : GroupBudget.t =
        GroupBudget.withMath (strictBdg, {
          maxBits = 64,
          maxDegree = #maxDegree MathBudget.strict16MiB,
          maxMatrixDim = #maxMatrixDim MathBudget.strict16MiB,
          maxSeriesTerms = #maxSeriesTerms MathBudget.strict16MiB,
          maxIters = #maxIters MathBudget.strict16MiB,
          maxFactorWork = #maxFactorWork MathBudget.strict16MiB,
          maxDataBytes = #maxDataBytes MathBudget.strict16MiB
        })
    in
      (* 7a assertions *)
      expectIntInf ("|collector a4Sub| = 12", PcCollector.order (PcGroup.collector a4Sub), z 12);
      expectInt ("numGens (collector a4Sub) = 3", PcCollector.numGens (PcGroup.collector a4Sub), 3);
      expectIntInf ("|a4Standalone| = 12", PcGroup.order a4Standalone, z 12);
      Expect.that ("a4Sub ~= a4Standalone", Option.isSome (PcGroup.isIsomorphic bdg (a4Sub, a4Standalone)));
      Expect.that ("specialPresentation on proper subgroup A4 iso",
        MathMap.verifyIsoOn (op=, op=) (spA4Iso, PcGroup.pcGens a4Sub, PcGroup.pcGens spA4));
      Expect.that ("specialPresentation on proper subgroup A4 LGWeights",
        Vector.foldr op:: [] (#weights spA4Ag) = [(1, 1, 3), (2, 1, 2), (2, 1, 2)]);
      verifyConjClasses ("proper subgroup A4", a4Sub, PcGroup.conjugacyClasses bdg a4Sub, 4, [z 1, z 3, z 4, z 4]);
      expectInt ("proper subgroup A4 #normal = 3", List.length (PcGroup.normalSubgroups bdg a4Sub), 3);
      expectInt ("proper subgroup A4 #max = 2", List.length (PcGroup.maximalSubgroups bdg a4Sub), 2);
      expectInt ("proper subgroup A4 #subgroups = 5",
        List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = NONE} a4Sub), 5);
      expectIntInf ("proper subgroup A4 |Carter| = 3", PcGroup.order (PcGroup.carterSubgroup bdg a4Sub), z 3);
      expectIntInf ("proper subgroup A4 |Fitting| = 4", PcGroup.order (PcGroup.fittingSubgroup bdg a4Sub), z 4);
      expectIntInf ("proper subgroup A4 |Frattini| = 1", PcGroup.order (PcGroup.frattiniSubgroup bdg a4Sub), z 1);
      expectInt ("proper subgroup A4 complements of V4 = 1", List.length (PcGroup.complements bdg (a4Sub, v4Sub)), 1);
      expectIntInf ("toPermGroup on proper subgroup A4 ord 12", PermGroup.order pA4, z 12);
      Expect.that ("toPermGroup on proper subgroup A4 iso",
        MathMap.verifyIsoOn (op=, op=) (pA4Iso, PcGroup.pcGens a4Sub, PermGroup.generators pA4));
      expectInt ("pGroupDescendants on proper Sylow-2 of S4 (D8) = 3", List.length descSyl2, 3);
      expectIntInf ("C_{S4}(V4) = V4 (ord 4)", PcGroup.order centV4, z 4);
      Expect.that ("GpcGroup.fromPcGroup on proper subgroup A4 ord 12",
        GpcGroup.orderOpt (GpcGroup.fromPcGroup a4Sub) = SOME (z 12));

      (* 7b composite relOrders assertions *)
      expectIntInf ("|C12 composite / C6| = 2", PcGroup.order c12Mod6, z 2);
      Expect.that ("C12 composite ~= C12 refined", Option.isSome (PcGroup.isIsomorphic bdg (c12Comp, PcGroup.cyclic 12)));
      Expect.that ("D8 composite ~= D8 refined", Option.isSome (PcGroup.isIsomorphic bdg (d8Comp, PcGroup.dihedral 4)));
      expectInt ("D8 composite #subgroups = 8",
        List.length (PcGroup.subgroups bdg {orderEqual = NONE, orderDividing = NONE} d8Comp), 8);
      verifyConjClasses ("D8 composite", d8Comp, PcGroup.conjugacyClasses bdg d8Comp, 5, [z 1, z 1, z 2, z 2, z 2]);

      (* 7c GpcGroup proper subgroup & finite delegation *)
      Expect.that ("H3 sub <x^2, y^3> consistent", GpcGroup.isConsistent bdg hSub);
      expectInt ("H3 sub Hirsch = 3", GpcGroup.hirschNumber hSub, 3);
      Expect.that ("H3 sub nilpotent & TF", GpcGroup.isNilpotent bdg hSub andalso GpcGroup.isTorsionFree bdg hSub);
      expectInt ("H3 sub Z Hirsch = 1", GpcGroup.hirschNumber hSubZ, 1);
      expectInt ("H3 sub G' Hirsch = 1", GpcGroup.hirschNumber hSubDer, 1);
      expectInt ("H3 sub AbInv freeRank = 2", AbelianGroup.freeRank hSubAb, 2);
      Expect.that ("S4 Gpc F(G) ord = 4", GpcGroup.orderOpt s4GpcFit = SOME (z 4));
      Expect.that ("S4 Gpc Z(G) ord = 1", GpcGroup.orderOpt s4GpcZ = SOME oneI);
      Expect.that ("S4 Gpc F cap G' ord = 4", GpcGroup.orderOpt s4GpcInter = SOME (z 4));
      Expect.that ("S4 Gpc normalizer of cyclic sub contains sub",
        Option.isSome (GpcGroup.indexOpt bdg (s4GpcNorm, s4GpcSub)));
      Expect.that ("D_inf [D_inf : (<r^2> cap <r^3>)] = 12", GpcGroup.indexOpt bdg (dInf, interR) = SOME (z 12));
      Expect.that ("D_inf <s> cap <r> = 1", GpcGroup.orderOpt interSR = SOME oneI);

      (* 7c-reg assertions: mixed torsion-tail nilpotent GpcGroup centralizer/center/isNilpotent *)
      Expect.that ("mixTorsionTail consistent", GpcGroup.isConsistent bdg mixTorsionTail);
      expectInt ("mixTorsionTail Hirsch = 3", GpcGroup.hirschNumber mixTorsionTail, 3);
      Expect.that ("mixTorsionTail isNilpotent = true", GpcGroup.isNilpotent bdg mixTorsionTail);
      expectInt ("mixTorsionTail |Z| Hirsch = 1", GpcGroup.hirschNumber mttCenter, 1);
      expectInt ("mixTorsionTail |C(g3)| Hirsch = 2", GpcGroup.hirschNumber mttCentG3, 2);
      Expect.that ("mixTorsionTail <g0> cap C(g3) = 1", GpcGroup.orderOpt mttInter = SOME oneI);
      Expect.that ("gMixNilp 7-gen Gpc isConsistent", GpcGroup.isConsistent bdg gMixNilpGpc);
      Expect.that ("gMixNilp 7-gen Gpc isNilpotent = true", GpcGroup.isNilpotent bdg gMixNilpGpc);
      expectInt ("gMixNilp 7-gen Gpc Z(G) Hirsch = 1", GpcGroup.hirschNumber gMixNilpZ, 1);

      (* 7d 16 MiB bomb bounds & domain error guards *)
      expectMathError ("PcGroup.elements bomb on C2^20 raises Budget", MathError.Budget,
        fn () => PcGroup.elements strictBdg ea20);
      expectMathError ("PcGroup.wreathProduct bomb raises Budget", MathError.Budget,
        fn () => PcGroup.wreathProduct strictBdg (PcGroup.cyclic 2, ea20));
      expectMathError ("GpcGroup.pow bomb on hyperbolic group raises Budget", MathError.Budget,
        fn () => GpcGroup.conjugate tinyBitBdg (hyp, hypG1, GpcGroup.pow tinyBitBdg (hyp, hypG0, z 200)));
      expectMathError ("PcGroup.sylowSubgroup non-prime", MathError.NotPrime,
        fn () => PcGroup.sylowSubgroup bdg (s4, z 4));
      expectMathError ("PcGroup.hallSubgroup non-prime", MathError.NotPrime,
        fn () => PcGroup.hallSubgroup bdg (s4, [z 2, z 9]));
      expectMathError ("PcGroup.pCentralSeries non-prime", MathError.NotPrime,
        fn () => PcGroup.pCentralSeries (s4, z 6));
      expectMathError ("PcGroup.quotient non-normal", MathError.Domain,
        fn () => PcGroup.quotient (s4, syl2S4));
      expectMathError ("PcGroup.complements non-normal", MathError.Domain,
        fn () => PcGroup.complements bdg (s4, syl2S4));
      expectMathError ("GpcGroup.nilpotentQuotient negative c", MathError.Domain,
        fn () => GpcGroup.nilpotentQuotient bdg (dInf, ~1));
      expectMathError ("GpcGroup.quotient non-normal", MathError.Domain,
        fn () => GpcGroup.quotient bdg (dInf, GpcGroup.subgroup bdg (dInf, [sD])));
      expectMathError ("GpcGroup.fromExponents wrong length", MathError.DimensionMismatch,
        fn () => GpcGroup.fromExponents (dInf, Vector.fromList [zeroI]));
      expectMathError ("GpcGroup.fromExponents out-of-range finite", MathError.Domain,
        fn () => GpcGroup.fromExponents (dInf, Vector.fromList [z 2, zeroI]))
    end

  val tests =
    Test.describe "math/group/p1_m2_pc_gpc"
      [Test.it "pc-constructors-and-arith" testPcConstructorsAndArith,
       Test.it "pc-perm-conversions" testPermConversions,
       Test.it "pc-structure-and-special-ag" testPcStructureAndSpecialAg,
       Test.it "pc-classes-complements-subgroups" testPcClassesComplementsSubgroups,
       Test.it "pc-isomorphism-and-pgroup-gen" testIsomorphismAndPGroupGen,
       Test.it "gpc-infinite-and-finite-polycyclic" testGpcGroups,
       Test.it "edge-cases-subgroups-and-bombs" testEdgeCasesSubgroupsAndBombs]
end

structure PcGpcTestMain =
  Main (struct val name = "math/group/p1_m2_pc_gpc" val tests = PcGpcTest.tests end)
val () = PcGpcTestMain.main ()
