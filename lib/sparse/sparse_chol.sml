(* Supernodal BLAS-3 and simplicial sparse Cholesky factorization
   (`P A P^H = L L^H`) for symmetric/Hermitian positive-definite matrices,
   supporting real (`F64`, `F32`) and complex (`C128`, `C64`) dtypes,
   symbolic/numeric split, iterative refinement, and Davis-Hager rank-1
   updates and downdates.

   Implements: SPARSE_CHOL *)
structure SparseChol :> SPARSE_CHOL =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure M = SparseMat
  structure DS = DynSparse
  structure O = SparseOrder

  type options = {
    ordering : O.ordering,
    supernodal : bool,
    relaxMerge : int,
    refineSteps : int,
    limits : L.t
  }

  val defaultOptions : options = {
    ordering = O.Amd,
    supernodal = true,
    relaxMerge = 4,
    refineSteps = 1,
    limits = L.default
  }

  datatype num_kind = KReal | KComplex

  type supernode = {
    cStart : int,
    cEnd : int,
    rows : int vector
  }

  type 'a symbolic = {
    dtype : 'a D.dtype,
    kind : num_kind,
    isSingle : bool,
    n : int,
    opts : options,
    perm : int vector,
    invPerm : int vector,
    parent : int vector,
    colCounts : int vector,
    nnzL : int,
    lColPtr : int vector,
    lRowIdx : int vector,
    origSymRp : int vector,
    origSymCi : int vector,
    useSupernodal : bool,
    supernodes : supernode vector,
    colToSup : int vector,
    superNnz : int
  }

  datatype factor_store =
      FRealSimp of {
        colPtr : int vector,
        rowIdx : int vector,
        values : RealVector.vector
      }
    | FCpxSimp of {
        colPtr : int vector,
        rowIdx : int vector,
        values : RealVector.vector
      }
    | FRealSup of {
        panels : RealVector.vector vector
      }
    | FCpxSup of {
        panels : RealVector.vector vector
      }

  datatype orig_mat =
      OReal of {rowPtr : int vector, colIdx : int vector, values : RealVector.vector}
    | OCpx of {rowPtr : int vector, colIdx : int vector, values : RealVector.vector}

  type 'a factor = {
    sym : 'a symbolic,
    store : factor_store,
    nnz : int,
    logdetVal : real,
    origMat : orig_mat,
    rank1History : (real * RealVector.vector) list
  }

  (* ---- Dtype, Limits & Finite Validation ---- *)

  fun classifyDtype (dt : 'a D.dtype) : num_kind * bool =
    case D.id dt of
      D.F64 => (KReal, false)
    | D.F32 => (KReal, true)
    | D.C128 => (KComplex, false)
    | D.C64 => (KComplex, true)
    | _ => E.fail (E.InvalidDtype,
             ("SparseChol supports F64, F32, C128, C64; got " ^ D.name dt))

  fun sameId (a : D.dtype_id, b : D.dtype_id) : bool =
    case (a, b) of
      (D.Boxed x, D.Boxed y) => #id x = #id y
    | (D.Boxed _, _) => false
    | (_, D.Boxed _) => false
    | _ => a = b

  fun checkSameDtype (dt1 : 'a D.dtype, dt2 : 'b D.dtype, who : string) : unit =
    if sameId (D.id dt1, D.id dt2) then ()
    else E.fail (E.InvalidDtype,
           (who ^ ": dtype mismatch (" ^ D.name dt1 ^ " vs " ^ D.name dt2 ^ ")"))

  fun validateOptions (opts : options) : unit =
    if #relaxMerge opts < 0 then
      E.fail (E.InvalidOption,
        ("SparseChol: relaxMerge must be >= 0, got " ^ Int.toString (#relaxMerge opts)))
    else if #refineSteps opts < 0 then
      E.fail (E.InvalidOption,
        ("SparseChol: refineSteps must be >= 0, got " ^ Int.toString (#refineSteps opts)))
    else L.validate (#limits opts)

  fun checkLimitsMatrix (lim : L.t, a : 'a M.t) : int =
    let
      val nr = M.rows a
      val nc = M.cols a
      val () =
        if nr <> nc then
          E.fail (E.NotSquare,
            ("SparseChol: matrix must be square, got "
             ^ Int.toString nr ^ " x " ^ Int.toString nc))
        else ()
      val () =
        if nr > #maxDim lim then
          E.fail (E.LimitExceeded,
            ("SparseChol: dimension " ^ Int.toString nr
             ^ " exceeds maxDim " ^ Int.toString (#maxDim lim)))
        else ()
      val nnz = M.nnz a
      val () =
        if nnz > #maxNnz lim then
          E.fail (E.LimitExceeded,
            ("SparseChol: nnz " ^ Int.toString nnz
             ^ " exceeds maxNnz " ^ Int.toString (#maxNnz lim)))
        else ()
    in
      nr
    end

  fun checkFiniteRealVec (rv : RealVector.vector) : unit =
    let
      val len = RealVector.length rv
      fun loop i =
        if i >= len then ()
        else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
        else E.fail (E.NonFiniteInput, "SparseChol: non-finite value (NaN or Inf) in input")
    in
      loop 0
    end

  fun extractCsrValuesAndCheck (kind : num_kind) (csr : 'a M.t) : RealVector.vector =
    let
      val dt = M.dtype csr
      val nnz = M.nnz csr
    in
      if nnz = 0 then RealVector.fromList []
      else
        let
          val rv =
            case (kind, DS.pack csr) of
              (KReal, DS.F64 mf) => M.valuesReal mf
            | (KReal, _) =>
                let
                  val t = T.fromVector dt ([nnz], M.values csr)
                in
                  T.toRealVector (T.cast D.f64 t)
                end
            | (KComplex, _) =>
                let
                  val t = T.fromVector dt ([nnz], M.values csr)
                  val tc = T.cast D.c128 t
                  val cv = T.toVector (DT.unpackExn D.c128 (DT.pack tc))
                  val arr = RealArray.array (2 * nnz, 0.0)
                  fun fill i =
                    if i >= nnz then ()
                    else
                      let val {re, im} = Vector.sub (cv, i)
                      in
                        RealArray.update (arr, 2 * i, re);
                        RealArray.update (arr, 2 * i + 1, im);
                        fill (i + 1)
                      end
                  val () = fill 0
                in
                  RealArray.vector arr
                end
          val () = checkFiniteRealVec rv
        in
          rv
        end
    end

  fun hypot (a : real, b : real) : real =
    let
      val aa = Real.abs a
      val bb = Real.abs b
    in
      if aa < bb then
        if Real.== (bb, 0.0) then 0.0
        else let val r = aa / bb in bb * Math.sqrt (1.0 + r * r) end
      else
        if Real.== (aa, 0.0) then 0.0
        else let val r = bb / aa in aa * Math.sqrt (1.0 + r * r) end
    end

  (* ---- Symmetry / Hermitian Verification & Symmetrized CSR ---- *)

  fun checkSymAndBuild (kind : num_kind, isSingle : bool, lim : L.t, a : 'a M.t)
      : int * int vector * int vector * RealVector.vector =
    let
      val n = checkLimitsMatrix (lim, a)
      val csr = M.toCsr a
      val valsR = extractCsrValuesAndCheck kind csr
      val csc = M.toCsc csr
      val valsC = extractCsrValuesAndCheck kind csc
      val rp = M.rowPtr csr
      val ci = M.colIdx csr
      val cp = M.colPtr csc
      val ri = M.rowIdx csc
      val tol = if isSingle then 1.0e~5 else 1.0e~11
      val matMax =
        let
          val nnz = M.nnz csr
          fun scanReal (i, mx) =
            if i >= nnz then mx
            else scanReal (i + 1, Real.max (mx, Real.abs (RealVector.sub (valsR, i))))
          fun scanCpx (i, mx) =
            if i >= nnz then mx
            else scanCpx (i + 1, Real.max (mx, hypot (RealVector.sub (valsR, 2 * i), RealVector.sub (valsR, 2 * i + 1))))
        in
          case kind of
            KReal => scanReal (0, 0.0)
          | KComplex => scanCpx (0, 0.0)
        end
    in
      if n = 0 then (0, Vector.fromList [0], Vector.fromList [], RealVector.fromList [])
      else
        let
          val symRp = Array.array (n + 1, 0)
          val symColsRev = ref ([] : int list)
          val symValsRev = ref ([] : real list)
          val outCount = ref 0

          fun emitReal (col, v) =
            (symColsRev := col :: !symColsRev;
             symValsRev := v :: !symValsRev;
             outCount := !outCount + 1)

          fun emitCpx (col, re, im) =
            (symColsRev := col :: !symColsRev;
             symValsRev := im :: re :: !symValsRev;
             outCount := !outCount + 1)

          fun scanRow r =
            if r >= n then Array.update (symRp, n, !outCount)
            else
              let
                val () = Array.update (symRp, r, !outCount)
                val rs = Vector.sub (rp, r)
                val re = Vector.sub (rp, r + 1)
                val cs = Vector.sub (cp, r)
                val ce = Vector.sub (cp, r + 1)

                fun mergeReal (kr, kc) =
                  if kr >= re andalso kc >= ce then ()
                  else if kr < re andalso (kc >= ce orelse Vector.sub (ci, kr) < Vector.sub (ri, kc)) then
                    let
                      val c = Vector.sub (ci, kr)
                      val v1 = RealVector.sub (valsR, kr)
                    in
                      if Real.abs v1 > tol * Real.max (matMax, Real.abs v1) then
                        E.fail (E.NotSymmetric,
                          ("SparseChol: matrix is not symmetric at (" ^ Int.toString r ^ ", " ^ Int.toString c ^ ")"))
                      else ();
                      emitReal (c, 0.5 * v1);
                      mergeReal (kr + 1, kc)
                    end
                  else if kc < ce andalso (kr >= re orelse Vector.sub (ri, kc) < Vector.sub (ci, kr)) then
                    let
                      val c = Vector.sub (ri, kc)
                      val v2 = RealVector.sub (valsC, kc)
                    in
                      if Real.abs v2 > tol * Real.max (matMax, Real.abs v2) then
                        E.fail (E.NotSymmetric,
                          ("SparseChol: matrix is not symmetric at (" ^ Int.toString c ^ ", " ^ Int.toString r ^ ")"))
                      else ();
                      emitReal (c, 0.5 * v2);
                      mergeReal (kr, kc + 1)
                    end
                  else
                    let
                      val c = Vector.sub (ci, kr)
                      val v1 = RealVector.sub (valsR, kr)
                      val v2 = RealVector.sub (valsC, kc)
                      val diff = Real.abs (v1 - v2)
                      val scale = Real.max (matMax, Real.max (Real.abs v1, Real.abs v2))
                    in
                      if diff > tol * scale then
                        E.fail (E.NotSymmetric,
                          ("SparseChol: matrix is not symmetric at (" ^ Int.toString r ^ ", " ^ Int.toString c ^ ")"))
                      else ();
                      emitReal (c, 0.5 * v1 + 0.5 * v2);
                      mergeReal (kr + 1, kc + 1)
                    end

                fun mergeCpx (kr, kc) =
                  if kr >= re andalso kc >= ce then ()
                  else if kr < re andalso (kc >= ce orelse Vector.sub (ci, kr) < Vector.sub (ri, kc)) then
                    let
                      val c = Vector.sub (ci, kr)
                      val vr = RealVector.sub (valsR, 2 * kr)
                      val vi = RealVector.sub (valsR, 2 * kr + 1)
                      val mag = hypot (vr, vi)
                    in
                      if mag > tol * Real.max (matMax, mag) then
                        E.fail (E.NotHermitian,
                          ("SparseChol: matrix is not Hermitian at (" ^ Int.toString r ^ ", " ^ Int.toString c ^ ")"))
                      else ();
                      emitCpx (c, 0.5 * vr, 0.5 * vi);
                      mergeCpx (kr + 1, kc)
                    end
                  else if kc < ce andalso (kr >= re orelse Vector.sub (ri, kc) < Vector.sub (ci, kr)) then
                    let
                      val c = Vector.sub (ri, kc)
                      val vr = RealVector.sub (valsC, 2 * kc)
                      val vi = RealVector.sub (valsC, 2 * kc + 1)
                      val mag = hypot (vr, vi)
                    in
                      if mag > tol * Real.max (matMax, mag) then
                        E.fail (E.NotHermitian,
                          ("SparseChol: matrix is not Hermitian at (" ^ Int.toString c ^ ", " ^ Int.toString r ^ ")"))
                      else ();
                      emitCpx (c, 0.5 * vr, ~0.5 * vi);
                      mergeCpx (kr, kc + 1)
                    end
                  else
                    let
                      val c = Vector.sub (ci, kr)
                      val vr1 = RealVector.sub (valsR, 2 * kr)
                      val vi1 = RealVector.sub (valsR, 2 * kr + 1)
                      val vr2 = RealVector.sub (valsC, 2 * kc)
                      val vi2 = RealVector.sub (valsC, 2 * kc + 1)
                      val diff = hypot (vr1 - vr2, vi1 + vi2)
                      val scale = Real.max (matMax, Real.max (hypot (vr1, vi1), hypot (vr2, vi2)))
                    in
                      if diff > tol * scale then
                        E.fail (E.NotHermitian,
                          ("SparseChol: matrix is not Hermitian at (" ^ Int.toString r ^ ", " ^ Int.toString c ^ ")"))
                      else ();
                      if r = c then
                        emitCpx (c, 0.5 * vr1 + 0.5 * vr2, 0.0)
                      else
                        emitCpx (c, 0.5 * vr1 + 0.5 * vr2, 0.5 * vi1 - 0.5 * vi2);
                      mergeCpx (kr + 1, kc + 1)
                    end
              in
                (case kind of
                   KReal => mergeReal (rs, cs)
                 | KComplex => mergeCpx (rs, cs));
                scanRow (r + 1)
              end
          val () = scanRow 0
          val symCiVec = Vector.fromList (List.rev (!symColsRev))
          val symValsVec = RealVector.fromList (List.rev (!symValsRev))
        in
          (n, Array.vector symRp, symCiVec, symValsVec)
        end
    end

  (* ---- Sorting Helpers ---- *)

  fun sortIntRealAsc (idxArr : int array, valArr : RealArray.array, lo : int, hi : int) : unit =
    let
      val len = hi - lo
    in
      if len <= 1 then ()
      else
        let
          val tmp = Array.tabulate (len, fn k => (Array.sub (idxArr, lo + k), RealArray.sub (valArr, lo + k)))
          val () = ArraySort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) tmp
          fun writeBack k =
            if k >= len then ()
            else
              let val (idx, v) = Array.sub (tmp, k)
              in
                Array.update (idxArr, lo + k, idx);
                RealArray.update (valArr, lo + k, v);
                writeBack (k + 1)
              end
        in
          writeBack 0
        end
    end

  fun sortIntCpxAsc (idxArr : int array, valArr : RealArray.array, lo : int, hi : int) : unit =
    let
      val len = hi - lo
    in
      if len <= 1 then ()
      else
        let
          val tmp = Array.tabulate (len, fn k =>
            (Array.sub (idxArr, lo + k),
             RealArray.sub (valArr, 2 * (lo + k)),
             RealArray.sub (valArr, 2 * (lo + k) + 1)))
          val () = ArraySort.sort (fn ((a, _, _), (b, _, _)) => Int.compare (a, b)) tmp
          fun writeBack k =
            if k >= len then ()
            else
              let val (idx, vr, vi) = Array.sub (tmp, k)
              in
                Array.update (idxArr, lo + k, idx);
                RealArray.update (valArr, 2 * (lo + k), vr);
                RealArray.update (valArr, 2 * (lo + k) + 1, vi);
                writeBack (k + 1)
              end
        in
          writeBack 0
        end
    end

  fun sortIntsAsc (arr : int array, lo : int, hi : int) : unit =
    if hi - lo <= 1 then ()
    else ArraySort.sortSlice Int.compare (arr, lo, hi - lo)

  (* ---- Symbolic Pattern & Supernode Amalgamation ---- *)

  fun permuteSymPattern (n : int, rp : int vector, ci : int vector,
                         perm : int vector, invPerm : int vector) : int vector * int vector =
    let
      val nnz = Vector.length ci
      val newRp = Array.array (n + 1, 0)
      fun count (i, acc) =
        if i >= n then Array.update (newRp, n, acc)
        else
          let
            val r = Vector.sub (perm, i)
            val len = Vector.sub (rp, r + 1) - Vector.sub (rp, r)
          in
            Array.update (newRp, i, acc);
            count (i + 1, acc + len)
          end
      val () = count (0, 0)
      val newCi = Array.array (nnz, 0)
      fun fill i =
        if i >= n then ()
        else
          let
            val r = Vector.sub (perm, i)
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            val ds = Array.sub (newRp, i)
            val de = Array.sub (newRp, i + 1)
            fun cp (p, d) =
              if p >= e then ()
              else (Array.update (newCi, d, Vector.sub (invPerm, Vector.sub (ci, p))); cp (p + 1, d + 1))
          in
            cp (s, ds);
            sortIntsAsc (newCi, ds, de);
            fill (i + 1)
          end
      val () = fill 0
    in
      (Array.vector newRp, Array.vector newCi)
    end

  fun buildSymbolicLPattern (n : int, papRp : int vector, papCi : int vector,
                             parent : int vector, colCounts : int vector, nnzL : int)
      : int vector * int vector =
    let
      val headChild = Array.array (n, ~1)
      val nextSib = Array.array (n, ~1)
      fun linkChildren c =
        if c < 0 then ()
        else
          let val p = Vector.sub (parent, c)
          in
            if p <> ~1 then
              (Array.update (nextSib, c, Array.sub (headChild, p));
               Array.update (headChild, p, c))
            else ();
            linkChildren (c - 1)
          end
      val () = linkChildren (n - 1)

      val lCp = Array.array (n + 1, 0)
      fun buildCp (j, acc) =
        if j >= n then Array.update (lCp, n, acc)
        else (Array.update (lCp, j, acc); buildCp (j + 1, acc + Vector.sub (colCounts, j)))
      val () = buildCp (0, 0)

      val lRi = Array.array (nnzL, 0)
      val mark = Array.array (n, ~1)

      fun fillCol j =
        if j >= n then ()
        else
          let
            val dstStart = Array.sub (lCp, j)
            val dstEnd = Array.sub (lCp, j + 1)
            val pos = ref dstStart
            fun addRow r =
              if Array.sub (mark, r) = j then ()
              else
                (Array.update (mark, r, j);
                 if !pos < dstEnd then
                   (Array.update (lRi, !pos, r); pos := !pos + 1)
                 else
                   E.fail (E.InvalidFormat, "SparseChol: internal symbolic colCount mismatch"))
            val () = addRow j
            val s = Vector.sub (papRp, j)
            val e = Vector.sub (papRp, j + 1)
            fun scanOrig p =
              if p >= e then ()
              else
                let val r = Vector.sub (papCi, p)
                in
                  if r > j then addRow r else ();
                  scanOrig (p + 1)
                end
            val () = scanOrig s
            fun scanChildren c =
              if c = ~1 then ()
              else
                let
                  val cs = Array.sub (lCp, c)
                  val ce = Array.sub (lCp, c + 1)
                  fun scanCRows p =
                    if p >= ce then ()
                    else
                      let val r = Array.sub (lRi, p)
                      in
                        if r > c then addRow r else ();
                        scanCRows (p + 1)
                      end
                in
                  scanCRows (cs + 1);
                  scanChildren (Array.sub (nextSib, c))
                end
            val () = scanChildren (Array.sub (headChild, j))
          in
            sortIntsAsc (lRi, dstStart, !pos);
            fillCol (j + 1)
          end
      val () = fillCol 0
    in
      (Array.vector lCp, Array.vector lRi)
    end

  fun buildSupernodes (n : int, parent : int vector, colCounts : int vector,
                       lCp : int vector, lRi : int vector,
                       relaxMerge : int, maxFactorNnz : int)
      : supernode vector * int vector * int =
    if n = 0 then (Vector.fromList [], Vector.fromList [], 0)
    else
      let
        val nChildren = Array.array (n, 0)
        fun countCh j =
          if j >= n then ()
          else
            let val p = Vector.sub (parent, j)
            in if p <> ~1 then Array.update (nChildren, p, Array.sub (nChildren, p) + 1) else ();
               countCh (j + 1)
            end
        val () = countCh 0

        (* Step 1: fundamental supernodes *)
        val fundRev = ref ([] : (int * int) list)
        fun groupFund j =
          if j >= n then ()
          else
            let
              fun extend k =
                if k + 1 < n
                   andalso Vector.sub (parent, k) = k + 1
                   andalso Array.sub (nChildren, k + 1) = 1
                   andalso Vector.sub (colCounts, k) = Vector.sub (colCounts, k + 1) + 1
                then extend (k + 1)
                else k
              val kLast = extend j
            in
              fundRev := (j, kLast + 1) :: !fundRev;
              groupFund (kLast + 1)
            end
        val () = groupFund 0
        val fundVec = Vector.fromList (List.rev (!fundRev))
        val nFund = Vector.length fundVec

        val colToFund = Array.array (n, 0)
        fun mapFund s =
          if s >= nFund then ()
          else
            let
              val (cs, ce) = Vector.sub (fundVec, s)
              fun fill c = if c >= ce then () else (Array.update (colToFund, c, s); fill (c + 1))
            in
              fill cs;
              mapFund (s + 1)
            end
        val () = mapFund 0

        fun fundParent s =
          let
            val (_, ce) = Vector.sub (fundVec, s)
            val p = Vector.sub (parent, ce - 1)
          in
            if p = ~1 then ~1 else Array.sub (colToFund, p)
          end

        fun fundNnz (cs, ce) : IntInf.int =
          let
            val w = IntInf.fromInt (ce - cs)
            val len = IntInf.fromInt (Vector.sub (colCounts, cs))
            val tail = IntInf.- (len, w)
          in
            IntInf.+ (IntInf.div (IntInf.* (w, IntInf.+ (w, IntInf.fromInt 1)), IntInf.fromInt 2),
                      IntInf.* (tail, w))
          end

        val initialNnz : IntInf.int =
          let
            fun acc (s, tot) =
              if s >= nFund then tot
              else acc (s + 1, IntInf.+ (tot, fundNnz (Vector.sub (fundVec, s))))
          in
            acc (0, IntInf.fromInt 0)
          end

        (* Step 2: relax amalgamation of adjacent parent-child supernodes *)
        val maxFInf = IntInf.fromInt maxFactorNnz
        val relaxInf = IntInf.fromInt relaxMerge
        val mergedRev = ref ([] : (int * int) list)
        val totalNnzRef = ref initialNnz
        fun relaxLoop (s, curStart, curEnd, curLen) =
          if s >= nFund then
            mergedRev := (curStart, curEnd) :: !mergedRev
          else
            let
              val (ns, ne) = Vector.sub (fundVec, s)
              val wCur = curEnd - curStart
              val pCur =
                let val p = Vector.sub (parent, curEnd - 1)
                in if p = ~1 then ~1 else Array.sub (colToFund, p) end
              val nextLen = Vector.sub (colCounts, ns)
              val addedZeros =
                IntInf.* (IntInf.fromInt wCur, IntInf.fromInt (nextLen - (curLen - wCur)))
            in
              if relaxMerge > 0
                 andalso curEnd = ns
                 andalso pCur = s
                 andalso IntInf.>= (addedZeros, IntInf.fromInt 0)
                 andalso IntInf.<= (addedZeros, relaxInf)
                 andalso IntInf.<= (IntInf.+ (!totalNnzRef, addedZeros), maxFInf)
              then
                (totalNnzRef := IntInf.+ (!totalNnzRef, addedZeros);
                 relaxLoop (s + 1, curStart, ne, wCur + nextLen))
              else
                (mergedRev := (curStart, curEnd) :: !mergedRev;
                 relaxLoop (s + 1, ns, ne, nextLen))
            end
        val () =
          let val (s0, e0) = Vector.sub (fundVec, 0)
          in relaxLoop (1, s0, e0, Vector.sub (colCounts, s0)) end

        val mergedVec = Vector.fromList (List.rev (!mergedRev))
        val nSup = Vector.length mergedVec
        val colToSup = Array.array (n, 0)
        fun mkSup s =
          let
            val (cs, ce) = Vector.sub (mergedVec, s)
            val w = ce - cs
            fun fill c = if c >= ce then () else (Array.update (colToSup, c, s); fill (c + 1))
            val () = fill cs
            val lastCol = ce - 1
            val ls = Vector.sub (lCp, lastCol)
            val le = Vector.sub (lCp, lastCol + 1)
            val tailLen = (le - ls) - 1
            val rows = Vector.tabulate (w + tailLen, fn k =>
              if k < w then cs + k else Vector.sub (lRi, ls + 1 + (k - w)))
          in
            {cStart = cs, cEnd = ce, rows = rows}
          end
        val sups = Vector.tabulate (nSup, mkSup)
        val finalNnzInf =
          Vector.foldl (fn ({cStart, cEnd, rows}, acc) =>
            let
              val w = IntInf.fromInt (cEnd - cStart)
              val m = IntInf.fromInt (Vector.length rows)
            in
              IntInf.+ (acc,
                IntInf.+ (IntInf.div (IntInf.* (w, IntInf.+ (w, IntInf.fromInt 1)), IntInf.fromInt 2),
                          IntInf.* (IntInf.- (m, w), w)))
            end) (IntInf.fromInt 0) sups
        val finalNnz =
          if IntInf.> (finalNnzInf, maxFInf) then maxFactorNnz + 1
          else IntInf.toInt finalNnzInf
      in
        (sups, Array.vector colToSup, finalNnz)
      end

  fun analyze (opts : options) (a : 'a M.t) : 'a symbolic =
    let
      val () = validateOptions opts
      val dt = M.dtype a
      val (kind, isSingle) = classifyDtype dt
      val lim = #limits opts
      val (n, symRp, symCi, _) = checkSymAndBuild (kind, isSingle, lim, a)
    in
      if n = 0 then
        {
          dtype = dt,
          kind = kind,
          isSingle = isSingle,
          n = 0,
          opts = opts,
          perm = Vector.fromList [],
          invPerm = Vector.fromList [],
          parent = Vector.fromList [],
          colCounts = Vector.fromList [],
          nnzL = 0,
          lColPtr = Vector.fromList [0],
          lRowIdx = Vector.fromList [],
          origSymRp = symRp,
          origSymCi = symCi,
          useSupernodal = false,
          supernodes = Vector.fromList [],
          colToSup = Vector.fromList [],
          superNnz = 0
        }
      else
        let
          val symBool =
            M.fromCsr D.bool
              {rows = n, cols = n, rowPtr = symRp, colIdx = symCi,
               values = Vector.tabulate (Vector.length symCi, fn _ => true)}
          val perm0 = O.computeOrder (#ordering opts) symBool
          val invPerm0 = O.invertPerm perm0
          val (papRp0, papCi0) = permuteSymPattern (n, symRp, symCi, perm0, invPerm0)
          val papMat0 =
            M.fromCsr D.bool
              {rows = n, cols = n, rowPtr = papRp0, colIdx = papCi0,
               values = Vector.tabulate (Vector.length papCi0, fn _ => true)}
          val parent0 = O.etree {ata = false} papMat0
          val post0 = O.postorder parent0

          val shouldPostorder =
            case #ordering opts of
              O.Natural => false
            | O.UserPerm _ => false
            | _ => true

          val (perm, invPerm, papRp, papCi, parent, post, papMat) =
            if shouldPostorder then
              let
                val p = Vector.tabulate (n, fn i => Vector.sub (perm0, Vector.sub (post0, i)))
                val ip = O.invertPerm p
                val (rp1, ci1) = permuteSymPattern (n, symRp, symCi, p, ip)
                val mat1 =
                  M.fromCsr D.bool
                    {rows = n, cols = n, rowPtr = rp1, colIdx = ci1,
                     values = Vector.tabulate (Vector.length ci1, fn _ => true)}
                val par1 = O.etree {ata = false} mat1
                val pst1 = O.postorder par1
              in
                (p, ip, rp1, ci1, par1, pst1, mat1)
              end
            else
              (perm0, invPerm0, papRp0, papCi0, parent0, post0, papMat0)

          val colCounts = O.colCounts {ata = false} (papMat, parent, post)
          val nnzLInf =
            Vector.foldl (fn (c, acc) => IntInf.+ (acc, IntInf.fromInt c))
              (IntInf.fromInt 0) colCounts
          val maxF = IntInf.fromInt (#maxFactorNnz lim)
          val () =
            if IntInf.> (nnzLInf, maxF) then
              E.fail (E.FillLimitExceeded,
                ("SparseChol: symbolic factor nnz " ^ IntInf.toString nnzLInf
                 ^ " exceeds maxFactorNnz " ^ IntInf.toString maxF))
            else ()
          val nnzL = IntInf.toInt nnzLInf
          val (lCp, lRi) = buildSymbolicLPattern (n, papRp, papCi, parent, colCounts, nnzL)

          val (useSup, sups, colToSup, supNnz) =
            if (#supernodal opts) andalso n > 64 then
              let
                val (sups0, c2s, sNnz) =
                  buildSupernodes (n, parent, colCounts, lCp, lRi,
                                   #relaxMerge opts, #maxFactorNnz lim)
                val nSup = Vector.length sups0
                val avgWidthOk = Real.fromInt (2 * n) >= 3.0 * Real.fromInt nSup
              in
                if avgWidthOk andalso sNnz <= #maxFactorNnz lim then
                  (true, sups0, c2s, sNnz)
                else
                  (false, Vector.fromList [], Vector.fromList [], nnzL)
              end
            else
              (false, Vector.fromList [], Vector.fromList [], nnzL)
        in
          {
            dtype = dt,
            kind = kind,
            isSingle = isSingle,
            n = n,
            opts = opts,
            perm = perm,
            invPerm = invPerm,
            parent = parent,
            colCounts = colCounts,
            nnzL = nnzL,
            lColPtr = lCp,
            lRowIdx = lRi,
            origSymRp = symRp,
            origSymCi = symCi,
            useSupernodal = useSup,
            supernodes = sups,
            colToSup = colToSup,
            superNnz = supNnz
          }
        end
    end

  (* ---- Permuted Matrix Construction (PAP^H) ---- *)

  fun buildPermutedCscReal (n : int, symRp : int vector, symCi : int vector,
                            symVals : RealVector.vector,
                            perm : int vector, invPerm : int vector)
      : int vector * int vector * RealVector.vector =
    let
      val nnz = Vector.length symCi
      val cp = Array.array (n + 1, 0)
      fun buildCp (j, acc) =
        if j >= n then Array.update (cp, n, acc)
        else
          let
            val rOld = Vector.sub (perm, j)
            val len = Vector.sub (symRp, rOld + 1) - Vector.sub (symRp, rOld)
          in
            Array.update (cp, j, acc);
            buildCp (j + 1, acc + len)
          end
      val () = buildCp (0, 0)
      val ri = Array.array (nnz, 0)
      val rv = RealArray.array (nnz, 0.0)
      fun fill j =
        if j >= n then ()
        else
          let
            val rOld = Vector.sub (perm, j)
            val s = Vector.sub (symRp, rOld)
            val e = Vector.sub (symRp, rOld + 1)
            val ds = Array.sub (cp, j)
            val de = Array.sub (cp, j + 1)
            fun cpLoop (p, d) =
              if p >= e then ()
              else
                (Array.update (ri, d, Vector.sub (invPerm, Vector.sub (symCi, p)));
                 RealArray.update (rv, d, RealVector.sub (symVals, p));
                 cpLoop (p + 1, d + 1))
          in
            cpLoop (s, ds);
            sortIntRealAsc (ri, rv, ds, de);
            fill (j + 1)
          end
      val () = fill 0
    in
      (Array.vector cp, Array.vector ri, RealArray.vector rv)
    end

  fun buildPermutedCscCpx (n : int, symRp : int vector, symCi : int vector,
                           symVals : RealVector.vector,
                           perm : int vector, invPerm : int vector)
      : int vector * int vector * RealVector.vector =
    let
      val nnz = Vector.length symCi
      val cp = Array.array (n + 1, 0)
      fun buildCp (j, acc) =
        if j >= n then Array.update (cp, n, acc)
        else
          let
            val rOld = Vector.sub (perm, j)
            val len = Vector.sub (symRp, rOld + 1) - Vector.sub (symRp, rOld)
          in
            Array.update (cp, j, acc);
            buildCp (j + 1, acc + len)
          end
      val () = buildCp (0, 0)
      val ri = Array.array (nnz, 0)
      val rv = RealArray.array (2 * nnz, 0.0)
      fun fill j =
        if j >= n then ()
        else
          let
            val rOld = Vector.sub (perm, j)
            val s = Vector.sub (symRp, rOld)
            val e = Vector.sub (symRp, rOld + 1)
            val ds = Array.sub (cp, j)
            val de = Array.sub (cp, j + 1)
            fun cpLoop (p, d) =
              if p >= e then ()
              else
                (Array.update (ri, d, Vector.sub (invPerm, Vector.sub (symCi, p)));
                 RealArray.update (rv, 2 * d, RealVector.sub (symVals, 2 * p));
                 RealArray.update (rv, 2 * d + 1, ~(RealVector.sub (symVals, 2 * p + 1)));
                 cpLoop (p + 1, d + 1))
          in
            cpLoop (s, ds);
            sortIntCpxAsc (ri, rv, ds, de);
            fill (j + 1)
          end
      val () = fill 0
    in
      (Array.vector cp, Array.vector ri, RealArray.vector rv)
    end

  (* ---- Simplicial Up-Looking Cholesky (CSR build -> CSC storage) ---- *)

  fun csrToCscReal (n : int, rp : int vector, ci : int vector, vals : RealVector.vector)
      : int vector * int vector * RealVector.vector =
    let
      val nnz = Vector.length ci
      val counts = Array.array (n, 0)
      fun count k =
        if k >= nnz then ()
        else (let val c = Vector.sub (ci, k)
              in Array.update (counts, c, Array.sub (counts, c) + 1) end;
              count (k + 1))
      val () = count 0
      val cp = Array.array (n + 1, 0)
      fun prefix (c, acc) =
        if c >= n then Array.update (cp, n, acc)
        else (Array.update (cp, c, acc); prefix (c + 1, acc + Array.sub (counts, c)))
      val () = prefix (0, 0)
      val next = Array.tabulate (n, fn c => Array.sub (cp, c))
      val ri = Array.array (nnz, 0)
      val outVals = RealArray.array (nnz, 0.0)
      fun fill r =
        if r >= n then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun step p =
              if p >= e then ()
              else
                let
                  val c = Vector.sub (ci, p)
                  val dst = Array.sub (next, c)
                in
                  Array.update (ri, dst, r);
                  RealArray.update (outVals, dst, RealVector.sub (vals, p));
                  Array.update (next, c, dst + 1);
                  step (p + 1)
                end
          in
            step s;
            fill (r + 1)
          end
      val () = fill 0
    in
      (Array.vector cp, Array.vector ri, RealArray.vector outVals)
    end

  fun csrToCscCpx (n : int, rp : int vector, ci : int vector, vals : RealVector.vector)
      : int vector * int vector * RealVector.vector =
    let
      val nnz = Vector.length ci
      val counts = Array.array (n, 0)
      fun count k =
        if k >= nnz then ()
        else (let val c = Vector.sub (ci, k)
              in Array.update (counts, c, Array.sub (counts, c) + 1) end;
              count (k + 1))
      val () = count 0
      val cp = Array.array (n + 1, 0)
      fun prefix (c, acc) =
        if c >= n then Array.update (cp, n, acc)
        else (Array.update (cp, c, acc); prefix (c + 1, acc + Array.sub (counts, c)))
      val () = prefix (0, 0)
      val next = Array.tabulate (n, fn c => Array.sub (cp, c))
      val ri = Array.array (nnz, 0)
      val outVals = RealArray.array (2 * nnz, 0.0)
      fun fill r =
        if r >= n then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun step p =
              if p >= e then ()
              else
                let
                  val c = Vector.sub (ci, p)
                  val dst = Array.sub (next, c)
                in
                  Array.update (ri, dst, r);
                  RealArray.update (outVals, 2 * dst, RealVector.sub (vals, 2 * p));
                  RealArray.update (outVals, 2 * dst + 1, RealVector.sub (vals, 2 * p + 1));
                  Array.update (next, c, dst + 1);
                  step (p + 1)
                end
          in
            step s;
            fill (r + 1)
          end
      val () = fill 0
    in
      (Array.vector cp, Array.vector ri, RealArray.vector outVals)
    end

  fun factorizeSimplicialReal (n : int, nnzL : int, parent : int vector,
                               papCp : int vector, papRi : int vector, papVals : RealVector.vector)
      : factor_store * real =
    let
      val lRp = Array.array (n + 1, 0)
      val lCi = Array.array (nnzL, 0)
      val lVals = RealArray.array (nnzL, 0.0)
      val x = RealArray.array (n, 0.0)
      val mark = Array.array (n, ~1)
      val s = Array.array (n, 0)
      val path = Array.array (n, 0)
      val logdetRef = ref 0.0
      val outPos = ref 0

      fun step k =
        if k >= n then Array.update (lRp, n, !outPos)
        else
          let
            val () = Array.update (lRp, k, !outPos)
            val () = Array.update (mark, k, k)
            val topRef = ref n
            val cs = Vector.sub (papCp, k)
            val ce = Vector.sub (papCp, k + 1)
            val diagRef = ref 0.0

            fun scatterCol p =
              if p >= ce then ()
              else
                let
                  val i = Vector.sub (papRi, p)
                  val v = RealVector.sub (papVals, p)
                in
                  if i = k then diagRef := !diagRef + v
                  else if i < k then
                    (RealArray.update (x, i, RealArray.sub (x, i) + v);
                     let
                       fun walk (u, len) =
                         if u = ~1 orelse u >= k orelse Array.sub (mark, u) = k then len
                         else
                           (Array.update (path, len, u);
                            Array.update (mark, u, k);
                            walk (Vector.sub (parent, u), len + 1))
                       val len = walk (i, 0)
                       fun pushBack idx =
                         if idx < 0 then ()
                         else
                           let val top = !topRef - 1
                           in
                             topRef := top;
                             Array.update (s, top, Array.sub (path, idx));
                             pushBack (idx - 1)
                           end
                     in
                       pushBack (len - 1)
                     end)
                  else ();
                  scatterCol (p + 1)
                end
            val () = scatterCol cs

            val rowStart = !outPos
            val diagSum = ref 0.0

            fun solveReach t =
              if t >= n then ()
              else
                let
                  val i = Array.sub (s, t)
                  val xi = RealArray.sub (x, i)
                  val () = RealArray.update (x, i, 0.0)
                  val rs = Array.sub (lRp, i)
                  val re = Array.sub (lRp, i + 1) - 1
                  fun dot (q, acc) =
                    if q >= re then acc
                    else
                      let
                        val j = Array.sub (lCi, q)
                        val lij = RealArray.sub (lVals, q)
                      in
                        dot (q + 1, acc + lij * RealArray.sub (x, j))
                      end
                  val yi = xi - dot (rs, 0.0)
                  val lii = RealArray.sub (lVals, re)
                  val lki = yi / lii
                in
                  RealArray.update (x, i, lki);
                  diagSum := !diagSum + lki * lki;
                  let val pos = !outPos
                  in
                    Array.update (lCi, pos, i);
                    RealArray.update (lVals, pos, lki);
                    outPos := pos + 1
                  end;
                  solveReach (t + 1)
                end
            val () = solveReach (!topRef)

            (* Clear workspace x *)
            fun clearX t =
              if t >= n then ()
              else (RealArray.update (x, Array.sub (s, t), 0.0); clearX (t + 1))
            val () = clearX (!topRef)

            val d = !diagRef - !diagSum
            val () =
              if not (Real.isFinite d) orelse d <= 0.0 then
                E.fail (E.NotPositiveDefinite,
                  ("SparseChol: matrix is not positive definite at step " ^ Int.toString k))
              else ()
            val lkk = Math.sqrt d
            val () = logdetRef := !logdetRef + 2.0 * Math.ln lkk
            val rowEnd = !outPos
            val () = sortIntRealAsc (lCi, lVals, rowStart, rowEnd)
            val () =
              (Array.update (lCi, rowEnd, k);
               RealArray.update (lVals, rowEnd, lkk);
               outPos := rowEnd + 1)
          in
            step (k + 1)
          end
      val () = step 0
      val (cp, ri, vals) =
        csrToCscReal (n, Array.vector lRp, Array.vector lCi, RealArray.vector lVals)
    in
      (FRealSimp {colPtr = cp, rowIdx = ri, values = vals}, !logdetRef)
    end

  fun factorizeSimplicialCpx (n : int, nnzL : int, parent : int vector,
                              papCp : int vector, papRi : int vector, papVals : RealVector.vector)
      : factor_store * real =
    let
      val lRp = Array.array (n + 1, 0)
      val lCi = Array.array (nnzL, 0)
      val lVals = RealArray.array (2 * nnzL, 0.0)
      val x = RealArray.array (2 * n, 0.0)
      val mark = Array.array (n, ~1)
      val s = Array.array (n, 0)
      val path = Array.array (n, 0)
      val logdetRef = ref 0.0
      val outPos = ref 0

      fun step k =
        if k >= n then Array.update (lRp, n, !outPos)
        else
          let
            val () = Array.update (lRp, k, !outPos)
            val () = Array.update (mark, k, k)
            val topRef = ref n
            val cs = Vector.sub (papCp, k)
            val ce = Vector.sub (papCp, k + 1)
            val diagRef = ref 0.0

            fun scatterCol p =
              if p >= ce then ()
              else
                let
                  val i = Vector.sub (papRi, p)
                  val vr = RealVector.sub (papVals, 2 * p)
                  val vi = RealVector.sub (papVals, 2 * p + 1)
                in
                  if i = k then diagRef := !diagRef + vr
                  else if i < k then
                    (RealArray.update (x, 2 * i, RealArray.sub (x, 2 * i) + vr);
                     RealArray.update (x, 2 * i + 1, RealArray.sub (x, 2 * i + 1) + vi);
                     let
                       fun walk (u, len) =
                         if u = ~1 orelse u >= k orelse Array.sub (mark, u) = k then len
                         else
                           (Array.update (path, len, u);
                            Array.update (mark, u, k);
                            walk (Vector.sub (parent, u), len + 1))
                       val len = walk (i, 0)
                       fun pushBack idx =
                         if idx < 0 then ()
                         else
                           let val top = !topRef - 1
                           in
                             topRef := top;
                             Array.update (s, top, Array.sub (path, idx));
                             pushBack (idx - 1)
                           end
                     in
                       pushBack (len - 1)
                     end)
                  else ();
                  scatterCol (p + 1)
                end
            val () = scatterCol cs

            val rowStart = !outPos
            val diagSum = ref 0.0

            (* Solve L_{0:k-1, 0:k-1} y = A_{0:k-1, k}; store L[k, i] = conj(y[i]) *)
            fun solveReach t =
              if t >= n then ()
              else
                let
                  val i = Array.sub (s, t)
                  val xr = RealArray.sub (x, 2 * i)
                  val xi = RealArray.sub (x, 2 * i + 1)
                  val () = (RealArray.update (x, 2 * i, 0.0); RealArray.update (x, 2 * i + 1, 0.0))
                  val rs = Array.sub (lRp, i)
                  val re = Array.sub (lRp, i + 1) - 1
                  fun dot (q, accR, accI) =
                    if q >= re then (accR, accI)
                    else
                      let
                        val j = Array.sub (lCi, q)
                        val lr = RealArray.sub (lVals, 2 * q)
                        val li = RealArray.sub (lVals, 2 * q + 1)
                        val yr = RealArray.sub (x, 2 * j)
                        val yi = RealArray.sub (x, 2 * j + 1)
                      in
                        dot (q + 1, accR + (lr * yr - li * yi), accI + (lr * yi + li * yr))
                      end
                  val (dr, di) = dot (rs, 0.0, 0.0)
                  val lii = RealArray.sub (lVals, 2 * re)
                  val yr = (xr - dr) / lii
                  val yi = (xi - di) / lii
                in
                  RealArray.update (x, 2 * i, yr);
                  RealArray.update (x, 2 * i + 1, yi);
                  diagSum := !diagSum + (yr * yr + yi * yi);
                  let val pos = !outPos
                  in
                    Array.update (lCi, pos, i);
                    RealArray.update (lVals, 2 * pos, yr);
                    RealArray.update (lVals, 2 * pos + 1, ~yi);
                    outPos := pos + 1
                  end;
                  solveReach (t + 1)
                end
            val () = solveReach (!topRef)

            fun clearX t =
              if t >= n then ()
              else
                let val i = Array.sub (s, t)
                in
                  RealArray.update (x, 2 * i, 0.0);
                  RealArray.update (x, 2 * i + 1, 0.0);
                  clearX (t + 1)
                end
            val () = clearX (!topRef)

            val d = !diagRef - !diagSum
            val () =
              if not (Real.isFinite d) orelse d <= 0.0 then
                E.fail (E.NotPositiveDefinite,
                  ("SparseChol: matrix is not positive definite at step " ^ Int.toString k))
              else ()
            val lkk = Math.sqrt d
            val () = logdetRef := !logdetRef + 2.0 * Math.ln lkk
            val rowEnd = !outPos
            val () = sortIntCpxAsc (lCi, lVals, rowStart, rowEnd)
            val () =
              (Array.update (lCi, rowEnd, k);
               RealArray.update (lVals, 2 * rowEnd, lkk);
               RealArray.update (lVals, 2 * rowEnd + 1, 0.0);
               outPos := rowEnd + 1)
          in
            step (k + 1)
          end
      val () = step 0
      val (cp, ri, vals) =
        csrToCscCpx (n, Array.vector lRp, Array.vector lCi, RealArray.vector lVals)
    in
      (FCpxSimp {colPtr = cp, rowIdx = ri, values = vals}, !logdetRef)
    end

  (* ---- Supernodal Left-Looking BLAS-3 Cholesky ---- *)

  fun lapackCholeskyLower (ten : 'a T.t, supIdx : int) : 'a T.t =
    Lapack.cholesky {uplo = Lapack.Lower} ten
    handle TensorError.TensorError {code = TensorError.NotPositiveDefinite, message} =>
      E.fail (E.NotPositiveDefinite,
        ("SparseChol: supernode " ^ Int.toString supIdx ^ " is not positive definite (" ^ message ^ ")"))
    | TensorError.TensorError {code = TensorError.SingularMatrix, message} =>
      E.fail (E.NotPositiveDefinite,
        ("SparseChol: supernode " ^ Int.toString supIdx ^ " is singular (" ^ message ^ ")"))
    | TensorError.TensorError {code = TensorError.NonFiniteInput, message} =>
      E.fail (E.NotPositiveDefinite,
        ("SparseChol: non-finite pivot in supernode " ^ Int.toString supIdx ^ " (" ^ message ^ ")"))

  fun factorizeSupernodalReal (n : int, sups : supernode vector, colToSup : int vector,
                               papCp : int vector, papRi : int vector, papVals : RealVector.vector)
      : factor_store * real =
    let
      val nSup = Vector.length sups
      val panels = Array.array (nSup, RealVector.fromList [])
      val updateHead = Array.array (nSup, ~1)
      val updateNext = Array.array (nSup, ~1)
      val curPos = Array.array (nSup, 0)
      val rowToLocal = Array.array (n, ~1)
      val logdetRef = ref 0.0

      fun processSup jSup =
        if jSup >= nSup then ()
        else
          let
            val {cStart, cEnd, rows = sRows} = Vector.sub (sups, jSup)
            val wJ = cEnd - cStart
            val mJ = Vector.length sRows
            val tailJ = mJ - wJ
            val panel = RealArray.array (mJ * wJ, 0.0)

            fun setRowMap i =
              if i >= mJ then ()
              else (Array.update (rowToLocal, Vector.sub (sRows, i), i); setRowMap (i + 1))
            val () = setRowMap 0

            (* 1. Scatter original lower-triangle entries of PAP[:, cStart .. cEnd-1] *)
            fun scatterOrigCol cOff =
              if cOff >= wJ then ()
              else
                let
                  val col = cStart + cOff
                  val s = Vector.sub (papCp, col)
                  val e = Vector.sub (papCp, col + 1)
                  fun step p =
                    if p >= e then ()
                    else
                      let
                        val r = Vector.sub (papRi, p)
                      in
                        if r >= col then
                          let val loc = Array.sub (rowToLocal, r)
                          in
                            if loc >= 0 then
                              RealArray.update (panel, loc * wJ + cOff,
                                RealArray.sub (panel, loc * wJ + cOff) + RealVector.sub (papVals, p))
                            else ()
                          end
                        else ();
                        step (p + 1)
                      end
                in
                  step s;
                  scatterOrigCol (cOff + 1)
                end
            val () = scatterOrigCol 0

            (* 2. Apply left-looking BLAS-3 updates from descendant supernodes *)
            fun applyUpdates kSup =
              if kSup = ~1 then ()
              else
                let
                  val nextK = Array.sub (updateNext, kSup)
                  val {cStart = kStart, cEnd = kEnd, rows = kRows} = Vector.sub (sups, kSup)
                  val wK = kEnd - kStart
                  val mK = Vector.length kRows
                  val kPanel = Array.sub (panels, kSup)
                  val p1 = Array.sub (curPos, kSup)
                  fun findP2 p =
                    if p >= mK orelse Vector.sub (kRows, p) >= cEnd then p
                    else findP2 (p + 1)
                  val p2 = findP2 p1
                  val nU = p2 - p1
                  val nB = mK - p2
                in
                  if nU = 1 andalso wK = 1 then
                    let
                      val cLoc = Array.sub (rowToLocal, Vector.sub (kRows, p1))
                      val lkc = RealVector.sub (kPanel, p1)
                      fun subLoop p =
                        if p >= mK then ()
                        else
                          let
                            val rLoc = Array.sub (rowToLocal, Vector.sub (kRows, p))
                            val lkr = RealVector.sub (kPanel, p)
                          in
                            RealArray.update (panel, rLoc * wJ + cLoc,
                              RealArray.sub (panel, rLoc * wJ + cLoc) - lkr * lkc);
                            subLoop (p + 1)
                          end
                    in
                      subLoop p1
                    end
                  else
                    let
                      val lK1 =
                        T.fromRealVector ([nU, wK],
                          RealVector.tabulate (nU * wK, fn idx =>
                            RealVector.sub (kPanel, p1 * wK + idx)))
                      val u11 =
                        Blas.syrk
                          {uplo = Blas.Lower, trans = Blas.NoTrans,
                           alpha = 1.0, a = lK1, beta = 0.0, c = NONE}
                      val u11Vec = T.toRealVector u11
                      fun subDiag rOff =
                        if rOff >= nU then ()
                        else
                          let
                            val rLoc = Array.sub (rowToLocal, Vector.sub (kRows, p1 + rOff))
                            fun colLoop cOff =
                              if cOff > rOff then ()
                              else
                                let
                                  val cLoc = Array.sub (rowToLocal, Vector.sub (kRows, p1 + cOff))
                                  val uVal = RealVector.sub (u11Vec, rOff * nU + cOff)
                                in
                                  RealArray.update (panel, rLoc * wJ + cLoc,
                                    RealArray.sub (panel, rLoc * wJ + cLoc) - uVal);
                                  colLoop (cOff + 1)
                                end
                          in
                            colLoop 0;
                            subDiag (rOff + 1)
                          end
                      val () = subDiag 0
                    in
                      if nB > 0 then
                        let
                          val lK2 =
                            T.fromRealVector ([nB, wK],
                              RealVector.tabulate (nB * wK, fn idx =>
                                RealVector.sub (kPanel, p2 * wK + idx)))
                          val u21 =
                            Blas.gemm
                              {transA = Blas.NoTrans, transB = Blas.Trans,
                               alpha = 1.0, a = lK2, b = lK1, beta = 0.0, c = NONE}
                          val u21Vec = T.toRealVector u21
                          fun subOff rOff =
                            if rOff >= nB then ()
                            else
                              let
                                val rLoc = Array.sub (rowToLocal, Vector.sub (kRows, p2 + rOff))
                                fun colLoop cOff =
                                  if cOff >= nU then ()
                                  else
                                    let
                                      val cLoc = Array.sub (rowToLocal, Vector.sub (kRows, p1 + cOff))
                                      val uVal = RealVector.sub (u21Vec, rOff * nU + cOff)
                                    in
                                      RealArray.update (panel, rLoc * wJ + cLoc,
                                        RealArray.sub (panel, rLoc * wJ + cLoc) - uVal);
                                      colLoop (cOff + 1)
                                    end
                              in
                                colLoop 0;
                                subOff (rOff + 1)
                              end
                        in
                          subOff 0
                        end
                      else ()
                    end;
                  if p2 < mK then
                    let val nextSup = Vector.sub (colToSup, Vector.sub (kRows, p2))
                    in
                      Array.update (curPos, kSup, p2);
                      Array.update (updateNext, kSup, Array.sub (updateHead, nextSup));
                      Array.update (updateHead, nextSup, kSup)
                    end
                  else ();
                  applyUpdates nextK
                end
            val () = applyUpdates (Array.sub (updateHead, jSup))

            (* Clear rowToLocal *)
            fun clearRowMap i =
              if i >= mJ then ()
              else (Array.update (rowToLocal, Vector.sub (sRows, i), ~1); clearRowMap (i + 1))
            val () = clearRowMap 0

            (* 3. Factor diagonal block L_JJ and solve off-diagonal panel L_{>J, J} *)
            val () =
              if wJ = 1 then
                let
                  val d = RealArray.sub (panel, 0)
                  val () =
                    if not (Real.isFinite d) orelse d <= 0.0 then
                      E.fail (E.NotPositiveDefinite,
                        ("SparseChol: matrix is not positive definite at column " ^ Int.toString cStart))
                    else ()
                  val l00 = Math.sqrt d
                  val () = RealArray.update (panel, 0, l00)
                  val () = logdetRef := !logdetRef + 2.0 * Math.ln l00
                  fun scaleCol r =
                    if r >= mJ then ()
                    else
                      (RealArray.update (panel, r, RealArray.sub (panel, r) / l00);
                       scaleCol (r + 1))
                in
                  scaleCol 1
                end
              else
                let
                  val lDiagIn =
                    T.fromRealVector ([wJ, wJ],
                      RealVector.tabulate (wJ * wJ, fn idx => RealArray.sub (panel, idx)))
                  val lDiagFac = lapackCholeskyLower (lDiagIn, jSup)
                  val lDiagVec = T.toRealVector lDiagFac
                  fun chkDiag (i, ldAcc) =
                    if i >= wJ then ldAcc
                    else
                      let val d = RealVector.sub (lDiagVec, i * wJ + i)
                      in
                        if not (Real.isFinite d) orelse d <= 0.0 then
                          E.fail (E.NotPositiveDefinite,
                            ("SparseChol: non-positive diagonal at column " ^ Int.toString (cStart + i)))
                        else chkDiag (i + 1, ldAcc + 2.0 * Math.ln d)
                      end
                  val () = logdetRef := !logdetRef + chkDiag (0, 0.0)
                  fun wrDiag idx =
                    if idx >= wJ * wJ then ()
                    else (RealArray.update (panel, idx, RealVector.sub (lDiagVec, idx)); wrDiag (idx + 1))
                  val () = wrDiag 0
                in
                  if tailJ > 0 then
                    let
                      val aOffIn =
                        T.fromRealVector ([tailJ, wJ],
                          RealVector.tabulate (tailJ * wJ, fn idx =>
                            RealArray.sub (panel, wJ * wJ + idx)))
                      val lOff =
                        Blas.trsm
                          {side = Blas.Right, uplo = Blas.Lower,
                           trans = Blas.Trans, diag = Blas.NonUnit, alpha = 1.0}
                          (lDiagFac, aOffIn)
                      val lOffVec = T.toRealVector lOff
                      fun wrOff idx =
                        if idx >= tailJ * wJ then ()
                        else (RealArray.update (panel, wJ * wJ + idx, RealVector.sub (lOffVec, idx));
                              wrOff (idx + 1))
                    in
                      wrOff 0
                    end
                  else ()
                end

            val () = Array.update (panels, jSup, RealArray.vector panel)
            val () =
              if tailJ > 0 then
                let val nextSup = Vector.sub (colToSup, Vector.sub (sRows, wJ))
                in
                  Array.update (curPos, jSup, wJ);
                  Array.update (updateNext, jSup, Array.sub (updateHead, nextSup));
                  Array.update (updateHead, nextSup, jSup)
                end
              else ()
          in
            processSup (jSup + 1)
          end
      val () = processSup 0
    in
      (FRealSup {panels = Array.vector panels}, !logdetRef)
    end

  fun c128FromInterleaved (rows : int, cols : int, rv : RealVector.vector) : T.c128 =
    let
      val cnt = rows * cols
      val cv = Vector.tabulate (cnt, fn k =>
        {re = RealVector.sub (rv, 2 * k), im = RealVector.sub (rv, 2 * k + 1)})
    in
      T.fromVector D.c128 ([rows, cols], cv)
    end

  fun c128ToInterleaved (t : T.c128) : RealVector.vector =
    let
      val cv = T.toVector (T.contiguous t)
      val cnt = Vector.length cv
      val arr = RealArray.array (2 * cnt, 0.0)
      fun loop i =
        if i >= cnt then ()
        else
          let val {re, im} = Vector.sub (cv, i)
          in
            RealArray.update (arr, 2 * i, re);
            RealArray.update (arr, 2 * i + 1, im);
            loop (i + 1)
          end
      val () = loop 0
    in
      RealArray.vector arr
    end

  fun factorizeSupernodalCpx (n : int, sups : supernode vector, colToSup : int vector,
                              papCp : int vector, papRi : int vector, papVals : RealVector.vector)
      : factor_store * real =
    let
      val nSup = Vector.length sups
      val panels = Array.array (nSup, RealVector.fromList [])
      val updateHead = Array.array (nSup, ~1)
      val updateNext = Array.array (nSup, ~1)
      val curPos = Array.array (nSup, 0)
      val rowToLocal = Array.array (n, ~1)
      val logdetRef = ref 0.0

      fun processSup jSup =
        if jSup >= nSup then ()
        else
          let
            val {cStart, cEnd, rows = sRows} = Vector.sub (sups, jSup)
            val wJ = cEnd - cStart
            val mJ = Vector.length sRows
            val tailJ = mJ - wJ
            val panel = RealArray.array (2 * mJ * wJ, 0.0)

            fun setRowMap i =
              if i >= mJ then ()
              else (Array.update (rowToLocal, Vector.sub (sRows, i), i); setRowMap (i + 1))
            val () = setRowMap 0

            fun scatterOrigCol cOff =
              if cOff >= wJ then ()
              else
                let
                  val col = cStart + cOff
                  val s = Vector.sub (papCp, col)
                  val e = Vector.sub (papCp, col + 1)
                  fun step p =
                    if p >= e then ()
                    else
                      let val r = Vector.sub (papRi, p)
                      in
                        if r >= col then
                          let val loc = Array.sub (rowToLocal, r)
                          in
                            if loc >= 0 then
                              let val dst = 2 * (loc * wJ + cOff)
                              in
                                RealArray.update (panel, dst,
                                  RealArray.sub (panel, dst) + RealVector.sub (papVals, 2 * p));
                                RealArray.update (panel, dst + 1,
                                  RealArray.sub (panel, dst + 1) + RealVector.sub (papVals, 2 * p + 1))
                              end
                            else ()
                          end
                        else ();
                        step (p + 1)
                      end
                in
                  step s;
                  scatterOrigCol (cOff + 1)
                end
            val () = scatterOrigCol 0

            fun applyUpdates kSup =
              if kSup = ~1 then ()
              else
                let
                  val nextK = Array.sub (updateNext, kSup)
                  val {cStart = kStart, cEnd = kEnd, rows = kRows} = Vector.sub (sups, kSup)
                  val wK = kEnd - kStart
                  val mK = Vector.length kRows
                  val kPanel = Array.sub (panels, kSup)
                  val p1 = Array.sub (curPos, kSup)
                  fun findP2 p =
                    if p >= mK orelse Vector.sub (kRows, p) >= cEnd then p
                    else findP2 (p + 1)
                  val p2 = findP2 p1
                  val nU = p2 - p1
                  val nB = mK - p2
                in
                  if nU = 1 andalso wK = 1 then
                    let
                      val cLoc = Array.sub (rowToLocal, Vector.sub (kRows, p1))
                      val cr = RealVector.sub (kPanel, 2 * p1)
                      val ci = RealVector.sub (kPanel, 2 * p1 + 1)
                      fun subLoop p =
                        if p >= mK then ()
                        else
                          let
                            val rLoc = Array.sub (rowToLocal, Vector.sub (kRows, p))
                            val rr = RealVector.sub (kPanel, 2 * p)
                            val ri = RealVector.sub (kPanel, 2 * p + 1)
                            val dst = 2 * (rLoc * wJ + cLoc)
                            (* rr * conj(cr) = (rr*cr + ri*ci, ri*cr - rr*ci) *)
                          in
                            RealArray.update (panel, dst,
                              RealArray.sub (panel, dst) - (rr * cr + ri * ci));
                            RealArray.update (panel, dst + 1,
                              RealArray.sub (panel, dst + 1) - (ri * cr - rr * ci));
                            subLoop (p + 1)
                          end
                    in
                      subLoop p1
                    end
                  else
                    let
                      val lK1 =
                        c128FromInterleaved (nU, wK,
                          RealVector.tabulate (2 * nU * wK, fn idx =>
                            RealVector.sub (kPanel, 2 * p1 * wK + idx)))
                      val u11 =
                        Blas.herk
                          {uplo = Blas.Lower, trans = Blas.NoTrans,
                           alpha = 1.0, a = lK1, beta = 0.0, c = NONE}
                      val u11Vec = c128ToInterleaved u11
                      fun subDiag rOff =
                        if rOff >= nU then ()
                        else
                          let
                            val rLoc = Array.sub (rowToLocal, Vector.sub (kRows, p1 + rOff))
                            fun colLoop cOff =
                              if cOff > rOff then ()
                              else
                                let
                                  val cLoc = Array.sub (rowToLocal, Vector.sub (kRows, p1 + cOff))
                                  val src = 2 * (rOff * nU + cOff)
                                  val dst = 2 * (rLoc * wJ + cLoc)
                                in
                                  RealArray.update (panel, dst,
                                    RealArray.sub (panel, dst) - RealVector.sub (u11Vec, src));
                                  RealArray.update (panel, dst + 1,
                                    RealArray.sub (panel, dst + 1) - RealVector.sub (u11Vec, src + 1));
                                  colLoop (cOff + 1)
                                end
                          in
                            colLoop 0;
                            subDiag (rOff + 1)
                          end
                      val () = subDiag 0
                    in
                      if nB > 0 then
                        let
                          val lK2 =
                            c128FromInterleaved (nB, wK,
                              RealVector.tabulate (2 * nB * wK, fn idx =>
                                RealVector.sub (kPanel, 2 * p2 * wK + idx)))
                          val u21 =
                            Blas.gemm
                              {transA = Blas.NoTrans, transB = Blas.ConjTrans,
                               alpha = {re = 1.0, im = 0.0}, a = lK2, b = lK1,
                               beta = {re = 0.0, im = 0.0}, c = NONE}
                          val u21Vec = c128ToInterleaved u21
                          fun subOff rOff =
                            if rOff >= nB then ()
                            else
                              let
                                val rLoc = Array.sub (rowToLocal, Vector.sub (kRows, p2 + rOff))
                                fun colLoop cOff =
                                  if cOff >= nU then ()
                                  else
                                    let
                                      val cLoc = Array.sub (rowToLocal, Vector.sub (kRows, p1 + cOff))
                                      val src = 2 * (rOff * nU + cOff)
                                      val dst = 2 * (rLoc * wJ + cLoc)
                                    in
                                      RealArray.update (panel, dst,
                                        RealArray.sub (panel, dst) - RealVector.sub (u21Vec, src));
                                      RealArray.update (panel, dst + 1,
                                        RealArray.sub (panel, dst + 1) - RealVector.sub (u21Vec, src + 1));
                                      colLoop (cOff + 1)
                                    end
                              in
                                colLoop 0;
                                subOff (rOff + 1)
                              end
                        in
                          subOff 0
                        end
                      else ()
                    end;
                  if p2 < mK then
                    let val nextSup = Vector.sub (colToSup, Vector.sub (kRows, p2))
                    in
                      Array.update (curPos, kSup, p2);
                      Array.update (updateNext, kSup, Array.sub (updateHead, nextSup));
                      Array.update (updateHead, nextSup, kSup)
                    end
                  else ();
                  applyUpdates nextK
                end
            val () = applyUpdates (Array.sub (updateHead, jSup))

            fun clearRowMap i =
              if i >= mJ then ()
              else (Array.update (rowToLocal, Vector.sub (sRows, i), ~1); clearRowMap (i + 1))
            val () = clearRowMap 0

            val () =
              if wJ = 1 then
                let
                  val d = RealArray.sub (panel, 0)
                  val () =
                    if not (Real.isFinite d) orelse d <= 0.0 then
                      E.fail (E.NotPositiveDefinite,
                        ("SparseChol: matrix is not positive definite at column " ^ Int.toString cStart))
                    else ()
                  val l00 = Math.sqrt d
                  val () = RealArray.update (panel, 0, l00)
                  val () = RealArray.update (panel, 1, 0.0)
                  val () = logdetRef := !logdetRef + 2.0 * Math.ln l00
                  fun scaleCol r =
                    if r >= mJ then ()
                    else
                      (RealArray.update (panel, 2 * r, RealArray.sub (panel, 2 * r) / l00);
                       RealArray.update (panel, 2 * r + 1, RealArray.sub (panel, 2 * r + 1) / l00);
                       scaleCol (r + 1))
                in
                  scaleCol 1
                end
              else
                let
                  val lDiagIn =
                    c128FromInterleaved (wJ, wJ,
                      RealVector.tabulate (2 * wJ * wJ, fn idx => RealArray.sub (panel, idx)))
                  val lDiagFac = lapackCholeskyLower (lDiagIn, jSup)
                  val lDiagVec = c128ToInterleaved lDiagFac
                  fun chkDiag (i, ldAcc) =
                    if i >= wJ then ldAcc
                    else
                      let val d = RealVector.sub (lDiagVec, 2 * (i * wJ + i))
                      in
                        if not (Real.isFinite d) orelse d <= 0.0 then
                          E.fail (E.NotPositiveDefinite,
                            ("SparseChol: non-positive diagonal at column " ^ Int.toString (cStart + i)))
                        else chkDiag (i + 1, ldAcc + 2.0 * Math.ln d)
                      end
                  val () = logdetRef := !logdetRef + chkDiag (0, 0.0)
                  fun wrDiag idx =
                    if idx >= 2 * wJ * wJ then ()
                    else (RealArray.update (panel, idx, RealVector.sub (lDiagVec, idx)); wrDiag (idx + 1))
                  val () = wrDiag 0
                in
                  if tailJ > 0 then
                    let
                      val aOffIn =
                        c128FromInterleaved (tailJ, wJ,
                          RealVector.tabulate (2 * tailJ * wJ, fn idx =>
                            RealArray.sub (panel, 2 * wJ * wJ + idx)))
                      val lOff =
                        Blas.trsm
                          {side = Blas.Right, uplo = Blas.Lower,
                           trans = Blas.ConjTrans, diag = Blas.NonUnit,
                           alpha = {re = 1.0, im = 0.0}}
                          (lDiagFac, aOffIn)
                      val lOffVec = c128ToInterleaved lOff
                      fun wrOff idx =
                        if idx >= 2 * tailJ * wJ then ()
                        else (RealArray.update (panel, 2 * wJ * wJ + idx, RealVector.sub (lOffVec, idx));
                              wrOff (idx + 1))
                    in
                      wrOff 0
                    end
                  else ()
                end

            val () = Array.update (panels, jSup, RealArray.vector panel)
            val () =
              if tailJ > 0 then
                let val nextSup = Vector.sub (colToSup, Vector.sub (sRows, wJ))
                in
                  Array.update (curPos, jSup, wJ);
                  Array.update (updateNext, jSup, Array.sub (updateHead, nextSup));
                  Array.update (updateHead, nextSup, jSup)
                end
              else ()
          in
            processSup (jSup + 1)
          end
      val () = processSup 0
    in
      (FCpxSup {panels = Array.vector panels}, !logdetRef)
    end

  (* ---- Factorize & Refactor ---- *)

  fun factorize (sym : 'a symbolic, a : 'a M.t) : 'a factor =
    let
      val () = checkSameDtype (#dtype sym, M.dtype a, "SparseChol.factorize")
      val lim = #limits (#opts sym)
      val (n, symRp, symCi, symVals) = checkSymAndBuild (#kind sym, #isSingle sym, lim, a)
      val () =
        if n <> #n sym then
          E.fail (E.DimensionMismatch,
            ("SparseChol.factorize: expected " ^ Int.toString (#n sym)
             ^ " x " ^ Int.toString (#n sym) ^ ", got " ^ Int.toString n ^ " x " ^ Int.toString n))
        else ()
      val () =
        if symRp <> #origSymRp sym orelse symCi <> #origSymCi sym then
          E.fail (E.PatternMismatch,
            "SparseChol.factorize: matrix sparsity pattern differs from symbolic analysis")
        else ()
    in
      if n = 0 then
        {
          sym = sym,
          store =
            (case #kind sym of
               KReal => FRealSimp {colPtr = Vector.fromList [0], rowIdx = Vector.fromList [], values = RealVector.fromList []}
             | KComplex => FCpxSimp {colPtr = Vector.fromList [0], rowIdx = Vector.fromList [], values = RealVector.fromList []}),
          nnz = 0,
          logdetVal = 0.0,
          origMat =
            (case #kind sym of
               KReal => OReal {rowPtr = symRp, colIdx = symCi, values = symVals}
             | KComplex => OCpx {rowPtr = symRp, colIdx = symCi, values = symVals}),
          rank1History = []
        }
      else
        case #kind sym of
          KReal =>
            let
              val (papCp, papRi, papVals) =
                buildPermutedCscReal (n, symRp, symCi, symVals, #perm sym, #invPerm sym)
              val (store, ld) =
                if #useSupernodal sym then
                  factorizeSupernodalReal (n, #supernodes sym, #colToSup sym, papCp, papRi, papVals)
                else
                  factorizeSimplicialReal (n, #nnzL sym, #parent sym, papCp, papRi, papVals)
              val nnzF = if #useSupernodal sym then #superNnz sym else #nnzL sym
            in
              {
                sym = sym,
                store = store,
                nnz = nnzF,
                logdetVal = ld,
                origMat = OReal {rowPtr = symRp, colIdx = symCi, values = symVals},
                rank1History = []
              }
            end
        | KComplex =>
            let
              val (papCp, papRi, papVals) =
                buildPermutedCscCpx (n, symRp, symCi, symVals, #perm sym, #invPerm sym)
              val (store, ld) =
                if #useSupernodal sym then
                  factorizeSupernodalCpx (n, #supernodes sym, #colToSup sym, papCp, papRi, papVals)
                else
                  factorizeSimplicialCpx (n, #nnzL sym, #parent sym, papCp, papRi, papVals)
              val nnzF = if #useSupernodal sym then #superNnz sym else #nnzL sym
            in
              {
                sym = sym,
                store = store,
                nnz = nnzF,
                logdetVal = ld,
                origMat = OCpx {rowPtr = symRp, colIdx = symCi, values = symVals},
                rank1History = []
              }
            end
    end

  fun refactor (fac : 'a factor, a : 'a M.t) : 'a factor =
    factorize (#sym fac, a)

  (* ---- Triangular Solves & Iterative Refinement ---- *)

  fun fwdBackSimpReal (n : int, cp : int vector, ri : int vector, lv : RealVector.vector,
                       x : RealArray.array) : unit =
    let
      fun fwd j =
        if j >= n then ()
        else
          let
            val s = Vector.sub (cp, j)
            val e = Vector.sub (cp, j + 1)
            val ljj = RealVector.sub (lv, s)
            val yj = RealArray.sub (x, j) / ljj
            val () = RealArray.update (x, j, yj)
            fun sub p =
              if p >= e then ()
              else
                let val i = Vector.sub (ri, p)
                in
                  RealArray.update (x, i, RealArray.sub (x, i) - RealVector.sub (lv, p) * yj);
                  sub (p + 1)
                end
          in
            sub (s + 1);
            fwd (j + 1)
          end
      fun bwd j =
        if j < 0 then ()
        else
          let
            val s = Vector.sub (cp, j)
            val e = Vector.sub (cp, j + 1)
            val ljj = RealVector.sub (lv, s)
            fun dot (p, acc) =
              if p >= e then acc
              else
                let val i = Vector.sub (ri, p)
                in dot (p + 1, acc + RealVector.sub (lv, p) * RealArray.sub (x, i)) end
            val xj = (RealArray.sub (x, j) - dot (s + 1, 0.0)) / ljj
          in
            RealArray.update (x, j, xj);
            bwd (j - 1)
          end
    in
      fwd 0;
      bwd (n - 1)
    end

  fun fwdBackSimpCpx (n : int, cp : int vector, ri : int vector, lv : RealVector.vector,
                      x : RealArray.array) : unit =
    let
      fun fwd j =
        if j >= n then ()
        else
          let
            val s = Vector.sub (cp, j)
            val e = Vector.sub (cp, j + 1)
            val ljj = RealVector.sub (lv, 2 * s)
            val yr = RealArray.sub (x, 2 * j) / ljj
            val yi = RealArray.sub (x, 2 * j + 1) / ljj
            val () = (RealArray.update (x, 2 * j, yr); RealArray.update (x, 2 * j + 1, yi))
            fun sub p =
              if p >= e then ()
              else
                let
                  val i = Vector.sub (ri, p)
                  val lr = RealVector.sub (lv, 2 * p)
                  val li = RealVector.sub (lv, 2 * p + 1)
                in
                  RealArray.update (x, 2 * i, RealArray.sub (x, 2 * i) - (lr * yr - li * yi));
                  RealArray.update (x, 2 * i + 1, RealArray.sub (x, 2 * i + 1) - (lr * yi + li * yr));
                  sub (p + 1)
                end
          in
            sub (s + 1);
            fwd (j + 1)
          end
      fun bwd j =
        if j < 0 then ()
        else
          let
            val s = Vector.sub (cp, j)
            val e = Vector.sub (cp, j + 1)
            val ljj = RealVector.sub (lv, 2 * s)
            (* conj(L_ij) * x_i = (lr*xr + li*xi, lr*xi - li*xr) *)
            fun dot (p, accR, accI) =
              if p >= e then (accR, accI)
              else
                let
                  val i = Vector.sub (ri, p)
                  val lr = RealVector.sub (lv, 2 * p)
                  val li = RealVector.sub (lv, 2 * p + 1)
                  val xr = RealArray.sub (x, 2 * i)
                  val xi = RealArray.sub (x, 2 * i + 1)
                in
                  dot (p + 1, accR + (lr * xr + li * xi), accI + (lr * xi - li * xr))
                end
            val (dr, di) = dot (s + 1, 0.0, 0.0)
            val xr = (RealArray.sub (x, 2 * j) - dr) / ljj
            val xi = (RealArray.sub (x, 2 * j + 1) - di) / ljj
          in
            RealArray.update (x, 2 * j, xr);
            RealArray.update (x, 2 * j + 1, xi);
            bwd (j - 1)
          end
    in
      fwd 0;
      bwd (n - 1)
    end

  fun fwdBackSupReal (sups : supernode vector, panels : RealVector.vector vector,
                      x : RealArray.array) : unit =
    let
      val nSup = Vector.length sups
      fun fwd jSup =
        if jSup >= nSup then ()
        else
          let
            val {cStart, cEnd, rows = sRows} = Vector.sub (sups, jSup)
            val panel = Vector.sub (panels, jSup)
            val wJ = cEnd - cStart
            val mJ = Vector.length sRows
            fun solveDiag r =
              if r >= wJ then ()
              else
                let
                  fun dot (c, acc) =
                    if c >= r then acc
                    else dot (c + 1, acc + RealVector.sub (panel, r * wJ + c) * RealArray.sub (x, cStart + c))
                  val xr = (RealArray.sub (x, cStart + r) - dot (0, 0.0)) / RealVector.sub (panel, r * wJ + r)
                in
                  RealArray.update (x, cStart + r, xr);
                  solveDiag (r + 1)
                end
            val () = solveDiag 0
            fun subTail r =
              if r >= mJ then ()
              else
                let
                  val row = Vector.sub (sRows, r)
                  fun dot (c, acc) =
                    if c >= wJ then acc
                    else dot (c + 1, acc + RealVector.sub (panel, r * wJ + c) * RealArray.sub (x, cStart + c))
                in
                  RealArray.update (x, row, RealArray.sub (x, row) - dot (0, 0.0));
                  subTail (r + 1)
                end
            val () = subTail wJ
          in
            fwd (jSup + 1)
          end
      fun bwd jSup =
        if jSup < 0 then ()
        else
          let
            val {cStart, cEnd, rows = sRows} = Vector.sub (sups, jSup)
            val panel = Vector.sub (panels, jSup)
            val wJ = cEnd - cStart
            val mJ = Vector.length sRows
            fun subTail r =
              if r >= mJ then ()
              else
                let
                  val xr = RealArray.sub (x, Vector.sub (sRows, r))
                  fun colLoop c =
                    if c >= wJ then ()
                    else
                      (RealArray.update (x, cStart + c,
                         RealArray.sub (x, cStart + c) - RealVector.sub (panel, r * wJ + c) * xr);
                       colLoop (c + 1))
                in
                  colLoop 0;
                  subTail (r + 1)
                end
            val () = subTail wJ
            fun solveDiag r =
              if r < 0 then ()
              else
                let
                  fun dot (i, acc) =
                    if i >= wJ then acc
                    else dot (i + 1, acc + RealVector.sub (panel, i * wJ + r) * RealArray.sub (x, cStart + i))
                  val xr = (RealArray.sub (x, cStart + r) - dot (r + 1, 0.0)) / RealVector.sub (panel, r * wJ + r)
                in
                  RealArray.update (x, cStart + r, xr);
                  solveDiag (r - 1)
                end
            val () = solveDiag (wJ - 1)
          in
            bwd (jSup - 1)
          end
    in
      fwd 0;
      bwd (nSup - 1)
    end

  fun fwdBackSupCpx (sups : supernode vector, panels : RealVector.vector vector,
                     x : RealArray.array) : unit =
    let
      val nSup = Vector.length sups
      fun fwd jSup =
        if jSup >= nSup then ()
        else
          let
            val {cStart, cEnd, rows = sRows} = Vector.sub (sups, jSup)
            val panel = Vector.sub (panels, jSup)
            val wJ = cEnd - cStart
            val mJ = Vector.length sRows
            fun solveDiag r =
              if r >= wJ then ()
              else
                let
                  fun dot (c, accR, accI) =
                    if c >= r then (accR, accI)
                    else
                      let
                        val idx = 2 * (r * wJ + c)
                        val lr = RealVector.sub (panel, idx)
                        val li = RealVector.sub (panel, idx + 1)
                        val xr = RealArray.sub (x, 2 * (cStart + c))
                        val xi = RealArray.sub (x, 2 * (cStart + c) + 1)
                      in
                        dot (c + 1, accR + (lr * xr - li * xi), accI + (lr * xi + li * xr))
                      end
                  val (dr, di) = dot (0, 0.0, 0.0)
                  val d = RealVector.sub (panel, 2 * (r * wJ + r))
                  val xr = (RealArray.sub (x, 2 * (cStart + r)) - dr) / d
                  val xi = (RealArray.sub (x, 2 * (cStart + r) + 1) - di) / d
                in
                  RealArray.update (x, 2 * (cStart + r), xr);
                  RealArray.update (x, 2 * (cStart + r) + 1, xi);
                  solveDiag (r + 1)
                end
            val () = solveDiag 0
            fun subTail r =
              if r >= mJ then ()
              else
                let
                  val row = Vector.sub (sRows, r)
                  fun dot (c, accR, accI) =
                    if c >= wJ then (accR, accI)
                    else
                      let
                        val idx = 2 * (r * wJ + c)
                        val lr = RealVector.sub (panel, idx)
                        val li = RealVector.sub (panel, idx + 1)
                        val xr = RealArray.sub (x, 2 * (cStart + c))
                        val xi = RealArray.sub (x, 2 * (cStart + c) + 1)
                      in
                        dot (c + 1, accR + (lr * xr - li * xi), accI + (lr * xi + li * xr))
                      end
                  val (dr, di) = dot (0, 0.0, 0.0)
                in
                  RealArray.update (x, 2 * row, RealArray.sub (x, 2 * row) - dr);
                  RealArray.update (x, 2 * row + 1, RealArray.sub (x, 2 * row + 1) - di);
                  subTail (r + 1)
                end
            val () = subTail wJ
          in
            fwd (jSup + 1)
          end
      fun bwd jSup =
        if jSup < 0 then ()
        else
          let
            val {cStart, cEnd, rows = sRows} = Vector.sub (sups, jSup)
            val panel = Vector.sub (panels, jSup)
            val wJ = cEnd - cStart
            val mJ = Vector.length sRows
            fun subTail r =
              if r >= mJ then ()
              else
                let
                  val row = Vector.sub (sRows, r)
                  val xr = RealArray.sub (x, 2 * row)
                  val xi = RealArray.sub (x, 2 * row + 1)
                  fun colLoop c =
                    if c >= wJ then ()
                    else
                      let
                        val idx = 2 * (r * wJ + c)
                        val lr = RealVector.sub (panel, idx)
                        val li = RealVector.sub (panel, idx + 1)
                        (* conj(L_rc) * x_r = (lr*xr + li*xi, lr*xi - li*xr) *)
                      in
                        RealArray.update (x, 2 * (cStart + c),
                          RealArray.sub (x, 2 * (cStart + c)) - (lr * xr + li * xi));
                        RealArray.update (x, 2 * (cStart + c) + 1,
                          RealArray.sub (x, 2 * (cStart + c) + 1) - (lr * xi - li * xr));
                        colLoop (c + 1)
                      end
                in
                  colLoop 0;
                  subTail (r + 1)
                end
            val () = subTail wJ
            fun solveDiag r =
              if r < 0 then ()
              else
                let
                  fun dot (i, accR, accI) =
                    if i >= wJ then (accR, accI)
                    else
                      let
                        val idx = 2 * (i * wJ + r)
                        val lr = RealVector.sub (panel, idx)
                        val li = RealVector.sub (panel, idx + 1)
                        val xr = RealArray.sub (x, 2 * (cStart + i))
                        val xi = RealArray.sub (x, 2 * (cStart + i) + 1)
                      in
                        dot (i + 1, accR + (lr * xr + li * xi), accI + (lr * xi - li * xr))
                      end
                  val (dr, di) = dot (r + 1, 0.0, 0.0)
                  val d = RealVector.sub (panel, 2 * (r * wJ + r))
                  val xr = (RealArray.sub (x, 2 * (cStart + r)) - dr) / d
                  val xi = (RealArray.sub (x, 2 * (cStart + r) + 1) - di) / d
                in
                  RealArray.update (x, 2 * (cStart + r), xr);
                  RealArray.update (x, 2 * (cStart + r) + 1, xi);
                  solveDiag (r - 1)
                end
            val () = solveDiag (wJ - 1)
          in
            bwd (jSup - 1)
          end
    in
      fwd 0;
      bwd (nSup - 1)
    end

  fun solvePermutedReal (fac : 'a factor, rhs : RealVector.vector) : RealVector.vector =
    let
      val sym = #sym fac
      val n = #n sym
      val perm = #perm sym
      val work = RealArray.tabulate (n, fn i => RealVector.sub (rhs, Vector.sub (perm, i)))
      val () =
        case #store fac of
          FRealSimp {colPtr, rowIdx, values} => fwdBackSimpReal (n, colPtr, rowIdx, values, work)
        | FRealSup {panels} => fwdBackSupReal (#supernodes sym, panels, work)
        | _ => E.fail (E.InvalidDtype, "SparseChol: internal real/complex factor mismatch")
      val out = RealArray.array (n, 0.0)
      fun unperm i =
        if i >= n then ()
        else (RealArray.update (out, Vector.sub (perm, i), RealArray.sub (work, i)); unperm (i + 1))
      val () = unperm 0
    in
      RealArray.vector out
    end

  fun solvePermutedCpx (fac : 'a factor, rhs : RealVector.vector) : RealVector.vector =
    let
      val sym = #sym fac
      val n = #n sym
      val perm = #perm sym
      val work = RealArray.array (2 * n, 0.0)
      fun permIn i =
        if i >= n then ()
        else
          let val pi = Vector.sub (perm, i)
          in
            RealArray.update (work, 2 * i, RealVector.sub (rhs, 2 * pi));
            RealArray.update (work, 2 * i + 1, RealVector.sub (rhs, 2 * pi + 1));
            permIn (i + 1)
          end
      val () = permIn 0
      val () =
        case #store fac of
          FCpxSimp {colPtr, rowIdx, values} => fwdBackSimpCpx (n, colPtr, rowIdx, values, work)
        | FCpxSup {panels} => fwdBackSupCpx (#supernodes sym, panels, work)
        | _ => E.fail (E.InvalidDtype, "SparseChol: internal real/complex factor mismatch")
      val out = RealArray.array (2 * n, 0.0)
      fun unperm i =
        if i >= n then ()
        else
          let val pi = Vector.sub (perm, i)
          in
            RealArray.update (out, 2 * pi, RealArray.sub (work, 2 * i));
            RealArray.update (out, 2 * pi + 1, RealArray.sub (work, 2 * i + 1));
            unperm (i + 1)
          end
      val () = unperm 0
    in
      RealArray.vector out
    end

  fun applyOrigReal (n : int, orig : orig_mat, rank1 : (real * RealVector.vector) list,
                     x : RealVector.vector) : RealVector.vector =
    let
      val (rp, ci, vals) =
        case orig of
          OReal r => (#rowPtr r, #colIdx r, #values r)
        | _ => E.fail (E.InvalidDtype, "SparseChol: internal real/complex mismatch")
      val y = RealArray.array (n, 0.0)
      fun spmv r =
        if r >= n then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun dot (p, acc) =
              if p >= e then acc
              else dot (p + 1, acc + RealVector.sub (vals, p) * RealVector.sub (x, Vector.sub (ci, p)))
          in
            RealArray.update (y, r, dot (s, 0.0));
            spmv (r + 1)
          end
      val () = spmv 0
      fun applyR1 [] = ()
        | applyR1 ((sgn, w) :: rest) =
            let
              fun dotW (i, acc) =
                if i >= n then acc
                else dotW (i + 1, acc + RealVector.sub (w, i) * RealVector.sub (x, i))
              val alpha = sgn * dotW (0, 0.0)
              fun addW i =
                if i >= n then ()
                else (RealArray.update (y, i, RealArray.sub (y, i) + alpha * RealVector.sub (w, i));
                      addW (i + 1))
            in
              addW 0;
              applyR1 rest
            end
      val () = applyR1 rank1
    in
      RealArray.vector y
    end

  fun applyOrigCpx (n : int, orig : orig_mat, rank1 : (real * RealVector.vector) list,
                    x : RealVector.vector) : RealVector.vector =
    let
      val (rp, ci, vals) =
        case orig of
          OCpx r => (#rowPtr r, #colIdx r, #values r)
        | _ => E.fail (E.InvalidDtype, "SparseChol: internal real/complex mismatch")
      val y = RealArray.array (2 * n, 0.0)
      fun spmv r =
        if r >= n then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun dot (p, accR, accI) =
              if p >= e then (accR, accI)
              else
                let
                  val c = Vector.sub (ci, p)
                  val ar = RealVector.sub (vals, 2 * p)
                  val ai = RealVector.sub (vals, 2 * p + 1)
                  val xr = RealVector.sub (x, 2 * c)
                  val xi = RealVector.sub (x, 2 * c + 1)
                in
                  dot (p + 1, accR + (ar * xr - ai * xi), accI + (ar * xi + ai * xr))
                end
            val (yr, yi) = dot (s, 0.0, 0.0)
          in
            RealArray.update (y, 2 * r, yr);
            RealArray.update (y, 2 * r + 1, yi);
            spmv (r + 1)
          end
      val () = spmv 0
      fun applyR1 [] = ()
        | applyR1 ((sgn, w) :: rest) =
            let
              (* w^H x = sum_i conj(w_i) * x_i *)
              fun dotW (i, accR, accI) =
                if i >= n then (accR, accI)
                else
                  let
                    val wr = RealVector.sub (w, 2 * i)
                    val wi = RealVector.sub (w, 2 * i + 1)
                    val xr = RealVector.sub (x, 2 * i)
                    val xi = RealVector.sub (x, 2 * i + 1)
                  in
                    dotW (i + 1, accR + (wr * xr + wi * xi), accI + (wr * xi - wi * xr))
                  end
              val (dr, di) = dotW (0, 0.0, 0.0)
              val ar = sgn * dr
              val ai = sgn * di
              fun addW i =
                if i >= n then ()
                else
                  let
                    val wr = RealVector.sub (w, 2 * i)
                    val wi = RealVector.sub (w, 2 * i + 1)
                  in
                    RealArray.update (y, 2 * i, RealArray.sub (y, 2 * i) + (ar * wr - ai * wi));
                    RealArray.update (y, 2 * i + 1, RealArray.sub (y, 2 * i + 1) + (ar * wi + ai * wr));
                    addW (i + 1)
                  end
            in
              addW 0;
              applyR1 rest
            end
      val () = applyR1 rank1
    in
      RealArray.vector y
    end

  fun maxAbsRealVec (v : RealVector.vector) : real =
    let
      val len = RealVector.length v
      fun lp (i, mx) =
        if i >= len then mx
        else lp (i + 1, Real.max (mx, Real.abs (RealVector.sub (v, i))))
    in
      lp (0, 0.0)
    end

  fun maxAbsCpxVec (v : RealVector.vector) : real =
    let
      val n = RealVector.length v div 2
      fun lp (i, mx) =
        if i >= n then mx
        else lp (i + 1, Real.max (mx, hypot (RealVector.sub (v, 2 * i), RealVector.sub (v, 2 * i + 1))))
    in
      lp (0, 0.0)
    end

  fun solveRealVecWithRefine (fac : 'a factor, b : RealVector.vector) : RealVector.vector =
    let
      val sym = #sym fac
      val n = #n sym
      val steps = #refineSteps (#opts sym)
      val x0 = solvePermutedReal (fac, b)
      fun compRes x =
        let
          val ax = applyOrigReal (n, #origMat fac, #rank1History fac, x)
          val r = RealVector.tabulate (n, fn i => RealVector.sub (b, i) - RealVector.sub (ax, i))
        in
          (r, maxAbsRealVec r)
        end
      fun refine (k, x, rOpt) =
        if k >= steps then x
        else
          let
            val (r, rNorm) =
              case rOpt of
                SOME pair => pair
              | NONE => compRes x
          in
            if Real.== (rNorm, 0.0) orelse not (Real.isFinite rNorm) then x
            else
              let
                val dx = solvePermutedReal (fac, r)
                val cand = RealVector.tabulate (n, fn i => RealVector.sub (x, i) + RealVector.sub (dx, i))
                val allFin =
                  let fun chk i = if i >= n then true else Real.isFinite (RealVector.sub (cand, i)) andalso chk (i + 1)
                  in chk 0 end
              in
                if not allFin then x
                else
                  let val (rNew, newNorm) = compRes cand
                  in
                    if Real.isFinite newNorm andalso newNorm < rNorm then
                      refine (k + 1, cand, SOME (rNew, newNorm))
                    else x
                  end
              end
          end
    in
      if steps = 0 then x0 else refine (0, x0, NONE)
    end

  fun solveCpxVecWithRefine (fac : 'a factor, b : RealVector.vector) : RealVector.vector =
    let
      val sym = #sym fac
      val n = #n sym
      val steps = #refineSteps (#opts sym)
      val x0 = solvePermutedCpx (fac, b)
      fun compRes x =
        let
          val ax = applyOrigCpx (n, #origMat fac, #rank1History fac, x)
          val r = RealVector.tabulate (2 * n, fn i => RealVector.sub (b, i) - RealVector.sub (ax, i))
        in
          (r, maxAbsCpxVec r)
        end
      fun refine (k, x, rOpt) =
        if k >= steps then x
        else
          let
            val (r, rNorm) =
              case rOpt of
                SOME pair => pair
              | NONE => compRes x
          in
            if Real.== (rNorm, 0.0) orelse not (Real.isFinite rNorm) then x
            else
              let
                val dx = solvePermutedCpx (fac, r)
                val cand = RealVector.tabulate (2 * n, fn i => RealVector.sub (x, i) + RealVector.sub (dx, i))
                val allFin =
                  let fun chk i = if i >= 2 * n then true else Real.isFinite (RealVector.sub (cand, i)) andalso chk (i + 1)
                  in chk 0 end
              in
                if not allFin then x
                else
                  let val (rNew, newNorm) = compRes cand
                  in
                    if Real.isFinite newNorm andalso newNorm < rNorm then
                      refine (k + 1, cand, SOME (rNew, newNorm))
                    else x
                  end
              end
          end
    in
      if steps = 0 then x0 else refine (0, x0, NONE)
    end

  fun tensorToRealVec1D (b : 'a T.t) : RealVector.vector =
    let
      val rv =
        case D.id (T.dtype b) of
          D.F64 => T.toRealVector (DT.unpackExn D.f64 (DT.pack b))
        | _ => T.toRealVector (T.cast D.f64 b)
      val () = checkFiniteRealVec rv
    in
      rv
    end

  fun tensorToCpxVec1D (b : 'a T.t) : RealVector.vector =
    let
      val tc = T.cast D.c128 b
      val cv = T.toVector (T.contiguous (DT.unpackExn D.c128 (DT.pack tc)))
      val n = Vector.length cv
      val arr = RealArray.array (2 * n, 0.0)
      fun fill i =
        if i >= n then ()
        else
          let val {re, im} = Vector.sub (cv, i)
          in
            if not (Real.isFinite re) orelse not (Real.isFinite im) then
              E.fail (E.NonFiniteInput, "SparseChol: non-finite value in complex vector")
            else ();
            RealArray.update (arr, 2 * i, re);
            RealArray.update (arr, 2 * i + 1, im);
            fill (i + 1)
          end
      val () = fill 0
    in
      RealArray.vector arr
    end

  fun realVecToTensor1D (dt : 'a D.dtype, rv : RealVector.vector) : 'a T.t =
    let
      val n = RealVector.length rv
      val t64 = T.fromRealVector ([n], rv)
    in
      case D.id dt of
        D.F64 => DT.unpackExn dt (DT.F64 t64)
      | _ => T.cast dt t64
    end

  fun cpxVecToTensor1D (dt : 'a D.dtype, rv : RealVector.vector) : 'a T.t =
    let
      val n = RealVector.length rv div 2
      val tc = c128FromInterleaved (n, 1, rv)
      val tc1 = T.reshape (tc, [n])
    in
      case D.id dt of
        D.C128 => DT.unpackExn dt (DT.C128 tc1)
      | _ => T.cast dt tc1
    end

  fun solveVec (fac : 'a factor, b : 'a T.t) : 'a T.t =
    let
      val sym = #sym fac
      val dt = #dtype sym
      val n = #n sym
      val () = checkSameDtype (dt, T.dtype b, "SparseChol.solveVec")
      val () =
        if T.rank b <> 1 orelse T.dim (b, 0) <> n then
          E.fail (E.DimensionMismatch,
            ("SparseChol.solveVec: expected 1-D vector of length " ^ Int.toString n))
        else ()
    in
      if n = 0 then T.zeros dt [0]
      else
        case #kind sym of
          KReal =>
            let
              val bv = tensorToRealVec1D b
              val xv = solveRealVecWithRefine (fac, bv)
            in
              realVecToTensor1D (dt, xv)
            end
        | KComplex =>
            let
              val bv = tensorToCpxVec1D b
              val xv = solveCpxVecWithRefine (fac, bv)
            in
              cpxVecToTensor1D (dt, xv)
            end
    end

  fun solveDense (fac : 'a factor, b : 'a T.t) : 'a T.t =
    let
      val sym = #sym fac
      val dt = #dtype sym
      val n = #n sym
      val () = checkSameDtype (dt, T.dtype b, "SparseChol.solveDense")
      val () =
        if T.rank b <> 2 orelse T.dim (b, 0) <> n then
          E.fail (E.DimensionMismatch,
            ("SparseChol.solveDense: expected 2-D tensor of shape [" ^ Int.toString n ^ ", k]"))
        else ()
      val nrhs = T.dim (b, 1)
    in
      if n = 0 orelse nrhs = 0 then T.zeros dt [n, nrhs]
      else
        case #kind sym of
          KReal =>
            let
              val b64 =
                case D.id (T.dtype b) of
                  D.F64 => T.contiguous (DT.unpackExn D.f64 (DT.pack b))
                | _ => T.contiguous (T.cast D.f64 b)
              val bVec = T.toRealVector b64
              val () = checkFiniteRealVec bVec
              val outArr = RealArray.array (n * nrhs, 0.0)
              fun solveCol col =
                if col >= nrhs then ()
                else
                  let
                    val rhsCol = RealVector.tabulate (n, fn i => RealVector.sub (bVec, i * nrhs + col))
                    val xCol = solveRealVecWithRefine (fac, rhsCol)
                    fun wr i =
                      if i >= n then ()
                      else (RealArray.update (outArr, i * nrhs + col, RealVector.sub (xCol, i)); wr (i + 1))
                  in
                    wr 0;
                    solveCol (col + 1)
                  end
              val () = solveCol 0
              val x64 = T.fromRealVector ([n, nrhs], RealArray.vector outArr)
            in
              case D.id dt of
                D.F64 => DT.unpackExn dt (DT.F64 x64)
              | _ => T.cast dt x64
            end
        | KComplex =>
            let
              val b128 =
                case D.id (T.dtype b) of
                  D.C128 => T.contiguous (DT.unpackExn D.c128 (DT.pack b))
                | _ => T.contiguous (T.cast D.c128 b)
              val bCv = T.toVector b128
              val () =
                Vector.app (fn {re, im} =>
                  if not (Real.isFinite re) orelse not (Real.isFinite im) then
                    E.fail (E.NonFiniteInput, "SparseChol.solveDense: non-finite value in complex RHS")
                  else ()) bCv
              val outArr = Array.array (n * nrhs, {re = 0.0, im = 0.0})
              fun solveCol col =
                if col >= nrhs then ()
                else
                  let
                    val rhsArr = RealArray.array (2 * n, 0.0)
                    fun cpR i =
                      if i >= n then ()
                      else
                        let val {re, im} = Vector.sub (bCv, i * nrhs + col)
                        in
                          RealArray.update (rhsArr, 2 * i, re);
                          RealArray.update (rhsArr, 2 * i + 1, im);
                          cpR (i + 1)
                        end
                    val () = cpR 0
                    val xCol = solveCpxVecWithRefine (fac, RealArray.vector rhsArr)
                    fun wr i =
                      if i >= n then ()
                      else
                        (Array.update (outArr, i * nrhs + col,
                           {re = RealVector.sub (xCol, 2 * i), im = RealVector.sub (xCol, 2 * i + 1)});
                         wr (i + 1))
                  in
                    wr 0;
                    solveCol (col + 1)
                  end
              val () = solveCol 0
              val x128 = T.fromVector D.c128 ([n, nrhs], Array.vector outArr)
            in
              case D.id dt of
                D.C128 => DT.unpackExn dt (DT.C128 x128)
              | _ => T.cast dt x128
            end
    end

  fun solve (opts : options) (a : 'a M.t, b : 'a T.t) : 'a T.t =
    let
      val sym = analyze opts a
      val fac = factorize (sym, a)
    in
      if T.rank b = 1 then solveVec (fac, b)
      else if T.rank b = 2 then solveDense (fac, b)
      else
        E.fail (E.DimensionMismatch,
          ("SparseChol.solve: expected 1-D or 2-D RHS tensor, got rank " ^ Int.toString (T.rank b)))
    end

  fun nnzFactor (fac : 'a factor) : int = #nnz fac
  fun perm (fac : 'a factor) : int vector = #perm (#sym fac)
  fun logdet (fac : 'a factor) : real = #logdetVal fac

  (* ---- Supernodal -> Simplicial Conversion for Rank-1 Updates ---- *)

  fun toSimplicialReal (fac : 'a factor) : int vector * int vector * RealVector.vector =
    case #store fac of
      FRealSimp {colPtr, rowIdx, values} => (colPtr, rowIdx, values)
    | FRealSup {panels} =>
        let
          val sym = #sym fac
          val n = #n sym
          val cp = #lColPtr sym
          val ri = #lRowIdx sym
          val sups = #supernodes sym
          val colToSup = #colToSup sym
          val nnz = #nnzL sym
          val vals = RealArray.array (nnz, 0.0)
          fun copySup jSup =
            if jSup >= Vector.length sups then ()
            else
              let
                val {cStart, cEnd, rows = sRows} = Vector.sub (sups, jSup)
                val panel = Vector.sub (panels, jSup)
                val wJ = cEnd - cStart
                val mJ = Vector.length sRows
                fun copyCol cOff =
                  if cOff >= wJ then ()
                  else
                    let
                      val col = cStart + cOff
                      val cs = Vector.sub (cp, col)
                      val ce = Vector.sub (cp, col + 1)
                      fun merge (pSym, pSup) =
                        if pSym >= ce then ()
                        else if pSup >= mJ then ()
                        else
                          let
                            val rSym = Vector.sub (ri, pSym)
                            val rSup = Vector.sub (sRows, pSup)
                          in
                            if rSup < rSym then merge (pSym, pSup + 1)
                            else if rSup = rSym then
                              (RealArray.update (vals, pSym, RealVector.sub (panel, pSup * wJ + cOff));
                               merge (pSym + 1, pSup + 1))
                            else merge (pSym + 1, pSup)
                          end
                    in
                      merge (cs, cOff);
                      copyCol (cOff + 1)
                    end
              in
                copyCol 0;
                copySup (jSup + 1)
              end
          val _ = colToSup
          val () = copySup 0
        in
          (cp, ri, RealArray.vector vals)
        end
    | _ => E.fail (E.InvalidDtype, "SparseChol: internal real/complex factor mismatch")

  fun toSimplicialCpx (fac : 'a factor) : int vector * int vector * RealVector.vector =
    case #store fac of
      FCpxSimp {colPtr, rowIdx, values} => (colPtr, rowIdx, values)
    | FCpxSup {panels} =>
        let
          val sym = #sym fac
          val cp = #lColPtr sym
          val ri = #lRowIdx sym
          val sups = #supernodes sym
          val nnz = #nnzL sym
          val vals = RealArray.array (2 * nnz, 0.0)
          fun copySup jSup =
            if jSup >= Vector.length sups then ()
            else
              let
                val {cStart, cEnd, rows = sRows} = Vector.sub (sups, jSup)
                val panel = Vector.sub (panels, jSup)
                val wJ = cEnd - cStart
                val mJ = Vector.length sRows
                fun copyCol cOff =
                  if cOff >= wJ then ()
                  else
                    let
                      val col = cStart + cOff
                      val cs = Vector.sub (cp, col)
                      val ce = Vector.sub (cp, col + 1)
                      fun merge (pSym, pSup) =
                        if pSym >= ce then ()
                        else if pSup >= mJ then ()
                        else
                          let
                            val rSym = Vector.sub (ri, pSym)
                            val rSup = Vector.sub (sRows, pSup)
                          in
                            if rSup < rSym then merge (pSym, pSup + 1)
                            else if rSup = rSym then
                              (RealArray.update (vals, 2 * pSym,
                                 RealVector.sub (panel, 2 * (pSup * wJ + cOff)));
                               RealArray.update (vals, 2 * pSym + 1,
                                 RealVector.sub (panel, 2 * (pSup * wJ + cOff) + 1));
                               merge (pSym + 1, pSup + 1))
                            else merge (pSym + 1, pSup)
                          end
                    in
                      merge (cs, cOff);
                      copyCol (cOff + 1)
                    end
              in
                copyCol 0;
                copySup (jSup + 1)
              end
          val () = copySup 0
        in
          (cp, ri, RealArray.vector vals)
        end
    | _ => E.fail (E.InvalidDtype, "SparseChol: internal real/complex factor mismatch")

  (* ---- Davis-Hager Sparse Rank-1 Update / Downdate ---- *)

  fun rank1Real (sigma : real, fac : 'a factor, wVec : RealVector.vector) : 'a factor =
    let
      val sym = #sym fac
      val n = #n sym
      val perm = #perm sym
      val maxF = #maxFactorNnz (#limits (#opts sym))
      val (cp, ri, lv) = toSimplicialReal fac

      (* Per-column mutable lists (sorted ascending by row index; head is always diagonal j) *)
      val colsIdx = Array.tabulate (n, fn j =>
        let
          val s = Vector.sub (cp, j)
          val e = Vector.sub (cp, j + 1)
        in
          List.tabulate (e - s, fn k => Vector.sub (ri, s + k))
        end)
      val colsVal = Array.tabulate (n, fn j =>
        let
          val s = Vector.sub (cp, j)
          val e = Vector.sub (cp, j + 1)
        in
          List.tabulate (e - s, fn k => RealVector.sub (lv, s + k))
        end)

      val u = Array.array (n, 0.0)
      val inHeap = Array.array (n, false)
      val heap = Array.array (n, 0)
      val hSize = ref 0

      fun hSwap (a, b) =
        let val va = Array.sub (heap, a)
        in Array.update (heap, a, Array.sub (heap, b)); Array.update (heap, b, va) end

      fun hPush v =
        if Array.sub (inHeap, v) then ()
        else
          let
            val sz = !hSize
            fun siftUp i =
              if i = 0 then ()
              else
                let val p = (i - 1) div 2
                in if Array.sub (heap, i) < Array.sub (heap, p) then (hSwap (i, p); siftUp p) else () end
          in
            Array.update (inHeap, v, true);
            Array.update (heap, sz, v);
            hSize := sz + 1;
            siftUp sz
          end

      fun hPop () =
        let
          val res = Array.sub (heap, 0)
          val sz = !hSize - 1
          fun siftDown i =
            let
              val l = 2 * i + 1
              val r = l + 1
            in
              if l >= sz then ()
              else
                let val best = if r < sz andalso Array.sub (heap, r) < Array.sub (heap, l) then r else l
                in
                  if Array.sub (heap, best) < Array.sub (heap, i) then
                    (hSwap (i, best); siftDown best)
                  else ()
                end
            end
        in
          hSize := sz;
          Array.update (inHeap, res, false);
          if sz > 0 then (Array.update (heap, 0, Array.sub (heap, sz)); siftDown 0) else ();
          res
        end

      fun initU i =
        if i >= n then ()
        else
          let val wi = RealVector.sub (wVec, Vector.sub (perm, i))
          in
            if not (Real.== (wi, 0.0)) then (Array.update (u, i, wi); hPush i) else ();
            initU (i + 1)
          end
      val () = initU 0

      val mark = Array.array (n, ~1)
      val curNnzRef = ref (Vector.length ri)

      fun checkFill added =
        let val nxt = !curNnzRef + added
        in
          if nxt > maxF then
            E.fail (E.FillLimitExceeded,
              ("SparseChol.rank1: updated factor nnz " ^ Int.toString nxt
               ^ " exceeds maxFactorNnz " ^ Int.toString maxF))
          else curNnzRef := nxt
        end

      fun mergeInsert (idxList : int list, valList : real list, extra : (int * real) list)
          : int list * real list =
        case extra of
          [] => (idxList, valList)
        | _ =>
            let
              fun merge ([], [], ex, accI, accV) =
                    let
                      fun appEx ([], ai, av) = (List.rev ai, List.rev av)
                        | appEx ((ei, ev) :: er, ai, av) = appEx (er, ei :: ai, ev :: av)
                    in
                      appEx (ex, accI, accV)
                    end
                | merge (is, vs, [], accI, accV) =
                    (List.revAppend (accI, is), List.revAppend (accV, vs))
                | merge (i :: ir, v :: vr, (ei, ev) :: er, accI, accV) =
                    if i < ei then merge (ir, vr, (ei, ev) :: er, i :: accI, v :: accV)
                    else merge (i :: ir, v :: vr, er, ei :: accI, ev :: accV)
                | merge _ = (idxList, valList)
            in
              merge (idxList, valList, extra, [], [])
            end

      fun sortExtra xs =
        ListSort.sort (fn ((ia, _), (ib, _)) => Int.compare (ia, ib)) xs

      fun processLoop () =
        if !hSize = 0 then ()
        else
          let
            val j = hPop ()
            val uj = Array.sub (u, j)
            val () = Array.update (u, j, 0.0)
          in
            if Real.== (uj, 0.0) then processLoop ()
            else
              let
                val idxL = Array.sub (colsIdx, j)
                val valL = Array.sub (colsVal, j)
                val d = case valL of v0 :: _ => v0 | [] => 0.0
                val isUpdate = sigma > 0.0
                val (dNew, cOrGamma, sOrTau) =
                  if isUpdate then
                    let
                      val dn = hypot (d, uj)
                    in
                      if not (Real.isFinite dn) orelse dn <= 0.0 then
                        E.fail (E.NotPositiveDefinite,
                          ("SparseChol.cholUpdate: non-finite diagonal at step " ^ Int.toString j))
                      else (dn, d / dn, uj / dn)
                    end
                  else
                    let
                      val uMag = Real.abs uj
                    in
                      if not (Real.isFinite d) orelse not (Real.isFinite uMag)
                         orelse d <= 0.0 orelse uMag >= d
                      then
                        E.fail (E.NotPositiveDefinite,
                          ("SparseChol.cholDowndate: non-positive diagonal at step " ^ Int.toString j))
                      else
                        let
                          val r = uMag / d
                          val t = (1.0 - r) * (1.0 + r)
                        in
                          if not (Real.isFinite t) orelse t <= 0.0 then
                            E.fail (E.NotPositiveDefinite,
                              ("SparseChol.cholDowndate: non-positive diagonal at step " ^ Int.toString j))
                          else
                            let
                              val gamma = Math.sqrt t
                              val dn = d * gamma
                            in
                              if not (Real.isFinite dn) orelse dn <= 0.0 then
                                E.fail (E.NotPositiveDefinite,
                                  ("SparseChol.cholDowndate: non-positive diagonal at step " ^ Int.toString j))
                              else (dn, gamma, uj / d)
                            end
                        end
                    end
                val snapLen = !hSize

                val toPush = ref ([] : int list)

                fun updCol ([], [], accV) = List.rev accV
                  | updCol (i :: ir, lij :: vr, accV) =
                      let
                        val ui = Array.sub (u, i)
                        val (lNew, uNew) =
                          if isUpdate then
                            (cOrGamma * lij + sOrTau * ui, cOrGamma * ui - sOrTau * lij)
                          else
                            let
                              val ln = (lij - sOrTau * ui) / cOrGamma
                              val un = cOrGamma * ui - sOrTau * ln
                            in
                              (ln, un)
                            end
                      in
                        if not (Real.isFinite lNew) orelse not (Real.isFinite uNew) then
                          E.fail (E.NotPositiveDefinite,
                            ("SparseChol.rank1: numerical breakdown at step " ^ Int.toString j))
                        else ();
                        Array.update (mark, i, j);
                        Array.update (u, i, uNew);
                        if not (Real.== (uNew, 0.0)) then toPush := i :: !toPush else ();
                        updCol (ir, vr, lNew :: accV)
                      end
                  | updCol _ = []

                val newOffVals =
                  case (idxL, valL) of
                    (_ :: ir, _ :: vr) => updCol (ir, vr, [])
                  | _ => []

                fun scanExtra (q, exAcc) =
                  if q >= snapLen then exAcc
                  else
                    let val i = Array.sub (heap, q)
                    in
                      if Array.sub (mark, i) = j then scanExtra (q + 1, exAcc)
                      else
                        let
                          val ui = Array.sub (u, i)
                        in
                          if Real.== (ui, 0.0) then scanExtra (q + 1, exAcc)
                          else
                            let
                              val (lNew, uNew) =
                                if isUpdate then (sOrTau * ui, cOrGamma * ui)
                                else (~ (sOrTau * ui) / cOrGamma, ui / cOrGamma)
                            in
                              if not (Real.isFinite lNew) orelse not (Real.isFinite uNew) then
                                E.fail (E.NotPositiveDefinite,
                                  ("SparseChol.rank1: numerical breakdown at step " ^ Int.toString j))
                              else ();
                              Array.update (u, i, uNew);
                              scanExtra (q + 1, (i, lNew) :: exAcc)
                            end
                        end
                    end
                val extra = sortExtra (scanExtra (0, []))
                val () = List.app hPush (!toPush)
                val nExtra = List.length extra
                val () = if nExtra > 0 then checkFill nExtra else ()
                val (offI, offV) =
                  case idxL of
                    _ :: ir => mergeInsert (ir, newOffVals, extra)
                  | [] => ([], [])
              in
                Array.update (colsIdx, j, j :: offI);
                Array.update (colsVal, j, dNew :: offV);
                processLoop ()
              end
          end
      val () = processLoop ()

      val newNnz = !curNnzRef
      val newCp = Array.array (n + 1, 0)
      val newRi = Array.array (newNnz, 0)
      val newLv = RealArray.array (newNnz, 0.0)
      val logdetRef = ref 0.0
      fun pack (j, pos) =
        if j >= n then Array.update (newCp, n, pos)
        else
          let
            val () = Array.update (newCp, j, pos)
            val idxs = Array.sub (colsIdx, j)
            val vals = Array.sub (colsVal, j)
            val () =
              case vals of
                d :: _ => logdetRef := !logdetRef + 2.0 * Math.ln d
              | [] => ()
            fun wr ([], [], p) = p
              | wr (i :: ir, v :: vr, p) =
                  (Array.update (newRi, p, i);
                   RealArray.update (newLv, p, v);
                   wr (ir, vr, p + 1))
              | wr _ = pos
            val nxt = wr (idxs, vals, pos)
          in
            pack (j + 1, nxt)
          end
      val () = pack (0, 0)
    in
      {
        sym = sym,
        store = FRealSimp {colPtr = Array.vector newCp, rowIdx = Array.vector newRi, values = RealArray.vector newLv},
        nnz = newNnz,
        logdetVal = !logdetRef,
        origMat = #origMat fac,
        rank1History = (sigma, wVec) :: #rank1History fac
      }
    end

  fun rank1Cpx (sigma : real, fac : 'a factor, wVec : RealVector.vector) : 'a factor =
    let
      val sym = #sym fac
      val n = #n sym
      val perm = #perm sym
      val maxF = #maxFactorNnz (#limits (#opts sym))
      val (cp, ri, lv) = toSimplicialCpx fac

      val colsIdx = Array.tabulate (n, fn j =>
        let
          val s = Vector.sub (cp, j)
          val e = Vector.sub (cp, j + 1)
        in
          List.tabulate (e - s, fn k => Vector.sub (ri, s + k))
        end)
      val colsVal = Array.tabulate (n, fn j =>
        let
          val s = Vector.sub (cp, j)
          val e = Vector.sub (cp, j + 1)
        in
          List.tabulate (e - s, fn k =>
            (RealVector.sub (lv, 2 * (s + k)), RealVector.sub (lv, 2 * (s + k) + 1)))
        end)

      val ur = Array.array (n, 0.0)
      val ui = Array.array (n, 0.0)
      val inHeap = Array.array (n, false)
      val heap = Array.array (n, 0)
      val hSize = ref 0

      fun hSwap (a, b) =
        let val va = Array.sub (heap, a)
        in Array.update (heap, a, Array.sub (heap, b)); Array.update (heap, b, va) end

      fun hPush v =
        if Array.sub (inHeap, v) then ()
        else
          let
            val sz = !hSize
            fun siftUp i =
              if i = 0 then ()
              else
                let val p = (i - 1) div 2
                in if Array.sub (heap, i) < Array.sub (heap, p) then (hSwap (i, p); siftUp p) else () end
          in
            Array.update (inHeap, v, true);
            Array.update (heap, sz, v);
            hSize := sz + 1;
            siftUp sz
          end

      fun hPop () =
        let
          val res = Array.sub (heap, 0)
          val sz = !hSize - 1
          fun siftDown i =
            let
              val l = 2 * i + 1
              val r = l + 1
            in
              if l >= sz then ()
              else
                let val best = if r < sz andalso Array.sub (heap, r) < Array.sub (heap, l) then r else l
                in
                  if Array.sub (heap, best) < Array.sub (heap, i) then
                    (hSwap (i, best); siftDown best)
                  else ()
                end
            end
        in
          hSize := sz;
          Array.update (inHeap, res, false);
          if sz > 0 then (Array.update (heap, 0, Array.sub (heap, sz)); siftDown 0) else ();
          res
        end

      fun initU i =
        if i >= n then ()
        else
          let
            val pi = Vector.sub (perm, i)
            val wr = RealVector.sub (wVec, 2 * pi)
            val wi = RealVector.sub (wVec, 2 * pi + 1)
          in
            if not (Real.== (wr, 0.0)) orelse not (Real.== (wi, 0.0)) then
              (Array.update (ur, i, wr); Array.update (ui, i, wi); hPush i)
            else ();
            initU (i + 1)
          end
      val () = initU 0

      val mark = Array.array (n, ~1)
      val curNnzRef = ref (Vector.length ri)

      fun checkFill added =
        let val nxt = !curNnzRef + added
        in
          if nxt > maxF then
            E.fail (E.FillLimitExceeded,
              ("SparseChol.rank1: updated factor nnz " ^ Int.toString nxt
               ^ " exceeds maxFactorNnz " ^ Int.toString maxF))
          else curNnzRef := nxt
        end

      fun sortExtra xs =
        ListSort.sort (fn ((ia, _), (ib, _)) => Int.compare (ia, ib)) xs

      fun mergeInsert (idxList : int list, valList : (real * real) list,
                       extra : (int * (real * real)) list) : int list * (real * real) list =
        case extra of
          [] => (idxList, valList)
        | _ =>
            let
              fun merge ([], [], ex, accI, accV) =
                    let
                      fun appEx ([], ai, av) = (List.rev ai, List.rev av)
                        | appEx ((ei, ev) :: er, ai, av) = appEx (er, ei :: ai, ev :: av)
                    in
                      appEx (ex, accI, accV)
                    end
                | merge (is, vs, [], accI, accV) =
                    (List.revAppend (accI, is), List.revAppend (accV, vs))
                | merge (i :: ir, v :: vr, (ei, ev) :: er, accI, accV) =
                    if i < ei then merge (ir, vr, (ei, ev) :: er, i :: accI, v :: accV)
                    else merge (i :: ir, v :: vr, er, ei :: accI, ev :: accV)
                | merge _ = (idxList, valList)
            in
              merge (idxList, valList, extra, [], [])
            end

      fun processLoop () =
        if !hSize = 0 then ()
        else
          let
            val j = hPop ()
            val ujr = Array.sub (ur, j)
            val uji = Array.sub (ui, j)
            val () = (Array.update (ur, j, 0.0); Array.update (ui, j, 0.0))
          in
            if Real.== (ujr, 0.0) andalso Real.== (uji, 0.0) then processLoop ()
            else
              let
                val idxL = Array.sub (colsIdx, j)
                val valL = Array.sub (colsVal, j)
                val d = case valL of (d0, _) :: _ => d0 | [] => 0.0
                val uMag = hypot (ujr, uji)
                val isUpdate = sigma > 0.0
                val (dNew, cOrGamma, srOrTr, siOrTi) =
                  if isUpdate then
                    let val dn = hypot (d, uMag)
                    in
                      if not (Real.isFinite dn) orelse dn <= 0.0 then
                        E.fail (E.NotPositiveDefinite,
                          ("SparseChol.cholUpdate: non-finite diagonal at step " ^ Int.toString j))
                      else (dn, d / dn, ujr / dn, uji / dn)
                    end
                  else
                    if not (Real.isFinite d) orelse not (Real.isFinite uMag)
                       orelse d <= 0.0 orelse uMag >= d
                    then
                      E.fail (E.NotPositiveDefinite,
                        ("SparseChol.cholDowndate: non-positive diagonal at step " ^ Int.toString j))
                    else
                      let
                        val r = uMag / d
                        val t = (1.0 - r) * (1.0 + r)
                      in
                        if not (Real.isFinite t) orelse t <= 0.0 then
                          E.fail (E.NotPositiveDefinite,
                            ("SparseChol.cholDowndate: non-positive diagonal at step " ^ Int.toString j))
                        else
                          let
                            val gamma = Math.sqrt t
                            val dn = d * gamma
                          in
                            if not (Real.isFinite dn) orelse dn <= 0.0 then
                              E.fail (E.NotPositiveDefinite,
                                ("SparseChol.cholDowndate: non-positive diagonal at step " ^ Int.toString j))
                            else (dn, gamma, ujr / d, uji / d)
                          end
                      end
                val snapLen = !hSize

                val toPush = ref ([] : int list)

                (* Update: L'_ij = c * L_ij + conj(s) * u_i, u'_i = c * u_i - s * L_ij
                   Downdate (Chambers mixed stable):
                     L'_ij = (L_ij - conj(tau) * u_i) / gamma
                     u'_i  = gamma * u_i - tau * L'_ij *)
                fun updCol ([], [], accV) = List.rev accV
                  | updCol (i :: ir, (lr, li) :: vr, accV) =
                      let
                        val uir = Array.sub (ur, i)
                        val uii = Array.sub (ui, i)
                        val (lnR, lnI, unR, unI) =
                          if isUpdate then
                            (cOrGamma * lr + (srOrTr * uir + siOrTi * uii),
                             cOrGamma * li + (srOrTr * uii - siOrTi * uir),
                             cOrGamma * uir - (srOrTr * lr - siOrTi * li),
                             cOrGamma * uii - (srOrTr * li + siOrTi * lr))
                          else
                            let
                              val lnR0 = (lr - (srOrTr * uir + siOrTi * uii)) / cOrGamma
                              val lnI0 = (li - (srOrTr * uii - siOrTi * uir)) / cOrGamma
                              val unR0 = cOrGamma * uir - (srOrTr * lnR0 - siOrTi * lnI0)
                              val unI0 = cOrGamma * uii - (srOrTr * lnI0 + siOrTi * lnR0)
                            in
                              (lnR0, lnI0, unR0, unI0)
                            end
                      in
                        if not (Real.isFinite lnR andalso Real.isFinite lnI
                                andalso Real.isFinite unR andalso Real.isFinite unI) then
                          E.fail (E.NotPositiveDefinite,
                            ("SparseChol.rank1: numerical breakdown at step " ^ Int.toString j))
                        else ();
                        Array.update (mark, i, j);
                        Array.update (ur, i, unR);
                        Array.update (ui, i, unI);
                        if not (Real.== (unR, 0.0)) orelse not (Real.== (unI, 0.0)) then
                          toPush := i :: !toPush
                        else ();
                        updCol (ir, vr, (lnR, lnI) :: accV)
                      end
                  | updCol _ = []

                val newOffVals =
                  case (idxL, valL) of
                    (_ :: ir, _ :: vr) => updCol (ir, vr, [])
                  | _ => []

                fun scanExtra (q, exAcc) =
                  if q >= snapLen then exAcc
                  else
                    let val i = Array.sub (heap, q)
                    in
                      if Array.sub (mark, i) = j then scanExtra (q + 1, exAcc)
                      else
                        let
                          val uir = Array.sub (ur, i)
                          val uii = Array.sub (ui, i)
                        in
                          if Real.== (uir, 0.0) andalso Real.== (uii, 0.0) then
                            scanExtra (q + 1, exAcc)
                          else
                            let
                              val (lnR, lnI, unR, unI) =
                                if isUpdate then
                                  (srOrTr * uir + siOrTi * uii,
                                   srOrTr * uii - siOrTi * uir,
                                   cOrGamma * uir,
                                   cOrGamma * uii)
                                else
                                  (~ (srOrTr * uir + siOrTi * uii) / cOrGamma,
                                   ~ (srOrTr * uii - siOrTi * uir) / cOrGamma,
                                   uir / cOrGamma,
                                   uii / cOrGamma)
                            in
                              if not (Real.isFinite lnR andalso Real.isFinite lnI
                                      andalso Real.isFinite unR andalso Real.isFinite unI) then
                                E.fail (E.NotPositiveDefinite,
                                  ("SparseChol.rank1: numerical breakdown at step " ^ Int.toString j))
                              else ();
                              Array.update (ur, i, unR);
                              Array.update (ui, i, unI);
                              scanExtra (q + 1, (i, (lnR, lnI)) :: exAcc)
                            end
                        end
                    end
                val extra = sortExtra (scanExtra (0, []))
                val () = List.app hPush (!toPush)
                val nExtra = List.length extra
                val () = if nExtra > 0 then checkFill nExtra else ()
                val (offI, offV) =
                  case idxL of
                    _ :: ir => mergeInsert (ir, newOffVals, extra)
                  | [] => ([], [])
              in
                Array.update (colsIdx, j, j :: offI);
                Array.update (colsVal, j, (dNew, 0.0) :: offV);
                processLoop ()
              end
          end
      val () = processLoop ()

      val newNnz = !curNnzRef
      val newCp = Array.array (n + 1, 0)
      val newRi = Array.array (newNnz, 0)
      val newLv = RealArray.array (2 * newNnz, 0.0)
      val logdetRef = ref 0.0
      fun pack (j, pos) =
        if j >= n then Array.update (newCp, n, pos)
        else
          let
            val () = Array.update (newCp, j, pos)
            val idxs = Array.sub (colsIdx, j)
            val vals = Array.sub (colsVal, j)
            val () =
              case vals of
                (d, _) :: _ => logdetRef := !logdetRef + 2.0 * Math.ln d
              | [] => ()
            fun wr ([], [], p) = p
              | wr (i :: ir, (vr, vi) :: vrest, p) =
                  (Array.update (newRi, p, i);
                   RealArray.update (newLv, 2 * p, vr);
                   RealArray.update (newLv, 2 * p + 1, vi);
                   wr (ir, vrest, p + 1))
              | wr _ = pos
            val nxt = wr (idxs, vals, pos)
          in
            pack (j + 1, nxt)
          end
      val () = pack (0, 0)
    in
      {
        sym = sym,
        store = FCpxSimp {colPtr = Array.vector newCp, rowIdx = Array.vector newRi, values = RealArray.vector newLv},
        nnz = newNnz,
        logdetVal = !logdetRef,
        origMat = #origMat fac,
        rank1History = (sigma, wVec) :: #rank1History fac
      }
    end

  fun modifyRank1 (who : string, sigma : real) (fac : 'a factor, w : 'a T.t) : 'a factor =
    let
      val sym = #sym fac
      val dt = #dtype sym
      val n = #n sym
      val () = checkSameDtype (dt, T.dtype w, who)
      val () =
        if T.rank w <> 1 orelse T.dim (w, 0) <> n then
          E.fail (E.DimensionMismatch,
            (who ^ ": expected 1-D vector of length " ^ Int.toString n))
        else ()
    in
      case #kind sym of
        KReal =>
          let val wv = tensorToRealVec1D w
          in if n = 0 then fac else rank1Real (sigma, fac, wv) end
      | KComplex =>
          let val wv = tensorToCpxVec1D w
          in if n = 0 then fac else rank1Cpx (sigma, fac, wv) end
    end

  fun cholUpdate (fac : 'a factor, w : 'a T.t) : 'a factor =
    modifyRank1 ("SparseChol.cholUpdate", 1.0) (fac, w)

  fun cholDowndate (fac : 'a factor, w : 'a T.t) : 'a factor =
    modifyRank1 ("SparseChol.cholDowndate", ~1.0) (fac, w)
end
