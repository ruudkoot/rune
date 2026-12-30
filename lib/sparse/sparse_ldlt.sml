(* Sparse symmetric and Hermitian indefinite LDL^T / LDL^H factorization
   (`P A P^H = L D L^H`) with Davis 1x1 and Sparse Bunch-Kaufman / Duff-Reid
   1x1 and 2x2 pivoting, exact Sylvester inertia, overflow-safe `slogdet`,
   symbolic/numeric split, and optional iterative refinement.

   Implements: SPARSE_LDLT *)
structure SparseLdlt :> SPARSE_LDLT =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure L = SparseLimits
  structure M = SparseMat
  structure O = SparseOrder
  structure S = SparseStorage

  datatype mode =
      LdltSimple
    | LdltIndefinite

  type inertia = {
    pos : int,
    zero : int,
    neg : int
  }

  type options = {
    mode : mode,
    ordering : O.ordering,
    pivTol : real,
    refineSteps : int,
    limits : L.t
  }

  val bkAlpha : real = (1.0 + Math.sqrt 17.0) / 8.0

  val defaultOptions : options = {
    mode = LdltIndefinite,
    ordering = O.Amd,
    pivTol = bkAlpha,
    refineSteps = 0,
    limits = L.default
  }

  datatype scalar_kind =
      KF64
    | KF32
    | KC128
    | KC64

  datatype row_entry =
      R1 of int * real * real
    | R2 of int * real * real * real * real

  type 'a symbolic = {
    dtype : 'a D.dtype,
    kind : scalar_kind,
    opts : options,
    n : int,
    origRowPtr : int vector,
    origColIdx : int vector,
    perm0 : int vector,
    invPerm0 : int vector,
    parent : int vector,
    lColPtr : int vector,
    lRowIdx : int vector,
    nnzSimple : int
  }

  type 'a factor = {
    dtype : 'a D.dtype,
    kind : scalar_kind,
    opts : options,
    n : int,
    origRowPtr : int vector,
    origColIdx : int vector,
    origVals : RealVector.vector,
    perm0 : int vector,
    invPerm0 : int vector,
    perm : int vector,
    invPerm : int vector,
    lColPtr : int vector,
    lRowIdx : int vector,
    lValRe : RealVector.vector,
    lValIm : RealVector.vector,
    pivotSize : int vector,
    dDiag : RealVector.vector,
    dSubRe : RealVector.vector,
    dSubIm : RealVector.vector,
    nnzFac : int,
    inertiaVal : inertia,
    signVal : real,
    logabsdetVal : real
  }

  (* ---- Small Helpers & Validation ---- *)

  fun classifyDtype (dt : 'a D.dtype) : scalar_kind =
    case D.id dt of
      D.F64 => KF64
    | D.F32 => KF32
    | D.C128 => KC128
    | D.C64 => KC64
    | _ =>
        E.fail (E.InvalidDtype,
          ("SparseLdlt supports F64, F32, C128, and C64; got " ^ D.name dt))

  fun isComplexKind (k : scalar_kind) : bool =
    case k of
      KC128 => true
    | KC64 => true
    | _ => false

  fun validateOptions (opts : options) : unit =
    let
      val tol = #pivTol opts
      val refSteps = #refineSteps opts
      val lim = #limits opts
    in
      if not (Real.isFinite tol) orelse tol < 0.0 orelse tol > 1.0 then
        E.fail (E.InvalidOption,
          ("SparseLdlt: pivTol must be finite in [0.0, 1.0], got " ^ Real.toString tol))
      else if refSteps < 0 then
        E.fail (E.InvalidOption,
          ("SparseLdlt: refineSteps must be >= 0, got " ^ Int.toString refSteps))
      else L.validate lim
    end

  fun extractValsAndCheckFinite (k : scalar_kind, csr : 'a M.t) : RealVector.vector * real =
    let
      val nnz = M.nnz csr
    in
      if nnz = 0 then (RealVector.fromList [], 0.0)
      else
        let
          val dt = M.dtype csr
          val rv =
            case k of
              KF64 =>
                T.toRealVector (T.cast D.f64 (T.fromVector dt ([nnz], M.values csr)))
            | KF32 =>
                T.toRealVector (T.cast D.f64 (T.fromVector dt ([nnz], M.values csr)))
            | KC128 =>
                S.unwrapC128Store D.c128
                  (S.fromTensorFlat (T.cast D.c128 (T.fromVector dt ([nnz], M.values csr))))
            | KC64 =>
                S.unwrapC128Store D.c128
                  (S.fromTensorFlat (T.cast D.c128 (T.fromVector dt ([nnz], M.values csr))))
          val len = RealVector.length rv
        in
          if isComplexKind k then
            let
              fun scan (i, mx) =
                if i >= nnz then mx
                else
                  let
                    val re = RealVector.sub (rv, 2 * i)
                    val im = RealVector.sub (rv, 2 * i + 1)
                  in
                    if not (Real.isFinite re andalso Real.isFinite im) then
                      E.fail (E.NonFiniteInput, "non-finite value (NaN or Inf) in sparse matrix")
                    else
                      let val a = S.hypot (re, im)
                      in scan (i + 1, if a > mx then a else mx) end
                  end
            in
              (rv, scan (0, 0.0))
            end
          else
            let
              fun scan (i, mx) =
                if i >= len then mx
                else
                  let val v = RealVector.sub (rv, i)
                  in
                    if not (Real.isFinite v) then
                      E.fail (E.NonFiniteInput, "non-finite value (NaN or Inf) in sparse matrix")
                    else
                      let val a = Real.abs v
                      in scan (i + 1, if a > mx then a else mx) end
                  end
            in
              (rv, scan (0, 0.0))
            end
        end
    end

  fun checkSymmetry (k : scalar_kind, csr : 'a M.t, maxAbs : real) : unit =
    let
      val baseTol =
        case k of
          KF64 => 1.0e~12
        | KC128 => 1.0e~12
        | KF32 => 1.0e~6
        | KC64 => 1.0e~6
      val tol = baseTol * maxAbs
    in
      if isComplexKind k then
        if M.isHermitian {tol = tol} csr then ()
        else E.fail (E.NotHermitian, "SparseLdlt: complex matrix is not Hermitian")
      else
        if M.isSymmetric {tol = tol} csr then ()
        else E.fail (E.NotSymmetric, "SparseLdlt: real matrix is not symmetric")
    end

  fun validateAndPrepare (a : 'a M.t)
      : scalar_kind * int * 'a M.t * int vector * int vector * RealVector.vector =
    let
      val dt = M.dtype a
      val k = classifyDtype dt
      val nrows = M.rows a
      val ncols = M.cols a
      val () =
        if nrows <> ncols then
          E.fail (E.NotSquare,
            ("SparseLdlt: requires square matrix, got "
             ^ Int.toString nrows ^ " x " ^ Int.toString ncols))
        else ()
      val csr = M.toCsr a
      val (vals, maxAbs) = extractValsAndCheckFinite (k, csr)
      val () = checkSymmetry (k, csr, maxAbs)
    in
      (k, nrows, csr, M.rowPtr csr, M.colIdx csr, vals)
    end

  fun sameIntVector (a : int vector, b : int vector) : bool =
    let
      val na = Vector.length a
    in
      if na <> Vector.length b then false
      else
        let
          fun loop i =
            if i >= na then true
            else Vector.sub (a, i) = Vector.sub (b, i) andalso loop (i + 1)
        in
          loop 0
        end
    end

  fun sortTriplesAsc (arr : (int * real * real) array, lo : int, hi : int) : unit =
    if hi - lo > 1 then
      ArraySort.sortSlice (fn ((rl, _, _), (rr, _, _)) => Int.compare (rl, rr)) (arr, lo, hi - lo)
    else ()

  fun sortIntsAsc (arr : int array, lo : int, hi : int) : unit =
    if hi - lo > 1 then
      ArraySort.sortSlice Int.compare (arr, lo, hi - lo)
    else ()

  (* Build symmetrized permuted pattern (full CSR bool matrix) for etree/colCounts. *)
  fun buildSymPermutedBool (n : int, rp : int vector, ci : int vector, invPerm : int vector) : M.bool_t =
    if n = 0 then M.empty D.bool (0, 0)
    else
      let
        val nnz = Vector.length ci
        val counts = Array.array (n, 0)
        fun countEdges r =
          if r >= n then ()
          else
            let
              val u = Vector.sub (invPerm, r)
              val s = Vector.sub (rp, r)
              val e = Vector.sub (rp, r + 1)
              fun step k =
                if k >= e then ()
                else
                  let
                    val c = Vector.sub (ci, k)
                    val w = Vector.sub (invPerm, c)
                  in
                    Array.update (counts, u, Array.sub (counts, u) + 1);
                    if u <> w then Array.update (counts, w, Array.sub (counts, w) + 1) else ();
                    step (k + 1)
                  end
            in
              step s;
              countEdges (r + 1)
            end
        val () = countEdges 0
        val tmpPtr = Array.array (n + 1, 0)
        fun pref (i, acc) =
          if i >= n then Array.update (tmpPtr, n, acc)
          else (Array.update (tmpPtr, i, acc); pref (i + 1, acc + Array.sub (counts, i)))
        val () = pref (0, 0)
        val totalRaw = Array.sub (tmpPtr, n)
        val cursor = Array.tabulate (n, fn i => Array.sub (tmpPtr, i))
        val tmpIdx = Array.array (totalRaw, 0)
        fun scatter r =
          if r >= n then ()
          else
            let
              val u = Vector.sub (invPerm, r)
              val s = Vector.sub (rp, r)
              val e = Vector.sub (rp, r + 1)
              fun step k =
                if k >= e then ()
                else
                  let
                    val w = Vector.sub (invPerm, Vector.sub (ci, k))
                    val pu = Array.sub (cursor, u)
                  in
                    Array.update (tmpIdx, pu, w);
                    Array.update (cursor, u, pu + 1);
                    if u <> w then
                      let val pw = Array.sub (cursor, w)
                      in
                        Array.update (tmpIdx, pw, u);
                        Array.update (cursor, w, pw + 1)
                      end
                    else ();
                    step (k + 1)
                  end
            in
              step s;
              scatter (r + 1)
            end
        val () = scatter 0
        val newRp = Array.array (n + 1, 0)
        fun dedupCount (i, acc) =
          if i >= n then Array.update (newRp, n, acc)
          else
            let
              val () = Array.update (newRp, i, acc)
              val s = Array.sub (tmpPtr, i)
              val e = Array.sub (tmpPtr, i + 1)
              val () = sortIntsAsc (tmpIdx, s, e)
              fun uniq (p, prev, cnt) =
                if p >= e then cnt
                else
                  let val v = Array.sub (tmpIdx, p)
                  in
                    if v = prev then uniq (p + 1, prev, cnt)
                    else uniq (p + 1, v, cnt + 1)
                  end
              val c = if s >= e then 0 else uniq (s, ~1, 0)
            in
              dedupCount (i + 1, acc + c)
            end
        val () = dedupCount (0, 0)
        val newNnz = Array.sub (newRp, n)
        val newCi = Array.array (newNnz, 0)
        fun dedupFill i =
          if i >= n then ()
          else
            let
              val s = Array.sub (tmpPtr, i)
              val e = Array.sub (tmpPtr, i + 1)
              val dst0 = Array.sub (newRp, i)
              fun copyU (p, prev, dst) =
                if p >= e then ()
                else
                  let val v = Array.sub (tmpIdx, p)
                  in
                    if v = prev then copyU (p + 1, prev, dst)
                    else (Array.update (newCi, dst, v); copyU (p + 1, v, dst + 1))
                  end
            in
              copyU (s, ~1, dst0);
              dedupFill (i + 1)
            end
        val () = dedupFill 0
        val _ = nnz
      in
        M.fromCsr D.bool {
          rows = n,
          cols = n,
          rowPtr = Array.vector newRp,
          colIdx = Array.vector newCi,
          values = Vector.tabulate (newNnz, fn _ => true)
        }
      end

  (* Build symmetrized permuted upper-triangle CSC (rows i <= k in column k)
     for P0 A P0^T = 0.5 * (B + B^H). *)
  fun buildUpperSymPermutedCsc (
        isC : bool, n : int, rp : int vector, ci : int vector,
        vals : RealVector.vector, invPerm : int vector
      ) : int vector * int vector * RealVector.vector * RealVector.vector =
    if n = 0 then
      (Vector.fromList [0], Vector.fromList [], RealVector.fromList [], RealVector.fromList [])
    else
      let
        val counts = Array.array (n, 0)
        fun countCol r =
          if r >= n then ()
          else
            let
              val u = Vector.sub (invPerm, r)
              val s = Vector.sub (rp, r)
              val e = Vector.sub (rp, r + 1)
              fun step k =
                if k >= e then ()
                else
                  let
                    val w = Vector.sub (invPerm, Vector.sub (ci, k))
                    val col = if u <= w then w else u
                  in
                    Array.update (counts, col, Array.sub (counts, col) + 1);
                    step (k + 1)
                  end
            in
              step s;
              countCol (r + 1)
            end
        val () = countCol 0
        val tmpPtr = Array.array (n + 1, 0)
        fun pref (j, acc) =
          if j >= n then Array.update (tmpPtr, n, acc)
          else (Array.update (tmpPtr, j, acc); pref (j + 1, acc + Array.sub (counts, j)))
        val () = pref (0, 0)
        val rawNnz = Array.sub (tmpPtr, n)
        val cursor = Array.tabulate (n, fn j => Array.sub (tmpPtr, j))
        val tmpEntries = Array.array (rawNnz, (0, 0.0, 0.0))
        fun scatter r =
          if r >= n then ()
          else
            let
              val u = Vector.sub (invPerm, r)
              val s = Vector.sub (rp, r)
              val e = Vector.sub (rp, r + 1)
              fun step k =
                if k >= e then ()
                else
                  let
                    val w = Vector.sub (invPerm, Vector.sub (ci, k))
                    val (vre, vim) =
                      if isC then (RealVector.sub (vals, 2 * k), RealVector.sub (vals, 2 * k + 1))
                      else (RealVector.sub (vals, k), 0.0)
                  in
                    if u = w then
                      let val p = Array.sub (cursor, u)
                      in
                        Array.update (tmpEntries, p, (u, vre, 0.0));
                        Array.update (cursor, u, p + 1)
                      end
                    else if u < w then
                      let val p = Array.sub (cursor, w)
                      in
                        Array.update (tmpEntries, p, (u, 0.5 * vre, 0.5 * vim));
                        Array.update (cursor, w, p + 1)
                      end
                    else
                      let val p = Array.sub (cursor, u)
                      in
                        Array.update (tmpEntries, p, (w, 0.5 * vre, ~0.5 * vim));
                        Array.update (cursor, u, p + 1)
                      end;
                    step (k + 1)
                  end
            in
              step s;
              scatter (r + 1)
            end
        val () = scatter 0

        val outCp = Array.array (n + 1, 0)
        fun countDedup (j, acc) =
          if j >= n then Array.update (outCp, n, acc)
          else
            let
              val () = Array.update (outCp, j, acc)
              val s = Array.sub (tmpPtr, j)
              val e = Array.sub (tmpPtr, j + 1)
              val () = sortTriplesAsc (tmpEntries, s, e)
              fun uniq (p, prev, cnt) =
                if p >= e then cnt
                else
                  let val (row, _, _) = Array.sub (tmpEntries, p)
                  in
                    if row = prev then uniq (p + 1, prev, cnt)
                    else uniq (p + 1, row, cnt + 1)
                  end
              val c = if s >= e then 0 else uniq (s, ~1, 0)
            in
              countDedup (j + 1, acc + c)
            end
        val () = countDedup (0, 0)
        val outNnz = Array.sub (outCp, n)
        val outRi = Array.array (outNnz, 0)
        val outRe = RealArray.array (outNnz, 0.0)
        val outIm = RealArray.array (if isC then outNnz else 0, 0.0)
        fun fillDedup j =
          if j >= n then ()
          else
            let
              val s = Array.sub (tmpPtr, j)
              val e = Array.sub (tmpPtr, j + 1)
              val dst0 = Array.sub (outCp, j)
              fun merge (p, prev, dst) =
                if p >= e then ()
                else
                  let
                    val (row, re, im) = Array.sub (tmpEntries, p)
                  in
                    if row = prev then
                      let val dPrev = dst - 1
                      in
                        RealArray.update (outRe, dPrev, RealArray.sub (outRe, dPrev) + re);
                        if isC then RealArray.update (outIm, dPrev, RealArray.sub (outIm, dPrev) + im) else ();
                        merge (p + 1, prev, dst)
                      end
                    else
                      (Array.update (outRi, dst, row);
                       RealArray.update (outRe, dst, re);
                       if isC then RealArray.update (outIm, dst, im) else ();
                       merge (p + 1, row, dst + 1))
                  end
            in
              merge (s, ~1, dst0);
              fillDedup (j + 1)
            end
        val () = fillDedup 0
      in
        (Array.vector outCp, Array.vector outRi, RealArray.vector outRe, RealArray.vector outIm)
      end

  (* Expand upper-triangle CSC (sorted rows <= col) into full Hermitian CSC
     (sorted rows 0..n-1 per column). *)
  fun expandUpperToFullCsc (
        isC : bool, n : int,
        uCp : int vector, uRi : int vector, uRe : RealVector.vector, uIm : RealVector.vector
      ) : int vector * int vector * RealVector.vector * RealVector.vector =
    if n = 0 then
      (Vector.fromList [0], Vector.fromList [], RealVector.fromList [], RealVector.fromList [])
    else
      let
        val lowCounts = Array.array (n, 0)
        fun countLow j =
          if j >= n then ()
          else
            let
              val s = Vector.sub (uCp, j)
              val e = Vector.sub (uCp, j + 1)
              fun step k =
                if k >= e then ()
                else
                  let val i = Vector.sub (uRi, k)
                  in
                    if i < j then Array.update (lowCounts, i, Array.sub (lowCounts, i) + 1) else ();
                    step (k + 1)
                  end
            in
              step s;
              countLow (j + 1)
            end
        val () = countLow 0

        val fCp = Array.array (n + 1, 0)
        fun pref (j, acc) =
          if j >= n then Array.update (fCp, n, acc)
          else
            let
              val () = Array.update (fCp, j, acc)
              val upLen = Vector.sub (uCp, j + 1) - Vector.sub (uCp, j)
              val lowLen = Array.sub (lowCounts, j)
            in
              pref (j + 1, acc + upLen + lowLen)
            end
        val () = pref (0, 0)
        val fNnz = Array.sub (fCp, n)
        val fRi = Array.array (fNnz, 0)
        val fRe = RealArray.array (fNnz, 0.0)
        val fIm = RealArray.array (if isC then fNnz else 0, 0.0)
        val lowCursor = Array.tabulate (n, fn j =>
          Array.sub (fCp, j) + (Vector.sub (uCp, j + 1) - Vector.sub (uCp, j)))

        fun fill j =
          if j >= n then ()
          else
            let
              val us = Vector.sub (uCp, j)
              val ue = Vector.sub (uCp, j + 1)
              val fStart = Array.sub (fCp, j)
              fun step (k, dst) =
                if k >= ue then ()
                else
                  let
                    val i = Vector.sub (uRi, k)
                    val re = RealVector.sub (uRe, k)
                    val im = if isC then RealVector.sub (uIm, k) else 0.0
                  in
                    Array.update (fRi, dst, i);
                    RealArray.update (fRe, dst, re);
                    if isC then RealArray.update (fIm, dst, im) else ();
                    if i < j then
                      let val ld = Array.sub (lowCursor, i)
                      in
                        Array.update (fRi, ld, j);
                        RealArray.update (fRe, ld, re);
                        if isC then RealArray.update (fIm, ld, ~im) else ();
                        Array.update (lowCursor, i, ld + 1)
                      end
                    else ();
                    step (k + 1, dst + 1)
                  end
            in
              step (us, fStart);
              fill (j + 1)
            end
        val () = fill 0
      in
        (Array.vector fCp, Array.vector fRi, RealArray.vector fRe, RealArray.vector fIm)
      end

  (* ---- Symbolic Analysis ---- *)

  fun buildSimpleSymbolicL (n : int, papBool : M.bool_t, parent : int vector, colCounts : int vector,
                            maxFactorNnz : int) : int vector * int vector * int =
    if n = 0 then (Vector.fromList [0], Vector.fromList [], 0)
    else
      let
        val nnzInf = Vector.foldl (fn (c, acc) => IntInf.+ (acc, IntInf.fromInt c)) (IntInf.fromInt 0) colCounts
        val maxF = IntInf.fromInt maxFactorNnz
        val nnzL =
          if IntInf.> (nnzInf, maxF) then
            E.fail (E.FillLimitExceeded,
              ("SparseLdlt: estimated factor nnz " ^ IntInf.toString nnzInf
               ^ " exceeds maxFactorNnz " ^ IntInf.toString maxF))
          else IntInf.toInt nnzInf
        val strictNnz = nnzL - n
        val lCp = Array.array (n + 1, 0)
        fun pref (j, acc) =
          if j >= n then Array.update (lCp, n, acc)
          else
            let
              val () = Array.update (lCp, j, acc)
              val cnt = Int.max (0, Vector.sub (colCounts, j) - 1)
            in
              pref (j + 1, acc + cnt)
            end
        val () = pref (0, 0)
        val actualStrict = Array.sub (lCp, n)
        val lRi = Array.array (actualStrict, 0)
        val cursor = Array.tabulate (n, fn j => Array.sub (lCp, j))
        val flag = Array.array (n, ~1)
        val rp = M.rowPtr papBool
        val ci = M.colIdx papBool
        fun stepK k =
          if k >= n then ()
          else
            let
              val () = Array.update (flag, k, k)
              val s = Vector.sub (rp, k)
              val e = Vector.sub (rp, k + 1)
              fun walkFrom p =
                if p >= e then ()
                else
                  let
                    val row = Vector.sub (ci, p)
                    fun up c =
                      if c = ~1 orelse c >= k orelse Array.sub (flag, c) = k then ()
                      else
                        let val pos = Array.sub (cursor, c)
                        in
                          Array.update (flag, c, k);
                          if pos < Array.sub (lCp, c + 1) then
                            (Array.update (lRi, pos, k);
                             Array.update (cursor, c, pos + 1))
                          else ();
                          up (Vector.sub (parent, c))
                        end
                  in
                    if row < k then up row else ();
                    walkFrom (p + 1)
                  end
            in
              walkFrom s;
              stepK (k + 1)
            end
        val () = stepK 0
      in
        (Array.vector lCp, Array.vector lRi, n + actualStrict)
      end

  fun analyze (opts : options) (a : 'a M.t) : 'a symbolic =
    let
      val () = validateOptions opts
      val lim = #limits opts
      val () =
        if M.rows a > #maxDim lim orelse M.cols a > #maxDim lim then
          E.fail (E.LimitExceeded,
            ("SparseLdlt.analyze: dimension (" ^ Int.toString (M.rows a) ^ " x "
             ^ Int.toString (M.cols a) ^ ") exceeds maxDim " ^ Int.toString (#maxDim lim)))
        else if M.nnz a > #maxNnz lim then
          E.fail (E.LimitExceeded,
            ("SparseLdlt.analyze: nnz " ^ Int.toString (M.nnz a)
             ^ " exceeds maxNnz " ^ Int.toString (#maxNnz lim)))
        else ()
      val (k, n, csr, origRp, origCi, _) = validateAndPrepare a
      val dt = M.dtype a
    in
      if n = 0 then
        {
          dtype = dt,
          kind = k,
          opts = opts,
          n = 0,
          origRowPtr = origRp,
          origColIdx = origCi,
          perm0 = Vector.fromList [],
          invPerm0 = Vector.fromList [],
          parent = Vector.fromList [],
          lColPtr = Vector.fromList [0],
          lRowIdx = Vector.fromList [],
          nnzSimple = 0
        }
      else
        let
          val perm0 = O.computeOrder (#ordering opts) csr
          val invPerm0 = O.invertPerm perm0
          val papBool = buildSymPermutedBool (n, origRp, origCi, invPerm0)
          val parent = O.etree {ata = false} papBool
          val post = O.postorder parent
          val cc = O.colCounts {ata = false} (papBool, parent, post)
          val nnzEstInf = Vector.foldl (fn (c, acc) => IntInf.+ (acc, IntInf.fromInt c)) (IntInf.fromInt 0) cc
          val maxF = IntInf.fromInt (#maxFactorNnz (#limits opts))
          val () =
            if IntInf.> (nnzEstInf, maxF) then
              E.fail (E.FillLimitExceeded,
                ("SparseLdlt: symbolic factor nnz " ^ IntInf.toString nnzEstInf
                 ^ " exceeds maxFactorNnz " ^ IntInf.toString maxF))
            else ()
          val (lCp, lRi, nnzSimple) =
            case #mode opts of
              LdltSimple =>
                buildSimpleSymbolicL (n, papBool, parent, cc, #maxFactorNnz (#limits opts))
            | LdltIndefinite =>
                (Vector.fromList [], Vector.fromList [],
                 if IntInf.<= (nnzEstInf, IntInf.fromInt (Option.getOpt (Int.maxInt, 1073741823)))
                 then IntInf.toInt nnzEstInf else #maxFactorNnz (#limits opts))
        in
          {
            dtype = dt,
            kind = k,
            opts = opts,
            n = n,
            origRowPtr = origRp,
            origColIdx = origCi,
            perm0 = perm0,
            invPerm0 = invPerm0,
            parent = parent,
            lColPtr = lCp,
            lRowIdx = lRi,
            nnzSimple = nnzSimple
          }
        end
    end

  (* ---- Numeric Kernel A: Davis 1x1 Simplicial LDL^H (`LdltSimple`) ---- *)

  fun factorSimpleNumeric (
        isC : bool,
        n : int,
        parent : int vector,
        lCp : int vector,
        lRi : int vector,
        uCp : int vector,
        uRi : int vector,
        uRe : RealVector.vector,
        uIm : RealVector.vector
      ) : RealVector.vector * RealVector.vector * RealVector.vector =
    if n = 0 then
      (RealVector.fromList [], RealVector.fromList [], RealVector.fromList [])
    else
      let
        val strictNnz = Vector.length lRi
        val lRe = RealArray.array (strictNnz, 0.0)
        val lIm = RealArray.array (if isC then strictNnz else 0, 0.0)
        val dDiag = RealArray.array (n, 0.0)
        val lCursor = Array.tabulate (n, fn j => Vector.sub (lCp, j))
        val flag = Array.array (n, ~1)
        val yRe = RealArray.array (n, 0.0)
        val yIm = RealArray.array (if isC then n else 0, 0.0)
        val pattern = Array.array (n, 0)
        val stk = Array.array (n, 0)

        fun stepK k =
          if k >= n then ()
          else
            let
              val () = Array.update (flag, k, k)
              val () = RealArray.update (yRe, k, 0.0)
              val () = if isC then RealArray.update (yIm, k, 0.0) else ()
              val s = Vector.sub (uCp, k)
              val e = Vector.sub (uCp, k + 1)

              fun scatterUpper (p, top) =
                if p >= e then top
                else
                  let
                    val i = Vector.sub (uRi, p)
                    val vre = RealVector.sub (uRe, p)
                    val vim = if isC then RealVector.sub (uIm, p) else 0.0
                  in
                    RealArray.update (yRe, i, RealArray.sub (yRe, i) + vre);
                    if isC andalso i < k then RealArray.update (yIm, i, RealArray.sub (yIm, i) + vim) else ();
                    if i < k then
                      let
                        fun walkUp (c, sp) =
                          if c = ~1 orelse c >= k orelse Array.sub (flag, c) = k then sp
                          else
                            (Array.update (stk, sp, c);
                             Array.update (flag, c, k);
                             walkUp (Vector.sub (parent, c), sp + 1))
                        val spEnd = walkUp (i, 0)
                        fun popStk (sp, curTop) =
                          if sp <= 0 then curTop
                          else
                            let
                              val c = Array.sub (stk, sp - 1)
                              val nt = curTop - 1
                            in
                              Array.update (pattern, nt, c);
                              popStk (sp - 1, nt)
                            end
                      in
                        scatterUpper (p + 1, popStk (spEnd, top))
                      end
                    else
                      scatterUpper (p + 1, top)
                  end

              val top = scatterUpper (s, n)

              fun solveLower p =
                if p >= n then ()
                else
                  let
                    val i = Array.sub (pattern, p)
                    val yr = RealArray.sub (yRe, i)
                    val yi = if isC then RealArray.sub (yIm, i) else 0.0
                    val () = RealArray.update (yRe, i, 0.0)
                    val () = if isC then RealArray.update (yIm, i, 0.0) else ()
                    val di = RealArray.sub (dDiag, i)
                    val lkr = yr / di
                    val lki = if isC then ~yi / di else 0.0
                    val cStart = Vector.sub (lCp, i)
                    val cEnd = Array.sub (lCursor, i)
                    fun updCols q =
                      if q >= cEnd then ()
                      else
                        let
                          val r = Vector.sub (lRi, q)
                          val lr = RealArray.sub (lRe, q)
                        in
                          if isC then
                            let val li = RealArray.sub (lIm, q)
                            in
                              RealArray.update (yRe, r, RealArray.sub (yRe, r) - (lr * yr - li * yi));
                              RealArray.update (yIm, r, RealArray.sub (yIm, r) - (lr * yi + li * yr))
                            end
                          else
                            RealArray.update (yRe, r, RealArray.sub (yRe, r) - lr * yr);
                          updCols (q + 1)
                        end
                    val () = updCols cStart
                    val () =
                      RealArray.update (yRe, k,
                        RealArray.sub (yRe, k) - (yr * lkr - yi * lki))
                    val () =
                      if cEnd < Vector.sub (lCp, i + 1) then
                        (RealArray.update (lRe, cEnd, lkr);
                         if isC then RealArray.update (lIm, cEnd, lki) else ();
                         Array.update (lCursor, i, cEnd + 1))
                      else ()
                  in
                    solveLower (p + 1)
                  end
              val () = solveLower top
              val dk = RealArray.sub (yRe, k)
              val () = RealArray.update (yRe, k, 0.0)
              val () = if isC then RealArray.update (yIm, k, 0.0) else ()
              val () =
                if not (Real.isFinite dk) orelse Real.== (dk, 0.0) orelse not (Real.isFinite (1.0 / dk)) then
                  E.fail (E.SingularMatrix,
                    ("SparseLdlt: zero or non-finite pivot at step " ^ Int.toString k))
                else ()
            in
              RealArray.update (dDiag, k, dk);
              stepK (k + 1)
            end
        val () = stepK 0
      in
        (RealArray.vector lRe, RealArray.vector lIm, RealArray.vector dDiag)
      end

  (* ---- Numeric Kernel B: Sparse Bunch-Kaufman 1x1 & 2x2 (`LdltIndefinite`) ---- *)

  fun factorIndefiniteNumeric (
        isC : bool,
        n : int,
        alpha : real,
        maxFactorNnz : int,
        fCp : int vector,
        fRi : int vector,
        fRe : RealVector.vector,
        fIm : RealVector.vector
      ) : {
        order : int vector,
        lColPtr : int vector,
        lRowIdx : int vector,
        lValRe : RealVector.vector,
        lValIm : RealVector.vector,
        pivotSize : int vector,
        dDiag : RealVector.vector,
        dSubRe : RealVector.vector,
        dSubIm : RealVector.vector,
        nnzFac : int
      } =
    if n = 0 then
      {
        order = Vector.fromList [],
        lColPtr = Vector.fromList [0],
        lRowIdx = Vector.fromList [],
        lValRe = RealVector.fromList [],
        lValIm = RealVector.fromList [],
        pivotSize = Vector.fromList [],
        dDiag = RealVector.fromList [],
        dSubRe = RealVector.fromList [],
        dSubIm = RealVector.fromList [],
        nnzFac = 0
      }
    else
      let
        val elim = Array.array (n, false)
        val orderArr = Array.array (n, 0)
        val pivSizeArr = Array.array (n, 1)
        val dDiagArr = RealArray.array (n, 0.0)
        val dSubReArr = RealArray.array (n, 0.0)
        val dSubImArr = RealArray.array (if isC then n else 0, 0.0)
        val lCols = Array.array (n, ([] : (int * real * real) list))
        val rowCols = Array.array (n, ([] : row_entry list))

        val wMark = Array.array (n, 0)
        val wRe = RealArray.array (n, 0.0)
        val wIm = RealArray.array (if isC then n else 0, 0.0)
        val touched = Array.array (n, 0)
        val stampRef = ref 0

        val tMark = Array.array (n, 0)
        val t0Re = RealArray.array (n, 0.0)
        val t0Im = RealArray.array (if isC then n else 0, 0.0)
        val t1Re = RealArray.array (n, 0.0)
        val t1Im = RealArray.array (if isC then n else 0, 0.0)
        val tTouched = Array.array (n, 0)
        val tStampRef = ref 0

        val nnzAccum = ref (IntInf.fromInt n)
        val maxFInf = IntInf.fromInt maxFactorNnz
        val () =
          if IntInf.> (!nnzAccum, maxFInf) then
            E.fail (E.FillLimitExceeded,
              ("SparseLdlt: factor size " ^ IntInf.toString (!nnzAccum)
               ^ " exceeds maxFactorNnz " ^ IntInf.toString maxFInf))
          else ()

        fun addFillCount delta =
          if delta <= 0 then ()
          else
            let val next = IntInf.+ (!nnzAccum, IntInf.fromInt delta)
            in
              if IntInf.> (next, maxFInf) then
                E.fail (E.FillLimitExceeded,
                  ("SparseLdlt: fill-in " ^ IntInf.toString next
                   ^ " exceeds maxFactorNnz " ^ IntInf.toString maxFInf))
              else nnzAccum := next
            end

        fun magOf (re, im) =
          if isC then S.hypot (re, im) else Real.abs re

        (* Compute active trailing column u over uneliminated rows.
           Returns (diagRe, offEntries, bestR, maxOffMag). *)
        fun computeActiveCol u : real * (int * real * real) list * int * real =
          let
            val st = !stampRef + 1
            val () = stampRef := st
            val cnt = ref 0

            fun touchRow w =
              if Array.sub (wMark, w) = st then ()
              else
                let val c = !cnt
                in
                  Array.update (wMark, w, st);
                  RealArray.update (wRe, w, 0.0);
                  if isC then RealArray.update (wIm, w, 0.0) else ();
                  Array.update (touched, c, w);
                  cnt := c + 1
                end

            (* Scatter B[:, u] for uneliminated rows *)
            val bs = Vector.sub (fCp, u)
            val be = Vector.sub (fCp, u + 1)
            fun scatterB p =
              if p >= be then ()
              else
                let val w = Vector.sub (fRi, p)
                in
                  if not (Array.sub (elim, w)) then
                    (touchRow w;
                     RealArray.update (wRe, w, RealVector.sub (fRe, p));
                     if isC then RealArray.update (wIm, w, RealVector.sub (fIm, p)) else ())
                  else ();
                  scatterB (p + 1)
                end
            val () = scatterB bs

            (* Subtract contributions from previously eliminated steps touching row u *)
            fun subCol1 (j, cRe, cIm) =
              let
                fun loop [] = ()
                  | loop ((w, lr, li) :: rest) =
                      (if not (Array.sub (elim, w)) then
                         (touchRow w;
                          if isC then
                            (RealArray.update (wRe, w, RealArray.sub (wRe, w) - (lr * cRe - li * cIm));
                             RealArray.update (wIm, w, RealArray.sub (wIm, w) - (lr * cIm + li * cRe)))
                          else
                            RealArray.update (wRe, w, RealArray.sub (wRe, w) - lr * cRe))
                       else ();
                       loop rest)
              in
                loop (Array.sub (lCols, j))
              end

            fun applyRowEntries [] = ()
              | applyRowEntries (entry :: rest) =
                  (case entry of
                     R1 (j, lre, lim) =>
                       let
                         val dj = RealArray.sub (dDiagArr, j)
                         val cRe = dj * lre
                         val cIm = if isC then ~ (dj * lim) else 0.0
                       in
                         subCol1 (j, cRe, cIm)
                       end
                   | R2 (j0, l0r, l0i, l1r, l1i) =>
                       let
                         val d00 = RealArray.sub (dDiagArr, j0)
                         val d11 = RealArray.sub (dDiagArr, j0 + 1)
                         val eRe = RealArray.sub (dSubReArr, j0)
                         val eIm = if isC then RealArray.sub (dSubImArr, j0) else 0.0
                         val c0r = d00 * l0r + (eRe * l1r - eIm * l1i)
                         val c0i = if isC then ~ (d00 * l0i) + (~eRe * l1i - eIm * l1r) else 0.0
                         val c1r = (eRe * l0r + eIm * l0i) + d11 * l1r
                         val c1i = if isC then (~eRe * l0i + eIm * l0r) - d11 * l1i else 0.0
                       in
                         subCol1 (j0, c0r, c0i);
                         subCol1 (j0 + 1, c1r, c1i)
                       end;
                   applyRowEntries rest)
            val () = applyRowEntries (Array.sub (rowCols, u))

            val diagU =
              if Array.sub (wMark, u) = st then RealArray.sub (wRe, u) else 0.0
            val () =
              if not (Real.isFinite diagU) then
                E.fail (E.SingularMatrix, "SparseLdlt: non-finite diagonal encountered during elimination")
              else ()
            val nTouched = !cnt
            fun gather (idx, acc, bestR, bestMag) =
              if idx >= nTouched then (acc, bestR, bestMag)
              else
                let
                  val w = Array.sub (touched, idx)
                in
                  if w = u orelse Array.sub (elim, w) then
                    gather (idx + 1, acc, bestR, bestMag)
                  else
                    let
                      val re = RealArray.sub (wRe, w)
                      val im = if isC then RealArray.sub (wIm, w) else 0.0
                    in
                      if not (Real.isFinite re andalso Real.isFinite im) then
                        E.fail (E.SingularMatrix, "SparseLdlt: non-finite off-diagonal encountered during elimination")
                      else if Real.== (re, 0.0) andalso Real.== (im, 0.0) then
                        gather (idx + 1, acc, bestR, bestMag)
                      else
                        let val m = magOf (re, im)
                        in
                          if m > bestMag then
                            gather (idx + 1, (w, re, im) :: acc, w, m)
                          else
                            gather (idx + 1, (w, re, im) :: acc, bestR, bestMag)
                        end
                    end
                end
            val (entries, bestR, maxOff) = gather (0, [], ~1, 0.0)
          in
            (diagU, entries, bestR, maxOff)
          end

        fun emit1x1 (k : int, p : int, diagP : real, entries : (int * real * real) list) : unit =
          let
            val () =
              if not (Real.isFinite diagP) orelse Real.== (diagP, 0.0) orelse not (Real.isFinite (1.0 / diagP)) then
                E.fail (E.SingularMatrix,
                  ("SparseLdlt: zero or non-finite 1x1 pivot at step " ^ Int.toString k))
              else ()
            val () = Array.update (elim, p, true)
            val () = Array.update (rowCols, p, [])
            val () = Array.update (orderArr, k, p)
            val () = Array.update (pivSizeArr, k, 1)
            val () = RealArray.update (dDiagArr, k, diagP)
            fun buildCol ([], acc, cnt) = (acc, cnt)
              | buildCol ((w, re, im) :: rest, acc, cnt) =
                  let
                    val lr = re / diagP
                    val li = if isC then im / diagP else 0.0
                  in
                    if not (Real.isFinite lr andalso Real.isFinite li) then
                      E.fail (E.SingularMatrix,
                        ("SparseLdlt: non-finite multiplier at step " ^ Int.toString k))
                    else if Real.== (lr, 0.0) andalso Real.== (li, 0.0) then
                      buildCol (rest, acc, cnt)
                    else
                      (Array.update (rowCols, w, R1 (k, lr, li) :: Array.sub (rowCols, w));
                       buildCol (rest, (w, lr, li) :: acc, cnt + 1))
                  end
            val (colList, cnt) = buildCol (entries, [], 0)
          in
            addFillCount cnt;
            Array.update (lCols, k, colList)
          end

        fun emit2x2 (
              k : int,
              u : int, diagU : real, entriesU : (int * real * real) list,
              r : int, diagR : real, entriesR : (int * real * real) list
            ) : unit =
          let
            fun findEdge [] = (0.0, 0.0)
              | findEdge ((w, re, im) :: rest) =
                  if w = r then (re, im) else findEdge rest
            val (eRe, eIm) = findEdge entriesU
            val s = Real.max (Real.abs diagU, Real.max (Real.abs diagR, magOf (eRe, eIm)))
            val () =
              if not (Real.isFinite s) orelse Real.== (s, 0.0) orelse not (Real.isFinite (1.0 / s)) then
                E.fail (E.SingularMatrix,
                  ("SparseLdlt: singular 2x2 pivot at step " ^ Int.toString k))
              else ()
            val td00 = diagU / s
            val td11 = diagR / s
            val teRe = eRe / s
            val teIm = eIm / s
            val tdet = td00 * td11 - (teRe * teRe + teIm * teIm)
            val () =
              if not (Real.isFinite tdet) orelse Real.== (tdet, 0.0) orelse not (Real.isFinite (1.0 / tdet)) then
                E.fail (E.SingularMatrix,
                  ("SparseLdlt: singular 2x2 pivot determinant at step " ^ Int.toString k))
              else ()
            val inv00 = td11 / tdet
            val inv11 = td00 / tdet
            val inv01r = ~teRe / tdet
            val inv01i = if isC then teIm / tdet else 0.0
            val inv10r = ~teRe / tdet
            val inv10i = if isC then ~teIm / tdet else 0.0

            val () = Array.update (elim, u, true)
            val () = Array.update (elim, r, true)
            val () = Array.update (rowCols, u, [])
            val () = Array.update (rowCols, r, [])
            val () = Array.update (orderArr, k, u)
            val () = Array.update (orderArr, k + 1, r)
            val () = Array.update (pivSizeArr, k, 2)
            val () = Array.update (pivSizeArr, k + 1, 0)
            val () = RealArray.update (dDiagArr, k, diagU)
            val () = RealArray.update (dDiagArr, k + 1, diagR)
            val () = RealArray.update (dSubReArr, k, eRe)
            val () = if isC then RealArray.update (dSubImArr, k, eIm) else ()

            val ts = !tStampRef + 1
            val () = tStampRef := ts
            val tCnt = ref 0
            fun touchT w =
              if Array.sub (tMark, w) = ts then ()
              else
                let val c = !tCnt
                in
                  Array.update (tMark, w, ts);
                  RealArray.update (t0Re, w, 0.0);
                  RealArray.update (t1Re, w, 0.0);
                  if isC then
                    (RealArray.update (t0Im, w, 0.0);
                     RealArray.update (t1Im, w, 0.0))
                  else ();
                  Array.update (tTouched, c, w);
                  tCnt := c + 1
                end

            fun scU [] = ()
              | scU ((w, re, im) :: rest) =
                  (if w <> r andalso not (Array.sub (elim, w)) then
                     (touchT w;
                      RealArray.update (t0Re, w, re);
                      if isC then RealArray.update (t0Im, w, im) else ())
                   else ();
                   scU rest)
            fun scR [] = ()
              | scR ((w, re, im) :: rest) =
                  (if w <> u andalso not (Array.sub (elim, w)) then
                     (touchT w;
                      RealArray.update (t1Re, w, re);
                      if isC then RealArray.update (t1Im, w, im) else ())
                   else ();
                   scR rest)
            val () = scU entriesU
            val () = scR entriesR

            val nt = !tCnt
            fun gatherCols (idx, c0Acc, c1Acc, fillCnt) =
              if idx >= nt then (c0Acc, c1Acc, fillCnt)
              else
                let
                  val w = Array.sub (tTouched, idx)
                  val a0r = RealArray.sub (t0Re, w) / s
                  val a0i = if isC then RealArray.sub (t0Im, w) / s else 0.0
                  val a1r = RealArray.sub (t1Re, w) / s
                  val a1i = if isC then RealArray.sub (t1Im, w) / s else 0.0
                  val l0r =
                    if isC then (a0r * inv00) + (a1r * inv10r - a1i * inv10i)
                    else a0r * inv00 + a1r * inv10r
                  val l0i =
                    if isC then (a0i * inv00) + (a1r * inv10i + a1i * inv10r)
                    else 0.0
                  val l1r =
                    if isC then (a0r * inv01r - a0i * inv01i) + (a1r * inv11)
                    else a0r * inv01r + a1r * inv11
                  val l1i =
                    if isC then (a0r * inv01i + a0i * inv01r) + (a1i * inv11)
                    else 0.0
                  val () =
                    if not (Real.isFinite l0r andalso Real.isFinite l0i
                            andalso Real.isFinite l1r andalso Real.isFinite l1i) then
                      E.fail (E.SingularMatrix,
                        ("SparseLdlt: non-finite 2x2 multiplier at step " ^ Int.toString k))
                    else ()
                  val nz0 = not (Real.== (l0r, 0.0) andalso Real.== (l0i, 0.0))
                  val nz1 = not (Real.== (l1r, 0.0) andalso Real.== (l1i, 0.0))
                  val c0' = if nz0 then (w, l0r, l0i) :: c0Acc else c0Acc
                  val c1' = if nz1 then (w, l1r, l1i) :: c1Acc else c1Acc
                  val fc' = fillCnt + (if nz0 then 1 else 0) + (if nz1 then 1 else 0)
                  val () =
                    if nz0 orelse nz1 then
                      Array.update (rowCols, w, R2 (k, l0r, l0i, l1r, l1i) :: Array.sub (rowCols, w))
                    else ()
                in
                  gatherCols (idx + 1, c0', c1', fc')
                end
            val (c0List, c1List, fillCnt) = gatherCols (0, [], [], 1)
          in
            addFillCount fillCnt;
            Array.update (lCols, k, c0List);
            Array.update (lCols, k + 1, c1List)
          end

        fun loopK (k, nextCand) =
          if k >= n then ()
          else
            let
              fun findNext i =
                if i >= n then i
                else if Array.sub (elim, i) then findNext (i + 1)
                else i
              val u = findNext nextCand
              val (diagU, entriesU, r, lambda) = computeActiveCol u
            in
              if Real.== (diagU, 0.0) andalso Real.== (lambda, 0.0) then
                E.fail (E.SingularMatrix,
                  ("SparseLdlt: singular zero column at step " ^ Int.toString k))
              else if not (Real.== (diagU, 0.0)) andalso Real.abs diagU >= alpha * lambda then
                (emit1x1 (k, u, diagU, entriesU);
                 loopK (k + 1, u + 1))
              else if r = ~1 then
                E.fail (E.SingularMatrix,
                  ("SparseLdlt: no valid 2x2 pivot partner at step " ^ Int.toString k))
              else
                let
                  val (diagR, entriesR, _, sigma) = computeActiveCol r
                in
                  if not (Real.== (diagU, 0.0)) andalso sigma > 0.0
                     andalso Real.abs diagU >= alpha * lambda * (lambda / sigma)
                  then
                    (emit1x1 (k, u, diagU, entriesU);
                     loopK (k + 1, u + 1))
                  else if not (Real.== (diagR, 0.0)) andalso Real.abs diagR >= alpha * sigma then
                    (emit1x1 (k, r, diagR, entriesR);
                     loopK (k + 1, u))
                  else
                    (emit2x2 (k, u, diagU, entriesU, r, diagR, entriesR);
                     loopK (k + 2, u + 1))
                end
            end
        val () = loopK (0, 0)

        val orderVec = Array.vector orderArr
        val invOrder = O.invertPerm orderVec
        val lCpArr = Array.array (n + 1, 0)
        fun countL (j, acc) =
          if j >= n then Array.update (lCpArr, n, acc)
          else
            (Array.update (lCpArr, j, acc);
             countL (j + 1, acc + List.length (Array.sub (lCols, j))))
        val () = countL (0, 0)
        val totalStrictL = Array.sub (lCpArr, n)
        val lRiArr = Array.array (totalStrictL, 0)
        val lReArr = RealArray.array (totalStrictL, 0.0)
        val lImArr = RealArray.array (if isC then totalStrictL else 0, 0.0)
        fun fillFinalL j =
          if j >= n then ()
          else
            let
              val s = Array.sub (lCpArr, j)
              val e = Array.sub (lCpArr, j + 1)
              val colLen = e - s
              val tmp = Array.array (colLen, (0, 0.0, 0.0))
              fun load ([], _) = ()
                | load ((w, re, im) :: rest, p) =
                    (Array.update (tmp, p, (Vector.sub (invOrder, w), re, im));
                     load (rest, p + 1))
              val () = load (Array.sub (lCols, j), 0)
              val () = Array.update (lCols, j, [])
              val () = sortTriplesAsc (tmp, 0, colLen)
              fun store p =
                if p >= colLen then ()
                else
                  let val (nr, re, im) = Array.sub (tmp, p)
                  in
                    Array.update (lRiArr, s + p, nr);
                    RealArray.update (lReArr, s + p, re);
                    if isC then RealArray.update (lImArr, s + p, im) else ();
                    store (p + 1)
                  end
            in
              store 0;
              fillFinalL (j + 1)
            end
        val () = fillFinalL 0
      in
        {
          order = orderVec,
          lColPtr = Array.vector lCpArr,
          lRowIdx = Array.vector lRiArr,
          lValRe = RealArray.vector lReArr,
          lValIm = RealArray.vector lImArr,
          pivotSize = Array.vector pivSizeArr,
          dDiag = RealArray.vector dDiagArr,
          dSubRe = RealArray.vector dSubReArr,
          dSubIm = RealArray.vector dSubImArr,
          nnzFac = IntInf.toInt (!nnzAccum)
        }
      end

  (* ---- Inertia & Overflow-Safe Slogdet ---- *)

  fun computeInertiaAndSlogdet (
        isC : bool,
        n : int,
        pivotSize : int vector,
        dDiag : RealVector.vector,
        dSubRe : RealVector.vector,
        dSubIm : RealVector.vector
      ) : inertia * real * real =
    let
      fun loop (k, pos, zero, neg, sgn, lad) =
        if k >= n then ({pos = pos, zero = zero, neg = neg}, sgn, lad)
        else
          let val ps = Vector.sub (pivotSize, k)
          in
            if ps = 1 then
              let
                val dk = RealVector.sub (dDiag, k)
                val ad = Real.abs dk
              in
                if Real.== (dk, 0.0) then
                  loop (k + 1, pos, zero + 1, neg, 0.0, Real.negInf)
                else if dk > 0.0 then
                  loop (k + 1, pos + 1, zero, neg, sgn, lad + Math.ln ad)
                else
                  loop (k + 1, pos, zero, neg + 1, ~sgn, lad + Math.ln ad)
              end
            else if ps = 2 then
              let
                val d00 = RealVector.sub (dDiag, k)
                val d11 = RealVector.sub (dDiag, k + 1)
                val eRe = RealVector.sub (dSubRe, k)
                val eIm = if isC then RealVector.sub (dSubIm, k) else 0.0
                val eAbs = if isC then S.hypot (eRe, eIm) else Real.abs eRe
                val s = Real.max (Real.abs d00, Real.max (Real.abs d11, eAbs))
                val td00 = d00 / s
                val td11 = d11 / s
                val teRe = eRe / s
                val teIm = eIm / s
                val tdet = td00 * td11 - (teRe * teRe + teIm * teIm)
                val lad' = lad + 2.0 * Math.ln s + Math.ln (Real.abs tdet)
              in
                if tdet < 0.0 then
                  loop (k + 2, pos + 1, zero, neg + 1, ~sgn, lad')
                else
                  let val tr = td00 + td11
                  in
                    if tr > 0.0 then
                      loop (k + 2, pos + 2, zero, neg, sgn, lad')
                    else
                      loop (k + 2, pos, zero, neg + 2, sgn, lad')
                  end
              end
            else
              loop (k + 1, pos, zero, neg, sgn, lad)
          end
    in
      loop (0, 0, 0, 0, 1.0, 0.0)
    end

  (* ---- Factorize & Refactor ---- *)

  fun factorizeWith (
        dt : 'a D.dtype,
        k : scalar_kind,
        opts : options,
        n : int,
        origRp : int vector,
        origCi : int vector,
        origVals : RealVector.vector,
        perm0 : int vector,
        invPerm0 : int vector,
        parent : int vector,
        lCpSimple : int vector,
        lRiSimple : int vector,
        nnzSimple : int
      ) : 'a factor =
    let
      val isC = isComplexKind k
    in
      if n = 0 then
        {
          dtype = dt,
          kind = k,
          opts = opts,
          n = 0,
          origRowPtr = origRp,
          origColIdx = origCi,
          origVals = origVals,
          perm0 = perm0,
          invPerm0 = invPerm0,
          perm = Vector.fromList [],
          invPerm = Vector.fromList [],
          lColPtr = Vector.fromList [0],
          lRowIdx = Vector.fromList [],
          lValRe = RealVector.fromList [],
          lValIm = RealVector.fromList [],
          pivotSize = Vector.fromList [],
          dDiag = RealVector.fromList [],
          dSubRe = RealVector.fromList [],
          dSubIm = RealVector.fromList [],
          nnzFac = 0,
          inertiaVal = {pos = 0, zero = 0, neg = 0},
          signVal = 1.0,
          logabsdetVal = 0.0
        }
      else
        let
          val (uCp, uRi, uRe, uIm) =
            buildUpperSymPermutedCsc (isC, n, origRp, origCi, origVals, invPerm0)
        in
          case #mode opts of
            LdltSimple =>
              let
                val (lRe, lIm, dDiag) =
                  factorSimpleNumeric (isC, n, parent, lCpSimple, lRiSimple, uCp, uRi, uRe, uIm)
                val pivSize = Vector.tabulate (n, fn _ => 1)
                val dSubEmpty = RealVector.fromList []
                val (iner, sgn, lad) =
                  computeInertiaAndSlogdet (isC, n, pivSize, dDiag, dSubEmpty, dSubEmpty)
              in
                {
                  dtype = dt,
                  kind = k,
                  opts = opts,
                  n = n,
                  origRowPtr = origRp,
                  origColIdx = origCi,
                  origVals = origVals,
                  perm0 = perm0,
                  invPerm0 = invPerm0,
                  perm = perm0,
                  invPerm = invPerm0,
                  lColPtr = lCpSimple,
                  lRowIdx = lRiSimple,
                  lValRe = lRe,
                  lValIm = lIm,
                  pivotSize = pivSize,
                  dDiag = dDiag,
                  dSubRe = dSubEmpty,
                  dSubIm = dSubEmpty,
                  nnzFac = nnzSimple,
                  inertiaVal = iner,
                  signVal = sgn,
                  logabsdetVal = lad
                }
              end
          | LdltIndefinite =>
              let
                val (fCp, fRi, fRe, fIm) =
                  expandUpperToFullCsc (isC, n, uCp, uRi, uRe, uIm)
                val res =
                  factorIndefiniteNumeric (
                    isC, n, #pivTol opts, #maxFactorNnz (#limits opts), fCp, fRi, fRe, fIm)
                val permFinal = Vector.map (fn idx => Vector.sub (perm0, idx)) (#order res)
                val invPermFinal = O.invertPerm permFinal
                val (iner, sgn, lad) =
                  computeInertiaAndSlogdet (
                    isC, n, #pivotSize res, #dDiag res, #dSubRe res, #dSubIm res)
              in
                {
                  dtype = dt,
                  kind = k,
                  opts = opts,
                  n = n,
                  origRowPtr = origRp,
                  origColIdx = origCi,
                  origVals = origVals,
                  perm0 = perm0,
                  invPerm0 = invPerm0,
                  perm = permFinal,
                  invPerm = invPermFinal,
                  lColPtr = #lColPtr res,
                  lRowIdx = #lRowIdx res,
                  lValRe = #lValRe res,
                  lValIm = #lValIm res,
                  pivotSize = #pivotSize res,
                  dDiag = #dDiag res,
                  dSubRe = #dSubRe res,
                  dSubIm = #dSubIm res,
                  nnzFac = #nnzFac res,
                  inertiaVal = iner,
                  signVal = sgn,
                  logabsdetVal = lad
                }
              end
        end
    end

  fun factorize (sym : 'a symbolic, a : 'a M.t) : 'a factor =
    let
      val () = S.checkSameDtype (#dtype sym, M.dtype a)
      val (k, n, _, rp, ci, vals) = validateAndPrepare a
      val () =
        if n <> #n sym orelse not (sameIntVector (rp, #origRowPtr sym))
           orelse not (sameIntVector (ci, #origColIdx sym))
        then
          E.fail (E.PatternMismatch,
            "SparseLdlt.factorize: matrix sparsity pattern does not match symbolic analysis")
        else ()
    in
      factorizeWith (
        #dtype sym, k, #opts sym, n, rp, ci, vals,
        #perm0 sym, #invPerm0 sym, #parent sym, #lColPtr sym, #lRowIdx sym, #nnzSimple sym)
    end

  fun refactor (f : 'a factor, a : 'a M.t) : 'a factor =
    let
      val () = S.checkSameDtype (#dtype f, M.dtype a)
      val (k, n, _, rp, ci, vals) = validateAndPrepare a
      val () =
        if n <> #n f orelse not (sameIntVector (rp, #origRowPtr f))
           orelse not (sameIntVector (ci, #origColIdx f))
        then
          E.fail (E.PatternMismatch,
            "SparseLdlt.refactor: matrix sparsity pattern does not match existing factor")
        else ()
      val parent =
        case #mode (#opts f) of
          LdltSimple =>
            let
              val papBool = buildSymPermutedBool (n, rp, ci, #invPerm0 f)
            in
              O.etree {ata = false} papBool
            end
        | LdltIndefinite => Vector.fromList []
    in
      factorizeWith (
        #dtype f, k, #opts f, n, rp, ci, vals,
        #perm0 f, #invPerm0 f, parent, #lColPtr f, #lRowIdx f, #nnzFac f)
    end

  (* ---- Forward / Diagonal / Backward Triangular Solves & Refinement ---- *)

  fun solvePermutedColumnReal (
        f : 'a factor, bRe : RealArray.array, yRe : RealArray.array, xRe : RealArray.array
      ) : unit =
    let
      val n = #n f
      val p = #perm f
      val lCp = #lColPtr f
      val lRi = #lRowIdx f
      val lVal = #lValRe f
      val pivSize = #pivotSize f
      val dDiag = #dDiag f
      val dSub = #dSubRe f

      fun loadP k =
        if k >= n then ()
        else (RealArray.update (yRe, k, RealArray.sub (bRe, Vector.sub (p, k))); loadP (k + 1))
      val () = loadP 0

      (* Forward solve L z = y *)
      fun fwd j =
        if j >= n then ()
        else
          let
            val yj = RealArray.sub (yRe, j)
            val s = Vector.sub (lCp, j)
            val e = Vector.sub (lCp, j + 1)
            fun step q =
              if q >= e then ()
              else
                let val i = Vector.sub (lRi, q)
                in
                  RealArray.update (yRe, i, RealArray.sub (yRe, i) - RealVector.sub (lVal, q) * yj);
                  step (q + 1)
                end
          in
            if not (Real.== (yj, 0.0)) then step s else ();
            fwd (j + 1)
          end
      val () = fwd 0

      (* Diagonal / 2x2 block solve D w = z *)
      fun diagSolve k =
        if k >= n then ()
        else
          let val ps = Vector.sub (pivSize, k)
          in
            if ps = 1 then
              (RealArray.update (yRe, k, RealArray.sub (yRe, k) / RealVector.sub (dDiag, k));
               diagSolve (k + 1))
            else
              let
                val d00 = RealVector.sub (dDiag, k)
                val d11 = RealVector.sub (dDiag, k + 1)
                val e = RealVector.sub (dSub, k)
                val s = Real.max (Real.abs d00, Real.max (Real.abs d11, Real.abs e))
                val td00 = d00 / s
                val td11 = d11 / s
                val te = e / s
                val tdet = td00 * td11 - te * te
                val y0 = RealArray.sub (yRe, k) / s
                val y1 = RealArray.sub (yRe, k + 1) / s
                val z0 = (td11 * y0 - te * y1) / tdet
                val z1 = (~te * y0 + td00 * y1) / tdet
              in
                RealArray.update (yRe, k, z0);
                RealArray.update (yRe, k + 1, z1);
                diagSolve (k + 2)
              end
          end
      val () = diagSolve 0

      (* Backward solve L^T u = w *)
      fun bwd j =
        if j < 0 then ()
        else
          let
            val s = Vector.sub (lCp, j)
            val e = Vector.sub (lCp, j + 1)
            fun step (q, acc) =
              if q >= e then acc
              else
                let val i = Vector.sub (lRi, q)
                in step (q + 1, acc - RealVector.sub (lVal, q) * RealArray.sub (yRe, i)) end
            val yj = step (s, RealArray.sub (yRe, j))
          in
            RealArray.update (yRe, j, yj);
            bwd (j - 1)
          end
      val () = bwd (n - 1)

      fun storeX k =
        if k >= n then ()
        else (RealArray.update (xRe, Vector.sub (p, k), RealArray.sub (yRe, k)); storeX (k + 1))
    in
      storeX 0
    end

  fun solvePermutedColumnComplex (
        f : 'a factor,
        bRe : RealArray.array, bIm : RealArray.array,
        yRe : RealArray.array, yIm : RealArray.array,
        xRe : RealArray.array, xIm : RealArray.array
      ) : unit =
    let
      val n = #n f
      val p = #perm f
      val lCp = #lColPtr f
      val lRi = #lRowIdx f
      val lRe = #lValRe f
      val lIm = #lValIm f
      val pivSize = #pivotSize f
      val dDiag = #dDiag f
      val dSubRe = #dSubRe f
      val dSubIm = #dSubIm f

      fun loadP k =
        if k >= n then ()
        else
          let val pk = Vector.sub (p, k)
          in
            RealArray.update (yRe, k, RealArray.sub (bRe, pk));
            RealArray.update (yIm, k, RealArray.sub (bIm, pk));
            loadP (k + 1)
          end
      val () = loadP 0

      fun fwd j =
        if j >= n then ()
        else
          let
            val yr = RealArray.sub (yRe, j)
            val yi = RealArray.sub (yIm, j)
            val s = Vector.sub (lCp, j)
            val e = Vector.sub (lCp, j + 1)
            fun step q =
              if q >= e then ()
              else
                let
                  val i = Vector.sub (lRi, q)
                  val lr = RealVector.sub (lRe, q)
                  val li = RealVector.sub (lIm, q)
                in
                  RealArray.update (yRe, i, RealArray.sub (yRe, i) - (lr * yr - li * yi));
                  RealArray.update (yIm, i, RealArray.sub (yIm, i) - (lr * yi + li * yr));
                  step (q + 1)
                end
          in
            if not (Real.== (yr, 0.0) andalso Real.== (yi, 0.0)) then step s else ();
            fwd (j + 1)
          end
      val () = fwd 0

      fun diagSolve k =
        if k >= n then ()
        else
          let val ps = Vector.sub (pivSize, k)
          in
            if ps = 1 then
              let val d = RealVector.sub (dDiag, k)
              in
                RealArray.update (yRe, k, RealArray.sub (yRe, k) / d);
                RealArray.update (yIm, k, RealArray.sub (yIm, k) / d);
                diagSolve (k + 1)
              end
            else
              let
                val d00 = RealVector.sub (dDiag, k)
                val d11 = RealVector.sub (dDiag, k + 1)
                val eRe = RealVector.sub (dSubRe, k)
                val eIm = RealVector.sub (dSubIm, k)
                val s = Real.max (Real.abs d00, Real.max (Real.abs d11, S.hypot (eRe, eIm)))
                val td00 = d00 / s
                val td11 = d11 / s
                val teRe = eRe / s
                val teIm = eIm / s
                val tdet = td00 * td11 - (teRe * teRe + teIm * teIm)
                val y0r = RealArray.sub (yRe, k) / s
                val y0i = RealArray.sub (yIm, k) / s
                val y1r = RealArray.sub (yRe, k + 1) / s
                val y1i = RealArray.sub (yIm, k + 1) / s
                (* E^-1 = [[td11, -conj(te)], [-te, td00]] / tdet *)
                val z0r = (td11 * y0r + (~teRe * y1r - teIm * y1i)) / tdet
                val z0i = (td11 * y0i + (~teRe * y1i + teIm * y1r)) / tdet
                val z1r = ((~teRe * y0r - (~teIm) * y0i) + td00 * y1r) / tdet
                val z1i = ((~teRe * y0i + (~teIm) * y0r) + td00 * y1i) / tdet
              in
                RealArray.update (yRe, k, z0r);
                RealArray.update (yIm, k, z0i);
                RealArray.update (yRe, k + 1, z1r);
                RealArray.update (yIm, k + 1, z1i);
                diagSolve (k + 2)
              end
          end
      val () = diagSolve 0

      (* Backward solve L^H u = w *)
      fun bwd j =
        if j < 0 then ()
        else
          let
            val s = Vector.sub (lCp, j)
            val e = Vector.sub (lCp, j + 1)
            fun step (q, accR, accI) =
              if q >= e then (accR, accI)
              else
                let
                  val i = Vector.sub (lRi, q)
                  val lr = RealVector.sub (lRe, q)
                  val li = ~ (RealVector.sub (lIm, q))
                  val yr = RealArray.sub (yRe, i)
                  val yi = RealArray.sub (yIm, i)
                in
                  step (q + 1, accR - (lr * yr - li * yi), accI - (lr * yi + li * yr))
                end
            val (yr, yi) = step (s, RealArray.sub (yRe, j), RealArray.sub (yIm, j))
          in
            RealArray.update (yRe, j, yr);
            RealArray.update (yIm, j, yi);
            bwd (j - 1)
          end
      val () = bwd (n - 1)

      fun storeX k =
        if k >= n then ()
        else
          let val pk = Vector.sub (p, k)
          in
            RealArray.update (xRe, pk, RealArray.sub (yRe, k));
            RealArray.update (xIm, pk, RealArray.sub (yIm, k));
            storeX (k + 1)
          end
    in
      storeX 0
    end

  fun refineRealColumn (
        f : 'a factor,
        bOrig : RealArray.array,
        xRe : RealArray.array,
        rRe : RealArray.array,
        yRe : RealArray.array,
        dRe : RealArray.array
      ) : unit =
    let
      val n = #n f
      val rp = #origRowPtr f
      val ci = #origColIdx f
      val av = #origVals f
      val steps = #refineSteps (#opts f)
      val xCand = RealArray.array (if steps > 0 then n else 0, 0.0)
      fun compRes (xSrc, rDst) =
        let
          fun lp (r, maxR) =
            if r >= n then maxR
            else
              let
                val ps = Vector.sub (rp, r)
                val pe = Vector.sub (rp, r + 1)
                fun dot (q, acc) =
                  if q >= pe then acc
                  else
                    dot (q + 1,
                      acc + RealVector.sub (av, q) * RealArray.sub (xSrc, Vector.sub (ci, q)))
                val res = RealArray.sub (bOrig, r) - dot (ps, 0.0)
                val ar = Real.abs res
              in
                RealArray.update (rDst, r, res);
                lp (r + 1, if ar > maxR then ar else maxR)
              end
        in
          lp (0, 0.0)
        end
      fun iter (s, prevMax) =
        if s >= steps then ()
        else
          let
            val maxR = if s = 0 then compRes (xRe, rRe) else prevMax
          in
            if Real.== (maxR, 0.0) orelse not (Real.isFinite maxR) then ()
            else
              let
                val () = solvePermutedColumnReal (f, rRe, yRe, dRe)
                fun mkCand (i, allFin) =
                  if i >= n then allFin
                  else
                    let val v = RealArray.sub (xRe, i) + RealArray.sub (dRe, i)
                    in
                      RealArray.update (xCand, i, v);
                      mkCand (i + 1, allFin andalso Real.isFinite v)
                    end
              in
                if not (mkCand (0, true)) then ()
                else
                  let val newMax = compRes (xCand, rRe)
                  in
                    if Real.isFinite newMax andalso newMax < maxR then
                      let
                        fun cp i =
                          if i >= n then ()
                          else (RealArray.update (xRe, i, RealArray.sub (xCand, i)); cp (i + 1))
                      in
                        cp 0;
                        iter (s + 1, newMax)
                      end
                    else ()
                  end
              end
          end
    in
      if steps > 0 then iter (0, Real.posInf) else ()
    end

  fun refineComplexColumn (
        f : 'a factor,
        bOrigRe : RealArray.array, bOrigIm : RealArray.array,
        xRe : RealArray.array, xIm : RealArray.array,
        rRe : RealArray.array, rIm : RealArray.array,
        yRe : RealArray.array, yIm : RealArray.array,
        dRe : RealArray.array, dIm : RealArray.array
      ) : unit =
    let
      val n = #n f
      val rp = #origRowPtr f
      val ci = #origColIdx f
      val av = #origVals f
      val steps = #refineSteps (#opts f)
      val xCandRe = RealArray.array (if steps > 0 then n else 0, 0.0)
      val xCandIm = RealArray.array (if steps > 0 then n else 0, 0.0)
      fun compRes (xsRe, xsIm, rdRe, rdIm) =
        let
          fun lp (r, maxR) =
            if r >= n then maxR
            else
              let
                val ps = Vector.sub (rp, r)
                val pe = Vector.sub (rp, r + 1)
                fun dot (q, accR, accI) =
                  if q >= pe then (accR, accI)
                  else
                    let
                      val c = Vector.sub (ci, q)
                      val ar = RealVector.sub (av, 2 * q)
                      val ai = RealVector.sub (av, 2 * q + 1)
                      val xr = RealArray.sub (xsRe, c)
                      val xi = RealArray.sub (xsIm, c)
                    in
                      dot (q + 1, accR + (ar * xr - ai * xi), accI + (ar * xi + ai * xr))
                    end
                val (axR, axI) = dot (ps, 0.0, 0.0)
                val rr = RealArray.sub (bOrigRe, r) - axR
                val ri = RealArray.sub (bOrigIm, r) - axI
                val mr = S.hypot (rr, ri)
              in
                RealArray.update (rdRe, r, rr);
                RealArray.update (rdIm, r, ri);
                lp (r + 1, if mr > maxR then mr else maxR)
              end
        in
          lp (0, 0.0)
        end
      fun iter (s, prevMax) =
        if s >= steps then ()
        else
          let
            val maxR = if s = 0 then compRes (xRe, xIm, rRe, rIm) else prevMax
          in
            if Real.== (maxR, 0.0) orelse not (Real.isFinite maxR) then ()
            else
              let
                val () = solvePermutedColumnComplex (f, rRe, rIm, yRe, yIm, dRe, dIm)
                fun mkCand (i, allFin) =
                  if i >= n then allFin
                  else
                    let
                      val vr = RealArray.sub (xRe, i) + RealArray.sub (dRe, i)
                      val vi = RealArray.sub (xIm, i) + RealArray.sub (dIm, i)
                    in
                      RealArray.update (xCandRe, i, vr);
                      RealArray.update (xCandIm, i, vi);
                      mkCand (i + 1, allFin andalso Real.isFinite vr andalso Real.isFinite vi)
                    end
              in
                if not (mkCand (0, true)) then ()
                else
                  let val newMax = compRes (xCandRe, xCandIm, rRe, rIm)
                  in
                    if Real.isFinite newMax andalso newMax < maxR then
                      let
                        fun cp i =
                          if i >= n then ()
                          else
                            (RealArray.update (xRe, i, RealArray.sub (xCandRe, i));
                             RealArray.update (xIm, i, RealArray.sub (xCandIm, i));
                             cp (i + 1))
                      in
                        cp 0;
                        iter (s + 1, newMax)
                      end
                    else ()
                  end
              end
          end
    in
      if steps > 0 then iter (0, Real.posInf) else ()
    end

  fun checkFiniteRhs (b : 'a T.t) : unit =
    let
      val dt = T.dtype b
      val n = T.size b
    in
      if n = 0 then ()
      else
        case D.id dt of
          D.F64 =>
            let
              val rv = T.toRealVector (DT.unpackExn D.f64 (DT.pack (T.contiguous b)))
            in
              S.checkFiniteRealVec rv
            end
        | _ =>
            let
              val fin = T.all {axes = NONE, keepdims = false} (T.isFinite b)
            in
              if T.item fin then ()
              else E.fail (E.NonFiniteInput, "SparseLdlt: non-finite value (NaN or Inf) in RHS")
            end
    end

  fun solveVec (f : 'a factor, b : 'a T.t) : 'a T.t =
    let
      val dt = #dtype f
      val () = S.checkSameDtype (dt, T.dtype b)
      val n = #n f
      val () =
        case T.shape b of
          [m] =>
            if m = n then ()
            else E.fail (E.DimensionMismatch,
              ("SparseLdlt.solveVec: expected length " ^ Int.toString n ^ ", got " ^ Int.toString m))
        | shp =>
            E.fail (E.DimensionMismatch,
              ("SparseLdlt.solveVec: expected 1-D vector of length " ^ Int.toString n
               ^ ", got rank " ^ Int.toString (List.length shp)))
      val () = checkFiniteRhs b
    in
      if n = 0 then T.zeros dt [0]
      else if isComplexKind (#kind f) then
        let
          val bc = T.contiguous (T.cast D.c128 b)
          val bv = S.unwrapC128Store D.c128 (S.fromTensorFlat bc)
          val bRe = RealArray.tabulate (n, fn i => RealVector.sub (bv, 2 * i))
          val bIm = RealArray.tabulate (n, fn i => RealVector.sub (bv, 2 * i + 1))
          val yRe = RealArray.array (n, 0.0)
          val yIm = RealArray.array (n, 0.0)
          val xRe = RealArray.array (n, 0.0)
          val xIm = RealArray.array (n, 0.0)
          val () = solvePermutedColumnComplex (f, bRe, bIm, yRe, yIm, xRe, xIm)
          val () =
            if #refineSteps (#opts f) > 0 then
              let
                val rRe = RealArray.array (n, 0.0)
                val rIm = RealArray.array (n, 0.0)
                val dRe = RealArray.array (n, 0.0)
                val dIm = RealArray.array (n, 0.0)
              in
                refineComplexColumn (f, bRe, bIm, xRe, xIm, rRe, rIm, yRe, yIm, dRe, dIm)
              end
            else ()
          val outVec = Vector.tabulate (n, fn i =>
            {re = RealArray.sub (xRe, i), im = RealArray.sub (xIm, i)})
          val tC128 = T.fromVector D.c128 ([n], outVec)
        in
          if S.sameId (D.id dt, D.C128) then DT.unpackExn dt (DT.C128 tC128)
          else T.cast dt tC128
        end
      else
        let
          val bf = T.contiguous (T.cast D.f64 b)
          val bv = T.toRealVector bf
          val bRe = RealArray.tabulate (n, fn i => RealVector.sub (bv, i))
          val yRe = RealArray.array (n, 0.0)
          val xRe = RealArray.array (n, 0.0)
          val () = solvePermutedColumnReal (f, bRe, yRe, xRe)
          val () =
            if #refineSteps (#opts f) > 0 then
              let
                val rRe = RealArray.array (n, 0.0)
                val dRe = RealArray.array (n, 0.0)
              in
                refineRealColumn (f, bRe, xRe, rRe, yRe, dRe)
              end
            else ()
          val tF64 = T.fromRealVector ([n], RealArray.vector xRe)
        in
          if S.sameId (D.id dt, D.F64) then DT.unpackExn dt (DT.F64 tF64)
          else T.cast dt tF64
        end
    end

  fun solveDense (f : 'a factor, b : 'a T.t) : 'a T.t =
    let
      val dt = #dtype f
      val () = S.checkSameDtype (dt, T.dtype b)
      val n = #n f
      val nrhs =
        case T.shape b of
          [m, k] =>
            if m = n then k
            else E.fail (E.DimensionMismatch,
              ("SparseLdlt.solveDense: expected " ^ Int.toString n ^ " rows, got " ^ Int.toString m))
        | shp =>
            E.fail (E.DimensionMismatch,
              ("SparseLdlt.solveDense: expected 2-D matrix [" ^ Int.toString n
               ^ ", nrhs], got rank " ^ Int.toString (List.length shp)))
      val () = checkFiniteRhs b
    in
      if n = 0 orelse nrhs = 0 then T.zeros dt [n, nrhs]
      else if isComplexKind (#kind f) then
        let
          val bc = T.contiguous (T.cast D.c128 b)
          val bv = S.unwrapC128Store D.c128 (S.fromTensorFlat bc)
          val bRe = RealArray.array (n, 0.0)
          val bIm = RealArray.array (n, 0.0)
          val yRe = RealArray.array (n, 0.0)
          val yIm = RealArray.array (n, 0.0)
          val xRe = RealArray.array (n, 0.0)
          val xIm = RealArray.array (n, 0.0)
          val needRef = #refineSteps (#opts f) > 0
          val rRe = RealArray.array (if needRef then n else 0, 0.0)
          val rIm = RealArray.array (if needRef then n else 0, 0.0)
          val dRe = RealArray.array (if needRef then n else 0, 0.0)
          val dIm = RealArray.array (if needRef then n else 0, 0.0)
          val outArr = Array.array (n * nrhs, {re = 0.0, im = 0.0})
          fun solveCol col =
            if col >= nrhs then ()
            else
              let
                fun load i =
                  if i >= n then ()
                  else
                    let val idx = 2 * (i * nrhs + col)
                    in
                      RealArray.update (bRe, i, RealVector.sub (bv, idx));
                      RealArray.update (bIm, i, RealVector.sub (bv, idx + 1));
                      load (i + 1)
                    end
                val () = load 0
                val () = solvePermutedColumnComplex (f, bRe, bIm, yRe, yIm, xRe, xIm)
                val () =
                  if needRef then
                    refineComplexColumn (f, bRe, bIm, xRe, xIm, rRe, rIm, yRe, yIm, dRe, dIm)
                  else ()
                fun store i =
                  if i >= n then ()
                  else
                    (Array.update (outArr, i * nrhs + col,
                       {re = RealArray.sub (xRe, i), im = RealArray.sub (xIm, i)});
                     store (i + 1))
                val () = store 0
              in
                solveCol (col + 1)
              end
          val () = solveCol 0
          val tC128 = T.fromVector D.c128 ([n, nrhs], Array.vector outArr)
        in
          if S.sameId (D.id dt, D.C128) then DT.unpackExn dt (DT.C128 tC128)
          else T.cast dt tC128
        end
      else
        let
          val bf = T.contiguous (T.cast D.f64 b)
          val bv = T.toRealVector bf
          val bRe = RealArray.array (n, 0.0)
          val yRe = RealArray.array (n, 0.0)
          val xRe = RealArray.array (n, 0.0)
          val needRef = #refineSteps (#opts f) > 0
          val rRe = RealArray.array (if needRef then n else 0, 0.0)
          val dRe = RealArray.array (if needRef then n else 0, 0.0)
          val outArr = RealArray.array (n * nrhs, 0.0)
          fun solveCol col =
            if col >= nrhs then ()
            else
              let
                fun load i =
                  if i >= n then ()
                  else (RealArray.update (bRe, i, RealVector.sub (bv, i * nrhs + col)); load (i + 1))
                val () = load 0
                val () = solvePermutedColumnReal (f, bRe, yRe, xRe)
                val () =
                  if needRef then
                    refineRealColumn (f, bRe, xRe, rRe, yRe, dRe)
                  else ()
                fun store i =
                  if i >= n then ()
                  else (RealArray.update (outArr, i * nrhs + col, RealArray.sub (xRe, i)); store (i + 1))
                val () = store 0
              in
                solveCol (col + 1)
              end
          val () = solveCol 0
          val tF64 = T.fromRealVector ([n, nrhs], RealArray.vector outArr)
        in
          if S.sameId (D.id dt, D.F64) then DT.unpackExn dt (DT.F64 tF64)
          else T.cast dt tF64
        end
    end

  fun solve (opts : options) (a : 'a M.t, b : 'a T.t) : 'a T.t =
    let
      val sym = analyze opts a
      val fac = factorize (sym, a)
    in
      case T.rank b of
        1 => solveVec (fac, b)
      | 2 => solveDense (fac, b)
      | r => E.fail (E.DimensionMismatch,
          ("SparseLdlt.solve: expected 1-D or 2-D RHS tensor, got rank " ^ Int.toString r))
    end

  (* ---- Factor Inspection ---- *)

  fun nnzFactor (f : 'a factor) : int = #nnzFac f

  fun perm (f : 'a factor) : int vector = #perm f

  fun inertia (f : 'a factor) : inertia = #inertiaVal f

  fun slogdet (f : 'a factor) : {sign : 'a, logabsdet : real} =
    let
      val dt = #dtype f
      val sgnR = #signVal f
      val signTyped =
        case #kind f of
          KF64 => S.wrapF64Val dt sgnR
        | KF32 => T.item (T.cast dt (T.fromRealVector ([1], RealVector.fromList [sgnR])))
        | KC128 => S.wrapC128Val dt {re = sgnR, im = 0.0}
        | KC64 =>
            T.item (T.cast dt (T.fromVector D.c128 ([1], Vector.fromList [{re = sgnR, im = 0.0}])))
    in
      {sign = signTyped, logabsdet = #logabsdetVal f}
    end
end
