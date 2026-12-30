(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/group *)
(* Pillar 1 Milestone P1.M4 acceptance and live GAP 4.12.1 cross-check suite for
   AutoGroup (H74), GroupCohom (H75), and GroupDb (H73). *)

structure AutoCohomDbTest =
struct
  val bdg = GroupBudget.default
  val strictBdg = GroupBudget.strict16MiB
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

  fun intInfListShow (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun expectIntInfList (label : string, actual : IntInf.int list, expected : IntInf.int list) : unit =
    Expect.that
      (label ^ " (got " ^ intInfListShow actual ^ ", expected " ^ intInfListShow expected ^ ")",
       actual = expected)

  fun mkQ8Perm () : PermGroup.t =
    PermGroup.fromGens bdg
      (8,
       [Perm.fromCycles (8, [[1, 2, 3, 4], [5, 6, 7, 8]]),
        Perm.fromCycles (8, [[1, 5, 3, 7], [2, 8, 4, 6]])])

  fun mkPsl27 () : PermGroup.t =
    PermGroup.fromGens bdg
      (8,
       [Perm.fromCycles (8, [[3, 7, 5], [4, 8, 6]]),
        Perm.fromCycles (8, [[1, 2, 6], [3, 4, 8]])])

  fun mkMatFF (ctx : 'a RingCtx.finite_field_ctx, rows : int list list) : 'a MatCtx.mat =
    let val r = #ring (#field ctx) in
      Vector.fromList (List.map (fn row => Vector.fromList (List.map (fn x => #fromInt r (z x)) row)) rows)
    end

  fun mkMatInt (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map (fn row => Vector.fromList (List.map z row)) rows))

  fun fpOrder (g : FpGroup.t) : IntInf.int =
    case ToddCoxeter.index bdg (g, []) of
      MathError.Decided idx => z idx
    | MathError.Undetermined {reason, ...} =>
        (Expect.that ("ToddCoxeter did not close: " ^ reason, false); zeroI)

  fun fpToPerm (g : FpGroup.t) : PermGroup.t =
    case ToddCoxeter.enumerate bdg {strategy = ToddCoxeter.Hybrid, standardize = true} (g, []) of
      MathError.Decided tbl => #permGroup (ToddCoxeter.cosetAction tbl)
    | MathError.Undetermined {reason, ...} =>
        (Expect.that ("ToddCoxeter enumerate failed: " ^ reason, false); PermGroup.trivial 1)

  (* ---- 1. AutoGroup (H74): Abelian, Perm, PC, Outer, PermRep, Holomorph ---- *)

  fun testAutoAbelian () =
    let
      val c1 = AbelianGroup.fromInvariants (0, [])
      val autC1 = AutoGroup.autAbelianGroup bdg c1
      val c12 = AbelianGroup.fromInvariants (0, [z 12])
      val autC12 = AutoGroup.autAbelianGroup bdg c12
      val c15 = AbelianGroup.fromInvariants (0, [z 15])
      val autC15 = AutoGroup.autAbelianGroup bdg c15
      val c2_3 = AbelianGroup.fromInvariants (0, [z 2, z 2, z 2])
      val autC2_3 = AutoGroup.autAbelianGroup bdg c2_3
      val c3_2 = AbelianGroup.fromInvariants (0, [z 3, z 3])
      val autC3_2 = AutoGroup.autAbelianGroup bdg c3_2
      val c2c4 = AbelianGroup.fromInvariants (0, [z 2, z 4])
      val autC2C4 = AutoGroup.autAbelianGroup bdg c2c4
      val c4c4 = AbelianGroup.fromInvariants (0, [z 4, z 4])
      val autC4C4 = AutoGroup.autAbelianGroup bdg c4c4
      val infZ = AbelianGroup.freeAbelian 1
      val repC2_3 = AutoGroup.permRep bdg autC2_3
      val outC2_3 = AutoGroup.outerGroup bdg autC2_3
      val idA = AutoGroup.identity autC2_3
      val g0 = List.hd (AutoGroup.generators autC2_3)
    in
      expectIntInf ("|Aut(C1)|", AutoGroup.order autC1, z 1);
      expectIntInf ("|Aut(C12)| = phi(12) = 4", AutoGroup.order autC12, z 4);
      expectIntInf ("|Out(C12)|", AutoGroup.outerOrder autC12, z 4);
      expectIntInf ("|Aut(C15)| = phi(15) = 8", AutoGroup.order autC15, z 8);
      expectIntInf ("|Aut(C2^3)| = 168", AutoGroup.order autC2_3, z 168);
      expectIntInf ("|Out(C2^3)| = 168", AutoGroup.outerOrder autC2_3, z 168);
      expectIntInf ("|Aut(C3^2)| = 48", AutoGroup.order autC3_2, z 48);
      expectIntInf ("|Aut(C2 x C4)| = 8", AutoGroup.order autC2C4, z 8);
      expectIntInf ("|Aut(C4 x C4)| = 96", AutoGroup.order autC4C4, z 96);
      expectIntInf ("permRep |Aut(C2^3)|", PermGroup.order (#permGroup repC2_3), z 168);
      expectIntInf ("outerGroup |Out(C2^3)|", PermGroup.order (#permGroup outC2_3), z 168);
      Expect.that ("id is inner in Aut(C2^3)", Option.isSome (AutoGroup.isInner (autC2_3, idA)));
      Expect.that ("non-id is not inner in Aut(C2^3)", not (Option.isSome (AutoGroup.isInner (autC2_3, g0))));
      Expect.that ("innerGenerators empty for abelian", null (AutoGroup.innerGenerators autC2_3));
      expectMathError ("autAbelianGroup rejects infinite Z", MathError.Domain,
        fn () => AutoGroup.autAbelianGroup bdg infZ)
    end

  fun verifyAutProps (label : string, g : PermGroup.t, expectedAut : int, expectedOut : int) : Perm.t AutoGroup.t =
    let
      val aut = AutoGroup.autPermGroup bdg g
      val gens = AutoGroup.generators aut
      val innGens = AutoGroup.innerGenerators aut
      val idA = AutoGroup.identity aut
      val gGens = PermGroup.generators g
      val {permGroup = repPg, iso = repIso} = AutoGroup.permRep bdg aut
      val {permGroup = outPg, hom = outHom} = AutoGroup.outerGroup bdg aut
      val aCtx = AutoGroup.groupCtx aut
    in
      expectIntInf (label ^ " |Aut|", AutoGroup.order aut, z expectedAut);
      expectIntInf (label ^ " |Out|", AutoGroup.outerOrder aut, z expectedOut);
      expectIntInf (label ^ " |permRep|", PermGroup.order repPg, z expectedAut);
      expectIntInf (label ^ " |outerGroup|", PermGroup.order outPg, z expectedOut);
      (* Verify right-action composition, inverses, pow, and MathMap.iso on all generators *)
      List.app
        (fn f =>
          let
            val fi = AutoGroup.inv f
            val mIso = AutoGroup.toMathIso f
          in
            Expect.that (label ^ " f * f^-1 = id", AutoGroup.equalAuto (AutoGroup.compose (f, fi), idA));
            Expect.that (label ^ " f^-1 * f = id", AutoGroup.equalAuto (AutoGroup.compose (fi, f), idA));
            Expect.that (label ^ " pow(f, 0) = id", AutoGroup.equalAuto (AutoGroup.pow (f, z 0), idA));
            Expect.that (label ^ " pow(f, -1) = inv f", AutoGroup.equalAuto (AutoGroup.pow (f, z ~1), fi));
            Expect.that (label ^ " toMathIso valid", MathMap.verifyIsoOn (op =, op =) (mIso, gGens, gGens));
            List.app
              (fn x =>
                Expect.that (label ^ " applyInv(f, apply(f, x)) = x",
                  AutoGroup.applyInv (f, AutoGroup.apply (f, x)) = x))
              gGens
          end)
        gens;
      (* Verify right-action composition law (f * h)(x) = h(f(x)) on generator pairs *)
      (case gens of
         f :: h :: _ =>
           let val fh = AutoGroup.compose (f, h) in
             List.app
               (fn x =>
                 Expect.that (label ^ " (f * h)(x) = h(f(x))",
                   AutoGroup.apply (fh, x) = AutoGroup.apply (h, AutoGroup.apply (f, x))))
               gGens
           end
       | _ => ());
      (* Verify every inner generator satisfies isInner returning exact conjugating element g *)
      List.app
        (fn f =>
          (case AutoGroup.isInner (aut, f) of
             NONE => Expect.that (label ^ " inner generator must pass isInner", false)
           | SOME c =>
               (Expect.that (label ^ " isInner element belongs to G", PermGroup.member (g, c));
                Expect.that (label ^ " innerAutomorphism matches f",
                  AutoGroup.equalAuto (AutoGroup.innerAutomorphism (aut, c), f));
                Expect.that (label ^ " inner generator maps to 1 in Out(G)",
                  Perm.isIdentity (MathMap.applyHom (outHom, f))))))
        innGens;
      (* Verify groupCtx axioms and permRep iso on generators *)
      Expect.that (label ^ " groupCtx axioms", GroupOps.verifyGroupAxioms (aCtx, idA :: gens));
      Expect.that (label ^ " permRep iso",
        MathMap.verifyIsoOn (AutoGroup.equalAuto, op =) (repIso, idA :: gens, List.map (fn f => MathMap.applyHom (#forward repIso, f)) (idA :: gens)));
      aut
    end

  fun testAutoPermGroups () =
    let
      val _ = verifyAutProps ("C1", PermGroup.trivial 1, 1, 1)
      val _ = verifyAutProps ("C5", PermGroup.cyclic 5, 4, 4)
      val _ = verifyAutProps ("C8", PermGroup.cyclic 8, 4, 4)
      val _ = verifyAutProps ("C12", PermGroup.cyclic 12, 4, 4)
      val _ = verifyAutProps ("C2^3", PermGroup.elementaryAbelian (2, 3), 168, 168)
      val _ = verifyAutProps ("D4", PermGroup.dihedral 4, 8, 2)
      val _ = verifyAutProps ("Q8", mkQ8Perm (), 24, 6)
      val _ = verifyAutProps ("A4", PermGroup.alt 4, 24, 2)
      val _ = verifyAutProps ("S4", PermGroup.sym 4, 24, 1)
      val _ = verifyAutProps ("A5", PermGroup.alt 5, 120, 2)
      val _ = verifyAutProps ("S5", PermGroup.sym 5, 120, 1)
      val autS6 = verifyAutProps ("S6", PermGroup.sym 6, 1440, 2)
      val _ = verifyAutProps ("D8", PermGroup.dihedral 8, 32, 4)
      val _ = verifyAutProps ("PSL(2,7)", mkPsl27 (), 336, 2)
      (* Cannon-Holt soluble radical lifting tests against GAP 4.12.1:
         Perf(120,1) = 2.A5 = SL(2,5): |Aut| = 120, |Out| = 2;
         Perf(960,1) = 2^4 : A5: |Aut| = 23040, |Out| = 24! *)
      val sl25 = #group (Option.valOf (GroupDb.perfectGroup bdg GroupDb.emptyPermHook (120, 1)))
      val _ = verifyAutProps ("SL(2,5)=2.A5", sl25, 120, 2)
      val ext960 = #group (Option.valOf (GroupDb.perfectGroup bdg GroupDb.emptyPermHook (960, 1)))
      val aut960 = AutoGroup.autPermGroup bdg ext960
      val () = expectIntInf ("2^4 : A5 |Aut| = 23040 (Cannon-Holt radical lift)", AutoGroup.order aut960, z 23040)
      val () = expectIntInf ("2^4 : A5 |Out| = 24 (Cannon-Holt radical lift)", AutoGroup.outerOrder aut960, z 24)
      (* Verify the famous outer automorphism of S6 swaps transpositions with triple transpositions! *)
      val outerS6Opt = List.find (fn f => not (Option.isSome (AutoGroup.isInner (autS6, f)))) (AutoGroup.generators autS6)
    in
      case outerS6Opt of
        NONE => Expect.that ("S6 must have an outer automorphism generator", false)
      | SOME outerF =>
          let
            val t12 = Perm.fromCycles (6, [[1, 2]])
            val img = AutoGroup.apply (outerF, t12)
            val sq = AutoGroup.compose (outerF, outerF)
          in
            expectInt ("S6 outer aut maps (1,2) to support size 6 (triple transposition)", List.length (Perm.support img), 6);
            expectIntInf ("S6 outer aut image of (1,2) has order 2", Perm.order img, z 2);
            Expect.that ("S6 outer aut square is inner", Option.isSome (AutoGroup.isInner (autS6, sq)))
          end
    end

  fun testAutoPcGroups () =
    let
      fun checkPc (label : string, g : PcGroup.t, expAut : int, expOut : int) =
        let
          val aut = AutoGroup.autPcGroup bdg g
          val {permGroup = repPg, ...} = AutoGroup.permRep bdg aut
          val {permGroup = outPg, ...} = AutoGroup.outerGroup bdg aut
        in
          expectIntInf ("Pc " ^ label ^ " |Aut|", AutoGroup.order aut, z expAut);
          expectIntInf ("Pc " ^ label ^ " |Out|", AutoGroup.outerOrder aut, z expOut);
          expectIntInf ("Pc " ^ label ^ " |permRep|", PermGroup.order repPg, z expAut);
          expectIntInf ("Pc " ^ label ^ " |outerGroup|", PermGroup.order outPg, z expOut)
        end
      val pcQ8 =
        case #group (GroupDb.smallGroup bdg GroupDb.emptySmallHook (8, 4)) of
          GroupDb.DbPc p => p
        | _ => PcGroup.cyclic 1
      val pcA4 = #group (PcGroup.fromPermGroup bdg (PermGroup.alt 4))
      val pcS4 = #group (PcGroup.fromPermGroup bdg (PermGroup.sym 4))
      val pcEs27 = PcGroup.extraspecial (z 3, 1, 1)
    in
      checkPc ("C1", PcGroup.cyclic 1, 1, 1);
      checkPc ("C6", PcGroup.cyclic 6, 2, 2);
      checkPc ("C2^3", PcGroup.elementaryAbelian (2, 3), 168, 168);
      checkPc ("D4", PcGroup.dihedral 4, 8, 2);
      checkPc ("Q8", pcQ8, 24, 6);
      checkPc ("D8", PcGroup.dihedral 8, 32, 4);
      checkPc ("A4", pcA4, 24, 2);
      checkPc ("S4", pcS4, 24, 1);
      checkPc ("3^1+2+", pcEs27, 432, 48)
    end

  fun testHolomorph () =
    let
      val c5 = PermGroup.cyclic 5
      val {holomorph = holC5, embedding = embC5} = AutoGroup.holomorphPerm bdg c5
      val s3 = PermGroup.sym 3
      val {holomorph = holS3, embedding = embS3} = AutoGroup.holomorphPerm bdg s3
      val c2_3 = PermGroup.elementaryAbelian (2, 3)
      val {holomorph = holC2_3, ...} = AutoGroup.holomorphPerm bdg c2_3
      val embImgS3 = PermGroup.fromGens bdg (PermGroup.degree holS3, List.map (fn x => MathMap.applyHom (embS3, x)) (PermGroup.generators s3))
    in
      expectIntInf ("|Hol(C5)| = 20", PermGroup.order holC5, z 20);
      expectIntInf ("|Hol(S3)| = 36", PermGroup.order holS3, z 36);
      expectIntInf ("|Hol(C2^3)| = 1344", PermGroup.order holC2_3, z 1344);
      Expect.that ("S3 embeds as normal subgroup of Hol(S3)", PermGroup.isNormal (embImgS3, holS3));
      expectIntInf ("embedded S3 order = 6", PermGroup.order embImgS3, z 6);
      List.app
        (fn x =>
          let val y = MathMap.applyHom (embC5, x) in
            Expect.that ("Hol(C5) embedding preimage exact",
              MathMap.preimageHom (embC5, y) = SOME x)
          end)
        (PermGroup.generators c5)
    end

  (* ---- 2. GroupCohom (H75): H^0, H^1, H^2, Extensions, Res/Cor/Inf ---- *)

  fun testCohomFF () =
    let
      val f2 = RingCtx.gf2FiniteFieldCtx
      val f3 = FiniteField.finiteFieldCtx (FiniteField.init (z 3, 1))
      val f4 = FiniteField.finiteFieldCtx (FiniteField.init (z 2, 2))
      val id1F2 = mkMatFF (f2, [[1]])
      val id1F3 = mkMatFF (f3, [[1]])
      val id1F4 = mkMatFF (f4, [[1]])

      (* 1. H*(C2, F2) trivial *)
      val c2 = PermGroup.cyclic 2
      val cmC2 = GroupCohom.fromPermFF f2 (c2, 1, [id1F2])
      val h0C2 = GroupCohom.h0FF bdg f2 cmC2
      val h1C2 = GroupCohom.h1FF bdg f2 cmC2
      val h2C2 = GroupCohom.h2FF bdg f2 cmC2
      val extsC2 = GroupCohom.extensions bdg f2 cmC2
      val distC2 = GroupCohom.distinctExtensions bdg f2 cmC2
      val distC2Invs = List.map (fn e => AbelianGroup.invariants (FpGroup.abelianInvariants e)) distC2

      (* 2. H*(V4, F2) trivial: 4 distinct extensions C2^3, C4 x C2, D4, Q8! *)
      val v4 = PermGroup.klein4 ()
      val cmV4 = GroupCohom.fromPermFF f2 (v4, 1, List.map (fn _ => id1F2) (PermGroup.generators v4))
      val h0V4 = GroupCohom.h0FF bdg f2 cmV4
      val h1V4 = GroupCohom.h1FF bdg f2 cmV4
      val h2V4 = GroupCohom.h2FF bdg f2 cmV4
      val extsV4 = GroupCohom.extensions bdg f2 cmV4
      val distV4 = GroupCohom.distinctExtensions bdg f2 cmV4
      val distV4Ids =
        List.map
          (fn e =>
            case GroupDb.identifySmallGroup bdg GroupDb.emptySmallHook (fpToPerm e) of
              SOME (_, id) => id
            | NONE => ~1)
          distV4

      (* 3. H*(S3, F2) trivial on PermGroup and PcGroup *)
      val s3 = PermGroup.sym 3
      val cmS3 = GroupCohom.fromPermFF f2 (s3, 1, List.map (fn _ => id1F2) (PermGroup.generators s3))
      val h0S3 = GroupCohom.h0FF bdg f2 cmS3
      val h1S3 = GroupCohom.h1FF bdg f2 cmS3
      val h2S3 = GroupCohom.h2FF bdg f2 cmS3
      val distS3 = GroupCohom.distinctExtensions bdg f2 cmS3
      val distS3Ids =
        List.map
          (fn e =>
            case GroupDb.identifySmallGroup bdg GroupDb.emptySmallHook (fpToPerm e) of
              SOME (_, id) => id
            | NONE => ~1)
          distS3

      (* 4. H*(A5, F2) trivial (NON-SOLVABLE!): Schur multiplier 2.A5 = SL(2,5) of order 120! *)
      val a5 = PermGroup.alt 5
      val cmA5 = GroupCohom.fromPermFF f2 (a5, 1, List.map (fn _ => id1F2) (PermGroup.generators a5))
      val h0A5 = GroupCohom.h0FF bdg f2 cmA5
      val h1A5 = GroupCohom.h1FF bdg f2 cmA5
      val h2A5 = GroupCohom.h2FF bdg f2 cmA5
      val splitA5 = GroupCohom.splitExtension bdg f2 cmA5
      val sl25Fp = GroupCohom.extension bdg f2 (cmA5, List.hd (#basis h2A5))
      val distA5 = GroupCohom.distinctExtensions bdg f2 cmA5

      (* 5. Non-trivial modules: S3 on F2^2 irred (H0=H1=H2=0), C3 on F3^2 unip (H0=H1=H2=1) *)
      val mSwap = mkMatFF (f2, [[0, 1], [1, 0]])
      val mCyc3 = mkMatFF (f2, [[0, 1], [1, 1]])
      val cmS3Irred = GroupCohom.fromPermFF f2 (s3, 2, [mSwap, mCyc3])
      val pcC3 = PcGroup.cyclic 3
      val u3 = mkMatFF (f3, [[1, 1], [0, 1]])
      val cmC3Unip = GroupCohom.fromPcFF f3 (pcC3, 2, [u3])
      val h2C3Unip = GroupCohom.h2FF bdg f3 cmC3Unip

      (* 6. D4, Q8, A4 over F2, A4 over F3, C2 over F4 *)
      val d4 = PermGroup.dihedral 4
      val cmD4 = GroupCohom.fromPermFF f2 (d4, 1, List.map (fn _ => id1F2) (PermGroup.generators d4))
      val q8 = mkQ8Perm ()
      val cmQ8 = GroupCohom.fromPermFF f2 (q8, 1, List.map (fn _ => id1F2) (PermGroup.generators q8))
      val a4 = PermGroup.alt 4
      val cmA4F2 = GroupCohom.fromPermFF f2 (a4, 1, List.map (fn _ => id1F2) (PermGroup.generators a4))
      val cmA4F3 = GroupCohom.fromPermFF f3 (a4, 1, List.map (fn _ => id1F3) (PermGroup.generators a4))
      val cmC2F4 = GroupCohom.fromPermFF f4 (c2, 1, [id1F4])
      val h2C2F4 = GroupCohom.h2FF bdg f4 cmC2F4
      val extC2F4 = GroupCohom.extension bdg f4 (cmC2F4, List.hd (#basis h2C2F4))

      (* 7. Sparse relation matrices *)
      val sp0V4 = GroupCohom.sparseRelationMatrix f2 (cmV4, 0)
      val sp1V4 = GroupCohom.sparseRelationMatrix f2 (cmV4, 1)
      val sp2V4 = GroupCohom.sparseRelationMatrix f2 (cmV4, 2)
      val sp2A5 = GroupCohom.sparseRelationMatrix f2 (cmA5, 2)
    in
      expectInt ("moduleDim(cmS3Irred)", GroupCohom.moduleDim cmS3Irred, 2);
      expectInt ("dim H^0(C2, F2)", #dim h0C2, 1);
      expectInt ("dim H^1(C2, F2)", #dim h1C2, 1);
      expectInt ("dim H^2(C2, F2)", #dim h2C2, 1);
      Expect.that ("verifyOneCocycle C2 basis", GroupCohom.verifyOneCocycle f2 (cmC2, List.hd (#basis h1C2)));
      Expect.that ("verifyTwoCocycle C2 basis", GroupCohom.verifyTwoCocycle f2 (cmC2, List.hd (#basis h2C2)));
      Expect.that ("verifyOneCocycle wrong length false", not (GroupCohom.verifyOneCocycle f2 (cmC2, Vector.fromList [])));
      Expect.that ("verifyTwoCocycle wrong length false", not (GroupCohom.verifyTwoCocycle f2 (cmC2, Vector.fromList [])));
      expectInt ("|extensions(C2, F2)|", List.length extsC2, 2);
      expectInt ("|distinctExtensions(C2, F2)|", List.length distC2, 2);
      Expect.that ("C2 distinct extensions are V4 and C4",
        List.exists (fn invs => invs = [z 2, z 2]) distC2Invs
        andalso List.exists (fn invs => invs = [z 4]) distC2Invs);

      expectInt ("dim H^0(V4, F2)", #dim h0V4, 1);
      expectInt ("dim H^1(V4, F2)", #dim h1V4, 2);
      expectInt ("dim H^2(V4, F2)", #dim h2V4, 3);
      expectInt ("|extensions(V4, F2)|", List.length extsV4, 8);
      expectInt ("|distinctExtensions(V4, F2)| = 4", List.length distV4, 4);
      List.app (fn e => expectIntInf ("V4 ext order 8", fpOrder e, z 8)) distV4;
      (* Exact SmallGroup IDs at order 8: 2=C4xC2, 3=D4, 4=Q8, 5=C2^3 *)
      Expect.that ("V4 distinct extensions are exact {C4xC2, D4, Q8, C2^3}",
        List.exists (fn x => x = 2) distV4Ids
        andalso List.exists (fn x => x = 3) distV4Ids
        andalso List.exists (fn x => x = 4) distV4Ids
        andalso List.exists (fn x => x = 5) distV4Ids);

      expectInt ("dim H^0(S3, F2)", #dim h0S3, 1);
      expectInt ("dim H^1(S3, F2)", #dim h1S3, 1);
      expectInt ("dim H^2(S3, F2)", #dim h2S3, 1);
      expectInt ("|distinctExtensions(S3, F2)| = 2", List.length distS3, 2);
      (* Exact SmallGroup IDs at order 12: 1=Dic3, 4=D6 *)
      Expect.that ("S3 distinct extensions are D6 (12,4) and Dic3 (12,1)",
        List.exists (fn x => x = 1) distS3Ids andalso List.exists (fn x => x = 4) distS3Ids);

      expectInt ("dim H^0(A5, F2)", #dim h0A5, 1);
      expectInt ("dim H^1(A5, F2)", #dim h1A5, 0);
      expectInt ("dim H^2(A5, F2)", #dim h2A5, 1);
      Expect.that ("verifyTwoCocycle A5 basis", GroupCohom.verifyTwoCocycle f2 (cmA5, List.hd (#basis h2A5)));
      expectIntInf ("|splitExtension(A5, F2)| = 120", fpOrder splitA5, z 120);
      expectIntInfList ("splitExtension(A5, F2) abelianization = [2]", AbelianGroup.invariants (FpGroup.abelianInvariants splitA5), [z 2]);
      expectIntInf ("|2.A5 = SL(2,5)| = 120 via ToddCoxeter", fpOrder sl25Fp, z 120);
      expectIntInfList ("2.A5 is perfect (abelianization = [])", AbelianGroup.invariants (FpGroup.abelianInvariants sl25Fp), []);
      expectInt ("|distinctExtensions(A5, F2)| = 2", List.length distA5, 2);

      expectInt ("dim H^0(S3, F2^2 irred)", #dim (GroupCohom.h0FF bdg f2 cmS3Irred), 0);
      expectInt ("dim H^1(S3, F2^2 irred)", #dim (GroupCohom.h1FF bdg f2 cmS3Irred), 0);
      expectInt ("dim H^2(S3, F2^2 irred)", #dim (GroupCohom.h2FF bdg f2 cmS3Irred), 0);

      expectInt ("dim H^0(C3, F3^2 unip)", #dim (GroupCohom.h0FF bdg f3 cmC3Unip), 1);
      expectInt ("dim H^1(C3, F3^2 unip)", #dim (GroupCohom.h1FF bdg f3 cmC3Unip), 1);
      expectInt ("dim H^2(C3, F3^2 unip)", #dim h2C3Unip, 1);
      expectIntInf ("|ext(C3, F3^2 unip)| = 27", fpOrder (GroupCohom.extension bdg f3 (cmC3Unip, List.hd (#basis h2C3Unip))), z 27);

      expectInt ("dim H^1(D4, F2)", #dim (GroupCohom.h1FF bdg f2 cmD4), 2);
      expectInt ("dim H^2(D4, F2)", #dim (GroupCohom.h2FF bdg f2 cmD4), 3);
      expectInt ("dim H^1(Q8, F2)", #dim (GroupCohom.h1FF bdg f2 cmQ8), 2);
      expectInt ("dim H^2(Q8, F2)", #dim (GroupCohom.h2FF bdg f2 cmQ8), 2);
      expectInt ("dim H^1(A4, F2)", #dim (GroupCohom.h1FF bdg f2 cmA4F2), 0);
      expectInt ("dim H^2(A4, F2)", #dim (GroupCohom.h2FF bdg f2 cmA4F2), 1);
      expectInt ("dim H^1(A4, F3)", #dim (GroupCohom.h1FF bdg f3 cmA4F3), 1);
      expectInt ("dim H^2(A4, F3)", #dim (GroupCohom.h2FF bdg f3 cmA4F3), 1);
      expectInt ("dim H^2(C2, F4)", #dim h2C2F4, 1);
      expectIntInf ("|ext(C2, F4)| = 8", fpOrder extC2F4, z 8);

      (* Sparse relation matrix nullspace checks *)
      expectInt ("sparse H^0(V4, F2) nullspace dim = 1", List.length (SparseExactCore.leftNullspace SparseExactCore.defaultBudget (#field f2) sp0V4), 1);
      expectInt ("sparse Z^1(V4, F2) nullspace dim = 2", List.length (SparseExactCore.leftNullspace SparseExactCore.defaultBudget (#field f2) sp1V4), 2);
      expectInt ("sparse Z^2(V4, F2) nullspace dim = 3", List.length (SparseExactCore.leftNullspace SparseExactCore.defaultBudget (#field f2) sp2V4), 3);
      Expect.that ("sparse Z^2(A5, F2) rank > 0", SparseExactCore.rows sp2A5 > 0);

      (* Validation errors *)
      expectMathError ("fromPermFF rejects bad group relation", MathError.Domain,
        fn () => GroupCohom.fromPermFF f2 (c2, 2, [mCyc3]));
      expectMathError ("fromPermFF rejects singular mat", MathError.Domain,
        fn () => GroupCohom.fromPermFF f2 (c2, 1, [mkMatFF (f2, [[0]])]));
      expectMathError ("extension rejects invalid 2-cocycle", MathError.Domain,
        fn () => GroupCohom.extension bdg f2 (cmC2, Vector.fromList []));
      expectMathError ("extensions enforces maxSubgroups budget", MathError.Budget,
        fn () =>
          let val tiny : GroupBudget.t = {
            math = MathBudget.strict16MiB, maxCosets = 100, maxBacktrackNodes = 100,
            maxRewriteRules = 100, maxFsaStates = 100, maxSubgroups = 3, maxCompTreeDepth = 5
          } in
            GroupCohom.extensions tiny f2 cmV4
          end)
    end

  fun testCohomIntAndMod () =
    let
      val id1Z = mkMatInt [[1]]
      val neg1Z = mkMatInt [[~1]]

      (* C4 trivial on Z: H^0 = Z, H^1 = 0, H^2 = Z/4Z *)
      val c4 = PermGroup.cyclic 4
      val cmC4Z = GroupCohom.fromPermInt (c4, 1, [id1Z])
      val h0C4 = GroupCohom.h0Int bdg cmC4Z
      val h1C4 = GroupCohom.h1Int bdg cmC4Z
      val h2C4 = GroupCohom.h2Int bdg cmC4Z

      (* C6 PC trivial on Z: H^0 = Z, H^1 = 0, H^2 = Z/6Z *)
      val pcC6 = PcGroup.cyclic 6
      val cmPcC6Z = GroupCohom.fromPcInt (pcC6, 1, List.map (fn _ => id1Z) (PcGroup.pcGens pcC6))
      val h1PcC6 = GroupCohom.h1Int bdg cmPcC6Z
      val h2PcC6 = GroupCohom.h2Int bdg cmPcC6Z

      (* C2 sign module on Z: H^0 = 0, H^1 = Z/2Z, H^2 = 0 *)
      val c2 = PermGroup.cyclic 2
      val cmC2Sign = GroupCohom.fromPermInt (c2, 1, [neg1Z])
      val h0Sign = GroupCohom.h0Int bdg cmC2Sign
      val h1Sign = GroupCohom.h1Int bdg cmC2Sign
      val h2Sign = GroupCohom.h2Int bdg cmC2Sign

      (* S3 trivial on Z: H^1 = 0, H^2 = Z/2Z *)
      val s3 = PermGroup.sym 3
      val cmS3Z = GroupCohom.fromPermInt (s3, 1, List.map (fn _ => id1Z) (PermGroup.generators s3))
      val h2S3Z = GroupCohom.h2Int bdg cmS3Z

      (* A5 trivial on Z: H^1 = 0, H^2 = 0; A5 trivial on Z/2Z: H^2 = Z/2Z *)
      val a5 = PermGroup.alt 5
      val cmA5Z = GroupCohom.fromPermInt (a5, 1, List.map (fn _ => id1Z) (PermGroup.generators a5))
      val h2A5Z = GroupCohom.h2Int bdg cmA5Z
      val cmA5Mod2 = GroupCohom.fromPermMod (a5, 1, z 2, List.map (fn _ => id1Z) (PermGroup.generators a5))
      val h2A5Mod2 = GroupCohom.h2Int bdg cmA5Mod2

      (* C6 trivial on Z/4Z: H^0 = Z/4Z, H^1 = Z/2Z, H^2 = Z/2Z *)
      val c6 = PermGroup.cyclic 6
      val cmC6Mod4 = GroupCohom.fromPermMod (c6, 1, z 4, [id1Z])
      val h0C6M4 = GroupCohom.h0Int bdg cmC6Mod4
      val h1C6M4 = GroupCohom.h1Int bdg cmC6Mod4
      val h2C6M4 = GroupCohom.h2Int bdg cmC6Mod4
    in
      expectInt ("H^0(C4, Z) freeRank", AbelianGroup.freeRank (#group h0C4), 1);
      expectIntInfList ("H^1(C4, Z) invs", AbelianGroup.invariants (#group h1C4), []);
      expectInt ("H^1(C4, Z) freeRank", AbelianGroup.freeRank (#group h1C4), 0);
      expectIntInfList ("H^2(C4, Z) = Z/4Z", AbelianGroup.invariants (#group h2C4), [z 4]);

      expectIntInfList ("H^1(Pc C6, Z) = 0", AbelianGroup.invariants (#group h1PcC6), []);
      expectIntInfList ("H^2(Pc C6, Z) = Z/6Z", AbelianGroup.invariants (#group h2PcC6), [z 6]);

      expectInt ("H^0(C2, Z_sign) freeRank = 0", AbelianGroup.freeRank (#group h0Sign), 0);
      expectIntInfList ("H^1(C2, Z_sign) = Z/2Z", AbelianGroup.invariants (#group h1Sign), [z 2]);
      expectIntInfList ("H^2(C2, Z_sign) = 0", AbelianGroup.invariants (#group h2Sign), []);

      expectIntInfList ("H^2(S3, Z) = Z/2Z", AbelianGroup.invariants (#group h2S3Z), [z 2]);
      expectIntInfList ("H^2(A5, Z) = 0", AbelianGroup.invariants (#group h2A5Z), []);
      expectIntInfList ("H^2(A5, Z/2Z) = Z/2Z", AbelianGroup.invariants (#group h2A5Mod2), [z 2]);

      expectIntInfList ("H^0(C6, Z/4Z) = Z/4Z", AbelianGroup.invariants (#group h0C6M4), [z 4]);
      expectIntInfList ("H^1(C6, Z/4Z) = Z/2Z", AbelianGroup.invariants (#group h1C6M4), [z 2]);
      expectIntInfList ("H^2(C6, Z/4Z) = Z/2Z", AbelianGroup.invariants (#group h2C6M4), [z 2]);

      expectMathError ("fromPermMod rejects modulus <= 1", MathError.Domain,
        fn () => GroupCohom.fromPermMod (c6, 1, z 1, [id1Z]))
    end

  fun testCohomFunctorial () =
    let
      val f2 = RingCtx.gf2FiniteFieldCtx
      val r2 = #ring (#field f2)
      val id1F2 = mkMatFF (f2, [[1]])

      (* 1. S3 >= C2 (index 3 = 1 mod 2): res * cor = I on H^0, H^1, H^2! *)
      val s3 = PermGroup.sym 3
      val c2Sub = PermGroup.subgroup bdg (s3, [Perm.fromCycles (3, [[1, 2]])])
      val cmS3 = GroupCohom.fromPermFF f2 (s3, 1, List.map (fn _ => id1F2) (PermGroup.generators s3))
      val cmC2Sub = GroupCohom.fromPermFF f2 (c2Sub, 1, [id1F2])
      fun checkCorRes (label, fullM, subM, deg, expectedScalar) =
        let
          val resM = GroupCohom.restriction bdg f2 {fullMod = fullM, subMod = subM, degree = deg}
          val corM = GroupCohom.corestriction bdg f2 {subMod = subM, fullMod = fullM, degree = deg}
          val prod = MatCtx.mul r2 (resM, corM)
          val k = Vector.length prod
          val ok =
            let
              fun chkR i =
                if i >= k then true
                else
                  let
                    fun chkC j =
                      if j >= k then chkR (i + 1)
                      else
                        let val want = if i = j then expectedScalar else #zero r2 in
                          #equal r2 (Vector.sub (Vector.sub (prod, i), j), want) andalso chkC (j + 1)
                        end
                  in
                    chkC 0
                  end
            in
              chkR 0
            end
        in
          Expect.that (label ^ " res * cor = [G:H]*I", ok)
        end

      (* 2. A5 >= Syl_2(A5) = V4 (index 15 = 1 mod 2): res * cor = I on H^2! *)
      val a5 = PermGroup.alt 5
      val v4InA5 = PermBacktrack.sylowSubgroup bdg (a5, z 2)
      val cmA5 = GroupCohom.fromPermFF f2 (a5, 1, List.map (fn _ => id1F2) (PermGroup.generators a5))
      val cmV4A5 = GroupCohom.fromPermFF f2 (v4InA5, 1, List.map (fn _ => id1F2) (PermGroup.generators v4InA5))

      (* 3. V4 >= C2 (index 2 = 0 mod 2): res * cor = 0 on H^1, H^2! *)
      val v4 = PermGroup.klein4 ()
      val c2InV4 = PermGroup.subgroup bdg (v4, [Perm.fromCycles (4, [[1, 2], [3, 4]])])
      val cmV4 = GroupCohom.fromPermFF f2 (v4, 1, List.map (fn _ => id1F2) (PermGroup.generators v4))
      val cmC2V4 = GroupCohom.fromPermFF f2 (c2InV4, 1, [id1F2])

      (* 4. Inflation-Restriction exactness for 1 -> C2 -> V4 -> C2 -> 1 over F2! *)
      val {quot = v4ModC2, ...} = PermGroup.quotient bdg (v4, c2InV4)
      val cmQuot = GroupCohom.fromPermFF f2 (v4ModC2, 1, List.map (fn _ => id1F2) (PermGroup.generators v4ModC2))
      val inf1 = GroupCohom.inflation bdg f2 {quotMod = cmQuot, fullMod = cmV4, degree = 1}
      val res1 = GroupCohom.restriction bdg f2 {fullMod = cmV4, subMod = cmC2V4, degree = 1}
      val comp1 = MatCtx.mul r2 (inf1, res1)
      val inf2 = GroupCohom.inflation bdg f2 {quotMod = cmQuot, fullMod = cmV4, degree = 2}

      (* 5. Inflation for 1 -> C3 -> S3 -> C2 -> 1 over F2: inf on H^1 and H^2 are 1x1 invertible! *)
      val c3InS3 = PermGroup.subgroup bdg (s3, [Perm.fromCycles (3, [[1, 2, 3]])])
      val {quot = s3ModC3, ...} = PermGroup.quotient bdg (s3, c3InS3)
      val cmS3Quot = GroupCohom.fromPermFF f2 (s3ModC3, 1, List.map (fn _ => id1F2) (PermGroup.generators s3ModC3))
      val infS3_1 = GroupCohom.inflation bdg f2 {quotMod = cmS3Quot, fullMod = cmS3, degree = 1}
      val infS3_2 = GroupCohom.inflation bdg f2 {quotMod = cmS3Quot, fullMod = cmS3, degree = 2}
    in
      checkCorRes ("S3/C2 H^0", cmS3, cmC2Sub, 0, true);
      checkCorRes ("S3/C2 H^1", cmS3, cmC2Sub, 1, true);
      checkCorRes ("S3/C2 H^2", cmS3, cmC2Sub, 2, true);
      checkCorRes ("A5/V4 H^2", cmA5, cmV4A5, 2, true);
      checkCorRes ("V4/C2 H^1", cmV4, cmC2V4, 1, false);
      checkCorRes ("V4/C2 H^2", cmV4, cmC2V4, 2, false);

      expectInt ("rank inf H^1(V4/C2 -> V4)", MatCtx.rank (#field f2) inf1, 1);
      expectInt ("rank res H^1(V4 -> C2)", MatCtx.rank (#field f2) res1, 1);
      Expect.that ("inf * res = 0 on H^1(V4)", Vector.all (Vector.all (fn x => not x)) comp1);
      expectInt ("rank inf H^2(V4/C2 -> V4)", MatCtx.rank (#field f2) inf2, 1);
      expectInt ("rank inf H^1(S3/C3 -> S3)", MatCtx.rank (#field f2) infS3_1, 1);
      expectInt ("rank inf H^2(S3/C3 -> S3)", MatCtx.rank (#field f2) infS3_2, 1)
    end

  (* ---- 3. GroupDb (H73): SmallGroups, Transitive, Primitive, Perfect, Atlas, Hooks ---- *)

  fun testSmallGroupsDb () =
    let
      val h = GroupDb.emptySmallHook
      (* Exact GAP 4.12.1 NumberOfSmallGroups for 1..64 *)
      val gapCounts = [
        1, 1, 1, 2, 1, 2, 1, 5, 2, 2, 1, 5, 1, 2, 1, 14,
        1, 5, 1, 5, 2, 2, 1, 15, 2, 2, 5, 4, 1, 4, 1, 51,
        1, 2, 1, 14, 1, 2, 2, 14, 1, 6, 1, 4, 2, 2, 1, 52,
        2, 5, 1, 5, 1, 15, 2, 13, 2, 2, 1, 13, 1, 2, 4, 267
      ]
      val () =
        let
          fun chk (_, []) = ()
            | chk (n, c :: cs) =
                (Expect.that ("NrSmallGroups(" ^ Int.toString n ^ ") = " ^ Int.toString c,
                   GroupDb.numberOfSmallGroups h n = SOME c);
                 chk (n + 1, cs))
        in
          chk (1, gapCounts)
        end

      (* Exhaustive GAP 4.12.1 check of ALL SmallGroups(n, k) for ALL 1 <= n <= 16:
         exact (|Z|, |G'|, primary/abelian invariants) + round-trip identification! *)
      val gapSmall1_16 : (int * (int * int * int * int list) list) list = [
        (1, [(1, 1, 1, [])]),
        (2, [(1, 2, 1, [2])]),
        (3, [(1, 3, 1, [3])]),
        (4, [(1, 4, 1, [4]), (2, 4, 1, [2, 2])]),
        (5, [(1, 5, 1, [5])]),
        (6, [(1, 1, 3, [2]), (2, 6, 1, [2, 3])]),
        (7, [(1, 7, 1, [7])]),
        (8, [(1, 8, 1, [8]), (2, 8, 1, [2, 4]), (3, 2, 2, [2, 2]), (4, 2, 2, [2, 2]), (5, 8, 1, [2, 2, 2])]),
        (9, [(1, 9, 1, [9]), (2, 9, 1, [3, 3])]),
        (10, [(1, 1, 5, [2]), (2, 10, 1, [2, 5])]),
        (11, [(1, 11, 1, [11])]),
        (12, [(1, 2, 3, [4]), (2, 12, 1, [3, 4]), (3, 1, 4, [3]), (4, 2, 3, [2, 2]), (5, 12, 1, [2, 2, 3])]),
        (13, [(1, 13, 1, [13])]),
        (14, [(1, 1, 7, [2]), (2, 14, 1, [2, 7])]),
        (15, [(1, 15, 1, [3, 5])]),
        (16, [
          (1, 16, 1, [16]), (2, 16, 1, [4, 4]), (3, 4, 2, [2, 4]), (4, 4, 2, [2, 4]),
          (5, 16, 1, [2, 8]), (6, 4, 2, [2, 4]), (7, 2, 4, [2, 2]), (8, 2, 4, [2, 2]),
          (9, 2, 4, [2, 2]), (10, 16, 1, [2, 2, 4]), (11, 4, 2, [2, 2, 2]),
          (12, 4, 2, [2, 2, 2]), (13, 4, 2, [2, 2, 2]), (14, 16, 1, [2, 2, 2, 2])
        ])
      ]

      val () =
        List.app
          (fn (n, specs) =>
            let val allG = GroupDb.smallGroupsOfOrder bdg h n in
              expectInt ("smallGroupsOfOrder(" ^ Int.toString n ^ ") count", List.length allG, List.length specs);
              List.app
                (fn (k, zExp, dExp, primExp) =>
                  let
                    val entry = List.nth (allG, k - 1)
                    val tag = "SG(" ^ Int.toString n ^ "," ^ Int.toString k ^ ")"
                  in
                    expectInt (tag ^ " order field", #order entry, n);
                    expectInt (tag ^ " id field", #id entry, k);
                    case #group entry of
                      GroupDb.DbPc pc =>
                        let
                          val zOrd = IntInf.toInt (PcGroup.order (PcGroup.center bdg pc))
                          val dOrd = IntInf.toInt (PcGroup.order (PcGroup.derivedSubgroup pc))
                          val pInvs = AbelianGroup.primaryInvariants (#quot (PcGroup.abelianQuotient pc))
                        in
                          expectIntInf (tag ^ " |G|", PcGroup.order pc, z n);
                          expectInt (tag ^ " |Z|", zOrd, zExp);
                          expectInt (tag ^ " |G'|", dOrd, dExp);
                          expectIntInfList (tag ^ " primaryAbInvs", pInvs, List.map z primExp);
                          Expect.that (tag ^ " round-trip identifySmallPcGroup",
                            GroupDb.identifySmallPcGroup bdg h pc = SOME (n, k))
                        end
                    | GroupDb.DbPerm pg =>
                        (expectIntInf (tag ^ " |G|", PermGroup.order pg, z n);
                         Expect.that (tag ^ " round-trip identifySmallGroup",
                           GroupDb.identifySmallGroup bdg h pg = SOME (n, k)))
                  end)
                specs
            end)
          gapSmall1_16

      (* Sample higher orders 24, 32, 48, 60 (A5!), 64 *)
      fun checkSampleSG (n, k, zExp, dExp) =
        let
          val e = GroupDb.smallGroup bdg h (n, k)
          val tag = "SG(" ^ Int.toString n ^ "," ^ Int.toString k ^ ")"
        in
          case #group e of
            GroupDb.DbPc pc =>
              (expectIntInf (tag ^ " |G|", PcGroup.order pc, z n);
               expectIntInf (tag ^ " |Z|", PcGroup.order (PcGroup.center bdg pc), z zExp);
               expectIntInf (tag ^ " |G'|", PcGroup.order (PcGroup.derivedSubgroup pc), z dExp);
               Expect.that (tag ^ " id round-trip", GroupDb.identifySmallPcGroup bdg h pc = SOME (n, k)))
          | GroupDb.DbPerm pg =>
              (expectIntInf (tag ^ " |G|", PermGroup.order pg, z n);
               expectIntInf (tag ^ " |Z|", PermGroup.order (PermBacktrack.center bdg pg), z zExp);
               expectIntInf (tag ^ " |G'|", PermGroup.order (PermSubgroups.derivedSubgroup bdg pg), z dExp);
               Expect.that (tag ^ " id round-trip", GroupDb.identifySmallGroup bdg h pg = SOME (n, k)))
        end
    in
      checkSampleSG (24, 3, 2, 8);
      checkSampleSG (24, 12, 1, 12);
      checkSampleSG (32, 1, 32, 1);
      checkSampleSG (32, 18, 2, 8);
      checkSampleSG (32, 51, 32, 1);
      checkSampleSG (48, 28, 2, 24);
      checkSampleSG (60, 5, 1, 60);
      checkSampleSG (64, 1, 64, 1);
      checkSampleSG (64, 138, 2, 8);
      checkSampleSG (64, 267, 64, 1);

      (* Identify hand-built PermGroups against GAP IdGroup *)
      Expect.that ("IdGroup Q8 = (8,4)", GroupDb.identifySmallGroup bdg h (mkQ8Perm ()) = SOME (8, 4));
      Expect.that ("IdGroup D4 = (8,3)", GroupDb.identifySmallGroup bdg h (PermGroup.dihedral 4) = SOME (8, 3));
      Expect.that ("IdGroup A4 = (12,3)", GroupDb.identifySmallGroup bdg h (PermGroup.alt 4) = SOME (12, 3));
      Expect.that ("IdGroup S4 = (24,12)", GroupDb.identifySmallGroup bdg h (PermGroup.sym 4) = SOME (24, 12));
      Expect.that ("IdGroup A5 = (60,5)", GroupDb.identifySmallGroup bdg h (PermGroup.alt 5) = SOME (60, 5));
      Expect.that ("IdGroup D8 = (16,7)", GroupDb.identifySmallGroup bdg h (PermGroup.dihedral 8) = SOME (16, 7));

      (* Errors and missing data *)
      Expect.that ("NrSmallGroups(65) = NONE with empty hook", GroupDb.numberOfSmallGroups h 65 = NONE);
      expectMathError ("NrSmallGroups(0) Domain", MathError.Domain, fn () => GroupDb.numberOfSmallGroups h 0);
      expectMathError ("smallGroup(8, 6) Domain", MathError.Domain, fn () => GroupDb.smallGroup bdg h (8, 6));
      expectMathError ("smallGroup(65, 1) DataMissing", MathError.DataMissing, fn () => GroupDb.smallGroup bdg h (65, 1))
    end

  fun testTransPrimPerfectAtlasAndHooks () =
    let
      val ph = GroupDb.emptyPermHook
      val gapTransCounts = [1, 1, 2, 5, 5, 16, 7, 50, 34, 45, 8, 301]
      val () =
        let
          fun chk (_, []) = ()
            | chk (d, c :: cs) =
                (Expect.that ("NrTransitiveGroups(" ^ Int.toString d ^ ") = " ^ Int.toString c,
                   GroupDb.numberOfTransitiveGroups ph d = SOME c);
                 chk (d + 1, cs))
        in
          chk (1, gapTransCounts)
        end

      (* Exhaustive check of ALL TransitiveGroups for degrees 1..6 + round-trip identification! *)
      val gapTrans1_6 : (int * (int * int * bool) list) list = [
        (1, [(1, 1, true)]),
        (2, [(1, 2, true)]),
        (3, [(1, 3, true), (2, 6, true)]),
        (4, [(1, 4, false), (2, 4, false), (3, 8, false), (4, 12, true), (5, 24, true)]),
        (5, [(1, 5, true), (2, 10, true), (3, 20, true), (4, 60, true), (5, 120, true)]),
        (6, [
          (1, 6, false), (2, 6, false), (3, 12, false), (4, 12, false), (5, 18, false),
          (6, 24, false), (7, 24, false), (8, 24, false), (9, 36, false), (10, 36, false),
          (11, 48, false), (12, 60, true), (13, 72, false), (14, 120, true),
          (15, 360, true), (16, 720, true)
        ])
      ]
      val () =
        List.app
          (fn (d, specs) =>
            let val gs = GroupDb.transitiveGroupsOfDegree bdg ph d in
              expectInt ("transitiveGroupsOfDegree(" ^ Int.toString d ^ ")", List.length gs, List.length specs);
              List.app
                (fn (k, ordExp, primExp) =>
                  let
                    val e = List.nth (gs, k - 1)
                    val tag = "T(" ^ Int.toString d ^ "," ^ Int.toString k ^ ")"
                  in
                    expectIntInf (tag ^ " order", PermGroup.order (#group e), z ordExp);
                    expectIntInf (tag ^ " order field", #order e, z ordExp);
                    Expect.that (tag ^ " transitive", PermGroup.isTransitive (#group e));
                    Expect.that (tag ^ " isPrimitive", PermGroup.isPrimitive (#group e) = primExp);
                    Expect.that (tag ^ " round-trip identifyTransitiveGroup",
                      GroupDb.identifyTransitiveGroup bdg ph (#group e) = SOME (d, k))
                  end)
                specs
            end)
          gapTrans1_6

      (* Higher degree TransitiveGroups samples: d=7, 8, 11 (M11), 12 (M12) *)
      val t8_50 = GroupDb.transitiveGroup bdg ph (8, 50)
      val t11_6 = GroupDb.transitiveGroup bdg ph (11, 6)
      val t12_295 = GroupDb.transitiveGroup bdg ph (12, 295)

      (* Exhaustive check of ALL PrimitiveGroups for degrees 1..10 against GAP 4.12.1 *)
      val gapPrimCounts = [1, 1, 2, 2, 5, 4, 7, 7, 11, 9, 8, 6, 9, 4, 6, 22, 10, 4, 8, 4]
      val () =
        let
          fun chk (_, []) = ()
            | chk (d, c :: cs) =
                (Expect.that ("NrPrimitiveGroups(" ^ Int.toString d ^ ") = " ^ Int.toString c,
                   GroupDb.numberOfPrimitiveGroups ph d = SOME c);
                 chk (d + 1, cs))
        in
          chk (1, gapPrimCounts)
        end

      val gapPrim1_10 : (int * int list) list = [
        (1, [1]),
        (2, [2]),
        (3, [3, 6]),
        (4, [12, 24]),
        (5, [5, 10, 20, 60, 120]),
        (6, [60, 120, 360, 720]),
        (7, [7, 14, 21, 42, 168, 2520, 5040]),
        (8, [56, 168, 1344, 168, 336, 20160, 40320]),
        (9, [36, 72, 72, 72, 144, 216, 432, 504, 1512, 181440, 362880]),
        (10, [60, 120, 360, 720, 720, 720, 1440, 1814400, 3628800])
      ]
      val () =
        List.app
          (fn (d, ords) =>
            let val gs = GroupDb.primitiveGroupsOfDegree bdg ph d in
              expectInt ("primitiveGroupsOfDegree(" ^ Int.toString d ^ ")", List.length gs, List.length ords);
              let
                fun chk (_, [], []) = ()
                  | chk (k, e :: es, oExp :: os) =
                      let val tag = "P(" ^ Int.toString d ^ "," ^ Int.toString k ^ ")" in
                        expectIntInf (tag ^ " order", PermGroup.order (#group e), z oExp);
                        Expect.that (tag ^ " isPrimitive", PermGroup.isPrimitive (#group e));
                        chk (k + 1, es, os)
                      end
                  | chk _ = ()
              in
                chk (1, gs, ords)
              end
            end)
          gapPrim1_10

      (* Sample PrimitiveGroups at degrees 11..20 *)
      val p11_6 = GroupDb.primitiveGroup bdg ph (11, 6) (* M11 *)
      val p12_4 = GroupDb.primitiveGroup bdg ph (12, 4) (* M12 *)
      val p15_3 = GroupDb.primitiveGroup bdg ph (15, 3)

      (* PerfectGroups <= 1080 *)
      val perfSpecs = [
        (1, 1), (60, 1), (120, 1), (168, 1), (336, 1), (360, 1),
        (504, 1), (660, 1), (720, 1), (960, 1), (960, 2), (1080, 1)
      ]
      val () =
        List.app
          (fn (ord, id) =>
            case GroupDb.perfectGroup bdg ph (ord, id) of
              NONE => Expect.that ("PerfectGroup(" ^ Int.toString ord ^ "," ^ Int.toString id ^ ") missing", false)
            | SOME e =>
                (expectIntInf ("Perf(" ^ Int.toString ord ^ "," ^ Int.toString id ^ ") order",
                   PermGroup.order (#group e), z ord);
                 Expect.that ("Perf(" ^ Int.toString ord ^ "," ^ Int.toString id ^ ") isPerfect",
                   PermSubgroups.isPerfect bdg (#group e))))
          perfSpecs

      (* Atlas simple groups *)
      val atlasSpecs = [
        ("A5", 60), ("A6", 360), ("A7", 2520), ("A8", 20160),
        ("PSL(2, 7)", 168), ("L2(7)", 168), ("PSL(2, 8)", 504),
        ("PSL(2, 11)", 660), ("PSL(2, 13)", 1092), ("PSL(2, 17)", 2448), ("PSL(2, 19)", 3420),
        ("PSL(3, 2)", 168), ("PSL(3, 3)", 5616), ("PSL(3, 4)", 20160),
        ("Sp(4, 2)'", 360), ("Sp(4, 3)", 25920), ("PSU(3, 3)", 6048), ("Sz(8)", 29120),
        ("M11", 7920), ("M12", 95040), ("M22", 443520), ("M23", 10200960),
        ("J1", 175560), ("J2", 604800)
      ]
      val () =
        List.app
          (fn (nm, ordExp) =>
            case GroupDb.atlasSimpleGroup bdg nm of
              NONE => Expect.that ("atlasSimpleGroup " ^ nm ^ " missing", false)
            | SOME g => expectIntInf ("atlasSimpleGroup " ^ nm ^ " order", PermGroup.order g, z ordExp))
          atlasSpecs

      (* Pure external hook integration tests *)
      val customSmallHook : GroupDb.small_hook = {
        countOfOrder = fn n => if n = 65 then SOME 1 else if n = 77 then SOME 1 else NONE,
        loadPcSpec = fn (65, 1) =>
          SOME {name = "C65", relOrders = Vector.fromList [5, 13],
                powers = Vector.fromList [[], []], conjugates = []}
          | _ => NONE,
        loadPermGens = fn (77, 1) =>
          let
            val cyc7 = Perm.fromCycles (18, [[1,2,3,4,5,6,7]])
            val cyc11 = Perm.fromCycles (18, [[8,9,10,11,12,13,14,15,16,17,18]])
          in
            SOME {name = "C77", degree = 18, gens = [Perm.toImages cyc7, Perm.toImages cyc11]}
          end
          | _ => NONE
      }
      val sg65 = GroupDb.smallGroup bdg customSmallHook (65, 1)
      val sg77 = GroupDb.smallGroup bdg customSmallHook (77, 1)

      val customPermHook : GroupDb.perm_hook = {
        countOfDegree = fn d => if d = 13 then SOME 1 else if d = 21 then SOME 1 else NONE,
        loadGens = fn (13, 1) =>
          let val c13 = Perm.fromCycles (13, [[1,2,3,4,5,6,7,8,9,10,11,12,13]]) in
            SOME {name = "C13", order = z 13, gens = [Perm.toImages c13]}
          end
          | (21, 1) =>
          let val c21 = Perm.fromCycles (21, [[1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21]]) in
            SOME {name = "C21", order = z 21, gens = [Perm.toImages c21]}
          end
          | _ => NONE
      }
      val t13 = GroupDb.transitiveGroup bdg customPermHook (13, 1)
      val p21 = GroupDb.primitiveGroup bdg customPermHook (21, 1)
    in
      expectIntInf ("T(8,50) = S8 order", PermGroup.order (#group t8_50), z 40320);
      expectIntInf ("T(11,6) = M11 order", PermGroup.order (#group t11_6), z 7920);
      expectIntInf ("T(12,295) = M12 order", PermGroup.order (#group t12_295), z 95040);
      Expect.that ("identifyTransitiveGroup A4(4) = (4,4)", GroupDb.identifyTransitiveGroup bdg ph (PermGroup.alt 4) = SOME (4, 4));
      Expect.that ("identifyTransitiveGroup S4(4) = (4,5)", GroupDb.identifyTransitiveGroup bdg ph (PermGroup.sym 4) = SOME (4, 5));
      Expect.that ("identifyTransitiveGroup D4(4) = (4,3)", GroupDb.identifyTransitiveGroup bdg ph (PermGroup.dihedral 4) = SOME (4, 3));
      Expect.that ("identifyTransitiveGroup A5(5) = (5,4)", GroupDb.identifyTransitiveGroup bdg ph (PermGroup.alt 5) = SOME (5, 4));
      Expect.that ("identifyTransitiveGroup S5(5) = (5,5)", GroupDb.identifyTransitiveGroup bdg ph (PermGroup.sym 5) = SOME (5, 5));
      Expect.that ("identifyTransitiveGroup M11 = (11,6)", GroupDb.identifyTransitiveGroup bdg ph (#group t11_6) = SOME (11, 6));
      expectMathError ("identifyTransitiveGroup rejects intransitive", MathError.Domain,
        fn () => GroupDb.identifyTransitiveGroup bdg ph (PermGroup.trivial 4));

      Expect.that ("P(11,6) is primitive", PermGroup.isPrimitive (#group p11_6));
      Expect.that ("P(12,4) is primitive", PermGroup.isPrimitive (#group p12_4));
      Expect.that ("P(15,3) is primitive", PermGroup.isPrimitive (#group p15_3));
      Expect.that ("atlasSimpleGroup unknown returns NONE", not (Option.isSome (GroupDb.atlasSimpleGroup bdg "NotAGroup")));
      Expect.that ("perfectGroup absent returns NONE", not (Option.isSome (GroupDb.perfectGroup bdg ph (60, 2))));

      (* Hook checks *)
      Expect.that ("hook SmallGroup(65,1) name", #name sg65 = "C65");
      Expect.that ("hook identifySmallPcGroup C65",
        case #group sg65 of
          GroupDb.DbPc pc => GroupDb.identifySmallPcGroup bdg customSmallHook pc = SOME (65, 1)
        | _ => false);
      Expect.that ("hook SmallGroup(77,1) name", #name sg77 = "C77");
      Expect.that ("hook identifySmallGroup C77",
        case #group sg77 of
          GroupDb.DbPerm pg => GroupDb.identifySmallGroup bdg customSmallHook pg = SOME (77, 1)
        | _ => false);
      expectIntInf ("hook TransitiveGroup(13,1) order", PermGroup.order (#group t13), z 13);
      Expect.that ("hook identifyTransitiveGroup C13",
        GroupDb.identifyTransitiveGroup bdg customPermHook (PermGroup.cyclic 13) = SOME (13, 1));
      expectIntInf ("hook PrimitiveGroup(21,1) order", PermGroup.order (#group p21), z 21)
    end

  val tests =
    Test.describe "math/group/p1_m4"
      [Test.it "auto-abelian" testAutoAbelian,
       Test.it "auto-perm-groups" testAutoPermGroups,
       Test.it "auto-pc-groups" testAutoPcGroups,
       Test.it "auto-holomorph" testHolomorph,
       Test.it "cohom-ff" testCohomFF,
       Test.it "cohom-int-mod" testCohomIntAndMod,
       Test.it "cohom-functorial" testCohomFunctorial,
       Test.it "group-db-small" testSmallGroupsDb,
       Test.it "group-db-trans-prim-perf-atlas-hooks" testTransPrimPerfectAtlasAndHooks]
end

structure AutoCohomDbTestMain =
  Main (struct val name = "math/group/p1_m4" val tests = AutoCohomDbTest.tests end)
val () = AutoCohomDbTestMain.main ()
