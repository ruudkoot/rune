(* libraries: test/unit collections random rational math/algebra math/nt math/poly math/padic math/linalg sparse/exact *)
(* Pillar 2 Milestones P2.M4b (SymRep H101) & P2.M5b (ModPGalRep H102)
   comprehensive acceptance tests with GAP 4.12.1 reference cross-checks
   and exact algebraic / p-adic self-verifiers. *)

structure SymModpTest =
struct
  structure R = Rational
  structure RC = RingCtx
  structure E = MathError
  structure SR = SymRep
  structure MG = ModPGalRep

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)
  fun qI (n : int) : R.t = R.fromInt n

  val testBudget : SR.budget = {
    math = MathBudget.strict16MiB,
    maxAlgDim = 64,
    maxGbDegree = 16,
    maxGbPolys = 64,
    maxGbOverlaps = 128,
    maxResolutionDeg = 8,
    maxCliffordDim = 8,
    maxGroupOrder = 1000
  }

  fun expectMathError (label : string, expected : E.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": did not raise"))
    handle E.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong kind (" ^ E.kindToString kind ^ ": " ^ msg ^ ")")

  fun algClosureRingCtx (ac : R.t AlgClosure.closure) : R.t AlgClosure.elt RC.ring_ctx =
    {
      name = "AlgClosure(Q)",
      isCommutative = true,
      characteristic = z 0,
      zero = AlgClosure.zero ac,
      one = AlgClosure.one ac,
      isZero = fn x => #2 (AlgClosure.isZero (ac, x)),
      equal = fn (a, b) => #2 (AlgClosure.equal (ac, a, b)),
      compare = fn (a, b) =>
        if #2 (AlgClosure.equal (ac, a, b)) then EQUAL
        else String.compare (AlgClosure.toString (ac, a), AlgClosure.toString (ac, b)),
      toString = fn x => AlgClosure.toString (ac, x),
      add = fn (a, b) => AlgClosure.add (ac, a, b),
      sub = fn (a, b) => AlgClosure.sub (ac, a, b),
      neg = fn a => AlgClosure.neg (ac, a),
      mul = fn (a, b) => AlgClosure.mul (ac, a, b),
      fromInt = fn k => AlgClosure.fromBase (ac, R.fromIntInf k),
      invOpt = fn x =>
        if #2 (AlgClosure.isZero (ac, x)) then NONE
        else
          (case AlgClosure.inv (ac, x) of
             AlgClosure.Resolved (_, y) => SOME y
           | AlgClosure.Split ((_, y) :: _) => SOME y
           | AlgClosure.Split [] => NONE)
    }

  fun matEqual (rCtx : 'k RC.ring_ctx) (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : bool =
    let
      val eq = #equal rCtx
      val m = Vector.length a
    in
      m = Vector.length b andalso
      let
        fun rowsOk i =
          if i >= m then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val n = Vector.length ra
              fun colsOk j =
                if j >= n then true
                else eq (Vector.sub (ra, j), Vector.sub (rb, j)) andalso colsOk (j + 1)
            in
              n = Vector.length rb andalso colsOk 0 andalso rowsOk (i + 1)
            end
      in
        rowsOk 0
      end
    end

  fun matTrace (rCtx : 'k RC.ring_ctx) (m : 'k MatCtx.mat) : 'k =
    let
      val d = Vector.length m
      fun go (i, acc) =
        if i >= d then acc
        else go (i + 1, #add rCtx (acc, Vector.sub (Vector.sub (m, i), i)))
    in
      go (0, #zero rCtx)
    end

  fun isSymmetricMat (rCtx : 'k RC.ring_ctx) (m : 'k MatCtx.mat) : bool =
    matEqual rCtx (m, MatCtx.transpose m)

  fun canonicalPermOfType (mu : SR.partition) : Perm.t =
    let
      val n = SR.partitionWeight mu
      fun build ([], _, acc) = List.rev acc
        | build (len :: rest, start, acc) =
            let val cyc = List.tabulate (len, fn k => start + k)
            in build (rest, start + len, cyc :: acc) end
    in
      Perm.fromCycles (n, build (mu, 1, []))
    end

  fun isStandardTableau (lambda : SR.partition, tab : SR.tableau) : bool =
    let
      val rowLens = List.map List.length tab
      val n = SR.partitionWeight lambda
      fun strictInc [] = true
        | strictInc [_] = true
        | strictInc (x :: y :: rest) = x < y andalso strictInc (y :: rest)
      val rowsInc = List.all strictInc tab
      val maxCol = case lambda of [] => 0 | c :: _ => c
      fun colOk c =
        let
          fun collect ([], acc) = List.rev acc
            | collect (row :: rs, acc) =
                if c < List.length row then collect (rs, List.nth (row, c) :: acc)
                else collect (rs, acc)
        in
          strictInc (collect (tab, []))
        end
      val colsInc = List.all colOk (List.tabulate (maxCol, fn c => c))
      val flat = List.concat tab
      val seen = Array.array (n + 1, false)
      val allValid =
        List.length flat = n andalso
        List.all (fn x =>
          if x < 1 orelse x > n orelse Array.sub (seen, x) then false
          else (Array.update (seen, x, true); true)) flat
    in
      rowLens = lambda andalso rowsInc andalso colsInc andalso allValid
    end

  fun centralizerSize (rho : SR.partition) : IntInf.int =
    let
      fun powI (b, e, a) = if e <= 0 then a else powI (b, e - 1, IntInf.* (a, b))
      fun go ([], cur, mult, acc) =
            if mult = 0 then acc
            else IntInf.* (acc, IntInf.* (powI (z cur, mult, z 1), Comb.factorial mult))
        | go (x :: xs, cur, mult, acc) =
            if x = cur then go (xs, cur, mult + 1, acc)
            else
              let
                val acc' =
                  if mult = 0 then acc
                  else IntInf.* (acc, IntInf.* (powI (z cur, mult, z 1), Comb.factorial mult))
              in
                go (xs, x, 1, acc')
              end
    in
      go (rho, ~1, 0, z 1)
    end

  (* ===================================================================== *)
  (* Part 1: SymRep (H101) Tests                                           *)
  (* ===================================================================== *)

  fun testPartitionsAndTableaux () : unit =
    let
      val p0 = SR.partitions 0
      val p4 = SR.partitions 4
      val p5 = SR.partitions 5
      val p6 = SR.partitions 6

      (* Sum of squared hook-length dimensions equals n! for n = 0..7 *)
      fun checkDimSqSum n =
        let
          val ps = SR.partitions n
          val sumSq =
            List.foldl (fn (lam, acc) =>
              let val d = SR.hookLengthDimension lam
              in IntInf.+ (acc, IntInf.* (d, d)) end) (z 0) ps
        in
          sumSq = Comb.factorial n
        end

      val hooks32 = SR.hookLengths [3, 2]
      val tabs31 = SR.standardTableaux testBudget [3, 1]
      val tabs32 = SR.standardTableaux testBudget [3, 2]
      val tabs311 = SR.standardTableaux testBudget [3, 1, 1]

      val allSytValid =
        Vector.all (fn t => isStandardTableau ([3, 1], t)) tabs31 andalso
        Vector.all (fn t => isStandardTableau ([3, 2], t)) tabs32 andalso
        Vector.all (fn t => isStandardTableau ([3, 1, 1], t)) tabs311

      (* Last-letter order check for [3, 1]: [[1,2,3],[4]], [[1,2,4],[3]], [[1,3,4],[2]] *)
      val lastLetter31 =
        Vector.length tabs31 = 3 andalso
        Vector.sub (tabs31, 0) = [[1, 2, 3], [4]] andalso
        Vector.sub (tabs31, 1) = [[1, 2, 4], [3]] andalso
        Vector.sub (tabs31, 2) = [[1, 3, 4], [2]]

      val tab21 = [[1, 2], [3]]
      val ad12 = SR.axialDistance (tab21, 1, 2)
      val ad13 = SR.axialDistance (tab21, 1, 3)
      val ad23 = SR.axialDistance (tab21, 2, 3)
    in
      Expect.that ("isPartition-basic",
        SR.isPartition [] andalso SR.isPartition [4, 2, 2, 1] andalso
        not (SR.isPartition [2, 3]) andalso not (SR.isPartition [2, 0]));
      Expect.that ("partitionWeight-and-conjugate",
        SR.partitionWeight [4, 2, 1] = 7 andalso
        SR.conjugatePartition [4, 2, 1] = [3, 2, 1, 1] andalso
        SR.conjugatePartition [] = [] andalso
        SR.isSelfConjugate [3, 2, 1] andalso SR.isSelfConjugate [3, 1, 1] andalso
        not (SR.isSelfConjugate [3, 2]));
      Expect.that ("partitions-revlex-and-counts",
        p0 = [[]] andalso
        p4 = [[4], [3, 1], [2, 2], [2, 1, 1], [1, 1, 1, 1]] andalso
        List.length p5 = 7 andalso List.length p6 = 11);
      Expect.that ("hookLengths-and-sum-f-squared-equals-n!",
        hooks32 = [[4, 3, 1], [2, 1]] andalso
        SR.hookLengthDimension [3, 2] = z 5 andalso
        SR.hookLengthDimension [3, 2, 1] = z 16 andalso
        List.all checkDimSqSum [0, 1, 2, 3, 4, 5, 6, 7]);
      Expect.that ("standardTableaux-valid-and-last-letter",
        Vector.length tabs32 = 5 andalso Vector.length tabs311 = 6 andalso
        allSytValid andalso lastLetter31);
      Expect.that ("axialDistance-exact",
        ad12 = 1 andalso ad13 = ~1 andalso ad23 = ~2);
      expectMathError ("conjugate-invalid", E.Domain, fn () => SR.conjugatePartition [1, 2]);
      expectMathError ("partitions-neg", E.Domain, fn () => SR.partitions (~1));
      expectMathError ("axialDistance-missing", E.Domain, fn () => SR.axialDistance (tab21, 1, 9));
      expectMathError ("standardTableaux-budget", E.Budget, fn () =>
        SR.standardTableaux {
          math = #math testBudget, maxAlgDim = 4, maxGbDegree = 4, maxGbPolys = 4,
          maxGbOverlaps = 4, maxResolutionDeg = 4, maxCliffordDim = 4, maxGroupOrder = 100
        } [3, 2])
    end

  fun testMurnaghanNakayamaAndGapTables () : unit =
    let
      (* Verify row and column orthogonality of S_n character table for n = 0..6 *)
      fun verifyOrthogonality (n : int) : bool =
        let
          val {partitions = ps, table = tbl} = SR.symmetricCharacterTable testBudget n
          val k = Vector.length ps
          val nFact = Comb.factorial n
          val classSzs =
            Vector.tabulate (k, fn j => IntInf.quot (nFact, centralizerSize (Vector.sub (ps, j))))

          (* Row orthogonality: sum_c |C_c| chi_i(c) chi_j(c) = n! * delta_{ij} *)
          fun checkRows (i, j) =
            if i >= k then true
            else if j >= k then checkRows (i + 1, 0)
            else
              let
                fun dot (c, acc) =
                  if c >= k then acc
                  else
                    let
                      val v1 = IntMat.sub (tbl, i, c)
                      val v2 = IntMat.sub (tbl, j, c)
                      val sz = Vector.sub (classSzs, c)
                    in
                      dot (c + 1, IntInf.+ (acc, IntInf.* (sz, IntInf.* (v1, v2))))
                    end
                val expected = if i = j then nFact else z 0
              in
                dot (0, z 0) = expected andalso checkRows (i, j + 1)
              end

          (* Column orthogonality: sum_i chi_i(c1) chi_i(c2) = z_{c1} * delta_{c1, c2} *)
          fun checkCols (c1, c2) =
            if c1 >= k then true
            else if c2 >= k then checkCols (c1 + 1, 0)
            else
              let
                fun dot (i, acc) =
                  if i >= k then acc
                  else
                    dot (i + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (tbl, i, c1), IntMat.sub (tbl, i, c2))))
                val expected = if c1 = c2 then centralizerSize (Vector.sub (ps, c1)) else z 0
              in
                dot (0, z 0) = expected andalso checkCols (c1, c2 + 1)
              end
        in
          checkRows (0, 0) andalso checkCols (0, 0)
        end

      (* GAP 4.12.1 verified character tables (converted to our revlex partition order) *)
      (* S_4 revlex: [4], [3,1], [2,2], [2,1,1], [1,1,1,1] *)
      val gapS4 = [
        ([4],          [1,  1,  1,  1,  1]),
        ([3, 1],       [~1, 0, ~1,  1,  3]),
        ([2, 2],       [0, ~1,  2,  0,  2]),
        ([2, 1, 1],    [1,  0, ~1, ~1,  3]),
        ([1, 1, 1, 1], [~1, 1,  1, ~1,  1])
      ]
      val s4Classes = [[4], [3, 1], [2, 2], [2, 1, 1], [1, 1, 1, 1]]

      (* S_5 revlex: [5], [4,1], [3,2], [3,1,1], [2,2,1], [2,1,1,1], [1,1,1,1,1] *)
      val s5Classes = [[5], [4, 1], [3, 2], [3, 1, 1], [2, 2, 1], [2, 1, 1, 1], [1, 1, 1, 1, 1]]
      val gapS5 = [
        ([5],             [ 1,  1,  1,  1,  1,  1, 1]),
        ([4, 1],          [~1,  0, ~1,  1,  0,  2, 4]),
        ([3, 2],          [ 0, ~1,  1, ~1,  1,  1, 5]),
        ([3, 1, 1],       [ 1,  0,  0,  0, ~2,  0, 6]),
        ([2, 2, 1],       [ 0,  1, ~1, ~1,  1, ~1, 5]),
        ([2, 1, 1, 1],    [~1,  0,  1,  1,  0, ~2, 4]),
        ([1, 1, 1, 1, 1], [ 1, ~1, ~1,  1,  1, ~1, 1])
      ]

      (* S_6 key GAP 4.12.1 rows (all 11 classes in revlex order) *)
      val s6Classes = [
        [6], [5, 1], [4, 2], [4, 1, 1], [3, 3], [3, 2, 1],
        [3, 1, 1, 1], [2, 2, 2], [2, 2, 1, 1], [2, 1, 1, 1, 1], [1, 1, 1, 1, 1, 1]
      ]
      val gapS6 = [
        ([6],          [ 1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1]),
        ([5, 1],       [~1,  0, ~1,  1, ~1,  0,  2, ~1,  1,  3,  5]),
        ([4, 2],       [ 0, ~1,  1, ~1,  0,  0,  0,  3,  1,  3,  9]),
        ([4, 1, 1],    [ 1,  0,  0,  0,  1, ~1,  1, ~2, ~2,  2, 10]),
        ([3, 3],       [ 0,  0, ~1, ~1,  2,  1, ~1, ~3,  1,  1,  5]),
        ([3, 2, 1],    [ 0,  1,  0,  0, ~2,  0, ~2,  0,  0,  0, 16]),
        ([3, 1, 1, 1], [~1,  0,  0,  0,  1,  1,  1,  2, ~2, ~2, 10]),
        ([2, 2, 2],    [ 0,  0, ~1,  1,  2, ~1, ~1,  3,  1, ~1,  5]),
        ([2, 2, 1, 1], [ 0, ~1,  1,  1,  0,  0,  0, ~3,  1, ~3,  9]),
        ([2, 1, 1, 1, 1], [1, 0, ~1, ~1, ~1, 0,  2,  1,  1, ~3,  5]),
        ([1, 1, 1, 1, 1, 1], [~1, 1, 1, ~1, 1, ~1, 1, ~1, 1, ~1, 1])
      ]

      fun checkGapTable (classes, rows) =
        List.all (fn (lam, expectedVals) =>
          let
            val got = List.map (fn mu => SR.murnaghanNakayama (lam, mu)) classes
            val expI = List.map z expectedVals
          in
            got = expI
          end) rows

      val p5Cycle = Perm.fromCycles (5, [[1, 2, 3, 4, 5]])
      val pDoubleTrans = Perm.fromCycles (5, [[1, 2], [3, 4]])
    in
      Expect.that ("orthogonality-S0-to-S6",
        List.all verifyOrthogonality [0, 1, 2, 3, 4, 5, 6]);
      Expect.that ("GAP-4.12.1-S4-char-table", checkGapTable (s4Classes, gapS4));
      Expect.that ("GAP-4.12.1-S5-char-table", checkGapTable (s5Classes, gapS5));
      Expect.that ("GAP-4.12.1-S6-char-table", checkGapTable (s6Classes, gapS6));
      Expect.that ("characterOfPerm-S5",
        SR.characterOfPerm ([3, 1, 1], p5Cycle) = z 1 andalso
        SR.characterOfPerm ([3, 1, 1], pDoubleTrans) = z (~2));
      expectMathError ("characterOfPerm-dim-mismatch", E.DimensionMismatch, fn () =>
        SR.characterOfPerm ([3, 1], p5Cycle));
      expectMathError ("mn-weight-mismatch", E.Domain, fn () =>
        SR.murnaghanNakayama ([3, 1], [3, 2]))
    end

  fun testBranchingLrAndKronecker () : unit =
    let
      fun checkBranching (n : int) : bool =
        let
          val ps = SR.partitions n
        in
          List.all (fn lam =>
            let
              val downs = SR.branchingDown lam
              val ups = SR.branchingUp lam
              val dLam = SR.hookLengthDimension lam
              val sumDown =
                List.foldl (fn (m, a) => IntInf.+ (a, SR.hookLengthDimension m)) (z 0) downs
              val sumUp =
                List.foldl (fn (u, a) => IntInf.+ (a, SR.hookLengthDimension u)) (z 0) ups
              val downOk = if n = 0 then List.null downs else sumDown = dLam
              val upOk = sumUp = IntInf.* (z (n + 1), dLam)
              val recipOk =
                List.all (fn m => List.exists (fn x => x = lam) (SR.branchingUp m)) downs andalso
                List.all (fn u => List.exists (fn x => x = lam) (SR.branchingDown u)) ups
            in
              downOk andalso upOk andalso recipOk
            end) ps
        end

      (* LR rule tests: c^{[3,2,1]}_{[2,1],[2,1]} = 2, Pieri rule, symmetry, and dimension sum *)
      val lr21_21_321 = SR.littlewoodRichardson testBudget ([2, 1], [2, 1], [3, 2, 1])
      val lr21_21_42 = SR.littlewoodRichardson testBudget ([2, 1], [2, 1], [4, 2])
      val lr21_21_33 = SR.littlewoodRichardson testBudget ([2, 1], [2, 1], [3, 3])
      val lr21_21_222 = SR.littlewoodRichardson testBudget ([2, 1], [2, 1], [2, 2, 2])

      (* Identity: sum_{nu |- m+k} c^nu_{lam, mu} * f^nu = C(m+k, m) * f^lam * f^mu *)
      fun checkLrDimIdentity (lam, mu) =
        let
          val m = SR.partitionWeight lam
          val k = SR.partitionWeight mu
          val nus = SR.partitions (m + k)
          val lhs =
            List.foldl (fn (nu, acc) =>
              IntInf.+ (acc, IntInf.* (SR.littlewoodRichardson testBudget (lam, mu, nu),
                                       SR.hookLengthDimension nu))) (z 0) nus
          val rhs =
            IntInf.* (Comb.binomial (z (m + k), m),
              IntInf.* (SR.hookLengthDimension lam, SR.hookLengthDimension mu))
          val symOk =
            List.all (fn nu =>
              SR.littlewoodRichardson testBudget (lam, mu, nu) =
              SR.littlewoodRichardson testBudget (mu, lam, nu)) nus
        in
          lhs = rhs andalso symOk
        end

      (* Kronecker tests cross-checked against GAP 4.12.1 *)
      val s3Parts = SR.partitions 3
      val kron21_21_s3 = List.map (fn nu => SR.kroneckerCoeff testBudget ([2, 1], [2, 1], nu)) s3Parts

      val s4Parts = SR.partitions 4
      val kron22_22_s4 = List.map (fn nu => SR.kroneckerCoeff testBudget ([2, 2], [2, 2], nu)) s4Parts
      val kron31_31_s4 = List.map (fn nu => SR.kroneckerCoeff testBudget ([3, 1], [3, 1], nu)) s4Parts
      val kron31_22_s4 = List.map (fn nu => SR.kroneckerCoeff testBudget ([3, 1], [2, 2], nu)) s4Parts

      (* Check sum_nu g(lam, mu, nu) * f^nu = f^lam * f^mu on S_5 *)
      fun checkKronDim (lam, mu) =
        let
          val n = SR.partitionWeight lam
          val nus = SR.partitions n
          val lhs =
            List.foldl (fn (nu, acc) =>
              IntInf.+ (acc, IntInf.* (SR.kroneckerCoeff testBudget (lam, mu, nu),
                                       SR.hookLengthDimension nu))) (z 0) nus
          val rhs = IntInf.* (SR.hookLengthDimension lam, SR.hookLengthDimension mu)
        in
          lhs = rhs
        end
    in
      Expect.that ("branching-down-and-up-S0-to-S6",
        List.all checkBranching [0, 1, 2, 3, 4, 5, 6]);
      Expect.that ("LR-classic-values",
        lr21_21_321 = z 2 andalso lr21_21_42 = z 1 andalso
        lr21_21_33 = z 1 andalso lr21_21_222 = z 1 andalso
        SR.littlewoodRichardson testBudget ([2, 1], [2], [4, 2]) = z 0);
      Expect.that ("LR-dim-sum-and-symmetry",
        checkLrDimIdentity ([2, 1], [2, 1]) andalso
        checkLrDimIdentity ([3, 1], [2, 1]) andalso
        checkLrDimIdentity ([2, 2], [2, 1]));
      Expect.that ("Kronecker-GAP-4.12.1-S3-and-S4",
        kron21_21_s3 = [z 1, z 1, z 1] andalso
        kron22_22_s4 = [z 1, z 0, z 1, z 0, z 1] andalso
        kron31_31_s4 = [z 1, z 1, z 1, z 1, z 0] andalso
        kron31_22_s4 = [z 0, z 1, z 0, z 1, z 0]);
      Expect.that ("Kronecker-dim-identity-S5",
        checkKronDim ([3, 2], [3, 2]) andalso checkKronDim ([3, 1, 1], [3, 2]))
    end

  fun testYoungFormsAndSpechtModules () : unit =
    let
      val qRing = #ring RC.ratFieldCtx
      val zRing = RC.intRingCtx
      val gf2Ctx = FiniteField.fieldCtx (FiniteField.init (z 2, 1))
      val gf3Ctx = FiniteField.fieldCtx (FiniteField.init (z 3, 1))
      val gf5Ctx = FiniteField.fieldCtx (FiniteField.init (z 5, 1))

      (* Verify Coxeter relations, homomorphism law, and traces = Murnaghan-Nakayama on ALL classes *)
      fun verifyAllClasses (n : int, lam : SR.partition) : bool =
        let
          val classes = SR.partitions n
          val classPerms = List.map canonicalPermOfType classes
          val semiRep = SR.youngSeminormal testBudget lam
          val natRep = SR.youngNatural testBudget lam
          val f2Rep = SR.spechtOverField testBudget (gf2Ctx, lam)
          val f3Rep = SR.spechtOverField testBudget (gf3Ctx, lam)
          val f5Rep = SR.spechtOverField testBudget (gf5Ctx, lam)

          val coxOk =
            SR.verifySymmetricRelations qRing semiRep andalso
            SR.verifySymmetricRelations zRing natRep andalso
            SR.verifySymmetricRelations (#ring gf2Ctx) f2Rep andalso
            SR.verifySymmetricRelations (#ring gf3Ctx) f3Rep andalso
            SR.verifySymmetricRelations (#ring gf5Ctx) f5Rep

          (* Check traces against Murnaghan-Nakayama on every conjugacy class *)
          val tracesOk =
            List.all (fn (mu, p) =>
              let
                val chi = SR.murnaghanNakayama (lam, mu)
                val trSemi = matTrace qRing (#evalPerm semiRep p)
                val trNat = matTrace zRing (#evalPerm natRep p)
                val trF2 = matTrace (#ring gf2Ctx) (#evalPerm f2Rep p)
                val trF3 = matTrace (#ring gf3Ctx) (#evalPerm f3Rep p)
              in
                trSemi = R.fromIntInf chi andalso
                trNat = chi andalso
                #equal (#ring gf2Ctx) (trF2, #fromInt (#ring gf2Ctx) chi) andalso
                #equal (#ring gf3Ctx) (trF3, #fromInt (#ring gf3Ctx) chi)
              end) (ListPair.zip (classes, classPerms))

          (* Check homomorphism law `eval(p * q) = eval(p) * eval(q)` on nontrivial pairs *)
          val pA = if n >= 3 then Perm.fromCycles (n, [[1, 2, 3]]) else Perm.identity n
          val pB = if n >= 4 then Perm.fromCycles (n, [[1, 2], [3, 4]]) else if n >= 2 then Perm.fromCycles (n, [[1, 2]]) else Perm.identity n
          val pAB = Perm.compose (pA, pB)
          val homOk =
            matEqual qRing (#evalPerm semiRep pAB, MatCtx.mul qRing (#evalPerm semiRep pA, #evalPerm semiRep pB)) andalso
            matEqual zRing (#evalPerm natRep pAB, MatCtx.mul zRing (#evalPerm natRep pA, #evalPerm natRep pB)) andalso
            matEqual (#ring gf2Ctx) (#evalPerm f2Rep pAB, MatCtx.mul (#ring gf2Ctx) (#evalPerm f2Rep pA, #evalPerm f2Rep pB)) andalso
            matEqual (#ring gf3Ctx) (#evalPerm f3Rep pAB, MatCtx.mul (#ring gf3Ctx) (#evalPerm f3Rep pA, #evalPerm f3Rep pB))
        in
          coxOk andalso tracesOk andalso homOk
        end

      (* Verify Young's Orthogonal Form over AlgClosure: symmetric generators, Coxeter, traces *)
      fun verifyOrthogonal (n : int, lam : SR.partition) : bool =
        let
          val ac0 = AlgClosure.init (#math testBudget, RC.ratFieldCtx)
          val (ac1, orthRep) = SR.youngOrthogonal testBudget (ac0, lam)
          val acRing = algClosureRingCtx ac1
          val coxOk = SR.verifySymmetricRelations acRing orthRep
          val symOk = Vector.all (isSymmetricMat acRing) (#adjacentTranspositions orthRep)
          val classes = SR.partitions n
          val tracesOk =
            List.all (fn mu =>
              let
                val p = canonicalPermOfType mu
                val chi = SR.murnaghanNakayama (lam, mu)
                val tr = matTrace acRing (#evalPerm orthRep p)
              in
                #2 (AlgClosure.equal (ac1, tr, AlgClosure.fromBase (ac1, R.fromIntInf chi)))
              end) classes
        in
          coxOk andalso symOk andalso tracesOk
        end

      val allS3 = List.all (fn lam => verifyAllClasses (3, lam)) (SR.partitions 3)
      val allS4 = List.all (fn lam => verifyAllClasses (4, lam)) (SR.partitions 4)
      val allS5 = List.all (fn lam => verifyAllClasses (5, lam)) (SR.partitions 5)
      val orthS3 = List.all (fn lam => verifyOrthogonal (3, lam)) (SR.partitions 3)
      val orthS4 = List.all (fn lam => verifyOrthogonal (4, lam)) (SR.partitions 4)
      val orthS5 = List.all (fn lam => verifyOrthogonal (5, lam)) [[5], [4, 1], [3, 2], [3, 1, 1], [2, 2, 1]]
      val edgeS0S1 = verifyAllClasses (0, []) andalso verifyAllClasses (1, [1]) andalso verifyOrthogonal (1, [1])
    in
      Expect.that ("Young-seminormal-natural-Fp-all-S3", allS3);
      Expect.that ("Young-seminormal-natural-Fp-all-S4", allS4);
      Expect.that ("Young-seminormal-natural-Fp-all-S5", allS5);
      Expect.that ("Young-orthogonal-symmetric-Coxeter-traces-S3-S4", orthS3 andalso orthS4);
      Expect.that ("Young-orthogonal-symmetric-Coxeter-traces-S5", orthS5);
      Expect.that ("Young-edge-S0-S1", edgeS0S1)
    end

  fun testAlternatingGroupSplitting () : unit =
    let
      (* A_3: [2, 1] splits into 1D irreps with (-1 +/- sqrt(-3))/2 on (1,2,3) *)
      val p3 = Perm.fromCycles (3, [[1, 2, 3]])
      val p3Inv = Perm.fromCycles (3, [[1, 3, 2]])
      val sp3 = SR.altCharacterSplit ([2, 1], p3)
      val sp3Inv = SR.altCharacterSplit ([2, 1], p3Inv)

      val ac0 = AlgClosure.init (#math testBudget, RC.ratFieldCtx)
      val alt3 = SR.altRepresentation testBudget (ac0, [2, 1])
      val ac3Ring = algClosureRingCtx (#closure alt3)
      val (r3a, r3b) =
        case #reps alt3 of
          [a, b] => (a, b)
        | _ => Expect.fail "A_3 [2,1] did not return 2 split reps"
      val tr3a = matTrace ac3Ring (#evalPerm r3a p3)
      val tr3b = matTrace ac3Ring (#evalPerm r3b p3)
      (* Verify tr3a and tr3b satisfy t^2 + t + 1 = 0 and sum to -1 *)
      val sum3 = AlgClosure.add (#closure alt3, tr3a, tr3b)
      val prod3 = AlgClosure.mul (#closure alt3, tr3a, tr3b)

      (* A_4: [2, 2] splits into two 1D irreps; [3, 1] stays irreducible dim 3 *)
      val p4_3 = Perm.fromCycles (4, [[1, 2, 3]])
      val sp4_22 = SR.altCharacterSplit ([2, 2], p4_3)
      val sp4_31 = SR.altCharacterSplit ([3, 1], p4_3)

      (* A_5: [3, 1, 1] splits into TWO 3-dimensional irreps with (1 +/- sqrt(5))/2 on 5-cycles! *)
      val p5a = Perm.fromCycles (5, [[1, 2, 3, 4, 5]])
      val p5b = Perm.fromCycles (5, [[1, 2, 3, 5, 4]])
      val p5_3 = Perm.fromCycles (5, [[1, 2, 3]])
      val p5_22 = Perm.fromCycles (5, [[1, 2], [3, 4]])
      val p5_id = Perm.identity 5
      val sp5a = SR.altCharacterSplit ([3, 1, 1], p5a)
      val sp5b = SR.altCharacterSplit ([3, 1, 1], p5b)
      val sp5_id = SR.altCharacterSplit ([3, 1, 1], p5_id)
      val sp5_22 = SR.altCharacterSplit ([3, 1, 1], p5_22)

      val alt5 = SR.altRepresentation testBudget (ac0, [3, 1, 1])
      val ac5 = #closure alt5
      val ac5Ring = algClosureRingCtx ac5
      val (r5a, r5b) =
        case #reps alt5 of
          [a, b] => (a, b)
        | _ => Expect.fail "A_5 [3,1,1] did not return 2 split reps"

      (* Check homomorphism law on A_5 for both 3D reps *)
      val p5Comp = Perm.compose (p5a, p5_3)
      val hom5Ok =
        matEqual ac5Ring (#evalPerm r5a p5Comp, MatCtx.mul ac5Ring (#evalPerm r5a p5a, #evalPerm r5a p5_3)) andalso
        matEqual ac5Ring (#evalPerm r5b p5Comp, MatCtx.mul ac5Ring (#evalPerm r5b p5a, #evalPerm r5b p5_3))

      (* Check exact traces on all 5 conjugacy classes of A_5 *)
      val tr5a_id = matTrace ac5Ring (#evalPerm r5a p5_id)
      val tr5a_22 = matTrace ac5Ring (#evalPerm r5a p5_22)
      val tr5a_3 = matTrace ac5Ring (#evalPerm r5a p5_3)
      val tr5a_5a = matTrace ac5Ring (#evalPerm r5a p5a)
      val tr5b_5a = matTrace ac5Ring (#evalPerm r5b p5a)
      val tr5a_5b = matTrace ac5Ring (#evalPerm r5a p5b)
      (* Golden ratio minimal polynomial: t^2 - t - 1 = 0, sum = 1, prod = -1, distinct on 5a vs 5b *)
      val sum5a = AlgClosure.add (ac5, tr5a_5a, tr5b_5a)
      val prod5a = AlgClosure.mul (ac5, tr5a_5a, tr5b_5a)
      val diff5ab = AlgClosure.sub (ac5, tr5a_5a, tr5a_5b)
      val minPoly5Ok =
        #2 (AlgClosure.equal (ac5, sum5a, AlgClosure.one ac5)) andalso
        #2 (AlgClosure.equal (ac5, prod5a, AlgClosure.fromBase (ac5, qI (~1)))) andalso
        not (#2 (AlgClosure.isZero (ac5, diff5ab))) andalso
        #2 (AlgClosure.equal (ac5, tr5a_5b, tr5b_5a))

      (* Unsplit A_5 representation [3, 2] *)
      val alt5Unsplit = SR.altRepresentation testBudget (ac0, [3, 2])

      (* A_6 [3, 2, 1] split character check against GAP 4.12.1 *)
      val p6_5 = Perm.fromCycles (6, [[1, 2, 3, 4, 5]])
      val sp6 = SR.altCharacterSplit ([3, 2, 1], p6_5)
      val sp6Id = SR.altCharacterSplit ([3, 2, 1], Perm.identity 6)
    in
      Expect.that ("A3-split-character-and-rep",
        #isSplit sp3 andalso #radicand (#plusVal sp3) = z (~3) andalso
        #ratPart (#plusVal sp3) = q (~1, 2) andalso
        #sqrtPart (#plusVal sp3) = q (1, 2) andalso
        #sqrtPart (#minusVal sp3) = q (~1, 2) andalso
        #sqrtPart (#plusVal sp3Inv) = q (~1, 2) andalso
        #isSplit alt3 andalso #dim r3a = 1 andalso #dim r3b = 1 andalso
        #2 (AlgClosure.equal (#closure alt3, sum3, AlgClosure.fromBase (#closure alt3, qI (~1)))) andalso
        #2 (AlgClosure.equal (#closure alt3, prod3, AlgClosure.one (#closure alt3))));
      Expect.that ("A4-split-and-unsplit",
        #isSplit sp4_22 andalso #radicand (#plusVal sp4_22) = z (~3) andalso
        not (#isSplit sp4_31) andalso #ratPart (#plusVal sp4_31) = qI 0);
      Expect.that ("A5-311-character-split-golden-ratio",
        #isSplit sp5a andalso #radicand (#plusVal sp5a) = z 5 andalso
        #ratPart (#plusVal sp5a) = q (1, 2) andalso
        #sqrtPart (#plusVal sp5a) = q (1, 2) andalso
        #sqrtPart (#minusVal sp5a) = q (~1, 2) andalso
        #sqrtPart (#plusVal sp5b) = q (~1, 2) andalso
        #ratPart (#plusVal sp5_id) = qI 3 andalso #sqrtPart (#plusVal sp5_id) = R.zero andalso
        #ratPart (#plusVal sp5_22) = qI (~1));
      Expect.that ("A5-311-explicit-3D-reps-and-traces",
        #isSplit alt5 andalso #dim r5a = 3 andalso #dim r5b = 3 andalso hom5Ok andalso
        #2 (AlgClosure.equal (ac5, tr5a_id, AlgClosure.fromBase (ac5, qI 3))) andalso
        #2 (AlgClosure.equal (ac5, tr5a_22, AlgClosure.fromBase (ac5, qI (~1)))) andalso
        #2 (AlgClosure.isZero (ac5, tr5a_3)) andalso minPoly5Ok);
      Expect.that ("A5-32-unsplit-5D",
        not (#isSplit alt5Unsplit) andalso List.length (#reps alt5Unsplit) = 1 andalso
        #dim (List.hd (#reps alt5Unsplit)) = 5);
      Expect.that ("A6-321-split-GAP-4.12.1",
        #isSplit sp6 andalso #radicand (#plusVal sp6) = z 5 andalso
        #ratPart (#plusVal sp6) = q (1, 2) andalso
        #ratPart (#plusVal sp6Id) = qI 8);
      expectMathError ("altCharacterSplit-odd-perm", E.Domain, fn () =>
        SR.altCharacterSplit ([3, 1, 1], Perm.fromCycles (5, [[1, 2]])));
      expectMathError ("altRep-odd-perm", E.Domain, fn () =>
        #evalPerm r5a (Perm.fromCycles (5, [[1, 2]])))
    end

  (* ===================================================================== *)
  (* Part 2: ModPGalRep (H102) Tests                                       *)
  (* ===================================================================== *)

  fun mkSeries (r : MG.kisin_ring, ints : int list) : MG.kisin_series =
    let val gr = MG.kisinCoeffRing r
    in MG.kisinFromCoeffs (r, Vector.fromList (List.map (fn k => GaloisRing.ofInt (gr, z k)) ints)) end

  fun kisinSerEq (a : MG.kisin_series, b : MG.kisin_series) : bool =
    MG.kisinToCoeffs a = MG.kisinToCoeffs b

  fun testKisinRingAndBkModules () : unit =
    let
      (* Unramified Breuil-Kisin ring W(F_25)[[u]] / (5^3, u^8) *)
      val rUr = MG.makeUnramifiedKisinRing {prime = z 5, inertiaDeg = 2, pPrec = 3, uPrec = 8}
      val grUr = MG.kisinCoeffRing rUr
      val tGen = GaloisRing.gen grUr
      val sA = MG.kisinFromCoeffs (rUr, Vector.fromList [tGen, GaloisRing.one grUr])
      val sB = MG.kisinFromCoeffs (rUr, Vector.fromList [GaloisRing.ofInt (grUr, z 2), tGen])
      val phiSum = MG.kisinFrobenius (rUr, MG.kisinAdd (rUr, sA, sB))
      val sumPhi = MG.kisinAdd (rUr, MG.kisinFrobenius (rUr, sA), MG.kisinFrobenius (rUr, sB))
      val phiProd = MG.kisinFrobenius (rUr, MG.kisinMul (rUr, sA, sB))
      val prodPhi = MG.kisinMul (rUr, MG.kisinFrobenius (rUr, sA), MG.kisinFrobenius (rUr, sB))

      (* Ramified Breuil-Kisin ring from Q_3[pi]/(pi^2 - 3) *)
      val lfRam = LocalField.fromIntPoly (z 3, IntPoly.fromDescCoeffs [z 1, z 0, z (~3)], PadicExt.FixedPrec 6)
      val rRam = MG.makeKisinRing {localField = lfRam, pPrec = 3, uPrec = 8}
      val eRam = MG.kisinEisenstein rRam

      (* Valid Breuil-Kisin modules over W(F_5)[[u]] / (5^3, u^10) *)
      val r5 = MG.makeUnramifiedKisinRing {prime = z 5, inertiaDeg = 1, pPrec = 3, uPrec = 10}
      val e5 = MG.kisinEisenstein r5 (* u + 5 *)
      val e5Sq = MG.kisinMul (r5, e5, e5)
      val s0 = mkSeries (r5, [])
      val s1 = mkSeries (r5, [1])
      val sU = mkSeries (r5, [0, 1])
      val s5 = mkSeries (r5, [5])

      val phiMat2 = Vector.fromList [
        Vector.fromList [s1, sU],
        Vector.fromList [s0, e5]
      ]
      val bk2 = MG.makeBkModule {ring = r5, rank = 2, height = 1, frobMat = phiMat2}

      (* Height-2 diagonal diag(1, E(u)^2) *)
      val phiMatH2 = Vector.fromList [
        Vector.fromList [s1, s0],
        Vector.fromList [s0, e5Sq]
      ]
      val bkH2 = MG.makeBkModule {ring = r5, rank = 2, height = 2, frobMat = phiMatH2}

      (* Ramified height-1 BK module: Phi = [[E_ram(u)]] *)
      val bkRam = MG.makeBkModule {
        ring = rRam, rank = 1, height = 1,
        frobMat = Vector.fromList [Vector.fromList [eRam]]
      }

      (* Semilinear basis change P = [[1 + u, 5], [u, 1 + 2*u]] and round-trip check *)
      val pCh = Vector.fromList [
        Vector.fromList [mkSeries (r5, [1, 1]), s5],
        Vector.fromList [sU, mkSeries (r5, [1, 2])]
      ]
      val bk2Ch = MG.bkChangeBasis (bk2, pCh)
      val bk2ChValid = MG.makeBkModule {
        ring = r5, rank = 2, height = 1, frobMat = MG.bkFrobMatrix bk2Ch
      }
      (* Check P * Phi = Phi' * phi(P) directly *)
      val phiPCh = Vector.map (fn row => Vector.map (fn s => MG.kisinFrobenius (r5, s)) row) pCh
      fun matMulK (a, b) =
        Vector.tabulate (2, fn i =>
          Vector.tabulate (2, fn j =>
            MG.kisinAdd (r5,
              MG.kisinMul (r5, Vector.sub (Vector.sub (a, i), 0), Vector.sub (Vector.sub (b, 0), j)),
              MG.kisinMul (r5, Vector.sub (Vector.sub (a, i), 1), Vector.sub (Vector.sub (b, 1), j)))))
      val lhsCh = matMulK (pCh, MG.bkFrobMatrix bk2)
      val rhsCh = matMulK (MG.bkFrobMatrix bk2Ch, phiPCh)
      val basisChangeExact =
        kisinSerEq (Vector.sub (Vector.sub (lhsCh, 0), 0), Vector.sub (Vector.sub (rhsCh, 0), 0)) andalso
        kisinSerEq (Vector.sub (Vector.sub (lhsCh, 0), 1), Vector.sub (Vector.sub (rhsCh, 0), 1)) andalso
        kisinSerEq (Vector.sub (Vector.sub (lhsCh, 1), 0), Vector.sub (Vector.sub (rhsCh, 1), 0)) andalso
        kisinSerEq (Vector.sub (Vector.sub (lhsCh, 1), 1), Vector.sub (Vector.sub (rhsCh, 1), 1))

      (* Etale phi-module base change and Newton slopes *)
      val phiMod2 = MG.bkToEtalePhiModule bk2
      val phiModH2 = MG.bkToEtalePhiModule bkH2
      val phiModRam = MG.bkToEtalePhiModule bkRam
      val slopes2 = MG.phiNewtonSlopes phiMod2
      val slopesH2 = MG.phiNewtonSlopes phiModH2
      val slopesRam = MG.phiNewtonSlopes phiModRam

      (* Companion etale phi-module [[0, u^3], [1, 0]] -> fractional slope (3/2, 2) *)
      val ff5 = FiniteField.init (z 5, 1)
      val ff5Ring = #ring (FiniteField.fieldCtx ff5)
      val ps0 = PowerSeries.zero 10
      val ps1 = PowerSeries.fromPoly ff5Ring (Vector.fromList [FiniteField.one ff5], 10)
      val psU3 = PowerSeries.fromCoeffs ff5Ring {
        valuation = 3,
        coeffs = Vector.tabulate (7, fn i => if i = 0 then FiniteField.one ff5 else FiniteField.zero ff5)
      }
      val phiFrac = MG.makeEtalePhiModule {
        residueField = ff5, uPrec = 10, rank = 2,
        frobMat = Vector.fromList [
          Vector.fromList [ps0, psU3],
          Vector.fromList [ps1, ps0]
        ]
      }
      val slopesFrac = MG.phiNewtonSlopes phiFrac
      val phiDirSum = MG.phiDirectSum (phiMod2, phiFrac)
      val phiTen = MG.phiTensor (phiMod2, phiFrac)
      val phiD = MG.phiDual phiMod2
      val slopesSum = MG.phiNewtonSlopes phiDirSum
      val slopesTen = MG.phiNewtonSlopes phiTen
      val slopesDual = MG.phiNewtonSlopes phiD
    in
      Expect.that ("kisin-ring-props-and-frobenius-hom",
        MG.kisinPrime rUr = z 5 andalso MG.kisinInertiaDeg rUr = 2 andalso MG.kisinRamIndex rUr = 1 andalso
        kisinSerEq (phiSum, sumPhi) andalso kisinSerEq (phiProd, prodPhi) andalso
        MG.kisinPrime rRam = z 3 andalso MG.kisinRamIndex rRam = 2 andalso
        Vector.length (MG.kisinToCoeffs eRam) = 3);
      Expect.that ("bk-modules-valid-and-basis-change",
        MG.bkRank bk2 = 2 andalso MG.bkHeight bk2 = 1 andalso
        MG.bkHeight bkH2 = 2 andalso MG.bkRank bk2ChValid = 2 andalso basisChangeExact);
      Expect.that ("etale-phi-modules-and-Newton-slopes",
        MG.phiRank phiMod2 = 2 andalso
        slopes2 = [(qI 0, 1), (qI 1, 1)] andalso
        slopesH2 = [(qI 0, 1), (qI 2, 1)] andalso
        slopesRam = [(qI 2, 1)] andalso
        slopesFrac = [(q (3, 2), 2)] andalso
        slopesSum = [(qI 0, 1), (qI 1, 1), (q (3, 2), 2)] andalso
        slopesTen = [(q (3, 2), 2), (q (5, 2), 2)] andalso
        slopesDual = [(qI (~1), 1), (qI 0, 1)]);
      (* Strict height / invertibility rejections *)
      expectMathError ("bk-reject-det-ok-but-height-2-declared-1", E.Domain, fn () =>
        MG.makeBkModule {ring = r5, rank = 2, height = 1, frobMat = phiMatH2});
      expectMathError ("bk-reject-u-fails-pPrec2-divisibility", E.Domain, fn () =>
        MG.makeBkModule {
          ring = r5, rank = 1, height = 1,
          frobMat = Vector.fromList [Vector.fromList [sU]]
        });
      expectMathError ("bk-reject-p-not-finite-height", E.Domain, fn () =>
        MG.makeBkModule {
          ring = r5, rank = 1, height = 1,
          frobMat = Vector.fromList [Vector.fromList [s5]]
        });
      expectMathError ("bk-reject-singular-basis-change", E.Singular, fn () =>
        MG.bkChangeBasis (bk2, Vector.fromList [
          Vector.fromList [sU, s0],
          Vector.fromList [s0, s1]
        ]));
      expectMathError ("etale-reject-singular", E.Singular, fn () =>
        MG.makeEtalePhiModule {
          residueField = ff5, uPrec = 6, rank = 2,
          frobMat = Vector.fromList [
            Vector.fromList [ps1, ps0],
            Vector.fromList [ps0, ps0]
          ]
        })
    end

  fun testWachAndFontaineLaffaille () : unit =
    let
      (* Build Berger's textbook rank-1 cyclotomic Wach module Z_p(-1) for p = 3 and p = 5:
         q(pi) = ((1+pi)^p - 1)/pi, G = c^{-1} * ((1+pi)^c - 1)/pi with c = 1 + p. *)
      fun buildCyclotomicWach (pInt : int, pPrec : int, uPrec : int) =
        let
          val p = z pInt
          val rTmp = MG.makeUnramifiedKisinRing {prime = p, inertiaDeg = 1, pPrec = pPrec, uPrec = uPrec}
          val gr = MG.kisinCoeffRing rTmp
          val qRow = Comb.binomialRow pInt
          val qSer = MG.kisinFromCoeffs (rTmp,
            Vector.tabulate (pInt, fn j => GaloisRing.ofInt (gr, Vector.sub (qRow, j + 1))))
          val cInt = 1 + pInt
          val cInv =
            case GaloisRing.invOpt (gr, GaloisRing.ofInt (gr, z cInt)) of
              SOME inv => inv
            | NONE => Expect.fail "1 + p not invertible"
          val cRow = Comb.binomialRow cInt
          val gSer = MG.kisinFromCoeffs (rTmp,
            Vector.tabulate (cInt, fn j =>
              GaloisRing.mul (gr, cInv, GaloisRing.ofInt (gr, Vector.sub (cRow, j + 1)))))
          val w = MG.makeWachModule {
            prime = p, inertiaDeg = 1, pPrec = pPrec, uPrec = uPrec,
            rank = 1, height = 1,
            frobMat = Vector.fromList [Vector.fromList [qSer]],
            gammaMat = Vector.fromList [Vector.fromList [gSer]]
          }
        in
          (rTmp, qSer, gSer, w)
        end

      val (_, _, _, w3) = buildCyclotomicWach (3, 3, 12)
      val (r5Tmp, q5, g5, w5) = buildCyclotomicWach (5, 3, 14)

      val bkW3 = MG.wachToBkModule w3
      val bkW5 = MG.wachToBkModule w5
      val phiW3 = MG.bkToEtalePhiModule bkW3
      val phiW5 = MG.bkToEtalePhiModule bkW5

      (* Rank-2 Wach module: Z_5(0) (+) Z_5(-1) *)
      val s0 = mkSeries (r5Tmp, [])
      val s1 = mkSeries (r5Tmp, [1])
      val s2 = mkSeries (r5Tmp, [2])
      val w5Rank2 = MG.makeWachModule {
        prime = z 5, inertiaDeg = 1, pPrec = 3, uPrec = 14,
        rank = 2, height = 1,
        frobMat = Vector.fromList [
          Vector.fromList [s2, s0],
          Vector.fromList [s0, q5]
        ],
        gammaMat = Vector.fromList [
          Vector.fromList [s1, s0],
          Vector.fromList [s0, g5]
        ]
      }

      (* Fontaine-Laffaille module over W(F_7)/(7^2), weights [0, 3] (spread 3 < 6) *)
      val gr7 = GaloisRing.init (z 7, 2, 1)
      fun gr7Mat rows =
        Vector.fromList (List.map (fn row =>
          Vector.fromList (List.map (fn x => GaloisRing.ofInt (gr7, z x)) row)) rows)
      val fl7 = MG.makeFontaineLaffaille {
        prime = z 7, inertiaDeg = 1, pPrec = 2, dim = 2,
        weights = [3, 0],
        phiDivMats = [gr7Mat [[2, 1], [~1, 0]]]
      }

      (* crystallineToFl: SOME for k <= p - 1, NONE for k = p and k = p + 1 *)
      val qp5 = Padic.makeField (z 5)
      fun mkCrysSpec (p : IntInf.int, k : int, apInt : int) : MG.crystalline_spec =
        let
          val qp = Padic.makeField p
          val pPow = Padic.pow (qp, Padic.fromInt (qp, p, 12), z (k - 1))
          val apP = Padic.fromInt (qp, z apInt, 12)
        in
          {
            prime = p,
            inertiaDeg = 1,
            hodgeTateWeights = [0, k - 1],
            frobCharPoly = Vector.fromList [pPow, Padic.neg (qp, apP), Padic.fromInt (qp, z 1, 12)],
            lInvariantOpt = NONE
          }
        end

      val flFromCrysOk = MG.crystallineToFl (mkCrysSpec (z 5, 4, 5))   (* spread 3 < 4 -> SOME *)
      val flFromCrysNone1 = MG.crystallineToFl (mkCrysSpec (z 5, 5, 5)) (* spread 4 >= 4 -> NONE *)
      val flFromCrysNone2 = MG.crystallineToFl (mkCrysSpec (z 5, 6, 5)) (* spread 5 >= 4 -> NONE *)
      val _ = qp5
    in
      Expect.that ("Wach-cyclotomic-p3-and-p5-compatible-and-bk-slopes",
        MG.verifyWachCompatibility w3 andalso MG.verifyWachCompatibility w5 andalso
        MG.verifyWachCompatibility w5Rank2 andalso
        MG.kisinRamIndex (MG.bkRing bkW3) = 2 andalso
        MG.kisinRamIndex (MG.bkRing bkW5) = 4 andalso
        MG.phiNewtonSlopes phiW3 = [(qI 2, 1)] andalso
        MG.phiNewtonSlopes phiW5 = [(qI 4, 1)] andalso
        MG.phiNewtonSlopes (MG.bkToEtalePhiModule (MG.wachToBkModule w5Rank2)) = [(qI 0, 1), (qI 4, 1)]);
      expectMathError ("Wach-reject-gamma-not-1-mod-pi", E.Domain, fn () =>
        MG.makeWachModule {
          prime = z 5, inertiaDeg = 1, pPrec = 2, uPrec = 10,
          rank = 1, height = 0,
          frobMat = Vector.fromList [Vector.fromList [s1]],
          gammaMat = Vector.fromList [Vector.fromList [s2]]
        });
      expectMathError ("Wach-reject-non-commuting-phi-gamma", E.Domain, fn () =>
        MG.makeWachModule {
          prime = z 5, inertiaDeg = 1, pPrec = 2, uPrec = 10,
          rank = 1, height = 1,
          frobMat = Vector.fromList [Vector.fromList [q5]],
          gammaMat = Vector.fromList [Vector.fromList [s1]]
        });
      Expect.that ("FL-admissible-and-weights",
        MG.flIsAdmissible fl7 andalso MG.flTameInertiaWeights fl7 = [0, 3]);
      Expect.that ("crystallineToFl-boundary",
        (case flFromCrysOk of
           SOME fl => MG.flIsAdmissible fl andalso MG.flTameInertiaWeights fl = [0, 3]
         | NONE => false) andalso
        not (Option.isSome flFromCrysNone1) andalso
        not (Option.isSome flFromCrysNone2));
      expectMathError ("FL-reject-spread-p-1", E.Domain, fn () =>
        MG.makeFontaineLaffaille {
          prime = z 7, inertiaDeg = 1, pPrec = 2, dim = 2,
          weights = [0, 6],
          phiDivMats = [gr7Mat [[1, 0], [0, 1]]]
        });
      expectMathError ("FL-reject-singular-phiDiv", E.Domain, fn () =>
        MG.makeFontaineLaffaille {
          prime = z 7, inertiaDeg = 1, pPrec = 2, dim = 2,
          weights = [0, 2],
          phiDivMats = [gr7Mat [[7, 0], [0, 1]]]
        })
    end

  fun testCrystallineSemistableAndWeilDeligne () : unit =
    let
      fun mkSpec (p : int, k : int, apInt : int) : MG.crystalline_spec =
        let
          val pI = z p
          val qp = Padic.makeField pI
          val pPow = Padic.pow (qp, Padic.fromInt (qp, pI, 16), z (k - 1))
          val apP = Padic.fromInt (qp, z apInt, 16)
        in
          {
            prime = pI,
            inertiaDeg = 1,
            hodgeTateWeights = [0, k - 1],
            frobCharPoly = Vector.fromList [pPow, Padic.neg (qp, apP), Padic.fromInt (qp, z 1, 16)],
            lInvariantOpt = NONE
          }
        end

      (* Test primes p = 5, 7, 11 across ordinary (v_p(a_p) = 0) and supersingular (v_p(a_p) > 0)
         including k = 2, k = 3, k = p - 1, k = p, and k = p + 1! *)
      fun verifyPrime (p : int) : bool =
        let
          val ff = FiniteField.init (z p, 1)
          fun ordCheck (k : int, ap : int) : bool =
            let
              val rep = MG.reduceCrystallineModP testBudget (mkSpec (p, k, ap))
              val cs = MG.repConstituents rep
              val expW = [0, (k - 1) mod (p - 1)]
              val sortedExp = if List.nth (expW, 0) <= List.nth (expW, 1) then expW else [List.nth (expW, 1), List.nth (expW, 0)]
              val aFp = FiniteField.ofInt (ff, z ap)
              val aInvFp = FiniteField.inv (ff, aFp)
            in
              MG.repPrime rep = z p andalso MG.repDim rep = 2 andalso
              not (MG.repIsIrreducible rep) andalso List.length cs = 2 andalso
              MG.repTameWeights rep = sortedExp andalso
              #unramifiedEigenvalue (List.nth (cs, 0)) = aFp andalso
              #unramifiedEigenvalue (List.nth (cs, 1)) = aInvFp andalso
              String.size (MG.repToString rep) > 0
            end

          fun ssCheck (k : int, ap : int, expectedW : int list) : bool =
            let
              val rep = MG.reduceCrystallineModP testBudget (mkSpec (p, k, ap))
              val cs = MG.repConstituents rep
            in
              MG.repPrime rep = z p andalso MG.repDim rep = 2 andalso
              MG.repIsIrreducible rep andalso List.length cs = 1 andalso
              #dim (List.hd cs) = 2 andalso
              MG.repTameWeights rep = expectedW andalso
              String.size (MG.repToString rep) > 0
            end
        in
          (* Ordinary cases *)
          ordCheck (2, 2) andalso ordCheck (3, 3) andalso
          ordCheck (p - 1, 2) andalso ordCheck (p, 2) andalso ordCheck (p + 1, 3) andalso
          (* Supersingular cases: 2 <= k <= p and k = p + 1 (both a_p = 0, p, p^2) *)
          ssCheck (2, 0, [0, 1]) andalso
          ssCheck (2, p, [0, 1]) andalso
          ssCheck (3, p, [0, 2]) andalso
          ssCheck (p - 1, p, [0, p - 2]) andalso
          ssCheck (p, p, [0, p - 1]) andalso
          ssCheck (p + 1, 0, [0, 1]) andalso
          ssCheck (p + 1, p, [0, 1]) andalso
          ssCheck (p + 1, p * p, [0, 1])
        end

      (* Berger-Li-Zhu beyond p + 1: p = 5, k = 8 (k - 1 = 7 = 2 + 5*1 -> [1, 2]), v_5(25) = 2 > floor(6/4) = 1 *)
      val blz5_8 = MG.reduceCrystallineModP testBudget (mkSpec (5, 8, 25))
      (* p = 5, k = 7 = p + 2, a_p = 25 (v_5 = 2 > 1): Ind(omega_2^6) splits into omega (+) omega *)
      val blz5_7_split = MG.reduceCrystallineModP testBudget (mkSpec (5, 7, 25))
      (* p = 5, k = 7 = p + 2, a_p = 15 (v_5 = 1, c_bar = 3): X^2 - 3X + 1 splits over F_25 *)
      val breuil5_7_v1 = MG.reduceCrystallineModP testBudget (mkSpec (5, 7, 15))

      (* 3-dimensional ordinary crystalline rep over Q_7: weights [0, 1, 3], eigenvalues 2, 3*7, 5*7^3 *)
      val qp7 = Padic.makeField (z 7)
      val cp3d =
        let
          val r1 = Padic.fromInt (qp7, z 2, 16)
          val r2 = Padic.fromInt (qp7, z (3 * 7), 16)
          val r3 = Padic.fromInt (qp7, z (5 * 343), 16)
          val s1 = Padic.add (qp7, r1, Padic.add (qp7, r2, r3))
          val s2 = Padic.add (qp7, Padic.mul (qp7, r1, r2),
                     Padic.add (qp7, Padic.mul (qp7, r1, r3), Padic.mul (qp7, r2, r3)))
          val s3 = Padic.mul (qp7, r1, Padic.mul (qp7, r2, r3))
        in
          Vector.fromList [Padic.neg (qp7, s3), s2, Padic.neg (qp7, s1), Padic.fromInt (qp7, z 1, 16)]
        end
      val rep3d = MG.reduceCrystallineModP testBudget {
        prime = z 7, inertiaDeg = 1, hodgeTateWeights = [0, 1, 3],
        frobCharPoly = cp3d, lInvariantOpt = NONE
      }

      (* Semistable mod-p reductions: Tate curve k = 2 and Breuil-Mezard k = 4 at p = 5 *)
      val qp5 = Padic.makeField (z 5)
      fun mkSemiSpec (p : int, k : int, cInt : int, lVal : Padic.t) : MG.crystalline_spec =
        let
          val pI = z p
          val qp = Padic.makeField pI
          val m = (k - 2) div 2
          val alpha = Padic.mul (qp, Padic.fromInt (qp, z cInt, 16),
                        Padic.pow (qp, Padic.fromInt (qp, pI, 16), z m))
          val beta = Padic.mul (qp, alpha, Padic.fromInt (qp, pI, 16))
          val tr = Padic.add (qp, alpha, beta)
          val detV = Padic.mul (qp, alpha, beta)
        in
          {
            prime = pI, inertiaDeg = 1, hodgeTateWeights = [0, k - 1],
            frobCharPoly = Vector.fromList [detV, Padic.neg (qp, tr), Padic.fromInt (qp, z 1, 16)],
            lInvariantOpt = SOME lVal
          }
        end
      val semiK2 = MG.reduceSemistableModP testBudget (mkSemiSpec (5, 2, 1, Padic.fromInt (qp5, z 5, 16)))
      val semiK4LargeL = MG.reduceSemistableModP testBudget (mkSemiSpec (5, 4, 1, Padic.fromRat (qp5, q (1, 5), 16)))
      val semiK4CritL = MG.reduceSemistableModP testBudget (mkSemiSpec (5, 4, 1, Padic.fromInt (qp5, z 2, 16)))
      val semiK4SmallL = MG.reduceSemistableModP testBudget (mkSemiSpec (5, 4, 1, Padic.fromInt (qp5, z 25, 16)))
      val semiK4ZeroL = MG.reduceSemistableModP testBudget (mkSemiSpec (5, 4, 1, Padic.zero (qp5, 16)))

      (* Pillar 5 LocalGalRep -> crystalline_spec -> modp_gal_rep bridge *)
      val wdOrd = LocalGalRep.principalSeries (
        LocalGalRep.unramifiedCharRat (z 7, qI 2),
        LocalGalRep.unramifiedCharRat (z 7, q (7, 2)))
      val specFromWdOrd = MG.fromWeilDeligneSpec {wdRep = wdOrd, hodgeTateWeights = [0, 1]}
      val repFromWdOrd = MG.reduceCrystallineModP testBudget specFromWdOrd

      val wdSteinberg = LocalGalRep.steinberg (z 5, 2)
      val specFromWdSt = MG.fromWeilDeligneSpec {wdRep = wdSteinberg, hodgeTateWeights = [0, 1]}
      val repFromWdSt = MG.reduceSemistableModP testBudget specFromWdSt
    in
      Expect.that ("crystalline-mod-p-p5-p7-p11-ordinary-and-supersingular-incl-p+1",
        verifyPrime 5 andalso verifyPrime 7 andalso verifyPrime 11);
      Expect.that ("BLZ-and-Breuil-beyond-p+1",
        MG.repIsIrreducible blz5_8 andalso MG.repTameWeights blz5_8 = [1, 2] andalso
        not (MG.repIsIrreducible blz5_7_split) andalso MG.repTameWeights blz5_7_split = [1, 1] andalso
        not (MG.repIsIrreducible breuil5_7_v1) andalso MG.repTameWeights breuil5_7_v1 = [1, 1]);
      Expect.that ("3D-ordinary-crystalline-Q7",
        MG.repDim rep3d = 3 andalso not (MG.repIsIrreducible rep3d) andalso
        List.length (MG.repConstituents rep3d) = 3 andalso
        MG.repTameWeights rep3d = [0, 1, 3]);
      Expect.that ("semistable-Tate-k2-and-Breuil-Mezard-k4",
        not (MG.repIsIrreducible semiK2) andalso MG.repTameWeights semiK2 = [0, 1] andalso
        MG.repIsIrreducible semiK4LargeL andalso MG.repTameWeights semiK4LargeL = [0, 3] andalso
        not (MG.repIsIrreducible semiK4CritL) andalso MG.repTameWeights semiK4CritL = [1, 2] andalso
        MG.repIsIrreducible semiK4SmallL andalso MG.repTameWeights semiK4SmallL = [1, 2] andalso
        MG.repIsIrreducible semiK4ZeroL andalso MG.repTameWeights semiK4ZeroL = [1, 2]);
      Expect.that ("fromWeilDeligneSpec-crystalline-and-Steinberg",
        not (Option.isSome (#lInvariantOpt specFromWdOrd)) andalso
        not (MG.repIsIrreducible repFromWdOrd) andalso MG.repTameWeights repFromWdOrd = [0, 1] andalso
        Option.isSome (#lInvariantOpt specFromWdSt) andalso
        not (MG.repIsIrreducible repFromWdSt) andalso MG.repTameWeights repFromWdSt = [0, 1]);
      (* Error checks *)
      expectMathError ("BLZ-unsupported-slope", E.Unsupported, fn () =>
        MG.reduceCrystallineModP testBudget (mkSpec (5, 8, 5)));
      expectMathError ("weak-admissibility-rejected", E.Domain, fn () =>
        MG.reduceCrystallineModP testBudget {
          prime = z 5, inertiaDeg = 1, hodgeTateWeights = [0, 2],
          frobCharPoly = Vector.fromList [
            Padic.fromInt (qp5, z 5, 12), (* v_5(det) = 1 <> 0 + 2 *)
            Padic.fromInt (qp5, z 0, 12),
            Padic.fromInt (qp5, z 1, 12)
          ],
          lInvariantOpt = NONE
        });
      expectMathError ("fromWeilDeligneSpec-dim-mismatch", E.Domain, fn () =>
        MG.fromWeilDeligneSpec {wdRep = wdOrd, hodgeTateWeights = [0]})
    end

  fun testExtendedEdgeCasesAndOrthogonality () : unit =
    let
      (* 1. Full A_5 (60 elements) character orthogonality of explicit 3D altRepresentation reps *)
      val ac0 = AlgClosure.init (#math testBudget, RC.ratFieldCtx)
      val alt5 = SR.altRepresentation testBudget (ac0, [3, 1, 1])
      val ac5 = #closure alt5
      val ac5Ring = algClosureRingCtx ac5
      val (r5a, r5b) =
        case #reps alt5 of
          [a, b] => (a, b)
        | _ => Expect.fail "A_5 [3,1,1] did not split"

      fun sumA5 (k : int, sqA, sqB, cross) =
        if k >= 120 then (sqA, sqB, cross)
        else
          let val p = Perm.numToPerm (5, z k)
          in
            if Perm.sign p <> 1 then sumA5 (k + 1, sqA, sqB, cross)
            else
              let
                val ta = matTrace ac5Ring (#evalPerm r5a p)
                val tb = matTrace ac5Ring (#evalPerm r5b p)
                (* Characters of A_5 are real-valued (Q(sqrt(5))), so chi(g^-1) = chi(g) *)
                val sqA' = AlgClosure.add (ac5, sqA, AlgClosure.mul (ac5, ta, ta))
                val sqB' = AlgClosure.add (ac5, sqB, AlgClosure.mul (ac5, tb, tb))
                val cross' = AlgClosure.add (ac5, cross, AlgClosure.mul (ac5, ta, tb))
              in
                sumA5 (k + 1, sqA', sqB', cross')
              end
          end
      val (ipAA, ipBB, ipAB) = sumA5 (0, AlgClosure.zero ac5, AlgClosure.zero ac5, AlgClosure.zero ac5)
      val sixtyAc = AlgClosure.fromBase (ac5, qI 60)
      val a5FullOrthOk =
        #2 (AlgClosure.equal (ac5, ipAA, sixtyAc)) andalso
        #2 (AlgClosure.equal (ac5, ipBB, sixtyAc)) andalso
        #2 (AlgClosure.isZero (ac5, ipAB))

      (* 2. S_6 high-dim Specht reps: [4, 2] (dim 9) and [3, 2, 1] (dim 16) *)
      val qRing = #ring RC.ratFieldCtx
      val zRing = RC.intRingCtx
      val semi42 = SR.youngSeminormal testBudget [4, 2]
      val nat42 = SR.youngNatural testBudget [4, 2]
      val semi321 = SR.youngSeminormal testBudget [3, 2, 1]
      val nat321 = SR.youngNatural testBudget [3, 2, 1]
      val p6_33 = Perm.fromCycles (6, [[1, 2, 3], [4, 5, 6]])
      val p6_51 = Perm.fromCycles (6, [[1, 2, 3, 4, 5]])
      val s6SpechtOk =
        #dim semi42 = 9 andalso #dim semi321 = 16 andalso
        SR.verifySymmetricRelations qRing semi42 andalso
        SR.verifySymmetricRelations zRing nat42 andalso
        SR.verifySymmetricRelations qRing semi321 andalso
        SR.verifySymmetricRelations zRing nat321 andalso
        matTrace zRing (#evalPerm nat321 p6_33) = z (~2) andalso
        matTrace qRing (#evalPerm semi321 p6_33) = qI (~2) andalso
        matTrace zRing (#evalPerm nat321 p6_51) = z 1 andalso
        matTrace qRing (#evalPerm semi42 p6_51) = qI (~1)

      (* 3. ModPGalRep: non-constant unit BK module at pPrec=4, non-tight height bound, phiDual involution *)
      val r5p4 = MG.makeUnramifiedKisinRing {prime = z 5, inertiaDeg = 1, pPrec = 4, uPrec = 8}
      val e5 = MG.kisinEisenstein r5p4
      val unitSer = mkSeries (r5p4, [1, 2]) (* 1 + 2u *)
      val eTimesUnit = MG.kisinMul (r5p4, e5, unitSer)
      val uTimesUnit = MG.kisinMul (r5p4, mkSeries (r5p4, [0, 1]), unitSer)
      val bkUnit = MG.makeBkModule {
        ring = r5p4, rank = 1, height = 1,
        frobMat = Vector.fromList [Vector.fromList [eTimesUnit]]
      }
      val bkNonTight = MG.makeBkModule {
        ring = r5p4, rank = 1, height = 2,
        frobMat = Vector.fromList [Vector.fromList [e5]]
      }
      val phi1 = MG.bkToEtalePhiModule bkUnit
      val phi1DD = MG.phiDual (MG.phiDual phi1)
      val dualInvOk =
        MG.phiNewtonSlopes phi1 = [(qI 1, 1)] andalso
        MG.phiNewtonSlopes (MG.phiDual phi1) = [(qI (~1), 1)] andalso
        MG.phiNewtonSlopes phi1DD = [(qI 1, 1)]

      (* 4. ModPGalRep: twisted weights [2, 4] with non-square det unit, p = 2 boundary, cyclotomicChar WD lift *)
      val qp5 = Padic.makeField (z 5)
      val specTwisted : MG.crystalline_spec = {
        prime = z 5,
        inertiaDeg = 1,
        hodgeTateWeights = [2, 4],
        frobCharPoly = Vector.fromList [
          Padic.mul (qp5, Padic.fromInt (qp5, z 2, 16), Padic.pow (qp5, Padic.fromInt (qp5, z 5, 16), z 6)),
          Padic.neg (qp5, Padic.pow (qp5, Padic.fromInt (qp5, z 5, 16), z 3)),
          Padic.fromInt (qp5, z 1, 16)
        ],
        lInvariantOpt = NONE
      }
      val repTwisted = MG.reduceCrystallineModP testBudget specTwisted
      val cTwist = List.hd (MG.repConstituents repTwisted)
      val ff25 = #residueField cTwist
      val cSq = FiniteField.mul (ff25, #unramifiedEigenvalue cTwist, #unramifiedEigenvalue cTwist)

      (* p = 2, k = 3 = p + 1, a_2 = 2 -> irreducible Ind(omega_2) *)
      val qp2 = Padic.makeField (z 2)
      val repP2 = MG.reduceCrystallineModP testBudget {
        prime = z 2, inertiaDeg = 1, hodgeTateWeights = [0, 2],
        frobCharPoly = Vector.fromList [
          Padic.fromInt (qp2, z 4, 16),
          Padic.fromInt (qp2, z (~2), 16),
          Padic.fromInt (qp2, z 1, 16)
        ],
        lInvariantOpt = NONE
      }

      (* LocalGalRep.cyclotomicChar (7, 1) -> 1D weight-1 crystalline rep -> omega *)
      val wdCyc = LocalGalRep.cyclotomicChar (z 7, 1)
      val repCyc = MG.reduceCrystallineModP testBudget
        (MG.fromWeilDeligneSpec {wdRep = wdCyc, hodgeTateWeights = [1]})

      (* Rectangular Fontaine-Laffaille block phiDivMats *)
      val gr7 = GaloisRing.init (z 7, 2, 1)
      val flRect = MG.makeFontaineLaffaille {
        prime = z 7, inertiaDeg = 1, pPrec = 2, dim = 2,
        weights = [0, 2],
        phiDivMats = [
          Vector.fromList [Vector.fromList [GaloisRing.one gr7, GaloisRing.zero gr7]],
          Vector.fromList [Vector.fromList [GaloisRing.zero gr7, GaloisRing.one gr7]]
        ]
      }
    in
      Expect.that ("A5-full-60-element-character-orthogonality", a5FullOrthOk);
      Expect.that ("S6-dim9-and-dim16-Specht-Coxeter-and-traces", s6SpechtOk);
      Expect.that ("BK-unit-pPrec4-nonTight-and-phiDual-involution",
        MG.bkHeight bkUnit = 1 andalso MG.bkHeight bkNonTight = 2 andalso dualInvOk);
      expectMathError ("BK-reject-u-times-unit-at-pPrec4", E.Domain, fn () =>
        MG.makeBkModule {
          ring = r5p4, rank = 1, height = 1,
          frobMat = Vector.fromList [Vector.fromList [uTimesUnit]]
        });
      Expect.that ("ModPGalRep-twisted-nonsquare-p2-cyclotomic-and-rect-FL",
        MG.repIsIrreducible repTwisted andalso MG.repTameWeights repTwisted = [2, 4] andalso
        FiniteField.degree ff25 = 2 andalso cSq = FiniteField.ofInt (ff25, z 2) andalso
        MG.repIsIrreducible repP2 andalso MG.repTameWeights repP2 = [0, 1] andalso
        MG.repDim repCyc = 1 andalso MG.repTameWeights repCyc = [1] andalso
        MG.flIsAdmissible flRect andalso MG.flTameInertiaWeights flRect = [0, 2])
    end

  val tests =
    Test.describe "math/rep/sym-modp-P2-M4b-M5b"
      [Test.it "sym-partitions-and-tableaux-H101" testPartitionsAndTableaux,
       Test.it "sym-murnaghan-nakayama-and-GAP-tables-H101" testMurnaghanNakayamaAndGapTables,
       Test.it "sym-branching-LR-and-Kronecker-H101" testBranchingLrAndKronecker,
       Test.it "sym-young-seminormal-natural-orthogonal-H101" testYoungFormsAndSpechtModules,
       Test.it "sym-alternating-group-splitting-H101" testAlternatingGroupSplitting,
       Test.it "modp-kisin-ring-bk-and-etale-phi-H102" testKisinRingAndBkModules,
       Test.it "modp-wach-and-fontaine-laffaille-H102" testWachAndFontaineLaffaille,
       Test.it "modp-crystalline-semistable-and-WD-H102" testCrystallineSemistableAndWeilDeligne,
       Test.it "extended-A5-orthogonality-S6-Specht-and-modp-edges" testExtendedEdgeCasesAndOrthogonality]
end

structure SymModpTestMain =
  Main (struct val name = "math/rep/sym-modp-P2-M4b-M5b" val tests = SymModpTest.tests end)
val () = SymModpTestMain.main ()
