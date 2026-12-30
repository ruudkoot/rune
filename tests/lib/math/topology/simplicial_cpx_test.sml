(* libraries: test/unit collections rational random math/algebra math/nt math/poly math/realinf sparse/exact math/linalg math/topology *)
(* Pillar 6 Milestone P6.M1 acceptance tests for lib/math/topology
   (`SimplicialCpx`, Magma V2.30 Chapter H153). *)

structure SimplicialCpxTest =
struct
  structure SC = SimplicialCpx
  structure AG = AbelianGroup
  structure VS = VecSpace
  structure RC = RingCtx
  structure SEC = SparseExactCore
  structure CC = ChainComplex
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun zList (xs : int list) : IntInf.int list = List.map z xs
  fun intVec (xs : int list) : IntInf.int vector = Vector.fromList (zList xs)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong error kind (" ^ msg ^ ")")

  val qCtx : R.t RC.field_ctx = RC.ratFieldCtx
  val f2Ctx : bool RC.field_ctx = #field RC.gf2FiniteFieldCtx
  val f3Ctx : Zn.elem RC.field_ctx = Option.valOf (Zn.fieldCtxOpt (Zn.make (z 3)))
  val f5Ctx : Zn.elem RC.field_ctx = Option.valOf (Zn.fieldCtxOpt (Zn.make (z 5)))

  fun groupIs (g : AG.t, freeRk : int, tors : int list) : bool =
    AG.freeRank g = freeRk andalso AG.invariants g = zList tors

  fun verifyBoundaryZero (c : SC.t) : bool =
    let
      val d = SC.dimension c
      fun go k =
        if k > d then true
        else
          let
            val dPrev = SC.boundarySparseZ (c, k - 1)
            val dCur = SC.boundarySparseZ (c, k)
            val prod = SEC.mul RC.intRingCtx (dCur, dPrev)
            val coPrev = SC.coboundarySparseZ (c, k - 2)
            val coCur = SC.coboundarySparseZ (c, k - 1)
            val coProd = SEC.mul RC.intRingCtx (coPrev, coCur)
          in
            SEC.nnz prod = 0 andalso SEC.nnz coProd = 0 andalso go (k + 1)
          end
    in
      go 2
    end

  (* ================================================================ *)
  (* 1. Degenerate complexes, canonicalization, faces, skeletons      *)
  (* ================================================================ *)

  fun testBasicConstruction () =
    let
      val v = SC.void
      val e = SC.empty
      val tri = SC.fromFacets [[2, 0, 2, 1], [0, 1], [1], []]
      val nonPure = SC.fromFacets [[0, 1, 2], [5]]
      val shifted = SC.shift (10, tri)
      val normBack = SC.normalize shifted
      val relabeled = SC.relabel (fn x => 100 - x, tri)
      val sk1NonPure = SC.skeleton (nonPure, 1)
      val sk0NonPure = SC.skeleton (nonPure, 0)
    in
      Expect.that ("void-properties",
        SC.isVoid v andalso not (SC.isEmpty v) andalso SC.facets v = [] andalso
        SC.dimension v = ~2 andalso SC.vertices v = [] andalso
        SC.faces v = [] andalso SC.facesOfDim (v, ~1) = [] andalso
        SC.fVector v = [] andalso SC.hVector v = [] andalso
        SC.eulerCharacteristic v = 0 andalso SC.reducedEulerCharacteristic v = 0 andalso
        not (SC.hasFace (v, [])) andalso SC.connectedComponents v = [] andalso
        not (SC.isFlagComplex v) andalso not (SC.isCohenMacaulay v) andalso
        groupIs (SC.reducedHomologyZ (v, ~1), 0, []));
      Expect.that ("empty-properties",
        SC.isEmpty e andalso not (SC.isVoid e) andalso SC.facets e = [[]] andalso
        SC.dimension e = ~1 andalso SC.vertices e = [] andalso
        SC.faces e = [] andalso SC.facesOfDim (e, ~1) = [[]] andalso
        SC.fVector e = [] andalso SC.hVector e = [1] andalso
        SC.eulerCharacteristic e = 0 andalso SC.reducedEulerCharacteristic e = ~1 andalso
        SC.hasFace (e, []) andalso not (SC.hasFace (e, [0])) andalso
        SC.connectedComponents e = [] andalso SC.isPure e andalso
        SC.isFlagComplex e andalso SC.isCohenMacaulay e andalso
        groupIs (SC.homologyZ (e, 0), 0, []) andalso
        groupIs (SC.reducedHomologyZ (e, ~1), 1, []) andalso
        groupIs (SC.reducedCohomologyZ (e, ~1), 1, []) andalso
        VS.dimension (SC.reducedHomologyField qCtx (e, ~1)) = 1 andalso
        VS.dimension (SC.reducedCohomologyField f2Ctx (e, ~1)) = 1);
      Expect.that ("fromFacets-canon-maximal",
        SC.facets tri = [[0, 1, 2]] andalso SC.dimension tri = 2 andalso
        SC.vertices tri = [0, 1, 2] andalso SC.hasFace (tri, [2, 0]) andalso
        not (SC.hasFace (tri, [0, 3])) andalso SC.isPure tri andalso
        SC.fVector tri = [3, 3, 1] andalso SC.hVector tri = [1, 0, 0, 0] andalso
        SC.faces tri = [[0], [1], [2], [0, 1], [0, 2], [1, 2], [0, 1, 2]]);
      Expect.that ("shift-normalize-relabel",
        SC.facets shifted = [[10, 11, 12]] andalso SC.equal (normBack, tri) andalso
        SC.facets relabeled = [[98, 99, 100]]);
      expectMathError ("relabel-non-injective", MathError.Domain,
        fn () => SC.relabel (fn _ => 0, tri));
      Expect.that ("non-pure-skeleton",
        not (SC.isPure nonPure) andalso
        SC.facets sk1NonPure = [[0, 1], [0, 2], [1, 2], [5]] andalso
        SC.facets sk0NonPure = [[0], [1], [2], [5]] andalso
        SC.equal (SC.skeleton (nonPure, ~1), SC.empty) andalso
        SC.equal (SC.skeleton (nonPure, ~2), SC.void) andalso
        SC.equal (SC.skeleton (nonPure, 5), nonPure))
    end

  (* ================================================================ *)
  (* 2. Standard spaces & manifolds (cross-checked with Polymake)     *)
  (* ================================================================ *)

  fun testSpheresAndSimplices () =
    let
      val sm1 = SC.sphere ~1
      val s0 = SC.sphere 0
      val s1 = SC.sphere 1
      val s2 = SC.sphere 2
      val s3 = SC.sphere 3
      val s4 = SC.sphere 4
      val b3 = SC.ball 3
      fun isPalindromic xs = xs = List.rev xs
    in
      Expect.that ("sphere-m1", SC.equal (sm1, SC.empty) andalso groupIs (SC.reducedHomologyZ (sm1, ~1), 1, []));
      Expect.that ("sphere-0",
        SC.fVector s0 = [2] andalso SC.hVector s0 = [1, 1] andalso SC.eulerCharacteristic s0 = 2 andalso
        groupIs (SC.homologyZ (s0, 0), 2, []) andalso groupIs (SC.reducedHomologyZ (s0, 0), 1, []) andalso
        SC.isCohenMacaulay s0 andalso SC.isCohenMacaulayZ s0);
      Expect.that ("sphere-1",
        SC.fVector s1 = [3, 3] andalso SC.hVector s1 = [1, 1, 1] andalso SC.eulerCharacteristic s1 = 0 andalso
        groupIs (SC.homologyZ (s1, 0), 1, []) andalso groupIs (SC.homologyZ (s1, 1), 1, []) andalso
        not (SC.isFlagComplex s1) andalso SC.isCohenMacaulay s1 andalso SC.isCohenMacaulayZ s1);
      Expect.that ("sphere-2",
        SC.fVector s2 = [4, 6, 4] andalso SC.hVector s2 = [1, 1, 1, 1] andalso SC.eulerCharacteristic s2 = 2 andalso
        SC.bettiNumbersZ s2 = [1, 0, 1] andalso
        groupIs (SC.homologyZ (s2, 2), 1, []) andalso groupIs (SC.cohomologyZ (s2, 2), 1, []) andalso
        not (SC.isFlagComplex s2) andalso SC.isCohenMacaulay s2 andalso
        SC.isCohenMacaulayField f2Ctx s2 andalso SC.isCohenMacaulayZ s2);
      Expect.that ("sphere-3",
        SC.fVector s3 = [5, 10, 10, 5] andalso SC.hVector s3 = [1, 1, 1, 1, 1] andalso
        SC.eulerCharacteristic s3 = 0 andalso SC.bettiNumbersZ s3 = [1, 0, 0, 1] andalso
        verifyBoundaryZero s3 andalso SC.isCohenMacaulay s3 andalso SC.isCohenMacaulayZ s3);
      Expect.that ("sphere-4",
        SC.fVector s4 = [6, 15, 20, 15, 6] andalso isPalindromic (SC.hVector s4) andalso
        SC.eulerCharacteristic s4 = 2 andalso SC.bettiNumbersZ s4 = [1, 0, 0, 0, 1] andalso
        verifyBoundaryZero s4);
      Expect.that ("ball-3-contractible",
        SC.fVector b3 = [4, 6, 4, 1] andalso SC.hVector b3 = [1, 0, 0, 0, 0] andalso
        SC.bettiNumbersZ b3 = [1, 0, 0, 0] andalso SC.isFlagComplex b3 andalso
        SC.isCohenMacaulayZ b3);
      expectMathError ("simplex-bad-dim", MathError.Domain, fn () => SC.simplex ~2);
      expectMathError ("sphere-bad-dim", MathError.Domain, fn () => SC.sphere ~2);
      expectMathError ("ball-bad-dim", MathError.Domain, fn () => SC.ball ~1)
    end

  fun testSurfacesAndLensSpaces () =
    let
      val t2 = SC.torus
      val rp2 = SC.realProjectivePlane
      val kb = SC.kleinBottle
      val l2 = SC.lensSpace 2
      val l3 = SC.lensSpace 3
      val l5 = SC.lensSpace 5
      val l52 = SC.lensSpacePQ (5, 2)

      (* Verify every vertex link of a closed 2-manifold is S^1 *)
      fun allLinksS1 c =
        List.all (fn v =>
          let val lk = SC.link (c, [v]) in
            SC.dimension lk = 1 andalso SC.bettiNumbersZ lk = [1, 1] andalso
            List.length (SC.connectedComponents lk) = 1
          end) (SC.vertices c)
    in
      (* Torus T^2: minimal 7-vertex triangulation *)
      Expect.that ("torus-invariants",
        SC.fVector t2 = [7, 21, 14] andalso SC.hVector t2 = [1, 4, 10, ~1] andalso
        SC.eulerCharacteristic t2 = 0 andalso SC.isPure t2 andalso
        verifyBoundaryZero t2 andalso allLinksS1 t2);
      Expect.that ("torus-homology-cohomology",
        groupIs (SC.homologyZ (t2, 0), 1, []) andalso
        groupIs (SC.homologyZ (t2, 1), 2, []) andalso
        groupIs (SC.homologyZ (t2, 2), 1, []) andalso
        groupIs (SC.cohomologyZ (t2, 0), 1, []) andalso
        groupIs (SC.cohomologyZ (t2, 1), 2, []) andalso
        groupIs (SC.cohomologyZ (t2, 2), 1, []) andalso
        SC.bettiNumbersField qCtx t2 = [1, 2, 1] andalso
        SC.bettiNumbersField f2Ctx t2 = [1, 2, 1] andalso
        not (SC.isCohenMacaulay t2));

      (* Real projective plane RP^2: minimal 6-vertex triangulation *)
      Expect.that ("rp2-invariants",
        SC.fVector rp2 = [6, 15, 10] andalso SC.hVector rp2 = [1, 3, 6, 0] andalso
        SC.eulerCharacteristic rp2 = 1 andalso SC.isPure rp2 andalso
        verifyBoundaryZero rp2 andalso allLinksS1 rp2);
      Expect.that ("rp2-integral-homology-torsion",
        groupIs (SC.homologyZ (rp2, 0), 1, []) andalso
        groupIs (SC.homologyZ (rp2, 1), 0, [2]) andalso
        groupIs (SC.homologyZ (rp2, 2), 0, []) andalso
        groupIs (SC.reducedHomologyZ (rp2, 0), 0, []) andalso
        groupIs (SC.reducedHomologyZ (rp2, 1), 0, [2]));
      Expect.that ("rp2-cohomology-uct",
        groupIs (SC.cohomologyZ (rp2, 0), 1, []) andalso
        groupIs (SC.cohomologyZ (rp2, 1), 0, []) andalso
        groupIs (SC.cohomologyZ (rp2, 2), 0, [2]));
      Expect.that ("rp2-field-char-dependence",
        SC.bettiNumbersField qCtx rp2 = [1, 0, 0] andalso
        SC.bettiNumbersField f3Ctx rp2 = [1, 0, 0] andalso
        SC.bettiNumbersField f2Ctx rp2 = [1, 1, 1] andalso
        VS.dimension (SC.cohomologyField f2Ctx (rp2, 2)) = 1 andalso
        VS.dimension (SC.cohomologyField qCtx (rp2, 2)) = 0);
      Expect.that ("rp2-reisner-cohen-macaulay",
        SC.isCohenMacaulay rp2 andalso
        SC.isCohenMacaulayField f3Ctx rp2 andalso
        not (SC.isCohenMacaulayField f2Ctx rp2) andalso
        not (SC.isCohenMacaulayZ rp2));

      (* Klein bottle: minimal 8-vertex triangulation *)
      Expect.that ("klein-invariants",
        SC.fVector kb = [8, 24, 16] andalso SC.hVector kb = [1, 5, 11, ~1] andalso
        SC.eulerCharacteristic kb = 0 andalso SC.isPure kb andalso
        verifyBoundaryZero kb andalso allLinksS1 kb);
      Expect.that ("klein-homology-cohomology",
        groupIs (SC.homologyZ (kb, 0), 1, []) andalso
        groupIs (SC.homologyZ (kb, 1), 1, [2]) andalso
        groupIs (SC.homologyZ (kb, 2), 0, []) andalso
        groupIs (SC.cohomologyZ (kb, 0), 1, []) andalso
        groupIs (SC.cohomologyZ (kb, 1), 1, []) andalso
        groupIs (SC.cohomologyZ (kb, 2), 0, [2]) andalso
        SC.bettiNumbersField qCtx kb = [1, 1, 0] andalso
        SC.bettiNumbersField f3Ctx kb = [1, 1, 0] andalso
        SC.bettiNumbersField f2Ctx kb = [1, 2, 1] andalso
        not (SC.isCohenMacaulay kb));

      (* Lens spaces L(2,1) = RP^3, L(3,1), L(5,1), L(5,2) *)
      Expect.that ("lens-L2-RP3",
        SC.fVector l2 = [24, 132, 216, 108] andalso SC.eulerCharacteristic l2 = 0 andalso
        verifyBoundaryZero l2 andalso
        groupIs (SC.homologyZ (l2, 0), 1, []) andalso
        groupIs (SC.homologyZ (l2, 1), 0, [2]) andalso
        groupIs (SC.homologyZ (l2, 2), 0, []) andalso
        groupIs (SC.homologyZ (l2, 3), 1, []) andalso
        groupIs (SC.cohomologyZ (l2, 2), 0, [2]) andalso
        groupIs (SC.cohomologyZ (l2, 3), 1, []) andalso
        SC.bettiNumbersField qCtx l2 = [1, 0, 0, 1] andalso
        SC.bettiNumbersField f2Ctx l2 = [1, 1, 1, 1] andalso
        SC.bettiNumbersField f3Ctx l2 = [1, 0, 0, 1]);
      Expect.that ("lens-L3",
        SC.fVector l3 = [33, 195, 324, 162] andalso SC.eulerCharacteristic l3 = 0 andalso
        groupIs (SC.homologyZ (l3, 0), 1, []) andalso
        groupIs (SC.homologyZ (l3, 1), 0, [3]) andalso
        groupIs (SC.homologyZ (l3, 2), 0, []) andalso
        groupIs (SC.homologyZ (l3, 3), 1, []) andalso
        groupIs (SC.cohomologyZ (l3, 2), 0, [3]) andalso
        SC.bettiNumbersField f2Ctx l3 = [1, 0, 0, 1] andalso
        SC.bettiNumbersField f3Ctx l3 = [1, 1, 1, 1]);
      Expect.that ("lens-L5-and-L52",
        SC.fVector l5 = [51, 321, 540, 270] andalso
        groupIs (SC.homologyZ (l5, 1), 0, [5]) andalso
        groupIs (SC.homologyZ (l5, 3), 1, []) andalso
        SC.bettiNumbersField f5Ctx l5 = [1, 1, 1, 1] andalso
        SC.bettiNumbersField f2Ctx l5 = [1, 0, 0, 1] andalso
        groupIs (SC.homologyZ (l52, 1), 0, [5]) andalso
        groupIs (SC.homologyZ (l52, 3), 1, []));
      expectMathError ("lens-bad-p", MathError.Domain, fn () => SC.lensSpace 1);
      expectMathError ("lens-bad-gcd", MathError.Domain, fn () => SC.lensSpacePQ (6, 2))
    end

  (* ================================================================ *)
  (* 3. Operations, Cohen-Macaulay non-examples, subdivision, duality *)
  (* ================================================================ *)

  fun testOperationsAndTheorems () =
    let
      (* Bowtie: two triangles sharing vertex 0 -> contractible, pure, NOT CM! *)
      val bowtie = SC.fromFacets [[0, 1, 2], [0, 3, 4]]
      (* Disjoint union S^1 u RP^2 u {99} *)
      val disj = SC.union (SC.union (SC.sphere 1, SC.shift (10, SC.realProjectivePlane)),
                           SC.fromFacets [[99]])
      val comps = SC.connectedComponents disj

      (* Link, star, deletion decomposition on torus vertex 0 *)
      val t2 = SC.torus
      val lk0 = SC.link (t2, [0])
      val st0 = SC.star (t2, [0])
      val del0 = SC.deletion (t2, [0])

      (* Cone & suspension *)
      val coneRP2 = SC.cone SC.realProjectivePlane
      val suspRP2 = SC.suspension SC.realProjectivePlane
      val suspKlein = SC.suspension SC.kleinBottle
      val suspS0 = SC.suspension (SC.sphere 0) (* 4-cycle C_4, flag! *)
      val oct = SC.join (SC.sphere 0, SC.join (SC.sphere 0, SC.sphere 0)) (* S^2 octahedron *)
      val s1JoinS1 = SC.join (SC.sphere 1, SC.sphere 1) (* S^3 *)

      (* Product: S^1 x S^1 = T^2, S^1 x RP^2 (Kunneth with torsion), I x RP^2 *)
      val s1xS1 = SC.product (SC.sphere 1, SC.sphere 1)
      val s1xRP2 = SC.product (SC.sphere 1, SC.realProjectivePlane)
      val cylRP2 = SC.product (SC.simplex 1, SC.realProjectivePlane)

      (* Barycentric subdivision *)
      val sdS1 = SC.barycentricSubdivision (SC.sphere 1)
      val sdRP2 = SC.barycentricSubdivision SC.realProjectivePlane
      val sdT2 = SC.barycentricSubdivision SC.torus

      (* Alexander dual *)
      val v6 = [0, 1, 2, 3, 4, 5]
      val rp2Dual = SC.alexanderDual (SC.realProjectivePlane, v6)
      val rp2Dual2 = SC.alexanderDual (rp2Dual, v6)
      val v7 = [0, 1, 2, 3, 4, 5, 6]
      val t2Dual = SC.alexanderDual (SC.torus, v7)
      val c5 = SC.fromFacets [[0, 1], [1, 2], [2, 3], [3, 4], [0, 4]]
      val c5Dual = SC.alexanderDual (c5, [0, 1, 2, 3, 4])
    in
      Expect.that ("bowtie-not-cm-via-link",
        SC.isPure bowtie andalso SC.bettiNumbersZ bowtie = [1, 0, 0] andalso
        List.length (SC.connectedComponents (SC.link (bowtie, [0]))) = 2 andalso
        not (SC.isCohenMacaulay bowtie));
      Expect.that ("connected-components-disjoint",
        List.length comps = 3 andalso
        SC.bettiNumberZ (disj, 0) = 3 andalso
        groupIs (SC.homologyZ (disj, 1), 1, [2]) andalso
        groupIs (SC.homologyZ (disj, 2), 0, []));
      Expect.that ("mayer-vietoris-star-del-link",
        SC.equal (SC.union (st0, del0), t2) andalso
        SC.equal (SC.intersection (st0, del0), lk0) andalso
        SC.equal (SC.join (SC.fromFacets [[0]], lk0), st0) andalso
        SC.eulerCharacteristic t2 =
          SC.eulerCharacteristic st0 + SC.eulerCharacteristic del0 - SC.eulerCharacteristic lk0);
      Expect.that ("cone-contractible",
        groupIs (SC.reducedHomologyZ (coneRP2, 0), 0, []) andalso
        groupIs (SC.reducedHomologyZ (coneRP2, 1), 0, []) andalso
        groupIs (SC.reducedHomologyZ (coneRP2, 2), 0, []) andalso
        groupIs (SC.reducedHomologyZ (coneRP2, 3), 0, []));
      expectMathError ("coneAt-existing-vertex", MathError.Domain,
        fn () => SC.coneAt (SC.sphere 1, 0));
      Expect.that ("suspension-isomorphism-torsion",
        SC.isFlagComplex suspS0 andalso SC.fVector suspS0 = [4, 4] andalso
        groupIs (SC.reducedHomologyZ (suspRP2, 0), 0, []) andalso
        groupIs (SC.reducedHomologyZ (suspRP2, 1), 0, []) andalso
        groupIs (SC.reducedHomologyZ (suspRP2, 2), 0, [2]) andalso
        groupIs (SC.reducedHomologyZ (suspRP2, 3), 0, []) andalso
        groupIs (SC.reducedHomologyZ (suspKlein, 2), 1, [2]));
      Expect.that ("join-octahedron-and-S3",
        SC.fVector oct = [6, 12, 8] andalso SC.isFlagComplex oct andalso
        SC.bettiNumbersZ oct = [1, 0, 1] andalso SC.isCohenMacaulayZ oct andalso
        SC.fVector s1JoinS1 = [6, 15, 18, 9] andalso
        SC.bettiNumbersZ s1JoinS1 = [1, 0, 0, 1] andalso
        groupIs (SC.homologyZ (s1JoinS1, 3), 1, []));
      Expect.that ("product-torus-and-kunneth",
        SC.fVector s1xS1 = [9, 27, 18] andalso
        groupIs (SC.homologyZ (s1xS1, 0), 1, []) andalso
        groupIs (SC.homologyZ (s1xS1, 1), 2, []) andalso
        groupIs (SC.homologyZ (s1xS1, 2), 1, []) andalso
        groupIs (SC.homologyZ (s1xRP2, 0), 1, []) andalso
        groupIs (SC.homologyZ (s1xRP2, 1), 1, [2]) andalso
        groupIs (SC.homologyZ (s1xRP2, 2), 0, [2]) andalso
        groupIs (SC.homologyZ (s1xRP2, 3), 0, []) andalso
        groupIs (SC.homologyZ (cylRP2, 1), 0, [2]) andalso
        groupIs (SC.homologyZ (cylRP2, 2), 0, []));
      Expect.that ("barycentric-subdivision-invariance",
        SC.isFlagComplex sdS1 andalso SC.fVector sdS1 = [6, 6] andalso
        SC.isFlagComplex sdRP2 andalso SC.fVector sdRP2 = [31, 90, 60] andalso
        SC.isCohenMacaulay sdRP2 andalso
        not (SC.isCohenMacaulayField f2Ctx sdRP2) andalso
        groupIs (SC.homologyZ (sdRP2, 0), 1, []) andalso
        groupIs (SC.homologyZ (sdRP2, 1), 0, [2]) andalso
        groupIs (SC.homologyZ (sdRP2, 2), 0, []) andalso
        SC.isFlagComplex sdT2 andalso SC.fVector sdT2 = [42, 126, 84] andalso
        groupIs (SC.homologyZ (sdT2, 1), 2, []) andalso
        groupIs (SC.homologyZ (sdT2, 2), 1, []));
      Expect.that ("alexander-duality",
        SC.equal (rp2Dual2, SC.realProjectivePlane) andalso
        SC.fVector rp2Dual = [6, 15, 10] andalso
        groupIs (SC.reducedHomologyZ (rp2Dual, 1), 0, [2]) andalso
        (* Alexander duality on T^2 inside V7: H~_i(T2^v) = H~^{7-i-3}(T2) = H~^{4-i}(T2) *)
        groupIs (SC.reducedHomologyZ (t2Dual, 2), 1, []) andalso
        groupIs (SC.reducedHomologyZ (t2Dual, 3), 2, []) andalso
        groupIs (SC.reducedHomologyZ (t2Dual, 4), 0, []) andalso
        (* C_5 on V5: H~_1(C5^v) = H~^1(C5) = Z *)
        groupIs (SC.reducedHomologyZ (c5Dual, 1), 1, []) andalso
        groupIs (SC.reducedHomologyZ (c5Dual, 0), 0, []) andalso
        SC.equal (SC.alexanderDual (SC.simplex 2, [0, 1, 2]), SC.void) andalso
        SC.equal (SC.alexanderDual (SC.void, [0, 1, 2]), SC.simplex 2) andalso
        SC.equal (SC.alexanderDual (SC.empty, [0, 1, 2]), SC.sphere 1) andalso
        SC.equal (SC.alexanderDual (SC.sphere 1, [0, 1, 2]), SC.empty));
      expectMathError ("alexanderDual-missing-vertex", MathError.Domain,
        fn () => SC.alexanderDual (SC.sphere 1, [0, 1]))
    end

  (* ================================================================ *)
  (* 4. Order complexes, clique/flag complexes, and Vietoris-Rips     *)
  (* ================================================================ *)

  fun testPosetGraphMetric () =
    let
      (* Proper non-empty subsets of {1,2,3}: 1={1},2={2},3={3}, 4={1,2},5={1,3},6={2,3} *)
      val b3Proper = SC.orderComplex {
        elements = [1, 2, 3, 4, 5, 6],
        relations = [(1, 4), (2, 4), (1, 5), (3, 5), (2, 6), (3, 6)]
      }
      (* Octahedron graph K_{2,2,2} *)
      val octGraph = SC.cliqueComplex [
        (0, [1, 2, 4, 5]),
        (3, [1, 2, 4, 5]),
        (1, [0, 2, 3, 5]),
        (4, [0, 2, 3, 5]),
        (2, [0, 1, 3, 4]),
        (5, [0, 1, 3, 4])
      ]
      val octFlag = SC.flagComplex [
        (0, [1, 2, 4, 5]),
        (3, [1, 2, 4, 5]),
        (1, [0, 2, 3, 5]),
        (4, [0, 2, 3, 5]),
        (2, [0, 1, 3, 4]),
        (5, [0, 1, 3, 4])
      ]
      (* Hexagon metric space: dist(i, j) = min(|i-j|, 6-|i-j|) *)
      val hexDist =
        Vector.tabulate (6, fn i =>
          Vector.tabulate (6, fn j =>
            let val d = Int.abs (i - j) in R.fromInt (Int.min (d, 6 - d)) end))
      val vr0 = SC.vietorisRips {dist = hexDist, threshold = R.zero}
      val vr1 = SC.vietorisRips {dist = hexDist, threshold = R.one}
      val vr2 = SC.vietorisRips {dist = hexDist, threshold = R.fromInt 2}
      val vr3 = SC.vietorisRips {dist = hexDist, threshold = R.fromInt 3}
    in
      Expect.that ("orderComplex-B3-is-S1",
        SC.fVector b3Proper = [6, 6] andalso SC.bettiNumbersZ b3Proper = [1, 1] andalso
        SC.isFlagComplex b3Proper);
      expectMathError ("orderComplex-cycle-rejected", MathError.Domain,
        fn () => SC.orderComplex {elements = [0, 1, 2], relations = [(0, 1), (1, 2), (2, 0)]});
      expectMathError ("orderComplex-unknown-elem", MathError.Domain,
        fn () => SC.orderComplex {elements = [0, 1], relations = [(0, 99)]});
      Expect.that ("clique-and-flag-octahedron",
        SC.equal (octGraph, octFlag) andalso SC.fVector octGraph = [6, 12, 8] andalso
        SC.bettiNumbersZ octGraph = [1, 0, 1] andalso SC.isFlagComplex octGraph);
      Expect.that ("vietorisRips-hexagon-filtration",
        SC.bettiNumbersZ vr0 = [6] andalso
        SC.bettiNumbersZ vr1 = [1, 1] andalso
        SC.bettiNumbersZ vr2 = [1, 0, 1] andalso
        SC.bettiNumbersZ vr3 = [1, 0, 0, 0, 0, 0]);
      expectMathError ("vietorisRips-neg-threshold", MathError.Domain,
        fn () => SC.vietorisRips {dist = hexDist, threshold = R.fromInt ~1});
      expectMathError ("vietorisRips-asymmetric", MathError.Domain,
        fn () => SC.vietorisRips {
          dist = Vector.fromList [
            Vector.fromList [R.zero, R.one],
            Vector.fromList [R.fromInt 2, R.zero]
          ],
          threshold = R.one
        })
    end

  (* ================================================================ *)
  (* 5. Simplicial maps, chain complexes, and induced homology maps   *)
  (* ================================================================ *)

  fun testSimplicialMapsAndInducedHomology () =
    let
      (* C_3 = sphere 1, C_9 = 9-cycle *)
      val c3 = SC.sphere 1
      val c9 = SC.fromFacets (List.tabulate (9, fn i => [i, Int.mod (i + 1, 9)]))

      (* Reflection r : C_3 -> C_3 swapping 1 <-> 2 (degree -1 on H_1) *)
      val refl = SC.simplicialMap {src = c3, dst = c3, vertexMap = [(0, 0), (1, 2), (2, 1)]}
      val h1C3 = SC.homologyZ (c3, 1)
      val gC3 = AG.fromCoords (h1C3, intVec [1])
      val indReflZ = SC.inducedHomologyZ (refl, 1)
      val imgReflZ = MathMap.applyHom (indReflZ, gC3)
      val indReflQ = SC.inducedHomologyField qCtx (refl, 1)
      val reflMat = #matrix indReflQ

      (* Degree-3 winding map w : C_9 -> C_3, i |-> i mod 3 (degree +-3 on H_1) *)
      val wind3 = SC.simplicialMap {
        src = c9,
        dst = c3,
        vertexMap = List.tabulate (9, fn i => (i, Int.mod (i, 3)))
      }
      val h1C9 = SC.homologyZ (c9, 1)
      val gC9 = AG.fromCoords (h1C9, intVec [1])
      val indWindZ = SC.inducedHomologyZ (wind3, 1)
      val imgWindZ = MathMap.applyHom (indWindZ, gC9)
      val imgWindCoord = Vector.sub (AG.toCoords imgWindZ, 0)
      val indWindF3 = SC.inducedHomologyField f3Ctx (wind3, 1)
      val windF3Entry = Vector.sub (Vector.sub (#matrix indWindF3, 0), 0)

      (* Functoriality: H_1(refl o wind3) = H_1(refl) o H_1(wind3) *)
      val compMap = SC.composeMap (wind3, refl)
      val indCompZ = SC.inducedHomologyZ (compMap, 1)
      val lhsComp = MathMap.applyHom (indCompZ, gC9)
      val rhsComp = MathMap.applyHom (indReflZ, imgWindZ)

      (* Antipodal map on octahedron S^2: degree (-1)^{2+1} = -1 on H_2(S^2; Z)! *)
      val oct = SC.cliqueComplex [
        (0, [1, 2, 4, 5]), (3, [1, 2, 4, 5]),
        (1, [0, 2, 3, 5]), (4, [0, 2, 3, 5]),
        (2, [0, 1, 3, 4]), (5, [0, 1, 3, 4])
      ]
      val antipodal = SC.simplicialMap {
        src = oct,
        dst = oct,
        vertexMap = [(0, 3), (3, 0), (1, 4), (4, 1), (2, 5), (5, 2)]
      }
      val h2Oct = SC.homologyZ (oct, 2)
      val gOct = AG.fromCoords (h2Oct, intVec [1])
      val indAntiZ = SC.inducedHomologyZ (antipodal, 2)
      val imgAntiZ = MathMap.applyHom (indAntiZ, gOct)
      val indAntiSqZ = SC.inducedHomologyZ (SC.composeMap (antipodal, antipodal), 2)
      val imgAntiSqZ = MathMap.applyHom (indAntiSqZ, gOct)
      val indAntiQ = SC.inducedHomologyField qCtx (antipodal, 2)
      val antiEntryQ = Vector.sub (Vector.sub (#matrix indAntiQ, 0), 0)

      (* Inclusion S^1 -> Delta^2 induces 0 on H_1 and iso on H_0 *)
      val incl = SC.simplicialMap {
        src = c3,
        dst = SC.simplex 2,
        vertexMap = [(0, 0), (1, 1), (2, 2)]
      }
      val indInclH1 = SC.inducedHomologyZ (incl, 1)
      val indInclH0 = SC.inducedHomologyZ (incl, 0)
      val g0C3 = AG.fromCoords (SC.homologyZ (c3, 0), intVec [1])

      (* Identity map on RP^2 preserves Z/2Z torsion generator *)
      val idRP2 = SC.identityMap SC.realProjectivePlane
      val h1RP2 = SC.homologyZ (SC.realProjectivePlane, 1)
      val gRP2 = AG.fromCoords (h1RP2, intVec [1])
      val indIdRP2 = SC.inducedHomologyZ (idRP2, 1)

      (* Cross-check ChainComplex bridge matches sparse homologyZ on RP^2 & Klein *)
      val ccRP2 = SC.chainComplexZ SC.realProjectivePlane
      val augCC = SC.augmentedChainComplexZ SC.realProjectivePlane
      val ccKlein = SC.chainComplexZ SC.kleinBottle
    in
      Expect.that ("reflection-degree-minus-1",
        AG.toCoords imgReflZ = intVec [~1] andalso
        Vector.sub (Vector.sub (reflMat, 0), 0) = R.fromInt ~1);
      Expect.that ("winding-degree-3-and-mod3-zero",
        IntInf.abs imgWindCoord = z 3 andalso
        Zn.isZero windF3Entry);
      Expect.that ("functoriality-Z",
        AG.toCoords lhsComp = AG.toCoords rhsComp);
      Expect.that ("antipodal-S2-degree-minus-1-and-square-id",
        AG.toCoords imgAntiZ = intVec [~1] andalso
        AG.toCoords imgAntiSqZ = intVec [1] andalso
        antiEntryQ = R.fromInt ~1);
      Expect.that ("inclusion-S1-to-Delta2",
        AG.toCoords (MathMap.applyHom (indInclH1, gC3)) = Vector.fromList [] andalso
        IntInf.abs (Vector.sub (AG.toCoords (MathMap.applyHom (indInclH0, g0C3)), 0)) = z 1);
      Expect.that ("identity-RP2-torsion",
        AG.toCoords (MathMap.applyHom (indIdRP2, gRP2)) = intVec [1]);
      Expect.that ("chainComplex-bridge-matches-sparse",
        CC.homologyZ (ccRP2, 1) = SC.homologyZ (SC.realProjectivePlane, 1) andalso
        CC.homologyZ (augCC, 0) = SC.reducedHomologyZ (SC.realProjectivePlane, 0) andalso
        CC.homologyZ (ccKlein, 1) = SC.homologyZ (SC.kleinBottle, 1));
      Expect.that ("verifyMap-rejects-invalid",
        not (SC.verifyMap {src = c3, dst = SC.sphere 0, vertexMap = [(0, 0), (1, 1), (2, 0)]}) andalso
        not (SC.verifyMap {src = c3, dst = c3, vertexMap = [(0, 0), (0, 1), (1, 1), (2, 2)]}) andalso
        not (SC.verifyMap {src = c3, dst = c3, vertexMap = [(0, 0), (1, 1)]}));
      expectMathError ("simplicialMap-invalid-raises", MathError.Domain,
        fn () => SC.simplicialMap {src = c3, dst = SC.sphere 0, vertexMap = [(0, 0), (1, 1), (2, 0)]})
    end

  (* ================================================================ *)
  (* 6. Budget guards (16 MiB fixed-heap safety)                      *)
  (* ================================================================ *)

  fun testBudgetGuards () =
    let
      val bigSimplex = SC.simplex 25
    in
      Expect.that ("big-simplex-cheap-queries",
        SC.dimension bigSimplex = 25 andalso
        List.length (SC.facesOfDim (bigSimplex, 0)) = 26 andalso
        List.length (SC.facesOfDim (bigSimplex, 1)) = 325);
      expectMathError ("fVector-bomb-budget", MathError.Budget,
        fn () => SC.fVector bigSimplex);
      expectMathError ("barycentric-bomb-budget", MathError.Budget,
        fn () => SC.barycentricSubdivision (SC.simplex 10));
      expectMathError ("lens-bomb-budget", MathError.Budget,
        fn () => SC.lensSpace 1000)
    end

  val tests =
    Test.describe "math/topology/simplicial_cpx"
      [Test.it "basic-construction-faces-skeletons" testBasicConstruction,
       Test.it "spheres-and-simplices" testSpheresAndSimplices,
       Test.it "surfaces-and-lens-spaces" testSurfacesAndLensSpaces,
       Test.it "operations-subdivision-duality" testOperationsAndTheorems,
       Test.it "poset-graph-vietoris-rips" testPosetGraphMetric,
       Test.it "simplicial-maps-and-induced-homology" testSimplicialMapsAndInducedHomology,
       Test.it "budget-guards" testBudgetGuards]
end

structure SimplicialCpxTestMain =
  Main (struct val name = "math/topology/simplicial_cpx" val tests = SimplicialCpxTest.tests end)
val () = SimplicialCpxTestMain.main ()
