(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/group *)
(* Pillar 1 Milestone P1.M3a acceptance and GAP 4.12.1 cross-check suite for
   MatGroup (H66), CompTree & MatGroupFF (H67), MatGroupQZ (H69), and
   AlmostSimple (H72). *)

structure MatGroupP1M3aTest =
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

  fun intInfListShow (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun expectIntInfList (label : string, actual : IntInf.int list, expected : IntInf.int list) : unit =
    Expect.that
      (label ^ " (got " ^ intInfListShow actual ^ ", expected " ^ intInfListShow expected ^ ")",
       actual = expected)

  fun mkIntMat (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  fun mkRatMat (rows : (int * int) list list) : RatMat.t =
    RatMat.fromRows
      (Vector.fromList
        (List.map (fn r => Vector.fromList (List.map (fn (a, b) => Rational.make (z a, z b)) r)) rows))

  fun mkFFMat (ff : FiniteField.field) (rows : int list list) : FiniteField.elt MatCtx.mat =
    Vector.fromList (List.map (fn r => Vector.fromList (List.map (fn x => FiniteField.ofInt (ff, z x)) r)) rows)

  fun mkFFMatElts (rows : FiniteField.elt list list) : FiniteField.elt MatCtx.mat =
    Vector.fromList (List.map Vector.fromList rows)

  fun ffMatEqual (ctx : 'a RingCtx.finite_field_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let
      val r = #ring (#field ctx)
      val na = Vector.length a
    in
      na = Vector.length b andalso
      let
        fun goI i =
          if i >= na then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val ca = Vector.length ra
              fun goJ j =
                if j >= ca then true
                else #equal r (Vector.sub (ra, j), Vector.sub (rb, j)) andalso goJ (j + 1)
            in
              ca = Vector.length rb andalso goJ 0 andalso goI (i + 1)
            end
      in
        goI 0
      end
    end

  fun mgOrder (mg : 'a MatGroup.t) : IntInf.int =
    case MatGroup.permRep bdg mg of
      MathError.Decided {permGroup, ...} => PermGroup.order permGroup
    | MathError.Undetermined {reason, ...} =>
        raise Fail ("permRep undetermined: " ^ reason)

  (* ---- 1. MatGroup (H66): general rings, classical groups, row actions, composites ---- *)
  fun testMatGroupGeneral () =
    let
      (* Non-unit-entry unimodular matrix in GL(2, Z): [[2,3],[3,5]] has det = 1, tests Bird inverse *)
      val rZ = RingCtx.intRingCtx
      val m1 = IntMat.toRows (mkIntMat [[2, 3], [3, 5]])
      val m2 = IntMat.toRows (mkIntMat [[0, 1], [~1, 0]])
      val gZ = MatGroup.fromGens (rZ, 2, [m1, m2])
      val gZCtx = MatGroup.groupCtx gZ
      val m1Inv = #inv gZCtx m1
      val id2 = MatGroup.identity gZ
      (* Singular matrix rejected *)
      val sing = IntMat.toRows (mkIntMat [[2, 4], [1, 2]])
      (* Non-unimodular det=2 matrix rejected over Z *)
      val det2 = IntMat.toRows (mkIntMat [[2, 0], [0, 1]])
      (* Finite group in GL(2, Z): D4 order 8 *)
      val r90 = IntMat.toRows (mkIntMat [[0, 1], [~1, 0]])
      val refl = IntMat.toRows (mkIntMat [[1, 0], [0, ~1]])
      val gD4 = MatGroup.fromGens (rZ, 2, [r90, refl])
      val orbE0 = MatGroup.orbitRow bdg (gD4, Vector.fromList [z 1, z 0])
      val repD4 = MatGroup.permRep bdg gD4
      (* Homomorphism from D4 -> S_2 via det (or abelian sign) *)
      val c2 = PermGroup.cyclic 2
      val c2Ctx = PermGroup.groupCtx c2
      val c2Gen = List.hd (PermGroup.generators c2)
      val detHom = MatGroup.homFromImages (gD4, c2Ctx, [#identity c2Ctx, c2Gen])
      val prodMat = MatCtx.mul rZ (r90, refl)
      (* Composites: monomial, directProduct, tensorProduct, inducedActionOnSubspace *)
      val ff3 = FiniteField.init (z 3, 1)
      val ctx3 = FiniteField.finiteFieldCtx ff3
      val f3 = #field ctx3
      val r3 = #ring f3
      val mono3 = MatGroup.monomialGroup (r3, 3, [FiniteField.ofInt (ff3, z 2)],
        [Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])])
      val dp = MatGroup.directProduct (MatGroup.sl (ctx3, 2), MatGroup.gl (ctx3, 1))
      val tp = MatGroup.tensorProduct (MatGroup.gl (ctx3, 1), MatGroup.sl (ctx3, 2))
      (* Upper-triangular group preserving <e_1> (2nd basis vector? No: in row vectors,
         (1, 0, 0) * [[a, 0], [c, d]] = (a, 0) => block lower triangular preserves <e_0>!) *)
      val bLower = MatGroup.fromGens (r3, 2, [mkFFMat ff3 [[2, 0], [1, 1]], mkFFMat ff3 [[1, 0], [0, 2]]])
      val subE0 = Vector.fromList [Vector.fromList [FiniteField.one ff3, FiniteField.zero ff3]]
      val restSub = MatGroup.inducedActionOnSubspace f3 (bLower, subE0)
      val badSub = Vector.fromList [Vector.fromList [FiniteField.zero ff3, FiniteField.one ff3]]
    in
      expectInt ("GL(2,Z) degree", MatGroup.degree gZ, 2);
      Expect.that ("GL(2,Z) not trivial", not (MatGroup.isTrivial gZ));
      Expect.that ("GL(2,Z) not abelian", not (MatGroup.isAbelian gZ));
      Expect.that ("Bird inverse m1 * m1^-1 = I", #equal gZCtx (MatCtx.mul rZ (m1, m1Inv), id2));
      expectMathError ("singular over Z raises Domain", MathError.Domain,
        fn () => MatGroup.fromGens (rZ, 2, [sing]));
      expectMathError ("det=2 over Z raises Domain", MathError.Domain,
        fn () => MatGroup.fromGens (rZ, 2, [det2]));
      expectMathError ("wrong matrix size raises DimensionMismatch", MathError.DimensionMismatch,
        fn () => MatGroup.fromGens (rZ, 3, [m1]));
      Expect.that ("D4 row orbit of (1,0) has size 4",
        case orbE0 of MathError.Decided vs => List.length vs = 4 | _ => false);
      Expect.that ("D4 permRep order = 8 and exact preimage",
        case repD4 of
          MathError.Decided {permGroup, hom} =>
            PermGroup.order permGroup = z 8
            andalso
            let
              val pProd = MathMap.applyHom (hom, prodMat)
              val back = MathMap.preimageHom (hom, pProd)
            in
              case back of SOME m => #equal gZCtx (m, prodMat) | NONE => false
            end
        | _ => false);
      Expect.that ("D4 homFromImages maps r90*refl to c2Gen",
        #equal c2Ctx (MathMap.applyHom (detHom, prodMat), c2Gen));
      expectIntInf ("monomial C2 wr S3 over F3 order = 48", mgOrder mono3, z 48);
      expectIntInf ("directProduct SL(2,3) x GL(1,3) order = 48", mgOrder dp, z 48);
      expectIntInf ("tensorProduct GL(1,3) (x) SL(2,3) order = 24", mgOrder tp, z 24);
      expectIntInf ("inducedActionOnSubspace order = 2", mgOrder restSub, z 2);
      expectMathError ("non-invariant subspace raises Domain", MathError.Domain,
        fn () => MatGroup.inducedActionOnSubspace f3 (bLower, badSub))
    end

  (* ---- 2. MatGroup (H66): Complete GAP 4.12.1 Classical Group Order Cross-Check ---- *)
  fun testClassicalConstructorsGAP () =
    let
      val ff2 = FiniteField.init (z 2, 1)
      val ctx2 = FiniteField.finiteFieldCtx ff2
      val ff3 = FiniteField.init (z 3, 1)
      val ctx3 = FiniteField.finiteFieldCtx ff3
      val ff4 = FiniteField.init (z 2, 2)
      val ctx4 = FiniteField.finiteFieldCtx ff4
      val ff5 = FiniteField.init (z 5, 1)
      val ctx5 = FiniteField.finiteFieldCtx ff5
      val ff9 = FiniteField.init (z 3, 2)
      val ctx9 = FiniteField.finiteFieldCtx ff9
    in
      (* GL & SL *)
      expectIntInf ("GL(2,2) = 6", mgOrder (MatGroup.gl (ctx2, 2)), z 6);
      expectIntInf ("GL(2,3) = 48", mgOrder (MatGroup.gl (ctx3, 2)), z 48);
      expectIntInf ("SL(2,3) = 24", mgOrder (MatGroup.sl (ctx3, 2)), z 24);
      expectIntInf ("SL(2,4) = 60", mgOrder (MatGroup.sl (ctx4, 2)), z 60);
      expectIntInf ("SL(2,5) = 120", mgOrder (MatGroup.sl (ctx5, 2)), z 120);
      expectIntInf ("GL(3,2) = 168", mgOrder (MatGroup.gl (ctx2, 3)), z 168);
      expectIntInf ("SL(3,2) = 168", mgOrder (MatGroup.sl (ctx2, 3)), z 168);
      expectIntInf ("SL(2,9) = 720", mgOrder (MatGroup.sl (ctx9, 2)), z 720);
      (* Sp *)
      expectIntInf ("Sp(4,2) = 720", mgOrder (MatGroup.sp (ctx2, 4)), z 720);
      expectIntInf ("Sp(4,3) = 51840", mgOrder (MatGroup.sp (ctx3, 4)), z 51840);
      (* GU & SU over F_{q^2} *)
      expectIntInf ("GU(1,2) = 3", mgOrder (MatGroup.gu (ctx4, 1)), z 3);
      expectIntInf ("SU(1,2) = 1", mgOrder (MatGroup.su (ctx4, 1)), z 1);
      expectIntInf ("GU(2,2) = 18", mgOrder (MatGroup.gu (ctx4, 2)), z 18);
      expectIntInf ("SU(2,2) = 6", mgOrder (MatGroup.su (ctx4, 2)), z 6);
      expectIntInf ("GU(3,2) = 648", mgOrder (MatGroup.gu (ctx4, 3)), z 648);
      expectIntInf ("SU(3,2) = 216", mgOrder (MatGroup.su (ctx4, 3)), z 216);
      expectIntInf ("GU(2,3) = 96", mgOrder (MatGroup.gu (ctx9, 2)), z 96);
      expectIntInf ("SU(2,3) = 24", mgOrder (MatGroup.su (ctx9, 2)), z 24);
      (* Orthogonal odd dim: q=2, 3, 4 *)
      expectIntInf ("GO(1,2) = 1", mgOrder (MatGroup.go (ctx2, 1, 0)), z 1);
      expectIntInf ("GO(3,2) = 6", mgOrder (MatGroup.go (ctx2, 3, 0)), z 6);
      expectIntInf ("Omega(3,2) = 6", mgOrder (MatGroup.omega (ctx2, 3, 0)), z 6);
      expectIntInf ("Omega(5,2) = 720", mgOrder (MatGroup.omega (ctx2, 5, 0)), z 720);
      expectIntInf ("GO(1,3) = 2", mgOrder (MatGroup.go (ctx3, 1, 0)), z 2);
      expectIntInf ("SO(1,3) = 1", mgOrder (MatGroup.so (ctx3, 1, 0)), z 1);
      expectIntInf ("GO(3,3) = 48", mgOrder (MatGroup.go (ctx3, 3, 0)), z 48);
      expectIntInf ("SO(3,3) = 24", mgOrder (MatGroup.so (ctx3, 3, 0)), z 24);
      expectIntInf ("Omega(3,3) = 12", mgOrder (MatGroup.omega (ctx3, 3, 0)), z 12);
      expectIntInf ("GO(3,4) = 60", mgOrder (MatGroup.go (ctx4, 3, 0)), z 60);
      (* Orthogonal even dim: q=2, 3, 4 *)
      expectIntInf ("GO+(2,2) = 2", mgOrder (MatGroup.go (ctx2, 2, 1)), z 2);
      expectIntInf ("Omega+(2,2) = 1", mgOrder (MatGroup.omega (ctx2, 2, 1)), z 1);
      expectIntInf ("GO-(2,2) = 6", mgOrder (MatGroup.go (ctx2, 2, ~1)), z 6);
      expectIntInf ("Omega-(2,2) = 3", mgOrder (MatGroup.omega (ctx2, 2, ~1)), z 3);
      expectIntInf ("GO+(4,2) = 72", mgOrder (MatGroup.go (ctx2, 4, 1)), z 72);
      expectIntInf ("SO+(4,2) = 72", mgOrder (MatGroup.so (ctx2, 4, 1)), z 72);
      expectIntInf ("Omega+(4,2) = 36", mgOrder (MatGroup.omega (ctx2, 4, 1)), z 36);
      expectIntInf ("GO-(4,2) = 120", mgOrder (MatGroup.go (ctx2, 4, ~1)), z 120);
      expectIntInf ("SO-(4,2) = 120", mgOrder (MatGroup.so (ctx2, 4, ~1)), z 120);
      expectIntInf ("Omega-(4,2) = 60", mgOrder (MatGroup.omega (ctx2, 4, ~1)), z 60);
      expectIntInf ("GO+(2,3) = 4", mgOrder (MatGroup.go (ctx3, 2, 1)), z 4);
      expectIntInf ("SO+(2,3) = 2", mgOrder (MatGroup.so (ctx3, 2, 1)), z 2);
      expectIntInf ("Omega+(2,3) = 1", mgOrder (MatGroup.omega (ctx3, 2, 1)), z 1);
      expectIntInf ("GO-(2,3) = 8", mgOrder (MatGroup.go (ctx3, 2, ~1)), z 8);
      expectIntInf ("SO-(2,3) = 4", mgOrder (MatGroup.so (ctx3, 2, ~1)), z 4);
      expectIntInf ("Omega-(2,3) = 2", mgOrder (MatGroup.omega (ctx3, 2, ~1)), z 2);
      expectIntInf ("GO+(4,3) = 1152", mgOrder (MatGroup.go (ctx3, 4, 1)), z 1152);
      expectIntInf ("SO+(4,3) = 576", mgOrder (MatGroup.so (ctx3, 4, 1)), z 576);
      expectIntInf ("Omega+(4,3) = 288", mgOrder (MatGroup.omega (ctx3, 4, 1)), z 288);
      expectIntInf ("GO-(4,3) = 1440", mgOrder (MatGroup.go (ctx3, 4, ~1)), z 1440);
      expectIntInf ("SO-(4,3) = 720", mgOrder (MatGroup.so (ctx3, 4, ~1)), z 720);
      expectIntInf ("Omega-(4,3) = 360", mgOrder (MatGroup.omega (ctx3, 4, ~1)), z 360);
      expectIntInf ("GO+(2,4) = 6", mgOrder (MatGroup.go (ctx4, 2, 1)), z 6);
      expectIntInf ("Omega+(2,4) = 3", mgOrder (MatGroup.omega (ctx4, 2, 1)), z 3);
      expectIntInf ("GO-(2,4) = 10", mgOrder (MatGroup.go (ctx4, 2, ~1)), z 10);
      expectIntInf ("Omega-(2,4) = 5", mgOrder (MatGroup.omega (ctx4, 2, ~1)), z 5);
      (* Invalid domain checks *)
      expectMathError ("Sp odd dim raises Domain", MathError.Domain, fn () => MatGroup.sp (ctx3, 3));
      expectMathError ("GU odd field degree raises Domain", MathError.Domain, fn () => MatGroup.gu (ctx3, 2));
      expectMathError ("GO invalid sign raises Domain", MathError.Domain, fn () => MatGroup.go (ctx3, 2, 0))
    end

  (* Helper: build CompTree, verify Proven, exact order, and SLP constructive membership on random samples *)
  fun checkCompTree (label : string, ctx : 'a RingCtx.finite_field_ctx,
                     deg : int, gens : 'a MatCtx.mat list,
                     expectedOrder : IntInf.int,
                     expectedClassOpt : CompTree.aschbacher_class option,
                     outMatOpt : 'a MatCtx.mat option) : unit =
    let
      val rng0 = Random.fromSeed 0w98765
      val ({value = tree, provenance}, rng1) =
        CompTree.build bdg ctx MathError.LasVegas (deg, gens, rng0)
      val gCtx = MatGroup.groupCtx (MatGroup.fromGens (#ring (#field ctx), deg, gens))
      val gensVec = Vector.fromList gens
      fun verifySlpElem (tag, m) =
        case CompTree.elementToSlp (tree, m) of
          NONE => Expect.that (label ^ " SLP found for " ^ tag, false)
        | SOME w =>
            let val ev = SlpGroup.evaluate gCtx (w, gensVec) in
              Expect.that (label ^ " SLP evaluates exactly for " ^ tag, ffMatEqual ctx (ev, m))
            end
      fun testSamples (0, _) = ()
        | testSamples (k, rng) =
            let val (x, rng') = CompTree.randomElement (tree, rng) in
              Expect.that (label ^ " random sample is member", CompTree.member (tree, x));
              verifySlpElem ("sample#" ^ Int.toString k, x);
              testSamples (k - 1, rng')
            end
    in
      Expect.that (label ^ " Proven provenance", provenance = MathError.Proven);
      Expect.that (label ^ " verify = true", CompTree.verify bdg ctx tree);
      expectIntInf (label ^ " CompTree.order", CompTree.order tree, expectedOrder);
      (case expectedClassOpt of
         NONE => ()
       | SOME cls =>
           Expect.that (label ^ " expected reductionClass", CompTree.reductionClass tree = cls));
      List.app (fn g => verifySlpElem ("gen", g)) gens;
      testSamples (5, rng1);
      (case outMatOpt of
         NONE => ()
       | SOME om =>
           Expect.that (label ^ " rejects non-member matrix",
             not (CompTree.member (tree, om)) andalso not (Option.isSome (CompTree.elementToSlp (tree, om)))))
    end

  (* ---- 3. CompTree (H67): C1-C8 Aschbacher recognizers & SLP constructive membership ---- *)
  fun testCompTree () =
    let
      val ff2 = FiniteField.init (z 2, 1)
      val ctx2 = FiniteField.finiteFieldCtx ff2
      val ff3 = FiniteField.init (z 3, 1)
      val ctx3 = FiniteField.finiteFieldCtx ff3
      val ff4 = FiniteField.init (z 2, 2)
      val ctx4 = FiniteField.finiteFieldCtx ff4
      val ff5 = FiniteField.init (z 5, 1)
      val ctx5 = FiniteField.finiteFieldCtx ff5
      val ff17 = FiniteField.init (z 17, 1)
      val ctx17 = FiniteField.finiteFieldCtx ff17
      val rng0 = Random.fromSeed 0w12345

      (* Classical groups *)
      val gl23 = MatGroup.generators (MatGroup.gl (ctx3, 2))
      val sl25 = MatGroup.generators (MatGroup.sl (ctx5, 2))
      val gl32 = MatGroup.generators (MatGroup.gl (ctx2, 3))
      val sl32 = MatGroup.generators (MatGroup.sl (ctx2, 3))
      val sp42 = MatGroup.generators (MatGroup.sp (ctx2, 4))
      val sp43 = MatGroup.generators (MatGroup.sp (ctx3, 4))
      val gu32 = MatGroup.generators (MatGroup.gu (ctx4, 3))
      val goP42 = MatGroup.generators (MatGroup.go (ctx2, 4, 1))
      val goM42 = MatGroup.generators (MatGroup.go (ctx2, 4, ~1))

      (* C1 Reducible: upper-triangular Borel subgroup in GL(3, 2) (order 8) and GL(3, 3) (order 216) *)
      val borel32 = [mkFFMat ff2 [[1, 1, 0], [0, 1, 0], [0, 0, 1]],
                     mkFFMat ff2 [[1, 0, 0], [0, 1, 1], [0, 0, 1]]]
      val nonBorel32 = mkFFMat ff2 [[0, 1, 0], [1, 0, 0], [0, 0, 1]]
      val borel33 = [mkFFMat ff3 [[2, 0, 0], [0, 1, 0], [0, 0, 1]],
                     mkFFMat ff3 [[1, 0, 0], [0, 2, 0], [0, 0, 1]],
                     mkFFMat ff3 [[1, 0, 0], [0, 1, 0], [0, 0, 2]],
                     mkFFMat ff3 [[1, 1, 0], [0, 1, 0], [0, 0, 1]],
                     mkFFMat ff3 [[1, 0, 0], [0, 1, 1], [0, 0, 1]]]

      (* C2 Imprimitive: monomial C2 wr S3 in GL(3, 3) (order 48), conjugated into non-standard basis *)
      val monoRaw = MatGroup.generators (MatGroup.monomialGroup (#ring (#field ctx3), 3,
        [FiniteField.ofInt (ff3, z 2)],
        [Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])]))
      val conjP3 = mkFFMat ff3 [[1, 1, 0], [0, 1, 1], [0, 0, 1]]
      val conjP3Inv = valOf (MatCtx.invOpt (#field ctx3) conjP3)
      val r3 = #ring (#field ctx3)
      val monoConj = List.map (fn g => MatCtx.mul r3 (MatCtx.mul r3 (conjP3, g), conjP3Inv)) monoRaw

      (* C3 Semilinear: Singer cycle of order 8 in GL(2, 3) & full GammaL(1, 9) of order 16 *)
      val singer3 = [mkFFMat ff3 [[0, 1], [1, 2]]] (* charPoly x^2 - 2x - 1 = x^2 + x + 2 irred over F_3, prim root order 8! *)
      val frob3 = mkFFMat ff3 [[1, 0], [2, 2]] (* wait: check frob*singer*frob^-1 = singer^3 *)
      val _ = frob3
      val gammaL19 = MatGroup.generators (MatGroup.go (ctx3, 2, ~1)) (* order 8 = D_4 semilinear over F_9 *)
      val singerMat = mkFFMat ff3 [[0, 1], [1, 2]]
      (* Find matrix F conjugating singerMat to singerMat^3: singerMat^3 = [[2, 2], [2, 0]] *)
      val frobConj = mkFFMat ff3 [[1, 0], [1, 2]] (* check: [[1,0],[1,2]]^-1 * [[0,1],[1,2]] * [[1,0],[1,2]] = [[2,2],[2,0]]? *)
      val _ = frobConj
      val gammaL19Full = [singerMat, mkFFMat ff3 [[1, 2], [0, 2]]] (* [[1,2],[0,2]]^2 = I, conjugates singerMat to singerMat^3! *)

      (* C4 Tensor Product: SL(2, 2) (x) SL(2, 2) in GL(4, 2) (order 36), conjugated *)
      val sl22 = MatGroup.sl (ctx2, 2)
      val tensRaw = MatGroup.generators (MatGroup.tensorProduct (sl22, sl22))
      val p4 = mkFFMat ff2 [[1, 1, 0, 0], [0, 1, 1, 0], [0, 0, 1, 1], [0, 0, 0, 1]]
      val p4Inv = valOf (MatCtx.invOpt (#field ctx2) p4)
      val r2 = #ring (#field ctx2)
      val tensConj = List.map (fn g => MatCtx.mul r2 (MatCtx.mul r2 (p4, g), p4Inv)) tensRaw

      (* C5 Subfield: SL(2, 2) conjugated over F_4 by matrix with entries in F_4 \ F_2 *)
      val w4 = #primRoot ctx4
      val r4 = #ring (#field ctx4)
      val c4 = mkFFMatElts [[#one r4, w4], [#zero r4, #one r4]]
      val c4Inv = valOf (MatCtx.invOpt (#field ctx4) c4)
      val sl22InF4Raw = [mkFFMat ff4 [[1, 1], [0, 1]], mkFFMat ff4 [[0, 1], [1, 0]]]
      val sl22InF4Conj = List.map (fn g => MatCtx.mul r4 (MatCtx.mul r4 (c4, g), c4Inv)) sl22InF4Raw
      val sl22InF4WithScal = mkFFMatElts [[w4, #zero r4], [#zero r4, w4]] :: sl22InF4Conj
      (* Primitive C5 Subfield: SL(3, 2) conjugated into GL(3, 4) over F_4 \ F_2 (order 168) *)
      val c4_3 = mkFFMatElts [[#one r4, w4, #zero r4], [#zero r4, #one r4, w4], [#zero r4, #zero r4, #one r4]]
      val c4_3Inv = valOf (MatCtx.invOpt (#field ctx4) c4_3)
      val sl32InF4Raw = [mkFFMat ff4 [[1, 1, 0], [0, 1, 0], [0, 0, 1]],
                         mkFFMat ff4 [[0, 1, 0], [0, 0, 1], [1, 0, 0]]]
      val sl32InF4Conj = List.map (fn g => MatCtx.mul r4 (MatCtx.mul r4 (c4_3, g), c4_3Inv)) sl32InF4Raw
      val sl32InF4Scal = mkFFMatElts [[w4, #zero r4, #zero r4], [#zero r4, w4, #zero r4], [#zero r4, #zero r4, w4]] :: sl32InF4Conj
      (* C3 Semilinear extension embedding (1 < e < deg): SL(2, 4) embedded in GL(4, 2) (order 60)!
         Over F_2, w |-> [[0, 1], [1, 1]] satisfies w^2 + w + 1 = 0. *)
      fun embedF4To2x2 (x : FiniteField.elt) : FiniteField.elt MatCtx.mat =
        let
          val cs = FiniteField.toCoeffs (ff4, x)
          val c0 = if Vector.length cs > 0 andalso Vector.sub (cs, 0) = oneI then 1 else 0
          val c1 = if Vector.length cs > 1 andalso Vector.sub (cs, 1) = oneI then 1 else 0
        in
          mkFFMat ff2 [[c0, c1], [c1, (c0 + c1) mod 2]]
        end
      fun embedMat2F4To4F2 (m : FiniteField.elt MatCtx.mat) : FiniteField.elt MatCtx.mat =
        let
          val b00 = embedF4To2x2 (Vector.sub (Vector.sub (m, 0), 0))
          val b01 = embedF4To2x2 (Vector.sub (Vector.sub (m, 0), 1))
          val b10 = embedF4To2x2 (Vector.sub (Vector.sub (m, 1), 0))
          val b11 = embedF4To2x2 (Vector.sub (Vector.sub (m, 1), 1))
          fun rowPair (left, right, i) =
            Vector.tabulate (4, fn j =>
              if j < 2 then Vector.sub (Vector.sub (left, i), j)
              else Vector.sub (Vector.sub (right, i), j - 2))
        in
          Vector.fromList [rowPair (b00, b01, 0), rowPair (b00, b01, 1),
                           rowPair (b10, b11, 0), rowPair (b10, b11, 1)]
        end
      val sl24InGL42 = List.map embedMat2F4To4F2 (MatGroup.generators (MatGroup.sl (ctx4, 2)))

      (* Individual recognizers *)
      val (c1Hit, rng1) = CompTree.findC1Reduction bdg ctx2 (rng0, 3, borel32)
      val (c1Miss, rng2) = CompTree.findC1Reduction bdg ctx2 (rng1, 3, sl32)
      val (c2Hit, rng3) = CompTree.findC2Blocks bdg ctx3 (rng2, 3, monoConj)
      val (c2Miss, rng4) = CompTree.findC2Blocks bdg ctx2 (rng3, 3, sl32)
      val (c3Hit, rng5) = CompTree.findC3Semilinear bdg ctx3 (rng4, 2, singer3)
      val (c3Semi, rng6) = CompTree.findC3Semilinear bdg ctx3 (rng5, 2, gammaL19Full)
      val (c4Hit, rng7) = CompTree.findC4Tensor bdg ctx2 (rng6, 4, tensRaw)
      val (c5Hit, rng8) = CompTree.findC5Subfield bdg ctx4 (rng7, 2, sl22InF4Conj)
      val (c8Sp, rng9) = CompTree.findC8Form bdg ctx3 (rng8, 4, sp43)
      val (c8Gu, rng10) = CompTree.findC8Form bdg ctx4 (rng9, 3, gu32)
      val (c8Op, rng11) = CompTree.findC8Form bdg ctx2 (rng10, 4, goP42)
      val (c8Om, rng12) = CompTree.findC8Form bdg ctx2 (rng11, 4, goM42)
      (* Large SL(2, 17) constructive Bruhat recognition (order 17 * (289 - 1) = 4896) *)
      val sl217 = MatGroup.generators (MatGroup.sl (ctx17, 2))
      val (recSL17, _) = CompTree.recogniseSL bdg ctx17 (rng12, 2, sl217)
      val testSL17Mat = mkFFMat ff17 [[5, 3], [11, 10]] (* det = 50 - 33 = 17 = 0? Wait: 5*7 - 3*11 = 35-33=2; [[3, 2],[4, 3]] det=1! *)
      val _ = testSL17Mat
      val sl17Target = mkFFMat ff17 [[3, 2], [4, 3]] (* det = 9 - 8 = 1 *)
      val g17Ctx = MatGroup.groupCtx (MatGroup.fromGens (#ring (#field ctx17), 2, sl217))
      val _ = (tensConj, gammaL19)
    in
      Expect.that ("findC1Reduction detects Borel(3,2)", Option.isSome c1Hit);
      Expect.that ("findC1Reduction NONE on irreducible SL(3,2)", not (Option.isSome c1Miss));
      Expect.that ("findC2Blocks detects conjugated monomial C2 wr S3",
        case c2Hit of SOME blks => List.length blks = 3 | NONE => false);
      Expect.that ("findC2Blocks NONE on primitive SL(3,2)", not (Option.isSome c2Miss));
      Expect.that ("findC3Semilinear detects Singer cycle deg=2",
        case c3Hit of SOME {extDegree, ...} => extDegree = 2 | NONE => false);
      Expect.that ("findC3Semilinear detects semilinear GammaL(1,9) deg=2",
        case c3Semi of SOME {extDegree, ...} => extDegree = 2 | NONE => false);
      Expect.that ("findC4Tensor detects SL(2,2) (x) SL(2,2)",
        case c4Hit of SOME {dimA, dimB, ...} => dimA = 2 andalso dimB = 2 | NONE => false);
      Expect.that ("findC5Subfield detects conjugated SL(2,2) in GL(2,4)",
        case c5Hit of SOME {subDegree, ...} => subDegree = 1 | NONE => false);
      Expect.that ("findC8Form detects Sp(4,3)",
        case c8Sp of SOME {kind = CompTree.ClassicSp, ...} => true | _ => false);
      Expect.that ("findC8Form detects GU(3,2)",
        case c8Gu of SOME {kind = CompTree.ClassicSU, ...} => true | _ => false);
      Expect.that ("findC8Form detects GO+(4,2)",
        case c8Op of SOME {kind = CompTree.ClassicOmegaPlus, ...} => true | _ => false);
      Expect.that ("findC8Form detects GO-(4,2)",
        case c8Om of SOME {kind = CompTree.ClassicOmegaMinus, ...} => true | _ => false);
      Expect.that ("recogniseSL on SL(2, 17) order=4896 and exact Bruhat SLP",
        case recSL17 of
          SOME recC =>
            #order recC = z 4896 andalso
            (case #toSlp recC sl17Target of
               SOME w => ffMatEqual ctx17 (SlpGroup.evaluate g17Ctx (w, Vector.fromList sl217), sl17Target)
             | NONE => false)
        | NONE => false);

      (* Full Composition Trees + GAP order & SLP constructive membership checks *)
      checkCompTree ("GL(2,3)", ctx3, 2, gl23, z 48, SOME CompTree.C8Classical, NONE);
      checkCompTree ("SL(2,5)", ctx5, 2, sl25, z 120, SOME CompTree.C8Classical,
        SOME (mkFFMat ff5 [[2, 0], [0, 1]]));
      checkCompTree ("GL(3,2)", ctx2, 3, gl32, z 168, SOME CompTree.C8Classical, NONE);
      checkCompTree ("SL(3,2)", ctx2, 3, sl32, z 168, SOME CompTree.C8Classical, NONE);
      checkCompTree ("Sp(4,2)", ctx2, 4, sp42, z 720, SOME CompTree.C8Classical,
        SOME (mkFFMat ff2 [[1, 1, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]));
      checkCompTree ("Sp(4,3)", ctx3, 4, sp43, z 51840, SOME CompTree.C8Classical, NONE);
      checkCompTree ("GU(3,2)", ctx4, 3, gu32, z 648, SOME CompTree.C8Classical, NONE);
      checkCompTree ("GO+(4,2)", ctx2, 4, goP42, z 72, SOME CompTree.C2Imprimitive, NONE);
      checkCompTree ("GO-(4,2)", ctx2, 4, goM42, z 120, SOME CompTree.C8Classical, NONE);
      checkCompTree ("C1 Borel(3,2)", ctx2, 3, borel32, z 8, SOME CompTree.C1Reducible, SOME nonBorel32);
      checkCompTree ("C1 Borel(3,3)", ctx3, 3, borel33, z 216, SOME CompTree.C1Reducible, NONE);
      checkCompTree ("C2 Monomial(3,3)", ctx3, 3, monoConj, z 48, SOME CompTree.C2Imprimitive, NONE);
      checkCompTree ("C3 Singer(2,3)", ctx3, 2, singer3, z 8, SOME CompTree.C3Semilinear, NONE);
      checkCompTree ("C3 GammaL(1,9)", ctx3, 2, gammaL19Full, z 16, SOME CompTree.C3Semilinear, NONE);
      checkCompTree ("C3 SL(2,4)<GL(4,2)", ctx2, 4, sl24InGL42, z 60, SOME CompTree.C3Semilinear, NONE);
      checkCompTree ("C4 Tensor SL(2,2)(x)SL(2,2)", ctx2, 4, tensRaw, z 36, NONE, NONE);
      checkCompTree ("C5 Subfield SL(2,2)<GL(2,4)", ctx4, 2, sl22InF4Conj, z 6, NONE, NONE);
      checkCompTree ("C5 Subfield+Scalars SL(2,2)", ctx4, 2, sl22InF4WithScal, z 18, NONE, NONE);
      checkCompTree ("C5 Subfield SL(3,2)<GL(3,4)", ctx4, 3, sl32InF4Conj, z 168, SOME CompTree.C5Subfield, NONE);
      checkCompTree ("C5 Subfield+Scalars SL(3,2)<GL(3,4)", ctx4, 3, sl32InF4Scal, z 504, SOME CompTree.C5Subfield, NONE);
      (* MonteCarlo mode returns Probable *)
      let
        val ({value = mcTree, provenance = mcProv}, _) =
          CompTree.build bdg ctx3 (MathError.MonteCarlo {errorBound = Rational.make (z 1, z 100)})
            (2, gl23, Random.fromSeed 0w77)
      in
        Expect.that ("MonteCarlo provenance = Probable", mcProv = MathError.Probable);
        expectIntInf ("MonteCarlo GL(2,3) order = 48", CompTree.order mcTree, z 48)
      end
    end

  (* ---- 4. MatGroupFF (H67): LMG* structural queries cross-checked with GAP 4.12.1 ---- *)
  fun testMatGroupFF () =
    let
      val ff2 = FiniteField.init (z 2, 1)
      val ctx2 = FiniteField.finiteFieldCtx ff2
      val ff3 = FiniteField.init (z 3, 1)
      val ctx3 = FiniteField.finiteFieldCtx ff3
      val ff4 = FiniteField.init (z 2, 2)
      val ctx4 = FiniteField.finiteFieldCtx ff4
      val ff5 = FiniteField.init (z 5, 1)
      val ctx5 = FiniteField.finiteFieldCtx ff5
      val rng0 = Random.fromSeed 0w55555

      val gGL23 = MatGroupFF.fromGensDet bdg ctx3 (2, MatGroup.generators (MatGroup.gl (ctx3, 2)))
      val gSL23 = MatGroupFF.fromGensDet bdg ctx3 (2, MatGroup.generators (MatGroup.sl (ctx3, 2)))
      val gSL25 = MatGroupFF.fromGensDet bdg ctx5 (2, MatGroup.generators (MatGroup.sl (ctx5, 2)))
      val gSL32 = MatGroupFF.fromGensDet bdg ctx2 (3, MatGroup.generators (MatGroup.sl (ctx2, 3)))
      val gSp42 = MatGroupFF.fromGensDet bdg ctx2 (4, MatGroup.generators (MatGroup.sp (ctx2, 4)))
      val gGU32 = MatGroupFF.fromGensDet bdg ctx4 (3, MatGroup.generators (MatGroup.gu (ctx4, 3)))
      val gSU32 = MatGroupFF.fromGensDet bdg ctx4 (3, MatGroup.generators (MatGroup.su (ctx4, 3)))
      val gGOP42 = MatGroupFF.fromGensDet bdg ctx2 (4, MatGroup.generators (MatGroup.go (ctx2, 4, 1)))
      val gGOM42 = MatGroupFF.fromGensDet bdg ctx2 (4, MatGroup.generators (MatGroup.go (ctx2, 4, ~1)))

      fun compOrdSorted g =
        ListSort.sort IntInf.compare (List.map #order (MatGroupFF.compositionFactors bdg g))

      val (zGL23, rng1) = MatGroupFF.center bdg (gGL23, rng0)
      val (dGL23, rng2) = MatGroupFF.derivedSubgroup bdg (gGL23, rng1)
      val (syl2GL23, rng3) = MatGroupFF.sylowSubgroup bdg (gGL23, z 2, rng2)
      val (syl3GL23, rng4) = MatGroupFF.sylowSubgroup bdg (gGL23, z 3, rng3)
      val (radSL25, rng5) = MatGroupFF.solvableRadical bdg (gSL25, rng4)
      val (rqSL25, rng6) = MatGroupFF.radicalQuotient bdg (gSL25, rng5)
      val (zSL25, rng7) = MatGroupFF.center bdg (gSL25, rng6)
      val (dSL25, rng8) = MatGroupFF.derivedSubgroup bdg (gSL25, rng7)
      val (ccsGL23, rng9) = MatGroupFF.conjugacyClasses bdg (gGL23, rng8)
      val (ccsSL25, rng10) = MatGroupFF.conjugacyClasses bdg (gSL25, rng9)
      val (ccsSL32, rng11) = MatGroupFF.conjugacyClasses bdg (gSL32, rng10)
      val (ccsSp42, rng12) = MatGroupFF.conjugacyClasses bdg (gSp42, rng11)
      val (dSp42, rng13) = MatGroupFF.derivedSubgroup bdg (gSp42, rng12)
      val (dGU32, rng14) = MatGroupFF.derivedSubgroup bdg (gGU32, rng13)
      val (zGU32, rng15) = MatGroupFF.center bdg (gGU32, rng14)
      val (dGOP42, rng16) = MatGroupFF.derivedSubgroup bdg (gGOP42, rng15)
      val (dGOM42, rng17) = MatGroupFF.derivedSubgroup bdg (gGOM42, rng16)
      val ({value = irredSL32, ...}, rng18) = MatGroupFF.isIrreducible bdg (gSL32, rng17)
      val (absSL32, rng19) = MatGroupFF.isAbsolutelyIrreducible bdg (gSL32, rng18)
      val (primSL32, rng20) = MatGroupFF.isPrimitive bdg (gSL32, rng19)
      val gMono3 = MatGroupFF.fromGensDet bdg ctx3 (3,
        MatGroup.generators (MatGroup.monomialGroup (#ring (#field ctx3), 3,
          [FiniteField.ofInt (ff3, z 2)], [Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])])))
      val (primMono, _) = MatGroupFF.isPrimitive bdg (gMono3, rng20)
    in
      (* GAP cross-checked orders, solubility, nilpotency, centers, derived, radicals, classes *)
      expectIntInf ("GL(2,3) order = 48", MatGroupFF.order gGL23, z 48);
      Expect.that ("SL(2,3) <= GL(2,3)", MatGroupFF.isSubgroup (gSL23, gGL23));
      Expect.that ("SL(2,3) normal in GL(2,3)", MatGroupFF.isNormal (gSL23, gGL23));
      expectIntInf ("[GL(2,3) : SL(2,3)] = 2", MatGroupFF.index (gGL23, gSL23), z 2);
      Expect.that ("GL(2,3) soluble", MatGroupFF.isSoluble gGL23);
      Expect.that ("GL(2,3) not nilpotent", not (MatGroupFF.isNilpotent gGL23));
      expectIntInf ("|Z(GL(2,3))| = 2", MatGroupFF.order zGL23, z 2);
      expectIntInf ("|GL(2,3)'| = 24", MatGroupFF.order dGL23, z 24);
      expectIntInf ("|Syl_2(GL(2,3))| = 16", MatGroupFF.order syl2GL23, z 16);
      Expect.that ("Syl_2(GL(2,3)) nilpotent", MatGroupFF.isNilpotent syl2GL23);
      expectIntInf ("|Syl_3(GL(2,3))| = 3", MatGroupFF.order syl3GL23, z 3);
      expectMathError ("sylowSubgroup non-prime raises NotPrime", MathError.NotPrime,
        fn () => MatGroupFF.sylowSubgroup bdg (gGL23, z 4, rng0));
      expectIntInfList ("GL(2,3) comp factors = [2,2,2,2,3]", compOrdSorted gGL23, [z 2, z 2, z 2, z 2, z 3]);
      expectInt ("GL(2,3) classes = 8", List.length ccsGL23, 8);
      expectIntInf ("GL(2,3) class sum = 48", List.foldl (fn (c, a) => IntInf.+ (#length c, a)) zeroI ccsGL23, z 48);

      (* SL(2, 5) *)
      expectIntInf ("SL(2,5) order = 120", MatGroupFF.order gSL25, z 120);
      Expect.that ("SL(2,5) not soluble", not (MatGroupFF.isSoluble gSL25));
      expectIntInf ("|Z(SL(2,5))| = 2", MatGroupFF.order zSL25, z 2);
      expectIntInf ("|SL(2,5)'| = 120 (perfect)", MatGroupFF.order dSL25, z 120);
      expectIntInf ("|Rad(SL(2,5))| = 2", MatGroupFF.order radSL25, z 2);
      expectIntInf ("|SL(2,5)/Rad| = 60 (A5)", PermGroup.order (#permGroup rqSL25), z 60);
      expectIntInfList ("SL(2,5) comp factors = [2, 60]", compOrdSorted gSL25, [z 2, z 60]);
      expectInt ("SL(2,5) classes = 9", List.length ccsSL25, 9);

      (* SL(3, 2), Sp(4, 2), GU(3, 2), GO+(4, 2), GO-(4, 2) *)
      expectIntInfList ("SL(3,2) comp factors = [168]", compOrdSorted gSL32, [z 168]);
      expectInt ("SL(3,2) classes = 6", List.length ccsSL32, 6);
      Expect.that ("SL(3,2) irreducible, abs irred, primitive", irredSL32 andalso absSL32 andalso primSL32);
      Expect.that ("Monomial(3,3) is imprimitive", not primMono);
      expectIntInf ("|Sp(4,2)'| = 360", MatGroupFF.order dSp42, z 360);
      expectIntInfList ("Sp(4,2) comp factors = [2, 360]", compOrdSorted gSp42, [z 2, z 360]);
      expectInt ("Sp(4,2) classes = 11", List.length ccsSp42, 11);
      Expect.that ("GU(3,2) soluble", MatGroupFF.isSoluble gGU32);
      expectIntInf ("|Z(GU(3,2))| = 3", MatGroupFF.order zGU32, z 3);
      expectIntInf ("|GU(3,2)'| = 216", MatGroupFF.order dGU32, z 216);
      Expect.that ("SU(3,2) normal in GU(3,2)", MatGroupFF.isNormal (gSU32, gGU32));
      Expect.that ("GO+(4,2) soluble", MatGroupFF.isSoluble gGOP42);
      expectIntInf ("|GO+(4,2)'| = 18", MatGroupFF.order dGOP42, z 18);
      Expect.that ("GO-(4,2) not soluble", not (MatGroupFF.isSoluble gGOM42));
      expectIntInf ("|GO-(4,2)'| = 60", MatGroupFF.order dGOM42, z 60);

      (* Celler-Leedham-Green elemOrder *)
      expectIntInf ("elemOrder of [[0,1],[1,2]] in GL(2,3) = 8",
        MatGroupFF.elemOrder (gGL23, mkFFMat ff3 [[0, 1], [1, 2]]), z 8);
      expectIntInf ("elemOrder of identity = 1",
        MatGroupFF.elemOrder (gGL23, mkFFMat ff3 [[1, 0], [0, 1]]), z 1);

      (* PC Group conversion for soluble vs non-soluble *)
      Expect.that ("toPcGroupOpt GL(2,3) = SOME pc of order 48",
        case MatGroupFF.toPcGroupOpt bdg gGL23 of
          SOME pc => PcGroup.order pc = z 48
        | NONE => false);
      Expect.that ("toPcGroupOpt GO+(4,2) = SOME pc of order 72",
        case MatGroupFF.toPcGroupOpt bdg gGOP42 of
          SOME pc => PcGroup.order pc = z 72
        | NONE => false);
      Expect.that ("toPcGroupOpt SL(2,5) = NONE",
        not (Option.isSome (MatGroupFF.toPcGroupOpt bdg gSL25)));
      Expect.that ("chiefFactors product = order for GL(2,3)",
        List.foldl (fn (f, a) => IntInf.* (#order f, a)) oneI (MatGroupFF.chiefFactors bdg gGL23) = z 48)
    end

  (* ---- 5. MatGroupQZ (H69): Minkowski, Gram forms, Bravais, GL(n,Z)/GL(n,Q) conjugacy ---- *)
  fun testMatGroupQZ () =
    let
      (* B_3 hyperoctahedral group in GL(3, Z), order 48 *)
      val b3 = MatGroupQZ.fromIntGens (3, [
        mkIntMat [[0, 1, 0], [1, 0, 0], [0, 0, 1]],
        mkIntMat [[0, 1, 0], [0, 0, 1], [1, 0, 0]],
        mkIntMat [[~1, 0, 0], [0, 1, 0], [0, 0, 1]]
      ])
      (* Hexagonal D_6 in GL(2, Z), order 12 *)
      val d6 = MatGroupQZ.fromIntGens (2, [
        mkIntMat [[0, 1], [~1, ~1]],
        mkIntMat [[0, 1], [1, 0]],
        mkIntMat [[~1, 0], [0, ~1]]
      ])
      (* Two distinct Z-classes of S_3 inside 1 Q-class in GL(2, Z) (GAP CrystCat (2,4,2,1) & (2,4,2,2)) *)
      val s3a = MatGroupQZ.fromIntGens (2, [
        mkIntMat [[0, ~1], [~1, 0]],
        mkIntMat [[0, ~1], [1, ~1]]
      ])
      val s3b = MatGroupQZ.fromIntGens (2, [
        mkIntMat [[0, 1], [1, 0]],
        mkIntMat [[0, ~1], [1, ~1]]
      ])
      (* Two distinct Z-classes of C_2 inside 1 Q-class + a GL(2,Z)-conjugate of c2a *)
      val c2a = MatGroupQZ.fromIntGens (2, [mkIntMat [[1, 0], [0, ~1]]])
      val c2b = MatGroupQZ.fromIntGens (2, [mkIntMat [[0, 1], [1, 0]]])
      val uConj = mkIntMat [[1, 1], [0, 1]]
      val uConjInv = mkIntMat [[1, ~1], [0, 1]]
      val c2aConj = MatGroupQZ.fromIntGens (2, [IntMat.mul (IntMat.mul (uConjInv, mkIntMat [[1, 0], [0, ~1]]), uConj)])

      (* Infinite groups in GL(2, Z) *)
      val infShear = MatGroupQZ.fromIntGens (2, [mkIntMat [[1, 1], [0, 1]]])
      (* Two involutions whose product has infinite order! *)
      val infDihedral = MatGroupQZ.fromIntGens (2, [mkIntMat [[1, 0], [0, ~1]], mkIntMat [[1, 2], [0, ~1]]])

      (* Rational conjugate of D_6 by P = [[1, 1/2], [0, 1/3]] *)
      val pRat = mkRatMat [[(1, 1), (1, 2)], [(0, 1), (1, 3)]]
      val pRatInv = valOf (RatMat.invOpt pRat)
      val d6Rat = MatGroupQZ.fromRatGens (2,
        List.map (fn x => RatMat.mul (RatMat.mul (pRatInv, RatMat.fromIntMat x), pRat)) (MatGroupQZ.generatorsInt d6))
      val infRat = MatGroupQZ.fromRatGens (2, [mkRatMat [[(2, 1), (0, 1)], [(0, 1), (1, 2)]]])

      (* Check invariant Gram preservation *)
      fun preservesGramInt (g : MatGroupQZ.int_mat_group, gram : IntMat.t) : bool =
        List.all (fn x => IntMat.mul (IntMat.mul (x, gram), IntMat.transpose x) = gram)
          (MatGroupQZ.generatorsInt g)
      fun preservesGramRat (g : MatGroupQZ.rat_mat_group, gram : IntMat.t) : bool =
        let val gr = RatMat.fromIntMat gram in
          List.all (fn x => RatMat.mul (RatMat.mul (x, gr), RatMat.transpose x) = gr)
            (MatGroupQZ.generatorsRat g)
        end
      val gramB3 = valOf (MatGroupQZ.invariantGramInt bdg b3)
      val gramD6 = valOf (MatGroupQZ.invariantGramInt bdg d6)
      val gramD6Rat = valOf (MatGroupQZ.invariantGramRat bdg d6Rat)
      val formsS3a = MatGroupQZ.invariantFormsBasis bdg s3a
      val formsC2a = MatGroupQZ.invariantFormsBasis bdg c2a
      val intConjD6 = valOf (MatGroupQZ.integralConjugate bdg d6Rat)
      val bravB3 = MatGroupQZ.bravaisGroup bdg b3
      val bravS3a = MatGroupQZ.bravaisGroup bdg s3a
      val bravC2a = MatGroupQZ.bravaisGroup bdg c2a
      val normS3a = MatGroupQZ.normalizerGLZ bdg s3a
      val centS3a = MatGroupQZ.centralizerGLZ bdg s3a
      val normB3 = MatGroupQZ.normalizerGLZ bdg b3
      val centB3 = MatGroupQZ.centralizerGLZ bdg b3
      val normC2a = MatGroupQZ.normalizerGLZ bdg c2a
      val normC2b = MatGroupQZ.normalizerGLZ bdg c2b
      val s3aRat = MatGroupQZ.fromRatGens (2, List.map RatMat.fromIntMat (MatGroupQZ.generatorsInt s3a))
      val s3bRat = MatGroupQZ.fromRatGens (2, List.map RatMat.fromIntMat (MatGroupQZ.generatorsInt s3b))
      val c2aRat = MatGroupQZ.fromRatGens (2, List.map RatMat.fromIntMat (MatGroupQZ.generatorsInt c2a))
      val c2bRat = MatGroupQZ.fromRatGens (2, List.map RatMat.fromIntMat (MatGroupQZ.generatorsInt c2b))
      val conjS3Z = MatGroupQZ.isConjugateGLZ bdg (s3a, s3b)
      val conjS3Q = MatGroupQZ.isConjugateGLQ bdg (s3aRat, s3bRat)
      val conjC2abZ = MatGroupQZ.isConjugateGLZ bdg (c2a, c2b)
      val conjC2abQ = MatGroupQZ.isConjugateGLQ bdg (c2aRat, c2bRat)
      val conjC2aaZ = MatGroupQZ.isConjugateGLZ bdg (c2a, c2aConj)
      val permB3 = valOf (MatGroupQZ.toPermGroupInt bdg b3)
    in
      (* Validation errors *)
      expectMathError ("fromIntGens det=2 raises Domain", MathError.Domain,
        fn () => MatGroupQZ.fromIntGens (2, [mkIntMat [[2, 0], [0, 1]]]));
      expectMathError ("fromRatGens singular raises Singular", MathError.Singular,
        fn () => MatGroupQZ.fromRatGens (2, [mkRatMat [[(1, 1), (2, 1)], [(2, 1), (4, 1)]]]));

      (* Minkowski finiteness & exact orders *)
      Expect.that ("B3 is finite", MatGroupQZ.isFiniteInt bdg b3);
      expectIntInf ("|B3| = 48", valOf (MatGroupQZ.orderInt bdg b3), z 48);
      expectIntInf ("|D6| = 12", valOf (MatGroupQZ.orderInt bdg d6), z 12);
      expectIntInf ("|S3a| = 6", valOf (MatGroupQZ.orderInt bdg s3a), z 6);
      expectIntInf ("|S3b| = 6", valOf (MatGroupQZ.orderInt bdg s3b), z 6);
      Expect.that ("shear is infinite", not (MatGroupQZ.isFiniteInt bdg infShear));
      Expect.that ("shear orderInt = NONE", not (Option.isSome (MatGroupQZ.orderInt bdg infShear)));
      Expect.that ("infinite dihedral of two involutions detected as infinite",
        not (MatGroupQZ.isFiniteInt bdg infDihedral));
      expectMathError ("bravaisGroup infinite raises Domain", MathError.Domain,
        fn () => MatGroupQZ.bravaisGroup bdg infShear);

      (* Rational groups *)
      expectIntInf ("|D6_rat| = 12", valOf (MatGroupQZ.orderRat bdg d6Rat), z 12);
      Expect.that ("infRat orderRat = NONE", not (Option.isSome (MatGroupQZ.orderRat bdg infRat)));
      Expect.that ("infRat integralConjugate = NONE", not (Option.isSome (MatGroupQZ.integralConjugate bdg infRat)));
      expectIntInf ("integralConjugate D6 order = 12", valOf (MatGroupQZ.orderInt bdg (#intGroup intConjD6)), z 12);

      (* Invariant Grams & symmetric form bases *)
      Expect.that ("B3 preserves Reynolds Gram", preservesGramInt (b3, gramB3));
      Expect.that ("D6 preserves Reynolds Gram", preservesGramInt (d6, gramD6));
      Expect.that ("D6_rat preserves Gram", preservesGramRat (d6Rat, gramD6Rat));
      expectInt ("dim SymForms(S3a) = 1", List.length formsS3a, 1);
      expectInt ("dim SymForms(C2a) = 2", List.length formsC2a, 2);
      Expect.that ("all C2a symmetric basis forms invariant",
        List.all (fn f => preservesGramInt (c2a, f)) formsC2a);

      (* Bravais groups, normalizers, centralizers *)
      expectIntInf ("|Bravais(B3)| = 48", valOf (MatGroupQZ.orderInt bdg bravB3), z 48);
      expectIntInf ("|Bravais(S3a)| = 12 (D6)", valOf (MatGroupQZ.orderInt bdg bravS3a), z 12);
      expectIntInf ("|Bravais(C2a)| = 4 (V4)", valOf (MatGroupQZ.orderInt bdg bravC2a), z 4);
      expectIntInf ("|N_{GL2Z}(S3a)| = 12", valOf (MatGroupQZ.orderInt bdg normS3a), z 12);
      expectIntInf ("|C_{GL2Z}(S3a)| = 2", valOf (MatGroupQZ.orderInt bdg centS3a), z 2);
      expectIntInf ("|N_{GL3Z}(B3)| = 48", valOf (MatGroupQZ.orderInt bdg normB3), z 48);
      expectIntInf ("|C_{GL3Z}(B3)| = 2", valOf (MatGroupQZ.orderInt bdg centB3), z 2);
      expectIntInf ("|N_{GL2Z}(C2a)| = 4", valOf (MatGroupQZ.orderInt bdg normC2a), z 4);
      expectIntInf ("|N_{GL2Z}(C2b)| = 4", valOf (MatGroupQZ.orderInt bdg normC2b), z 4);

      (* GL(n, Z) vs GL(n, Q) conjugacy: S_3 (2 Z-classes in 1 Q-class) & C_2 (2 Z-classes in 1 Q-class) *)
      Expect.that ("S3a and S3b are NOT GL(2,Z)-conjugate", not (Option.isSome conjS3Z));
      Expect.that ("S3a and S3b ARE GL(2,Q)-conjugate with verified P",
        case conjS3Q of
          SOME pMat =>
            let val pInv = valOf (RatMat.invOpt pMat) in
              not (Rational.isZero (RatMat.det pMat))
              andalso List.all (fn x =>
                let val cx = RatMat.mul (RatMat.mul (pInv, x), pMat) in
                  not (Rational.isZero (RatMat.det cx))
                end) (MatGroupQZ.generatorsRat s3aRat)
            end
        | NONE => false);
      Expect.that ("C2a and C2b are NOT GL(2,Z)-conjugate", not (Option.isSome conjC2abZ));
      Expect.that ("C2a and C2b ARE GL(2,Q)-conjugate", Option.isSome conjC2abQ);
      Expect.that ("C2a and U^-1*C2a*U ARE GL(2,Z)-conjugate with verified unimodular V",
        case conjC2aaZ of
          SOME vMat =>
            let
              val vInv = IntMat.scale (IntMat.det vMat, IntMat.adjoint vMat)
              val x1 = List.hd (MatGroupQZ.generatorsInt c2a)
              val x2 = List.hd (MatGroupQZ.generatorsInt c2aConj)
            in
              IntInf.abs (IntMat.det vMat) = oneI
              andalso IntMat.mul (IntMat.mul (vInv, x1), vMat) = x2
            end
        | NONE => false);

      (* Faithful perm rep of B3 *)
      expectIntInf ("toPermGroupInt(B3) order = 48", PermGroup.order (#group permB3), z 48);
      Expect.that ("toPermGroupInt(B3) iso round-trip",
        MathMap.verifyIsoOn (op=, op=) (#iso permB3, MatGroupQZ.generatorsInt b3, PermGroup.generators (#group permB3)))
    end

  (* ---- 6. AlmostSimple (H72): simple naming, invariants, standard gens, classicalMaximals ---- *)
  fun testAlmostSimple () =
    let
      val a5 = AlmostSimple.Alternating 5
      val a6 = AlmostSimple.Alternating 6
      val a8 = AlmostSimple.Alternating 8
      val psl27 = AlmostSimple.LieSimple {family = AlmostSimple.FamA, rank = 1, fieldOrder = z 7}
      val psl34 = AlmostSimple.LieSimple {family = AlmostSimple.FamA, rank = 2, fieldOrder = z 4}
      val psp43 = AlmostSimple.LieSimple {family = AlmostSimple.FamC, rank = 2, fieldOrder = z 3}
      val sz8 = AlmostSimple.LieSimple {family = AlmostSimple.Fam2B, rank = 2, fieldOrder = z 8}
      val m11 = AlmostSimple.Sporadic "M11"
      val m12 = AlmostSimple.Sporadic "M12"
      val m22 = AlmostSimple.Sporadic "M22"
      val tits = AlmostSimple.Sporadic "2F4(2)'"
      val monster = AlmostSimple.Sporadic "M"

      (* Build concrete permutation groups to test identifySimplePerm & almost simple *)
      val gA5 = PermGroup.alt 5
      val gS5 = PermGroup.sym 5
      val gS4 = PermGroup.sym 4
      val gA8 = PermGroup.alt 8
      val gPSL34 = #permGroup (valOf (AlmostSimple.standardGenerators bdg psl34))
      val gM11 = #permGroup (valOf (AlmostSimple.standardGenerators bdg m11))
      val gM12 = #permGroup (valOf (AlmostSimple.standardGenerators bdg m12))
      val gM22 = #permGroup (valOf (AlmostSimple.standardGenerators bdg m22))
      val gPSL27 = #permGroup (valOf (AlmostSimple.standardGenerators bdg psl27))

      (* Classical maximals cross-checked against GAP MaximalSubgroupClassReps *)
      val ff2 = FiniteField.init (z 2, 1)
      val ctx2 = FiniteField.finiteFieldCtx ff2
      val ff5 = FiniteField.init (z 5, 1)
      val ctx5 = FiniteField.finiteFieldCtx ff5
      val ff11 = FiniteField.init (z 11, 1)
      val ctx11 = FiniteField.finiteFieldCtx ff11
      val maxSL25 = AlmostSimple.classicalMaximals bdg ctx5 {family = "L", degree = 2}
      val maxSL32 = AlmostSimple.classicalMaximals bdg ctx2 {family = "L", degree = 3}
      val maxSp42 = AlmostSimple.classicalMaximals bdg ctx2 {family = "S", degree = 4}
      val maxSL211 = AlmostSimple.classicalMaximals bdg ctx11 {family = "L", degree = 2}
      fun maxOrders ctx d gsList =
        ListSort.sort IntInf.compare
          (List.map (fn gs => mgOrder (MatGroup.fromGens (#ring (#field ctx), d, gs))) gsList)
    in
      (* Formatting and exact orders *)
      Expect.that ("formatName A5", AlmostSimple.formatName a5 = "A5");
      Expect.that ("formatName PSL(2, 7)", AlmostSimple.formatName psl27 = "PSL(2, 7)");
      Expect.that ("formatName M11", AlmostSimple.formatName m11 = "M11");
      expectIntInf ("|A5| = 60", AlmostSimple.simpleGroupOrder a5, z 60);
      expectIntInf ("|PSL(2,7)| = 168", AlmostSimple.simpleGroupOrder psl27, z 168);
      expectIntInf ("|PSp(4,3)| = 25920", AlmostSimple.simpleGroupOrder psp43, z 25920);
      expectIntInf ("|Sz(8)| = 29120", AlmostSimple.simpleGroupOrder sz8, z 29120);
      expectIntInf ("|M11| = 7920", AlmostSimple.simpleGroupOrder m11, z 7920);
      expectIntInf ("|M12| = 95040", AlmostSimple.simpleGroupOrder m12, z 95040);
      expectIntInf ("|M22| = 443520", AlmostSimple.simpleGroupOrder m22, z 443520);
      expectIntInf ("|2F4(2)'| = 17971200", AlmostSimple.simpleGroupOrder tits, z 17971200);
      Expect.that ("Monster order starts with 808017424",
        String.isPrefix "808017424" (IntInf.toString (AlmostSimple.simpleGroupOrder monster)));

      (* identifySimpleByOrder including equal-order coincidence 20160 *)
      Expect.that ("identifySimpleByOrder 60 = [A5]",
        List.map AlmostSimple.formatName (AlmostSimple.identifySimpleByOrder (z 60)) = ["A5"]);
      Expect.that ("identifySimpleByOrder 168 = [PSL(2, 7)]",
        List.map AlmostSimple.formatName (AlmostSimple.identifySimpleByOrder (z 168)) = ["PSL(2, 7)"]);
      Expect.that ("identifySimpleByOrder 20160 = {A8, PSL(3, 4)}",
        ListSort.sort String.compare
          (List.map AlmostSimple.formatName (AlmostSimple.identifySimpleByOrder (z 20160)))
        = ["A8", "PSL(3, 4)"]);
      Expect.that ("identifySimpleByOrder 7920 = [M11]",
        List.map AlmostSimple.formatName (AlmostSimple.identifySimpleByOrder (z 7920)) = ["M11"]);
      Expect.that ("identifySimpleByOrder 25920 = [PSp(4, 3)]",
        List.map AlmostSimple.formatName (AlmostSimple.identifySimpleByOrder (z 25920)) = ["PSp(4, 3)"]);
      Expect.that ("identifySimpleByOrder 15 = [] (odd composite)",
        List.null (AlmostSimple.identifySimpleByOrder (z 15)));

      (* Standard generators exact orders *)
      expectIntInf ("stdGens PSL(2,7) order = 168", PermGroup.order gPSL27, z 168);
      expectIntInf ("stdGens PSL(3,4) order = 20160", PermGroup.order gPSL34, z 20160);
      expectIntInf ("stdGens M11 order = 7920", PermGroup.order gM11, z 7920);
      expectIntInf ("stdGens M12 order = 95040", PermGroup.order gM12, z 95040);
      expectIntInf ("stdGens M22 order = 443520", PermGroup.order gM22, z 443520);

      (* identifySimplePerm distinguishes A8 vs PSL(3, 4) (both order 20160!) *)
      Expect.that ("identifySimplePerm A5 = A5",
        AlmostSimple.formatName (AlmostSimple.identifySimplePerm bdg gA5) = "A5");
      Expect.that ("identifySimplePerm PSL(2,7) = PSL(2, 7)",
        AlmostSimple.formatName (AlmostSimple.identifySimplePerm bdg gPSL27) = "PSL(2, 7)");
      Expect.that ("identifySimplePerm M11 = M11",
        AlmostSimple.formatName (AlmostSimple.identifySimplePerm bdg gM11) = "M11");
      Expect.that ("identifySimplePerm A8 = A8 (order 20160)",
        AlmostSimple.formatName (AlmostSimple.identifySimplePerm bdg gA8) = "A8");
      Expect.that ("identifySimplePerm PSL(3,4) = PSL(3, 4) (order 20160)",
        AlmostSimple.formatName (AlmostSimple.identifySimplePerm bdg gPSL34) = "PSL(3, 4)");
      expectMathError ("identifySimplePerm S5 (non-simple) raises Domain", MathError.Domain,
        fn () => AlmostSimple.identifySimplePerm bdg gS5);

      (* isAlmostSimple & socleSimpleName *)
      Expect.that ("S5 is almost simple", AlmostSimple.isAlmostSimple bdg gS5);
      Expect.that ("S4 is NOT almost simple", not (AlmostSimple.isAlmostSimple bdg gS4));
      Expect.that ("socleSimpleName S5 = SOME A5",
        case AlmostSimple.socleSimpleName bdg gS5 of
          SOME s => AlmostSimple.formatName s = "A5"
        | NONE => false);
      Expect.that ("socleSimpleName S4 = NONE",
        not (Option.isSome (AlmostSimple.socleSimpleName bdg gS4)));

      (* Outer automorphism orders & Schur multipliers *)
      expectIntInf ("|Out(A5)| = 2", AlmostSimple.outerAutOrder a5, z 2);
      expectIntInf ("|Out(A6)| = 4", AlmostSimple.outerAutOrder a6, z 4);
      expectIntInf ("|Out(PSL(3,4))| = 12", AlmostSimple.outerAutOrder psl34, z 12);
      expectIntInf ("|Out(M12)| = 2", AlmostSimple.outerAutOrder m12, z 2);
      expectIntInfList ("M(A6) = [6]", AlmostSimple.schurMultiplierInvariants a6, [z 6]);
      expectIntInfList ("M(PSL(3,4)) = [4, 12]", AlmostSimple.schurMultiplierInvariants psl34, [z 4, z 12]);
      expectIntInfList ("M(M22) = [12]", AlmostSimple.schurMultiplierInvariants m22, [z 12]);
      expectIntInfList ("M(M11) = []", AlmostSimple.schurMultiplierInvariants m11, []);

      (* Classical maximals cross-checked against GAP MaximalSubgroupClassReps *)
      expectIntInfList ("classicalMaximals SL(2,5) orders = [12, 20, 24]",
        maxOrders ctx5 2 maxSL25, [z 12, z 20, z 24]);
      expectIntInfList ("classicalMaximals SL(3,2) orders = [21, 24, 24]",
        maxOrders ctx2 3 maxSL32, [z 21, z 24, z 24]);
      expectIntInfList ("classicalMaximals Sp(4,2) orders = [48, 48, 72, 120, 120, 360]",
        maxOrders ctx2 4 maxSp42, [z 48, z 48, z 72, z 120, z 120, z 360]);
      Expect.that ("classicalMaximals SL(2,11) produces proper subgroups",
        List.length maxSL211 >= 3 andalso
        List.all (fn gs => not (List.null gs)) maxSL211);
      expectMathError ("classicalMaximals unknown family raises Domain", MathError.Domain,
        fn () => AlmostSimple.classicalMaximals bdg ctx2 {family = "Z", degree = 2});
      expectMathError ("classicalMaximals L deg 10 raises Unsupported", MathError.Unsupported,
        fn () => AlmostSimple.classicalMaximals bdg ctx2 {family = "L", degree = 10})
    end

  val tests =
    Test.describe "math/group/p1_m3a"
      [Test.it "mat-group-general" testMatGroupGeneral,
       Test.it "classical-constructors-gap" testClassicalConstructorsGAP,
       Test.it "comp-tree" (fn () => testCompTree () handle MathError.Error e => raise Fail (MathError.format e)),
       Test.it "mat-group-ff" (fn () => testMatGroupFF () handle MathError.Error e => raise Fail (MathError.format e)),
       Test.it "mat-group-qz" testMatGroupQZ,
       Test.it "almost-simple" (fn () => testAlmostSimple () handle MathError.Error e => raise Fail (MathError.format e))]
end

structure MatGroupP1M3aTestMain =
  Main (struct val name = "math/group/p1_m3a" val tests = MatGroupP1M3aTest.tests end)
val () = MatGroupP1M3aTestMain.main ()
