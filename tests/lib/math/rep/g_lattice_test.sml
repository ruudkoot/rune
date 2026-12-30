(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/padic math/linalg sparse/exact math/group math/ncalg math/rep *)
(* Pillar 8 Milestone P8.M2b (`GLattice`, Magma V2.30 Chapter H33: Lattices
   with Group Action & Plesken-Souvignier algorithms) comprehensive acceptance
   tests cross-checked against GAP 4.12.1 ground truth and crystallographic
   theorems inside a 16 MiB fixed-heap VM. *)

structure GLatticeTest =
struct
  structure E = MathError
  structure GL = GLattice

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun matOf (rows : int list list) : IntMat.t =
    IntMat.fromRows (Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows))

  val bdg : GroupBudget.t = GroupBudget.strict16MiB

  fun expectMathError (label : string, expected : E.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle E.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong kind (" ^ E.kindToString kind ^ ": " ^ msg ^ ")")

  fun decidedOrFail (label : string, d : ('a, 'p) E.decision) : 'a =
    case d of
      E.Decided v => v
    | E.Undetermined {reason, ...} => Expect.fail (label ^ ": Undetermined (" ^ reason ^ ")")

  fun sortIntInfs (xs : IntInf.int list) : IntInf.int list =
    ListSort.sort IntInf.compare xs

  fun preserves (g : IntMat.t, f : IntMat.t) : bool =
    IntMat.mul (IntMat.mul (g, f), IntMat.transpose g) = f

  fun allPreserve (gens : IntMat.t list, f : IntMat.t) : bool =
    List.all (fn g => preserves (g, f)) gens

  fun isSym (f : IntMat.t) : bool = IntMat.transpose f = f
  fun isSkew (f : IntMat.t) : bool = IntMat.transpose f = IntMat.neg f

  fun isUnimodular (m : IntMat.t) : bool =
    IntInf.abs (IntMat.det m) = z 1

  fun checkIntertwiner (l1 : GL.t, l2 : GL.t, tMat : IntMat.t) : bool =
    isUnimodular tMat andalso
    ListPair.all
      (fn (g1, g2) => IntMat.mul (g1, tMat) = IntMat.mul (tMat, g2))
      (GL.generators l1, GL.generators l2)

  fun checkGroupConj (l1 : GL.t, l2 : GL.t, uMat : IntMat.t) : bool =
    let
      val elts1 = decidedOrFail ("checkGroupConj-elts1", GL.groupElements bdg l1)
      val uInv =
        case RatMat.invOpt (RatMat.fromIntMat uMat) of
          SOME rm =>
            IntMat.tabulate (IntMat.rows uMat, IntMat.cols uMat, fn (i, j) =>
              Rational.num (RatMat.sub (rm, i, j)))
        | NONE => Expect.fail "checkGroupConj: U singular"
    in
      isUnimodular uMat andalso
      List.all
        (fn h =>
          let val cj = IntMat.mul (IntMat.mul (uMat, h), uInv) in
            List.exists (fn g => g = cj) elts1
          end)
        (GL.generators l2)
    end

  (* Standard crystallographic matrix groups in D4 row-vector convention *)

  (* B3: signed permutations of Z^3 (order 48) *)
  val b3Gens : IntMat.t list = [
    matOf [[~1, 0, 0], [0, 1, 0], [0, 0, 1]],
    matOf [[0, 1, 0], [1, 0, 0], [0, 0, 1]],
    matOf [[0, 1, 0], [0, 0, 1], [1, 0, 0]]
  ]

  (* B2 = D8: signed permutations of Z^2 (order 8) *)
  val b2Gens : IntMat.t list = [
    matOf [[0, 1], [1, 0]],
    matOf [[~1, 0], [0, 1]]
  ]

  (* C4 on Z^2 (order 4) *)
  val c4Gens : IntMat.t list = [
    matOf [[0, 1], [~1, 0]]
  ]

  (* S3 on A2 root lattice with Gram [[2, -1], [-1, 2]] (order 6) *)
  val s3A2Gram : IntMat.t = matOf [[2, ~1], [~1, 2]]
  val s3A2Gens : IntMat.t list = [
    matOf [[~1, 0], [1, 1]],
    matOf [[1, 1], [0, ~1]]
  ]

  (* ---- Test 1: Constructors, error handling, and functorial operations ---- *)

  fun testConstructorsAndFunctors () : unit =
    let
      val lB2 = GL.fromGeneratorsWithForm (b2Gens, IntMat.identity 2)
      val lA2 = GL.fromGeneratorsWithForm (s3A2Gens, s3A2Gram)
      val lNat = GL.natural (MatGroupQZ.fromIntGens (2, c4Gens))
      val lTriv = GL.trivial 2
      val lFromGram = GL.fromGram s3A2Gram

      (* Dual involution and contragredient action *)
      val lA2Dual = GL.dual lA2
      val lA2DualDual = GL.dual lA2Dual
      val dualGramOk =
        case GL.gramMatrix lA2Dual of
          SOME fd => allPreserve (GL.generators lA2Dual, fd) andalso isSym fd
        | NONE => false

      (* Direct sum & tensor product *)
      val lDs = GL.directSum (lA2, lA2Dual)
      val lTens = GL.tensorProduct (lA2, lA2)
      val dsGramOk =
        case GL.gramMatrix lDs of
          SOME f => allPreserve (GL.generators lDs, f) andalso IntMat.rows f = 4
        | NONE => false
      val tensGramOk =
        case GL.gramMatrix lTens of
          SOME f => allPreserve (GL.generators lTens, f) andalso IntMat.rows f = 4
        | NONE => false

      (* Symmetric square & exterior square on B3 (dim 3 -> Sym^2 dim 6, Ext^2 dim 3) *)
      val lB3 = GL.fromGeneratorsWithForm (b3Gens, IntMat.identity 3)
      val lB3Sym2 = GL.symmetricSquare lB3
      val lB3Ext2 = GL.exteriorSquare lB3
      val lB3Tens = GL.tensorProduct (lB3, lB3)
      val sym2GramOk =
        case GL.gramMatrix lB3Sym2 of
          SOME f => allPreserve (GL.generators lB3Sym2, f) andalso IntMat.rows f = 6
        | NONE => false
      val ext2GramOk =
        case GL.gramMatrix lB3Ext2 of
          SOME f => allPreserve (GL.generators lB3Ext2, f) andalso IntMat.rows f = 3
        | NONE => false

      (* Verify trace identity: tr(g (x) g) = tr(Sym^2 g) + tr(Ext^2 g) and
         tr(Sym^2 g) = (tr(g)^2 + tr(g^2)) / 2, tr(Ext^2 g) = (tr(g)^2 - tr(g^2)) / 2 *)
      fun checkSymExtTraces (orig, s2, e2, tn) =
        let
          fun loop ([], [], [], []) = true
            | loop (g :: gs, sg :: sgs, eg :: egs, tg :: tgs) =
                let
                  val trG = IntMat.trace g
                  val trG2 = IntMat.trace (IntMat.mul (g, g))
                  val trS = IntMat.trace sg
                  val trE = IntMat.trace eg
                  val trT = IntMat.trace tg
                in
                  isUnimodular sg andalso isUnimodular eg
                  andalso IntInf.* (z 2, trS) = IntInf.+ (IntInf.* (trG, trG), trG2)
                  andalso IntInf.* (z 2, trE) = IntInf.- (IntInf.* (trG, trG), trG2)
                  andalso trT = IntInf.+ (trS, trE)
                  andalso loop (gs, sgs, egs, tgs)
                end
            | loop _ = false
        in
          loop (GL.generators orig, GL.generators s2, GL.generators e2, GL.generators tn)
        end

      (* Also verify trace identity on non-monomial S3 on A2! *)
      val lA2Sym2 = GL.symmetricSquare lA2
      val lA2Ext2 = GL.exteriorSquare lA2

      (* Infinite shear group for error checks *)
      val lInf = GL.fromGenerators [matOf [[1, 1], [0, 1]]]
    in
      Expect.eq Int.toString ("GLattice-B2-dim", 2, fn () => GL.dimension lB2);
      Expect.eq Int.toString ("GLattice-natural-C4-dim", 2, fn () => GL.dimension lNat);
      Expect.eq IntInf.toString ("GLattice-natural-C4-order", z 4,
        fn () => decidedOrFail ("nat-C4-order", GL.groupOrder bdg lNat));
      Expect.eq IntInf.toString ("GLattice-trivial-order", z 1,
        fn () => decidedOrFail ("triv-order", GL.groupOrder bdg lTriv));
      Expect.eq IntInf.toString ("GLattice-fromGram-A2-order-12", z 12,
        fn () => decidedOrFail ("fromGram-A2-order", GL.groupOrder bdg lFromGram));
      Expect.that ("GLattice-dual-involution", GL.generators lA2DualDual = GL.generators lA2);
      Expect.that ("GLattice-dual-gram-preserved", dualGramOk);
      Expect.eq Int.toString ("GLattice-directSum-dim", 4, fn () => GL.dimension lDs);
      Expect.that ("GLattice-directSum-gram-preserved", dsGramOk);
      Expect.eq Int.toString ("GLattice-tensor-dim", 4, fn () => GL.dimension lTens);
      Expect.that ("GLattice-tensor-gram-preserved", tensGramOk);
      Expect.eq Int.toString ("GLattice-B3-sym2-dim", 6, fn () => GL.dimension lB3Sym2);
      Expect.eq Int.toString ("GLattice-B3-ext2-dim", 3, fn () => GL.dimension lB3Ext2);
      Expect.that ("GLattice-B3-sym2-gram-preserved", sym2GramOk);
      Expect.that ("GLattice-B3-ext2-gram-preserved", ext2GramOk);
      Expect.that ("GLattice-B3-sym2-ext2-traces", checkSymExtTraces (lB3, lB3Sym2, lB3Ext2, lB3Tens));
      Expect.that ("GLattice-A2-sym2-ext2-traces", checkSymExtTraces (lA2, lA2Sym2, lA2Ext2, lTens));

      (* Validation & domain error tests *)
      expectMathError ("GLattice-empty-gens", E.Domain, fn () => GL.fromGenerators []);
      expectMathError ("GLattice-non-unimodular", E.Domain, fn () => GL.fromGenerators [matOf [[2, 0], [0, 1]]]);
      expectMathError ("GLattice-dim-mismatch", E.DimensionMismatch,
        fn () => GL.fromGenerators [IntMat.identity 2, IntMat.identity 3]);
      expectMathError ("GLattice-indefinite-gram", E.Domain,
        fn () => GL.fromGeneratorsWithForm (b2Gens, matOf [[1, 0], [0, ~1]]));
      expectMathError ("GLattice-non-invariant-gram", E.Domain,
        fn () => GL.fromGeneratorsWithForm (b2Gens, matOf [[2, 0], [0, 1]]));
      expectMathError ("GLattice-ext2-dim1", E.Domain, fn () => GL.exteriorSquare (GL.trivial 1));
      expectMathError ("GLattice-directSum-gencount-mismatch", E.Domain,
        fn () => GL.directSum (lB2, lNat));
      expectMathError ("GLattice-maximalSub-composite", E.NotPrime,
        fn () => GL.maximalSublattices (z 4) lB2);
      expectMathError ("GLattice-infinite-order", E.Domain,
        fn () => GL.groupOrder bdg lInf);
      expectMathError ("GLattice-infinite-pdform", E.Domain,
        fn () => GL.positiveDefiniteForm bdg lInf);
      expectMathError ("GLattice-infinite-bravais", E.Domain,
        fn () => GL.bravaisGroup bdg lInf)
    end
    handle E.Error err => Expect.fail ("testConstructorsAndFunctors raised " ^ E.format err)

  (* ---- Test 2: Cubic hyperoctahedral group B3 (order 48, 3 cubic Bravais lattices) ---- *)

  fun testCubicB3 () : unit =
    let
      val lB3 = GL.fromGenerators b3Gens
      val ord = decidedOrFail ("B3-order", GL.groupOrder bdg lB3)
      val elts = decidedOrFail ("B3-elts", GL.groupElements bdg lB3)
      val allForms = GL.invariantForms lB3
      val symForms = GL.symInvariantForms lB3
      val skewForms = GL.skewInvariantForms lB3
      val pdForm = decidedOrFail ("B3-pdForm", GL.positiveDefiniteForm bdg lB3)
      val endos = GL.endomorphismRing lB3
      val isBrav = decidedOrFail ("B3-isBravais", GL.isBravaisGroup bdg lB3)
      val brav = decidedOrFail ("B3-bravais", GL.bravaisGroup bdg lB3)
      val bravOrd = decidedOrFail ("B3-bravais-order", GL.groupOrder bdg brav)
      val bravDual = decidedOrFail ("B3-bravaisDual", GL.bravaisDual bdg lB3)
      val bravDualOrd = decidedOrFail ("B3-bravaisDual-order", GL.groupOrder bdg bravDual)

      (* Maximal sublattices & minimal superlattices at p = 2 *)
      val maxSubs2 = GL.maximalSublattices (z 2) lB3
      val maxDets2 = sortIntInfs (List.map (fn (b, _) => IntInf.abs (IntMat.det b)) maxSubs2)
      val minSups2 = GL.minimalSuperlattices (z 2) lB3
      val minSupDets2 = sortIntInfs (List.map (fn (h, _) => IntInf.abs (IntMat.det h)) minSups2)

      (* Centered sublattices at p = 2: exactly 3 (primitive cubic, FCC D3, BCC 2*D3_dual) *)
      val cent2 = decidedOrFail ("B3-centered-2", GL.centeredSublattices bdg [z 2] lB3)
      val cent2Dets = sortIntInfs (List.map (fn (b, _) => IntInf.abs (IntMat.det b)) cent2)

      (* Centered sublattices at p = 3 (mod 3 irreducible -> only Z^3) and [2, 3] *)
      val cent3 = decidedOrFail ("B3-centered-3", GL.centeredSublattices bdg [z 3] lB3)
      val cent23 = decidedOrFail ("B3-centered-23", GL.centeredSublattices bdg [z 2, z 3] lB3)

      (* Z-class representatives: all 3 cubic lattices (cP, cF, cI) are pairwise non-isomorphic *)
      val zReps = decidedOrFail ("B3-zClasses-2", GL.zClassRepresentatives bdg [z 2] lB3)
      val gReps = decidedOrFail ("B3-gIsom-2", GL.gIsomRepresentatives bdg [z 2] lB3)

      (* Verify every centered sublattice basis has exact induced Gram det = index^2 *)
      val lB3WithForm = GL.fromGeneratorsWithForm (b3Gens, pdForm)
      val cent2F = decidedOrFail ("B3-centered-2-form", GL.centeredSublattices bdg [z 2] lB3WithForm)
      val gramsOk =
        List.all (fn (b, subL) =>
          case GL.gramMatrix subL of
            SOME fg =>
              let val idx = IntInf.abs (IntMat.det b) in
                allPreserve (GL.generators subL, fg)
                andalso IntMat.det fg = IntInf.* (idx, idx)
              end
          | NONE => false) cent2F
    in
      Expect.eq IntInf.toString ("B3-order-48", z 48, fn () => ord);
      Expect.eq Int.toString ("B3-elements-count-48", 48, fn () => List.length elts);
      Expect.eq Int.toString ("B3-invariantForms-dim-1", 1, fn () => List.length allForms);
      Expect.eq Int.toString ("B3-symInvariantForms-dim-1", 1, fn () => List.length symForms);
      Expect.eq Int.toString ("B3-skewInvariantForms-dim-0", 0, fn () => List.length skewForms);
      Expect.that ("B3-pdForm-is-I3", pdForm = IntMat.identity 3);
      Expect.eq Int.toString ("B3-endomorphismRing-dim-1", 1, fn () => List.length endos);
      Expect.that ("B3-isBravaisGroup-true", isBrav);
      Expect.eq IntInf.toString ("B3-bravais-order-48", z 48, fn () => bravOrd);
      Expect.eq IntInf.toString ("B3-bravaisDual-order-48", z 48, fn () => bravDualOrd);
      Expect.that ("B3-maxSubs2-indices-[2,4]", maxDets2 = [z 2, z 4]);
      Expect.that ("B3-minSups2-scaled-dets-[2,4]", minSupDets2 = [z 2, z 4]);
      Expect.eq Int.toString ("B3-centered-2-count-3", 3, fn () => List.length cent2);
      Expect.that ("B3-centered-2-indices-[1,2,4]", cent2Dets = [z 1, z 2, z 4]);
      Expect.eq Int.toString ("B3-centered-3-count-1", 1, fn () => List.length cent3);
      Expect.eq Int.toString ("B3-centered-23-count-3", 3, fn () => List.length cent23);
      Expect.eq Int.toString ("B3-zClasses-count-3", 3, fn () => List.length zReps);
      Expect.eq Int.toString ("B3-gIsomReps-count-3", 3, fn () => List.length gReps);
      Expect.that ("B3-sublattice-grams-exact", gramsOk)
    end
    handle E.Error err => Expect.fail ("testCubicB3 raised " ^ E.format err)

  (* ---- Test 3: Square group B2 (order 8, 2 sublattices -> 1 Z-class) and C4 (order 4) ---- *)

  fun testSquareB2AndC4 () : unit =
    let
      (* B2 *)
      val lB2 = GL.fromGenerators b2Gens
      val b2Ord = decidedOrFail ("B2-order", GL.groupOrder bdg lB2)
      val b2Sym = GL.symInvariantForms lB2
      val b2Skew = GL.skewInvariantForms lB2
      val b2Brav = decidedOrFail ("B2-isBravais", GL.isBravaisGroup bdg lB2)
      val b2Cent2 = decidedOrFail ("B2-centered-2", GL.centeredSublattices bdg [z 2] lB2)
      val b2Cent2Dets = sortIntInfs (List.map (fn (b, _) => IntInf.abs (IntMat.det b)) b2Cent2)
      val b2ZReps = decidedOrFail ("B2-zClasses-2", GL.zClassRepresentatives bdg [z 2] lB2)
      (* Verify explicit unimodular Z-class conjugacy witness between Z^2 and D2 *)
      val d2Sub =
        case List.find (fn (b, _) => IntInf.abs (IntMat.det b) = z 2) b2Cent2 of
          SOME (_, subL) => subL
        | NONE => Expect.fail "B2: missing index-2 checkerboard D2 sublattice"
      val zClassWit =
        case decidedOrFail ("B2-Z2-D2-zClass", GL.isZClassEquivalent bdg (lB2, d2Sub)) of
          SOME u => checkGroupConj (lB2, d2Sub, u)
        | NONE => false
      (* Unimodular conjugation of B2 produces strict G-isomorphic lattice *)
      val uShear = matOf [[1, 2], [0, 1]]
      val lB2Conj = GL.sublatticeFromBasis (lB2, uShear)
      val b2StrictIso =
        case decidedOrFail ("B2-conj-gIso", GL.isGIsomorphic bdg (lB2, lB2Conj)) of
          SOME tMat => checkIntertwiner (lB2, lB2Conj, tMat)
        | NONE => false

      (* C4 on Z^2 *)
      val lC4 = GL.fromGenerators c4Gens
      val c4Ord = decidedOrFail ("C4-order", GL.groupOrder bdg lC4)
      val c4Sym = GL.symInvariantForms lC4
      val c4Skew = GL.skewInvariantForms lC4
      val c4All = GL.invariantForms lC4
      val c4Endo = GL.endomorphismRing lC4
      val c4IsBrav = decidedOrFail ("C4-isBravais", GL.isBravaisGroup bdg lC4)
      val c4Brav = decidedOrFail ("C4-bravais", GL.bravaisGroup bdg lC4)
      val c4BravOrd = decidedOrFail ("C4-bravais-order", GL.groupOrder bdg c4Brav)
      val c4BravIsBrav = decidedOrFail ("C4-bravais-idemp", GL.isBravaisGroup bdg c4Brav)
      val c4Cent2 = decidedOrFail ("C4-centered-2", GL.centeredSublattices bdg [z 2] lC4)
      val c4ZReps = decidedOrFail ("C4-zClasses-2", GL.zClassRepresentatives bdg [z 2] lC4)
      val c4GReps = decidedOrFail ("C4-gIsom-2", GL.gIsomRepresentatives bdg [z 2] lC4)
      val c4D2Sub =
        case List.find (fn (b, _) => IntInf.abs (IntMat.det b) = z 2) c4Cent2 of
          SOME (_, subL) => subL
        | NONE => Expect.fail "C4: missing index-2 sublattice"
      val c4StrictIsoWit =
        case decidedOrFail ("C4-Z2-D2-gIso", GL.isGIsomorphic bdg (lC4, c4D2Sub)) of
          SOME tMat => checkIntertwiner (lC4, c4D2Sub, tMat)
        | NONE => false
      val c4SkewValid =
        List.all (fn f => isSkew f andalso allPreserve (c4Gens, f)) c4Skew
    in
      Expect.eq IntInf.toString ("B2-order-8", z 8, fn () => b2Ord);
      Expect.eq Int.toString ("B2-symForms-dim-1", 1, fn () => List.length b2Sym);
      Expect.eq Int.toString ("B2-skewForms-dim-0", 0, fn () => List.length b2Skew);
      Expect.that ("B2-isBravais-true", b2Brav);
      Expect.eq Int.toString ("B2-centered-2-count-2", 2, fn () => List.length b2Cent2);
      Expect.that ("B2-centered-2-dets-[1,2]", b2Cent2Dets = [z 1, z 2]);
      Expect.eq Int.toString ("B2-zClasses-count-1", 1, fn () => List.length b2ZReps);
      Expect.that ("B2-Z2-D2-zClass-witness", zClassWit);
      Expect.that ("B2-unimodular-conj-strict-gIso", b2StrictIso);

      Expect.eq IntInf.toString ("C4-order-4", z 4, fn () => c4Ord);
      Expect.eq Int.toString ("C4-symForms-dim-1", 1, fn () => List.length c4Sym);
      Expect.eq Int.toString ("C4-skewForms-dim-1", 1, fn () => List.length c4Skew);
      Expect.eq Int.toString ("C4-allForms-dim-2", 2, fn () => List.length c4All);
      Expect.eq Int.toString ("C4-endomorphismRing-dim-2", 2, fn () => List.length c4Endo);
      Expect.that ("C4-skewForm-valid", c4SkewValid);
      Expect.that ("C4-isBravais-false", not c4IsBrav);
      Expect.eq IntInf.toString ("C4-bravais-order-8", z 8, fn () => c4BravOrd);
      Expect.that ("C4-bravais-idempotent", c4BravIsBrav);
      Expect.eq Int.toString ("C4-centered-2-count-2", 2, fn () => List.length c4Cent2);
      Expect.eq Int.toString ("C4-zClasses-count-1", 1, fn () => List.length c4ZReps);
      Expect.eq Int.toString ("C4-gIsomReps-count-1", 1, fn () => List.length c4GReps);
      Expect.that ("C4-Z2-D2-strict-gIso-witness", c4StrictIsoWit)
    end
    handle E.Error err => Expect.fail ("testSquareB2AndC4 raised " ^ E.format err)

  (* ---- Test 4: S3 on A2 root lattice (order 6, Bravais D12, dual A2* at p = 3) ---- *)

  fun testHexagonalS3A2 () : unit =
    let
      val lS3A2 = GL.fromGenerators s3A2Gens
      val ord = decidedOrFail ("S3A2-order", GL.groupOrder bdg lS3A2)
      val symForms = GL.symInvariantForms lS3A2
      val skewForms = GL.skewInvariantForms lS3A2
      val pdForm = decidedOrFail ("S3A2-pdForm", GL.positiveDefiniteForm bdg lS3A2)
      val isBrav = decidedOrFail ("S3A2-isBravais", GL.isBravaisGroup bdg lS3A2)
      val brav = decidedOrFail ("S3A2-bravais", GL.bravaisGroup bdg lS3A2)
      val bravOrd = decidedOrFail ("S3A2-bravais-order", GL.groupOrder bdg brav)
      val bravDual = decidedOrFail ("S3A2-bravaisDual", GL.bravaisDual bdg lS3A2)
      val bravOfDual = decidedOrFail ("S3A2-bravais-of-dual", GL.bravaisGroup bdg (GL.dual lS3A2))
      val bravDualOrd = decidedOrFail ("S3A2-bravaisDual-order", GL.groupOrder bdg bravDual)
      val bravOfDualOrd = decidedOrFail ("S3A2-bravaisOfDual-order", GL.groupOrder bdg bravOfDual)

      (* Maximal sublattices at p = 3: unique index-3 sublattice 3*A2* *)
      val lS3A2F = GL.fromGeneratorsWithForm (s3A2Gens, s3A2Gram)
      val maxSubs3 = GL.maximalSublattices (z 3) lS3A2F
      val (bDual3, subDual3) =
        case maxSubs3 of
          [pair] => pair
        | _ => Expect.fail "S3A2: expected exactly 1 maximal sublattice at p=3"
      val subDual3Idx = IntInf.abs (IntMat.det bDual3)
      val subDual3GramDet =
        case GL.gramMatrix subDual3 of
          SOME g => IntMat.det g
        | NONE => Expect.fail "S3A2: missing sublattice Gram"

      (* Minimal superlattices at p = 3: unique index-3 superlattice A2* *)
      val minSups3 = GL.minimalSuperlattices (z 3) lS3A2F
      val minSup3Dets = List.map (fn (h, _) => IntInf.abs (IntMat.det h)) minSups3

      (* Centered sublattices at p = 3: [A2, 3*A2*]; 2 distinct Z-classes (3m1 vs 31m)! *)
      val cent3 = decidedOrFail ("S3A2-centered-3", GL.centeredSublattices bdg [z 3] lS3A2F)
      val zRepsS3 = decidedOrFail ("S3A2-zClasses-3", GL.zClassRepresentatives bdg [z 3] lS3A2F)
      val gIsoA2Dual = decidedOrFail ("S3A2-A2-vs-A2*-gIso", GL.isGIsomorphic bdg (lS3A2F, subDual3))

      (* For full hexagonal Bravais group D12 = Aut(A2): 2 centered sublattices -> 1 Z-class (hP)! *)
      val d12Cent3 = decidedOrFail ("D12-centered-3", GL.centeredSublattices bdg [z 3] brav)
      val d12ZReps = decidedOrFail ("D12-zClasses-3", GL.zClassRepresentatives bdg [z 3] brav)
    in
      Expect.eq IntInf.toString ("S3A2-order-6", z 6, fn () => ord);
      Expect.eq Int.toString ("S3A2-symForms-dim-1", 1, fn () => List.length symForms);
      Expect.eq Int.toString ("S3A2-skewForms-dim-0", 0, fn () => List.length skewForms);
      Expect.that ("S3A2-pdForm-det-3", IntMat.det pdForm = z 3 andalso allPreserve (s3A2Gens, pdForm));
      Expect.that ("S3A2-isBravais-false", not isBrav);
      Expect.eq IntInf.toString ("S3A2-bravais-order-12", z 12, fn () => bravOrd);
      Expect.eq IntInf.toString ("S3A2-bravaisDual-order-12", z 12, fn () => bravDualOrd);
      Expect.eq IntInf.toString ("S3A2-bravaisOfDual-order-12", z 12, fn () => bravOfDualOrd);
      Expect.eq IntInf.toString ("S3A2-maxSub3-index-3", z 3, fn () => subDual3Idx);
      (* det(B * F_A2 * B^T) = 3^2 * 3 = 27 *)
      Expect.eq IntInf.toString ("S3A2-maxSub3-gram-det-27", z 27, fn () => subDual3GramDet);
      Expect.that ("S3A2-minSup3-scaled-det-[3]", minSup3Dets = [z 3]);
      Expect.eq Int.toString ("S3A2-centered-3-count-2", 2, fn () => List.length cent3);
      Expect.eq Int.toString ("S3A2-zClasses-3-count-2", 2, fn () => List.length zRepsS3);
      Expect.that ("S3A2-A2-not-gIso-A2*", not (Option.isSome gIsoA2Dual));
      Expect.eq Int.toString ("D12-centered-3-count-2", 2, fn () => List.length d12Cent3);
      Expect.eq Int.toString ("D12-zClasses-3-count-1", 1, fn () => List.length d12ZReps)
    end
    handle E.Error err => Expect.fail ("testHexagonalS3A2 raised " ^ E.format err)

  (* ---- Test 5: Permutation lattice Z[S3] (rank 3, dim F_sym = 2, dim End = 2) ---- *)

  fun testPermutationLatticeZS3 () : unit =
    let
      val gS3 = PermGroup.sym 3
      val lZS3 = GL.fromPermGroup gS3
      val ord = decidedOrFail ("ZS3-order", GL.groupOrder bdg lZS3)
      val symForms = GL.symInvariantForms lZS3
      val skewForms = GL.skewInvariantForms lZS3
      val endos = GL.endomorphismRing lZS3
      val isBrav = decidedOrFail ("ZS3-isBravais", GL.isBravaisGroup bdg lZS3)
      val brav = decidedOrFail ("ZS3-bravais", GL.bravaisGroup bdg lZS3)
      val bravOrd = decidedOrFail ("ZS3-bravais-order", GL.groupOrder bdg brav)

      (* Maximal sublattices at p = 2 and p = 3 cross-checked against GAP 4.12.1 *)
      val max2 = GL.maximalSublattices (z 2) lZS3
      val max2Dets = sortIntInfs (List.map (fn (b, _) => IntInf.abs (IntMat.det b)) max2)
      val max3 = GL.maximalSublattices (z 3) lZS3
      val max3Dets = sortIntInfs (List.map (fn (b, _) => IntInf.abs (IntMat.det b)) max3)

      (* Canonical multiplicity-free isGIsomorphic: positive (unimodular conj) and negative (index-3 split sublattice) *)
      val u3 = matOf [[1, 1, 0], [0, 1, 1], [0, 0, 1]]
      val lZS3Conj = GL.sublatticeFromBasis (lZS3, u3)
      val posIsoWit =
        case decidedOrFail ("ZS3-conj-gIso", GL.isGIsomorphic bdg (lZS3, lZS3Conj)) of
          SOME tMat => checkIntertwiner (lZS3, lZS3Conj, tMat)
        | NONE => false
      val (_, m3Sub) =
        case max3 of
          [pair] => pair
        | _ => Expect.fail "ZS3: expected unique index-3 maximal sublattice"
      val negIso = decidedOrFail ("ZS3-vs-M3-gIso", GL.isGIsomorphic bdg (lZS3, m3Sub))

      (* Reducible lattice has infinite centering tree => budget stops cleanly with Undetermined *)
      val smallSubBdg : GroupBudget.t = {
        math = #math bdg,
        maxCosets = #maxCosets bdg,
        maxBacktrackNodes = #maxBacktrackNodes bdg,
        maxRewriteRules = #maxRewriteRules bdg,
        maxFsaStates = #maxFsaStates bdg,
        maxSubgroups = 8,
        maxCompTreeDepth = #maxCompTreeDepth bdg
      }
      val redCentOk =
        case GL.centeredSublattices smallSubBdg [z 2] lZS3 of
          E.Undetermined {partial, ...} => List.length partial = 8
        | E.Decided _ => false

      (* sublatticeFromBasis rejects non-invariant basis *)
      val badBasis = matOf [[2, 0, 0], [0, 1, 0], [0, 0, 1]]

      (* Rectangular Hom_Z[S3](triv_1, Z[S3]) and Hom_Z[S3](Z[S3], triv_1) both have dim 1 *)
      val lTrivS3 = GL.fromGenerators [IntMat.identity 1, IntMat.identity 1]
      val homInto = GL.homSpace (lTrivS3, lZS3)
      val homOut = GL.homSpace (lZS3, lTrivS3)
      val homIntoOk =
        List.length homInto = 1 andalso
        let val x = List.hd homInto in
          IntMat.rows x = 1 andalso IntMat.cols x = 3
          andalso IntMat.sub (x, 0, 0) = IntMat.sub (x, 0, 1)
          andalso IntMat.sub (x, 0, 1) = IntMat.sub (x, 0, 2)
          andalso IntInf.abs (IntMat.sub (x, 0, 0)) = z 1
        end
      val homOutOk =
        List.length homOut = 1 andalso
        let val x = List.hd homOut in
          IntMat.rows x = 3 andalso IntMat.cols x = 1
          andalso IntMat.sub (x, 0, 0) = IntMat.sub (x, 1, 0)
          andalso IntMat.sub (x, 1, 0) = IntMat.sub (x, 2, 0)
          andalso IntInf.abs (IntMat.sub (x, 0, 0)) = z 1
        end

      (* Trivial rank-2 lattice: all forms invariant, Bravais group is {+/- I_2} of order 2,
         and 3 maximal sublattices at p = 2 (lines in F_2^2) *)
      val lTriv2 = GL.trivial 2
      val triv2All = GL.invariantForms lTriv2
      val triv2Sym = GL.symInvariantForms lTriv2
      val triv2Skew = GL.skewInvariantForms lTriv2
      val triv2Brav = decidedOrFail ("triv2-bravais", GL.bravaisGroup bdg lTriv2)
      val triv2BravOrd = decidedOrFail ("triv2-bravais-order", GL.groupOrder bdg triv2Brav)
      val triv2Max2 = GL.maximalSublattices (z 2) lTriv2

      (* Different generator-count Z-class equivalence check on B2 *)
      val lB2Redundant = GL.fromGenerators (b2Gens @ [IntMat.neg (IntMat.identity 2)])
      val b2DiffGenZClass =
        case decidedOrFail ("B2-diffGen-zClass", GL.isZClassEquivalent bdg (GL.fromGenerators b2Gens, lB2Redundant)) of
          SOME u => isUnimodular u
        | NONE => false
    in
      Expect.eq Int.toString ("ZS3-dim-3", 3, fn () => GL.dimension lZS3);
      Expect.eq IntInf.toString ("ZS3-order-6", z 6, fn () => ord);
      Expect.eq Int.toString ("ZS3-symForms-dim-2", 2, fn () => List.length symForms);
      Expect.eq Int.toString ("ZS3-skewForms-dim-0", 0, fn () => List.length skewForms);
      Expect.eq Int.toString ("ZS3-endomorphismRing-dim-2", 2, fn () => List.length endos);
      Expect.that ("ZS3-isBravais-false", not isBrav);
      Expect.eq IntInf.toString ("ZS3-bravais-order-12", z 12, fn () => bravOrd);
      Expect.that ("ZS3-maxSubs2-dets-[2,4]", max2Dets = [z 2, z 4]);
      Expect.that ("ZS3-maxSubs3-dets-[3]", max3Dets = [z 3]);
      Expect.that ("ZS3-conj-strict-gIso-witness", posIsoWit);
      Expect.that ("ZS3-not-gIso-split-M3", not (Option.isSome negIso));
      Expect.that ("ZS3-reducible-centered-budget-Undetermined", redCentOk);
      Expect.that ("ZS3-rect-hom-triv-into-ZS3", homIntoOk);
      Expect.that ("ZS3-rect-hom-ZS3-into-triv", homOutOk);
      Expect.eq Int.toString ("triv2-allForms-4", 4, fn () => List.length triv2All);
      Expect.eq Int.toString ("triv2-symForms-3", 3, fn () => List.length triv2Sym);
      Expect.eq Int.toString ("triv2-skewForms-1", 1, fn () => List.length triv2Skew);
      Expect.eq IntInf.toString ("triv2-bravais-order-2", z 2, fn () => triv2BravOrd);
      Expect.eq Int.toString ("triv2-maxSubs2-count-3", 3, fn () => List.length triv2Max2);
      Expect.that ("B2-redundant-gen-zClass-equiv", b2DiffGenZClass);
      expectMathError ("ZS3-sublatticeFromBasis-not-invariant", E.Domain,
        fn () => GL.sublatticeFromBasis (lZS3, badBasis));
      expectMathError ("ZS3-sublatticeFromBasis-singular", E.Singular,
        fn () => GL.sublatticeFromBasis (lZS3, matOf [[1, 0, 0], [0, 1, 0], [1, 1, 0]]))
    end
    handle E.Error err => Expect.fail ("testPermutationLatticeZS3 raised " ^ E.format err)

  (* ---- Test 6: D4 root lattice via fromLattice (|Aut(D4)| = 1152) and budget guards ---- *)

  fun testD4LatticeAndBudgets () : unit =
    let
      val d4Ext = LatticeExt.rootLattice (LatticeExt.RootD 4)
      val lD4 = GL.fromLattice d4Ext
      val ord = decidedOrFail ("D4-order", GL.groupOrder bdg lD4)
      val symForms = GL.symInvariantForms lD4
      val skewForms = GL.skewInvariantForms lD4
      val endos = GL.endomorphismRing lD4
      val isBrav = decidedOrFail ("D4-isBravais", GL.isBravaisGroup bdg lD4)
      val brav = decidedOrFail ("D4-bravais", GL.bravaisGroup bdg lD4)
      val bravOrd = decidedOrFail ("D4-bravais-order", GL.groupOrder bdg brav)
      val bravDual = decidedOrFail ("D4-bravaisDual", GL.bravaisDual bdg lD4)
      val bravDualOrd = decidedOrFail ("D4-bravaisDual-order", GL.groupOrder bdg bravDual)

      (* Maximal sublattices at p = 2 (unique index 4 = 2*D4_dual) and p = 3 (irreducible, index 81) *)
      val max2 = GL.maximalSublattices (z 2) lD4
      val max2Dets = sortIntInfs (List.map (fn (b, _) => IntInf.abs (IntMat.det b)) max2)
      val max3 = GL.maximalSublattices (z 3) lD4
      val max3Dets = sortIntInfs (List.map (fn (b, _) => IntInf.abs (IntMat.det b)) max3)

      (* Centered sublattices at p = 2: [D4, 2*D4*] -> 1 Z-class (D4* is similar to D4!) *)
      val cent2 = decidedOrFail ("D4-centered-2", GL.centeredSublattices bdg [z 2] lD4)
      val cent2Dets = sortIntInfs (List.map (fn (b, _) => IntInf.abs (IntMat.det b)) cent2)
      val zReps2 = decidedOrFail ("D4-zClasses-2", GL.zClassRepresentatives bdg [z 2] lD4)

      (* Tiny budget Undetermined checks on uncached B3 *)
      val tinyBdg : GroupBudget.t = {
        math = #math bdg,
        maxCosets = 4,
        maxBacktrackNodes = 4,
        maxRewriteRules = 4,
        maxFsaStates = 4,
        maxSubgroups = 2,
        maxCompTreeDepth = 4
      }
      val lB3Uncached = GL.fromGenerators b3Gens
      val eltsOverBudget =
        case GL.groupElements tinyBdg lB3Uncached of
          E.Undetermined {partial, ...} => not (List.null partial)
        | E.Decided _ => false
      val ordOverBudget =
        case GL.groupOrder tinyBdg lB3Uncached of
          E.Undetermined _ => true
        | E.Decided _ => false
    in
      Expect.eq Int.toString ("D4-dim-4", 4, fn () => GL.dimension lD4);
      Expect.eq IntInf.toString ("D4-order-1152", z 1152, fn () => ord);
      Expect.eq Int.toString ("D4-symForms-dim-1", 1, fn () => List.length symForms);
      Expect.eq Int.toString ("D4-skewForms-dim-0", 0, fn () => List.length skewForms);
      Expect.eq Int.toString ("D4-endomorphismRing-dim-1", 1, fn () => List.length endos);
      Expect.that ("D4-isBravais-true", isBrav);
      Expect.eq IntInf.toString ("D4-bravais-order-1152", z 1152, fn () => bravOrd);
      Expect.eq IntInf.toString ("D4-bravaisDual-order-1152", z 1152, fn () => bravDualOrd);
      Expect.that ("D4-maxSubs2-dets-[4]", max2Dets = [z 4]);
      Expect.that ("D4-maxSubs3-dets-[81]", max3Dets = [z 81]);
      Expect.eq Int.toString ("D4-centered-2-count-2", 2, fn () => List.length cent2);
      Expect.that ("D4-centered-2-dets-[1,4]", cent2Dets = [z 1, z 4]);
      Expect.eq Int.toString ("D4-zClasses-2-count-1", 1, fn () => List.length zReps2);
      Expect.that ("B3-groupElements-budget-Undetermined", eltsOverBudget);
      Expect.that ("B3-groupOrder-budget-Undetermined", ordOverBudget)
    end
    handle E.Error err => Expect.fail ("testD4LatticeAndBudgets raised " ^ E.format err)

  val tests =
    Test.describe "math/rep/g-lattice-H33-P8-M2b"
      [Test.it "constructors-validation-and-functors" testConstructorsAndFunctors,
       Test.it "cubic-B3-sublattices-and-3-Bravais-classes" testCubicB3,
       Test.it "square-B2-Z-class-and-C4-skew-Bravais" testSquareB2AndC4,
       Test.it "hexagonal-S3-A2-dual-and-D12-Bravais" testHexagonalS3A2,
       Test.it "permutation-lattice-Z-S3-hom-and-maximal-sublattices" testPermutationLatticeZS3,
       Test.it "D4-root-lattice-fromLattice-and-budget-guards" testD4LatticeAndBudgets]
end

structure GLatticeTestMain =
  Main (struct val name = "math/rep/g-lattice-H33-P8-M2b" val tests = GLatticeTest.tests end)
val () = GLatticeTestMain.main ()
