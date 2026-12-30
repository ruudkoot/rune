(* libraries: test/unit collections random rational math/algebra sparse/exact *)
(* Comprehensive unit tests for `SparseExactCore` (`lib/sparse/exact`):
   CSR construction/arithmetic/Gustavson SpGEMM/SpMV, Markowitz LU, canonical
   RREF (`echelonForm`), rank, det, left/right nullspaces, left linear solves,
   structured GE, Las Vegas scalar/block Wiedemann, 64-bit bit-packed GF(2)
   Block Wiedemann, Dixon p-adic lifting over Z and Q (with prime-collision
   survival), sparse integer row HNF, ascending SNF elementary divisors,
   composite/prime `modularSolution`, and `budget` enforcement. *)
structure SparseExactCoreTests =
struct
  structure C = SparseExactCore
  structure RC = RingCtx
  structure ME = MathError
  structure Q = Rational

  val check = Expect.that
  val bdg = C.defaultBudget

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : Q.t = Q.make (z n, z d)

  val zCtx = RC.intRingCtx
  val qField = RC.ratFieldCtx
  val qRing = #ring qField
  val gf2Field = #field RC.gf2FiniteFieldCtx
  val gf2Ring = #ring gf2Field

  val z6Ring : Zn.elem RC.ring_ctx = Zn.ringCtx (Zn.make (z 6))
  val z6 = Zn.make (z 6)
  fun e6 k = Zn.ofInt (z6, z k)

  val f101Ring : Zn.ring = Zn.make (z 101)
  val f101Field : Zn.elem RC.field_ctx =
    case Zn.fieldCtxOpt f101Ring of
      SOME ctx => ctx
    | NONE => raise Fail "expected GF(101) field_ctx"
  val f101 = #ring f101Field
  fun e101 k = Zn.ofInt (f101Ring, z k)

  fun expectMathErr (label : string, expected : ME.kind, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn ME.Error {kind, ...} => kind = expected | _ => false,
      f)

  fun vecEq (eqFn : 'a * 'a -> bool) (u : 'a vector, v : 'a vector) : bool =
    let
      val n = Vector.length u
      fun loop i =
        if i >= n then true
        else eqFn (Vector.sub (u, i), Vector.sub (v, i)) andalso loop (i + 1)
    in
      n = Vector.length v andalso loop 0
    end

  fun csrEq (rCtx : 'a RC.ring_ctx) (a : 'a C.csr, b : 'a C.csr) : bool =
    C.rows a = C.rows b andalso C.cols a = C.cols b andalso
    let
      val ta = C.toTriplets a
      val tb = C.toTriplets b
    in
      List.length ta = List.length tb andalso
      ListPair.all (fn ((r1, c1, v1), (r2, c2, v2)) =>
        r1 = r2 andalso c1 = c2 andalso #equal rCtx (v1, v2)) (ta, tb)
    end

  fun permuteCsr (rCtx : 'a RC.ring_ctx) (rowPerm : int vector, colPerm : int vector, a : 'a C.csr) : 'a C.csr =
    let
      val m = C.rows a
      val n = C.cols a
      val invR = Array.array (m, 0)
      val invC = Array.array (n, 0)
      fun fillR i = if i >= m then () else (Array.update (invR, Vector.sub (rowPerm, i), i); fillR (i + 1))
      fun fillC j = if j >= n then () else (Array.update (invC, Vector.sub (colPerm, j), j); fillC (j + 1))
      val () = (fillR 0; fillC 0)
      val entries =
        List.map (fn (r, c, v) => (Array.sub (invR, r), Array.sub (invC, c), v)) (C.toTriplets a)
    in
      C.fromTriplets rCtx {rows = m, cols = n, entries = entries}
    end

  fun rowsToCsrFromVecs (rCtx : 'a RC.ring_ctx, cols : int, vecs : 'a vector list) : 'a C.csr =
    let
      val m = List.length vecs
      fun collect (_, [], acc) = acc
        | collect (r, v :: rest, acc) =
            let
              fun addCols (c, a) =
                if c >= cols then a
                else
                  let val x = Vector.sub (v, c)
                  in
                    if #isZero rCtx x then addCols (c + 1, a)
                    else addCols (c + 1, (r, c, x) :: a)
                  end
            in
              collect (r + 1, rest, addCols (0, acc))
            end
    in
      C.fromTriplets rCtx {rows = m, cols = cols, entries = collect (0, vecs, [])}
    end

  fun checkLeftKernelBasis (fctx : 'a RC.field_ctx, a : 'a C.csr, basis : 'a vector list) : bool =
    let
      val rCtx = #ring fctx
      val m = C.rows a
      val n = C.cols a
      val zeroN = Vector.tabulate (n, fn _ => #zero rCtx)
      val allZero = List.all (fn v =>
        Vector.length v = m andalso vecEq (#equal rCtx) (C.spmvLeft rCtx (v, a), zeroN)) basis
      val k = List.length basis
    in
      allZero andalso (k = 0 orelse C.rank bdg fctx (rowsToCsrFromVecs (rCtx, m, basis)) = k)
    end

  fun checkRightKernelBasis (fctx : 'a RC.field_ctx, a : 'a C.csr, basis : 'a vector list) : bool =
    let
      val rCtx = #ring fctx
      val m = C.rows a
      val n = C.cols a
      val zeroM = Vector.tabulate (m, fn _ => #zero rCtx)
      val allZero = List.all (fn v =>
        Vector.length v = n andalso vecEq (#equal rCtx) (C.spmvRight rCtx (a, v), zeroM)) basis
      val k = List.length basis
    in
      allZero andalso (k = 0 orelse C.rank bdg fctx (rowsToCsrFromVecs (rCtx, n, basis)) = k)
    end

  fun testCsrConstructionAndArithmetic () =
    let
      (* Duplicate summing and zero cancellation *)
      val a = C.fromTriplets zCtx {
        rows = 3, cols = 4,
        entries = [
          (2, 3, z 5), (0, 1, z 2), (0, 1, z 3), (1, 2, z 4), (1, 2, z ~4),
          (0, 0, z 0), (2, 0, z ~7), (1, 3, z 9)
        ]
      }
      val aT = C.transpose a
      val aTT = C.transpose aT

      val b = C.fromTriplets zCtx {
        rows = 3, cols = 4,
        entries = [(0, 1, z ~5), (0, 2, z 6), (2, 0, z 7), (2, 3, z 1)]
      }
      val sumAB = C.add zCtx (a, b)
      val diffAB = C.subMat zCtx (a, b)

      (* Scale with zero-divisors in Z/6Z *)
      val m6 = C.fromTriplets z6Ring {
        rows = 2, cols = 2,
        entries = [(0, 0, e6 2), (0, 1, e6 3), (1, 0, e6 4), (1, 1, e6 1)]
      }
      val scaled6 = C.scale z6Ring (e6 3, m6)

      (* Gustavson SpGEMM associativity and SpMV left/right duality *)
      val mA = C.fromTriplets zCtx {
        rows = 3, cols = 4,
        entries = [(0, 0, z 1), (0, 2, z ~2), (1, 1, z 3), (1, 3, z 4), (2, 0, z 5), (2, 2, z 1)]
      }
      val mB = C.fromTriplets zCtx {
        rows = 4, cols = 2,
        entries = [(0, 0, z 2), (1, 1, z ~1), (2, 0, z 1), (2, 1, z 3), (3, 0, z 4)]
      }
      val mC = C.fromTriplets zCtx {
        rows = 2, cols = 3,
        entries = [(0, 0, z 3), (0, 2, z ~2), (1, 1, z 5), (1, 2, z 1)]
      }
      val ab = C.mul zCtx (mA, mB)
      val abC = C.mul zCtx (ab, mC)
      val aBC = C.mul zCtx (mA, C.mul zCtx (mB, mC))
      val vRow = Vector.fromList [z 2, z ~3, z 5]
      val xCol = Vector.fromList [z 1, z 4, z ~2, z 3]
      val vA = C.spmvLeft zCtx (vRow, mA)
      val aTx = C.spmvRight zCtx (C.transpose mA, vRow)
      val ax = C.spmvRight zCtx (mA, xCol)
      val xAT = C.spmvLeft zCtx (xCol, C.transpose mA)
    in
      check ("fromTriplets coalesces duplicates, drops zeros, sorts row-major",
        C.rows a = 3 andalso C.cols a = 4 andalso C.nnz a = 4
        andalso C.toTriplets a = [(0, 1, z 5), (1, 3, z 9), (2, 0, z ~7), (2, 3, z 5)]
        andalso C.sub zCtx (a, 0, 1) = z 5
        andalso C.sub zCtx (a, 1, 2) = z 0
        andalso C.sub zCtx (a, 2, 0) = z ~7);
      check ("transpose involution and shape swap",
        C.rows aT = 4 andalso C.cols aT = 3 andalso C.nnz aT = 4
        andalso C.sub zCtx (aT, 1, 0) = z 5
        andalso C.sub zCtx (aT, 0, 2) = z ~7
        andalso csrEq zCtx (a, aTT));
      check ("add and subMat drop exact cancellations",
        C.toTriplets sumAB = [(0, 2, z 6), (1, 3, z 9), (2, 3, z 6)]
        andalso C.toTriplets diffAB = [(0, 1, z 10), (0, 2, z ~6), (1, 3, z 9), (2, 0, z ~14), (2, 3, z 4)]);
      check ("scale drops zero-divisor cancellations in Z/6Z",
        C.nnz scaled6 = 2
        andalso C.sub z6Ring (scaled6, 0, 0) = e6 0
        andalso C.sub z6Ring (scaled6, 0, 1) = e6 3
        andalso C.sub z6Ring (scaled6, 1, 0) = e6 0
        andalso C.sub z6Ring (scaled6, 1, 1) = e6 3);
      check ("Gustavson SpGEMM exact values and associativity",
        C.rows ab = 3 andalso C.cols ab = 2
        andalso C.sub zCtx (ab, 0, 0) = z 0
        andalso C.sub zCtx (ab, 0, 1) = z ~6
        andalso C.sub zCtx (ab, 1, 0) = z 16
        andalso C.sub zCtx (ab, 1, 1) = z ~3
        andalso C.sub zCtx (ab, 2, 0) = z 11
        andalso C.sub zCtx (ab, 2, 1) = z 3
        andalso csrEq zCtx (abC, aBC));
      check ("spmvLeft and spmvRight match and obey transpose duality",
        vecEq op = (vA, aTx) andalso vecEq op = (ax, xAT)
        andalso vecEq op = (vA, Vector.fromList [z 27, z ~9, z 1, z ~12])
        andalso vecEq op = (ax, Vector.fromList [z 5, z 24, z 3]));
      expectMathErr ("fromTriplets rejects negative rows", ME.Domain,
        fn () => C.fromTriplets zCtx {rows = ~1, cols = 2, entries = []});
      expectMathErr ("fromTriplets rejects out-of-bounds col", ME.Domain,
        fn () => C.fromTriplets zCtx {rows = 2, cols = 2, entries = [(0, 2, z 1)]});
      expectMathErr ("sub rejects out-of-bounds", ME.Domain,
        fn () => C.sub zCtx (a, 3, 0));
      expectMathErr ("mul rejects incompatible shapes", ME.DimensionMismatch,
        fn () => C.mul zCtx (mA, mC))
    end

  fun testLuRrefRankDetNullAndLeftSolves () =
    let
      (* 3x3 invertible over Q *)
      val aQ = C.fromTriplets qRing {
        rows = 3, cols = 3,
        entries = [
          (0, 1, q (1, 2)), (0, 2, q (1, 3)),
          (1, 0, q (2, 1)), (1, 1, q (~1, 1)), (1, 2, q (1, 1)),
          (2, 0, q (1, 1)), (2, 1, q (3, 1)), (2, 2, q (~2, 1))
        ]
      }
      val luQ = C.markowitzLu bdg qField aQ
      val pAQ = permuteCsr qRing (#rowPerm luQ, #colPerm luQ, aQ)
      val lU = C.mul qRing (#l luQ, #u luQ)
      val bQ = Vector.fromList [q (5, 6), q (1, 1), q (~1, 2)]
      val xQOpt = C.solveLeft bdg qField (aQ, bQ)

      (* Exact det of aQ:
         row0=[0, 1/2, 1/3], row1=[2, -1, 1], row2=[1, 3, -2]
         det = -1/2*(-4-1) + 1/3*(6 - (-1)) = 5/2 + 7/3 = 29/6 *)
      val detQ = C.det bdg qField aQ

      (* Rectangular 4x5 rank-2 over Q for RREF, left/right nullspace, solveAllLeft *)
      val rectQ = C.fromTriplets qRing {
        rows = 4, cols = 5,
        entries = [
          (0, 0, q (1, 1)), (0, 1, q (2, 1)), (0, 2, q (~1, 1)), (0, 4, q (3, 1)),
          (1, 0, q (2, 1)), (1, 1, q (4, 1)), (1, 2, q (1, 1)), (1, 3, q (1, 1)),
          (2, 0, q (3, 1)), (2, 1, q (6, 1)), (2, 3, q (1, 1)), (2, 4, q (3, 1)),
          (3, 0, q (1, 1)), (3, 1, q (2, 1)), (3, 2, q (2, 1)), (3, 3, q (1, 1)), (3, 4, q (~3, 1))
        ]
      }
      val ech = C.echelonForm bdg qField rectQ
      val eMat = #echelon ech
      val pivs = #pivots ech
      val lns = C.leftNullspace bdg qField rectQ
      val rns = C.rightNullspace bdg qField rectQ

      (* Consistent b = [1, 2, 0, 0] * rectQ *)
      val xTrue = Vector.fromList [q (1, 1), q (2, 1), q (0, 1), q (0, 1)]
      val bCons = C.spmvLeft qRing (xTrue, rectQ)
      val bIncons = Vector.fromList [q (1, 1), q (0, 1), q (0, 1), q (0, 1), q (0, 1)]
      val saCons = C.solveAllLeft bdg qField (rectQ, bCons)
      val saIncons = C.solveAllLeft bdg qField (rectQ, bIncons)

      (* Check canonical RREF invariants on eMat *)
      fun verifyRref () =
        let
          val r = #rank ech
          val strictPivs =
            let
              fun go i =
                if i + 1 >= r then true
                else Vector.sub (pivs, i) < Vector.sub (pivs, i + 1) andalso go (i + 1)
            in
              Vector.length pivs = r andalso go 0
            end
          fun checkPivRows i =
            if i >= r then true
            else
              let
                val pc = Vector.sub (pivs, i)
                val leadOk = C.sub qRing (eMat, i, pc) = Q.one
                fun zeroBefore c =
                  if c >= pc then true
                  else C.sub qRing (eMat, i, c) = Q.zero andalso zeroBefore (c + 1)
                fun zeroOtherRows k =
                  if k >= C.rows eMat then true
                  else if k = i then zeroOtherRows (k + 1)
                  else C.sub qRing (eMat, k, pc) = Q.zero andalso zeroOtherRows (k + 1)
              in
                leadOk andalso zeroBefore 0 andalso zeroOtherRows 0 andalso checkPivRows (i + 1)
              end
          fun checkZeroRows i =
            if i >= C.rows eMat then true
            else
              let
                fun allZ c =
                  if c >= C.cols eMat then true
                  else C.sub qRing (eMat, i, c) = Q.zero andalso allZ (c + 1)
              in
                allZ 0 andalso checkZeroRows (i + 1)
              end
        in
          C.rows eMat = 4 andalso C.cols eMat = 5
          andalso r = 2 andalso strictPivs andalso checkPivRows 0 andalso checkZeroRows r
        end

      (* GF(2) RREF and singular solveLeft *)
      val singGf2 = C.fromTriplets gf2Ring {
        rows = 3, cols = 3,
        entries = [(0, 0, true), (0, 1, true), (1, 1, true), (1, 2, true), (2, 0, true), (2, 2, true)]
      }
      val echGf2 = C.echelonForm bdg gf2Field singGf2
      val emptyQ = C.fromTriplets qRing {rows = 0, cols = 0, entries = []}
    in
      check ("markowitzLu satisfies P*A*Q = L*U, rank = 3, det = 29/6",
        #rank luQ = 3
        andalso (#pivSign luQ = 1 orelse #pivSign luQ = ~1)
        andalso csrEq qRing (pAQ, lU)
        andalso detQ = q (29, 6));
      check ("solveLeft solves x * A = b exactly over Q",
        case xQOpt of
          SOME x => vecEq op = (C.spmvLeft qRing (x, aQ), bQ)
        | NONE => false);
      check ("echelonForm produces exact canonical RREF over Q and GF(2)",
        verifyRref ()
        andalso #rank echGf2 = 2
        andalso #pivots echGf2 = Vector.fromList [0, 1]
        andalso C.sub gf2Ring (#echelon echGf2, 0, 2) = true
        andalso C.sub gf2Ring (#echelon echGf2, 1, 2) = true);
      check ("leftNullspace and rightNullspace dimensions and exactness",
        List.length lns = 2 andalso checkLeftKernelBasis (qField, rectQ, lns)
        andalso List.length rns = 3 andalso checkRightKernelBasis (qField, rectQ, rns));
      check ("solveAllLeft handles consistent and inconsistent rectangular systems",
        case (saCons, saIncons) of
          (SOME {particular, nullBasis}, NONE) =>
            vecEq op = (C.spmvLeft qRing (particular, rectQ), bCons)
            andalso List.length nullBasis = 2
            andalso checkLeftKernelBasis (qField, rectQ, nullBasis)
        | _ => false);
      check ("singular solveLeft returns NONE and 0x0 det is 1",
        not (Option.isSome (C.solveLeft bdg gf2Field (singGf2, Vector.fromList [true, false, true])))
        andalso C.det bdg gf2Field singGf2 = false
        andalso C.det bdg qField emptyQ = Q.one
        andalso Option.isSome (C.solveLeft bdg qField (emptyQ, Vector.fromList [])));
      expectMathErr ("det rejects non-square matrix", ME.DimensionMismatch,
        fn () => C.det bdg qField rectQ)
    end

  fun testStructuredGeAndWiedemann () =
    let
      val aInv = C.fromTriplets f101 {
        rows = 6, cols = 6,
        entries = [
          (0, 0, e101 1),
          (1, 0, e101 3), (1, 1, e101 5),
          (2, 1, e101 2), (2, 2, e101 7), (2, 3, e101 4),
          (3, 2, e101 1), (3, 3, e101 9), (3, 4, e101 6),
          (4, 3, e101 2), (4, 4, e101 8), (4, 5, e101 3),
          (5, 2, e101 5), (5, 4, e101 1), (5, 5, e101 11)
        ]
      }
      val bInv = Vector.fromList (List.map e101 [4, 17, 23, 5, 9, 31])
      val sge = C.structuredGe bdg f101Field aInv

      val rng0 = Random.fromSeed 0w42
      val (xWiedOpt, rng1) = C.wiedemannSolveLeft bdg f101Field (rng0, aInv, bInv)

      val aQ = C.fromTriplets qRing {
        rows = 4, cols = 4,
        entries = [
          (0, 0, q (2, 1)), (0, 1, q (1, 1)),
          (1, 0, q (~1, 1)), (1, 1, q (3, 1)), (1, 2, q (1, 2)),
          (2, 1, q (2, 1)), (2, 2, q (4, 1)), (2, 3, q (~1, 1)),
          (3, 2, q (1, 1)), (3, 3, q (5, 1))
        ]
      }
      val bQ = Vector.fromList [q (1, 1), q (2, 1), q (~1, 1), q (3, 1)]
      val (xWQOpt, rng2) = C.wiedemannSolveLeft bdg qField (rng1, aQ, bQ)

      (* Singular Wiedemann returns NONE even with zero RHS *)
      val singP = C.fromTriplets f101 {
        rows = 3, cols = 3,
        entries = [(0, 0, e101 1), (0, 1, e101 2), (1, 0, e101 2), (1, 1, e101 4), (2, 2, e101 5)]
      }
      val (singRes, rng3) = C.wiedemannSolveLeft bdg f101Field (rng2, singP, Vector.tabulate (3, fn _ => e101 0))

      (* Tall 6x4 rank-4 -> left nullity 2 over GF(101) *)
      val tallP = C.fromTriplets f101 {
        rows = 6, cols = 4,
        entries = [
          (0, 0, e101 1), (0, 1, e101 2),
          (1, 1, e101 3), (1, 2, e101 4),
          (2, 2, e101 5), (2, 3, e101 6),
          (3, 0, e101 7), (3, 3, e101 8),
          (4, 0, e101 1), (4, 1, e101 5), (4, 2, e101 4),
          (5, 0, e101 8), (5, 1, e101 2), (5, 3, e101 8)
        ]
      }
      val (bwLeftP, rng4) = C.blockWiedemannNullspaceLeft bdg f101Field {blockSize = 3, maxBasis = 4} (rng3, tallP)

      (* Wide 4x7 rank-3 -> left nullity 1 over GF(101) *)
      val wideP = C.transpose (C.fromTriplets f101 {
        rows = 7, cols = 4,
        entries = [
          (0, 0, e101 1), (0, 3, e101 100),
          (1, 1, e101 1), (1, 3, e101 100),
          (2, 2, e101 1), (2, 3, e101 100),
          (3, 0, e101 2), (3, 1, e101 99),
          (4, 1, e101 3), (4, 2, e101 98),
          (5, 0, e101 5), (5, 2, e101 96),
          (6, 0, e101 1), (6, 1, e101 1), (6, 2, e101 1), (6, 3, e101 98)
        ]
      })
      val (bwWideP, rng5) = C.blockWiedemannNullspaceLeft bdg f101Field {blockSize = 100, maxBasis = 2} (rng4, wideP)

      (* >64-row GF(2) matrix: 76 rows x 70 cols (left nullity >= 6) *)
      val bigGf2Entries =
        let
          fun loop (c, acc) =
            if c >= 70 then acc
            else
              let
                val acc1 = (c, c, true) :: (70 + (c mod 6), c, true) :: acc
                val acc2 = if c + 1 < 70 then (c + 1, c, true) :: acc1 else acc1
              in
                loop (c + 1, acc2)
              end
        in
          loop (0, [])
        end
      val bigGf2 = C.fromTriplets gf2Ring {rows = 76, cols = 70, entries = bigGf2Entries}
      val (bwBigGf2, rng6) = C.blockWiedemannGf2Nullspace bdg {maxBasis = 6} (rng5, bigGf2)

      (* 120x120 rank-119 GF(2) bidiagonal+cycle -> left nullity 1 *)
      val entries120 =
        let
          fun loop (i, acc) =
            if i >= 119 then (119, 118, true) :: (119, 119, true) :: acc
            else loop (i + 1, (i, i, true) :: (i, i + 1, true) :: acc)
        in
          loop (0, [])
        end
      val m120Gf2 = C.fromTriplets gf2Ring {rows = 120, cols = 120, entries = entries120}
      val (bw120, _) = C.blockWiedemannGf2Nullspace bdg {maxBasis = 10} (rng6, m120Gf2)
    in
      check ("structuredGe reduces active rows and records elimOrder",
        C.rows (#reduced sge) < 6 andalso Vector.length (#elimOrder sge) > 0);
      check ("wiedemannSolveLeft solves x * A = b over GF(101) and Q and threads rng",
        Random.toString rng0 <> Random.toString rng1
        andalso (case xWiedOpt of SOME x => vecEq (#equal f101) (C.spmvLeft f101 (x, aInv), bInv) | NONE => false)
        andalso (case xWQOpt of SOME x => vecEq op = (C.spmvLeft qRing (x, aQ), bQ) | NONE => false)
        andalso not (Option.isSome singRes));
      check ("blockWiedemannNullspaceLeft tall and wide matrices over GF(101)",
        List.length bwLeftP = 2 andalso checkLeftKernelBasis (f101Field, tallP, bwLeftP)
        andalso List.length bwWideP = 1 andalso checkLeftKernelBasis (f101Field, wideP, bwWideP));
      check ("blockWiedemannGf2Nullspace >64 rows (76x70) and 120x120 rank-119",
        List.length bwBigGf2 >= 3 andalso checkLeftKernelBasis (gf2Field, bigGf2, bwBigGf2)
        andalso List.length bw120 = 1 andalso checkLeftKernelBasis (gf2Field, m120Gf2, bw120));
      expectMathErr ("blockWiedemannNullspaceLeft rejects blockSize=0", ME.Domain,
        fn () => C.blockWiedemannNullspaceLeft bdg f101Field {blockSize = 0, maxBasis = 2} (rng0, tallP));
      expectMathErr ("blockWiedemannGf2Nullspace rejects negative maxBasis", ME.Domain,
        fn () => C.blockWiedemannGf2Nullspace bdg {maxBasis = ~1} (rng0, bigGf2))
    end

  fun testDixonLifting () =
    let
      (* Rational matrix x * A = b requiring column denominator clearing *)
      val aQ = C.fromTriplets qRing {
        rows = 4, cols = 4,
        entries = [
          (0, 0, q (17, 3)), (0, 1, q (~5, 7)),
          (1, 0, q (2, 11)), (1, 1, q (19, 5)), (1, 2, q (~7, 13)),
          (2, 1, q (11, 2)), (2, 2, q (23, 3)), (2, 3, q (~3, 17)),
          (3, 0, q (1, 5)), (3, 2, q (13, 7)), (3, 3, q (29, 2))
        ]
      }
      val bQ = Vector.fromList [q (12345, 7), q (~98765, 11), q (54321, 13), q (7777, 19)]
      val xRatOpt = C.dixonSolveRat bdg (aQ, bQ)
      val xLuOpt = C.solveLeft bdg qField (aQ, bQ)

      (* Integer matrix x * A = b with large unbalanced rational solution *)
      val aZ = C.fromTriplets zCtx {
        rows = 3, cols = 3,
        entries = [
          (0, 0, z 1000003), (0, 1, z ~7),
          (1, 0, z 5), (1, 1, z 999983), (1, 2, z ~11),
          (2, 1, z 13), (2, 2, z 1000033)
        ]
      }
      val bZ = Vector.fromList [z 123456789, z ~987654321, z 555555555]
      val xIntOpt = C.dixonSolveInt bdg (aZ, bZ)
      val aZAsQ = C.fromTriplets qRing {
        rows = 3, cols = 3,
        entries = List.map (fn (r, c, v) => (r, c, Q.fromIntInf v)) (C.toTriplets aZ)
      }
      val bZAsQ = Vector.map Q.fromIntInf bZ

      (* Prime collision across all 10 seed primes + 1073741621 *)
      val elevenPrimes = List.map IntInf.fromInt [
        1073741789, 1073741783, 1073741741, 1073741723, 1073741719,
        1073741717, 1073741689, 1073741671, 1073741663, 1073741651,
        1073741621
      ]
      val prod11 = List.foldl IntInf.* (z 1) elevenPrimes
      val aCollide = C.fromTriplets zCtx {
        rows = 2, cols = 2,
        entries = [(0, 0, prod11), (0, 1, z 5), (1, 1, z 3)]
      }
      val bCollide = Vector.fromList [z 17, z 6]
      val xColOpt = C.dixonSolveInt bdg (aCollide, bCollide)
      val aColAsQ = C.fromTriplets qRing {
        rows = 2, cols = 2,
        entries = [(0, 0, Q.fromIntInf prod11), (0, 1, q (5, 1)), (1, 1, q (3, 1))]
      }
      val bColAsQ = Vector.fromList [q (17, 1), q (6, 1)]

      (* Singular matrix returns NONE even with zero RHS *)
      val singZ = C.fromTriplets zCtx {
        rows = 2, cols = 2,
        entries = [(0, 0, z 2), (0, 1, z 4), (1, 0, z 3), (1, 1, z 6)]
      }
    in
      check ("dixonSolveRat matches solveLeft over Q and certifies x * A = b",
        case (xRatOpt, xLuOpt) of
          (SOME xd, SOME xl) =>
            vecEq op = (xd, xl) andalso vecEq op = (C.spmvLeft qRing (xd, aQ), bQ)
        | _ => false);
      check ("dixonSolveInt certifies exact rational solution of x * A = b",
        case xIntOpt of
          SOME x => vecEq op = (C.spmvLeft qRing (x, aZAsQ), bZAsQ)
        | NONE => false);
      check ("dixonSolveInt survives 11-prime collision",
        case xColOpt of
          SOME x => vecEq op = (C.spmvLeft qRing (x, aColAsQ), bColAsQ)
        | NONE => false);
      check ("dixonSolveInt returns NONE on singular matrix with zero RHS",
        not (Option.isSome (C.dixonSolveInt bdg (singZ, Vector.fromList [z 0, z 0]))))
    end

  fun isValidRowHnf (h : IntInf.int C.csr) : bool =
    let
      val m = C.rows h
      val n = C.cols h
      fun rowFirstNz i =
        let
          fun scan c =
            if c >= n then NONE
            else
              let val v = C.sub zCtx (h, i, c)
              in if v = z 0 then scan (c + 1) else SOME (c, v) end
        in
          scan 0
        end
      fun checkRows (i, prevPiv, sawZero) =
        if i >= m then true
        else
          case rowFirstNz i of
            NONE => checkRows (i + 1, prevPiv, true)
          | SOME (pc, pv) =>
              if sawZero orelse pc <= prevPiv orelse IntInf.<= (pv, z 0) then false
              else
                let
                  fun checkAbove k =
                    if k >= i then true
                    else
                      let val v = C.sub zCtx (h, k, pc)
                      in
                        IntInf.>= (v, z 0) andalso IntInf.< (v, pv) andalso checkAbove (k + 1)
                      end
                in
                  checkAbove 0 andalso checkRows (i + 1, pc, false)
                end
    in
      checkRows (0, ~1, false)
    end

  fun isAscendingDivChain (ds : IntInf.int list) : bool =
    case ds of
      [] => true
    | d0 :: rest =>
        if IntInf.<= (d0, z 0) then false
        else
          let
            fun go (_, []) = true
              | go (prev, d :: xs) =
                  IntInf.> (d, z 0) andalso IntInf.rem (d, prev) = z 0 andalso go (d, xs)
          in
            go (d0, rest)
          end

  fun testHnfSnfAndModularSolution () =
    let
      (* Row HNF exact cases *)
      val hIn1 = C.fromTriplets zCtx {
        rows = 2, cols = 2,
        entries = [(0, 0, z 2), (0, 1, z 3), (1, 0, z 4), (1, 1, z 5)]
      }
      val hOut1 = C.sparseHnfInt bdg hIn1
      val hExp1 = C.fromTriplets zCtx {
        rows = 2, cols = 2,
        entries = [(0, 0, z 2), (1, 1, z 1)]
      }

      val hIn2 = C.fromTriplets zCtx {
        rows = 3, cols = 3,
        entries = [
          (0, 0, z 6), (0, 1, z 4), (0, 2, z 2),
          (1, 0, z 9), (1, 1, z 6), (1, 2, z 5),
          (2, 0, z 15), (2, 1, z 10), (2, 2, z 7)
        ]
      }
      val hOut2 = C.sparseHnfInt bdg hIn2
      val hExp2 = C.fromTriplets zCtx {
        rows = 3, cols = 3,
        entries = [(0, 0, z 3), (0, 1, z 2), (0, 2, z 3), (1, 2, z 4)]
      }

      (* Negative & rectangular HNF *)
      val hIn3 = C.fromTriplets zCtx {
        rows = 4, cols = 3,
        entries = [
          (0, 0, z ~4), (0, 1, z ~6), (0, 2, z 2),
          (1, 0, z 6), (1, 1, z 9), (1, 2, z 5),
          (2, 1, z ~3), (2, 2, z 7),
          (3, 0, z 2), (3, 1, z 0), (3, 2, z ~1)
        ]
      }
      val hOut3 = C.sparseHnfInt bdg hIn3

      (* Sparse SNF tests *)
      val snfDiag = C.fromTriplets zCtx {
        rows = 3, cols = 3,
        entries = [(0, 0, z 6), (1, 1, z 10), (2, 2, z 15)]
      }
      val snf2x2 = C.fromTriplets zCtx {
        rows = 2, cols = 2,
        entries = [(0, 0, z 2), (0, 1, z 1), (1, 1, z 2)]
      }
      val snfZero = C.fromTriplets zCtx {rows = 3, cols = 4, entries = []}

      (* Unimodularly scrambled diagonal [2, 6, 12, 60] *)
      val d4 = C.fromTriplets zCtx {
        rows = 4, cols = 4,
        entries = [(0, 0, z 2), (1, 1, z 6), (2, 2, z 12), (3, 3, z 60)]
      }
      val uL = C.fromTriplets zCtx {
        rows = 4, cols = 4,
        entries = [
          (0, 0, z 1), (1, 0, z 3), (1, 1, z 1),
          (2, 0, z ~2), (2, 1, z 5), (2, 2, z 1),
          (3, 0, z 4), (3, 1, z ~1), (3, 2, z 2), (3, 3, z 1)
        ]
      }
      val vU = C.fromTriplets zCtx {
        rows = 4, cols = 4,
        entries = [
          (0, 0, z 1), (0, 1, z ~2), (0, 2, z 1), (0, 3, z 3),
          (1, 1, z 1), (1, 2, z ~4), (1, 3, z 2),
          (2, 2, z 1), (2, 3, z ~5),
          (3, 3, z 1)
        ]
      }
      val scrambled4 = C.mul zCtx (uL, C.mul zCtx (d4, vU))

      (* Sparse 50x50 block: 46 unimodular chain rows + 4x4 scrambled torsion core *)
      val bigSnfEntries =
        let
          fun addChain (i, acc) =
            if i >= 46 then acc
            else
              let
                val a1 = (i, i, z 1) :: acc
                val a2 = if i + 1 < 46 then (i, i + 1, z ~1) :: a1 else a1
              in
                addChain (i + 1, a2)
              end
          val coreTrips = List.map (fn (r, c, v) => (46 + r, 46 + c, v)) (C.toTriplets scrambled4)
        in
          addChain (0, coreTrips)
        end
      val bigSnfMat = C.fromTriplets zCtx {rows = 50, cols = 50, entries = bigSnfEntries}
      val bigSnfRes = C.sparseSnfInt bdg bigSnfMat
      val expectedBigSnf = List.tabulate (46, fn _ => z 1) @ [z 2, z 6, z 12, z 60]

      (* Modular solution: prime, composite consistent & inconsistent *)
      val modA1 = C.fromTriplets zCtx {rows = 1, cols = 2, entries = [(0, 0, z 2), (0, 1, z 4)]}
      val solMod6Ok = C.modularSolution bdg (modA1, Vector.fromList [z 4, z 2], z 6)
      val solMod6No = C.modularSolution bdg (modA1, Vector.fromList [z 4, z 5], z 6)

      val modA2 = C.fromTriplets zCtx {rows = 1, cols = 2, entries = [(0, 0, z 2), (0, 1, z 1)]}
      val solMod6B = C.modularSolution bdg (modA2, Vector.fromList [z 0, z 3], z 6)

      val modA3 = C.fromTriplets zCtx {
        rows = 3, cols = 4,
        entries = [
          (0, 0, z 4), (0, 1, z 6), (0, 2, z 10),
          (1, 1, z 9), (1, 2, z 3), (1, 3, z 15),
          (2, 0, z 2), (2, 2, z 5), (2, 3, z 7)
        ]
      }
      val xSeed3 = Vector.fromList [z 7, z 13, z 29]
      val bMod360 = Vector.map (fn v => IntInf.mod (v, z 360)) (C.spmvLeft zCtx (xSeed3, modA3))
      val solMod360 = C.modularSolution bdg (modA3, bMod360, z 360)
      val bMod101 = Vector.map (fn v => IntInf.mod (v, z 101)) (C.spmvLeft zCtx (xSeed3, modA3))
      val solMod101 = C.modularSolution bdg (modA3, bMod101, z 101)

      fun verifyModSol (a, b, mMod, solOpt) =
        case solOpt of
          NONE => false
        | SOME x =>
            let
              val inRange = Vector.foldl (fn (xi, acc) =>
                acc andalso IntInf.>= (xi, z 0) andalso IntInf.< (xi, mMod)) true x
              val prod = Vector.map (fn v => IntInf.mod (v, mMod)) (C.spmvLeft zCtx (x, a))
              val bNorm = Vector.map (fn v => IntInf.mod (v, mMod)) b
            in
              inRange andalso vecEq op = (prod, bNorm)
            end
    in
      check ("sparseHnfInt exact canonical outputs and invariants",
        csrEq zCtx (hOut1, hExp1)
        andalso csrEq zCtx (hOut2, hExp2)
        andalso isValidRowHnf hOut1
        andalso isValidRowHnf hOut2
        andalso isValidRowHnf hOut3
        andalso C.rows hOut3 = 4 andalso C.cols hOut3 = 3);
      check ("sparseSnfInt exact ascending elementary divisors",
        C.sparseSnfInt bdg snfZero = []
        andalso C.sparseSnfInt bdg snf2x2 = [z 1, z 4]
        andalso C.sparseSnfInt bdg snfDiag = [z 1, z 30, z 30]
        andalso C.sparseSnfInt bdg scrambled4 = [z 2, z 6, z 12, z 60]
        andalso bigSnfRes = expectedBigSnf
        andalso isAscendingDivChain bigSnfRes);
      check ("modularSolution prime & composite moduli (consistent and inconsistent)",
        verifyModSol (modA1, Vector.fromList [z 4, z 2], z 6, solMod6Ok)
        andalso not (Option.isSome solMod6No)
        andalso verifyModSol (modA2, Vector.fromList [z 0, z 3], z 6, solMod6B)
        andalso verifyModSol (modA3, bMod360, z 360, solMod360)
        andalso verifyModSol (modA3, bMod101, z 101, solMod101)
        andalso Option.isSome (C.modularSolution bdg (modA3, Vector.fromList [z 5, z 7, z 9, z 11], z 1)));
      expectMathErr ("modularSolution rejects modulus 0", ME.Domain,
        fn () => C.modularSolution bdg (modA1, Vector.fromList [z 0, z 0], z 0))
    end

  fun testBudgetEnforcement () =
    let
      (* 8x8 full-rank SPD integer/rational matrix (7*I + 2*u*u^T, all entries >= 2) *)
      val dense8Entries =
        let
          fun loopI (i, acc) =
            if i >= 8 then acc
            else
              let
                fun loopJ (j, a) =
                  if j >= 8 then a
                  else
                    let
                      val v = 2 * (i + 1) * (j + 1) + (if i = j then 7 else 0)
                    in
                      loopJ (j + 1, (i, j, q (v, 1)) :: a)
                    end
              in
                loopI (i + 1, loopJ (0, acc))
              end
        in
          loopI (0, [])
        end
      val dense8Q = C.fromTriplets qRing {rows = 8, cols = 8, entries = dense8Entries}
      val dense8Z = C.fromTriplets zCtx {
        rows = 8, cols = 8,
        entries = List.map (fn (r, c, qv) => (r, c, Q.num qv)) dense8Entries
      }
      val tightFill : C.budget = {maxNnz = 5, maxFillFactor = 1, maxIters = 10000}
      val tightIter : C.budget = {maxNnz = 100000, maxFillFactor = 100, maxIters = 2}
      val badBdg : C.budget = {maxNnz = ~1, maxFillFactor = 10, maxIters = 10}
      val rhsQ8 = Vector.tabulate (8, fn i => q (i + 1, 1))
      val rhsZ8 = Vector.tabulate (8, fn i => z (i + 1))
    in
      expectMathErr ("markowitzLu enforces tight maxNnz budget", ME.Budget,
        fn () => C.markowitzLu tightFill qField dense8Q);
      expectMathErr ("markowitzLu enforces tight maxIters budget", ME.Budget,
        fn () => C.markowitzLu tightIter qField dense8Q);
      expectMathErr ("echelonForm enforces tight budget", ME.Budget,
        fn () => C.echelonForm tightFill qField dense8Q);
      expectMathErr ("wiedemannSolveLeft enforces tight maxIters budget", ME.Budget,
        fn () => C.wiedemannSolveLeft tightIter qField (Random.fromSeed 0w1, dense8Q, rhsQ8));
      expectMathErr ("sparseHnfInt enforces tight budget", ME.Budget,
        fn () => C.sparseHnfInt tightFill dense8Z);
      expectMathErr ("sparseSnfInt enforces tight maxIters budget", ME.Budget,
        fn () => C.sparseSnfInt tightIter dense8Z);
      expectMathErr ("modularSolution enforces tight maxIters budget", ME.Budget,
        fn () => C.modularSolution tightIter (dense8Z, rhsZ8, z 12));
      expectMathErr ("negative budget raises Domain", ME.Domain,
        fn () => C.rank badBdg qField dense8Q)
    end

  val tests =
    Test.describe "sparse/exact-core"
      [Test.it "csr-construction-and-arithmetic" testCsrConstructionAndArithmetic,
       Test.it "lu-rref-rank-det-null-and-left-solves" testLuRrefRankDetNullAndLeftSolves,
       Test.it "structured-ge-and-wiedemann" testStructuredGeAndWiedemann,
       Test.it "dixon-lifting" testDixonLifting,
       Test.it "hnf-snf-and-modular-solution" testHnfSnfAndModularSolution,
       Test.it "budget-enforcement" testBudgetEnforcement]
end

structure SparseExactCoreTestsMain =
  Main (struct val name = "sparse/exact-core" val tests = SparseExactCoreTests.tests end)
val () = SparseExactCoreTestsMain.main ()
