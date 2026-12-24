(* libraries: test/unit test/property random rational tensor sparse *)
(* Black-box acceptance and property tests for SparseOrder:
   fill-reducing orderings (AMD, COLAMD, RCM, NestedDissection), Dulmage-Mendelsohn
   BTF (dmperm), Ruiz and MC64 equilibration, elimination trees, postorder,
   Gilbert-Ng-Peyton colCounts/rowCounts, topological reach, symbolic Cholesky/QR,
   and bandwidth/profile/permutation utilities. *)
structure SparseOrderTests =
struct
  structure E = SparseError
  structure D = TensorDtype
  structure T = Tensor
  structure SM = SparseMat
  structure SO = SparseOrder

  val check = Expect.that

  fun expectSparseErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.SparseError {code, ...} => code = expected | _ => false,
      f)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  (* 2D 5-point Laplacian grid on g x g nodes *)
  fun makeGrid2D (g : int) : SM.f64 =
    let
      val n = g * g
      fun idx (r, c) = r * g + c
      val entries = ref ([] : (int * int * real) list)
      fun add (i, j, v) = entries := (i, j, v) :: !entries
      fun loopR r =
        if r >= g then ()
        else
          let
            fun loopC c =
              if c >= g then ()
              else
                let
                  val u = idx (r, c)
                  val () = add (u, u, 4.0)
                  val () = if r + 1 < g then (add (u, idx (r + 1, c), ~1.0); add (idx (r + 1, c), u, ~1.0)) else ()
                  val () = if c + 1 < g then (add (u, idx (r, c + 1), ~1.0); add (idx (r, c + 1), u, ~1.0)) else ()
                in
                  loopC (c + 1)
                end
          in
            loopC 0;
            loopR (r + 1)
          end
    in
      loopR 0;
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
    end

  (* Arrowhead matrix: hub at index 0 connected to all nodes 1..n-1.
     Natural ordering suffers O(n^2) Cholesky fill; AMD/ND puts hub last for O(n) fill. *)
  fun makeArrowhead (n : int) : SM.f64 =
    let
      val diag = List.tabulate (n, fn i => (i, i, Real.fromInt (n + 2)))
      val spokes = List.concat (List.tabulate (n - 1, fn k =>
        let val i = k + 1 in [(0, i, ~1.0), (i, 0, ~1.0)] end))
    in
      SM.fromTriplets D.f64 {rows = n, cols = n, entries = diag @ spokes}
    end

  (* Dense symbolic upper-triangle Cholesky fill on symmetric pattern of A + A^T *)
  fun denseSymCholCounts (a : SM.f64) : int vector =
    let
      val n = SM.rows a
      val sym = Array2.array (n, n, false)
      fun markInput i =
        if i >= n then ()
        else
          (Array2.update (sym, i, i, true);
           List.app (fn (j, _) =>
             (Array2.update (sym, i, j, true);
              Array2.update (sym, j, i, true))) (SM.rowEntries (a, i));
           markInput (i + 1))
      val () = markInput 0
      fun elim k =
        if k >= n then ()
        else
          let
            fun collect (i, acc) =
              if i >= n then List.rev acc
              else if Array2.sub (sym, i, k) then collect (i + 1, i :: acc)
              else collect (i + 1, acc)
            val cols = collect (k + 1, [])
          in
            List.app (fn i =>
              List.app (fn j =>
                if j >= i then Array2.update (sym, j, i, true) else ()
              ) cols
            ) cols;
            elim (k + 1)
          end
      val () = elim 0
    in
      Vector.tabulate (n, fn c =>
        let
          fun cnt (r, acc) =
            if r >= n then acc
            else cnt (r + 1, if Array2.sub (sym, r, c) then acc + 1 else acc)
        in
          cnt (c, 0)
        end)
    end

  fun testFillReducingOrderings () =
    let
      val grid = makeGrid2D 7 (* 49 x 49 *)
      val arrow = makeArrowhead 24
      val rect = SM.fromTriplets D.f64 {
        rows = 5, cols = 8,
        entries = [(0, 0, 1.0), (0, 3, 2.0), (1, 1, 3.0), (1, 7, 4.0),
                   (2, 2, 5.0), (2, 4, 6.0), (3, 5, 7.0), (4, 6, 8.0), (4, 0, 9.0)]
      }

      (* Scrambled grid for RCM bandwidth reduction *)
      val nG = SM.rows grid
      val scramble = Vector.tabulate (nG, fn i => (i * 17 + 5) mod nG)
      val gridScrambled = SM.permute {rowPerm = SOME scramble, colPerm = SOME scramble} grid

      val pNat = SO.computeOrder SO.Natural grid
      val pAmd = SO.amdOrder grid
      val pCol = SO.colamdOrder rect
      val pRcm = SO.rcmOrder gridScrambled
      val pNd = SO.ndOrder grid
      val pUser = SO.computeOrder (SO.UserPerm (Vector.tabulate (nG, fn i => nG - 1 - i))) grid

      val invAmd = SO.invertPerm pAmd
      val gridRcm = SM.permute {rowPerm = SOME pRcm, colPerm = SOME pRcm} gridScrambled
      val bwScrambled = SO.bandwidth gridScrambled
      val bwRcm = SO.bandwidth gridRcm
      val profScrambled = SO.profile gridScrambled
      val profRcm = SO.profile gridRcm

      val arrowNat = SO.symbolicCholesky SO.Natural arrow
      val arrowAmd = SO.symbolicCholesky SO.Amd arrow
      val arrowNd = SO.symbolicCholesky SO.NestedDissection arrow

      (* Disconnected 2-component graph for RCM & ND *)
      val disconn = SM.blockDiag [makeGrid2D 3, makeGrid2D 3]
      val pDisRcm = SO.rcmOrder disconn
      val pDisNd = SO.ndOrder disconn
    in
      check ("all orderings produce valid permutations",
        SO.isValidPerm (nG, pNat)
        andalso SO.isValidPerm (nG, pAmd)
        andalso SO.isValidPerm (8, pCol)
        andalso SO.isValidPerm (nG, pRcm)
        andalso SO.isValidPerm (nG, pNd)
        andalso SO.isValidPerm (nG, pUser)
        andalso SO.isValidPerm (18, pDisRcm)
        andalso SO.isValidPerm (18, pDisNd));
      check ("invertPerm satisfies P[invP[i]] = i",
        List.all (fn x => x)
          (List.tabulate (nG, fn i => Vector.sub (pAmd, Vector.sub (invAmd, i)) = i)));
      check ("RCM reduces bandwidth and profile on scrambled 2D grid",
        #maxBw bwRcm < #maxBw bwScrambled
        andalso IntInf.< (profRcm, profScrambled));
      check ("AMD and ND dramatically reduce arrowhead fill vs Natural",
        #nnzL arrowAmd < #nnzL arrowNat
        andalso #nnzL arrowNd < #nnzL arrowNat
        andalso #nnzL arrowAmd <= 2 * 24);
      expectSparseErr ("amdOrder rejects rectangular", E.NotSquare,
        fn () => SO.amdOrder rect);
      expectSparseErr ("rcmOrder rejects rectangular", E.NotSquare,
        fn () => SO.rcmOrder rect);
      expectSparseErr ("ndOrder rejects rectangular", E.NotSquare,
        fn () => SO.ndOrder rect);
      expectSparseErr ("computeOrder UserPerm rejects duplicate index", E.InvalidOption,
        fn () => SO.computeOrder (SO.UserPerm (Vector.tabulate (nG, fn _ => 0))) grid);
      expectSparseErr ("invertPerm rejects out-of-range", E.IndexOutOfBounds,
        fn () => SO.invertPerm (Vector.fromList [0, 5, 1]))
    end

  fun testDmpermBtf () =
    let
      (* 3 irreducible diagonal blocks of sizes 2, 3, 2 in block-upper-triangular form,
         then randomly permuted on rows and columns. *)
      val b0 = [(0, 0, 1.0), (0, 1, 2.0), (1, 0, 3.0), (1, 1, 4.0)]
      val b1 = [(2, 2, 1.0), (2, 3, 1.0), (3, 3, 1.0), (3, 4, 1.0), (4, 2, 1.0), (4, 4, 1.0)]
      val b2 = [(5, 5, 2.0), (5, 6, 1.0), (6, 5, 1.0), (6, 6, 2.0)]
      val coupling = [(0, 3, 0.5), (1, 5, ~1.0), (3, 6, 2.0)]
      val base = SM.fromTriplets D.f64 {rows = 7, cols = 7, entries = b0 @ b1 @ b2 @ coupling}
      val rScr = Vector.fromList [4, 0, 6, 2, 5, 1, 3]
      val cScr = Vector.fromList [5, 2, 6, 0, 4, 1, 3]
      val permuted = SM.permute {rowPerm = SOME rScr, colPerm = SOME cScr} base
      val dm = SO.dmperm permuted
      val btfMat = SM.permute {rowPerm = SOME (#rowPerm dm), colPerm = SOME (#colPerm dm)} permuted

      fun verifyBtfBlocks (mat : SM.f64, rb : int vector, cb : int vector) : bool =
        let
          val nb = Vector.length rb - 1
          fun checkBlock k =
            if k >= nb then true
            else
              let
                val r0 = Vector.sub (rb, k)
                val r1 = Vector.sub (rb, k + 1)
                val c0 = Vector.sub (cb, k)
                fun checkRows r =
                  if r >= r1 then true
                  else
                    let
                      val ok = List.all (fn (c, _) => c >= c0) (SM.rowEntries (mat, r))
                    in
                      ok andalso checkRows (r + 1)
                    end
              in
                checkRows r0 andalso checkBlock (k + 1)
              end
        in
          nb >= 3 andalso Vector.length cb = Vector.length rb andalso checkBlock 0
        end

      (* Rectangular rank-deficient matrix (4x6, structural rank 3: rows {0,1,3} only touch cols {1,3}) *)
      val rectDef = SM.fromTriplets D.f64 {
        rows = 4, cols = 6,
        entries = [
          (0, 1, 1.0), (0, 3, 2.0),
          (1, 1, 3.0), (1, 3, 4.0),
          (2, 5, 5.0),
          (3, 1, 6.0), (3, 3, 7.0)
        ]
      }
      val dmRect = SO.dmperm rectDef
      val btfRect = SM.permute {
        rowPerm = SOME (#rowPerm dmRect),
        colPerm = SOME (#colPerm dmRect)
      } rectDef
      val cr1 = Vector.sub (#coarseRow dmRect, 1)
      val cr2 = Vector.sub (#coarseRow dmRect, 2)
      val cc1 = Vector.sub (#coarseCol dmRect, 1)
      val cc2 = Vector.sub (#coarseCol dmRect, 2)
      val lowerCoarseZero =
        List.all (fn x => x) (List.tabulate (4, fn r =>
          List.all (fn (c, _) =>
            not (r >= cr1 andalso c < cc1)
            andalso not (r >= cr2 andalso c < cc2))
            (SM.rowEntries (btfRect, r))))
    in
      check ("dmperm full-rank multi-SCC BTF",
        #structuralRank dm = 7
        andalso SO.isValidPerm (7, #rowPerm dm)
        andalso SO.isValidPerm (7, #colPerm dm)
        andalso verifyBtfBlocks (btfMat, #rowBlocks dm, #colBlocks dm));
      check ("dmperm rectangular rank-deficient coarse decomposition",
        #structuralRank dmRect = 3
        andalso SO.isValidPerm (4, #rowPerm dmRect)
        andalso SO.isValidPerm (6, #colPerm dmRect)
        andalso Vector.length (#coarseRow dmRect) = 4
        andalso Vector.length (#coarseCol dmRect) = 4
        andalso Vector.sub (#coarseRow dmRect, 3) = 4
        andalso Vector.sub (#coarseCol dmRect, 3) = 6
        andalso lowerCoarseZero)
    end

  fun testEquilibrationRuizAndMc64 () =
    let
      val badScaled = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [
          (0, 0, 1.0e6), (0, 1, 2.0e2),
          (1, 0, 3.0e~2), (1, 1, 4.0e~6), (1, 2, 1.0e~4),
          (2, 1, 5.0e3), (2, 2, 2.0e1)
        ]
      }
      val ruiz = SO.equilibrateRuiz {maxSweeps = 40, tol = 1.0e~10, symmetric = false} badScaled
      val expectedScaled =
        SM.scaleCols (SM.scaleRows (badScaled, #rowScale ruiz), #colScale ruiz)

      fun maxInfDeviation (m : SM.f64) : real =
        let
          val nr = SM.rows m
          val nc = SM.cols m
          val rMax = List.tabulate (nr, fn r =>
            List.foldl (fn ((_, v), acc) => Real.max (acc, Real.abs v)) 0.0 (SM.rowEntries (m, r)))
          val cMax = List.tabulate (nc, fn c =>
            List.foldl (fn ((_, v), acc) => Real.max (acc, Real.abs v)) 0.0 (SM.colEntries (m, c)))
        in
          List.foldl (fn (v, acc) => Real.max (acc, Real.abs (v - 1.0))) 0.0 (rMax @ cMax)
        end

      val symBad = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [
          (0, 0, 1.0e8), (0, 1, 1.0e2),
          (1, 0, 1.0e2), (1, 1, 1.0e~4), (1, 2, 1.0e~1),
          (2, 1, 1.0e~1), (2, 2, 1.0e4)
        ]
      }
      val ruizSym = SO.equilibrateRuiz {maxSweeps = 40, tol = 1.0e~10, symmetric = true} symBad

      (* Matrix with zero diagonal requiring permutation in MC64 *)
      val offDiag = SM.fromTriplets D.f64 {
        rows = 3, cols = 3,
        entries = [
          (0, 1, 100.0), (0, 2, 0.5),
          (1, 0, 0.25), (1, 2, 50.0),
          (2, 0, 200.0), (2, 1, 1.0)
        ]
      }
      val mc = SO.equilibrateMc64 offDiag
      val mcPermuted = SM.permute {rowPerm = NONE, colPerm = SOME (#colPerm mc)} (#scaled mc)
      val mcMaxEntry = SM.normMax mcPermuted

      val nanMat = SM.fromTriplets D.f64 {rows = 2, cols = 2, entries = [(0, 0, 0.0 / 0.0)]}
    in
      check ("equilibrateRuiz matches D_r * A * D_c and equilibrates inf-norms",
        T.allClose {rtol = 1.0e~11, atol = 1.0e~11, equalNan = false}
          (SM.toTensor (#scaled ruiz), SM.toTensor expectedScaled)
        andalso maxInfDeviation (#scaled ruiz) < 1.0e~8);
      check ("equilibrateRuiz symmetric preserves symmetry & rowScale == colScale",
        T.allClose {rtol = 1.0e~12, atol = 1.0e~12, equalNan = false}
          (#rowScale ruizSym, #colScale ruizSym)
        andalso SM.isSymmetric {tol = 1.0e~11} (#scaled ruizSym));
      check ("equilibrateMc64 full matching & unit-scaled matched diagonal <= 1",
        #matched mc = 3
        andalso SO.isValidPerm (3, #colPerm mc)
        andalso mcMaxEntry <= 1.0 + 1.0e~9
        andalso approx (1.0e~9, Real.abs (SM.sub (mcPermuted, 0, 0)), 1.0)
        andalso approx (1.0e~9, Real.abs (SM.sub (mcPermuted, 1, 1)), 1.0)
        andalso approx (1.0e~9, Real.abs (SM.sub (mcPermuted, 2, 2)), 1.0));
      expectSparseErr ("equilibrateRuiz rejects NaN", E.NonFiniteInput,
        fn () => SO.equilibrateRuiz {maxSweeps = 10, tol = 1.0e~6, symmetric = false} nanMat);
      expectSparseErr ("equilibrateMc64 rejects NaN", E.NonFiniteInput,
        fn () => SO.equilibrateMc64 nanMat)
    end

  fun testSymbolicEtreeCountsReach () =
    let
      val grid4 = makeGrid2D 4 (* 16 x 16 *)
      val parent = SO.etree {ata = false} grid4
      val post = SO.postorder parent
      val cc = SO.colCounts {ata = false} (grid4, parent, post)
      val rc = SO.rowCounts (grid4, parent, post)
      val denseCounts = denseSymCholCounts grid4
      val symChol = SO.symbolicCholesky SO.Natural grid4

      (* Verify postorder topological invariant: every child appears before its parent *)
      val invPost = SO.invertPerm post
      val postTopoOk =
        List.all (fn x => x)
          (List.tabulate (16, fn j =>
            let val p = Vector.sub (parent, j)
            in p = ~1 orelse Vector.sub (invPost, j) < Vector.sub (invPost, p) end))

      (* Rectangular matrix for ataEtree & symbolicQr *)
      val rect = SM.fromTriplets D.f64 {
        rows = 6, cols = 4,
        entries = [
          (0, 0, 1.0), (0, 2, 2.0),
          (1, 0, 3.0), (1, 1, 1.0),
          (2, 1, 4.0), (2, 3, 1.0),
          (3, 2, 5.0), (3, 3, 2.0),
          (4, 0, 1.0), (4, 3, 3.0),
          (5, 1, 2.0), (5, 2, 1.0)
        ]
      }
      val ataParent = SO.ataEtree rect
      val ataPost = SO.postorder ataParent
      val ataCc = SO.colCounts {ata = true} (rect, ataParent, ataPost)
      val symQrNat = SO.symbolicQr SO.Natural rect
      val symQrColamd = SO.symbolicQr SO.Colamd rect

      (* Compare ataEtree & colCounts against A^T A symbolic Cholesky *)
      val ataMat = SM.matMul (SM.transpose rect, rect)
      val ataDenseCounts = denseSymCholCounts ataMat

      (* Reach test on lower triangular DAG:
         0 -> 2 -> 4, 1 -> 2, 2 -> 3 -> 5 *)
      val lower = SM.fromTriplets D.f64 {
        rows = 6, cols = 6,
        entries = [
          (0, 0, 1.0), (1, 1, 1.0), (2, 2, 1.0), (3, 3, 1.0), (4, 4, 1.0), (5, 5, 1.0),
          (2, 0, 1.0), (2, 1, 1.0), (4, 2, 1.0), (3, 2, 1.0), (5, 3, 1.0)
        ]
      }
      val rch = SO.reach {lower = lower, rhsCols = Vector.fromList [0, 1], pinv = NONE}
      fun posOf (v : int vector, x : int) : int option =
        let
          fun lp i =
            if i >= Vector.length v then NONE
            else if Vector.sub (v, i) = x then SOME i
            else lp (i + 1)
        in
          lp 0
        end
      fun precedes (a, b) =
        case (posOf (rch, a), posOf (rch, b)) of
          (SOME ia, SOME ib) => ia < ib
        | _ => false
    in
      check ("postorder is valid & topological",
        SO.isValidPerm (16, post) andalso postTopoOk);
      check ("colCounts & rowCounts match dense Cholesky fill on 4x4 grid",
        cc = denseCounts
        andalso Vector.foldl op + 0 cc = Vector.foldl op + 0 rc
        andalso #colCounts symChol = denseCounts
        andalso #nnzL symChol = Vector.foldl op + 0 denseCounts);
      check ("ataEtree & symbolicQr match A^T A symbolic fill",
        ataParent = SO.etree {ata = false} ataMat
        andalso ataCc = ataDenseCounts
        andalso #colCounts symQrNat = ataDenseCounts
        andalso #nnzR symQrNat = Vector.foldl op + 0 ataDenseCounts
        andalso SO.isValidPerm (4, #colPerm symQrColamd)
        andalso #nnzR symQrColamd <= #nnzR symQrNat);
      check ("reach contains {0,1,2,3,4,5} in topological order",
        Vector.length rch = 6
        andalso precedes (0, 2) andalso precedes (1, 2)
        andalso precedes (2, 3) andalso precedes (2, 4)
        andalso precedes (3, 5))
    end

  fun testOrderProperty () =
    let
      val gen = Gen.pair (Gen.intRange (4, 14), Gen.intRange (1, 30000))
      fun show (n, s) = "n=" ^ Int.toString n ^ " seed=" ^ Int.toString s
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = 25,
        maxSize = 40,
        maxDiscards = 100,
        maxShrinks = 100,
        exhaustiveBelow = 0,
        smallScope = 6
      }
      val prop = Prop.forAllGen (gen, show) (fn (n, s) =>
        let
          val rng = Random.fromSeed (Word64.fromInt s)
          val (mask, _) = Tensor.randUniform {low = 0.0, high = 1.0} [n, n] rng
          val entries = ref (List.tabulate (n, fn i => (i, i, 10.0)))
          fun addEdges i =
            if i >= n then ()
            else
              let
                fun inner j =
                  if j >= n then ()
                  else
                    (if T.get (mask, [i, j]) < 0.25 then
                       entries := (i, j, ~1.0) :: (j, i, ~1.0) :: !entries
                     else ();
                     inner (j + 1))
              in
                inner (i + 1);
                addEdges (i + 1)
              end
          val () = addEdges 0
          val a = SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
          val pAmd = SO.amdOrder a
          val pRcm = SO.rcmOrder a
          val pNd = SO.ndOrder a
          val sym = SO.symbolicCholesky SO.Amd a
          val aPerm = SM.permute {rowPerm = SOME (#perm sym), colPerm = SOME (#perm sym)} a
          val denseCc = denseSymCholCounts aPerm
          val sumCc = Vector.foldl op + 0 (#colCounts sym)
        in
          Prop.holds (
            SO.isValidPerm (n, pAmd)
            andalso SO.isValidPerm (n, pRcm)
            andalso SO.isValidPerm (n, pNd)
            andalso SO.isValidPerm (n, #post sym)
            andalso #colCounts sym = denseCc
            andalso #nnzL sym = sumCc)
        end)
      val res = Check.check cfg "sparse-order-symbolic-invariants" prop
    in
      check ("QuickCheck orderings & symbolicCholesky invariants", Check.passed res)
    end

  val tests =
    Test.describe "sparse/order"
      [Test.it "fill-reducing-orderings" testFillReducingOrderings,
       Test.it "dmperm-btf" testDmpermBtf,
       Test.it "equilibration-ruiz-and-mc64" testEquilibrationRuizAndMc64,
       Test.it "symbolic-etree-counts-reach" testSymbolicEtreeCountsReach,
       Test.it "order-property" testOrderProperty]
end

structure SparseOrderTestsMain =
  Main (struct val name = "sparse/order" val tests = SparseOrderTests.tests end)
val () = SparseOrderTestsMain.main ()
