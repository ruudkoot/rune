(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/padic math/linalg sparse/exact math/group *)
(* Pillar 2 Milestones P2.M4a & P2.M5a (ModAlg H99, MeatAxe H99, CharTable H100,
   GrpRep H103) comprehensive acceptance tests with GAP 4.12.1 ground-truth
   cross-checks across ordinary/Brauer character tables, Lux-Muller-Ringe
   submodule lattices, Krull-Schmidt decompositions, Schur indices, and
   general-field Maschke decompositions inside a 16 MiB fixed-heap VM. *)

structure ModCharGrpTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure E = MathError
  structure MA = ModAlg
  structure MTX = MeatAxe
  structure CT = CharTable
  structure GR = GrpRep

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)
  fun qI (n : int) : R.t = R.fromInt n

  val testBudget : MA.budget = {
    math = MathBudget.strict16MiB,
    maxAlgDim = 64,
    maxGbDegree = 16,
    maxGbPolys = 64,
    maxGbOverlaps = 128,
    maxResolutionDeg = 8,
    maxCliffordDim = 8,
    maxGroupOrder = 1000
  }

  val grpBudget : GroupBudget.t = GroupBudget.strict16MiB

  fun expectMathError (label : string, expected : E.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle E.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong kind (" ^ E.kindToString kind ^ ": " ^ msg ^ ")")

  fun sortInts (xs : int list) : int list = ListSort.sort Int.compare xs

  fun sortIntInfs (xs : IntInf.int list) : IntInf.int list = ListSort.sort IntInf.compare xs

  fun sortPairs (xs : (int * int) list) : (int * int) list =
    ListSort.sort
      (fn ((a1, b1), (a2, b2)) =>
        case Int.compare (a1, a2) of
          EQUAL => Int.compare (b1, b2)
        | c => c)
      xs

  fun matEqual (r : 'k RC.ring_ctx) (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : bool =
    Vector.length a = Vector.length b andalso
    let
      val n = Vector.length a
      fun goR i =
        if i >= n then true
        else
          let
            val ra = Vector.sub (a, i)
            val rb = Vector.sub (b, i)
            val m = Vector.length ra
          in
            m = Vector.length rb andalso
            let
              fun goC j =
                if j >= m then true
                else #equal r (Vector.sub (ra, j), Vector.sub (rb, j)) andalso goC (j + 1)
            in
              goC 0 andalso goR (i + 1)
            end
          end
    in
      goR 0
    end

  fun idMat (r : 'k RC.ring_ctx) (n : int) : 'k MatCtx.mat =
    Vector.tabulate (n, fn i =>
      Vector.tabulate (n, fn j => if i = j then #one r else #zero r))

  fun intMatRows (m : IntMat.t) : int list list =
    Vector.foldr
      (fn (row, acc) => Vector.foldr (fn (x, a) => IntInf.toInt x :: a) [] row :: acc)
      []
      (IntMat.toRows m)

  fun ffCtxPrime (p : int) : FiniteField.elt RC.finite_field_ctx =
    FiniteField.finiteFieldCtx (FiniteField.init (z p, 1))

  (* Build regular permutation generators of a finite PermGroup *)
  fun regularPermGens (g : PermGroup.t) : int * Perm.t list =
    let
      val {image, ...} = PermGroup.regularAction grpBudget g
    in
      (PermGroup.degree image, PermGroup.generators image)
    end

  (* Standard finite groups as permutation generators *)
  val s3Gens : Perm.t list = [Perm.fromCycles (3, [[1, 2]]), Perm.fromCycles (3, [[1, 2, 3]])]
  val a4Gens : Perm.t list = [Perm.fromCycles (4, [[1, 2, 3]]), Perm.fromCycles (4, [[1, 2], [3, 4]])]
  val s4Gens : Perm.t list = [Perm.fromCycles (4, [[1, 2]]), Perm.fromCycles (4, [[1, 2, 3, 4]])]
  val d4Gens : Perm.t list = [Perm.fromCycles (4, [[1, 2, 3, 4]]), Perm.fromCycles (4, [[1, 3]])]
  val q8Gens : Perm.t list = [
    Perm.fromCycles (8, [[1, 2, 3, 4], [5, 6, 7, 8]]),
    Perm.fromCycles (8, [[1, 5, 3, 7], [2, 8, 4, 6]])
  ]
  val a5Gens : Perm.t list = [Perm.fromCycles (5, [[1, 2, 3]]), Perm.fromCycles (5, [[1, 2, 3, 4, 5]])]
  val s5Gens : Perm.t list = [Perm.fromCycles (5, [[1, 2]]), Perm.fromCycles (5, [[1, 2, 3, 4, 5]])]
  (* PSL(2, 7) of order 168 on 7 points (Fano plane collineations) *)
  val psl27Gens : Perm.t list = [
    Perm.fromCycles (7, [[1, 2, 3, 4, 5, 6, 7]]),
    Perm.fromCycles (7, [[1, 2], [3, 6]])
  ]
  val a6Gens : Perm.t list = [Perm.fromCycles (6, [[1, 2, 3]]), Perm.fromCycles (6, [[2, 3, 4, 5, 6]])]

  (* SL(2, 3) of order 24 as 2x2 matrices over F_3 *)
  fun sl23GroupCtx () : FiniteField.elt MatCtx.mat RC.group_ctx * FiniteField.elt MatCtx.mat list =
    let
      val ff3 = FiniteField.init (z 3, 1)
      val ff3Ctx = FiniteField.finiteFieldCtx ff3
      val fCtx = #field ff3Ctx
      val r = #ring fCtx
      fun e n = FiniteField.ofInt (ff3, z n)
      fun m2 (a, b, c, d) : FiniteField.elt MatCtx.mat =
        Vector.fromList [Vector.fromList [e a, e b], Vector.fromList [e c, e d]]
      val idM = m2 (1, 0, 0, 1)
      fun invM m =
        case MatCtx.invOpt fCtx m of
          SOME x => x
        | NONE => idM
      fun cmpM (a, b) =
        let
          fun go (i, j) =
            if i >= 2 then EQUAL
            else if j >= 2 then go (i + 1, 0)
            else
              case #compare r (Vector.sub (Vector.sub (a, i), j), Vector.sub (Vector.sub (b, i), j)) of
                EQUAL => go (i, j + 1)
              | c => c
        in
          go (0, 0)
        end
      fun powM (m, k) =
        let
          val (base, exp) = if IntInf.< (k, z 0) then (invM m, IntInf.~ k) else (m, k)
          fun go (b, n, acc) =
            if n = z 0 then acc
            else go (MatCtx.mul r (b, b), IntInf.div (n, z 2),
                     if IntInf.mod (n, z 2) = z 1 then MatCtx.mul r (acc, b) else acc)
        in
          go (base, exp, idM)
        end
      val gCtx : FiniteField.elt MatCtx.mat RC.group_ctx = {
        name = "SL(2,3)",
        isAbelian = false,
        identity = idM,
        isIdentity = fn x => matEqual r (x, idM),
        equal = matEqual r,
        compare = cmpM,
        toString = fn _ => "mat2",
        mul = MatCtx.mul r,
        inv = invM,
        pow = powM,
        orderOpt = SOME (z 24),
        randomOpt = NONE
      }
      (* Standard generators of SL(2,3): [[1,1],[0,1]] (order 3) and [[0,-1],[1,0]] (order 4) *)
      val gens = [m2 (1, 1, 0, 1), m2 (0, 2, 1, 0)]
    in
      (gCtx, gens)
    end

  (* ---- Test 1: ModAlg (H99) ---- *)

  fun testModAlgCore () : unit =
    let
      val qCtx = RC.ratFieldCtx
      val qR = #ring qCtx
      val permS3 = MA.permutationModule (qCtx, 3, s3Gens)
      val triv = MA.trivialModule (qCtx, 2)
      (* Submodule spinning: fixed vector [1, 1, 1] -> dim 1, augmentation [1, -1, 0] -> dim 2 *)
      val vFixed = Vector.fromList [qI 1, qI 1, qI 1]
      val vAug = Vector.fromList [qI 1, qI ~1, qI 0]
      val subTriv = MA.spinVector (permS3, vFixed)
      val subStd = MA.spinVector (permS3, vAug)
      val sumSub = MA.subspaceSum (permS3, subTriv, subStd)
      val meetSub = MA.subspaceMeet (permS3, subTriv, subStd)
      val {subMod = std2, inclusion = incStd} = MA.submodule (permS3, subStd)
      val {quot = quot1, projection = proj1} = MA.quotient (permS3, subStd)
      val kerProj = MA.kernelOfHom proj1
      val imProj = MA.imageOfHom proj1
      val kerInc = MA.kernelOfHom incStd
      val imInc = MA.imageOfHom incStd
      (* Direct sum of triv and std2, check embeddings and projections *)
      val {module = dsMod, embeddings = embs, projections = projs} = MA.directSum [triv, std2]
      val e0 = List.nth (embs, 0)
      val e1 = List.nth (embs, 1)
      val p0 = List.nth (projs, 0)
      val p1 = List.nth (projs, 1)
      val comp00 = MA.composeHom (e0, p0)
      val comp01 = MA.composeHom (e0, p1)
      val comp11 = MA.composeHom (e1, p1)
      (* Hom space and endomorphism ring via SparseExactCore *)
      val homPerm = MA.homSpace testBudget (permS3, permS3)
      val homPermDs = MA.homSpace testBudget (permS3, dsMod)
      val homTrivStd = MA.homSpace testBudget (triv, std2)
      val endoPerm = MA.endomorphismRing testBudget permS3
      val regEndo = MA.regularModule (qCtx, #mulTables endoPerm)
      (* Dual, tensor, exterior, symmetric powers *)
      val dualStd = MA.dual std2
      val tensStd = MA.tensorProduct (std2, std2)
      val ext2Std = MA.exteriorPower testBudget (std2, 2)
      val sym2Std = MA.symmetricPower testBudget (std2, 2)
      val ext0Std = MA.exteriorPower testBudget (std2, 0)
      val ext3Std = MA.exteriorPower testBudget (std2, 3)
      (* Verify Sym^2(std2) + Lambda^2(std2) has dim 3 + 1 = 4 = dim(std2 (x) std2) *)
      val homSymTens = MA.homSpace testBudget (sym2Std, tensStd)
      val homExtTens = MA.homSpace testBudget (ext2Std, tensStd)
      (* Restriction to C_3 = <(123)> via word [[2]] and induction back to S_3 *)
      val resC3 = MA.restrictByWords (std2, [[2]])
      val gS3 = PermGroup.fromGens grpBudget (3, s3Gens)
      val gC3 = PermGroup.subgroup grpBudget (gS3, [Perm.fromCycles (3, [[1, 2, 3]])])
      val {transversals, ...} = PermGroup.actionOnCosets grpBudget (gS3, gC3)
      val trivC3 = MA.trivialModule (qCtx, 1)
      val indTriv =
        MA.induce testBudget (Perm.groupCtx 3) {
          subMod = trivC3,
          evalSub = fn _ => idMat qR 1,
          inSub = fn p => PermGroup.member (gC3, p),
          groupGens = s3Gens,
          cosetReps = transversals
        }
      (* Ind_{C_3}^{S_3}(1) = 1 (+) sgn, so Hom(triv, indTriv) has dim 1 and Hom(ext2Std, indTriv) has dim 1 *)
      val homTrivInd = MA.homSpace testBudget (triv, indTriv)
      val homSgnInd = MA.homSpace testBudget (ext2Std, indTriv)
      (* Basis change *)
      val pMat = Vector.fromList [Vector.fromList [qI 1, qI 2], Vector.fromList [qI 3, qI 5]]
      val std2Conj = MA.changeBasis (std2, pMat)
      val homConj = MA.homSpace testBudget (std2, std2Conj)
      (* Characteristic 2 symmetric power check (no division by k!) *)
      val ff2 = ffCtxPrime 2
      val permS3F2 = MA.permutationModule (#field ff2, 3, s3Gens)
      val sym2F2 = MA.symmetricPower testBudget (permS3F2, 2)
      val ext2F2 = MA.exteriorPower testBudget (permS3F2, 2)
      val _ = regEndo
    in
      Expect.eq Int.toString ("ModAlg-permS3-dim", 3, fn () => MA.dim permS3);
      Expect.eq Int.toString ("ModAlg-permS3-numGens", 2, fn () => MA.numGens permS3);
      Expect.that ("ModAlg-permS3-isGroup", MA.isGroupModule permS3);
      Expect.eq Int.toString ("ModAlg-subTriv-dim", 1, fn () => #dim subTriv);
      Expect.eq Int.toString ("ModAlg-subStd-dim", 2, fn () => #dim subStd);
      Expect.eq Int.toString ("ModAlg-sum-dim", 3, fn () => #dim sumSub);
      Expect.eq Int.toString ("ModAlg-meet-dim", 0, fn () => #dim meetSub);
      Expect.that ("ModAlg-isSubmodule-std", MA.isSubmodule (permS3, #basis subStd));
      Expect.that ("ModAlg-incStd-isHom", MA.isModuleHom (std2, permS3, #matrix incStd));
      Expect.that ("ModAlg-proj1-isHom", MA.isModuleHom (permS3, quot1, #matrix proj1));
      Expect.eq Int.toString ("ModAlg-kerProj-dim", 2, fn () => #dim kerProj);
      Expect.eq Int.toString ("ModAlg-imProj-dim", 1, fn () => #dim imProj);
      Expect.eq Int.toString ("ModAlg-kerInc-dim", 0, fn () => #dim kerInc);
      Expect.eq Int.toString ("ModAlg-imInc-dim", 2, fn () => #dim imInc);
      Expect.that ("ModAlg-ds-e0p0", matEqual qR (#matrix comp00, idMat qR 1));
      Expect.that ("ModAlg-ds-e1p1", matEqual qR (#matrix comp11, idMat qR 2));
      Expect.that ("ModAlg-ds-e0p1-zero",
        Vector.all (fn row => Vector.all R.isZero row) (#matrix comp01));
      Expect.eq Int.toString ("ModAlg-Hom-permS3-dim", 2, fn () => #dim homPerm);
      Expect.eq Int.toString ("ModAlg-Hom-permS3-ds-dim", 2, fn () => #dim homPermDs);
      Expect.eq Int.toString ("ModAlg-Hom-triv-std2-dim", 0, fn () => #dim homTrivStd);
      Expect.that ("ModAlg-Hom-basis-all-homs",
        List.all (fn m => MA.isModuleHom (permS3, permS3, m)) (#basis homPerm));
      Expect.eq Int.toString ("ModAlg-End-permS3-dim", 2, fn () => #dim endoPerm);
      Expect.eq Int.toString ("ModAlg-dualStd-dim", 2, fn () => MA.dim dualStd);
      Expect.eq Int.toString ("ModAlg-Hom-std-dualStd", 1, fn () => #dim (MA.homSpace testBudget (std2, dualStd)));
      Expect.eq Int.toString ("ModAlg-tensStd-dim", 4, fn () => MA.dim tensStd);
      Expect.eq Int.toString ("ModAlg-ext2Std-dim", 1, fn () => MA.dim ext2Std);
      Expect.eq Int.toString ("ModAlg-sym2Std-dim", 3, fn () => MA.dim sym2Std);
      Expect.eq Int.toString ("ModAlg-ext0Std-dim", 1, fn () => MA.dim ext0Std);
      Expect.eq Int.toString ("ModAlg-ext3Std-dim", 0, fn () => MA.dim ext3Std);
      Expect.eq Int.toString ("ModAlg-Hom-sym2-tens", 2, fn () => #dim homSymTens);
      Expect.eq Int.toString ("ModAlg-Hom-ext2-tens", 1, fn () => #dim homExtTens);
      Expect.eq Int.toString ("ModAlg-resC3-numGens", 1, fn () => MA.numGens resC3);
      Expect.eq Int.toString ("ModAlg-indTriv-dim", 2, fn () => MA.dim indTriv);
      Expect.eq Int.toString ("ModAlg-Hom-triv-indTriv", 1, fn () => #dim homTrivInd);
      Expect.eq Int.toString ("ModAlg-Hom-sgn-indTriv", 1, fn () => #dim homSgnInd);
      Expect.eq Int.toString ("ModAlg-Hom-std2-conj", 1, fn () => #dim homConj);
      Expect.eq Int.toString ("ModAlg-sym2F2-dim", 6, fn () => MA.dim sym2F2);
      Expect.eq Int.toString ("ModAlg-ext2F2-dim", 3, fn () => MA.dim ext2F2);
      expectMathError ("ModAlg-singular-group-gen", E.Singular, fn () =>
        MA.fromGroupActionMatrices (qCtx, 2, [
          Vector.fromList [Vector.fromList [qI 1, qI 0], Vector.fromList [qI 0, qI 0]]
        ]));
      expectMathError ("ModAlg-bad-word-0", E.Domain, fn () =>
        MA.restrictByWords (std2, [[0]]))
    end

  (* ---- Test 2: MeatAxe (H99) vs live GAP 4.12.1 MTX ---- *)

  fun verifyHasseLattice (fCtx : 'k RC.field_ctx) (nodes : 'k MTX.lattice_node vector) : bool =
    let
      val n = Vector.length nodes
    in
      n >= 1 andalso
      #dim (Vector.sub (nodes, 0)) = 0 andalso
      let
        fun chkNode i =
          if i >= n then true
          else
            let val nd = Vector.sub (nodes, i) in
              #id nd = i andalso
              List.all (fn p => p > i andalso #dim (Vector.sub (nodes, p)) > #dim nd) (#parents nd) andalso
              List.all (fn c => c < i andalso #dim (Vector.sub (nodes, c)) < #dim nd) (#children nd) andalso
              List.all (fn p => List.exists (fn x => x = i) (#children (Vector.sub (nodes, p)))) (#parents nd) andalso
              chkNode (i + 1)
            end
        val _ = fCtx
      in
        chkNode 0
      end
    end

  fun testMeatAxeVsGap () : unit =
    let
      val rng0 = Random.fromSeed 0w20261230
      val ff2 = ffCtxPrime 2
      val ff3 = ffCtxPrime 3
      val ff5 = ffCtxPrime 5
      val gS3 = PermGroup.fromGens grpBudget (3, s3Gens)
      val (s3RegDeg, s3RegGens) = regularPermGens gS3

      fun checkCase (label : string,
                     ffCtx : FiniteField.elt RC.finite_field_ctx,
                     deg : int,
                     gens : Perm.t list,
                     expFactors : (int * int) list,
                     expAbsFlags : (int * bool) list,
                     expIndDims : int list,
                     expNumSubs : int,
                     expNumMin : int,
                     expNumMax : int,
                     expSubDims : int list,
                     rng : Random.gen) : Random.gen =
        let
          val fCtx = #field ffCtx
          val r = #ring fCtx
          val m = MA.permutationModule (fCtx, deg, gens)
          val (cfs, g1) = MTX.compositionFactors testBudget ffCtx (rng, m)
          val cfPairs = sortPairs (List.map (fn cf => (MA.dim (#module cf), #mult cf)) cfs)
          fun getAbs ([], acc, gr) = (acc, gr)
            | getAbs (cf :: rest, acc, gr) =
                let val ({isAbsIrred, ...}, gr') = MTX.isAbsolutelyIrreducible testBudget ffCtx (gr, #module cf) in
                  getAbs (rest, (MA.dim (#module cf), isAbsIrred) :: acc, gr')
                end
          val (absList, g2) = getAbs (cfs, [], g1)
          val absSorted =
            ListSort.sort
              (fn ((d1, b1), (d2, b2)) =>
                case Int.compare (d1, d2) of
                  EQUAL => if b1 = b2 then EQUAL else if b1 then GREATER else LESS
                | c => c)
              absList
          val expAbsSorted =
            ListSort.sort
              (fn ((d1, b1), (d2, b2)) =>
                case Int.compare (d1, d2) of
                  EQUAL => if b1 = b2 then EQUAL else if b1 then GREATER else LESS
                | c => c)
              expAbsFlags
          val (dec, g3) = MTX.indecomposableSummands testBudget ffCtx (g2, m)
          val indDims = sortInts (List.map MA.dim (#summands dec))
          val idems = #idempotents dec
          val idemsOk =
            List.all (fn e => MA.isModuleHom (m, m, e) andalso matEqual r (MatCtx.mul r (e, e), e)) idems
            andalso
            matEqual r
              (List.foldl (fn (e, acc) => MatCtx.add r (acc, e))
                (Vector.tabulate (deg, fn _ => Vector.tabulate (deg, fn _ => #zero r)))
                idems,
               idMat r deg)
          val (latDec, g4) = MTX.submoduleLattice testBudget ffCtx (g3, m)
          val (numSubs, numMin, numMax, subDims, hasseOk) =
            case latDec of
              E.Decided nodes =>
                let
                  val ns = Vector.length nodes
                  val mins = Vector.foldl (fn (nd, c) => if #isMinimal nd then c + 1 else c) 0 nodes
                  val maxs = Vector.foldl (fn (nd, c) => if #isMaximal nd then c + 1 else c) 0 nodes
                  val dims = sortInts (Vector.foldr (fn (nd, acc) => #dim nd :: acc) [] nodes)
                in
                  (ns, mins, maxs, dims, verifyHasseLattice fCtx nodes)
                end
            | E.Undetermined _ => (~1, ~1, ~1, [], false)
          val (minSubs, g5) = MTX.minimalSubmodules testBudget ffCtx (g4, m)
          val (maxSubs, g6) = MTX.maximalSubmodules testBudget ffCtx (g5, m)
          val (socSub, g7) = MTX.socle testBudget ffCtx (g6, m)
          val (radSub, g8) = MTX.jacobsonRadical testBudget ffCtx (g7, m)
          val (socSer, g9) = MTX.socleSeries testBudget ffCtx (g8, m)
          val (radSer, g10) = MTX.radicalSeries testBudget ffCtx (g9, m)
          val (isSemi, g11) = MTX.isSemisimple testBudget ffCtx (g10, m)
          val _ = (socSub, radSub, socSer, radSer, isSemi)
        in
          Expect.that (label ^ "-factors", cfPairs = sortPairs expFactors);
          Expect.that (label ^ "-absIrred", absSorted = expAbsSorted);
          Expect.that (label ^ "-indDims", indDims = sortInts expIndDims);
          Expect.that (label ^ "-idempotents-valid", idemsOk);
          Expect.eq Int.toString (label ^ "-#submods", expNumSubs, fn () => numSubs);
          Expect.eq Int.toString (label ^ "-#min-lattice", expNumMin, fn () => numMin);
          Expect.eq Int.toString (label ^ "-#max-lattice", expNumMax, fn () => numMax);
          Expect.eq Int.toString (label ^ "-#minSubmodules", expNumMin, fn () => List.length minSubs);
          Expect.eq Int.toString (label ^ "-#maxSubmodules", expNumMax, fn () => List.length maxSubs);
          Expect.that (label ^ "-subDims", subDims = sortInts expSubDims);
          Expect.that (label ^ "-hasse-valid", hasseOk);
          g11
        end

      (* GAP 4.12.1 exact ground-truth values *)
      val rng1 = checkCase ("S3_reg_F2", ff2, s3RegDeg, s3RegGens,
        [(1, 2), (2, 2)], [(1, true), (2, true)], [2, 2, 2],
        15, 4, 4, [0, 1, 2, 2, 2, 2, 3, 3, 3, 4, 4, 4, 4, 5, 6], rng0)
      val rng2 = checkCase ("S3_reg_F3", ff3, s3RegDeg, s3RegGens,
        [(1, 3), (1, 3)], [(1, true), (1, true)], [3, 3],
        28, 2, 2, [0, 1, 1, 2, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 5, 5, 6], rng1)
      val rng3 = checkCase ("S3_reg_F5", ff5, s3RegDeg, s3RegGens,
        [(1, 1), (1, 1), (2, 2)], [(1, true), (1, true), (2, true)], [1, 1, 2, 2],
        32, 8, 8, [0, 1, 1, 2, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 5, 5, 6], rng2)
      val rng4 = checkCase ("S3_perm_F2", ff2, 3, s3Gens,
        [(1, 1), (2, 1)], [(1, true), (2, true)], [1, 2],
        4, 2, 2, [0, 1, 2, 3], rng3)
      val rng5 = checkCase ("S3_perm_F3", ff3, 3, s3Gens,
        [(1, 2), (1, 1)], [(1, true), (1, true)], [3],
        4, 1, 1, [0, 1, 2, 3], rng4)
      val rng6 = checkCase ("S3_perm_F5", ff5, 3, s3Gens,
        [(1, 1), (2, 1)], [(1, true), (2, true)], [1, 2],
        4, 2, 2, [0, 1, 2, 3], rng5)
      val rng7 = checkCase ("A4_perm_F2", ff2, 4, a4Gens,
        [(1, 2), (2, 1)], [(1, true), (2, false)], [4],
        4, 1, 1, [0, 1, 3, 4], rng6)
      val rng8 = checkCase ("A4_perm_F3", ff3, 4, a4Gens,
        [(1, 1), (3, 1)], [(1, true), (3, true)], [1, 3],
        4, 2, 2, [0, 1, 3, 4], rng7)
      val rng9 = checkCase ("S4_perm_F2", ff2, 4, s4Gens,
        [(1, 2), (2, 1)], [(1, true), (2, true)], [4],
        4, 1, 1, [0, 1, 3, 4], rng8)
      val rng10 = checkCase ("S4_perm_F3", ff3, 4, s4Gens,
        [(1, 1), (3, 1)], [(1, true), (3, true)], [1, 3],
        4, 2, 2, [0, 1, 3, 4], rng9)

      (* Test isomorphism witnesses, semisimplicity, Loewy series, and splittingDeg = 2 *)
      val mA4F2 = MA.permutationModule (#field ff2, 4, a4Gens)
      val (constsA4F2, rng11) = MTX.constituents testBudget ff2 (rng10, mA4F2)
      val dim2A4 = List.hd (List.filter (fn c => MA.dim c = 2) constsA4F2)
      val (absInfo, rng12) = MTX.isAbsolutelyIrreducible testBudget ff2 (rng11, dim2A4)
      val (isSemiS3F5, rng13) = MTX.isSemisimple testBudget ff5 (rng12, MA.permutationModule (#field ff5, 3, s3Gens))
      val (isSemiS3F3, rng14) = MTX.isSemisimple testBudget ff3 (rng13, MA.permutationModule (#field ff3, 3, s3Gens))
      val (isIndS3F3, rng15) = MTX.isIndecomposable testBudget ff3 (rng14, MA.permutationModule (#field ff3, 3, s3Gens))
      val (isIndS3F5, rng16) = MTX.isIndecomposable testBudget ff5 (rng15, MA.permutationModule (#field ff5, 3, s3Gens))
      (* Isomorphism of conjugated reducible S3_reg_F2 *)
      val regS3F2 = MA.permutationModule (#field ff2, s3RegDeg, s3RegGens)
      val f2One = #one (#ring (#field ff2))
      val f2Zero = #zero (#ring (#field ff2))
      val conjP =
        Vector.tabulate (6, fn i =>
          Vector.tabulate (6, fn j =>
            if i = j orelse (i = 0 andalso j = 1) orelse (i = 2 andalso j = 5) then f2One else f2Zero))
      val regS3F2Conj = MA.changeBasis (regS3F2, conjP)
      val (isoOpt, rng17) = MTX.isIsomorphic testBudget ff2 (rng16, regS3F2, regS3F2Conj)
      val isoValid =
        case isoOpt of
          SOME p =>
            MA.isModuleHom (regS3F2, regS3F2Conj, p) andalso
            Option.isSome (MatCtx.invOpt (#field ff2) p)
        | NONE => false
      (* Non-isomorphic modules of same dim 3 over F_3: S3_perm_F3 (uniserial) vs 1 (+) 1 (+) sgn *)
      val s3PermF3 = MA.permutationModule (#field ff3, 3, s3Gens)
      val (csF3, rng18) = MTX.constituents testBudget ff3 (rng17, s3PermF3)
      val trivF3 = MA.trivialModule (#field ff3, 2)
      val sgnF3 = List.hd (List.filter (fn c => #dim (MA.homSpace testBudget (trivF3, c)) = 0) csF3)
      val {module = semi3F3, ...} = MA.directSum [trivF3, trivF3, sgnF3]
      (* Verify compositionSeries block-lower-triangular form and Loewy series on S3_perm_F3 *)
      val (csS3F3, rng19) = MTX.compositionSeries testBudget ff3 (rng18, s3PermF3)
      val csSubDims = List.map #dim (#subspaces csS3F3)
      val (socSerS3F3, rng20) = MTX.socleSeries testBudget ff3 (rng19, s3PermF3)
      val (radSerS3F3, rng21) = MTX.radicalSeries testBudget ff3 (rng20, s3PermF3)
      val (noIsoOpt, _) = MTX.isIsomorphic testBudget ff3 (rng21, s3PermF3, semi3F3)
    in
      Expect.that ("A4_F2-dim2-not-absIrred", not (#isAbsIrred absInfo));
      Expect.eq Int.toString ("A4_F2-dim2-splittingDeg", 2, fn () => #splittingDeg absInfo);
      Expect.that ("A4_F2-dim2-endoGenOpt-SOME", Option.isSome (#endoGenOpt absInfo));
      Expect.that ("S3_perm_F5-isSemisimple", isSemiS3F5);
      Expect.that ("S3_perm_F3-not-isSemisimple", not isSemiS3F3);
      Expect.that ("S3_perm_F3-isIndecomposable", isIndS3F3);
      Expect.that ("S3_perm_F5-not-isIndecomposable", not isIndS3F5);
      Expect.that ("S3_perm_F3-compSeries-subDims-[0,1,2,3]", csSubDims = [0, 1, 2, 3]);
      Expect.that ("S3_perm_F3-socleSeries-dims-[0,1,2,3]", List.map #dim (#subspaces socSerS3F3) = [0, 1, 2, 3]);
      Expect.that ("S3_perm_F3-radicalSeries-dims-[3,2,1,0]", List.map #dim (#subspaces radSerS3F3) = [3, 2, 1, 0]);
      Expect.that ("S3_reg_F2-isIsomorphic-witness", isoValid);
      Expect.that ("S3_perm_F3-vs-semi3-not-isomorphic", not (Option.isSome noIsoOpt))
    end

  (* ---- Test 3: Cyclotomic arithmetic & AlgClosure lift ---- *)

  fun testCyclotomicArithmetic () : unit =
    let
      val z3 = CT.cycRootOfUnity (3, 1)
      val z3sq = CT.cycRootOfUnity (3, 2)
      val z6 = CT.cycRootOfUnity (6, 1)
      val z5 = CT.cycRootOfUnity (5, 1)
      val z5_2 = CT.cycRootOfUnity (5, 2)
      val z5_3 = CT.cycRootOfUnity (5, 3)
      val z5_4 = CT.cycRootOfUnity (5, 4)
      (* Golden ratio conjugate: alpha = -z5 - z5^4 = (1 + sqrt(5))/2? Wait: z5 + z5^4 = (-1 + sqrt(5))/2,
         so alpha = -z5 - z5^4 = (1 - sqrt(5))/2, beta = -z5^2 - z5^3 = (1 + sqrt(5))/2.
         alpha + beta = 1, alpha * beta = -1! *)
      val alpha = CT.cycNeg (CT.cycAdd (z5, z5_4))
      val beta = CT.cycNeg (CT.cycAdd (z5_2, z5_3))
      val sum5 = CT.cycAdd (CT.cycAdd (z5, z5_2), CT.cycAdd (z5_3, z5_4))
      (* Gauss sum b7 = z7 + z7^2 + z7^4 = (-1 + sqrt(-7))/2: b7 + conj(b7) = -1, b7 * conj(b7) = 2! *)
      val z7 = CT.cycRootOfUnity (7, 1)
      val b7 = CT.cycAdd (CT.cycAdd (z7, CT.cycRootOfUnity (7, 2)), CT.cycRootOfUnity (7, 4))
      val b7Conj = CT.cycConj b7
      (* AlgClosure lift + exact minimal polynomial check *)
      val ac0 = AlgClosure.init (MathBudget.strict16MiB, RC.ratFieldCtx)
      val (ac1, alphaAc) = CT.cycToAlgClosure (ac0, alpha)
      val (ac2, mpAlpha) = AlgClosure.minPoly (ac1, alphaAc)
      (* alpha satisfies x^2 - x - 1 = 0 => ascending [-1, -1, 1] *)
      val (ac3, b7Ac) = CT.cycToAlgClosure (ac2, b7)
      val (_, mpB7) = AlgClosure.minPoly (ac3, b7Ac)
      (* b7 satisfies x^2 + x + 2 = 0 => ascending [2, 1, 1] *)
    in
      Expect.eq Int.toString ("cyc-z6-minimized-conductor-3", 3, fn () => #conductor z6);
      Expect.that ("cyc-z6-eq-neg-z3sq", CT.cycEqual (z6, CT.cycNeg z3sq));
      Expect.that ("cyc-1+z3+z3^2=0", CT.cycEqual (CT.cycAdd (CT.cycOne, CT.cycAdd (z3, z3sq)), CT.cycZero));
      Expect.that ("cyc-sum5=-1", CT.cycToRatOpt sum5 = SOME (qI ~1));
      Expect.that ("cyc-alpha+beta=1", CT.cycToRatOpt (CT.cycAdd (alpha, beta)) = SOME (qI 1));
      Expect.that ("cyc-alpha*beta=-1", CT.cycToRatOpt (CT.cycMul (alpha, beta)) = SOME (qI ~1));
      Expect.that ("cyc-alpha-real", CT.cycEqual (CT.cycConj alpha, alpha));
      Expect.that ("cyc-galois-alpha=beta", CT.cycEqual (CT.cycGalois (alpha, 2), beta));
      Expect.that ("cyc-b7+conj=-1", CT.cycToRatOpt (CT.cycAdd (b7, b7Conj)) = SOME (qI ~1));
      Expect.that ("cyc-b7*conj=2", CT.cycToRatOpt (CT.cycMul (b7, b7Conj)) = SOME (qI 2));
      Expect.that ("cyc-AlgClosure-minPoly-alpha", mpAlpha = Vector.fromList [qI ~1, qI ~1, qI 1]);
      Expect.that ("cyc-AlgClosure-minPoly-b7", mpB7 = Vector.fromList [qI 2, qI 1, qI 1]);
      expectMathError ("cyc-bad-galois", E.Domain, fn () => CT.cycGalois (z3, 3))
    end

  (* ---- Test 4: Dixon-Schneider Ordinary Character Tables vs live GAP 4.12.1 (all 10 groups!) ---- *)

  fun tableSummary (tbl : 'g CT.t) =
    let
      val ccs = CT.classes tbl
      val irrs = CT.irreducibles tbl
      val cords = sortInts (Vector.foldr (fn (c, a) => IntInf.toInt (#elemOrder c) :: a) [] ccs)
      val csizes = sortInts (Vector.foldr (fn (c, a) => IntInf.toInt (#classSize c) :: a) [] ccs)
      val degs =
        sortInts (Vector.foldr (fn (chi, a) => IntInf.toInt (R.num (CT.degree chi)) :: a) [] irrs)
      val fsList =
        sortInts (Vector.foldr (fn (chi, a) => CT.frobeniusSchurIndicator (tbl, chi) :: a) [] irrs)
    in
      (IntInf.toInt (CT.groupOrder tbl), CT.numClasses tbl, cords, csizes, degs, fsList)
    end

  fun testDixonSchneiderVsGap () : unit =
    let
      fun verifyGroup (name : string, tbl : 'g CT.t,
                       expOrd : int, expNumCC : int,
                       expCords : int list, expCsizes : int list,
                       expDegs : int list, expFS : int list) : unit =
        let
          val (ord, ncc, cords, csizes, degs, fs) = tableSummary tbl
        in
          Expect.that (name ^ "-orthogonality", CT.verifyOrthogonality tbl);
          Expect.eq Int.toString (name ^ "-order", expOrd, fn () => ord);
          Expect.eq Int.toString (name ^ "-#cc", expNumCC, fn () => ncc);
          Expect.that (name ^ "-classOrders", cords = sortInts expCords);
          Expect.that (name ^ "-classSizes", csizes = sortInts expCsizes);
          Expect.that (name ^ "-degrees", degs = sortInts expDegs);
          Expect.that (name ^ "-FS-indicators", fs = sortInts expFS)
        end

      val tblS3 = CT.fromPermGroupGens testBudget s3Gens
      val tblD4 = CT.fromPermGroupGens testBudget d4Gens
      val tblQ8 = CT.fromPermGroupGens testBudget q8Gens
      val tblA4 = CT.fromPermGroupGens testBudget a4Gens
      val tblS4 = CT.fromPermGroupGens testBudget s4Gens
      val (slCtx, slGens) = sl23GroupCtx ()
      val tblSL23 = CT.dixonSchneider testBudget (slCtx, slGens)
      val tblA5 = CT.fromPermGroupGens testBudget a5Gens
      val tblS5 = CT.fromPermGroupGens testBudget s5Gens
      val tblPSL27 = CT.fromPermGroupGens testBudget psl27Gens
      val tblA6 = CT.fromPermGroupGens testBudget a6Gens

      (* Also test CharTable.fromClasses directly on hand-constructed S_3 class multiplication matrices! *)
      val s3Classes : Perm.t CT.class_info vector = Vector.fromList [
        {index = 0, rep = Perm.identity 3, elemOrder = z 1, classSize = z 1,
         centralizerOrder = z 6, powerMap = [(1, 0)]},
        {index = 1, rep = Perm.fromCycles (3, [[1, 2]]), elemOrder = z 2, classSize = z 3,
         centralizerOrder = z 2, powerMap = [(1, 1)]},
        {index = 2, rep = Perm.fromCycles (3, [[1, 2, 3]]), elemOrder = z 3, classSize = z 2,
         centralizerOrder = z 3, powerMap = [(1, 2), (2, 2)]}
      ]
      fun im rows = Vector.fromList (List.map (fn r => Vector.fromList (List.map z r)) rows)
      val s3MulMats = Vector.fromList [
        im [[1, 0, 0], [0, 1, 0], [0, 0, 1]],
        im [[0, 1, 0], [3, 0, 3], [0, 2, 0]],
        im [[0, 0, 1], [0, 2, 0], [2, 0, 1]]
      ]
      val tblS3FromClasses = CT.fromClasses testBudget (Perm.groupCtx 3, s3Classes, s3MulMats)
      (* Also verify Dixon-Schneider on PcGroup.groupCtx (D_4 and Q_8)! *)
      val pcD4 = PcGroup.dihedral 4
      val tblPcD4 = CT.dixonSchneider testBudget (PcGroup.groupCtx pcD4, PcGroup.pcGens pcD4)
      val pcQ8 = PcGroup.extraspecial (z 2, 1, ~1)
      val tblPcQ8 = CT.dixonSchneider testBudget (PcGroup.groupCtx pcQ8, PcGroup.pcGens pcQ8)

      (* Exact irrational character value checks vs GAP 4.12.1! *)
      val z5 = CT.cycRootOfUnity (5, 1)
      val z5_4 = CT.cycRootOfUnity (5, 4)
      val a5Irrat = CT.cycNeg (CT.cycAdd (z5, z5_4))
      val a5HasIrrat =
        Vector.exists
          (fn chi =>
            CT.degree chi = qI 3 andalso
            Vector.exists (fn v => CT.cycEqual (v, a5Irrat)) (CT.values chi))
          (CT.irreducibles tblA5)
      val z7 = CT.cycRootOfUnity (7, 1)
      val b7 = CT.cycAdd (CT.cycAdd (z7, CT.cycRootOfUnity (7, 2)), CT.cycRootOfUnity (7, 4))
      val pslHasIrrat =
        Vector.exists
          (fn chi =>
            CT.degree chi = qI 3 andalso
            Vector.exists (fn v => CT.cycEqual (v, b7)) (CT.values chi))
          (CT.irreducibles tblPSL27)
      val a6HasIrrat =
        Vector.exists
          (fn chi =>
            CT.degree chi = qI 8 andalso
            Vector.exists (fn v => CT.cycEqual (v, a5Irrat)) (CT.values chi))
          (CT.irreducibles tblA6)

      (* Schur indices: D_4 (all 1), Q_8 (2D has m_Q = 2, realIndex = 2, local = [(2, 2)]),
         SL(2, 3) (rational 2D has m_Q = 2, complex 2D have m_Q = 1!), A_5 (all 1) *)
      val q8Irrs = CT.irreducibles tblQ8
      val q8Dim2Idx =
        let
          fun find i = if CT.degree (Vector.sub (q8Irrs, i)) = qI 2 then i else find (i + 1)
        in
          find 0
        end
      val q8Schur = CT.schurIndex testBudget (tblQ8, q8Dim2Idx)
      val d4Irrs = CT.irreducibles tblD4
      val d4Dim2Idx =
        let
          fun find i = if CT.degree (Vector.sub (d4Irrs, i)) = qI 2 then i else find (i + 1)
        in
          find 0
        end
      val d4Schur = CT.schurIndex testBudget (tblD4, d4Dim2Idx)
      val slIrrs = CT.irreducibles tblSL23
      val slSchurs =
        sortPairs
          (List.tabulate (Vector.length slIrrs, fn i =>
            (IntInf.toInt (R.num (CT.degree (Vector.sub (slIrrs, i)))),
             #index (CT.schurIndex testBudget (tblSL23, i)))))
      val a5Schurs =
        List.tabulate (Vector.length (CT.irreducibles tblA5), fn i =>
          #index (CT.schurIndex testBudget (tblA5, i)))
      (* Also test C_7 :| C_9 (order 63, faithful 3D characters have Schur index 3 at p = 7!) *)
      val c7c9Gens : Perm.t list = [
        Perm.fromCycles (16, [[10, 11, 13, 16, 14, 15, 12]]),
        Perm.fromCycles (16, [[1, 2, 4, 6, 8, 9, 7, 5, 3], [11, 13, 14], [12, 15, 16]])
      ]
      val tblC7C9 = CT.fromPermGroupGens testBudget c7c9Gens
      val c7c9Irrs = CT.irreducibles tblC7C9
      val c7c9Schurs =
        sortPairs
          (List.tabulate (Vector.length c7c9Irrs, fn i =>
            (IntInf.toInt (R.num (CT.degree (Vector.sub (c7c9Irrs, i)))),
             #index (CT.schurIndex testBudget (tblC7C9, i)))))
      val c7c9Local7Ok =
        List.exists
          (fn i => #localIndices (CT.schurIndex testBudget (tblC7C9, i)) = [(z 7, 3)])
          (List.tabulate (Vector.length c7c9Irrs, fn i => i))
      val q8RatTbl = CT.rationalCharacterTable testBudget tblQ8
      val a5RatTbl = CT.rationalCharacterTable testBudget tblA5
      val q8RatDegs = sortInts (Vector.foldr (fn (r, a) => IntInf.toInt (Vector.sub (r, 0)) :: a) [] (#irreducibles q8RatTbl))
      val a5RatDegs = sortInts (Vector.foldr (fn (r, a) => IntInf.toInt (Vector.sub (r, 0)) :: a) [] (#irreducibles a5RatTbl))
    in
      verifyGroup ("S3", tblS3, 6, 3, [1, 2, 3], [1, 3, 2], [1, 1, 2], [1, 1, 1]);
      verifyGroup ("S3-fromClasses", tblS3FromClasses, 6, 3, [1, 2, 3], [1, 3, 2], [1, 1, 2], [1, 1, 1]);
      verifyGroup ("D4", tblD4, 8, 5, [1, 2, 2, 2, 4], [1, 1, 2, 2, 2], [1, 1, 1, 1, 2], [1, 1, 1, 1, 1]);
      verifyGroup ("Q8", tblQ8, 8, 5, [1, 2, 4, 4, 4], [1, 1, 2, 2, 2], [1, 1, 1, 1, 2], [1, 1, 1, 1, ~1]);
      verifyGroup ("PcD4", tblPcD4, 8, 5, [1, 2, 2, 2, 4], [1, 1, 2, 2, 2], [1, 1, 1, 1, 2], [1, 1, 1, 1, 1]);
      verifyGroup ("PcQ8", tblPcQ8, 8, 5, [1, 2, 4, 4, 4], [1, 1, 2, 2, 2], [1, 1, 1, 1, 2], [1, 1, 1, 1, ~1]);
      verifyGroup ("A4", tblA4, 12, 4, [1, 2, 3, 3], [1, 3, 4, 4], [1, 1, 1, 3], [1, 0, 0, 1]);
      verifyGroup ("S4", tblS4, 24, 5, [1, 2, 2, 3, 4], [1, 3, 6, 6, 8], [1, 1, 2, 3, 3], [1, 1, 1, 1, 1]);
      verifyGroup ("SL23", tblSL23, 24, 7, [1, 2, 3, 3, 4, 6, 6], [1, 1, 4, 4, 4, 4, 6],
        [1, 1, 1, 2, 2, 2, 3], [1, 0, 0, ~1, 0, 0, 1]);
      verifyGroup ("A5", tblA5, 60, 5, [1, 2, 3, 5, 5], [1, 12, 12, 15, 20], [1, 3, 3, 4, 5], [1, 1, 1, 1, 1]);
      verifyGroup ("S5", tblS5, 120, 7, [1, 2, 2, 3, 4, 5, 6], [1, 10, 15, 20, 20, 24, 30],
        [1, 1, 4, 4, 5, 5, 6], [1, 1, 1, 1, 1, 1, 1]);
      verifyGroup ("PSL27", tblPSL27, 168, 6, [1, 2, 3, 4, 7, 7], [1, 21, 24, 24, 42, 56],
        [1, 3, 3, 6, 7, 8], [1, 0, 0, 1, 1, 1]);
      verifyGroup ("A6", tblA6, 360, 7, [1, 2, 3, 3, 4, 5, 5], [1, 40, 40, 45, 72, 72, 90],
        [1, 5, 5, 8, 8, 9, 10], [1, 1, 1, 1, 1, 1, 1]);
      Expect.that ("A5-exact-irrational-value", a5HasIrrat);
      Expect.that ("PSL27-exact-irrational-value", pslHasIrrat);
      Expect.that ("A6-exact-irrational-value", a6HasIrrat);
      Expect.eq Int.toString ("Q8-schurIndex-2", 2, fn () => #index q8Schur);
      Expect.eq Int.toString ("Q8-realIndex-2", 2, fn () => #realIndex q8Schur);
      Expect.that ("Q8-localIndices-[(2,2)]", #localIndices q8Schur = [(z 2, 2)]);
      Expect.eq Int.toString ("D4-schurIndex-1", 1, fn () => #index d4Schur);
      Expect.eq Int.toString ("D4-realIndex-1", 1, fn () => #realIndex d4Schur);
      Expect.that ("D4-localIndices-[]", #localIndices d4Schur = []);
      Expect.that ("SL23-schurIndices", slSchurs = sortPairs [(1,1),(1,1),(1,1),(2,2),(2,1),(2,1),(3,1)]);
      Expect.that ("C7C9-orthogonality", CT.verifyOrthogonality tblC7C9);
      Expect.that ("C7C9-schurIndices-four-3s",
        c7c9Schurs = sortPairs [
          (1,1),(1,1),(1,1),(1,1),(1,1),(1,1),(1,1),(1,1),(1,1),
          (3,1),(3,1),(3,3),(3,3),(3,3),(3,3)
        ]);
      Expect.that ("C7C9-localIndex-[(7,3)]", c7c9Local7Ok);
      Expect.that ("A5-schurIndices-all-1", a5Schurs = [1, 1, 1, 1, 1]);
      Expect.that ("Q8-rationalTable-degs", q8RatDegs = [1, 1, 1, 1, 4]);
      Expect.that ("A5-rationalTable-degs", a5RatDegs = [1, 4, 5, 6])
    end

  (* ---- Test 5: Character Ring Operations (Frobenius reciprocity, symmetrization, det, kernel, center) ---- *)

  fun testCharacterRingOps () : unit =
    let
      val tblA4 = CT.fromPermGroupGens testBudget a4Gens
      val tblS4 = CT.fromPermGroupGens testBudget s4Gens
      val tblA5 = CT.fromPermGroupGens testBudget a5Gens
      val tblS3 = CT.fromPermGroupGens testBudget s3Gens
      val irrsA5 = CT.irreducibles tblA5
      (* Pick a 3D irreducible of A_5: chi_3 (x) chi_3 = 1 + 3 + 5,
         Sym^2(chi_3) = 1 + 5 (dim 6), Lambda^2(chi_3) = 3 (dim 3), det(chi_3) = 1! *)
      val chi3 = Vector.sub (irrsA5, 1)
      val sym2 = CT.symmetricSquare (tblA5, chi3)
      val alt2 = CT.alternatingSquare (tblA5, chi3)
      val sym2ViaPart = CT.symmetrization (tblA5, chi3, [2])
      val alt2ViaPart = CT.symmetrization (tblA5, chi3, [1, 1])
      val sym3 = CT.symmetrization (tblA5, chi3, [3])
      val hook21 = CT.symmetrization (tblA5, chi3, [2, 1])
      val alt3 = CT.symmetrization (tblA5, chi3, [1, 1, 1])
      val det3 = CT.determinant (tblA5, chi3)
      (* Verify chi3^3 = Sym^3(chi3) + 2*S_{[2,1]}(chi3) + Lambda^3(chi3) *)
      val cube3 = CT.tensorProduct (CT.tensorProduct (chi3, chi3), chi3)
      val plethSum =
        CT.charAdd (sym3, CT.charAdd (CT.charScale (qI 2, hook21), alt3))
      (* Permutation character of A_5 on 5 points = 1 + 4 *)
      val perm5 = CT.permCharacter (tblA5, fn p =>
        let
          fun cnt (i, c) = if i > 5 then c else cnt (i + 1, if Perm.apply (p, i) = i then c + 1 else c)
        in
          cnt (1, 0)
        end)
      val perm5Decomp = CT.decompose (tblA5, perm5)
      (* Frobenius reciprocity: A_4 <= S_4 *)
      val irrsA4 = CT.irreducibles tblA4
      val irrsS4 = CT.irreducibles tblS4
      val frobOk =
        let
          fun chkA i =
            if i >= Vector.length irrsA4 then true
            else
              let
                val chi = Vector.sub (irrsA4, i)
                val indChi = CT.induction (tblA4, tblS4, fn x => x, chi)
                fun chkS j =
                  if j >= Vector.length irrsS4 then true
                  else
                    let
                      val psi = Vector.sub (irrsS4, j)
                      val resPsi = CT.restriction (tblS4, tblA4, fn x => x, psi)
                      val lhs = CT.innerProduct (tblS4, indChi, psi)
                      val rhs = CT.innerProduct (tblA4, chi, resPsi)
                    in
                      CT.cycEqual (lhs, rhs) andalso chkS (j + 1)
                    end
              in
                chkS 0 andalso chkA (i + 1)
              end
        in
          chkA 0
        end
      (* Inflation S_4 -> S_3 via quotient by V_4 *)
      val gS4 = PermGroup.fromGens grpBudget (4, s4Gens)
      val gV4 = PermGroup.subgroup grpBudget (gS4, [
        Perm.fromCycles (4, [[1, 2], [3, 4]]),
        Perm.fromCycles (4, [[1, 3], [2, 4]])
      ])
      val {quot = gQuot, hom = qHom} = PermGroup.quotient grpBudget (gS4, gV4)
      val tblQuot = CT.fromPermGroupGens testBudget (PermGroup.generators gQuot)
      val dim2Q =
        Vector.sub (CT.irreducibles tblQuot,
          let
            val qs = CT.irreducibles tblQuot
            fun f i = if CT.degree (Vector.sub (qs, i)) = qI 2 then i else f (i + 1)
          in
            f 0
          end)
      val inf2 = CT.inflation (tblQuot, tblS4, fn p => MathMap.applyHom (qHom, p), dim2Q)
      (* Kernel of inflated 2D char on S_4 has order 4 (class 0 of size 1 + class of double transpositions of size 3) *)
      val kerInf = CT.kernel (tblS4, inf2)
      val kerOrd =
        List.foldl (fn (ci, acc) => IntInf.+ (acc, #classSize (Vector.sub (CT.classes tblS4, ci)))) (z 0) kerInf
      (* Center of Q_8 2D faithful char has order 2 ({1, -1}) *)
      val tblQ8 = CT.fromPermGroupGens testBudget q8Gens
      val q8Irrs = CT.irreducibles tblQ8
      val q8Chi2 = Vector.sub (q8Irrs, Vector.length q8Irrs - 1)
      val cenQ8 = CT.center (tblQ8, q8Chi2)
      val cenQ8Ord =
        List.foldl (fn (ci, acc) => IntInf.+ (acc, #classSize (Vector.sub (CT.classes tblQ8, ci)))) (z 0) cenQ8
      (* Galois conjugates of A_5 3D character: orbit size 2 *)
      val galConjs = CT.galoisConjugates (tblA5, chi3)
      val strS3 = CT.tableToString tblS3
    in
      Expect.that ("Sym2-eq-symmetrization[2]", CT.charEqual (sym2, sym2ViaPart));
      Expect.that ("Alt2-eq-symmetrization[1,1]", CT.charEqual (alt2, alt2ViaPart));
      Expect.that ("A5-Alt2(3)=3", CT.charEqual (alt2, chi3));
      Expect.that ("A5-det(3)=1", CT.charEqual (det3, CT.trivialChar tblA5));
      Expect.that ("A5-Alt3(3)=1", CT.charEqual (alt3, CT.trivialChar tblA5));
      Expect.that ("A5-plethysm-cube-identity", CT.charEqual (cube3, plethSum));
      Expect.eq Int.toString ("A5-perm5-decomp-len", 2, fn () => List.length perm5Decomp);
      Expect.that ("A5-perm5-norm=2", CT.norm (tblA5, perm5) = qI 2);
      Expect.that ("Frobenius-reciprocity-A4-in-S4", frobOk);
      Expect.that ("Inflation-S4-dim2-irreducible", CT.isIrreducible (tblS4, inf2));
      Expect.that ("Inflation-S4-kernel-order-4", kerOrd = z 4);
      Expect.that ("Q8-center-order-2", cenQ8Ord = z 2);
      Expect.eq Int.toString ("A5-3D-galois-orbit-2", 2, fn () => List.length galConjs);
      Expect.that ("tableToString-nonempty", String.size strS3 > 20)
    end

  (* ---- Test 6: Brauer Character Tables, Decomposition/Cartan Matrices & p-Blocks vs live GAP 4.12.1 ---- *)

  fun sortCartanDiagAndSum (c : IntMat.t) : int list * int * IntInf.int =
    let
      val n = IntMat.rows c
      val diag = sortInts (List.tabulate (n, fn i => IntInf.toInt (IntMat.sub (c, i, i))))
      val total =
        let
          fun loop (i, j, acc) =
            if i >= n then acc
            else if j >= n then loop (i + 1, 0, acc)
            else loop (i, j + 1, acc + IntInf.toInt (IntMat.sub (c, i, j)))
        in
          loop (0, 0, 0)
        end
      val detC = IntMat.det c
    in
      (diag, total, detC)
    end

  fun testBrauerTablesVsGap () : unit =
    let
      val rng0 = Random.fromSeed 0w777777
      val tblS3 = CT.fromPermGroupGens testBudget s3Gens
      val tblA4 = CT.fromPermGroupGens testBudget a4Gens
      val tblS4 = CT.fromPermGroupGens testBudget s4Gens
      val tblA5 = CT.fromPermGroupGens testBudget a5Gens

      fun checkBrauer (label : string, tbl : Perm.t CT.t, p : int,
                       expDegs : int list,
                       expBlockDefects : int list,
                       expCartanDiag : int list,
                       expCartanSum : int,
                       expCartanDet : int,
                       rng : Random.gen) : Random.gen =
        let
          val (bt, rng') = CT.brauerCharacterTable testBudget (tbl, z p, rng)
          val degs =
            sortInts (Vector.foldr (fn (phi, a) => IntInf.toInt (R.num (CT.degree phi)) :: a) [] (#irreducibles bt))
          val defs = sortInts (List.map #defect (#blocks bt))
          val (cDiag, cSum, cDet) = sortCartanDiagAndSum (#cartanMatrix bt)
          val dMat = #decompositionMatrix bt
          (* Verify D^T * D = C and D * Phi = X_pReg! *)
          val cCheck = IntMat.mul (IntMat.transpose dMat, dMat) = #cartanMatrix bt
          (* Verify block partition covers all ordinary and Brauer indices disjointly *)
          val allOrd = sortInts (List.concat (List.map #ordinaryIndices (#blocks bt)))
          val allBr = sortInts (List.concat (List.map #brauerIndices (#blocks bt)))
          val expOrdIdx = List.tabulate (CT.numClasses tbl, fn i => i)
          val expBrIdx = List.tabulate (Vector.length (#pRegularClasses bt), fn i => i)
        in
          Expect.that (label ^ "-bdegs", degs = sortInts expDegs);
          Expect.that (label ^ "-defects", defs = sortInts expBlockDefects);
          Expect.that (label ^ "-Cartan-diag", cDiag = sortInts expCartanDiag);
          Expect.eq Int.toString (label ^ "-Cartan-sum", expCartanSum, fn () => cSum);
          Expect.that (label ^ "-Cartan-det", cDet = z expCartanDet);
          Expect.that (label ^ "-D^T*D=C", cCheck);
          Expect.that (label ^ "-blocks-partition-ord", allOrd = expOrdIdx);
          Expect.that (label ^ "-blocks-partition-br", allBr = expBrIdx);
          rng'
        end

      (* All expected values directly from GAP 4.12.1 output! *)
      val r1 = checkBrauer ("S3-mod2", tblS3, 2, [1, 2], [0, 1], [1, 2], 3, 2, rng0)
      val r2 = checkBrauer ("S3-mod3", tblS3, 3, [1, 1], [1], [2, 2], 6, 3, r1)
      val r3 = checkBrauer ("S3-mod5", tblS3, 5, [1, 1, 2], [0, 0, 0], [1, 1, 1], 3, 1, r2)
      val r4 = checkBrauer ("A4-mod2", tblA4, 2, [1, 1, 1], [2], [2, 2, 2], 12, 4, r3)
      val r5 = checkBrauer ("A4-mod3", tblA4, 3, [1, 3], [0, 1], [1, 3], 4, 3, r4)
      val r6 = checkBrauer ("S4-mod2", tblS4, 2, [1, 2], [3], [3, 4], 11, 8, r5)
      val r7 = checkBrauer ("S4-mod3", tblS4, 3, [1, 1, 3, 3], [0, 0, 1], [1, 1, 2, 2], 8, 3, r6)
      val r8 = checkBrauer ("A5-mod2", tblA5, 2, [1, 2, 2, 4], [0, 2], [1, 2, 2, 4], 19, 4, r7)
      val (btA5Mod2, _) = CT.brauerCharacterTable testBudget (tblA5, z 2, r7)
      val z5 = CT.cycRootOfUnity (5, 1)
      val z5_4 = CT.cycRootOfUnity (5, 4)
      val phi2Irrat = CT.cycAdd (z5, z5_4)
      val a5Mod2HasIrrat =
        Vector.exists
          (fn phi =>
            CT.degree phi = qI 2 andalso
            Vector.exists (fn v => CT.cycEqual (v, phi2Irrat)) (CT.values phi))
          (#irreducibles btA5Mod2)
      val r9 = checkBrauer ("A5-mod3", tblA5, 3, [1, 3, 3, 4], [0, 0, 1], [1, 1, 2, 2], 8, 3, r8)
      val _ = checkBrauer ("A5-mod5", tblA5, 5, [1, 3, 5], [0, 1], [1, 2, 3], 8, 5, r9)
    in
      Expect.that ("A5-mod2-Brauer-exact-irrational-value", a5Mod2HasIrrat);
      expectMathError ("Brauer-composite-4", E.NotPrime, fn () =>
        CT.brauerCharacterTable testBudget (tblS3, z 4, rng0))
    end

  (* ---- Test 7: GrpRep (H103 - Magma V2.29) over Q, F_2, F_5, and AlgClosure(Q) ---- *)

  fun factorRatPoly (p : R.t PolyCtx.poly) : (R.t PolyCtx.poly * int) list =
    let
      val (_, facs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p)
    in
      List.map (fn (f, m) => (RatPoly.toCoeffs f, m)) facs
    end

  fun factorFinitePoly (ffCtx : 'k RC.finite_field_ctx) (p : 'k PolyCtx.poly) : ('k PolyCtx.poly * int) list =
    #2 (PolyCtx.factorFiniteField ffCtx p)

  fun algClosureFieldCtx (ac : R.t AlgClosure.closure) : R.t AlgClosure.elt RC.field_ctx =
    let
      fun eqAc (a, b) = #2 (AlgClosure.equal (ac, a, b))
      fun invAcOpt a =
        if #2 (AlgClosure.isZero (ac, a)) then NONE
        else
          case AlgClosure.inv (ac, a) of
            AlgClosure.Resolved (_, x) => SOME x
          | AlgClosure.Split ((_, x) :: _) => SOME x
          | AlgClosure.Split [] => NONE
      fun invAc a =
        case invAcOpt a of
          SOME x => x
        | NONE => E.raiseError (E.DivByZero, "algClosureFieldCtx.inv", "zero")
      val rCtx : R.t AlgClosure.elt RC.ring_ctx = {
        name = "AlgClosure(Q)",
        isCommutative = true,
        characteristic = z 0,
        zero = AlgClosure.zero ac,
        one = AlgClosure.one ac,
        isZero = fn x => #2 (AlgClosure.isZero (ac, x)),
        equal = eqAc,
        compare = fn (a, b) =>
          if eqAc (a, b) then EQUAL
          else String.compare (AlgClosure.toString (ac, a), AlgClosure.toString (ac, b)),
        toString = fn x => AlgClosure.toString (ac, x),
        add = fn (a, b) => AlgClosure.add (ac, a, b),
        sub = fn (a, b) => AlgClosure.sub (ac, a, b),
        neg = fn a => AlgClosure.neg (ac, a),
        mul = fn (a, b) => AlgClosure.mul (ac, a, b),
        fromInt = fn n => AlgClosure.fromBase (ac, R.fromIntInf n),
        invOpt = invAcOpt
      }
    in
      {
        ring = rCtx,
        inv = invAc,
        divF = fn (a, b) => AlgClosure.mul (ac, a, invAc b),
        fromRational = fn qv => AlgClosure.fromBase (ac, qv)
      }
    end

  fun testGrpRep () : unit =
    let
      val qCtx = RC.ratFieldCtx
      val qR = #ring qCtx
      val ff2 = ffCtxPrime 2
      val ff5 = ffCtxPrime 5
      val rng0 = Random.fromSeed 0w99991

      (* 1. S_3 permutation & regular reps over Q and F_5 *)
      val s3PermQ = GR.permutationRep (qCtx, 3, s3Gens)
      val s3Elts = PermGroup.elements grpBudget (PermGroup.fromGens grpBudget (3, s3Gens))
      val s3DecQ = GR.decomposeMaschke testBudget factorRatPoly s3PermQ
      val s3DecQDegs = sortInts (List.map GR.degree (#summands s3DecQ))
      val s3RegQ =
        case GR.regularRep testBudget (Perm.groupCtx 3, qCtx, s3Gens) of
          E.Decided r => r
        | E.Undetermined _ => Expect.fail "S3 regularRep over Q undetermined"
      val s3RegDecQ = GR.decomposeMaschke testBudget factorRatPoly s3RegQ
      val s3RegDecQDegs = sortInts (List.map GR.degree (#summands s3RegDecQ))
      val s3RegMults = sortInts (List.map #2 (#multiplicities s3RegDecQ))
      (* Verify determinantRep, exteriorPower, symmetricPower, dual, tensorProduct, changeBasis *)
      val stdS3Q = List.hd (List.filter (fn s => GR.degree s = 2) (#summands s3DecQ))
      val detStdQ = GR.determinantRep stdS3Q
      val ext2StdQ = GR.exteriorPower testBudget (stdS3Q, 2)
      val sym2StdQ = GR.symmetricPower testBudget (stdS3Q, 2)
      val dualStdQ = GR.dual stdS3Q
      val s3ClassReps = Vector.fromList [
        Perm.identity 3,
        Perm.fromCycles (3, [[1, 2]]),
        Perm.fromCycles (3, [[1, 2, 3]])
      ]
      val chDet = GR.characterOnClasses (detStdQ, s3ClassReps)
      val chExt2 = GR.characterOnClasses (ext2StdQ, s3ClassReps)
      val chSym2 = GR.characterOnClasses (sym2StdQ, s3ClassReps)
      val chDual = GR.characterOnClasses (dualStdQ, s3ClassReps)
      (* 2. Q_8 regular rep over Q ([1,1,1,1,4]) vs AlgClosure(Q(i)) ([1,1,1,1,2,2])! *)
      val q8RegQ =
        case GR.regularRep testBudget (Perm.groupCtx 8, qCtx, q8Gens) of
          E.Decided r => r
        | E.Undetermined _ => Expect.fail "Q8 regularRep over Q undetermined"
      val q8DecQ = GR.decomposeMaschke testBudget factorRatPoly q8RegQ
      val q8DecQDegs = sortInts (List.map GR.degree (#summands q8DecQ))
      (* Adjoin i (root of x^2 + 1) into AlgClosure(Q) so Q_8 splits completely! *)
      val ac0 = AlgClosure.init (MathBudget.strict16MiB, qCtx)
      val polyI = Vector.fromList [AlgClosure.one ac0, AlgClosure.zero ac0, AlgClosure.one ac0]
      val (acI, iRoot) = AlgClosure.adjoinRoot (ac0, polyI)
      val acCtx = algClosureFieldCtx acI
      fun factorOverQi (p : R.t AlgClosure.elt PolyCtx.poly) : (R.t AlgClosure.elt PolyCtx.poly * int) list =
        let
          val acR = #ring acCtx
          val sqf = PolyCtx.factorSqfField acCtx p
          val negOneA = AlgClosure.neg (acI, AlgClosure.one acI)
          val negIA = AlgClosure.neg (acI, iRoot)
          val twoA = #fromInt acR (z 2)
          val negTwoA = #fromInt acR (z ~2)
          (* Candidate linear roots in Q(i) for small-height eigenvalues of Q_8 / End(Q_8) *)
          val candRoots = [
            AlgClosure.zero acI, AlgClosure.one acI, negOneA, iRoot, negIA,
            twoA, negTwoA,
            AlgClosure.add (acI, AlgClosure.one acI, iRoot),
            AlgClosure.sub (acI, AlgClosure.one acI, iRoot),
            AlgClosure.add (acI, negOneA, iRoot),
            AlgClosure.sub (acI, negOneA, iRoot)
          ]
          fun peelRoots (poly, mult, acc) =
            if PolyCtx.degree poly <= 0 then acc
            else if PolyCtx.degree poly = 1 then (PolyCtx.makeMonic acCtx poly, mult) :: acc
            else
              let
                fun findRt [] = NONE
                  | findRt (rt :: rts) =
                      if #isZero acR (PolyCtx.eval acR (poly, rt)) then SOME rt
                      else findRt rts
              in
                case findRt candRoots of
                  SOME rt =>
                    let
                      val lin = Vector.fromList [AlgClosure.neg (acI, rt), AlgClosure.one acI]
                      val (qPoly, _) = PolyCtx.divRem acCtx (poly, lin)
                    in
                      peelRoots (qPoly, mult, (lin, mult) :: acc)
                    end
                | NONE => (PolyCtx.makeMonic acCtx poly, mult) :: acc
              end
        in
          List.foldl (fn ((g, m), acc) => peelRoots (g, m, acc)) [] sqf
        end
      (* Build the faithful 2D rep of Q_8 over AlgClosure(Q(i)) via fromGenImages and verify! *)
      val zeroA = AlgClosure.zero acI
      val oneA = AlgClosure.one acI
      val negOneA = AlgClosure.neg (acI, oneA)
      val negIA = AlgClosure.neg (acI, iRoot)
      val matI : R.t AlgClosure.elt MatCtx.mat =
        Vector.fromList [Vector.fromList [iRoot, zeroA], Vector.fromList [zeroA, negIA]]
      val matJ : R.t AlgClosure.elt MatCtx.mat =
        Vector.fromList [Vector.fromList [zeroA, oneA], Vector.fromList [negOneA, zeroA]]
      val gQ8 = PermGroup.fromGens grpBudget (8, q8Gens)
      val q8Elts = PermGroup.elements grpBudget gQ8
      val q8Map =
        let
          val rA = #ring acCtx
          val id2 = idMat rA 2
          val pI = List.nth (q8Gens, 0)
          val pJ = List.nth (q8Gens, 1)
          fun powM (m, k) =
            if k <= 0 then id2 else MatCtx.mul rA (m, powM (m, k - 1))
          fun powP (p, k) = Perm.pow (p, z k)
          val pairs =
            List.concat
              (List.tabulate (4, fn a =>
                List.tabulate (2, fn b =>
                  (Perm.compose (powP (pI, a), powP (pJ, b)),
                   MatCtx.mul rA (powM (matI, a), powM (matJ, b))))))
        in
          fn x =>
            case List.find (fn (p, _) => p = x) pairs of
              SOME (_, m) => m
            | NONE => id2
        end
      val q8Faith2Ac =
        GR.fromGenImages (Perm.groupCtx 8, acCtx, 2,
          [(List.nth (q8Gens, 0), matI), (List.nth (q8Gens, 1), matJ)], q8Map)
      val q8RegAc =
        case GR.regularRep testBudget (Perm.groupCtx 8, acCtx, q8Gens) of
          E.Decided r => r
        | E.Undetermined _ => Expect.fail "Q8 regularRep over Q(i) undetermined"
      val q8DecAc = GR.decomposeMaschke testBudget factorOverQi q8RegAc
      val q8DecAcDegs = sortInts (List.map GR.degree (#summands q8DecAc))
      (* Also test Q(i) via PolyCtx.algExtFieldCtx + PolyFactor.factorAlgExtQ *)
      val qiMinPoly = RatPoly.fromCoeffs (Vector.fromList [qI 1, qI 0, qI 1])
      val qiCtx = PolyCtx.algExtFieldCtx qCtx (RatPoly.toCoeffs qiMinPoly, "i")
      fun factorQiExt p = #2 (PolyFactor.factorAlgExtQ (qiMinPoly, p))
      val q8RegQiExt =
        case GR.regularRep testBudget (Perm.groupCtx 8, qiCtx, q8Gens) of
          E.Decided r => r
        | E.Undetermined _ => Expect.fail "Q8 regularRep over Q(i) ext undetermined"
      val q8DecQiExt = GR.decomposeMaschke testBudget factorQiExt q8RegQiExt
      val q8DecQiExtDegs = sortInts (List.map GR.degree (#summands q8DecQiExt))
      (* Test fromLinearChar, directSum, tensorProduct, inflate, fromHom *)
      val sgnRepQ = GR.fromLinearChar (Perm.groupCtx 3, qCtx, s3Gens, fn p => qI (Perm.sign p))
      val trivS3Q = GR.trivial (Perm.groupCtx 3, qCtx, s3Gens)
      val dsS3Q = GR.directSum [trivS3Q, sgnRepQ]
      val tensS3Q = GR.tensorProduct (sgnRepQ, stdS3Q)
      val homCopyQ = GR.fromHom (Perm.groupCtx 3, qCtx, 2, s3Gens, GR.toHom stdS3Q)
      val gS4 = PermGroup.fromGens grpBudget (4, s4Gens)
      val gV4 = PermGroup.subgroup grpBudget (gS4, [
        Perm.fromCycles (4, [[1, 2], [3, 4]]),
        Perm.fromCycles (4, [[1, 3], [2, 4]])
      ])
      val {quot = gQuot, hom = qHom} = PermGroup.quotient grpBudget (gS4, gV4)
      val qPermRep = GR.permutationRep (qCtx, PermGroup.degree gQuot, PermGroup.generators gQuot)
      val infRepS4 = GR.inflate (qPermRep, Perm.groupCtx 4, s4Gens, fn p => MathMap.applyHom (qHom, p))

      (* 3. A_4 regular rep over Q ([1, 2, 3, 3, 3]) and permutation rep over F_2 & F_5 *)
      val a4RegQ =
        case GR.regularRep testBudget (Perm.groupCtx 4, qCtx, a4Gens) of
          E.Decided r => r
        | E.Undetermined _ => Expect.fail "A4 regularRep over Q undetermined"
      val a4DecQ = GR.decomposeMaschke testBudget factorRatPoly a4RegQ
      val a4DecQDegs = sortInts (List.map GR.degree (#summands a4DecQ))
      (* Also test A_4 regular rep over Q(zeta_3) via PolyCtx.algExtFieldCtx -> splits [1,1,1,3,3,3]! *)
      val qz3MinPoly = RatPoly.fromCoeffs (Vector.fromList [qI 1, qI 1, qI 1])
      val qz3Ctx = PolyCtx.algExtFieldCtx qCtx (RatPoly.toCoeffs qz3MinPoly, "w")
      fun factorQz3Ext p = #2 (PolyFactor.factorAlgExtQ (qz3MinPoly, p))
      val a4RegQz3 =
        case GR.regularRep testBudget (Perm.groupCtx 4, qz3Ctx, a4Gens) of
          E.Decided r => r
        | E.Undetermined _ => Expect.fail "A4 regularRep over Q(z3) undetermined"
      val a4DecQz3 = GR.decomposeMaschke testBudget factorQz3Ext a4RegQz3
      val a4DecQz3Degs = sortInts (List.map GR.degree (#summands a4DecQz3))
      val a4PermF2 = GR.permutationRep (#field ff2, 4, a4Gens)
      val a4PermF5 = GR.permutationRep (#field ff5, 4, a4Gens)
      val (decA4F2, rng1) = GR.decomposeFinite testBudget ff2 (rng0, a4PermF2)
      val (decA4F5, rng2) = GR.decomposeFinite testBudget ff5 (rng1, a4PermF5)
      val (irredA4F2, rng3) = GR.isIrreducibleFinite testBudget ff2 E.LasVegas (rng2, a4PermF2)
      (* Equivalence witness over F_5 after basis change *)
      val s3PermF5 = GR.permutationRep (#field ff5, 3, s3Gens)
      val f5R = #ring (#field ff5)
      val f5e = fn n => #fromInt f5R (z n)
      val pF5 = Vector.fromList [
        Vector.fromList [f5e 1, f5e 2, f5e 0],
        Vector.fromList [f5e 0, f5e 1, f5e 3],
        Vector.fromList [f5e 1, f5e 0, f5e 1]
      ]
      val s3PermF5Conj = GR.changeBasis (s3PermF5, pF5)
      val (eqOpt, _) = GR.isEquivalentFinite testBudget ff5 (rng3, s3PermF5, s3PermF5Conj)
      val eqValid =
        case eqOpt of
          SOME m => GR.isIntertwiner (s3PermF5, s3PermF5Conj, m)
                    andalso Option.isSome (MatCtx.invOpt (#field ff5) m)
        | NONE => false
      (* Restrict + Induce + Inflate + budget Undetermined check *)
      val gS3 = PermGroup.fromGens grpBudget (3, s3Gens)
      val gC3 = PermGroup.subgroup grpBudget (gS3, [Perm.fromCycles (3, [[1, 2, 3]])])
      val {transversals, ...} = PermGroup.actionOnCosets grpBudget (gS3, gC3)
      val trivC3Rep = GR.trivial (Perm.groupCtx 3, qCtx, [Perm.fromCycles (3, [[1, 2, 3]])])
      val indRep = GR.induce testBudget (trivC3Rep, Perm.groupCtx 3, {
        groupGens = s3Gens,
        cosetReps = transversals,
        inSub = fn p => PermGroup.member (gC3, p),
        toSub = fn p => p
      })
      val resRep = GR.restrict (stdS3Q, Perm.groupCtx 3, [Perm.fromCycles (3, [[1, 2, 3]])], fn p => p)
      val homIndTriv = GR.homSpace testBudget (GR.trivial (Perm.groupCtx 3, qCtx, s3Gens), indRep)
      val tinyBdg : GR.budget = {
        math = #math testBudget,
        maxAlgDim = 4,
        maxGbDegree = 4,
        maxGbPolys = 4,
        maxGbOverlaps = 4,
        maxResolutionDeg = 4,
        maxCliffordDim = 4,
        maxGroupOrder = 4
      }
      val regOverBudget =
        case GR.regularRep tinyBdg (Perm.groupCtx 3, qCtx, s3Gens) of
          E.Undetermined _ => true
        | E.Decided _ => false
      val _ = (qR, factorFinitePoly, resRep)
    in
      Expect.that ("GrpRep-S3-perm-verifyHom", GR.verifyHomOn (s3PermQ, s3Elts));
      Expect.that ("GrpRep-S3-perm-faithful", GR.isFaithfulOn (s3PermQ, Vector.fromList s3Elts));
      Expect.that ("GrpRep-S3-det-not-faithful", not (GR.isFaithfulOn (detStdQ, Vector.fromList s3Elts)));
      Expect.that ("GrpRep-S3-permQ-decomp-[1,2]", s3DecQDegs = [1, 2]);
      Expect.that ("GrpRep-S3-regQ-decomp-[1,1,2,2]", s3RegDecQDegs = [1, 1, 2, 2]);
      Expect.that ("GrpRep-S3-regQ-mults-[1,1,2]", s3RegMults = [1, 1, 2]);
      Expect.that ("GrpRep-S3-det=sgn", chDet = Vector.fromList [qI 1, qI ~1, qI 1]);
      Expect.that ("GrpRep-S3-ext2=det", chExt2 = chDet);
      Expect.that ("GrpRep-S3-sym2-char=[3,1,0]", chSym2 = Vector.fromList [qI 3, qI 1, qI 0]);
      Expect.that ("GrpRep-S3-dual-char=[2,0,-1]", chDual = Vector.fromList [qI 2, qI 0, qI ~1]);
      Expect.that ("GrpRep-Q8-regQ-decomp-[1,1,1,1,4]", q8DecQDegs = [1, 1, 1, 1, 4]);
      Expect.that ("GrpRep-Q8-regQi-decomp-[1,1,1,1,2,2]", q8DecAcDegs = [1, 1, 1, 1, 2, 2]);
      Expect.that ("GrpRep-Q8-regQiExt-decomp-[1,1,1,1,2,2]", q8DecQiExtDegs = [1, 1, 1, 1, 2, 2]);
      Expect.that ("GrpRep-Q8-faith2Ac-verifyHom", GR.verifyHomOn (q8Faith2Ac, q8Elts));
      Expect.that ("GrpRep-Q8-faith2Ac-faithful", GR.isFaithfulOn (q8Faith2Ac, Vector.fromList q8Elts));
      Expect.eq Int.toString ("GrpRep-Q8-faith2Ac-Hom-regAc", 2, fn () => #dim (GR.homSpace testBudget (q8Faith2Ac, q8RegAc)));
      Expect.that ("GrpRep-S3-ds-verifyHom", GR.verifyHomOn (dsS3Q, s3Elts));
      Expect.that ("GrpRep-S3-tens-verifyHom", GR.verifyHomOn (tensS3Q, s3Elts));
      Expect.eq Int.toString ("GrpRep-S3-homCopy-Hom-std", 1, fn () => #dim (GR.homSpace testBudget (homCopyQ, stdS3Q)));
      Expect.eq Int.toString ("GrpRep-S4-inflate-deg", PermGroup.degree gQuot, fn () => GR.degree infRepS4);
      Expect.that ("GrpRep-A4-regQ-decomp-[1,2,3,3,3]", a4DecQDegs = [1, 2, 3, 3, 3]);
      Expect.that ("GrpRep-A4-regQz3-decomp-[1,1,1,3,3,3]", a4DecQz3Degs = [1, 1, 1, 3, 3, 3]);
      Expect.that ("GrpRep-A4-permF2-indec-[4]", sortInts (List.map GR.degree (#summands decA4F2)) = [4]);
      Expect.that ("GrpRep-A4-permF5-decomp-[1,3]", sortInts (List.map GR.degree (#summands decA4F5)) = [1, 3]);
      Expect.that ("GrpRep-A4-permF2-reducible", not (#value irredA4F2));
      Expect.that ("GrpRep-S3-F5-equivalence-witness", eqValid);
      Expect.that ("GrpRep-induce-verifyHom", GR.verifyHomOn (indRep, s3Elts));
      Expect.eq Int.toString ("GrpRep-induce-Hom-triv", 1, fn () => #dim homIndTriv);
      Expect.that ("GrpRep-regularRep-budget-Undetermined", regOverBudget)
    end
    handle E.Error err => Expect.fail ("testGrpRep raised " ^ E.format err)

  val tests =
    Test.describe "math/rep/mod-char-grp-P2-M4a-M5a"
      [Test.it "mod-alg-H99-core-and-functors" testModAlgCore,
       Test.it "meataxe-H99-vs-GAP-MTX-lattices-and-summands" testMeatAxeVsGap,
       Test.it "cyclotomic-arithmetic-and-AlgClosure-lift" testCyclotomicArithmetic,
       Test.it "dixon-schneider-H100-10-groups-and-Schur-vs-GAP" testDixonSchneiderVsGap,
       Test.it "character-ring-symmetrization-reciprocity-H100" testCharacterRingOps,
       Test.it "brauer-tables-decomp-cartan-blocks-H100-vs-GAP" testBrauerTablesVsGap,
       Test.it "grp-rep-H103-V2.29-Q-Fq-AlgClosure-Maschke" testGrpRep]
end

structure ModCharGrpTestMain =
  Main (struct val name = "math/rep/mod-char-grp-P2-M4a-M5a" val tests = ModCharGrpTest.tests end)
val () = ModCharGrpTestMain.main ()
