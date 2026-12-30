(* Interoperability bridge between dense `IntMat`, `RatMat`, and `MatCtx`
   matrices and exact sparse `SparseExactCore.csr` matrices, plus Magma-style
   row-vector sparse matrix helpers (Magma V2.30 Chapter `H28`).

   Implements: SPARSE_MAT_BRIDGE *)
structure SparseMatBridge :> SPARSE_MAT_BRIDGE =
struct
  structure SC = SparseExactCore
  structure E = MathError
  structure Q = Rational
  structure RC = RingCtx

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Internal helpers ---- *)

  fun matCtxDims (oper : string, m : 'a MatCtx.mat) : int * int =
    let
      val r = Vector.length m
    in
      if r = 0 then (0, 0)
      else
        let
          val c = Vector.length (Vector.sub (m, 0))
          fun check i =
            if i >= r then ()
            else if Vector.length (Vector.sub (m, i)) <> c then
              E.raiseError (E.DimensionMismatch, oper, "ragged matrix rows")
            else check (i + 1)
          val () = check 1
        in
          (r, c)
        end
    end

  fun clearDenomVec (v : Q.t vector) : IntInf.int vector =
    let
      val n = Vector.length v
      fun foldLcm (i, acc) =
        if i >= n then acc
        else foldLcm (i + 1, Q.lcm (acc, Q.den (Vector.sub (v, i))))
      val l = foldLcm (0, oneI)
      val scaled = Vector.tabulate (n, fn i =>
        let val x = Vector.sub (v, i) in
          IntInf.* (Q.num x, IntInf.quot (l, Q.den x))
        end)
      fun foldGcd (i, acc) =
        if i >= n then acc
        else foldGcd (i + 1, Q.gcd (acc, IntInf.abs (Vector.sub (scaled, i))))
      val g = foldGcd (0, zeroI)
    in
      if g = zeroI orelse g = oneI then scaled
      else Vector.map (fn x => IntInf.quot (x, g)) scaled
    end

  (* ---- Dense / sparse lossless conversions ---- *)

  fun intMatToCsr (m : IntMat.t) : IntInf.int SC.csr =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
      fun collectRow (i, j, acc) =
        if j < 0 then acc
        else
          let val v = IntMat.sub (m, i, j) in
            if v = zeroI then collectRow (i, j - 1, acc)
            else collectRow (i, j - 1, (i, j, v) :: acc)
          end
      fun collectAll (i, acc) =
        if i < 0 then acc
        else collectAll (i - 1, collectRow (i, c - 1, acc))
      val entries = collectAll (r - 1, [])
    in
      SC.fromTriplets RC.intRingCtx {rows = r, cols = c, entries = entries}
    end

  fun csrToIntMat (m : IntInf.int SC.csr) : IntMat.t =
    let
      val r = SC.rows m
      val c = SC.cols m
      val () = MathBudget.checkMatrixDim (MathBudget.default, "SparseMatBridge.csrToIntMat", r, c)
    in
      if r = 0 orelse c = 0 then IntMat.zero (r, c)
      else
        let
          val grid = Array.tabulate (r, fn _ => Array.array (c, zeroI))
          val () = List.app (fn (i, j, v) => Array.update (Array.sub (grid, i), j, v)) (SC.toTriplets m)
        in
          IntMat.fromRows (Vector.tabulate (r, fn i => Array.vector (Array.sub (grid, i))))
        end
    end

  fun ratMatToCsr (m : RatMat.t) : Q.t SC.csr =
    let
      val r = RatMat.rows m
      val c = RatMat.cols m
      fun collectRow (i, j, acc) =
        if j < 0 then acc
        else
          let val v = RatMat.sub (m, i, j) in
            if Q.isZero v then collectRow (i, j - 1, acc)
            else collectRow (i, j - 1, (i, j, v) :: acc)
          end
      fun collectAll (i, acc) =
        if i < 0 then acc
        else collectAll (i - 1, collectRow (i, c - 1, acc))
      val entries = collectAll (r - 1, [])
    in
      SC.fromTriplets (#ring RC.ratFieldCtx) {rows = r, cols = c, entries = entries}
    end

  fun csrToRatMat (m : Q.t SC.csr) : RatMat.t =
    let
      val r = SC.rows m
      val c = SC.cols m
      val () = MathBudget.checkMatrixDim (MathBudget.default, "SparseMatBridge.csrToRatMat", r, c)
    in
      if r = 0 orelse c = 0 then RatMat.fromIntMat (IntMat.zero (r, c))
      else
        let
          val grid = Array.tabulate (r, fn _ => Array.array (c, Q.zero))
          val () = List.app (fn (i, j, v) => Array.update (Array.sub (grid, i), j, v)) (SC.toTriplets m)
        in
          RatMat.fromRows (Vector.tabulate (r, fn i => Array.vector (Array.sub (grid, i))))
        end
    end

  fun matCtxToCsrDims (ctx : 'a RC.ring_ctx) (r : int, c : int, m : 'a MatCtx.mat) : 'a SC.csr =
    let
      val () =
        if r < 0 orelse c < 0 then
          E.raiseError (E.Domain, "SparseMatBridge.matCtxToCsrDims", "negative dimensions")
        else ()
      val rm = Vector.length m
    in
      if rm <> r then
        E.raiseError (E.DimensionMismatch, "SparseMatBridge.matCtxToCsrDims", "row count mismatch")
      else
        let
          fun collectRow (i, row, j, acc) =
            if j < 0 then acc
            else
              let val v = Vector.sub (row, j) in
                if #isZero ctx v then collectRow (i, row, j - 1, acc)
                else collectRow (i, row, j - 1, (i, j, v) :: acc)
              end
          fun collectAll (i, acc) =
            if i < 0 then acc
            else
              let val row = Vector.sub (m, i) in
                if Vector.length row <> c then
                  E.raiseError (E.DimensionMismatch, "SparseMatBridge.matCtxToCsrDims", "column count mismatch")
                else collectAll (i - 1, collectRow (i, row, c - 1, acc))
              end
          val entries = collectAll (r - 1, [])
        in
          SC.fromTriplets ctx {rows = r, cols = c, entries = entries}
        end
    end

  fun matCtxToCsr (ctx : 'a RC.ring_ctx) (m : 'a MatCtx.mat) : 'a SC.csr =
    let
      val (r, c) = matCtxDims ("SparseMatBridge.matCtxToCsr", m)
    in
      matCtxToCsrDims ctx (r, c, m)
    end

  fun csrToMatCtx (ctx : 'a RC.ring_ctx) (m : 'a SC.csr) : 'a MatCtx.mat =
    let
      val r = SC.rows m
      val c = SC.cols m
      val () = MathBudget.checkMatrixDim (MathBudget.default, "SparseMatBridge.csrToMatCtx", r, c)
    in
      if r = 0 then Vector.fromList []
      else
        let
          val grid = Array.tabulate (r, fn _ => Array.array (c, #zero ctx))
          val () = List.app (fn (i, j, v) => Array.update (Array.sub (grid, i), j, v)) (SC.toTriplets m)
        in
          Vector.tabulate (r, fn i => Array.vector (Array.sub (grid, i)))
        end
    end

  fun intCsrToRatCsr (m : IntInf.int SC.csr) : Q.t SC.csr =
    let
      val entries = List.map (fn (i, j, v) => (i, j, Q.fromIntInf v)) (SC.toTriplets m)
    in
      SC.fromTriplets (#ring RC.ratFieldCtx) {rows = SC.rows m, cols = SC.cols m, entries = entries}
    end

  fun clearDenomCsr (m : Q.t SC.csr) : IntInf.int SC.csr * IntInf.int =
    let
      val trips = SC.toTriplets m
      val denom = List.foldl (fn ((_, _, v), acc) => Q.lcm (acc, Q.den v)) oneI trips
      val intTrips =
        List.map (fn (i, j, v) => (i, j, IntInf.* (Q.num v, IntInf.quot (denom, Q.den v)))) trips
    in
      (SC.fromTriplets RC.intRingCtx {rows = SC.rows m, cols = SC.cols m, entries = intTrips}, denom)
    end

  (* ---- Structural sparse constructors and combinators ---- *)

  fun zero (ctx : 'a RC.ring_ctx) (r : int, c : int) : 'a SC.csr =
    SC.fromTriplets ctx {rows = r, cols = c, entries = []}

  fun identity (ctx : 'a RC.ring_ctx) (n : int) : 'a SC.csr =
    if n < 0 then
      E.raiseError (E.Domain, "SparseMatBridge.identity", "dimension must be >= 0")
    else
      let
        val oneV = #one ctx
        val entries =
          if #isZero ctx oneV then []
          else List.tabulate (n, fn i => (i, i, oneV))
      in
        SC.fromTriplets ctx {rows = n, cols = n, entries = entries}
      end

  fun diagonal (ctx : 'a RC.ring_ctx) (ds : 'a vector) : 'a SC.csr =
    let
      val n = Vector.length ds
      fun collect (i, acc) =
        if i < 0 then acc
        else
          let val v = Vector.sub (ds, i) in
            if #isZero ctx v then collect (i - 1, acc)
            else collect (i - 1, (i, i, v) :: acc)
          end
    in
      SC.fromTriplets ctx {rows = n, cols = n, entries = collect (n - 1, [])}
    end

  fun density (m : 'a SC.csr) : Q.t =
    let
      val total = IntInf.* (IntInf.fromInt (SC.rows m), IntInf.fromInt (SC.cols m))
    in
      if total = zeroI then Q.zero
      else Q.make (IntInf.fromInt (SC.nnz m), total)
    end

  fun equal (ctx : 'a RC.ring_ctx) (a : 'a SC.csr, b : 'a SC.csr) : bool =
    SC.rows a = SC.rows b andalso SC.cols a = SC.cols b andalso SC.nnz a = SC.nnz b andalso
    let
      fun eqTrips ([], []) = true
        | eqTrips ((r1, c1, v1) :: xs, (r2, c2, v2) :: ys) =
            r1 = r2 andalso c1 = c2 andalso #equal ctx (v1, v2) andalso eqTrips (xs, ys)
        | eqTrips _ = false
    in
      eqTrips (SC.toTriplets a, SC.toTriplets b)
    end

  fun directSum (ctx : 'a RC.ring_ctx) (mats : 'a SC.csr list) : 'a SC.csr =
    let
      fun gather ([], rOff, cOff, accRev) =
            SC.fromTriplets ctx {rows = rOff, cols = cOff, entries = List.rev accRev}
        | gather (m :: ms, rOff, cOff, accRev) =
            let
              val acc' =
                List.foldl (fn ((i, j, v), acc) => (rOff + i, cOff + j, v) :: acc)
                  accRev (SC.toTriplets m)
            in
              gather (ms, rOff + SC.rows m, cOff + SC.cols m, acc')
            end
    in
      gather (mats, 0, 0, [])
    end

  fun kronecker (ctx : 'a RC.ring_ctx) (a : 'a SC.csr, b : 'a SC.csr) : 'a SC.csr =
    let
      val ra = SC.rows a
      val ca = SC.cols a
      val rb = SC.rows b
      val cb = SC.cols b
      val ta = SC.toTriplets a
      val tb = SC.toTriplets b
      val mulF = #mul ctx
      val isZero = #isZero ctx
      val entries =
        List.foldl (fn ((ia, ja, va), acc) =>
          List.foldl (fn ((ib, jb, vb), acc2) =>
            let val prod = mulF (va, vb) in
              if isZero prod then acc2
              else (ia * rb + ib, ja * cb + jb, prod) :: acc2
            end) acc tb) [] ta
    in
      SC.fromTriplets ctx {rows = ra * rb, cols = ca * cb, entries = entries}
    end

  fun verticalJoin (ctx : 'a RC.ring_ctx) (mats : 'a SC.csr list) : 'a SC.csr =
    case mats of
      [] => zero ctx (0, 0)
    | m0 :: _ =>
        let
          val c = SC.cols m0
          fun gather ([], rOff, accRev) =
                SC.fromTriplets ctx {rows = rOff, cols = c, entries = List.rev accRev}
            | gather (m :: ms, rOff, accRev) =
                if SC.cols m <> c then
                  E.raiseError (E.DimensionMismatch, "SparseMatBridge.verticalJoin", "column counts differ")
                else
                  let
                    val acc' =
                      List.foldl (fn ((i, j, v), acc) => (rOff + i, j, v) :: acc)
                        accRev (SC.toTriplets m)
                  in
                    gather (ms, rOff + SC.rows m, acc')
                  end
        in
          gather (mats, 0, [])
        end

  fun horizontalJoin (ctx : 'a RC.ring_ctx) (mats : 'a SC.csr list) : 'a SC.csr =
    case mats of
      [] => zero ctx (0, 0)
    | m0 :: _ =>
        let
          val r = SC.rows m0
          fun gather ([], cOff, accRev) =
                SC.fromTriplets ctx {rows = r, cols = cOff, entries = List.rev accRev}
            | gather (m :: ms, cOff, accRev) =
                if SC.rows m <> r then
                  E.raiseError (E.DimensionMismatch, "SparseMatBridge.horizontalJoin", "row counts differ")
                else
                  let
                    val acc' =
                      List.foldl (fn ((i, j, v), acc) => (i, cOff + j, v) :: acc)
                        accRev (SC.toTriplets m)
                  in
                    gather (ms, cOff + SC.cols m, acc')
                  end
        in
          gather (mats, 0, [])
        end

  fun submatrix (ctx : 'a RC.ring_ctx)
      (m : 'a SC.csr, {rowStart : int, numRows : int, colStart : int, numCols : int}) : 'a SC.csr =
    let
      val r = SC.rows m
      val c = SC.cols m
    in
      if rowStart < 0 orelse colStart < 0 orelse numRows < 0 orelse numCols < 0
         orelse rowStart + numRows > r orelse colStart + numCols > c then
        E.raiseError (E.Domain, "SparseMatBridge.submatrix", "submatrix slice out of bounds")
      else
        let
          val rEnd = rowStart + numRows
          val cEnd = colStart + numCols
          val entries =
            List.foldl (fn ((i, j, v), acc) =>
              if i >= rowStart andalso i < rEnd andalso j >= colStart andalso j < cEnd then
                (i - rowStart, j - colStart, v) :: acc
              else acc) [] (SC.toTriplets m)
        in
          SC.fromTriplets ctx {rows = numRows, cols = numCols, entries = entries}
        end
    end

  (* ---- Exact sparse linear algebra helpers ---- *)

  fun rank (bdg : SC.budget) (ctx : 'a RC.field_ctx) (a : 'a SC.csr) : int =
    SC.rank bdg ctx a

  fun echelonForm (bdg : SC.budget) (ctx : 'a RC.field_ctx) (a : 'a SC.csr)
      : {echelon : 'a SC.csr, pivots : int vector, rank : int} =
    SC.echelonForm bdg ctx a

  fun rowSpace (bdg : SC.budget) (ctx : 'a RC.field_ctx) (a : 'a SC.csr) : 'a SC.csr =
    let
      val {echelon, rank = rk, ...} = SC.echelonForm bdg ctx a
      val c = SC.cols a
    in
      if rk = 0 then zero (#ring ctx) (0, c)
      else submatrix (#ring ctx) (echelon, {rowStart = 0, numRows = rk, colStart = 0, numCols = c})
    end

  fun rowsToCsr (ctx : 'a RC.ring_ctx) (nCols : int, rows : 'a vector list) : 'a SC.csr =
    let
      val isZero = #isZero ctx
      fun gather ([], rowIdx, acc) =
            SC.fromTriplets ctx {rows = rowIdx, cols = nCols, entries = acc}
        | gather (v :: vs, rowIdx, acc) =
            let
              fun addCols (j, a) =
                if j < 0 then a
                else
                  let val x = Vector.sub (v, j) in
                    if isZero x then addCols (j - 1, a)
                    else addCols (j - 1, (rowIdx, j, x) :: a)
                  end
            in
              gather (vs, rowIdx + 1, addCols (nCols - 1, acc))
            end
    in
      gather (rows, 0, [])
    end

  fun leftKernel (bdg : SC.budget) (ctx : 'a RC.field_ctx) (a : 'a SC.csr) : 'a SC.csr =
    let
      val r = SC.rows a
      val basis = SC.leftNullspace bdg ctx a
    in
      rowsToCsr (#ring ctx) (r, basis)
    end

  fun solveAllLeft (bdg : SC.budget) (ctx : 'a RC.field_ctx) (a : 'a SC.csr, b : 'a vector)
      : {particular : 'a vector, nullBasis : 'a vector list} option =
    SC.solveAllLeft bdg ctx (a, b)

  fun solveLeft (bdg : SC.budget) (ctx : 'a RC.field_ctx) (a : 'a SC.csr, b : 'a vector) : 'a vector option =
    Option.map #particular (SC.solveAllLeft bdg ctx (a, b))

  fun solveMatLeft (bdg : SC.budget) (ctx : 'a RC.field_ctx) (a : 'a SC.csr, b : 'a SC.csr) : 'a SC.csr option =
    let
      val ra = SC.rows a
      val ca = SC.cols a
      val rb = SC.rows b
      val cb = SC.cols b
      val rCtx = #ring ctx
    in
      if ca <> cb then
        E.raiseError (E.DimensionMismatch, "SparseMatBridge.solveMatLeft", "column counts of a and b differ")
      else if rb = 0 then
        SOME (zero rCtx (0, ra))
      else
        let
          val rowBuckets : (int * 'a) list array = Array.array (rb, [])
          val () = List.app (fn (i, j, v) => Array.update (rowBuckets, i, (j, v) :: Array.sub (rowBuckets, i)))
            (SC.toTriplets b)
          fun solveRow i =
            let
              val rhsArr = Array.array (cb, #zero rCtx)
              val () = List.app (fn (j, v) => Array.update (rhsArr, j, v)) (Array.sub (rowBuckets, i))
            in
              solveLeft bdg ctx (a, Array.vector rhsArr)
            end
          fun loop (i, accRev) =
            if i >= rb then SOME (rowsToCsr rCtx (ra, List.rev accRev))
            else
              case solveRow i of
                NONE => NONE
              | SOME sol => loop (i + 1, sol :: accRev)
        in
          loop (0, [])
        end
    end

  fun hnfInt (bdg : SC.budget) (a : IntInf.int SC.csr) : IntInf.int SC.csr =
    SC.sparseHnfInt bdg a

  fun snfInt (bdg : SC.budget) (a : IntInf.int SC.csr) : IntInf.int list =
    SC.sparseSnfInt bdg a

  fun leftKernelInt (bdg : SC.budget) (a : IntInf.int SC.csr) : IntInf.int SC.csr =
    let
      val r = SC.rows a
      val c = SC.cols a
    in
      if r = 0 then zero RC.intRingCtx (0, 0)
      else if c = 0 then identity RC.intRingCtx r
      else
        let
          val qNull = SC.leftNullspace bdg RC.ratFieldCtx (intCsrToRatCsr a)
        in
          case qNull of
            [] => zero RC.intRingCtx (0, r)
          | _ =>
              let
                val intRows = Vector.fromList (List.map clearDenomVec qNull)
                val kMat = IntMat.fromRows intRows
                val sat = IntMat.saturate (kMat, zeroI)
                val h = IntMat.hnf sat
                val rk = IntMat.rank h
                val nzRows =
                  if rk = 0 then IntMat.zero (0, r)
                  else IntMat.tabulate (rk, r, fn (i, j) => IntMat.sub (h, i, j))
              in
                intMatToCsr nzRows
              end
        end
    end

  fun modularSolution (bdg : SC.budget)
      (a : IntInf.int SC.csr, b : IntInf.int vector, m : IntInf.int) : IntInf.int vector option =
    SC.modularSolution bdg (a, b, m)
end
