(* libraries: test/unit random rational math/algebra math/linalg tensor sparse *)
(* Black-box acceptance tests for SparseExact:
   primeField (primality validation & witness interning), gf2 & TensorDtype.bool
   interop, custom TensorDtype.exactField (and B26 rejection of non-exact
   TensorDtype.field), markowitzLu, solve/solveAll/rank/nullspace/det,
   structuredGe, scalar & block Wiedemann (including >64-column GF(2)),
   and Dixon p-adic lifting (including prime-collision retry). *)
structure SparseExactTests =
struct
  structure E = SparseError
  structure D = TensorDtype
  structure T = Tensor
  structure B = Blas
  structure RM = RatMat
  structure MC = MatCtx
  structure RC = RingCtx
  structure SM = SparseMat
  structure SX = SparseExact
  structure Q = Rational

  val check = Expect.that

  fun expectSparseErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.Error {code, ...} => code = expected | _ => false,
      f)

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : Q.t = Q.make (z n, z d)

  fun mkGf7 () : int D.dtype =
    let
      fun norm x = let val r = x mod 7 in if r < 0 then r + 7 else r end
      fun inv x =
        let
          val a = norm x
          fun find k =
            if k >= 7 then raise Div
            else if (a * k) mod 7 = 1 then k
            else find (k + 1)
        in
          find 1
        end
      val rops : int D.ring_ops = {
        zero = 0, one = 1,
        add = fn (a, b) => norm (a + b),
        sub = fn (a, b) => norm (a - b),
        mul = fn (a, b) => norm (a * b),
        neg = fn a => norm (~a),
        eq = fn (a, b) => norm a = norm b,
        toString = Int.toString
      }
    in
      D.exactField ("GF(7)", {
        ring = rops,
        div = fn (a, b) => norm (a * inv b),
        inv = inv,
        isZero = fn a => norm a = 0,
        abs = NONE
      })
    end

  val gf7FieldCtx : int RC.field_ctx =
    let
      fun norm x = let val r = x mod 7 in if r < 0 then r + 7 else r end
      fun inv x =
        let
          val a = norm x
          fun find k =
            if k >= 7 then raise Div
            else if (a * k) mod 7 = 1 then k
            else find (k + 1)
        in
          find 1
        end
      val rCtx : int RC.ring_ctx = {
        name = "GF(7)",
        isCommutative = true,
        characteristic = IntInf.fromInt 7,
        zero = 0,
        one = 1,
        isZero = fn x => norm x = 0,
        equal = fn (a, b) => norm a = norm b,
        compare = fn (a, b) => Int.compare (norm a, norm b),
        toString = Int.toString,
        add = fn (a, b) => norm (a + b),
        sub = fn (a, b) => norm (a - b),
        neg = fn a => norm (~a),
        mul = fn (a, b) => norm (a * b),
        fromInt = fn k => norm (IntInf.toInt (IntInf.mod (k, IntInf.fromInt 7))),
        invOpt = fn x => if norm x = 0 then NONE else SOME (inv x)
      }
    in
      {
        ring = rCtx,
        inv = inv,
        divF = fn (a, b) => norm (a * inv b),
        fromRational = fn qv =>
          let
            val num = IntInf.toInt (IntInf.mod (Q.num qv, IntInf.fromInt 7))
            val den = IntInf.toInt (IntInf.mod (Q.den qv, IntInf.fromInt 7))
          in
            norm (num * inv den)
          end
      }
    end

  fun sparseRatToRatMat (a : Q.t SM.t) : RM.t =
    let
      val t = SM.toTensor a
      val r = SM.rows a
      val c = SM.cols a
    in
      RM.fromRows (Vector.tabulate (r, fn i =>
        Vector.tabulate (c, fn j => T.get (t, [i, j]))))
    end

  fun sparseToMatCtx (a : 'a SM.t) : 'a MC.mat =
    let
      val t = SM.toTensor a
      val r = SM.rows a
      val c = SM.cols a
    in
      Vector.tabulate (r, fn i =>
        Vector.tabulate (c, fn j => T.get (t, [i, j])))
    end

  fun tensorEqBy (eqFn : 'a * 'a -> bool) (a : 'a T.t, b : 'a T.t) : bool =
    T.shape a = T.shape b andalso ListPair.all eqFn (T.toList a, T.toList b)

  fun checkKernelBasis (dt : 'a D.dtype, eqFn : 'a * 'a -> bool, a : 'a SM.t, basis : 'a T.t list) : bool =
    let
      val n = SM.cols a
      val m = SM.rows a
      val zeroM = T.zeros dt [m]
      val allZero = List.all (fn v =>
        T.shape v = [n] andalso tensorEqBy eqFn (SM.matVec (a, v), zeroM)) basis
      val k = List.length basis
    in
      if k = 0 then true
      else
        let
          val entries = ref ([] : (int * int * 'a) list)
          fun addRow (r, []) = ()
            | addRow (r, v :: rest) =
                let
                  fun addCol c =
                    if c >= n then ()
                    else
                      let val x = T.get (v, [c])
                      in
                        if not (eqFn (x, D.zeroOf dt)) then entries := (r, c, x) :: !entries else ();
                        addCol (c + 1)
                      end
                in
                  addCol 0;
                  addRow (r + 1, rest)
                end
          val () = addRow (0, basis)
          val basisMat = SM.fromTriplets dt {rows = k, cols = n, entries = !entries}
        in
          allZero andalso SX.rank basisMat = k
        end
    end

  fun testPrimeFieldGf2AndCustomField () =
    let
      val f2 = SX.primeField (z 2)
      val f7a = SX.primeField (z 7)
      val f7b = SX.primeField (z 7)
      val f101 = SX.primeField (z 101)
      val fBig = SX.primeField (z 1000000007)

      (* GF(2) matrix built with D.bool vs SX.gf2 *)
      val bEntries = [(0, 0, true), (0, 1, true), (1, 1, true), (2, 0, true), (2, 2, true)]
      val mBool = SM.fromTriplets D.bool {rows = 3, cols = 3, entries = bEntries}
      val mGf2 = SM.fromTriplets SX.gf2 {rows = 3, cols = 3, entries = bEntries}
      val rhsBool = T.fromList D.bool ([3], [true, false, true])
      val rhsGf2 = T.fromList SX.gf2 ([3], [true, false, true])
      val xBool = SX.solve (mBool, rhsBool)
      val xGf2 = SX.solve (mGf2, rhsGf2)
      val approxField = D.field ("ApproxReal", {
        ring = {
          zero = 0.0, one = 1.0,
          add = Real.+, sub = Real.-, mul = Real.*, neg = Real.~,
          eq = Real.==, toString = Real.toString
        },
        div = Real./,
        inv = fn x => 1.0 / x,
        isZero = fn x => Real.== (x, 0.0),
        abs = SOME Real.abs
      })
      val mApprox = SM.fromTriplets approxField {rows = 2, cols = 2, entries = [(0, 0, 1.0), (1, 1, 2.0)]}
    in
      check ("primeField interning shares dtype_id for equal p",
        D.id f7a = D.id f7b
        andalso D.id f7a <> D.id f101
        andalso D.id f2 <> D.id fBig
        andalso D.isExact (D.id f7a)
        andalso D.isExact (D.id SX.gf2)
        andalso not (D.isExact (D.id approxField))
        andalso Option.isSome (D.fieldOps f101));
      expectSparseErr ("non-exact TensorDtype.field rejected by SparseExact (B26)", E.InvalidDtype,
        fn () => SX.rank mApprox);
      List.app (fn badP =>
        expectSparseErr ("primeField rejects non-prime " ^ IntInf.toString badP, E.InvalidOption,
          fn () => SX.primeField badP))
        [z ~7, z 0, z 1, z 4, z 9, z 15, z 561, IntInf.fromLarge 341550071728321];
      check ("gf2 and TensorDtype.bool interop in solve/rank/det",
        SX.rank mBool = 3 andalso SX.rank mGf2 = 3
        andalso SX.det mBool andalso SX.det mGf2
        andalso tensorEqBy op = (SM.matVec (mBool, xBool), rhsBool)
        andalso tensorEqBy op = (SM.matVec (mGf2, xGf2), rhsGf2))
    end

  fun testMarkowitzLuSolveAllRankNullDet () =
    let
      (* Rational 3x3 invertible *)
      val aQ = SM.fromTriplets D.rational {
        rows = 3, cols = 3,
        entries = [
          (0, 0, q (0, 1)), (0, 1, q (1, 2)), (0, 2, q (1, 3)),
          (1, 0, q (2, 1)), (1, 1, q (~1, 1)), (1, 2, q (1, 1)),
          (2, 0, q (1, 1)), (2, 1, q (3, 1)), (2, 2, q (~2, 1))
        ]
      }
      val bQ = T.fromList D.rational ([3], [q (5, 6), q (1, 1), q (~1, 2)])
      val BQ = T.fromList D.rational ([3, 2], [
        q (5, 6), q (1, 1),
        q (1, 1), q (0, 1),
        q (~1, 2), q (2, 1)
      ])
      val luQ = SX.markowitzLu aQ
      val pAQQ = SM.permute {rowPerm = SOME (#rowPerm luQ), colPerm = SOME (#colPerm luQ)} aQ
      val lUQ = SM.matMul (#l luQ, #u luQ)
      val xQ = SX.solve (aQ, bQ)
      val XQ = SX.solve (aQ, BQ)
      val detQ = SX.det aQ
      val refDetQ = RM.det (sparseRatToRatMat aQ)

      (* Underdetermined rank-2 3x5 over Rational.t *)
      val rectQ = SM.fromTriplets D.rational {
        rows = 3, cols = 5,
        entries = [
          (0, 0, q (1, 1)), (0, 1, q (2, 1)), (0, 2, q (~1, 1)), (0, 4, q (3, 1)),
          (1, 0, q (2, 1)), (1, 1, q (4, 1)), (1, 2, q (1, 1)), (1, 3, q (1, 1)),
          (2, 0, q (3, 1)), (2, 1, q (6, 1)), (2, 2, q (0, 1)), (2, 3, q (1, 1)), (2, 4, q (3, 1))
        ]
      }
      val bCons = T.fromList D.rational ([3], [q (1, 1), q (2, 1), q (3, 1)])
      val bIncons = T.fromList D.rational ([3], [q (1, 1), q (2, 1), q (4, 1)])
      val saCons = SX.solveAll (rectQ, bCons)
      val saIncons = SX.solveAll (rectQ, bIncons)
      val nsQ = SX.nullspace rectQ

      (* Overdetermined consistent 4x2 *)
      val overQ = SM.fromTriplets D.rational {
        rows = 4, cols = 2,
        entries = [
          (0, 0, q (1, 1)), (0, 1, q (2, 1)),
          (1, 0, q (3, 1)), (1, 1, q (~1, 1)),
          (2, 0, q (4, 1)), (2, 1, q (1, 1)),
          (3, 0, q (~2, 1)), (3, 1, q (3, 1))
        ]
      }
      val bOver = T.fromList D.rational ([4], [q (5, 1), q (1, 1), q (6, 1), q (4, 1)])
      val saOver = SX.solveAll (overQ, bOver)

      (* GF(101) via primeField *)
      val f101 = SX.primeField (z 101)
      val aP = SM.fromTriplets f101 {
        rows = 3, cols = 3,
        entries = [
          (0, 0, z 17), (0, 1, z 42),
          (1, 1, z 5), (1, 2, z 99),
          (2, 0, z 3), (2, 2, z 11)
        ]
      }
      val bP = T.fromList f101 ([3], [z 1, z 2, z 3])
      val xP = SX.solve (aP, bP)
      val luP = SX.markowitzLu aP

      (* Custom TensorDtype.field GF(7) *)
      val gf7 = mkGf7 ()
      val aG = SM.fromTriplets gf7 {
        rows = 3, cols = 3,
        entries = [(0, 0, 1), (0, 1, 2), (0, 2, 3), (1, 1, 1), (1, 2, 4), (2, 0, 5), (2, 1, 6)]
      }
      val bG = T.fromList gf7 ([3], [3, 2, 1])
      val xG = SX.solve (aG, bG)
      val detG = SX.det aG
      val refDetG = MC.det gf7FieldCtx (sparseToMatCtx aG)

      (* Singular matrix *)
      val singQ = SM.fromTriplets D.rational {
        rows = 2, cols = 2,
        entries = [(0, 0, q (1, 1)), (0, 1, q (2, 1)), (1, 0, q (2, 1)), (1, 1, q (4, 1))]
      }
    in
      check ("markowitzLu P*A*Q = L*U and rank/pivSign",
        #rank luQ = 3
        andalso (#pivSign luQ = 1 orelse #pivSign luQ = ~1)
        andalso tensorEqBy op = (SM.toTensor pAQQ, SM.toTensor lUQ));
      check ("Rational solve 1-D & 2-D and det vs RatMat",
        tensorEqBy op = (SM.matVec (aQ, xQ), bQ)
        andalso tensorEqBy op = (SM.matMulDense (aQ, XQ), BQ)
        andalso detQ = refDetQ);
      check ("solveAll underdetermined consistent & inconsistent & nullspace",
        case (saCons, saIncons) of
          (SOME {particular, nullBasis}, NONE) =>
            tensorEqBy op = (SM.matVec (rectQ, particular), bCons)
            andalso List.length nullBasis = 3
            andalso checkKernelBasis (D.rational, op =, rectQ, nullBasis)
            andalso List.length nsQ = 3
            andalso checkKernelBasis (D.rational, op =, rectQ, nsQ)
            andalso SX.rank rectQ = 2
        | _ => false);
      check ("solveAll overdetermined consistent",
        case saOver of
          SOME {particular, nullBasis} =>
            List.null nullBasis andalso tensorEqBy op = (SM.matVec (overQ, particular), bOver)
        | NONE => false);
      check ("primeField(101) markowitzLu & solve",
        #rank luP = 3 andalso tensorEqBy op = (SM.matVec (aP, xP), bP));
      check ("custom GF(7) solve & det vs MatCtx",
        tensorEqBy op = (SM.matVec (aG, xG), bG) andalso detG = refDetG);
      expectSparseErr ("solve singular raises SingularMatrix", E.SingularMatrix,
        fn () => SX.solve (singQ, T.ones D.rational [2]));
      expectSparseErr ("det rectangular raises NotSquare", E.NotSquare,
        fn () => SX.det rectQ)
    end

  fun testStructuredGeAndWiedemann () =
    let
      val f101 = SX.primeField (z 101)
      (* 6x6 invertible matrix with weight-1 rows for structuredGe & Wiedemann *)
      val aInv = SM.fromTriplets f101 {
        rows = 6, cols = 6,
        entries = [
          (0, 0, z 1),
          (1, 0, z 3), (1, 1, z 5),
          (2, 1, z 2), (2, 2, z 7), (2, 3, z 4),
          (3, 2, z 1), (3, 3, z 9), (3, 4, z 6),
          (4, 3, z 2), (4, 4, z 8), (4, 5, z 3),
          (5, 2, z 5), (5, 4, z 1), (5, 5, z 11)
        ]
      }
      val bInv = T.fromList f101 ([6], [z 4, z 17, z 23, z 5, z 9, z 31])

      (* Rational Wiedemann solve *)
      val aQ = SM.fromTriplets D.rational {
        rows = 4, cols = 4,
        entries = [
          (0, 0, q (2, 1)), (0, 1, q (1, 1)),
          (1, 0, q (~1, 1)), (1, 1, q (3, 1)), (1, 2, q (1, 2)),
          (2, 1, q (2, 1)), (2, 2, q (4, 1)), (2, 3, q (~1, 1)),
          (3, 2, q (1, 1)), (3, 3, q (5, 1))
        ]
      }
      val bQ = T.fromList D.rational ([4], [q (1, 1), q (2, 1), q (~1, 1), q (3, 1)])

      (* Rank-deficient 4x6 over GF(101) for scalar & block Wiedemann nullspace *)
      val rankDefP = SM.fromTriplets f101 {
        rows = 4, cols = 6,
        entries = [
          (0, 0, z 1), (0, 1, z 2), (0, 2, z 3),
          (1, 1, z 4), (1, 3, z 5), (1, 4, z 7),
          (2, 2, z 6), (2, 4, z 8), (2, 5, z 9),
          (3, 0, z 1), (3, 1, z 6), (3, 2, z 3), (3, 3, z 5), (3, 4, z 7)
        ]
      }

      (* GF(2) small 4x7 matrix (rank 4, nullity 3) *)
      val gf2SmallEntries = [
        (0, 0, true), (0, 4, true), (0, 5, true),
        (1, 1, true), (1, 4, true), (1, 6, true),
        (2, 2, true), (2, 5, true), (2, 6, true),
        (3, 3, true), (3, 4, true), (3, 5, true), (3, 6, true)
      ]
      val gf2Small = SM.fromTriplets SX.gf2 {rows = 4, cols = 7, entries = gf2SmallEntries}
      val gf2SmallBool = SM.fromTriplets D.bool {rows = 4, cols = 7, entries = gf2SmallEntries}

      (* Large >64-column GF(2) matrix: 70 rows x 76 cols (rank <= 70, nullity >= 6) *)
      val bigEntries = ref ([] : (int * int * bool) list)
      fun fillBig r =
        if r >= 70 then ()
        else
          (bigEntries := (r, r, true) :: (r, 70 + (r mod 6), true) :: !bigEntries;
           if r + 1 < 70 then bigEntries := (r, r + 1, true) :: !bigEntries else ();
           fillBig (r + 1))
      val () = fillBig 0
      val gf2Big = SM.fromTriplets SX.gf2 {rows = 70, cols = 76, entries = !bigEntries}

      (* Gate 2 regression: 150x150 rank-149 with maxBasis = 20 -> 1-D nullspace without FillLimitExceeded *)
      val entries150P = ref ([] : (int * int * IntInf.int) list)
      val entries150B = ref ([] : (int * int * bool) list)
      fun fill150 r =
        if r >= 149 then ()
        else
          (entries150P := (r, r, z 1) :: (r, r + 1, z 1) :: !entries150P;
           entries150B := (r, r, true) :: (r, r + 1, true) :: !entries150B;
           fill150 (r + 1))
      val () = fill150 0
      val () = entries150P := (149, 148, z 1) :: (149, 149, z 1) :: !entries150P
      val () = entries150B := (149, 148, true) :: (149, 149, true) :: !entries150B
      val m150P = SM.fromTriplets f101 {rows = 150, cols = 150, entries = !entries150P}
      val m150B = SM.fromTriplets SX.gf2 {rows = 150, cols = 150, entries = !entries150B}
    in
      Expect.check ("structuredGe reduces rows with weight-1 pivots", fn () =>
        let val sge = SX.structuredGe aInv
        in SM.rows (#reduced sge) < 6 andalso Vector.length (#elimOrder sge) > 0 end);
      Expect.check ("wiedemannSolve over GF(101)", fn () =>
        let val xWied = SX.wiedemannSolve {seed = 0w42} (aInv, bInv)
        in tensorEqBy op = (SM.matVec (aInv, xWied), bInv) end);
      Expect.check ("wiedemannSolve over Rational.t", fn () =>
        let val xWQ = SX.wiedemannSolve {seed = 0w77} (aQ, bQ)
        in tensorEqBy op = (SM.matVec (aQ, xWQ), bQ) end);
      Expect.check ("wiedemannNullspace over GF(101)", fn () =>
        let val wNull = SX.wiedemannNullspace {maxBasis = 4, seed = 0w123} rankDefP
        in not (List.null wNull) andalso checkKernelBasis (f101, op =, rankDefP, wNull) end);
      Expect.check ("blockWiedemannNullspace over GF(101)", fn () =>
        let val bwNull = SX.blockWiedemannNullspace {blockSize = 3, maxBasis = 4, seed = 0w456} rankDefP
        in not (List.null bwNull) andalso checkKernelBasis (f101, op =, rankDefP, bwNull) end);
      Expect.check ("blockWiedemannGf2Nullspace accepts gf2", fn () =>
        let
          val bwGf2Small = SX.blockWiedemannGf2Nullspace {maxBasis = 4, seed = 0w99} gf2Small
          val asGf2 = List.map (fn v => T.fromVector SX.gf2 ([T.size v], T.toVector v)) bwGf2Small
        in
          List.length bwGf2Small >= 2
          andalso checkKernelBasis (SX.gf2, op =, gf2Small, asGf2)
        end);
      Expect.check ("blockWiedemannGf2Nullspace accepts TensorDtype.bool", fn () =>
        let
          val bwBoolSmall = SX.blockWiedemannGf2Nullspace {maxBasis = 4, seed = 0w99} gf2SmallBool
          val asGf2 = List.map (fn v => T.fromVector SX.gf2 ([T.size v], T.toVector v)) bwBoolSmall
        in
          List.length bwBoolSmall >= 2
          andalso checkKernelBasis (SX.gf2, op =, gf2Small, asGf2)
        end);
      Expect.check ("blockWiedemannGf2Nullspace >64 cols (70x76)", fn () =>
        let
          val bwGf2Big = SX.blockWiedemannGf2Nullspace {maxBasis = 6, seed = 0w2026} gf2Big
          val asGf2 = List.map (fn v => T.fromVector SX.gf2 ([T.size v], T.toVector v)) bwGf2Big
        in
          List.length bwGf2Big >= 3
          andalso checkKernelBasis (SX.gf2, op =, gf2Big, asGf2)
        end);
      Expect.check ("blockWiedemannNullspace 150x150 rank-149 maxBasis=20", fn () =>
        let
          val ns = SX.blockWiedemannNullspace {blockSize = 4, maxBasis = 20, seed = 0w150} m150P
        in
          List.length ns = 1 andalso checkKernelBasis (f101, op =, m150P, ns)
        end);
      Expect.check ("blockWiedemannGf2Nullspace 150x150 rank-149 maxBasis=20", fn () =>
        let
          val ns = SX.blockWiedemannGf2Nullspace {maxBasis = 20, seed = 0w150} m150B
          val asGf2 = List.map (fn v => T.fromVector SX.gf2 ([T.size v], T.toVector v)) ns
        in
          List.length ns = 1 andalso checkKernelBasis (SX.gf2, op =, m150B, asGf2)
        end)
    end

  fun testDixonLifting () =
    let
      (* Rational matrix producing large unbalanced rational solution *)
      val aQ = SM.fromTriplets D.rational {
        rows = 4, cols = 4,
        entries = [
          (0, 0, q (17, 3)), (0, 1, q (~5, 7)),
          (1, 0, q (2, 11)), (1, 1, q (19, 5)), (1, 2, q (~7, 13)),
          (2, 1, q (11, 2)), (2, 2, q (23, 3)), (2, 3, q (~3, 17)),
          (3, 0, q (1, 5)), (3, 2, q (13, 7)), (3, 3, q (29, 2))
        ]
      }
      val bQ = T.fromList D.rational ([4], [q (12345, 7), q (~98765, 11), q (54321, 13), q (7777, 19)])
      val BQ = T.fromList D.rational ([4, 2], [
        q (12345, 7), q (1, 1),
        q (~98765, 11), q (0, 1),
        q (54321, 13), q (~3, 5),
        q (7777, 19), q (7, 2)
      ])
      val xDixon = SX.dixonSolve (aQ, bQ)
      val XDixon = SX.dixonSolve (aQ, BQ)
      val xLuRef = SX.solve (aQ, bQ)

      (* Integer system with large solution & multi-RHS *)
      val aZ = SM.fromTriplets D.intInf {
        rows = 3, cols = 3,
        entries = [
          (0, 0, z 1000003), (0, 1, z ~7),
          (1, 0, z 5), (1, 1, z 999983), (1, 2, z ~11),
          (2, 1, z 13), (2, 2, z 1000033)
        ]
      }
      val bZ = T.fromList D.intInf ([3], [z 123456789, z ~987654321, z 555555555])
      val xZ = SX.dixonSolveInt (aZ, bZ)
      val aZAsQ = SM.cast D.rational aZ
      val bZAsQ = T.cast D.rational bZ

      (* Prime collision test: det(A) = 1073741789 (first Dixon prime) -> must retry next prime *)
      val p1 = IntInf.fromInt 1073741789
      val aCollide = SM.fromTriplets D.intInf {
        rows = 3, cols = 3,
        entries = [
          (0, 0, p1), (0, 1, z 7),
          (1, 1, z 1), (1, 2, z 3),
          (2, 2, z 1)
        ]
      }
      val bCollide = T.fromList D.intInf ([3], [z 15, z 7, z 2])
      val xCollide = SX.dixonSolveInt (aCollide, bCollide)

      (* Singular matrix -> SingularMatrix *)
      val singQ = SM.fromTriplets D.rational {
        rows = 2, cols = 2,
        entries = [(0, 0, q (1, 1)), (0, 1, q (2, 1)), (1, 0, q (2, 1)), (1, 1, q (4, 1))]
      }
    in
      check ("dixonSolve 1-D & 2-D matches exact Rational solve",
        tensorEqBy op = (SM.matVec (aQ, xDixon), bQ)
        andalso tensorEqBy op = (xDixon, xLuRef)
        andalso tensorEqBy op = (SM.matMulDense (aQ, XDixon), BQ));
      check ("dixonSolveInt exact certification",
        tensorEqBy op = (SM.matVec (aZAsQ, xZ), bZAsQ));
      check ("dixonSolveInt survives prime collision p | det(A) (1073741789)",
        tensorEqBy op = (SM.matVec (SM.cast D.rational aCollide, xCollide), T.cast D.rational bCollide));
      expectSparseErr ("dixonSolve singular raises SingularMatrix", E.SingularMatrix,
        fn () => SX.dixonSolve (singQ, T.ones D.rational [2]))
    end

  fun testAuditRegressions () =
    let
      (* 1. Dixon prime collision across ALL 10 seed primes + 1073741621 -> must reach 1073741567 *)
      val elevenPrimes = List.map IntInf.fromInt [
        1073741789, 1073741783, 1073741741, 1073741723, 1073741719,
        1073741717, 1073741689, 1073741671, 1073741663, 1073741651,
        1073741621
      ]
      val prod11 = List.foldl IntInf.* (z 1) elevenPrimes
      val aCollide11 = SM.fromTriplets D.intInf {
        rows = 2, cols = 2,
        entries = [(0, 0, prod11), (0, 1, z 5), (1, 1, z 3)]
      }
      val bCollide11 = T.fromList D.intInf ([2], [z 17, z 6])
      val xCollide11 = SX.dixonSolveInt (aCollide11, bCollide11)

      (* 2. Oversized blockSize on small 3x5 matrix must cap to n (no OOM) *)
      val f101 = SX.primeField (z 101)
      val small3x5 = SM.fromTriplets f101 {
        rows = 3, cols = 5,
        entries = [
          (0, 0, z 1), (0, 2, z 2), (0, 4, z 3),
          (1, 1, z 4), (1, 2, z 5), (1, 3, z 6),
          (2, 0, z 1), (2, 1, z 4), (2, 2, z 7), (2, 3, z 6), (2, 4, z 3)
        ]
      }
      val nsHugeBlk = SX.blockWiedemannNullspace {blockSize = 10000, maxBasis = 5, seed = 0w88} small3x5

      (* 3. Overdetermined m > n (7 x 4, rank 3, nullity 1) over GF(2) and GF(101) *)
      val overGf2 = SM.fromTriplets SX.gf2 {
        rows = 7, cols = 4,
        entries = [
          (0, 0, true), (0, 3, true),
          (1, 1, true), (1, 3, true),
          (2, 2, true), (2, 3, true),
          (3, 0, true), (3, 1, true),
          (4, 1, true), (4, 2, true),
          (5, 0, true), (5, 2, true),
          (6, 0, true), (6, 1, true), (6, 2, true), (6, 3, true)
        ]
      }
      val nsOverGf2 = SX.blockWiedemannGf2Nullspace {maxBasis = 2, seed = 0w91} overGf2
      val nsOverGf2AsGf2 = List.map (fn v => T.fromVector SX.gf2 ([T.size v], T.toVector v)) nsOverGf2
      val nsOverGf2Gen = SX.blockWiedemannNullspace {blockSize = 4, maxBasis = 2, seed = 0w92} overGf2

      val overP = SM.fromTriplets f101 {
        rows = 7, cols = 4,
        entries = [
          (0, 0, z 1), (0, 3, z 100),
          (1, 1, z 1), (1, 3, z 100),
          (2, 2, z 1), (2, 3, z 100),
          (3, 0, z 2), (3, 1, z 99),
          (4, 1, z 3), (4, 2, z 98),
          (5, 0, z 5), (5, 2, z 96),
          (6, 0, z 1), (6, 1, z 1), (6, 2, z 1), (6, 3, z 98)
        ]
      }
      val nsOverP = SX.wiedemannNullspace {maxBasis = 2, seed = 0w93} overP

      (* 4. Boundary cases: 0x0, 1x1, 3x3 zero matrix, multi-RHS wiedemannSolve *)
      val emptyQ = SM.empty D.rational (0, 0)
      val emptyZ = SM.empty D.intInf (0, 0)
      val zeroQ3 = SM.empty D.rational (3, 3)
      val oneQ = SM.fromTriplets D.rational {rows = 1, cols = 1, entries = [(0, 0, q (7, 3))]}
      val bOneQ = T.fromList D.rational ([1], [q (14, 5)])
      val aMulti = SM.fromTriplets f101 {
        rows = 4, cols = 4,
        entries = [
          (0, 0, z 2), (0, 1, z 3),
          (1, 0, z 5), (1, 1, z 7), (1, 2, z 11),
          (2, 1, z 13), (2, 2, z 17), (2, 3, z 19),
          (3, 0, z 23), (3, 2, z 29), (3, 3, z 31)
        ]
      }
      val bMulti = T.fromList f101 ([4, 3], [
        z 1, z 2, z 3,
        z 4, z 5, z 6,
        z 7, z 8, z 9,
        z 10, z 11, z 12
      ])
      val xMulti = SX.wiedemannSolve {seed = 0w99} (aMulti, bMulti)
    in
      check ("dixonSolveInt survives collision with all 10 seed primes + 1073741621",
        tensorEqBy op = (SM.matVec (SM.cast D.rational aCollide11, xCollide11), T.cast D.rational bCollide11));
      check ("blockWiedemannNullspace caps oversized blockSize=10000 cleanly",
        List.length nsHugeBlk = 3 andalso checkKernelBasis (f101, op =, small3x5, nsHugeBlk));
      check ("Overdetermined m>n GF(2) and GF(101) nullspace without XOR cancellation",
        List.length nsOverGf2 = 1 andalso checkKernelBasis (SX.gf2, op =, overGf2, nsOverGf2AsGf2)
        andalso List.length nsOverGf2Gen = 1 andalso checkKernelBasis (SX.gf2, op =, overGf2, nsOverGf2Gen)
        andalso List.length nsOverP = 1 andalso checkKernelBasis (f101, op =, overP, nsOverP));
      check ("Boundary cases: 0x0, 1x1, 3x3 zero matrix, multi-RHS wiedemannSolve",
        SX.det emptyQ = q (1, 1)
        andalso SX.rank emptyQ = 0
        andalso List.null (SX.nullspace emptyQ)
        andalso T.shape (SX.solve (emptyQ, T.zeros D.rational [0])) = [0]
        andalso T.shape (SX.dixonSolve (emptyQ, T.zeros D.rational [0])) = [0]
        andalso T.shape (SX.dixonSolveInt (emptyZ, T.zeros D.intInf [0])) = [0]
        andalso SX.det oneQ = q (7, 3)
        andalso tensorEqBy op = (SM.matVec (oneQ, SX.solve (oneQ, bOneQ)), bOneQ)
        andalso SX.rank zeroQ3 = 0
        andalso SX.det zeroQ3 = q (0, 1)
        andalso List.length (SX.nullspace zeroQ3) = 3
        andalso tensorEqBy op = (SM.matMulDense (aMulti, xMulti), bMulti));
      expectSparseErr ("wiedemannSolve on zero matrix with zero RHS raises SingularMatrix", E.SingularMatrix,
        fn () => SX.wiedemannSolve {seed = 0w1} (zeroQ3, T.zeros D.rational [3]))
    end

  val tests =
    Test.describe "sparse/exact"
      [Test.it "prime-field-gf2-and-custom-field" testPrimeFieldGf2AndCustomField,
       Test.it "markowitz-lu-solve-all-rank-null-det" testMarkowitzLuSolveAllRankNullDet,
       Test.it "structured-ge-and-wiedemann" testStructuredGeAndWiedemann,
       Test.it "dixon-lifting" testDixonLifting,
       Test.it "audit-regressions" testAuditRegressions]
end

structure SparseExactTestsMain =
  Main (struct val name = "sparse/exact" val tests = SparseExactTests.tests end)
val () = SparseExactTestsMain.main ()
