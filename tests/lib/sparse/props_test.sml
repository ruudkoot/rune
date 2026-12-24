(* libraries: test/unit test/property random rational tensor sparse *)
(* QuickCheck algebraic and invariant properties across SparseMat, LinearOp,
   SparseOrder, SparseTensor, and SparseExact. *)
structure SparsePropsTests =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure EN = Einsum
  structure SM = SparseMat
  structure LO = LinearOp
  structure SO = SparseOrder
  structure ST = SparseTensor
  structure SX = SparseExact

  fun runProp (name : string, cases : int, smallScope : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 80,
        maxDiscards = cases * 5,
        maxShrinks = 150,
        exhaustiveBelow = 0,
        smallScope = smallScope
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun tensorCloseF64 (eps : real) (a : T.f64, b : T.f64) : bool =
    T.shape a = T.shape b
    andalso T.allClose {rtol = eps, atol = eps, equalNan = false} (a, b)

  fun tensorCloseC128 (eps : real) (a : T.c128, b : T.c128) : bool =
    T.shape a = T.shape b
    andalso ListPair.all (fn (u : D.complex128, v : D.complex128) =>
      Real.abs (#re u - #re v) <= eps andalso Real.abs (#im u - #im v) <= eps)
      (T.toList a, T.toList b)

  fun randSparseF64 (r : int, c : int, densityProb : real, seed : Word64.word) : SM.f64 =
    let
      val rng = Random.fromSeed seed
      val (vals, rng2) = T.randUniform {low = ~3.0, high = 3.0} [r, c] rng
      val (mask, _) = T.randUniform {low = 0.0, high = 1.0} [r, c] rng2
    in
      SM.fromTensor {tol = 0.0} (T.tabulate D.f64 ([r, c], fn [i, j] =>
        if T.get (mask, [i, j]) < densityProb then T.get (vals, [i, j]) else 0.0
      | _ => 0.0))
    end

  fun lawSparseMatRingAndAdjoint () =
    let
      val gen = Gen.triple (Gen.intRange (2, 5), Gen.intRange (2, 5), Gen.intRange (1, 50000))
      fun show (m, n, s) = "m=" ^ Int.toString m ^ " n=" ^ Int.toString n ^ " s=" ^ Int.toString s
    in
      runProp ("sparse-mat-ring-and-adjoint", 25, 6,
        Prop.forAllGen (gen, show) (fn (m, n, s) =>
          let
            val ws = Word64.fromInt s
            val a = randSparseF64 (m, n, 0.45, ws)
            val b = randSparseF64 (m, n, 0.45, ws + 0w11)
            val c = randSparseF64 (n, m, 0.45, ws + 0w23)
            val d = randSparseF64 (m, n, 0.45, ws + 0w37)
            val lhsAssoc = SM.matMul (SM.matMul (a, c), d)
            val rhsAssoc = SM.matMul (a, SM.matMul (c, d))
            val lhsDist = SM.matMul (SM.add (a, b), c)
            val rhsDist = SM.add (SM.matMul (a, c), SM.matMul (b, c))
            val lhsTrans = SM.transpose (SM.matMul (a, c))
            val rhsTrans = SM.matMul (SM.transpose c, SM.transpose a)

            val ca = SM.fromTriplets D.c128 {
              rows = m, cols = n,
              entries = [(0, 0, {re = 1.0, im = 2.0}), (m - 1, n - 1, {re = ~1.5, im = 0.5})]
            }
            val cb = SM.fromTriplets D.c128 {
              rows = n, cols = m,
              entries = [(0, 0, {re = 0.5, im = ~1.0}), (n - 1, m - 1, {re = 2.0, im = 1.5})]
            }
            val lhsAdj = SM.adjoint (SM.matMul (ca, cb))
            val rhsAdj = SM.matMul (SM.adjoint cb, SM.adjoint ca)
          in
            Prop.holds (
              tensorCloseF64 1.0e~11 (SM.toTensor lhsAssoc, SM.toTensor rhsAssoc)
              andalso tensorCloseF64 1.0e~11 (SM.toTensor lhsDist, SM.toTensor rhsDist)
              andalso tensorCloseF64 1.0e~11 (SM.toTensor lhsTrans, SM.toTensor rhsTrans)
              andalso tensorCloseC128 1.0e~11 (SM.toTensor lhsAdj, SM.toTensor rhsAdj))
          end))
    end

  fun lawLinearOpLinearityAndNormalEq () =
    let
      val gen = Gen.triple (Gen.intRange (2, 6), Gen.intRange (2, 6), Gen.intRange (1, 50000))
      fun show (m, n, s) = "m=" ^ Int.toString m ^ " n=" ^ Int.toString n ^ " s=" ^ Int.toString s
    in
      runProp ("linear-op-linearity-normal-eq", 25, 6,
        Prop.forAllGen (gen, show) (fn (m, n, s) =>
          let
            val ws = Word64.fromInt s
            val a = randSparseF64 (m, n, 0.5, ws)
            val b = randSparseF64 (m, n, 0.5, ws + 0w19)
            val x = #1 (T.randUniform {low = ~2.0, high = 2.0} [n] (Random.fromSeed (ws + 0w3)))
            val y = #1 (T.randUniform {low = ~2.0, high = 2.0} [n] (Random.fromSeed (ws + 0w5)))
            val opA = LO.fromSparse a
            val opB = LO.fromSparse b
            val opSum = LO.add (opA, opB)
            val xPlusY = T.map2 D.f64 op + (x, y)
            val opNe = LO.normalEq opA
            val neExpected = LO.matvec (LO.adjoint opA, LO.matvec (opA, x))
            val est1 = LO.onenormest {t = 2, maxIter = 8, seed = ws} opA
          in
            Prop.holds (
              tensorCloseF64 1.0e~11 (LO.matvec (opSum, x), T.map2 D.f64 op + (LO.matvec (opA, x), LO.matvec (opB, x)))
              andalso tensorCloseF64 1.0e~11 (LO.matvec (opA, xPlusY), T.map2 D.f64 op + (LO.matvec (opA, x), LO.matvec (opA, y)))
              andalso tensorCloseF64 1.0e~11 (LO.matvec (opNe, x), neExpected)
              andalso est1 <= SM.norm1 a + 1.0e~11)
          end))
    end

  fun lawOrderPermEtreeAndCounts () =
    let
      val gen = Gen.pair (Gen.intRange (4, 14), Gen.intRange (1, 40000))
      fun show (n, s) = "n=" ^ Int.toString n ^ " s=" ^ Int.toString s
    in
      runProp ("order-perm-etree-colcounts", 25, 6,
        Prop.forAllGen (gen, show) (fn (n, s) =>
          let
            val rng = Random.fromSeed (Word64.fromInt s)
            val (mask, _) = T.randUniform {low = 0.0, high = 1.0} [n, n] rng
            val entries = ref (List.tabulate (n, fn i => (i, i, 8.0)))
            fun fill i =
              if i >= n then ()
              else
                let
                  fun inner j =
                    if j >= n then ()
                    else
                      (if T.get (mask, [i, j]) < 0.28 then
                         entries := (i, j, ~1.0) :: (j, i, ~1.0) :: !entries
                       else ();
                       inner (j + 1))
                in
                  inner (i + 1); fill (i + 1)
                end
            val () = fill 0
            val a = SM.fromTriplets D.f64 {rows = n, cols = n, entries = !entries}
            val sym = SO.symbolicCholesky SO.Amd a
            val invP = SO.invertPerm (#perm sym)
            val parent = #parent sym
            val post = #post sym
            val invPost = SO.invertPerm post
            val topoOk =
              List.all (fn x => x) (List.tabulate (n, fn j =>
                let val p = Vector.sub (parent, j)
                in p = ~1 orelse Vector.sub (invPost, j) < Vector.sub (invPost, p) end))
            val sumCc = Vector.foldl op + 0 (#colCounts sym)
          in
            Prop.holds (
              SO.isValidPerm (n, #perm sym)
              andalso #invPerm sym = invP
              andalso SO.isValidPerm (n, post)
              andalso topoOk
              andalso #nnzL sym = sumCc)
          end))
    end

  fun lawTensorCsfAndMttkrp () =
    let
      val gen = Gen.intRange (1, 40000)
      val perms = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
    in
      runProp ("tensor-csf-mttkrp-invariants", 20, 5,
        Prop.forAllGen (gen, Int.toString) (fn s =>
          let
            val rng = Random.fromSeed (Word64.fromInt s)
            val (vals, rng2) = T.randUniform {low = ~2.0, high = 2.0} [3, 4, 3] rng
            val (mask, rng3) = T.randUniform {low = 0.0, high = 1.0} [3, 4, 3] rng2
            val dense = T.tabulate D.f64 ([3, 4, 3], fn [i, j, k] =>
              if T.get (mask, [i, j, k]) < 0.35 then T.get (vals, [i, j, k]) else 0.0
            | _ => 0.0)
            val st = ST.fromTensor {tol = 0.0} dense
            val perm = List.nth (perms, s mod 6)
            val csf = ST.toCsf perm st
            val (f0, rng4) = T.randUniform {low = ~1.0, high = 1.0} [3, 2] rng3
            val (f1, rng5) = T.randUniform {low = ~1.0, high = 1.0} [4, 2] rng4
            val (f2, _) = T.randUniform {low = ~1.0, high = 1.0} [3, 2] rng5
            val mode = s mod 3
            val mOut = ST.mttkrp {mode = mode} (csf, [f0, f1, f2])
            val refExpr =
              if mode = 0 then "ijk,jr,kr->ir"
              else if mode = 1 then "ijk,ir,kr->jr"
              else "ijk,ir,jr->kr"
            val refMats =
              if mode = 0 then [dense, f1, f2]
              else if mode = 1 then [dense, f0, f2]
              else [dense, f0, f1]
          in
            Prop.holds (
              tensorCloseF64 1.0e~12 (dense, ST.toTensor csf)
              andalso tensorCloseF64 1.0e~11 (mOut, EN.einsum (refExpr, refMats)))
          end))
    end

  fun lawExactSolveAndNullspace () =
    let
      val gen = Gen.intRange (1, 40000)
      val f101 = SX.primeField (IntInf.fromInt 101)
      fun z n = IntInf.fromInt n
    in
      runProp ("exact-solve-and-nullspace", 20, 5,
        Prop.forAllGen (gen, Int.toString) (fn s =>
          let
            val a1 = ((s mod 90) + 1)
            val a2 = (((s div 7) mod 90) + 1)
            val a3 = (((s div 13) mod 90) + 1)
            (* Upper-triangular invertible 3x3 mod 101 *)
            val mInv = SM.fromTriplets f101 {
              rows = 3, cols = 3,
              entries = [
                (0, 0, z a1), (0, 1, z 7), (0, 2, z 13),
                (1, 1, z a2), (1, 2, z 5),
                (2, 2, z a3)
              ]
            }
            val b = T.fromList f101 ([3], [z ((s mod 100) + 1), z (((s + 3) mod 100) + 1), z (((s + 9) mod 100) + 1)])
            val x = SX.solve (mInv, b)
            val ax = SM.matVec (mInv, x)

            (* Rank-deficient 2x4 matrix mod 101 *)
            val mDef = SM.fromTriplets f101 {
              rows = 2, cols = 4,
              entries = [
                (0, 0, z a1), (0, 1, z 3), (0, 2, z a2),
                (1, 1, z a3), (1, 3, z 11)
              ]
            }
            val ns = SX.nullspace mDef
            val zero2 = T.zeros f101 [2]
            val nsOk =
              List.length ns = 4 - SX.rank mDef
              andalso List.all (fn v => T.toList (SM.matVec (mDef, v)) = T.toList zero2) ns
          in
            Prop.holds (T.toList ax = T.toList b andalso nsOk)
          end))
    end

  val tests =
    Test.describe "sparse/props"
      [Test.it "mat-ring-and-adjoint" lawSparseMatRingAndAdjoint,
       Test.it "linear-op-linearity-and-normal-eq" lawLinearOpLinearityAndNormalEq,
       Test.it "order-perm-etree-and-counts" lawOrderPermEtreeAndCounts,
       Test.it "tensor-csf-and-mttkrp" lawTensorCsfAndMttkrp,
       Test.it "exact-solve-and-nullspace" lawExactSolveAndNullspace]
end

structure SparsePropsTestsMain =
  Main (struct val name = "sparse/props" val tests = SparsePropsTests.tests end)
val () = SparsePropsTestsMain.main ()
